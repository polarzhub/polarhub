--[[
    ==============================================================================
    POLAR HUB | 3D REAL-WORLD MARITIME DIGITAL TWIN, LIVE WAVES & AUTO-NAV (V3)
    Features:
      1. REAL 3D WORLD CLONING: Streams & clones Workspace.Map buildings, cliffs,
         arches, trees, docks, cranes, SeaScenery.Rocks (260 meshes), ALL textures,
         Decals, SpecialMeshes, your exact Boat skin (live pitch/roll/yaw), other
         boats, AND live SeaBeasts/Terrorsharks into the ViewportFrame WorldModel!
      2. LIVE ANIMATED BLOX FRUITS WAVES: 13x13 wave grid driven every frame by
         ReplicatedStorage.Modules.World.SeaWaves (getBaseHeight + getRogueHeight)
         using the exact ocean color RGB(13, 124, 172) + dynamic foam crests!
      3. CLICK-TO-NAVIGATE 3D WAYPOINT: Click anywhere on the 3D ocean map to drop
         a glowing animated destination beacon, compute the optimal multi-leg A*
         route around walls/islands/gaps, and let the autopilot captain sail there!
      4. REAL-TIME CAPTAIN OVERLAYS: Bold 3D chevron arrow ribbon, curved hull
         steering prediction arc (Sim.Steering), Gap Gates, Compass N/E/S/W,
         Camera FOV cone, Wind vector, and live BoatController telemetry!
      5. HARDENED ANTI-STALL: Water-level hull-only obstacle filtering so cliff
         overhangs/high arches/underwater floors never create fake hardBlocks.
    ==============================================================================
]]

if type(getgenv()._PolarSeaMap3DCleanup) == "function" then
    pcall(getgenv()._PolarSeaMap3DCleanup)
end

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")

local LocalPlayer = Players.LocalPlayer

local Map3D = {}
Map3D._version = "4.0.0"

-- ==============================================================================
-- CONSTANTS & BUDGETS
-- ==============================================================================
local CELL_SIZE = 56
local CAM_TTL = 32
local CAM_MAX_CELLS = 100
local MAX_RAY_DIST = 2200
local HORIZON_RADIUS = 4800            -- 480m early analytical wall/reef horizon
local REAL_ROCK_CAP = 260              -- up to 260 real SeaScenery rock meshes
local REAL_WORLD_CAP = 360             -- up to 360 real Workspace.Map buildings/cliffs/trees
local CLONES_PER_TICK = 42             -- smooth streaming without frame drops
local WORLD_SCAN_INTERVAL = 0.55
local OTHER_BOAT_CAP = 5
local OTHER_PLAYER_CAP = 10            -- up to 10 nearby real player avatars
local SEA_CREATURE_CAP = 6
local RENDER_INTERVAL = 0.05           -- 20 Hz smooth animation
local SCAN_INTERVAL = 0.07
local REPLAN_BASE_SEC = 0.50           -- responsive replan cadence (protected by Hold/Ext)
local REPLAN_DENSE_SEC = 0.90          -- dense rock/reef fields hold path without sluggishness
local BLOCKED_REPLAN_MIN_SEC = 0.22    -- fast hazard reaction without 20x/sec spam
local IDLE_REPLAN_MIN_SEC = 0.65       -- calm preview cadence when parked/on land
local ROUTE_COMMIT_NORMAL = 1.00       -- minimum route lock window
local ROUTE_COMMIT_DENSE = 1.50        -- corridor lock in dense Lv6 rocks
local ROUTE_SWITCH_RATIO = 0.76        -- new path must be >=24% better to replace valid route
local ROUTE_SIDE_FLIP_PENALTY = 1.26   -- extra 26% cost penalty to flip left <-> right
local ROUTE_MAX_CROSS_TRACK = 175      -- allow natural turning radius before invalidating
local WAYPOINT_ARRIVE_DIST = 125
local PLANNER_TUNING = {
    extendThreshold = 1150,            -- rolling-horizon tail extension starts with ~115m still ahead
    horizonLen = 2400,                 -- continuous forward planned corridor
    previewSliceSec = 0.003,           -- max 3ms/frame budget for background 3D map preview
}

-- Persistent local SDF / clearance sector cache (D* Lite-inspired incremental invalidation)
local SDF_CELL = 68
local SDF_MAX_ENTRIES = 2600

-- Hybrid A* kinematic state planner (x, z, headingBin)
local HA_POS_STEP = 110
local HA_HEADING_BINS = 16
local HA_MAX_EXPAND = 560
local HA_MAX_RANGE = 3200
local HA_ARC_LEN = 190
local HA_SHORT_ARC = 135

-- Live 13x13 animated wave grid covering 2,600 x 2,600 st
local WAVE_N = 13
local WAVE_HALF = 6
local WAVE_STEP = 200
local OCEAN_BASE_COLOR = Color3.fromRGB(13, 124, 172)
local OCEAN_DEEP_COLOR = Color3.fromRGB(8, 56, 118)
local OCEAN_CREST_COLOR = Color3.fromRGB(122, 224, 255)

-- Expanded Dual-Resolution Grid A* (powered by O(log n) Binary Min-Heap!)
local ASTAR_WIDE_STEP = 135
local ASTAR_WIDE_HALF = 26             -- +/-3,510 st = 351m horizon in ~5-8ms!
local ASTAR_WIDE_EXPAND = 680
local ASTAR_FINE_STEP = 50
local ASTAR_FINE_HALF = 22
local ASTAR_FINE_EXPAND = 1100

local HIDE_CF = CFrame.new(0, -18000, 0)

local POOL_LIMITS = {
    farReefs = 150,
    obbs = 48,
    camBlocks = 64,
    landPlates = 110,
    isles = 18,
    hazards = 36,
    beacons = 14,
    playerBeacons = 10,
    routeSegs = 80,
    routeGlow = 80,
    routeChevrons = 24,
    routeEnd = 1,
    predArcSegs = 12,
    harborSegs = 18,
    gapPosts = 16,
    gapBars = 8,
    rings = 4,
}

-- Tiny clutter folders skipped during real 3D map cloning (massive FPS win!)
local SKIP_PARENT_NAMES = {
    PerformanceBarrel = true, PerformanceCrate = true, Ladder = true,
    PlainFlower = true, Bookshelf1 = true, Bookshelf2 = true, Crops = true,
    Details = true, OldProp = true, OldProps = true, Chests = true,
    Fire = true, Water = true, Rocks = true, SpawnLocation = true,
    MapTeleportC = true, QuestGivers = true,
}

local STRIP_CLASSES = {
    Script = true, LocalScript = true, ModuleScript = true,
    Sound = true, ParticleEmitter = true, Trail = true, Beam = true,
    Fire = true, Smoke = true, Sparkles = true,
    ProximityPrompt = true, ClickDetector = true,
    BillboardGui = true, SurfaceGui = true, ScreenGui = true,
    BodyVelocity = true, BodyPosition = true, BodyGyro = true,
    BodyAngularVelocity = true, BodyForce = true, BodyThrust = true,
    LinearVelocity = true, AngularVelocity = true, AlignPosition = true,
    AlignOrientation = true, VectorForce = true, Torque = true,
    Weld = true, WeldConstraint = true, Motor6D = true, Snap = true,
    ManualWeld = true, TouchTransmitter = true,
    PointLight = true, SpotLight = true, SurfaceLight = true,
    Highlight = true, SelectionBox = true,
    -- Non-rendering physics/data/rig bloat (huge win on cloned avatars, 0 visual loss!)
    Vector3Value = true, StringValue = true, NumberValue = true, IntValue = true,
    BoolValue = true, ObjectValue = true, IntConstrainedValue = true,
    CFrameValue = true, Color3Value = true, RayValue = true, BrickColorValue = true,
    Attachment = true, WrapTarget = true, WrapLayer = true,
    Animator = true, AnimationController = true, HumanoidDescription = true,
    BodyPartDescription = true, AccessoryDescription = true,
    RemoteFunction = true, RemoteEvent = true, UnreliableRemoteEvent = true,
    BindableEvent = true, BindableFunction = true,
    BallSocketConstraint = true, NoCollisionConstraint = true, HingeConstraint = true,
    RigidConstraint = true, SpringConstraint = true, RodConstraint = true,
    RopeConstraint = true, PlaneConstraint = true, UniversalConstraint = true,
}

-- ==============================================================================
-- LIVE GAME MODULE RESOLVERS
-- ==============================================================================
local Mods = {}
local function getMod(key, fn)
    local m = Mods[key]
    if m ~= nil then return (m ~= false) and m or nil end
    local ok, res = pcall(fn)
    Mods[key] = (ok and res) or false
    return ok and res or nil
end

local function getLayout() return getMod("Layout", function() return require(ReplicatedStorage.RockGenerator.Layout) end) end
local function getSeaFormations() return getMod("SeaFormations", function() return require(ReplicatedStorage.Modules.World.SeaFormations) end) end
local function getSeaMap() return getMod("SeaMap", function() return require(ReplicatedStorage.Modules.World.SeaMap) end) end
local function getSeaChartIsles() return getMod("SeaChartIsles", function() return require(ReplicatedStorage.React.Components.SeaChart.Isles) end) end
local function getSeaChartLand() return getMod("SeaChartLand", function() return require(ReplicatedStorage.React.Components.SeaChart.Land) end) end
local function getSeaChartLogic() return getMod("SeaChartLogic", function() return require(ReplicatedStorage.React.Components.SeaChart.Logic) end) end
local function getBoatController() return getMod("BoatController", function() return require(ReplicatedStorage.Controllers.BoatController) end) end
local function getBoatParams() return getMod("BoatParams", function() return require(ReplicatedStorage.Modules.Boats.Params) end) end
local function getBoatsWorld() return getMod("BoatsWorld", function() return require(ReplicatedStorage.Modules.Boats.World) end) end
local function getSeaWaves() return getMod("SeaWaves", function() return require(ReplicatedStorage.Modules.World.SeaWaves) end) end

-- ==============================================================================
-- STATE
-- ==============================================================================
local State = {
    Open = false,
    ViewMode = "3D",                   -- "3D" | "TOP" | "CAM"
    AutoZoom = true,
    Yaw = 0,
    Pitch = math.rad(36),
    Zoom = 860,
    WinW = 520,
    WinH = 445,
    Layers = {
        world = true,
        rocks = true,
        waves = true,
        shore = true,
        gaps = true,
        players = true,
        route = true,
    },
    Dragging = false,
    Resizing = false,
    DownPos = nil,
    LastDragPos = nil,

    -- Click-to-Navigate Waypoint (world coords!)
    Waypoint = nil,                    -- { x, z, setAt }

    -- Camera-scanned unlisted dynamic obstacles
    CamCells = {},
    CamCellCount = 0,
    CamCellList = {},
    CamDirty = true,
    ScanCursor = 0,
    LastScanAt = 0,

    -- Cloned real 3D geometry & real player avatar caches
    OwnBoatSrc = nil,
    OwnBoatClone = nil,
    OwnPlayerSrc = nil,
    OwnPlayerClone = nil,
    OtherPlayerClones = {},
    OtherPlayerShown = 0,
    OtherBoatClones = {},
    OtherBoatTrack = setmetatable({}, { __mode = "k" }),
    CreatureClones = {},
    RealRockClones = {},
    RealRockCount = 0,
    RealRockShown = 0,
    WatchedRockFolder = nil,
    RockParts = {},
    RockPartSet = {},
    RockCands = {},
    RockDirty = true,
    LastRockSortAt = 0,
    LastRockSortX = 0,
    LastRockSortZ = 0,
    RealWorldClones = {},
    RealWorldCount = 0,
    RealWorldShown = 0,
    WorldCands = {},
    LastWorldScanAt = 0,
    LastWorldScanX = 0,
    LastWorldScanZ = 0,
    LastWorldScanLookX = 0,
    LastWorldScanLookZ = 0,
    AnchorX = 0,
    AnchorZ = 0,
    AnchorReady = false,
    AnchorGen = 0,
    CloneMeta = setmetatable({}, { __mode = "k" }),
    PoolMeta = setmetatable({}, { __mode = "k" }),
    ModelPivotMeta = setmetatable({}, { __mode = "k" }),
    LastRingX = math.huge,
    LastRingZ = math.huge,
    -- Pre-indexed spatial hash for workspace.Map (replaces 23ms GetPartBoundsInRadius/Box!)
    MapGrid = {},
    MapPartCell = setmetatable({}, { __mode = "k" }),
    MapConns = {},
    WatchedMapFolder = nil,
    MapIndexReady = false,
    MapIndexBuilding = false,
    -- Async preview planner guard (keeps AutoSail synchronous!)
    PreviewPlanning = false,

    -- Persistent Incremental SDF / Clearance Grid Cache
    SdfCache = {},
    SdfCount = 0,
    SdfStamp = "",
    SdfGen = 0,
    SdfHits = 0,
    SdfMisses = 0,

    -- Decoded SeaChart.Land spans
    LandSpans = nil,

    -- A* / Hybrid A* / Gap Gates + Committed-Route Anti-Thrashing State
    Route = {},
    RouteMode = "HybridA*",
    RouteDist = 0,
    RouteComputeMs = 0,
    RouteCurvature = 0,
    RouteStraightDist = 0,
    RouteAt = 0,
    RouteVisualAt = 0,
    RouteVisualKey = "",
    RouteSplineCache = nil,
    LastRouteRenderAt = 0,
    LastIsRev = false,
    LastIsGap = false,
    LastOnBoat = false,
    LastOriginX = 0,
    LastOriginZ = 0,
    RouteCommittedUntil = 0,
    RouteHoldReason = "Init",
    RouteSwitchCount = 0,
    RouteDense = false,
    RouteBlocked = false,
    RouteNodesVisited = 0,
    CommittedSide = 0,                 -- -1 left, 0 straight, +1 right
    CommittedGap = nil,                -- sticky forward gap gate
    LastTargetDirX = 0,
    LastTargetDirZ = -1,
    LastGoalKey = "",
    LastCfgSig = "",
    GapGates = {},
    SyncCfgCache = nil,
    SyncBadge = nil,

    -- Snapshots
    SnapshotCache = { at = 0, snap = nil },
    ReefBuffer = {},
    FpBuffer = {},
    Nav = nil,
    ClosestLabel = "Libre",
    ClosestDist = math.huge,
    ClosestDir = "",

    -- UI
    Gui = nil,
    Window = nil,
    Viewport = nil,
    WorldModel = nil,
    Camera = nil,
    WaveTiles = {},
    Pools = {},
    Dynamic = {},
    Labels = {},
    LayerBtns = {},
    ModeBtns = {},
    AutoZoomBtn = nil,
    WpCancelBtn = nil,
    WpGoBtn = nil,
    WpBanner = nil,
    CompassLabels = {},
    Connections = {},
    RockConns = {},
    Alive = true,
    RenderConn = nil,
    LastRenderAt = 0,
}

Map3D.State = State

-- ==============================================================================
-- HELPERS
-- ==============================================================================
local function packCell(ix, iz)
    return (ix + 4096) * 8192 + (iz + 4096)
end

local function fmtMeters(studs)
    local scl = getSeaChartLogic()
    if scl and type(scl.meters) == "function" then
        local ok, txt = pcall(scl.meters, math.max(tonumber(studs) or 0, 0))
        if ok and type(txt) == "string" and txt ~= "" then return txt end
    end
    local m = math.floor(math.max(tonumber(studs) or 0, 0) / 10)
    if m >= 1000 then return string.format("%.1fkm", m / 1000) end
    return tostring(m) .. "m"
end

local function cardinalDir(dx, dz)
    local deg = math.deg(math.atan2(dx, -dz))
    if deg < 0 then deg = deg + 360 end
    local dirs = { "N", "NE", "E", "SE", "S", "SW", "W", "NW" }
    return dirs[math.floor((deg + 22.5) / 45) % 8 + 1]
end

local function footprintDist(px, pz, fp)
    local dx, dz = px - fp.x, pz - fp.z
    local u = math.abs(dx * fp.lx + dz * fp.lz) - fp.halfZ
    local v = math.abs(dx * (-fp.lz) + dz * fp.lx) - fp.halfX
    local ox = (u > 0) and u or 0
    local oz = (v > 0) and v or 0
    if ox > 0 or oz > 0 then return math.sqrt(ox * ox + oz * oz) end
    return (u > v) and u or v
end

local function getRockFolder()
    local mapF = workspace:FindFirstChild("Map")
    local ss = mapF and mapF:FindFirstChild("SeaScenery")
    return ss and ss:FindFirstChild("Rocks")
end

local function stripCloneForViewport(rootInst)
    local toRemove = {}
    for _, d in ipairs(rootInst:GetDescendants()) do
        if STRIP_CLASSES[d.ClassName] then
            toRemove[#toRemove + 1] = d
        elseif d:IsA("BasePart") then
            d.Anchored = true
            d.CanCollide = false
            d.CanTouch = false
            d.CanQuery = false
            d.CastShadow = false
        end
    end
    if rootInst:IsA("BasePart") then
        rootInst.Anchored = true
        rootInst.CanCollide = false
        rootInst.CanTouch = false
        rootInst.CanQuery = false
        rootInst.CastShadow = false
    end
    for _, d in ipairs(toRemove) do
        pcall(function() d:Destroy() end)
    end
end

local function cloneSinglePart(src)
    local ok, c = pcall(function() return src:Clone() end)
    if not ok or not c or not c:IsA("BasePart") then return nil end
    c.Anchored = true
    c.CanCollide = false
    c.CanTouch = false
    c.CanQuery = false
    c.CastShadow = false
    for _, ch in ipairs(c:GetChildren()) do
        if STRIP_CLASSES[ch.ClassName] then
            pcall(function() ch:Destroy() end)
        end
    end
    return c
end

-- ==============================================================================
-- WAYPOINT API (Click-to-Navigate)
-- ==============================================================================
function Map3D.SetWaypoint(wx, wz, label)
    State.Waypoint = {
        x = wx,
        z = wz,
        setAt = os.clock(),
        name = label or "Destino",
    }
    State.RouteAt = 0
    if State.WpCancelBtn then State.WpCancelBtn.Visible = true end
    if State.WpGoBtn then State.WpGoBtn.Visible = true end
    local Polar = getgenv().Polar
    if Polar and type(Polar.Notify) == "function" then
        local live = Map3D.ReadLiveBoatState()
        local d = math.sqrt((wx - live.pos.X)^2 + (wz - live.pos.Z)^2)
        Polar.Notify("Mapa 3D", string.format("Destino marcado a %s (%s)", fmtMeters(d), cardinalDir(wx - live.pos.X, wz - live.pos.Z)), 3)
    end
end

function Map3D.ClearWaypoint(arrived)
    local had = State.Waypoint ~= nil
    State.Waypoint = nil
    State.RouteAt = 0
    if State.WpCancelBtn then State.WpCancelBtn.Visible = false end
    if State.WpGoBtn then State.WpGoBtn.Visible = false end
    if State.WpBanner then State.WpBanner.Visible = false end
    if arrived and had then
        local Polar = getgenv().Polar
        if Polar and type(Polar.Notify) == "function" then
            Polar.Notify("Mapa 3D", "Llegaste a tu destino marcado.", 4)
        end
    end
end

function Map3D.GetWaypoint()
    return State.Waypoint
end

-- ==============================================================================
-- REAL-TIME GAME BOAT TELEMETRY & MODEL CLONERS
-- ==============================================================================
function Map3D.ReadLiveBoatState()
    local bc = getBoatController()
    local char = LocalPlayer and LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local boatsF = workspace:FindFirstChild("Boats")

    local boat = nil
    if bc and type(bc.getDrivenBoat) == "function" then
        local ok, b = pcall(bc.getDrivenBoat)
        if ok and typeof(b) == "Instance" then boat = b end
    end
    if not boat and hum and hum.SeatPart and boatsF then
        local m = hum.SeatPart:FindFirstAncestorOfClass("Model")
        while m and m.Parent ~= boatsF do m = m.Parent and m.Parent:FindFirstAncestorOfClass("Model") end
        if m and m.Parent == boatsF then boat = m end
    end

    local sailing, params = nil, nil
    if bc then
        if type(bc.getSailing) == "function" then
            local ok, s, p = pcall(bc.getSailing)
            if ok and type(s) == "table" then sailing = s; params = p end
        end
        if not sailing and type(bc.getAboard) == "function" then
            local ok, a, p = pcall(bc.getAboard)
            if ok and type(a) == "table" then sailing = a; params = p end
        end
    end
    if not params and boat then
        local bp = getBoatParams()
        if bp and type(bp.read) == "function" then
            local ok, p = pcall(bp.read, boat)
            if ok and type(p) == "table" then params = p end
        end
    end

    local pose = nil
    if boat and bc and type(bc.getDrawnPose) == "function" then
        local ok, cf = pcall(bc.getDrawnPose, boat)
        if ok and typeof(cf) == "CFrame" then pose = cf end
    end
    if not pose and boat then
        local ok, cf = pcall(function() return boat:GetPivot() end)
        if ok and typeof(cf) == "CFrame" then pose = cf end
    end
    if not pose and hrp then pose = hrp.CFrame end

    local velVec = Vector3.zero
    if boat and bc and type(bc.getVelocity) == "function" then
        local ok, v = pcall(bc.getVelocity, boat)
        if ok and typeof(v) == "Vector3" then velVec = v end
    elseif boat and boat.PrimaryPart then
        velVec = boat.PrimaryPart.AssemblyLinearVelocity
    elseif hrp then
        velVec = hrp.AssemblyLinearVelocity
    end

    local speed = math.sqrt(velVec.X * velVec.X + velVec.Z * velVec.Z)
    if sailing and type(sailing.speed) == "number" and math.abs(sailing.speed) > speed then
        speed = math.abs(sailing.speed)
    end

    local maxSpeed = 0
    if boat and bc and type(bc.getMaxSpeed) == "function" then
        local ok, ms = pcall(bc.getMaxSpeed, boat)
        if ok and type(ms) == "number" then maxSpeed = ms end
    end

    local windVec = Vector3.zero
    local bw = getBoatsWorld()
    if bw and pose and type(bw.wind) == "function" then
        local ok, wx, wz = pcall(bw.wind, pose.Position.X, pose.Position.Z, workspace:GetServerTimeNow() * 60)
        if ok and type(wx) == "number" and type(wz) == "number" then
            windVec = Vector3.new(wx, 0, wz)
        elseif ok and typeof(wx) == "Vector3" then
            windVec = wx
        end
    end

    local width, length, height = 39, 108, 120
    local turnRadius = 110
    if params and typeof(params.modelSize) == "Vector3" then
        local ms = params.modelSize
        local fo = typeof(params.frontOffset) == "Vector3" and params.frontOffset or Vector3.zero
        local bo = typeof(params.backOffset) == "Vector3" and params.backOffset or Vector3.zero
        width = math.clamp(ms.X * math.min(math.clamp(1 - fo.X, 0.2, 1.2), math.clamp(1 - bo.X, 0.2, 1.2)), 12, 140)
        length = math.clamp((ms.Z * 0.5) * (math.clamp(1 - fo.Z, 0.2, 1.3) + math.clamp(1 - bo.Z * 0.75, 0.2, 1.3)), 24, 380)
        height = math.clamp(ms.Y, 20, 260)
        if tonumber(params.turnRadius) and tonumber(params.turnRadius) > 0 then
            turnRadius = tonumber(params.turnRadius)
        end
    end

    local cruise = (sailing and tonumber(sailing.cruise)) or 0
    local cruisePct = math.floor(20 * cruise * cruise * (3 - cruise * 2) + 0.5)

    return {
        boat = boat,
        pose = pose,
        pos = pose and pose.Position or Vector3.zero,
        vel = velVec,
        speed = speed,
        steer = (sailing and tonumber(sailing.steer)) or 0,
        maxSpeed = maxSpeed,
        wind = windVec,
        windBoost = (sailing and tonumber(sailing.windBoost)) or 0,
        cruisePct = cruisePct,
        fuel = (sailing and tonumber(sailing.fuel)) or nil,
        lift = (sailing and tonumber(sailing.lift)) or 0,
        mode = (sailing and tostring(sailing.mode or "Active")) or "Idle",
        profile = {
            width = width,
            halfWidth = width * 0.5,
            length = length,
            halfLength = length * 0.5,
            height = height,
            turnRadius = turnRadius,
        },
        params = params,
    }
end

local function normalizeClonedModel(clone, srcPivot)
    stripCloneForViewport(clone)
    for _, d in ipairs(clone:GetDescendants()) do
        if d:IsA("BasePart") then
            if d.Transparency >= 0.99 then
                d:Destroy()
            else
                d.CFrame = srcPivot:ToObjectSpace(d.CFrame)
            end
        end
    end
    clone.PrimaryPart = nil
    clone.WorldPivot = CFrame.new()
end

local function ensureOwnBoatClone(boat, wm)
    if not boat or not boat.Parent then
        if State.OwnBoatClone then pcall(function() State.OwnBoatClone:Destroy() end) end
        State.OwnBoatClone, State.OwnBoatSrc = nil, nil
        return nil
    end
    if State.OwnBoatSrc == boat and State.OwnBoatClone and State.OwnBoatClone.Parent == wm then
        return State.OwnBoatClone
    end
    if State.OwnBoatClone then pcall(function() State.OwnBoatClone:Destroy() end) end
    local ok, clone = pcall(function() return boat:Clone() end)
    if not ok or not clone then return nil end
    clone.Name = "OwnBoatDigitalTwin"
    local okP, sp = pcall(function() return boat:GetPivot() end)
    if okP and typeof(sp) == "CFrame" then normalizeClonedModel(clone, sp) else stripCloneForViewport(clone) end
    clone.Parent = wm
    State.OwnBoatSrc, State.OwnBoatClone = boat, clone
    return clone
end

local function showPart(p, wm)
    if p and p.Parent ~= wm then
        p.Parent = wm
    end
end

local function hidePart(p)
    if p and p.Parent ~= nil then
        p.Parent = nil
        if State.PoolMeta then State.PoolMeta[p] = nil end
    end
end

local function pivotModelIfChanged(model, targetCF)
    if not model then return end
    local meta = State.ModelPivotMeta
    local prev = meta[model]
    if prev then
        local dp = prev.Position - targetCF.Position
        if (dp.X * dp.X + dp.Y * dp.Y + dp.Z * dp.Z) < 0.0064
            and prev.LookVector:Dot(targetCF.LookVector) > 0.9998
            and prev.UpVector:Dot(targetCF.UpVector) > 0.9998 then
            return
        end
    end
    meta[model] = targetCF
    model:PivotTo(targetCF)
end

local function updateModelPool(srcList, poolMap, cap, ox, oy, oz, wm, prefix)
    local seen = {}
    for i = 1, math.min(cap, #srcList) do
        local item = srcList[i]
        local src = item.model
        seen[src] = true
        local cl = poolMap[src]
        if not cl or not cl.Parent then
            local okC, c = pcall(function() return src:Clone() end)
            if okC and c then
                c.Name = prefix .. src.Name
                normalizeClonedModel(c, item.pv)
                c.Parent = wm
                poolMap[src] = c
                cl = c
            end
        end
        if cl then
            local pv = item.pv
            pivotModelIfChanged(cl, CFrame.new(pv.Position.X - ox, pv.Position.Y - oy, pv.Position.Z - oz) * pv.Rotation)
        end
    end
    for src, cl in pairs(poolMap) do
        if not seen[src] or not src.Parent then
            pcall(function() cl:Destroy() end)
            poolMap[src] = nil
        end
    end
end

-- ==============================================================================
-- REAL 3D WORLD CLONER (Workspace.Map buildings, cliffs, arches, trees, docks!)
-- ==============================================================================
local worldOverlapParams = OverlapParams.new()
worldOverlapParams.FilterType = Enum.RaycastFilterType.Include

local function shouldCloneWorldPart(p, rf)
    if not p or not p:IsA("BasePart") or p.Transparency >= 0.96 then return false end
    if rf and p:IsDescendantOf(rf) then return false end
    local sz = p.Size
    local maxDim = math.max(sz.X, sz.Y, sz.Z)
    if maxDim < 18 then return false end
    -- Skip huge invisible trigger zones or sky domes
    if maxDim > 2600 then return false end
    local ln = string.lower(p.Name)
    if ln == "waterwalkfloor" or ln == "ocean" or ln == "seaplane" or ln:find("hitbox", 1, true) then
        return false
    end
    local par = p.Parent
    if par and SKIP_PARENT_NAMES[par.Name] then return false end
    local gp = par and par.Parent
    if gp and SKIP_PARENT_NAMES[gp.Name] then return false end
    -- Filter very high floating clouds or very deep seabed
    if (p.Position.Y - sz.Y * 0.5) > 520 or (p.Position.Y + sz.Y * 0.5) < -30 then
        return false
    end
    return true
end

local MAP_CELL = 250
local function packMapCell(ix, iz)
    return (ix + 1024) * 2048 + (iz + 1024)
end

-- Reusable scratch tables (reduces per-frame Lua GC churn!)
local scratchYs = {}
local scratchPList = {}
local scratchSeenChars = {}
local scratchBeacons = {}
local scratchBoats = {}
local scratchCreatures = {}
local scratchActiveWorld = {}
local scratchActiveRock = {}
local scratchKeptRocks = {}
local scratchSeenMap = {}
local scratchWorldCands = {}
local scratchRockCands = {}

local function insertMapPart(p, rf)
    if not shouldCloneWorldPart(p, rf) then return end
    local oldKey = State.MapPartCell[p]
    local pos = p.Position
    local key = packMapCell(math.floor(pos.X / MAP_CELL), math.floor(pos.Z / MAP_CELL))
    if oldKey == key then return end
    if oldKey then
        local ob = State.MapGrid[oldKey]
        if ob then ob[p] = nil end
    end
    local bucket = State.MapGrid[key]
    if not bucket then
        bucket = {}
        State.MapGrid[key] = bucket
    end
    bucket[p] = true
    State.MapPartCell[p] = key
end

local function removeMapPart(p)
    local oldKey = State.MapPartCell[p]
    if not oldKey then return end
    local ob = State.MapGrid[oldKey]
    if ob then ob[p] = nil end
    State.MapPartCell[p] = nil
end

local function ensureMapIndex(mapF, rf)
    if State.WatchedMapFolder == mapF and (State.MapIndexReady or State.MapIndexBuilding) then return end
    for _, c in ipairs(State.MapConns) do pcall(function() c:Disconnect() end) end
    table.clear(State.MapConns)
    table.clear(State.MapGrid)
    table.clear(State.MapPartCell)
    State.WatchedMapFolder = mapF
    State.MapIndexReady = false
    if not mapF then return end
    State.MapIndexBuilding = true

    local function bindFolder(folder)
        if not folder then return end
        table.insert(State.MapConns, folder.DescendantAdded:Connect(function(inst)
            if inst:IsA("BasePart") then insertMapPart(inst, rf) end
        end))
        table.insert(State.MapConns, folder.DescendantRemoving:Connect(function(inst)
            if State.MapPartCell[inst] then removeMapPart(inst) end
        end))
    end
    bindFolder(mapF)
    local seF = workspace:FindFirstChild("SeaEvents")
    if seF then bindFolder(seF) end

    task.spawn(function()
        local list = mapF:GetDescendants()
        if seF then
            local sl = seF:GetDescendants()
            for i = 1, #sl do list[#list + 1] = sl[i] end
        end
        local n = #list
        for i = 1, n do
            if not State.Alive or State.WatchedMapFolder ~= mapF then break end
            local inst = list[i]
            if inst:IsA("BasePart") and inst.Parent then
                insertMapPart(inst, rf)
            end
            if (i % 450) == 0 then task.wait() end
        end
        if State.Alive and State.WatchedMapFolder == mapF then
            State.MapIndexReady = true
            State.LastWorldScanAt = 0
        end
        State.MapIndexBuilding = false
    end)
end

local function queryMapGridBox(minX, maxX, minZ, maxZ, ox, oz, seen, cands)
    local grid = State.MapGrid
    local ix0, ix1 = math.floor(minX / MAP_CELL), math.floor(maxX / MAP_CELL)
    local iz0, iz1 = math.floor(minZ / MAP_CELL), math.floor(maxZ / MAP_CELL)
    for ix = ix0, ix1 do
        for iz = iz0, iz1 do
            local bucket = grid[packMapCell(ix, iz)]
            if bucket then
                for p in pairs(bucket) do
                    if not p.Parent then
                        bucket[p] = nil
                        State.MapPartCell[p] = nil
                    elseif not seen[p] then
                        seen[p] = true
                        local pos = p.Position
                        local dx, dz = pos.X - ox, pos.Z - oz
                        local d2 = dx * dx + dz * dz
                        local sz = p.Size
                        local md = sz.X
                        if sz.Y > md then md = sz.Y end
                        if sz.Z > md then md = sz.Z end
                        local imp = math.sqrt(d2) - math.min(md * 0.85, 420)
                        cands[#cands + 1] = { part = p, score = imp, d2 = d2 }
                    end
                end
            end
        end
    end
end

local function updateRealWorldClones(ox, oy, oz, camLook, wm, ax, az, anchorGen)
    if not State.Layers.world then
        for _, cl in pairs(State.RealWorldClones) do
            if cl.Parent ~= nil then
                cl.Parent = nil
                State.CloneMeta[cl] = nil
            end
        end
        State.RealWorldShown = 0
        return
    end

    local now = os.clock()
    local mapF = workspace:FindFirstChild("Map")
    local rf = getRockFolder()
    if not mapF then return end
    ensureMapIndex(mapF, rf)

    local clx, clz = 0, -1
    if camLook then
        local m = math.sqrt(camLook.X * camLook.X + camLook.Z * camLook.Z)
        if m > 0.01 then clx, clz = camLook.X / m, camLook.Z / m end
    end
    local moved = (ox - State.LastWorldScanX)^2 + (oz - State.LastWorldScanZ)^2
    local lookDot = clx * State.LastWorldScanLookX + clz * State.LastWorldScanLookZ
    local needScan = (#State.WorldCands == 0)
        or (now - State.LastWorldScanAt) >= (State.MapIndexReady and 2.0 or 0.2)
        or ((now - State.LastWorldScanAt) >= WORLD_SCAN_INTERVAL and (moved >= 24 * 24 or lookDot < 0.992))

    if needScan then
        State.LastWorldScanAt = now
        State.LastWorldScanX, State.LastWorldScanZ = ox, oz
        State.LastWorldScanLookX, State.LastWorldScanLookZ = clx, clz

        table.clear(scratchSeenMap)
        table.clear(scratchWorldCands)

        -- 1. Immediate 360 around boat (spatial hash, ~0.2ms instead of 18.6ms GetPartBoundsInRadius!)
        queryMapGridBox(ox - 1350, ox + 1350, oz - 1350, oz + 1350, ox, oz, scratchSeenMap, scratchWorldCands)

        -- 2. Forward FOV corridor box out to 2,800 st (~0.08ms instead of 4.5ms GetPartBoundsInBox!)
        local fx, fz = clx, clz
        local cx, cz = ox + fx * 1450, oz + fz * 1450
        local halfSpan = math.abs(fx) * 1100 + math.abs(fz) * 950
        local halfSpanZ = math.abs(fz) * 1100 + math.abs(fx) * 950
        queryMapGridBox(cx - halfSpan, cx + halfSpan, cz - halfSpanZ, cz + halfSpanZ, ox, oz, scratchSeenMap, scratchWorldCands)

        table.sort(scratchWorldCands, function(a, b) return a.score < b.score end)
        State.WorldCands = scratchWorldCands
    end

    local cands = State.WorldCands
    table.clear(scratchActiveWorld)
    local activeSet = scratchActiveWorld
    local cloneMeta = State.CloneMeta
    local cloned = 0
    local shown = 0
    for i = 1, math.min(REAL_WORLD_CAP, #cands) do
        local src = cands[i].part
        if src.Parent then
            activeSet[src] = true
            local cl = State.RealWorldClones[src]
            if not cl then
                if cloned < CLONES_PER_TICK then
                    cloned = cloned + 1
                    local c = cloneSinglePart(src)
                    if c then
                        State.RealWorldClones[src] = c
                        State.RealWorldCount = State.RealWorldCount + 1
                        cl = c
                        cloneMeta[c] = nil
                    end
                end
            end
            if cl then
                shown = shown + 1
                showPart(cl, wm)
                local scf = src.CFrame
                local meta = cloneMeta[cl]
                if not meta or meta.gen ~= anchorGen or meta.cf ~= scf then
                    cl.CFrame = CFrame.new(scf.Position.X - ax, scf.Position.Y - oy, scf.Position.Z - az) * scf.Rotation
                    cloneMeta[cl] = { gen = anchorGen, cf = scf }
                end
            end
        end
    end

    for src, cl in pairs(State.RealWorldClones) do
        if not src.Parent then
            pcall(function() cl:Destroy() end)
            State.RealWorldClones[src] = nil
            cloneMeta[cl] = nil
            State.RealWorldCount = math.max(State.RealWorldCount - 1, 0)
        elseif not activeSet[src] then
            if (src.Position.X - ox)^2 + (src.Position.Z - oz)^2 > 3400^2 then
                pcall(function() cl:Destroy() end)
                State.RealWorldClones[src] = nil
                cloneMeta[cl] = nil
                State.RealWorldCount = math.max(State.RealWorldCount - 1, 0)
            elseif cl.Parent ~= nil then
                cl.Parent = nil
                cloneMeta[cl] = nil
            end
        end
    end
    State.RealWorldShown = shown
end

-- Real 3D rock meshes (Workspace.Map.SeaScenery.Rocks) - incremental event cache (zero per-frame GetDescendants!)
local function attachRockWatcher()
    local rf = getRockFolder()
    if rf == State.WatchedRockFolder then return rf end
    for _, c in ipairs(State.RockConns) do pcall(function() c:Disconnect() end) end
    table.clear(State.RockConns)
    table.clear(State.RockParts)
    table.clear(State.RockPartSet)
    table.clear(State.RockCands)
    State.RockDirty = true
    State.WatchedRockFolder = rf
    if rf then
        for _, d in ipairs(rf:GetDescendants()) do
            if d:IsA("BasePart") then
                State.RockParts[#State.RockParts + 1] = d
                State.RockPartSet[d] = true
            end
        end
        table.insert(State.RockConns, rf.DescendantAdded:Connect(function(inst)
            if inst:IsA("BasePart") and not State.RockPartSet[inst] then
                State.RockPartSet[inst] = true
                State.RockParts[#State.RockParts + 1] = inst
                State.RockDirty = true
            end
        end))
        table.insert(State.RockConns, rf.DescendantRemoving:Connect(function(inst)
            if State.RockPartSet[inst] then
                State.RockPartSet[inst] = nil
                State.RockDirty = true
            end
            local cl = State.RealRockClones[inst]
            if cl then
                pcall(function() cl:Destroy() end)
                State.RealRockClones[inst] = nil
                State.CloneMeta[cl] = nil
                State.RealRockCount = math.max(State.RealRockCount - 1, 0)
            end
        end))
    end
    return rf
end

local function updateRealRockClones(ox, oy, oz, wm, ax, az, anchorGen)
    if not State.Layers.rocks then
        for _, cl in pairs(State.RealRockClones) do
            if cl.Parent ~= nil then
                cl.Parent = nil
                State.CloneMeta[cl] = nil
            end
        end
        State.RealRockShown = 0
        table.clear(scratchKeptRocks)
        return scratchKeptRocks
    end
    local rf = attachRockWatcher()
    if not rf then
        State.RealRockShown = 0
        table.clear(scratchKeptRocks)
        return scratchKeptRocks
    end

    local now = os.clock()
    local moved2 = (ox - State.LastRockSortX)^2 + (oz - State.LastRockSortZ)^2
    if State.RockDirty or moved2 >= 32 * 32 or (now - State.LastRockSortAt) >= 0.5 then
        State.RockDirty = false
        State.LastRockSortAt = now
        State.LastRockSortX, State.LastRockSortZ = ox, oz
        local parts = State.RockParts
        local alive = {}
        table.clear(scratchRockCands)
        for i = 1, #parts do
            local d = parts[i]
            if d.Parent and State.RockPartSet[d] then
                alive[#alive + 1] = d
                if d.Transparency < 0.95 then
                    local p = d.Position
                    local dx, dz = p.X - ox, p.Z - oz
                    local d2 = dx * dx + dz * dz
                    if d2 <= 3000 * 3000 then
                        scratchRockCands[#scratchRockCands + 1] = { part = d, d2 = d2, x = p.X, z = p.Z, r = math.max(d.Size.X, d.Size.Z) * 0.5 }
                    end
                end
            end
        end
        State.RockParts = alive
        table.sort(scratchRockCands, function(a, b) return a.d2 < b.d2 end)
        State.RockCands = scratchRockCands
    end

    local cands = State.RockCands
    local cloneMeta = State.CloneMeta
    table.clear(scratchActiveRock)
    table.clear(scratchKeptRocks)
    local activeSet, kept, cloned, shown = scratchActiveRock, scratchKeptRocks, 0, 0
    for i = 1, math.min(REAL_ROCK_CAP, #cands) do
        local item = cands[i]
        local src = item.part
        if src.Parent then
            activeSet[src] = true
            kept[#kept + 1] = item
            local cl = State.RealRockClones[src]
            if not cl then
                if cloned < CLONES_PER_TICK then
                    cloned = cloned + 1
                    local c = cloneSinglePart(src)
                    if c then
                        State.RealRockClones[src] = c
                        State.RealRockCount = State.RealRockCount + 1
                        cl = c
                        cloneMeta[c] = nil
                    end
                end
            end
            if cl then
                shown = shown + 1
                showPart(cl, wm)
                local scf = src.CFrame
                local meta = cloneMeta[cl]
                if not meta or meta.gen ~= anchorGen or meta.cf ~= scf then
                    cl.CFrame = CFrame.new(scf.Position.X - ax, scf.Position.Y - oy, scf.Position.Z - az) * scf.Rotation
                    cloneMeta[cl] = { gen = anchorGen, cf = scf }
                end
            end
        end
    end
    for src, cl in pairs(State.RealRockClones) do
        if not src.Parent then
            pcall(function() cl:Destroy() end)
            State.RealRockClones[src] = nil
            cloneMeta[cl] = nil
            State.RealRockCount = math.max(State.RealRockCount - 1, 0)
        elseif not activeSet[src] then
            if (src.Position.X - ox)^2 + (src.Position.Z - oz)^2 > 4200^2 then
                pcall(function() cl:Destroy() end)
                State.RealRockClones[src] = nil
                cloneMeta[cl] = nil
                State.RealRockCount = math.max(State.RealRockCount - 1, 0)
            elseif cl.Parent ~= nil then
                cl.Parent = nil
                cloneMeta[cl] = nil
            end
        end
    end
    State.RealRockShown = shown
    return kept
end

-- ==============================================================================
-- DECODED SeaChart.Land BITMAP
-- ==============================================================================
local function ensureLandSpans()
    if State.LandSpans ~= nil then return State.LandSpans end
    local scl = getSeaChartLand()
    if not scl or type(scl.ROWS) ~= "string" then State.LandSpans = {}; return State.LandSpans end
    local spans = {}
    local cell, baseX, baseZ, first = scl.CELL or 52, scl.X or -18252, scl.Z or -15340, scl.FIRST or 0
    local rows = string.split(scl.ROWS, "\n")
    for r = 1, #rows do
        local line = rows[r]
        if #line > 0 then
            local wz = baseZ + (first + r - 1) * cell
            for a, b in string.gmatch(line, "(%d+)%-(%d+)") do
                local c0, c1 = tonumber(a), tonumber(b)
                if c0 and c1 and c1 >= c0 then
                    spans[#spans + 1] = { x = baseX + (c0 + c1) * 0.5 * cell, z = wz, w = (c1 - c0 + 1) * cell, d = cell }
                end
            end
        end
    end
    State.LandSpans = spans
    return spans
end

-- ==============================================================================
-- LIVE CONFIG SYNC (mirrors Polar Hub Sea Event -> Barco y Piloto 1:1)
-- ==============================================================================
function Map3D.GetSyncedConfig()
    local se = getgenv().PolarSeaEvents
    local c = (se and type(se.Config) == "table") and se.Config or nil
    local master = (not c) or (c.AvoidHazards ~= false)
    local hunting = (c ~= nil) and (c.AutoHuntEvents == true) or false
    local huntEnemyShips = (c ~= nil) and (c.HuntEnemyShips == true) or false
    local huntTerrorshark = (c ~= nil) and (c.HuntTerrorshark == true) or false
    local huntSeaBeast = (c ~= nil) and (c.HuntSeaBeast == true) or false
    local huntSharks = (c ~= nil) and (c.HuntSharksPiranhas == true) or false
    local huntFishCrew = (c ~= nil) and (c.HuntFishCrew == true) or false
    local huntGravelhead = (c ~= nil) and (c.HuntKingGravelhead == true) or false
    local huntLeviathan = (c ~= nil) and (c.HuntLeviathan == true) or false
    local cfg = {
        avoidHazards = master,
        hunting = hunting,
        avoidRocks = (not c) or (c.NavAvoidRocks ~= false),
        avoidIsles = (not c) or (c.NavAvoidIsles ~= false),
        avoidWaves = (not c) or (c.NavAvoidWaves ~= false),
        avoidFalls = (not c) or (c.NavAvoidFalls ~= false),
        -- Player / non-NPC boats remain independent of HuntEnemyShips
        avoidShips = (not c) or (c.NavAvoidShips ~= false),
        -- Granular sea threats synced 1:1 with AutoHuntEvents + Hunt* (never dodge what you hunt!)
        avoidEnemyShips = ((not c) or (c.NavAvoidEnemyShips ~= false)) and not (hunting and huntEnemyShips),
        avoidTerrorshark = ((not c) or (c.NavAvoidTerrorshark ~= false)) and not (hunting and huntTerrorshark),
        avoidSeaBeast = ((not c) or (c.NavAvoidSeaBeast ~= false)) and not (hunting and huntSeaBeast),
        avoidSharksPiranhas = ((not c) or (c.NavAvoidSharksPiranhas ~= false)) and not (hunting and huntSharks),
        avoidFishCrew = ((not c) or (c.NavAvoidFishCrew ~= false)) and not (hunting and huntFishCrew),
        avoidKingGravelhead = ((not c) or (c.NavAvoidKingGravelhead ~= false)) and not (hunting and huntGravelhead),
        avoidLeviathan = ((not c) or (c.NavAvoidLeviathan ~= false)) and not (hunting and huntLeviathan),
        huntSuppress = {
            EN = hunting and huntEnemyShips,
            TS = hunting and huntTerrorshark,
            SB = hunting and huntSeaBeast,
            SH = hunting and huntSharks,
            FC = hunting and huntFishCrew,
            KG = hunting and huntGravelhead,
            LV = hunting and huntLeviathan,
        },
        flightDodge = (not c) or (c.NavFlightDodge ~= false),
        autoReverse = (not c) or (c.NavAutoReverse ~= false),
        useAStar = (not c) or (c.Map3DUseAStar ~= false),
        camScan = (not c) or (c.Map3DCamScan ~= false),
        cruiseSmooth = (not c) or (c.CruiseSmoothSteer ~= false),
        autoBoost = (c ~= nil) and (c.AutoBoost == true) or false,
        boostMode = (c and tostring(c.BoostMode or "Anti-Glide (Optimo)")) or "Anti-Glide (Optimo)",
        boostMaxLift = (c and tonumber(c.BoostMaxLift)) or 14,
        headingMode = (c and tostring(c.HeadingMode or "Auto Danger Zone")) or "Auto Danger Zone",
        targetDanger = math.clamp(math.floor(((c and tonumber(c.TargetDanger)) or 5) + 0.5), 1, 6),
        navMargin = math.clamp((c and tonumber(c.NavMargin)) or 24, 6, 90),
        walkOnWater = (c ~= nil) and (c.WalkOnWater == true) or false,
        autoSail = (c ~= nil) and (c.AutoSail == true) or false,
        linked = (c ~= nil),
    }
    State.SyncCfgCache = cfg
    return cfg
end

local function computeCfgSig(cfg, goalKey)
    return string.format(
        "%s|%d|%s|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d|%.0f",
        goalKey or "dir",
        cfg.targetDanger or 5,
        cfg.headingMode or "Auto",
        cfg.avoidHazards and 1 or 0,
        cfg.avoidRocks and 1 or 0,
        cfg.avoidIsles and 1 or 0,
        cfg.avoidWaves and 1 or 0,
        cfg.avoidFalls and 1 or 0,
        cfg.avoidShips and 1 or 0,
        cfg.avoidEnemyShips and 1 or 0,
        cfg.avoidTerrorshark and 1 or 0,
        cfg.avoidSeaBeast and 1 or 0,
        cfg.avoidSharksPiranhas and 1 or 0,
        cfg.avoidFishCrew and 1 or 0,
        cfg.avoidKingGravelhead and 1 or 0,
        cfg.avoidLeviathan and 1 or 0,
        cfg.useAStar and 1 or 0,
        cfg.camScan and 1 or 0,
        cfg.navMargin or 24
    )
end

function Map3D.InvalidateRoute(reason)
    State.RouteAt = 0
    State.RouteCommittedUntil = 0
    State.CommittedSide = 0
    State.CommittedGap = nil
    State.LastCfgSig = ""
    State.RouteHoldReason = reason or "Reset"
    State.SnapshotCache.at = 0
end

local function computeDangerRingTarget(target)
    -- Cuts: 0, 80, 160, 240, 300, 400, 500, 600
    if target >= 6 then return 500, 592, 600 end
    local bands = {
        [1] = { 80, 120, 160 },
        [2] = { 160, 200, 240 },
        [3] = { 240, 270, 300 },
        [4] = { 300, 350, 400 },
        [5] = { 400, 450, 500 },
    }
    local b = bands[target] or bands[5]
    return b[1], b[2], b[3]
end

local function buildDangerCtx(px, pz, cfg, snap)
    if cfg.headingMode ~= "Auto Danger Zone" or State.Waypoint ~= nil then
        return nil
    end
    local sw = getSeaWaves()
    if not sw or type(sw.getDanger) ~= "function" then return nil end
    local okD, rd = pcall(sw.getDanger, px, pz)
    local curD = (okD and type(rd) == "number" and rd == rd) and (rd * 600) or 0
    local lo, mid, hi = computeDangerRingTarget(cfg.targetDanger)
    return {
        sw = sw,
        seaMap = snap and snap.seaMap or getSeaMap(),
        target = cfg.targetDanger,
        curD = curD,
        lo = lo,
        mid = mid,
        hi = hi,
    }
end

local function previewHeadingVector(pos, cfg)
    if State.Waypoint then
        local dx, dz = State.Waypoint.x - pos.X, State.Waypoint.z - pos.Z
        local d = math.sqrt(dx * dx + dz * dz)
        if d > 1 then return dx / d, dz / d end
    end
    local mode = cfg.headingMode
    if mode == "Norte (-Z)" then return 0, -1 end
    if mode == "Sur (+Z)" then return 0, 1 end
    if mode == "Este (+X)" then return 1, 0 end
    if mode == "Oeste (-X)" then return -1, 0 end
    if mode == "Patrullar Circulo" then
        local se = getgenv().PolarSeaEvents
        local ang = (se and se.State and tonumber(se.State.PatrolAngle)) or 0
        return math.cos(ang), math.sin(ang)
    end
    -- Auto Danger Zone: smooth read-only call matching SeaEvents.Hazards.DesiredHeadingVector
    local se = getgenv().PolarSeaEvents
    if se and se.Hazards and type(se.Hazards.DesiredHeadingVector) == "function" then
        local ok, hx, hz = pcall(se.Hazards.DesiredHeadingVector, pos)
        if ok and type(hx) == "number" and type(hz) == "number" then
            local m = math.sqrt(hx * hx + hz * hz)
            if m > 0.001 then return hx / m, hz / m end
        end
    end
    local d0 = math.sqrt(pos.X * pos.X + pos.Z * pos.Z)
    if d0 > 1 then return pos.X / d0, pos.Z / d0 end
    return 0, -1
end

-- ==============================================================================
-- UNIFIED 460m SNAPSHOT & EXACT Layout.push COLLISION
-- ==============================================================================
function Map3D.BuildSnapshot(pos, radius, cfg)
    cfg = cfg or Map3D.GetSyncedConfig()
    radius = radius or HORIZON_RADIUS
    local px, pz = pos.X, pos.Z
    local snap = {
        reefs = {}, footprints = {}, isles = {},
        twisters = {}, vortices = {}, waves = {}, ships = {}, threats = {},
        seaMap = getSeaMap(), toShore = nil,
    }
    if cfg.avoidRocks then
        local lay = getLayout()
        if lay and type(lay.reefsIn) == "function" then
            local buf = State.ReefBuffer
            table.clear(buf)
            if pcall(lay.reefsIn, px - radius, pz - radius, px + radius, pz + radius, buf) then
                for i = 1, #buf do snap.reefs[i] = buf[i] end
            end
        end
        local sf = getSeaFormations()
        if sf and type(sf.footprintsIn) == "function" then
            local buf = State.FpBuffer
            table.clear(buf)
            if pcall(sf.footprintsIn, px - radius, pz - radius, px + radius, pz + radius, buf) then
                for i = 1, #buf do
                    local fp = buf[i]
                    if type(fp) == "table" and fp.x and fp.z and fp.halfX and fp.halfZ and fp.lx and fp.lz then
                        local cleared = false
                        if type(sf.isCleared) == "function" and fp.group then
                            local okC, isC = pcall(sf.isCleared, fp.group)
                            cleared = okC and isC == true
                        end
                        if not cleared then snap.footprints[#snap.footprints + 1] = fp end
                    end
                end
            end
        end
    end
    if snap.seaMap and type(snap.seaMap.toShore) == "function" then
        local okT, ts = pcall(snap.seaMap.toShore, px, pz)
        if okT and type(ts) == "number" and ts == ts then snap.toShore = ts end
    end
    if cfg.avoidIsles then
        local sci = getSeaChartIsles()
        if sci and type(sci.get) == "function" then
            pcall(function()
                for _, isle in ipairs(sci.get(px, pz, radius)) do
                    snap.isles[#snap.isles + 1] = { x = isle.x, z = isle.z, r = math.max(isle.width or 180, isle.depth or 180) * 0.5 }
                end
            end)
        end
    end
    if cfg.avoidWaves then
        local sw = getSeaWaves()
        if sw then
            local nowS = workspace:GetServerTimeNow()
            if sw.Twisters and type(sw.Twisters.getTwisters) == "function" then
                pcall(function()
                    for _, tw in ipairs(sw.Twisters.getTwisters()) do
                        if sw.Twisters.isActive(tw, nowS) then
                            local tx, tz = sw.Twisters.position(tw, nowS)
                            if tx and tz then snap.twisters[#snap.twisters + 1] = { x = tx, z = tz, r = tw.radius or 140, ref = tw } end
                        end
                    end
                end)
            end
            if sw.Vortices and type(sw.Vortices.getVortices) == "function" then
                pcall(function()
                    for _, v in ipairs(sw.Vortices.getVortices()) do
                        if sw.Vortices.isActive(v, nowS) then
                            snap.vortices[#snap.vortices + 1] = { x = v.x, z = v.z, r = v.radius or 220 }
                        end
                    end
                end)
            end
            if sw.RogueWaves and type(sw.RogueWaves.getWaves) == "function" then
                pcall(function()
                    for _, w in ipairs(sw.RogueWaves.getWaves()) do
                        if sw.RogueWaves.isActive(w, nowS) then
                            local wx, wz = sw.RogueWaves.center(w, nowS)
                            if wx and wz then
                                snap.waves[#snap.waves + 1] = { x = wx, z = wz, dirX = w.dirX or 0, dirZ = w.dirZ or 1, halfLen = (w.length or 900) * 0.55, height = tonumber(w.height) or 45, ref = w }
                            end
                        end
                    end
                end)
            end
        end
    end
    local function isNpcShipModel(b)
        if b:GetAttribute("NpcShip") == true then return true end
        if b:GetAttribute("ServerSim") == true then return false end
        if b:GetAttribute("OwnerId") ~= nil or b:GetAttribute("OwnerUserId") ~= nil then return false end
        if b:FindFirstChild("Owner") or b:FindFirstChild("VehicleSeat") then return false end
        local n = b.Name
        return string.find(n, "PirateBrigade", 1, true) ~= nil
            or string.find(n, "PirateGrandBrigade", 1, true) ~= nil
            or string.find(n, "MarineBrigade", 1, true) ~= nil
            or string.find(n, "MarineGrandBrigade", 1, true) ~= nil
    end
    local function hasThreatNear(tx, tz, kind, rad)
        local r2 = rad * rad
        for i = 1, #snap.threats do
            local ex = snap.threats[i]
            if ex.kind == kind then
                local dx, dz = ex.x - tx, ex.z - tz
                if (dx * dx + dz * dz) <= r2 then return true end
            end
        end
        return false
    end
    local function trackVel(inst, pv, bcRef, nowClock)
        local vx, vz = 0, 0
        if bcRef and type(bcRef.getVelocity) == "function" then
            local okV, bv = pcall(bcRef.getVelocity, inst)
            if okV and typeof(bv) == "Vector3" then vx, vz = bv.X, bv.Z end
        end
        local trk = State.OtherBoatTrack[inst]
        if vx == 0 and vz == 0 and trk and trk.pos and (nowClock - trk.at) > 0.04 and (nowClock - trk.at) < 2.5 then
            local dt = nowClock - trk.at
            vx = (pv.X - trk.pos.X) / dt
            vz = (pv.Z - trk.pos.Z) / dt
        end
        if vx * vx + vz * vz > 220 * 220 then vx, vz = 0, 0 end
        State.OtherBoatTrack[inst] = { pos = pv, vx = vx, vz = vz, at = nowClock }
        return vx, vz
    end

    local nowClock = os.clock()
    if cfg.avoidShips or cfg.avoidEnemyShips then
        local boatsF = workspace:FindFirstChild("Boats")
        if boatsF then
            local bc = getBoatController()
            for _, b in ipairs(boatsF:GetChildren()) do
                if b:IsA("Model") then
                    local isNpc = isNpcShipModel(b)
                    if (isNpc and cfg.avoidEnemyShips) or (not isNpc and cfg.avoidShips) then
                        local okP, pv = pcall(function() return b:GetPivot().Position end)
                        if okP and pv then
                            local d = math.sqrt((pv.X - px)^2 + (pv.Z - pz)^2)
                            if d > 5 and d <= radius then
                                local vx, vz = trackVel(b, pv, bc, nowClock)
                                local rad = 46
                                local sz = b:GetAttribute("BoatModelSize")
                                if typeof(sz) == "Vector3" then
                                    rad = math.clamp(math.max(sz.X, sz.Z) * 0.52, 22, 165)
                                end
                                if isNpc then
                                    snap.threats[#snap.threats + 1] = {
                                        x = pv.X, z = pv.Z, r = rad + 55, softR = rad + 260,
                                        w = 4.0, vx = vx, vz = vz, kind = "EnemyShip", label = "Barco NPC",
                                    }
                                else
                                    snap.ships[#snap.ships + 1] = { x = pv.X, z = pv.Z, r = rad, vx = vx, vz = vz }
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    if cfg.avoidKingGravelhead then
        local sbMod = getMod("SeaBosses", function() return require(ReplicatedStorage.Modules.World.SeaBosses) end)
        if sbMod and type(sbMod.getBodies) == "function" and type(sbMod.headAt) == "function" then
            local sNow = workspace:GetServerTimeNow()
            pcall(function()
                for _, body in ipairs(sbMod.getBodies()) do
                    if body.mode ~= "Dead" then
                        local hPos, hVel = sbMod.headAt(body, sNow)
                        if hPos then
                            local d = math.sqrt((hPos.X - px)^2 + (hPos.Z - pz)^2)
                            if d <= radius then
                                local sc = (type(body.scale) == "number" and body.scale > 0) and body.scale or 1
                                local hr = 55 * sc + 65
                                local vx, vz = 0, 0
                                if typeof(hVel) == "Vector3" and (hVel.X * hVel.X + hVel.Z * hVel.Z) <= 220 * 220 then
                                    vx, vz = hVel.X, hVel.Z
                                end
                                snap.threats[#snap.threats + 1] = {
                                    x = hPos.X, z = hPos.Z, r = hr, softR = hr + 240,
                                    w = 5.4, vx = vx, vz = vz, kind = "KingGravelhead", label = "Gravelhead",
                                }
                            end
                        end
                    end
                end
            end)
        end
    end

    if cfg.avoidSeaBeast or cfg.avoidLeviathan then
        local sbF = workspace:FindFirstChild("SeaBeasts")
        if sbF then
            for _, child in ipairs(sbF:GetChildren()) do
                if child:IsA("Model") and child:GetAttribute("Act") ~= "Death" then
                    local isLevy = string.find(child.Name, "Leviathan", 1, true) ~= nil
                    if (isLevy and cfg.avoidLeviathan) or (not isLevy and cfg.avoidSeaBeast) then
                        local okP, pv = pcall(function() return child:GetPivot().Position end)
                        if okP and pv then
                            local d = math.sqrt((pv.X - px)^2 + (pv.Z - pz)^2)
                            if d <= radius then
                                snap.threats[#snap.threats + 1] = {
                                    x = pv.X, z = pv.Z,
                                    r = isLevy and 135 or 140, softR = isLevy and 320 or 360,
                                    w = isLevy and 5.6 or 4.6, vx = 0, vz = 0,
                                    kind = isLevy and "Leviathan" or "SeaBeast",
                                    label = isLevy and "Leviathan" or "Sea Beast",
                                }
                            end
                        end
                    end
                end
            end
        end
    end

    if cfg.avoidTerrorshark or cfg.avoidSharksPiranhas or cfg.avoidFishCrew then
        local enF = workspace:FindFirstChild("Enemies")
        if enF then
            for _, mob in ipairs(enF:GetChildren()) do
                if mob:IsA("Model") then
                    local nm = mob.Name
                    local kind, label, rad, softR, w = nil, nil, 0, 0, 0
                    if cfg.avoidTerrorshark and string.find(nm, "Terrorshark", 1, true) then
                        kind, label, rad, softR, w = "Terrorshark", "Terrorshark", 95, 280, 5.2
                    elseif cfg.avoidSharksPiranhas and (string.find(nm, "Piranha", 1, true) or (string.find(nm, "Shark", 1, true) and not string.find(nm, "Terrorshark", 1, true))) then
                        kind, label, rad, softR, w = "Shark", "Shark/Piranha", 58, 175, 3.2
                    elseif cfg.avoidFishCrew and string.find(nm, "Fish Crew", 1, true) then
                        kind, label, rad, softR, w = "FishCrew", "Fish Crew", 55, 165, 3.0
                    end
                    if kind then
                        local hum = mob:FindFirstChildOfClass("Humanoid")
                        if not hum or hum.Health > 0 then
                            local rootP = mob:FindFirstChild("HumanoidRootPart") or mob:FindFirstChild("Head") or mob.PrimaryPart
                            local okP, mPos = pcall(function() return (rootP and rootP:IsA("BasePart")) and rootP.Position or mob:GetPivot().Position end)
                            if okP and mPos then
                                local d = math.sqrt((mPos.X - px)^2 + (mPos.Z - pz)^2)
                                if d <= radius then
                                    local vx, vz = 0, 0
                                    if rootP and rootP:IsA("BasePart") then
                                        local v = rootP.AssemblyLinearVelocity
                                        if (v.X * v.X + v.Z * v.Z) <= 220 * 220 then vx, vz = v.X, v.Z end
                                    end
                                    snap.threats[#snap.threats + 1] = {
                                        x = mPos.X, z = mPos.Z, r = rad, softR = softR,
                                        w = w, vx = vx, vz = vz, kind = kind, label = label,
                                    }
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    if cfg.avoidTerrorshark or cfg.avoidSeaBeast or cfg.avoidSharksPiranhas then
        local impF = ReplicatedStorage:FindFirstChild("SeaImposters")
        if impF then
            for _, inst in ipairs(impF:GetChildren()) do
                local sheet = inst:GetAttribute("Sheet")
                local piv = inst:GetAttribute("Pivot")
                if type(sheet) == "string" and typeof(piv) == "CFrame" then
                    local link = inst:FindFirstChild("Stands")
                    if not (link and link:IsA("ObjectValue") and link.Value ~= nil) then
                        local kind, label, rad, softR, w = nil, nil, 0, 0, 0
                        if cfg.avoidTerrorshark and string.find(sheet, "Terrorshark", 1, true) then
                            kind, label, rad, softR, w = "Terrorshark", "Terrorshark", 95, 280, 5.2
                        elseif cfg.avoidSeaBeast and string.find(sheet, "SeaBeastNeck", 1, true) then
                            kind, label, rad, softR, w = "SeaBeast", "Sea Beast", 140, 360, 4.6
                        elseif cfg.avoidSharksPiranhas and sheet == "Shark" then
                            kind, label, rad, softR, w = "Shark", "Shark", 58, 175, 3.2
                        end
                        if kind then
                            local ip = piv.Position
                            local d = math.sqrt((ip.X - px)^2 + (ip.Z - pz)^2)
                            if d <= radius and not hasThreatNear(ip.X, ip.Z, kind, 140) then
                                snap.threats[#snap.threats + 1] = {
                                    x = ip.X, z = ip.Z, r = rad, softR = softR,
                                    w = w, vx = 0, vz = 0, kind = kind, label = label, isImposter = true,
                                }
                            end
                        end
                    end
                end
            end
        end
    end
    return snap
end

function Map3D.CheckHullClear(wx, wz, yaw, profile, extraPad)
    local lay = getLayout()
    if not lay or type(lay.push) ~= "function" then return true, 0 end
    local pad = extraPad or 0
    local w = math.max(((profile and profile.width) or 39) + pad * 2, 16)
    local l = math.max(((profile and profile.length) or 108) + pad * 1.2, 32)
    local h = math.max((profile and profile.height) or 120, 40)
    local cf = CFrame.new(wx, -4, wz) * CFrame.Angles(0, yaw or 0, 0)
    local ok, pv = pcall(lay.push, cf, Vector3.new(w, h, l), -10, 1)
    if ok and typeof(pv) == "Vector3" then return pv.Magnitude < 0.35, pv.Magnitude end
    return true, 0
end

-- ==============================================================================
-- HARDENED WATER-LEVEL-ONLY CAMERA SCANNER (Never blocks under high arches!)
-- ==============================================================================
local scanRayParams = RaycastParams.new()
scanRayParams.FilterType = Enum.RaycastFilterType.Exclude
scanRayParams.IgnoreWater = true

local function shouldIgnoreCamHit(inst, char)
    if not inst or not inst:IsA("BasePart") or inst == workspace.Terrain then return true end
    if not inst.CanCollide then return true end
    if char and inst:IsDescendantOf(char) then return true end
    local boatsF = workspace:FindFirstChild("Boats")
    if boatsF and inst:IsDescendantOf(boatsF) then return true end
    local rf = getRockFolder()
    if rf and inst:IsDescendantOf(rf) then return true end
    local ln = string.lower(inst.Name)
    if ln == "waterwalkfloor" or ln == "ocean" or ln == "seaplane" or ln == "baseplate" or ln:find("waterpad", 1, true) then
        return true
    end
    -- STRICT hull-band vertical filter: ignore high cliff overhangs (>28st) & seabed (<-2st)!
    local minY = inst.Position.Y - inst.Size.Y * 0.5
    local maxY = inst.Position.Y + inst.Size.Y * 0.5
    if minY > 28 or maxY < -1 then return true end
    if math.max(inst.Size.X, inst.Size.Z) < 10 then return true end
    -- Skip giant island baseplates (handled by SeaMap.toShore + Blockcast)
    if math.max(inst.Size.X, inst.Size.Z) > 360 then return true end
    local mdl = inst:FindFirstAncestorOfClass("Model")
    if mdl and mdl:FindFirstChildOfClass("Humanoid") then return true end
    return false
end

local function rebuildCamList(now)
    local list = State.CamCellList
    table.clear(list)
    local n = 0
    for k, c in pairs(State.CamCells) do
        if (now - c.lastSeen) > CAM_TTL then State.CamCells[k] = nil else n = n + 1; list[n] = c end
    end
    State.CamCellCount = n
    State.CamDirty = false
end

function Map3D.GetCamCells()
    if State.CamDirty then rebuildCamList(os.clock()) end
    return State.CamCellList
end

function Map3D.ScanCameraViewport(boat, originPos)
    local now = os.clock()
    if (now - State.LastScanAt) < SCAN_INTERVAL then return end
    State.LastScanAt = now
    local cam = workspace.CurrentCamera
    local char = LocalPlayer and LocalPlayer.Character
    if not cam then return end

    local filter = {}
    if char then filter[#filter + 1] = char end
    if boat then filter[#filter + 1] = boat end
    local boatsF = workspace:FindFirstChild("Boats")
    if boatsF then filter[#filter + 1] = boatsF end
    local rf = getRockFolder()
    if rf then filter[#filter + 1] = rf end
    local wo = workspace:FindFirstChild("_WorldOrigin")
    if wo then filter[#filter + 1] = wo end
    scanRayParams.FilterDescendantsInstances = filter

    local vp = cam.ViewportSize
    if vp.X < 64 or vp.Y < 64 then return end
    local refPos = originPos or cam.CFrame.Position

    local cols, rows = 9, 5
    local total = cols * rows
    for i = 1, 14 do
        State.ScanCursor = (State.ScanCursor % total) + 1
        local idx0 = State.ScanCursor - 1
        local c = idx0 % cols
        local r = math.floor(idx0 / cols)
        local ray = cam:ScreenPointToRay((0.06 + (c / (cols - 1)) * 0.88) * vp.X, (0.20 + (r / (rows - 1)) * 0.62) * vp.Y)
        local res = workspace:Raycast(ray.Origin, ray.Direction * MAX_RAY_DIST, scanRayParams)
        local inst = res and res.Instance
        if res and not shouldIgnoreCamHit(inst, char) then
            local p = res.Position
            -- Hit point itself must also sit in hull elevation band (-2..28st)
            if p.Y >= -2 and p.Y <= 28 and (p - refPos).Magnitude <= MAX_RAY_DIST then
                local ix, iz = math.floor(p.X / CELL_SIZE), math.floor(p.Z / CELL_SIZE)
                local key = packCell(ix, iz)
                State.CamCells[key] = {
                    key = key,
                    x = (ix + 0.5) * CELL_SIZE,
                    z = (iz + 0.5) * CELL_SIZE,
                    r = CELL_SIZE * 0.48,
                    lastSeen = now,
                    name = inst.Name,
                }
                State.CamDirty = true
            end
        end
    end
    if State.CamDirty and State.CamCellCount > CAM_MAX_CELLS then rebuildCamList(now) end
end

function Map3D.QueryCamObstacleCost(px, pz, halfWidth, extraMargin)
    local cells = Map3D.GetCamCells()
    if #cells == 0 then return 0, false, math.huge end
    local cost, blk, minD = 0, false, math.huge
    local hw = halfWidth or 20
    local m = extraMargin or 12
    for i = 1, #cells do
        local c = cells[i]
        local dx, dz = px - c.x, pz - c.z
        local r = c.r or 26
        local softR = r + hw + m + 75
        local d2 = dx * dx + dz * dz
        if d2 <= softR * softR then
            local d = math.sqrt(d2) - r
            if d < minD then minD = d end
            if d <= hw + 4 then
                blk = true
                cost = cost + 5.2
            elseif d < (hw + m + 75) then
                local u = 1 - (d / math.max(hw + m + 75, 1))
                cost = cost + 1.8 * u * u
            end
        end
    end
    return cost, blk, minD
end

-- ==============================================================================
-- GAP-GATE FINDER, DANGER-AWARE DUAL-RESOLUTION A* & COMMITTED-ROUTE HYSTERESIS
-- ==============================================================================
local function findNavigableGaps(pos, goalDirX, goalDirZ, profile, snap, cfg)
    if cfg and (not cfg.avoidHazards or not cfg.avoidRocks) then
        State.GapGates = {}
        State.CommittedGap = nil
        return {}
    end
    local gates = {}
    local hw = (profile and profile.halfWidth) or 20
    local minGap = hw * 2 + 16
    local maxGap = math.max(hw * 11, 290)
    local px, pz = pos.X, pos.Z
    local obs = {}
    if snap then
        for _, fp in ipairs(snap.footprints or {}) do
            local dx, dz = fp.x - px, fp.z - pz
            if dx * dx + dz * dz <= 2600^2 and (dx * goalDirX + dz * goalDirZ) > -200 then
                obs[#obs + 1] = { x = fp.x, z = fp.z, r = fp.reach or math.max(fp.halfX, fp.halfZ) * 1.15, big = true }
            end
        end
        for _, rf in ipairs(snap.reefs or {}) do
            local r = rf.radius or 20
            if r >= 18 then
                local dx, dz = rf.x - px, rf.z - pz
                if dx * dx + dz * dz <= 2300^2 and (dx * goalDirX + dz * goalDirZ) > -160 then
                    obs[#obs + 1] = { x = rf.x, z = rf.z, r = r, big = (r >= 45) }
                end
            end
        end
    end
    table.sort(obs, function(a, b) return ((a.x - px)^2 + (a.z - pz)^2) < ((b.x - px)^2 + (b.z - pz)^2) end)
    local lim = math.min(#obs, 40)
    for i = 1, lim do
        local a = obs[i]
        for j = i + 1, lim do
            local b = obs[j]
            local vx, vz = b.x - a.x, b.z - a.z
            local cDist = math.sqrt(vx * vx + vz * vz)
            local gap = cDist - a.r - b.r
            if gap >= minGap and gap <= maxGap and cDist > 1 then
                local ux, uz = vx / cDist, vz / cDist
                local nx, nz = -uz, ux
                local align = math.abs(nx * goalDirX + nz * goalDirZ)
                if align >= 0.55 then
                    local mx = a.x + ux * (a.r + gap * 0.5)
                    local mz = a.z + uz * (a.r + gap * 0.5)
                    local gx, gz = mx - px, mz - pz
                    local dBoat = math.sqrt(gx * gx + gz * gz)
                    -- STRICT FORWARD CONE: gap itself MUST lie within +/-44 deg in front of goalDir!
                    local fwdDot = (dBoat > 1) and ((gx / dBoat) * goalDirX + (gz / dBoat) * goalDirZ) or -1
                    if dBoat >= 80 and dBoat <= 2100 and fwdDot >= 0.72 then
                        if (nx * goalDirX + nz * goalDirZ) < 0 then nx, nz = -nx, -nz end
                        if Map3D.CheckHullClear(mx, mz, math.atan2(-nx, -nz), profile, 4) then
                            gates[#gates + 1] = {
                                x = mx, z = mz,
                                ax = a.x + ux * a.r, az = a.z + uz * a.r,
                                bx = b.x - ux * b.r, bz = b.z - uz * b.r,
                                nx = nx, nz = nz, width = gap, dist = dBoat, fwdDot = fwdDot,
                                score = fwdDot * 160 + align * 90 + math.min(gap, 200) * 0.35 - dBoat * 0.045 + ((a.big or b.big) and 45 or 0),
                            }
                        end
                    end
                end
            end
        end
    end
    table.sort(gates, function(a, b) return a.score > b.score end)
    -- Sticky Gap Lock: keep previous committed gap if it is still forward & competitive
    local cg = State.CommittedGap
    if cg then
        local keepIdx = nil
        for i = 1, math.min(#gates, 6) do
            local g = gates[i]
            if (g.x - cg.x)^2 + (g.z - cg.z)^2 < 180 * 180 and (g.fwdDot or 0) >= 0.68 then
                if not gates[1] or g.score >= gates[1].score * 0.78 then
                    keepIdx = i
                end
                break
            end
        end
        if keepIdx and keepIdx > 1 then
            local kept = gates[keepIdx]
            table.remove(gates, keepIdx)
            table.insert(gates, 1, kept)
        end
    end
    local top = {}
    for i = 1, math.min(POOL_LIMITS.gapBars, #gates) do top[i] = gates[i] end
    State.GapGates = top
    State.CommittedGap = top[1]
    return top
end

local NEIGHBORS = {
    { 1, 0, 1 }, { -1, 0, 1 }, { 0, 1, 1 }, { 0, -1, 1 },
    { 1, 1, 1.4142 }, { -1, 1, 1.4142 }, { 1, -1, 1.4142 }, { -1, -1, 1.4142 },
}

-- ==============================================================================
-- O(log n) BINARY MIN-HEAP (Reusable Priority Queue for Hybrid A* & Grid A*)
-- ==============================================================================
local function heapPush(heap, key, prio)
    local n = heap.n + 1
    heap.n = n
    local keys, prios = heap.keys, heap.prios
    keys[n], prios[n] = key, prio
    local i = n
    while i > 1 do
        local p = math.floor(i * 0.5)
        if prios[p] <= prios[i] then break end
        keys[p], keys[i] = keys[i], keys[p]
        prios[p], prios[i] = prios[i], prios[p]
        i = p
    end
end

local function heapPop(heap)
    local n = heap.n
    if n == 0 then return nil, nil end
    local keys, prios = heap.keys, heap.prios
    local topK, topP = keys[1], prios[1]
    if n == 1 then
        keys[1], prios[1] = nil, nil
        heap.n = 0
        return topK, topP
    end
    keys[1], prios[1] = keys[n], prios[n]
    keys[n], prios[n] = nil, nil
    n = n - 1
    heap.n = n
    local i = 1
    while true do
        local l = i * 2
        if l > n then break end
        local r = l + 1
        local m = (r <= n and prios[r] < prios[l]) and r or l
        if prios[i] <= prios[m] then break end
        keys[i], keys[m] = keys[m], keys[i]
        prios[i], prios[m] = prios[m], prios[i]
        i = m
    end
    return topK, topP
end

-- ==============================================================================
-- PERSISTENT INCREMENTAL SDF / CLEARANCE CACHE (D* Lite-inspired lazy updates)
-- Computes true obstacle distance so boat threads the exact center of wide gaps!
-- ==============================================================================
local function sdfSyncStamp(snap, cfg, extraMargin, includeCam, tightGap, hw)
    local rN = (snap and snap.reefs) and #snap.reefs or 0
    local r0x = (rN > 0 and snap.reefs[1].x) and math.floor(snap.reefs[1].x / 20) or 0
    local rLx = (rN > 1 and snap.reefs[rN].x) and math.floor(snap.reefs[rN].x / 20) or 0
    local sig = string.format(
        "%d:%d:%d|%d|%d|%d|%d|%d|%d|%d|%.0f|%.0f|%d|%d|%d",
        rN, r0x, rLx,
        (snap and snap.footprints) and #snap.footprints or 0,
        (snap and snap.isles) and #snap.isles or 0,
        includeCam and (State.CamCellCount or 0) or -1,
        (cfg and cfg.avoidHazards) and 1 or 0,
        (cfg and cfg.avoidRocks) and 1 or 0,
        (cfg and cfg.avoidIsles) and 1 or 0,
        (snap and snap.toShore and snap.toShore < 260) and 1 or 0,
        extraMargin or 24,
        hw or 20,
        tightGap and 1 or 0,
        (cfg and cfg.avoidFalls) and 1 or 0,
        (cfg and cfg.camScan) and 1 or 0
    )
    if sig ~= State.SdfStamp then
        State.SdfStamp = sig
        State.SdfGen = State.SdfGen + 1
        -- Prune far stale entries periodically without blowing away nearby sectors
        if State.SdfCount > SDF_MAX_ENTRIES then
            table.clear(State.SdfCache)
            State.SdfCount = 0
        end
    end
    return State.SdfGen
end

local function computeStaticSDF(wx, wz, profile, snap, extraMargin, includeCam, tightGap, cfg)
    if cfg and not cfg.avoidHazards then return 0, false, 999 end
    local hw = (profile and profile.halfWidth) or 20
    local cost, minClr = 0, 999
    local useRocks = (not cfg) or cfg.avoidRocks
    local useIsles = (not cfg) or cfg.avoidIsles
    local useCam = includeCam and ((not cfg) or cfg.camScan) and useRocks

    if useRocks and snap and snap.footprints then
        local sPad = tightGap and 50 or 165
        local hAdd = tightGap and 6 or 15
        for i = 1, #snap.footprints do
            local fp = snap.footprints[i]
            local reach = fp.reach or math.max(fp.halfX, fp.halfZ) * 1.42
            local isGiant = (reach >= 180)
            local pad = isGiant and (tightGap and 65 or 210) or sPad
            local maxR = reach + hw + extraMargin + pad + 90
            local dx, dz = wx - fp.x, wz - fp.z
            if (dx * dx + dz * dz) <= maxR * maxR then
                local d = footprintDist(wx, wz, fp)
                if d < minClr then minClr = d end
                if d <= hw + hAdd then return 999, true, d end
                if d < hw + extraMargin + pad then
                    local u = 1 - (d / math.max(hw + extraMargin + pad, 1))
                    cost = cost + (isGiant and 3.6 or 2.5) * u * u
                end
            end
        end
    end
    if useRocks and snap and snap.reefs then
        local sPad = tightGap and 34 or 105
        local hAdd = tightGap and 5 or 11
        for i = 1, #snap.reefs do
            local rf = snap.reefs[i]
            local r = rf.radius or 20
            local maxR = r + hw + extraMargin + sPad + 80
            local dx, dz = wx - rf.x, wz - rf.z
            local d2 = dx * dx + dz * dz
            if d2 <= maxR * maxR then
                local d = math.sqrt(d2) - r
                if d < minClr then minClr = d end
                if d <= hw + hAdd then return 999, true, d end
                if d < hw + extraMargin + sPad then
                    local u = 1 - (d / math.max(hw + extraMargin + sPad, 1))
                    cost = cost + 2.7 * u * u
                end
            end
        end
    end
    if useCam then
        local cCost, cBlk, cMin = Map3D.QueryCamObstacleCost(wx, wz, hw, tightGap and 4 or extraMargin)
        if cMin and cMin < minClr then minClr = cMin end
        if cBlk then return 999, true, cMin or 0 end
        cost = cost + cCost * 0.75
    end
    if useIsles and snap and snap.seaMap and type(snap.seaMap.toShore) == "function" then
        local okTS, ts = pcall(snap.seaMap.toShore, wx, wz)
        if okTS and type(ts) == "number" and ts == ts then
            local curTS = snap.toShore
            if curTS and curTS < 260 then
                -- Inside/exiting harbor: reward moving toward open sea (+toShore) instead of falsely blocking!
                if ts < minClr and ts > 0 then minClr = ts end
                if ts < curTS - 25 then
                    cost = cost + math.clamp((curTS - ts) / 140, 0, 3.8)
                end
            else
                if ts < minClr then minClr = ts end
                if ts < -(hw * 0.35) then return 999, true, ts end
                if ts < hw + extraMargin + 65 then
                    cost = cost + 2.5 * (1 - math.max(ts, 0) / math.max(hw + extraMargin + 65, 1))
                end
            end
        end
    end
    if useIsles and snap and snap.isles then
        local softPad = hw + extraMargin + 135
        for i = 1, #snap.isles do
            local isle = snap.isles[i]
            local maxR = isle.r + softPad
            local dx, dz = wx - isle.x, wz - isle.z
            if math.abs(dx) <= maxR and math.abs(dz) <= maxR then
                local d = math.sqrt(dx * dx + dz * dz) - isle.r
                if d < minClr then minClr = d end
                if d < hw + 10 then return 999, true, d end
                if d < softPad then
                    cost = cost + 2.3 * (1 - math.max(d, 0) / math.max(softPad, 1))
                end
            end
        end
    end
    -- Channel-centering clearance reward: smoothly favors wide-gap centers over wall-hugging!
    local wantClr = hw + extraMargin + (tightGap and 85 or 190)
    if minClr < wantClr then
        local u = 1 - math.max(minClr, 0) / math.max(wantClr, 1)
        cost = cost + (tightGap and 1.15 or 0.90) * u * u
    end
    return cost, false, minClr
end

local function queryCachedSDF(wx, wz, profile, snap, extraMargin, includeCam, tightGap, cfg, useCache)
    if not useCache or (cfg and not cfg.avoidHazards) then
        return computeStaticSDF(wx, wz, profile, snap, extraMargin, includeCam, tightGap, cfg)
    end
    local gx, gz = math.floor(wx / SDF_CELL + 0.5), math.floor(wz / SDF_CELL + 0.5)
    local key = packCell(gx, gz)
    local e = State.SdfCache[key]
    local gen = State.SdfGen
    local hw = (profile and profile.halfWidth) or 20
    local safeShell = hw + (tightGap and 10 or 20) + (SDF_CELL * 0.72)
    if e and e.gen == gen then
        if e.clr > safeShell then
            State.SdfHits = State.SdfHits + 1
            return e.cost, false, e.clr
        end
        -- Near an obstacle boundary: compute exact un-quantized distance so A* and corridor health agree 100%
        return computeStaticSDF(wx, wz, profile, snap, extraMargin, includeCam, tightGap, cfg)
    end
    State.SdfMisses = State.SdfMisses + 1
    local cx, cz = gx * SDF_CELL, gz * SDF_CELL
    local cost, blk, clr = computeStaticSDF(cx, cz, profile, snap, extraMargin, includeCam, tightGap, cfg)
    if State.SdfCount > SDF_MAX_ENTRIES then
        table.clear(State.SdfCache)
        State.SdfCount = 0
    end
    if not e then State.SdfCount = State.SdfCount + 1 end
    State.SdfCache[key] = { cost = cost, blk = blk, clr = clr, gen = gen }
    if clr <= safeShell then
        return computeStaticSDF(wx, wz, profile, snap, extraMargin, includeCam, tightGap, cfg)
    end
    return cost, blk, clr
end

-- Velocity Obstacles: predicts moving Twisters, RogueWaves & other boats at arrival time t!
local function evalDynamicOverlay(wx, wz, arrivalT, profile, snap, extraMargin, cfg, dangerCtx)
    if cfg and not cfg.avoidHazards then return 0, false end
    local hw = (profile and profile.halfWidth) or 20
    local cost = 0
    local tPred = math.clamp(tonumber(arrivalT) or 0, 0, 14)
    local useWaves = (not cfg) or cfg.avoidWaves
    local useFalls = (not cfg) or cfg.avoidFalls
    local useShips = (not cfg) or cfg.avoidShips

    if useWaves and snap then
        local sw = getSeaWaves()
        local serverNow = workspace:GetServerTimeNow()
        if snap.twisters and #snap.twisters > 0 then
            for i = 1, #snap.twisters do
                local tw = snap.twisters[i]
                local tx, tz = tw.x, tw.z
                if tPred > 0.15 and tw.ref and sw and sw.Twisters and type(sw.Twisters.position) == "function" then
                    local okP, px, pz = pcall(sw.Twisters.position, tw.ref, serverNow + tPred)
                    if okP and px and pz then tx, tz = px, pz end
                end
                local d = math.sqrt((wx - tx)^2 + (wz - tz)^2)
                if d < tw.r + hw + 28 then return 999, true end
                if d < tw.r + hw + 175 then cost = cost + 4.2 * (1 - d / (tw.r + hw + 175)) end
            end
        end
        if snap.vortices and #snap.vortices > 0 then
            for i = 1, #snap.vortices do
                local v = snap.vortices[i]
                local d = math.sqrt((wx - v.x)^2 + (wz - v.z)^2)
                if d < v.r + hw + 24 then return 999, true end
                if d < v.r + hw + 165 then cost = cost + 4.5 * (1 - d / (v.r + hw + 165)) end
            end
        end
        if snap.waves and #snap.waves > 0 and tPred > 0.05 then
            for i = 1, #snap.waves do
                local w = snap.waves[i]
                local rwx, rwz = w.x, w.z
                if w.ref and sw and sw.RogueWaves and type(sw.RogueWaves.center) == "function" then
                    local okC, cx, cz = pcall(sw.RogueWaves.center, w.ref, serverNow + tPred)
                    if okC and cx and cz then rwx, rwz = cx, cz end
                end
                local dx, dz = wx - rwx, wz - rwz
                local along = math.abs(dx * (w.dirX or 0) + dz * (w.dirZ or 1))
                local lat = math.abs(dx * (-(w.dirZ or 1)) + dz * (w.dirX or 0))
                if along < 95 and lat < (w.halfLen or 450) then
                    cost = cost + 3.2 * (1 - along / 95)
                end
            end
        end
    end
    if useShips and snap and snap.ships then
        for i = 1, #snap.ships do
            local sh = snap.ships[i]
            local sx = sh.x + (sh.vx or 0) * tPred
            local sz = sh.z + (sh.vz or 0) * tPred
            local d = math.sqrt((wx - sx)^2 + (wz - sz)^2)
            if d < sh.r + hw + 12 then return 999, true end
            if d < sh.r + hw + 95 then cost = cost + 2.0 * (1 - d / (sh.r + hw + 95)) end
        end
    end
    -- Granular avoided sea threats (Terrorshark, SeaBeast, Leviathan, KingGravelhead, Sharks, FishCrew, NPC ships)
    if snap and snap.threats and #snap.threats > 0 then
        local tTh = math.min(tPred, 6)
        for i = 1, #snap.threats do
            local th = snap.threats[i]
            local tx = th.x + (th.vx or 0) * tTh
            local tz = th.z + (th.vz or 0) * tTh
            local d = math.sqrt((wx - tx)^2 + (wz - tz)^2)
            local hardR = th.r + hw
            if d < hardR then return 999, true end
            local softR = (th.softR or (th.r + 160)) + hw
            if d < softR then
                local u = 1 - d / softR
                cost = cost + (th.w or 3.5) * u * u
            end
        end
    end
    if useFalls and snap and snap.seaMap and type(snap.seaMap.toRim) == "function" then
        local okR, tr = pcall(snap.seaMap.toRim, wx, wz)
        if okR and type(tr) == "number" and tr == tr then
            if tr < 900 then return 999, true end
            if tr < 2600 then
                local u = 1 - (tr - 900) / 1700
                cost = cost + 4.8 * u * u
            end
        end
    end
    if dangerCtx and dangerCtx.sw then
        local okD, rd = pcall(dangerCtx.sw.getDanger, wx, wz)
        if okD and type(rd) == "number" and rd == rd then
            local d600 = rd * 600
            local tgt = dangerCtx.target
            local curD = dangerCtx.curD
            if tgt >= 6 then
                if d600 < 500 then
                    cost = cost + math.min((500 - d600) / 90, 2.8) + ((curD >= 500) and 1.65 or 0.45)
                elseif d600 < 575 then
                    cost = cost + ((575 - d600) / 180) * 0.55
                end
            else
                if curD < dangerCtx.lo and d600 < (curD - 18) then
                    cost = cost + math.min((curD - d600) / 95, 2.1)
                elseif d600 < dangerCtx.lo then
                    cost = cost + math.min((dangerCtx.lo - d600) / 110, 1.35)
                elseif d600 > dangerCtx.hi then
                    cost = cost + math.min((d600 - dangerCtx.hi) / 110, 1.35)
                end
            end
        end
    end
    return cost, false
end

local function evalCell(wx, wz, profile, snap, extraMargin, includeCam, tightGap, cfg, dangerCtx, arrivalT, useSdfCache)
    if cfg and not cfg.avoidHazards then
        return 0, false, 999
    end
    local sCost, sBlk, clr = queryCachedSDF(wx, wz, profile, snap, extraMargin, includeCam, tightGap, cfg, useSdfCache)
    if sBlk then return 999, true, clr end
    local dCost, dBlk = evalDynamicOverlay(wx, wz, arrivalT or 0, profile, snap, extraMargin, cfg, dangerCtx)
    if dBlk then return 999, true, clr end
    return sCost + dCost, false, clr
end

local function prefilterSnapBox(snap, cx, cz, boxR)
    if not snap then return snap end
    local nearReefs, nearFps = nil, nil
    if snap.reefs and #snap.reefs > 60 then
        nearReefs = {}
        for i = 1, #snap.reefs do
            local rf = snap.reefs[i]
            if math.abs(rf.x - cx) <= boxR and math.abs(rf.z - cz) <= boxR then
                nearReefs[#nearReefs + 1] = rf
            end
        end
    end
    if snap.footprints and #snap.footprints > 12 then
        nearFps = {}
        for i = 1, #snap.footprints do
            local fp = snap.footprints[i]
            local reach = fp.reach or 220
            if math.abs(fp.x - cx) <= (boxR + reach) and math.abs(fp.z - cz) <= (boxR + reach) then
                nearFps[#nearFps + 1] = fp
            end
        end
    end
    if not nearReefs and not nearFps then return snap end
    return {
        reefs = nearReefs or snap.reefs,
        footprints = nearFps or snap.footprints,
        isles = snap.isles, twisters = snap.twisters,
        vortices = snap.vortices, waves = snap.waves, ships = snap.ships,
        threats = snap.threats,
        seaMap = snap.seaMap, toShore = snap.toShore,
    }
end

local function hasLOS(ax, az, bx, bz, profile, snap, extraMargin, includeCam, tightGap, cfg, dangerCtx)
    if cfg and not cfg.avoidHazards then return true end
    local dist = math.sqrt((bx - ax)^2 + (bz - az)^2)
    local lSnap = prefilterSnapBox(snap, (ax + bx) * 0.5, (az + bz) * 0.5, dist * 0.5 + 320)
    local steps = math.max(2, math.ceil(dist / 48))
    for s = 1, steps - 1 do
        local u = s / steps
        local _, blk = evalCell(ax + (bx - ax) * u, az + (bz - az) * u, profile, lSnap, extraMargin, includeCam, tightGap, cfg, nil, 0, false)
        if blk then return false end
    end
    if tightGap and ((not cfg) or cfg.avoidRocks) then
        local clear = Map3D.CheckHullClear((ax + bx) * 0.5, (az + bz) * 0.5, math.atan2(-(bx - ax), -(bz - az)), profile, 2)
        if not clear then return false end
    end
    return true
end

-- ==============================================================================
-- HYBRID A* (Kinematic (x, z, headingBin) Arc Expansion + Min-Heap + SDF + VO!)
-- Every curve generated is physically drivable by the boat's exact turnRadius!
-- ==============================================================================
-- Smooth kinematic primitives (turn angle strictly clamped to <= 26 deg/step so no 51-91 deg spirals!)
local HA_PRIMITIVES = {
    { steer = 0.00, pen = 0.00 },
    { steer = -0.38, pen = 0.10 },
    { steer = 0.38, pen = 0.10 },
    { steer = -0.78, pen = 0.24 },
    { steer = 0.78, pen = 0.24 },
}

local function runHybridAStar(sx, sz, startLx, startLz, goalDirX, goalDirZ, targetDist, profile, snap, extraMargin, includeCam, cfg, dangerCtx, prefSide, speed, yieldFn)
    local goalDist = math.min(targetDist or 2400, HA_MAX_RANGE)
    local goalX, goalZ = sx + goalDirX * goalDist, sz + goalDirZ * goalDist
    local turnR = math.max((profile and profile.turnRadius) or 115, 48)
    local arcLen = (goalDist < 700) and HA_SHORT_ARC or HA_ARC_LEN
    local boatSpd = math.max(tonumber(speed) or 120, 48)
    local rightX, rightZ = -goalDirZ, goalDirX
    local stepRad = (math.pi * 2) / HA_HEADING_BINS

    -- Snap goal onto free cell if inside a rock/island
    local _, gBlk = evalCell(goalX, goalZ, profile, snap, extraMargin, includeCam, false, cfg, nil, goalDist / boatSpd, true)
    if gBlk then
        for rad = 1, 5 do
            local found = false
            for ox = -rad, rad do
                for oz = -rad, rad do
                    local tx, tz = goalX + ox * 100, goalZ + oz * 100
                    local _, b = evalCell(tx, tz, profile, snap, extraMargin, includeCam, false, cfg, nil, goalDist / boatSpd, true)
                    if not b then goalX, goalZ = tx, tz; found = true; break end
                end
                if found then break end
            end
            if found then break end
        end
    end

    local startYaw = math.atan2(startLx, startLz)
    local function hBin(yaw) return (math.floor((yaw / stepRad) + 0.5) % HA_HEADING_BINS) end
    local function nKey(x, z, hb)
        local ix = math.clamp(math.floor((x - sx) / HA_POS_STEP + 0.5), -45, 45) + 64
        local iz = math.clamp(math.floor((z - sz) / HA_POS_STEP + 0.5), -45, 45) + 64
        return (ix * 128 + iz) * 32 + hb
    end

    -- Local bounding-box prefilter cuts Hybrid A* time by ~3-4x in dense 700+ reef fields!
    local boxR = goalDist + arcLen * 4 + 450
    snap = prefilterSnapBox(snap, sx, sz, boxR)

    local _, startBlocked = evalCell(sx, sz, profile, snap, extraMargin, includeCam, false, cfg, nil, 0, false)
    local sKey = nKey(sx, sz, hBin(startYaw))
    local gStartDist = math.sqrt((goalX - sx)^2 + (goalZ - sz)^2)

    local nodes = { [sKey] = { x = sx, z = sz, yaw = startYaw, steer = 0, g = 0, parent = nil } }
    local closed = {}
    local heap = { keys = {}, prios = {}, n = 0 }
    heapPush(heap, sKey, gStartDist)

    local expanded, bestKey, bestH, reached = 0, sKey, gStartDist, false
    local reachTol = math.max(arcLen * 1.15, 220)

    while heap.n > 0 and expanded < HA_MAX_EXPAND do
        local curK = heapPop(heap)
        if not closed[curK] then
            closed[curK] = true
            local cur = nodes[curK]
            expanded = expanded + 1
            if yieldFn and (expanded % 32) == 0 then yieldFn() end

            local dGoal = math.sqrt((goalX - cur.x)^2 + (goalZ - cur.z)^2)
            if dGoal < bestH then bestH = dGoal; bestKey = curK end
            if dGoal <= reachTol then reached = true; bestKey = curK; break end

            for pi = 1, #HA_PRIMITIVES do
                local pr = HA_PRIMITIVES[pi]
                -- Clamp per-step turn to <= 26 deg (0.454 rad) so curves match adjacent 22.5-deg heading bins cleanly!
                local dYaw = math.clamp((pr.steer * 0.92 / turnR) * arcLen, -0.454, 0.454)
                local midYaw = cur.yaw + dYaw * 0.5
                local endYaw = cur.yaw + dYaw
                local ex = cur.x + math.sin(endYaw) * arcLen
                local ez = cur.z + math.cos(endYaw) * arcLen
                local nk = nKey(ex, ez, hBin(endYaw))

                if not closed[nk] then
                    -- Sample chord at 1/3, 2/3, 1.0 (~63 st spacing) matching evaluatePathHealth corridor checks
                    local x1, z1 = cur.x + (ex - cur.x) * 0.34, cur.z + (ez - cur.z) * 0.34
                    local x2, z2 = cur.x + (ex - cur.x) * 0.67, cur.z + (ez - cur.z) * 0.67
                    local tMid = (cur.g + arcLen * 0.5) / boatSpd
                    local tEnd = (cur.g + arcLen) / boatSpd
                    local p1, b1 = evalCell(x1, z1, profile, snap, extraMargin, includeCam, false, cfg, dangerCtx, tMid, true)
                    local p2, b2 = 0, false
                    if not b1 then
                        p2, b2 = evalCell(x2, z2, profile, snap, extraMargin, includeCam, false, cfg, dangerCtx, tMid, true)
                    end
                    local p3, b3 = 0, false
                    if not b1 and not b2 then
                        p3, b3 = evalCell(ex, ez, profile, snap, extraMargin, includeCam, false, cfg, dangerCtx, tEnd, true)
                    end
                    local anyBlk = b1 or b2 or b3
                    local distFromStart = math.sqrt((ex - sx)^2 + (ez - sz)^2)
                    if (not anyBlk) or (startBlocked and distFromStart < 260) then
                        local steerChg = math.abs(pr.steer - cur.steer) * 0.28
                        local sideBias = 0
                        if prefSide and prefSide ~= 0 then
                            local lat = (ex - sx) * rightX + (ez - sz) * rightZ
                            if (lat * prefSide) < -120 then sideBias = 0.34 end
                        end
                        local blkPen = anyBlk and 18 or 0
                        local tg = cur.g + arcLen * (1 + pr.pen + steerChg + sideBias) + (p1 + p2 + p3) * (arcLen * 0.255) + blkPen * arcLen * 0.5
                        local existing = nodes[nk]
                        if (not existing) or tg < existing.g then
                            nodes[nk] = { x = ex, z = ez, yaw = endYaw, steer = pr.steer, g = tg, parent = curK }
                            local h = math.sqrt((goalX - ex)^2 + (goalZ - ez)^2) * 1.12
                            heapPush(heap, nk, tg + h)
                        end
                    end
                end
            end
        end
    end

    local rev, tk, guard = {}, bestKey, 0
    while tk and guard < 120 do
        guard = guard + 1
        local nd = nodes[tk]
        if not nd then break end
        rev[#rev + 1] = { x = nd.x, z = nd.z }
        tk = nd.parent
    end
    local path = {}
    for i = #rev, 1, -1 do path[#path + 1] = rev[i] end
    if #path < 2 then
        return { { x = sx, z = sz }, { x = sx + goalDirX * 320, z = sz + goalDirZ * 320 } }, 320, false, expanded, 1.0, math.huge
    end
    -- Append straight final connector to exact target only when truly clear
    local last = path[#path]
    if reached and math.sqrt((goalX - last.x)^2 + (goalZ - last.z)^2) > 35
        and hasLOS(last.x, last.z, goalX, goalZ, profile, snap, extraMargin, includeCam, false, cfg, nil) then
        path[#path + 1] = { x = goalX, z = goalZ }
    end
    local totalDist = 0
    for i = 2, #path do totalDist = totalDist + math.sqrt((path[i].x - path[i - 1].x)^2 + (path[i].z - path[i - 1].z)^2) end
    local straight = math.max(math.sqrt((path[#path].x - sx)^2 + (path[#path].z - sz)^2), 1)
    local endNode = nodes[bestKey]
    return path, totalDist, (reached or bestH <= goalDist * 0.25), expanded, totalDist / straight, (endNode and endNode.g) or totalDist
end

local function runAStar(sx, sz, goalDirX, goalDirZ, targetDist, profile, snap, extraMargin, includeCam, step, H, maxExpand, tightGap, cfg, dangerCtx, prefSide, speed, yieldFn)
    local maxRange = (H - 1.5) * step
    local goalDist = math.min(targetDist or maxRange, maxRange)
    local gxIdx = math.clamp(math.floor((goalDirX * goalDist) / step + 0.5), -H, H)
    local gzIdx = math.clamp(math.floor((goalDirZ * goalDist) / step + 0.5), -H, H)
    local function gKey(ix, iz) return (ix + 96) * 256 + (iz + 96) end
    local rightX, rightZ = -goalDirZ, goalDirX
    local boatSpd = math.max(tonumber(speed) or 120, 48)

    local boxR = (H + 2) * step
    local lSnap = prefilterSnapBox(snap, sx, sz, boxR)

    local bestGX, bestGZ = gxIdx, gzIdx
    local _, gBlk = evalCell(sx + gxIdx * step, sz + gzIdx * step, profile, lSnap, extraMargin, includeCam, tightGap, cfg, dangerCtx, goalDist / boatSpd, false)
    if gBlk then
        local found = false
        for rad = 1, 6 do
            for ox = -rad, rad do
                for oz = -rad, rad do
                    local tx, tz = gxIdx + ox, gzIdx + oz
                    if math.abs(tx) <= H and math.abs(tz) <= H then
                        local _, b = evalCell(sx + tx * step, sz + tz * step, profile, lSnap, extraMargin, includeCam, tightGap, cfg, dangerCtx, goalDist / boatSpd, false)
                        if not b then bestGX, bestGZ = tx, tz; found = true; break end
                    end
                end
                if found then break end
            end
            if found then break end
        end
    end

    local startK = gKey(0, 0)
    local goalK = gKey(bestGX, bestGZ)
    local _, startBlocked = evalCell(sx, sz, profile, lSnap, extraMargin, includeCam, tightGap, cfg, nil, 0, false)
    local escRadius = tightGap and 5 or 4
    local gScore = { [startK] = 0 }
    local cameFrom, closed, cellX, cellZ, costCache = {}, {}, { [startK] = 0 }, { [startK] = 0 }, {}
    local heap = { keys = {}, prios = {}, n = 0 }
    heapPush(heap, startK, math.sqrt(bestGX^2 + bestGZ^2) * step)
    local expanded, bestFK, bestFH, reached = 0, startK, math.sqrt(bestGX^2 + bestGZ^2) * step, false

    while heap.n > 0 and expanded < maxExpand do
        local curK = heapPop(heap)
        if not closed[curK] then
            if curK == goalK then reached = true; bestFK = curK; break end
            closed[curK] = true
            expanded = expanded + 1
            if yieldFn and (expanded % 32) == 0 then yieldFn() end
            local cx, cz = cellX[curK], cellZ[curK]
            local ch = math.sqrt((bestGX - cx)^2 + (bestGZ - cz)^2) * step
            if ch < bestFH then bestFH = ch; bestFK = curK end
            local curG = gScore[curK] or math.huge
            for ni = 1, 8 do
                local nb = NEIGHBORS[ni]
                local nx, nz = cx + nb[1], cz + nb[2]
                if math.abs(nx) <= H and math.abs(nz) <= H then
                    local nk = gKey(nx, nz)
                    if not closed[nk] then
                        local cached = costCache[nk]
                        local pen, blk
                        if cached then pen, blk = cached[1], cached[2] else
                            local tPred = (curG + nb[3] * step) / boatSpd
                            pen, blk = evalCell(sx + nx * step, sz + nz * step, profile, lSnap, extraMargin, includeCam, tightGap, cfg, dangerCtx, tPred, not tightGap)
                            costCache[nk] = { pen, blk }
                        end
                        if (not blk) or (startBlocked and math.abs(nx) <= escRadius and math.abs(nz) <= escRadius) then
                            local sideBias = 0
                            if prefSide and prefSide ~= 0 then
                                local lat = (nx * step) * rightX + (nz * step) * rightZ
                                if (lat * prefSide) < -step * 1.2 then sideBias = 0.34 end
                            end
                            local tg = curG + nb[3] * step + (pen + sideBias + (blk and 20 or 0)) * step * 0.65
                            if tg < (gScore[nk] or math.huge) then
                                cameFrom[nk] = curK
                                cellX[nk], cellZ[nk] = nx, nz
                                gScore[nk] = tg
                                heapPush(heap, nk, tg + math.sqrt((bestGX - nx)^2 + (bestGZ - nz)^2) * step * 1.12)
                            end
                        end
                    end
                end
            end
        end
    end

    local endK = reached and goalK or bestFK
    local rev, trace, guard = {}, endK, 0
    while trace and guard < 240 do
        guard = guard + 1
        rev[#rev + 1] = { x = sx + (cellX[trace] or 0) * step, z = sz + (cellZ[trace] or 0) * step }
        if trace == startK then break end
        trace = cameFrom[trace]
    end
    local path = {}
    for i = #rev, 1, -1 do path[#path + 1] = rev[i] end
    local smooth = {}
    if #path > 0 then
        smooth[1] = path[1]
        local i = 1
        while i < #path do
            local fur = i + 1
            for j = #path, i + 2, -1 do
                if hasLOS(path[i].x, path[i].z, path[j].x, path[j].z, profile, lSnap, extraMargin, includeCam, tightGap, cfg, nil) then
                    fur = j; break
                end
            end
            smooth[#smooth + 1] = path[fur]
            i = fur
        end
    else
        smooth[1] = { x = sx, z = sz }
        smooth[2] = { x = sx + goalDirX * 320, z = sz + goalDirZ * 320 }
    end
    local totalDist = 0
    for i = 2, #smooth do totalDist = totalDist + math.sqrt((smooth[i].x - smooth[i - 1].x)^2 + (smooth[i].z - smooth[i - 1].z)^2) end
    local straight = math.max(math.sqrt((smooth[#smooth].x - sx)^2 + (smooth[#smooth].z - sz)^2), 1)
    local effCost = gScore[endK] or totalDist
    return smooth, totalDist, reached, expanded, totalDist / straight, effCost
end

-- Computes maximum upcoming turn angle (deg) & straight clear distance for curvature throttle/boost!
local function computePathCurvature(path)
    if not path or #path < 2 then return 0, 0 end
    local accum = 0
    local maxDeg = 0
    local straightClear = 0
    local hitTurn = false
    for i = 2, #path - 1 do
        local a, b, c = path[i - 1], path[i], path[i + 1]
        local u1x, u1z = b.x - a.x, b.z - a.z
        local u2x, u2z = c.x - b.x, c.z - b.z
        local l1 = math.sqrt(u1x * u1x + u1z * u1z)
        local l2 = math.sqrt(u2x * u2x + u2z * u2z)
        if l1 > 5 and l2 > 5 then
            local dot = math.clamp((u1x * u2x + u1z * u2z) / (l1 * l2), -1, 1)
            local deg = math.deg(math.acos(dot))
            if accum <= 750 and deg > maxDeg then maxDeg = deg end
            if not hitTurn then
                if deg < 18 then
                    straightClear = straightClear + l1
                else
                    straightClear = straightClear + l1
                    hitTurn = true
                end
            end
            accum = accum + l1
            if accum > 1100 then break end
        end
    end
    if not hitTurn and #path >= 2 then
        local a, b = path[#path - 1], path[#path]
        straightClear = straightClear + math.sqrt((b.x - a.x)^2 + (b.z - a.z)^2)
    end
    return maxDeg, straightClear
end

local function dominantTurnSide(px, pz, fwdX, fwdZ, path)
    if not path or #path < 2 then return 0 end
    local rightX, rightZ = -fwdZ, fwdX
    local accumLat = 0
    local samples = 0
    for i = 2, math.min(#path, 5) do
        local dx, dz = path[i].x - px, path[i].z - pz
        local d = math.sqrt(dx * dx + dz * dz)
        if d > 40 and d < 1200 then
            accumLat = accumLat + (dx / d) * rightX + (dz / d) * rightZ
            samples = samples + 1
        end
    end
    if samples == 0 then return 0 end
    local avg = accumLat / samples
    if avg > 0.14 then return 1 elseif avg < -0.14 then return -1 end
    return 0
end

local function evaluatePathHealth(px, pz, path, profile, snap, extraMargin, includeCam, tightGap, cfg, dangerCtx)
    if not path or #path < 2 then
        return { valid = false, blocked = true, crossTrack = math.huge, remCost = math.huge, remLen = 0, trimmed = nil }
    end
    -- Find closest segment on path so boat progress advances cleanly without pulling back
    local bestSeg, bestT, bestDist = 2, 0, math.huge
    for i = 2, #path do
        local a, b = path[i - 1], path[i]
        local vx, vz = b.x - a.x, b.z - a.z
        local l2 = vx * vx + vz * vz
        local t = 0
        if l2 > 1 then
            t = math.clamp(((px - a.x) * vx + (pz - a.z) * vz) / l2, 0, 1)
        end
        local qx, qz = a.x + vx * t, a.z + vz * t
        local d = math.sqrt((px - qx)^2 + (pz - qz)^2)
        if d < bestDist then
            bestDist = d
            bestSeg = i
            bestT = t
        end
    end
    local trimmed = { { x = px, z = pz } }
    local a0, b0 = path[bestSeg - 1], path[bestSeg]
    local dB0 = math.sqrt((b0.x - px)^2 + (b0.z - pz)^2)
    -- Drop passed/rear waypoints so Stanley/Pure-Pursuit never loops backward to touch an old corner!
    if bestT < 0.88 and (dB0 >= 95 or bestSeg == #path) then
        local skipRear = false
        if bestSeg < #path then
            local nxt = path[bestSeg + 1]
            local v1x, v1z = b0.x - px, b0.z - pz
            local v2x, v2z = nxt.x - b0.x, nxt.z - b0.z
            if (v1x * v2x + v1z * v2z) < 0 and dB0 < 220 then
                skipRear = true
            end
        end
        if not skipRear then
            trimmed[#trimmed + 1] = { x = b0.x, z = b0.z }
        end
    end
    for i = bestSeg + 1, #path do
        trimmed[#trimmed + 1] = { x = path[i].x, z = path[i].z }
    end
    if #trimmed < 2 then
        return { valid = false, blocked = false, crossTrack = bestDist, remCost = math.huge, remLen = 0, trimmed = trimmed }
    end

    -- Validate forward corridor up to 1,250 st ahead (any newly streamed rock/wall/twister triggers instant replan!)
    local lSnap = prefilterSnapBox(snap, px, pz, 1650)
    local remLen, remCost, checked, blocked = 0, 0, 0, false
    for i = 2, #trimmed do
        local ax, az = trimmed[i - 1].x, trimmed[i - 1].z
        local bx, bz = trimmed[i].x, trimmed[i].z
        local segLen = math.sqrt((bx - ax)^2 + (bz - az)^2)
        remLen = remLen + segLen
        local segCost = segLen
        if checked < 1250 and segLen > 4 then
            local steps = math.max(1, math.ceil(math.min(segLen, 1250 - checked) / 56))
            for s = 1, steps do
                local u = (s / steps) * (math.min(segLen, 1250 - checked) / segLen)
                local pen, blk = evalCell(ax + (bx - ax) * u, az + (bz - az) * u, profile, lSnap, extraMargin, includeCam, tightGap, cfg, dangerCtx)
                if blk then
                    blocked = true
                    break
                end
                segCost = segCost + pen * (56 * 0.65)
            end
            checked = checked + segLen
        end
        remCost = remCost + segCost
        if blocked then break end
    end

    return {
        valid = (not blocked) and (bestDist <= ROUTE_MAX_CROSS_TRACK) and (remLen >= 165),
        blocked = blocked,
        crossTrack = bestDist,
        remCost = remCost,
        remLen = remLen,
        trimmed = trimmed,
    }
end

local function scoreCandidatePath(path, profile, snap, extraMargin, includeCam, tightGap, cfg, dangerCtx)
    local total = 0
    for i = 2, #path do
        local ax, az = path[i - 1].x, path[i - 1].z
        local bx, bz = path[i].x, path[i].z
        local segLen = math.sqrt((bx - ax)^2 + (bz - az)^2)
        total = total + segLen
        local steps = math.max(1, math.ceil(segLen / 75))
        for s = 1, steps do
            local u = s / steps
            local pen = evalCell(ax + (bx - ax) * u, az + (bz - az) * u, profile, snap, extraMargin, includeCam, tightGap, cfg, dangerCtx)
            total = total + pen * (segLen / steps) * 0.65
        end
    end
    return total
end

-- True Pure-Pursuit point sampler along the active polyline route
local function samplePurePursuit(pos, path, lookDist)
    if not path or #path < 2 then return nil, nil end
    local px, pz = pos.X, pos.Z
    local accum = 0
    for i = 2, #path do
        local a, b = path[i - 1], path[i]
        local sx, sz = (i == 2) and px or a.x, (i == 2) and pz or a.z
        local dx, dz = b.x - sx, b.z - sz
        local segLen = math.sqrt(dx * dx + dz * dz)
        if segLen > 1 then
            if accum + segLen >= lookDist then
                local rem = math.max(lookDist - accum, 0)
                local t = math.clamp(rem / segLen, 0, 1)
                local tx, tz = sx + dx * t, sz + dz * t
                local ox, oz = tx - px, tz - pz
                local od = math.sqrt(ox * ox + oz * oz)
                if od > 1 then return ox / od, oz / od end
            end
            accum = accum + segLen
        end
    end
    local last = path[#path]
    local dx, dz = last.x - px, last.z - pz
    local d = math.sqrt(dx * dx + dz * dz)
    if d > 1 then return dx / d, dz / d end
    return nil, nil
end

function Map3D.PlanRoute(startPos, goalDirX, goalDirZ, profile, snap, extraMargin, opts)
    opts = type(opts) == "table" and opts or {}
    local now = os.clock()
    local cfg = opts.cfg or Map3D.GetSyncedConfig()
    local effMargin = tonumber(extraMargin) or cfg.navMargin or 24
    local includeCam = (opts.includeCam ~= false) and cfg.camScan
    local lookDist = math.clamp((tonumber(opts.speed) or 145) * 1.45, 160, 420)

    -- Override heading with active clicked Waypoint if present!
    local targetDist = nil
    local goalKey = "dir"
    if State.Waypoint and not opts.ignoreWaypoint then
        local dx, dz = State.Waypoint.x - startPos.X, State.Waypoint.z - startPos.Z
        local d = math.sqrt(dx * dx + dz * dz)
        if d > 1 then
            goalDirX, goalDirZ = dx / d, dz / d
            targetDist = d
            goalKey = string.format("wp:%.0f:%.0f", State.Waypoint.x / 50, State.Waypoint.z / 50)
        end
    end

    local dm = math.sqrt(goalDirX * goalDirX + goalDirZ * goalDirZ)
    if dm > 0.001 then goalDirX, goalDirZ = goalDirX / dm, goalDirZ / dm else goalDirX, goalDirZ = 0, -1 end

    local cfgSig = computeCfgSig(cfg, goalKey)
    local cfgChanged = (cfgSig ~= State.LastCfgSig)

    -- Direct mode when AvoidHazards or Map3DUseAStar is OFF (clean straight line, zero detouring!)
    if not cfg.avoidHazards or not cfg.useAStar then
        local checkLen = math.min(targetDist or 1850, 1850)
        local straightPath = {
            { x = startPos.X, z = startPos.Z },
            { x = startPos.X + goalDirX * (checkLen * 0.5), z = startPos.Z + goalDirZ * (checkLen * 0.5) },
            { x = startPos.X + goalDirX * checkLen, z = startPos.Z + goalDirZ * checkLen },
        }
        State.Route = straightPath
        State.RouteMode = (not cfg.avoidHazards) and "Directo" or "SinA*"
        State.RouteDist = targetDist or checkLen
        State.RouteBlocked = false
        State.RouteNodesVisited = 0
        State.RouteComputeMs = 0
        State.RouteAt = now
        State.RouteCommittedUntil = now + 0.5
        State.RouteHoldReason = cfg.avoidHazards and "SinA*" or "EvOFF"
        State.GapGates = {}
        State.CommittedGap = nil
        State.CommittedSide = 0
        State.LastTargetDirX, State.LastTargetDirZ, State.LastGoalKey, State.LastCfgSig = goalDirX, goalDirZ, goalKey, cfgSig
        return goalDirX, goalDirZ, straightPath
    end

    local denseField = (((snap and snap.reefs) and #snap.reefs or 0) >= 160)
        or (((snap and snap.footprints) and #snap.footprints or 0) >= 10)
        or (State.RouteMode == "Gap")
    State.RouteDense = denseField
    local speedNow = tonumber(opts.speed) or 120
    local dangerCtx = buildDangerCtx(startPos.X, startPos.Z, cfg, snap)
    local curTight = (State.RouteMode == "Gap")
    local hw = (profile and profile.halfWidth) or 20
    -- Sync persistent SDF sector cache generation lazily (zero full-map rebuild!)
    sdfSyncStamp(snap, cfg, curTight and math.min(effMargin, 10) or effMargin, includeCam, curTight, hw)

    -- Dynamic Pure-Pursuit lookahead shortens on sharp curves / dense reefs & lengthens on open straights!
    local dynLook = (State.RouteCurvature >= 32 or denseField) and 0.78 or ((State.RouteStraightDist >= 600) and 1.25 or 1.0)
    lookDist = math.clamp(math.max(speedNow, 80) * 1.45 * dynLook, 150, 520)

    -- Evaluate currently committed route FIRST (Rolling-Horizon + Fast Keep-Alive + Anti-Thrashing!)
    local curHealth = nil
    local deadEndReplan = false
    if not opts.force and not cfgChanged and #State.Route >= 2 then
        curHealth = evaluatePathHealth(startPos.X, startPos.Z, State.Route, profile, snap, curTight and math.min(effMargin, 10) or effMargin, includeCam, curTight, cfg, dangerCtx)
        local dot = goalDirX * State.LastTargetDirX + goalDirZ * State.LastTargetDirZ
        local goalShiftedHard = (not State.Waypoint) and (dot < 0.72)
        local mustReplan = curHealth.blocked or curHealth.crossTrack > ROUTE_MAX_CROSS_TRACK or goalShiftedHard or (curHealth.remLen < 220)
        local minFloor = (speedNow < 5) and IDLE_REPLAN_MIN_SEC or BLOCKED_REPLAN_MIN_SEC
        local elapsed = now - State.RouteAt
        local cooldown = denseField and REPLAN_DENSE_SEC or REPLAN_BASE_SEC

        local trimmed = curHealth.trimmed
        local tailEnd = (trimmed and #trimmed >= 2) and trimmed[#trimmed] or nil
        local needsExtend = false
        local tailToWp = nil
        if curHealth.valid and not mustReplan and tailEnd and ((not State.RouteBlocked) or elapsed >= cooldown) then
            if State.Waypoint and not opts.ignoreWaypoint then
                tailToWp = math.sqrt((State.Waypoint.x - tailEnd.x)^2 + (State.Waypoint.z - tailEnd.z)^2)
                needsExtend = (tailToWp > 260) and (curHealth.remLen < PLANNER_TUNING.extendThreshold)
            else
                needsExtend = (curHealth.remLen < PLANNER_TUNING.extendThreshold)
            end
        end

        if elapsed < minFloor then
            -- Hard anti-spam floor: even if blocked or parked inside land/dock, hold steady!
            State.Route = (trimmed and #trimmed >= 2) and trimmed or State.Route
            State.RouteHoldReason = (speedNow < 5) and "Idle" or "Cool"
            local rx, rz = samplePurePursuit(startPos, State.Route, lookDist)
            if rx and rz then return rx, rz, State.Route end
            return goalDirX, goalDirZ, State.Route
        end

        -- 1. Healthy route with ample horizon ahead (>= 1,150 st): hold cleanly with ZERO wasted A* expansion!
        if curHealth.valid and not mustReplan and not needsExtend then
            if now < State.RouteCommittedUntil or elapsed < cooldown then
                State.Route = trimmed
                State.RouteHoldReason = (now < State.RouteCommittedUntil) and "Lock" or "Cool"
                local rx, rz = samplePurePursuit(startPos, State.Route, lookDist)
                if rx and rz then return rx, rz, State.Route end
                return goalDirX, goalDirZ, State.Route
            end
            -- Cooldown expired on a still-valid curving route: opportunistically upgrade to straight Direct if water opened up
            local checkLenFast = math.min(targetDist or PLANNER_TUNING.horizonLen, PLANNER_TUNING.horizonLen)
            if State.RouteMode ~= "Direct" and hasLOS(startPos.X, startPos.Z, startPos.X + goalDirX * checkLenFast, startPos.Z + goalDirZ * checkLenFast, profile, snap, effMargin, includeCam, false, cfg, nil) then
                local straightPath = {
                    { x = startPos.X, z = startPos.Z },
                    { x = startPos.X + goalDirX * (checkLenFast * 0.5), z = startPos.Z + goalDirZ * (checkLenFast * 0.5) },
                    { x = startPos.X + goalDirX * checkLenFast, z = startPos.Z + goalDirZ * checkLenFast },
                }
                State.Route = straightPath
                State.RouteMode = "Direct"
                State.RouteDist = targetDist or checkLenFast
                State.RouteBlocked = false
                State.RouteNodesVisited = 0
                State.RouteCurvature = 0
                State.RouteStraightDist = checkLenFast
                State.CommittedSide = 0
                State.RouteCommittedUntil = now + (denseField and 0.90 or 0.55)
                State.RouteHoldReason = "Clear"
                State.RouteSwitchCount = State.RouteSwitchCount + 1
                State.RouteAt = now
                State.RouteComputeMs = 0.2
                return goalDirX, goalDirZ, straightPath
            end
            State.Route = trimmed
            State.RouteCommittedUntil = now + (denseField and 0.90 or 0.55)
            State.RouteHoldReason = "Hold"
            local rx, rz = samplePurePursuit(startPos, State.Route, lookDist)
            if rx and rz then return rx, rz, State.Route end
            return goalDirX, goalDirZ, State.Route
        end

        -- 2. Prefix-Preserving Rolling-Horizon Tail Extension:
        -- Keeps the validated next ~1,150 st untouched (zero steering twitch!) and splices the next segment seamlessly!
        if needsExtend and tailEnd then
            local tExt0 = os.clock()
            findNavigableGaps(startPos, goalDirX, goalDirZ, profile, snap, cfg)
            local tailPrev = trimmed[#trimmed - 1]
            local tdx, tdz = tailEnd.x - tailPrev.x, tailEnd.z - tailPrev.z
            local tdm = math.sqrt(tdx * tdx + tdz * tdz)
            local txDir = (tdm > 0.1) and (tdx / tdm) or goalDirX
            local tzDir = (tdm > 0.1) and (tdz / tdm) or goalDirZ
            local extDirX, extDirZ, extDist
            if State.Waypoint and not opts.ignoreWaypoint and tailToWp and tailToWp > 1 then
                extDirX = (State.Waypoint.x - tailEnd.x) / tailToWp
                extDirZ = (State.Waypoint.z - tailEnd.z) / tailToWp
                extDist = math.min(tailToWp, math.max(PLANNER_TUNING.horizonLen - curHealth.remLen + 250, 900))
            else
                extDirX, extDirZ = goalDirX, goalDirZ
                extDist = math.clamp(PLANNER_TUNING.horizonLen - curHealth.remLen + 150, 1000, 1800)
            end

            local extEndX, extEndZ = tailEnd.x + extDirX * extDist, tailEnd.z + extDirZ * extDist
            local extPath, extDistOut, extOk, extExp = nil, 0, false, 0
            local extMode = State.RouteMode
            if hasLOS(tailEnd.x, tailEnd.z, extEndX, extEndZ, profile, snap, effMargin, includeCam, false, cfg, nil) then
                extPath = {
                    { x = tailEnd.x, z = tailEnd.z },
                    { x = tailEnd.x + extDirX * (extDist * 0.5), z = tailEnd.z + extDirZ * (extDist * 0.5) },
                    { x = extEndX, z = extEndZ },
                }
                extDistOut, extOk, extExp = extDist, true, 0
            else
                local tailDangerCtx = buildDangerCtx(tailEnd.x, tailEnd.z, cfg, snap)
                sdfSyncStamp(snap, cfg, effMargin, includeCam, false, hw)
                local hp, hd, hok, hexp = runHybridAStar(tailEnd.x, tailEnd.z, txDir, tzDir, extDirX, extDirZ, extDist, profile, snap, effMargin, includeCam, cfg, tailDangerCtx, State.CommittedSide, speedNow, opts.yieldFn)
                extPath, extDistOut, extOk, extExp = hp, hd, hok, hexp
                if extOk then extMode = "HybridA*" end
                if not extOk then
                    local p1, d1, ok1, exp1 = runAStar(tailEnd.x, tailEnd.z, extDirX, extDirZ, extDist, profile, snap, effMargin, includeCam, ASTAR_WIDE_STEP, ASTAR_WIDE_HALF, ASTAR_WIDE_EXPAND, false, cfg, tailDangerCtx, State.CommittedSide, speedNow, opts.yieldFn)
                    extExp = extExp + exp1
                    if ok1 then
                        extPath, extDistOut, extOk, extMode = p1, d1, true, "Wide"
                    end
                end
            end

            if extOk and extPath and #extPath >= 2 and extDistOut >= 320 then
                local spliced = {}
                for i = 1, #trimmed do
                    spliced[#spliced + 1] = trimmed[i]
                end
                for i = 2, #extPath do
                    local pt = extPath[i]
                    local prev = spliced[#spliced]
                    if (pt.x - prev.x)^2 + (pt.z - prev.z)^2 >= 100 then
                        spliced[#spliced + 1] = pt
                    end
                end
                if State.Waypoint and not opts.ignoreWaypoint and tailToWp and tailToWp <= extDist + 250 then
                    local lastPt = spliced[#spliced]
                    if lastPt and math.sqrt((State.Waypoint.x - lastPt.x)^2 + (State.Waypoint.z - lastPt.z)^2) > 35 then
                        spliced[#spliced + 1] = { x = State.Waypoint.x, z = State.Waypoint.z }
                    end
                end
                State.Route = spliced
                State.RouteMode = extMode
                State.RouteDist = targetDist or (curHealth.remLen + extDistOut)
                State.RouteBlocked = false
                State.RouteNodesVisited = extExp
                State.RouteCurvature, State.RouteStraightDist = computePathCurvature(spliced)
                State.RouteCommittedUntil = now + (denseField and ROUTE_COMMIT_DENSE or ROUTE_COMMIT_NORMAL)
                State.RouteHoldReason = "Ext"
                State.RouteAt = os.clock()
                State.RouteComputeMs = (os.clock() - tExt0) * 1000
                State.LastTargetDirX, State.LastTargetDirZ, State.LastGoalKey, State.LastCfgSig = goalDirX, goalDirZ, goalKey, cfgSig
                local rx, rz = samplePurePursuit(startPos, spliced, lookDist)
                if rx and rz then return rx, rz, spliced end
                return goalDirX, goalDirZ, spliced
            else
                -- Extension encountered a dead-end wall past tailEnd: immediately trigger full early avoidance replan!
                deadEndReplan = true
            end
        end
    end

    local t0 = os.clock()
    State.RouteAt = now
    State.LastTargetDirX, State.LastTargetDirZ, State.LastGoalKey, State.LastCfgSig = goalDirX, goalDirZ, goalKey, cfgSig

    -- Forward-cone gap gates with sticky gap lock
    local gates = findNavigableGaps(startPos, goalDirX, goalDirZ, profile, snap, cfg)

    -- FAST STRAIGHT-LINE FIRST (up to 2,400 st horizon with corridor prefilter!)
    local checkLen = math.min(targetDist or PLANNER_TUNING.horizonLen, PLANNER_TUNING.horizonLen)
    local endX, endZ = startPos.X + goalDirX * checkLen, startPos.Z + goalDirZ * checkLen
    local straightClear = hasLOS(startPos.X, startPos.Z, endX, endZ, profile, snap, effMargin, includeCam, false, cfg, nil)
    if straightClear then
        local straightPath = {
            { x = startPos.X, z = startPos.Z },
            { x = startPos.X + goalDirX * (checkLen * 0.5), z = startPos.Z + goalDirZ * (checkLen * 0.5) },
            { x = endX, z = endZ },
        }
        local switched = (State.RouteMode ~= "Direct")
        State.Route = straightPath
        State.RouteMode = "Direct"
        State.RouteDist = targetDist or checkLen
        State.RouteBlocked = false
        State.RouteNodesVisited = 0
        State.RouteCurvature = 0
        State.RouteStraightDist = checkLen
        State.CommittedSide = 0
        State.RouteCommittedUntil = now + (denseField and 0.90 or 0.55)
        State.RouteHoldReason = "Clear"
        if switched and not cfgChanged then State.RouteSwitchCount = State.RouteSwitchCount + 1 end
        State.RouteComputeMs = (os.clock() - t0) * 1000
        return goalDirX, goalDirZ, straightPath
    end

    -- 3-Tier Beast Planner Cascade:
    -- Tier 1: Hybrid A* (kinematic (x, z, heading) arcs + Min-Heap + SDF + Velocity Obstacles!)
    local startLx = tonumber(opts.lx) or goalDirX
    local startLz = tonumber(opts.lz) or goalDirZ
    local slm = math.sqrt(startLx * startLx + startLz * startLz)
    if slm > 0.001 then startLx, startLz = startLx / slm, startLz / slm else startLx, startLz = goalDirX, goalDirZ end

    local bestPath, bestDist, bestOk, bestExp, mode = nil, math.huge, false, 0, "HybridA*"
    local yieldFn = opts.yieldFn
    local hp, hd, hok, hexp, hdet = runHybridAStar(startPos.X, startPos.Z, startLx, startLz, goalDirX, goalDirZ, targetDist, profile, snap, effMargin, includeCam, cfg, dangerCtx, State.CommittedSide, speedNow, yieldFn)
    bestPath, bestDist, bestOk, bestExp, mode = hp, hd, hok, hexp, "HybridA*"

    -- Tier 2: Expanded Grid A* (3,400 st = 340m horizon with Min-Heap + SDF + VO) if Hybrid A* couldn't complete
    if (not hok) or hdet > 1.48 then
        sdfSyncStamp(snap, cfg, effMargin, includeCam, false, hw)
        local p1, d1, ok1, exp1, detour1 = runAStar(startPos.X, startPos.Z, goalDirX, goalDirZ, targetDist, profile, snap, effMargin, includeCam, ASTAR_WIDE_STEP, ASTAR_WIDE_HALF, ASTAR_WIDE_EXPAND, false, cfg, dangerCtx, State.CommittedSide, speedNow, yieldFn)
        bestExp = bestExp + exp1
        if (ok1 and not hok) or (ok1 and d1 < hd * 0.90) then
            bestPath, bestDist, bestOk, mode = p1, d1, ok1, "Wide"
            hdet = detour1
        end
    end

    -- Tier 3: Fine 50st Gap-Threading A* + exact hull check only when boxed, high detour (>1.55x), or clear forward gap!
    local hasFwdGap = (#gates > 0 and gates[1].dist < 1200 and (gates[1].fwdDot or 0) >= 0.72)
    if (not bestOk) or hdet > 1.55 or (hasFwdGap and hdet > 1.25) then
        local gDirX, gDirZ = goalDirX, goalDirZ
        if hasFwdGap then
            local g = gates[1]
            local tx, tz = g.x - startPos.X, g.z - startPos.Z
            local gm = math.sqrt(tx * tx + tz * tz)
            if gm > 10 then gDirX, gDirZ = tx / gm, tz / gm end
        end
        sdfSyncStamp(snap, cfg, math.min(effMargin, 10), includeCam, true, hw)
        local p2, d2, ok2, exp2 = runAStar(startPos.X, startPos.Z, gDirX, gDirZ, targetDist, profile, snap, math.min(effMargin, 10), includeCam, ASTAR_FINE_STEP, ASTAR_FINE_HALF, ASTAR_FINE_EXPAND, true, cfg, dangerCtx, State.CommittedSide, speedNow, yieldFn)
        bestExp = bestExp + exp2
        if (ok2 and not bestOk) or (ok2 and d2 > 80 and d2 < bestDist * 0.90) or (not bestOk and #p2 > #bestPath) then
            bestPath, bestDist, bestOk, mode = p2, d2, ok2, "Gap"
        end
    end

    if State.Waypoint and not opts.ignoreWaypoint then
        local last = bestPath[#bestPath]
        if last and math.sqrt((State.Waypoint.x - last.x)^2 + (State.Waypoint.z - last.z)^2) < 900 then
            bestPath[#bestPath + 1] = { x = State.Waypoint.x, z = State.Waypoint.z }
        end
    end

    -- ANTI-THRASHING SWITCH GATE: If existing route is still clear & safe (and not a dead-end escape), refuse minor/side-flipping replacements!
    local candSide = dominantTurnSide(startPos.X, startPos.Z, goalDirX, goalDirZ, bestPath)
    if curHealth and curHealth.valid and not cfgChanged and not opts.force and not deadEndReplan and curHealth.remLen >= 220 then
        local candCost = scoreCandidatePath(bestPath, profile, snap, (mode == "Gap") and math.min(effMargin, 10) or effMargin, includeCam, (mode == "Gap"), cfg, dangerCtx)
        local flipPen = (candSide ~= 0 and State.CommittedSide ~= 0 and candSide ~= State.CommittedSide) and ROUTE_SIDE_FLIP_PENALTY or 1.0
        local scale = (candCost > 0 and curHealth.remLen > 10) and (curHealth.remLen / math.max(bestDist, 10)) or 1.0
        local normCandCost = candCost * scale * flipPen
        if normCandCost >= curHealth.remCost * ROUTE_SWITCH_RATIO then
            State.Route = curHealth.trimmed
            State.RouteCommittedUntil = now + (denseField and 1.15 or 0.75)
            State.RouteHoldReason = "Hyst"
            State.RouteComputeMs = (os.clock() - t0) * 1000
            local rx, rz = samplePurePursuit(startPos, State.Route, lookDist)
            if rx and rz then return rx, rz, State.Route end
            return goalDirX, goalDirZ, State.Route
        end
    end

    local oldLast = (#State.Route >= 2) and State.Route[#State.Route] or nil
    local newLast = bestPath[#bestPath]
    local endShift = (oldLast and newLast) and math.sqrt((newLast.x - oldLast.x)^2 + (newLast.z - oldLast.z)^2) or 999
    local meaningfulSwitch = (#State.Route >= 2) and (not cfgChanged) and (
        mode ~= State.RouteMode
        or (candSide ~= 0 and State.CommittedSide ~= 0 and candSide ~= State.CommittedSide)
        or endShift > 220
    )
    if meaningfulSwitch then
        State.RouteSwitchCount = State.RouteSwitchCount + 1
    end
    State.Route = bestPath
    State.RouteMode = mode
    State.RouteDist = targetDist or bestDist
    State.RouteBlocked = not bestOk
    State.RouteNodesVisited = bestExp
    State.RouteCurvature, State.RouteStraightDist = computePathCurvature(bestPath)
    State.CommittedSide = candSide
    State.RouteCommittedUntil = now + (denseField and ROUTE_COMMIT_DENSE or ROUTE_COMMIT_NORMAL)
    State.RouteHoldReason = cfgChanged and "Cfg" or (deadEndReplan and "DeadEnd" or ((curHealth and curHealth.blocked) and "Blk" or "New"))
    State.RouteAt = os.clock()
    State.RouteComputeMs = (os.clock() - t0) * 1000

    local rx, rz = samplePurePursuit(startPos, bestPath, lookDist)
    if rx and rz then return rx, rz, bestPath end
    return goalDirX, goalDirZ, bestPath
end

function Map3D.GetPlannerStats()
    return {
        mode = State.RouteMode,
        ms = State.RouteComputeMs,
        nodes = State.RouteNodesVisited,
        curvDeg = State.RouteCurvature,
        straightDist = State.RouteStraightDist,
        switches = State.RouteSwitchCount,
        sdfEntries = State.SdfCount,
        sdfHits = State.SdfHits,
        sdfMisses = State.SdfMisses,
        playersShown = State.OtherPlayerShown,
        hasOwnAvatar = State.OwnPlayerClone ~= nil,
        hasOwnBoat = State.OwnBoatClone ~= nil,
    }
end

function Map3D.UpdateNavState(payload)
    State.Nav = payload
end

-- ==============================================================================
-- 3D VIEWPORTFRAME BUILDER (Real Waves + Real World + Click-to-Navigate UI)
-- ==============================================================================
local function dangerRouteColor(wx, wz, isGap, isRev)
    if isRev then return Color3.fromRGB(255, 58, 58) end
    if isGap then return Color3.fromRGB(0, 255, 240) end
    local lvl = 0
    local sw = getSeaWaves()
    if sw and type(sw.getDanger) == "function" then
        local okD, rd = pcall(sw.getDanger, wx, wz)
        if okD and type(rd) == "number" and rd == rd then
            local d600 = rd * 600
            if d600 >= 500 then lvl = 6
            elseif d600 >= 400 then lvl = 5
            elseif d600 >= 300 then lvl = 4
            elseif d600 >= 240 then lvl = 3
            elseif d600 >= 160 then lvl = 2
            elseif d600 >= 80 then lvl = 1
            else lvl = 0 end
        end
    end
    if lvl >= 6 then return Color3.fromRGB(255, 18, 72)      -- Extreme (Lv6): Rojo carmesi vivo
    elseif lvl == 5 then return Color3.fromRGB(235, 16, 168) -- Lv5: Magenta intenso
    elseif lvl == 4 then return Color3.fromRGB(255, 110, 0)  -- Lv4: Naranja vivo
    elseif lvl == 3 then return Color3.fromRGB(255, 204, 0)  -- Lv3: Amarillo oro intenso
    elseif lvl == 2 then return Color3.fromRGB(124, 52, 255) -- Lv2: Violeta profundo
    else return Color3.fromRGB(168, 28, 255)                 -- Lv0-1 (agua segura/azul): Morado intenso de alto contraste!
    end
end

local function makePart(parent, name, color, transparency, material)
    local p = Instance.new("Part")
    p.Name = name
    p.Anchored = true
    p.CanCollide = false
    p.CanTouch = false
    p.CanQuery = false
    p.CastShadow = false
    p.Color = color
    p.Transparency = transparency or 0
    p.Material = material or Enum.Material.SmoothPlastic
    p.Size = Vector3.new(1, 1, 1)
    p.CFrame = HIDE_CF
    p.Parent = parent
    return p
end

local function makeCyl(parent, name, color, transparency, material)
    local p = makePart(parent, name, color, transparency, material)
    p.Shape = Enum.PartType.Cylinder
    return p
end

local function setBeam(part, ax, ay, az, bx, by, bz, thick)
    local a, b = Vector3.new(ax, ay, az), Vector3.new(bx, by, bz)
    local len = (b - a).Magnitude
    if len < 1 then part.CFrame = HIDE_CF; return end
    part.Size = Vector3.new(thick, thick, len)
    part.CFrame = CFrame.lookAt((a + b) * 0.5, b)
end

local function setCylBeam(part, ax, ay, az, bx, by, bz, dia, pad)
    local dx, dy, dz = bx - ax, by - ay, bz - az
    local len = math.sqrt(dx * dx + dy * dy + dz * dz)
    if len < 0.8 then hidePart(part); return false end
    local sz = Vector3.new(len + (pad or 0), dia, dia)
    if part.Size ~= sz then part.Size = sz end
    part.CFrame = CFrame.lookAt(Vector3.new((ax + bx) * 0.5, (ay + by) * 0.5, (az + bz) * 0.5), Vector3.new(bx, by, bz)) * CFrame.Angles(0, math.pi * 0.5, 0)
    return true
end

local function setRibbonBeam(part, ax, ay, az, bx, by, bz, width, height, pad)
    local dx, dy, dz = bx - ax, by - ay, bz - az
    local len = math.sqrt(dx * dx + dy * dy + dz * dz)
    if len < 0.8 then hidePart(part); return false end
    local sz = Vector3.new(width, height, len + (pad or 0))
    if part.Size ~= sz then part.Size = sz end
    part.CFrame = CFrame.lookAt(Vector3.new((ax + bx) * 0.5, (ay + by) * 0.5, (az + bz) * 0.5), Vector3.new(bx, by, bz))
    return true
end

local function initPools(worldModel)
    local pools = {}
    local function mk(key, count, fn)
        local arr = table.create(count)
        for i = 1, count do arr[i] = fn(i) end
        pools[key] = arr
    end
    -- Off-tree pool allocation (Parent = nil until visible -> cuts WorldModel tree by ~59%!)
    mk("farReefs", POOL_LIMITS.farReefs, function(i) return makeCyl(nil, "Reef_" .. i, Color3.fromRGB(108, 118, 128), 0.14, Enum.Material.Slate) end)
    mk("obbs", POOL_LIMITS.obbs, function(i) return makePart(nil, "WallOBB_" .. i, Color3.fromRGB(115, 112, 110), 0.18, Enum.Material.Slate) end)
    mk("camBlocks", POOL_LIMITS.camBlocks, function(i) return makePart(nil, "CamDyn_" .. i, Color3.fromRGB(72, 208, 182), 0.35, Enum.Material.SmoothPlastic) end)
    mk("landPlates", POOL_LIMITS.landPlates, function(i) return makePart(nil, "Land_" .. i, Color3.fromRGB(86, 162, 92), 0.25, Enum.Material.Grass) end)
    mk("isles", POOL_LIMITS.isles, function(i) return makeCyl(nil, "Isle_" .. i, Color3.fromRGB(86, 162, 92), 0.26, Enum.Material.Grass) end)
    mk("hazards", POOL_LIMITS.hazards, function(i) return makeCyl(nil, "Haz_" .. i, Color3.fromRGB(190, 82, 255), 0.35, Enum.Material.Neon) end)
    mk("beacons", POOL_LIMITS.beacons, function(i) return makeCyl(nil, "Beacon_" .. i, Color3.fromRGB(255, 68, 88), 0.36, Enum.Material.Neon) end)
    mk("playerBeacons", POOL_LIMITS.playerBeacons, function(i) return makeCyl(nil, "PlayerPin_" .. i, Color3.fromRGB(64, 255, 198), 0.25, Enum.Material.Neon) end)
    mk("routeSegs", POOL_LIMITS.routeSegs, function(i) return makeCyl(nil, "RouteSeg_" .. i, Color3.fromRGB(168, 28, 255), 0.0, Enum.Material.Neon) end)
    mk("routeGlow", POOL_LIMITS.routeGlow, function(i) return makePart(nil, "RouteGlow_" .. i, Color3.fromRGB(92, 10, 180), 0.42, Enum.Material.SmoothPlastic) end)
    mk("routeChevrons", POOL_LIMITS.routeChevrons, function(i)
        local p = Instance.new("WedgePart")
        p.Name = "RouteChev_" .. i
        p.Anchored = true; p.CanCollide = false; p.CanTouch = false; p.CanQuery = false; p.CastShadow = false
        p.Color = Color3.fromRGB(246, 224, 255)
        p.Material = Enum.Material.Neon
        p.Transparency = 0.02
        p.Size = Vector3.new(18, 2.2, 18)
        p.Parent = nil
        return p
    end)
    mk("routeEnd", POOL_LIMITS.routeEnd, function(i)
        local p = makePart(nil, "RouteEnd_" .. i, Color3.fromRGB(244, 200, 255), 0.05, Enum.Material.Neon)
        p.Shape = Enum.PartType.Ball
        return p
    end)
    mk("predArcSegs", POOL_LIMITS.predArcSegs, function(i) return makePart(nil, "PredArc_" .. i, Color3.fromRGB(255, 234, 72), 0.16, Enum.Material.Neon) end)
    mk("harborSegs", POOL_LIMITS.harborSegs, function(i) return makeCyl(nil, "HarborSeg_" .. i, Color3.fromRGB(64, 218, 255), 0.08, Enum.Material.Neon) end)
    mk("gapPosts", POOL_LIMITS.gapPosts, function(i) return makeCyl(nil, "GapPost_" .. i, Color3.fromRGB(255, 224, 72), 0.10, Enum.Material.Neon) end)
    mk("gapBars", POOL_LIMITS.gapBars, function(i) return makePart(nil, "GapBar_" .. i, Color3.fromRGB(92, 255, 232), 0.14, Enum.Material.Neon) end)
    mk("rings", POOL_LIMITS.rings, function(i) return makeCyl(worldModel, "RangeRing_" .. i, Color3.fromRGB(165, 222, 255), 0.88, Enum.Material.Neon) end)
    State.Pools = pools

    -- Live 13x13 animated Blox Fruits wave tiles (Transparency strictly unchanged per user request!)
    local tiles = table.create(WAVE_N * WAVE_N)
    local idx = 0
    for gx = -WAVE_HALF, WAVE_HALF do
        for gz = -WAVE_HALF, WAVE_HALF do
            idx = idx + 1
            local t = makePart(worldModel, "WaveTile_" .. idx, OCEAN_BASE_COLOR, 0.24, Enum.Material.SmoothPlastic)
            t.Size = Vector3.new(WAVE_STEP - 2, 3, WAVE_STEP - 2)
            tiles[idx] = { part = t, gx = gx, gz = gz }
        end
    end
    State.WaveTiles = tiles

    local dyn = {}
    dyn.seaApron = makePart(worldModel, "OceanApron", OCEAN_DEEP_COLOR, 0.08, Enum.Material.SmoothPlastic)
    dyn.seaApron.Size = Vector3.new(2048, 1, 2048)
    local sm = Instance.new("SpecialMesh", dyn.seaApron)
    sm.MeshType = Enum.MeshType.Brick
    sm.Scale = Vector3.new(5.5, 1, 5.5)

    dyn.boatFallback = makePart(nil, "OwnBoatFallback", Color3.fromRGB(235, 248, 255), 0.0, Enum.Material.SmoothPlastic)
    dyn.hullRing = makePart(worldModel, "HullSafetyBox", Color3.fromRGB(64, 215, 255), 0.72, Enum.Material.Neon)
    dyn.bowArrowShaft = makePart(worldModel, "BowArrowShaft", Color3.fromRGB(72, 255, 132), 0.04, Enum.Material.Neon)
    dyn.bowArrowHead = Instance.new("WedgePart")
    dyn.bowArrowHead.Anchored = true; dyn.bowArrowHead.CanCollide = false; dyn.bowArrowHead.CanTouch = false; dyn.bowArrowHead.CanQuery = false; dyn.bowArrowHead.CastShadow = false
    dyn.bowArrowHead.Color = Color3.fromRGB(190, 255, 205); dyn.bowArrowHead.Material = Enum.Material.Neon
    dyn.bowArrowHead.Size = Vector3.new(34, 8, 38); dyn.bowArrowHead.CFrame = HIDE_CF; dyn.bowArrowHead.Parent = worldModel

    dyn.windArrow = makePart(nil, "WindArrow", Color3.fromRGB(185, 242, 255), 0.25, Enum.Material.Neon)
    dyn.camRayL = makePart(worldModel, "CamL", Color3.fromRGB(130, 248, 255), 0.45, Enum.Material.Neon)
    dyn.camRayR = makePart(worldModel, "CamR", Color3.fromRGB(130, 248, 255), 0.45, Enum.Material.Neon)
    dyn.camRayM = makePart(worldModel, "CamM", Color3.fromRGB(130, 248, 255), 0.72, Enum.Material.Neon)

    -- Click-to-Navigate Waypoint glowing animated beacon
    dyn.wpPillar = makeCyl(nil, "WpPillar", Color3.fromRGB(255, 72, 210), 0.22, Enum.Material.Neon)
    dyn.wpRing = makeCyl(nil, "WpRing", Color3.fromRGB(255, 224, 72), 0.35, Enum.Material.Neon)
    dyn.wpCap = makePart(nil, "WpCap", Color3.fromRGB(255, 240, 120), 0.05, Enum.Material.Neon)
    dyn.wpCap.Shape = Enum.PartType.Ball
    State.Dynamic = dyn
end

local function hidePool(arr, fromIdx)
    if not arr then return end
    local poolMeta = State.PoolMeta
    for i = fromIdx, #arr do
        local p = arr[i]
        if p.Parent ~= nil then
            p.Parent = nil
            if poolMeta then poolMeta[p] = nil end
        end
    end
end

local function updateModeBtns()
    for id, b in pairs(State.ModeBtns) do
        local on = (State.ViewMode == id)
        b.BackgroundColor3 = on and Color3.fromRGB(68, 92, 235) or Color3.fromRGB(30, 34, 48)
        b.TextColor3 = on and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(185, 198, 222)
    end
    if State.AutoZoomBtn then
        State.AutoZoomBtn.BackgroundColor3 = State.AutoZoom and Color3.fromRGB(26, 128, 128) or Color3.fromRGB(30, 34, 48)
        State.AutoZoomBtn.TextColor3 = State.AutoZoom and Color3.fromRGB(235, 255, 255) or Color3.fromRGB(160, 175, 198)
    end
end

local function updateLayerBtns()
    for id, b in pairs(State.LayerBtns) do
        local on = (State.Layers[id] == true)
        b.BackgroundColor3 = on and Color3.fromRGB(32, 128, 108) or Color3.fromRGB(30, 34, 48)
        b.TextColor3 = on and Color3.fromRGB(236, 255, 246) or Color3.fromRGB(150, 162, 184)
    end
end

local function getGuiParent()
    if gethui then local ok, h = pcall(gethui); if ok and h then return h end end
    local okC, cg = pcall(function() return game:GetService("CoreGui") end)
    if okC and cg then return cg end
    return LocalPlayer and LocalPlayer:FindFirstChild("PlayerGui")
end

-- Project click inside ViewportFrame onto the Y = 0 ocean plane -> real world (wx, wz)!
local function handleMapClick(screenPos)
    local vp, cam = State.Viewport, State.Camera
    if not vp or not cam then return end
    local ap, as = vp.AbsolutePosition, vp.AbsoluteSize
    local lx = screenPos.X - ap.X
    local ly = screenPos.Y - ap.Y
    if lx < 0 or ly < 0 or lx > as.X or ly > as.Y then return end

    local ray = cam:ViewportPointToRay(lx, ly)
    -- Intersect horizontal ocean plane Y = 0
    local dy = ray.Direction.Y
    if math.abs(dy) < 0.01 then return end
    local t = -ray.Origin.Y / dy
    if t <= 0 or t > 18000 then return end
    local hitRel = ray.Origin + ray.Direction * t

    local ax = State.AnchorReady and State.AnchorX or nil
    local az = State.AnchorReady and State.AnchorZ or nil
    if not ax or not az then
        local live = Map3D.ReadLiveBoatState()
        ax = (live.pos.Magnitude > 0.1 and live.pos.X) or (State.Nav and State.Nav.pos.X) or 0
        az = (live.pos.Magnitude > 0.1 and live.pos.Z) or (State.Nav and State.Nav.pos.Z) or 0
    end
    local wx = ax + hitRel.X
    local wz = az + hitRel.Z
    Map3D.SetWaypoint(wx, wz, "Destino")
end

local function buildUI()
    if State.Gui and State.Gui.Parent then return State.Gui end
    local parent = getGuiParent()
    if not parent then return nil end

    local gui = Instance.new("ScreenGui")
    gui.Name = "PolarSeaMap3D_UI"
    gui.ResetOnSpawn = false
    gui.IgnoreGuiInset = true
    gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    gui.DisplayOrder = 180
    gui.Parent = parent

    local win = Instance.new("Frame")
    win.Name = "Map3DWindow"
    win.AnchorPoint = Vector2.new(1, 0.5)
    win.Position = UDim2.new(1, -12, 0.5, 0)
    win.Size = UDim2.new(0, State.WinW, 0, State.WinH)
    win.BackgroundColor3 = Color3.fromRGB(12, 16, 25)
    win.BackgroundTransparency = 0.05
    win.BorderSizePixel = 0
    win.Active = true
    win.Draggable = true
    win.Visible = State.Open
    win.Parent = gui
    Instance.new("UICorner", win).CornerRadius = UDim.new(0, 10)
    local stroke = Instance.new("UIStroke", win)
    stroke.Color = Color3.fromRGB(72, 145, 255); stroke.Thickness = 1.4; stroke.Transparency = 0.18

    local header = Instance.new("Frame", win)
    header.Size = UDim2.new(1, 0, 0, 32); header.BackgroundColor3 = Color3.fromRGB(19, 25, 39); header.BorderSizePixel = 0
    Instance.new("UICorner", header).CornerRadius = UDim.new(0, 10)

    local title = Instance.new("TextLabel", header)
    title.BackgroundTransparency = 1; title.Position = UDim2.new(0, 12, 0, 0); title.Size = UDim2.new(1, -245, 1, 0)
    title.Font = Enum.Font.GothamBold; title.TextSize = 13; title.TextXAlignment = Enum.TextXAlignment.Left
    title.TextColor3 = Color3.fromRGB(238, 246, 255); title.Text = "Polar Mapa 3D Real"

    local function mkBtn(txt, px, w, cb)
        local b = Instance.new("TextButton", header)
        b.Position = UDim2.new(1, px, 0, 5); b.Size = UDim2.new(0, w, 0, 22)
        b.BackgroundColor3 = Color3.fromRGB(30, 34, 48); b.BorderSizePixel = 0
        b.Font = Enum.Font.GothamBold; b.TextSize = 10; b.TextColor3 = Color3.fromRGB(224, 236, 255); b.Text = txt
        Instance.new("UICorner", b).CornerRadius = UDim.new(0, 5)
        b.MouseButton1Click:Connect(cb)
        return b
    end
    State.ModeBtns["3D"] = mkBtn("3D", -222, 32, function() State.ViewMode = "3D"; State.Pitch = math.rad(36); updateModeBtns() end)
    State.ModeBtns["TOP"] = mkBtn("TOP", -186, 36, function() State.ViewMode = "TOP"; State.Pitch = math.rad(86); updateModeBtns() end)
    State.ModeBtns["CAM"] = mkBtn("CAM", -146, 36, function() State.ViewMode = "CAM"; State.Pitch = math.rad(32); updateModeBtns() end)
    State.AutoZoomBtn = mkBtn("AUTO", -106, 40, function() State.AutoZoom = not State.AutoZoom; updateModeBtns() end)
    mkBtn("-", -62, 24, function() State.AutoZoom = false; State.Zoom = math.clamp(State.Zoom * 1.25, 220, 3400); updateModeBtns() end)
    mkBtn("+", -34, 24, function() State.AutoZoom = false; State.Zoom = math.clamp(State.Zoom / 1.25, 220, 3400); updateModeBtns() end)
    updateModeBtns()

    local vp = Instance.new("ViewportFrame", win)
    vp.Name = "Viewport3D"
    vp.Position = UDim2.new(0, 8, 0, 38)
    vp.Size = UDim2.new(1, -16, 1, -120)
    vp.BackgroundColor3 = Color3.fromRGB(48, 128, 204)
    vp.BorderSizePixel = 0
    vp.Ambient = Color3.fromRGB(205, 225, 248)
    vp.LightColor = Color3.fromRGB(255, 252, 242)
    vp.LightDirection = Vector3.new(-0.45, -1.0, -0.35)
    vp.Active = true
    Instance.new("UICorner", vp).CornerRadius = UDim.new(0, 8)
    local vpGrad = Instance.new("UIGradient", vp)
    vpGrad.Rotation = 90
    vpGrad.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.fromRGB(165, 220, 255)),
        ColorSequenceKeypoint.new(0.45, Color3.fromRGB(72, 162, 232)),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(16, 68, 130)),
    })

    local wm = Instance.new("WorldModel", vp)
    local cam = Instance.new("Camera", vp)
    cam.FieldOfView = 52
    vp.CurrentCamera = cam

    for _, dir in ipairs({ "N", "E", "S", "W" }) do
        local lbl = Instance.new("TextLabel", vp)
        lbl.AnchorPoint = Vector2.new(0.5, 0.5); lbl.Size = UDim2.new(0, 18, 0, 16)
        lbl.BackgroundColor3 = Color3.fromRGB(10, 18, 30); lbl.BackgroundTransparency = 0.32
        lbl.Font = Enum.Font.GothamBold; lbl.TextSize = 10
        lbl.TextColor3 = (dir == "N") and Color3.fromRGB(255, 110, 100) or Color3.fromRGB(224, 240, 255)
        lbl.Text = dir
        Instance.new("UICorner", lbl).CornerRadius = UDim.new(0, 4)
        State.CompassLabels[dir] = lbl
    end

    local legend = Instance.new("TextLabel", vp)
    legend.BackgroundColor3 = Color3.fromRGB(10, 16, 28); legend.BackgroundTransparency = 0.22
    legend.Position = UDim2.new(0, 8, 0, 8); legend.Size = UDim2.new(0, 264, 0, 18)
    legend.Font = Enum.Font.GothamSemibold; legend.TextSize = 9; legend.TextColor3 = Color3.fromRGB(232, 244, 255)
    legend.Text = " Morado(0-1) Oro(3) Nar(4) Mag(5) Rojo(6) Cian(Gap) "
    Instance.new("UICorner", legend).CornerRadius = UDim.new(0, 4)

    -- Compact live option-sync & route-lock badge
    local syncBadge = Instance.new("TextLabel", vp)
    syncBadge.Position = UDim2.new(0, 8, 0, 29); syncBadge.Size = UDim2.new(0, 395, 0, 16)
    syncBadge.BackgroundColor3 = Color3.fromRGB(12, 22, 38); syncBadge.BackgroundTransparency = 0.24
    syncBadge.Font = Enum.Font.Code; syncBadge.TextSize = 9; syncBadge.TextColor3 = Color3.fromRGB(165, 226, 255)
    syncBadge.TextXAlignment = Enum.TextXAlignment.Left
    syncBadge.Text = " Obj:Lv5 | Ev:ON | M:24st | Init 0.0s | Sw:0"
    Instance.new("UICorner", syncBadge).CornerRadius = UDim.new(0, 4)
    State.SyncBadge = syncBadge

    -- Waypoint action chips (appear when destination is pinned!)
    local wpCancel = Instance.new("TextButton", vp)
    wpCancel.Position = UDim2.new(1, -124, 0, 8); wpCancel.Size = UDim2.new(0, 62, 0, 18)
    wpCancel.BackgroundColor3 = Color3.fromRGB(165, 42, 130); wpCancel.BackgroundTransparency = 0.1
    wpCancel.BorderSizePixel = 0; wpCancel.Font = Enum.Font.GothamBold; wpCancel.TextSize = 10
    wpCancel.TextColor3 = Color3.fromRGB(255, 240, 255); wpCancel.Text = "Quitar WP"
    wpCancel.Visible = (State.Waypoint ~= nil)
    Instance.new("UICorner", wpCancel).CornerRadius = UDim.new(0, 4)
    wpCancel.MouseButton1Click:Connect(function() Map3D.ClearWaypoint(false) end)
    State.WpCancelBtn = wpCancel

    local wpGo = Instance.new("TextButton", vp)
    wpGo.Position = UDim2.new(1, -184, 0, 8); wpGo.Size = UDim2.new(0, 56, 0, 18)
    wpGo.BackgroundColor3 = Color3.fromRGB(32, 165, 92); wpGo.BackgroundTransparency = 0.08
    wpGo.BorderSizePixel = 0; wpGo.Font = Enum.Font.GothamBold; wpGo.TextSize = 10
    wpGo.TextColor3 = Color3.fromRGB(240, 255, 246); wpGo.Text = "Ir (Auto)"
    wpGo.Visible = (State.Waypoint ~= nil)
    Instance.new("UICorner", wpGo).CornerRadius = UDim.new(0, 4)
    wpGo.MouseButton1Click:Connect(function()
        local se = getgenv().PolarSeaEvents
        if se and se.Config then
            se.Config.AutoSail = true
            if se.State and se.State.AutoSailToggle and type(se.State.AutoSailToggle.Set) == "function" then
                pcall(function() se.State.AutoSailToggle:Set(true) end)
            end
        end
    end)
    State.WpGoBtn = wpGo

    local wpBanner = Instance.new("TextLabel", vp)
    wpBanner.Position = UDim2.new(0, 8, 1, -24); wpBanner.Size = UDim2.new(0, 225, 0, 18)
    wpBanner.BackgroundColor3 = Color3.fromRGB(68, 18, 62); wpBanner.BackgroundTransparency = 0.18
    wpBanner.Font = Enum.Font.GothamBold; wpBanner.TextSize = 10; wpBanner.TextColor3 = Color3.fromRGB(255, 220, 250)
    wpBanner.Text = ""; wpBanner.Visible = false
    Instance.new("UICorner", wpBanner).CornerRadius = UDim.new(0, 4)
    State.WpBanner = wpBanner

    local xBtn = Instance.new("TextButton", vp)
    xBtn.Position = UDim2.new(1, -56, 0, 8); xBtn.Size = UDim2.new(0, 48, 0, 18)
    xBtn.BackgroundColor3 = Color3.fromRGB(145, 42, 52); xBtn.BackgroundTransparency = 0.12
    xBtn.BorderSizePixel = 0; xBtn.Font = Enum.Font.GothamBold; xBtn.TextSize = 10
    xBtn.TextColor3 = Color3.fromRGB(255, 238, 238); xBtn.Text = "Cerrar"
    Instance.new("UICorner", xBtn).CornerRadius = UDim.new(0, 4)
    xBtn.MouseButton1Click:Connect(function() Map3D.SetOpen(false) end)

    local layerRow = Instance.new("Frame", win)
    layerRow.BackgroundTransparency = 1; layerRow.Position = UDim2.new(0, 8, 1, -78); layerRow.Size = UDim2.new(1, -16, 0, 22)
    local layout = Instance.new("UIListLayout", layerRow)
    layout.FillDirection = Enum.FillDirection.Horizontal; layout.Padding = UDim.new(0, 4)
    local lDefs = {
        { id = "world", lbl = "Mundo" },
        { id = "rocks", lbl = "Rocas" },
        { id = "waves", lbl = "Olas" },
        { id = "shore", lbl = "Islas" },
        { id = "gaps", lbl = "Gaps" },
        { id = "players", lbl = "Jug" },
        { id = "route", lbl = "Ruta" },
    }
    for _, def in ipairs(lDefs) do
        local b = Instance.new("TextButton", layerRow)
        b.Size = UDim2.new(1 / #lDefs, -3.5, 1, 0); b.BorderSizePixel = 0
        b.Font = Enum.Font.GothamBold; b.TextSize = 10; b.Text = def.lbl
        Instance.new("UICorner", b).CornerRadius = UDim.new(0, 5)
        b.MouseButton1Click:Connect(function() State.Layers[def.id] = not State.Layers[def.id]; updateLayerBtns() end)
        State.LayerBtns[def.id] = b
    end
    updateLayerBtns()

    local hud = Instance.new("TextLabel", win)
    hud.BackgroundColor3 = Color3.fromRGB(19, 25, 39); hud.BorderSizePixel = 0
    hud.Position = UDim2.new(0, 8, 1, -50); hud.Size = UDim2.new(1, -16, 0, 42)
    hud.Font = Enum.Font.Code; hud.TextSize = 10; hud.TextXAlignment = Enum.TextXAlignment.Left
    hud.TextYAlignment = Enum.TextYAlignment.Center; hud.TextWrapped = true
    hud.TextColor3 = Color3.fromRGB(232, 244, 255); hud.Text = "Cargando mundo 3D real..."
    Instance.new("UICorner", hud).CornerRadius = UDim.new(0, 6)
    local pad = Instance.new("UIPadding", hud); pad.PaddingLeft = UDim.new(0, 7); pad.PaddingRight = UDim.new(0, 7)

    local grip = Instance.new("TextButton", win)
    grip.AnchorPoint = Vector2.new(1, 1); grip.Position = UDim2.new(1, -2, 1, -2); grip.Size = UDim2.new(0, 14, 0, 14)
    grip.BackgroundTransparency = 1; grip.Font = Enum.Font.GothamBold; grip.TextSize = 11
    grip.TextColor3 = Color3.fromRGB(120, 175, 245); grip.Text = "◢"

    table.insert(State.Connections, vp.InputBegan:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
            State.Dragging = true
            State.DownPos = inp.Position
            State.LastDragPos = inp.Position
        end
    end))
    table.insert(State.Connections, grip.InputBegan:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.MouseButton1 then
            State.Resizing = true; State.LastDragPos = inp.Position
        end
    end))
    table.insert(State.Connections, UserInputService.InputEnded:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
            if State.Dragging and State.DownPos and (inp.Position - State.DownPos).Magnitude < 6 then
                pcall(handleMapClick, inp.Position)
            end
            State.Dragging = false; State.Resizing = false; State.DownPos = nil; State.LastDragPos = nil
        end
    end))
    table.insert(State.Connections, UserInputService.InputChanged:Connect(function(inp)
        if not State.LastDragPos then return end
        if inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch then
            local delta = inp.Position - State.LastDragPos
            if State.Resizing then
                State.LastDragPos = inp.Position
                State.WinW = math.clamp(State.WinW + delta.X, 410, 860)
                State.WinH = math.clamp(State.WinH + delta.Y, 340, 720)
                win.Size = UDim2.new(0, State.WinW, 0, State.WinH)
            elseif State.Dragging then
                State.LastDragPos = inp.Position
                State.Yaw = State.Yaw - delta.X * 0.0085
                if State.ViewMode ~= "TOP" then State.Pitch = math.clamp(State.Pitch + delta.Y * 0.007, math.rad(14), math.rad(86)) end
            end
        elseif inp.UserInputType == Enum.UserInputType.MouseWheel and State.Open then
            local mp = UserInputService:GetMouseLocation()
            local ap, as = vp.AbsolutePosition, vp.AbsoluteSize
            if mp.X >= ap.X and mp.X <= ap.X + as.X and mp.Y >= ap.Y and mp.Y <= ap.Y + as.Y then
                State.AutoZoom = false
                State.Zoom = math.clamp(State.Zoom * ((inp.Position.Z > 0) and 0.85 or 1.18), 220, 3400)
                updateModeBtns()
            end
        end
    end))

    initPools(wm)
    State.Gui, State.Window, State.Viewport, State.WorldModel, State.Camera = gui, win, vp, wm, cam
    State.Labels.hud = hud
    return gui
end

-- ==============================================================================
-- SMOOTH WAVE-HUGGING CURVED ROUTE RIBBON (VISUAL ONLY - ZERO LOGIC CHANGES)
-- ==============================================================================
local function sampleWaveRibbonY(wx, wz, baseFn, rogueFn, serverNow, onBoat, wavesOn)
    local baseLift = onBoat and 9.5 or 10.5
    local minY = onBoat and 6.5 or 8.0
    if not wavesOn or (not baseFn and not rogueFn) then return baseLift end
    local h = 0
    if baseFn then
        local bh = baseFn(wx, wz, serverNow)
        if type(bh) == "number" and bh == bh then h = h + bh end
    end
    if rogueFn then
        local rh = rogueFn(wx, wz, serverNow)
        if type(rh) == "number" and rh == rh then h = h + rh end
    end
    return math.max(h * 0.85 + baseLift - 2, minY)
end

-- Catmull-Rom visual spline passing strictly through the real route waypoints
local function catmullRom2D(p0, p1, p2, p3, t)
    local t2 = t * t
    local t3 = t2 * t
    local x = 0.5 * ((2 * p1.x) + (-p0.x + p2.x) * t + (2 * p0.x - 5 * p1.x + 4 * p2.x - p3.x) * t2 + (-p0.x + 3 * p1.x - 3 * p2.x + p3.x) * t3)
    local z = 0.5 * ((2 * p1.z) + (-p0.z + p2.z) * t + (2 * p0.z - 5 * p1.z + 4 * p2.z - p3.z) * t2 + (-p0.z + 3 * p1.z - 3 * p2.z + p3.z) * t3)
    return x, z
end

local function buildVisualRouteSpline(ox, oz, route, isRev, isGap)
    local n = #route
    if n < 2 then return nil end
    local ctrl = table.create(n)
    ctrl[1] = { x = ox, z = oz }
    for i = 2, n do
        local p = route[i]
        local px, pz = p.x, p.z
        local prev = ctrl[#ctrl]
        if (px - prev.x)^2 + (pz - prev.z)^2 >= 9 or i == n then
            ctrl[#ctrl + 1] = { x = px, z = pz }
        end
    end
    local cn = #ctrl
    if cn < 2 then return nil end

    local samples = {}
    local maxPts = POOL_LIMITS.routeSegs + 1
    samples[1] = { x = ctrl[1].x, z = ctrl[1].z, s = 0 }
    local totalLen = 0
    for i = 1, cn - 1 do
        local p1 = ctrl[i]
        local p2 = ctrl[i + 1]
        local dx, dz = p2.x - p1.x, p2.z - p1.z
        local segLen = math.sqrt(dx * dx + dz * dz)
        if segLen >= 1 then
            local p0 = (i > 1) and ctrl[i - 1] or { x = p1.x - dx, z = p1.z - dz }
            local p3 = (i + 2 <= cn) and ctrl[i + 2] or { x = p2.x + dx, z = p2.z + dz }
            local d1x, d1z = p1.x - p0.x, p1.z - p0.z
            local d3x, d3z = p3.x - p2.x, p3.z - p2.z
            local m1 = math.sqrt(d1x * d1x + d1z * d1z)
            local m3 = math.sqrt(d3x * d3x + d3z * d3z)
            local dotIn = (m1 > 1) and ((d1x * dx + d1z * dz) / (m1 * segLen)) or 1
            local dotOut = (m3 > 1) and ((dx * d3x + dz * d3z) / (segLen * m3)) or 1
            local minDot = math.min(dotIn, dotOut)
            local steps
            if minDot < 0.96 then
                steps = math.clamp(math.ceil(segLen / 70), 4, 6)
            elseif minDot < 0.992 then
                steps = math.clamp(math.ceil(segLen / 110), 3, 4)
            else
                steps = math.clamp(math.ceil(segLen / 240), 1, 3)
            end
            for s = 1, steps do
                if #samples >= maxPts then break end
                local t = s / steps
                local sx, sz
                if minDot >= 0.996 then
                    sx, sz = p1.x + dx * t, p1.z + dz * t
                else
                    sx, sz = catmullRom2D(p0, p1, p2, p3, t)
                end
                local prev = samples[#samples]
                local dl = math.sqrt((sx - prev.x)^2 + (sz - prev.z)^2)
                if dl >= 1 then
                    totalLen = totalLen + dl
                    samples[#samples + 1] = { x = sx, z = sz, s = totalLen }
                end
            end
            if #samples >= maxPts then break end
        end
    end
    if #samples < 2 then return nil end

    local colors = table.create(#samples - 1)
    for i = 2, #samples do
        local a, b = samples[i - 1], samples[i]
        colors[i - 1] = dangerRouteColor((a.x + b.x) * 0.5, (a.z + b.z) * 0.5, isGap, isRev)
    end
    return { pts = samples, colors = colors, totalLen = totalLen }
end

function Map3D.UpdateRouteVisuals(force)
    if not State.Open or not State.Viewport or not State.Pools or not State.Pools.routeSegs then return end
    local now = os.clock()
    local routeChanged = (State.RouteAt ~= State.RouteVisualAt)
    if not force and not routeChanged and (now - State.LastRouteRenderAt) < 0.025 then return end
    State.LastRouteRenderAt = now

    local pools = State.Pools
    local nav = State.Nav
    local rSegIdx, rChIdx, hSegIdx, endShown = 0, 0, 0, false

    if State.Layers.route then
        local ox, oz = State.LastOriginX, State.LastOriginZ
        local hrp = LocalPlayer and LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
        if hrp then
            ox, oz = hrp.Position.X, hrp.Position.Z
        elseif nav and nav.pos then
            ox, oz = nav.pos.X, nav.pos.Z
        end
        local ax = State.AnchorReady and State.AnchorX or ox
        local az = State.AnchorReady and State.AnchorZ or oz
        local onBoat = State.LastOnBoat
        local isRev = State.LastIsRev
        local isGap = State.LastIsGap
        local route = State.Route

        if #route >= 2 then
            local p2 = route[2]
            local spPrev = State.RouteSplineCache
            local movedStart = (not spPrev)
                or (math.abs(ox - (spPrev.ox or 0)) > 14)
                or (math.abs(oz - (spPrev.oz or 0)) > 14)
            local metaChanged = (not spPrev)
                or spPrev.rAt ~= State.RouteAt
                or spPrev.rn ~= #route
                or spPrev.isRev ~= isRev
                or spPrev.isGap ~= isGap
                or math.abs((spPrev.p2x or 0) - p2.x) > 10
                or math.abs((spPrev.p2z or 0) - p2.z) > 10
            if routeChanged or movedStart or metaChanged then
                local sp = buildVisualRouteSpline(ox, oz, route, isRev, isGap)
                if sp then
                    sp.ox, sp.oz = ox, oz
                    sp.rAt, sp.rn, sp.isRev, sp.isGap, sp.p2x, sp.p2z = State.RouteAt, #route, isRev, isGap, p2.x, p2.z
                    State.RouteSplineCache = sp
                else
                    State.RouteSplineCache = nil
                end
                State.RouteVisualAt = State.RouteAt
            end

            local sp = State.RouteSplineCache
            if sp and sp.pts and #sp.pts >= 2 then
                local pts = sp.pts
                local cols = sp.colors
                local sw = getSeaWaves()
                local baseFn = sw and type(sw.getBaseHeight) == "function" and sw.getBaseHeight or nil
                local rogueFn = sw and type(sw.getRogueHeight) == "function" and sw.getRogueHeight or nil
                local serverNow = workspace:GetServerTimeNow()
                local wavesOn = State.Layers.waves
                local wm = State.WorldModel
                local coreDia = onBoat and 9.6 or 6.2
                local glowW = onBoat and 32.0 or 18.0
                local glowH = onBoat and 1.4 or 0.9
                local chevSz = onBoat and Vector3.new(22, 3.6, 26) or Vector3.new(13, 2.2, 16)
                local chevLift = onBoat and 4.4 or 3.0

                table.clear(scratchYs)
                local ys = scratchYs
                pcall(function()
                    for i = 1, #pts do
                        local pt = pts[i]
                        local wx = (i == 1) and ox or pt.x
                        local wz = (i == 1) and oz or pt.z
                        ys[i] = sampleWaveRibbonY(wx, wz, baseFn, rogueFn, serverNow, onBoat, wavesOn)
                    end
                end)

                for i = 2, #pts do
                    if rSegIdx >= POOL_LIMITS.routeSegs then break end
                    local a, b = pts[i - 1], pts[i]
                    local rx = (i == 2) and ox or a.x
                    local rz = (i == 2) and oz or a.z
                    local ay, by = ys[i - 1] or (onBoat and 9.5 or 10.5), ys[i] or (onBoat and 9.5 or 10.5)
                    local segCol = cols[i - 1] or Color3.fromRGB(168, 28, 255)
                    local haloCol = segCol:Lerp(Color3.new(0, 0, 0), 0.42)
                    rSegIdx = rSegIdx + 1
                    local coreP = pools.routeSegs[rSegIdx]
                    if coreP.Color ~= segCol then coreP.Color = segCol end
                    if setCylBeam(coreP, rx - ax, ay, rz - az, b.x - ax, by, b.z - az, coreDia, coreDia * 0.55) then
                        showPart(coreP, wm)
                    end
                    local glowP = pools.routeGlow[rSegIdx]
                    if glowP then
                        if glowP.Color ~= haloCol then glowP.Color = haloCol end
                        if setRibbonBeam(glowP, rx - ax, ay - 2.6, rz - az, b.x - ax, by - 2.6, b.z - az, glowW, glowH, glowW * 0.35) then
                            showPart(glowP, wm)
                        end
                    end
                end

                -- Flowing directional chevrons evenly spaced by real arc-length along the smooth curve
                local totalLen = sp.totalLen or 0
                if totalLen >= 40 then
                    local spacing = onBoat and 145 or 60
                    local nChev = math.clamp(math.floor(totalLen / spacing), 2, POOL_LIMITS.routeChevrons)
                    spacing = totalLen / nChev
                    local flowSpeed = onBoat and 185 or 72
                    local offset = (now * flowSpeed) % spacing
                    local segIdx = 2
                    for c = 0, nChev - 1 do
                        if rChIdx >= POOL_LIMITS.routeChevrons then break end
                        local targetS = c * spacing + offset
                        while segIdx < #pts and pts[segIdx].s < targetS do
                            segIdx = segIdx + 1
                        end
                        local a, b = pts[segIdx - 1], pts[segIdx]
                        local span = math.max(b.s - a.s, 0.001)
                        local alpha = math.clamp((targetS - a.s) / span, 0, 1)
                        local rx = (segIdx == 2) and ox or a.x
                        local rz = (segIdx == 2) and oz or a.z
                        local ya = ys[segIdx - 1] or 9.5
                        local yb = ys[segIdx] or 9.5
                        local px = rx + (b.x - rx) * alpha - ax
                        local pz = rz + (b.z - rz) * alpha - az
                        local py = ya + (yb - ya) * alpha + chevLift
                        local tx, tz = b.x - rx, b.z - rz
                        local ty = yb - ya
                        if (tx * tx + tz * tz) > 0.25 then
                            rChIdx = rChIdx + 1
                            local chev = pools.routeChevrons[rChIdx]
                            local col = cols[segIdx - 1] or Color3.fromRGB(168, 28, 255)
                            local wantCol = isGap and Color3.fromRGB(0, 255, 240) or col:Lerp(Color3.new(1, 1, 1), 0.72)
                            if chev.Size ~= chevSz then chev.Size = chevSz end
                            if chev.Color ~= wantCol then chev.Color = wantCol end
                            chev.CFrame = CFrame.lookAt(Vector3.new(px, py, pz), Vector3.new(px + tx, py + ty, pz + tz))
                            showPart(chev, wm)
                        end
                    end
                end

                -- Crisp endpoint node at the end of the real curve
                local lastPt = pts[#pts]
                local endP = pools.routeEnd and pools.routeEnd[1]
                if endP then
                    local pulse = 1 + math.sin(now * 6) * 0.22
                    local eDia = (onBoat and 14 or 7) * pulse
                    local wantEndCol = cols[#cols] or Color3.fromRGB(168, 28, 255)
                    if endP.Color ~= wantEndCol then endP.Color = wantEndCol end
                    endP.Size = Vector3.new(eDia, eDia, eDia)
                    endP.CFrame = CFrame.new(lastPt.x - ax, ys[#pts] or 9.5, lastPt.z - az)
                    showPart(endP, wm)
                    endShown = true
                end
            end
        end

        if nav and nav.harborPath and #nav.harborPath >= 2 then
            local wm = State.WorldModel
            local hp = nav.harborPath
            for i = 2, #hp do
                if hSegIdx >= POOL_LIMITS.harborSegs then break end
                local a, b = hp[i - 1], hp[i]
                local rx = (typeof(a) == "Vector3") and a.X or a.x
                local rz = (typeof(a) == "Vector3") and a.Z or a.z
                local qx = (typeof(b) == "Vector3") and b.X or b.x
                local qz = (typeof(b) == "Vector3") and b.Z or b.z
                if rx and rz and qx and qz then
                    hSegIdx = hSegIdx + 1
                    local hP = pools.harborSegs[hSegIdx]
                    if setCylBeam(hP, rx - ax, 11, rz - az, qx - ax, 11, qz - az, 6.0, 3.0) then
                        showPart(hP, wm)
                    end
                end
            end
        end
    end

    hidePool(pools.routeSegs, rSegIdx + 1)
    if pools.routeGlow then hidePool(pools.routeGlow, rSegIdx + 1) end
    hidePool(pools.routeChevrons, rChIdx + 1)
    if pools.routeEnd and not endShown then hidePool(pools.routeEnd, 1) end
    hidePool(pools.harborSegs, hSegIdx + 1)
end

-- ==============================================================================
-- LIVE 20 Hz DIGITAL-TWIN RENDERER
-- ==============================================================================
function Map3D.Render()
    if not State.Open or not State.Viewport or not State.Camera then return end
    local now = os.clock()
    if (now - State.LastRenderAt) < RENDER_INTERVAL then return end
    State.LastRenderAt = now

    local live = Map3D.ReadLiveBoatState()
    local nav = State.Nav
    local pos = (live.pos.Magnitude > 0.1) and live.pos or (nav and nav.pos)
    if not pos then return end
    local ox, oy, oz = pos.X, -4, pos.Z

    -- World-origin rebasing: shift camera instead of rewriting ~900 static CFrames at 20 Hz!
    if (not State.AnchorReady) or math.abs(ox - State.AnchorX) > 420 or math.abs(oz - State.AnchorZ) > 420 then
        State.AnchorX, State.AnchorZ, State.AnchorReady = ox, oz, true
        State.AnchorGen = (State.AnchorGen or 0) + 1
        State.LastRingX, State.LastRingZ = math.huge, math.huge
    end
    local ax, az = State.AnchorX, State.AnchorZ
    local bx, bz = ox - ax, oz - az
    local anchorGen = State.AnchorGen
    local poolMeta = State.PoolMeta

    -- Sync subtle day/night lighting while keeping map crisp & readable!
    local clockT = Lighting.ClockTime or 12
    local isNight = (clockT < 6 or clockT > 18.5)
    State.Viewport.Ambient = isNight and Color3.fromRGB(142, 168, 212) or Color3.fromRGB(205, 225, 248)
    State.Viewport.LightColor = isNight and Color3.fromRGB(210, 228, 255) or Color3.fromRGB(255, 252, 240)

    local cfg = Map3D.GetSyncedConfig()
    local snap
    if nav and nav.snap and (now - (nav.at or 0)) < 0.7 and (not cfg.avoidRocks or nav.snap.reefs) then
        snap = nav.snap
    else
        if (not State.SnapshotCache.snap) or (now - State.SnapshotCache.at) >= 0.55 then
            State.SnapshotCache.snap = Map3D.BuildSnapshot(pos, HORIZON_RADIUS, cfg)
            State.SnapshotCache.at = now
        end
        snap = State.SnapshotCache.snap
    end

    local lv = live.pose and live.pose.LookVector or Vector3.new(0, 0, -1)
    local lx, lz = (nav and nav.lx) or lv.X, (nav and nav.lz) or lv.Z
    local lm = math.sqrt(lx * lx + lz * lz)
    if lm > 0.001 then lx, lz = lx / lm, lz / lm else lx, lz = 0, -1 end

    -- SINGLE SOURCE OF TRUTH: while AutoSail+A* is driving, NEVER overwrite State.Route from Render()!
    -- Preview runs time-budgeted (<= 3ms/frame) in background coroutine: 3-10x faster visuals with zero frame spikes!
    if State.Layers.route and not State.PreviewPlanning and ((not nav) or (not cfg.autoSail) or (not cfg.avoidHazards) or (not cfg.useAStar) or (now - (nav.at or 0)) > 1.2) then
        local pxDir, pzDir
        if nav and nav.exitingHarbor and nav.harborExitX and nav.harborExitZ and (now - (nav.at or 0)) < 2.0 and not State.Waypoint then
            pxDir, pzDir = nav.harborExitX, nav.harborExitZ
        else
            pxDir, pzDir = previewHeadingVector(pos, cfg)
        end
        State.PreviewPlanning = true
        local pPos, pProf, pSnap, pMargin, pSpd, pCfg, pLx, pLz = pos, live.profile, snap, cfg.navMargin, live.speed, cfg, lx, lz
        task.spawn(function()
            local sliceStart = os.clock()
            local previewYield = function()
                if (os.clock() - sliceStart) >= PLANNER_TUNING.previewSliceSec then
                    task.wait()
                    sliceStart = os.clock()
                end
            end
            local okP, errP = pcall(Map3D.PlanRoute, pPos, pxDir, pzDir, pProf, pSnap, pMargin, {
                includeCam = pCfg.camScan, speed = pSpd, cfg = pCfg, lx = pLx, lz = pLz, yieldFn = previewYield,
            })
            State.PreviewPlanning = false
            if not okP then warn("[Polar Map3D] Preview plan warning: " .. tostring(errP)) end
        end)
    end

    local pools, dyn, wm = State.Pools, State.Dynamic, State.WorldModel

    -- 1. LIVE ANIMATED BLOX FRUITS OCEAN WAVES (1 outer pcall instead of 338/tick; Transparency untouched per #6!)
    local apronCF = CFrame.new(bx, -28, bz)
    if State.LastApronCF ~= apronCF then State.LastApronCF = apronCF; dyn.seaApron.CFrame = apronCF end
    local sw = getSeaWaves()
    local baseFn = sw and type(sw.getBaseHeight) == "function" and sw.getBaseHeight or nil
    local rogueFn = sw and type(sw.getRogueHeight) == "function" and sw.getRogueHeight or nil
    local serverNow = workspace:GetServerTimeNow()
    local snapX = math.floor(ox / WAVE_STEP) * WAVE_STEP
    local snapZ = math.floor(oz / WAVE_STEP) * WAVE_STEP
    local waveTiles = State.WaveTiles
    if State.Layers.waves then
        pcall(function()
            for i = 1, #waveTiles do
                local tile = waveTiles[i]
                local p = tile.part
                local wx = snapX + tile.gx * WAVE_STEP
                local wz = snapZ + tile.gz * WAVE_STEP
                local h = 0
                if baseFn then
                    local bh = baseFn(wx, wz, serverNow)
                    if type(bh) == "number" and bh == bh then h = h + bh end
                end
                if rogueFn then
                    local rh = rogueFn(wx, wz, serverNow)
                    if type(rh) == "number" and rh == rh then h = h + rh end
                end
                local crest = math.clamp((h + 2) / 14, 0, 1)
                if math.abs((tile.lastCrest or -1) - crest) > 0.015 then
                    tile.lastCrest = crest
                    p.Color = OCEAN_BASE_COLOR:Lerp(OCEAN_CREST_COLOR, crest * 0.62)
                    p.Transparency = 0.28 - crest * 0.12
                end
                local wy = h * 0.85 - 2
                local rx, rz = wx - ax, wz - az
                if tile.lastRX ~= rx or tile.lastRZ ~= rz or math.abs((tile.lastY or -999) - wy) > 0.08 then
                    tile.lastRX, tile.lastRZ, tile.lastY = rx, rz, wy
                    p.CFrame = CFrame.new(rx, wy, rz)
                end
            end
        end)
    else
        for i = 1, #waveTiles do
            local tile = waveTiles[i]
            local p = tile.part
            if tile.lastCrest ~= -2 then
                tile.lastCrest = -2
                p.Color = OCEAN_BASE_COLOR
                p.Transparency = 0.24
            end
            local rx, rz = bx + tile.gx * WAVE_STEP, bz + tile.gz * WAVE_STEP
            if tile.lastRX ~= rx or tile.lastRZ ~= rz or tile.lastY ~= -2 then
                tile.lastRX, tile.lastRZ, tile.lastY = rx, rz, -2
                p.CFrame = CFrame.new(rx, -2, rz)
            end
        end
    end

    if math.abs(bx - State.LastRingX) > 0.15 or math.abs(bz - State.LastRingZ) > 0.15 then
        State.LastRingX, State.LastRingZ = bx, bz
        local ringRadii = { 250, 500, 1000, 2000 }
        for i = 1, POOL_LIMITS.rings do
            local r = ringRadii[i]
            local p = pools.rings[i]
            if not poolMeta[p] then
                p.Size = Vector3.new(0.6, r * 2, r * 2)
                poolMeta[p] = true
            end
            p.CFrame = CFrame.new(bx, 1.0, bz) * CFrame.Angles(0, 0, math.rad(90))
        end
    end

    -- 2. REAL CLONED SHIP SKIN + REAL PLAYER AVATAR/SKIN + OTHER PLAYERS + BOATS + SEA CREATURES!
    -- Helper keeps Shirt/Pants/BodyColors/Accessories/Face intact (handles char.Archivable = false!)
    local function cloneAvatarForViewport(srcChar, nameTag)
        if not srcChar or not srcChar.Parent then return nil end
        local wasArch = srcChar.Archivable
        pcall(function() srcChar.Archivable = true end)
        local okC, cl = pcall(function() return srcChar:Clone() end)
        pcall(function() srcChar.Archivable = wasArch end)
        if not okC or not cl then return nil end
        cl.Name = nameTag
        local okP, sp = pcall(function() return srcChar:GetPivot() end)
        local toRemove = {}
        for _, d in ipairs(cl:GetDescendants()) do
            if d:IsA("Humanoid") then
                pcall(function()
                    d.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
                    d.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
                    d.BreakJointsOnDeath = false
                    d.RequiresNeck = false
                    d.EvaluateStateMachine = false
                end)
            elseif STRIP_CLASSES[d.ClassName] then
                toRemove[#toRemove + 1] = d
            elseif d:IsA("BasePart") then
                d.Anchored = true
                d.CanCollide = false
                d.CanTouch = false
                d.CanQuery = false
                d.CastShadow = false
                if okP and typeof(sp) == "CFrame" then
                    d.CFrame = sp:ToObjectSpace(d.CFrame)
                end
            end
        end
        for i = 1, #toRemove do pcall(function() toRemove[i]:Destroy() end) end
        cl.PrimaryPart = nil
        cl.WorldPivot = CFrame.new()
        cl.Parent = wm
        return cl
    end

    local prof = live.profile
    local myChar = LocalPlayer and LocalPlayer.Character
    local onBoat = (live.boat ~= nil and live.boat.Parent ~= nil)
    local boatClone = ensureOwnBoatClone(live.boat, wm)
    if boatClone and live.pose then
        pivotModelIfChanged(boatClone, CFrame.new(bx, live.pose.Position.Y - oy, bz) * live.pose.Rotation)
        hidePart(dyn.boatFallback)
    else
        hidePart(dyn.boatFallback)
    end

    -- Own real avatar skin (visible both on foot AND standing/driving on boat deck!)
    if State.Layers.players and myChar and myChar.Parent then
        if State.OwnPlayerSrc ~= myChar or not State.OwnPlayerClone or State.OwnPlayerClone.Parent ~= wm then
            if State.OwnPlayerClone then pcall(function() State.OwnPlayerClone:Destroy() end) end
            State.OwnPlayerClone = cloneAvatarForViewport(myChar, "OwnAvatarDigitalTwin")
            State.OwnPlayerSrc = myChar
            State.ModelPivotMeta[State.OwnPlayerClone] = nil
        end
        if State.OwnPlayerClone then
            local okCP, cpv = pcall(function() return myChar:GetPivot() end)
            if okCP and typeof(cpv) == "CFrame" then
                local ay = onBoat and (cpv.Position.Y - oy) or math.max(cpv.Position.Y - oy, 8)
                pivotModelIfChanged(State.OwnPlayerClone, CFrame.new(cpv.Position.X - ax, ay, cpv.Position.Z - az) * cpv.Rotation)
            end
        end
    elseif State.OwnPlayerClone then
        pcall(function() State.OwnPlayerClone:Destroy() end)
        State.OwnPlayerClone, State.OwnPlayerSrc = nil, nil
    end

    -- Other nearby real players (clones their exact avatars + distant cyan beacon!)
    table.clear(scratchBeacons)
    local otherPlayerBeacons = scratchBeacons
    local pShown = 0
    if State.Layers.players then
        table.clear(scratchPList)
        local pList = scratchPList
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= LocalPlayer and plr.Character and plr.Character.Parent then
                local okP, pv = pcall(function() return plr.Character:GetPivot() end)
                if okP and typeof(pv) == "CFrame" then
                    local d = math.sqrt((pv.Position.X - ox)^2 + (pv.Position.Z - oz)^2)
                    if d <= 3400 then
                        pList[#pList + 1] = { char = plr.Character, pv = pv, d = d, name = plr.Name }
                    end
                end
            end
        end
        table.sort(pList, function(a, b) return a.d < b.d end)
        table.clear(scratchSeenChars)
        local seenChars = scratchSeenChars
        for i = 1, math.min(OTHER_PLAYER_CAP, #pList) do
            local item = pList[i]
            seenChars[item.char] = true
            local cl = State.OtherPlayerClones[item.char]
            if not cl or not cl.Parent then
                cl = cloneAvatarForViewport(item.char, "Player_" .. item.name)
                if cl then
                    State.OtherPlayerClones[item.char] = cl
                    State.ModelPivotMeta[cl] = nil
                end
            end
            if cl then
                pShown = pShown + 1
                local pv = item.pv
                pivotModelIfChanged(cl, CFrame.new(pv.Position.X - ax, pv.Position.Y - oy, pv.Position.Z - az) * pv.Rotation)
                otherPlayerBeacons[#otherPlayerBeacons + 1] = item
            end
        end
        for src, cl in pairs(State.OtherPlayerClones) do
            if not seenChars[src] or not src.Parent then
                pcall(function() cl:Destroy() end)
                State.OtherPlayerClones[src] = nil
            end
        end
    else
        for src, cl in pairs(State.OtherPlayerClones) do
            pcall(function() cl:Destroy() end)
            State.OtherPlayerClones[src] = nil
        end
    end
    State.OtherPlayerShown = pShown

    local pPinIdx = 0
    for i = 1, #otherPlayerBeacons do
        if pPinIdx >= POOL_LIMITS.playerBeacons then break end
        local it = otherPlayerBeacons[i]
        if it.d > 140 then
            pPinIdx = pPinIdx + 1
            local pv = it.pv.Position
            local p = pools.playerBeacons[pPinIdx]
            local sz = Vector3.new(120, 12, 12)
            if p.Size ~= sz then p.Size = sz end
            p.CFrame = CFrame.new(pv.X - ax, (pv.Y - oy) + 75, pv.Z - az) * CFrame.Angles(0, 0, math.rad(90))
            showPart(p, wm)
        end
    end
    hidePool(pools.playerBeacons, pPinIdx + 1)

    local yawCF = CFrame.lookAt(Vector3.new(bx, 2.2, bz), Vector3.new(bx + lx * 10, 2.2, bz + lz * 10))
    local margin = cfg.navMargin or (nav and nav.margin) or 24
    local wantHullCol = onBoat
        and (cfg.avoidHazards and Color3.fromRGB(64, 215, 255) or Color3.fromRGB(165, 175, 195))
        or Color3.fromRGB(64, 255, 198)
    local wantHullTrans = onBoat and (cfg.avoidHazards and 0.70 or 0.84) or 0.62
    local wantHullSz = onBoat and Vector3.new(prof.width + margin * 2, 1.5, prof.length + margin) or Vector3.new(26, 1.2, 26)
    if dyn.hullRing.Color ~= wantHullCol then dyn.hullRing.Color = wantHullCol end
    if dyn.hullRing.Transparency ~= wantHullTrans then dyn.hullRing.Transparency = wantHullTrans end
    if dyn.hullRing.Size ~= wantHullSz then dyn.hullRing.Size = wantHullSz end
    if dyn.hullRing.CFrame ~= yawCF then dyn.hullRing.CFrame = yawCF end

    table.clear(scratchBoats)
    local boatsList = scratchBoats
    local boatsF = workspace:FindFirstChild("Boats")
    if boatsF then
        for _, b in ipairs(boatsF:GetChildren()) do
            if b ~= live.boat and b:IsA("Model") then
                local okP, pv = pcall(function() return b:GetPivot() end)
                if okP and pv then
                    local d = math.sqrt((pv.Position.X - ox)^2 + (pv.Position.Z - oz)^2)
                    if d <= 2600 then boatsList[#boatsList + 1] = { model = b, pv = pv, d = d } end
                end
            end
        end
        table.sort(boatsList, function(a, b) return a.d < b.d end)
    end
    updateModelPool(boatsList, State.OtherBoatClones, OTHER_BOAT_CAP, ax, oy, az, wm, "OtherBoat_")

    table.clear(scratchCreatures)
    local creatureList = scratchCreatures
    local sbF = workspace:FindFirstChild("SeaBeasts")
    if sbF then
        for _, sb in ipairs(sbF:GetChildren()) do
            if sb:IsA("Model") then
                local okP, pv = pcall(function() return sb:GetPivot() end)
                if okP and pv then
                    local d = math.sqrt((pv.Position.X - ox)^2 + (pv.Position.Z - oz)^2)
                    if d <= 3200 then creatureList[#creatureList + 1] = { model = sb, pv = pv, d = d } end
                end
            end
        end
    end
    local enF = workspace:FindFirstChild("Enemies")
    if enF then
        for _, e in ipairs(enF:GetChildren()) do
            local nm = string.lower(e.Name)
            if e:IsA("Model") and (nm:find("terror", 1, true) or nm:find("leviathan", 1, true) or nm:find("gravelhead", 1, true)) then
                local okP, pv = pcall(function() return e:GetPivot() end)
                if okP and pv then
                    local d = math.sqrt((pv.Position.X - ox)^2 + (pv.Position.Z - oz)^2)
                    if d <= 3200 then creatureList[#creatureList + 1] = { model = e, pv = pv, d = d } end
                end
            end
        end
    end
    table.sort(creatureList, function(a, b) return a.d < b.d end)
    updateModelPool(creatureList, State.CreatureClones, SEA_CREATURE_CAP, ax, oy, az, wm, "Creature_")

    -- 3. REAL 3D WORLD CLONES (Tiki/Buildings/Cliffs/Trees/Docks/Textured Meshes!)
    local rCam = workspace.CurrentCamera
    updateRealWorldClones(ox, oy, oz, rCam and rCam.CFrame.LookVector or Vector3.new(lx, 0, lz), wm, ax, az, anchorGen)
    local realRocks = updateRealRockClones(ox, oy, oz, wm, ax, az, anchorGen)

    -- 4. BOLD BOW GUIDANCE ARROW & REAL CURVED TRAJECTORY PREDICTION ARC
    local speed = live.speed
    local steerCmd = (nav and tonumber(nav.steer)) or 0
    local planStatus = (nav and nav.status) or live.mode or "Libre"
    local isRev = (planStatus == "Reversa" or planStatus == "Pivote salida")
    local isGap = (State.RouteMode == "Gap" or planStatus:find("Canal", 1, true))
    local guidX = (nav and nav.targetX) or lx
    local guidZ = (nav and nav.targetZ) or lz
    if #State.Route >= 2 then
        local dx, dz = State.Route[2].x - ox, State.Route[2].z - oz
        local dm = math.sqrt(dx * dx + dz * dz)
        if dm > 15 then guidX, guidZ = dx / dm, dz / dm end
    end
    local arrowColor = dangerRouteColor(ox + guidX * 160, oz + guidZ * 160, false, isRev)
    local arrowLen = onBoat and math.clamp(math.max(speed * 2.2, 165), 165, 340) or 90
    local arrowThick = onBoat and 12.5 or 6.0
    local arrowY = onBoat and 34 or 22
    dyn.bowArrowShaft.Color = onBoat and arrowColor or Color3.fromRGB(64, 255, 198)
    dyn.bowArrowHead.Color = onBoat and arrowColor or Color3.fromRGB(160, 255, 224)
    dyn.bowArrowHead.Size = onBoat and Vector3.new(34, 8, 38) or Vector3.new(18, 5, 22)
    setBeam(dyn.bowArrowShaft, bx, arrowY, bz, bx + guidX * arrowLen, arrowY, bz + guidZ * arrowLen, arrowThick)
    dyn.bowArrowHead.CFrame = CFrame.lookAt(Vector3.new(bx + guidX * (arrowLen + (onBoat and 14 or 8)), arrowY, bz + guidZ * (arrowLen + (onBoat and 14 or 8))), Vector3.new(bx + guidX * (arrowLen + 60), arrowY, bz + guidZ * (arrowLen + 60)))

    -- Predicted curved hull path over next ~3.5s using REAL live sailing.steer yaw rate (only when on boat!)
    local pSegIdx = 0
    if onBoat then
        local simX, simZ, simLx, simLz = bx, bz, lx, lz
        local simSpd = math.max(speed, 75)
        local tr = math.max(prof.turnRadius or 110, 48)
        local dt = 0.28
        local liveRate = (live.steer and math.abs(live.steer) > 0.005) and live.steer or ((steerCmd * simSpd) / tr)
        local dAng = math.clamp(liveRate * dt, -0.45, 0.45)
        for k = 1, POOL_LIMITS.predArcSegs do
            local ca, sa = math.cos(dAng), math.sin(dAng)
            local nlx = simLx * ca + (-simLz) * sa
            local nlz = simLz * ca + simLx * sa
            local nx = simX + nlx * simSpd * dt
            local nz = simZ + nlz * simSpd * dt
            pSegIdx = pSegIdx + 1
            local pSeg = pools.predArcSegs[pSegIdx]
            setBeam(pSeg, simX, 20, simZ, nx, 20, nz, 5.5)
            showPart(pSeg, wm)
            simX, simZ, simLx, simLz = nx, nz, nlx, nlz
        end
    end
    hidePool(pools.predArcSegs, pSegIdx + 1)

    -- Wind arrow + camera FOV cone
    if live.wind.Magnitude > 0.05 then
        local wu = live.wind.Unit
        setBeam(dyn.windArrow, bx, 42, bz, bx + wu.X * 180, 42, bz + wu.Z * 180, 3.5)
        showPart(dyn.windArrow, wm)
    else
        hidePart(dyn.windArrow)
    end
    if rCam then
        local cl = rCam.CFrame.LookVector
        local clx, clz = cl.X, cl.Z
        local cm = math.sqrt(clx * clx + clz * clz)
        if cm > 0.001 then clx, clz = clx / cm, clz / cm else clx, clz = lx, lz end
        local halfFov = math.rad(math.clamp((rCam.FieldOfView or 70) * 0.54, 22, 48))
        local cLen = math.clamp(State.Zoom * 0.65, 340, 820)
        local function rot(x, z, a) return x * math.cos(a) - z * math.sin(a), x * math.sin(a) + z * math.cos(a) end
        local ldx, ldz = rot(clx, clz, -halfFov)
        local rdx, rdz = rot(clx, clz, halfFov)
        setBeam(dyn.camRayL, bx, 36, bz, bx + ldx * cLen, 36, bz + ldz * cLen, 3)
        setBeam(dyn.camRayR, bx, 36, bz, bx + rdx * cLen, 36, bz + rdz * cLen, 3)
        setBeam(dyn.camRayM, bx + ldx * cLen, 36, bz + ldz * cLen, bx + rdx * cLen, 36, bz + rdz * cLen, 2.2)
    end

    -- 5. Closest threat tracking + far analytical reefs / giant OBBs (zero-write when anchored & unchanged!)
    local closestD, closestLbl, closestDir = math.huge, "Libre", ""
    local function noteThreat(d, lbl, dx, dz)
        if d < closestD then closestD, closestLbl, closestDir = math.max(d, 0), lbl, cardinalDir(dx, dz) end
    end

    local reefIdx = 0
    if State.Layers.rocks and snap and snap.reefs then
        for i = 1, #snap.reefs do
            local rf = snap.reefs[i]
            local dx, dz = rf.x - ox, rf.z - oz
            local dist = math.sqrt(dx * dx + dz * dz)
            local r = rf.radius or 20
            local edgeD = dist - r
            noteThreat(edgeD, (r >= 40) and "Muro" or "Roca", dx, dz)
            local covered = false
            if dist < 2450 then
                for k = 1, math.min(#realRocks, 90) do
                    local rr = realRocks[k]
                    if ((rr.x - rf.x)^2 + (rr.z - rf.z)^2) < (math.max(rr.r, r) + 32)^2 then covered = true; break end
                end
            end
            if not covered and reefIdx < POOL_LIMITS.farReefs and dist <= 4400 then
                reefIdx = reefIdx + 1
                local p = pools.farReefs[reefIdx]
                local h = math.clamp((rf.top or 46) - (rf.waist or -4), 28, 260)
                local colHot = (edgeD < 260) and ((r >= 40) and 2 or 1) or 0
                local rx, rz = rf.x - ax, rf.z - az
                local m = poolMeta[p]
                if not m or m.gen ~= anchorGen or m.x ~= rf.x or m.z ~= rf.z or m.h ~= h or m.r ~= r then
                    p.Size = Vector3.new(h, r * 2, r * 2)
                    p.CFrame = CFrame.new(rx, h * 0.5 - 6, rz) * CFrame.Angles(0, 0, math.rad(90))
                    poolMeta[p] = { gen = anchorGen, x = rf.x, z = rf.z, h = h, r = r, col = colHot }
                    p.Color = (colHot == 2) and Color3.fromRGB(220, 72, 60) or ((colHot == 1) and Color3.fromRGB(215, 138, 62) or Color3.fromRGB(108, 118, 128))
                elseif m.col ~= colHot then
                    m.col = colHot
                    p.Color = (colHot == 2) and Color3.fromRGB(220, 72, 60) or ((colHot == 1) and Color3.fromRGB(215, 138, 62) or Color3.fromRGB(108, 118, 128))
                end
                showPart(p, wm)
            end
        end
    end
    hidePool(pools.farReefs, reefIdx + 1)

    local obbIdx = 0
    if State.Layers.rocks and snap and snap.footprints then
        for i = 1, #snap.footprints do
            local fp = snap.footprints[i]
            local dx, dz = fp.x - ox, fp.z - oz
            local dist = math.sqrt(dx * dx + dz * dz)
            local reach = fp.reach or math.max(fp.halfX, fp.halfZ) * 1.42
            local edgeD = footprintDist(ox, oz, fp)
            noteThreat(edgeD, (reach >= 180) and "Muro gigante" or "Roca", dx, dz)
            if obbIdx < POOL_LIMITS.obbs and dist <= 4500 and (dist > 1550 or reach >= 180) then
                obbIdx = obbIdx + 1
                local p = pools.obbs[obbIdx]
                local h = (reach >= 180) and 210 or 72
                local isHot = edgeD < 420
                local isNear = dist <= 1550
                local rx, rz = fp.x - ax, fp.z - az
                local m = poolMeta[p]
                if not m or m.gen ~= anchorGen or m.x ~= fp.x or m.z ~= fp.z or m.h ~= h then
                    p.Size = Vector3.new(math.max(fp.halfX * 2, 14), h, math.max(fp.halfZ * 2, 14))
                    p.CFrame = CFrame.lookAt(Vector3.new(rx, h * 0.5 - 5, rz), Vector3.new(rx + fp.lx, h * 0.5 - 5, rz + fp.lz))
                    p.Color = isHot and Color3.fromRGB(225, 68, 56) or Color3.fromRGB(96, 102, 112)
                    p.Transparency = isNear and 0.72 or 0.22
                    poolMeta[p] = { gen = anchorGen, x = fp.x, z = fp.z, h = h, hot = isHot, near = isNear }
                else
                    if m.hot ~= isHot then m.hot = isHot; p.Color = isHot and Color3.fromRGB(225, 68, 56) or Color3.fromRGB(96, 102, 112) end
                    if m.near ~= isNear then m.near = isNear; p.Transparency = isNear and 0.72 or 0.22 end
                end
                showPart(p, wm)
            end
        end
    end
    hidePool(pools.obbs, obbIdx + 1)

    -- Subtle camera-scanned cells (only shown when real world mesh pool isn't already covering)
    local camIdx = 0
    if State.Layers.world and State.RealWorldShown < 10 then
        for _, c in ipairs(Map3D.GetCamCells()) do
            if camIdx >= POOL_LIMITS.camBlocks then break end
            local dx, dz = c.x - ox, c.z - oz
            local d = math.sqrt(dx * dx + dz * dz)
            if d <= 1800 then
                camIdx = camIdx + 1
                local p = pools.camBlocks[camIdx]
                local m = poolMeta[p]
                if not m or m.gen ~= anchorGen or m.x ~= c.x or m.z ~= c.z then
                    p.Size = Vector3.new(48, 22, 48)
                    p.CFrame = CFrame.new(c.x - ax, 9, c.z - az)
                    poolMeta[p] = { gen = anchorGen, x = c.x, z = c.z }
                end
                showPart(p, wm)
            end
        end
    end
    hidePool(pools.camBlocks, camIdx + 1)

    -- Landplates (hidden right beside boat when real 3D world clones are active!)
    local lIdx, isIdx = 0, 0
    if State.Layers.shore then
        if math.abs(ox) < 25000 and math.abs(oz) < 25000 then
            local spans = ensureLandSpans()
            for i = 1, #spans do
                if lIdx >= POOL_LIMITS.landPlates then break end
                local sp = spans[i]
                local dx, dz = sp.x - ox, sp.z - oz
                local d2 = dx * dx + dz * dz
                if d2 <= 4600^2 and (State.RealWorldShown < 25 or d2 > 1100^2) then
                    lIdx = lIdx + 1
                    local p = pools.landPlates[lIdx]
                    local m = poolMeta[p]
                    if not m or m.gen ~= anchorGen or m.x ~= sp.x or m.z ~= sp.z or m.w ~= sp.w then
                        p.Size = Vector3.new(sp.w, 10, sp.d + 4)
                        p.CFrame = CFrame.new(sp.x - ax, 2, sp.z - az)
                        poolMeta[p] = { gen = anchorGen, x = sp.x, z = sp.z, w = sp.w }
                    end
                    showPart(p, wm)
                end
            end
        end
        for _, isle in ipairs((snap and snap.isles) or {}) do
            if isIdx >= POOL_LIMITS.isles then break end
            local dx, dz = isle.x - ox, isle.z - oz
            if dx * dx + dz * dz <= 4600^2 then
                isIdx = isIdx + 1
                local p = pools.isles[isIdx]
                local m = poolMeta[p]
                if not m or m.gen ~= anchorGen or m.x ~= isle.x or m.z ~= isle.z or m.r ~= isle.r then
                    p.Size = Vector3.new(65, isle.r * 2, isle.r * 2)
                    p.CFrame = CFrame.new(isle.x - ax, 28, isle.z - az) * CFrame.Angles(0, 0, math.rad(90))
                    poolMeta[p] = { gen = anchorGen, x = isle.x, z = isle.z, r = isle.r }
                end
                showPart(p, wm)
            end
        end
    end
    hidePool(pools.landPlates, lIdx + 1)
    hidePool(pools.isles, isIdx + 1)

    -- Dynamic hazards & sea boss beacons
    local hzIdx, bcIdx = 0, 0
    if snap then
        for _, tw in ipairs(snap.twisters or {}) do
            if hzIdx >= POOL_LIMITS.hazards then break end
            hzIdx = hzIdx + 1
            local p = pools.hazards[hzIdx]
            p.Color = Color3.fromRGB(205, 88, 255); p.Size = Vector3.new(190, tw.r * 2, tw.r * 2)
            p.CFrame = CFrame.new(tw.x - ax, 90, tw.z - az) * CFrame.Angles(0, 0, math.rad(90))
            showPart(p, wm)
            noteThreat(math.sqrt((tw.x - ox)^2 + (tw.z - oz)^2), "Twister", tw.x - ox, tw.z - oz)
        end
        for _, v in ipairs(snap.vortices or {}) do
            if hzIdx >= POOL_LIMITS.hazards then break end
            hzIdx = hzIdx + 1
            local p = pools.hazards[hzIdx]
            p.Color = Color3.fromRGB(255, 65, 195); p.Size = Vector3.new(14, v.r * 2, v.r * 2)
            p.CFrame = CFrame.new(v.x - ax, 4, v.z - az) * CFrame.Angles(0, 0, math.rad(90))
            showPart(p, wm)
        end
        for _, w in ipairs(snap.waves or {}) do
            if hzIdx >= POOL_LIMITS.hazards then break end
            hzIdx = hzIdx + 1
            local p = pools.hazards[hzIdx]
            p.Color = Color3.fromRGB(220, 245, 255); p.Size = Vector3.new(w.height or 55, 34, w.halfLen * 2)
            p.CFrame = CFrame.lookAt(Vector3.new(w.x - ax, 26, w.z - az), Vector3.new(w.x - ax + (w.dirX or 0), 26, w.z - az + (w.dirZ or 1)))
            showPart(p, wm)
        end
        for _, th in ipairs(snap.threats or {}) do
            if hzIdx >= POOL_LIMITS.hazards then break end
            hzIdx = hzIdx + 1
            local p = pools.hazards[hzIdx]
            local tCol = Color3.fromRGB(255, 196, 48)
            if th.kind == "Terrorshark" then tCol = Color3.fromRGB(255, 36, 68)
            elseif th.kind == "SeaBeast" or th.kind == "Leviathan" then tCol = Color3.fromRGB(255, 118, 28)
            elseif th.kind == "KingGravelhead" then tCol = Color3.fromRGB(212, 48, 255)
            elseif th.kind == "EnemyShip" then tCol = Color3.fromRGB(255, 68, 48) end
            local sz = Vector3.new(10, th.r * 2, th.r * 2)
            if p.Color ~= tCol then p.Color = tCol end
            if p.Size ~= sz then p.Size = sz end
            p.CFrame = CFrame.new(th.x - ax, 5, th.z - az) * CFrame.Angles(0, 0, math.rad(90))
            showPart(p, wm)
            noteThreat(math.sqrt((th.x - ox)^2 + (th.z - oz)^2) - th.r, th.label or th.kind, th.x - ox, th.z - oz)
        end
    end
    for _, item in ipairs(creatureList) do
        if bcIdx >= POOL_LIMITS.beacons then break end
        bcIdx = bcIdx + 1
        local p = pools.beacons[bcIdx]
        local pv = item.pv.Position
        p.Size = Vector3.new(260, 34, 34); p.CFrame = CFrame.new(pv.X - ax, 130, pv.Z - az) * CFrame.Angles(0, 0, math.rad(90))
        showPart(p, wm)
        noteThreat(item.d, item.model.Name:sub(1, 12), pv.X - ox, pv.Z - oz)
    end
    hidePool(pools.hazards, hzIdx + 1)
    hidePool(pools.beacons, bcIdx + 1)

    -- Gap gates (only visible when both map layer AND AvoidHazards/NavAvoidRocks are ON!)
    local gPostIdx, gBarIdx = 0, 0
    if State.Layers.gaps and cfg.avoidHazards and cfg.avoidRocks and State.GapGates then
        for i = 1, #State.GapGates do
            if gBarIdx >= POOL_LIMITS.gapBars then break end
            local g = State.GapGates[i]
            gBarIdx = gBarIdx + 1
            local barP = pools.gapBars[gBarIdx]
            local bm = poolMeta[barP]
            if not bm or bm.gen ~= anchorGen or bm.ax ~= g.ax or bm.az ~= g.az or bm.bx ~= g.bx or bm.bz ~= g.bz then
                setBeam(barP, g.ax - ax, 75, g.az - az, g.bx - ax, 75, g.bz - az, 9)
                poolMeta[barP] = { gen = anchorGen, ax = g.ax, az = g.az, bx = g.bx, bz = g.bz }
            end
            showPart(barP, wm)
            if gPostIdx + 1 < POOL_LIMITS.gapPosts then
                gPostIdx = gPostIdx + 1
                local pA = pools.gapPosts[gPostIdx]
                local mA = poolMeta[pA]
                if not mA or mA.gen ~= anchorGen or mA.x ~= g.ax or mA.z ~= g.az then
                    pA.Size = Vector3.new(95, 14, 14)
                    pA.CFrame = CFrame.new(g.ax - ax, 44, g.az - az) * CFrame.Angles(0, 0, math.rad(90))
                    poolMeta[pA] = { gen = anchorGen, x = g.ax, z = g.az }
                end
                showPart(pA, wm)
                gPostIdx = gPostIdx + 1
                local pB = pools.gapPosts[gPostIdx]
                local mB = poolMeta[pB]
                if not mB or mB.gen ~= anchorGen or mB.x ~= g.bx or mB.z ~= g.bz then
                    pB.Size = Vector3.new(95, 14, 14)
                    pB.CFrame = CFrame.new(g.bx - ax, 44, g.bz - az) * CFrame.Angles(0, 0, math.rad(90))
                    poolMeta[pB] = { gen = anchorGen, x = g.bx, z = g.bz }
                end
                showPart(pB, wm)
            end
        end
    end
    hidePool(pools.gapPosts, gPostIdx + 1)
    hidePool(pools.gapBars, gBarIdx + 1)

    -- Sync live route visual state & draw smooth wave-hugging curved ribbon immediately!
    State.LastOriginX = ox
    State.LastOriginZ = oz
    State.LastOnBoat = onBoat
    State.LastIsRev = isRev
    State.LastIsGap = isGap
    Map3D.UpdateRouteVisuals(true)

    -- Clicked Waypoint animated beacon
    if State.Waypoint then
        local wx, wz = State.Waypoint.x - ax, State.Waypoint.z - az
        local wd = math.sqrt((State.Waypoint.x - ox)^2 + (State.Waypoint.z - oz)^2)
        local pulse = 1 + math.sin(now * 5) * 0.25
        dyn.wpPillar.Size = Vector3.new(280, 18, 18)
        dyn.wpPillar.CFrame = CFrame.new(wx, 140, wz) * CFrame.Angles(0, 0, math.rad(90))
        dyn.wpRing.Size = Vector3.new(5, 95 * pulse, 95 * pulse)
        dyn.wpRing.CFrame = CFrame.new(wx, 6, wz) * CFrame.Angles(0, 0, math.rad(90))
        dyn.wpCap.Size = Vector3.new(44, 44, 44)
        dyn.wpCap.CFrame = CFrame.new(wx, 285 + math.sin(now * 4) * 14, wz)
        showPart(dyn.wpPillar, wm); showPart(dyn.wpRing, wm); showPart(dyn.wpCap, wm)
        if State.WpBanner then
            State.WpBanner.Visible = true
            local eta = (speed > 4) and string.format(" | ETA %.0fs", wd / speed) or ""
            State.WpBanner.Text = string.format(" Destino: %s %s%s", fmtMeters(wd), cardinalDir(State.Waypoint.x - ox, State.Waypoint.z - oz), eta)
        end
    else
        hidePart(dyn.wpPillar); hidePart(dyn.wpRing); hidePart(dyn.wpCap)
        if State.WpBanner then State.WpBanner.Visible = false end
    end

    -- Auto-zoom & camera orbit (closer & crisper on foot so your avatar skin pops!)
    if State.AutoZoom and not State.Resizing then
        local wantZ = onBoat
            and math.clamp(480 + speed * 4.2, 520, 1950)
            or math.clamp(115 + speed * 1.15, 115, 240)
        if State.Waypoint then
            local wd = math.sqrt((State.Waypoint.x - ox)^2 + (State.Waypoint.z - oz)^2)
            wantZ = math.clamp(math.max(wantZ, wd * 0.9), onBoat and 520 or 160, 2600)
        end
        State.Zoom = State.Zoom + (wantZ - State.Zoom) * 0.16
    end
    local yaw = State.Yaw
    if State.ViewMode == "CAM" and rCam then
        local cl = rCam.CFrame.LookVector
        yaw = math.atan2(-cl.X, -cl.Z)
    elseif State.ViewMode == "3D" and not State.Dragging and speed > 6 then
        local tYaw = math.atan2(-lx, -lz)
        State.Yaw = State.Yaw + math.atan2(math.sin(tYaw - State.Yaw), math.cos(tYaw - State.Yaw)) * 0.16
        yaw = State.Yaw
    end
    local cp = math.cos(State.Pitch)
    State.Camera.CFrame = CFrame.lookAt(Vector3.new(bx + math.sin(yaw) * cp * State.Zoom, math.sin(State.Pitch) * State.Zoom, bz + math.cos(yaw) * cp * State.Zoom), Vector3.new(bx, 16, bz))

    -- Compass projection
    local vpSz = State.Viewport.AbsoluteSize
    local compR = math.clamp(State.Zoom * 0.72, 260, 1200)
    for dir, wp in pairs({ N = Vector3.new(bx, 8, bz - compR), E = Vector3.new(bx + compR, 8, bz), S = Vector3.new(bx, 8, bz + compR), W = Vector3.new(bx - compR, 8, bz) }) do
        local lbl = State.CompassLabels[dir]
        if lbl then
            local pt, onS = State.Camera:WorldToViewportPoint(wp)
            lbl.Visible = onS and pt.X > 10 and pt.X < vpSz.X - 10 and pt.Y > 28 and pt.Y < vpSz.Y - 10
            if lbl.Visible then lbl.Position = UDim2.new(0, pt.X, 0, pt.Y) end
        end
    end

    -- Telemetry footer + compact live Sync/Lock badge
    if State.SyncBadge then
        local objTxt = State.Waypoint and "WP" or ((cfg.headingMode == "Auto Danger Zone") and ("Lv" .. tostring(cfg.targetDanger)) or cfg.headingMode:sub(1, 5))
        local lockRem = math.max(State.RouteCommittedUntil - now, 0)
        local offLayers = {}
        if not cfg.avoidRocks then offLayers[#offLayers + 1] = "R" end
        if not cfg.avoidIsles then offLayers[#offLayers + 1] = "I" end
        if not cfg.avoidWaves then offLayers[#offLayers + 1] = "O" end
        if not cfg.avoidFalls then offLayers[#offLayers + 1] = "F" end
        if not cfg.avoidShips then offLayers[#offLayers + 1] = "J" end
        local hs = cfg.huntSuppress
        local cazaTxt = ""
        if cfg.hunting and hs then
            local cl = {}
            if hs.TS then cl[#cl + 1] = "TS" end
            if hs.SB then cl[#cl + 1] = "SB" end
            if hs.LV then cl[#cl + 1] = "LV" end
            if hs.KG then cl[#cl + 1] = "KG" end
            if hs.EN then cl[#cl + 1] = "EN" end
            if hs.SH then cl[#cl + 1] = "SH" end
            if hs.FC then cl[#cl + 1] = "FC" end
            if #cl > 0 then cazaTxt = " | Caza:" .. table.concat(cl, ",") end
        end
        local offTxt = (#offLayers > 0) and (" -" .. table.concat(offLayers, "")) or ""
        State.SyncBadge.Text = string.format(
            " Obj:%s | Ev:%s%s%s | M:%dst | %s %.1fs | Sw:%d",
            objTxt, cfg.avoidHazards and "ON" or "OFF", offTxt, cazaTxt, math.floor(cfg.navMargin + 0.5),
            State.RouteHoldReason or "-", lockRem, State.RouteSwitchCount
        )
        State.SyncBadge.TextColor3 = cfg.avoidHazards
            and ((lockRem > 0.05) and Color3.fromRGB(132, 255, 198) or Color3.fromRGB(165, 226, 255))
            or Color3.fromRGB(255, 198, 128)
    end
    State.ClosestDist, State.ClosestLabel, State.ClosestDir = closestD, closestLbl, closestDir
    if State.Labels.hud then
        local danger = (nav and nav.dangerLv) or 0
        if snap and snap.seaMap and type(snap.seaMap.level) == "function" then
            local okL, lv = pcall(snap.seaMap.level, ox, oz)
            if okL and type(lv) == "number" then danger = math.clamp(math.floor(lv), 0, 6) end
        end
        danger = math.clamp(math.floor(tonumber(danger) or 0), 0, 6)
        local spdTxt = (live.maxSpeed > 1) and string.format("%.0f/%.0f", speed, live.maxSpeed) or string.format("%.0f", speed)
        local proxTxt = (closestD < 99999) and string.format("%s %s %s", closestLbl, fmtMeters(closestD), closestDir) or "Libre"
        local gapTxt = (#State.GapGates > 0) and fmtMeters(State.GapGates[1].width) or "--"
        local etaTxt = (speed > 3 and State.RouteDist > 0) and string.format("%.0fs", State.RouteDist / speed) or "--"
        local planStatus = onBoat and ((nav and nav.status) or live.mode or "Libre") or "A pie"
        State.Labels.hud.Text = string.format(
            "Vel: %s st/s | Cruise +%d%% | Viento +%d%% | Lv%d | %s\nMundo:%d Rocas:%d Reefs:%d Jug:%d | %s:%.1fms (%s) | Gap:%s | %s",
            spdTxt, live.cruisePct, math.floor(live.windBoost * 100 + 0.5), danger, planStatus,
            State.RealWorldShown, State.RealRockShown, (snap and snap.reefs) and #snap.reefs or 0,
            State.OtherPlayerShown, State.RouteMode, State.RouteComputeMs, fmtMeters(State.RouteDist), gapTxt, proxTxt
        )
    end
end

local function ensureRenderLoop()
    if State.RenderConn and State.RenderConn.Connected then return end
    State.RenderConn = RunService.RenderStepped:Connect(function()
        if not State.Alive or not State.Open then return end
        local nav = State.Nav
        local cfg = Map3D.GetSyncedConfig()
        if cfg.camScan then
            local char = LocalPlayer and LocalPlayer.Character
            local hrp = char and char:FindFirstChild("HumanoidRootPart")
            pcall(Map3D.ScanCameraViewport, nav and nav.boat, (nav and nav.pos) or (hrp and hrp.Position))
        end
        pcall(Map3D.Render)
        pcall(Map3D.UpdateRouteVisuals, false)
    end)
    table.insert(State.Connections, State.RenderConn)
end

-- ==============================================================================
-- PUBLIC CONTROLS & LIFECYCLE
-- ==============================================================================
function Map3D.SetOpen(open)
    State.Open = (open == true)
    if State.Open then
        State.Alive = true
        ensureRenderLoop()
    end
    local gui = buildUI()
    if gui and State.Window then State.Window.Visible = State.Open end
    if State.Open then State.LastRenderAt = 0; pcall(Map3D.Render) end
end
function Map3D.Toggle() Map3D.SetOpen(not State.Open); return State.Open end
function Map3D.IsOpen() return State.Open end
function Map3D.ClearCache()
    table.clear(State.CamCells); table.clear(State.CamCellList); State.CamCellCount = 0; State.CamDirty = true
    table.clear(State.SdfCache); State.SdfCount = 0; State.SdfStamp = ""
    table.clear(State.Route); table.clear(State.GapGates); State.RouteAt = 0; State.RouteCommittedUntil = 0; State.CommittedSide = 0; State.CommittedGap = nil; State.LastCfgSig = ""; State.LastWorldScanAt = 0
end
function Map3D.Cleanup()
    State.Alive = false; State.Open = false; State.PreviewPlanning = false
    if State.RenderConn then pcall(function() State.RenderConn:Disconnect() end); State.RenderConn = nil end
    for _, c in ipairs(State.Connections) do pcall(function() c:Disconnect() end) end
    for _, c in ipairs(State.RockConns) do pcall(function() c:Disconnect() end) end
    for _, c in ipairs(State.MapConns) do pcall(function() c:Disconnect() end) end
    table.clear(State.Connections); table.clear(State.RockConns); table.clear(State.MapConns)
    for _, arr in pairs(State.Pools) do
        for i = 1, #arr do pcall(function() arr[i]:Destroy() end) end
    end
    for _, p in pairs(State.Dynamic) do pcall(function() p:Destroy() end) end
    for _, cl in pairs(State.RealWorldClones) do pcall(function() cl:Destroy() end) end
    for _, cl in pairs(State.RealRockClones) do pcall(function() cl:Destroy() end) end
    if State.Gui then pcall(function() State.Gui:Destroy() end) end
    State.Gui, State.Window, State.Viewport, State.WorldModel, State.Camera = nil, nil, nil, nil, nil
    State.OwnBoatClone, State.OwnBoatSrc, State.WatchedRockFolder, State.WatchedMapFolder = nil, nil, nil, nil
    State.OwnPlayerClone, State.OwnPlayerSrc = nil, nil
    State.AnchorReady, State.AnchorGen, State.RockDirty = false, 0, true
    State.MapIndexReady, State.MapIndexBuilding = false, false
    State.LastRingX, State.LastRingZ, State.LastApronCF = math.huge, math.huge, nil
    table.clear(State.MapGrid); table.clear(State.MapPartCell)
    table.clear(State.RockParts); table.clear(State.RockPartSet); table.clear(State.RockCands)
    table.clear(State.CloneMeta); table.clear(State.PoolMeta); table.clear(State.ModelPivotMeta)
    table.clear(State.OtherPlayerClones); table.clear(State.SdfCache)
    table.clear(State.RealRockClones); table.clear(State.RealWorldClones)
    table.clear(State.OtherBoatClones); table.clear(State.CreatureClones)
    table.clear(State.Pools); table.clear(State.Dynamic); table.clear(State.WaveTiles)
    State.RealRockCount, State.RealWorldCount, State.SdfCount, State.OtherPlayerShown = 0, 0, 0, 0
    if getgenv().PolarSeaMap3D == Map3D then getgenv().PolarSeaMap3D = nil end
    if getgenv()._PolarSeaMap3DCleanup == Map3D.Cleanup then getgenv()._PolarSeaMap3DCleanup = nil end
    local p = getgenv().Polar
    if p and p.SeaMap3D == Map3D then p.SeaMap3D = nil end
end

ensureRenderLoop()

getgenv().PolarSeaMap3D = Map3D
getgenv()._PolarSeaMap3DCleanup = Map3D.Cleanup
local Polar = getgenv().Polar
if Polar then Polar.SeaMap3D = Map3D end
return Map3D
