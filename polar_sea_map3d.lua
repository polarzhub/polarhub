--[[
    ==============================================================================
    POLAR HUB | 3D TACTICAL MARITIME DIGITAL-TWIN MAP & GAP-THREADING ENGINE (V2)
    Uses Blox Fruits' own live engines directly:
      - RockGenerator.Layout (reefsIn: 600+ real reefs/walls out to 450m+,
        push: exact 0.018ms analytical hull collision check for gap threading!)
      - Workspace.Map.SeaScenery.Rocks (clones up to 220 REAL 3D rock meshes!)
      - Boat:Clone() (clones YOUR EXACT ship skin - Beast Hunter, Sentinel,
        Guardian, Brigade, etc. - with live BoatController.getDrawnPose pitch/roll/yaw!)
      - BoatController (live speed, velocity, maxSpeed, cruise, fuel, lift, mode)
      - Boats.World (live Wind & Drift vectors!)
      - SeaChart.Land (exact RLE island bitmap) & SeaChart.Isles
      - SeaFormations.footprintsIn (giant OBB walls out to 450m+)
      - Live Camera:ScreenPointToRay scanner ONLY for unlisted dynamic geometry
        (Mirage/Kitsune/Prehistoric islands, Lairs, Tiki piers, shipwrecks)
      - Dual-Resolution A* + Explicit Navigable Gap-Gate Finder (Cyan/Gold gates!)
    ==============================================================================
]]

if type(getgenv()._PolarSeaMap3DCleanup) == "function" then
    pcall(getgenv()._PolarSeaMap3DCleanup)
end

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local LocalPlayer = Players.LocalPlayer

local Map3D = {}
Map3D._version = "2.0.0"

-- ==============================================================================
-- CONSTANTS & BUDGETS
-- ==============================================================================
local CELL_SIZE = 56
local CAM_TTL = 40
local CAM_MAX_CELLS = 140
local MAX_RAY_DIST = 2200
local HORIZON_RADIUS = 4500          -- 450 m exact early detection!
local REAL_ROCK_CAP = 260            -- virtually all streamed SeaScenery rock meshes 1:1!
local REAL_ROCK_CLONES_PER_TICK = 32 -- smooth zero-stutter streaming
local OTHER_BOAT_CAP = 5
local RENDER_INTERVAL = 0.05         -- 20 Hz buttery smooth digital twin
local SCAN_INTERVAL = 0.06
local ASTAR_REPLAN_SEC = 0.35

-- Dual-resolution A*: wide sweep (pass 1) + razor-sharp gap-threading (pass 2)
local ASTAR_WIDE_STEP = 95
local ASTAR_WIDE_HALF = 17           -- 35x35 grid -> ~3,230 x 3,230 st tactical horizon
local ASTAR_WIDE_EXPAND = 820
local ASTAR_FINE_STEP = 50
local ASTAR_FINE_HALF = 20           -- 41x41 grid -> ~2,000 x 2,000 st gap precision
local ASTAR_FINE_EXPAND = 1150

local HIDE_CF = CFrame.new(0, -18000, 0)

local POOL_LIMITS = {
    farReefs = 150,                  -- distant Layout.reefsIn spires (150m-450m)
    obbs = 48,                       -- SeaFormations giant OBB walls beyond mesh streaming
    camBlocks = 80,                  -- unlisted dynamic camera-scanned geometry
    landPlates = 110,                -- decoded SeaChart.Land real island spans
    isles = 18,
    hazards = 24,
    beacons = 16,
    routeSegs = 40,
    routeNodes = 24,
    harborSegs = 18,
    gapPosts = 16,                   -- 8 navigable gap gates x 2 glowing pillars
    gapBars = 8,
    rings = 4,
    compass = 4,                     -- N/E/S/W floating markers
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
    Light = true, PointLight = true, SpotLight = true, SurfaceLight = true,
    Highlight = true, SelectionBox = true,
}

-- ==============================================================================
-- LIVE GAME MODULE RESOLVERS (Lazy & pcall-guarded)
-- ==============================================================================
local Mods = {}
local function getMod(key, fn)
    local m = Mods[key]
    if m ~= nil then return (m ~= false) and m or nil end
    local ok, res = pcall(fn)
    Mods[key] = (ok and res) or false
    return ok and res or nil
end

local function getLayout()
    return getMod("Layout", function() return require(ReplicatedStorage.RockGenerator.Layout) end)
end
local function getSeaFormations()
    return getMod("SeaFormations", function() return require(ReplicatedStorage.Modules.World.SeaFormations) end)
end
local function getSeaMap()
    return getMod("SeaMap", function() return require(ReplicatedStorage.Modules.World.SeaMap) end)
end
local function getSeaChartIsles()
    return getMod("SeaChartIsles", function() return require(ReplicatedStorage.React.Components.SeaChart.Isles) end)
end
local function getSeaChartLand()
    return getMod("SeaChartLand", function() return require(ReplicatedStorage.React.Components.SeaChart.Land) end)
end
local function getSeaChartLogic()
    return getMod("SeaChartLogic", function() return require(ReplicatedStorage.React.Components.SeaChart.Logic) end)
end
local function getBoatController()
    return getMod("BoatController", function() return require(ReplicatedStorage.Controllers.BoatController) end)
end
local function getBoatParams()
    return getMod("BoatParams", function() return require(ReplicatedStorage.Modules.Boats.Params) end)
end
local function getBoatsWorld()
    return getMod("BoatsWorld", function() return require(ReplicatedStorage.Modules.Boats.World) end)
end
local function getSeaWaves()
    return getMod("SeaWaves", function() return require(ReplicatedStorage.Modules.World.SeaWaves) end)
end

-- ==============================================================================
-- STATE
-- ==============================================================================
local State = {
    Open = false,
    ViewMode = "3D",                 -- "3D" | "TOP" | "CAM"
    AutoZoom = true,
    Yaw = 0,
    Pitch = math.rad(34),
    Zoom = 860,
    WinW = 500,
    WinH = 425,
    Layers = {
        rocks = true,
        cam = true,
        shore = true,
        route = true,
        gaps = true,
        events = true,
    },
    Dragging = false,
    Resizing = false,
    LastDragPos = nil,

    -- Unlisted dynamic camera-scanned geometry
    CamCells = {},
    CamCellCount = 0,
    CamCellList = {},
    CamDirty = true,
    ScanCursor = 0,
    LastScanAt = 0,
    LastScanHits = 0,

    -- Real 3D cloned assets
    OwnBoatSrc = nil,
    OwnBoatClone = nil,
    OwnBoatPivotOffset = CFrame.new(),
    OtherBoatClones = {},            -- [srcBoat] = cloneModel
    RealRockClones = {},             -- [srcPart] = clonePart
    RealRockCount = 0,
    RealRockShown = 0,
    WatchedRockFolder = nil,

    -- Decoded SeaChart.Land spans (lazy once)
    LandSpans = nil,

    -- Live A* & Gap Gate state
    Route = {},
    RouteMode = "Wide",
    RouteDist = 0,
    RouteComputeMs = 0,
    RouteAt = 0,
    RouteBlocked = false,
    RouteNodesVisited = 0,
    LastTargetDirX = 0,
    LastTargetDirZ = -1,
    GapGates = {},                   -- { x, z, dirX, dirZ, nx, nz, width, dist }

    -- World snapshot cache (standalone & shared)
    SnapshotCache = { at = 0, snap = nil },
    ReefBuffer = {},
    FpBuffer = {},
    Nav = nil,
    ClosestLabel = "Libre",
    ClosestDist = math.huge,
    ClosestDir = "",

    -- UI refs
    Gui = nil,
    Window = nil,
    Viewport = nil,
    WorldModel = nil,
    Camera = nil,
    Pools = {},
    Dynamic = {},
    Labels = {},
    LayerBtns = {},
    ModeBtns = {},
    AutoZoomBtn = nil,
    CompassLabels = {},
    Connections = {},
    RockConns = {},
    Alive = true,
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

-- ==============================================================================
-- REAL-TIME GAME BOAT TELEMETRY & CLONER (Zero guessed physics!)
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
        while m and m.Parent ~= boatsF do
            m = m.Parent and m.Parent:FindFirstAncestorOfClass("Model")
        end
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
    if not pose and hrp then
        pose = hrp.CFrame
    end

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

    -- Exact Sim.Collision.footprint dimensions
    local width, length, height = 39, 108, 120
    local centerOffset = Vector3.zero
    if params and typeof(params.modelSize) == "Vector3" then
        local ms = params.modelSize
        local fo = typeof(params.frontOffset) == "Vector3" and params.frontOffset or Vector3.new(0, 0, 0)
        local bo = typeof(params.backOffset) == "Vector3" and params.backOffset or Vector3.new(0, 0, 0)
        local fX = math.clamp(1 - fo.X, 0.2, 1.2)
        local bX = math.clamp(1 - bo.X, 0.2, 1.2)
        local fZ = math.clamp(1 - fo.Z, 0.2, 1.3)
        local bZ = math.clamp(1 - bo.Z * 0.75, 0.2, 1.3)
        width = math.clamp(ms.X * math.min(fX, bX), 12, 140)
        length = math.clamp((ms.Z * 0.5) * (fZ + bZ), 24, 380)
        height = math.clamp(ms.Y, 20, 260)
        if typeof(params.centerOffset) == "Vector3" then
            centerOffset = params.centerOffset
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
            centerOffset = centerOffset,
        },
        params = params,
    }
end

local function ensureOwnBoatClone(boat, worldModel)
    if not boat or not boat.Parent then
        if State.OwnBoatClone then
            pcall(function() State.OwnBoatClone:Destroy() end)
            State.OwnBoatClone = nil
            State.OwnBoatSrc = nil
        end
        return nil
    end
    if State.OwnBoatSrc == boat and State.OwnBoatClone and State.OwnBoatClone.Parent == worldModel then
        return State.OwnBoatClone
    end
    if State.OwnBoatClone then
        pcall(function() State.OwnBoatClone:Destroy() end)
        State.OwnBoatClone = nil
    end
    local ok, clone = pcall(function() return boat:Clone() end)
    if not ok or not clone then return nil end
    clone.Name = "OwnBoatDigitalTwin"
    stripCloneForViewport(clone)

    -- Normalize all part CFrames relative to boat:GetPivot() so PivotTo matches DrawnPose 1:1
    local okP, srcPivot = pcall(function() return boat:GetPivot() end)
    if okP and typeof(srcPivot) == "CFrame" then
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
    clone.Parent = worldModel
    State.OwnBoatSrc = boat
    State.OwnBoatClone = clone
    return clone
end

local function updateOtherBoatClones(ownBoat, ox, oy, oz, worldModel)
    local boatsF = workspace:FindFirstChild("Boats")
    if not boatsF or not State.Layers.events then
        for src, cl in pairs(State.OtherBoatClones) do
            pcall(function() cl:Destroy() end)
            State.OtherBoatClones[src] = nil
        end
        return
    end
    local seen = {}
    local cands = {}
    for _, b in ipairs(boatsF:GetChildren()) do
        if b ~= ownBoat and b:IsA("Model") then
            local okP, pv = pcall(function() return b:GetPivot() end)
            if okP and pv then
                local d = math.sqrt((pv.Position.X - ox)^2 + (pv.Position.Z - oz)^2)
                if d <= 2600 then
                    cands[#cands + 1] = { b = b, pv = pv, d = d }
                end
            end
        end
    end
    table.sort(cands, function(a, b) return a.d < b.d end)
    for i = 1, math.min(OTHER_BOAT_CAP, #cands) do
        local item = cands[i]
        local b = item.b
        seen[b] = true
        local cl = State.OtherBoatClones[b]
        if not cl or not cl.Parent then
            local okC, c = pcall(function() return b:Clone() end)
            if okC and c then
                c.Name = "OtherBoat_" .. b.Name
                stripCloneForViewport(c)
                local okSP, sp = pcall(function() return b:GetPivot() end)
                if okSP and sp then
                    for _, d in ipairs(c:GetDescendants()) do
                        if d:IsA("BasePart") then
                            if d.Transparency >= 0.99 then d:Destroy() else d.CFrame = sp:ToObjectSpace(d.CFrame) end
                        end
                    end
                    c.PrimaryPart = nil
                    c.WorldPivot = CFrame.new()
                end
                c.Parent = worldModel
                State.OtherBoatClones[b] = c
                cl = c
            end
        end
        if cl then
            local pv = item.pv
            cl:PivotTo(CFrame.new(pv.Position.X - ox, pv.Position.Y - oy, pv.Position.Z - oz) * pv.Rotation)
        end
    end
    for src, cl in pairs(State.OtherBoatClones) do
        if not seen[src] or not src.Parent then
            pcall(function() cl:Destroy() end)
            State.OtherBoatClones[src] = nil
        end
    end
end

-- ==============================================================================
-- REAL 3D ROCK MESH CLONER (Workspace.Map.SeaScenery.Rocks -> 1:1 silhouettes!)
-- ==============================================================================
local function attachRockWatcher()
    local rf = getRockFolder()
    if rf == State.WatchedRockFolder then return rf end
    for _, c in ipairs(State.RockConns) do pcall(function() c:Disconnect() end) end
    table.clear(State.RockConns)
    State.WatchedRockFolder = rf
    if rf then
        table.insert(State.RockConns, rf.DescendantRemoving:Connect(function(inst)
            local cl = State.RealRockClones[inst]
            if cl then
                pcall(function() cl:Destroy() end)
                State.RealRockClones[inst] = nil
                State.RealRockCount = math.max(State.RealRockCount - 1, 0)
            end
        end))
    end
    return rf
end

local function updateRealRockClones(ox, oy, oz, worldModel)
    if not State.Layers.rocks then
        for _, cl in pairs(State.RealRockClones) do
            cl.CFrame = HIDE_CF
        end
        State.RealRockShown = 0
        return {}
    end

    local rf = attachRockWatcher()
    local keptList = {}
    if not rf then
        State.RealRockShown = 0
        return keptList
    end

    local cands = {}
    for _, d in ipairs(rf:GetDescendants()) do
        if d:IsA("BasePart") and d.Transparency < 0.95 then
            local p = d.Position
            local dx, dz = p.X - ox, p.Z - oz
            local d2 = dx * dx + dz * dz
            if d2 <= 2800 * 2800 then
                cands[#cands + 1] = { part = d, d2 = d2, x = p.X, z = p.Z, r = math.max(d.Size.X, d.Size.Z) * 0.5 }
            end
        end
    end
    table.sort(cands, function(a, b) return a.d2 < b.d2 end)

    local activeSet = {}
    local clonedThisTick = 0
    local shown = 0
    for i = 1, math.min(REAL_ROCK_CAP, #cands) do
        local item = cands[i]
        local src = item.part
        activeSet[src] = true
        keptList[#keptList + 1] = item
        local cl = State.RealRockClones[src]
        if not cl or not cl.Parent then
            if clonedThisTick < REAL_ROCK_CLONES_PER_TICK then
                clonedThisTick = clonedThisTick + 1
                local okC, c = pcall(function() return src:Clone() end)
                if okC and c and c:IsA("BasePart") then
                    c.Anchored = true
                    c.CanCollide = false
                    c.CanTouch = false
                    c.CanQuery = false
                    c.CastShadow = false
                    -- Strip any child decals/sounds/scripts just in case
                    for _, ch in ipairs(c:GetChildren()) do
                        if STRIP_CLASSES[ch.ClassName] then pcall(function() ch:Destroy() end) end
                    end
                    c.Parent = worldModel
                    State.RealRockClones[src] = c
                    State.RealRockCount = State.RealRockCount + 1
                    cl = c
                end
            end
        end
        if cl then
            shown = shown + 1
            local scf = src.CFrame
            cl.CFrame = CFrame.new(scf.Position.X - ox, scf.Position.Y - oy, scf.Position.Z - oz) * scf.Rotation
        end
    end

    -- Hide / evict far or streamed-out clones
    for src, cl in pairs(State.RealRockClones) do
        if not src.Parent then
            pcall(function() cl:Destroy() end)
            State.RealRockClones[src] = nil
            State.RealRockCount = math.max(State.RealRockCount - 1, 0)
        elseif not activeSet[src] then
            if (src.Position - Vector3.new(ox, src.Position.Y, oz)).Magnitude > 3800 then
                pcall(function() cl:Destroy() end)
                State.RealRockClones[src] = nil
                State.RealRockCount = math.max(State.RealRockCount - 1, 0)
            else
                cl.CFrame = HIDE_CF
            end
        end
    end

    State.RealRockShown = shown
    return keptList
end

-- ==============================================================================
-- DECODED SeaChart.Land BITMAP (Exact main-map island silhouettes!)
-- ==============================================================================
local function ensureLandSpans()
    if State.LandSpans ~= nil then return State.LandSpans end
    local scl = getSeaChartLand()
    if not scl or type(scl.ROWS) ~= "string" then
        State.LandSpans = {}
        return State.LandSpans
    end
    local spans = {}
    local cell = scl.CELL or 52
    local baseX = scl.X or -18252
    local baseZ = scl.Z or -15340
    local first = scl.FIRST or 0
    local rows = string.split(scl.ROWS, "\n")
    for r = 1, #rows do
        local line = rows[r]
        if #line > 0 then
            local wz = baseZ + (first + r - 1) * cell
            for a, b in string.gmatch(line, "(%d+)%-(%d+)") do
                local c0, c1 = tonumber(a), tonumber(b)
                if c0 and c1 and c1 >= c0 then
                    local w = (c1 - c0 + 1) * cell
                    local cx = baseX + (c0 + c1) * 0.5 * cell
                    spans[#spans + 1] = { x = cx, z = wz, w = w, d = cell }
                end
            end
        end
    end
    State.LandSpans = spans
    return spans
end

-- ==============================================================================
-- UNIFIED 450m WORLD SNAPSHOT (Layout.reefsIn + SeaFormations + Isles + Events)
-- ==============================================================================
function Map3D.BuildSnapshot(pos, radius)
    radius = radius or HORIZON_RADIUS
    local px, pz = pos.X, pos.Z
    local snap = {
        reefs = {},
        footprints = {},
        isles = {},
        twisters = {},
        vortices = {},
        waves = {},
        ships = {},
        seaMap = getSeaMap(),
        toShore = nil,
    }

    -- 1. RockGenerator.Layout.reefsIn (600+ real reefs/pillars/walls out to 450m+!)
    local lay = getLayout()
    if lay and type(lay.reefsIn) == "function" then
        local buf = State.ReefBuffer
        table.clear(buf)
        local ok = pcall(lay.reefsIn, px - radius, pz - radius, px + radius, pz + radius, buf)
        if ok then
            for i = 1, #buf do
                snap.reefs[i] = buf[i]
            end
        end
    end

    -- 2. SeaFormations exact oriented OBBs (huge giant formations/walls)
    local sf = getSeaFormations()
    if sf and type(sf.footprintsIn) == "function" then
        local buf = State.FpBuffer
        table.clear(buf)
        local ok = pcall(sf.footprintsIn, px - radius, pz - radius, px + radius, pz + radius, buf)
        if ok then
            for i = 1, #buf do
                local fp = buf[i]
                if type(fp) == "table" and fp.x and fp.z and fp.halfX and fp.halfZ and fp.lx and fp.lz then
                    local cleared = false
                    if type(sf.isCleared) == "function" and fp.group then
                        local okC, isC = pcall(sf.isCleared, fp.group)
                        cleared = okC and isC == true
                    end
                    if not cleared then
                        snap.footprints[#snap.footprints + 1] = fp
                    end
                end
            end
        end
    end

    -- 3. SeaMap shoreline
    if snap.seaMap and type(snap.seaMap.toShore) == "function" then
        local okT, ts = pcall(snap.seaMap.toShore, px, pz)
        if okT and type(ts) == "number" and ts == ts then snap.toShore = ts end
    end

    -- 4. SeaChart.Isles
    local sci = getSeaChartIsles()
    if sci and type(sci.get) == "function" then
        pcall(function()
            for _, isle in ipairs(sci.get(px, pz, radius)) do
                snap.isles[#snap.isles + 1] = {
                    x = isle.x,
                    z = isle.z,
                    r = math.max(isle.width or 180, isle.depth or 180) * 0.5,
                }
            end
        end)
    end

    -- 5. Dynamic SeaWaves (Twisters, Vortices, RogueWaves)
    local sw = getSeaWaves()
    if sw then
        local nowS = workspace:GetServerTimeNow()
        if sw.Twisters and type(sw.Twisters.getTwisters) == "function" then
            pcall(function()
                for _, tw in ipairs(sw.Twisters.getTwisters()) do
                    if sw.Twisters.isActive(tw, nowS) then
                        local tx, tz = sw.Twisters.position(tw, nowS)
                        if tx and tz then snap.twisters[#snap.twisters + 1] = { x = tx, z = tz, r = tw.radius or 140 } end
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
                            snap.waves[#snap.waves + 1] = {
                                x = wx, z = wz,
                                dirX = w.dirX or 0, dirZ = w.dirZ or 1,
                                halfLen = (w.length or 900) * 0.55,
                                height = tonumber(w.height) or 45,
                            }
                        end
                    end
                end
            end)
        end
    end

    -- 6. Boats
    local boatsF = workspace:FindFirstChild("Boats")
    if boatsF then
        for _, b in ipairs(boatsF:GetChildren()) do
            if b:IsA("Model") then
                local okP, pv = pcall(function() return b:GetPivot().Position end)
                if okP and pv then
                    local d = math.sqrt((pv.X - px)^2 + (pv.Z - pz)^2)
                    if d > 5 and d <= radius then
                        snap.ships[#snap.ships + 1] = { x = pv.X, z = pv.Z, r = 42 }
                    end
                end
            end
        end
    end

    return snap
end

-- Exact Blox Fruits Layout.push hull clearance check (0.018ms/call!)
function Map3D.CheckHullClear(wx, wz, yaw, profile, extraPad)
    local lay = getLayout()
    if not lay or type(lay.push) ~= "function" then return true, 0 end
    local pad = extraPad or 0
    local w = math.max(((profile and profile.width) or 39) + pad * 2, 16)
    local l = math.max(((profile and profile.length) or 108) + pad * 1.2, 32)
    local h = math.max((profile and profile.height) or 120, 40)
    local cf = CFrame.new(wx, -4, wz) * CFrame.Angles(0, yaw or 0, 0)
    local ok, pv = pcall(lay.push, cf, Vector3.new(w, h, l), -10, 1)
    if ok and typeof(pv) == "Vector3" then
        return pv.Magnitude < 0.35, pv.Magnitude
    end
    return true, 0
end

-- ==============================================================================
-- DYNAMIC CAMERA-FRUSTUM SCANNER (ONLY for unlisted dynamic geometry!)
-- Skips SeaScenery.Rocks & Boats because those are cloned 1:1 into ViewportFrame.
-- ==============================================================================
local scanRayParams = RaycastParams.new()
scanRayParams.FilterType = Enum.RaycastFilterType.Exclude
scanRayParams.IgnoreWater = true

local function shouldIgnoreCamHit(inst, char)
    if not inst or not inst:IsA("BasePart") then return true end
    if inst == workspace.Terrain then return true end
    if not inst.CanCollide and inst.Transparency >= 0.92 then return true end
    if char and inst:IsDescendantOf(char) then return true end
    local boatsF = workspace:FindFirstChild("Boats")
    if boatsF and inst:IsDescendantOf(boatsF) then return true end
    local rf = getRockFolder()
    if rf and inst:IsDescendantOf(rf) then return true end
    local ln = string.lower(inst.Name)
    if ln == "waterwalkfloor" or ln == "ocean" or ln == "seaplane" or ln == "baseplate" or ln:find("waterpad", 1, true) then
        return true
    end
    if (inst.Position.Y + inst.Size.Y * 0.5) < -7 then return true end
    if (inst.Position.Y - inst.Size.Y * 0.5) > 450 then return true end
    if math.max(inst.Size.X, inst.Size.Z) < 6 then return true end
    local mdl = inst:FindFirstAncestorOfClass("Model")
    if mdl and mdl:FindFirstChildOfClass("Humanoid") and mdl.Parent ~= workspace:FindFirstChild("Enemies") then
        return true
    end
    return false
end

local function rebuildCamList(now)
    local list = State.CamCellList
    table.clear(list)
    local n = 0
    for k, c in pairs(State.CamCells) do
        if (now - c.lastSeen) > CAM_TTL then
            State.CamCells[k] = nil
        else
            n = n + 1
            list[n] = c
        end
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
    local hits = 0
    for i = 1, 15 do
        State.ScanCursor = (State.ScanCursor % total) + 1
        local idx0 = State.ScanCursor - 1
        local c = idx0 % cols
        local r = math.floor(idx0 / cols)
        local sx = (0.05 + (c / (cols - 1)) * 0.90) * vp.X
        local sy = (0.16 + (r / (rows - 1)) * 0.68) * vp.Y
        local ray = cam:ScreenPointToRay(sx, sy)
        local res = workspace:Raycast(ray.Origin, ray.Direction * MAX_RAY_DIST, scanRayParams)
        local inst = res and res.Instance
        if res and not shouldIgnoreCamHit(inst, char) then
            local p = res.Position
            if (p - refPos).Magnitude <= MAX_RAY_DIST then
                hits = hits + 1
                local ix, iz = math.floor(p.X / CELL_SIZE), math.floor(p.Z / CELL_SIZE)
                local key = packCell(ix, iz)
                local sz = inst.Size
                local useBox = math.max(sz.X, sz.Z) <= 160
                local bx = useBox and math.clamp(sz.X, 14, 160) or CELL_SIZE * 0.92
                local by = useBox and math.clamp(sz.Y, 14, 210) or math.clamp(math.max(p.Y + 24, 30), 24, 180)
                local bz = useBox and math.clamp(sz.Z, 14, 160) or CELL_SIZE * 0.92
                local cx = useBox and inst.Position.X or (ix + 0.5) * CELL_SIZE
                local cz = useBox and inst.Position.Z or (iz + 0.5) * CELL_SIZE
                local cy = useBox and inst.Position.Y or (by * 0.5 - 4)
                local cf = useBox and inst.CFrame or CFrame.new(cx, cy, cz)
                State.CamCells[key] = {
                    key = key, x = cx, y = cy, z = cz,
                    sx = bx, sy = by, sz = bz,
                    r = math.max(bx, bz) * 0.52,
                    cf = cf,
                    color = inst.Color,
                    lastSeen = now,
                    name = inst.Name,
                }
                State.CamDirty = true
            end
        end
    end

    State.LastScanHits = hits
    if State.CamDirty and State.CamCellCount > CAM_MAX_CELLS then
        rebuildCamList(now)
    end
end

function Map3D.QueryCamObstacleCost(px, pz, halfWidth, extraMargin)
    local cells = Map3D.GetCamCells()
    if #cells == 0 then return 0, false, math.huge end
    local cost, blk, minD = 0, false, math.huge
    local hw = halfWidth or 20
    local m = extraMargin or 16
    for i = 1, #cells do
        local c = cells[i]
        local dx, dz = px - c.x, pz - c.z
        local r = c.r or 26
        local softR = r + hw + m + 90
        local d2 = dx * dx + dz * dz
        if d2 <= softR * softR then
            local d = math.sqrt(d2) - r
            if d < minD then minD = d end
            if d <= hw + 8 then
                blk = true
                cost = cost + 5.8
            elseif d < (hw + m + 90) then
                local u = 1 - (d / math.max(hw + m + 90, 1))
                cost = cost + 2.2 * u * u
            end
        end
    end
    return cost, blk, minD
end

-- ==============================================================================
-- EXPLICIT GAP-GATE FINDER (Detects real navigable wall/reef openings!)
-- Uses REAL boat width + Blox Fruits' own Layout.push validation!
-- ==============================================================================
local function findNavigableGaps(pos, goalDirX, goalDirZ, profile, snap)
    local gates = {}
    local hw = (profile and profile.halfWidth) or 20
    local boatW = hw * 2
    local minGap = boatW + 18
    local maxGap = math.max(boatW * 5.5, 290)
    local px, pz = pos.X, pos.Z

    -- Collect obstacles roughly ahead (within 2,600 st)
    local obs = {}
    if snap then
        if snap.footprints then
            for i = 1, #snap.footprints do
                local fp = snap.footprints[i]
                local dx, dz = fp.x - px, fp.z - pz
                local d = math.sqrt(dx * dx + dz * dz)
                if d <= 2600 and (dx * goalDirX + dz * goalDirZ) > -220 then
                    obs[#obs + 1] = { x = fp.x, z = fp.z, r = fp.reach or math.max(fp.halfX, fp.halfZ) * 1.15, big = true }
                end
            end
        end
        if snap.reefs then
            for i = 1, #snap.reefs do
                local rf = snap.reefs[i]
                local r = rf.radius or 20
                if r >= 18 then
                    local dx, dz = rf.x - px, rf.z - pz
                    local d = math.sqrt(dx * dx + dz * dz)
                    if d <= 2300 and (dx * goalDirX + dz * goalDirZ) > -180 then
                        obs[#obs + 1] = { x = rf.x, z = rf.z, r = r, big = (r >= 45) }
                    end
                end
            end
        end
    end

    -- Cap pair search so it stays sub-millisecond
    table.sort(obs, function(a, b)
        local da = (a.x - px)^2 + (a.z - pz)^2
        local db = (b.x - px)^2 + (b.z - pz)^2
        return da < db
    end)
    local limit = math.min(#obs, 42)
    for i = 1, limit do
        local a = obs[i]
        for j = i + 1, limit do
            local b = obs[j]
            local vx, vz = b.x - a.x, b.z - a.z
            local cDist = math.sqrt(vx * vx + vz * vz)
            local gap = cDist - a.r - b.r
            if gap >= minGap and gap <= maxGap and cDist > 1 then
                local ux, uz = vx / cDist, vz / cDist
                local nx, nz = -uz, ux
                -- Gate normal should align somewhat with heading so it's a passage ahead
                local align = math.abs(nx * goalDirX + nz * goalDirZ)
                if align >= 0.48 then
                    local mx = a.x + ux * (a.r + gap * 0.5)
                    local mz = a.z + uz * (a.r + gap * 0.5)
                    local distToBoat = math.sqrt((mx - px)^2 + (mz - pz)^2)
                    if distToBoat >= 65 and distToBoat <= 2300 then
                        if (nx * goalDirX + nz * goalDirZ) < 0 then nx, nz = -nx, -nz end
                        local yaw = math.atan2(-nx, -nz)
                        -- Validate with REAL Blox Fruits Layout.push!
                        local clear = Map3D.CheckHullClear(mx, mz, yaw, profile, 4)
                        if clear then
                            local score = align * 120 + math.min(gap, 200) * 0.4 - distToBoat * 0.04 + ((a.big or b.big) and 55 or 0)
                            gates[#gates + 1] = {
                                x = mx, z = mz,
                                ax = a.x + ux * a.r, az = a.z + uz * a.r,
                                bx = b.x - ux * b.r, bz = b.z - uz * b.r,
                                nx = nx, nz = nz,
                                width = gap,
                                dist = distToBoat,
                                score = score,
                            }
                        end
                    end
                end
            end
        end
    end

    table.sort(gates, function(a, b) return a.score > b.score end)
    local top = {}
    for i = 1, math.min(POOL_LIMITS.gapBars, #gates) do
        top[i] = gates[i]
    end
    State.GapGates = top
    return top
end

-- ==============================================================================
-- DUAL-RESOLUTION A* (Exact Layout.reefsIn + SeaFormations + Layout.push + Cam)
-- ==============================================================================
local NEIGHBORS = {
    {  1,  0, 1.0 },    { -1,  0, 1.0 },    {  0,  1, 1.0 },    {  0, -1, 1.0 },
    {  1,  1, 1.4142 }, { -1,  1, 1.4142 }, {  1, -1, 1.4142 }, { -1, -1, 1.4142 },
}

local function evalCell(wx, wz, profile, snap, extraMargin, includeCam, tightGap)
    local hw = (profile and profile.halfWidth) or 20
    local cost = 0

    -- 1. SeaFormations exact OBB footprints (tight pads inside gap-threading pass!)
    if snap and snap.footprints then
        local softPad = tightGap and 55 or 145
        local hardAdd = tightGap and 7 or 16
        for i = 1, #snap.footprints do
            local fp = snap.footprints[i]
            local reach = fp.reach or (math.max(fp.halfX, fp.halfZ) * 1.42)
            local isGiant = (reach >= 180)
            local pad = isGiant and (tightGap and 70 or 185) or softPad
            local maxR = reach + hw + extraMargin + pad
            local dx, dz = wx - fp.x, wz - fp.z
            if (dx * dx + dz * dz) <= (maxR * maxR) then
                local d = footprintDist(wx, wz, fp)
                if d <= hw + hardAdd then
                    return 999, true
                elseif d < hw + extraMargin + pad then
                    local u = 1 - (d / math.max(hw + extraMargin + pad, 1))
                    cost = cost + (isGiant and 3.4 or 2.4) * u * u
                end
            end
        end
    end

    -- 2. RockGenerator.Layout.reefsIn (all 600+ real reefs/pillars out to 450m!)
    if snap and snap.reefs then
        local softPad = tightGap and 36 or 92
        local hardAdd = tightGap and 5 or 12
        for i = 1, #snap.reefs do
            local rf = snap.reefs[i]
            local r = rf.radius or 20
            local maxR = r + hw + extraMargin + softPad
            local dx, dz = wx - rf.x, wz - rf.z
            local d2 = dx * dx + dz * dz
            if d2 <= maxR * maxR then
                local d = math.sqrt(d2) - r
                if d <= hw + hardAdd then
                    return 999, true
                elseif d < hw + extraMargin + softPad then
                    local u = 1 - (d / math.max(hw + extraMargin + softPad, 1))
                    cost = cost + 2.6 * u * u
                end
            end
        end
    end

    -- 3. Unlisted camera-scanned dynamic geometry
    if includeCam then
        local cCost, cBlk = Map3D.QueryCamObstacleCost(wx, wz, hw, tightGap and 6 or extraMargin)
        if cBlk then return 999, true end
        cost = cost + cCost * 0.9
    end

    -- 4. SeaMap shoreline
    if snap and snap.seaMap and type(snap.seaMap.toShore) == "function" then
        local okTS, ts = pcall(snap.seaMap.toShore, wx, wz)
        if okTS and type(ts) == "number" and ts == ts then
            if ts < -(hw * 0.35) then return 999, true end
            if ts < hw + extraMargin + 55 then
                cost = cost + 2.5 * (1 - math.max(ts, 0) / math.max(hw + extraMargin + 55, 1))
            end
        end
    end

    -- 5. SeaChart.Isles
    if snap and snap.isles then
        for i = 1, #snap.isles do
            local isle = snap.isles[i]
            local d = math.sqrt((wx - isle.x)^2 + (wz - isle.z)^2)
            if d < isle.r + hw + 10 then return 999, true end
            local softR = isle.r + hw + extraMargin + 120
            if d < softR then cost = cost + 2.2 * (1 - d / softR) end
        end
    end

    -- 6. Twisters, Vortices, Ships
    if snap then
        if snap.twisters then
            for i = 1, #snap.twisters do
                local tw = snap.twisters[i]
                local d = math.sqrt((wx - tw.x)^2 + (wz - tw.z)^2)
                if d < tw.r + hw + 28 then return 999, true end
                if d < tw.r + hw + 160 then cost = cost + 4.0 * (1 - d / (tw.r + hw + 160)) end
            end
        end
        if snap.vortices then
            for i = 1, #snap.vortices do
                local v = snap.vortices[i]
                local d = math.sqrt((wx - v.x)^2 + (wz - v.z)^2)
                if d < v.r + hw + 24 then return 999, true end
                if d < v.r + hw + 160 then cost = cost + 4.5 * (1 - d / (v.r + hw + 160)) end
            end
        end
        if snap.ships then
            for i = 1, #snap.ships do
                local sh = snap.ships[i]
                local d = math.sqrt((wx - sh.x)^2 + (wz - sh.z)^2)
                if d < sh.r + hw + 10 then return 999, true end
                if d < sh.r + hw + 85 then cost = cost + 1.8 * (1 - d / (sh.r + hw + 85)) end
            end
        end
    end

    return cost, false
end

local function hasLOS(ax, az, bx, bz, profile, snap, extraMargin, includeCam, tightGap)
    local dist = math.sqrt((bx - ax)^2 + (bz - az)^2)
    local steps = math.max(2, math.ceil(dist / 42))
    for s = 1, steps - 1 do
        local u = s / steps
        local px = ax + (bx - ax) * u
        local pz = az + (bz - az) * u
        local _, blk = evalCell(px, pz, profile, snap, extraMargin, includeCam, tightGap)
        if blk then return false end
    end
    -- Double-check exact midpoint with Blox Fruits Layout.push on tight gap legs!
    if tightGap then
        local mx, mz = (ax + bx) * 0.5, (az + bz) * 0.5
        local yaw = math.atan2(-(bx - ax), -(bz - az))
        local clear = Map3D.CheckHullClear(mx, mz, yaw, profile, 2)
        if not clear then return false end
    end
    return true
end

local function runAStar(sx, sz, goalDirX, goalDirZ, profile, snap, extraMargin, includeCam, step, H, maxExpand, tightGap)
    local goalDist = (H - 1.5) * step
    local gxIdx = math.clamp(math.floor((goalDirX * goalDist) / step + 0.5), -H, H)
    local gzIdx = math.clamp(math.floor((goalDirZ * goalDist) / step + 0.5), -H, H)
    local function gKey(ix, iz) return (ix + 64) * 128 + (iz + 64) end
    local function toWorld(ix, iz) return sx + ix * step, sz + iz * step end

    -- Filter reefs & footprints once to the A* bounding box (3x faster!)
    local boxR = (H + 2) * step
    local nearReefs, nearFps
    if snap and snap.reefs and #snap.reefs > 60 then
        nearReefs = {}
        for i = 1, #snap.reefs do
            local rf = snap.reefs[i]
            if math.abs(rf.x - sx) <= boxR and math.abs(rf.z - sz) <= boxR then
                nearReefs[#nearReefs + 1] = rf
            end
        end
    end
    if snap and snap.footprints and #snap.footprints > 12 then
        nearFps = {}
        for i = 1, #snap.footprints do
            local fp = snap.footprints[i]
            local reach = fp.reach or 220
            if math.abs(fp.x - sx) <= (boxR + reach) and math.abs(fp.z - sz) <= (boxR + reach) then
                nearFps[#nearFps + 1] = fp
            end
        end
    end
    local localSnap = snap
    if nearReefs or nearFps then
        localSnap = {
            reefs = nearReefs or (snap and snap.reefs),
            footprints = nearFps or (snap and snap.footprints),
            isles = snap and snap.isles,
            twisters = snap and snap.twisters,
            vortices = snap and snap.vortices,
            ships = snap and snap.ships,
            seaMap = snap and snap.seaMap,
        }
    end

    local bestGX, bestGZ = gxIdx, gzIdx
    local _, gBlk = evalCell(sx + gxIdx * step, sz + gzIdx * step, profile, localSnap, extraMargin, includeCam, tightGap)
    if gBlk then
        local found = false
        for rad = 1, 6 do
            for ox = -rad, rad do
                for oz = -rad, rad do
                    local tx, tz = gxIdx + ox, gzIdx + oz
                    if math.abs(tx) <= H and math.abs(tz) <= H then
                        local _, b = evalCell(sx + tx * step, sz + tz * step, profile, localSnap, extraMargin, includeCam, tightGap)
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
    local _, startBlocked = evalCell(sx, sz, profile, localSnap, extraMargin, includeCam, tightGap)
    local escRadius = tightGap and 5 or 4
    local gScore = { [startK] = 0 }
    local fScore = { [startK] = math.sqrt(bestGX * bestGX + bestGZ * bestGZ) * step }
    local cameFrom, closed, cellX, cellZ, costCache = {}, {}, { [startK] = 0 }, { [startK] = 0 }, {}
    local open = { startK }
    local inOpen = { [startK] = true }
    local expanded = 0
    local bestFK, bestFH = startK, fScore[startK]
    local reached = false

    while #open > 0 and expanded < maxExpand do
        local bestIdx, bestF = 1, fScore[open[1]] or math.huge
        for i = 2, #open do
            local fi = fScore[open[i]] or math.huge
            if fi < bestF then bestF = fi; bestIdx = i end
        end
        local curK = open[bestIdx]
        open[bestIdx] = open[#open]
        open[#open] = nil
        inOpen[curK] = nil
        if curK == goalK then reached = true; break end
        closed[curK] = true
        expanded = expanded + 1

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
                    if cached then
                        pen, blk = cached[1], cached[2]
                    else
                        pen, blk = evalCell(sx + nx * step, sz + nz * step, profile, localSnap, extraMargin, includeCam, tightGap)
                        costCache[nk] = { pen, blk }
                    end
                    local allow = (not blk) or (startBlocked and math.abs(nx) <= escRadius and math.abs(nz) <= escRadius)
                    if allow then
                        local escPen = blk and 20 or 0
                        local tg = curG + nb[3] * step + (pen + escPen) * step * 0.65
                        if tg < (gScore[nk] or math.huge) then
                            cameFrom[nk] = curK
                            cellX[nk], cellZ[nk] = nx, nz
                            gScore[nk] = tg
                            fScore[nk] = tg + math.sqrt((bestGX - nx)^2 + (bestGZ - nz)^2) * step * 1.12
                            if not inOpen[nk] then inOpen[nk] = true; open[#open + 1] = nk end
                        end
                    end
                end
            end
        end
    end

    local endK = reached and goalK or bestFK
    local rev, trace, guard = {}, endK, 0
    while trace and guard < 160 do
        guard = guard + 1
        local wx, wz = toWorld(cellX[trace] or 0, cellZ[trace] or 0)
        rev[#rev + 1] = { x = wx, z = wz }
        if trace == startK then break end
        trace = cameFrom[trace]
    end
    local path = {}
    for i = #rev, 1, -1 do path[#path + 1] = rev[i] end

    -- String-pull smoothing
    local smooth = {}
    if #path > 0 then
        smooth[1] = path[1]
        local i = 1
        while i < #path do
            local fur = i + 1
            for j = #path, i + 2, -1 do
                if hasLOS(path[i].x, path[i].z, path[j].x, path[j].z, profile, localSnap, extraMargin, includeCam, tightGap) then
                    fur = j
                    break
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
    for i = 2, #smooth do
        totalDist = totalDist + math.sqrt((smooth[i].x - smooth[i - 1].x)^2 + (smooth[i].z - smooth[i - 1].z)^2)
    end
    local straight = (goalDist > 0) and math.max(math.sqrt((smooth[#smooth].x - sx)^2 + (smooth[#smooth].z - sz)^2), 1) or 1
    return smooth, totalDist, reached, expanded, totalDist / straight
end

function Map3D.PlanRoute(startPos, goalDirX, goalDirZ, profile, snap, extraMargin, opts)
    opts = type(opts) == "table" and opts or {}
    local now = os.clock()
    local includeCam = (opts.includeCam ~= false)
    local dm = math.sqrt(goalDirX * goalDirX + goalDirZ * goalDirZ)
    if dm > 0.001 then goalDirX, goalDirZ = goalDirX / dm, goalDirZ / dm else goalDirX, goalDirZ = 0, -1 end

    local dot = goalDirX * State.LastTargetDirX + goalDirZ * State.LastTargetDirZ
    if not opts.force and (now - State.RouteAt) < ASTAR_REPLAN_SEC and dot > 0.95 and #State.Route >= 2 then
        for i = 2, #State.Route do
            local wp = State.Route[i]
            local dx, dz = wp.x - startPos.X, wp.z - startPos.Z
            local d = math.sqrt(dx * dx + dz * dz)
            if d >= 105 then return dx / d, dz / d, State.Route end
        end
        return goalDirX, goalDirZ, State.Route
    end

    local t0 = os.clock()
    State.RouteAt = now
    State.LastTargetDirX, State.LastTargetDirZ = goalDirX, goalDirZ

    -- Always update navigable gap gates (displayed in 3D map & guides gap threading!)
    local gates = findNavigableGaps(startPos, goalDirX, goalDirZ, profile, snap)

    -- Pass 1: wide 3.2km tactical horizon
    local p1, d1, ok1, exp1, detour1 = runAStar(startPos.X, startPos.Z, goalDirX, goalDirZ, profile, snap, extraMargin, includeCam, ASTAR_WIDE_STEP, ASTAR_WIDE_HALF, ASTAR_WIDE_EXPAND, false)
    local bestPath, bestDist, bestOk, bestExp, mode = p1, d1, ok1, exp1, "Wide"

    -- Pass 2: fine gap-threading route whenever Pass 1 detours sharply, is blocked, or a real wall gate lies ahead!
    if (not ok1) or detour1 > 1.24 or (#gates > 0 and gates[1].dist < 1400) then
        local gDirX, gDirZ = goalDirX, goalDirZ
        if #gates > 0 and gates[1].dist < 1300 then
            local g = gates[1]
            local tx, tz = g.x - startPos.X, g.z - startPos.Z
            local gm = math.sqrt(tx * tx + tz * tz)
            if gm > 10 then gDirX, gDirZ = tx / gm, tz / gm end
        end
        local p2, d2, ok2, exp2 = runAStar(startPos.X, startPos.Z, gDirX, gDirZ, profile, snap, math.min(extraMargin, 10), includeCam, ASTAR_FINE_STEP, ASTAR_FINE_HALF, ASTAR_FINE_EXPAND, true)
        if (ok2 and not ok1) or (ok2 and d2 > 80 and d2 < d1 * 0.92) or (not ok1 and #p2 > #p1) then
            bestPath, bestDist, bestOk, bestExp, mode = p2, d2, ok2, exp1 + exp2, "Gap"
        end
    end

    State.Route = bestPath
    State.RouteMode = mode
    State.RouteDist = bestDist
    State.RouteBlocked = not bestOk
    State.RouteNodesVisited = bestExp
    State.RouteComputeMs = (os.clock() - t0) * 1000

    for i = 2, #bestPath do
        local wp = bestPath[i]
        local dx, dz = wp.x - startPos.X, wp.z - startPos.Z
        local d = math.sqrt(dx * dx + dz * dz)
        if d >= 105 then return dx / d, dz / d, bestPath end
    end
    return goalDirX, goalDirZ, bestPath
end

function Map3D.UpdateNavState(payload)
    State.Nav = payload
end

-- ==============================================================================
-- 3D VIEWPORTFRAME BUILDER (Blox Fruits Azure Maritime Digital Twin)
-- ==============================================================================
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
    local delta = b - a
    local len = delta.Magnitude
    if len < 1 then part.CFrame = HIDE_CF; return end
    part.Size = Vector3.new(thick, thick, len)
    part.CFrame = CFrame.lookAt((a + b) * 0.5, b)
end

local function initPools(worldModel)
    local pools = {}
    local function mk(key, count, fn)
        local arr = table.create(count)
        for i = 1, count do arr[i] = fn(i) end
        pools[key] = arr
    end
    -- Distant procedural Layout.reefsIn spires (matching real Slate rocks, tinting amber/red when near route!)
    mk("farReefs", POOL_LIMITS.farReefs, function(i)
        return makeCyl(worldModel, "Reef_" .. i, Color3.fromRGB(98, 108, 118), 0.14, Enum.Material.Slate)
    end)
    -- SeaFormations OBB giant walls beyond mesh streaming
    mk("obbs", POOL_LIMITS.obbs, function(i)
        return makePart(worldModel, "WallOBB_" .. i, Color3.fromRGB(115, 110, 108), 0.18, Enum.Material.Slate)
    end)
    -- Dynamic unlisted camera-scanned geometry
    mk("camBlocks", POOL_LIMITS.camBlocks, function(i)
        return makePart(worldModel, "CamDyn_" .. i, Color3.fromRGB(72, 208, 182), 0.25, Enum.Material.SmoothPlastic)
    end)
    -- Decoded SeaChart.Land real islands
    mk("landPlates", POOL_LIMITS.landPlates, function(i)
        return makePart(worldModel, "Land_" .. i, Color3.fromRGB(96, 178, 102), 0.12, Enum.Material.Grass)
    end)
    mk("isles", POOL_LIMITS.isles, function(i)
        return makeCyl(worldModel, "Isle_" .. i, Color3.fromRGB(96, 178, 102), 0.22, Enum.Material.Grass)
    end)
    mk("hazards", POOL_LIMITS.hazards, function(i)
        return makeCyl(worldModel, "Haz_" .. i, Color3.fromRGB(190, 82, 255), 0.35, Enum.Material.Neon)
    end)
    mk("beacons", POOL_LIMITS.beacons, function(i)
        return makeCyl(worldModel, "Beacon_" .. i, Color3.fromRGB(255, 68, 88), 0.38, Enum.Material.Neon)
    end)
    mk("routeSegs", POOL_LIMITS.routeSegs, function(i)
        return makePart(worldModel, "RouteSeg_" .. i, Color3.fromRGB(68, 255, 132), 0.08, Enum.Material.Neon)
    end)
    mk("routeNodes", POOL_LIMITS.routeNodes, function(i)
        local p = makePart(worldModel, "RouteNode_" .. i, Color3.fromRGB(190, 255, 210), 0.05, Enum.Material.Neon)
        p.Shape = Enum.PartType.Ball
        return p
    end)
    mk("harborSegs", POOL_LIMITS.harborSegs, function(i)
        return makePart(worldModel, "HarborSeg_" .. i, Color3.fromRGB(64, 218, 255), 0.10, Enum.Material.Neon)
    end)
    -- Navigable Gap Gates (cyan/gold corridor arches!)
    mk("gapPosts", POOL_LIMITS.gapPosts, function(i)
        return makeCyl(worldModel, "GapPost_" .. i, Color3.fromRGB(255, 224, 72), 0.12, Enum.Material.Neon)
    end)
    mk("gapBars", POOL_LIMITS.gapBars, function(i)
        return makePart(worldModel, "GapBar_" .. i, Color3.fromRGB(92, 255, 232), 0.15, Enum.Material.Neon)
    end)
    mk("rings", POOL_LIMITS.rings, function(i)
        return makeCyl(worldModel, "RangeRing_" .. i, Color3.fromRGB(130, 205, 255), 0.88, Enum.Material.Neon)
    end)
    State.Pools = pools

    -- Stylized Blox Fruits azure ocean centered at origin
    local dyn = {}
    dyn.sea = makePart(worldModel, "OceanSurface", Color3.fromRGB(24, 138, 228), 0.24, Enum.Material.SmoothPlastic)
    dyn.sea.Size = Vector3.new(2048, 1, 2048)
    local sm = Instance.new("SpecialMesh")
    sm.MeshType = Enum.MeshType.Brick
    sm.Scale = Vector3.new(5.2, 1, 5.2) -- covers 10,600 x 10,600 st seamlessly!
    sm.Parent = dyn.sea

    dyn.seaFloor = makePart(worldModel, "OceanDepth", Color3.fromRGB(8, 52, 112), 0.0, Enum.Material.SmoothPlastic)
    dyn.seaFloor.Size = Vector3.new(2048, 1, 2048)
    local sfM = Instance.new("SpecialMesh")
    sfM.MeshType = Enum.MeshType.Brick
    sfM.Scale = Vector3.new(5.4, 1, 5.4)
    sfM.Parent = dyn.seaFloor

    -- Fallback box only if boat clone failed
    dyn.boatFallback = makePart(worldModel, "OwnBoatFallback", Color3.fromRGB(235, 248, 255), 0.0, Enum.Material.SmoothPlastic)
    dyn.hullRing = makePart(worldModel, "HullSafetyBox", Color3.fromRGB(64, 215, 255), 0.72, Enum.Material.Neon)
    dyn.velArrow = makePart(worldModel, "VelArrow", Color3.fromRGB(255, 226, 68), 0.05, Enum.Material.Neon)
    dyn.windArrow = makePart(worldModel, "WindArrow", Color3.fromRGB(175, 240, 255), 0.25, Enum.Material.Neon)
    dyn.targetArrow = makePart(worldModel, "TargetArrow", Color3.fromRGB(120, 185, 255), 0.25, Enum.Material.Neon)
    dyn.camRayL = makePart(worldModel, "CamL", Color3.fromRGB(120, 248, 255), 0.42, Enum.Material.Neon)
    dyn.camRayR = makePart(worldModel, "CamR", Color3.fromRGB(120, 248, 255), 0.42, Enum.Material.Neon)
    dyn.camRayM = makePart(worldModel, "CamM", Color3.fromRGB(120, 248, 255), 0.68, Enum.Material.Neon)
    State.Dynamic = dyn
end

local function hidePool(arr, fromIdx)
    if not arr then return end
    for i = fromIdx, #arr do arr[i].CFrame = HIDE_CF end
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
    if gethui then
        local ok, h = pcall(gethui)
        if ok and h then return h end
    end
    local okC, cg = pcall(function() return game:GetService("CoreGui") end)
    if okC and cg then return cg end
    return LocalPlayer and LocalPlayer:FindFirstChild("PlayerGui")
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
    stroke.Color = Color3.fromRGB(72, 130, 245)
    stroke.Thickness = 1.4
    stroke.Transparency = 0.2

    -- Header
    local header = Instance.new("Frame")
    header.Size = UDim2.new(1, 0, 0, 32)
    header.BackgroundColor3 = Color3.fromRGB(19, 25, 39)
    header.BorderSizePixel = 0
    header.Parent = win
    Instance.new("UICorner", header).CornerRadius = UDim.new(0, 10)

    local title = Instance.new("TextLabel")
    title.BackgroundTransparency = 1
    title.Position = UDim2.new(0, 12, 0, 0)
    title.Size = UDim2.new(1, -245, 1, 0)
    title.Font = Enum.Font.GothamBold
    title.TextSize = 13
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.TextColor3 = Color3.fromRGB(238, 246, 255)
    title.Text = "Polar Mapa 3D Real"
    title.Parent = header

    local function mkBtn(txt, px, w, cb)
        local b = Instance.new("TextButton")
        b.Position = UDim2.new(1, px, 0, 5)
        b.Size = UDim2.new(0, w, 0, 22)
        b.BackgroundColor3 = Color3.fromRGB(30, 34, 48)
        b.BorderSizePixel = 0
        b.Font = Enum.Font.GothamBold
        b.TextSize = 10
        b.TextColor3 = Color3.fromRGB(224, 236, 255)
        b.Text = txt
        b.Parent = header
        Instance.new("UICorner", b).CornerRadius = UDim.new(0, 5)
        b.MouseButton1Click:Connect(cb)
        return b
    end

    State.ModeBtns["3D"] = mkBtn("3D", -222, 32, function() State.ViewMode = "3D"; State.Pitch = math.rad(34); updateModeBtns() end)
    State.ModeBtns["TOP"] = mkBtn("TOP", -186, 36, function() State.ViewMode = "TOP"; State.Pitch = math.rad(86); updateModeBtns() end)
    State.ModeBtns["CAM"] = mkBtn("CAM", -146, 36, function() State.ViewMode = "CAM"; State.Pitch = math.rad(32); updateModeBtns() end)
    State.AutoZoomBtn = mkBtn("AUTO", -106, 40, function() State.AutoZoom = not State.AutoZoom; updateModeBtns() end)
    mkBtn("-", -62, 24, function() State.AutoZoom = false; State.Zoom = math.clamp(State.Zoom * 1.25, 220, 3200); updateModeBtns() end)
    mkBtn("+", -34, 24, function() State.AutoZoom = false; State.Zoom = math.clamp(State.Zoom / 1.25, 220, 3200); updateModeBtns() end)
    updateModeBtns()

    -- ViewportFrame (bright maritime azure atmosphere!)
    local vp = Instance.new("ViewportFrame")
    vp.Name = "Viewport3D"
    vp.Position = UDim2.new(0, 8, 0, 38)
    vp.Size = UDim2.new(1, -16, 1, -118)
    vp.BackgroundColor3 = Color3.fromRGB(36, 108, 178)
    vp.BorderSizePixel = 0
    vp.Ambient = Color3.fromRGB(205, 225, 248)
    vp.LightColor = Color3.fromRGB(255, 252, 242)
    vp.LightDirection = Vector3.new(-0.45, -1.0, -0.35)
    vp.Active = true
    vp.Parent = win
    Instance.new("UICorner", vp).CornerRadius = UDim.new(0, 8)

    local vpGrad = Instance.new("UIGradient")
    vpGrad.Rotation = 90
    vpGrad.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.fromRGB(145, 208, 255)),
        ColorSequenceKeypoint.new(0.45, Color3.fromRGB(64, 148, 218)),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(18, 62, 120)),
    })
    vpGrad.Parent = vp

    local worldModel = Instance.new("WorldModel")
    worldModel.Parent = vp
    local cam = Instance.new("Camera")
    cam.FieldOfView = 52
    cam.Parent = vp
    vp.CurrentCamera = cam

    -- Compass HUD labels (projected each frame around outer ring!)
    for _, dir in ipairs({ "N", "E", "S", "W" }) do
        local lbl = Instance.new("TextLabel")
        lbl.AnchorPoint = Vector2.new(0.5, 0.5)
        lbl.Size = UDim2.new(0, 18, 0, 16)
        lbl.BackgroundColor3 = Color3.fromRGB(10, 18, 30)
        lbl.BackgroundTransparency = 0.35
        lbl.Font = Enum.Font.GothamBold
        lbl.TextSize = 10
        lbl.TextColor3 = (dir == "N") and Color3.fromRGB(255, 110, 100) or Color3.fromRGB(220, 238, 255)
        lbl.Text = dir
        lbl.Parent = vp
        Instance.new("UICorner", lbl).CornerRadius = UDim.new(0, 4)
        State.CompassLabels[dir] = lbl
    end

    -- Minimal crisp legend chip
    local legend = Instance.new("TextLabel")
    legend.BackgroundColor3 = Color3.fromRGB(10, 16, 28)
    legend.BackgroundTransparency = 0.25
    legend.Position = UDim2.new(0, 8, 0, 8)
    legend.Size = UDim2.new(0, 260, 0, 18)
    legend.Font = Enum.Font.GothamSemibold
    legend.TextSize = 10
    legend.TextColor3 = Color3.fromRGB(225, 240, 255)
    legend.Text = " Barco/Rocas 3D reales | Gap(Oro) | Ruta(Lima) "
    legend.Parent = vp
    Instance.new("UICorner", legend).CornerRadius = UDim.new(0, 4)

    -- Close button inside viewport
    local xBtn = Instance.new("TextButton")
    xBtn.Position = UDim2.new(1, -56, 0, 8)
    xBtn.Size = UDim2.new(0, 48, 0, 18)
    xBtn.BackgroundColor3 = Color3.fromRGB(145, 42, 52)
    xBtn.BackgroundTransparency = 0.12
    xBtn.BorderSizePixel = 0
    xBtn.Font = Enum.Font.GothamBold
    xBtn.TextSize = 10
    xBtn.TextColor3 = Color3.fromRGB(255, 238, 238)
    xBtn.Text = "Cerrar"
    xBtn.Parent = vp
    Instance.new("UICorner", xBtn).CornerRadius = UDim.new(0, 4)
    xBtn.MouseButton1Click:Connect(function() Map3D.SetOpen(false) end)

    -- Layer bar (uses Scale so resizing stays seamless!)
    local layerRow = Instance.new("Frame")
    layerRow.BackgroundTransparency = 1
    layerRow.Position = UDim2.new(0, 8, 1, -76)
    layerRow.Size = UDim2.new(1, -16, 0, 22)
    layerRow.Parent = win

    local lDefs = {
        { id = "rocks", lbl = "Rocas 3D" },
        { id = "cam", lbl = "Escan" },
        { id = "shore", lbl = "Islas" },
        { id = "gaps", lbl = "Gaps" },
        { id = "route", lbl = "Ruta A*" },
        { id = "events", lbl = "Eventos" },
    }
    local layout = Instance.new("UIListLayout", layerRow)
    layout.FillDirection = Enum.FillDirection.Horizontal
    layout.Padding = UDim.new(0, 4)
    local pct = (1 / #lDefs)
    for _, def in ipairs(lDefs) do
        local b = Instance.new("TextButton")
        b.Size = UDim2.new(pct, -3.5, 1, 0)
        b.BorderSizePixel = 0
        b.Font = Enum.Font.GothamBold
        b.TextSize = 10
        b.Text = def.lbl
        b.Parent = layerRow
        Instance.new("UICorner", b).CornerRadius = UDim.new(0, 5)
        b.MouseButton1Click:Connect(function()
            State.Layers[def.id] = not State.Layers[def.id]
            updateLayerBtns()
        end)
        State.LayerBtns[def.id] = b
    end
    updateLayerBtns()

    -- Crisp 2-line Telemetry footer
    local hud = Instance.new("TextLabel")
    hud.BackgroundColor3 = Color3.fromRGB(19, 25, 39)
    hud.BorderSizePixel = 0
    hud.Position = UDim2.new(0, 8, 1, -48)
    hud.Size = UDim2.new(1, -16, 0, 42)
    hud.Font = Enum.Font.Code
    hud.TextSize = 10
    hud.TextXAlignment = Enum.TextXAlignment.Left
    hud.TextYAlignment = Enum.TextYAlignment.Center
    hud.TextWrapped = true
    hud.TextColor3 = Color3.fromRGB(232, 244, 255)
    hud.Text = "Cargando gemelo digital 3D..."
    hud.Parent = win
    Instance.new("UICorner", hud).CornerRadius = UDim.new(0, 6)
    local pad = Instance.new("UIPadding", hud)
    pad.PaddingLeft = UDim.new(0, 7)
    pad.PaddingRight = UDim.new(0, 7)

    -- Resize corner grip (bottom-right)
    local grip = Instance.new("TextButton")
    grip.AnchorPoint = Vector2.new(1, 1)
    grip.Position = UDim2.new(1, -2, 1, -2)
    grip.Size = UDim2.new(0, 14, 0, 14)
    grip.BackgroundTransparency = 1
    grip.Font = Enum.Font.GothamBold
    grip.TextSize = 11
    grip.TextColor3 = Color3.fromRGB(120, 175, 245)
    grip.Text = "◢"
    grip.Parent = win

    -- Interactions: orbit, zoom, resize
    table.insert(State.Connections, vp.InputBegan:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
            State.Dragging = true
            State.LastDragPos = inp.Position
        end
    end))
    table.insert(State.Connections, grip.InputBegan:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.MouseButton1 then
            State.Resizing = true
            State.LastDragPos = inp.Position
        end
    end))
    table.insert(State.Connections, UserInputService.InputEnded:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
            State.Dragging = false
            State.Resizing = false
            State.LastDragPos = nil
        end
    end))
    table.insert(State.Connections, UserInputService.InputChanged:Connect(function(inp)
        if not State.LastDragPos then return end
        if inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch then
            local delta = inp.Position - State.LastDragPos
            if State.Resizing then
                State.LastDragPos = inp.Position
                State.WinW = math.clamp(State.WinW + delta.X, 390, 820)
                State.WinH = math.clamp(State.WinH + delta.Y, 320, 680)
                win.Size = UDim2.new(0, State.WinW, 0, State.WinH)
            elseif State.Dragging then
                State.LastDragPos = inp.Position
                State.Yaw = State.Yaw - delta.X * 0.0085
                if State.ViewMode ~= "TOP" then
                    State.Pitch = math.clamp(State.Pitch + delta.Y * 0.007, math.rad(14), math.rad(86))
                end
            end
        elseif inp.UserInputType == Enum.UserInputType.MouseWheel and State.Open then
            local mp = UserInputService:GetMouseLocation()
            local ap, as = vp.AbsolutePosition, vp.AbsoluteSize
            if mp.X >= ap.X and mp.X <= ap.X + as.X and mp.Y >= ap.Y and mp.Y <= ap.Y + as.Y then
                State.AutoZoom = false
                State.Zoom = math.clamp(State.Zoom * ((inp.Position.Z > 0) and 0.85 or 1.18), 220, 3200)
                updateModeBtns()
            end
        end
    end))

    initPools(worldModel)
    State.Gui, State.Window, State.Viewport, State.WorldModel, State.Camera = gui, win, vp, worldModel, cam
    State.Labels.hud = hud
    return gui
end

-- ==============================================================================
-- LIVE DIGITAL-TWIN RENDERER (20 Hz pooled updates!)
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

    -- Always keep 450m snapshot fresh (uses Polar Sea Events snap when AutoSail active, else builds live!)
    local snap
    if nav and nav.snap and nav.snap.reefs and (now - (nav.at or 0)) < 0.7 then
        snap = nav.snap
    else
        if (not State.SnapshotCache.snap) or (now - State.SnapshotCache.at) >= 0.55 then
            State.SnapshotCache.snap = Map3D.BuildSnapshot(pos, HORIZON_RADIUS)
            State.SnapshotCache.at = now
        end
        snap = State.SnapshotCache.snap
    end

    local lv = live.pose and live.pose.LookVector or Vector3.new(0, 0, -1)
    local lx, lz = (nav and nav.lx) or lv.X, (nav and nav.lz) or lv.Z
    local lm = math.sqrt(lx * lx + lz * lz)
    if lm > 0.001 then lx, lz = lx / lm, lz / lm else lx, lz = 0, -1 end

    -- Run live dual-resolution A* + Gap Gate Finder when AutoSail isn't driving it
    if State.Layers.route and ((not nav) or (now - (nav.at or 0)) > 0.7) then
        pcall(Map3D.PlanRoute, pos, lx, lz, live.profile, snap, 22, { includeCam = State.Layers.cam })
    end

    local pools, dyn, wm = State.Pools, State.Dynamic, State.WorldModel

    -- Stylized Blox Fruits azure ocean centered at origin
    dyn.sea.CFrame = CFrame.new(0, -1.2, 0)
    dyn.seaFloor.CFrame = CFrame.new(0, -34, 0)

    local ringRadii = { 250, 500, 1000, 2000 }
    for i = 1, POOL_LIMITS.rings do
        local r = ringRadii[i]
        local p = pools.rings[i]
        p.Size = Vector3.new(0.6, r * 2, r * 2)
        p.CFrame = CFrame.new(0, 0.3, 0) * CFrame.Angles(0, 0, math.rad(90))
    end

    -- 1. REAL 3D CLONED PLAYER BOAT (EXACT SKIN, SAILS, MASTS, PITCH/ROLL/YAW!)
    local prof = live.profile
    local boatClone = ensureOwnBoatClone(live.boat, wm)
    if boatClone and live.pose then
        local relY = live.pose.Position.Y - oy
        boatClone:PivotTo(CFrame.new(0, relY, 0) * live.pose.Rotation)
        dyn.boatFallback.CFrame = HIDE_CF
    else
        dyn.boatFallback.Size = Vector3.new(prof.width, 16, prof.length)
        dyn.boatFallback.CFrame = CFrame.lookAt(Vector3.new(0, 10, 0), Vector3.new(lx * 10, 10, lz * 10))
    end

    -- Subtle hull safety footprint under keel
    local yawCF = CFrame.lookAt(Vector3.new(0, 1.5, 0), Vector3.new(lx * 10, 1.5, lz * 10))
    local margin = (nav and nav.margin) or 22
    dyn.hullRing.Size = Vector3.new(prof.width + margin * 2, 1.5, prof.length + margin)
    dyn.hullRing.CFrame = yawCF

    -- Real velocity vector from BoatController.getVelocity
    local speed = live.speed
    local vx, vz = live.vel.X, live.vel.Z
    local vm = math.sqrt(vx * vx + vz * vz)
    if vm < 2 then vx, vz = lx, lz else vx, vz = vx / vm, vz / vm end
    local vLen = math.clamp(math.max(speed * 2.4, 90), 90, 560)
    local planStatus = (nav and nav.status) or live.mode or "Libre"
    local isRev = planStatus == "Reversa" or planStatus == "Pivote salida"
    local isDodge = planStatus:find("Esquiva", 1, true) or planStatus:find("Rodeando", 1, true) or planStatus:find("Canal", 1, true)
    dyn.velArrow.Color = isRev and Color3.fromRGB(255, 72, 72) or (isDodge and Color3.fromRGB(255, 198, 52) or Color3.fromRGB(255, 232, 72))
    setBeam(dyn.velArrow, 0, 18, 0, vx * vLen, 18, vz * vLen, 6)

    -- Real wind vector from Boats.World.wind
    local wMag = live.wind.Magnitude
    if wMag > 0.05 then
        local wu = live.wind / wMag
        setBeam(dyn.windArrow, 0, 26, 0, wu.X * 165, 26, wu.Z * 165, 3.5)
    else
        dyn.windArrow.CFrame = HIDE_CF
    end

    -- Desired heading arrow
    local tx = (nav and nav.targetX) or lx
    local tz = (nav and nav.targetZ) or lz
    setBeam(dyn.targetArrow, 0, 14, 0, tx * 270, 14, tz * 270, 3.5)

    -- Camera frustum cone
    local rCam = workspace.CurrentCamera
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
        setBeam(dyn.camRayL, 0, 24, 0, ldx * cLen, 24, ldz * cLen, 3)
        setBeam(dyn.camRayR, 0, 24, 0, rdx * cLen, 24, rdz * cLen, 3)
        setBeam(dyn.camRayM, ldx * cLen, 24, ldz * cLen, rdx * cLen, 24, rdz * cLen, 2.2)
    end

    -- 2. REAL 3D CLONED SEA ROCKS & OTHER BOATS
    local realRocks = updateRealRockClones(ox, oy, oz, wm)
    updateOtherBoatClones(live.boat, ox, oy, oz, wm)

    -- Track closest threat for HUD
    local closestD, closestLbl, closestDir = math.huge, "Libre", ""
    local function noteThreat(d, lbl, dx, dz)
        if d < closestD then closestD, closestLbl, closestDir = math.max(d, 0), lbl, cardinalDir(dx, dz) end
    end

    -- 3. Distant procedural Layout.reefsIn spires (for 150m-450m early warning!)
    local reefIdx = 0
    if State.Layers.rocks and snap and snap.reefs then
        for i = 1, #snap.reefs do
            local rf = snap.reefs[i]
            local dx, dz = rf.x - ox, rf.z - oz
            local dist = math.sqrt(dx * dx + dz * dz)
            local r = rf.radius or 20
            local edgeD = dist - r
            local isBig = (r >= 40)
            noteThreat(edgeD, isBig and "Muro" or "Roca", dx, dz)
            -- Only draw spire where real cloned 3D mesh hasn't already streamed in
            local coveredByMesh = false
            if dist < 2450 then
                for k = 1, math.min(#realRocks, 90) do
                    local rr = realRocks[k]
                    if ((rr.x - rf.x)^2 + (rr.z - rf.z)^2) < (math.max(rr.r, r) + 32)^2 then
                        coveredByMesh = true
                        break
                    end
                end
            end
            if not coveredByMesh and reefIdx < POOL_LIMITS.farReefs and dist <= 4200 then
                reefIdx = reefIdx + 1
                local p = pools.farReefs[reefIdx]
                local h = math.clamp((rf.top or 46) - (rf.waist or -4), 28, 260)
                if edgeD < 260 then
                    p.Color = isBig and Color3.fromRGB(220, 72, 60) or Color3.fromRGB(215, 138, 62)
                else
                    p.Color = isBig and Color3.fromRGB(98, 92, 90) or Color3.fromRGB(110, 118, 126)
                end
                p.Size = Vector3.new(h, r * 2, r * 2)
                p.CFrame = CFrame.new(dx, h * 0.5 - 6, dz) * CFrame.Angles(0, 0, math.rad(90))
            end
        end
    end
    hidePool(pools.farReefs, reefIdx + 1)

    -- 4. SeaFormations giant OBB silhouettes beyond streaming range (always alert threats!)
    local obbIdx = 0
    if State.Layers.rocks and snap and snap.footprints then
        for i = 1, #snap.footprints do
            local fp = snap.footprints[i]
            local dx, dz = fp.x - ox, fp.z - oz
            local dist = math.sqrt(dx * dx + dz * dz)
            local reach = fp.reach or math.max(fp.halfX, fp.halfZ) * 1.42
            local edgeD = footprintDist(ox, oz, fp)
            noteThreat(edgeD, (reach >= 180) and "Muro gigante" or "Roca", dx, dz)
            if obbIdx < POOL_LIMITS.obbs and dist <= 4300 and (dist > 1550 or reach >= 180) then
                obbIdx = obbIdx + 1
                local p = pools.obbs[obbIdx]
                local h = (reach >= 180) and 210 or 72
                p.Color = (edgeD < 420) and Color3.fromRGB(225, 68, 56) or Color3.fromRGB(96, 102, 112)
                p.Transparency = (dist <= 1550) and 0.72 or 0.22
                p.Size = Vector3.new(math.max(fp.halfX * 2, 14), h, math.max(fp.halfZ * 2, 14))
                p.CFrame = CFrame.lookAt(Vector3.new(dx, h * 0.5 - 5, dz), Vector3.new(dx + fp.lx, h * 0.5 - 5, dz + fp.lz))
            end
        end
    end
    hidePool(pools.obbs, obbIdx + 1)

    -- 5. Unlisted dynamic camera-scanned geometry (Mirage/Kitsune/Lairs/Tiki piers/shipwrecks)
    local camIdx = 0
    if State.Layers.cam then
        local cells = Map3D.GetCamCells()
        for i = 1, #cells do
            if camIdx >= POOL_LIMITS.camBlocks then break end
            local c = cells[i]
            local dx, dz = c.x - ox, c.z - oz
            local d = math.sqrt(dx * dx + dz * dz)
            if d <= 2200 then
                camIdx = camIdx + 1
                local p = pools.camBlocks[camIdx]
                p.Size = Vector3.new(c.sx, c.sy, c.sz)
                p.Color = c.color or Color3.fromRGB(72, 208, 182)
                p.CFrame = CFrame.new(dx, (c.y - oy), dz) * (c.cf - c.cf.Position)
                noteThreat(d - (c.r or 26), tostring(c.name):sub(1, 12), dx, dz)
            end
        end
    end
    hidePool(pools.camBlocks, camIdx + 1)

    -- 6. Real decoded SeaChart.Land landmasses + SeaChart.Isles
    local lIdx, isIdx = 0, 0
    if State.Layers.shore then
        if math.abs(ox) < 25000 and math.abs(oz) < 25000 then
            local spans = ensureLandSpans()
            for i = 1, #spans do
                if lIdx >= POOL_LIMITS.landPlates then break end
                local sp = spans[i]
                local dx, dz = sp.x - ox, sp.z - oz
                if math.abs(dx) <= 4400 and math.abs(dz) <= 4400 then
                    lIdx = lIdx + 1
                    local p = pools.landPlates[lIdx]
                    p.Size = Vector3.new(sp.w, 14, sp.d + 4)
                    p.CFrame = CFrame.new(dx, 4, dz)
                end
            end
        end
        if snap and snap.isles then
            for i = 1, #snap.isles do
                if isIdx >= POOL_LIMITS.isles then break end
                local isle = snap.isles[i]
                local dx, dz = isle.x - ox, isle.z - oz
                if (dx * dx + dz * dz) <= 4500 * 4500 then
                    isIdx = isIdx + 1
                    local p = pools.isles[isIdx]
                    p.Size = Vector3.new(75, isle.r * 2, isle.r * 2)
                    p.CFrame = CFrame.new(dx, 32, dz) * CFrame.Angles(0, 0, math.rad(90))
                end
            end
        end
    end
    hidePool(pools.landPlates, lIdx + 1)
    hidePool(pools.isles, isIdx + 1)

    -- 7. Dynamic Hazards & Sea Event Threat Beacons
    local hzIdx, bcIdx = 0, 0
    if State.Layers.events and snap then
        for _, tw in ipairs(snap.twisters or {}) do
            if hzIdx >= POOL_LIMITS.hazards then break end
            hzIdx = hzIdx + 1
            local p = pools.hazards[hzIdx]
            p.Color = Color3.fromRGB(205, 88, 255)
            p.Size = Vector3.new(190, tw.r * 2, tw.r * 2)
            p.CFrame = CFrame.new(tw.x - ox, 90, tw.z - oz) * CFrame.Angles(0, 0, math.rad(90))
            noteThreat(math.sqrt((tw.x - ox)^2 + (tw.z - oz)^2), "Twister", tw.x - ox, tw.z - oz)
        end
        for _, v in ipairs(snap.vortices or {}) do
            if hzIdx >= POOL_LIMITS.hazards then break end
            hzIdx = hzIdx + 1
            local p = pools.hazards[hzIdx]
            p.Color = Color3.fromRGB(255, 65, 195)
            p.Size = Vector3.new(14, v.r * 2, v.r * 2)
            p.CFrame = CFrame.new(v.x - ox, 4, v.z - oz) * CFrame.Angles(0, 0, math.rad(90))
        end
        for _, w in ipairs(snap.waves or {}) do
            if hzIdx >= POOL_LIMITS.hazards then break end
            hzIdx = hzIdx + 1
            local p = pools.hazards[hzIdx]
            p.Color = Color3.fromRGB(220, 245, 255)
            p.Size = Vector3.new(w.height or 55, 34, w.halfLen * 2)
            p.CFrame = CFrame.lookAt(Vector3.new(w.x - ox, 26, w.z - oz), Vector3.new(w.x - ox + (w.dirX or 0), 26, w.z - oz + (w.dirZ or 1)))
        end
        local sbF = workspace:FindFirstChild("SeaBeasts")
        if sbF then
            for _, sb in ipairs(sbF:GetChildren()) do
                if bcIdx >= POOL_LIMITS.beacons then break end
                local okP, pv = pcall(function() return sb:GetPivot().Position end)
                if okP and pv and (pv.X - ox)^2 + (pv.Z - oz)^2 <= 3200^2 then
                    bcIdx = bcIdx + 1
                    local p = pools.beacons[bcIdx]
                    p.Color = Color3.fromRGB(255, 58, 82)
                    p.Size = Vector3.new(280, 50, 50)
                    p.CFrame = CFrame.new(pv.X - ox, 140, pv.Z - oz) * CFrame.Angles(0, 0, math.rad(90))
                    noteThreat(math.sqrt((pv.X - ox)^2 + (pv.Z - oz)^2), "SeaBeast", pv.X - ox, pv.Z - oz)
                end
            end
        end
        local enF = workspace:FindFirstChild("Enemies")
        if enF then
            for _, e in ipairs(enF:GetChildren()) do
                if bcIdx >= POOL_LIMITS.beacons then break end
                local nm = string.lower(e.Name)
                if nm:find("terror", 1, true) or nm:find("leviathan", 1, true) or nm:find("gravelhead", 1, true) then
                    local eh = e:FindFirstChild("HumanoidRootPart")
                    if eh and (eh.Position.X - ox)^2 + (eh.Position.Z - oz)^2 <= 3200^2 then
                        bcIdx = bcIdx + 1
                        local p = pools.beacons[bcIdx]
                        p.Color = Color3.fromRGB(255, 118, 42)
                        p.Size = Vector3.new(240, 38, 38)
                        p.CFrame = CFrame.new(eh.Position.X - ox, 120, eh.Position.Z - oz) * CFrame.Angles(0, 0, math.rad(90))
                        noteThreat(math.sqrt((eh.Position.X - ox)^2 + (eh.Position.Z - oz)^2), e.Name:sub(1, 12), eh.Position.X - ox, eh.Position.Z - oz)
                    end
                end
            end
        end
    end
    hidePool(pools.hazards, hzIdx + 1)
    hidePool(pools.beacons, bcIdx + 1)

    -- 8. Glowing Navigable Gap Gates (Cyan/Gold doorway arches!)
    local gPostIdx, gBarIdx = 0, 0
    if State.Layers.gaps and State.GapGates then
        for i = 1, #State.GapGates do
            if gBarIdx >= POOL_LIMITS.gapBars then break end
            local g = State.GapGates[i]
            gBarIdx = gBarIdx + 1
            setBeam(pools.gapBars[gBarIdx], g.ax - ox, 75, g.az - oz, g.bx - ox, 75, g.bz - oz, 9)
            if gPostIdx + 1 < POOL_LIMITS.gapPosts then
                gPostIdx = gPostIdx + 1
                pools.gapPosts[gPostIdx].Size = Vector3.new(95, 14, 14)
                pools.gapPosts[gPostIdx].CFrame = CFrame.new(g.ax - ox, 44, g.az - oz) * CFrame.Angles(0, 0, math.rad(90))
                gPostIdx = gPostIdx + 1
                pools.gapPosts[gPostIdx].Size = Vector3.new(95, 14, 14)
                pools.gapPosts[gPostIdx].CFrame = CFrame.new(g.bx - ox, 44, g.bz - oz) * CFrame.Angles(0, 0, math.rad(90))
            end
        end
    end
    hidePool(pools.gapPosts, gPostIdx + 1)
    hidePool(pools.gapBars, gBarIdx + 1)

    -- 9. Smooth Lime-Green Tactical Route Ribbon + HarborPath
    local rSegIdx, rNodeIdx, hSegIdx = 0, 0, 0
    if State.Layers.route then
        local route = State.Route
        for i = 2, #route do
            if rSegIdx >= POOL_LIMITS.routeSegs then break end
            local a, b = route[i - 1], route[i]
            rSegIdx = rSegIdx + 1
            setBeam(pools.routeSegs[rSegIdx], a.x - ox, 22, a.z - oz, b.x - ox, 22, b.z - oz, 9)
            if rNodeIdx < POOL_LIMITS.routeNodes then
                rNodeIdx = rNodeIdx + 1
                pools.routeNodes[rNodeIdx].Size = Vector3.new(20, 20, 20)
                pools.routeNodes[rNodeIdx].CFrame = CFrame.new(b.x - ox, 24, b.z - oz)
            end
        end
        if nav and nav.harborPath and #nav.harborPath >= 2 then
            local hp = nav.harborPath
            for i = 2, #hp do
                if hSegIdx >= POOL_LIMITS.harborSegs then break end
                local a, b = hp[i - 1], hp[i]
                local ax = (typeof(a) == "Vector3") and a.X or a.x
                local az = (typeof(a) == "Vector3") and a.Z or a.z
                local bx = (typeof(b) == "Vector3") and b.X or b.x
                local bz = (typeof(b) == "Vector3") and b.Z or b.z
                if ax and az and bx and bz then
                    hSegIdx = hSegIdx + 1
                    setBeam(pools.harborSegs[hSegIdx], ax - ox, 28, az - oz, bx - ox, 28, bz - oz, 8)
                end
            end
        end
    end
    hidePool(pools.routeSegs, rSegIdx + 1)
    hidePool(pools.routeNodes, rNodeIdx + 1)
    hidePool(pools.harborSegs, hSegIdx + 1)

    -- 10. Auto-Zoom by live BoatController speed + smooth camera orbit
    if State.AutoZoom and not State.Resizing then
        local desiredZ = math.clamp(460 + speed * 4.4, 520, 1950)
        State.Zoom = State.Zoom + (desiredZ - State.Zoom) * 0.12
    end
    local yaw = State.Yaw
    if State.ViewMode == "CAM" and rCam then
        local cl = rCam.CFrame.LookVector
        yaw = math.atan2(-cl.X, -cl.Z)
    elseif State.ViewMode == "3D" and not State.Dragging and speed > 6 then
        local targetYaw = math.atan2(-lx, -lz)
        local diff = math.atan2(math.sin(targetYaw - State.Yaw), math.cos(targetYaw - State.Yaw))
        State.Yaw = State.Yaw + diff * 0.16
        yaw = State.Yaw
    end
    local cp = math.cos(State.Pitch)
    local camOff = Vector3.new(math.sin(yaw) * cp * State.Zoom, math.sin(State.Pitch) * State.Zoom, math.cos(yaw) * cp * State.Zoom)
    State.Camera.CFrame = CFrame.lookAt(camOff, Vector3.new(0, 14, 0))

    -- Project N/E/S/W compass ticks inside ViewportFrame
    local vpSz = State.Viewport.AbsoluteSize
    local compR = math.clamp(State.Zoom * 0.72, 260, 1200)
    local compDirs = {
        N = Vector3.new(0, 8, -compR),
        E = Vector3.new(compR, 8, 0),
        S = Vector3.new(0, 8, compR),
        W = Vector3.new(-compR, 8, 0),
    }
    for dir, wp in pairs(compDirs) do
        local lbl = State.CompassLabels[dir]
        if lbl then
            local pt, onScreen = State.Camera:WorldToViewportPoint(wp)
            if onScreen and pt.X > 10 and pt.X < vpSz.X - 10 and pt.Y > 26 and pt.Y < vpSz.Y - 10 then
                lbl.Visible = true
                lbl.Position = UDim2.new(0, pt.X, 0, pt.Y)
            else
                lbl.Visible = false
            end
        end
    end

    -- Update telemetry footer using REAL BoatController stats!
    State.ClosestDist, State.ClosestLabel, State.ClosestDir = closestD, closestLbl, closestDir
    if State.Labels.hud then
        local sm = snap and snap.seaMap
        local danger = (nav and nav.dangerLv) or 0
        if sm and type(sm.level) == "function" then
            local okL, lv = pcall(sm.level, ox, oz)
            if okL and type(lv) == "number" then danger = lv end
        end
        local spdTxt = (live.maxSpeed > 1) and string.format("%.0f/%.0f", speed, live.maxSpeed) or string.format("%.0f", speed)
        local proxTxt = (closestD < 99999) and string.format("%s %s %s", closestLbl, fmtMeters(closestD), closestDir) or "Libre"
        local gapTxt = (#State.GapGates > 0) and fmtMeters(State.GapGates[1].width) or "--"
        local etaTxt = (speed > 3 and State.RouteDist > 0) and string.format("%.0fs", State.RouteDist / speed) or "--"
        local reefCnt = (snap and snap.reefs) and #snap.reefs or 0
        State.Labels.hud.Text = string.format(
            "Vel: %s st/s | Cruise +%d%% | Viento +%d%% | Lv%d | %s\nReefs:%d Mallas:%d Cam:%d | A*%s:%.1fms (%s) | Gap:%s | %s | ETA:%s",
            spdTxt, live.cruisePct, math.floor(live.windBoost * 100 + 0.5), danger, planStatus,
            reefCnt, State.RealRockShown, State.CamCellCount,
            State.RouteMode, State.RouteComputeMs, fmtMeters(State.RouteDist),
            gapTxt, proxTxt, etaTxt
        )
    end
end

-- ==============================================================================
-- PUBLIC API & LIFECYCLE
-- ==============================================================================
function Map3D.SetOpen(open)
    State.Open = (open == true)
    local gui = buildUI()
    if gui and State.Window then State.Window.Visible = State.Open end
    if State.Open then
        State.LastRenderAt = 0
        pcall(Map3D.Render)
    end
end

function Map3D.Toggle()
    Map3D.SetOpen(not State.Open)
    return State.Open
end

function Map3D.IsOpen()
    return State.Open
end

function Map3D.ClearCache()
    table.clear(State.CamCells)
    table.clear(State.CamCellList)
    State.CamCellCount = 0
    State.CamDirty = true
    table.clear(State.Route)
    table.clear(State.GapGates)
    State.RouteAt = 0
end

function Map3D.Cleanup()
    State.Alive = false
    State.Open = false
    for _, c in ipairs(State.Connections) do pcall(function() c:Disconnect() end) end
    for _, c in ipairs(State.RockConns) do pcall(function() c:Disconnect() end) end
    table.clear(State.Connections)
    table.clear(State.RockConns)
    if State.Gui then pcall(function() State.Gui:Destroy() end) end
    State.Gui, State.Window, State.Viewport, State.WorldModel, State.Camera = nil, nil, nil, nil, nil
    State.OwnBoatClone, State.OwnBoatSrc, State.WatchedRockFolder = nil, nil, nil
    table.clear(State.RealRockClones)
    table.clear(State.OtherBoatClones)
    table.clear(State.Pools)
    table.clear(State.Dynamic)
    State.RealRockCount = 0
end

table.insert(State.Connections, RunService.RenderStepped:Connect(function()
    if not State.Alive or not State.Open then return end
    local nav = State.Nav
    local char = LocalPlayer and LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    local pos = (nav and nav.pos) or (hrp and hrp.Position)
    pcall(Map3D.ScanCameraViewport, nav and nav.boat, pos)
    pcall(Map3D.Render)
end))

getgenv().PolarSeaMap3D = Map3D
getgenv()._PolarSeaMap3DCleanup = Map3D.Cleanup
local Polar = getgenv().Polar
if Polar then Polar.SeaMap3D = Map3D end

return Map3D
