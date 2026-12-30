--[[
    ==============================================================================
    POLAR HUB | GLOBAL ESP ENGINE (BLOX FRUITS UPDATE 31)
    ==============================================================================
    Motor ESP global ultra-fluido basado en Drawing API con pooling (0 asignaciones
    por frame en RenderStepped), proyeccion nativa (worldtoscreen / Camera),
    Highlights 3D priorizados en gethui() (sin tocar workspace y bajo tope de 31),
    cloneref en servicios y API extensible Polar.ESP para otros modulos.

    Investigado y verificado directamente sobre Blox Fruits Update 31 via Madium:
      - Jugadores: Marine (azul) vs Pirata (rojo), >= 20M Bounty/Honor intenso,
        Aliados por tag "Ally<Name>" (AlliesRoster) en verde suave no molesto.
      - Mobs: unicamente de las 3 islas mas cercanas (excluyendo NPCs y Bosses).
      - NPCs: unicamente de las 6 islas mas cercanas (fusiona Workspace.NPCs +
        ReplicatedStorage.NPCs por streaming).
      - Islas: _WorldOrigin.Locations + Map filtrando dimensiones/pruebas.
      - Bosses Spawn: IsBoss vivos + _WorldOrigin Respawn Markers con timer.
      - Raid Bosses: RaidBoss vivos (sin segmentos duplicados) + SeaBeasts +
        marcadores/nombres de jefes invocados y de evento.
      - Barcos: Workspace.Boats + BoatInfo DisplayName + resolucion real de dueno
        (OwnerId, BoatOwnerPrompt/PromptOwnerId, Owner, ServerSeatOccupant).
      - Frutas (Piso / Spawn): Tools/Modelos con OriginalName/Fruit + RadarNotify.
      - Frutas Instinct v2: AppleSpawner / BananaSpawner / PineappleSpawner (Handle).
      - Extras: Cofres (_ChestTagged/ChestModels + ChestTypes), Flores V2,
        Mirage Gear / Mirage / Prehistoric Egg / Kitsune / Frozen, Bayas.
    ==============================================================================
]]

local cloneref = (type(cloneref) == "function") and cloneref or function(x) return x end
local function Svc(name)
    return cloneref(game:GetService(name))
end

local CollectionService = Svc("CollectionService")
local Players = Svc("Players")
local ReplicatedStorage = Svc("ReplicatedStorage")
local RunService = Svc("RunService")
local Teams = Svc("Teams")
local Workspace = Svc("Workspace")

local LocalPlayer = Players.LocalPlayer
while not LocalPlayer do
    task.wait(0.1)
    LocalPlayer = Players.LocalPlayer
end

local ENV = (type(getgenv) == "function" and getgenv()) or _G
local Polar = ENV.Polar or {}
ENV.Polar = Polar

-- Limpieza segura ante recarga / hot-reload
if type(ENV._PolarGlobalESPCleanup) == "function" then
    pcall(ENV._PolarGlobalESPCleanup)
end

local SESSION_ID = (ENV._PolarGlobalESPSession or 0) + 1
ENV._PolarGlobalESPSession = SESSION_ID

local function IsAlive()
    return ENV._PolarGlobalESPSession == SESSION_ID
end

-- ==============================================================================
-- 1. CAPACIDADES NATIVAS (MADIUM + FALLBACKS UNIVERSALES)
-- ==============================================================================
local HAS_DRAWING = false
pcall(function()
    if Drawing and type(Drawing.new) == "function" then
        local probe = Drawing.new("Text")
        if probe then
            probe:Remove()
            HAS_DRAWING = true
        end
    end
end)

local HAS_WORLDTOSCREEN = (type(worldtoscreen) == "function")
local TEXT_FONT = (type(Drawing) == "table" and Drawing.Fonts and Drawing.Fonts.Plex) or 2

local function GetHUI()
    if type(gethui) == "function" then
        local ok, root = pcall(gethui)
        if ok and typeof(root) == "Instance" then return root end
    end
    return Svc("CoreGui")
end

local function GetDPIScale()
    if type(getdpiscale) == "function" then
        local ok, s = pcall(getdpiscale)
        if ok and type(s) == "number" and s > 0 and s <= 4 then return s end
    end
    return 1
end

local function ProjectWorldPoint(cam, pos)
    if HAS_WORLDTOSCREEN then
        local ok, vpos, on = pcall(worldtoscreen, pos)
        if ok and vpos then
            return vpos.X, vpos.Y, vpos.Z, (on == true and vpos.Z > 0)
        end
    end
    local vp, on = cam:WorldToViewportPoint(pos)
    return vp.X, vp.Y, vp.Z, (on == true and vp.Z > 0)
end

-- ==============================================================================
-- 2. CONSTANTES, TABLAS Y COLORES VERIFICADOS
-- ==============================================================================
local MAX_HIGHLIGHTS = 20
local MAX_TRACERS = 16
local BOUNTY_HIGH_THRESHOLD = 20000000

local COLORS = {
    AllySoftGreen    = Color3.fromRGB(115, 195, 135), -- Verde suave no molesto para aliados
    MarineNormal     = Color3.fromRGB(92, 168, 240),  -- Azul marino claro/medio
    Marine20M        = Color3.fromRGB(20, 115, 255),  -- Azul electrico intenso (>= 20M)
    PirateNormal     = Color3.fromRGB(218, 86, 86),   -- Rojo coral/carmesi suave
    Pirate20M        = Color3.fromRGB(255, 24, 46),   -- Rojo escarlata intenso (>= 20M)
    PlayerNeutral    = Color3.fromRGB(220, 212, 150),

    Mob              = Color3.fromRGB(255, 178, 92),
    NPC              = Color3.fromRGB(125, 232, 185),
    NPCRare          = Color3.fromRGB(255, 225, 95),
    Island           = Color3.fromRGB(125, 208, 255),
    IslandSpecial    = Color3.fromRGB(110, 245, 255),
    Boss             = Color3.fromRGB(255, 138, 52),
    BossTimer        = Color3.fromRGB(215, 165, 105),
    RaidBoss         = Color3.fromRGB(255, 58, 125),
    RaidBossTimer    = Color3.fromRGB(215, 115, 165),
    BoatOwn          = Color3.fromRGB(95, 245, 175),
    BoatPlayer       = Color3.fromRGB(110, 198, 255),
    BoatNPC          = Color3.fromRGB(255, 120, 95),
    FruitWorld       = Color3.fromRGB(255, 95, 235),
    FruitRadar       = Color3.fromRGB(255, 155, 245),
    InstinctApple    = Color3.fromRGB(255, 78, 88),
    InstinctBanana   = Color3.fromRGB(255, 230, 80),
    InstinctPine     = Color3.fromRGB(255, 190, 62),

    ChestSilver      = Color3.fromRGB(180, 186, 196),
    ChestGold        = Color3.fromRGB(255, 192, 48),
    ChestDiamond     = Color3.fromRGB(58, 245, 205),
    ChestMirage      = Color3.fromRGB(152, 92, 255),
    ChestFrag        = Color3.fromRGB(235, 85, 255),
    ChestXmas        = Color3.fromRGB(255, 70, 70),

    FlowerRed        = Color3.fromRGB(255, 82, 95),
    FlowerBlue       = Color3.fromRGB(82, 168, 255),
    FlowerYellow     = Color3.fromRGB(255, 226, 75),
    MirageGear       = Color3.fromRGB(80, 220, 255),
    DragonEgg        = Color3.fromRGB(255, 120, 60),
    Berry            = Color3.fromRGB(220, 125, 255),
}

local RAID_BOSS_SET = {
    ["rip_indra true form"] = true,
    ["rip_indra"] = true,
    ["dough king"] = true,
    ["cake prince"] = true,
    ["darkbeard"] = true,
    ["soul reaper"] = true,
    ["order"] = true,
    ["cursed captain"] = true,
    ["greybeard"] = true,
    ["tyrant of the skies"] = true,
    ["core"] = true,
    ["leviathan"] = true,
    ["terrorshark"] = true,
    ["kinggravelhead"] = true,
    ["krampus"] = true,
    ["dapper jack"] = true,
}

local RAID_BOSS_NORM = {}
for k in pairs(RAID_BOSS_SET) do
    RAID_BOSS_NORM[string.lower((string.gsub(k, "[^%w]", "")))] = true
end

local BOAT_DISPLAY_FALLBACK = {
    Dinghy = "Dinghy",
    HarborDinghy = "Dinghy",
    PirateSloop = "Sloop",
    MarineSloop = "Sloop",
    PirateBrigade = "Brigade",
    MarineBrigade = "Brigade",
    PirateGrandBrigade = "Grand Brigade",
    MarineGrandBrigade = "Grand Brigade",
    Miracle = "Miracle",
    ["The Sentinel"] = "The Sentinel",
    Guardian = "Guardian",
    Lantern = "Lantern",
    Sleigh = "Sleigh",
    ["Beast Hunter"] = "Beast Hunter",
    Brig = "Galleon",
    Steamship = "Steam Galleon",
}

local RARE_NPC_NAMES = {
    ["legendary sword dealer"] = true,
    ["master of auras"] = true,
    ["barista cousin"] = true,
    ["barista"] = true,
    ["advanced fruit dealer"] = true,
    ["manager"] = true,
    ["mysterious force"] = true,
    ["mysterious scientist"] = true,
    ["beast hunter"] = true,
    ["shark hunter"] = true,
}

local INSTINCT_V2_SPAWNERS = {
    { spawner = "AppleSpawner",     tool = "Apple",     label = "Manzana (Instinct V2)", color = COLORS.InstinctApple,  dimColor = Color3.fromRGB(165, 82, 88),  fallback = Vector3.new(-12818.3, 841.3, -10791.6) },
    { spawner = "BananaSpawner",    tool = "Banana",    label = "Banana (Instinct V2)",  color = COLORS.InstinctBanana, dimColor = Color3.fromRGB(165, 152, 82), fallback = Vector3.new(4175.2, 562.7, -6109.3) },
    { spawner = "PineappleSpawner", tool = "Pineapple", label = "Pina (Instinct V2)",    color = COLORS.InstinctPine,   dimColor = Color3.fromRGB(165, 128, 72), fallback = Vector3.new(-855.5, 67.4, 6034.3) },
}

-- Sub-landmarks contenidos dentro de una isla principal (evita consumir 3 slots de islas con 1 sola isla)
local SUB_LANDMARK_PARENT = {
    ["mansion"] = "Floating Turtle",
    ["l'eglise de prophetie"] = "Floating Turtle",
    ["dragon dojo"] = "Hydra Island",
    ["secret temple"] = "Hydra Island",
    ["friendly arena"] = "Hydra Island",
    ["beautiful pirate domain"] = "Hydra Island",
    ["sealed cavern"] = "Submerged Island",
}

-- ==============================================================================
-- 3. CONFIGURACION Y ESTADO GLOBAL
-- ==============================================================================
local Config = {
    Enabled = true,              -- Motor maestro activo por defecto; solo dibuja si hay alguna capa ON
    Players = false,
    Mobs = false,                -- Solo 3 islas mas cercanas
    NPCs = false,                -- Solo 6 islas mas cercanas
    Islands = false,
    Fruits = false,              -- Frutas en el piso / spawneadas
    InstinctFruits = false,      -- Pina, Manzana, Banana (Instinct V2)
    Bosses = false,              -- Bosses normales vivos + respawn timers
    RaidBosses = false,          -- Raid bosses / Sea bosses / invocados por tiempo
    Boats = false,               -- Barcos + dueno + nombre
    Chests = false,              -- Extra: Cofres (Silver/Gold/Diamond/Mirage/Frag/Xmas)
    Specials = false,            -- Extra: Flores V2, Mirage Gear, Egg, Kitsune, NPCs raros
    Berries = false,             -- Extra: Arbustos de Bayas

    -- Opciones de comportamiento y visuales
    ShowBoxes2D = true,
    ShowHealthBars = true,
    ShowHighlights = true,
    ShowTracers = false,
    ShowBossTimers = true,
    ShowInactiveInstinct = true,
    TreatMarineTeamAsAlly = false,
    UseRobloxBillboards = true,  -- Modo HUD 2D nativo Roblox (ScreenGui, sin limite de distancia ni culling 3D)
    MaxDistance = 30000,         -- 1000..35000
    TextSize = 14,               -- 11..18
}

local State = {
    Running = true,
    Targets = {},                -- Lista construida por CollectAllTargets() para RenderStepped
    DynamicTargets = {},         -- Lookup [key] -> target con .inst / .hrp para lectura suave cada frame
    DrawingSlots = {},           -- Pool Drawing por indice
    TracerLines = {},            -- Pool Line por indice
    ScreenGui = nil,             -- ScreenGui 2D nativo en gethui() (sin culling de distancia de BillboardGui)
    ScreenSlots = {},            -- Pool 2D Frame/TextLabel por indice
    ScreenTracers = {},          -- Pool 2D tracer Frames por indice
    HighlightMap = {},           -- [Instance] = Highlight en CurrentCamera
    HighlightFolder = nil,
    FallbackBillboards = {},     -- Legacy cleanup compat
    AnchorParts = {},            -- Legacy cleanup compat
    AnchorFolder = nil,

    CachedIslands = {},
    LastIslandScan = 0,
    Nearest3Islands = {},
    Nearest6Islands = {},
    Nearest3Names = {},
    Nearest6Names = {},
    MobSpawnGroupsCache = {},
    LastMobSpawnGroupsScan = 0,

    LODIndexedIslands = {},      -- [fakeIslandInst] = true (indexado 1 sola vez desde Global.fakeIslandMap)
    LODIndexedBushes = {},       -- { { cfg, bush, island } }
    LODIndexedChests = {},       -- { { inst, island } }
    LastLODIndexScan = 0,

    BossSpawnCache = {},         -- [normName] = { name, norm, pos, part }
    LastBossSpawnScan = 0,
    WasAliveBosses = {},         -- [normName] = { name, pos, cd, isRaid, lastSeenAt }
    TrackedBossTimers = {},      -- [normName] = { name, expiresAt, cd, pos, isRaid }
    BossTrackerInited = false,

    CachedRSNPCs = {},
    LastRSNPCScan = 0,
    UserIdNameCache = {},
    UserIdPending = {},

    RadarFruitPos = nil,
    RadarFruitAt = 0,
    RadarConn = nil,

    CustomLayers = {},           -- [id] = { id, enabled, provider, opts }
    CustomTargets = {},          -- [key] = targetTable

    Stats = {
        total = 0,
        players = 0,
        mobs = 0,
        npcs = 0,
        islands = 0,
        fruits = 0,
        instinct = 0,
        bosses = 0,
        raidBosses = 0,
        boats = 0,
        chests = 0,
        specials = 0,
        berries = 0,
    },

    Connections = {},
    UISections = {},
}

local UI = {}

-- ==============================================================================
-- 4. HELPERS GENERALES (NOMBRE FRUTAS, BARCOS, ISLAS, BOUNTY, ALIADOS)
-- ==============================================================================
local BoatInfoList = nil
local FruitNameFn = nil

pcall(function()
    local mods = ReplicatedStorage:FindFirstChild("Modules")
    local bi = mods and mods:FindFirstChild("BoatInfo")
    if bi and bi:IsA("ModuleScript") then
        local ok, res = pcall(require, bi)
        if ok and type(res) == "table" and type(res.List) == "table" then
            BoatInfoList = res.List
        end
    end
    local asset = mods and mods:FindFirstChild("Asset")
    local gfn = asset and asset:FindFirstChild("GetFruitName")
    if gfn and gfn:IsA("ModuleScript") then
        local ok, res = pcall(require, gfn)
        if ok and type(res) == "function" then
            FruitNameFn = res
        end
    end
end)

local function FormatCleanFruitName(raw)
    if type(raw) ~= "string" or raw == "" then return "" end
    if FruitNameFn then
        local ok, res = pcall(FruitNameFn, raw, true)
        if ok and type(res) == "string" and res ~= "" then
            return res
        end
    end
    return raw
end

local function StripAccentsSimple(s)
    s = tostring(s or "")
    s = string.gsub(s, "É", "e")
    s = string.gsub(s, "È", "e")
    s = string.gsub(s, "é", "e")
    s = string.gsub(s, "è", "e")
    s = string.gsub(s, "Á", "a")
    s = string.gsub(s, "á", "a")
    s = string.gsub(s, "Í", "i")
    s = string.gsub(s, "í", "i")
    s = string.gsub(s, "Ó", "o")
    s = string.gsub(s, "ó", "o")
    s = string.gsub(s, "Ú", "u")
    s = string.gsub(s, "ú", "u")
    s = string.gsub(s, "Ñ", "n")
    s = string.gsub(s, "ñ", "n")
    return string.lower(s)
end

local function FormatNumberCompact(n)
    n = tonumber(n) or 0
    if n >= 1000000 then
        local m = n / 1000000
        if m >= 10 then
            return string.format("%.1fM", m)
        end
        return string.format("%.2fM", m)
    elseif n >= 1000 then
        return string.format("%dK", math.floor(n / 1000))
    end
    return tostring(math.floor(n))
end

local function FormatDistanceMeters(studs)
    return string.format("%dm", math.max(0, math.floor((tonumber(studs) or 0) + 0.5)))
end

local function GetLocalRoot()
    local char = LocalPlayer.Character
    if not char or not char.Parent then return nil end
    local hrp = char:FindFirstChild("HumanoidRootPart") or char.PrimaryPart
    if hrp and hrp:IsA("BasePart") then
        return hrp
    end
    return nil
end

local function GetEntityPosAndPart(inst, allowNilParent)
    if not inst or ((not allowNilParent) and not inst.Parent) then return nil, nil end
    if inst:IsA("BasePart") then
        return inst.Position, inst
    end
    if inst:IsA("Model") then
        local hrp = inst:FindFirstChild("HumanoidRootPart") or inst.PrimaryPart or inst:FindFirstChild("Handle") or inst:FindFirstChild("Core")
        if hrp and hrp:IsA("BasePart") then
            return hrp.Position, hrp
        end
        local bp = inst:FindFirstChildWhichIsA("BasePart", true)
        if bp then
            return bp.Position, bp
        end
        local okP, piv = pcall(inst.GetPivot, inst)
        if okP and typeof(piv) == "CFrame" then
            return piv.Position, nil
        end
    end
    return nil, nil
end

local function ResolveUserIdName(uid)
    uid = tonumber(uid)
    if not uid or uid <= 0 then return nil end
    local online = Players:GetPlayerByUserId(uid)
    if online then
        return online.DisplayName ~= "" and online.DisplayName or online.Name
    end
    local cached = State.UserIdNameCache[uid]
    if cached ~= nil then
        return cached or nil
    end
    if not State.UserIdPending[uid] then
        State.UserIdPending[uid] = true
        task.spawn(function()
            local ok, res = pcall(Players.GetNameFromUserIdAsync, Players, uid)
            State.UserIdNameCache[uid] = (ok and type(res) == "string" and res ~= "") and res or false
            State.UserIdPending[uid] = nil
        end)
    end
    return "ID:" .. tostring(uid)
end

-- ==============================================================================
-- 5. DETECCION DE ISLAS CANONICAS (PARA ESP ISLAS, TOP 3 MOBS Y TOP 6 NPCS)
-- ==============================================================================
local function IsIgnoredLocationName(name)
    local low = StripAccentsSimple(name)
    if low == "" or low == "sea" then return true end
    if string.find(low, "observatory", 1, true) then return true end
    if string.sub(low, 1, 9) == "trial of " then return true end
    if string.find(low, "dimension", 1, true) then return true end
    if string.find(low, "temple of time", 1, true) then return true end
    if string.find(low, "ancient clock", 1, true) then return true end
    if string.find(low, "festive snow", 1, true) then return true end
    if string.find(low, "sharkman arena", 1, true) then return true end
    return false
end

local function GetCanonicalIslandName(name)
    local low = StripAccentsSimple(name)
    return SUB_LANDMARK_PARENT[low] or name
end

local function RefreshIslandsCache(force)
    local now = os.clock()
    if not force and #State.CachedIslands > 0 and (now - State.LastIslandScan) < 2.5 then
        return State.CachedIslands
    end
    State.LastIslandScan = now

    local list = {}
    local seenByCluster = {}

    local function tryAdd(rawName, pos, isSpecial)
        if type(rawName) ~= "string" or not pos then return end
        if IsIgnoredLocationName(rawName) then return end
        if pos.Y > 6000 or pos.Y < -4500 then return end
        if math.abs(pos.X) < 60 and math.abs(pos.Z) < 60 and pos.Y < -200 then return end

        local canon = GetCanonicalIslandName(rawName)
        local key = StripAccentsSimple(canon)
        local mergeRadius = (key == "sea of treats") and 1200 or (key == "hydra island" and 3400 or 2600)
        local listForKey = seenByCluster[key]
        if listForKey then
            for _, existing in ipairs(listForKey) do
                if (existing.pos - pos).Magnitude < mergeRadius then
                    if rawName == canon and existing.rawName ~= canon then
                        existing.name = canon
                        existing.rawName = rawName
                        existing.pos = pos
                    end
                    return
                end
            end
        else
            listForKey = {}
            seenByCluster[key] = listForKey
        end

        local item = {
            name = canon,
            rawName = rawName,
            pos = pos,
            isSpecial = isSpecial == true,
        }
        list[#list + 1] = item
        listForKey[#listForKey + 1] = item
    end

    local wo = Workspace:FindFirstChild("_WorldOrigin")
    local locs = wo and wo:FindFirstChild("Locations")
    if locs then
        for _, child in ipairs(locs:GetChildren()) do
            local p = GetEntityPosAndPart(child)
            if p then
                tryAdd(child.Name, p, false)
            end
        end
    end

    local map = Workspace:FindFirstChild("Map")
    if map then
        local specials = {
            { child = "MysticIsland",      label = "Mirage Island" },
            { child = "PrehistoricIsland", label = "Prehistoric Island" },
            { child = "KitsuneIsland",     label = "Kitsune Island" },
            { child = "FrozenDimension",   label = "Frozen Dimension" },
        }
        for _, sp in ipairs(specials) do
            local m = map:FindFirstChild(sp.child)
            if m then
                local p = GetEntityPosAndPart(m)
                if p then tryAdd(sp.label, p, true) end
            end
        end
    end

    State.CachedIslands = list
    return list
end

local function ComputeNearestIslands(refPos)
    local islands = RefreshIslandsCache(false)
    if not refPos or #islands == 0 then
        table.clear(State.Nearest3Islands)
        table.clear(State.Nearest6Islands)
        table.clear(State.Nearest3Names)
        table.clear(State.Nearest6Names)
        return
    end

    local sorted = {}
    for i, isl in ipairs(islands) do
        sorted[i] = {
            island = isl,
            dist = (isl.pos - refPos).Magnitude,
        }
    end
    table.sort(sorted, function(a, b) return a.dist < b.dist end)

    local n3Names, n6Names = {}, {}
    local countDistinct = 0
    for i = 1, #sorted do
        local name = sorted[i].island.name
        if not n6Names[name] then
            countDistinct = countDistinct + 1
            n6Names[name] = true
            if countDistinct <= 3 then
                n3Names[name] = true
            end
            if countDistinct >= 6 then break end
        end
    end

    local n3, n6 = {}, {}
    for _, isl in ipairs(islands) do
        if n6Names[isl.name] then
            n6[isl] = true
        end
        if n3Names[isl.name] then
            n3[isl] = true
        end
    end
    State.Nearest3Islands = n3
    State.Nearest6Islands = n6
    State.Nearest3Names = n3Names
    State.Nearest6Names = n6Names
end

local function FindClosestIsland(pos, maxDist)
    if not pos then return nil, math.huge end
    local best, bestD = nil, maxDist or math.huge
    for _, isl in ipairs(State.CachedIslands) do
        local flat = Vector2.new(pos.X - isl.pos.X, pos.Z - isl.pos.Z).Magnitude
        local dy = math.abs(pos.Y - isl.pos.Y)
        local metric = flat + dy * 0.25
        if metric < bestD then
            bestD = metric
            best = isl
        end
    end
    return best, bestD
end

-- ==============================================================================
-- 6. REGLAS ESPECIFICAS POR CATEGORIA (JUGADORES, BARCOS, BOSSES, FRUTAS)
-- ==============================================================================
local function IsPlayerAllied(plr)
    if not plr or plr == LocalPlayer then return false end
    local ok1, has1 = pcall(CollectionService.HasTag, CollectionService, plr, "Ally" .. LocalPlayer.Name)
    if ok1 and has1 == true then return true end
    local ok2, has2 = pcall(CollectionService.HasTag, CollectionService, LocalPlayer, "Ally" .. plr.Name)
    if ok2 and has2 == true then return true end
    if Config.TreatMarineTeamAsAlly then
        local marines = Teams:FindFirstChild("Marines")
        if marines and plr.Team == marines and LocalPlayer.Team == marines then
            return true
        end
    end
    return false
end

local function GetPlayerBounty(plr)
    local ls = plr:FindFirstChild("leaderstats")
    if ls then
        local bh = ls:FindFirstChild("Bounty/Honor") or ls:FindFirstChild("Bounty") or ls:FindFirstChild("Honor")
        if bh and (bh:IsA("IntValue") or bh:IsA("NumberValue")) then
            return tonumber(bh.Value) or 0
        end
    end
    local initB = plr:GetAttribute("InitBounty")
    local initH = plr:GetAttribute("InitHonor")
    local marines = Teams:FindFirstChild("Marines")
    if marines and plr.Team == marines then
        return tonumber(initH) or tonumber(initB) or 0
    end
    return tonumber(initB) or tonumber(initH) or 0
end

local function GetPlayerVisualInfo(plr)
    local isAlly = IsPlayerAllied(plr)
    local bounty = GetPlayerBounty(plr)
    local is20M = bounty >= BOUNTY_HIGH_THRESHOLD

    local teamName = plr.Team and plr.Team.Name or ""
    local isMarine = (teamName == "Marines")
    local isPirate = (teamName == "Pirates")
    if not isMarine and not isPirate then
        local tc = tostring(plr.TeamColor)
        if string.find(tc, "Blue", 1, true) then
            isMarine = true
        elseif string.find(tc, "Red", 1, true) or string.find(tc, "Persimmon", 1, true) then
            isPirate = true
        end
    end

    local color
    local roleTag
    if isAlly then
        color = COLORS.AllySoftGreen
        roleTag = isMarine and "Aliado Marine" or "Aliado"
    elseif isMarine then
        color = is20M and COLORS.Marine20M or COLORS.MarineNormal
        roleTag = is20M and "Marine 20M+" or "Marine"
    elseif isPirate then
        color = is20M and COLORS.Pirate20M or COLORS.PirateNormal
        roleTag = is20M and "Pirata 20M+" or "Pirata"
    else
        color = COLORS.PlayerNeutral
        roleTag = "Neutral"
    end

    local data = plr:FindFirstChild("Data")
    local dfVal = data and data:FindFirstChild("DevilFruit")
    local fruitStr = (dfVal and dfVal:IsA("StringValue") and dfVal.Value ~= "")
        and FormatCleanFruitName(dfVal.Value) or nil
    local lvlVal = data and data:FindFirstChild("Level")
    local lvlNum = lvlVal and (lvlVal:IsA("IntValue") or lvlVal:IsA("NumberValue")) and lvlVal.Value or nil

    return {
        color = color,
        roleTag = roleTag,
        bounty = bounty,
        bountyText = FormatNumberCompact(bounty),
        isAlly = isAlly,
        is20M = is20M,
        isMarine = isMarine,
        isPirate = isPirate,
        fruit = fruitStr,
        level = lvlNum,
    }
end

local function IsNpcBoatModel(boat)
    if boat:GetAttribute("NpcShip") == true then return true end
    if boat:GetAttribute("ServerSim") == true then return false end
    if boat:GetAttribute("OwnerId") ~= nil or boat:GetAttribute("OwnerUserId") ~= nil then return false end
    if boat:FindFirstChild("Owner") or boat:FindFirstChild("VehicleSeat") then return false end
    local n = boat.Name
    return string.find(n, "PirateBrigade", 1, true) ~= nil
        or string.find(n, "PirateGrandBrigade", 1, true) ~= nil
        or string.find(n, "MarineBrigade", 1, true) ~= nil
        or string.find(n, "MarineGrandBrigade", 1, true) ~= nil
end

local function ResolveBoatInfo(boat)
    local displayName = boat.Name
    if BoatInfoList and BoatInfoList[boat.Name] and BoatInfoList[boat.Name].DisplayName then
        displayName = BoatInfoList[boat.Name].DisplayName
    elseif BOAT_DISPLAY_FALLBACK[boat.Name] then
        displayName = BOAT_DISPLAY_FALLBACK[boat.Name]
    end

    local ownerName = nil
    local ownerUserId = nil
    local isOwn = false

    local attrUid = boat:GetAttribute("OwnerId") or boat:GetAttribute("OwnerUserId") or boat:GetAttribute("Owner")
    if type(attrUid) == "number" then
        ownerUserId = attrUid
    elseif type(attrUid) == "string" and attrUid ~= "" then
        ownerName = attrUid
    end

    local ownerObj = boat:FindFirstChild("Owner")
    if not ownerUserId and not ownerName and ownerObj then
        if ownerObj:IsA("ObjectValue") and ownerObj.Value then
            local val = ownerObj.Value
            if val:IsA("Player") then
                ownerUserId = val.UserId
                ownerName = val.DisplayName ~= "" and val.DisplayName or val.Name
            else
                ownerName = val.Name
            end
        elseif ownerObj:IsA("StringValue") and ownerObj.Value ~= "" then
            ownerName = ownerObj.Value
        elseif (ownerObj:IsA("IntValue") or ownerObj:IsA("NumberValue")) and ownerObj.Value > 0 then
            ownerUserId = ownerObj.Value
        end
    end

    -- Buscar ProximityPrompt de Update 31 con PromptOwnerId / BoatOwnerPrompt
    if not ownerUserId then
        for _, desc in ipairs(boat:GetDescendants()) do
            if desc:IsA("ProximityPrompt") then
                local pUid = desc:GetAttribute("PromptOwnerId")
                if type(pUid) == "number" and pUid > 0 then
                    ownerUserId = pUid
                    break
                end
            elseif desc:IsA("BasePart") and desc.Name == "VehicleSeat" then
                local occId = desc:GetAttribute("ServerSeatOccupant")
                if type(occId) == "number" and occId > 0 then
                    ownerUserId = occId
                end
            end
        end
    end

    -- Ultimo fallback: asiento ocupado por un jugador
    if not ownerUserId and not ownerName then
        local vs = boat:FindFirstChild("VehicleSeat", true)
        if vs then
            local occId = vs:GetAttribute("ServerSeatOccupant")
            if type(occId) == "number" and occId > 0 then
                ownerUserId = occId
            elseif vs:IsA("VehicleSeat") and vs.Occupant and vs.Occupant.Parent then
                ownerName = vs.Occupant.Parent.Name
            end
        end
    end

    if ownerUserId then
        isOwn = (ownerUserId == LocalPlayer.UserId)
        if not ownerName then
            ownerName = ResolveUserIdName(ownerUserId)
        end
    elseif ownerName and (ownerName == LocalPlayer.Name or ownerName == LocalPlayer.DisplayName) then
        isOwn = true
    end

    local isNpc = (not ownerUserId and not ownerName) and IsNpcBoatModel(boat)
    if isNpc and not ownerName then
        ownerName = "NPC"
    elseif not ownerName then
        ownerName = "Sin Dueno"
    end

    local hpRatio = nil
    local hum = boat:FindFirstChild("Humanoid")
    if hum then
        local hp, maxHp = 0, 0
        if hum:IsA("Humanoid") then
            hp, maxHp = hum.Health, hum.MaxHealth
        elseif hum:IsA("IntConstrainedValue") then
            hp, maxHp = hum.Value, hum.MaxValue
        elseif hum:IsA("IntValue") or hum:IsA("NumberValue") then
            hp = hum.Value
            maxHp = tonumber(boat:GetAttribute("MaxHealth")) or tonumber(boat:GetAttribute("OriginalMaxHealth")) or hp
        end
        if maxHp and maxHp > 0 then
            hpRatio = math.clamp(hp / maxHp, 0, 1)
        end
    end

    return {
        displayName = displayName,
        ownerName = ownerName,
        isOwn = isOwn,
        isNpc = isNpc,
        hpRatio = hpRatio,
        color = isOwn and COLORS.BoatOwn or (isNpc and COLORS.BoatNPC or COLORS.BoatPlayer),
    }
end

local function StripRichTextTags(str)
    if type(str) ~= "string" then return "" end
    local s = string.gsub(str, "<[^>]->", "")
    s = string.gsub(s, "^%s+", "")
    s = string.gsub(s, "%s+$", "")
    return s
end

local function NormalizeBossKey(rawName)
    if type(rawName) ~= "string" then return "" end
    local s = StripRichTextTags(rawName)
    s = string.gsub(s, "%s*%[.-%]", "")
    s = string.gsub(s, "[^%w]", "")
    return string.lower(s)
end

local function IsRaidBossModel(mob)
    if not mob then return false end
    if mob:GetAttribute("RaidBoss") == true then return true end
    if mob.Parent == Workspace:FindFirstChild("SeaBeasts") then return true end
    local low = string.lower(mob.Name)
    local norm = NormalizeBossKey(mob.Name)
    if RAID_BOSS_SET[low] or RAID_BOSS_NORM[norm] then return true end
    if string.find(low, "rip_indra", 1, true)
        or string.find(low, "leviathan", 1, true)
        or string.find(low, "terrorshark", 1, true)
        or string.find(low, "tyrant", 1, true)
        or string.find(low, "krampus", 1, true)
    then
        return true
    end
    return false
end

local function FormatSecondsMMSS(secs)
    local s = math.max(0, math.floor(tonumber(secs) or 0))
    local h = math.floor(s / 3600)
    local m = math.floor((s % 3600) / 60)
    local rem = s % 60
    if h > 0 then
        return string.format("%d:%02d:%02d", h, m, rem)
    end
    return string.format("%02d:%02d", m, rem)
end

local function ParseTimerTextSeconds(txt)
    local clean = StripRichTextTags(tostring(txt or ""))
    local h, m, s = string.match(clean, "(%d+):(%d+):(%d+)")
    if h then
        return tonumber(h) * 3600 + tonumber(m) * 60 + tonumber(s)
    end
    local m2, s2 = string.match(clean, "(%d+):(%d+)")
    if m2 then
        return tonumber(m2) * 60 + tonumber(s2)
    end
    local low = string.lower(clean)
    if string.find(low, "almost", 1, true) or string.find(low, "any second", 1, true) then
        return 8
    end
    return nil
end

local function FindRegisteredBossMeta(rawName)
    local norm = NormalizeBossKey(rawName)
    if Polar and Polar.BossSystem and type(Polar.BossSystem.FindBossData) == "function" then
        local ok, bd = pcall(Polar.BossSystem.FindBossData, rawName)
        if ok and type(bd) == "table" then
            return bd, NormalizeBossKey(bd.name)
        end
    end
    if Polar and Polar.Data and type(Polar.Data.Bosses) == "table" then
        for _, bd in ipairs(Polar.Data.Bosses) do
            if NormalizeBossKey(bd.name) == norm then
                return bd, norm
            end
        end
    end
    return nil, norm
end

local function RefreshBossSpawnCache(force)
    local now = os.clock()
    if not force and next(State.BossSpawnCache) ~= nil and (now - (State.LastBossSpawnScan or 0)) < 10 then
        return State.BossSpawnCache
    end
    State.LastBossSpawnScan = now
    local wo = Workspace:FindFirstChild("_WorldOrigin")
    local es = wo and wo:FindFirstChild("EnemySpawns")
    if not es then
        return State.BossSpawnCache
    end
    local map = {}
    for _, sp in ipairs(es:GetChildren()) do
        local nLow = string.lower(sp.Name)
        local norm = NormalizeBossKey(sp.Name)
        local hasBossTag = string.find(nLow, "[boss]", 1, true) ~= nil
        local regMeta = (Polar and Polar.Data and Polar.Data.Bosses) and select(1, FindRegisteredBossMeta(sp.Name)) or nil
        if hasBossTag or regMeta or RAID_BOSS_NORM[norm] then
            local pos = nil
            if sp:IsA("BasePart") then
                pos = sp.Position
            elseif sp:IsA("Model") then
                local okP, piv = pcall(sp.GetPivot, sp)
                if okP and typeof(piv) == "CFrame" then
                    pos = piv.Position
                end
            end
            if pos and pos.Magnitude > 5 and norm ~= "" then
                map[norm] = {
                    name = (regMeta and regMeta.name) or StripRichTextTags(string.gsub(sp.Name, "%s*%[.-%]", "")),
                    norm = norm,
                    pos = pos,
                    part = sp:IsA("BasePart") and sp or nil,
                }
            end
        end
    end
    -- Official Update 31 spawn positions for far bosses (even when not tagged [Boss] in EnemySpawns)
    local fb = ReplicatedStorage:FindFirstChild("FortBuilderReplicatedSpawnPositionsFolder")
    if fb then
        for _, sp in ipairs(fb:GetChildren()) do
            local norm = NormalizeBossKey(sp.Name)
            if norm ~= "" and not map[norm] then
                local regMeta = (Polar and Polar.Data and Polar.Data.Bosses) and select(1, FindRegisteredBossMeta(sp.Name)) or nil
                if regMeta or RAID_BOSS_NORM[norm] then
                    local pos = sp:IsA("BasePart") and sp.Position or nil
                    if pos and pos.Magnitude > 5 then
                        map[norm] = {
                            name = (regMeta and regMeta.name) or sp.Name,
                            norm = norm,
                            pos = pos,
                            part = sp,
                        }
                    end
                end
            end
        end
    end
    if next(map) ~= nil then
        State.BossSpawnCache = map
    end
    return State.BossSpawnCache
end

local function IsNormalBossModel(mob)
    if not mob or IsRaidBossModel(mob) then return false end
    if mob:GetAttribute("IsBoss") == true then return true end
    local norm = NormalizeBossKey(mob.Name)
    if RAID_BOSS_NORM[norm] then return false end
    if Polar and Polar.BossSystem and type(Polar.BossSystem.FindBossData) == "function" then
        local ok, bd = pcall(Polar.BossSystem.FindBossData, mob.Name)
        if ok and bd then return true end
    end
    if Polar and Polar.Data and type(Polar.Data.Bosses) == "table" then
        for _, bd in ipairs(Polar.Data.Bosses) do
            if NormalizeBossKey(bd.name) == norm then
                return true
            end
        end
    end
    return false
end

local function IsWorldFruitObject(obj)
    if not obj or not obj.Parent then return false, nil end
    local name = obj.Name
    if name == "Apple" or name == "Banana" or name == "Pineapple" then
        return false, nil
    end
    if obj:IsA("Tool") then
        local orig = obj:GetAttribute("OriginalName")
        if type(orig) == "string" and orig ~= "" then
            return true, FormatCleanFruitName(orig)
        end
        if string.find(name, "Fruit", 1, true) or obj:FindFirstChild("EatRemote") or obj:FindFirstChild("Fruit") then
            return true, FormatCleanFruitName(name)
        end
    elseif obj:IsA("Model") then
        local orig = obj:GetAttribute("OriginalName")
        if type(orig) == "string" and orig ~= "" then
            return true, FormatCleanFruitName(orig)
        end
        if name == "Fruit " or string.find(name, "Fruit", 1, true) then
            if obj:FindFirstChild("Handle") or obj:FindFirstChild("Fruit") or obj:FindFirstChildWhichIsA("BasePart") then
                local clean = string.gsub(name, "^Fruit%s*$", "Blox Fruit")
                return true, FormatCleanFruitName(clean)
            end
        end
    end
    return false, nil
end

local BERRY_COLORS = {
    ["green toad berry"]   = Color3.fromRGB(92, 235, 118),
    ["yellow star berry"]  = Color3.fromRGB(255, 224, 72),
    ["orange berry"]       = Color3.fromRGB(255, 148, 52),
    ["red cherry berry"]   = Color3.fromRGB(255, 68, 82),
    ["purple jelly berry"] = Color3.fromRGB(186, 98, 255),
    ["pink pig berry"]     = Color3.fromRGB(255, 128, 208),
    ["blue icicle berry"]  = Color3.fromRGB(82, 188, 255),
    ["white cloud berry"]  = Color3.fromRGB(238, 244, 255),
}

local function GetBerryColor(berryName)
    if type(berryName) == "string" then
        local col = BERRY_COLORS[string.lower(berryName)]
        if col then return col end
    end
    return COLORS.Berry
end

local LOD_ISLAND_DISPLAY = {
    ["Waterfall"]       = "Hydra Island",
    ["Boat Castle"]     = "Castle on the Sea",
    ["Port"]            = "Port Town",
    ["Turtle"]          = "Floating Turtle",
    ["TikiOutpost"]     = "Tiki Outpost",
    ["CakeLoaf"]        = "Cake Land",
    ["ChocolateIsland"] = "Chocolate Land",
    ["CandyCane"]       = "Candy Island",
}

local function FormatLODIslandName(rawName)
    if type(rawName) ~= "string" or rawName == "" then return nil end
    return LOD_ISLAND_DISPLAY[rawName] or rawName
end

-- Indexa en modo solo-lectura el arbol de NewIslandLOD (ReplicatedStorage.Global.fakeIslandMap)
-- para seguir viendo bayas y cofres en islas descargadas a >4096 st (hasta 35,000m+).
local function RefreshLODIndex(force)
    local now = os.clock()
    if not force and next(State.LODIndexedIslands) ~= nil and (now - (State.LastLODIndexScan or 0)) < 15 then
        return
    end
    State.LastLODIndexScan = now

    local globMod = ReplicatedStorage:FindFirstChild("Global")
    if not globMod or not globMod:IsA("ModuleScript") then return end
    local okG, globTbl = pcall(require, globMod)
    if not okG or type(globTbl) ~= "table" or type(globTbl.fakeIslandMap) ~= "table" then return end

    local fim = globTbl.fakeIslandMap
    local function walkLODNode(node, islDisplay, parentInst)
        if type(node) ~= "table" then return end
        local root = node.Root
        if root then
            local cn = root.ClassName
            if cn == "Configuration" and root.Name == "Berries" then
                local bush = parentInst or root.Parent
                if bush then
                    State.LODIndexedBushes[#State.LODIndexedBushes + 1] = {
                        cfg = root,
                        bush = bush,
                        island = islDisplay,
                    }
                end
            elseif CollectionService:HasTag(root, "_ChestTagged") then
                State.LODIndexedChests[#State.LODIndexedChests + 1] = {
                    inst = root,
                    island = islDisplay,
                }
            end
        end
        local ch = node.Children
        if type(ch) == "table" then
            for _, childNode in pairs(ch) do
                walkLODNode(childNode, islDisplay, root)
            end
        end
    end

    for fakeIsl, data in pairs(fim) do
        if not State.LODIndexedIslands[fakeIsl] and type(data) == "table" and type(data.Instances) == "table" then
            State.LODIndexedIslands[fakeIsl] = true
            local rawName = typeof(fakeIsl) == "Instance" and fakeIsl.Name or tostring(fakeIsl)
            walkLODNode(data.Instances, FormatLODIslandName(rawName), nil)
        end
    end
end

-- Resuelve las bayas reales de un arbusto segun BerryBushClient (Update 31):
-- El tag "BerryBush" / "BerryBushStreamed" esta en el Configuration "Berries",
-- cuyos atributos "_BerryCFrameN" = "<Nombre de Baya>" indican las bayas spawneadas,
-- mientras que Parent (_Bush Model) guarda CFrame + _BerryCFrameN (offsets locales).
-- Soporta tanto arbustos cargados en Workspace como arbustos descargados en NewIslandLOD (explicitBushModel).
local function CollectBerryEntriesForBush(taggedObj, explicitBushModel)
    if not taggedObj then return nil, nil end
    local cfg, bushModel = nil, nil
    if explicitBushModel then
        cfg = taggedObj
        bushModel = explicitBushModel
    else
        if not taggedObj.Parent then return nil, nil end
        if taggedObj:IsA("Configuration") then
            cfg = taggedObj
            bushModel = taggedObj.Parent
        elseif taggedObj:IsA("Model") then
            bushModel = taggedObj
            cfg = taggedObj:FindFirstChild("Berries")
        end
        if not bushModel or not bushModel.Parent then
            return nil, nil
        end
    end
    if not cfg or not bushModel then
        return nil, nil
    end

    local inWs = bushModel:IsDescendantOf(Workspace)
    local bushCF = bushModel:GetAttribute("CFrame")
    if typeof(bushCF) ~= "CFrame" then
        local origCF = bushModel:GetAttribute("_Origin")
        if typeof(origCF) == "CFrame" then
            bushCF = origCF
        end
    end
    local fallbackPos = (typeof(bushCF) == "CFrame") and bushCF.Position or select(1, GetEntityPosAndPart(bushModel, true))

    -- Modelos 3D ya clonados por BerryBushClient cuando esta dentro del radio de streaming (500 st)
    local liveModels = {}
    if inWs then
        for _, ch in ipairs(cfg:GetChildren()) do
            if ch:IsA("Model") then
                local mPos, mPart = GetEntityPosAndPart(ch)
                if mPos then
                    local pp = ch:FindFirstChildOfClass("ProximityPrompt") or ch:FindFirstChildWhichIsA("ProximityPrompt", true)
                    liveModels[#liveModels + 1] = {
                        model = ch,
                        part = mPart,
                        pos = mPos,
                        actionText = pp and pp.ActionText or nil,
                        used = false,
                    }
                end
            end
        end
    end

    local entries = {}
    for attrKey, attrVal in pairs(cfg:GetAttributes()) do
        if type(attrKey) == "string" and string.sub(attrKey, 1, 12) == "_BerryCFrame" and type(attrVal) == "string" and attrVal ~= "" then
            local worldPos = fallbackPos
            local localCF = bushModel:GetAttribute(attrKey)
            if typeof(bushCF) == "CFrame" and typeof(localCF) == "CFrame" then
                worldPos = bushCF:ToWorldSpace(localCF).Position
            end

            local basePos = worldPos
            local bestLm = nil
            local bestD = 14
            for _, lm in ipairs(liveModels) do
                if not lm.used and (not lm.actionText or lm.actionText == attrVal) then
                    local dm = basePos and (lm.pos - basePos).Magnitude or 0
                    if dm < bestD then
                        bestD = dm
                        bestLm = lm
                    end
                end
            end
            local matchedModel, matchedPart = nil, nil
            if bestLm then
                bestLm.used = true
                matchedModel = bestLm.model
                matchedPart = bestLm.part
                worldPos = bestLm.pos
            end

            if worldPos then
                entries[#entries + 1] = {
                    key = "berry:" .. tostring(bushModel.Name) .. ":" .. attrKey,
                    name = attrVal,
                    pos = worldPos,
                    inst = matchedModel,
                    part = matchedPart,
                    inWs = inWs,
                }
            end
        end
    end

    -- Fallback si algun modelo 3D de baya existe en cfg sin atributo en ese instante
    if #entries == 0 and #liveModels > 0 then
        for idx, lm in ipairs(liveModels) do
            entries[#entries + 1] = {
                key = "berry_live:" .. tostring(bushModel.Name) .. ":" .. tostring(idx),
                name = (lm.actionText and lm.actionText ~= "") and lm.actionText or "Berry",
                pos = lm.pos,
                inst = lm.model,
                part = lm.part,
                inWs = inWs,
            }
        end
    end

    return bushModel, entries
end

-- ==============================================================================
-- 7. RECOLECTOR UNIFICADO DE OBJETIVOS (THROTTLED, SOLO CAPAS ACTIVAS)
-- ==============================================================================
local function CollectAllTargets()
    local targets = {}
    local dynLookup = {}
    local stats = State.Stats
    stats.players, stats.mobs, stats.npcs, stats.islands = 0, 0, 0, 0
    stats.fruits, stats.instinct, stats.bosses, stats.raidBosses = 0, 0, 0, 0
    stats.boats, stats.chests, stats.specials, stats.berries = 0, 0, 0, 0

    local hrp = GetLocalRoot()
    local cam = Workspace.CurrentCamera
    local refPos = (hrp and hrp.Position) or (cam and cam.CFrame.Position)
    local maxDist = Config.MaxDistance or 20000

    local function distOf(pos)
        return refPos and (pos - refPos).Magnitude or 0
    end

    local function addTarget(t)
        targets[#targets + 1] = t
        if t.dynamic and t.key then
            dynLookup[t.key] = t
        end
    end

    -- Precomputar islas si hace falta para Islas / Mobs (3) / NPCs (6) / Bayas
    if Config.Islands or Config.Mobs or Config.NPCs or Config.Berries then
        RefreshIslandsCache(false)
        ComputeNearestIslands(refPos)
    end

    -- 1. JUGADORES
    if Config.Players then
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= LocalPlayer and plr.Character and plr.Character.Parent then
                local char = plr.Character
                local hum = char:FindFirstChildOfClass("Humanoid")
                local pos, part = GetEntityPosAndPart(char)
                if pos and part and hum and hum.Health > 0 then
                    local d = distOf(pos)
                    if d <= maxDist then
                        local info = GetPlayerVisualInfo(plr)
                        local hpRatio = (hum.MaxHealth > 0) and math.clamp(hum.Health / hum.MaxHealth, 0, 1) or 1
                        local sub = string.format("%s | %s | HP %d%%",
                            info.roleTag,
                            info.bountyText,
                            math.floor(hpRatio * 100 + 0.5)
                        )
                        if info.fruit then
                            sub = sub .. " | " .. info.fruit
                        end
                        stats.players = stats.players + 1
                        addTarget({
                            key = "plr:" .. tostring(plr.UserId),
                            category = "Players",
                            inst = char,
                            part = part,
                            hum = hum,
                            pos = pos,
                            dist = d,
                            prio = info.is20M and 1 or 2,
                            dynamic = true,
                            showBox = Config.ShowBoxes2D,
                            showHP = Config.ShowHealthBars,
                            hpRatio = hpRatio,
                            tracer = Config.ShowTracers,
                            color = info.color,
                            label = string.format("%s (%s)", plr.DisplayName ~= "" and plr.DisplayName or plr.Name, FormatDistanceMeters(d)),
                            subLabel = sub,
                        })
                    end
                end
            end
        end
    end

    -- 2. BOSSES SPAWN + RAID BOSSES (Enemies + Characters + SeaBeasts + ReplicatedStorage Streaming + Respawn Markers + Polar.Data.Bosses) + MOBS (3 islas cercanas: Enemies + ReplicatedStorage + EnemySpawns)
    local seenBossModels = {}
    local seenMobModels = {}
    local liveMobTypeOnIsland = {}
    local aliveBossByNorm = {}
    local seenMarkerByNorm = {}
    local nowClock = os.clock()

    local function registerLiveMob(mob, inWorkspace, hum, pos, part)
        if not Config.Mobs or seenMobModels[mob] then return end
        seenMobModels[mob] = true
        local d = distOf(pos)
        if d > maxDist then return end
        local okTag, isGiftMob = pcall(CollectionService.HasTag, CollectionService, mob, "ChristmasGiftMob")
        if okTag and isGiftMob then return end
        local isl, islDist = FindClosestIsland(pos, 4200)
        if not (isl and State.Nearest3Names[isl.name] and islDist <= 4200) then return end

        local hpRatio = (hum and hum.MaxHealth > 0) and math.clamp(hum.Health / hum.MaxHealth, 0, 1) or 1
        local disp = (hum and hum.DisplayName ~= "" and hum.DisplayName) or mob.Name
        local normMob = NormalizeBossKey(disp)
        if normMob ~= "" then
            liveMobTypeOnIsland[isl.name .. ":" .. normMob] = true
        end
        local normRaw = NormalizeBossKey(mob.Name)
        if normRaw ~= "" then
            liveMobTypeOnIsland[isl.name .. ":" .. normRaw] = true
        end

        stats.mobs = stats.mobs + 1
        local sub = string.format("%s | HP %d%%%s", isl.name, math.floor(hpRatio * 100 + 0.5), inWorkspace and "" or " | Fuera de Stream")
        addTarget({
            key = (inWorkspace and "mob_ws:" or "mob_rs:") .. tostring(mob),
            category = "Mobs",
            inst = inWorkspace and mob or nil,
            part = inWorkspace and part or nil,
            hum = hum,
            pos = pos,
            dist = d,
            prio = 3,
            dynamic = inWorkspace,
            showBox = inWorkspace and Config.ShowBoxes2D,
            showHP = inWorkspace and Config.ShowHealthBars,
            hpRatio = hpRatio,
            tracer = false,
            color = COLORS.Mob,
            label = string.format("%s (%s)", disp, FormatDistanceMeters(d)),
            subLabel = sub,
        })
    end

    if (Config.Bosses or Config.RaidBosses) and not State.BossTrackerInited then
        if Polar and Polar.BossSystem and type(Polar.BossSystem.InitTracker) == "function" then
            pcall(Polar.BossSystem.InitTracker)
        end
        State.BossTrackerInited = true
    end

    local function registerLiveBoss(mob, keyPrefix, inWorkspace, hpRatio, hum, pos, part)
        local d = distOf(pos)
        local isRaid = IsRaidBossModel(mob) or (mob.Parent and mob.Parent.Name == "SeaBeasts")
        local norm = NormalizeBossKey(mob.Name)
        local meta = select(1, FindRegisteredBossMeta(mob.Name))
        local cleanName = (meta and meta.name) or mob.Name

        if isRaid then
            if mob:FindFirstChild("SegmentOf") then return end
            aliveBossByNorm[norm] = true
            State.TrackedBossTimers[norm] = nil
            State.WasAliveBosses[norm] = {
                name = cleanName,
                pos = pos,
                cd = (meta and meta.cd) or 600,
                isRaid = true,
                lastSeenAt = nowClock,
            }
            if Config.RaidBosses then
                stats.raidBosses = stats.raidBosses + 1
                local sub = string.format("HP %d%%%s", math.floor(hpRatio * 100 + 0.5), inWorkspace and "" or " | Fuera de Stream")
                addTarget({
                    key = keyPrefix .. mob:GetFullName(),
                    category = "RaidBosses",
                    inst = inWorkspace and mob or nil,
                    part = part,
                    hum = hum,
                    pos = pos,
                    dist = d,
                    prio = 1,
                    dynamic = true,
                    showBox = inWorkspace and Config.ShowBoxes2D,
                    showHP = inWorkspace and Config.ShowHealthBars,
                    hpRatio = hpRatio,
                    tracer = Config.ShowTracers,
                    color = COLORS.RaidBoss,
                    label = string.format("[RAID BOSS] %s (%s)", cleanName, FormatDistanceMeters(d)),
                    subLabel = sub,
                })
            end
        elseif IsNormalBossModel(mob) then
            aliveBossByNorm[norm] = true
            State.TrackedBossTimers[norm] = nil
            State.WasAliveBosses[norm] = {
                name = cleanName,
                pos = pos,
                cd = (meta and meta.cd) or 300,
                isRaid = false,
                lastSeenAt = nowClock,
            }
            if Config.Bosses then
                stats.bosses = stats.bosses + 1
                local sub = string.format("HP %d%%%s", math.floor(hpRatio * 100 + 0.5), inWorkspace and "" or " | Fuera de Stream")
                addTarget({
                    key = keyPrefix .. mob:GetFullName(),
                    category = "Bosses",
                    inst = inWorkspace and mob or nil,
                    part = part,
                    hum = hum,
                    pos = pos,
                    dist = d,
                    prio = 1,
                    dynamic = true,
                    showBox = inWorkspace and Config.ShowBoxes2D,
                    showHP = inWorkspace and Config.ShowHealthBars,
                    hpRatio = hpRatio,
                    tracer = Config.ShowTracers,
                    color = COLORS.Boss,
                    label = string.format("[BOSS VIVO] %s (%s)", cleanName, FormatDistanceMeters(d)),
                    subLabel = sub,
                })
            end
        end
    end

    if Config.Bosses or Config.RaidBosses or Config.Mobs then
        local enemies = Workspace:FindFirstChild("Enemies")
        if enemies then
            for _, mob in ipairs(enemies:GetChildren()) do
                if mob:IsA("Model") then
                    local hum = mob:FindFirstChildOfClass("Humanoid")
                    local pos, part = GetEntityPosAndPart(mob)
                    if pos and part and hum and hum.Health > 0 then
                        local isRaid = IsRaidBossModel(mob)
                        local isBoss = (not isRaid) and IsNormalBossModel(mob)
                        if isRaid or isBoss then
                            seenBossModels[mob] = true
                            local hpRatio = (hum.MaxHealth > 0) and math.clamp(hum.Health / hum.MaxHealth, 0, 1) or 1
                            registerLiveBoss(mob, "boss_ws:", true, hpRatio, hum, pos, part)
                        elseif Config.Mobs then
                            registerLiveMob(mob, true, hum, pos, part)
                        end
                    end
                end
            end
        end
    end

    -- Bosses, SeaBeasts y Mobs adicionales en Workspace.Characters, Workspace.SeaBeasts y ReplicatedStorage (NPCStreaming los estaciona ahi a >1200 st)
    if Config.Bosses or Config.RaidBosses or Config.Mobs then
        local extraContainers = {
            { folder = Workspace:FindFirstChild("Characters"), inWs = true,  allowMobs = false },
            { folder = Workspace:FindFirstChild("SeaBeasts"),  inWs = true,  allowMobs = false },
            { folder = ReplicatedStorage,                      inWs = false, allowMobs = true },
        }
        for _, bucket in ipairs(extraContainers) do
            local folder = bucket.folder
            if folder then
                for _, mob in ipairs(folder:GetChildren()) do
                    if mob:IsA("Model") and not seenBossModels[mob] and not Players:GetPlayerFromCharacter(mob) then
                        local isBossAttr = (mob:GetAttribute("IsBoss") == true) or (mob:GetAttribute("RaidBoss") == true)
                        local isStreamerBoss = bucket.inWs or isBossAttr or IsRaidBossModel(mob)
                        local isStreamerMob = false
                        if (not isStreamerBoss) and bucket.allowMobs and Config.Mobs then
                            local nm = mob.Name
                            if nm ~= "MenuMarine" and nm ~= "MenuPirate" and nm ~= "MergeSceneRig" then
                                local okBM, hasBM = pcall(CollectionService.HasTag, CollectionService, mob, "BasicMob")
                                if (okBM and hasBM) or mob:GetAttribute("Level") ~= nil or mob:GetAttribute("ID") ~= nil then
                                    isStreamerMob = true
                                end
                            end
                        end
                        if isStreamerBoss or isStreamerMob then
                            local hum = mob:FindFirstChildOfClass("Humanoid") or mob:FindFirstChild("Humanoid")
                            local alive = false
                            local hpRatio = 1
                            if hum and hum:IsA("Humanoid") and hum.Health > 0 then
                                alive = true
                                hpRatio = hum.MaxHealth > 0 and math.clamp(hum.Health / hum.MaxHealth, 0, 1) or 1
                            elseif folder.Name == "SeaBeasts" then
                                alive = true
                            end
                            if alive then
                                local pos, part = GetEntityPosAndPart(mob)
                                if pos and part and pos.Magnitude > 5 then
                                    local isRaid = IsRaidBossModel(mob) or (folder.Name == "SeaBeasts")
                                    local isNormBoss = (not isRaid) and IsNormalBossModel(mob)
                                    if isRaid or isNormBoss then
                                        if Config.Bosses or Config.RaidBosses then
                                            seenBossModels[mob] = true
                                            registerLiveBoss(mob, bucket.inWs and "boss_ex:" or "boss_rs:", bucket.inWs, hpRatio, hum, pos, part)
                                        end
                                    elseif isStreamerMob then
                                        registerLiveMob(mob, false, hum, pos, part)
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    -- Zonas de Spawn de Mobs (_WorldOrigin.EnemySpawns) en las 3 islas cercanas cuando aun no hay modelos vivos de ese mob
    if Config.Mobs then
        if #State.MobSpawnGroupsCache == 0 or (nowClock - (State.LastMobSpawnGroupsScan or 0)) >= 15 then
            State.LastMobSpawnGroupsScan = nowClock
            local wo = Workspace:FindFirstChild("_WorldOrigin")
            local es = wo and wo:FindFirstChild("EnemySpawns")
            if es then
                local buckets = {}
                for _, sp in ipairs(es:GetChildren()) do
                    local low = string.lower(sp.Name)
                    if not string.find(low, "[boss]", 1, true) and not string.find(low, "raid boss", 1, true) then
                        local norm = NormalizeBossKey(sp.Name)
                        if norm ~= "" and not RAID_BOSS_NORM[norm] and not select(1, FindRegisteredBossMeta(sp.Name)) then
                            local pos = sp:IsA("BasePart") and sp.Position or (sp:IsA("Model") and select(1, GetEntityPosAndPart(sp)) or nil)
                            if pos and pos.Magnitude > 5 then
                                local isl, islDist = FindClosestIsland(pos, 4200)
                                if isl and islDist <= 4200 then
                                    local bKey = isl.name .. ":" .. norm
                                    local b = buckets[bKey]
                                    if not b then
                                        b = {
                                            key = bKey,
                                            name = sp.Name,
                                            norm = norm,
                                            island = isl.name,
                                            sumX = 0, sumY = 0, sumZ = 0,
                                            count = 0,
                                        }
                                        buckets[bKey] = b
                                    end
                                    b.sumX = b.sumX + pos.X
                                    b.sumY = b.sumY + pos.Y
                                    b.sumZ = b.sumZ + pos.Z
                                    b.count = b.count + 1
                                end
                            end
                        end
                    end
                end
                local built = {}
                for _, b in pairs(buckets) do
                    if b.count > 0 then
                        built[#built + 1] = {
                            key = b.key,
                            name = b.name,
                            norm = b.norm,
                            island = b.island,
                            pos = Vector3.new(b.sumX / b.count, (b.sumY / b.count) + 6, b.sumZ / b.count),
                            count = b.count,
                        }
                    end
                end
                if #built > 0 then
                    State.MobSpawnGroupsCache = built
                end
            end
        end

        for _, grp in ipairs(State.MobSpawnGroupsCache) do
            if State.Nearest3Names[grp.island] and not liveMobTypeOnIsland[grp.key] then
                local d = distOf(grp.pos)
                if d <= maxDist then
                    stats.mobs = stats.mobs + 1
                    addTarget({
                        key = "mob_sp:" .. grp.key,
                        category = "Mobs",
                        inst = nil,
                        part = nil,
                        pos = grp.pos,
                        dist = d,
                        prio = 4,
                        dynamic = false,
                        showBox = false,
                        showHP = false,
                        tracer = false,
                        color = COLORS.Mob,
                        label = string.format("[MOBS] %s x%d (%s)", grp.name, grp.count, FormatDistanceMeters(d)),
                        subLabel = grp.island .. " | Zona de Spawn",
                    })
                end
            end
        end
    end

    -- Boss & Raid Boss Respawn Markers oficiales (_WorldOrigin.* Respawn Marker) + React PlayerGui Portal + Tracker local + Polar.Data.Bosses
    if (Config.Bosses or Config.RaidBosses) and Config.ShowBossTimers then
        local spawnCache = RefreshBossSpawnCache(false)
        local origin = Workspace:FindFirstChild("_WorldOrigin")
        local rawMarkers = {}
        local seenMkPart = {}

        local function resolveMarkerTexts(part, curName, curTimer)
            local nm = StripRichTextTags(tostring(curName or ""))
            local tm = StripRichTextTags(tostring(curTimer or ""))
            local gui = part:FindFirstChild("RespawnTimer") or part:FindFirstChildWhichIsA("BillboardGui", true)
            if gui then
                local nLbl = gui:FindFirstChild("Name", true)
                local tLbl = gui:FindFirstChild("Timer", true) or gui:FindFirstChildWhichIsA("TextLabel", true)
                if nLbl and nLbl:IsA("TextLabel") and nLbl.Text ~= "" then
                    nm = StripRichTextTags(nLbl.Text)
                end
                if tLbl and tLbl:IsA("TextLabel") and tLbl.Text ~= "" then
                    tm = StripRichTextTags(tLbl.Text)
                end
            end
            if tm == "" or tm == "[00:00]" or tm == "00:00" then
                local pg = LocalPlayer and LocalPlayer:FindFirstChild("PlayerGui")
                if pg then
                    for _, ch in ipairs(pg:GetDescendants()) do
                        if ch:IsA("BillboardGui") and ch.Adornee and (ch.Adornee == part or ch.Adornee:IsDescendantOf(part)) then
                            local nLbl = ch:FindFirstChild("Name", true)
                            local tLbl = ch:FindFirstChild("Timer", true) or ch:FindFirstChildWhichIsA("TextLabel", true)
                            if nLbl and nLbl:IsA("TextLabel") and nLbl.Text ~= "" then
                                nm = StripRichTextTags(nLbl.Text)
                            end
                            if tLbl and tLbl:IsA("TextLabel") and tLbl.Text ~= "" then
                                tm = StripRichTextTags(tLbl.Text)
                            end
                            break
                        end
                    end
                end
            end
            if nm == "" then
                nm = StripRichTextTags(string.gsub(part.Name, "%s*Respawn Marker", ""))
            end
            if tm == "" then
                tm = "[00:00]"
            end
            return nm, tm
        end

        if Polar and Polar.BossSystem and type(Polar.BossSystem.GetAllActiveMarkers) == "function" then
            local okM, resM = pcall(Polar.BossSystem.GetAllActiveMarkers)
            if okM and type(resM) == "table" then
                for _, mk in ipairs(resM) do
                    if mk and mk.part and mk.part:IsA("BasePart") then
                        seenMkPart[mk.part] = true
                        local nm, tm = resolveMarkerTexts(mk.part, mk.name, mk.timer)
                        rawMarkers[#rawMarkers + 1] = { name = nm, timer = tm, part = mk.part }
                    end
                end
            end
        end

        if origin then
            local scanRoots = { origin, origin:FindFirstChild("EnemySpawns") }
            for _, sr in ipairs(scanRoots) do
                if sr then
                    for _, c in ipairs(sr:GetChildren()) do
                        if c:IsA("BasePart") and not seenMkPart[c] and string.find(c.Name, "Respawn Marker", 1, true) then
                            seenMkPart[c] = true
                            local nm, tm = resolveMarkerTexts(c, string.gsub(c.Name, "%s*Respawn Marker", ""), "[00:00]")
                            rawMarkers[#rawMarkers + 1] = { name = nm, timer = tm, part = c }
                        end
                    end
                end
            end
        end

        for _, mk in ipairs(rawMarkers) do
            local mkName = StripRichTextTags(tostring(mk.name or ""))
            local norm = NormalizeBossKey(mkName)
            if norm ~= "" and not aliveBossByNorm[norm] then
                seenMarkerByNorm[norm] = true
                local mkMeta = select(1, FindRegisteredBossMeta(mkName))
                local displayName = (mkMeta and mkMeta.name) or mkName
                local isRaidMk = (RAID_BOSS_NORM[norm] == true)
                local timerClean = StripRichTextTags(tostring(mk.timer or "[00:00]"))
                local parsedRem = (Polar and Polar.BossSystem and type(Polar.BossSystem.ParseMarkerSeconds) == "function")
                    and Polar.BossSystem.ParseMarkerSeconds(timerClean)
                    or ParseTimerTextSeconds(timerClean)
                if parsedRem and parsedRem > 0 then
                    State.TrackedBossTimers[norm] = {
                        name = displayName,
                        expiresAt = nowClock + parsedRem,
                        cd = parsedRem,
                        pos = mk.part.Position,
                        isRaid = isRaidMk,
                    }
                    if Polar and Polar.BossSystem and type(Polar.BossSystem.GetTracker) == "function" then
                        local trkMap = Polar.BossSystem.GetTracker()
                        if type(trkMap) == "table" then
                            trkMap[displayName] = trkMap[displayName] or {}
                            trkMap[displayName].status = "DEAD"
                            trkMap[displayName].officialExpiresDgt = (tonumber(Workspace.DistributedGameTime) or 0) + parsedRem
                            trkMap[displayName].officialLastTimer = timerClean
                        end
                    end
                end

                if (isRaidMk and Config.RaidBosses) or (not isRaidMk and Config.Bosses) then
                    local d = distOf(mk.part.Position)
                    if isRaidMk then stats.raidBosses = stats.raidBosses + 1 else stats.bosses = stats.bosses + 1 end
                    addTarget({
                        key = "mk:" .. norm,
                        category = isRaidMk and "RaidBosses" or "Bosses",
                        inst = mk.part,
                        part = mk.part,
                        pos = mk.part.Position,
                        dist = d,
                        prio = 2,
                        dynamic = false,
                        tracer = false,
                        color = isRaidMk and COLORS.RaidBossTimer or COLORS.BossTimer,
                        label = string.format("[%s RESPAWN] %s (%s)", isRaidMk and "RAID" or "BOSS", displayName, FormatDistanceMeters(d)),
                        subLabel = "Timer: " .. timerClean .. " [Oficial]",
                    })
                end
            end
        end

        -- Detectar bosses que estaban vivos y acaban de morir sin dejar marker en streaming
        for norm, prev in pairs(State.WasAliveBosses) do
            if not aliveBossByNorm[norm] and not seenMarkerByNorm[norm] then
                if (nowClock - (prev.lastSeenAt or 0)) < 15 and not State.TrackedBossTimers[norm] then
                    State.TrackedBossTimers[norm] = {
                        name = prev.name,
                        expiresAt = nowClock + (prev.cd or 300),
                        cd = prev.cd or 300,
                        pos = prev.pos,
                        isRaid = prev.isRaid,
                    }
                end
                State.WasAliveBosses[norm] = nil
            end
        end

        -- Recorrer todos los bosses del Sea actual (Polar.Data.Bosses + EnemySpawns [Boss]) para mostrar MUERTOS (timer) o SPAWN listo
        local renderedBossNorms = {}
        local function processCatalogBoss(bossName, islandName, defaultCd, fallbackPos)
            local norm = NormalizeBossKey(bossName)
            if norm == "" or renderedBossNorms[norm] or aliveBossByNorm[norm] or seenMarkerByNorm[norm] then
                return
            end
            renderedBossNorms[norm] = true

            local isRaid = (RAID_BOSS_NORM[norm] == true)
            if (isRaid and not Config.RaidBosses) or ((not isRaid) and not Config.Bosses) then
                return
            end

            local spEntry = spawnCache[norm]
            local pos = (spEntry and spEntry.pos) or fallbackPos
            if not pos then return end
            local d = distOf(pos)

            local remSecs = 0
            local statusStr = "READY"
            local timerSource = nil
            if Polar and Polar.BossSystem and type(Polar.BossSystem.GetBossStatusInfo) == "function" then
                local okS, st = pcall(Polar.BossSystem.GetBossStatusInfo, bossName)
                if okS and type(st) == "table" then
                    statusStr = st.status or "READY"
                    timerSource = st.source
                    if statusStr == "DEAD" and tonumber(st.remainingSeconds) and st.remainingSeconds > 0 then
                        remSecs = st.remainingSeconds
                    end
                end
            end

            local tracked = State.TrackedBossTimers[norm]
            if tracked then
                local left = tracked.expiresAt - nowClock
                if left > 0 then
                    if left > remSecs then
                        remSecs = left
                        timerSource = timerSource or "official_cached"
                    end
                    statusStr = "DEAD"
                else
                    State.TrackedBossTimers[norm] = nil
                end
            end

            if statusStr == "DEAD" and remSecs > 0 then
                if isRaid then stats.raidBosses = stats.raidBosses + 1 else stats.bosses = stats.bosses + 1 end
                local cdMins = math.max(1, math.floor((tonumber(defaultCd) or 300) / 60 + 0.5))
                if timerSource == "boot_estimate" then
                    addTarget({
                        key = "boss_est:" .. norm,
                        category = isRaid and "RaidBosses" or "Bosses",
                        inst = spEntry and spEntry.part or nil,
                        part = spEntry and spEntry.part or nil,
                        pos = pos,
                        dist = d,
                        prio = 2,
                        dynamic = false,
                        tracer = false,
                        color = isRaid and COLORS.RaidBossTimer or COLORS.BossTimer,
                        label = string.format("[%s EST] %s (%s)", isRaid and "RAID" or "BOSS", bossName, FormatDistanceMeters(d)),
                        subLabel = string.format("%s | Est: %s (CD %dm)", islandName or "Mar", FormatSecondsMMSS(remSecs), cdMins),
                    })
                else
                    local srcTag = (timerSource == "official_cached") and " [Cache]"
                        or ((timerSource == "official_marker") and " [Oficial]" or "")
                    addTarget({
                        key = "boss_dead:" .. norm,
                        category = isRaid and "RaidBosses" or "Bosses",
                        inst = spEntry and spEntry.part or nil,
                        part = spEntry and spEntry.part or nil,
                        pos = pos,
                        dist = d,
                        prio = 2,
                        dynamic = false,
                        tracer = false,
                        color = isRaid and COLORS.RaidBossTimer or COLORS.BossTimer,
                        label = string.format("[%s MUERTO] %s (%s)", isRaid and "RAID" or "BOSS", bossName, FormatDistanceMeters(d)),
                        subLabel = string.format("%s | Respawn: %s%s", islandName or "Mar", FormatSecondsMMSS(remSecs), srcTag),
                    })
                end
            elseif not isRaid then
                stats.bosses = stats.bosses + 1
                local cdMins = math.max(1, math.floor((tonumber(defaultCd) or 300) / 60 + 0.5))
                addTarget({
                    key = "boss_spawn:" .. norm,
                    category = "Bosses",
                    inst = spEntry and spEntry.part or nil,
                    part = spEntry and spEntry.part or nil,
                    pos = pos,
                    dist = d,
                    prio = 3,
                    dynamic = false,
                    tracer = false,
                    color = COLORS.BossTimer,
                    label = string.format("[BOSS SPAWN] %s (%s)", bossName, FormatDistanceMeters(d)),
                    subLabel = string.format("%s | Listo / CD %dm", islandName or "Mapa", cdMins),
                })
            end
        end

        if Polar and Polar.Data and type(Polar.Data.Bosses) == "table" then
            for _, bd in ipairs(Polar.Data.Bosses) do
                processCatalogBoss(bd.name, bd.island, bd.cd, bd.pos)
            end
        end
        for norm, spEntry in pairs(spawnCache) do
            if not renderedBossNorms[norm] then
                processCatalogBoss(spEntry.name, "Spawn", 300, spEntry.pos)
            end
        end
    end

    -- 3. NPCS (SOLO las 6 islas mas cercanas; fusiona Workspace.NPCs + ReplicatedStorage.NPCs)
    if Config.NPCs or Config.Specials then
        local seenNPC = {}
        local function considerNPC(npcModel)
            if not npcModel:IsA("Model") then return end
            local pos, part = GetEntityPosAndPart(npcModel)
            if not pos then return end
            -- Ignorar plantillas ocultas en (0, -1000, 0) / (0, -10001, 0), pero mantener Submerged Island (~10500,-2000,9900)
            if math.abs(pos.X) < 60 and math.abs(pos.Z) < 60 and pos.Y < -200 then return end

            local dedupeKey = npcModel.Name .. "@" .. string.format("%d,%d,%d", math.floor(pos.X / 25), math.floor(pos.Y / 25), math.floor(pos.Z / 25))
            if seenNPC[dedupeKey] then return end
            seenNPC[dedupeKey] = true

            local d = distOf(pos)
            local isRare = RARE_NPC_NAMES[string.lower(npcModel.Name)] == true

            if Config.Specials and isRare and npcModel.Parent == Workspace:FindFirstChild("NPCs") and d <= maxDist then
                stats.specials = stats.specials + 1
                addTarget({
                    key = "npc_rare:" .. dedupeKey,
                    category = "Specials",
                    inst = npcModel,
                    part = part,
                    pos = pos,
                    dist = d,
                    prio = 2,
                    dynamic = false,
                    tracer = false,
                    color = COLORS.NPCRare,
                    label = string.format("[RARO] %s (%s)", npcModel.Name, FormatDistanceMeters(d)),
                })
                return
            end

            if Config.NPCs and d <= maxDist then
                local isl, islDist = FindClosestIsland(pos, 4200)
                if isl and State.Nearest6Names[isl.name] and islDist <= 4200 then
                    stats.npcs = stats.npcs + 1
                    addTarget({
                        key = "npc:" .. dedupeKey,
                        category = "NPCs",
                        inst = nil,
                        pos = pos,
                        dist = d,
                        prio = 5,
                        dynamic = false,
                        tracer = false,
                        color = isRare and COLORS.NPCRare or COLORS.NPC,
                        label = string.format("%s (%s)", npcModel.Name, FormatDistanceMeters(d)),
                        subLabel = isl.name,
                    })
                end
            end
        end

        local wsNpcs = Workspace:FindFirstChild("NPCs")
        if wsNpcs then
            for _, n in ipairs(wsNpcs:GetChildren()) do considerNPC(n) end
        end
        local rsNpcs = ReplicatedStorage:FindFirstChild("NPCs")
        if rsNpcs then
            for _, n in ipairs(rsNpcs:GetChildren()) do considerNPC(n) end
        end
    end

    -- 4. ISLAS
    if Config.Islands then
        for _, isl in ipairs(State.CachedIslands) do
            local d = distOf(isl.pos)
            if d <= math.max(maxDist, 30000) then
                stats.islands = stats.islands + 1
                addTarget({
                    key = "isl:" .. isl.rawName .. tostring(math.floor(isl.pos.X)),
                    category = "Islands",
                    inst = nil,
                    pos = isl.pos + Vector3.new(0, 60, 0),
                    dist = d,
                    prio = 5,
                    dynamic = false,
                    tracer = false,
                    color = isl.isSpecial and COLORS.IslandSpecial or COLORS.Island,
                    label = string.format("[%s] %s (%s)", isl.isSpecial and "EVENTO" or "ISLA", isl.name, FormatDistanceMeters(d)),
                })
            end
        end
    end

    -- 5. BARCOS (Nombre del Barco + Dueno + HP%)
    if Config.Boats then
        local seenBoats = {}
        local function processBoat(boat)
            if seenBoats[boat] or not boat:IsA("Model") or not boat.Parent then return end
            seenBoats[boat] = true
            local pos, part = GetEntityPosAndPart(boat)
            if not pos then return end
            local d = distOf(pos)
            if d > maxDist then return end

            local bInfo = ResolveBoatInfo(boat)
            local hpTxt = bInfo.hpRatio and string.format(" | HP %d%%", math.floor(bInfo.hpRatio * 100 + 0.5)) or ""
            stats.boats = stats.boats + 1
            addTarget({
                key = "boat:" .. tostring(boat),
                category = "Boats",
                inst = boat,
                part = part,
                pos = pos,
                dist = d,
                prio = bInfo.isOwn and 2 or 3,
                dynamic = true,
                showBox = Config.ShowBoxes2D,
                showHP = (bInfo.hpRatio ~= nil) and Config.ShowHealthBars,
                hpRatio = bInfo.hpRatio or 1,
                tracer = bInfo.isOwn and Config.ShowTracers or false,
                color = bInfo.color,
                label = string.format("%s (%s)", bInfo.displayName, FormatDistanceMeters(d)),
                subLabel = string.format("Dueno: %s%s", bInfo.ownerName, hpTxt),
            })
        end

        local boatsFolder = Workspace:FindFirstChild("Boats")
        if boatsFolder then
            for _, b in ipairs(boatsFolder:GetChildren()) do processBoat(b) end
        end
        for _, b in ipairs(CollectionService:GetTagged("Ship")) do
            if b:IsDescendantOf(Workspace) then processBoat(b) end
        end
    end

    -- 6. FRUTAS EN EL PISO / SPAWNEADAS
    if Config.Fruits then
        local foundPhysical = false
        for _, c in ipairs(Workspace:GetChildren()) do
            local okF, fruitName = IsWorldFruitObject(c)
            if okF then
                local pos, part = GetEntityPosAndPart(c)
                if pos then
                    foundPhysical = true
                    local d = distOf(pos)
                    stats.fruits = stats.fruits + 1
                    addTarget({
                        key = "fruit:" .. tostring(c),
                        category = "Fruits",
                        inst = c,
                        part = part,
                        pos = pos,
                        dist = d,
                        prio = 1,
                        dynamic = true,
                        showBox = Config.ShowBoxes2D,
                        tracer = Config.ShowTracers,
                        color = COLORS.FruitWorld,
                        label = string.format("[FRUTA] %s (%s)", fruitName, FormatDistanceMeters(d)),
                    })
                end
            end
        end

        local wo = Workspace:FindFirstChild("_WorldOrigin")
        local fspawns = wo and wo:FindFirstChild("FruitSpawns")
        if fspawns then
            for _, c in ipairs(fspawns:GetChildren()) do
                local okF, fruitName = IsWorldFruitObject(c)
                if okF then
                    local pos, part = GetEntityPosAndPart(c)
                    if pos then
                        foundPhysical = true
                        local d = distOf(pos)
                        stats.fruits = stats.fruits + 1
                        addTarget({
                            key = "fspawn:" .. tostring(c),
                            category = "Fruits",
                            inst = c,
                            part = part,
                            pos = pos,
                            dist = d,
                            prio = 1,
                            dynamic = false,
                            tracer = Config.ShowTracers,
                            color = COLORS.FruitWorld,
                            label = string.format("[FRUTA SPAWN] %s (%s)", fruitName, FormatDistanceMeters(d)),
                        })
                    end
                end
            end
        end

        -- Senal remota de RadarNotify cuando hay una fruta lejos sin streamear
        if State.RadarFruitPos then
            local d = distOf(State.RadarFruitPos)
            if d < 55 and not foundPhysical then
                State.RadarFruitPos = nil
            else
                stats.fruits = stats.fruits + 1
                addTarget({
                    key = "fruit_radar",
                    category = "Fruits",
                    inst = nil,
                    pos = State.RadarFruitPos,
                    dist = d,
                    prio = 1,
                    dynamic = false,
                    tracer = Config.ShowTracers,
                    color = COLORS.FruitRadar,
                    label = string.format("[FRUTA RADAR] Fruta Spawneada (%s)", FormatDistanceMeters(d)),
                })
            end
        end
    end

    -- 7. FRUTAS INSTINCT V2 (Pina, Manzana, Banana)
    if Config.InstinctFruits then
        local isThirdSea = (game.PlaceId == 7449423635 or game.PlaceId == 100117331123089 or game.PlaceId == 100117331123088 or (Workspace:FindFirstChild("Map") and Workspace.Map:FindFirstChild("TikiOutpost") ~= nil))
        for _, def in ipairs(INSTINCT_V2_SPAWNERS) do
            local sp = Workspace:FindFirstChild(def.spawner)
            local tool = sp and (sp:FindFirstChild(def.tool) or sp:FindFirstChildWhichIsA("Tool")) or nil
            local handle = (tool and tool:FindFirstChild("Handle")) or (sp and sp:FindFirstChild("Handle", true)) or nil
            local active = false
            local pos = nil
            local targetInst = nil

            if handle and handle:IsA("BasePart") then
                active = (handle.Transparency < 0.9)
                    and (handle:FindFirstChildWhichIsA("TouchTransmitter") ~= nil or handle.CanTouch == true)
                if handle.Position.Magnitude > 5 then
                    pos = handle.Position
                    targetInst = handle
                end
            end

            if not pos and Config.ShowInactiveInstinct and (sp ~= nil or isThirdSea) then
                pos = def.fallback
            end

            if pos and (active or Config.ShowInactiveInstinct) then
                local d = distOf(pos)
                stats.instinct = stats.instinct + 1
                addTarget({
                    key = "instinct:" .. def.spawner,
                    category = "InstinctFruits",
                    inst = active and targetInst or nil,
                    part = active and targetInst or nil,
                    pos = pos,
                    dist = d,
                    prio = active and 1 or 4,
                    dynamic = false,
                    tracer = active and Config.ShowTracers or false,
                    color = active and def.color or def.dimColor,
                    label = string.format("[%s] %s (%s)", active and "ACTIVA" or "COOLDOWN", def.label, FormatDistanceMeters(d)),
                })
            end
        end
    end

    -- 8. EXTRA: COFRES (_ChestTagged + ChestModels + NewIslandLOD global)
    if Config.Chests then
        RefreshLODIndex(false)
        local seenChest = {}
        local function processChest(ch, allowNilParent, islandHint)
            if not ch or seenChest[ch] then return end
            if (not allowNilParent) and not ch.Parent then return end
            if ch:GetAttribute("IsDisabled") == true then return end
            seenChest[ch] = true
            local pos, part = GetEntityPosAndPart(ch, allowNilParent)
            if not pos or pos.Magnitude < 5 then return end
            local d = distOf(pos)
            if d > maxDist then return end

            local n = ch.Name
            local col = COLORS.ChestSilver
            local dispName = n
            if n == "Chest1" or string.find(n, "Silver", 1, true) then
                col = COLORS.ChestSilver
                dispName = "Cofre Plata"
            elseif n == "Chest2" or string.find(n, "Gold", 1, true) then
                col = COLORS.ChestGold
                dispName = "Cofre Oro"
            elseif n == "Chest3" or string.find(n, "Diamond", 1, true) then
                col = COLORS.ChestDiamond
                dispName = "Cofre Diamante"
            elseif string.find(n, "Mirage", 1, true) then
                col = COLORS.ChestMirage
            elseif string.find(n, "Fragment", 1, true) then
                col = COLORS.ChestFrag
            elseif string.find(n, "Xmas", 1, true) then
                col = COLORS.ChestXmas
            end

            local inWs = ch:IsDescendantOf(Workspace)
            stats.chests = stats.chests + 1
            addTarget({
                key = "chest:" .. tostring(ch),
                category = "Chests",
                inst = inWs and ch or nil,
                part = inWs and part or nil,
                pos = pos,
                dist = d,
                prio = 3,
                dynamic = false,
                tracer = false,
                color = col,
                label = string.format("%s (%s)", dispName, FormatDistanceMeters(d)),
                subLabel = islandHint,
            })
        end

        local cf = Workspace:FindFirstChild("ChestModels")
        if cf then
            for _, ch in ipairs(cf:GetChildren()) do processChest(ch, false, nil) end
        end
        for _, ch in ipairs(CollectionService:GetTagged("_ChestTagged")) do
            if ch:IsDescendantOf(Workspace) then processChest(ch, false, nil) end
        end
        for _, lodItem in ipairs(State.LODIndexedChests) do
            processChest(lodItem.inst, true, lodItem.island)
        end
    end

    -- 9. EXTRA: FLORES V2, MIRAGE GEAR, PREHISTORIC EGG/RELIC, KITSUNE, SEA SPECIALS
    if Config.Specials then
        for _, fDef in ipairs({
            { name = "Flower1", label = "Flor Roja (V2)",     color = COLORS.FlowerRed },
            { name = "Flower2", label = "Flor Azul (V2)",     color = COLORS.FlowerBlue },
            { name = "Flower3", label = "Flor Amarilla (V2)", color = COLORS.FlowerYellow },
        }) do
            local fl = Workspace:FindFirstChild(fDef.name)
            if fl then
                local pos, part = GetEntityPosAndPart(fl)
                if pos and part and part.Transparency < 0.9 then
                    local d = distOf(pos)
                    stats.specials = stats.specials + 1
                    addTarget({
                        key = "fl:" .. fDef.name,
                        category = "Specials",
                        inst = part,
                        part = part,
                        pos = pos,
                        dist = d,
                        prio = 1,
                        dynamic = false,
                        tracer = Config.ShowTracers,
                        color = fDef.color,
                        label = string.format("%s (%s)", fDef.label, FormatDistanceMeters(d)),
                    })
                end
            end
        end

        -- Mirage Gear
        local map = Workspace:FindFirstChild("Map")
        local mystic = map and map:FindFirstChild("MysticIsland")
        if mystic then
            for _, desc in ipairs(mystic:GetDescendants()) do
                if desc:IsA("BasePart") and desc.Transparency < 0.9 then
                    local low = string.lower(desc.Name)
                    if string.find(low, "gear", 1, true)
                        or (desc:IsA("MeshPart") and desc.Material == Enum.Material.Neon and desc.Size.Magnitude < 20 and desc.Color.B > 0.65 and desc.Color.R < 0.55)
                    then
                        local d = distOf(desc.Position)
                        stats.specials = stats.specials + 1
                        addTarget({
                            key = "gear:" .. tostring(desc),
                            category = "Specials",
                            inst = desc,
                            part = desc,
                            pos = desc.Position,
                            dist = d,
                            prio = 1,
                            dynamic = false,
                            tracer = Config.ShowTracers,
                            color = COLORS.MirageGear,
                            label = string.format("[MIRAGE] Blue Gear (%s)", FormatDistanceMeters(d)),
                        })
                        break
                    end
                end
            end
        end

        -- Prehistoric Dragon Eggs & Relic
        for _, egg in ipairs(CollectionService:GetTagged("PrehistoricIslandDragonEgg")) do
            if egg:IsDescendantOf(Workspace) then
                local pos, part = GetEntityPosAndPart(egg)
                if pos then
                    local d = distOf(pos)
                    stats.specials = stats.specials + 1
                    addTarget({
                        key = "egg:" .. tostring(egg),
                        category = "Specials",
                        inst = egg,
                        part = part,
                        pos = pos,
                        dist = d,
                        prio = 1,
                        dynamic = true,
                        tracer = Config.ShowTracers,
                        color = COLORS.DragonEgg,
                        label = string.format("[PREHISTORIC] Dragon Egg (%s)", FormatDistanceMeters(d)),
                    })
                end
            end
        end

        -- FruitNotifier Eggs (child con Name == "" y _PrimaryPart)
        for _, child in ipairs(Workspace:GetChildren()) do
            if child.Name == "" then
                local pp = child:FindFirstChild("_PrimaryPart")
                if pp and pp:IsA("BasePart") then
                    local d = distOf(pp.Position)
                    stats.specials = stats.specials + 1
                    addTarget({
                        key = "wsegg:" .. tostring(child),
                        category = "Specials",
                        inst = child,
                        part = pp,
                        pos = pp.Position,
                        dist = d,
                        prio = 2,
                        dynamic = false,
                        tracer = false,
                        color = COLORS.DragonEgg,
                        label = string.format("[EVENTO] Egg (%s)", FormatDistanceMeters(d)),
                    })
                end
            end
        end
    end

    -- 10. EXTRA: BAYAS (NewIslandLOD global + BerryBush / BerryBushStreamed / _Bush - posicion exacta por _BerryCFrameN)
    if Config.Berries then
        RefreshLODIndex(false)
        local seenBushModel = {}
        local function emitBushEntries(bushModel, entries, islandHint)
            if not bushModel or seenBushModel[bushModel] then return end
            seenBushModel[bushModel] = true
            if not entries or #entries == 0 then return end
            for _, entry in ipairs(entries) do
                local d = distOf(entry.pos)
                if d <= maxDist then
                    local isl = (not islandHint) and FindClosestIsland(entry.pos, 2600) or nil
                    local islName = islandHint or (isl and isl.name) or nil
                    local subTxt = islName or (entry.inWs and "Arbusto activo" or "Arbusto sin streamear")
                    if not entry.inWs and islName then
                        subTxt = islName .. " | Fuera de Stream"
                    end
                    stats.berries = stats.berries + 1
                    addTarget({
                        key = entry.key,
                        category = "Berries",
                        inst = entry.inWs and entry.inst or nil,
                        part = entry.inWs and entry.part or nil,
                        pos = entry.pos,
                        dist = d,
                        prio = 2,
                        dynamic = false,
                        tracer = Config.ShowTracers,
                        color = GetBerryColor(entry.name),
                        label = string.format("[BAYA] %s (%s)", entry.name, FormatDistanceMeters(d)),
                        subLabel = subTxt,
                    })
                end
            end
        end

        local function scanBushTag(tag)
            for _, tagged in ipairs(CollectionService:GetTagged(tag)) do
                local bushModel, entries = CollectBerryEntriesForBush(tagged, nil)
                if bushModel then
                    emitBushEntries(bushModel, entries, nil)
                end
            end
        end
        scanBushTag("BerryBush")
        scanBushTag("BerryBushStreamed")
        scanBushTag("_Bush")

        -- Arbustos de TODAS las islas del mapa (incluso descargadas por NewIslandLOD a >4096 st)
        for _, lodBush in ipairs(State.LODIndexedBushes) do
            if not seenBushModel[lodBush.bush] then
                local bushModel, entries = CollectBerryEntriesForBush(lodBush.cfg, lodBush.bush)
                if bushModel then
                    emitBushEntries(bushModel, entries, lodBush.island)
                end
            end
        end
    end

    -- 11. CAPAS GLOBALES REGISTRADAS POR OTROS MODULOS (Polar.ESP:RegisterLayer / SetTarget)
    for _, layer in pairs(State.CustomLayers) do
        if layer.enabled and type(layer.provider) == "function" then
            local ok, list = pcall(layer.provider, refPos, maxDist)
            if ok and type(list) == "table" then
                for _, item in ipairs(list) do
                    if type(item) == "table" and item.pos then
                        item.dist = item.dist or distOf(item.pos)
                        addTarget(item)
                    end
                end
            end
        end
    end
    for _, item in pairs(State.CustomTargets) do
        if type(item) == "table" and item.pos then
            item.dist = item.dist or distOf(item.pos)
            addTarget(item)
        end
    end

    stats.total = #targets
    State.Targets = targets
    State.DynamicTargets = dynLookup
    return targets
end

-- ==============================================================================
-- 8. RENDERIZADO FLUIDO CON POOLING (DRAWING + HIGHLIGHTS EN CURRENTCAMERA)
-- ==============================================================================
local CATEGORY_KEYS = {
    "Players", "Mobs", "NPCs", "Islands", "Fruits", "InstinctFruits",
    "Bosses", "RaidBosses", "Boats", "Chests", "Specials", "Berries",
}

local function IsAnyLayerEnabled()
    for _, k in ipairs(CATEGORY_KEYS) do
        if Config[k] == true then return true end
    end
    for _, layer in pairs(State.CustomLayers) do
        if layer.enabled then return true end
    end
    if next(State.CustomTargets) ~= nil then return true end
    return false
end

local function IsESPEffectivelyActive()
    return (Config.Enabled == true) and IsAnyLayerEnabled()
end

local function EnsureHighlightFolder()
    local cam = Workspace.CurrentCamera
    local parentRoot = cam or Workspace
    if State.HighlightFolder and State.HighlightFolder.Parent == parentRoot then
        return State.HighlightFolder
    end
    if State.HighlightFolder then
        pcall(State.HighlightFolder.Destroy, State.HighlightFolder)
        State.HighlightFolder = nil
    end
    local existing = parentRoot:FindFirstChild("PolarGlobalESP_Highlights")
    if existing then
        State.HighlightFolder = existing
        return existing
    end
    local f = Instance.new("Folder")
    f.Name = "PolarGlobalESP_Highlights"
    f.Parent = parentRoot
    State.HighlightFolder = f
    return f
end

local function EnsureScreenGui()
    local root = GetHUI()
    if State.ScreenGui and State.ScreenGui.Parent == root then
        return State.ScreenGui
    end
    if State.ScreenGui then
        pcall(State.ScreenGui.Destroy, State.ScreenGui)
        State.ScreenGui = nil
    end
    local stale = root and root:FindFirstChild("PolarGlobalESP_ScreenHUD")
    if stale then pcall(stale.Destroy, stale) end

    local sg = Instance.new("ScreenGui")
    sg.Name = "PolarGlobalESP_ScreenHUD"
    sg.IgnoreGuiInset = true
    sg.ResetOnSpawn = false
    sg.DisplayOrder = 50
    sg.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    sg.Parent = root
    State.ScreenGui = sg
    return sg
end

local function EnsureScreenSlot(idx)
    local slot = State.ScreenSlots[idx]
    if slot and slot.dot and slot.dot.Parent then
        return slot
    end
    local sg = EnsureScreenGui()

    local dot = Instance.new("Frame")
    dot.Name = "Dot"
    dot.AnchorPoint = Vector2.new(0.5, 0.5)
    dot.Size = UDim2.fromOffset(7, 7)
    dot.BorderSizePixel = 0
    dot.Visible = false
    dot.ZIndex = 3
    dot.Parent = sg
    local dotCorner = Instance.new("UICorner")
    dotCorner.CornerRadius = UDim.new(1, 0)
    dotCorner.Parent = dot
    local dotStroke = Instance.new("UIStroke")
    dotStroke.Thickness = 1
    dotStroke.Color = Color3.new(0, 0, 0)
    dotStroke.Transparency = 0.25
    dotStroke.Parent = dot

    local box = Instance.new("Frame")
    box.Name = "Box"
    box.BackgroundTransparency = 1
    box.BorderSizePixel = 0
    box.Visible = false
    box.ZIndex = 2
    box.Parent = sg
    local boxStroke = Instance.new("UIStroke")
    boxStroke.Thickness = 1.6
    boxStroke.Transparency = 0.1
    boxStroke.Parent = box

    local hpBg = Instance.new("Frame")
    hpBg.Name = "HPBg"
    hpBg.BackgroundColor3 = Color3.fromRGB(16, 16, 20)
    hpBg.BackgroundTransparency = 0.15
    hpBg.BorderSizePixel = 0
    hpBg.Visible = false
    hpBg.ZIndex = 2
    hpBg.Parent = sg

    local hpFill = Instance.new("Frame")
    hpFill.Name = "HPFill"
    hpFill.BackgroundColor3 = Color3.fromRGB(80, 235, 115)
    hpFill.BorderSizePixel = 0
    hpFill.Visible = false
    hpFill.ZIndex = 3
    hpFill.Parent = sg

    local nameLbl = Instance.new("TextLabel")
    nameLbl.Name = "Lbl"
    nameLbl.AnchorPoint = Vector2.new(0.5, 1)
    nameLbl.Size = UDim2.fromOffset(320, 20)
    nameLbl.BackgroundTransparency = 1
    nameLbl.Font = Enum.Font.GothamBold
    nameLbl.TextSize = 14
    nameLbl.TextStrokeColor3 = Color3.new(0, 0, 0)
    nameLbl.TextStrokeTransparency = 0.1
    nameLbl.Visible = false
    nameLbl.ZIndex = 4
    nameLbl.Parent = sg

    local subLbl = Instance.new("TextLabel")
    subLbl.Name = "Sub"
    subLbl.AnchorPoint = Vector2.new(0.5, 0)
    subLbl.Size = UDim2.fromOffset(320, 17)
    subLbl.BackgroundTransparency = 1
    subLbl.Font = Enum.Font.GothamSemibold
    subLbl.TextSize = 12
    subLbl.TextColor3 = Color3.fromRGB(235, 240, 250)
    subLbl.TextStrokeColor3 = Color3.new(0, 0, 0)
    subLbl.TextStrokeTransparency = 0.15
    subLbl.Visible = false
    subLbl.ZIndex = 4
    subLbl.Parent = sg

    slot = {
        dot = dot,
        box = box,
        boxStroke = boxStroke,
        hpBg = hpBg,
        hpFill = hpFill,
        name = nameLbl,
        sub = subLbl,
    }
    State.ScreenSlots[idx] = slot
    return slot
end

local function EnsureScreenTracer(idx)
    local line = State.ScreenTracers[idx]
    if line and line.Parent then return line end
    local sg = EnsureScreenGui()
    line = Instance.new("Frame")
    line.Name = "Tracer"
    line.AnchorPoint = Vector2.new(0.5, 0.5)
    line.BorderSizePixel = 0
    line.BackgroundTransparency = 0.2
    line.Visible = false
    line.ZIndex = 1
    line.Parent = sg
    State.ScreenTracers[idx] = line
    return line
end

local function HideScreenPools()
    for _, slot in ipairs(State.ScreenSlots) do
        if slot.dot and slot.dot.Visible then slot.dot.Visible = false end
        if slot.name and slot.name.Visible then slot.name.Visible = false end
        if slot.sub and slot.sub.Visible then slot.sub.Visible = false end
        if slot.box and slot.box.Visible then slot.box.Visible = false end
        if slot.hpBg and slot.hpBg.Visible then slot.hpBg.Visible = false end
        if slot.hpFill and slot.hpFill.Visible then slot.hpFill.Visible = false end
    end
    for _, line in ipairs(State.ScreenTracers) do
        if line and line.Visible then line.Visible = false end
    end
end

local function ClearFallbackBillboards()
    for _, bb in pairs(State.FallbackBillboards) do
        if bb then pcall(bb.Destroy, bb) end
    end
    table.clear(State.FallbackBillboards)
    for _, ap in pairs(State.AnchorParts) do
        if ap then pcall(ap.Destroy, ap) end
    end
    table.clear(State.AnchorParts)
    if State.AnchorFolder then
        pcall(State.AnchorFolder.Destroy, State.AnchorFolder)
        State.AnchorFolder = nil
    end
    if State.ScreenGui then
        pcall(State.ScreenGui.Destroy, State.ScreenGui)
        State.ScreenGui = nil
    end
    table.clear(State.ScreenSlots)
    table.clear(State.ScreenTracers)

    local root = GetHUI()
    if root then
        local staleBB = root:FindFirstChild("PolarGlobalESP_Billboards")
        if staleBB then pcall(staleBB.Destroy, staleBB) end
        local staleHUD = root:FindFirstChild("PolarGlobalESP_ScreenHUD")
        if staleHUD then pcall(staleHUD.Destroy, staleHUD) end
    end
    local cam = Workspace.CurrentCamera
    if cam then
        local staleA = cam:FindFirstChild("PolarGlobalESP_Anchors")
        if staleA then pcall(staleA.Destroy, staleA) end
    end
end

local function ClearHighlights()
    for _, hl in pairs(State.HighlightMap) do
        if hl then pcall(hl.Destroy, hl) end
    end
    table.clear(State.HighlightMap)
    if State.HighlightFolder then
        pcall(State.HighlightFolder.Destroy, State.HighlightFolder)
        State.HighlightFolder = nil
    end
    local cam = Workspace.CurrentCamera
    if cam then
        local stale = cam:FindFirstChild("PolarGlobalESP_Highlights")
        if stale then pcall(stale.Destroy, stale) end
    end
    ClearFallbackBillboards()
end

local function HideDrawingPools()
    for _, slot in ipairs(State.DrawingSlots) do
        if slot.dot.Visible then slot.dot.Visible = false end
        if slot.name.Visible then slot.name.Visible = false end
        if slot.sub.Visible then slot.sub.Visible = false end
        if slot.box.Visible then slot.box.Visible = false end
        if slot.hpBg.Visible then slot.hpBg.Visible = false end
        if slot.hpFill.Visible then slot.hpFill.Visible = false end
    end
    for _, line in ipairs(State.TracerLines) do
        if line.Visible then line.Visible = false end
    end
end

local function ClearAllVisuals()
    for _, slot in ipairs(State.DrawingSlots) do
        pcall(function() slot.dot:Remove() end)
        pcall(function() slot.name:Remove() end)
        pcall(function() slot.sub:Remove() end)
        pcall(function() slot.box:Remove() end)
        pcall(function() slot.hpBg:Remove() end)
        pcall(function() slot.hpFill:Remove() end)
    end
    table.clear(State.DrawingSlots)

    for _, line in ipairs(State.TracerLines) do
        pcall(function() line:Remove() end)
    end
    table.clear(State.TracerLines)

    ClearHighlights()
    table.clear(State.Targets)
    table.clear(State.DynamicTargets)
    for k in pairs(State.Stats) do
        State.Stats[k] = 0
    end
end

local function EnsureSlot(idx)
    local slot = State.DrawingSlots[idx]
    if slot then return slot end

    local dot = Drawing.new("Circle")
    dot.NumSides = 12
    dot.Filled = true
    dot.Thickness = 1
    dot.Transparency = 1
    dot.Visible = false

    local box = Drawing.new("Square")
    box.Filled = false
    box.Thickness = 1.5
    box.Transparency = 0.9
    box.Visible = false

    local hpBg = Drawing.new("Square")
    hpBg.Filled = true
    hpBg.Color = Color3.fromRGB(16, 16, 20)
    hpBg.Transparency = 0.85
    hpBg.Visible = false

    local hpFill = Drawing.new("Square")
    hpFill.Filled = true
    hpFill.Color = Color3.fromRGB(80, 235, 115)
    hpFill.Transparency = 0.95
    hpFill.Visible = false

    local nameTxt = Drawing.new("Text")
    nameTxt.Center = true
    nameTxt.Outline = true
    nameTxt.OutlineColor = Color3.new(0, 0, 0)
    nameTxt.Font = TEXT_FONT
    nameTxt.Transparency = 1
    nameTxt.Visible = false

    local subTxt = Drawing.new("Text")
    subTxt.Center = true
    subTxt.Outline = true
    subTxt.OutlineColor = Color3.new(0, 0, 0)
    subTxt.Font = TEXT_FONT
    subTxt.Transparency = 0.95
    subTxt.Visible = false

    slot = {
        dot = dot,
        box = box,
        hpBg = hpBg,
        hpFill = hpFill,
        name = nameTxt,
        sub = subTxt,
    }
    State.DrawingSlots[idx] = slot
    return slot
end

local function EnsureTracer(idx)
    local line = State.TracerLines[idx]
    if line then return line end
    line = Drawing.new("Line")
    line.Thickness = 1.5
    line.Transparency = 0.8
    line.Visible = false
    State.TracerLines[idx] = line
    return line
end

local function SyncHighlights(targets)
    if not IsESPEffectivelyActive() or not Config.ShowHighlights then
        if next(State.HighlightMap) ~= nil then
            ClearHighlights()
        end
        return
    end

    local cands = {}
    for _, t in ipairs(targets) do
        if t.inst and t.inst.Parent and t.inst:IsDescendantOf(Workspace) then
            cands[#cands + 1] = t
        end
    end
    table.sort(cands, function(a, b)
        local pa = (a.prio or 3) * 10000 + (a.dist or 99999)
        local pb = (b.prio or 3) * 10000 + (b.dist or 99999)
        return pa < pb
    end)

    local keep = {}
    for i = 1, math.min(#cands, MAX_HIGHLIGHTS) do
        local c = cands[i]
        keep[c.inst] = c.color
    end

    for inst, hl in pairs(State.HighlightMap) do
        if not keep[inst] or not inst.Parent or not hl.Parent then
            if hl then pcall(hl.Destroy, hl) end
            State.HighlightMap[inst] = nil
        end
    end

    local folder = EnsureHighlightFolder()
    for inst, col in pairs(keep) do
        local hl = State.HighlightMap[inst]
        if hl and hl.Parent then
            if hl.FillColor ~= col then hl.FillColor = col end
            if hl.OutlineColor ~= col then hl.OutlineColor = col end
        else
            local okH, newHl = pcall(function()
                local h = Instance.new("Highlight")
                h.Name = "PolarGlobalESP"
                h.FillColor = col
                h.OutlineColor = col
                h.FillTransparency = 0.62
                h.OutlineTransparency = 0.05
                h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                h.Adornee = inst
                h.Parent = folder
                return h
            end)
            if okH and newHl then
                State.HighlightMap[inst] = newHl
            end
        end
    end
end

local function SyncFallbackBillboards(_targets)
    -- Mantenido como hook de sincronizacion: limpia pools no usados al cambiar entre HUD 2D Roblox y Drawing
    local useScreenHUD = (not HAS_DRAWING) or (Config.UseRobloxBillboards == true)
    if not IsESPEffectivelyActive() then
        HideScreenPools()
        HideDrawingPools()
        return
    end
    if useScreenHUD then
        HideDrawingPools()
    else
        HideScreenPools()
    end
end

local function RenderScreenHUDFrame(cam, targets)
    local count = #targets
    local vs = cam.ViewportSize
    local baseTxtSize = math.floor((Config.TextSize or 14) + 0.5)
    local subTxtSize = math.max(10, baseTxtSize - 2)
    local tracerIdx = 0
    local wantTracers = (Config.ShowTracers == true)
    local hrp = GetLocalRoot()
    local refPos = hrp and hrp.Position or cam.CFrame.Position

    for i = 1, count do
        local t = targets[i]
        local slot = EnsureScreenSlot(i)
        local worldPos = t.pos
        local alive = true

        if t.dynamic and t.inst then
            if not t.inst.Parent then
                alive = false
            else
                if t.part and t.part.Parent then
                    worldPos = t.part.Position
                else
                    local p = GetEntityPosAndPart(t.inst)
                    if p then worldPos = p else alive = false end
                end
                if alive and t.hum and t.hum:IsA("Humanoid") then
                    if t.hum.Health <= 0 then
                        alive = false
                    elseif t.hum.MaxHealth > 0 then
                        t.hpRatio = math.clamp(t.hum.Health / t.hum.MaxHealth, 0, 1)
                    end
                end
            end
        end

        if not alive or not worldPos then
            if slot.dot.Visible then slot.dot.Visible = false end
            if slot.name.Visible then slot.name.Visible = false end
            if slot.sub.Visible then slot.sub.Visible = false end
            if slot.box.Visible then slot.box.Visible = false end
            if slot.hpBg.Visible then slot.hpBg.Visible = false end
            if slot.hpFill.Visible then slot.hpFill.Visible = false end
        else
            local vp, onScreen = cam:WorldToViewportPoint(worldPos)
            local vx, vy, vz = vp.X, vp.Y, vp.Z
            local inFront = (vz > 0)
            local inBounds = inFront and onScreen
                and vx >= -120 and vx <= (vs.X + 120)
                and vy >= -80 and vy <= (vs.Y + 80)

            if inBounds then
                local dist = (worldPos - refPos).Magnitude
                local isClose = dist < 450

                if not t.showBox then
                    local sz = isClose and 8 or 6
                    slot.dot.Position = UDim2.fromOffset(vx, vy)
                    slot.dot.Size = UDim2.fromOffset(sz, sz)
                    slot.dot.BackgroundColor3 = t.color
                    if not slot.dot.Visible then slot.dot.Visible = true end
                elseif slot.dot.Visible then
                    slot.dot.Visible = false
                end

                if t.showBox and vz > 2 then
                    local h = math.clamp(2200 / math.max(vz, 6), 14, 150)
                    local w = h * 0.62
                    local bx = vx - w * 0.5
                    local by = vy - h * 0.5
                    slot.box.Position = UDim2.fromOffset(bx, by)
                    slot.box.Size = UDim2.fromOffset(w, h)
                    slot.boxStroke.Color = t.color
                    if not slot.box.Visible then slot.box.Visible = true end

                    if t.showHP and t.hpRatio then
                        local hpW = 4
                        local hpH = math.max(2, h * t.hpRatio)
                        slot.hpBg.Position = UDim2.fromOffset(bx - 6, by)
                        slot.hpBg.Size = UDim2.fromOffset(hpW, h)
                        if not slot.hpBg.Visible then slot.hpBg.Visible = true end

                        slot.hpFill.Position = UDim2.fromOffset(bx - 6, by + (h - hpH))
                        slot.hpFill.Size = UDim2.fromOffset(hpW, hpH)
                        slot.hpFill.BackgroundColor3 = Color3.fromRGB(255, 65, 65):Lerp(Color3.fromRGB(70, 240, 115), t.hpRatio)
                        if not slot.hpFill.Visible then slot.hpFill.Visible = true end
                    else
                        if slot.hpBg.Visible then slot.hpBg.Visible = false end
                        if slot.hpFill.Visible then slot.hpFill.Visible = false end
                    end

                    slot.name.Position = UDim2.fromOffset(vx, by - 2)
                    slot.sub.Position = UDim2.fromOffset(vx, by + h + 2)
                else
                    if slot.box.Visible then slot.box.Visible = false end
                    if slot.hpBg.Visible then slot.hpBg.Visible = false end
                    if slot.hpFill.Visible then slot.hpFill.Visible = false end
                    slot.name.Position = UDim2.fromOffset(vx, vy - 6)
                    slot.sub.Position = UDim2.fromOffset(vx, vy + 6)
                end

                if slot.name.TextSize ~= baseTxtSize then slot.name.TextSize = baseTxtSize end
                if slot.name.TextColor3 ~= t.color then slot.name.TextColor3 = t.color end
                if slot.name.Text ~= t.label then slot.name.Text = t.label end
                if not slot.name.Visible then slot.name.Visible = true end

                if t.subLabel and t.subLabel ~= "" then
                    if slot.sub.TextSize ~= subTxtSize then slot.sub.TextSize = subTxtSize end
                    if slot.sub.Text ~= t.subLabel then slot.sub.Text = t.subLabel end
                    if not slot.sub.Visible then slot.sub.Visible = true end
                elseif slot.sub.Visible then
                    slot.sub.Visible = false
                end
            else
                if slot.dot.Visible then slot.dot.Visible = false end
                if slot.name.Visible then slot.name.Visible = false end
                if slot.sub.Visible then slot.sub.Visible = false end
                if slot.box.Visible then slot.box.Visible = false end
                if slot.hpBg.Visible then slot.hpBg.Visible = false end
                if slot.hpFill.Visible then slot.hpFill.Visible = false end
            end

            if wantTracers and t.tracer and tracerIdx < MAX_TRACERS then
                tracerIdx = tracerIdx + 1
                local line = EnsureScreenTracer(tracerIdx)
                local tx, ty = vx, vy
                if not inFront then
                    tx = vs.X - tx
                    ty = vs.Y - ty
                end
                tx = math.clamp(tx, 10, math.max(10, vs.X - 10))
                ty = math.clamp(ty, 10, math.max(10, vs.Y - 10))
                local fx, fy = vs.X * 0.5, vs.Y - 24
                local dx, dy = tx - fx, ty - fy
                local len = math.sqrt(dx * dx + dy * dy)
                line.Position = UDim2.fromOffset((fx + tx) * 0.5, (fy + ty) * 0.5)
                line.Size = UDim2.fromOffset(math.max(1, len), 1.6)
                line.Rotation = math.deg(math.atan2(dy, dx))
                line.BackgroundColor3 = t.color
                if not line.Visible then line.Visible = true end
            end
        end
    end

    for i = count + 1, #State.ScreenSlots do
        local s = State.ScreenSlots[i]
        if s.dot and s.dot.Visible then s.dot.Visible = false end
        if s.name and s.name.Visible then s.name.Visible = false end
        if s.sub and s.sub.Visible then s.sub.Visible = false end
        if s.box and s.box.Visible then s.box.Visible = false end
        if s.hpBg and s.hpBg.Visible then s.hpBg.Visible = false end
        if s.hpFill and s.hpFill.Visible then s.hpFill.Visible = false end
    end
    for i = tracerIdx + 1, #State.ScreenTracers do
        local line = State.ScreenTracers[i]
        if line and line.Visible then line.Visible = false end
    end
end

local function RenderESPFrame()
    if not IsAlive() or not State.Running or not IsESPEffectivelyActive() then
        if #State.DrawingSlots > 0 or #State.TracerLines > 0 then
            HideDrawingPools()
        end
        if #State.ScreenSlots > 0 or #State.ScreenTracers > 0 then
            HideScreenPools()
        end
        return
    end

    local cam = Workspace.CurrentCamera
    if not cam then
        HideDrawingPools()
        HideScreenPools()
        return
    end

    local useScreenHUD = (not HAS_DRAWING) or (Config.UseRobloxBillboards == true)
    if useScreenHUD then
        if #State.DrawingSlots > 0 or #State.TracerLines > 0 then
            HideDrawingPools()
        end
        RenderScreenHUDFrame(cam, State.Targets)
        return
    end

    if #State.ScreenSlots > 0 or #State.ScreenTracers > 0 then
        HideScreenPools()
    end

    local targets = State.Targets
    local count = #targets
    local vs = cam.ViewportSize
    local dpi = GetDPIScale()
    local baseTxtSize = math.floor((Config.TextSize or 13) * dpi + 0.5)
    local subTxtSize = math.max(10, baseTxtSize - 2)
    local tracerIdx = 0
    local wantTracers = (Config.ShowTracers == true)
    local hrp = GetLocalRoot()
    local refPos = hrp and hrp.Position or cam.CFrame.Position

    for i = 1, count do
        local t = targets[i]
        local slot = EnsureSlot(i)
        local worldPos = t.pos
        local alive = true

        if t.dynamic and t.inst then
            if not t.inst.Parent then
                alive = false
            else
                if t.part and t.part.Parent then
                    worldPos = t.part.Position
                else
                    local p = GetEntityPosAndPart(t.inst)
                    if p then worldPos = p else alive = false end
                end
                if alive and t.hum and t.hum:IsA("Humanoid") then
                    if t.hum.Health <= 0 then
                        alive = false
                    elseif t.hum.MaxHealth > 0 then
                        t.hpRatio = math.clamp(t.hum.Health / t.hum.MaxHealth, 0, 1)
                    end
                end
            end
        end

        if not alive or not worldPos then
            slot.dot.Visible = false
            slot.name.Visible = false
            slot.sub.Visible = false
            slot.box.Visible = false
            slot.hpBg.Visible = false
            slot.hpFill.Visible = false
        else
            local vx, vy, vz, onScreen = ProjectWorldPoint(cam, worldPos)
            local inBounds = onScreen
                and vx >= -80 and vx <= (vs.X + 80)
                and vy >= -60 and vy <= (vs.Y + 60)

            if inBounds then
                local dist = (worldPos - refPos).Magnitude
                local isClose = dist < 450

                slot.dot.Position = Vector2.new(vx, vy)
                slot.dot.Radius = isClose and 4.5 or 3.2
                slot.dot.Color = t.color
                slot.dot.Visible = not t.showBox

                if t.showBox and vz > 2 then
                    local h = math.clamp(2200 / math.max(vz, 6), 14, 150) * dpi
                    local w = h * 0.62
                    local bx = vx - w * 0.5
                    local by = vy - h * 0.5
                    slot.box.Position = Vector2.new(bx, by)
                    slot.box.Size = Vector2.new(w, h)
                    slot.box.Color = t.color
                    slot.box.Visible = true

                    if t.showHP and t.hpRatio then
                        local hpW = 4
                        local hpH = math.max(2, h * t.hpRatio)
                        slot.hpBg.Position = Vector2.new(bx - 6, by)
                        slot.hpBg.Size = Vector2.new(hpW, h)
                        slot.hpBg.Visible = true

                        slot.hpFill.Position = Vector2.new(bx - 6, by + (h - hpH))
                        slot.hpFill.Size = Vector2.new(hpW, hpH)
                        slot.hpFill.Color = Color3.fromRGB(255, 65, 65):Lerp(Color3.fromRGB(70, 240, 115), t.hpRatio)
                        slot.hpFill.Visible = true
                    else
                        slot.hpBg.Visible = false
                        slot.hpFill.Visible = false
                    end

                    slot.name.Position = Vector2.new(vx, by - baseTxtSize - 3)
                    slot.sub.Position = Vector2.new(vx, by + h + 2)
                else
                    slot.box.Visible = false
                    slot.hpBg.Visible = false
                    slot.hpFill.Visible = false
                    slot.name.Position = Vector2.new(vx, vy - baseTxtSize - 6)
                    slot.sub.Position = Vector2.new(vx, vy + 6)
                end

                slot.name.Size = baseTxtSize
                slot.name.Color = t.color
                slot.name.Text = t.label
                slot.name.Visible = true

                if t.subLabel and t.subLabel ~= "" then
                    slot.sub.Size = subTxtSize
                    slot.sub.Color = Color3.fromRGB(235, 240, 250)
                    slot.sub.Text = t.subLabel
                    slot.sub.Visible = true
                else
                    slot.sub.Visible = false
                end
            else
                slot.dot.Visible = false
                slot.name.Visible = false
                slot.sub.Visible = false
                slot.box.Visible = false
                slot.hpBg.Visible = false
                slot.hpFill.Visible = false
            end

            if wantTracers and t.tracer and tracerIdx < MAX_TRACERS then
                tracerIdx = tracerIdx + 1
                local line = EnsureTracer(tracerIdx)
                local tx, ty = vx, vy
                if not onScreen then
                    tx = vs.X - tx
                    ty = vs.Y - ty
                end
                tx = math.clamp(tx, 10, math.max(10, vs.X - 10))
                ty = math.clamp(ty, 10, math.max(10, vs.Y - 10))
                line.From = Vector2.new(vs.X * 0.5, vs.Y - 30)
                line.To = Vector2.new(tx, ty)
                line.Color = t.color
                line.Visible = true
            end
        end
    end

    for i = count + 1, #State.DrawingSlots do
        local s = State.DrawingSlots[i]
        if s.dot.Visible then s.dot.Visible = false end
        if s.name.Visible then s.name.Visible = false end
        if s.sub.Visible then s.sub.Visible = false end
        if s.box.Visible then s.box.Visible = false end
        if s.hpBg.Visible then s.hpBg.Visible = false end
        if s.hpFill.Visible then s.hpFill.Visible = false end
    end
    for i = tracerIdx + 1, #State.TracerLines do
        local line = State.TracerLines[i]
        if line.Visible then line.Visible = false end
    end
end

-- ==============================================================================
-- 9. API PUBLICA GLOBAL (Polar.ESP)
-- ==============================================================================
local GlobalESP = {}
GlobalESP.Config = Config
GlobalESP.State = State
GlobalESP.Colors = COLORS

function GlobalESP.Refresh()
    if not IsESPEffectivelyActive() then
        ClearAllVisuals()
        return {}
    end
    local targets = CollectAllTargets()
    SyncHighlights(targets)
    SyncFallbackBillboards(targets)
    return targets
end

function GlobalESP:SetEnabled(enabled)
    Config.Enabled = (enabled == true)
    ENV.ESPEnabled = Config.Enabled
    if not IsESPEffectivelyActive() then
        ClearAllVisuals()
    else
        GlobalESP.Refresh()
    end
end

function GlobalESP:SetLayerEnabled(layerKey, enabled)
    local val = (enabled == true)
    if Config[layerKey] ~= nil then
        Config[layerKey] = val
    elseif State.CustomLayers[layerKey] then
        State.CustomLayers[layerKey].enabled = val
    end
    if UI.BatchUpdating then return end
    -- Si el usuario enciende cualquier capa individual estando el maestro apagado, despertar el maestro automaticamente
    if val and not Config.Enabled then
        Config.Enabled = true
        ENV.ESPEnabled = true
        if UI.ToggleMaster and type(UI.ToggleMaster.Set) == "function" and not UI.SyncingMaster then
            UI.SyncingMaster = true
            pcall(UI.ToggleMaster.Set, UI.ToggleMaster, true)
            UI.SyncingMaster = false
        end
    end
    if IsESPEffectivelyActive() then
        GlobalESP.Refresh()
    else
        ClearAllVisuals()
    end
end

-- Registra una capa dinamica externa en el ESP Global
-- providerFn(refPos, maxDist) -> { { key, inst, pos, label, subLabel, color, hpRatio, box, tracer, prio } }
function GlobalESP:RegisterLayer(id, providerFn, opts)
    if type(id) ~= "string" or type(providerFn) ~= "function" then return false end
    opts = opts or {}
    State.CustomLayers[id] = {
        id = id,
        enabled = opts.enabled ~= false,
        provider = providerFn,
        opts = opts,
    }
    if Config.Enabled then GlobalESP.Refresh() end
    return true
end

function GlobalESP:UnregisterLayer(id)
    State.CustomLayers[id] = nil
    if Config.Enabled then GlobalESP.Refresh() end
end

function GlobalESP:SetTarget(key, targetData)
    if type(key) ~= "string" or type(targetData) ~= "table" then return end
    targetData.key = key
    State.CustomTargets[key] = targetData
end

function GlobalESP:RemoveTarget(key)
    State.CustomTargets[key] = nil
end

function GlobalESP:ClearCustomTargets(prefix)
    if not prefix then
        table.clear(State.CustomTargets)
    else
        for k in pairs(State.CustomTargets) do
            if string.sub(k, 1, #prefix) == prefix then
                State.CustomTargets[k] = nil
            end
        end
    end
end

function GlobalESP:GetNearestIslands(count)
    ComputeNearestIslands((GetLocalRoot() or { Position = Vector3.zero }).Position)
    local hrp = GetLocalRoot()
    local refPos = hrp and hrp.Position
    local arr = {}
    for _, isl in ipairs(State.CachedIslands) do
        arr[#arr + 1] = {
            name = isl.name,
            pos = isl.pos,
            dist = refPos and (isl.pos - refPos).Magnitude or 0,
        }
    end
    table.sort(arr, function(a, b) return a.dist < b.dist end)
    local out, seen = {}, {}
    for i = 1, #arr do
        if not seen[arr[i].name] then
            seen[arr[i].name] = true
            out[#out + 1] = arr[i]
            if #out >= (count or 6) then break end
        end
    end
    return out
end

function GlobalESP:GetStats()
    return State.Stats
end

function GlobalESP.GetPlayerVisualInfo(plr)
    return GetPlayerVisualInfo(plr)
end

function GlobalESP.ResolveBoatInfo(boat)
    return ResolveBoatInfo(boat)
end

-- ==============================================================================
-- 10. UI EN LA PESTAÑA STATS (REMPLAZA EL VIEJO TOGGLE "Player & Mob ESP")
-- ==============================================================================
local function UpdateStatsParagraph()
    if not UI.ParaRadar then return end
    local s = State.Stats
    local islands3, islands6 = 0, 0
    for _ in pairs(State.Nearest3Names) do islands3 = islands3 + 1 end
    for _ in pairs(State.Nearest6Names) do islands6 = islands6 + 1 end
    local statusTxt = "SIN CAPAS ACTIVAS"
    if not Config.Enabled then
        statusTxt = "PAUSADO (Maestro OFF)"
    elseif IsAnyLayerEnabled() then
        statusTxt = "ACTIVO"
    end
    local text = string.format(
        "Estado: %s | Activos: %d | Rango: %dm\nJugadores: %d | Bosses: %d | Raid Boss: %d | Barcos: %d\nMobs (%d islas): %d | NPCs (%d islas): %d | Frutas: %d | V2: %d | Bayas: %d",
        statusTxt,
        s.total or 0,
        math.floor(Config.MaxDistance or 20000),
        s.players or 0,
        s.bosses or 0,
        s.raidBosses or 0,
        s.boats or 0,
        islands3,
        s.mobs or 0,
        islands6,
        s.npcs or 0,
        s.fruits or 0,
        s.instinct or 0,
        s.berries or 0
    )
    if type(UI.ParaRadar.Set) == "function" then
        pcall(UI.ParaRadar.Set, UI.ParaRadar, text)
    elseif type(UI.ParaRadar.SetDesc) == "function" then
        pcall(UI.ParaRadar.SetDesc, UI.ParaRadar, text)
    end
end

local function DestroyOldESPSections(TabStats)
    if Polar and Polar.Registry then
        if type(Polar.Registry.Controls) == "table" then
            for k in pairs(Polar.Registry.Controls) do
                if k == "ESPEnabled" or string.sub(k, 1, 10) == "Polar.ESP." then
                    Polar.Registry.Controls[k] = nil
                end
            end
        end
        if type(Polar.Registry.Bindings) == "table" then
            for k in pairs(Polar.Registry.Bindings) do
                if k == "ESPEnabled" or string.sub(k, 1, 10) == "Polar.ESP." then
                    Polar.Registry.Bindings[k] = nil
                end
            end
        end
    end
    if not TabStats then return end
    for _, col in ipairs({ TabStats.Col1, TabStats.Col2 }) do
        if col and typeof(col) == "Instance" then
            for _, ch in ipairs(col:GetChildren()) do
                if string.sub(ch.Name, 1, 18) == "Section_ESP Global"
                    or ch.Name == "Section_Player Enhancements"
                then
                    pcall(ch.Destroy, ch)
                    if type(TabStats.SectionCount) == "number" and TabStats.SectionCount > 0 then
                        TabStats.SectionCount = TabStats.SectionCount - 1
                    end
                end
            end
        end
    end
end

local function BindOrAddToggle(section, cfg, registryKey)
    if Polar and Polar.Registry and type(Polar.Registry.BindToggle) == "function" and registryKey then
        return Polar.Registry:BindToggle(section, cfg, registryKey)
    end
    return section:AddToggle(cfg)
end

local function BindOrAddSlider(section, cfg, registryKey)
    if Polar and Polar.Registry and type(Polar.Registry.BindSlider) == "function" and registryKey then
        return Polar.Registry:BindSlider(section, cfg, registryKey)
    end
    return section:AddSlider(cfg)
end

local function BuildStatsUI()
    local TabStats = Polar.TabStats or ENV.PolarTabStats
    if not TabStats or type(TabStats.AddSection) ~= "function" then
        return
    end

    DestroyOldESPSections(TabStats)

    -- Seccion Principal
    local SecMain = TabStats:AddSection("ESP Global - Radar y Principales")
    UI.ParaRadar = SecMain:AddParagraph({ Title = "Radar ESP Global", Text = "Activa cualquier capa ESP abajo" })
    UI.CategoryToggles = {}

    UI.ToggleMaster = BindOrAddToggle(SecMain, {
        Name = "ESP Global (Maestro)",
        Default = Config.Enabled,
        Callback = function(v)
            if UI.SyncingMaster then return end
            GlobalESP:SetEnabled(v)
            UpdateStatsParagraph()
        end,
    }, "ESPEnabled")

    SecMain:AddButton({
        Name = "Activar ESPs Principales",
        Callback = function()
            local preset = { "Players", "Bosses", "RaidBosses", "Boats", "Mobs", "NPCs", "Islands", "Fruits", "InstinctFruits", "Specials" }
            UI.BatchUpdating = true
            Config.Enabled = true
            ENV.ESPEnabled = true
            if UI.ToggleMaster and type(UI.ToggleMaster.Set) == "function" then
                UI.SyncingMaster = true
                pcall(UI.ToggleMaster.Set, UI.ToggleMaster, true)
                UI.SyncingMaster = false
            end
            for _, k in ipairs(preset) do
                Config[k] = true
                local ctrl = UI.CategoryToggles[k]
                if ctrl and type(ctrl.Set) == "function" then
                    pcall(ctrl.Set, ctrl, true)
                end
            end
            UI.BatchUpdating = false
            GlobalESP.Refresh()
            UpdateStatsParagraph()
        end,
    })

    SecMain:AddButton({
        Name = "Apagar Todo el ESP",
        Callback = function()
            UI.BatchUpdating = true
            for _, k in ipairs(CATEGORY_KEYS) do
                Config[k] = false
                local ctrl = UI.CategoryToggles[k]
                if ctrl and type(ctrl.Set) == "function" then
                    pcall(ctrl.Set, ctrl, false)
                end
            end
            UI.BatchUpdating = false
            ClearAllVisuals()
            UpdateStatsParagraph()
        end,
    })

    UI.CategoryToggles.Players = BindOrAddToggle(SecMain, {
        Name = "ESP Jugadores",
        Default = Config.Players,
        Callback = function(v) GlobalESP:SetLayerEnabled("Players", v); UpdateStatsParagraph() end,
    }, "Polar.ESP.Players")
    UI.CategoryToggles.Bosses = BindOrAddToggle(SecMain, {
        Name = "ESP Bosses Spawn",
        Default = Config.Bosses,
        Callback = function(v) GlobalESP:SetLayerEnabled("Bosses", v); UpdateStatsParagraph() end,
    }, "Polar.ESP.Bosses")
    UI.CategoryToggles.RaidBosses = BindOrAddToggle(SecMain, {
        Name = "ESP Raid Bosses",
        Default = Config.RaidBosses,
        Callback = function(v) GlobalESP:SetLayerEnabled("RaidBosses", v); UpdateStatsParagraph() end,
    }, "Polar.ESP.RaidBosses")
    UI.CategoryToggles.Boats = BindOrAddToggle(SecMain, {
        Name = "ESP Barcos",
        Default = Config.Boats,
        Callback = function(v) GlobalESP:SetLayerEnabled("Boats", v); UpdateStatsParagraph() end,
    }, "Polar.ESP.Boats")

    -- Seccion Mundo, Islas, Mobs (3) y NPCs (6)
    local SecWorld = TabStats:AddSection("ESP Global - Mundo, Mobs y Frutas")
    UI.CategoryToggles.Mobs = BindOrAddToggle(SecWorld, {
        Name = "ESP Mobs (3 Islas)",
        Default = Config.Mobs,
        Callback = function(v) GlobalESP:SetLayerEnabled("Mobs", v); UpdateStatsParagraph() end,
    }, "Polar.ESP.Mobs")
    UI.CategoryToggles.NPCs = BindOrAddToggle(SecWorld, {
        Name = "ESP NPCs (6 Islas)",
        Default = Config.NPCs,
        Callback = function(v) GlobalESP:SetLayerEnabled("NPCs", v); UpdateStatsParagraph() end,
    }, "Polar.ESP.NPCs")
    UI.CategoryToggles.Islands = BindOrAddToggle(SecWorld, {
        Name = "ESP Islas",
        Default = Config.Islands,
        Callback = function(v) GlobalESP:SetLayerEnabled("Islands", v); UpdateStatsParagraph() end,
    }, "Polar.ESP.Islands")
    UI.CategoryToggles.Fruits = BindOrAddToggle(SecWorld, {
        Name = "ESP Frutas",
        Default = Config.Fruits,
        Callback = function(v) GlobalESP:SetLayerEnabled("Fruits", v); UpdateStatsParagraph() end,
    }, "Polar.ESP.Fruits")
    UI.CategoryToggles.InstinctFruits = BindOrAddToggle(SecWorld, {
        Name = "ESP Frutas V2",
        Default = Config.InstinctFruits,
        Callback = function(v) GlobalESP:SetLayerEnabled("InstinctFruits", v); UpdateStatsParagraph() end,
    }, "Polar.ESP.InstinctFruits")
    UI.CategoryToggles.Chests = BindOrAddToggle(SecWorld, {
        Name = "ESP Cofres",
        Default = Config.Chests,
        Callback = function(v) GlobalESP:SetLayerEnabled("Chests", v); UpdateStatsParagraph() end,
    }, "Polar.ESP.Chests")
    UI.CategoryToggles.Specials = BindOrAddToggle(SecWorld, {
        Name = "ESP Raros / Mirage",
        Default = Config.Specials,
        Callback = function(v) GlobalESP:SetLayerEnabled("Specials", v); UpdateStatsParagraph() end,
    }, "Polar.ESP.Specials")
    UI.CategoryToggles.Berries = BindOrAddToggle(SecWorld, {
        Name = "ESP Bayas",
        Default = Config.Berries,
        Callback = function(v) GlobalESP:SetLayerEnabled("Berries", v); UpdateStatsParagraph() end,
    }, "Polar.ESP.Berries")

    -- Seccion Visual y Filtros
    local SecVis = TabStats:AddSection("ESP Global - Visual y Filtros")
    BindOrAddToggle(SecVis, {
        Name = "Cajas 2D",
        Default = Config.ShowBoxes2D,
        Callback = function(v) Config.ShowBoxes2D = v; if IsESPEffectivelyActive() then GlobalESP.Refresh() end end,
    }, "Polar.ESP.ShowBoxes2D")
    BindOrAddToggle(SecVis, {
        Name = "Barras HP",
        Default = Config.ShowHealthBars,
        Callback = function(v) Config.ShowHealthBars = v; if IsESPEffectivelyActive() then GlobalESP.Refresh() end end,
    }, "Polar.ESP.ShowHealthBars")
    BindOrAddToggle(SecVis, {
        Name = "Highlights 3D",
        Default = Config.ShowHighlights,
        Callback = function(v) Config.ShowHighlights = v; if IsESPEffectivelyActive() then GlobalESP.Refresh() else ClearHighlights() end end,
    }, "Polar.ESP.ShowHighlights")
    BindOrAddToggle(SecVis, {
        Name = "Trazadores",
        Default = Config.ShowTracers,
        Callback = function(v) Config.ShowTracers = v; if IsESPEffectivelyActive() then GlobalESP.Refresh() end end,
    }, "Polar.ESP.ShowTracers")
    BindOrAddToggle(SecVis, {
        Name = "HUD 2D Sin Limite",
        Default = Config.UseRobloxBillboards,
        Callback = function(v)
            Config.UseRobloxBillboards = v
            HideDrawingPools()
            HideScreenPools()
            if IsESPEffectivelyActive() then GlobalESP.Refresh() end
        end,
    }, "Polar.ESP.UseRobloxBillboards")
    BindOrAddToggle(SecVis, {
        Name = "Timers Boss Respawn",
        Default = Config.ShowBossTimers,
        Callback = function(v) Config.ShowBossTimers = v; if Config.Enabled then GlobalESP.Refresh() end end,
    }, "Polar.ESP.ShowBossTimers")
    BindOrAddToggle(SecVis, {
        Name = "Instinct V2 Cooldown",
        Default = Config.ShowInactiveInstinct,
        Callback = function(v) Config.ShowInactiveInstinct = v; if Config.Enabled then GlobalESP.Refresh() end end,
    }, "Polar.ESP.ShowInactiveInstinct")
    BindOrAddToggle(SecVis, {
        Name = "Marines = Aliados",
        Default = Config.TreatMarineTeamAsAlly,
        Callback = function(v) Config.TreatMarineTeamAsAlly = v; if Config.Enabled then GlobalESP.Refresh() end end,
    }, "Polar.ESP.TreatMarineTeamAsAlly")
    BindOrAddSlider(SecVis, {
        Name = "Max Distance ESP",
        Min = 1000,
        Max = 35000,
        Default = Config.MaxDistance,
        Increment = 500,
        Callback = function(v) Config.MaxDistance = v; if Config.Enabled then GlobalESP.Refresh() end end,
    }, "Polar.ESP.MaxDistance")
    BindOrAddSlider(SecVis, {
        Name = "Tamano Texto ESP",
        Min = 11,
        Max = 18,
        Default = Config.TextSize,
        Increment = 1,
        Callback = function(v) Config.TextSize = v end,
    }, "Polar.ESP.TextSize")

    State.UISections = { SecMain, SecWorld, SecVis }
    UpdateStatsParagraph()
end

-- ==============================================================================
-- 11. CONEXIONES, BUCLE DE ACTUALIZACION Y TEARDOWN SEGURO
-- ==============================================================================
local function SetupConnections()
    -- RadarNotify para capturar frutas spawneadas a larga distancia antes de streaming
    local remotes = ReplicatedStorage:FindFirstChild("Remotes")
    local radar = remotes and remotes:FindFirstChild("RadarNotify")
    if radar and radar:IsA("RemoteEvent") then
        local rConn = radar.OnClientEvent:Connect(function(cmd, pos)
            if not IsAlive() then return end
            if cmd == "Spawned" and typeof(pos) == "Vector3" then
                State.RadarFruitPos = pos
                State.RadarFruitAt = os.clock()
            elseif cmd == "Despawned" then
                State.RadarFruitPos = nil
            end
        end)
        table.insert(State.Connections, rConn)
    end

    if RunService and RunService.RenderStepped then
        local renderConn = RunService.RenderStepped:Connect(function()
            if not IsAlive() or not State.Running then return end
            RenderESPFrame()
        end)
        table.insert(State.Connections, renderConn)
    end
end

ENV._PolarGlobalESPCleanup = function()
    State.Running = false
    for _, c in ipairs(State.Connections) do
        pcall(function() c:Disconnect() end)
    end
    table.clear(State.Connections)
    ClearAllVisuals()
end

-- Bridge de compatibilidad con core.lua
ENV.UpdateESPState = function()
    GlobalESP:SetEnabled(ENV.ESPEnabled == true)
    UpdateStatsParagraph()
end

Polar.ESP = GlobalESP
ENV.PolarESP = GlobalESP

BuildStatsUI()
SetupConnections()

if ENV.ESPEnabled == true then
    GlobalESP:SetEnabled(true)
end

task.spawn(function()
    local lastScan, lastUI = 0, 0
    while IsAlive() and State.Running do
        local now = os.clock()
        if IsESPEffectivelyActive() and (now - lastScan >= 0.35) then
            lastScan = now
            pcall(GlobalESP.Refresh)
        end
        if now - lastUI >= 0.6 then
            lastUI = now
            pcall(UpdateStatsParagraph)
        end
        task.wait(0.2)
    end
end)

return GlobalESP
