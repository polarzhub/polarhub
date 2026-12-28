--[[
    ==============================================================================
    POLAR HUB | REAL-TIME 3D TACTICAL MARITIME MAP & SPATIAL ROUTING ENGINE
    Fuses:
      1. Exact Game Data Layer (SeaFormations OBBs, SeaMap shoreline, SeaChart.Isles,
         SeaFalls rim, Twisters, Vortices, RogueWaves, FogPlaces, WildIslands, Boats,
         SeaBeasts, Terrorshark/Enemies).
      2. Live Camera-Frustum / Visible Screen 3D Scanner (Camera:ScreenPointToRay
         interleaved grid fan over the player's active viewport, indexing dynamic or
         unlisted 3D obstacles into a persistent spatial hash grid).
      3. Bounded 8-Connected A* Tactical Pathfinding with string-pulling smoothing
         (feeds lookahead waypoints straight back into Hazards.Nav.Plan).
      4. Pooled Interactive 3D ViewportFrame Tactical Map (orbit, zoom, 3D/TOP/CAM
         modes, layer filters, boat hull box, velocity arrow, camera FOV cone,
         exact route beams, live distance/ETA/hazard telemetry).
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
Map3D._version = "1.0.0"

-- ==============================================================================
-- CONFIGURATION & CONSTANTS
-- ==============================================================================
local CELL_SIZE = 60
local CAM_TTL = 45
local CAM_MAX_CELLS = 420
local MAX_RAY_DIST = 1150
local ASTAR_STEP = 95
local ASTAR_HALF_CELLS = 14        -- 29x29 grid = ~2,660 x 2,660 st tactical box
local ASTAR_MAX_EXPANSIONS = 780
local ASTAR_REPLAN_SEC = 0.45
local RENDER_INTERVAL = 0.085      -- ~12 Hz when window is open
local SCAN_INTERVAL = 0.07         -- ~14 Hz interleaved viewport ray fan

local HIDE_CF = CFrame.new(0, -15000, 0)

-- Pool budgets (zero per-frame Instance.new churn)
local POOL_LIMITS = {
    rocks = 95,
    camBlocks = 120,
    shoreTiles = 72,
    isles = 16,
    hazards = 24,
    routeSegs = 28,
    routeNodes = 16,
    harborSegs = 16,
    rings = 3,
    ships = 18,
    beacons = 14,
}

-- ==============================================================================
-- STATE
-- ==============================================================================
local State = {
    Open = false,
    ViewMode = "3D",               -- "3D" | "TOP" | "CAM"
    Yaw = math.rad(0),
    Pitch = math.rad(38),
    Zoom = 820,
    Layers = {
        rocks = true,
        cam = true,
        shore = true,
        route = true,
        events = true,
    },
    Dragging = false,
    LastDragPos = nil,

    -- Unified Spatial Occupancy Hash (key = packed int cell)
    CamCells = {},                 -- [key] = { x, y, z, sx, sy, sz, cf, dist, lastSeen, name, normal }
    CamCellCount = 0,
    CamCellList = {},              -- snapshot array rebuilt lazily for fast rendering & queries
    CamDirty = true,
    ScanCursor = 0,
    LastScanAt = 0,
    LastScanHits = 0,
    LastScanRays = 0,

    -- A* Tactical Route State
    Route = {},                    -- array of { x, z } world waypoints
    RouteGoalX = 0,
    RouteGoalZ = 0,
    RouteDist = 0,
    RouteComputeMs = 0,
    RouteAt = 0,
    RouteBlocked = false,
    RouteNodesVisited = 0,
    LastTargetDirX = 0,
    LastTargetDirZ = -1,

    -- Live Nav Snapshot pushed from polar_sea_events.lua
    Nav = nil,
    ClosestLabel = "Ninguno",
    ClosestDist = math.huge,
    ClosestDir = "",

    -- UI / ViewportFrame objects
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
    Connections = {},
    Alive = true,
    LastRenderAt = 0,
    LastShoreAt = 0,
    ShoreCache = {},
}

-- Expose read-only references
Map3D.State = State

local function packCell(ix, iz)
    return (ix + 4096) * 8192 + (iz + 4096)
end

local function fmtMeters(studs)
    local m = math.floor(math.max(tonumber(studs) or 0, 0) / 10)
    if m >= 1000 then
        return string.format("%.1fkm", m / 1000)
    end
    return tostring(m) .. "m"
end

local function cardinalDir(dx, dz)
    local deg = math.deg(math.atan2(dx, -dz))
    if deg < 0 then deg = deg + 360 end
    local dirs = { "N", "NE", "E", "SE", "S", "SW", "W", "NW" }
    local idx = math.floor((deg + 22.5) / 45) % 8 + 1
    return dirs[idx]
end

local function getWaterLevel()
    local nav = State.Nav
    if nav and type(nav.seaLevel) == "number" then
        return nav.seaLevel
    end
    return -4
end

-- ==============================================================================
-- SPATIAL CAMERA-FRUSTUM / VIEWPORT 3D SCANNER
-- Projects an interleaved grid of rays through the live screen camera viewport
-- so visible unindexed obstacles (islands, walls, docks, Lairs, shipwrecks, etc.)
-- are recreated in 3D and fused straight into the autopilot's occupancy index.
-- ==============================================================================
local IGNORED_NAME_HINTS = {
    water = true,
    polar = true,
    hover = true,
}

local function shouldIgnoreHit(inst, boat, char)
    if not inst or not inst:IsA("BasePart") then return true end
    if inst == workspace.Terrain then return true end
    if not inst.CanCollide and inst.Transparency >= 0.92 then return true end
    if boat and inst:IsDescendantOf(boat) then return true end
    if char and inst:IsDescendantOf(char) then return true end
    local lname = string.lower(inst.Name)
    if lname == "waterwalkfloor" or lname:find("waterpad", 1, true) or lname:find("polarcombathover", 1, true) then
        return true
    end
    if lname == "ocean" or lname == "seaplane" or lname == "baseplate" then
        return true
    end
    local seaLevel = getWaterLevel()
    -- Skip purely submerged deep floor or very high floating sky clouds
    if (inst.Position.Y + inst.Size.Y * 0.5) < (seaLevel - 3) then return true end
    if (inst.Position.Y - inst.Size.Y * 0.5) > (seaLevel + 420) then return true end
    -- Skip tiny pebbles / particles / non-blocking FX
    if math.max(inst.Size.X, inst.Size.Z) < 6 then return true end
    -- Skip dynamic character accessories
    local boatsF = workspace:FindFirstChild("Boats")
    if boatsF and inst:IsDescendantOf(boatsF) then
        -- Boats (including nested sub-models like Mast1/Rigging) are tracked via snap.ships
        return true
    end
    local mdl = inst:FindFirstAncestorOfClass("Model")
    if mdl then
        if mdl:FindFirstChildOfClass("Humanoid") and mdl.Parent ~= workspace:FindFirstChild("Enemies") then
            return true
        end
    end
    return false
end

local function rebuildCamCellList(now)
    local list = State.CamCellList
    table.clear(list)
    local count = 0
    for key, cell in pairs(State.CamCells) do
        if (now - cell.lastSeen) > CAM_TTL then
            State.CamCells[key] = nil
        else
            count = count + 1
            list[count] = cell
        end
    end
    State.CamCellCount = count
    State.CamDirty = false
end

-- Prunes oldest cells if memory budget exceeded
local function evictOldestCamCells(now)
    rebuildCamCellList(now)
    if State.CamCellCount <= CAM_MAX_CELLS then return end
    table.sort(State.CamCellList, function(a, b) return a.lastSeen > b.lastSeen end)
    local keep = {}
    local kept = 0
    for i = 1, math.min(CAM_MAX_CELLS, #State.CamCellList) do
        local c = State.CamCellList[i]
        keep[c.key] = c
        kept = kept + 1
    end
    State.CamCells = keep
    State.CamCellCount = kept
    State.CamDirty = true
end

function Map3D.GetCamCells()
    if State.CamDirty then
        rebuildCamCellList(os.clock())
    end
    return State.CamCellList
end

local scanRayParams = RaycastParams.new()
scanRayParams.FilterType = Enum.RaycastFilterType.Exclude
scanRayParams.IgnoreWater = true

function Map3D.ScanCameraViewport(boat, originPos)
    local now = os.clock()
    if (now - State.LastScanAt) < SCAN_INTERVAL then return end
    State.LastScanAt = now

    local cam = workspace.CurrentCamera
    local char = LocalPlayer and LocalPlayer.Character
    if not cam then return end

    local filter = {}
    if char then table.insert(filter, char) end
    if boat then table.insert(filter, boat) end
    local wo = workspace:FindFirstChild("_WorldOrigin")
    if wo then table.insert(filter, wo) end
    scanRayParams.FilterDescendantsInstances = filter

    local vp = cam.ViewportSize
    if vp.X < 64 or vp.Y < 64 then return end

    -- 9x5 screen-space grid (45 total viewport points), interleaved 15 rays/tick (~3 ticks/sweep)
    local cols, rows = 9, 5
    local totalPts = cols * rows
    local raysThisTick = 12
    local hits = 0
    local seaLevel = getWaterLevel()
    local refPos = originPos or (char and char:FindFirstChild("HumanoidRootPart") and char.HumanoidRootPart.Position) or cam.CFrame.Position

    local function recordHit(result, sourceTag)
        local inst = result and result.Instance
        if shouldIgnoreHit(inst, boat, char) then return false end
        local p = result.Position
        if (p - refPos).Magnitude > MAX_RAY_DIST then return false end
        local ix = math.floor(p.X / CELL_SIZE)
        local iz = math.floor(p.Z / CELL_SIZE)
        local key = packCell(ix, iz)
        local existing = State.CamCells[key]
        -- Derive visual box capped reasonably so huge island baseplates stay voxelized accurately
        local partSz = inst.Size
        local usePartBox = (math.max(partSz.X, partSz.Z) <= 135)
        local sx = usePartBox and math.clamp(partSz.X, 14, 135) or CELL_SIZE * 0.92
        local sy = usePartBox and math.clamp(partSz.Y, 16, 180) or math.clamp(math.max(p.Y - seaLevel + 18, 28), 24, 150)
        local sz = usePartBox and math.clamp(partSz.Z, 14, 135) or CELL_SIZE * 0.92
        local cx = usePartBox and inst.Position.X or (ix + 0.5) * CELL_SIZE
        local cz = usePartBox and inst.Position.Z or (iz + 0.5) * CELL_SIZE
        local cy = usePartBox and inst.Position.Y or (seaLevel + sy * 0.5 - 2)
        local cf = usePartBox and inst.CFrame or CFrame.new(cx, cy, cz)
        if existing then
            existing.lastSeen = now
            existing.x, existing.y, existing.z = cx, cy, cz
            existing.sx, existing.sy, existing.sz = sx, sy, sz
            existing.cf = cf
            existing.dist = math.sqrt((cx - refPos.X)^2 + (cz - refPos.Z)^2)
            existing.source = sourceTag
        else
            State.CamCells[key] = {
                key = key,
                x = cx, y = cy, z = cz,
                sx = sx, sy = sy, sz = sz,
                r = math.max(sx, sz) * 0.52,
                cf = cf,
                dist = math.sqrt((cx - refPos.X)^2 + (cz - refPos.Z)^2),
                lastSeen = now,
                name = inst.Name,
                normal = result.Normal,
                source = sourceTag,
            }
            State.CamCellCount = State.CamCellCount + 1
            State.CamDirty = true
        end
        return true
    end

    for i = 1, raysThisTick do
        State.ScanCursor = (State.ScanCursor % totalPts) + 1
        local idx0 = State.ScanCursor - 1
        local c = idx0 % cols
        local r = math.floor(idx0 / cols)
        local sx = (0.06 + (c / (cols - 1)) * 0.88) * vp.X
        local sy = (0.18 + (r / (rows - 1)) * 0.64) * vp.Y
        local ray = cam:ScreenPointToRay(sx, sy)
        local res = workspace:Raycast(ray.Origin, ray.Direction * (MAX_RAY_DIST + 180), scanRayParams)
        if res and recordHit(res, "screen") then
            hits = hits + 1
        end
    end

    -- Plus 4 compact low-altitude bow/peripheral rays so obstacles beside the boat stay fresh
    local bowRayOrigin = Vector3.new(refPos.X, seaLevel + 14, refPos.Z)
    local look = cam.CFrame.LookVector
    local baseAng = math.atan2(look.X, -look.Z) + ((State.ScanCursor % 3) - 1) * 0.35
    for k = 0, 3 do
        local ang = baseAng + k * (math.pi * 0.5)
        local dir = Vector3.new(math.sin(ang), -0.02, -math.cos(ang))
        local res = workspace:Raycast(bowRayOrigin, dir * 560, scanRayParams)
        if res and recordHit(res, "radar") then
            hits = hits + 1
        end
    end

    State.LastScanHits = hits
    State.LastScanRays = raysThisTick + 4

    -- Periodic TTL eviction
    if State.CamCellCount > CAM_MAX_CELLS or (math.floor(now * 2) % 8 == 0 and State.CamDirty) then
        evictOldestCamCells(now)
    end
end

-- Returns (cost, hardBlock, minDist) from live camera-scanned obstacles at (px, pz)
function Map3D.QueryCamObstacleCost(px, pz, halfWidth, extraMargin)
    local cells = Map3D.GetCamCells()
    if #cells == 0 then return 0, false, math.huge end
    local cost = 0
    local hardBlock = false
    local minDist = math.huge
    local hw = halfWidth or 22
    local m = extraMargin or 18
    for i = 1, #cells do
        local c = cells[i]
        local dx, dz = px - c.x, pz - c.z
        local r = c.r or 28
        local softR = r + hw + m + 95
        local d2 = dx * dx + dz * dz
        if d2 <= softR * softR then
            local d = math.sqrt(d2) - r
            if d < minDist then minDist = d end
            if d <= hw + 10 then
                hardBlock = true
                cost = cost + 5.8
            elseif d < (hw + m + 95) then
                local u = 1 - (d / math.max(hw + m + 95, 1))
                cost = cost + 2.4 * (u * u * 0.7 + u * 0.3)
            end
        end
    end
    return cost, hardBlock, minDist
end

-- ==============================================================================
-- BOUNDED 8-CONNECTED A* TACTICAL PATHFINDER
-- Plans optimal obstacle-free curved legs across BOTH game data AND live
-- camera-scanned cells, then string-pulls the polyline into smooth waypoints.
-- ==============================================================================
local NEIGHBORS = {
    {  1,  0, 1.0 },
    { -1,  0, 1.0 },
    {  0,  1, 1.0 },
    {  0, -1, 1.0 },
    {  1,  1, 1.4142 },
    { -1,  1, 1.4142 },
    {  1, -1, 1.4142 },
    { -1, -1, 1.4142 },
}

local function footprintDist(px, pz, fp)
    local dx, dz = px - fp.x, pz - fp.z
    local a = dx * (-fp.lz) + dz * fp.lx
    local b = dx * fp.lx + dz * fp.lz
    local qx = math.abs(a) - fp.halfX
    local qz = math.abs(b) - fp.halfZ
    local ox = (qx > 0) and qx or 0
    local oz = (qz > 0) and qz or 0
    local outD = math.sqrt(ox * ox + oz * oz)
    if outD > 0 then return outD end
    return math.max(qx, qz)
end

local function evalGridCell(wx, wz, profile, snap, extraMargin, includeCam)
    local hw = (profile and profile.halfWidth) or 22
    local cost = 0
    local blocked = false

    -- 1. Exact SeaFormations OBBs
    if snap and snap.footprints then
        for i = 1, #snap.footprints do
            local fp = snap.footprints[i]
            local reach = fp.reach or (math.max(fp.halfX, fp.halfZ) * 1.42)
            local isGiant = (reach >= 180)
            local pad = isGiant and 210 or 125
            local maxR = reach + hw + extraMargin + pad
            local dx, dz = wx - fp.x, wz - fp.z
            if (dx * dx + dz * dz) <= (maxR * maxR) then
                local d = footprintDist(wx, wz, fp)
                if d <= hw + (isGiant and 22 or 12) then
                    return 999, true
                elseif d < hw + extraMargin + pad then
                    local u = 1 - (d / math.max(hw + extraMargin + pad, 1))
                    cost = cost + (isGiant and 4.5 or 3.0) * u * u
                end
            end
        end
    end

    -- 2. Live Camera-Frustum Scanned Obstacles (unindexed rocks, islands, docks, Lairs!)
    if includeCam then
        local cCost, cBlk = Map3D.QueryCamObstacleCost(wx, wz, hw, extraMargin)
        if cBlk then return 999, true end
        cost = cost + cCost * 0.9
    end

    -- 3. SeaMap shoreline
    if snap and snap.seaMap and type(snap.seaMap.toShore) == "function" then
        local okTS, ts = pcall(snap.seaMap.toShore, wx, wz)
        if okTS and type(ts) == "number" and ts == ts then
            if ts < -(hw * 0.35) then
                return 999, true
            elseif ts < hw + extraMargin + 65 then
                cost = cost + 2.8 * (1 - math.max(ts, 0) / math.max(hw + extraMargin + 65, 1))
            end
        end
    end

    -- 4. SeaChart.Isles
    if snap and snap.isles then
        for i = 1, #snap.isles do
            local isle = snap.isles[i]
            local dx, dz = wx - isle.x, wz - isle.z
            local d = math.sqrt(dx * dx + dz * dz)
            if d < isle.r + hw + 10 then return 999, true end
            local softR = isle.r + hw + extraMargin + 130
            if d < softR then
                cost = cost + 2.2 * (1 - d / softR)
            end
        end
    end

    -- 5. Twisters / Vortices / Ships
    if snap then
        if snap.twisters then
            for i = 1, #snap.twisters do
                local tw = snap.twisters[i]
                local d = math.sqrt((wx - tw.x)^2 + (wz - tw.z)^2)
                if d < tw.r + hw + 30 then return 999, true end
                if d < tw.r + hw + 160 then cost = cost + 4.0 * (1 - d / (tw.r + hw + 160)) end
            end
        end
        if snap.vortices then
            for i = 1, #snap.vortices do
                local v = snap.vortices[i]
                local d = math.sqrt((wx - v.x)^2 + (wz - v.z)^2)
                if d < v.r + hw + 26 then return 999, true end
                if d < v.r + hw + 160 then cost = cost + 4.5 * (1 - d / (v.r + hw + 160)) end
            end
        end
        if snap.ships then
            for i = 1, #snap.ships do
                local sh = snap.ships[i]
                local d = math.sqrt((wx - sh.x)^2 + (wz - sh.z)^2)
                if d < sh.r + hw + 12 then return 999, true end
                if d < sh.r + hw + 85 then cost = cost + 2.0 * (1 - d / (sh.r + hw + 85)) end
            end
        end
    end

    return cost, blocked
end

local function hasLineOfSight(ax, az, bx, bz, profile, snap, extraMargin, includeCam)
    local dist = math.sqrt((bx - ax)^2 + (bz - az)^2)
    local steps = math.max(2, math.ceil(dist / 52))
    for s = 1, steps - 1 do
        local u = s / steps
        local px = ax + (bx - ax) * u
        local pz = az + (bz - az) * u
        local _, blk = evalGridCell(px, pz, profile, snap, extraMargin, includeCam)
        if blk then return false end
    end
    return true
end

function Map3D.PlanRoute(startPos, goalDirX, goalDirZ, profile, snap, extraMargin, opts)
    opts = type(opts) == "table" and opts or {}
    local now = os.clock()
    local includeCam = (opts.includeCam ~= false)

    local dmag = math.sqrt(goalDirX * goalDirX + goalDirZ * goalDirZ)
    if dmag > 0.001 then goalDirX, goalDirZ = goalDirX / dmag, goalDirZ / dmag else goalDirX, goalDirZ = 0, -1 end

    -- Throttle replan unless forced or target shifted significantly
    local dirDot = goalDirX * State.LastTargetDirX + goalDirZ * State.LastTargetDirZ
    if not opts.force and (now - State.RouteAt) < ASTAR_REPLAN_SEC and dirDot > 0.94 and #State.Route >= 2 then
        -- Still pick fresh lookahead waypoint along cached path
        local lookX, lookZ = goalDirX, goalDirZ
        for i = 2, #State.Route do
            local wp = State.Route[i]
            local dx, dz = wp.x - startPos.X, wp.z - startPos.Z
            local d = math.sqrt(dx * dx + dz * dz)
            if d >= 110 then
                lookX, lookZ = dx / d, dz / d
                break
            end
        end
        return lookX, lookZ, State.Route
    end

    local t0 = os.clock()
    State.RouteAt = now
    State.LastTargetDirX = goalDirX
    State.LastTargetDirZ = goalDirZ

    local sx, sz = startPos.X, startPos.Z
    local step = ASTAR_STEP
    local H = ASTAR_HALF_CELLS
    local goalDist = (H - 1.5) * step
    local gxIdx = math.clamp(math.floor((goalDirX * goalDist) / step + 0.5), -H, H)
    local gzIdx = math.clamp(math.floor((goalDirZ * goalDist) / step + 0.5), -H, H)

    -- Push goal out of hard-blocked cells if needed
    local function gKey(ix, iz) return (ix + 64) * 128 + (iz + 64) end
    local function toWorld(ix, iz) return sx + ix * step, sz + iz * step end

    local bestGoalIx, bestGoalIz = gxIdx, gzIdx
    local _, gBlk = evalGridCell(sx + gxIdx * step, sz + gzIdx * step, profile, snap, extraMargin, includeCam)
    if gBlk then
        local found = false
        for rad = 1, 5 do
            for ox = -rad, rad do
                for oz = -rad, rad do
                    local tx, tz = gxIdx + ox, gzIdx + oz
                    if math.abs(tx) <= H and math.abs(tz) <= H then
                        local wx, wz = toWorld(tx, tz)
                        local _, b = evalGridCell(wx, wz, profile, snap, extraMargin, includeCam)
                        if not b then
                            bestGoalIx, bestGoalIz = tx, tz
                            found = true
                            break
                        end
                    end
                end
                if found then break end
            end
            if found then break end
        end
    end

    local startK = gKey(0, 0)
    local goalK = gKey(bestGoalIx, bestGoalIz)
    local _, startBlocked = evalGridCell(sx, sz, profile, snap, extraMargin, includeCam)
    local gScore = { [startK] = 0 }
    local fScore = { [startK] = math.sqrt(bestGoalIx * bestGoalIx + bestGoalIz * bestGoalIz) * step }
    local cameFrom = {}
    local closed = {}
    local cellX = { [startK] = 0 }
    local cellZ = { [startK] = 0 }
    local costCache = {}

    -- Compact open list (with <= 780 expansions linear pop of min f is < 0.8 ms in Luau!)
    local open = { startK }
    local inOpen = { [startK] = true }
    local expanded = 0
    local bestFallbackK = startK
    local bestFallbackH = fScore[startK]
    local reached = false

    while #open > 0 and expanded < ASTAR_MAX_EXPANSIONS do
        local bestIdx = 1
        local bestF = fScore[open[1]] or math.huge
        for i = 2, #open do
            local fi = fScore[open[i]] or math.huge
            if fi < bestF then
                bestF = fi
                bestIdx = i
            end
        end
        local curK = open[bestIdx]
        open[bestIdx] = open[#open]
        open[#open] = nil
        inOpen[curK] = nil

        if curK == goalK then
            reached = true
            break
        end
        closed[curK] = true
        expanded = expanded + 1

        local cx, cz = cellX[curK], cellZ[curK]
        local curH = math.sqrt((bestGoalIx - cx)^2 + (bestGoalIz - cz)^2) * step
        if curH < bestFallbackH then
            bestFallbackH = curH
            bestFallbackK = curK
        end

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
                        local wx, wz = toWorld(nx, nz)
                        pen, blk = evalGridCell(wx, wz, profile, snap, extraMargin, includeCam)
                        costCache[nk] = { pen, blk }
                    end
                    local allowStep = (not blk) or (startBlocked and math.abs(nx) <= 4 and math.abs(nz) <= 4)
                    if allowStep then
                        local escPen = blk and 22 or 0
                        local tentativeG = curG + nb[3] * step + (pen + escPen) * step * 0.72
                        if tentativeG < (gScore[nk] or math.huge) then
                            cameFrom[nk] = curK
                            cellX[nk] = nx
                            cellZ[nk] = nz
                            gScore[nk] = tentativeG
                            local h = math.sqrt((bestGoalIx - nx)^2 + (bestGoalIz - nz)^2) * step
                            fScore[nk] = tentativeG + h * 1.12
                            if not inOpen[nk] then
                                inOpen[nk] = true
                                open[#open + 1] = nk
                            end
                        end
                    end
                end
            end
        end
    end

    local endK = reached and goalK or bestFallbackK
    local rawPath = {}
    local trace = endK
    local guard = 0
    while trace and guard < 120 do
        guard = guard + 1
        local wx, wz = toWorld(cellX[trace] or 0, cellZ[trace] or 0)
        rawPath[#rawPath + 1] = { x = wx, z = wz }
        if trace == startK then break end
        trace = cameFrom[trace]
    end

    -- Reverse to start -> goal
    local rev = {}
    for i = #rawPath, 1, -1 do
        rev[#rev + 1] = rawPath[i]
    end

    -- String-pull smoothing: drop redundant intermediate zig-zag cells
    local smooth = {}
    if #rev > 0 then
        smooth[1] = rev[1]
        local i = 1
        while i < #rev do
            local furthest = i + 1
            for j = #rev, i + 2, -1 do
                if hasLineOfSight(rev[i].x, rev[i].z, rev[j].x, rev[j].z, profile, snap, extraMargin, includeCam) then
                    furthest = j
                    break
                end
            end
            smooth[#smooth + 1] = rev[furthest]
            i = furthest
        end
    else
        smooth[1] = { x = sx, z = sz }
        smooth[2] = { x = sx + goalDirX * 300, z = sz + goalDirZ * 300 }
    end

    local totalDist = 0
    for i = 2, #smooth do
        totalDist = totalDist + math.sqrt((smooth[i].x - smooth[i - 1].x)^2 + (smooth[i].z - smooth[i - 1].z)^2)
    end

    State.Route = smooth
    State.RouteGoalX, State.RouteGoalZ = toWorld(bestGoalIx, bestGoalIz)
    State.RouteDist = totalDist
    State.RouteComputeMs = (os.clock() - t0) * 1000
    State.RouteBlocked = not reached
    State.RouteNodesVisited = expanded

    local lookX, lookZ = goalDirX, goalDirZ
    for i = 2, #smooth do
        local wp = smooth[i]
        local dx, dz = wp.x - sx, wp.z - sz
        local d = math.sqrt(dx * dx + dz * dz)
        if d >= 110 then
            lookX, lookZ = dx / d, dz / d
            break
        end
    end
    return lookX, lookZ, smooth
end

-- Called every Auto Sail tick by polar_sea_events.lua
function Map3D.UpdateNavState(payload)
    State.Nav = payload
end

-- ==============================================================================
-- 3D VIEWPORTFRAME TACTICAL MAP UI (POOLED, ZERO GC CHURN)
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

local function makeCylinder(parent, name, color, transparency, material)
    local p = makePart(parent, name, color, transparency, material)
    p.Shape = Enum.PartType.Cylinder
    return p
end

local function makeBeamSeg(part, ax, ay, az, bx, by, bz, thickness)
    local a = Vector3.new(ax, ay, az)
    local b = Vector3.new(bx, by, bz)
    local delta = b - a
    local len = delta.Magnitude
    if len < 1 then
        part.CFrame = HIDE_CF
        return
    end
    local mid = (a + b) * 0.5
    part.Size = Vector3.new(thickness, thickness, len)
    part.CFrame = CFrame.lookAt(mid, b)
end

local function initPools(worldModel)
    local pools = {}
    local function buildPool(key, count, fn)
        local arr = table.create(count)
        for i = 1, count do
            arr[i] = fn(i)
        end
        pools[key] = arr
    end

    buildPool("rocks", POOL_LIMITS.rocks, function(i)
        return makePart(worldModel, "Rock_" .. i, Color3.fromRGB(205, 118, 62), 0.15, Enum.Material.Slate)
    end)
    buildPool("camBlocks", POOL_LIMITS.camBlocks, function(i)
        return makePart(worldModel, "CamObs_" .. i, Color3.fromRGB(52, 218, 178), 0.18, Enum.Material.SmoothPlastic)
    end)
    buildPool("shoreTiles", POOL_LIMITS.shoreTiles, function(i)
        return makePart(worldModel, "Shore_" .. i, Color3.fromRGB(36, 138, 112), 0.55, Enum.Material.SmoothPlastic)
    end)
    buildPool("isles", POOL_LIMITS.isles, function(i)
        return makeCylinder(worldModel, "Isle_" .. i, Color3.fromRGB(48, 165, 120), 0.42, Enum.Material.SmoothPlastic)
    end)
    buildPool("hazards", POOL_LIMITS.hazards, function(i)
        return makeCylinder(worldModel, "Haz_" .. i, Color3.fromRGB(185, 70, 255), 0.35, Enum.Material.Neon)
    end)
    buildPool("ships", POOL_LIMITS.ships, function(i)
        return makePart(worldModel, "Ship_" .. i, Color3.fromRGB(255, 195, 75), 0.25, Enum.Material.SmoothPlastic)
    end)
    buildPool("beacons", POOL_LIMITS.beacons, function(i)
        return makeCylinder(worldModel, "Beacon_" .. i, Color3.fromRGB(80, 195, 255), 0.45, Enum.Material.Neon)
    end)
    buildPool("routeSegs", POOL_LIMITS.routeSegs, function(i)
        return makePart(worldModel, "RouteSeg_" .. i, Color3.fromRGB(52, 255, 120), 0.10, Enum.Material.Neon)
    end)
    buildPool("routeNodes", POOL_LIMITS.routeNodes, function(i)
        local p = makePart(worldModel, "RouteNode_" .. i, Color3.fromRGB(170, 255, 190), 0.05, Enum.Material.Neon)
        p.Shape = Enum.PartType.Ball
        return p
    end)
    buildPool("harborSegs", POOL_LIMITS.harborSegs, function(i)
        return makePart(worldModel, "HarborSeg_" .. i, Color3.fromRGB(64, 210, 255), 0.12, Enum.Material.Neon)
    end)
    buildPool("rings", POOL_LIMITS.rings, function(i)
        local p = makeCylinder(worldModel, "RangeRing_" .. i, Color3.fromRGB(70, 125, 195), 0.86, Enum.Material.Neon)
        return p
    end)

    State.Pools = pools

    -- Dynamic hero objects
    local dyn = {}
    dyn.sea = makePart(worldModel, "SeaPlane", Color3.fromRGB(12, 34, 62), 0.22, Enum.Material.SmoothPlastic)
    dyn.sea.Size = Vector3.new(2048, 1, 2048)
    local seaMesh = Instance.new("SpecialMesh")
    seaMesh.MeshType = Enum.MeshType.Brick
    seaMesh.Scale = Vector3.new(2.7, 1, 2.7)
    seaMesh.Parent = dyn.sea
    dyn.boatHull = makePart(worldModel, "OwnBoatHull", Color3.fromRGB(235, 248, 255), 0.0, Enum.Material.SmoothPlastic)
    dyn.boatNose = makePart(worldModel, "OwnBoatNose", Color3.fromRGB(56, 220, 255), 0.0, Enum.Material.Neon)
    dyn.boatMargin = makePart(worldModel, "OwnBoatMargin", Color3.fromRGB(56, 180, 255), 0.78, Enum.Material.Neon)
    dyn.velArrow = makePart(worldModel, "VelArrow", Color3.fromRGB(255, 232, 70), 0.05, Enum.Material.Neon)
    dyn.targetArrow = makePart(worldModel, "TargetArrow", Color3.fromRGB(110, 175, 255), 0.25, Enum.Material.Neon)
    dyn.camRayL = makePart(worldModel, "CamConeL", Color3.fromRGB(80, 245, 255), 0.45, Enum.Material.Neon)
    dyn.camRayR = makePart(worldModel, "CamConeR", Color3.fromRGB(80, 245, 255), 0.45, Enum.Material.Neon)
    dyn.camRayM = makePart(worldModel, "CamConeM", Color3.fromRGB(80, 245, 255), 0.72, Enum.Material.Neon)
    State.Dynamic = dyn
end

local function hidePool(arr, fromIdx)
    if not arr then return end
    for i = fromIdx, #arr do
        arr[i].CFrame = HIDE_CF
    end
end

local function updateModeButtons()
    for id, btn in pairs(State.ModeBtns) do
        local active = (State.ViewMode == id)
        btn.BackgroundColor3 = active and Color3.fromRGB(68, 92, 235) or Color3.fromRGB(30, 34, 48)
        btn.TextColor3 = active and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(180, 190, 215)
    end
end

local function updateLayerButtons()
    for id, btn in pairs(State.LayerBtns) do
        local active = (State.Layers[id] == true)
        btn.BackgroundColor3 = active and Color3.fromRGB(34, 125, 110) or Color3.fromRGB(30, 34, 48)
        btn.TextColor3 = active and Color3.fromRGB(230, 255, 246) or Color3.fromRGB(150, 160, 180)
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
    win.Position = UDim2.new(1, -10, 0.5, 0)
    win.Size = UDim2.new(0, 420, 0, 368)
    win.BackgroundColor3 = Color3.fromRGB(14, 16, 24)
    win.BackgroundTransparency = 0.06
    win.BorderSizePixel = 0
    win.Active = true
    win.Draggable = true
    win.Visible = State.Open
    win.Parent = gui

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 10)
    corner.Parent = win

    local stroke = Instance.new("UIStroke")
    stroke.Color = Color3.fromRGB(68, 92, 235)
    stroke.Thickness = 1.4
    stroke.Transparency = 0.25
    stroke.Parent = win

    -- Header bar
    local header = Instance.new("Frame")
    header.Name = "Header"
    header.Size = UDim2.new(1, 0, 0, 32)
    header.BackgroundColor3 = Color3.fromRGB(22, 26, 38)
    header.BorderSizePixel = 0
    header.Parent = win
    local hCorner = Instance.new("UICorner")
    hCorner.CornerRadius = UDim.new(0, 10)
    hCorner.Parent = header

    local title = Instance.new("TextLabel")
    title.BackgroundTransparency = 1
    title.Position = UDim2.new(0, 12, 0, 0)
    title.Size = UDim2.new(1, -185, 1, 0)
    title.Font = Enum.Font.GothamBold
    title.TextSize = 13
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.TextColor3 = Color3.fromRGB(235, 242, 255)
    title.Text = "Polar Mapa 3D Tactico"
    title.Parent = header

    local function makeTopBtn(text, posX, width, cb)
        local b = Instance.new("TextButton")
        b.Position = UDim2.new(1, posX, 0, 5)
        b.Size = UDim2.new(0, width, 0, 22)
        b.BackgroundColor3 = Color3.fromRGB(30, 34, 48)
        b.BorderSizePixel = 0
        b.Font = Enum.Font.GothamBold
        b.TextSize = 11
        b.TextColor3 = Color3.fromRGB(220, 230, 250)
        b.Text = text
        b.AutoButtonColor = true
        b.Parent = header
        local c = Instance.new("UICorner")
        c.CornerRadius = UDim.new(0, 5)
        c.Parent = b
        b.MouseButton1Click:Connect(cb)
        return b
    end

    State.ModeBtns["3D"] = makeTopBtn("3D", -174, 34, function() State.ViewMode = "3D"; State.Pitch = math.rad(38); updateModeButtons() end)
    State.ModeBtns["TOP"] = makeTopBtn("TOP", -136, 36, function() State.ViewMode = "TOP"; State.Pitch = math.rad(86); updateModeButtons() end)
    State.ModeBtns["CAM"] = makeTopBtn("CAM", -96, 38, function() State.ViewMode = "CAM"; State.Pitch = math.rad(34); updateModeButtons() end)
    makeTopBtn("-", -54, 22, function() State.Zoom = math.clamp(State.Zoom * 1.24, 260, 2600) end)
    makeTopBtn("+", -28, 22, function() State.Zoom = math.clamp(State.Zoom / 1.24, 260, 2600) end)
    updateModeButtons()

    -- ViewportFrame
    local vp = Instance.new("ViewportFrame")
    vp.Name = "Viewport3D"
    vp.Position = UDim2.new(0, 8, 0, 38)
    vp.Size = UDim2.new(1, -16, 1, -114)
    vp.BackgroundColor3 = Color3.fromRGB(9, 16, 29)
    vp.BorderSizePixel = 0
    vp.Ambient = Color3.fromRGB(165, 185, 220)
    vp.LightColor = Color3.fromRGB(255, 250, 240)
    vp.LightDirection = Vector3.new(-0.4, -1.0, -0.3)
    vp.Active = true
    vp.Parent = win

    local vpCorner = Instance.new("UICorner")
    vpCorner.CornerRadius = UDim.new(0, 8)
    vpCorner.Parent = vp

    local worldModel = Instance.new("WorldModel")
    worldModel.Parent = vp
    local cam = Instance.new("Camera")
    cam.FieldOfView = 55
    cam.Parent = vp
    vp.CurrentCamera = cam

    -- Legend chip overlay (top-left of viewport)
    local legend = Instance.new("TextLabel")
    legend.BackgroundColor3 = Color3.fromRGB(12, 16, 26)
    legend.BackgroundTransparency = 0.25
    legend.Position = UDim2.new(0, 8, 0, 8)
    legend.Size = UDim2.new(0, 232, 0, 18)
    legend.Font = Enum.Font.Gotham
    legend.TextSize = 10
    legend.TextXAlignment = Enum.TextXAlignment.Center
    legend.TextColor3 = Color3.fromRGB(205, 222, 245)
    legend.Text = "Roca(Naranja) Escan(Verde) Ruta(Lima) Cam(Cian)"
    legend.Parent = vp
    local lgC = Instance.new("UICorner")
    lgC.CornerRadius = UDim.new(0, 4)
    lgC.Parent = legend

    -- Close button overlay (top-right inside viewport)
    local xBtn = Instance.new("TextButton")
    xBtn.Position = UDim2.new(1, -54, 0, 8)
    xBtn.Size = UDim2.new(0, 46, 0, 18)
    xBtn.BackgroundColor3 = Color3.fromRGB(120, 38, 48)
    xBtn.BackgroundTransparency = 0.15
    xBtn.BorderSizePixel = 0
    xBtn.Font = Enum.Font.GothamBold
    xBtn.TextSize = 10
    xBtn.TextColor3 = Color3.fromRGB(255, 230, 230)
    xBtn.Text = "Cerrar"
    xBtn.Parent = vp
    local xC = Instance.new("UICorner")
    xC.CornerRadius = UDim.new(0, 4)
    xC.Parent = xBtn
    xBtn.MouseButton1Click:Connect(function() Map3D.SetOpen(false) end)

    -- Layer toggle strip
    local layerRow = Instance.new("Frame")
    layerRow.BackgroundTransparency = 1
    layerRow.Position = UDim2.new(0, 8, 1, -72)
    layerRow.Size = UDim2.new(1, -16, 0, 22)
    layerRow.Parent = win

    local layerDefs = {
        { id = "rocks", lbl = "Rocas" },
        { id = "cam", lbl = "Escan 3D" },
        { id = "shore", lbl = "Costa" },
        { id = "route", lbl = "Ruta A*" },
        { id = "events", lbl = "Eventos" },
    }
    local btnW = math.floor((404 - 16) / #layerDefs)
    for idx, def in ipairs(layerDefs) do
        local b = Instance.new("TextButton")
        b.Position = UDim2.new(0, (idx - 1) * (btnW + 4), 0, 0)
        b.Size = UDim2.new(0, btnW, 1, 0)
        b.BorderSizePixel = 0
        b.Font = Enum.Font.GothamBold
        b.TextSize = 10
        b.Text = def.lbl
        b.Parent = layerRow
        local c = Instance.new("UICorner")
        c.CornerRadius = UDim.new(0, 5)
        c.Parent = b
        b.MouseButton1Click:Connect(function()
            State.Layers[def.id] = not State.Layers[def.id]
            updateLayerButtons()
        end)
        State.LayerBtns[def.id] = b
    end
    updateLayerButtons()

    -- Telemetry footer (2 crisp lines)
    local hud = Instance.new("TextLabel")
    hud.Name = "Telemetry"
    hud.BackgroundColor3 = Color3.fromRGB(20, 24, 36)
    hud.BorderSizePixel = 0
    hud.Position = UDim2.new(0, 8, 1, -46)
    hud.Size = UDim2.new(1, -16, 0, 38)
    hud.Font = Enum.Font.Code
    hud.TextSize = 11
    hud.TextXAlignment = Enum.TextXAlignment.Left
    hud.TextYAlignment = Enum.TextYAlignment.Center
    hud.TextWrapped = true
    hud.TextColor3 = Color3.fromRGB(235, 245, 255)
    hud.Text = "  Esperando datos del barco / camara..."
    hud.Parent = win
    local hudC = Instance.new("UICorner")
    hudC.CornerRadius = UDim.new(0, 6)
    hudC.Parent = hud
    local hudPad = Instance.new("UIPadding")
    hudPad.PaddingLeft = UDim.new(0, 6)
    hudPad.PaddingRight = UDim.new(0, 6)
    hudPad.Parent = hud

    -- Orbit drag & scroll zoom inside ViewportFrame
    table.insert(State.Connections, vp.InputBegan:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
            State.Dragging = true
            State.LastDragPos = inp.Position
        end
    end))
    table.insert(State.Connections, UserInputService.InputEnded:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
            State.Dragging = false
            State.LastDragPos = nil
        end
    end))
    table.insert(State.Connections, UserInputService.InputChanged:Connect(function(inp)
        if State.Dragging and State.LastDragPos and (inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch) then
            local delta = inp.Position - State.LastDragPos
            State.LastDragPos = inp.Position
            State.Yaw = State.Yaw - delta.X * 0.0085
            if State.ViewMode ~= "TOP" then
                State.Pitch = math.clamp(State.Pitch + delta.Y * 0.007, math.rad(16), math.rad(86))
            end
        elseif inp.UserInputType == Enum.UserInputType.MouseWheel and State.Open then
            local mp = UserInputService:GetMouseLocation()
            local ap, as = vp.AbsolutePosition, vp.AbsoluteSize
            if mp.X >= ap.X and mp.X <= ap.X + as.X and mp.Y >= ap.Y and mp.Y <= ap.Y + as.Y then
                local mult = (inp.Position.Z > 0) and 0.85 or 1.18
                State.Zoom = math.clamp(State.Zoom * mult, 260, 2600)
            end
        end
    end))

    initPools(worldModel)

    State.Gui = gui
    State.Window = win
    State.Viewport = vp
    State.WorldModel = worldModel
    State.Camera = cam
    State.Labels.hud = hud

    return gui
end

-- ==============================================================================
-- LIVE 3D SCENE RENDERER (Uses pooled parts relative to boat origin)
-- ==============================================================================
local function sampleShoreTiles(sm, px, pz, seaLevel)
    local now = os.clock()
    if (now - State.LastShoreAt) < 0.85 then
        return State.ShoreCache
    end
    State.LastShoreAt = now
    local out = State.ShoreCache
    table.clear(out)
    if not sm or type(sm.toShore) ~= "function" then return out end
    local grid = 135
    local count = 0
    for gx = -4, 4 do
        for gz = -4, 4 do
            local wx, wz = px + gx * grid, pz + gz * grid
            local ok, ts = pcall(sm.toShore, wx, wz)
            if ok and type(ts) == "number" and ts <= 95 then
                count = count + 1
                if count <= POOL_LIMITS.shoreTiles then
                    out[count] = {
                        x = wx,
                        z = wz,
                        land = (ts < 0),
                        h = (ts < 0) and math.clamp(-ts * 0.16 + 18, 18, 95) or 6,
                    }
                end
            end
        end
    end
    return out
end

-- Standalone fallback snapshot when the map is open WITHOUT Auto Sail running
local FallbackCache = { at = 0, snap = nil, sm = nil, sf = nil, isles = nil }
local function ensureFallbackSnapshot(pos)
    local now = os.clock()
    if FallbackCache.snap and (now - FallbackCache.at) < 0.75 then
        return FallbackCache.snap
    end
    FallbackCache.at = now
    if FallbackCache.sm == nil then
        local ok, m = pcall(function() return require(ReplicatedStorage.Modules.World.SeaMap) end)
        FallbackCache.sm = ok and m or false
    end
    if FallbackCache.sf == nil then
        local ok, m = pcall(function() return require(ReplicatedStorage.Modules.World.SeaFormations) end)
        FallbackCache.sf = ok and m or false
    end
    if FallbackCache.isles == nil then
        local ok, m = pcall(function() return require(ReplicatedStorage.React.Components.SeaChart.Isles) end)
        FallbackCache.isles = ok and m or false
    end
    local snap = { footprints = {}, isles = {}, twisters = {}, vortices = {}, waves = {}, ships = {}, seaMap = FallbackCache.sm or nil }
    local px, pz = pos.X, pos.Z
    local R = 2150
    if FallbackCache.sf and type(FallbackCache.sf.footprintsIn) == "function" then
        pcall(FallbackCache.sf.footprintsIn, px - R, pz - R, px + R, pz + R, snap.footprints)
    end
    if FallbackCache.isles and type(FallbackCache.isles.get) == "function" then
        pcall(function()
            for _, isle in ipairs(FallbackCache.isles.get(px, pz, R)) do
                table.insert(snap.isles, { x = isle.x, z = isle.z, r = math.max(isle.width or 180, isle.depth or 180) * 0.5 })
            end
        end)
    end
    local boatsF = workspace:FindFirstChild("Boats")
    if boatsF then
        for _, b in ipairs(boatsF:GetChildren()) do
            if b:IsA("Model") then
                local okP, pv = pcall(function() return b:GetPivot().Position end)
                if okP and pv and math.sqrt((pv.X - px)^2 + (pv.Z - pz)^2) <= R then
                    table.insert(snap.ships, { x = pv.X, z = pv.Z, r = 42 })
                end
            end
        end
    end
    FallbackCache.snap = snap
    return snap
end

function Map3D.Render()
    if not State.Open or not State.Viewport or not State.Camera then return end
    local now = os.clock()
    if (now - State.LastRenderAt) < RENDER_INTERVAL then return end
    State.LastRenderAt = now

    local nav = State.Nav
    local char = LocalPlayer and LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    local pos = (nav and nav.pos) or (hrp and hrp.Position)
    if not pos then return end

    local activeSnap = (nav and nav.snap and (now - (nav.at or 0)) < 1.2) and nav.snap or ensureFallbackSnapshot(pos)
    if (not nav or (now - (nav.at or 0)) > 1.2) and State.Layers.route then
        local lv = hrp and hrp.CFrame.LookVector or Vector3.new(0, 0, -1)
        pcall(Map3D.PlanRoute, pos, lv.X, lv.Z, nil, activeSnap, 24, { includeCam = State.Layers.cam })
    end

    local seaLevel = getWaterLevel()
    local ox, oy, oz = pos.X, seaLevel, pos.Z
    local lx = (nav and nav.lx) or 0
    local lz = (nav and nav.lz) or -1
    if not nav and hrp then
        local lv = hrp.CFrame.LookVector
        lx, lz = lv.X, lv.Z
    end
    local lmag = math.sqrt(lx * lx + lz * lz)
    if lmag > 0.001 then lx, lz = lx / lmag, lz / lmag else lx, lz = 0, -1 end

    -- Always keep world centered near (0, 0, 0) in ViewportFrame for razor-sharp float precision!
    local pools = State.Pools
    local dyn = State.Dynamic

    dyn.sea.CFrame = CFrame.new(0, -1.5, 0)

    -- Range rings (100m=1000st? No, Blox Fruits SeaChart.Logic.meters uses 1m=10st -> 200st=20m, 500st=50m, 1000st=100m)
    local ringRadii = { 250, 600, 1100 }
    for i = 1, POOL_LIMITS.rings do
        local r = ringRadii[i]
        local p = pools.rings[i]
        p.Size = Vector3.new(0.6, r * 2, r * 2)
        p.CFrame = CFrame.new(0, 0.2, 0) * CFrame.Angles(0, 0, math.rad(90))
    end

    -- Own boat hull box + margin + bow indicator
    local prof = (nav and nav.profile) or { width = 38, length = 85, halfWidth = 19, bowOffset = 45, sternOffset = 40 }
    local boatYawCF = CFrame.lookAt(Vector3.new(0, 10, 0), Vector3.new(lx * 10, 10, lz * 10))
    dyn.boatHull.Size = Vector3.new(math.max(prof.width, 16), 16, math.max(prof.length, 32))
    dyn.boatHull.CFrame = boatYawCF
    dyn.boatNose.Size = Vector3.new(math.max(prof.width * 0.45, 8), 18, 14)
    dyn.boatNose.CFrame = boatYawCF * CFrame.new(0, 2, -math.max(prof.length * 0.5, 16) - 6)
    local margin = (nav and nav.margin) or 24
    dyn.boatMargin.Size = Vector3.new(math.max(prof.width + margin * 2, 32), 2, math.max(prof.length + margin * 2, 48))
    dyn.boatMargin.CFrame = boatYawCF * CFrame.new(0, -8.5, 0)

    -- Velocity / heading vector
    local speed = (nav and nav.speed) or 0
    local vLen = math.clamp(math.max(speed * 2.2, 85), 85, 520)
    local planStatus = (nav and nav.status) or "Libre"
    local isRev = planStatus == "Reversa" or planStatus == "Pivote salida"
    local isDodge = planStatus:find("Esquiva", 1, true) or planStatus:find("Rodeando", 1, true) or planStatus:find("Canal", 1, true)
    dyn.velArrow.Color = isRev and Color3.fromRGB(255, 70, 70) or (isDodge and Color3.fromRGB(255, 190, 50) or Color3.fromRGB(100, 255, 160))
    makeBeamSeg(dyn.velArrow, 0, 12, 0, lx * vLen, 12, lz * vLen, 6)

    -- Desired heading arrow
    local tx = (nav and nav.targetX) or lx
    local tz = (nav and nav.targetZ) or lz
    makeBeamSeg(dyn.targetArrow, 0, 15, 0, tx * 240, 15, tz * 240, 4)

    -- Live Camera Frustum Cone (shows where your real screen camera is looking!)
    local rCam = workspace.CurrentCamera
    if rCam then
        local cl = rCam.CFrame.LookVector
        local clx, clz = cl.X, cl.Z
        local cm = math.sqrt(clx * clx + clz * clz)
        if cm > 0.001 then clx, clz = clx / cm, clz / cm else clx, clz = lx, lz end
        local fovHalf = math.rad(math.clamp((rCam.FieldOfView or 70) * 0.55, 22, 48))
        local coneLen = 460
        local function rot2(x, z, a)
            return x * math.cos(a) - z * math.sin(a), x * math.sin(a) + z * math.cos(a)
        end
        local ldx, ldz = rot2(clx, clz, -fovHalf)
        local rdx, rdz = rot2(clx, clz, fovHalf)
        makeBeamSeg(dyn.camRayL, 0, 22, 0, ldx * coneLen, 22, ldz * coneLen, 3.5)
        makeBeamSeg(dyn.camRayR, 0, 22, 0, rdx * coneLen, 22, rdz * coneLen, 3.5)
        makeBeamSeg(dyn.camRayM, ldx * coneLen, 22, ldz * coneLen, rdx * coneLen, 22, rdz * coneLen, 2.5)
    else
        dyn.camRayL.CFrame = HIDE_CF
        dyn.camRayR.CFrame = HIDE_CF
        dyn.camRayM.CFrame = HIDE_CF
    end

    -- Track closest hazard for footer HUD
    local closestD = math.huge
    local closestLbl = "Ninguno"
    local closestDir = ""

    -- 1. SeaFormations exact 3D oriented OBB rocks & giant walls
    local rockIdx = 0
    if State.Layers.rocks and activeSnap and activeSnap.footprints then
        for _, fp in ipairs(activeSnap.footprints) do
            if rockIdx >= POOL_LIMITS.rocks then break end
            local dx, dz = fp.x - ox, fp.z - oz
            local d = math.sqrt(dx * dx + dz * dz)
            if d <= 2100 then
                rockIdx = rockIdx + 1
                local p = pools.rocks[rockIdx]
                local reach = fp.reach or math.max(fp.halfX, fp.halfZ) * 1.42
                local isGiant = (reach >= 180)
                local h = isGiant and 185 or 62
                p.Color = isGiant and Color3.fromRGB(225, 68, 58) or Color3.fromRGB(210, 128, 65)
                p.Size = Vector3.new(math.max(fp.halfX * 2, 10), h, math.max(fp.halfZ * 2, 10))
                local dirV = Vector3.new(fp.lx, 0, fp.lz)
                p.CFrame = CFrame.lookAt(Vector3.new(dx, h * 0.5 - 4, dz), Vector3.new(dx + dirV.X, h * 0.5 - 4, dz + dirV.Z))
                local edgeD = math.max(footprintDist(ox, oz, fp), 0)
                if edgeD < closestD then
                    closestD = edgeD
                    closestLbl = isGiant and "Muro gigante" or "Roca"
                    closestDir = cardinalDir(dx, dz)
                end
            end
        end
    end
    hidePool(pools.rocks, rockIdx + 1)

    -- 2. Live Camera-Scanned 3D obstacles (real screen-projected hits!)
    local camIdx = 0
    if State.Layers.cam then
        local cells = Map3D.GetCamCells()
        for i = 1, #cells do
            if camIdx >= POOL_LIMITS.camBlocks then break end
            local c = cells[i]
            local dx, dz = c.x - ox, c.z - oz
            local d = math.sqrt(dx * dx + dz * dz)
            if d <= 1650 then
                camIdx = camIdx + 1
                local p = pools.camBlocks[camIdx]
                p.Size = Vector3.new(c.sx, c.sy, c.sz)
                local hShade = math.clamp((c.sy or 40) / 160, 0, 1)
                if c.source == "screen" then
                    p.Color = Color3.fromRGB(math.floor(42 + hShade * 55), math.floor(195 + hShade * 48), math.floor(172 + hShade * 40))
                else
                    p.Color = Color3.fromRGB(math.floor(68 + hShade * 45), math.floor(160 + hShade * 55), math.floor(225 + hShade * 25))
                end
                p.CFrame = CFrame.new(dx, (c.y - oy), dz) * (c.cf - c.cf.Position)
                local edgeD = math.max(d - (c.r or 26), 0)
                if edgeD < closestD then
                    closestD = edgeD
                    closestLbl = "Cam:" .. tostring(c.name):sub(1, 14)
                    closestDir = cardinalDir(dx, dz)
                end
            end
        end
    end
    hidePool(pools.camBlocks, camIdx + 1)

    -- 3. Shore contour tiles & SeaChart.Isles
    local shIdx, isIdx = 0, 0
    if State.Layers.shore and activeSnap then
        if activeSnap.seaMap then
            local tiles = sampleShoreTiles(activeSnap.seaMap, ox, oz, seaLevel)
            for i = 1, #tiles do
                local t = tiles[i]
                shIdx = shIdx + 1
                local p = pools.shoreTiles[shIdx]
                p.Color = t.land and Color3.fromRGB(36, 98, 72) or Color3.fromRGB(20, 72, 108)
                p.Transparency = t.land and 0.68 or 0.78
                local th = t.land and math.clamp(t.h * 0.25, 4, 18) or 2
                p.Size = Vector3.new(124, th, 124)
                p.CFrame = CFrame.new(t.x - ox, th * 0.5 - 3, t.z - oz)
            end
        end
        if activeSnap.isles then
            for _, isle in ipairs(activeSnap.isles) do
                if isIdx >= POOL_LIMITS.isles then break end
                local dx, dz = isle.x - ox, isle.z - oz
                if (dx * dx + dz * dz) <= 2600 * 2600 then
                    isIdx = isIdx + 1
                    local p = pools.isles[isIdx]
                    p.Size = Vector3.new(90, isle.r * 2, isle.r * 2)
                    p.CFrame = CFrame.new(dx, 40, dz) * CFrame.Angles(0, 0, math.rad(90))
                end
            end
        end
    end
    hidePool(pools.shoreTiles, shIdx + 1)
    hidePool(pools.isles, isIdx + 1)

    -- 4. Dynamic Hazards, Ships & Sea Events Beacons
    local hzIdx, spIdx, bcIdx = 0, 0, 0
    if State.Layers.events and activeSnap then
        if activeSnap.twisters then
            for _, tw in ipairs(activeSnap.twisters) do
                if hzIdx >= POOL_LIMITS.hazards then break end
                hzIdx = hzIdx + 1
                local p = pools.hazards[hzIdx]
                p.Color = Color3.fromRGB(205, 85, 255)
                p.Size = Vector3.new(165, tw.r * 2, tw.r * 2)
                p.CFrame = CFrame.new(tw.x - ox, 78, tw.z - oz) * CFrame.Angles(0, 0, math.rad(90))
                local d = math.sqrt((tw.x - ox)^2 + (tw.z - oz)^2)
                if d < closestD then closestD = d; closestLbl = "Twister"; closestDir = cardinalDir(tw.x - ox, tw.z - oz) end
            end
        end
        if activeSnap.vortices then
            for _, v in ipairs(activeSnap.vortices) do
                if hzIdx >= POOL_LIMITS.hazards then break end
                hzIdx = hzIdx + 1
                local p = pools.hazards[hzIdx]
                p.Color = Color3.fromRGB(255, 65, 195)
                p.Size = Vector3.new(18, v.r * 2, v.r * 2)
                p.CFrame = CFrame.new(v.x - ox, 4, v.z - oz) * CFrame.Angles(0, 0, math.rad(90))
            end
        end
        if activeSnap.waves then
            for _, w in ipairs(activeSnap.waves) do
                if hzIdx >= POOL_LIMITS.hazards then break end
                hzIdx = hzIdx + 1
                local p = pools.hazards[hzIdx]
                p.Color = Color3.fromRGB(65, 165, 255)
                p.Size = Vector3.new(w.height or 55, 36, w.halfLen * 2)
                p.CFrame = CFrame.lookAt(Vector3.new(w.x - ox, 25, w.z - oz), Vector3.new(w.x - ox + (w.dirX or 0), 25, w.z - oz + (w.dirZ or 1)))
            end
        end
        if activeSnap.ships then
            for _, sh in ipairs(activeSnap.ships) do
                if spIdx >= POOL_LIMITS.ships then break end
                spIdx = spIdx + 1
                local p = pools.ships[spIdx]
                p.Size = Vector3.new(sh.r * 1.1, 28, sh.r * 1.9)
                p.CFrame = CFrame.new(sh.x - ox, 12, sh.z - oz)
            end
        end
        -- SeaBeasts / Terrorshark live markers
        local sbFolder = workspace:FindFirstChild("SeaBeasts")
        if sbFolder then
            for _, sb in ipairs(sbFolder:GetChildren()) do
                if bcIdx >= POOL_LIMITS.beacons then break end
                local okP, pv = pcall(function() return sb:GetPivot().Position end)
                if okP and pv then
                    local dx, dz = pv.X - ox, pv.Z - oz
                    if (dx * dx + dz * dz) <= 2200 * 2200 then
                        bcIdx = bcIdx + 1
                        local p = pools.beacons[bcIdx]
                        p.Color = Color3.fromRGB(255, 60, 85)
                        p.Size = Vector3.new(260, 48, 48)
                        p.CFrame = CFrame.new(dx, 130, dz) * CFrame.Angles(0, 0, math.rad(90))
                    end
                end
            end
        end
        local enFolder = workspace:FindFirstChild("Enemies")
        if enFolder then
            for _, e in ipairs(enFolder:GetChildren()) do
                if bcIdx >= POOL_LIMITS.beacons then break end
                local nm = string.lower(e.Name)
                if nm:find("terror", 1, true) or nm:find("leviathan", 1, true) or nm:find("gravelhead", 1, true) then
                    local eHrp = e:FindFirstChild("HumanoidRootPart")
                    if eHrp then
                        local dx, dz = eHrp.Position.X - ox, eHrp.Position.Z - oz
                        if (dx * dx + dz * dz) <= 2200 * 2200 then
                            bcIdx = bcIdx + 1
                            local p = pools.beacons[bcIdx]
                            p.Color = Color3.fromRGB(255, 110, 40)
                            p.Size = Vector3.new(220, 36, 36)
                            p.CFrame = CFrame.new(dx, 110, dz) * CFrame.Angles(0, 0, math.rad(90))
                        end
                    end
                end
            end
        end
    end
    hidePool(pools.hazards, hzIdx + 1)
    hidePool(pools.ships, spIdx + 1)
    hidePool(pools.beacons, bcIdx + 1)

    -- 5. A* Tactical Route & HarborPath overlay
    local rSegIdx, rNodeIdx, hSegIdx = 0, 0, 0
    if State.Layers.route then
        local route = State.Route
        for i = 2, #route do
            if rSegIdx >= POOL_LIMITS.routeSegs then break end
            local a, b = route[i - 1], route[i]
            rSegIdx = rSegIdx + 1
            makeBeamSeg(pools.routeSegs[rSegIdx], a.x - ox, 18, a.z - oz, b.x - ox, 18, b.z - oz, 8)
            if rNodeIdx < POOL_LIMITS.routeNodes then
                rNodeIdx = rNodeIdx + 1
                pools.routeNodes[rNodeIdx].Size = Vector3.new(18, 18, 18)
                pools.routeNodes[rNodeIdx].CFrame = CFrame.new(b.x - ox, 20, b.z - oz)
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
                    makeBeamSeg(pools.harborSegs[hSegIdx], ax - ox, 24, az - oz, bx - ox, 24, bz - oz, 7)
                end
            end
        end
    end
    hidePool(pools.routeSegs, rSegIdx + 1)
    hidePool(pools.routeNodes, rNodeIdx + 1)
    hidePool(pools.harborSegs, hSegIdx + 1)

    -- Position ViewportFrame camera around (0, 0, 0)
    local yaw = State.Yaw
    if State.ViewMode == "CAM" and rCam then
        local cl = rCam.CFrame.LookVector
        yaw = math.atan2(-cl.X, -cl.Z)
    elseif State.ViewMode == "3D" and not State.Dragging and nav and nav.speed and nav.speed > 5 then
        local targetYaw = math.atan2(-lx, -lz)
        local diff = math.atan2(math.sin(targetYaw - State.Yaw), math.cos(targetYaw - State.Yaw))
        State.Yaw = State.Yaw + diff * 0.14
        yaw = State.Yaw
    end
    local pitch = State.Pitch
    local dist = State.Zoom
    local cp = math.cos(pitch)
    local camOff = Vector3.new(math.sin(yaw) * cp * dist, math.sin(pitch) * dist, math.cos(yaw) * cp * dist)
    State.Camera.CFrame = CFrame.lookAt(camOff, Vector3.new(0, 8, 0))

    -- Update telemetry HUD
    State.ClosestDist = closestD
    State.ClosestLabel = closestLbl
    State.ClosestDir = closestDir

    if State.Labels.hud then
        local etaTxt = "--"
        if speed > 3 and State.RouteDist > 0 then
            etaTxt = string.format("%.0fs", State.RouteDist / speed)
        end
        local proxTxt = (closestD < 99999) and string.format("%s %s %s", closestLbl, fmtMeters(closestD), closestDir) or "Libre"
        local danger = (nav and nav.dangerLv) or 0
        if (not nav or not nav.dangerLv) and activeSnap and activeSnap.seaMap and type(activeSnap.seaMap.level) == "function" then
            local okL, lv = pcall(activeSnap.seaMap.level, pos.X, pos.Z)
            if okL and type(lv) == "number" then danger = lv end
        end
        State.Labels.hud.Text = string.format(
            "Vel: %.0f st/s | %s | Danger Lv%d\nCam: %d | A*: %.1fms (%s) | Prox: %s | ETA %s",
            speed, planStatus, danger,
            State.CamCellCount, State.RouteComputeMs,
            fmtMeters(State.RouteDist),
            proxTxt, etaTxt
        )
    end
end

-- ==============================================================================
-- PUBLIC CONTROLS & LIFECYCLE
-- ==============================================================================
function Map3D.SetOpen(open)
    State.Open = (open == true)
    local gui = buildUI()
    if gui and State.Window then
        State.Window.Visible = State.Open
    end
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
    State.RouteAt = 0
end

function Map3D.Cleanup()
    State.Alive = false
    State.Open = false
    for _, conn in ipairs(State.Connections) do
        pcall(function() conn:Disconnect() end)
    end
    table.clear(State.Connections)
    if State.Gui then
        pcall(function() State.Gui:Destroy() end)
        State.Gui = nil
    end
    State.Window = nil
    State.Viewport = nil
    State.WorldModel = nil
    State.Camera = nil
    table.clear(State.Pools)
    table.clear(State.Dynamic)
end

-- Background Heartbeat loop: scans camera viewport when open or sailing, renders when open
table.insert(State.Connections, RunService.RenderStepped:Connect(function()
    if not State.Alive then return end
    if State.Open then
        local nav = State.Nav
        local char = LocalPlayer and LocalPlayer.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        local boat = nav and nav.boat
        if not boat and char then
            local hum = char:FindFirstChildOfClass("Humanoid")
            local seat = hum and hum.SeatPart
            local boatsF = workspace:FindFirstChild("Boats")
            if seat and boatsF then
                local m = seat:FindFirstAncestorOfClass("Model")
                while m and m.Parent ~= boatsF do m = m.Parent and m.Parent:FindFirstAncestorOfClass("Model") end
                if m and m.Parent == boatsF then boat = m end
            end
        end
        local pos = (nav and nav.pos) or (hrp and hrp.Position)
        pcall(Map3D.ScanCameraViewport, boat, pos)
        pcall(Map3D.Render)
    end
end))

getgenv().PolarSeaMap3D = Map3D
getgenv()._PolarSeaMap3DCleanup = Map3D.Cleanup
local Polar = getgenv().Polar
if Polar then
    Polar.SeaMap3D = Map3D
end

return Map3D
