--[[
    ==============================================================================
    POLAR HUB | UPDATE 31 SEA EVENTS MODULE (polar_sea_events.lua)
    Verified read-only against Blox Fruits Sea 3 (PlaceVersion 478) script index.
    Excludes Christmas/Navidad content.
    Built without live runtime testing; all calls are pcall-guarded and nil-safe.
    ==============================================================================
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")

local LocalPlayer = Players.LocalPlayer
while not LocalPlayer do
    task.wait(0.1)
    LocalPlayer = Players.LocalPlayer
end

-- Session token so re-executing cleanly stops old loops, pads, and hooks
local mySession = (tonumber(getgenv()._PolarSeaEventsSession) or 0) + 1
getgenv()._PolarSeaEventsSession = mySession

-- Cleanup hook from any prior load
if type(getgenv()._PolarSeaEventsCleanup) == "function" then
    pcall(getgenv()._PolarSeaEventsCleanup)
end

local Polar = getgenv().Polar or {}
getgenv().Polar = Polar

local gameRequire: any = require
local SeaEvents: any = {}
Polar.SeaEvents = SeaEvents
getgenv().PolarSeaEvents = SeaEvents

-- ==============================================================================
-- CONSTANTS & CONFIGURATION (Verified against Update 31 modules)
-- ==============================================================================
local BODY_MOVER_CLASSES = {
    BodyVelocity = true,
    BodyPosition = true,
    BodyGyro = true,
    BodyAngularVelocity = true,
    BodyForce = true,
    BodyThrust = true,
    LinearVelocity = true,
    AngularVelocity = true,
    AlignPosition = true,
    AlignOrientation = true,
    VectorForce = true,
    LineForce = true,
    Torque = true,
}

local BOAT_LIST = {
    "PirateGrandBrigade",
    "MarineGrandBrigade",
    "PirateBrigade",
    "MarineBrigade",
    "PirateSloop",
    "MarineSloop",
    "Dinghy",
    "Miracle",
    "The Sentinel",
    "Guardian",
    "Lantern",
    "Beast Hunter",
    "Brig",
}

local BOAT_OPTIONS = {
    "Grand Brigade (Pirate - 4k)",
    "Grand Brigade (Marine - 2k)",
    "Brigade (Pirate - 1k)",
    "Brigade (Marine - 600)",
    "Sloop (Pirate - 300)",
    "Sloop (Marine - 150)",
    "Dinghy (Gratis)",
    "Miracle (FastBoat)",
    "The Sentinel (1k FastBoat)",
    "Guardian (5k)",
    "Lantern (5k)",
    "Beast Hunter (5k)",
    "Galleon / Brig (Crew)",
}

local BOAT_LABEL_TO_ID = {
    ["Grand Brigade (Pirate - 4k)"] = "PirateGrandBrigade",
    ["Grand Brigade (Marine - 2k)"] = "MarineGrandBrigade",
    ["Brigade (Pirate - 1k)"] = "PirateBrigade",
    ["Brigade (Marine - 600)"] = "MarineBrigade",
    ["Sloop (Pirate - 300)"] = "PirateSloop",
    ["Sloop (Marine - 150)"] = "MarineSloop",
    ["Dinghy (Gratis)"] = "Dinghy",
    ["Miracle (FastBoat)"] = "Miracle",
    ["The Sentinel (1k FastBoat)"] = "The Sentinel",
    ["Guardian (5k)"] = "Guardian",
    ["Lantern (5k)"] = "Lantern",
    ["Beast Hunter (5k)"] = "Beast Hunter",
    ["Galleon / Brig (Crew)"] = "Brig",
}

local BOAT_ID_TO_LABEL = {}
for label, id in pairs(BOAT_LABEL_TO_ID) do
    BOAT_ID_TO_LABEL[id] = label
end

local HEADING_MODES = {
    "Auto Danger Zone",
    "Norte (-Z)",
    "Sur (+Z)",
    "Este (+X)",
    "Oeste (-X)",
    "Patrullar Circulo",
}

local WEAPON_LIST = { "Melee", "Sword", "Blox Fruit", "Gun" }

local BOOST_MODES = {
    "Anti-Glide (Optimo)",
    "Vuelo Evasivo (Sentinel)",
    "Continuo (Vuelo/Max)",
    "Ras de Agua (Zero Glide)",
}

local CREW_FILTER_MODES = {
    "Cercania (Todos)",
    "Seleccionados",
    "Aliados (+Marines)",
    "Solo Alianza",
    "Solo Marines",
}

local PASSENGER_RIDE_MODES = {
    "Sentarse (Auto)",
    "De Pie (Barcos Grandes)",
    "Sentarse (Si falla -> De Pie)",
}

local Config = {
    RadarEnabled = true,

    -- Boat & Auto Sail
    SelectedBoat = "PirateGrandBrigade",
    BoatTargetMode = "Auto (Mio / Cercano)",
    SelectedBoatRefKey = nil,
    SelectedBoatDisplay = "Ninguno",
    AutoSitPassengerWhenDriven = true,
    PassengerRideMode = "Sentarse (Auto)",
    CrewEnabled = true,
    CrewFilterMode = "Cercania (Todos)",
    CrewSelectedUserIds = {},
    CrewRespectDriver = true,
    CrewDriverLockSec = 4,
    CrewDriverReleaseSec = 3,
    CrewAllowTakeover = false,
    CrewWaitForMissing = true,
    CrewWaitTimeoutSec = 25,
    CrewConfirmSec = 1.5,
    CrewBrakeOnWait = true,
    CrewDetectRadius = 90,
    CrewManualIgnore = {},
    AutoReboard = false,
    AutoSail = false,
    StopOnIsland = false,
    StopOnKitsune = true,
    StopOnPrehistoric = true,
    StopOnMirage = true,
    StopOnLair = true,
    HeadingMode = "Auto Danger Zone",
    TargetDanger = 5,
    AutoBoost = false,
    BoostMode = "Anti-Glide (Optimo)",
    BoostMaxLift = 14,
    BoostRearmFuel = 0.25,
    CruiseSmoothSteer = true,
    AvoidHazards = true,
    NavAvoidRocks = true,
    NavAvoidIsles = true,
    NavAvoidWaves = true,
    NavAvoidFalls = true,
    NavAvoidShips = true,
    NavAvoidEnemyShips = true,
    NavAvoidTerrorshark = true,
    NavAvoidSeaBeast = true,
    NavAvoidSharksPiranhas = true,
    NavAvoidFishCrew = true,
    NavAvoidKingGravelhead = true,
    NavAvoidLeviathan = true,
    NavFlightDodge = true,
    NavAutoReverse = true,
    Map3DUseAStar = true,
    Map3DCamScan = true,
    NavMargin = 24,
    WalkOnWater = false,
    StableBoatCamera = false,

    -- Sea Combat
    AutoHuntEvents = false,
    AutoCollectGems = false,
    HuntSeaBeast = true,
    HuntTerrorshark = true,
    HuntSharksPiranhas = true,
    HuntFishCrew = true,
    HuntEnemyShips = true,
    HuntKingGravelhead = true,
    HuntLeviathan = false,
    UseSkills = true,
    AutoDodgeTerrorshark = true,
    AutoDodgeTerrorsharkFull = false,
    AutoDodgeSeaBeast = true,
    KillEscortsBeforeTerror = true,
    AutoRetreatTerror = true,
    RetreatStartPct = 0.25,
    RetreatResumePct = 0.70,
    RetreatSkyHeight = 360,
    WeaponType = "Melee",
    HoverHeight = 32,
    EventRange = 1200,
    ReturnToBoat = true,

    -- Cannons
    AutoTurretCannon = false,
    AutoBroadsideVolley = false,
    CannonRange = 750,

    -- Special Islands & Loot
    MirageGearESP = false,
    AutoAzureEmbers = false,
    AutoPrehistoricDefend = false,
    AutoPrehistoricEggs = false,
    AutoDigTreasure = false,
    AutoChefDrops = false,

    -- Support Subclasses
    AutoRepairBoat = false,
    AutoPerfectClick = false,
    AutoPerfectRelease = true,
    RepairMode = "Auto (Minigame Perfect)",
    RepairTargetMode = "Mi Barco",
    RepairThreshold = 95,
    RepairStopAt = 100,
    RepairPauseSail = true,
    RepairOriginalMaxHP = false,
    AutoRefillPlanks = false,
    AutoEatPlatter = false,

    -- Fishing
    AutoFish = false,
    CastStrength = 95,
    CatchDelay = 1.8,
    AutoSellFish = false,

    -- Intel Radar & Per-Event Notifications (1: Geography & Environment, 2: Instant Spawn Detection)
    IntelEnabled = true,
    IntelNotifyMaster = true,
    IntelNotifyCooldown = 8,

    -- [1] Geography, Danger, Fog Banks, WildSites, Dynamic Hazards & SeaFalls
    IntelDanger = true,
    NotifyDangerLevel = true,
    NotifyDangerBorder = false,
    DangerBorderAlertDist = 400,

    IntelExploring = true,
    NotifyExploring = true,
    NotifyCalmZone = false,

    IntelFogBanks = true,
    NotifyFogEnter = true,
    NotifyFogNear = true,
    FogNearAlertDist = 900,

    IntelWildSites = true,
    NotifyWildSpawn = true,
    NotifyWildHiddenInFog = true,
    NotifyWildNear = true,
    WildNearAlertDist = 1200,

    IntelHazards = true,
    NotifyStorms = true,
    NotifyVortices = true,
    NotifyTwisters = true,
    NotifyRogueWaves = true,
    NotifyBlizzards = true,

    IntelWeather = true,
    NotifyIntensity = false,
    NotifyWind = false,
    NotifyBiome = false,

    IntelSeaFalls = true,
    NotifySeaFalls = true,

    -- [2] Instant Spawn Detection (before 3D render / behind fog)
    IntelImposters = true,
    NotifyImpShark = false,
    NotifyImpTerrorshark = true,
    NotifyImpSeaBeast = true,
    NotifyImpWreck = false,
    NotifyImpMirage = true,
    NotifyImpPrehistoric = true,
    NotifyImpLeviathanGate = true,
    NotifyImpShipwreck = true,
    NotifyImpTreasure = true,
    NotifyImpUnknown = true,

    IntelIslandMasses = true,
    NotifyMassSpawn = true,
    NotifyMassReveal = true,
    NotifyMassStanding = true,
    NotifyMassSink = true,

    IntelLocations = true,
    NotifyLocDungeon = true,
    NotifyLocSpecial = true,

    IntelDungeonRift = true,
    NotifyDungeonRift = true,
    NotifyRiftState = true,

    IntelDemonicPool = true,
    NotifyDemonicPool = true,

    IntelSinkingTag = true,
    NotifySinkingTag = true,

    IntelSeaBosses = true,
    NotifySeaBosses = true,
    NotifySeaBossMode = false,
}

local State: any = {
    OriginalSampleAxes = nil,
    InputHooked = false,
    InputModule = nil,
    SailThrottle = 0,
    SailSteer = 0,
    SailBoost = false,
    PatrolAngle = 0,
    WaterPad = nil,
    ActiveCombat = false,
    FastCombatTarget = nil,
    LastFastCombatAt = 0,
    CombatDodge = {
        ActiveUntil = 0,
        Reason = "Ninguno",
        HeightBoost = 0,
        SideDist = 0,
        SideSign = 1,
        OriginPos = nil,
        WorldOriginConn = nil,
        WatchedAnims = setmetatable({}, { __mode = "k" }),
        SkillIdx = 0,
        LastSkillAt = 0,
        LastBusoAt = 0,
        LockedModel = nil,
        Retreating = false,
        TerrorNearbyAt = 0,
        LastStatus = "Idle",
    },
    ActiveIslandTask = false,
    ActiveRepair = false,
    ManualRepair = false,
    RepairHammerRef = nil,
    RepairNetConn = nil,
    RepairAttrConns = {},
    RepairFreezeReleased = false,
    RepairFrozen = false,
    RepairIsRepairing = false,
    RepairRestartSeq = 0,
    RepairGoalCache = nil,
    OriginalRepairM1Up = nil,
    RepairShipHookRef = nil,
    RepairM1UpHooked = false,
    AutoPerfectConn = nil,
    PendingPerfectSwing = nil,
    LastAutoPerfectSwingStart = 0,
    RepairNoPlankUntil = 0,
    RepairNoProgressSwings = 0,
    RepairReqFails = 0,
    RepairTetherConn = nil,
    RepairLastWarn = 0,
    RepairStats = {
        perfect = 0,
        regular = 0,
        fail = 0,
        lastGrade = "Ninguno",
        lastFill = nil,
        lastTag = "",
        lastPingMs = nil,
        lastErrFill = nil,
        mode = "Idle",
        status = "Inactivo",
        subclass = "?",
        level = nil,
        exp = nil,
        expNext = nil,
        nextMilestone = "?",
        planks = nil,
        hpPerPlank = nil,
        maxHpPerPlank = nil,
        ignoreStun = false,
        lockedHp = 0,
        branches = "N/A",
        targetName = "Ninguno",
        hpText = "0 / 0",
        mgText = "N/A",
    },
    VisitedEmbers = setmetatable({}, { __mode = "k" }),
    VisitedDrops = setmetatable({}, { __mode = "k" }),
    MirageHighlights = {},
    FishingBite = false,
    FishingCurrentFish = nil,
    FishingConn = nil,
    LastFishSell = 0,
    LastRepairTick = 0,
    LastVolleyTick = 0,
    LastTurretTick = 0,
    LastTurretAim = Vector2.new(0, 0),
    LastPlatterTick = 0,
    LastTreasureScan = 0,
    LastAutoBuyTick = 0,
    LastIslandStopScan = 0,
    LastIslandStopAt = 0,
    LastIslandStopReason = nil,
    BuyingBoat = false,
    AutoBuyBlockedBoats = {},
    LastRefitQuote = "Sin consultar",
    LastBoatFuelText = "N/A",
    BoilerLowWarned = false,
    LastBoostReason = "Idle",
    SeatWatcherConn = nil,
    SeatReject = nil,
    SeatCooldownUntil = setmetatable({}, { __mode = "k" }),
    BoatStructCache = setmetatable({}, { __mode = "k" }),
    LastSeatResult = nil,
    CameraShakeSuppressed = false,
    BoatRushSuppressed = false,
    StableCamSavedFOV = nil,
    GemWatcherConn = nil,
    GemDrops = {},
    GemsPickedSession = 0,
    LastGemFlushAt = 0,
    SelectedBoatModel = nil,
    BoatCatalog = {},
    BoatCatalogByLabel = {},
    BoatNameCache = {},
    LastBoatCatalogScan = 0,
    Crew = {
        TrackedBoat = nil,
        DriverHistory = {},
        KnownCrew = {},
        PendingSnapshot = nil,
        WaitingSince = nil,
        MissingNames = {},
        AboardList = {},
        AboardAllList = {},
        AboardUpdatedAt = 0,
        AboardBoat = nil,
        PlayerLabelToUid = {},
        UidToPlayerLabel = {},
        LastPlayerListSig = "",
        Braking = false,
        DriverName = nil,
        DriverHeldSec = 0,
        YieldingToDriver = false,
        YieldReason = nil,
        Status = "Solo",
        LastWaitNotifyAt = 0,
        LastCompleteNotifyAt = 0,
    },
    Nav = {
        HullCache = setmetatable({}, { __mode = "k" }),
        RayParams = nil,
        RayBoat = nil,
        RayChar = nil,
        RayBuiltAt = 0,
        LastSteer = 0,
        CommitSide = 0,
        CommitUntil = 0,
        ReverseUntil = 0,
        ReverseSteer = 1,
        FlightActive = false,
        FlightTargetLift = 0,
        FlightClearTicks = 0,
        StatusText = "Libre",
        DetailText = "",
        LastFreeDist = 0,
        LastGapDist = nil,
        LastThrottle = 0,
        LastMode = "Idle",
        ProgressPos = nil,
        ProgressAt = 0,
        HarborExitDirX = nil,
        HarborExitDirZ = nil,
        HarborExitAt = 0,
        HarborPath = nil,
        HarborPathIdx = 1,
        HarborPathAt = 0,
        HarborPathGoalDist = 0,
        FpBuffer = {},
        ReefBuffer = {},
    },
    SpyStatusText = "Sin consultar",
    Connections = {},
    Intel = {
        Connections = {},
        InstConns = setmetatable({}, { __mode = "k" }),
        ActiveFlags = {
            Imposters = false,
            Masses = false,
            WildSites = false,
            Locations = false,
            DungeonRift = false,
            DemonicPool = false,
            SinkingTag = false,
        },
        Cooldowns = {},
        RecentAlerts = {},
        FogCache = { rev = -1, banks = {} },
        FogState = { insideIndex = nil, nearNotified = {} },
        DangerState = { level = nil, lastLevelAt = 0, borderKey = nil },
        ExploreState = { exploring = nil, calm = nil, totalSec = 0, runSec = 0, byLevel = {}, lastTick = nil },
        HazardSeen = {},
        WeatherState = { intensity = nil, windDeg = nil, windSpd = nil, biome = nil },
        FallsState = { zone = "Safe" },
        ImposterSeen = setmetatable({}, { __mode = "k" }),
        MassSeen = setmetatable({}, { __mode = "k" }),
        WildSeen = {},
        LocSeen = setmetatable({}, { __mode = "k" }),
        RiftSeen = setmetatable({}, { __mode = "k" }),
        PoolSeen = setmetatable({}, { __mode = "k" }),
        SinkSeen = setmetatable({}, { __mode = "k" }),
        BossSeen = {},
        StartedOnce = false,
        GeoSnapshot = {},
        SpawnSnapshot = {},
    },
}

local Cache: any = {
    Modules = {},
    ModuleRetryAt = {},
    Remotes = {},
}

local UI: any = {}
local Crew = {}

-- ==============================================================================
-- UTILITIES (Lazy require, safe remotes, vector math, cleanup)
-- ==============================================================================
local Util = {}

function Util.IsAlive()
    return getgenv()._PolarSeaEventsSession == mySession
end

function Util.Notify(title, desc, duration)
    if Polar and type(Polar.Notify) == "function" then
        Polar.Notify(title, desc, duration or 3)
        return
    end
    pcall(function()
        local ui = getgenv().PolarUI or (Polar and Polar.UI)
        if ui and type(ui.Notify) == "function" then
            ui:Notify({
                Title = title,
                Description = desc,
                Duration = duration or 3,
            })
        end
    end)
end

function Util.SetPara(para, title, text)
    if not para then return end
    pcall(function()
        if type(para.Set) == "function" then
            para:Set({ Title = title, Text = text })
        elseif type(para.SetText) == "function" then
            if type(para.SetTitle) == "function" then para:SetTitle(title) end
            para:SetText(text)
        elseif type(para.SetDesc) == "function" then
            if type(para.SetTitle) == "function" then para:SetTitle(title) end
            para:SetDesc(text)
        end
    end)
end

function Util.SafeRequire(key, getter)
    local cached = Cache.Modules[key]
    if cached ~= nil then
        return cached
    end
    local retryAt = Cache.ModuleRetryAt[key] or 0
    if os.clock() < retryAt then
        return nil
    end
    local ok, mod = pcall(getter)
    if ok and mod ~= nil then
        Cache.Modules[key] = mod
        return mod
    end
    Cache.ModuleRetryAt[key] = os.clock() + 10
    return nil
end

function Util.GetCharacter()
    local char = LocalPlayer.Character
    if not char then return nil, nil, nil end
    local hrp = char:FindFirstChild("HumanoidRootPart")
    local hum = char:FindFirstChildOfClass("Humanoid")
    if not hrp or not hum or hum.Health <= 0 then
        return nil, nil, nil
    end
    return char, hrp, hum
end

function Util.GetNet()
    return Util.SafeRequire("Net", function()
        return gameRequire(ReplicatedStorage.Modules.Net)
    end)
end

function Util.GetCommF()
    local cached = Cache.Remotes.CommF_
    if cached and cached.Parent then
        return cached
    end
    local remotes = ReplicatedStorage:FindFirstChild("Remotes")
    local cf = remotes and remotes:FindFirstChild("CommF_")
    if cf then
        Cache.Remotes.CommF_ = cf
    end
    return cf
end

function Util.InvokeCommF(...)
    local cf = Util.GetCommF()
    if not cf then return false, nil end
    local args = table.pack(...)
    local ok, r1, r2 = pcall(function()
        return cf:InvokeServer(table.unpack(args, 1, args.n))
    end)
    return ok, r1, r2
end

function Util.GetRemoteEvent(name)
    local key = "RE:" .. name
    local cached = Cache.Remotes[key]
    if cached and cached.Parent then return cached end
    local net = Util.GetNet()
    if net and type(net.RemoteEvent) == "function" then
        local ok, ev = pcall(function() return net:RemoteEvent(name) end)
        if ok and ev then
            Cache.Remotes[key] = ev
            return ev
        end
    end
    local netFolder = ReplicatedStorage:FindFirstChild("Modules") and ReplicatedStorage.Modules:FindFirstChild("Net")
    if netFolder then
        local direct = netFolder:FindFirstChild("RE/" .. name)
        if direct then
            Cache.Remotes[key] = direct
            return direct
        end
    end
    local remotes = ReplicatedStorage:FindFirstChild("Remotes")
    local legacy = remotes and remotes:FindFirstChild(name)
    if legacy and legacy:IsA("RemoteEvent") then
        Cache.Remotes[key] = legacy
        return legacy
    end
    return nil
end

function Util.GetRemoteFunction(name)
    local key = "RF:" .. name
    local cached = Cache.Remotes[key]
    if cached and cached.Parent then return cached end
    local net = Util.GetNet()
    if net and type(net.RemoteFunction) == "function" then
        local ok, rf = pcall(function() return net:RemoteFunction(name) end)
        if ok and rf then
            Cache.Remotes[key] = rf
            return rf
        end
    end
    local netFolder = ReplicatedStorage:FindFirstChild("Modules") and ReplicatedStorage.Modules:FindFirstChild("Net")
    if netFolder then
        local direct = netFolder:FindFirstChild("RF/" .. name)
        if direct then
            Cache.Remotes[key] = direct
            return direct
        end
    end
    local remotes = ReplicatedStorage:FindFirstChild("Remotes")
    local legacy = remotes and remotes:FindFirstChild(name)
    if legacy and legacy:IsA("RemoteFunction") then
        Cache.Remotes[key] = legacy
        return legacy
    end
    return nil
end

function Util.GetSeaWaves()
    return Util.SafeRequire("SeaWaves", function()
        return gameRequire(ReplicatedStorage.Modules.World.SeaWaves)
    end)
end

function Util.GetDangerDisplay()
    return Util.SafeRequire("DangerDisplay", function()
        return gameRequire(ReplicatedStorage.Util.DangerDisplay)
    end)
end

function Util.GetWaterLevel()
    local waterMod = Util.SafeRequire("Water", function()
        return gameRequire(ReplicatedStorage.Modules.World.Water)
    end)
    if waterMod and type(waterMod.SEA_LEVEL) == "number" then
        return waterMod.SEA_LEVEL
    end
    local boatCfg = Util.SafeRequire("BoatsConfig", function()
        return gameRequire(ReplicatedStorage.Modules.Boats.Config)
    end)
    if boatCfg and type(boatCfg.SEA_LEVEL) == "number" then
        return boatCfg.SEA_LEVEL
    end
    return -4
end

function Util.GetWaterHeight(x, z)
    local base = Util.GetWaterLevel()
    local sw = Util.GetSeaWaves()
    if sw and type(sw.getHeight) == "function" then
        local ok, h = pcall(sw.getHeight, x, z, workspace:GetServerTimeNow())
        if ok and type(h) == "number" and h == h then
            return base + h
        end
    end
    return base
end

function Util.GetDangerInfo(x, z)
    local sw = Util.GetSeaWaves()
    local dd = Util.GetDangerDisplay()
    if sw and dd and type(sw.getDanger) == "function" and type(dd.read) == "function" then
        local ok, info = pcall(function()
            local raw = sw.getDanger(x, z)
            local cap = dd.SOFT_CAP or 600
            return dd.read(raw * cap)
        end)
        if ok and type(info) == "table" then
            return info
        end
    end
    local attr = LocalPlayer:GetAttribute("DangerLevel")
    local num = tonumber(attr) or 0
    if dd and type(dd.read) == "function" then
        local ok, info = pcall(dd.read, num)
        if ok and type(info) == "table" then
            return info
        end
    end
    return { level = 0, percent = 0, text = "None" }
end

function Util.GetModelPivotPos(inst)
    if not inst or not inst.Parent then return nil end
    if inst:IsA("BasePart") then
        return inst.Position
    end
    if inst:IsA("Model") then
        if inst.PrimaryPart then
            return inst.PrimaryPart.Position
        end
        local ok, piv = pcall(function() return inst:GetPivot().Position end)
        if ok and piv then return piv end
    end
    local bp = inst:FindFirstChildWhichIsA("BasePart", true)
    return bp and bp.Position or nil
end

function Util.GetIslandPosition(islandName, chartKind)
    local map = workspace:FindFirstChild("Map")
    if map then
        local direct = map:FindFirstChild(islandName)
        local p = Util.GetModelPivotPos(direct)
        if p then return p, direct end
    end
    local wo = workspace:FindFirstChild("_WorldOrigin")
    local locs = wo and wo:FindFirstChild("Locations")
    if locs then
        for _, child in ipairs(locs:GetChildren()) do
            if child.Name == islandName or string.find(child.Name, islandName, 1, true) then
                local p = Util.GetModelPivotPos(child)
                if p then return p, child end
            end
        end
    end
    if chartKind then
        local islesMod = Util.SafeRequire("SeaChartIsles", function()
            return gameRequire(ReplicatedStorage.React.Components.SeaChart.Isles)
        end)
        if islesMod and type(islesMod.get) == "function" then
            local _, hrp = Util.GetCharacter()
            local cx = hrp and hrp.Position.X or 0
            local cz = hrp and hrp.Position.Z or 0
            local ok, list = pcall(islesMod.get, cx, cz, 45000)
            if ok and type(list) == "table" then
                for _, item in ipairs(list) do
                    if item.kind == chartKind then
                        return Vector3.new(item.x, Util.GetWaterLevel() + 120, item.z), nil
                    end
                end
            end
        end
    end
    return nil, nil
end

function Util.EquipWeaponByType(weaponType)
    local char, _, hum = Util.GetCharacter()
    if not char or not hum then return nil end

    local wanted = weaponType or Config.WeaponType or "Melee"
    if Polar and type(Polar.EquipTool) == "function" then
        return Polar.EquipTool(wanted, {
            fallbacks = { "Melee", "Sword" },
            returnCurrentIfMissing = true,
            waitSec = 0,
        })
    end
    local current = char:FindFirstChildOfClass("Tool")
    if current and current.ToolTip == wanted then
        return current
    end

    local bp = LocalPlayer:FindFirstChild("Backpack")
    if bp then
        for _, tool in ipairs(bp:GetChildren()) do
            if tool:IsA("Tool") and tool.ToolTip == wanted then
                pcall(function() hum:EquipTool(tool) end)
                return tool
            end
        end
        -- Fallback to Melee if preferred tool missing
        for _, tool in ipairs(bp:GetChildren()) do
            if tool:IsA("Tool") and (tool.ToolTip == "Melee" or tool.ToolTip == "Sword") then
                pcall(function() hum:EquipTool(tool) end)
                return tool
            end
        end
    end
    return current
end

function Util.EquipToolMatching(predicate)
    if Polar and type(Polar.EquipTool) == "function" then
        return Polar.EquipTool(predicate, { waitSec = 0 })
    end
    local char, _, hum = Util.GetCharacter()
    if not char or not hum then return nil end
    local current = char:FindFirstChildOfClass("Tool")
    if current and predicate(current) then
        return current
    end
    local bp = LocalPlayer:FindFirstChild("Backpack")
    if bp then
        for _, tool in ipairs(bp:GetChildren()) do
            if tool:IsA("Tool") and predicate(tool) then
                pcall(function() hum:EquipTool(tool) end)
                return tool
            end
        end
    end
    return nil
end

local function seaEventsOwns(resource)
    local forge = Polar.Forge or getgenv().PolarForge
    if not forge or not forge.Tasks or not forge.Tasks.sea_events then return true end
    return type(forge.Owns) == "function" and forge:Owns("sea_events", resource) == true
end

function Util.SafeMoveTo(targetCF, moveOpts)
    local _, hrp = Util.GetCharacter()
    if not hrp or typeof(targetCF) ~= "CFrame" then return false, "invalid_target" end
    local saved = State._ForgeSavedSeaMode
    local seaAutomationRequested = Config.AutoSail == true or Config.AutoHuntEvents == true or Config.AutoCollectGems == true
        or (saved and (saved.AutoSail == true or saved.AutoHuntEvents == true or saved.AutoCollectGems == true))
    if seaAutomationRequested and not seaEventsOwns("travel") then
        return false
    end
    local dist = (hrp.Position - targetCF.Position).Magnitude
    if dist > 22 then
        if not Polar.Teleport or type(Polar.Teleport.To) ~= "function" then
            return false, "teleport_unavailable"
        end
        local opts = type(moveOpts) == "table" and table.clone(moveOpts) or {}
        opts.owner = opts.owner or "sea_events"
        if opts.noShortcuts and type(Polar.Teleport.MoveDirectly) == "function" then
            -- Keep Polar Teleport's route ownership/cancellation, but ask its
            -- router to tween directly instead of routing through Home/portals.
            opts.forceDirect = true
        end
        local ok, moved, why = pcall(function() return Polar.Teleport:To(targetCF, opts) end)
        if not ok then return false, tostring(moved) end
        if moved == false then return false, why or "route_failed" end
        return true
    else
        pcall(function()
            hrp.CFrame = targetCF
            hrp.AssemblyLinearVelocity = Vector3.zero
            hrp.AssemblyAngularVelocity = Vector3.zero
        end)
        return true
    end
end

function Util.CancelMovement()
    local forge = Polar.Forge or getgenv().PolarForge
    pcall(function()
        if Polar.Teleport and type(Polar.Teleport.CancelOwner) == "function" then
            Polar.Teleport:CancelOwner("sea_events")
        elseif not forge and Polar.Teleport and type(Polar.Teleport.Cancel) == "function" then
            Polar.Teleport:Cancel()
        end
    end)
    pcall(function()
        if Polar.Travel and type(Polar.Travel.CancelOwner) == "function" then
            Polar.Travel:CancelOwner("sea_events")
        elseif not forge and Polar.Travel and type(Polar.Travel.Cancel) == "function" then
            Polar.Travel:Cancel()
        end
    end)
    pcall(function()
        if Polar.Combat and type(Polar.Combat.ReleaseHover) == "function" then
            Polar.Combat:ReleaseHover("sea_events")
        end
    end)
end

-- ==============================================================================
-- BOAT MANAGER & UPDATE 31 SERVERSIM / SERVERSEAT CONTROLLER
-- ==============================================================================
local Boat, Hazards, Combat = {}, {}, {}

function Boat.GetBoatUtil()
    return Util.SafeRequire("BoatUtil", function()
        return gameRequire(ReplicatedStorage.Util.BoatUtil)
    end)
end

function Boat.GetServerSeatUtil()
    return Util.SafeRequire("ServerSeatUtil", function()
        return gameRequire(ReplicatedStorage.Util.ServerSeatUtil)
    end)
end

function Boat.GetSeatUtil()
    return Util.SafeRequire("SeatUtil", function()
        return gameRequire(ReplicatedStorage.Util.SeatUtil)
    end)
end

function Boat.GetShipClassesMod()
    return Util.SafeRequire("ShipClasses", function()
        return gameRequire(ReplicatedStorage.Modules.Boats.ShipClasses)
    end)
end

function Boat.GetBoatController()
    return Util.SafeRequire("BoatController", function()
        return gameRequire(ReplicatedStorage.Controllers.BoatController)
    end)
end

function Boat.GetBoatInput()
    return Util.SafeRequire("BoatInput", function()
        return gameRequire(ReplicatedStorage.Controllers.BoatController.Input)
    end)
end

function Boat.GetWindlass()
    return Util.SafeRequire("Windlass", function()
        return gameRequire(ReplicatedStorage.Modules.Boats.Windlass)
    end)
end

function Boat.GetCameraShaker()
    return Util.SafeRequire("CameraShaker", function()
        return gameRequire(ReplicatedStorage.Util.CameraShaker)
    end)
end

function Boat.GetBoatRush()
    return Util.SafeRequire("BoatRush", function()
        return gameRequire(ReplicatedStorage.Controllers.BoatController.Rush)
    end)
end

function Boat.IsAboardAnyBoat()
    if Boat.GetDrivenBoat() ~= nil then
        return true
    end
    local bc = Boat.GetBoatController()
    if bc and type(bc.getDeckBoat) == "function" then
        local ok, deckBoat = pcall(bc.getDeckBoat)
        if ok and deckBoat ~= nil then
            return true
        end
    end
    return false
end

function Boat.RestoreStableCamera()
    if State.CameraShakeSuppressed then
        State.CameraShakeSuppressed = false
        local cs = Boat.GetCameraShaker()
        if cs and type(cs.SetEnabled) == "function" then
            pcall(cs.SetEnabled, cs, true)
        end
    end
    if State.BoatRushSuppressed then
        State.BoatRushSuppressed = false
        local rush = Boat.GetBoatRush()
        if rush and type(rush.start) == "function" then
            pcall(rush.start)
        end
    end
    State.StableCamSavedFOV = nil
end

function Boat.UpdateStableCamera()
    local want = Config.StableBoatCamera == true and Boat.IsAboardAnyBoat()
    if not want then
        if State.CameraShakeSuppressed or State.BoatRushSuppressed then
            Boat.RestoreStableCamera()
        end
        return
    end
    if not State.CameraShakeSuppressed then
        local cs = Boat.GetCameraShaker()
        if cs and type(cs.SetEnabled) == "function" then
            local ok = pcall(cs.SetEnabled, cs, false)
            if ok then
                State.CameraShakeSuppressed = true
            end
        end
    end
    if not State.BoatRushSuppressed then
        local cam = workspace.CurrentCamera
        local baseFov = (cam and cam.FieldOfView) or 70
        -- BoatController.Rush widens FOV by up to +6.5 (FOV_SPEED=1.5 + FOV_CRUISE=5)
        if baseFov > 70.05 and baseFov <= 77.5 then
            baseFov = 70
        end
        State.StableCamSavedFOV = baseFov
        pcall(function()
            RunService:UnbindFromRenderStep("BoatRush")
        end)
        State.BoatRushSuppressed = true
        if cam and math.abs(cam.FieldOfView - baseFov) > 0.05 and cam.FieldOfView <= 77.5 then
            pcall(function() cam.FieldOfView = baseFov end)
        end
    end
end

function Boat.EnsureSeatWatcher()
    if State.SeatWatcherConn then return end
    local seatEv = Util.GetRemoteEvent("ServerSeat")
    if not seatEv then return end
    local ok, conn = pcall(function()
        return seatEv.OnClientEvent:Connect(function(kind, part, reason)
            if kind ~= "Rejected" then return end
            local now = os.clock()
            local rStr = tostring(reason or "")
            State.SeatReject = {
                seat = part,
                reason = rStr,
                at = now,
            }
            if typeof(part) == "Instance" and string.find(string.lower(rStr), "cooldown", 1, true) then
                State.SeatCooldownUntil[part] = math.max(State.SeatCooldownUntil[part] or 0, now + 1.2)
            end
        end)
    end)
    if ok and conn then
        State.SeatWatcherConn = conn
        table.insert(State.Connections, conn)
    end
end

function Boat.StripBodyMovers(hrp)
    -- Critical: ServerSeatController.LocalSeat kicks player if ANY force mover is on HRP
    if not hrp then return end
    for _, child in ipairs(hrp:GetChildren()) do
        if BODY_MOVER_CLASSES[child.ClassName] then
            pcall(function() child:Destroy() end)
        end
    end
end

function Boat.IsNpcShip(boat)
    if not boat or not boat:IsA("Model") then return false end
    if boat:GetAttribute("NpcShip") == true then return true end
    if boat:GetAttribute("ServerSim") == true then return false end
    if boat:GetAttribute("OwnerId") ~= nil or boat:GetAttribute("OwnerUserId") ~= nil then return false end
    if boat:FindFirstChild("Owner") or boat:FindFirstChild("VehicleSeat") then return false end
    local name = boat.Name
    if string.find(name, "PirateBrigade", 1, true)
        or string.find(name, "PirateGrandBrigade", 1, true)
        or string.find(name, "MarineBrigade", 1, true)
        or string.find(name, "MarineGrandBrigade", 1, true) then
        return true
    end
    return false
end

function Boat.GetHealth(boat)
    if not boat or not boat.Parent then return 0, 0 end
    local hum = boat:FindFirstChild("Humanoid")
    local hp, maxHp = 0, 0
    if hum then
        if hum:IsA("Humanoid") then
            hp = hum.Health
            maxHp = hum.MaxHealth
        elseif hum:IsA("IntConstrainedValue") then
            hp = hum.Value
            maxHp = hum.MaxValue
        elseif hum:IsA("IntValue") or hum:IsA("NumberValue") then
            hp = hum.Value
            maxHp = tonumber(boat:GetAttribute("MaxHealth")) or hp
        end
    end
    if maxHp <= 0 then
        maxHp = tonumber(boat:GetAttribute("MaxHealth")) or hp
    end
    return hp, maxHp
end

function Boat.GetDrivenBoat()
    local char = LocalPlayer.Character
    local bc = Boat.GetBoatController()
    if bc and type(bc.getDrivenBoat) == "function" then
        local ok, driven = pcall(bc.getDrivenBoat)
        if ok and driven and driven.Parent then
            return driven
        end
    end
    if not char then return nil end
    local bu = Boat.GetBoatUtil()
    local ssu = Boat.GetServerSeatUtil()
    -- Check exact seat part AND require Helm/VehicleSeat role (never mistake Passenger/Cannon/Harpoon for driving!)
    if bu and type(bu.getSeatPart) == "function" then
        local okSP, sp = pcall(bu.getSeatPart, char)
        if okSP and sp and sp.Parent then
            local role = nil
            if type(bu.getSeatRole) == "function" then
                local okR, r = pcall(bu.getSeatRole, sp)
                if okR and type(r) == "string" and r ~= "" then role = r end
            end
            local isHelm = (role == "Helm")
                or (sp:IsA("VehicleSeat"))
                or (role == nil and (sp.Name == "VehicleSeat" or string.find(string.lower(sp.Name), "helm", 1, true) ~= nil))
            if isHelm then
                local isOcc = true
                if ssu and type(ssu.isSeatPart) == "function" then
                    local okIs, isSrv = pcall(ssu.isSeatPart, sp)
                    if okIs and isSrv then
                        local okO, oid = pcall(ssu.getOccupantUserId, sp)
                        local okS, srvSeated = pcall(ssu.isServerSeated, char)
                        local okW, vehSeat = pcall(bu.getVehicleSeat, char)
                        isOcc = (okO and oid == LocalPlayer.UserId) or (okS and srvSeated == true and okW and vehSeat == sp)
                    end
                end
                if isOcc then
                    if type(bu.getBoat) == "function" then
                        local okB, b = pcall(bu.getBoat, sp)
                        if okB and b and b.Parent then return b end
                    end
                    local boatsFolder = workspace:FindFirstChild("Boats")
                    local p = sp
                    while p and p.Parent ~= boatsFolder do p = p.Parent end
                    if p and p:IsA("Model") then return p end
                end
            end
        end
    end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if hum and hum.SeatPart and hum.SeatPart:IsA("VehicleSeat") then
        local boatsFolder = workspace:FindFirstChild("Boats")
        local p = hum.SeatPart
        while p and p.Parent ~= boatsFolder do
            p = p.Parent
        end
        if p and p:IsA("Model") then
            return p
        end
    end
    return nil
end

local _boatListModCache = nil

function Boat.GetBoatListMod()
    if _boatListModCache ~= nil then return _boatListModCache or nil end
    local mod = Util.SafeRequire("BoatInfo", function()
        local mods = ReplicatedStorage:FindFirstChild("Modules")
        local bi = mods and mods:FindFirstChild("BoatInfo")
        local res = bi and gameRequire(bi) or nil
        return (type(res) == "table" and type(res.List) == "table") and res.List or nil
    end)
    _boatListModCache = mod or false
    return _boatListModCache or nil
end

function Boat.GetAnySeatedBoat()
    local char = LocalPlayer.Character
    if not char then return nil end
    local bu = Boat.GetBoatUtil()
    if bu and type(bu.getSeatedBoat) == "function" then
        local ok, seated = pcall(bu.getSeatedBoat, char)
        if ok and seated and seated.Parent then
            return seated
        end
    end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if hum and hum.SeatPart then
        local boatsFolder = workspace:FindFirstChild("Boats")
        local p = hum.SeatPart
        while p and p.Parent ~= boatsFolder do
            p = p.Parent
        end
        if p and p:IsA("Model") then
            return p
        end
    end
    -- Fallback: inspect live ServerSeatWeld directly on HRP in case BoatUtil lookup missed a nested seat
    local hrp = char:FindFirstChild("HumanoidRootPart")
    local ssu = Boat.GetServerSeatUtil()
    local weldName = (ssu and ssu.VEHICLE_WELD_NAME) or "ServerSeatWeld"
    if hrp then
        local boatsFolder = workspace:FindFirstChild("Boats")
        local okJ, joints = pcall(hrp.GetJoints, hrp)
        if okJ and type(joints) == "table" then
            for _, j in ipairs(joints) do
                if j:IsA("Weld") and (j.Name == weldName or j.Name == "SeatWeld") then
                    local other = (j.Part0 == hrp) and j.Part1 or j.Part0
                    if other and other.Parent then
                        local p = other
                        while p and p.Parent ~= boatsFolder do p = p.Parent end
                        if p and p:IsA("Model") then return p end
                    end
                end
            end
        end
    end
    return nil
end

function Boat.GetConfirmedSeatPart(char)
    char = char or LocalPlayer.Character
    if not char then return nil, false, nil end
    local hum = char:FindFirstChildOfClass("Humanoid")
    local hrp = char:FindFirstChild("HumanoidRootPart")
    local ssu = Boat.GetServerSeatUtil()
    local bu = Boat.GetBoatUtil()

    -- 1. Legacy Roblox Seat / VehicleSeat (requires SeatPart + Occupant + SeatWeld)
    if hum and hum.SeatPart and hum.SeatPart.Parent then
        local sp = hum.SeatPart
        local weld = sp:FindFirstChild("SeatWeld")
        local occOk = true
        if sp:IsA("Seat") or sp:IsA("VehicleSeat") then
            occOk = (sp.Occupant == hum or weld ~= nil)
        end
        if occOk then
            local role = (sp:IsA("VehicleSeat") and "Helm") or "Passenger"
            return sp, false, role
        end
    end

    -- 2. Update 31 ServerSeat (ServerSeatWeld OR ServerSeatOccupant == LocalPlayer.UserId)
    local seatPart = nil
    if bu and type(bu.getVehicleSeat) == "function" then
        local okV, sp = pcall(bu.getVehicleSeat, char)
        if okV and sp and sp.Parent then seatPart = sp end
    end
    if not seatPart and hrp then
        local weldName = (ssu and ssu.VEHICLE_WELD_NAME) or "ServerSeatWeld"
        local okJ, joints = pcall(hrp.GetJoints, hrp)
        if okJ and type(joints) == "table" then
            for _, j in ipairs(joints) do
                if j:IsA("Weld") and j.Name == weldName then
                    local other = (j.Part0 == hrp) and j.Part1 or j.Part0
                    if other and other.Parent then
                        seatPart = other
                        break
                    end
                end
            end
        end
    end
    if seatPart and seatPart.Parent then
        local srvTagged = false
        if ssu and type(ssu.isServerSeated) == "function" then
            local okS, res = pcall(ssu.isServerSeated, char)
            srvTagged = okS and res == true
        end
        local occMatch = false
        if ssu and type(ssu.getOccupantUserId) == "function" then
            local okO, oid = pcall(ssu.getOccupantUserId, seatPart)
            occMatch = okO and oid == LocalPlayer.UserId
        end
        if srvTagged or occMatch or (hum and hum.Sit) then
            local role = nil
            if bu and type(bu.getSeatRole) == "function" then
                local okR, r = pcall(bu.getSeatRole, seatPart)
                if okR and type(r) == "string" and r ~= "" then role = r end
            end
            role = role or seatPart:GetAttribute("ServerSeatRole") or (seatPart.Name == "VehicleSeat" and "Helm" or "Passenger")
            return seatPart, true, role
        end
    end
    return nil, false, nil
end

function Boat.IsConfirmedSeatedOn(model, expectedSeat, requireHelm)
    if not model or not model.Parent then return false, nil end
    local char, _, hum = Util.GetCharacter()
    if not char or not hum or hum.Health <= 0 then return false, nil end

    local bu = Boat.GetBoatUtil()
    local ssu = Boat.GetServerSeatUtil()
    local bc = Boat.GetBoatController()

    if requireHelm and bc and type(bc.getDrivenBoat) == "function" then
        local okD, drv = pcall(bc.getDrivenBoat)
        if okD and drv == model and hum.Sit then
            local sp = Boat.GetConfirmedSeatPart(char)
            return true, sp or expectedSeat
        end
    end

    local seatPart, isSrv, role = Boat.GetConfirmedSeatPart(char)
    if not seatPart then
        -- Extra fallback: check expectedSeat occupant attribute directly (covers 1-frame weld replication lag)
        if expectedSeat and expectedSeat.Parent and expectedSeat:IsDescendantOf(model) then
            if isSrv == false and ssu and type(ssu.getOccupantUserId) == "function" then
                local okO, oid = pcall(ssu.getOccupantUserId, expectedSeat)
                if okO and oid == LocalPlayer.UserId and hum.Sit then
                    return true, expectedSeat
                end
            end
        end
        return false, nil
    end

    if not seatPart:IsDescendantOf(model) then return false, nil end
    if expectedSeat and seatPart ~= expectedSeat then
        -- Sitting in another valid seat on the same boat: accept unless caller required Helm specifically
        if requireHelm and role ~= "Helm" then
            return false, seatPart
        end
    end
    if requireHelm and role ~= "Helm" and not seatPart:IsA("VehicleSeat") then
        return false, seatPart
    end
    if isSrv then
        local occOk = false
        if ssu and type(ssu.getOccupantUserId) == "function" then
            local okO, oid = pcall(ssu.getOccupantUserId, seatPart)
            occOk = okO and oid == LocalPlayer.UserId
        end
        local srvOk = (ssu and type(ssu.isServerSeated) == "function" and ssu.isServerSeated(char)) == true
        local weldOk = (bu and type(bu.getVehicleSeat) == "function" and bu.getVehicleSeat(char) == seatPart) == true
        if (occOk or (srvOk and weldOk)) and (hum.Sit or srvOk) then
            return true, seatPart
        end
        return false, seatPart
    end
    return (hum.SeatPart == seatPart), seatPart
end

function Boat.IsStandingOnDeck(model)
    if not model or not model.Parent then return false end
    local char, hrp, hum = Util.GetCharacter()
    if not char or not hrp or not hum or hum.Health <= 0 then return false end
    if hum.Sit or hum.SeatPart ~= nil then return false end
    local ssu = Boat.GetServerSeatUtil()
    if ssu and type(ssu.isServerSeated) == "function" then
        local okS, res = pcall(ssu.isServerSeated, char)
        if okS and res == true then return false end
    end
    local bc = Boat.GetBoatController()
    if bc and type(bc.getDeckBoat) == "function" then
        local okD, db = pcall(bc.getDeckBoat)
        if okD and db == model then return true end
    end
    -- Fallback raycast downward onto the boat model while standing on a surface
    local stOk, st = pcall(function() return hum:GetState() end)
    if stOk and st == Enum.HumanoidStateType.Swimming then return false end
    if hum.FloorMaterial ~= Enum.Material.Air then
        local rp = RaycastParams.new()
        rp.FilterType = Enum.RaycastFilterType.Include
        rp.FilterDescendantsInstances = { model }
        rp.IgnoreWater = true
        rp.RespectCanCollide = true
        local hit = workspace:Raycast(hrp.Position, Vector3.new(0, -math.max(12, hum.HipHeight + hrp.Size.Y + 2), 0), rp)
        if hit and hit.Instance and hit.Instance:IsDescendantOf(model) then
            return true
        end
    end
    return false
end

function Boat.GetBoatDisplayName(model)
    if not model then return "?" end
    local raw = model.Name
    local bl = Boat.GetBoatListMod()
    if type(bl) == "table" then
        local entry = bl[raw]
        if type(entry) == "table" and type(entry.DisplayName) == "string" and entry.DisplayName ~= "" then
            return entry.DisplayName
        end
    end
    return raw
end

local function resolveUserIdAsync(uid)
    if type(uid) ~= "number" or uid <= 0 then return nil end
    local live = Players:GetPlayerByUserId(uid)
    if live then
        local nm = (live.DisplayName ~= "" and live.DisplayName) or live.Name
        State.BoatNameCache[uid] = nm
        return nm
    end
    local cached = State.BoatNameCache[uid]
    if cached and cached ~= "__pending__" then
        return cached
    end
    if not cached then
        State.BoatNameCache[uid] = "__pending__"
        task.spawn(function()
            local ok, nm = pcall(function() return Players:GetNameFromUserIdAsync(uid) end)
            if ok and type(nm) == "string" and nm ~= "" then
                State.BoatNameCache[uid] = nm
            else
                State.BoatNameCache[uid] = "ID:" .. tostring(uid)
            end
        end)
    end
    return "ID:" .. tostring(uid)
end

function Boat.ResolveBoatOwner(model)
    if not model or not model:IsA("Model") then
        return { ownerUid = nil, ownerName = nil, isMine = false, isNpc = false }
    end
    local isNpc = Boat.IsNpcShip(model)
    if isNpc then
        return { ownerUid = nil, ownerName = "NPC", isMine = false, isNpc = true }
    end

    local ownerUid, ownerName = nil, nil
    local attrVal = model:GetAttribute("OwnerId") or model:GetAttribute("OwnerUserId") or model:GetAttribute("Owner")
    if type(attrVal) == "number" and attrVal > 0 then
        ownerUid = attrVal
    elseif type(attrVal) == "string" and attrVal ~= "" then
        ownerName = attrVal
    end

    local ownerChild = model:FindFirstChild("Owner")
    if not ownerUid and not ownerName and ownerChild then
        if ownerChild:IsA("ObjectValue") and ownerChild.Value then
            local v = ownerChild.Value
            if v:IsA("Player") then
                ownerUid = v.UserId
                ownerName = (v.DisplayName ~= "" and v.DisplayName) or v.Name
            else
                ownerName = v.Name
            end
        elseif ownerChild:IsA("StringValue") and ownerChild.Value ~= "" then
            ownerName = ownerChild.Value
        elseif ownerChild:IsA("IntValue") or ownerChild:IsA("NumberValue") then
            local parsedOwnerUid = tonumber(ownerChild.Value)
            if parsedOwnerUid and parsedOwnerUid > 0 then ownerUid = parsedOwnerUid end
        end
    end

    if not ownerUid then
        for _, desc in ipairs(model:GetDescendants()) do
            if desc:IsA("ProximityPrompt") then
                local pUid = desc:GetAttribute("PromptOwnerId")
                if type(pUid) == "number" and pUid > 0 then
                    ownerUid = pUid
                    break
                end
            end
        end
    end

    local isMine = false
    if ownerUid then
        isMine = (ownerUid == LocalPlayer.UserId)
        if not ownerName then
            ownerName = resolveUserIdAsync(ownerUid)
        end
    elseif ownerName then
        isMine = (ownerName == LocalPlayer.Name or ownerName == LocalPlayer.DisplayName)
    end

    return {
        ownerUid = ownerUid,
        ownerName = ownerName,
        isMine = isMine,
        isNpc = false,
    }
end

function Boat.GetBoatKey(model, ownerInfo)
    if not model then return nil end
    local bid = model:GetAttribute("BoatId")
    if type(bid) == "number" and bid > 0 then
        return "bid:" .. tostring(bid)
    end
    ownerInfo = ownerInfo or Boat.ResolveBoatOwner(model)
    local ownerTok = ownerInfo.ownerUid and tostring(ownerInfo.ownerUid) or tostring(ownerInfo.ownerName or "free")
    local slot = tostring(model:GetAttribute("BoatSlot") or "0")
    return "own:" .. ownerTok .. ":" .. model.Name .. ":" .. slot
end

function Boat.GetBoatDriverInfo(model)
    if not model or not model.Parent then
        return { player = nil, userId = nil, name = nil, isMe = false, isOther = false }
    end
    local bu = Boat.GetBoatUtil()
    local drvPlayer = nil
    if bu and type(bu.getDriver) == "function" then
        local ok, p = pcall(bu.getDriver, model)
        if ok and p and p:IsA("Player") then
            drvPlayer = p
        end
    end
    local uid = drvPlayer and drvPlayer.UserId or nil
    local name = drvPlayer and ((drvPlayer.DisplayName ~= "" and drvPlayer.DisplayName) or drvPlayer.Name) or nil

    if not uid then
        local helm = Boat.GetHelm(model)
        if helm then
            local occId = helm:GetAttribute("ServerSeatOccupant")
            if type(occId) == "number" and occId > 0 then
                uid = occId
                drvPlayer = Players:GetPlayerByUserId(occId)
                name = drvPlayer and ((drvPlayer.DisplayName ~= "" and drvPlayer.DisplayName) or drvPlayer.Name) or resolveUserIdAsync(occId)
            elseif (helm:IsA("VehicleSeat") or helm:IsA("Seat")) and helm.Occupant and helm.Occupant.Parent then
                local op = Players:GetPlayerFromCharacter(helm.Occupant.Parent)
                if op then
                    drvPlayer = op
                    uid = op.UserId
                    name = (op.DisplayName ~= "" and op.DisplayName) or op.Name
                else
                    name = helm.Occupant.Parent.Name
                end
            end
        end
    end

    local isMe = (uid ~= nil and uid == LocalPlayer.UserId)
    local isOther = (uid ~= nil and uid ~= LocalPlayer.UserId) or (uid == nil and name ~= nil)
    return {
        player = drvPlayer,
        userId = uid,
        name = name,
        isMe = isMe,
        isOther = isOther,
    }
end

local function inferSeatRole(part, bu)
    if bu and type(bu.getSeatRole) == "function" then
        local okR, r = pcall(bu.getSeatRole, part)
        if okR and type(r) == "string" and r ~= "" then return r end
    end
    local attrRole = part:GetAttribute("ServerSeatRole")
    if type(attrRole) == "string" and attrRole ~= "" then
        return attrRole
    end
    local attrKind = part:GetAttribute("ServerSeatKind")
    local nameLow = string.lower(part.Name)
    local ancNameLow = ""
    if part.Parent then ancNameLow = string.lower(part.Parent.Name) end
    if part:IsA("VehicleSeat") or part.Name == "VehicleSeat" or nameLow:find("helm", 1, true) or nameLow:find("wheel", 1, true) or nameLow:find("driver", 1, true) or nameLow:find("pilot", 1, true) then
        return "Helm"
    end
    if nameLow:find("harpoon", 1, true) or ancNameLow:find("harpoon", 1, true) then
        return "Harpoon"
    end
    if nameLow:find("cannon", 1, true) or nameLow:find("turret", 1, true) or nameLow:find("swivel", 1, true) or nameLow:find("mortar", 1, true) or nameLow:find("chaser", 1, true)
        or ancNameLow:find("cannon", 1, true) or ancNameLow:find("turret", 1, true) or ancNameLow:find("swivel", 1, true) then
        return "Cannon"
    end
    if attrKind == "Vehicle" and part.Parent and part.Parent:IsA("Model") and part == part.Parent.PrimaryPart then
        return "Helm"
    end
    return "Passenger"
end

local function refreshSeatLiveState(s, ssu)
    if not s or not s.part or not s.part.Parent then return false end
    local d = s.part
    local disabled = false
    if s.isServerSeat and ssu and type(ssu.isDisabled) == "function" then
        local okD, dis = pcall(ssu.isDisabled, d)
        disabled = okD and dis == true
    elseif d:IsA("Seat") or d:IsA("VehicleSeat") then
        disabled = (d.Disabled == true)
    elseif d:GetAttribute("ServerSeatDisabled") == true then
        disabled = true
    end
    local occUid = nil
    local occupied = false
    if s.isServerSeat and ssu and type(ssu.getOccupantUserId) == "function" then
        local okO, oid = pcall(ssu.getOccupantUserId, d)
        if okO and type(oid) == "number" and oid > 0 then
            occUid = oid
            occupied = true
        end
    end
    if not occupied and (d:IsA("Seat") or d:IsA("VehicleSeat")) then
        if d.Occupant ~= nil or d:FindFirstChild("SeatWeld") ~= nil then
            occupied = true
            local op = d.Occupant and d.Occupant.Parent and Players:GetPlayerFromCharacter(d.Occupant.Parent)
            if op then occUid = op.UserId end
        end
    end
    if not occupied and s.isServerSeat then
        local occAttr = d:GetAttribute("ServerSeatOccupant")
        if type(occAttr) == "number" and occAttr > 0 then
            occUid = occAttr
            occupied = true
        end
    end
    s.disabled = disabled
    s.occupied = occupied
    s.occupantUid = occUid
    return true
end

function Boat.GetBoatDimensions(model)
    if not model or not model.Parent then
        return Vector3.zero, 0, 0, 0, 0
    end
    -- Use hull footprint size (BoatModelSize preferred; fallback to Size X/Z or GetExtentsSize)
    local sz = model:GetAttribute("BoatModelSize")
    if typeof(sz) ~= "Vector3" then
        local attrSz = model:GetAttribute("Size")
        if typeof(attrSz) == "Vector3" then
            sz = attrSz
        else
            local okE, ext = pcall(model.GetExtentsSize, model)
            if okE and typeof(ext) == "Vector3" then
                sz = ext
            else
                sz = Vector3.zero
            end
        end
    end
    local width = math.min(sz.X, sz.Z)
    local length = math.max(sz.X, sz.Z)
    local height = sz.Y
    local area = width * length
    return sz, width, length, height, area
end

function Boat.ScanDeckSpots(model, boatPivot, helms)
    local spots = {}
    if not model or not model.Parent then return spots end
    if not boatPivot then
        local okP, p = pcall(model.GetPivot, model)
        if not okP or typeof(p) ~= "CFrame" then return spots end
        boatPivot = p
    end

    local _, width, length, _, _ = Boat.GetBoatDimensions(model)
    local rawSz = model:GetAttribute("BoatModelSize")
    if typeof(rawSz) ~= "Vector3" then
        local okE, ext = pcall(model.GetExtentsSize, model)
        rawSz = (okE and typeof(ext) == "Vector3") and ext or Vector3.new(width, 24, length)
    end
    local halfX = math.max(rawSz.X * 0.5, 10)
    local halfZ = math.max(rawSz.Z * 0.5, 14)

    -- Reference helm local pos so we pick a flat spot near midship/helm without colliding with LocalSeat.onTouched
    local helmLocalPos = Vector3.zero
    local helmRef = helms and helms[1] and helms[1].part or nil
    if helmRef and helmRef.Parent then
        helmLocalPos = boatPivot:PointToObjectSpace(helmRef.Position)
    end

    local rp = RaycastParams.new()
    rp.FilterType = Enum.RaycastFilterType.Include
    rp.FilterDescendantsInstances = { model }
    rp.IgnoreWater = true
    rp.RespectCanCollide = true

    local minCastY = boatPivot.Position.Y + math.max(rawSz.Y * 0.5, 32)
    local rideH = tonumber(model:GetAttribute("RideHeight")) or 0
    local minDeckWorldY = math.max(boatPivot.Position.Y - math.max(rideH, 6), Util.GetWaterHeight(boatPivot.Position.X, boatPivot.Position.Z) + 0.5)

    local function isBadDeckPartName(nm)
        local l = string.lower(nm)
        return l:find("mast", 1, true) ~= nil
            or l:find("pole", 1, true) ~= nil
            or l:find("sail", 1, true) ~= nil
            or l:find("spar", 1, true) ~= nil
            or l:find("rigging", 1, true) ~= nil
            or l:find("rope", 1, true) ~= nil
            or l:find("flag", 1, true) ~= nil
            or l:find("cannon", 1, true) ~= nil
            or l:find("harpoon", 1, true) ~= nil
            or l:find("seat", 1, true) ~= nil
    end

    local xFracs = { -0.55, -0.3, 0, 0.3, 0.55 }
    local zFracs = { -0.6, -0.35, -0.1, 0.15, 0.4, 0.65 }
    local castLen = math.max(rawSz.Y + 48, 90)
    local upDir = boatPivot.UpVector
    local downDir = -upDir * castLen

    for _, xf in ipairs(xFracs) do
        for _, zf in ipairs(zFracs) do
            local lx = xf * halfX
            local lz = zf * halfZ
            local startW = boatPivot:PointToWorldSpace(Vector3.new(lx, (minCastY - boatPivot.Position.Y), lz))
            local hit = workspace:Raycast(startW, downDir, rp)
            if hit and hit.Instance and hit.Instance.CanCollide and hit.Normal.Y >= 0.72 then
                local hitPos = hit.Position
                if hitPos.Y >= minDeckWorldY and not isBadDeckPartName(hit.Instance.Name) then
                    local ancBad = hit.Instance.Parent and isBadDeckPartName(hit.Instance.Parent.Name)
                    if not ancBad then
                        -- Ensure headroom (6 studs clear above hit point)
                        local headHit = workspace:Raycast(hitPos + Vector3.new(0, 0.4, 0), Vector3.new(0, 6.2, 0), rp)
                        if not headHit or not headHit.Instance.CanCollide then
                            local localHit = boatPivot:PointToObjectSpace(hitPos)
                            local dToHelm = (localHit - helmLocalPos).Magnitude
                            -- Keep >= 4.2 studs away from helm so walking/standing doesn't accidentally auto-seat
                            if dToHelm >= 4.2 or not helmRef then
                                local yawLocal = CFrame.new(localHit + Vector3.new(0, 0.1, 0))
                                local score = math.abs(lx) * 0.6 + math.abs(dToHelm - 9) * 1.1
                                table.insert(spots, {
                                    localCF = yawLocal,
                                    localPos = localHit,
                                    partName = hit.Instance.Name,
                                    distToHelm = dToHelm,
                                    score = score,
                                })
                            end
                        end
                    end
                end
            end
        end
    end

    table.sort(spots, function(a, b) return a.score < b.score end)
    return spots
end

function Boat.ScanBoatStructure(model, force)
    if not model or not model.Parent or not model:IsA("Model") then return nil end
    local now = os.clock()
    local cached = State.BoatStructCache[model]
    local ssu = Boat.GetServerSeatUtil()
    local bu = Boat.GetBoatUtil()

    if not force and cached and (now - cached.scannedAt) < 2.5 then
        local intact = true
        for _, s in ipairs(cached.allSeats) do
            if not refreshSeatLiveState(s, ssu) then
                intact = false
                break
            end
        end
        if intact then
            return cached
        end
    end

    local allSeats, helms, passengers, gunners, others = {}, {}, {}, {}, {}
    local seenParts = {}

    local function considerSeat(d)
        if not d:IsA("BasePart") or seenParts[d] then return end
        local isSrv = false
        if ssu and type(ssu.isSeatPart) == "function" then
            local okS, res = pcall(ssu.isSeatPart, d)
            isSrv = okS and res == true
        end
        if not isSrv and d:HasTag("ServerSeat") and not d:IsA("Seat") and not d:IsA("VehicleSeat") then
            isSrv = true
        end
        local isLeg = d:IsA("Seat") or d:IsA("VehicleSeat")
        local isFallback = false
        if not isSrv and not isLeg then
            -- Future-proof detection if a new boat/update uses attributes without legacy tag/class
            local hasAttr = (d:GetAttribute("ServerSeatRole") ~= nil) or (d:GetAttribute("ServerSeatKind") ~= nil) or (d:GetAttribute("ServerSeatOccupant") ~= nil)
            if hasAttr then
                isFallback = true
            else
                return
            end
        end

        seenParts[d] = true
        local role = inferSeatRole(d, bu)
        local kind = d:GetAttribute("ServerSeatKind") or ((role == "Helm" or isLeg) and "Vehicle" or "Static")
        local hasStandingPt = d:FindFirstChild("StandingPoint") ~= nil
        local seatedHelm = (d:GetAttribute("SeatedHelm") == true) or (not hasStandingPt)
        local entry = {
            part = d,
            role = role,
            kind = kind,
            isServerSeat = isSrv or isFallback,
            isLegacy = isLeg,
            isFallback = isFallback,
            hasStandingPoint = hasStandingPt,
            seatedHelm = seatedHelm,
            disabled = false,
            occupied = false,
            occupantUid = nil,
            rank = isSrv and 1 or (isLeg and 2 or 3),
        }
        refreshSeatLiveState(entry, ssu)
        table.insert(allSeats, entry)

        if role == "Helm" then
            table.insert(helms, entry)
        elseif role == "Passenger" or role == "Seat" then
            table.insert(passengers, entry)
        elseif role == "Cannon" or role == "Harpoon" then
            table.insert(gunners, entry)
        else
            table.insert(others, entry)
        end
    end

    for _, d in ipairs(model:GetDescendants()) do
        if d:IsA("BasePart") then
            if d:IsA("Seat") or d:IsA("VehicleSeat") or d:HasTag("ServerSeat")
                or d:GetAttribute("ServerSeatRole") ~= nil or d:GetAttribute("ServerSeatKind") ~= nil or d:GetAttribute("ServerSeatOccupant") ~= nil then
                considerSeat(d)
            end
        end
    end

    table.sort(helms, function(a, b)
        if a.disabled ~= b.disabled then return not a.disabled end
        if a.rank ~= b.rank then return a.rank < b.rank end
        local aVeh = (a.kind == "Vehicle")
        local bVeh = (b.kind == "Vehicle")
        if aVeh ~= bVeh then return aVeh end
        return a.part.Name == "VehicleSeat" and b.part.Name ~= "VehicleSeat"
    end)

    local _, width, length, height, area = Boat.GetBoatDimensions(model)
    local shipClass = model:GetAttribute("ShipClass")
    local bl = Boat.GetBoatListMod()
    local biMeta = (type(bl) == "table" and bl[model.Name]) or nil
    if not shipClass and type(biMeta) == "table" then
        shipClass = biMeta.Class
    end

    local okP, piv = pcall(model.GetPivot, model)
    local boatPivot = (okP and typeof(piv) == "CFrame") and piv or nil
    local deckSpots = Boat.ScanDeckSpots(model, boatPivot, helms)

    -- Automatic size classification (future-proof for any newly added boat!)
    local isLargeBoat = false
    if type(shipClass) == "string" and shipClass ~= "" then
        isLargeBoat = true
    elseif #allSeats >= 6 then
        isLargeBoat = true
    elseif length >= 52 and area >= 1300 then
        isLargeBoat = true
    elseif #deckSpots >= 10 and length >= 48 then
        isLargeBoat = true
    end

    local sizeTier = "Pequeno"
    if length >= 110 or area >= 6500 then
        sizeTier = "Colosal"
    elseif isLargeBoat then
        sizeTier = "Grande"
    elseif length >= 38 or area >= 950 then
        sizeTier = "Mediano"
    end

    local isServerBoat = false
    if bu and type(bu.isServerBoat) == "function" then
        local okSB, res = pcall(bu.isServerBoat, model)
        isServerBoat = okSB and res == true
    else
        isServerBoat = (model:GetAttribute("ServerSim") == true)
    end

    local struct = {
        model = model,
        scannedAt = now,
        template = model:GetAttribute("BoatTemplate") or model.Name,
        displayName = Boat.GetBoatDisplayName(model),
        isServerBoat = isServerBoat,
        shipClass = shipClass,
        width = width,
        length = length,
        height = height,
        area = area,
        sizeTier = sizeTier,
        isLargeBoat = isLargeBoat,
        allSeats = allSeats,
        helms = helms,
        passengers = passengers,
        gunners = gunners,
        others = others,
        deckSpots = deckSpots,
        bestDeckLocalCF = deckSpots[1] and deckSpots[1].localCF or nil,
        summaryText = string.format(
            "%s | %s (%.0fx%.0fst)%s | H:%d P:%d C:%d O:%d | Deck:%d",
            Boat.GetBoatDisplayName(model),
            sizeTier,
            width,
            length,
            shipClass and (" [" .. tostring(shipClass) .. "]") or "",
            #helms, #passengers, #gunners, #others, #deckSpots
        ),
    }
    State.BoatStructCache[model] = struct
    return struct
end

function Boat.GetBoatSeats(model, force)
    local struct = Boat.ScanBoatStructure(model, force)
    return struct and struct.allSeats or {}
end

function Boat.IsLargeBoat(model)
    local struct = Boat.ScanBoatStructure(model, false)
    return struct ~= nil and struct.isLargeBoat == true, struct
end

function Boat.CanAttemptSeat(seatEntry)
    local char, hrp, hum = Util.GetCharacter()
    if not char or not hrp or not hum or hum.Health <= 0 then
        return false, "no_char"
    end
    local seatUtil = Boat.GetSeatUtil()
    if seatUtil and type(seatUtil.isSitBlocked) == "function" then
        local okB, blocked = pcall(seatUtil.isSitBlocked, char)
        if okB and blocked == true then
            return false, "sit_blocked"
        end
    end
    local okSt, enabled = pcall(function() return hum:GetStateEnabled(Enum.HumanoidStateType.Seated) end)
    if okSt and enabled == false then
        return false, "seated_disabled"
    end
    if seatEntry then
        if seatEntry.disabled then return false, "disabled" end
        if seatEntry.occupied and seatEntry.occupantUid ~= LocalPlayer.UserId then
            return false, "occupied"
        end
        local cdUntil = State.SeatCooldownUntil[seatEntry.part] or 0
        if os.clock() < cdUntil then
            return false, string.format("cooldown_%.1fs", cdUntil - os.clock())
        end
    end
    return true, nil
end

function Boat.ComputeSeatTargetCF(seatEntry, char)
    local seatPart = seatEntry.part
    local ssu = Boat.GetServerSeatUtil()
    local cf = seatPart.CFrame * CFrame.new(0, 3.2, 0)
    if seatEntry.isServerSeat and ssu and type(ssu.getSitCFrame) == "function" then
        local ok, scf = pcall(ssu.getSitCFrame, seatPart, char)
        if ok and typeof(scf) == "CFrame" then cf = scf end
    end
    return cf
end

function Boat.AttemptSitOnEntry(model, seatEntry, requireHelm)
    if not model or not model.Parent or not seatEntry or not seatEntry.part or not seatEntry.part.Parent then
        return false, "missing_seat"
    end
    local alreadyOk, curSeat = Boat.IsConfirmedSeatedOn(model, seatEntry.part, requireHelm)
    if alreadyOk then
        if curSeat == seatEntry.part or not requireHelm then
            State.LastSeatResult = { ok = true, boat = model, seat = curSeat or seatEntry.part, role = seatEntry.role, reason = "already_seated", at = os.clock(), attempts = 0 }
            return true, "already_seated"
        end
    end

    local ssu = Boat.GetServerSeatUtil()
    refreshSeatLiveState(seatEntry, ssu)
    local canSit, blockReason = Boat.CanAttemptSeat(seatEntry)
    local temporarilyBlocked = blockReason == "sit_blocked" or blockReason == "seated_disabled"
    if not canSit and not temporarilyBlocked then
        State.LastSeatResult = { ok = false, boat = model, seat = seatEntry.part, role = seatEntry.role, reason = blockReason, at = os.clock(), attempts = 0 }
        return false, blockReason
    end

    local seatPart = seatEntry.part
    local char, hrp, hum = Util.GetCharacter()
    if not char or not hrp or not hum then
        return false, "no_char"
    end

    -- Clear any lingering movement or body movers cleanly before touching/requesting seat
    local function cleanAndSnap()
        Util.CancelMovement()
        local removed = false
        for _, child in ipairs(hrp:GetChildren()) do
            if BODY_MOVER_CLASSES[child.ClassName] then
                removed = true
                pcall(function() child:Destroy() end)
            end
        end
        if removed then task.wait(0.03) end
        local liveCF = Boat.ComputeSeatTargetCF(seatEntry, char)
        pcall(function()
            hrp.CFrame = liveCF
            hrp.AssemblyLinearVelocity = Vector3.zero
            hrp.AssemblyAngularVelocity = Vector3.zero
        end)
        return liveCF
    end

    -- If currently seated somewhere else (e.g. passenger seat wanting Helm or different boat), stand cleanly first
    local curBoat = Boat.GetAnySeatedBoat()
    if curBoat and (curBoat ~= model or (requireHelm and Boat.GetDrivenBoat() ~= model)) then
        Boat.Dismount()
        task.wait(0.08)
        char, hrp, hum = Util.GetCharacter()
        if not char or not hrp or not hum then return false, "no_char" end
    end

    if not seatEntry.isServerSeat then
        local cf = Boat.ComputeSeatTargetCF(seatEntry, char)
        if (hrp.Position - seatPart.Position).Magnitude > 14 then
            local moved, moveWhy = Util.SafeMoveTo(cf, { noShortcuts = true })
            if not moved then return false, moveWhy or "approach_failed" end
            if not Util.IsAlive() or not seatPart.Parent then return false, "aborted" end
        end
        local canSitNow, sitWhy = Boat.CanAttemptSeat(seatEntry)
        if not canSitNow then
            State.LastSeatResult = { ok = false, boat = model, seat = seatPart, role = seatEntry.role, reason = sitWhy, at = os.clock(), attempts = 0 }
            return false, sitWhy
        end
        cleanAndSnap()
        for attempt = 1, 3 do
            if not Util.IsAlive() or not seatPart.Parent then return false, "aborted" end
            if seatPart:IsA("Seat") or seatPart:IsA("VehicleSeat") then
                pcall(function() seatPart:Sit(hum) end)
            end
            local dl = os.clock() + 0.30
            while os.clock() < dl and Util.IsAlive() do
                local okConf = Boat.IsConfirmedSeatedOn(model, seatPart, requireHelm)
                if okConf then
                    task.wait(0.06)
                    if Boat.IsConfirmedSeatedOn(model, seatPart, requireHelm) then
                        State.LastSeatResult = { ok = true, boat = model, seat = seatPart, role = seatEntry.role, reason = "confirmed_legacy", at = os.clock(), attempts = attempt }
                        return true, "confirmed_legacy"
                    end
                end
                task.wait(0.04)
            end
            cleanAndSnap()
        end
        State.LastSeatResult = { ok = false, boat = model, seat = seatPart, role = seatEntry.role, reason = "legacy_timeout", at = os.clock(), attempts = 3 }
        return false, "legacy_timeout"
    end

    Boat.EnsureSeatWatcher()
    local seatEv = Util.GetRemoteEvent("ServerSeat")
    if not seatEv then
        State.LastSeatResult = { ok = false, boat = model, seat = seatPart, role = seatEntry.role, reason = "no_remote", at = os.clock(), attempts = 0 }
        return false, "no_remote"
    end

    local lastReason = "timeout"
    for attempt = 1, 3 do
        if not Util.IsAlive() or not model.Parent or not seatPart.Parent then
            return false, "aborted"
        end
        char, hrp, hum = Util.GetCharacter()
        if not char or not hrp or not hum then
            return false, "no_char"
        end

        refreshSeatLiveState(seatEntry, ssu)
        local okCan, whyNot = Boat.CanAttemptSeat(seatEntry)
        local temporarilyBlockedNow = whyNot == "sit_blocked" or whyNot == "seated_disabled"
        if not okCan and not temporarilyBlockedNow then
            lastReason = whyNot
            break
        end

        local targetCF = Boat.ComputeSeatTargetCF(seatEntry, char)
        if (hrp.Position - seatPart.Position).Magnitude > 16 then
            local moved, moveWhy = Util.SafeMoveTo(targetCF, { noShortcuts = true })
            if not moved then return false, moveWhy or "approach_failed" end
            if not Util.IsAlive() or not seatPart.Parent then return false, "aborted" end
        end
        local canSitNow, sitWhy = Boat.CanAttemptSeat(seatEntry)
        if not canSitNow then
            State.LastSeatResult = { ok = false, boat = model, seat = seatPart, role = seatEntry.role, reason = sitWhy, at = os.clock(), attempts = attempt }
            return false, sitWhy
        end

        cleanAndSnap()
        -- Wait briefly in case LocalSeat.onTouched already triggered & got approved (prevents double-fire collision)
        task.wait(0.06)
        local preOk = Boat.IsConfirmedSeatedOn(model, seatPart, requireHelm)
        if preOk then
            task.wait(0.07)
            if Boat.IsConfirmedSeatedOn(model, seatPart, requireHelm) then
                State.LastSeatResult = { ok = true, boat = model, seat = seatPart, role = seatEntry.role, reason = "confirmed_touch", at = os.clock(), attempts = attempt }
                return true, "confirmed_touch"
            end
        end

        -- Re-snap onto live wave-shifted CFrame and fire ServerSeat("Sit", seatPart)
        Boat.StripBodyMovers(hrp)
        pcall(function()
            hrp.CFrame = Boat.ComputeSeatTargetCF(seatEntry, char)
            hrp.AssemblyLinearVelocity = Vector3.zero
            hrp.AssemblyAngularVelocity = Vector3.zero
        end)
        local sentAt = os.clock()
        pcall(function() seatEv:FireServer("Sit", seatPart) end)

        -- Poll with live-motion follow so moving ships stay inside LocalSeat.APPROVE_DISTANCE (12 st)
        local waitDeadline = sentAt + 0.45
        local retryImmediate = false
        while Util.IsAlive() and os.clock() < waitDeadline do
            local okConf = Boat.IsConfirmedSeatedOn(model, seatPart, requireHelm)
            if okConf then
                -- Stability verification: ensure LocalSeat.onApproved doesn't immediately kick us out
                task.wait(0.08)
                if Boat.IsConfirmedSeatedOn(model, seatPart, requireHelm) then
                    State.LastSeatResult = { ok = true, boat = model, seat = seatPart, role = seatEntry.role, reason = "confirmed", at = os.clock(), attempts = attempt }
                    return true, "confirmed"
                end
            end

            local rej = State.SeatReject
            if rej and rej.at >= sentAt and (rej.seat == nil or rej.seat == seatPart) then
                local lr = string.lower(rej.reason or "")
                lastReason = rej.reason or "rejected"
                if string.find(lr, "toofar", 1, true) then
                    retryImmediate = true
                    break
                elseif string.find(lr, "cooldown", 1, true) then
                    State.SeatCooldownUntil[seatPart] = math.max(State.SeatCooldownUntil[seatPart] or 0, os.clock() + 1.2)
                    State.LastSeatResult = { ok = false, boat = model, seat = seatPart, role = seatEntry.role, reason = "cooldown", at = os.clock(), attempts = attempt }
                    return false, "cooldown"
                elseif string.find(lr, "occupied", 1, true)
                    or string.find(lr, "disabled", 1, true)
                    or string.find(lr, "blocked", 1, true) then
                    State.LastSeatResult = { ok = false, boat = model, seat = seatPart, role = seatEntry.role, reason = lastReason, at = os.clock(), attempts = attempt }
                    return false, lastReason
                end
                break
            end

            -- Track moving seat while awaiting approval
            if hrp and hrp.Parent and seatPart.Parent and (hrp.Position - seatPart.Position).Magnitude > 6 then
                pcall(function()
                    hrp.CFrame = Boat.ComputeSeatTargetCF(seatEntry, char)
                    hrp.AssemblyLinearVelocity = Vector3.zero
                end)
            end
            task.wait(0.035)
        end

        if not retryImmediate and attempt >= 2 then
            break
        end
    end

    State.LastSeatResult = { ok = false, boat = model, seat = seatPart, role = seatEntry.role, reason = lastReason, at = os.clock(), attempts = 3 }
    return false, lastReason
end

function Boat.SitOnPassengerSeat(model)
    if not model or not model.Parent then return false, "no_boat" end
    if Boat.GetAnySeatedBoat() == model then
        local sp, _, role = Boat.GetConfirmedSeatPart()
        if sp and role ~= "Helm" then
            return true, "already_seated"
        end
        return true, "already_on_boat"
    end
    local char, hrp, hum = Util.GetCharacter()
    if not char or not hrp or not hum then return false, "no_char" end

    local struct = Boat.ScanBoatStructure(model, false)
    if not struct or #struct.allSeats == 0 then
        -- Force a fresh scan once in case seats loaded/streamed dynamically
        struct = Boat.ScanBoatStructure(model, true)
    end
    if not struct then return false, "no_struct" end

    local roleRank = { Passenger = 1, Cannon = 2, Harpoon = 3, Seat = 4 }
    local candidates = {}
    for _, s in ipairs(struct.allSeats) do
        if s.role ~= "Helm" and not s.disabled and not s.occupied then
            local cdUntil = State.SeatCooldownUntil[s.part] or 0
            if os.clock() >= cdUntil then
                local d = (s.part.Position - hrp.Position).Magnitude
                local score = (roleRank[s.role] or 5) * 1000 + (s.rank or 2) * 100 + d
                table.insert(candidates, { entry = s, score = score })
            end
        end
    end
    table.sort(candidates, function(a, b) return a.score < b.score end)

    if #candidates == 0 then
        State.LastSeatResult = { ok = false, boat = model, seat = nil, role = "Passenger", reason = "no_free_seat", at = os.clock(), attempts = 0 }
        return false, "no_free_seat"
    end

    local lastWhy = "failed"
    for _, c in ipairs(candidates) do
        local ok, why = Boat.AttemptSitOnEntry(model, c.entry, false)
        if ok then
            return true, why
        end
        lastWhy = why or lastWhy
        if why == "sit_blocked" or why == "seated_disabled" or why == "no_char" or why == "no_remote" then
            break
        end
    end
    return false, lastWhy
end

function Boat.StandOnDeck(model)
    if not model or not model.Parent then return false, "no_boat" end
    local struct = Boat.ScanBoatStructure(model, false)
    if not struct or not struct.isLargeBoat then
        return false, "not_large_boat"
    end
    if not struct.bestDeckLocalCF then
        struct = Boat.ScanBoatStructure(model, true)
    end
    if not struct or not struct.bestDeckLocalCF then
        State.LastSeatResult = { ok = false, boat = model, seat = nil, role = "Deck", reason = "no_deck_spot", at = os.clock(), attempts = 0 }
        return false, "no_deck_spot"
    end

    if Boat.IsStandingOnDeck(model) then
        State.LastSeatResult = { ok = true, boat = model, seat = nil, role = "Deck", reason = "already_standing", at = os.clock(), attempts = 0 }
        return true, "already_standing"
    end

    local char, hrp, hum = Util.GetCharacter()
    if not char or not hrp or not hum then return false, "no_char" end

    -- Dismount first because BoatController.Attachment ignores seated players!
    if Boat.GetAnySeatedBoat() ~= nil or hum.Sit then
        Boat.Dismount()
        task.wait(0.12)
        char, hrp, hum = Util.GetCharacter()
        if not char or not hrp or not hum then return false, "no_char" end
    end

    local function deckWorldCF()
        local okP, piv = pcall(model.GetPivot, model)
        if not okP or typeof(piv) ~= "CFrame" then return nil end
        local standHeight = (hum.HipHeight or 2) + (hrp.Size.Y * 0.5) + 0.35
        return (piv * struct.bestDeckLocalCF) + Vector3.new(0, standHeight, 0)
    end

    local targetCF = deckWorldCF()
    if not targetCF then return false, "no_pivot" end

    Util.CancelMovement()
    Boat.StripBodyMovers(hrp)
    if (hrp.Position - targetCF.Position).Magnitude > 22 then
        local moved, moveWhy = Util.SafeMoveTo(targetCF, { noShortcuts = true })
        if not moved then return false, moveWhy or "approach_failed" end
        if not Util.IsAlive() or not model.Parent then return false, "aborted" end
        local _, movedHrp = Util.GetCharacter()
        if not movedHrp or (movedHrp.Position - targetCF.Position).Magnitude > 28 then
            return false, "approach_not_confirmed"
        end
    end

    for attempt = 1, 3 do
        Boat.StripBodyMovers(hrp)
        local liveCF = deckWorldCF()
        if not liveCF then return false, "no_pivot" end
        pcall(function()
            hrp.CFrame = liveCF
            hrp.AssemblyLinearVelocity = Vector3.zero
            hrp.AssemblyAngularVelocity = Vector3.zero
        end)
        local deadline = os.clock() + 0.40
        while Util.IsAlive() and os.clock() < deadline do
            if Boat.IsStandingOnDeck(model) then
                State.LastSeatResult = { ok = true, boat = model, seat = nil, role = "Deck", reason = "confirmed_deck", at = os.clock(), attempts = attempt }
                return true, "confirmed_deck"
            end
            task.wait(0.05)
        end
    end
    State.LastSeatResult = { ok = false, boat = model, seat = nil, role = "Deck", reason = "deck_not_confirmed", at = os.clock(), attempts = 3 }
    return false, "deck_not_confirmed"
end

function Boat.BoardAsCompanion(model, modeOverride)
    if not model or not model.Parent then return false, "no_boat" end
    local mode = modeOverride or Config.PassengerRideMode or "Sentarse (Auto)"
    local isLarge = Boat.IsLargeBoat(model)

    if mode == "De Pie (Barcos Grandes)" then
        if isLarge then
            local ok, why = Boat.StandOnDeck(model)
            if ok then return true, why end
        end
        return Boat.SitOnPassengerSeat(model)
    elseif mode == "Sentarse (Si falla -> De Pie)" then
        local ok, why = Boat.SitOnPassengerSeat(model)
        if ok then return true, why end
        if isLarge then
            return Boat.StandOnDeck(model)
        end
        return false, why
    else
        return Boat.SitOnPassengerSeat(model)
    end
end

function Boat.ScanAllBoats()
    State.LastBoatCatalogScan = os.clock()
    local boatsFolder = workspace:FindFirstChild("Boats")
    local list = {}
    local byLabel = {}
    if not boatsFolder then
        State.BoatCatalog = list
        State.BoatCatalogByLabel = byLabel
        return list
    end

    local _, hrp = Util.GetCharacter()
    local myPos = hrp and hrp.Position or Vector3.zero
    local usedLabels = {}

    for _, model in ipairs(boatsFolder:GetChildren()) do
        if model:IsA("Model") and not Boat.IsNpcShip(model) then
            local hp, maxHp = Boat.GetHealth(model)
            if hp > 0 or model:FindFirstChild("VehicleSeat") or model.PrimaryPart then
                local pos = Util.GetModelPivotPos(model)
                if pos then
                    local owner = Boat.ResolveBoatOwner(model)
                    local key = Boat.GetBoatKey(model, owner)
                    local disp = Boat.GetBoatDisplayName(model)
                    local drv = Boat.GetBoatDriverInfo(model)
                    local seats = Boat.GetBoatSeats(model)
                    local freePax = 0
                    for _, s in ipairs(seats) do
                        if s.role ~= "Helm" and not s.disabled and not s.occupied then
                            freePax = freePax + 1
                        end
                    end
                    local dist = (pos - myPos).Magnitude
                    local distM = math.floor(dist / 10 + 0.5)
                    local hpPct = (maxHp > 0) and math.floor((hp / maxHp) * 100 + 0.5) or 100
                    local tag = owner.isMine and "[MIO]" or (owner.ownerName and "[Otro]" or "[Libre]")
                    local ownerStr = owner.ownerName and (" - " .. owner.ownerName) or ""
                    local drvStr = drv.isOther and (" | C:" .. tostring(drv.name or "?")) or (drv.isMe and " | C:Tu" or "")
                    local hpStr = (hpPct < 100) and (" " .. tostring(hpPct) .. "%") or ""
                    local lbl = string.format("%s %s%s (%dm)%s%s", tag, disp, ownerStr, distM, hpStr, drvStr)
                    if usedLabels[lbl] then
                        usedLabels[lbl] = usedLabels[lbl] + 1
                        lbl = lbl .. " #" .. tostring(usedLabels[lbl])
                    else
                        usedLabels[lbl] = 1
                    end
                    local entry = {
                        model = model,
                        key = key,
                        name = model.Name,
                        displayName = disp,
                        ownerUid = owner.ownerUid,
                        ownerName = owner.ownerName or "Desconocido",
                        isMine = owner.isMine,
                        hp = hp,
                        maxHp = maxHp,
                        hpPct = hpPct,
                        pos = pos,
                        dist = dist,
                        distMeters = distM,
                        driver = drv.player,
                        driverUid = drv.userId,
                        driverName = drv.name,
                        driverIsMe = drv.isMe,
                        driverIsOther = drv.isOther,
                        seatCount = #seats,
                        freePassengerSeats = freePax,
                        label = lbl,
                    }
                    table.insert(list, entry)
                end
            end
        end
    end

    table.sort(list, function(a, b)
        if a.isMine ~= b.isMine then return a.isMine end
        local aSel = (Config.SelectedBoatRefKey ~= nil and a.key == Config.SelectedBoatRefKey)
        local bSel = (Config.SelectedBoatRefKey ~= nil and b.key == Config.SelectedBoatRefKey)
        if aSel ~= bSel then return aSel end
        return a.dist < b.dist
    end)

    for _, e in ipairs(list) do
        byLabel[e.label] = e
    end
    State.BoatCatalog = list
    State.BoatCatalogByLabel = byLabel
    return list
end

function Boat.GetSelectedBoatModel()
    local targetKey = Config.SelectedBoatRefKey
    if not targetKey then
        State.SelectedBoatModel = nil
        return nil
    end
    local boatsFolder = workspace:FindFirstChild("Boats")
    if not boatsFolder then
        State.SelectedBoatModel = nil
        return nil
    end
    if State.SelectedBoatModel and State.SelectedBoatModel.Parent == boatsFolder and not Boat.IsNpcShip(State.SelectedBoatModel) then
        if Boat.GetBoatKey(State.SelectedBoatModel) == targetKey then
            return State.SelectedBoatModel
        end
    end
    for _, model in ipairs(boatsFolder:GetChildren()) do
        if model:IsA("Model") and not Boat.IsNpcShip(model) then
            if Boat.GetBoatKey(model) == targetKey then
                State.SelectedBoatModel = model
                return model
            end
        end
    end
    State.SelectedBoatModel = nil
    return nil
end

function Boat.FindOwnBoat()
    local mode = Config.BoatTargetMode or "Auto (Mio / Cercano)"

    -- 1. Modo "Seleccionado": respetar estrictamente el barco elegido (propio o de otro jugador)
    if mode == "Seleccionado" and Config.SelectedBoatRefKey then
        local sel = Boat.GetSelectedBoatModel()
        if sel and sel.Parent then
            local hp = Boat.GetHealth(sel)
            if hp > 0 or sel:FindFirstChild("VehicleSeat") or sel.PrimaryPart then
                return sel
            end
        end
        return nil
    end

    local driven = Boat.GetDrivenBoat()
    if driven and not Boat.IsNpcShip(driven) then
        if mode ~= "Solo Mio" or Boat.ResolveBoatOwner(driven).isMine then
            return driven
        end
    end
    local boatsFolder = workspace:FindFirstChild("Boats")
    if not boatsFolder then return nil end

    local _, hrp = Util.GetCharacter()
    local myPos = hrp and hrp.Position or Vector3.zero
    local bestOwned, bestOwnedDist = nil, math.huge
    local bestFree, bestFreeDist = nil, math.huge

    for _, model in ipairs(boatsFolder:GetChildren()) do
        if model:IsA("Model") and not Boat.IsNpcShip(model) then
            local hp = Boat.GetHealth(model)
            if hp > 0 or model:FindFirstChild("VehicleSeat") or model.PrimaryPart then
                local pos = Util.GetModelPivotPos(model)
                if pos then
                    local dist = (pos - myPos).Magnitude
                    local owner = Boat.ResolveBoatOwner(model)
                    if owner.isMine then
                        if dist < bestOwnedDist then
                            bestOwned = model
                            bestOwnedDist = dist
                        end
                    elseif mode ~= "Solo Mio" and not owner.ownerUid and not owner.ownerName then
                        local bu = Boat.GetBoatUtil()
                        local helm = bu and type(bu.getHelm) == "function" and bu.getHelm(model) or model:FindFirstChildOfClass("VehicleSeat")
                        local occ = false
                        if helm and bu and type(bu.isSeatOccupied) == "function" then
                            local ok, res = pcall(bu.isSeatOccupied, helm)
                            occ = ok and res == true
                        end
                        if not occ and dist < bestFreeDist and dist < 600 then
                            bestFree = model
                            bestFreeDist = dist
                        end
                    end
                end
            end
        end
    end

    return bestOwned or bestFree
end

function Boat.GetActiveTargetBoat()
    return Boat.GetAnySeatedBoat() or Boat.FindOwnBoat()
end

-- ==============================================================================
-- CREW & CO-DRIVER COORDINATION SYSTEM
-- ==============================================================================
function Crew.IsPlayerIgnored(player)
    if not player or player == LocalPlayer then return true end
    return Config.CrewManualIgnore and Config.CrewManualIgnore[player.UserId] == true
end

function Crew.IsPlayerOnBoat(player, boat, boatPivot, boatSize)
    if not player or not boat or not boat.Parent then return false, nil, false end
    local char = player.Character
    if not char then return false, nil, false end
    local hum = char:FindFirstChildOfClass("Humanoid")
    local hrp = char:FindFirstChild("HumanoidRootPart")
    if not hum or hum.Health <= 0 or not hrp then return false, nil, false end

    -- 1. Exact official seat check (Helm / Passenger / Cannon / Harpoon / legacy Seat)
    local bu = Boat.GetBoatUtil()
    if bu and type(bu.getSeatedBoat) == "function" then
        local okS, seated = pcall(bu.getSeatedBoat, char)
        if okS and seated == boat then
            local role = "Seat"
            if type(bu.getSeatPart) == "function" and type(bu.getSeatRole) == "function" then
                local okSP, sp = pcall(bu.getSeatPart, char)
                if okSP and sp then
                    local okR, r = pcall(bu.getSeatRole, sp)
                    if okR and type(r) == "string" and r ~= "" then role = r end
                end
            end
            return true, role, true
        end
    elseif hum.SeatPart and hum.SeatPart:IsDescendantOf(boat) then
        return true, (hum.SeatPart:IsA("VehicleSeat") and "Helm" or "Seat"), true
    end

    -- 2. Official Update 31 3D local bounds check (checks X, Y, and Z against exact hull+mast box)
    if not boatPivot then
        local okP, p = pcall(boat.GetPivot, boat)
        if okP and typeof(p) == "CFrame" then boatPivot = p end
    end
    local isSwimming = false
    pcall(function()
        isSwimming = (hum:GetState() == Enum.HumanoidStateType.Swimming)
    end)

    local hasOfficialBounds = false
    if boatPivot and bu and type(bu.getLocalBounds) == "function" then
        local okLB, lb, lbSz = pcall(bu.getLocalBounds, boat)
        if okLB and typeof(lb) == "CFrame" and typeof(lbSz) == "Vector3" then
            hasOfficialBounds = true
            local localPos = boatPivot:PointToObjectSpace(hrp.Position)
            local v = lb:PointToObjectSpace(localPos)
            local hx, hy, hz = lbSz.X * 0.5, lbSz.Y * 0.5, lbSz.Z * 0.5
            local marginXZ = isSwimming and 0 or 4
            local marginY = isSwimming and 0 or 5
            if math.abs(v.X) <= (hx + marginXZ) and math.abs(v.Y) <= (hy + marginY) and math.abs(v.Z) <= (hz + marginXZ) then
                -- If swimming right beside the hull, require actually being inside the hull footprint
                if isSwimming then
                    if math.abs(v.X) <= math.max(hx - 1.5, 2) and math.abs(v.Z) <= math.max(hz - 1.5, 2) then
                        return true, "Deck", false
                    end
                    return false, nil, false
                end
                return true, "Deck", false
            end
            return false, nil, false
        end
    end

    -- 3. Fallback oriented bounding box check (ONLY for legacy boats without official getLocalBounds)
    if boatPivot and not hasOfficialBounds then
        local sz = boatSize or boat:GetAttribute("BoatModelSize")
        if typeof(sz) ~= "Vector3" then
            local okE, ext = pcall(boat.GetExtentsSize, boat)
            if okE and typeof(ext) == "Vector3" then sz = ext end
        end
        if typeof(sz) == "Vector3" then
            local lp = boatPivot:PointToObjectSpace(hrp.Position)
            local padXZ = isSwimming and 0 or 5
            local halfX = math.max(sz.X * 0.5, 10) + padXZ
            local halfZ = math.max(sz.Z * 0.5, 14) + padXZ
            local halfY = math.max(sz.Y * 0.5, 14) + (isSwimming and 4 or 20)
            if math.abs(lp.X) <= halfX and math.abs(lp.Z) <= halfZ and math.abs(lp.Y) <= halfY then
                return true, "Deck", false
            end
        end
    end

    return false, nil, false
end

function Crew.GetAllianceUtil()
    return Util.SafeRequire("AllianceUtil", function()
        return gameRequire(ReplicatedStorage.AllianceUtil)
    end)
end

function Crew.IsPlayerAllied(player, includeMarines)
    if not player or player == LocalPlayer then return false, nil end
    local au = Crew.GetAllianceUtil()
    local isAlly = false
    if au and type(au.getIfAllied) == "function" then
        local ok, res = pcall(au.getIfAllied, LocalPlayer, player)
        if ok and res == true then
            isAlly = true
        end
    else
        local ok1, has1 = pcall(CollectionService.HasTag, CollectionService, LocalPlayer, "Ally" .. player.Name)
        local ok2, has2 = pcall(CollectionService.HasTag, CollectionService, player, "Ally" .. LocalPlayer.Name)
        isAlly = (ok1 and has1 == true and ok2 and has2 == true)
    end
    if isAlly then
        return true, "Aliado"
    end
    if includeMarines then
        local myTeam = LocalPlayer.Team and LocalPlayer.Team.Name or ""
        local theirTeam = player.Team and player.Team.Name or ""
        if myTeam == "Marines" and theirTeam == "Marines" then
            return true, "Marine"
        end
    end
    return false, nil
end

function Crew.IsEligibleCompanion(player)
    if not player or player == LocalPlayer then return false, "self" end
    if Crew.IsPlayerIgnored(player) then return false, "ignored" end

    local mode = Config.CrewFilterMode or "Cercania (Todos)"
    if mode == "Seleccionados" then
        local sel = Config.CrewSelectedUserIds
        if type(sel) == "table" and sel[player.UserId] == true then
            return true, "Sel"
        end
        return false, "not_selected"
    elseif mode == "Aliados (+Marines)" then
        local ok, tag = Crew.IsPlayerAllied(player, true)
        return ok, tag or "not_ally"
    elseif mode == "Solo Alianza" then
        local ok, tag = Crew.IsPlayerAllied(player, false)
        return ok, tag or "not_ally"
    elseif mode == "Solo Marines" then
        local myTeam = LocalPlayer.Team and LocalPlayer.Team.Name or ""
        local theirTeam = player.Team and player.Team.Name or ""
        if myTeam == "Marines" and theirTeam == "Marines" then
            return true, "Marine"
        end
        return false, (myTeam == "Marines") and "not_marine" or "you_are_pirate"
    end
    return true, "Cercania"
end

function Crew.BuildPlayerOptions()
    local opts = {}
    local lblToUid = {}
    local uidToLbl = {}
    local playersList = Players:GetPlayers()
    table.sort(playersList, function(a, b)
        return string.lower(a.DisplayName ~= "" and a.DisplayName or a.Name) < string.lower(b.DisplayName ~= "" and b.DisplayName or b.Name)
    end)
    for _, pl in ipairs(playersList) do
        if pl ~= LocalPlayer then
            local disp = (pl.DisplayName ~= "" and pl.DisplayName) or pl.Name
            local teamShort = (pl.Team and pl.Team.Name == "Marines") and " [M]" or ((pl.Team and pl.Team.Name == "Pirates") and " [P]" or "")
            local allied = Crew.IsPlayerAllied(pl, false)
            local allyShort = allied and " *" or ""
            local lbl = string.format("%s (@%s)%s%s", disp, pl.Name, teamShort, allyShort)
            table.insert(opts, lbl)
            lblToUid[lbl] = pl.UserId
            uidToLbl[pl.UserId] = lbl
        end
    end
    State.Crew.PlayerLabelToUid = lblToUid
    State.Crew.UidToPlayerLabel = uidToLbl
    if #opts == 0 then
        opts = { "Sin otros jugadores" }
    end
    return opts
end

function Crew.ApplySelectedPlayerLabels(selectedMap)
    local out = {}
    if type(selectedMap) == "table" then
        for lbl, on in pairs(selectedMap) do
            if on == true then
                local uid = State.Crew.PlayerLabelToUid[lbl]
                if not uid then
                    local uname = string.match(tostring(lbl), "@([^%)%s]+)")
                    if uname then
                        for _, pl in ipairs(Players:GetPlayers()) do
                            if pl.Name == uname then uid = pl.UserId; break end
                        end
                    end
                end
                if uid and uid ~= LocalPlayer.UserId then
                    out[uid] = true
                end
            end
        end
    end
    Config.CrewSelectedUserIds = out
    -- Prune any previously tracked crewmates who are no longer selected
    if Config.CrewFilterMode == "Seleccionados" then
        Crew.PruneIneligibleTracking()
    end
end

function Crew.PruneIneligibleTracking()
    for _, known in pairs(State.Crew.KnownCrew) do
        if type(known) == "table" then
            for uid in pairs(known) do
                local pl = Players:GetPlayerByUserId(uid)
                if not pl or not Crew.IsEligibleCompanion(pl) then
                    known[uid] = nil
                end
            end
        end
    end
    local snap = State.Crew.PendingSnapshot
    if snap and type(snap.members) == "table" then
        for uid in pairs(snap.members) do
            local pl = Players:GetPlayerByUserId(uid)
            if not pl or not Crew.IsEligibleCompanion(pl) then
                snap.members[uid] = nil
            end
        end
        if next(snap.members) == nil then
            State.Crew.PendingSnapshot = nil
        end
    end
    State.Crew.AboardUpdatedAt = 0
end

function Crew.GetAboardPlayers(boat, includeIneligible)
    local res = {}
    if not boat or not boat.Parent then return res end
    local okP, piv = pcall(boat.GetPivot, boat)
    local boatPivot = (okP and typeof(piv) == "CFrame") and piv or nil
    local boatSize = boat:GetAttribute("BoatModelSize")
    local drv = Boat.GetBoatDriverInfo(boat)

    for _, pl in ipairs(Players:GetPlayers()) do
        if pl ~= LocalPlayer and not Crew.IsPlayerIgnored(pl) then
            local eligible, relation = Crew.IsEligibleCompanion(pl)
            if eligible or includeIneligible then
                local isOn, role, seated = Crew.IsPlayerOnBoat(pl, boat, boatPivot, boatSize)
                if isOn then
                    local hrp = pl.Character and pl.Character:FindFirstChild("HumanoidRootPart")
                    local d = (hrp and boatPivot) and (hrp.Position - boatPivot.Position).Magnitude or 0
                    local pName = (pl.DisplayName ~= "" and pl.DisplayName) or pl.Name
                    table.insert(res, {
                        player = pl,
                        userId = pl.UserId,
                        name = pName,
                        seated = seated,
                        seatRole = role,
                        isDriver = (drv.userId == pl.UserId),
                        dist = d,
                        eligible = eligible,
                        relation = relation,
                    })
                end
            end
        end
    end
    return res
end

function Crew.UpdateDriverState(boat)
    if not boat or not boat.Parent then
        State.Crew.DriverName = nil
        State.Crew.DriverHeldSec = 0
        State.Crew.YieldingToDriver = false
        State.Crew.YieldReason = nil
        return nil
    end

    local now = os.clock()
    local hist = State.Crew.DriverHistory
    local rec = hist[boat]
    if not rec then
        rec = {
            lastDriverUid = nil,
            lastDriverName = nil,
            driverSince = nil,
            lastSeenAt = 0,
            vacatedAt = nil,
            heldSec = 0,
            forceReleasedAt = 0,
        }
        hist[boat] = rec
    end

    -- Prune stale destroyed boat refs
    for b in pairs(hist) do
        if not b or not b.Parent then hist[b] = nil end
    end

    local drv = Boat.GetBoatDriverInfo(boat)
    if drv.isOther then
        if rec.lastDriverUid ~= drv.userId then
            rec.lastDriverUid = drv.userId
            rec.lastDriverName = drv.name or "Jugador"
            rec.driverSince = now
        end
        rec.lastSeenAt = now
        rec.vacatedAt = nil
        rec.heldSec = math.max(0, now - (rec.driverSince or now))
        rec.forceReleasedAt = 0
        State.Crew.DriverName = rec.lastDriverName
        State.Crew.DriverHeldSec = rec.heldSec
    elseif drv.isMe then
        rec.lastDriverUid = LocalPlayer.UserId
        rec.lastDriverName = "Tu"
        rec.driverSince = rec.driverSince or now
        rec.lastSeenAt = now
        rec.vacatedAt = nil
        rec.heldSec = 0
        State.Crew.DriverName = "Tu"
        State.Crew.DriverHeldSec = 0
    else
        -- Helm vacant: preserve recent companion driver lock for CrewDriverReleaseSec
        if rec.lastDriverUid and rec.lastDriverUid ~= LocalPlayer.UserId then
            if not rec.vacatedAt then
                rec.vacatedAt = now
            end
            State.Crew.DriverName = rec.lastDriverName
            State.Crew.DriverHeldSec = rec.heldSec or 0
        else
            State.Crew.DriverName = nil
            State.Crew.DriverHeldSec = 0
        end
    end
    return rec
end

function Crew.ShouldYieldToDriver(boat)
    if not Config.CrewEnabled or not Config.CrewRespectDriver or Config.CrewAllowTakeover then
        State.Crew.YieldingToDriver = false
        State.Crew.YieldReason = nil
        return false, nil, 0, nil
    end
    if not boat or not boat.Parent then
        State.Crew.YieldingToDriver = false
        State.Crew.YieldReason = nil
        return false, nil, 0, nil
    end

    local rec = Crew.UpdateDriverState(boat)
    local drv = Boat.GetBoatDriverInfo(boat)
    if drv.isOther then
        State.Crew.YieldingToDriver = true
        State.Crew.YieldReason = "driving_now"
        return true, drv.name or "Companero", rec and rec.heldSec or 0, "driving_now"
    end

    if rec and rec.lastDriverUid and rec.lastDriverUid ~= LocalPlayer.UserId and rec.vacatedAt then
        local lockReq = tonumber(Config.CrewDriverLockSec) or 4
        local relWait = tonumber(Config.CrewDriverReleaseSec) or 3
        local driverPl = Players:GetPlayerByUserId(rec.lastDriverUid)
        if driverPl and Crew.IsEligibleCompanion(driverPl) and (rec.heldSec or 0) >= lockReq then
            if (os.clock() - rec.vacatedAt) < relWait then
                State.Crew.YieldingToDriver = true
                State.Crew.YieldReason = "driver_lock"
                return true, rec.lastDriverName or "Companero", rec.heldSec or 0, "driver_lock"
            end
        end
    end

    State.Crew.YieldingToDriver = false
    State.Crew.YieldReason = nil
    return false, nil, 0, nil
end

function Crew.SyncKnownCrew(boat, aboardList)
    if not boat or not boat.Parent then return nil end
    local now = os.clock()
    local allKnown = State.Crew.KnownCrew
    for b in pairs(allKnown) do
        if not b or not b.Parent then allKnown[b] = nil end
    end
    local known = allKnown[boat]
    if not known then
        known = {}
        allKnown[boat] = known
    end

    local aboard = aboardList or Crew.GetAboardPlayers(boat)
    local aboardSet = {}
    local confirmSec = math.max(0.2, tonumber(Config.CrewConfirmSec) or 1.5)
    local boatMoving = false
    if Config.AutoSail and Boat.GetDrivenBoat() == boat then
        local tel = Boat.GetSailingTelemetry()
        local spd = math.abs(tonumber(tel.signedSpeed) or tonumber(tel.speed) or 0)
        if spd > 15 then
            boatMoving = true
        end
    end
    local deckConfirmSec = boatMoving and math.min(confirmSec, 0.4) or confirmSec

    for _, m in ipairs(aboard) do
        if m.eligible ~= false then
            aboardSet[m.userId] = m
            local rec = known[m.userId]
            if not rec then
                rec = {
                    userId = m.userId,
                    name = m.name,
                    firstSeenAt = now,
                    lastOnBoatAt = now,
                    confirmed = false,
                    wasSeated = m.seated == true,
                    wasDriver = m.isDriver == true,
                    leftAt = nil,
                }
                known[m.userId] = rec
            else
                rec.name = m.name
                rec.lastOnBoatAt = now
                rec.leftAt = nil
                if m.seated then rec.wasSeated = true end
                if m.isDriver then rec.wasDriver = true end
            end

            if not rec.confirmed then
                local filterImmediate = (Config.CrewFilterMode ~= "Cercania (Todos)")
                if filterImmediate or m.seated or m.isDriver or rec.wasSeated or rec.wasDriver or (now - (rec.firstSeenAt or now)) >= deckConfirmSec then
                    rec.confirmed = true
                end
            end
        end
    end

    local inCombatOrTask = (State.ActiveCombat == true) or (State.ActiveIslandTask == true)
    local waitingActiveContext = (Config.AutoSail == true) or (State.Crew.PendingSnapshot ~= nil and State.Crew.PendingSnapshot.boat == boat)

    for uid, rec in pairs(known) do
        if not aboardSet[uid] then
            local pl = Players:GetPlayerByUserId(uid)
            if not pl or not Crew.IsEligibleCompanion(pl) then
                known[uid] = nil
            elseif not rec.confirmed then
                if (now - (rec.lastOnBoatAt or 0)) > 1.5 then
                    known[uid] = nil
                end
            else
                if inCombatOrTask then
                    -- Never tick down wait timer while we are fighting or doing an island task
                    rec.leftAt = nil
                else
                    if not rec.leftAt then
                        rec.leftAt = now
                    end
                    -- When docked/idle (AutoSail OFF and no combat snapshot), forget walkers after 6s
                    if not waitingActiveContext and (now - rec.leftAt) > 6.0 then
                        known[uid] = nil
                    end
                end
            end
        end
    end

    return known
end

function Crew.CapturePreCombatSnapshot(boat)
    if not Config.CrewEnabled or not boat or not boat.Parent then return end
    local now = os.clock()
    local aboard = Crew.GetAboardPlayers(boat)
    local known = Crew.SyncKnownCrew(boat, aboard) or {}
    local snap = {}
    local seen = {}
    for _, m in ipairs(aboard) do
        seen[m.userId] = true
        snap[m.userId] = {
            userId = m.userId,
            name = m.name,
            wasDriver = m.isDriver,
        }
        if known[m.userId] then
            known[m.userId].confirmed = true
            known[m.userId].leftAt = nil
        end
    end
    -- Include already-confirmed crewmates who may have jumped off 1-5s before us to attack the Sea Event
    for uid, rec in pairs(known) do
        if rec.confirmed and not seen[uid] then
            local pl = Players:GetPlayerByUserId(uid)
            if pl and Crew.IsEligibleCompanion(pl) then
                seen[uid] = true
                snap[uid] = {
                    userId = uid,
                    name = rec.name or pl.Name,
                    wasDriver = rec.wasDriver == true,
                }
                rec.leftAt = nil
            end
        end
    end
    -- Also capture anyone eligible who held the helm just before dismounting (even if they stepped off 1s before us)
    local drvRec = State.Crew.DriverHistory[boat]
    if drvRec and drvRec.lastDriverUid and drvRec.lastDriverUid ~= LocalPlayer.UserId and not seen[drvRec.lastDriverUid] then
        local pl = Players:GetPlayerByUserId(drvRec.lastDriverUid)
        if pl and Crew.IsEligibleCompanion(pl) and (now - (drvRec.lastSeenAt or 0)) <= 12 then
            snap[drvRec.lastDriverUid] = {
                userId = drvRec.lastDriverUid,
                name = drvRec.lastDriverName or pl.Name,
                wasDriver = true,
            }
            known[drvRec.lastDriverUid] = {
                userId = drvRec.lastDriverUid,
                name = drvRec.lastDriverName or pl.Name,
                firstSeenAt = now,
                lastOnBoatAt = drvRec.lastSeenAt or now,
                confirmed = true,
                wasSeated = true,
                wasDriver = true,
                leftAt = nil,
            }
        end
    end
    if next(snap) ~= nil then
        State.Crew.PendingSnapshot = {
            boat = boat,
            members = snap,
            at = now,
        }
        State.Crew.WaitingSince = nil
    end
end

function Crew.EvaluateMissingCrew(boat)
    if not Config.CrewEnabled or not Config.CrewWaitForMissing then
        State.Crew.MissingNames = {}
        State.Crew.WaitingSince = nil
        State.Crew.Braking = false
        return false, {}, 0
    end
    if not boat or not boat.Parent then
        State.Crew.PendingSnapshot = nil
        State.Crew.MissingNames = {}
        State.Crew.WaitingSince = nil
        State.Crew.Braking = false
        return false, {}, 0
    end
    if State.ActiveCombat or State.ActiveIslandTask then
        State.Crew.WaitingSince = nil
        State.Crew.Braking = false
        return false, {}, 0
    end

    local now = os.clock()
    local aboard
    if State.Crew.AboardBoat == boat and (now - (State.Crew.AboardUpdatedAt or 0)) < 0.08 then
        aboard = State.Crew.AboardList
    else
        aboard = Crew.GetAboardPlayers(boat)
        State.Crew.AboardList = aboard
        State.Crew.AboardBoat = boat
        State.Crew.AboardUpdatedAt = now
    end

    local known = Crew.SyncKnownCrew(boat, aboard) or {}
    local snap = State.Crew.PendingSnapshot
    if snap and snap.boat ~= boat then
        if not snap.boat or not snap.boat.Parent then
            State.Crew.PendingSnapshot = nil
        end
        snap = nil
    end

    -- Only enforce active missing-crew waiting while AutoSail is ON or after a combat dismount snapshot
    if not Config.AutoSail and not snap then
        State.Crew.MissingNames = {}
        State.Crew.WaitingSince = nil
        State.Crew.Braking = false
        return false, {}, 0
    end

    local aboardMap = {}
    for _, m in ipairs(aboard) do
        aboardMap[m.userId] = true
    end

    local maxWait = math.max(3, tonumber(Config.CrewWaitTimeoutSec) or 25)
    local trackCandidates = {}

    for uid, rec in pairs(known) do
        if rec.confirmed then
            trackCandidates[uid] = {
                name = rec.name,
                leftAt = rec.leftAt,
                fromKnown = true,
            }
        end
    end
    if snap and type(snap.members) == "table" then
        for uid, info in pairs(snap.members) do
            if not trackCandidates[uid] then
                trackCandidates[uid] = {
                    name = info.name,
                    leftAt = info.leftAt,
                    fromSnap = true,
                }
            else
                trackCandidates[uid].fromSnap = true
            end
        end
    end

    local missing = {}
    local timedOutNames = {}
    local departedCount = 0
    local aboardTrackedCount = 0
    local maxRem = 0

    for uid, info in pairs(trackCandidates) do
        local pl = Players:GetPlayerByUserId(uid)
        if not pl or not Crew.IsEligibleCompanion(pl) then
            known[uid] = nil
            if snap and snap.members then snap.members[uid] = nil end
            if not pl then departedCount = departedCount + 1 end
        elseif not aboardMap[uid] then
            local leftAt = info.leftAt
            if not leftAt then
                leftAt = now
                if known[uid] then known[uid].leftAt = now end
                if snap and snap.members and snap.members[uid] then snap.members[uid].leftAt = now end
            end
            local rem = math.max(0, maxWait - (now - leftAt))
            if rem <= 0 then
                known[uid] = nil
                if snap and snap.members then snap.members[uid] = nil end
                table.insert(timedOutNames, info.name or pl.Name)
            else
                if rem > maxRem then maxRem = rem end
                local hum = pl.Character and pl.Character:FindFirstChildOfClass("Humanoid")
                local pName = info.name or ((pl.DisplayName ~= "" and pl.DisplayName) or pl.Name)
                if hum and hum.Health > 0 then
                    table.insert(missing, pName)
                else
                    table.insert(missing, pName .. " (dead)")
                end
            end
        else
            aboardTrackedCount = aboardTrackedCount + 1
            if snap and snap.members and snap.members[uid] then
                snap.members[uid].leftAt = nil
            end
        end
    end

    if #timedOutNames > 0 then
        Util.Notify("Tripulacion", "Tiempo agotado esperando a " .. table.concat(timedOutNames, ", ") .. "; continuando.", 3)
    end

    if #missing == 0 then
        local wasWaiting = State.Crew.WaitingSince ~= nil
        if snap and snap.boat == boat then
            State.Crew.PendingSnapshot = nil
        end
        State.Crew.MissingNames = {}
        State.Crew.WaitingSince = nil
        State.Crew.Braking = false
        if wasWaiting and #timedOutNames == 0 and (now - (State.Crew.LastCompleteNotifyAt or 0)) > 4 then
            State.Crew.LastCompleteNotifyAt = now
            if aboardTrackedCount > 0 then
                Util.Notify("Tripulacion", "Todos abordo! Reanudando navegacion.", 3)
            elseif departedCount > 0 then
                Util.Notify("Tripulacion", "Companero salio del servidor; reanudando navegacion.", 3)
            end
        end
        return false, {}, 0
    end

    -- Only notify on fresh wait transition while actively sailing or after combat
    local wasWaiting = State.Crew.WaitingSince ~= nil
    if not wasWaiting then
        State.Crew.WaitingSince = now
        if (Config.AutoSail or snap ~= nil) and (now - (State.Crew.LastWaitNotifyAt or 0)) > 6 then
            State.Crew.LastWaitNotifyAt = now
            Util.Notify(
                "Tripulacion",
                string.format("Companero fuera del barco: %s. %s (%ds)", table.concat(missing, ", "), Config.CrewBrakeOnWait and "Frenando y esperando" or "Esperando", math.ceil(maxRem)),
                4
            )
        end
    end

    table.sort(missing)
    State.Crew.MissingNames = missing
    return true, missing, maxRem
end

function Crew.ForceReleaseDriverLock(boat)
    boat = boat or Boat.GetActiveTargetBoat()
    if boat and State.Crew.DriverHistory[boat] then
        local rec = State.Crew.DriverHistory[boat]
        rec.lastDriverUid = nil
        rec.lastDriverName = nil
        rec.driverSince = nil
        rec.vacatedAt = nil
        rec.heldSec = 0
        rec.forceReleasedAt = os.clock()
    end
    State.Crew.YieldingToDriver = false
    State.Crew.YieldReason = nil
    State.Crew.DriverHeldSec = 0
end

function Crew.ClearMissingWait()
    State.Crew.PendingSnapshot = nil
    State.Crew.MissingNames = {}
    State.Crew.WaitingSince = nil
    State.Crew.Braking = false
    -- Drop currently-missing entries from KnownCrew so waiting does not re-trigger on next tick
    local aboardSet = {}
    for _, m in ipairs(State.Crew.AboardList or {}) do
        aboardSet[m.userId] = true
    end
    for b, known in pairs(State.Crew.KnownCrew) do
        if type(known) == "table" then
            for uid, rec in pairs(known) do
                if rec.leftAt ~= nil or (b == State.Crew.TrackedBoat and not aboardSet[uid]) then
                    known[uid] = nil
                end
            end
        end
    end
end

function Crew.Update(boat)
    boat = boat or Boat.GetActiveTargetBoat()
    State.Crew.TrackedBoat = boat
    if not boat or not boat.Parent then
        State.Crew.AboardList = {}
        State.Crew.AboardAllList = {}
        State.Crew.AboardBoat = nil
        State.Crew.DriverName = nil
        State.Crew.DriverHeldSec = 0
        State.Crew.YieldingToDriver = false
        State.Crew.YieldReason = nil
        State.Crew.MissingNames = {}
        State.Crew.Braking = false
        State.Crew.Status = "Sin barco"
        return
    end

    local now = os.clock()
    local aboardAll = Crew.GetAboardPlayers(boat, true)
    local aboard = {}
    for _, m in ipairs(aboardAll) do
        if m.eligible then
            table.insert(aboard, m)
        end
    end
    State.Crew.AboardAllList = aboardAll
    State.Crew.AboardList = aboard
    State.Crew.AboardBoat = boat
    State.Crew.AboardUpdatedAt = now
    Crew.SyncKnownCrew(boat, aboard)
    Crew.UpdateDriverState(boat)
    local yield, yName, ySec, yReason = Crew.ShouldYieldToDriver(boat)
    local waiting, missing, rem = Crew.EvaluateMissingCrew(boat)

    local mySeated = Boat.GetAnySeatedBoat() == boat
    local myStanding = (not mySeated) and Boat.IsStandingOnDeck(boat)
    local amDriver = Boat.GetDrivenBoat() == boat
    local rideTag = mySeated and " [Sentado]" or (myStanding and " [De Pie]" or "")
    if waiting then
        local prefix = State.Crew.Braking and "Frenando | Esperando a" or "Esperando a"
        State.Crew.Status = string.format("%s %s (%ds)", prefix, table.concat(missing, ", "), math.ceil(rem))
    elseif yield then
        if yReason == "driving_now" then
            State.Crew.Status = string.format("Conduce %s (%.0fs)%s", tostring(yName), ySec, rideTag)
        else
            State.Crew.Status = string.format("Cedido a %s (%.0fs)", tostring(yName), ySec)
        end
    elseif amDriver then
        State.Crew.Status = (#aboard > 0)
            and string.format("Conduces tu (+%d)", #aboard)
            or "Conduces tu (Solo)"
    elseif mySeated then
        local _, _, myRole = Boat.GetConfirmedSeatPart()
        State.Crew.Status = "Abordo (" .. tostring(myRole or "Pasajero") .. ")"
    elseif myStanding then
        State.Crew.Status = "Abordo (De Pie en Cubierta)"
    else
        State.Crew.Status = (#aboard > 0)
            and string.format("Tripulacion: %d", #aboard)
            or "Solo"
    end
end

function Crew.FormatStatusCard()
    local boat = State.Crew.TrackedBoat or Boat.GetActiveTargetBoat()
    local fMode = tostring(Config.CrewFilterMode or "Cercania (Todos)")
    if fMode == "Seleccionados" then
        local selCount = 0
        for _, v in pairs(Config.CrewSelectedUserIds or {}) do
            if v == true then selCount = selCount + 1 end
        end
        fMode = string.format("Seleccionados (%d)", selCount)
    elseif fMode == "Solo Marines" and (LocalPlayer.Team and LocalPlayer.Team.Name ~= "Marines") then
        fMode = "Solo Marines (Eres Pirata!)"
    end
    if not boat or not boat.Parent then
        return string.format("Modo: %s | Aliado: %s\nBarco: Ninguno\nEstado: Sin barco activo", tostring(Config.BoatTargetMode), fMode)
    end
    local owner = Boat.ResolveBoatOwner(boat)
    local struct = Boat.ScanBoatStructure(boat, false)
    local disp = Boat.GetBoatDisplayName(boat)
    local names = {}
    for _, m in ipairs(State.Crew.AboardList or {}) do
        local tag = m.isDriver and " (Cond)" or (m.seated and (" (" .. m.seatRole .. ")") or "")
        table.insert(names, m.name .. tag)
    end
    local knownCount = 0
    local known = State.Crew.KnownCrew[boat]
    if type(known) == "table" then
        for _, rec in pairs(known) do
            if rec.confirmed then knownCount = knownCount + 1 end
        end
    end
    local crewLine = (#names > 0) and table.concat(names, ", ") or "Ninguno"
    local modeLine = Config.BoatTargetMode == "Seleccionado"
        and ("Sel: " .. disp)
        or tostring(Config.BoatTargetMode)
    local seatSummary = struct
        and string.format("%s | H:%d P:%d C:%d D:%d", struct.sizeTier, #struct.helms, #struct.passengers, #struct.gunners, #struct.deckSpots)
        or "?"
    local lastSeat = State.LastSeatResult
    local seatDiag = (lastSeat and lastSeat.boat == boat)
        and string.format("%s:%s", lastSeat.ok and "OK" or "ERR", tostring(lastSeat.reason))
        or "-"
    return string.format(
        "%s | Dueno: %s\nCasco: %s | Ult: %s\nAliado: %s\nEstado: %s\nAbordo: %s (Confirm: %d)",
        modeLine,
        tostring(owner.ownerName or "Libre"),
        seatSummary,
        seatDiag,
        fMode,
        tostring(State.Crew.Status),
        crewLine,
        knownCount
    )
end

function Boat.GetHelm(model)
    if not model then return nil end
    local struct = Boat.ScanBoatStructure(model, false)
    if struct and struct.helms and struct.helms[1] and struct.helms[1].part and struct.helms[1].part.Parent then
        return struct.helms[1].part
    end
    local bu = Boat.GetBoatUtil()
    if bu and type(bu.getHelm) == "function" then
        local ok, helm = pcall(bu.getHelm, model)
        if ok and helm then return helm end
    end
    return model:FindFirstChildOfClass("VehicleSeat") or model:FindFirstChild("VehicleSeat") or model.PrimaryPart
end

function Boat.SitOnHelm(model)
    if not model or not model.Parent then return false, "no_boat" end
    if Boat.GetDrivenBoat() == model then return true, "already_driving" end
    local struct = Boat.ScanBoatStructure(model, false)
    if not struct or #struct.helms == 0 then
        struct = Boat.ScanBoatStructure(model, true)
    end
    if struct and #struct.helms > 0 then
        local lastWhy = "no_helm"
        for _, helmEntry in ipairs(struct.helms) do
            if not helmEntry.disabled then
                local ok, why = Boat.AttemptSitOnEntry(model, helmEntry, true)
                if ok then return true, why end
                lastWhy = why or lastWhy
                if why == "occupied" or why == "cooldown" or why == "sit_blocked" or why == "seated_disabled" then
                    break
                end
            end
        end
        return false, lastWhy
    end
    -- Ultra-fallback if boat had no tagged helm part yet
    local fallbackHelm = Boat.GetHelm(model)
    if not fallbackHelm or not fallbackHelm:IsA("BasePart") then return false, "no_helm" end
    local ssu = Boat.GetServerSeatUtil()
    local isSrv = false
    if ssu and type(ssu.isSeatPart) == "function" then
        local okS, res = pcall(ssu.isSeatPart, fallbackHelm)
        isSrv = okS and res == true
    end
    return Boat.AttemptSitOnEntry(model, {
        part = fallbackHelm,
        role = "Helm",
        kind = "Vehicle",
        isServerSeat = isSrv,
        isLegacy = fallbackHelm:IsA("VehicleSeat") or fallbackHelm:IsA("Seat"),
        disabled = false,
        occupied = false,
    }, true)
end

function Boat.Dismount()
    local char, _, hum = Util.GetCharacter()
    if not char or not hum then return end
    local curSeat, isSrv = Boat.GetConfirmedSeatPart(char)
    local ssu = Boat.GetServerSeatUtil()
    if isSrv or (ssu and type(ssu.isServerSeated) == "function" and ssu.isServerSeated(char)) then
        local seatEv = Util.GetRemoteEvent("ServerSeat")
        if seatEv then pcall(function() seatEv:FireServer("Stand", nil) end) end
        if curSeat then
            local cd = (ssu and tonumber(ssu.RESIT_COOLDOWN)) or 3.0
            State.SeatCooldownUntil[curSeat] = math.max(State.SeatCooldownUntil[curSeat] or 0, os.clock() + cd)
        end
    end
    pcall(function() hum.Sit = false end)
    task.wait(0.1)
end

local PIRATE_TO_MARINE_BOAT = {
    PirateSloop = "MarineSloop",
    PirateBrigade = "MarineBrigade",
    PirateGrandBrigade = "MarineGrandBrigade",
}
local MARINE_TO_PIRATE_BOAT = {
    MarineSloop = "PirateSloop",
    MarineBrigade = "PirateBrigade",
    MarineGrandBrigade = "PirateGrandBrigade",
}

function Boat.ResolveBoatName(boatName)
    local name = boatName or Config.SelectedBoat
    if not name or name == "" then return name end
    local team = LocalPlayer.Team and LocalPlayer.Team.Name or ""
    if team == "Marines" and PIRATE_TO_MARINE_BOAT[name] then
        return PIRATE_TO_MARINE_BOAT[name]
    elseif team == "Pirates" and MARINE_TO_PIRATE_BOAT[name] then
        return MARINE_TO_PIRATE_BOAT[name]
    end
    return name
end

function Boat.GetNearestDealerNPC(fromPos, maxDist)
    local npcs = workspace:FindFirstChild("NPCs")
    if not npcs or not fromPos then return nil, nil, math.huge end
    local best, bestPos, bestDist = nil, nil, maxDist or math.huge
    for _, npc in ipairs(npcs:GetChildren()) do
        if npc.Name:match("Boat Dealer$") then
            local pos = Util.GetModelPivotPos(npc)
            if pos then
                local d = (pos - fromPos).Magnitude
                if d < bestDist then
                    best = npc
                    bestPos = pos
                    bestDist = d
                end
            end
        end
    end
    return best, bestPos, bestDist
end

function Boat.GetDealerCandidates(fromPos)
    local npcCands = {}
    local spawnCands = {}
    local function addNpc(container, srcName)
        if not container then return end
        for _, npc in ipairs(container:GetChildren()) do
            if npc.Name:match("Boat Dealer$") then
                local pos = Util.GetModelPivotPos(npc)
                if pos then
                    local dup = false
                    for _, ex in ipairs(npcCands) do
                        if (ex.pos - pos).Magnitude < 60 then dup = true; break end
                    end
                    if not dup then
                        table.insert(npcCands, {
                            kind = "npc",
                            src = srcName,
                            name = npc.Name,
                            pos = pos,
                            dist = fromPos and (pos - fromPos).Magnitude or 0,
                        })
                    end
                end
            end
        end
    end
    addNpc(workspace:FindFirstChild("NPCs"), "ws")
    addNpc(ReplicatedStorage:FindFirstChild("NPCs"), "rs")
    table.sort(npcCands, function(a, b) return a.dist < b.dist end)

    local worldOrigin = workspace:FindFirstChild("_WorldOrigin")
    local bs = worldOrigin and worldOrigin:FindFirstChild("BoatSpawns")
    if bs then
        for _, part in ipairs(bs:GetChildren()) do
            if part:IsA("BasePart") then
                local pos = part.Position
                local dup = false
                for _, ex in ipairs(npcCands) do
                    if (ex.pos - pos).Magnitude < 120 then dup = true; break end
                end
                if not dup then
                    for _, ex in ipairs(spawnCands) do
                        if (ex.pos - pos).Magnitude < 180 then dup = true; break end
                    end
                end
                if not dup then
                    table.insert(spawnCands, {
                        kind = "spawn",
                        src = "spawn",
                        name = "BoatSpawn",
                        pos = pos,
                        dist = fromPos and (pos - fromPos).Magnitude or 0,
                    })
                end
            end
        end
    end
    table.sort(spawnCands, function(a, b) return a.dist < b.dist end)

    local out = {}
    -- Prefer a real live/replicated Boat Dealer NPC within 1500st so we don't jump to a dealerless spawn
    local wsFirst = {}
    local rest = {}
    for _, c in ipairs(npcCands) do
        if c.src == "ws" and c.dist <= 1500 then
            table.insert(wsFirst, c)
        else
            table.insert(rest, c)
        end
    end
    for _, c in ipairs(spawnCands) do table.insert(rest, c) end
    table.sort(rest, function(a, b) return a.dist < b.dist end)
    for _, c in ipairs(wsFirst) do table.insert(out, c) end
    for _, c in ipairs(rest) do table.insert(out, c) end
    return out
end

function Boat.BuyBoat(boatName, opts)
    opts = type(opts) == "table" and opts or {}
    local name = Boat.ResolveBoatName(boatName or Config.SelectedBoat)
    if not name or name == "" then return false, nil end
    if State.BuyingBoat then return false, "busy" end
    if opts.fromAutoSail and Boat.FindOwnBoat() then return false, "already_owned" end
    if opts.fromAutoSail and State.AutoBuyBlockedBoats[name] then return false, State.AutoBuyBlockedBoats[name] end

    State.BuyingBoat = true
    local finalOk, finalCode = false, nil

    local function runBuy()
        local function tryInvoke()
            return Util.InvokeCommF("BuyBoat", name)
        end

        local function waitForSpawn()
            local deadline = os.clock() + 2.0
            while os.clock() < deadline and Util.IsAlive() do
                local b = Boat.FindOwnBoat()
                if b then return b end
                task.wait(0.15)
            end
            return Boat.FindOwnBoat()
        end

        local _, hrp = Util.GetCharacter()
        if not hrp then return false, nil end

        local attempts = {}
        local _, liveDealerPos, liveDealerDist = Boat.GetNearestDealerNPC(hrp.Position, 45)
        if opts.skipMove or (liveDealerPos and liveDealerDist <= 40) then
            table.insert(attempts, { kind = "here", pos = hrp.Position, dist = 0 })
        else
            local cands = Boat.GetDealerCandidates(hrp.Position)
            for i = 1, math.min(#cands, 3) do
                table.insert(attempts, cands[i])
            end
            if #attempts == 0 then
                table.insert(attempts, { kind = "here", pos = hrp.Position, dist = 0 })
            end
        end

        local lastR1, lastR2 = nil, nil
        for i, cand in ipairs(attempts) do
            if not Util.IsAlive() then return false, nil end
            if opts.fromAutoSail then
                if not Config.AutoSail then return false, "cancelled" end
                if Boat.FindOwnBoat() then return true, 1 end
            end

            if cand.kind ~= "here" then
                local moved, moveWhy = Util.SafeMoveTo(CFrame.new(cand.pos + Vector3.new(0, 3, 6)), { noShortcuts = true })
                if not moved then return false, moveWhy or "dealer_approach_failed" end
                local _, curHrp = Util.GetCharacter()
                if not curHrp then return false, nil end
                if opts.fromAutoSail and not Config.AutoSail then return false, "cancelled" end
                if opts.fromAutoSail and Boat.FindOwnBoat() then return true, 1 end

                -- If we traveled to a BoatSpawn, wait briefly for Blox Fruits to stream its Boat Dealer NPC
                if cand.kind == "spawn" then
                    local deadline = os.clock() + 1.5
                    local _, npcPos = Boat.GetNearestDealerNPC(curHrp.Position, 260)
                    while not npcPos and os.clock() < deadline and Util.IsAlive() do
                        if opts.fromAutoSail and not Config.AutoSail then return false, "cancelled" end
                        task.wait(0.15)
                        _, curHrp = Util.GetCharacter()
                        if not curHrp then return false, nil end
                        _, npcPos = Boat.GetNearestDealerNPC(curHrp.Position, 260)
                    end
                    if npcPos and (curHrp.Position - npcPos).Magnitude > 14 then
                        local moved, moveWhy = Util.SafeMoveTo(CFrame.new(npcPos + Vector3.new(0, 3, 6)), { noShortcuts = true })
                        if not moved then return false, moveWhy or "dealer_approach_failed" end
                        _, curHrp = Util.GetCharacter()
                    end
                end
                if curHrp then
                    Boat.StripBodyMovers(curHrp)
                end
                task.wait(0.25)
            end

            if opts.fromAutoSail and not Config.AutoSail then return false, "cancelled" end
            if opts.fromAutoSail and Boat.FindOwnBoat() then return true, 1 end

            local ok, r1, r2 = tryInvoke()
            if not ok then
                Util.Notify("Sea Events", "Error al comprar/spawnear: " .. tostring(name), 3)
                return false, nil
            end
            lastR1, lastR2 = r1, r2

            -- Exact return codes from DialoguesList.Library.boatPurchase (docId: 1763)
            if r1 == 1 then
                State.AutoBuyBlockedBoats[name] = nil
                waitForSpawn()
                Util.Notify("Sea Events", "Barco comprado/lanzado: " .. tostring(name), 3)
                return true, 1
            elseif r1 == 0 then
                Util.Notify("Sea Events", "Sin dinero suficiente para " .. tostring(name) .. ".", 4)
                return false, 0
            elseif r1 == 3 then
                State.AutoBuyBlockedBoats[name] = "GamePass"
                Util.Notify("Sea Events", "No posees el GamePass de " .. tostring(name) .. ".", 4)
                return false, 3
            elseif r1 == 4 then
                State.AutoBuyBlockedBoats[name] = "Bloqueado"
                Util.Notify("Sea Events", "Barco bloqueado: aun no puedes comprar " .. tostring(name) .. ".", 4)
                return false, 4
            elseif r1 == 2 then
                if i < #attempts then
                    task.wait(0.2)
                end
            else
                Util.Notify("Sea Events", "Respuesta BuyBoat (" .. tostring(name) .. "): " .. tostring(r1), 3)
                return r1 == true, r1
            end
        end

        if lastR1 == 2 then
            if lastR2 then
                Util.Notify("Sea Events", "Spawn obstruido por otro barco (" .. tostring(name) .. ").", 4)
            else
                Util.Notify("Sea Events", "No se encontro un Boat Dealer activo para " .. tostring(name) .. ".", 4)
            end
            return false, 2
        end
        return false, lastR1
    end

    local okRun, resOk, resCode = pcall(runBuy)
    State.BuyingBoat = false
    if okRun then
        finalOk, finalCode = resOk, resCode
    else
        warn("[Polar SeaEvents] BuyBoat error: " .. tostring(resOk))
    end
    return finalOk, finalCode
end

function Boat.QuoteRefit()
    local ok, cost, boatName = Util.InvokeCommF("RefitBoat", "Quote")
    if not ok then
        State.LastRefitQuote = "Error al cotizar"
        return nil, nil
    end
    if type(cost) == "number" and cost > 0 and type(boatName) == "string" then
        State.LastRefitQuote = string.format("%s: $%d", boatName, math.floor(cost))
        return cost, boatName
    end
    State.LastRefitQuote = "Sin refit disponible (no dockeado o HP lleno)"
    return 0, nil
end

function Boat.RefitBoat()
    local cost, boatName = Boat.QuoteRefit()
    if type(cost) ~= "number" or cost <= 0 then
        Util.Notify("Refit Boat", State.LastRefitQuote, 4)
        return false
    end
    -- Exact return codes from DialoguesList.Library u57 (docId: 1761)
    local ok, code = Util.InvokeCommF("RefitBoat", "Refit", cost)
    if not ok then
        Util.Notify("Refit Boat", "Error al invocar RefitBoat.", 3)
        return false
    end
    if code == 1 then
        State.LastRefitQuote = "Refiteado (" .. tostring(boatName) .. ")"
        Util.Notify("Refit Boat", "Barco refiteado con Beli: " .. tostring(boatName), 4)
        return true
    elseif code == 0 then
        Util.Notify("Refit Boat", "No tienes dinero suficiente ($" .. tostring(math.floor(cost)) .. ").", 4)
    elseif code == 2 then
        Util.Notify("Refit Boat", "Tu barco no esta dockeado aqui.", 4)
    elseif code == 3 then
        Util.Notify("Refit Boat", "El precio de refit cambio; vuelve a intentar.", 4)
    elseif code == 4 then
        Util.Notify("Refit Boat", "Tu barco no necesita refit.", 3)
    else
        Util.Notify("Refit Boat", "Codigo RefitBoat: " .. tostring(code), 3)
    end
    return false
end

function Boat.CheckUnlockedBoats()
    local ok, unlocked = Util.InvokeCommF("GetUnlockables", "BoatDealer")
    if not ok or type(unlocked) ~= "table" then
        Util.Notify("Barcos", "No se pudieron consultar los barcos desbloqueados.", 3)
        return nil
    end
    local names = {}
    for k, v in pairs(unlocked) do
        if v == true then table.insert(names, tostring(k)) end
    end
    table.sort(names)
    local msg = (#names > 0) and table.concat(names, ", ") or "Ninguno especial"
    Util.Notify("Barcos Desbloqueados", msg, 5)
    return unlocked
end

function Boat.GetSailingTelemetry()
    local info = {
        fuelKind = nil,
        fuel = nil,
        lift = 0,
        liftVel = 0,
        boostCooldown = 0,
        cruise = 0,
        cruiseBonusPct = 0,
        windBoost = 0,
        speed = 0,
        signedSpeed = 0,
        maxSpeed = 0,
        mode = "N/A",
        hasBooster = false,
        hasBoiler = false,
    }
    local bc = Boat.GetBoatController()
    if not bc then return info end

    if type(bc.getSailing) == "function" then
        local ok, sailing, params = pcall(bc.getSailing)
        if ok and type(sailing) == "table" and type(params) == "table" then
            info.hasBooster = (params.booster ~= nil)
            info.hasBoiler = (params.booster == nil and params.boiler ~= nil)
            if info.hasBooster then
                info.fuelKind = "Booster"
            elseif info.hasBoiler then
                info.fuelKind = "Boiler"
            end
            info.fuel = tonumber(sailing.fuel)
            info.lift = tonumber(sailing.lift) or 0
            info.liftVel = tonumber(sailing.liftVel) or 0
            info.boostCooldown = tonumber(sailing.boostCooldown) or 0
            info.cruise = tonumber(sailing.cruise) or 0
            info.cruiseBonusPct = math.floor(20 * info.cruise * info.cruise * (3 - info.cruise * 2) + 0.5)
            info.windBoost = tonumber(sailing.windBoost) or 0
            info.speed = tonumber(sailing.speed) or 0
            info.signedSpeed = info.speed
            info.steer = tonumber(sailing.steer) or 0
            info.mode = tostring(sailing.mode or "Active")
            local driven = Boat.GetDrivenBoat()
            if driven then
                if type(bc.getVelocity) == "function" then
                    local okV, v = pcall(bc.getVelocity, driven)
                    if okV and typeof(v) == "Vector3" then
                        local vMag = math.sqrt(v.X * v.X + v.Z * v.Z)
                        if vMag > math.abs(info.speed) then info.speed = vMag end
                        info.velocity = v
                    end
                end
                if type(bc.getMaxSpeed) == "function" then
                    local okM, ms = pcall(bc.getMaxSpeed, driven)
                    if okM and type(ms) == "number" then info.maxSpeed = ms end
                end
            end
            return info
        end
    end

    if type(bc.getAboard) == "function" then
        local ok, aboard, params = pcall(bc.getAboard)
        if ok and type(aboard) == "table" and type(params) == "table" then
            if params.booster == nil and params.boiler ~= nil then
                info.hasBoiler = true
                info.fuelKind = "Boiler"
                info.fuel = tonumber(aboard.fuel)
                info.cruise = tonumber(aboard.cruise) or 0
                info.cruiseBonusPct = math.floor(20 * info.cruise * info.cruise * (3 - info.cruise * 2) + 0.5)
                info.windBoost = tonumber(aboard.windBoost) or 0
                info.speed = tonumber(aboard.speed) or 0
                info.signedSpeed = info.speed
                info.mode = tostring(aboard.mode or "Active")
            end
        end
    end
    return info
end

function Boat.GetFuelInfo()
    local tel = Boat.GetSailingTelemetry()
    return tel.fuelKind, tel.fuel
end

function Boat.UpdateAutoBoost(wantEnabled, navDecision)
    if not wantEnabled then
        State.LastBoostReason = "Apagado"
        Boat.SetBoost(false)
        return
    end

    local tel = Boat.GetSailingTelemetry()

    -- Warn once when Boiler runs low (at 0% fuel speed drops to 0.55x)
    if tel.fuelKind == "Boiler" and type(tel.fuel) == "number" then
        if tel.fuel <= 0.20 and not State.BoilerLowWarned then
            State.BoilerLowWarned = true
            Util.Notify("Boiler", "Fuel bajo (<=20%). Al 0% la velocidad baja a 0.55x.", 4)
        elseif tel.fuel > 0.35 then
            State.BoilerLowWarned = false
        end
        State.LastBoostReason = "Boiler (auto)"
        Boat.SetBoost(false)
        return
    end

    if tel.fuelKind == "Booster" and type(tel.fuel) == "number" then
        -- Never engage while Frozen/Stunned/Capsized/Sinking
        if tel.mode ~= "Active" and tel.mode ~= "Piloted" then
            State.LastBoostReason = "Modo: " .. tostring(tel.mode)
            Boat.SetBoost(false)
            return
        end

        local fuel = tel.fuel
        local lift = tel.lift
        local cd = tel.boostCooldown
        local rearmFuel = math.clamp(tonumber(Config.BoostRearmFuel) or 0.25, 0.10, 0.95)
        local maxLift = math.clamp(tonumber(Config.BoostMaxLift) or 14, 2, 200)
        local mode = Config.BoostMode or "Anti-Glide (Optimo)"

        -- Navigation flight-dodge overrides (Sentinel climb-over or wall suppression)
        if type(navDecision) == "table" then
            if navDecision.suppressBoost then
                State.LastBoostReason = "Evasion (giro/muro)"
                Boat.SetBoost(false)
                return
            end
            if navDecision.flightBoost then
                if State.SailBoost then
                    if fuel <= 0.05 then
                        State.LastBoostReason = "Recargando (fuel)"
                        Boat.SetBoost(false)
                    else
                        State.LastBoostReason = string.format("Vuelo evasivo (%.0fst)", lift)
                        Boat.SetBoost(true)
                    end
                elseif cd > 0 then
                    State.LastBoostReason = "Cooldown vuelo (" .. tostring(cd) .. "t)"
                    Boat.SetBoost(false)
                elseif fuel >= 0.14 then
                    State.LastBoostReason = string.format("Subiendo (%.0f->%.0fst)", lift, navDecision.flightTargetLift or maxLift)
                    Boat.SetBoost(true)
                else
                    State.LastBoostReason = "Fuel insuficiente (giro)"
                    Boat.SetBoost(false)
                end
                return
            end
        end

        if mode == "Vuelo Evasivo (Sentinel)" then
            -- Keep fuel reserved for dodging obstacles; only gentle cruise boost in wide open water
            local openStraight = type(navDecision) == "table" and navDecision.openStraight == true
            if State.SailBoost then
                if fuel <= 0.55 or lift >= math.min(maxLift, 12) or not openStraight then
                    State.LastBoostReason = "Reserva Sentinel"
                    Boat.SetBoost(false)
                else
                    State.LastBoostReason = "Crucero Sentinel"
                    Boat.SetBoost(true)
                end
            else
                if cd == 0 and lift <= 0.1 and fuel >= 0.85 and openStraight then
                    State.LastBoostReason = "Crucero Sentinel"
                    Boat.SetBoost(true)
                else
                    State.LastBoostReason = string.format("Reserva (%d%%)", math.floor(fuel * 100 + 0.5))
                    Boat.SetBoost(false)
                end
            end
            return
        end

        if State.SailBoost then
            -- Active hold checks: release cleanly to prevent empty stall or excess glide
            if fuel <= 0.05 then
                State.LastBoostReason = "Recargando (fuel)"
                Boat.SetBoost(false)
            elseif mode == "Anti-Glide (Optimo)" and lift >= maxLift then
                State.LastBoostReason = "Descendiendo (Anti-Glide)"
                Boat.SetBoost(false)
            elseif mode == "Ras de Agua (Zero Glide)" and lift > 0.5 then
                State.LastBoostReason = "Ras de agua (bajando)"
                Boat.SetBoost(false)
            else
                State.LastBoostReason = "Activo"
                Boat.SetBoost(true)
            end
        else
            -- Re-arm guards verified against Sim.Booster:
            --   1) cd == 0 avoids hidden 2x burn penalty (0 < boostCooldown < 15 ticks)
            --   2) lift == 0 required because Sim.Booster.step blocks recharge while airborne
            if cd > 0 then
                State.LastBoostReason = "Cooldown (" .. tostring(cd) .. "t)"
                Boat.SetBoost(false)
            elseif lift > 0.1 then
                State.LastBoostReason = "Planeando (" .. tostring(math.floor(lift)) .. "st)"
                Boat.SetBoost(false)
            elseif fuel < rearmFuel then
                State.LastBoostReason = string.format("Recargando (%d%%)", math.floor(fuel * 100 + 0.5))
                Boat.SetBoost(false)
            else
                State.LastBoostReason = "Activo"
                Boat.SetBoost(true)
            end
        end
        return
    end

    if tel.fuelKind == nil then
        State.LastBoostReason = "Legacy"
        Boat.SetBoost(true)
    else
        State.LastBoostReason = "N/A"
        Boat.SetBoost(false)
    end
end

function Boat.InstallInputHook()
    local inputMod = Boat.GetBoatInput()
    if not inputMod or type(inputMod.sampleAxes) ~= "function" then
        return false
    end
    -- Save the TRUE unhooked game function globally so hot-reloads never stack hooks!
    if not getgenv()._PolarTrueOrigSampleAxes then
        local src = debug and debug.info and debug.info(inputMod.sampleAxes, "s") or ""
        if src ~= "loadstring" then
            getgenv()._PolarTrueOrigSampleAxes = inputMod.sampleAxes
        end
    end
    if State.InputHooked then return true end
    local origSampleAxes = getgenv()._PolarTrueOrigSampleAxes or inputMod.sampleAxes
    State.InputModule = inputMod
    State.OriginalSampleAxes = origSampleAxes
    inputMod.sampleAxes = function(...)
        if Util.IsAlive() and Config.AutoSail and not State.ActiveCombat and not State.ActiveIslandTask and not State.ActiveRepair then
            local driven = Boat.GetDrivenBoat()
            if driven then
                return math.clamp(State.SailThrottle, -1, 1), math.clamp(State.SailSteer, -1, 1)
            end
        end
        return origSampleAxes(...)
    end
    State.InputHooked = true
    return true
end

function Boat.StopDrivingNow()
    Config.AutoSail = false
    State.SailThrottle = 0
    State.SailSteer = 0
    State.SailBoost = false
    local inputMod = State.InputModule or Boat.GetBoatInput()
    local trueOrig = getgenv()._PolarTrueOrigSampleAxes or State.OriginalSampleAxes
    if inputMod and trueOrig then
        pcall(function() inputMod.sampleAxes = trueOrig end)
    end
    if inputMod and type(inputMod.setBoostPressed) == "function" then
        pcall(inputMod.setBoostPressed, false)
    end
    -- Also zero any legacy VehicleSeat throttle/steer immediately
    local driven = Boat.GetDrivenBoat() or Boat.FindOwnBoat()
    if driven then
        local helm = Boat.GetHelm(driven)
        if helm and helm:IsA("VehicleSeat") then
            pcall(function()
                helm.ThrottleFloat = 0
                helm.SteerFloat = 0
                helm.Throttle = 0
                helm.Steer = 0
            end)
        end
    end
    State.InputHooked = false
    State.OriginalSampleAxes = nil
    if Hazards and Hazards.Nav and type(Hazards.Nav.Reset) == "function" then
        Hazards.Nav.Reset()
    end
    if State.AutoSailToggle and type(State.AutoSailToggle.Set) == "function" then
        pcall(function() State.AutoSailToggle:Set(false) end)
    end
end

function Boat.RestoreInputHook()
    local inputMod = State.InputModule or Boat.GetBoatInput()
    local trueOrig = getgenv()._PolarTrueOrigSampleAxes or State.OriginalSampleAxes
    if inputMod and trueOrig then
        pcall(function()
            inputMod.sampleAxes = trueOrig
        end)
        pcall(function()
            if type(inputMod.setBoostPressed) == "function" then
                inputMod.setBoostPressed(false)
            end
        end)
    end
    local driven = Boat.GetDrivenBoat()
    if driven then
        local helm = Boat.GetHelm(driven)
        if helm and helm:IsA("VehicleSeat") then
            pcall(function()
                helm.ThrottleFloat = 0
                helm.SteerFloat = 0
                helm.Throttle = 0
                helm.Steer = 0
            end)
        end
    end
    State.InputHooked = false
    State.OriginalSampleAxes = nil
    State.SailThrottle = 0
    State.SailSteer = 0
    State.SailBoost = false
end

function Boat.SetBoost(enabled)
    local inputMod = Boat.GetBoatInput()
    if inputMod and type(inputMod.setBoostPressed) == "function" then
        pcall(inputMod.setBoostPressed, enabled == true)
    end
    State.SailBoost = enabled == true
end

-- ==============================================================================
-- WORLD HAZARDS & SMART STEERING (RogueWaves, Twisters, Vortices, Islands)
-- ==============================================================================
-- (Hazards forward-declared near line 824 so Boat.ForceStopAndRestore can reset nav cleanly)

function Hazards.GetSummary(x, z)
    local sw = Util.GetSeaWaves()
    local now = workspace:GetServerTimeNow()
    local counts = { rogue = 0, twister = 0, vortex = 0, storm = 0, blizzard = 0 }
    if not sw then return counts end

    pcall(function()
        if sw.RogueWaves and type(sw.RogueWaves.getWaves) == "function" then
            for _, w in ipairs(sw.RogueWaves.getWaves()) do
                if sw.RogueWaves.isActive(w, now) then
                    counts.rogue = counts.rogue + 1
                end
            end
        end
    end)
    pcall(function()
        if sw.Twisters and type(sw.Twisters.getTwisters) == "function" then
            for _, tw in ipairs(sw.Twisters.getTwisters()) do
                if sw.Twisters.isActive(tw, now) then
                    counts.twister = counts.twister + 1
                end
            end
        end
    end)
    pcall(function()
        if sw.Vortices and type(sw.Vortices.getVortices) == "function" then
            for _, v in ipairs(sw.Vortices.getVortices()) do
                if sw.Vortices.isActive(v, now) then
                    counts.vortex = counts.vortex + 1
                end
            end
        end
    end)
    pcall(function()
        if sw.Storms and type(sw.Storms.getStorms) == "function" then
            counts.storm = #sw.Storms.getStorms()
        end
    end)
    pcall(function()
        if sw.Blizzards and type(sw.Blizzards.getBlizzards) == "function" then
            counts.blizzard = #sw.Blizzards.getBlizzards()
        end
    end)
    return counts
end

function Hazards.ComputeAvoidance(pos)
    local rx, rz = 0, 0
    if not Config.AvoidHazards then
        return rx, rz
    end
    local sw = Util.GetSeaWaves()
    local now = workspace:GetServerTimeNow()
    local px, pz = pos.X, pos.Z

    -- 1. Avoid Twisters
    if sw and sw.Twisters and type(sw.Twisters.getTwisters) == "function" then
        pcall(function()
            for _, tw in ipairs(sw.Twisters.getTwisters()) do
                if sw.Twisters.isActive(tw, now) then
                    local tx, tz = sw.Twisters.position(tw, now)
                    local dx, dz = px - tx, pz - tz
                    local dist = math.sqrt(dx * dx + dz * dz)
                    local safeR = (tw.radius or 140) + 180
                    if dist < safeR and dist > 1 then
                        local w = ((safeR - dist) / safeR) * 2.5
                        rx = rx + (dx / dist) * w
                        rz = rz + (dz / dist) * w
                    end
                end
            end
        end)
    end

    -- 2. Avoid Vortices
    if sw and sw.Vortices and type(sw.Vortices.getVortices) == "function" then
        pcall(function()
            for _, v in ipairs(sw.Vortices.getVortices()) do
                if sw.Vortices.isActive(v, now) then
                    local dx, dz = px - v.x, pz - v.z
                    local dist = math.sqrt(dx * dx + dz * dz)
                    local safeR = (v.radius or 220) + 160
                    if dist < safeR and dist > 1 then
                        local w = ((safeR - dist) / safeR) * 2.8
                        rx = rx + (dx / dist) * w
                        rz = rz + (dz / dist) * w
                    end
                end
            end
        end)
    end

    -- 3. Avoid Rogue Waves (steer laterally around crest)
    if sw and sw.RogueWaves and type(sw.RogueWaves.getWaves) == "function" then
        pcall(function()
            for _, wave in ipairs(sw.RogueWaves.getWaves()) do
                if sw.RogueWaves.isActive(wave, now) then
                    local wx, wz = sw.RogueWaves.center(wave, now)
                    local dx, dz = px - wx, pz - wz
                    local dist = math.sqrt(dx * dx + dz * dz)
                    local safeR = (wave.length or 900) * 0.65 + 220
                    if dist < safeR and dist > 1 then
                        -- Lateral tangent perpendicular to wave travel direction
                        local tx, tz = -wave.dirZ, wave.dirX
                        if (dx * tx + dz * tz) < 0 then
                            tx, tz = -tx, -tz
                        end
                        local w = ((safeR - dist) / safeR) * 2.2
                        rx = rx + tx * w
                        rz = rz + tz * w
                    end
                end
            end
        end)
    end

    -- 4. Avoid Islands via SeaChart.Isles
    local islesMod = Util.SafeRequire("SeaChartIsles", function()
        return gameRequire(ReplicatedStorage.React.Components.SeaChart.Isles)
    end)
    if islesMod and type(islesMod.get) == "function" then
        pcall(function()
            local list = islesMod.get(px, pz, 1400)
            for _, isle in ipairs(list) do
                local dx, dz = px - isle.x, pz - isle.z
                local dist = math.sqrt(dx * dx + dz * dz)
                local safeR = math.max(isle.width or 200, isle.depth or 200) * 0.6 + 210
                if dist < safeR and dist > 1 then
                    local w = ((safeR - dist) / safeR) * 3.0
                    rx = rx + (dx / dist) * w
                    rz = rz + (dz / dist) * w
                end
            end
        end)
    end

    return rx, rz
end

function Hazards.DesiredHeadingVector(pos)
    -- Clicked 3D Map Waypoint takes priority over Auto Danger Zone / cardinal modes!
    local m3d = getgenv().PolarSeaMap3D
    if m3d and m3d.State and m3d.State.Waypoint then
        local wp = m3d.State.Waypoint
        local dx, dz = wp.x - pos.X, wp.z - pos.Z
        local d = math.sqrt(dx * dx + dz * dz)
        if d <= 125 then
            if type(m3d.ClearWaypoint) == "function" then m3d.ClearWaypoint(true) end
            return 0, 0
        end
        return dx / d, dz / d
    end

    local mode = Config.HeadingMode
    if mode == "Norte (-Z)" then return 0, -1 end
    if mode == "Sur (+Z)" then return 0, 1 end
    if mode == "Este (+X)" then return 1, 0 end
    if mode == "Oeste (-X)" then return -1, 0 end

    if mode == "Patrullar Circulo" then
        State.PatrolAngle = (State.PatrolAngle + 0.008) % (math.pi * 2)
        return math.cos(State.PatrolAngle), math.sin(State.PatrolAngle)
    end

    -- Auto Danger Zone: drive DEEP into the requested Danger ring (especially Level 6!)
    -- instead of turning sideways on the Level 5/6 threshold border.
    local info = Util.GetDangerInfo(pos.X, pos.Z)
    local distFromOrigin = math.sqrt(pos.X * pos.X + pos.Z * pos.Z)
    local ox, oz = 0, -1
    if distFromOrigin > 1 then
        ox, oz = pos.X / distFromOrigin, pos.Z / distFromOrigin
    end

    local lvl = info.level or 0
    local rawDanger = (info.percent or 0) * 6 -- 0..600 scale matching SOFT_CAP = 600
    local sw = Util.GetSeaWaves()
    if sw and type(sw.getDanger) == "function" then
        local okD, rd = pcall(sw.getDanger, pos.X, pos.Z)
        if okD and type(rd) == "number" and rd == rd then
            rawDanger = rd * 600
        end
    end
    local toRim = math.huge
    local sm = (Hazards.Nav and Hazards.Nav.GetSeaMap and Hazards.Nav.GetSeaMap()) or nil
    if sm and type(sm.toRim) == "function" then
        local okR, tr = pcall(sm.toRim, pos.X, pos.Z)
        if okR and type(tr) == "number" and tr == tr then toRim = tr end
    end

    local target = Config.TargetDanger or 5
    local tx, tz = -oz, ox -- consistent clockwise tangential unit vector
    if target >= 6 then
        if toRim < 2800 then
            -- Smooth blend from deep Lv6 tangent sweep to safe inward-tangent pull (zero sudden snap!)
            local a = math.clamp((2800 - toRim) / 1400, 0, 1)
            local s = a * a * (3 - 2 * a)
            local rx = (0.52 * (1 - s) + (-0.68) * s)
            local rt = (0.85 * (1 - s) + 0.73 * s)
            local dx, dz = ox * rx + tx * rt, oz * rx + tz * rt
            local m = math.sqrt(dx * dx + dz * dz)
            return dx / m, dz / m
        elseif rawDanger <= 525 then
            -- Push STRAIGHT DEEP into full Danger 6!
            return ox, oz
        else
            -- Smoothstep blend 525 -> 592 into deep Lv6 sweeping spiral (eliminates 53-deg snap at 588!)
            local a = math.clamp((rawDanger - 525) / 67, 0, 1)
            local s = a * a * (3 - 2 * a)
            local rad = 1.0 - s * 0.48
            local tan = s * 0.854
            local dx, dz = ox * rad + tx * tan, oz * rad + tz * tan
            local m = math.sqrt(dx * dx + dz * dz)
            return dx / m, dz / m
        end
    end

    -- Target ring midpoints (cuts: 0, 80, 160, 240, 300, 400, 500, 600)
    -- Smooth proportional radial-tangent spiral (eliminates 90-deg jumps at ring boundaries!)
    local ringMid = { [1] = 120, [2] = 200, [3] = 270, [4] = 350, [5] = 450 }
    local mid = ringMid[target] or 450
    local err = math.clamp((mid - rawDanger) / 48, -1, 1)
    local tan = math.sqrt(math.max(1 - err * err, 0))
    local dx, dz = ox * err + tx * tan, oz * err + tz * tan
    local m = math.sqrt(dx * dx + dz * dz)
    if m > 0.001 then return dx / m, dz / m end
    return ox, oz
end

-- ==============================================================================
-- MEGA SMART BOAT NAVIGATION ENGINE (DWA Arcs + OBB SeaFormations + SeaMap + Sentinel)
-- ==============================================================================
Hazards.Nav = {}

local NAV_TURN_RADIUS_OVERRIDES = {
    Dinghy = 56,
    HarborDinghy = 56,
    PirateSloop = 92,
    MarineSloop = 89,
}

local NAV_HEAVY_NAMES = {
    PirateGrandBrigade = true,
    MarineGrandBrigade = true,
    ["Beast Hunter"] = true,
    Guardian = true,
    Lantern = true,
    Brig = true,
}

local NAV_SENTINEL_BOOSTER = {
    thrust = 90,
    climb = 60,
    ceiling = 220,
    fall = 30,
    glide = 9,
    seconds = 4,
    recharge = 8,
    surge = 0.35,
    pitch = 14,
}

-- Verified from ReplicatedStorage.Modules.Boats.Config & Sim.Steering:
-- Boats without fixed turnRadius (Beast Hunter, Grand Brigade, Sentinel, etc.) have
-- INPUT_THRESHOLD = 0.50: any |steer| < 0.50 is DEAD (decays sailing.steer straight to 0)!
local NAV_STEER_CANDIDATES = {
    0, -0.54, 0.54, -0.66, 0.66, -0.78, 0.78, -0.90, 0.90, -1.0, 1.0,
}

function Hazards.Nav.QuantizeSteerInput(rawSteer, liveYawRate, hasFixedTR)
    local a = math.abs(rawSteer or 0)
    if hasFixedTR then
        if a < 0.06 then return 0 end
        return math.clamp(rawSteer, -1, 1)
    end
    -- Boats with Sim.Steering integrator (INPUT_THRESHOLD = 0.50)
    if a < 0.055 then
        -- Counter-steer briefly only if rudder is swinging strongly past straight
        if liveYawRate and math.abs(liveYawRate) > 0.22 then
            return (liveYawRate > 0) and -0.54 or 0.54
        end
        return 0
    end
    -- Coast smoothly if small angle error & rudder already turning nicely in that direction
    if a < 0.14 and liveYawRate and (liveYawRate * rawSteer) > 0.06 then
        return 0
    end
    local sign = (rawSteer >= 0) and 1 or -1
    -- Strictly map [0.055 .. 1.0] -> [0.54 .. 1.0] so EVERY turn command clears INPUT_THRESHOLD=0.50!
    local mag = math.clamp(0.54 + ((a - 0.055) / 0.945) * 0.46, 0.54, 1.0)
    return sign * mag
end

-- Local module helpers (zero dependency on `Intel`, which is declared later in this file)
function Hazards.Nav.GetSeaMap()
    return Util.SafeRequire("SeaMap", function()
        return gameRequire(ReplicatedStorage.Modules.World.SeaMap)
    end)
end

function Hazards.Nav.GetSeaFalls()
    return Util.SafeRequire("SeaFalls", function()
        return gameRequire(ReplicatedStorage.Modules.World.SeaFalls)
    end)
end

function Hazards.Nav.GetSeaFormations()
    return Util.SafeRequire("SeaFormations", function()
        return gameRequire(ReplicatedStorage.Modules.World.SeaFormations)
    end)
end

function Hazards.Nav.GetRockLayout()
    return Util.SafeRequire("RockGeneratorLayout", function()
        return gameRequire(ReplicatedStorage.RockGenerator.Layout)
    end)
end

function Hazards.Nav.GetSimSteering()
    return Util.SafeRequire("SimSteering", function()
        return gameRequire(ReplicatedStorage.Modules.Boats.Sim.Steering)
    end)
end

-- Lazy loader for Polar 3D Tactical Maritime Map & Spatial Index (polar_sea_map3d.lua)
function Hazards.Nav.GetMap3D()
    local existing = getgenv().PolarSeaMap3D or (Polar and Polar.SeaMap3D)
    if existing and type(existing.Render) == "function" and existing.State and existing.State.Alive == true then
        return existing
    end
    -- Purge stale/cleaned-up zombie Map3D reference before loading fresh instance
    if existing then
        if type(existing.Cleanup) == "function" then pcall(existing.Cleanup) end
        getgenv().PolarSeaMap3D = nil
        if Polar then Polar.SeaMap3D = nil end
    end
    if State.Nav._map3dLoading then return nil end
    State.Nav._map3dLoading = true
    local loaded = nil
    if type(getgenv().PolarLoadScript) == "function" then
        local ok, res = getgenv().PolarLoadScript("polar_sea_map3d.lua")
        if ok then loaded = res or getgenv().PolarSeaMap3D end
    end
    if not loaded and not getgenv().PolarForceRemote and isfile and readfile then
        pcall(function()
            if isfile("polar_sea_map3d.lua") then
                loaded = loadstring(readfile("polar_sea_map3d.lua"))()
            end
        end)
    end
    if not loaded then
        pcall(function()
            local base = getgenv().PolarBaseURL or "https://raw.githubusercontent.com/polarzhub/polarhub/refs/heads/main/"
            local buster = getgenv().PolarCacheBuster or ("?t=" .. tostring(os.time()))
            loaded = loadstring(game:HttpGet(base .. "polar_sea_map3d.lua" .. buster))()
        end)
    end
    if loaded then
        Polar.SeaMap3D = loaded
        getgenv().PolarSeaMap3D = loaded
    end
    State.Nav._map3dLoading = false
    return loaded
end

function Hazards.Nav.FmtMeters(studs)
    local scl = Util.SafeRequire("SeaChartLogic", function()
        return gameRequire(ReplicatedStorage.React.Components.SeaChart.Logic)
    end)
    if scl and type(scl.meters) == "function" then
        local ok, txt = pcall(scl.meters, studs)
        if ok and type(txt) == "string" and txt ~= "" then
            return txt
        end
    end
    local m = math.floor(math.max(tonumber(studs) or 0, 0) / 10)
    if m >= 1000 then
        return string.format("%.1fkm", m / 1000)
    end
    return tostring(m) .. "m"
end

function Hazards.Nav.Reset()
    local nav = State.Nav
    nav.LastSteer = 0
    nav.CommitSide = 0
    nav.CommitUntil = 0
    nav.ClearHoldAt = 0
    nav.RibbonHoldUntil = 0
    nav.ReverseUntil = 0
    nav.ReverseSteer = 1
    nav.FlightActive = false
    nav.FlightTargetLift = 0
    nav.FlightClearTicks = 0
    nav.StatusText = "Libre"
    nav.DetailText = ""
    nav.LastFreeDist = 0
    nav.LastGapDist = nil
    nav.LastThrottle = 0
    nav.LastMode = "Idle"
    nav.ProgressPos = nil
    nav.ProgressAt = 0
    nav.HarborExitDirX = nil
    nav.HarborExitDirZ = nil
    nav.HarborExitAt = 0
    nav.HarborPath = nil
    nav.HarborPathIdx = 1
    nav.HarborPathAt = 0
    nav.HarborPathGoalDist = 0
end

function Hazards.Nav.NotifyConfigChanged(reason)
    local nav = State.Nav
    nav.CommitSide = 0
    nav.CommitUntil = 0
    nav.RibbonHoldUntil = 0
    nav.ClearHoldAt = 0
    if reason == "Layers" or reason == "Margin" or reason == "AvoidHazards" then
        nav.HarborPath = nil
        nav.HarborPathIdx = 1
    end
    local m3d = getgenv().PolarSeaMap3D
    if m3d then
        if type(m3d.InvalidateRoute) == "function" then
            pcall(m3d.InvalidateRoute, reason or "Config")
        end
        if type(m3d.IsOpen) == "function" and m3d.IsOpen() and type(m3d.Render) == "function" then
            pcall(function() m3d.State.LastRenderAt = 0; m3d.Render() end)
        end
    end
end

function Hazards.Nav.GetRaycastParams(boat)
    local nav = State.Nav
    local char = LocalPlayer.Character
    local now = os.clock()
    if nav.RayParams and nav.RayBoat == boat and nav.RayChar == char and (now - nav.RayBuiltAt) < 1.5 then
        return nav.RayParams
    end
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.RespectCanCollide = true
    params.IgnoreWater = true
    local excl = {}
    if boat then table.insert(excl, boat) end
    if char then table.insert(excl, char) end
    if State.WaterPad then table.insert(excl, State.WaterPad) end
    local folderNames = {
        "Enemies", "SeaBeasts", "Characters", "Effects",
        "Boats", "Projectiles", "_WorldOrigin", "WaterWalkFloor",
    }
    for _, fname in ipairs(folderNames) do
        local f = workspace:FindFirstChild(fname)
        if f then table.insert(excl, f) end
    end
    params.FilterDescendantsInstances = excl
    nav.RayParams = params
    nav.RayBoat = boat
    nav.RayChar = char
    nav.RayBuiltAt = now
    return params
end

-- Exact oriented rectangle (OBB) signed distance to a SeaFormations footprint.
-- Verified live: (fp.lx, fp.lz) aligns with halfZ; (-fp.lz, fp.lx) aligns with halfX.
function Hazards.Nav.FootprintDist(px, pz, fp)
    local dx, dz = px - fp.x, pz - fp.z
    local lx, lz = fp.lx, fp.lz
    local u = math.abs(dx * lx + dz * lz) - fp.halfZ
    local v = math.abs(dx * (-lz) + dz * lx) - fp.halfX
    local ox = (u > 0) and u or 0
    local oz = (v > 0) and v or 0
    if ox > 0 or oz > 0 then
        return math.sqrt(ox * ox + oz * oz)
    end
    return (u > v) and u or v
end

-- Compute normalized gradient pointing toward open ocean (+SeaMap.toShore)
function Hazards.Nav.SampleShoreGradient(sm, px, pz)
    if not sm or type(sm.toShore) ~= "function" then return nil, 0, 0 end
    local ok0, d0 = pcall(sm.toShore, px, pz)
    if not ok0 or type(d0) ~= "number" or d0 ~= d0 then return nil, 0, 0 end
    local step = 160
    local okE, dE = pcall(sm.toShore, px + step, pz)
    local okW, dW = pcall(sm.toShore, px - step, pz)
    local okS, dS = pcall(sm.toShore, px, pz + step)
    local okN, dN = pcall(sm.toShore, px, pz - step)
    if not (okE and okW and okS and okN) then return d0, 0, 0 end
    local gx = (dE or d0) - (dW or d0)
    local gz = (dS or d0) - (dN or d0)
    local gm = math.sqrt(gx * gx + gz * gz)
    if gm > 0.001 then
        return d0, gx / gm, gz / gm
    end
    return d0, 0, 0
end

function Hazards.Nav.GetBoatProfile(boat, root, tel)
    local nav = State.Nav
    local cached = nav.HullCache[boat]
    local rawParams = nil
    local bc = Boat.GetBoatController()
    if bc and type(bc.getSailing) == "function" then
        local driven = Boat.GetDrivenBoat()
        if driven == boat then
            local ok, _, p = pcall(bc.getSailing)
            if ok and type(p) == "table" then rawParams = p end
        end
    end

    if not cached then
        local modelW, modelH, modelL = 26, 26, 68
        local centerFwd = 0
        local frontOff, backOff = nil, nil
        local gotSize = false

        -- 1. Live Sim modelSize / BoatModelSize attribute (exact)
        local modelSize = (rawParams and typeof(rawParams.modelSize) == "Vector3") and rawParams.modelSize or nil
        if not modelSize then
            local attrSz = boat:GetAttribute("BoatModelSize")
            if typeof(attrSz) == "Vector3" then modelSize = attrSz end
        end
        if modelSize then
            modelW = math.clamp(modelSize.X, 12, 180)
            modelH = math.clamp(modelSize.Y, 14, 300)
            modelL = math.clamp(modelSize.Z, 24, 420)
            gotSize = true
        end

        -- 2. Center, Front, and Back offsets (exact formula from Sim.Collision.footprint!)
        local cOff = (rawParams and typeof(rawParams.centerOffset) == "Vector3") and rawParams.centerOffset or nil
        if not cOff then
            local attrOff = boat:GetAttribute("BoatCenterOffset")
            if typeof(attrOff) == "Vector3" then cOff = attrOff end
        end
        if cOff then
            centerFwd = -cOff.Z
        end
        frontOff = (rawParams and typeof(rawParams.frontOffset) == "Vector3") and rawParams.frontOffset or boat:GetAttribute("FrontOffset")
        backOff = (rawParams and typeof(rawParams.backOffset) == "Vector3") and rawParams.backOffset or boat:GetAttribute("BackOffset")

        -- 3. BoundingBox fallback aligned against helm RightVector / LookVector
        if not gotSize then
            local okBB, bbCF, bbSz = pcall(function() return boat:GetBoundingBox() end)
            if okBB and typeof(bbCF) == "CFrame" and typeof(bbSz) == "Vector3" then
                local rDot = math.abs(bbCF.RightVector:Dot(root.CFrame.RightVector))
                if rDot >= 0.7 then
                    modelW = math.clamp(bbSz.X, 12, 180)
                    modelL = math.clamp(bbSz.Z, 24, 420)
                else
                    modelW = math.clamp(bbSz.Z, 12, 180)
                    modelL = math.clamp(bbSz.X, 24, 420)
                end
                modelH = math.clamp(bbSz.Y, 14, 300)
                gotSize = true
            end
        end

        -- Exact Sim.Collision.footprint hull dimensions!
        -- Verified from ReplicatedStorage.Modules.Boats.Sim.Collision:
        --   Beast Hunter: modelSize.X=87.02 * (1 - 0.55) = 39.16st real hull width (NOT 87st sail yards!)
        --   PirateGrandBrigade: 98.48 * (1 - 0.40) = 59.09st real hull width!
        local width, length = modelW, modelL
        local bowOffset, sternOffset = modelL * 0.5, modelL * 0.5
        if typeof(frontOff) == "Vector3" and typeof(backOff) == "Vector3" then
            local fX = math.clamp(1 - frontOff.X, 0.20, 1.2)
            local bX = math.clamp(1 - backOff.X, 0.20, 1.2)
            local fZ = math.clamp(1 - frontOff.Z, 0.20, 1.3)
            local bZ = math.clamp(1 - backOff.Z * 0.75, 0.20, 1.3)
            width = math.clamp(modelW * math.min(fX, bX), 12, 130)
            local fwdLen = (modelL * 0.5) * fZ
            local backLen = (modelL * 0.5) * bZ
            length = math.clamp(fwdLen + backLen, 24, 380)
            -- Offset from helm to bow / stern along LookVector
            bowOffset = math.clamp(centerFwd + fwdLen, 20, length * 1.15)
            sternOffset = math.clamp(backLen - centerFwd, 18, length * 1.15)
        else
            centerFwd = math.clamp(centerFwd, -modelL * 0.45, modelL * 0.55)
            bowOffset = math.clamp(centerFwd + modelL * 0.5, modelL * 0.3, modelL * 0.95)
            sternOffset = math.clamp(modelL * 0.5 - centerFwd, 18, modelL * 0.85)
        end

        local heavy = (rawParams and rawParams.heavyDisplacement ~= nil) or NAV_HEAVY_NAMES[boat.Name] == true
        local fixedTR = (rawParams and tonumber(rawParams.turnRadius) and tonumber(rawParams.turnRadius) > 0) and tonumber(rawParams.turnRadius)
            or NAV_TURN_RADIUS_OVERRIDES[boat.Name]
        local baseTR = fixedTR or math.max(modelL * 0.7, 36)
        local effTR = heavy and (baseTR / 0.72) or baseTR

        cached = {
            width = width,
            halfWidth = width * 0.5,
            modelWidth = modelW,
            height = modelH,
            sweepHeight = math.clamp(modelH * 0.28, 18, 28),
            length = length,
            modelLength = modelL,
            halfLength = length * 0.5,
            centerFwd = centerFwd,
            bowOffset = bowOffset,
            sternOffset = sternOffset,
            heavy = heavy,
            baseTurnRadius = baseTR,
            turnRadius = effTR,
            fixedTR = fixedTR,
            torque = (rawParams and tonumber(rawParams.torque)) or 40,
            handling = (rawParams and rawParams.handling) or nil,
            boatName = boat.Name,
        }
        nav.HullCache[boat] = cached
    end

    local vel = (tel and typeof(tel.velocity) == "Vector3" and tel.velocity) or root.AssemblyLinearVelocity
    if bc and type(bc.getVelocity) == "function" then
        local okV, bv = pcall(bc.getVelocity, boat)
        if okV and typeof(bv) == "Vector3" and bv.Magnitude > vel.Magnitude then
            vel = bv
        end
    end
    local horizSpeed = math.sqrt(vel.X * vel.X + vel.Z * vel.Z)
    if tel and type(tel.speed) == "number" then
        local absTel = math.abs(tel.speed)
        if absTel > horizSpeed then horizSpeed = absTel end
    end
    local maxSpeed = (tel and type(tel.maxSpeed) == "number" and tel.maxSpeed > 1) and tel.maxSpeed or math.max(horizSpeed, 95)

    -- Compute effective turn radius using real Sim.Steering.turnRate when valid
    local effTurnR = cached.turnRadius
    if horizSpeed > 12 and cached.fixedTR and cached.fixedTR > 0 then
        local steerMod = Hazards.Nav.GetSimSteering()
        if steerMod and type(steerMod.turnRate) == "function" then
            local simP = {
                modelSize = Vector3.new(cached.width, cached.height, cached.length),
                maxSpeed = maxSpeed,
                turnRadius = cached.fixedTR,
                handling = (rawParams and rawParams.handling) or nil,
            }
            local okTR, yawRate = pcall(steerMod.turnRate, simP, { radiusScale = 1, turnScale = 1 }, horizSpeed)
            if okTR and type(yawRate) == "number" and yawRate == yawRate and yawRate > 0.08 then
                effTurnR = math.clamp(horizSpeed / yawRate, 32, 520)
            end
        end
    end

    local booster = nil
    if tel and tel.hasBooster then
        booster = {}
        local srcB = (rawParams and type(rawParams.booster) == "table") and rawParams.booster or nil
        for k, defV in pairs(NAV_SENTINEL_BOOSTER) do
            local v = srcB and tonumber(srcB[k]) or nil
            booster[k] = (v and v > 0) and v or defV
        end
    end

    -- SPEED_DECAY = 40, REVERSE_DIVISOR = 1.4 (from verified Modules.Boats.Config)
    -- Scale lookahead generously with speed & turn radius so giant walls & small rocks are dodged EARLY!
    local stopDist = (horizSpeed * horizSpeed) / (2 * 56) + cached.length * 0.35
    local lookahead = math.clamp(
        math.max(cached.length * 5.0 + 480, horizSpeed * 7.8 + stopDist + effTurnR * 1.5 + cached.bowOffset * 0.6),
        900,
        2600
    )

    return {
        width = cached.width,
        halfWidth = cached.halfWidth,
        height = cached.height,
        sweepHeight = cached.sweepHeight,
        length = cached.length,
        halfLength = cached.halfLength,
        centerFwd = cached.centerFwd,
        bowOffset = cached.bowOffset,
        sternOffset = cached.sternOffset,
        heavy = cached.heavy,
        turnRadius = effTurnR,
        fixedTR = cached.fixedTR,
        modelLength = cached.modelLength or cached.length,
        torque = cached.torque or 40,
        handling = cached.handling,
        speed = horizSpeed,
        maxSpeed = maxSpeed,
        stopDist = stopDist,
        lookahead = lookahead,
        booster = booster,
        hasBooster = (booster ~= nil),
        boatName = cached.boatName,
    }
end

function Hazards.Nav.SweepSegment(origin, delta, boxWidth, boxHeight, rayParams)
    local dist = delta.Magnitude
    if dist < 1 then return nil end
    local dir = delta / dist
    local boxSz = Vector3.new(math.max(boxWidth, 4), math.max(boxHeight, 8), 2)

    -- Chunk into <=900st steps to stay strictly under Roblox's 1024-stud Blockcast limit
    local traveled = 2
    local chunkOk = true
    while traveled < dist do
        local stepLen = math.min(dist - traveled, 900)
        local startPos = origin + dir * traveled
        local castVec = dir * stepLen
        local ok, hit = pcall(function()
            local cf = CFrame.lookAt(startPos, startPos + dir)
            return workspace:Blockcast(cf, boxSz, castVec, rayParams)
        end)
        if not ok then
            chunkOk = false
            break
        end
        if hit then
            return {
                dist = traveled + (hit.Distance or 0),
                pos = hit.Position,
                normal = hit.Normal,
                inst = hit.Instance,
            }
        end
        traveled = traveled + stepLen
    end
    if chunkOk then return nil end

    -- Fallback: 5 parallel hull-width rays (-0.48, -0.24, 0, +0.24, +0.48)
    local cf = CFrame.lookAt(origin, origin + dir)
    local hw = math.max(boxWidth, 4) * 0.48
    local best = nil
    for _, frac in ipairs({ 0, -0.5, 0.5, -1, 1 }) do
        local r = workspace:Raycast(origin + cf.RightVector * (hw * frac), delta, rayParams)
        if r and (not best or r.Distance < best.dist) then
            best = { dist = r.Distance, pos = r.Position, normal = r.Normal, inst = r.Instance }
        end
    end
    return best
end

-- Real lazy 2D Dijkstra/BFS harbor pathfinder!
-- Discovers the true centerline water channel around complex coves/piers/peninsulas (like Tiki Outpost)
-- instead of relying on 1D straight rays or circular SeaMap.toShore gradients.
function Hazards.Nav.BuildHarborPath(pos, lx, lz, profile, snap, seaLevel, rayParams)
    local sm = snap.seaMap
    local cellSize = math.clamp(math.floor(profile.width * 1.4), 55, 85)
    local maxCells = 24 -- covers +/- ~1800..2160 studs around the boat
    local maxExpand = 650
    local wantDanger = (Config.HeadingMode == "Auto Danger Zone")
    local minGoalTS = 260
    local ox, oz = pos.X, pos.Z
    local curTS = snap.toShore or -1000
    local rayCache = {}

    local function cellKey(ix, iz)
        return ix * 1000 + iz
    end
    local function cellToWorld(ix, iz)
        return ox + ix * cellSize, oz + iz * cellSize
    end
    local function isWaterCell(ix, iz)
        local k = cellKey(ix, iz)
        local cached = rayCache[k]
        if cached ~= nil then return cached end
        local wx, wz = cellToWorld(ix, iz)
        local open = true
        -- Cast strictly inside hull band (Y=24 -> -5) so high Tiki cliffs/arches/crystals never block open water!
        local dDown = workspace:Raycast(Vector3.new(wx, 24, wz), Vector3.new(0, -29, 0), rayParams)
        if dDown and dDown.Position.Y > (seaLevel + 2.5) then
            open = false
        end
        rayCache[k] = open
        return open
    end
    -- Penalize cells touching walls so the path naturally rides the CENTERLINE of narrow channels!
    local function wallPenalty(ix, iz)
        local pen = 0
        for _, off in ipairs({ {1,0}, {-1,0}, {0,1}, {0,-1} }) do
            if not isWaterCell(ix + off[1], iz + off[2]) then
                pen = pen + 3.2
            end
        end
        return pen
    end

    local dirs = {
        {1, 0, 1.0}, {-1, 0, 1.0}, {0, 1, 1.0}, {0, -1, 1.0},
        {1, 1, 1.414}, {1, -1, 1.414}, {-1, 1, 1.414}, {-1, -1, 1.414},
    }

    -- Min-heap priority queue (small binary heap, zero external deps)
    local heap = {}
    local function hPush(node)
        local i = #heap + 1
        heap[i] = node
        while i > 1 do
            local p = math.floor(i * 0.5)
            if heap[p].g <= heap[i].g then break end
            heap[p], heap[i] = heap[i], heap[p]
            i = p
        end
    end
    local function hPop()
        local n = #heap
        if n == 0 then return nil end
        local top = heap[1]
        heap[1] = heap[n]
        heap[n] = nil
        n = n - 1
        local i = 1
        while true do
            local l, r, s = i * 2, i * 2 + 1, i
            if l <= n and heap[l].g < heap[s].g then s = l end
            if r <= n and heap[r].g < heap[s].g then s = r end
            if s == i then break end
            heap[s], heap[i] = heap[i], heap[s]
            i = s
        end
        return top
    end

    local startKey = cellKey(0, 0)
    local distMap = { [startKey] = 0 }
    local parentMap = {}
    local coordMap = { [startKey] = { 0, 0 } }
    hPush({ k = startKey, ix = 0, iz = 0, g = 0 })

    local bestGoalKey, bestGoalScore = nil, -math.huge
    local fallbackKey, fallbackScore = nil, -math.huge
    local expanded = 0

    while #heap > 0 and expanded < maxExpand do
        local cur = hPop()
        local curDist = distMap[cur.k]
        if cur.g <= curDist + 0.001 then
            expanded = expanded + 1
            local wx, wz = cellToWorld(cur.ix, cur.iz)
            local ts = curTS
            if sm and type(sm.toShore) == "function" then
                local okTS, v = pcall(sm.toShore, wx, wz)
                if okTS and type(v) == "number" and v == v then ts = v end
            end

            -- Accept open-sea goal cells (well clear of shoreline)
            if expanded > 3 and ts >= minGoalTS then
                local openAdj = (wallPenalty(cur.ix, cur.iz) == 0) and 40 or 0
                local dScore = 0
                if wantDanger and sm and type(sm.level) == "function" then
                    local okL, lv = pcall(sm.level, wx + (wx - ox) * 2.5, wz + (wz - oz) * 2.5)
                    if okL and type(lv) == "number" and lv == lv then dScore = lv * 65 end
                end
                -- Mild preference for moving forward off bow on ties
                local dx, dz = wx - ox, wz - oz
                local dm = math.sqrt(dx * dx + dz * dz)
                local fwdBonus = (dm > 1) and ((dx * lx + dz * lz) / dm * 12) or 0
                local gScore = dScore + openAdj + fwdBonus - cur.g * 1.15
                if gScore > bestGoalScore then
                    bestGoalScore = gScore
                    bestGoalKey = cur.k
                end
                -- Stop early once we have a high-confidence Danger Sea or very close clean exit
                if (wantDanger and dScore >= 18 and openAdj > 0) or (not wantDanger and openAdj > 0 and expanded > 60) then
                    break
                end
            end

            -- Keep upgrading fallbackKey continuously to the FURTHEST open-sea progress (never freeze at 2 points!)
            if expanded > 6 and ts > curTS + 120 then
                local dx, dz = wx - ox, wz - oz
                local dm = math.sqrt(dx * dx + dz * dz)
                local fwdBonus = (dm > 1) and ((dx * lx + dz * lz) / dm * 25) or 0
                local fScore = (ts - curTS) * 0.85 + fwdBonus - cur.g * 2.5
                if fScore > fallbackScore then
                    fallbackScore = fScore
                    fallbackKey = cur.k
                end
            end

            for _, d in ipairs(dirs) do
                local nx, nz = cur.ix + d[1], cur.iz + d[2]
                if math.abs(nx) <= maxCells and math.abs(nz) <= maxCells and isWaterCell(nx, nz) then
                    -- Prevent diagonal corner-cutting across land
                    local diagOk = true
                    if d[1] ~= 0 and d[2] ~= 0 then
                        diagOk = isWaterCell(cur.ix + d[1], cur.iz) and isWaterCell(cur.ix, cur.iz + d[2])
                    end
                    if diagOk then
                        local nk = cellKey(nx, nz)
                        local stepCost = d[3] + wallPenalty(nx, nz)
                        local ng = curDist + stepCost
                        local old = distMap[nk]
                        if not old or ng < old then
                            distMap[nk] = ng
                            parentMap[nk] = cur.k
                            coordMap[nk] = { nx, nz }
                            hPush({ k = nk, ix = nx, iz = nz, g = ng })
                        end
                    end
                end
            end
        end
    end

    local goalKey = bestGoalKey or fallbackKey
    if not goalKey or goalKey == startKey then
        return nil
    end

    -- Reconstruct world-space polyline from start to open-sea exit
    local rev = {}
    local k = goalKey
    local guard = 0
    while k and k ~= startKey and guard < 200 do
        guard = guard + 1
        local c = coordMap[k]
        local wx, wz = cellToWorld(c[1], c[2])
        table.insert(rev, Vector3.new(wx, seaLevel + 6, wz))
        k = parentMap[k]
    end
    local path = {}
    for i = #rev, 1, -1 do
        table.insert(path, rev[i])
    end
    if #path == 0 then return nil end
    return path
end

-- Real 3D bay/harbor exit finder backed by BuildHarborPath (with ray-fan fallback)
function Hazards.Nav.PickHarborExit(pos, lx, lz, profile, snap, seaLevel, rayParams)
    local nav = State.Nav
    local now = os.clock()

    -- 1. Advance along cached HarborPath if valid & recent
    if nav.HarborPath and #nav.HarborPath > 0 and (now - nav.HarborPathAt) < 20 then
        local idx = nav.HarborPathIdx or 1
        while idx < #nav.HarborPath do
            local wp = nav.HarborPath[idx]
            local d = math.sqrt((wp.X - pos.X)^2 + (wp.Z - pos.Z)^2)
            if d < math.max(profile.width * 1.4, 150) then
                idx = idx + 1
            else
                break
            end
        end
        nav.HarborPathIdx = idx
        -- Look ahead ~220..300st along the polyline for smooth curved steering
        local targetWP = nav.HarborPath[idx]
        for j = idx, #nav.HarborPath do
            local wp = nav.HarborPath[j]
            local d = math.sqrt((wp.X - pos.X)^2 + (wp.Z - pos.Z)^2)
            targetWP = wp
            if d >= 240 then break end
        end
        -- Check boat hasn't drifted way off the path (>420st from current WP)
        local distCur = math.sqrt((nav.HarborPath[idx].X - pos.X)^2 + (nav.HarborPath[idx].Z - pos.Z)^2)
        if distCur <= 420 then
            local dx, dz = targetWP.X - pos.X, targetWP.Z - pos.Z
            local m = math.sqrt(dx * dx + dz * dz)
            if m > 1 then
                nav.HarborExitDirX, nav.HarborExitDirZ = dx / m, dz / m
                return dx / m, dz / m
            end
        end
    end

    -- 2. Compute fresh centerline harbor escape path via lazy 2D Dijkstra
    local okPath, path = pcall(Hazards.Nav.BuildHarborPath, pos, lx, lz, profile, snap, seaLevel, rayParams)
    if okPath and path and #path > 0 then
        nav.HarborPath = path
        nav.HarborPathIdx = 1
        nav.HarborPathAt = now
        local targetWP = path[1]
        for j = 1, #path do
            local wp = path[j]
            local d = math.sqrt((wp.X - pos.X)^2 + (wp.Z - pos.Z)^2)
            targetWP = wp
            if d >= 240 then break end
        end
        local dx, dz = targetWP.X - pos.X, targetWP.Z - pos.Z
        local m = math.sqrt(dx * dx + dz * dz)
        if m > 1 then
            nav.HarborExitDirX, nav.HarborExitDirZ = dx / m, dz / m
            nav.HarborExitAt = now
            return dx / m, dz / m
        end
    end

    -- 3. Fallback: 3D multi-direction ray fan
    local sm = snap.seaMap
    local curTS = snap.toShore or -500
    local probeY = seaLevel + 9
    local scanW = math.clamp(profile.width + 8, 22, 108)
    local maxScan = 1600
    local bestScore, bestDX, bestDZ = -math.huge, lx, lz
    for ang = -150, 180, 30 do
        local rad = math.rad(ang)
        local ca, sa = math.cos(rad), math.sin(rad)
        local dx = lx * ca + (-lz) * sa
        local dz = lz * ca + lx * sa
        local o = Vector3.new(pos.X + dx * 18, probeY, pos.Z + dz * 18)
        local vec = Vector3.new(dx * maxScan, 0, dz * maxScan)
        local rHit = workspace:Raycast(o, vec, rayParams)
        local rayClr = rHit and (rHit.Distance + 18) or (maxScan + 18)
        local bHit = Hazards.Nav.SweepSegment(o, vec, scanW, math.min(profile.sweepHeight, 26), rayParams)
        local boxClr = bHit and (bHit.dist + 18) or (maxScan + 18)
        local endTS, endDanger = curTS, 0
        if sm and type(sm.toShore) == "function" then
            local okTS, ts = pcall(sm.toShore, pos.X + dx * math.min(boxClr, maxScan), pos.Z + dz * math.min(boxClr, maxScan))
            if okTS and type(ts) == "number" and ts == ts then endTS = ts end
        end
        if sm and type(sm.level) == "function" and Config.HeadingMode == "Auto Danger Zone" then
            local okL, lv = pcall(sm.level, pos.X + dx * 4500, pos.Z + dz * 4500)
            if okL and type(lv) == "number" and lv == lv then endDanger = math.clamp(lv, 0, 6) end
        end
        local score = boxClr * 1.1 + rayClr * 0.55 + math.clamp(endTS - curTS, -400, 1200) * 0.4 + endDanger * 900
        if score > bestScore then
            bestScore = score
            bestDX, bestDZ = dx, dz
        end
    end
    nav.HarborExitDirX, nav.HarborExitDirZ = bestDX, bestDZ
    nav.HarborExitAt = now
    return bestDX, bestDZ
end

function Hazards.Nav.GetEffectiveAvoid()
    local master = (Config.AvoidHazards ~= false)
    local hunting = (Config.AutoHuntEvents == true)
    return {
        master = master,
        hunting = hunting,
        avoidRocks = master and (Config.NavAvoidRocks ~= false),
        avoidIsles = master and (Config.NavAvoidIsles ~= false),
        avoidWaves = master and (Config.NavAvoidWaves ~= false),
        avoidFalls = master and (Config.NavAvoidFalls ~= false),
        -- Player / non-NPC boats remain independent of HuntEnemyShips
        avoidShips = master and (Config.NavAvoidShips ~= false),
        -- Never evade an entity class that AutoHuntEvents is actively hunting
        avoidEnemyShips = master and (Config.NavAvoidEnemyShips ~= false) and not (hunting and Config.HuntEnemyShips),
        avoidTerrorshark = master and (Config.NavAvoidTerrorshark ~= false) and not (hunting and Config.HuntTerrorshark),
        avoidSeaBeast = master and (Config.NavAvoidSeaBeast ~= false) and not (hunting and Config.HuntSeaBeast),
        avoidSharksPiranhas = master and (Config.NavAvoidSharksPiranhas ~= false) and not (hunting and Config.HuntSharksPiranhas),
        avoidFishCrew = master and (Config.NavAvoidFishCrew ~= false) and not (hunting and Config.HuntFishCrew),
        avoidKingGravelhead = master and (Config.NavAvoidKingGravelhead ~= false) and not (hunting and Config.HuntKingGravelhead),
        avoidLeviathan = master and (Config.NavAvoidLeviathan ~= false) and not (hunting and Config.HuntLeviathan),
    }
end

function Hazards.Nav.SnapshotObstacles(boat, pos, lookahead, profile)
    local snap = {
        isles = {},
        footprints = {},
        reefs = {},
        twisters = {},
        vortices = {},
        waves = {},
        ships = {},
        threats = {},
        seaMap = nil,
        toShore = nil,
        shoreOutX = 0,
        shoreOutZ = 0,
        fallsZone = "Safe",
        fallsInX = 0,
        fallsInZ = 0,
        fallsToRim = math.huge,
    }
    local px, pz = pos.X, pos.Z
    -- Early 450m horizon query (catches giant walls & all 600+ Layout reefs before mesh streaming!)
    local queryR = math.max(lookahead, 3800) + profile.length + 700

    -- 1. SeaMap shoreline gradient (critical for Tiki Outpost where SeaChart.Isles is empty!)
    local sm = Hazards.Nav.GetSeaMap()
    snap.seaMap = sm
    if sm then
        local d0, gx, gz = Hazards.Nav.SampleShoreGradient(sm, px, pz)
        snap.toShore = d0
        snap.shoreOutX = gx
        snap.shoreOutZ = gz
    end

    -- 2. Islands (SeaChart.Isles)
    if Config.NavAvoidIsles then
        local islesMod = Util.SafeRequire("SeaChartIsles", function()
            return gameRequire(ReplicatedStorage.React.Components.SeaChart.Isles)
        end)
        if islesMod and type(islesMod.get) == "function" then
            pcall(function()
                for _, isle in ipairs(islesMod.get(px, pz, queryR)) do
                    local r = math.max(isle.width or 180, isle.depth or 180) * 0.5
                    table.insert(snap.isles, { x = isle.x, z = isle.z, r = r })
                end
            end)
        end
    end

    -- 3. SeaFormations EXACT oriented OBB footprints (all 2,587+ rocks/giant walls, even behind fog!)
    if Config.NavAvoidRocks then
        local sfMod = Hazards.Nav.GetSeaFormations()
        if sfMod and type(sfMod.footprintsIn) == "function" then
            local buf = State.Nav.FpBuffer
            table.clear(buf)
            local okFP = pcall(sfMod.footprintsIn, px - queryR, pz - queryR, px + queryR, pz + queryR, buf)
            if okFP then
                for _, fp in ipairs(buf) do
                    if type(fp) == "table" and fp.x and fp.z and fp.halfX and fp.halfZ and fp.lx and fp.lz then
                        local cleared = false
                        if type(sfMod.isCleared) == "function" and fp.group then
                            local okC, isC = pcall(sfMod.isCleared, fp.group)
                            cleared = okC and isC == true
                        end
                        if not cleared then
                            table.insert(snap.footprints, fp)
                        end
                    end
                end
            end
        end
        -- 3b. RockGenerator.Layout.reefsIn (600+ exact procedural reefs/pillars/walls out to 450m!)
        local layMod = Hazards.Nav.GetRockLayout()
        if layMod and type(layMod.reefsIn) == "function" then
            local rBuf = State.Nav.ReefBuffer
            table.clear(rBuf)
            local okR = pcall(layMod.reefsIn, px - queryR, pz - queryR, px + queryR, pz + queryR, rBuf)
            if okR then
                for i = 1, #rBuf do
                    snap.reefs[i] = rBuf[i]
                end
            end
        end
    end

    -- 4. Dynamic sea hazards (Twisters, Vortices, RogueWaves) — keep .ref for Velocity Obstacles!
    if Config.NavAvoidWaves then
        local sw = Util.GetSeaWaves()
        local now = workspace:GetServerTimeNow()
        if sw then
            if sw.Twisters and type(sw.Twisters.getTwisters) == "function" then
                pcall(function()
                    for _, tw in ipairs(sw.Twisters.getTwisters()) do
                        if sw.Twisters.isActive(tw, now) then
                            local tx, tz = sw.Twisters.position(tw, now)
                            if tx and tz then
                                table.insert(snap.twisters, { x = tx, z = tz, r = (tw.radius or 140), ref = tw })
                            end
                        end
                    end
                end)
            end
            if sw.Vortices and type(sw.Vortices.getVortices) == "function" then
                pcall(function()
                    for _, v in ipairs(sw.Vortices.getVortices()) do
                        if sw.Vortices.isActive(v, now) then
                            table.insert(snap.vortices, { x = v.x, z = v.z, r = (v.radius or 220) })
                        end
                    end
                end)
            end
            if sw.RogueWaves and type(sw.RogueWaves.getWaves) == "function" then
                pcall(function()
                    for _, w in ipairs(sw.RogueWaves.getWaves()) do
                        if sw.RogueWaves.isActive(w, now) then
                            local wx, wz = sw.RogueWaves.center(w, now)
                            if wx and wz then
                                table.insert(snap.waves, {
                                    x = wx,
                                    z = wz,
                                    dirX = w.dirX or 0,
                                    dirZ = w.dirZ or 1,
                                    halfLen = (w.length or 900) * 0.55,
                                    height = tonumber(w.height) or 45,
                                    ref = w,
                                })
                            end
                        end
                    end
                end)
            end
        end
    end

    -- 5. SeaFalls world rim (safe origin-inward vector; avoids Vector3 mismatch error in SeaFalls.inward)
    if Config.NavAvoidFalls then
        local sf = Hazards.Nav.GetSeaFalls()
        local dOrigin = math.sqrt(px * px + pz * pz)
        if dOrigin > 1 then
            snap.fallsInX = -px / dOrigin
            snap.fallsInZ = -pz / dOrigin
        end
        if sf then
            pcall(function()
                if type(sf.isOver) == "function" and sf.isOver(px, pz) then
                    snap.fallsZone = "Over"
                elseif type(sf.isPulled) == "function" and sf.isPulled(px, pz) then
                    snap.fallsZone = "Pulled"
                end
            end)
        end
        if sm and type(sm.toRim) == "function" then
            pcall(function()
                local tr = sm.toRim(px, pz)
                if type(tr) == "number" and tr == tr then
                    snap.fallsToRim = tr
                    if snap.fallsZone == "Safe" and tr < 1400 then
                        snap.fallsZone = "NearRim"
                    end
                end
            end)
        end
    end

    -- 6. Other player boats, NPC enemy ships & live/imposter sea threats (synced with AutoHuntEvents!)
    local eff = Hazards.Nav.GetEffectiveAvoid()
    local function clampVel(vx, vz)
        local m2 = vx * vx + vz * vz
        if m2 > 220 * 220 then return 0, 0 end
        return vx, vz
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

    if eff.avoidShips or eff.avoidEnemyShips then
        local boatsFolder = workspace:FindFirstChild("Boats")
        if boatsFolder then
            local bcOther = Boat.GetBoatController()
            for _, other in ipairs(boatsFolder:GetChildren()) do
                if other ~= boat and other:IsA("Model") then
                    local isNpc = Boat.IsNpcShip(other)
                    if (isNpc and eff.avoidEnemyShips) or (not isNpc and eff.avoidShips) then
                        local oPos = Util.GetModelPivotPos(other)
                        if oPos then
                            local d = math.sqrt((oPos.X - px) * (oPos.X - px) + (oPos.Z - pz) * (oPos.Z - pz))
                            if d <= queryR then
                                local rad = 46
                                local sz = other:GetAttribute("BoatModelSize")
                                if typeof(sz) == "Vector3" then
                                    rad = math.clamp(math.max(sz.X, sz.Z) * 0.52, 22, 165)
                                end
                                local vx, vz = 0, 0
                                if bcOther and type(bcOther.getVelocity) == "function" then
                                    local okV, bv = pcall(bcOther.getVelocity, other)
                                    if okV and typeof(bv) == "Vector3" then vx, vz = clampVel(bv.X, bv.Z) end
                                end
                                if isNpc then
                                    table.insert(snap.threats, {
                                        x = oPos.X, z = oPos.Z, r = rad + 55, softR = rad + 260,
                                        w = 4.0, vx = vx, vz = vz, kind = "EnemyShip", label = "Barco NPC",
                                    })
                                else
                                    table.insert(snap.ships, { x = oPos.X, z = oPos.Z, r = rad, vx = vx, vz = vz })
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    -- 7. KingGravelhead (SeaBosses replicator: exact server-synced position & velocity!)
    if eff.avoidKingGravelhead then
        local sbMod = Combat.GetSeaBossesMod()
        if sbMod and type(sbMod.getBodies) == "function" and type(sbMod.headAt) == "function" then
            local sNow = workspace:GetServerTimeNow()
            pcall(function()
                for _, body in ipairs(sbMod.getBodies()) do
                    if body.mode ~= "Dead" then
                        local hPos, hVel = sbMod.headAt(body, sNow)
                        if hPos then
                            local d = math.sqrt((hPos.X - px)^2 + (hPos.Z - pz)^2)
                            if d <= queryR then
                                local sc = (type(body.scale) == "number" and body.scale > 0) and body.scale or 1
                                local hr = 55 * sc + 65
                                local vx, vz = 0, 0
                                if typeof(hVel) == "Vector3" then vx, vz = clampVel(hVel.X, hVel.Z) end
                                table.insert(snap.threats, {
                                    x = hPos.X, z = hPos.Z, r = hr, softR = hr + 240,
                                    w = 5.4, vx = vx, vz = vz, kind = "KingGravelhead", label = "Gravelhead",
                                })
                            end
                        end
                    end
                end
            end)
        end
    end

    -- 8. SeaBeasts & Leviathan (workspace.SeaBeasts)
    if eff.avoidSeaBeast or eff.avoidLeviathan then
        local sbF = workspace:FindFirstChild("SeaBeasts")
        if sbF then
            for _, child in ipairs(sbF:GetChildren()) do
                if child:IsA("Model") and child:GetAttribute("Act") ~= "Death" then
                    local isLevy = string.find(child.Name, "Leviathan", 1, true) ~= nil
                    if (isLevy and eff.avoidLeviathan) or (not isLevy and eff.avoidSeaBeast) then
                        local cPos = Util.GetModelPivotPos(child)
                        if cPos then
                            local d = math.sqrt((cPos.X - px)^2 + (cPos.Z - pz)^2)
                            if d <= queryR then
                                table.insert(snap.threats, {
                                    x = cPos.X, z = cPos.Z,
                                    r = isLevy and 135 or 140,
                                    softR = isLevy and 320 or 360,
                                    w = isLevy and 5.6 or 4.6,
                                    vx = 0, vz = 0,
                                    kind = isLevy and "Leviathan" or "SeaBeast",
                                    label = isLevy and "Leviathan" or "Sea Beast",
                                })
                            end
                        end
                    end
                end
            end
        end
    end

    -- 9. Live Sea Enemies (Terrorshark, Shark/Piranha, Fish Crew)
    if eff.avoidTerrorshark or eff.avoidSharksPiranhas or eff.avoidFishCrew then
        local enF = workspace:FindFirstChild("Enemies")
        if enF then
            for _, mob in ipairs(enF:GetChildren()) do
                if mob:IsA("Model") then
                    local name = mob.Name
                    local kind, label, rad, softR, w = nil, nil, 0, 0, 0
                    if eff.avoidTerrorshark and string.find(name, "Terrorshark", 1, true) then
                        kind, label, rad, softR, w = "Terrorshark", "Terrorshark", 95, 280, 5.2
                    elseif eff.avoidSharksPiranhas and (string.find(name, "Piranha", 1, true) or (string.find(name, "Shark", 1, true) and not string.find(name, "Terrorshark", 1, true))) then
                        kind, label, rad, softR, w = "Shark", "Shark/Piranha", 58, 175, 3.2
                    elseif eff.avoidFishCrew and string.find(name, "Fish Crew", 1, true) then
                        kind, label, rad, softR, w = "FishCrew", "Fish Crew", 55, 165, 3.0
                    end
                    if kind then
                        local hum = mob:FindFirstChildOfClass("Humanoid")
                        if not hum or hum.Health > 0 then
                            local rootP = mob:FindFirstChild("HumanoidRootPart") or mob:FindFirstChild("Head") or mob.PrimaryPart
                            local mPos = (rootP and rootP:IsA("BasePart")) and rootP.Position or Util.GetModelPivotPos(mob)
                            if mPos then
                                local d = math.sqrt((mPos.X - px)^2 + (mPos.Z - pz)^2)
                                if d <= queryR then
                                    local vx, vz = 0, 0
                                    if rootP and rootP:IsA("BasePart") then
                                        local v = rootP.AssemblyLinearVelocity
                                        vx, vz = clampVel(v.X, v.Z)
                                    end
                                    table.insert(snap.threats, {
                                        x = mPos.X, z = mPos.Z, r = rad, softR = softR,
                                        w = w, vx = vx, vz = vz, kind = kind, label = label,
                                    })
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    -- 10. ReplicatedStorage.SeaImposters (early behind-fog Terrorshark/SeaBeast/Shark detection!)
    if eff.avoidTerrorshark or eff.avoidSeaBeast or eff.avoidSharksPiranhas then
        local impF = ReplicatedStorage:FindFirstChild("SeaImposters")
        if impF then
            for _, inst in ipairs(impF:GetChildren()) do
                local sheet = inst:GetAttribute("Sheet")
                local piv = inst:GetAttribute("Pivot")
                if type(sheet) == "string" and typeof(piv) == "CFrame" then
                    local link = inst:FindFirstChild("Stands")
                    if not (link and link:IsA("ObjectValue") and link.Value ~= nil) then
                        local kind, label, rad, softR, w = nil, nil, 0, 0, 0
                        if eff.avoidTerrorshark and string.find(sheet, "Terrorshark", 1, true) then
                            kind, label, rad, softR, w = "Terrorshark", "Terrorshark", 95, 280, 5.2
                        elseif eff.avoidSeaBeast and string.find(sheet, "SeaBeastNeck", 1, true) then
                            kind, label, rad, softR, w = "SeaBeast", "Sea Beast", 140, 360, 4.6
                        elseif eff.avoidSharksPiranhas and sheet == "Shark" then
                            kind, label, rad, softR, w = "Shark", "Shark", 58, 175, 3.2
                        end
                        if kind then
                            local ip = piv.Position
                            local d = math.sqrt((ip.X - px)^2 + (ip.Z - pz)^2)
                            if d <= queryR and not hasThreatNear(ip.X, ip.Z, kind, 140) then
                                table.insert(snap.threats, {
                                    x = ip.X, z = ip.Z, r = rad, softR = softR,
                                    w = w, vx = 0, vz = 0, kind = kind, label = label, isImposter = true,
                                })
                            end
                        end
                    end
                end
            end
        end
    end

    return snap
end

function Hazards.Nav.ScorePointSoftCost(px, pz, snap, profile, extraMargin, startToShore)
    local cost = 0
    local hardBlock = false
    local hw = profile.halfWidth

    -- Exact OBB SeaFormations collision & proactive cushion (giant walls vs small rocks, gap-friendly!)
    local inHarbor = (startToShore ~= nil and startToShore < 320)
    local minObb = math.huge
    for _, fp in ipairs(snap.footprints) do
        local dx, dz = px - fp.x, pz - fp.z
        local reach = (fp.reach or math.max(fp.halfX, fp.halfZ) * 1.42)
        local isGiant = (reach >= 180)
        local softPad = inHarbor and 50 or (isGiant and 185 or 115)
        local hardPad = inHarbor and 6 or (isGiant and math.max(extraMargin, 12) + 14 or math.max(extraMargin, 10) + 10)
        local maxCheck = reach + hw + extraMargin + softPad + 15
        if (dx * dx + dz * dz) <= (maxCheck * maxCheck) then
            local d = Hazards.Nav.FootprintDist(px, pz, fp)
            if d < minObb then minObb = d end
            local softR = hw + extraMargin + softPad
            if d <= (hw + hardPad) then
                hardBlock = true
                cost = cost + 7.5
            elseif d < softR then
                local u = 1 - (d / math.max(softR, 1))
                cost = cost + (isGiant and 3.4 or 2.5) * (u * u * 0.72 + u * 0.28)
            end
        end
    end

    -- Exact RockGenerator.Layout.reefsIn analytical reefs/pillars (catches 600+ rocks far ahead!)
    if snap.reefs then
        local rSoft = inHarbor and 38 or 115
        local rHard = inHarbor and 5 or math.max(extraMargin, 8) + 8
        for i = 1, #snap.reefs do
            local rf = snap.reefs[i]
            local rad = rf.radius or 20
            local maxR = rad + hw + extraMargin + rSoft
            local dx, dz = px - rf.x, pz - rf.z
            local d2 = dx * dx + dz * dz
            if d2 <= maxR * maxR then
                local d = math.sqrt(d2) - rad
                if d < minObb then minObb = d end
                if d <= (hw + rHard) then
                    hardBlock = true
                    cost = cost + 7.2
                elseif d < (hw + extraMargin + rSoft) then
                    local u = 1 - (d / math.max(hw + extraMargin + rSoft, 1))
                    cost = cost + 2.7 * (u * u * 0.72 + u * 0.28)
                end
            end
        end
    end

    -- SeaMap.toShore shoreline intelligence (guides cleanly out of Tiki Outpost & prevents beaching!)
    if Config.NavAvoidIsles and snap.seaMap and type(snap.seaMap.toShore) == "function" then
        local okTS, ts = pcall(snap.seaMap.toShore, px, pz)
        if okTS and type(ts) == "number" and ts == ts then
            if startToShore and startToShore < 260 then
                -- Inside/leaving harbor: strongly reward heading toward open sea (+toShore)
                if ts < startToShore - 10 then
                    cost = cost + math.clamp((startToShore - ts) / 140, 0, 3.8)
                elseif ts > startToShore + 30 then
                    cost = cost - math.clamp((ts - startToShore) / 450, 0, 0.9)
                end
            else
                -- Open water: avoid cutting inside shoreline cushion
                local shoreLimit = hw + extraMargin + 24
                if ts < shoreLimit then
                    cost = cost + 3.2 * (1 - math.max(ts, -200) / math.max(shoreLimit, 1))
                    if ts < -(hw * 0.6) then
                        hardBlock = true
                    end
                end
            end
        end
    end

    -- SeaChart.Isles soft avoidance
    for _, isle in ipairs(snap.isles) do
        local dx, dz = px - isle.x, pz - isle.z
        local d = math.sqrt(dx * dx + dz * dz)
        local safeR = isle.r + hw + extraMargin + 14
        local softR = safeR + 120
        if d < safeR then
            cost = cost + 3.2 * (1 - d / math.max(safeR, 1))
            if d < (isle.r + hw * 0.6) then
                hardBlock = true
            end
        elseif d < softR then
            cost = cost + 0.7 * (1 - (d - safeR) / 120)
        end
    end

    -- Twisters
    for _, tw in ipairs(snap.twisters) do
        local dx, dz = px - tw.x, pz - tw.z
        local d = math.sqrt(dx * dx + dz * dz)
        local safeR = tw.r + hw + 120
        if d < safeR then
            cost = cost + 3.8 * (1 - d / safeR) + 0.8
            if d < tw.r + hw + 28 then hardBlock = true end
        end
    end

    -- Vortices
    for _, v in ipairs(snap.vortices) do
        local dx, dz = px - v.x, pz - v.z
        local d = math.sqrt(dx * dx + dz * dz)
        local safeR = v.r + hw + 120
        if d < safeR then
            cost = cost + 4.2 * (1 - d / safeR) + 0.9
            if d < v.r + hw + 22 then hardBlock = true end
        end
    end

    -- RogueWaves
    for _, w in ipairs(snap.waves) do
        local dx, dz = px - w.x, pz - w.z
        local d = math.sqrt(dx * dx + dz * dz)
        local safeR = w.halfLen + 140
        if d < safeR then
            cost = cost + 2.4 * (1 - d / safeR)
        end
    end

    -- Other player ships
    for _, sh in ipairs(snap.ships) do
        local dx, dz = px - sh.x, pz - sh.z
        local d = math.sqrt(dx * dx + dz * dz)
        local safeR = sh.r + hw + math.max(extraMargin, 18)
        if d < safeR then
            cost = cost + 2.6 * (1 - d / safeR)
            if d < sh.r + hw + 8 then hardBlock = true end
        end
    end

    -- Granular sea threats (Terrorshark, SeaBeast, Leviathan, KingGravelhead, Sharks, FishCrew, NPC ships)
    if snap.threats then
        for _, th in ipairs(snap.threats) do
            local dx, dz = px - th.x, pz - th.z
            local d = math.sqrt(dx * dx + dz * dz)
            local hardR = th.r + hw
            local softR = (th.softR or (th.r + 160)) + hw
            if d < softR then
                local u = 1 - d / math.max(softR, 1)
                cost = cost + (th.w or 3.5) * u * u
                if d < hardR then
                    hardBlock = true
                    cost = cost + (th.w or 3.5)
                end
            end
        end
    end

    -- Live 3D camera-frustum scanned obstacles (unlisted rocks, islands, Lairs, shipwrecks)
    if Config.Map3DCamScan then
        local m3d = getgenv().PolarSeaMap3D
        if m3d and type(m3d.QueryCamObstacleCost) == "function" then
            local cCost, cBlk, cMin = m3d.QueryCamObstacleCost(px, pz, hw, extraMargin)
            cost = cost + cCost
            if cBlk then hardBlock = true end
            if cMin and cMin < minObb then minObb = cMin end
        end
    end

    return cost, hardBlock, minObb
end

-- Hybrid gap-width check: fuses 3D lateral raycasts AND analytical SeaFormations OBB distances
function Hazards.Nav.MeasureGapWidth(midPos, dirX, dirZ, maxProbe, rayParams, snap)
    local rx, rz = -dirZ, dirX
    local leftDist, rightDist = maxProbe, maxProbe
    local hitL, hitR = false, false

    local rL = workspace:Raycast(midPos, Vector3.new(-rx * maxProbe, 0, -rz * maxProbe), rayParams)
    if rL then leftDist = rL.Distance; hitL = true end
    local rR = workspace:Raycast(midPos, Vector3.new(rx * maxProbe, 0, rz * maxProbe), rayParams)
    if rR then rightDist = rR.Distance; hitR = true end

    if snap and snap.footprints and #snap.footprints > 0 then
        local px, pz = midPos.X, midPos.Z
        for _, stepD in ipairs({ 30, 65, 105, 150, 200, 260 }) do
            if stepD > maxProbe then break end
            if not hitL or stepD < leftDist then
                local lx, lz = px - rx * stepD, pz - rz * stepD
                for _, fp in ipairs(snap.footprints) do
                    if Hazards.Nav.FootprintDist(lx, lz, fp) <= 0 then
                        leftDist = math.min(leftDist, stepD); hitL = true; break
                    end
                end
            end
            if not hitR or stepD < rightDist then
                local rpx, rpz = px + rx * stepD, pz + rz * stepD
                for _, fp in ipairs(snap.footprints) do
                    if Hazards.Nav.FootprintDist(rpx, rpz, fp) <= 0 then
                        rightDist = math.min(rightDist, stepD); hitR = true; break
                    end
                end
            end
        end
    end

    if hitL or hitR then
        return leftDist + rightDist, hitL, hitR
    end
    return nil, false, false
end

-- Stanley + PD Path-Tracking Controller (uses cross-track error + heading + liveYawRate!)
function Hazards.Nav.ComputeStanleySteer(pos, lx, lz, route, targetX, targetZ, profile, liveYawRate, hasFixedTR)
    local speed = math.max(profile.speed or 100, 48)
    local rx, rz = -lz, lx
    local pSide = targetX * rx + targetZ * rz
    local pFwd = targetX * lx + targetZ * lz
    local headErr = math.atan2(pSide, pFwd)

    local crossErr = 0
    if route and #route >= 2 then
        local bestDist, bestSign = math.huge, 0
        local px, pz = pos.X, pos.Z
        for i = 2, math.min(#route, 4) do
            local a, b = route[i - 1], route[i]
            local vx, vz = b.x - a.x, b.z - a.z
            local l2 = vx * vx + vz * vz
            if l2 > 4 then
                local t = math.clamp(((px - a.x) * vx + (pz - a.z) * vz) / l2, 0, 1)
                local qx, qz = a.x + vx * t, a.z + vz * t
                local d = math.sqrt((qx - px)^2 + (qz - pz)^2)
                if d < bestDist then
                    bestDist = d
                    bestSign = (qx - px) * rx + (qz - pz) * rz
                end
            end
        end
        if bestDist < 260 then
            crossErr = (bestSign >= 0) and bestDist or -bestDist
        end
    end

    -- Nonlinear Stanley cross-track term + PD derivative damping against live sailing.steer
    local ctAng = math.atan2(0.018 * crossErr, speed)
    local wantAng = math.clamp(headErr + ctAng, -math.rad(78), math.rad(78))
    local maxTR = (profile.fixedTR and profile.fixedTR > 0)
        and (speed / profile.fixedTR)
        or (math.rad(40 + (profile.torque or 40)) * (speed / 80))
    if profile.heavy then maxTR = maxTR * 0.72 end
    maxTR = math.max(maxTR, 0.14)

    -- In Sim.step, yaw = yaw - steer * ..., so positive right-turn angle corresponds to +wantYawRate
    local wantYawRate = math.clamp(wantAng * 1.48 - (liveYawRate or 0) * 0.34, -maxTR, maxTR)
    local rawSteer = math.clamp(wantYawRate / maxTR, -1, 1)
    return Hazards.Nav.QuantizeSteerInput(rawSteer, liveYawRate, hasFixedTR), crossErr
end

function Hazards.Nav.EvaluateArc(steerCmd, startPos, lx, lz, targetX, targetZ, profile, snap, rayParams, boxWidth, extraMargin, seaLevel, currentLift, openBiasSide, maxLookOverride, liveYawRate)
    local lookahead = maxLookOverride or profile.lookahead
    -- Keep harbor sweeps nimble while open-sea lookahead reaches up to 2,800st
    if not maxLookOverride and snap.toShore and snap.toShore < 320 then
        lookahead = math.min(lookahead, 680)
    end
    local segs = (lookahead >= 1100) and 6 or ((lookahead >= 520) and 5 or 3)
    local segLen = lookahead / segs
    local simSpd = math.max(profile.speed or 110, 42)
    local dtSeg = math.clamp(segLen / simSpd, 0.25, 2.6)

    -- Real Blox Fruits Sim.Steering constants (verified from Modules.Boats.Config & Sim.Steering!)
    local turnR = math.max(profile.turnRadius, 36)
    local lenShare = math.min(turnR / math.max((profile.modelLength or profile.length or 108) * 0.7, 1), 1)
    local helmResp = profile.heavy and 0.34 or 1.0
    local trScale = profile.heavy and 0.72 or 1.0
    local maxYawR = (profile.fixedTR and profile.fixedTR > 0)
        and ((simSpd / profile.fixedTR) * lenShare * trScale)
        or (math.rad(40 + (profile.torque or 40)) * (simSpd / 80) * lenShare * trScale)
    local simYawRate = tonumber(liveYawRate) or 0

    -- Real ocean wind & drift (Boats.World.drift/wind: serverNow * 30 matches a3 * Config.DT!)
    local bw = Util.SafeRequire("BoatsWorld", function() return gameRequire(ReplicatedStorage.Modules.Boats.World) end)
    local serverNow = workspace:GetServerTimeNow()
    local sw = Util.GetSeaWaves()

    -- Anchor hull sweep using bowOffset so giant ships never underestimate bow reach
    local bowShift = math.max(profile.centerFwd or 0, 0) * 0.55
    local cx = startPos.X + lx * bowShift
    local cz = startPos.Z + lz * bowShift
    local fx, fz = lx, lz
    local sweepY = math.max(seaLevel + 10 + math.max(currentLift * 0.85, 0), seaLevel + 8)
    local traveled = 0
    local freeDist = lookahead
    local hazCost = 0
    local hitInfo = nil
    local remTurn = math.rad(82)

    for i = 1, segs do
        local rx, rz = -fz, fx
        -- Exact Sim.Steering yaw-rate integrator (honors INPUT_THRESHOLD = 0.50!)
        if profile.fixedTR and profile.fixedTR > 0 then
            local targetYR = (math.abs(steerCmd) < 0.05) and 0 or (maxYawR * math.clamp(steerCmd, -1, 1))
            local tau = (math.abs(targetYR) < math.abs(simYawRate)) and 0.25 or 0.35
            local maxStep = (maxYawR * lenShare / tau) * helmResp * dtSeg
            simYawRate = simYawRate + math.clamp(targetYR - simYawRate, -maxStep, maxStep)
        else
            if math.abs(steerCmd) >= 0.50 then
                simYawRate = math.clamp(simYawRate + 0.6375 * helmResp * dtSeg * simSpd * lenShare * lenShare * steerCmd, -maxYawR, maxYawR)
            else
                local decay = helmResp * (simSpd / 20) * lenShare * lenShare * dtSeg
                simYawRate = (simYawRate < 0) and math.min(0, simYawRate + decay) or math.max(0, simYawRate - decay)
            end
        end
        local segTheta = math.clamp(simYawRate * dtSeg, -0.52, 0.52)
        if math.abs(segTheta) > 0.001 then
            local wantSide = targetX * rx + targetZ * rz
            local wantFwd = targetX * fx + targetZ * fz
            if (segTheta * wantSide) > 0 and wantFwd > 0.94 then
                local remAng = math.atan2(wantSide, wantFwd)
                if math.abs(remAng) < math.abs(segTheta) then segTheta = remAng end
            end
            if math.abs(segTheta) > remTurn then
                segTheta = (segTheta >= 0) and remTurn or -remTurn
            end
            remTurn = math.max(remTurn - math.abs(segTheta), 0)
        end

        -- Sample current drift & wind displacement at predicted arrival time
        local arrivalT = (traveled + segLen * 0.5) / simSpd
        local driftX, driftZ = 0, 0
        if bw and type(bw.drift) == "function" then
            local okDr, dx, dz = pcall(bw.drift, cx, cz, (serverNow + arrivalT) * 30)
            if okDr and type(dx) == "number" and type(dz) == "number" then
                driftX = math.clamp(dx, -65, 65)
                driftZ = math.clamp(dz, -65, 65)
            end
        end

        local halfCos, halfSin = math.cos(segTheta * 0.5), math.sin(segTheta * 0.5)
        local cosT, sinT = math.cos(segTheta), math.sin(segTheta)
        local mx = fx * halfCos + rx * halfSin
        local mz = fz * halfCos + rz * halfSin
        local nfx = fx * cosT + rx * sinT
        local nfz = fz * cosT + rz * sinT
        local mag = math.sqrt(nfx * nfx + nfz * nfz)
        if mag > 0.001 then nfx, nfz = nfx / mag, nfz / mag end
        local nx = cx + mx * segLen + driftX * dtSeg * 0.5
        local nz = cz + mz * segLen + driftZ * dtSeg * 0.5

        if Config.NavAvoidRocks then
            local o3 = Vector3.new(cx, sweepY, cz)
            local delta3 = Vector3.new(nx - cx, 0, nz - cz)
            local hit = Hazards.Nav.SweepSegment(o3, delta3, boxWidth, profile.sweepHeight, rayParams)
            if hit then
                freeDist = traveled + hit.dist
                hitInfo = hit
                hazCost = hazCost + 6.5 * (1 - freeDist / lookahead) + 1.8
                break
            end
        end

        -- Velocity Obstacles penalty for moving Twisters & RogueWaves at predicted arrivalT
        if Config.NavAvoidWaves and sw and arrivalT > 0.15 then
            for _, tw in ipairs(snap.twisters or {}) do
                if tw.ref and sw.Twisters and type(sw.Twisters.position) == "function" then
                    local okP, px, pz = pcall(sw.Twisters.position, tw.ref, serverNow + arrivalT)
                    if okP and px and pz then
                        local d = math.sqrt((nx - px)^2 + (nz - pz)^2)
                        if d < tw.r + profile.halfWidth + 26 then
                            freeDist = traveled + segLen * 0.45
                            hazCost = hazCost + 6.2
                            break
                        end
                    end
                end
            end
        end

        -- Velocity Obstacles for moving avoided sea threats (clamped 0..6s prediction!)
        if snap.threats and #snap.threats > 0 and arrivalT > 0.08 then
            local tTh = math.min(arrivalT, 6)
            for _, th in ipairs(snap.threats) do
                local tx = th.x + (th.vx or 0) * tTh
                local tz = th.z + (th.vz or 0) * tTh
                local d = math.sqrt((nx - tx)^2 + (nz - tz)^2)
                if d < th.r + profile.halfWidth then
                    freeDist = traveled + segLen * 0.45
                    hazCost = hazCost + (th.w or 4.0)
                    break
                end
            end
        end

        -- Always preserve harbor context (snap.toShore < 260) on ALL segments!
        -- Without this, segments 3..segs-1 switched to open-water mode and falsely hardBlocked inside Tiki!
        local inHarborCtx = (snap.toShore ~= nil and snap.toShore < 260)
        local checkShore = inHarborCtx or (i == 1 or i == 2 or i == segs)
        local sCost, hardBlock = Hazards.Nav.ScorePointSoftCost(nx, nz, snap, profile, extraMargin, checkShore and snap.toShore or nil)
        if hardBlock then
            -- Cap analytical hardBlock penalty so a FURTHER clear arc never scores worse than crashing earlier!
            hazCost = hazCost + math.min(sCost, 4.5)
            freeDist = traveled + segLen * 0.45
            break
        end
        hazCost = hazCost + sCost

        cx, cz = nx, nz
        fx, fz = nfx, nfz
        traveled = traveled + segLen
    end

    -- Proactive FAR-HORIZON pure-math OBB scan (+650st beyond Blockcast horizon, zero extra raycasts!)
    -- Starts gentle dodging 10-15 seconds ahead of giant sea walls & rock clusters!
    if freeDist >= lookahead and (not snap.toShore or snap.toShore >= 320) and #snap.footprints > 0 then
        local ex, ez = cx, cz
        for k = 1, 3 do
            ex = ex + fx * 220
            ez = ez + fz * 220
            local fCost, fHard = Hazards.Nav.ScorePointSoftCost(ex, ez, snap, profile, extraMargin, nil)
            hazCost = hazCost + fCost * (0.75 - k * 0.14)
            if fHard then
                hazCost = hazCost + (2.4 - k * 0.4)
                break
            end
        end
    end

    local avgX, avgZ = (fx + lx) * 0.5, (fz + lz) * 0.5
    local am = math.sqrt(avgX * avgX + avgZ * avgZ)
    if am > 0.001 then avgX, avgZ = avgX / am, avgZ / am end
    local align = (fx * targetX + fz * targetZ) * 0.65 + (avgX * targetX + avgZ * targetZ) * 0.35

    local freeRatio = math.clamp(freeDist / lookahead, 0, 1)
    -- Critical DWA fix: blocked arcs cannot coast on high target alignment into a wall!
    local alignWeight = (freeRatio >= 0.92) and 2.15 or (2.15 * freeRatio * freeRatio)
    local smoothPenalty = math.abs(steerCmd - State.Nav.LastSteer) * ((freeRatio >= 0.88 and hazCost < 0.25) and 0.42 or 0.22)
    local cruiseBonus = (Config.CruiseSmoothSteer and math.abs(steerCmd) <= 0.28 and freeRatio > 0.96 and hazCost < 0.05) and 0.35 or 0
    -- Strong side-commitment hysteresis prevents -0.78 <-> +0.78 ping-pong in dense rock fields!
    local commitBonus = 0
    if os.clock() < State.Nav.CommitUntil and State.Nav.CommitSide ~= 0 then
        local prod = steerCmd * State.Nav.CommitSide
        if prod > 0.1 then
            commitBonus = 0.95
        elseif prod < -0.1 and freeRatio >= 0.45 then
            commitBonus = -0.68
        end
    end
    local escapeBonus = 0
    if openBiasSide and openBiasSide ~= 0 and (steerCmd * openBiasSide) > 0.1 then
        escapeBonus = 0.55 * math.abs(steerCmd)
    end

    local score = (freeRatio * 4.6) + (align * alignWeight) - (hazCost * 0.78) - smoothPenalty + cruiseBonus + commitBonus + escapeBonus
    return {
        steer = steerCmd,
        score = score,
        freeDist = freeDist,
        freeRatio = freeRatio,
        hazCost = hazCost,
        align = align,
        hit = hitInfo,
        gap = nil,
    }
end

function Hazards.Nav.EvaluateFlightDodge(pos, dirX, dirZ, profile, tel, seaLevel, rayParams, snap)
    local nav = State.Nav
    local res = { flightBoost = false, suppressBoost = false, flightTargetLift = 0, reason = nil }
    if not (Config.AutoBoost and Config.NavFlightDodge and profile.hasBooster and profile.booster and tel) then
        nav.FlightActive = false
        nav.FlightClearTicks = 0
        return res
    end
    if tel.mode ~= "Active" and tel.mode ~= "Piloted" then
        nav.FlightActive = false
        return res
    end

    local b = profile.booster
    local ceiling = b.ceiling or 220
    local climb = b.climb or 60
    local seconds = b.seconds or 4
    local lift = tel.lift or 0
    local fuel = tel.fuel or 0
    local cd = tel.boostCooldown or 0
    local keelClear = 22
    local checkDist = math.clamp(profile.speed * 2.8 + profile.bowOffset + 80, 280, 1000)

    local sweepY = seaLevel + 10 + math.max(lift * 0.85, 0)
    local fwdHit = Hazards.Nav.SweepSegment(
        Vector3.new(pos.X, sweepY, pos.Z),
        Vector3.new(dirX * checkDist, 0, dirZ * checkDist),
        profile.width + math.max(Config.NavMargin or 24, 12),
        profile.sweepHeight,
        rayParams
    )

    -- Also check analytical SeaFormations OBB rocks along direct path (before 3D mesh renders)
    local fpHitDist = nil
    if not fwdHit and snap.footprints and #snap.footprints > 0 then
        for d = 40, checkDist, 45 do
            local sx, sz = pos.X + dirX * d, pos.Z + dirZ * d
            for _, fp in ipairs(snap.footprints) do
                if Hazards.Nav.FootprintDist(sx, sz, fp) <= (profile.halfWidth + 12) then
                    fpHitDist = d
                    break
                end
            end
            if fpHitDist then break end
        end
    end

    -- RogueWave crest right ahead
    local waveTopY, waveDist = nil, nil
    if Config.NavAvoidWaves then
        for _, w in ipairs(snap.waves) do
            local dx, dz = w.x - pos.X, w.z - pos.Z
            local proj = dx * dirX + dz * dirZ
            if proj > 0 and proj < checkDist then
                local lat = math.abs(dx * (-dirZ) + dz * dirX)
                if lat < w.halfLen then
                    waveTopY = seaLevel + (w.height or 45) + 18
                    waveDist = proj
                    break
                end
            end
        end
    end

    -- Active climb-over state: hold until keel + ahead water are confirmed clear
    if nav.FlightActive then
        local underClear = true
        for _, distAhead in ipairs({ 0, math.min(profile.bowOffset * 0.5, 65), math.min(profile.bowOffset, 130) }) do
            local sx, sz = pos.X + dirX * distAhead, pos.Z + dirZ * distAhead
            local downR = workspace:Raycast(
                Vector3.new(sx, seaLevel + ceiling + 35, sz),
                Vector3.new(0, -(ceiling + 70), 0),
                rayParams
            )
            if downR and downR.Position.Y > (seaLevel + 8) then
                underClear = false
                local need = math.min(ceiling, downR.Position.Y - seaLevel + keelClear)
                if need > nav.FlightTargetLift then nav.FlightTargetLift = need end
            end
            for _, fp in ipairs(snap.footprints) do
                if Hazards.Nav.FootprintDist(sx, sz, fp) <= (profile.halfWidth + 12) then
                    underClear = false
                    break
                end
            end
        end
        if fwdHit then underClear = false end

        if underClear and not waveTopY then
            nav.FlightClearTicks = nav.FlightClearTicks + 1
            if nav.FlightClearTicks >= 3 then
                nav.FlightActive = false
                nav.FlightClearTicks = 0
                nav.FlightTargetLift = 0
                res.flightBoost = false
                res.reason = "Obstaculo superado"
                return res
            end
        else
            nav.FlightClearTicks = 0
        end

        if fuel <= 0.06 then
            nav.FlightActive = false
            res.suppressBoost = true
            return res
        end
        res.flightBoost = (lift < nav.FlightTargetLift + 12)
        res.flightTargetLift = nav.FlightTargetLift
        res.reason = string.format("Vuelo +%.0fst", nav.FlightTargetLift)
        return res
    end

    local obsDist = (fwdHit and fwdHit.dist) or fpHitDist or waveDist
    if not obsDist then return res end

    -- Avoid blindly jumping inside harbor (e.g. Tiki Outpost walls/roofs)
    if snap.toShore and snap.toShore < -80 and not waveDist then
        res.suppressBoost = true
        res.reason = "Costa/muelle (giro)"
        return res
    end

    local maxTopY = waveTopY
    local plateauBlocked = false
    if fwdHit then
        local hitX, hitZ = fwdHit.pos.X, fwdHit.pos.Z
        local blockedSamples = 0
        for _, push in ipairs({ 6, math.min(profile.length * 0.55, 65), math.min(profile.length * 1.15, 130) }) do
            local downR = workspace:Raycast(
                Vector3.new(hitX + dirX * push, seaLevel + ceiling + 35, hitZ + dirZ * push),
                Vector3.new(0, -(ceiling + 70), 0),
                rayParams
            )
            if downR then
                if not maxTopY or downR.Position.Y > maxTopY then
                    maxTopY = downR.Position.Y
                end
                if (downR.Position.Y - seaLevel) > (ceiling - keelClear) then
                    blockedSamples = blockedSamples + 1
                end
            end
        end
        if blockedSamples >= 2 then plateauBlocked = true end
    elseif fpHitDist then
        -- Unrendered SeaFormations rock: steer laterally by default instead of guessing blind height
        res.suppressBoost = true
        res.reason = "Roca radar (rodeo)"
        return res
    end

    if not maxTopY or plateauBlocked then
        res.suppressBoost = true
        res.reason = "Muro alto (rodeo)"
        return res
    end

    local reqLift = (maxTopY - seaLevel) + keelClear
    local tImpact = math.max(obsDist / math.max(profile.speed, 30), 0.14)
    local fuelTime = fuel * seconds
    local usableClimbTime = math.min(tImpact, math.max(fuelTime - 0.30, 0))
    local maxReachable = math.min(ceiling, lift + usableClimbTime * climb * 0.85)

    local canStart = State.SailBoost or (cd == 0 and fuel >= 0.18)
    if (reqLift <= maxReachable or lift >= reqLift - 6) and canStart and reqLift <= ceiling then
        nav.FlightActive = true
        nav.FlightTargetLift = reqLift
        nav.FlightClearTicks = 0
        res.flightBoost = true
        res.flightTargetLift = reqLift
        res.reason = string.format("Saltar %.0fst", reqLift)
    else
        res.suppressBoost = true
        res.reason = "Sin alcance vuelo"
    end
    return res
end

function Hazards.Nav.Plan(boat, root, targetX, targetZ, tel)
    local nav = State.Nav
    local pos = root.Position
    local seaLevel = Util.GetWaterLevel()
    local profile = Hazards.Nav.GetBoatProfile(boat, root, tel)
    local rayParams = Hazards.Nav.GetRaycastParams(boat)
    local extraMargin = math.clamp(tonumber(Config.NavMargin) or 24, 6, 90)
    local currentLift = (tel and tonumber(tel.lift)) or math.max(pos.Y - seaLevel, 0)
    local now = os.clock()

    local look = root.CFrame.LookVector
    local lx, lz = look.X, look.Z
    local lmag = math.sqrt(lx * lx + lz * lz)
    if lmag > 0.001 then lx, lz = lx / lmag, lz / lmag else lx, lz = 0, -1 end

    local snap = Hazards.Nav.SnapshotObstacles(boat, pos, profile.lookahead, profile)
    local exitingHarbor = false
    local m3d = (Config.Map3DCamScan or Config.Map3DUseAStar) and (getgenv().PolarSeaMap3D or Hazards.Nav.GetMap3D()) or getgenv().PolarSeaMap3D
    if m3d and Config.Map3DCamScan and type(m3d.ScanCameraViewport) == "function" then
        pcall(m3d.ScanCameraViewport, boat, pos)
    end
    local function pushMap3D(statusTxt)
        if m3d and type(m3d.UpdateNavState) == "function" then
            local dangerLv = 0
            if snap.seaMap and type(snap.seaMap.level) == "function" then
                local okL, lv = pcall(snap.seaMap.level, pos.X, pos.Z)
                if okL and type(lv) == "number" then dangerLv = lv end
            end
            m3d.UpdateNavState({
                at = now,
                boat = boat,
                pos = pos,
                lx = lx,
                lz = lz,
                profile = profile,
                snap = snap,
                harborPath = nav.HarborPath,
                seaLevel = seaLevel,
                speed = (tel and tonumber(tel.speed)) or 0,
                margin = extraMargin,
                targetX = targetX,
                targetZ = targetZ,
                exitingHarbor = exitingHarbor,
                harborExitX = nav.HarborExitDirX,
                harborExitZ = nav.HarborExitDirZ,
                steer = nav.LastSteer,
                dangerLv = dangerLv,
                status = statusTxt or nav.StatusText or "Libre",
            })
        end
    end

    -- SeaFalls rim override
    if snap.fallsZone ~= "Safe" then
        nav.HarborExitDirX = nil
        nav.HarborExitDirZ = nil
        targetX = targetX * 0.12 + snap.fallsInX * 2.4
        targetZ = targetZ * 0.12 + snap.fallsInZ * 2.4
    -- Real 3D Harbor-Exit mode: follow the boat's own open bay exit until clear into open sea
    -- (prevents Auto Danger Zone / circular SeaMap.toShore from routing sideways to another dock!)
    elseif Config.AvoidHazards and Config.NavAvoidIsles and snap.toShore and snap.toShore < 320 then
        local exX, exZ = Hazards.Nav.PickHarborExit(pos, lx, lz, profile, snap, seaLevel, rayParams)
        targetX, targetZ = exX, exZ
        exitingHarbor = true
    elseif snap.toShore and snap.toShore >= 360 then
        nav.HarborExitDirX = nil
        nav.HarborExitDirZ = nil
        nav.HarborPath = nil
        nav.HarborPathIdx = 1
    end

    local tm = math.sqrt(targetX * targetX + targetZ * targetZ)
    if tm > 0.001 then targetX, targetZ = targetX / tm, targetZ / tm else targetX, targetZ = lx, lz end

    -- Clean stop if player just arrived at a clicked 3D Waypoint (hx == 0 and hz == 0)
    if math.abs(targetX) < 0.001 and math.abs(targetZ) < 0.001 then
        nav.LastSteer = 0
        nav.LastThrottle = 0
        nav.StatusText = "Destino OK"
        pushMap3D("Destino OK")
        return {
            throttle = 0, steer = 0,
            flightBoost = false, suppressBoost = true, flightTargetLift = 0,
            openStraight = false, freeDist = 0, gap = nil, status = "Destino OK",
        }
    end

    -- Direct mode when AvoidHazards toggle is off (checked BEFORE A* so turning it OFF truly disables detouring!)
    if not Config.AvoidHazards then
        if m3d and type(m3d.PlanRoute) == "function" then
            pcall(m3d.PlanRoute, pos, targetX, targetZ, profile, snap, extraMargin, { includeCam = false, speed = profile.speed })
        end
        local rx, rz = -lz, lx
        local sideDot = targetX * rx + targetZ * rz
        local fwdDot = targetX * lx + targetZ * lz
        local angErr = math.atan2(sideDot, fwdDot)
        local rawSteer = (math.abs(angErr) >= 0.48) and ((angErr >= 0) and 1 or -1) or math.clamp(angErr * 1.85, -1, 1)
        local liveYawRate = (tel and tonumber(tel.steer)) or 0
        local hasFixedTR = (profile.fixedTR ~= nil and profile.fixedTR > 0)
        local steer = Hazards.Nav.QuantizeSteerInput(rawSteer, liveYawRate, hasFixedTR)
        nav.LastSteer = steer
        nav.CommitSide = 0
        nav.CommitUntil = 0
        nav.StatusText = "Directo"
        nav.LastFreeDist = profile.lookahead
        nav.LastGapDist = nil
        nav.LastThrottle = 1
        nav.LastMode = "Direct"
        pushMap3D("Directo")
        return {
            throttle = 1,
            steer = steer,
            flightBoost = false,
            suppressBoost = false,
            flightTargetLift = 0,
            openStraight = (fwdDot > 0.90),
            freeDist = profile.lookahead,
            gap = nil,
            status = "Directo",
        }
    end

    -- Open-sea A* tactical routing (fuses SeaFormations + Layout.reefsIn + Danger + Waypoint!)
    local routeDriven = false
    if Config.Map3DUseAStar and (not exitingHarbor or (m3d and m3d.State and m3d.State.Waypoint)) and snap.fallsZone == "Safe" and m3d and type(m3d.PlanRoute) == "function" then
        local okR, rx, rz = pcall(m3d.PlanRoute, pos, targetX, targetZ, profile, snap, extraMargin, { includeCam = Config.Map3DCamScan, speed = profile.speed, lx = lx, lz = lz })
        if okR and rx and rz then
            targetX, targetZ = rx, rz
            routeDriven = true
        end
    end

    -- Real-time stuck detector (only triggers while actually commanding forward throttle)
    if nav.LastThrottle > 0.35 then
        if not nav.ProgressPos or nav.ProgressAt == 0 then
            nav.ProgressPos = pos
            nav.ProgressAt = now
        elseif (now - nav.ProgressAt) >= 2.2 then
            local moved = math.sqrt((pos.X - nav.ProgressPos.X)^2 + (pos.Z - nav.ProgressPos.Z)^2)
            nav.ProgressPos = pos
            nav.ProgressAt = now
            if moved < 12 and Config.NavAutoReverse then
                -- Force recompute of HarborPath so stuck recovery picks an alternate open channel!
                nav.HarborPath = nil
                nav.HarborPathIdx = 1
                local rL = workspace:Raycast(Vector3.new(pos.X, seaLevel + 10, pos.Z), Vector3.new(lz * 220, 0, -lx * 220), rayParams)
                local rR = workspace:Raycast(Vector3.new(pos.X, seaLevel + 10, pos.Z), Vector3.new(-lz * 220, 0, lx * 220), rayParams)
                local dL = rL and rL.Distance or 220
                local dR = rR and rR.Distance or 220
                -- Verified in Sim.stepDriven: yaw = yaw - v11 * (|speed| / v21) * DT
                -- So steer=+1 turns RIGHT (clockwise) even when reversing! (Legacy VehicleSeat inverts.)
                local bu = Boat.GetBoatUtil()
                local isServerBoat = (bu and type(bu.isServerBoat) == "function" and bu.isServerBoat(boat)) or (boat:GetAttribute("ServerSim") == true)
                if isServerBoat then
                    nav.ReverseSteer = (dR >= dL) and 1 or -1
                else
                    nav.ReverseSteer = (dL >= dR) and 1 or -1
                end
                nav.ReverseUntil = now + 1.65
            end
        end
    else
        nav.ProgressPos = pos
        nav.ProgressAt = now
    end

    -- Sentinel flight-over check along desired heading
    local flight = Hazards.Nav.EvaluateFlightDodge(pos, targetX, targetZ, profile, tel, seaLevel, rayParams, snap)
    if flight.flightBoost and nav.FlightActive then
        local rx, rz = -lz, lx
        local sideDot = targetX * rx + targetZ * rz
        local fwdDot = targetX * lx + targetZ * lz
        local steer = math.clamp(sideDot * 1.6, -0.55, 0.55)
        if fwdDot < -0.2 then steer = (sideDot >= 0) and 1 or -1 end
        nav.LastSteer = steer
        nav.LastThrottle = 1
        nav.LastMode = "Flight"
        nav.StatusText = string.format("Vuelo +%.0fst", nav.FlightTargetLift)
        pushMap3D(nav.StatusText)
        return {
            throttle = 1,
            steer = steer,
            flightBoost = true,
            suppressBoost = false,
            flightTargetLift = nav.FlightTargetLift,
            openStraight = false,
            freeDist = profile.lookahead,
            gap = nil,
            status = nav.StatusText,
        }
    end

    -- In harbors/piers, keep hull margin tight so we thread smoothly between dock piers!
    local effMargin = exitingHarbor and math.min(extraMargin, 8) or extraMargin
    local liveYawRate = (tel and tonumber(tel.steer)) or 0
    local hasFixedTR = (profile.fixedTR ~= nil and profile.fixedTR > 0)
    -- Quick center probe first to detect if straight path is blocked (guides wall-tangent bias)
    local centerEv = Hazards.Nav.EvaluateArc(0, pos, lx, lz, targetX, targetZ, profile, snap, rayParams, profile.width + effMargin * 2, effMargin, seaLevel, currentLift, 0, nil, liveYawRate)
    local openBiasSide = 0
    if centerEv.freeRatio < 0.85 then
        local probeY = seaLevel + 10 + math.max(currentLift * 0.85, 0)
        local rL = workspace:Raycast(Vector3.new(pos.X, probeY, pos.Z), Vector3.new(lz * 260, 0, -lx * 260), rayParams)
        local rR = workspace:Raycast(Vector3.new(pos.X, probeY, pos.Z), Vector3.new(-lz * 260, 0, lx * 260), rayParams)
        local dL = rL and rL.Distance or 260
        local dR = rR and rR.Distance or 260
        if math.abs(dL - dR) > 15 then
            openBiasSide = (dR > dL) and 1 or -1
        elseif snap.toShore and snap.toShore < 260 then
            local sideDot = snap.shoreOutX * (-lz) + snap.shoreOutZ * lx
            openBiasSide = (sideDot >= 0) and 1 or -1
        else
            openBiasSide = (nav.CommitSide ~= 0) and nav.CommitSide or 1
        end
    end

    -- Pass 1: Pure-Pursuit fidelity check FIRST (strictly clearing Sim.Steering INPUT_THRESHOLD=0.50!)
    -- State.Route is ALREADY verified against all 600+ reefs/OBBs/Layout.push, so we only verify
    -- an immediate short turning-arc clearance (340-440st) instead of spinning 2,600st into rocks!
    local prefWidth = profile.width + effMargin * 2
    local minSafe = profile.stopDist + profile.length * 0.45
    local best = centerEv
    local followingRibbon = false
    if routeDriven then
        -- Stanley + PD controller locks bow cleanly onto Hybrid A* ribbon using liveYawRate!
        local directSteer = Hazards.Nav.ComputeStanleySteer(
            pos, lx, lz, m3d and m3d.State and m3d.State.Route or nil,
            targetX, targetZ, profile, liveYawRate, hasFixedTR
        )
        local shortLook = math.clamp(profile.stopDist + profile.length * 1.35, 320, 480)
        local directEv = Hazards.Nav.EvaluateArc(directSteer, pos, lx, lz, targetX, targetZ, profile, snap, rayParams, profile.width + 16, math.min(effMargin, 10), seaLevel, currentLift, 0, shortLook, liveYawRate)
        local holdThreshold = (now < (nav.RibbonHoldUntil or 0))
            and math.max(145, minSafe * 0.68)
            or math.min(shortLook * 0.72, math.max(minSafe * 0.85, 190))
        if directEv.freeDist >= holdThreshold then
            directEv.freeDist = math.max(directEv.freeDist, profile.lookahead * 0.88)
            directEv.freeRatio = math.max(directEv.freeRatio, 0.92)
            best = directEv
            followingRibbon = true
            nav.RibbonHoldUntil = now + 0.55
        end
    end

    if not followingRibbon then
        for _, cand in ipairs(NAV_STEER_CANDIDATES) do
            if cand ~= 0 then
                local ev = Hazards.Nav.EvaluateArc(cand, pos, lx, lz, targetX, targetZ, profile, snap, rayParams, prefWidth, effMargin, seaLevel, currentLift, openBiasSide, nil, liveYawRate)
                if ev.score > best.score then
                    best = ev
                end
            end
        end
    end

    -- Pass 2: tight channel pass (beam + 6st) for narrow rock gaps & bay exits
    -- Also triggers when Pass 1 wants a sharp sideways turn (>=0.42) instead of going straight out the bay!
    local tightMode = false
    if (not followingRibbon) and (best.freeDist < minSafe or (centerEv.freeRatio < 0.72 and math.abs(best.steer) >= 0.42)) then
        local tightBest = nil
        local tightWidth = profile.width + 6
        for _, cand in ipairs(NAV_STEER_CANDIDATES) do
            local ev = Hazards.Nav.EvaluateArc(cand, pos, lx, lz, targetX, targetZ, profile, snap, rayParams, tightWidth, 4, seaLevel, currentLift, openBiasSide, nil, liveYawRate)
            if not tightBest or ev.score > tightBest.score then
                tightBest = ev
            end
        end
        if tightBest then
            local straighterExit = (math.abs(tightBest.steer) <= 0.30 and math.abs(best.steer) >= 0.42 and tightBest.freeDist >= math.max(minSafe, 220))
            if tightBest.freeDist > best.freeDist + 14 or straighterExit then
                best = tightBest
                tightMode = true
            end
        end
    end

    -- Measure hybrid gap width ONLY on the winning arc (saves ~60 raycasts/tick!)
    if Config.NavAvoidRocks and best.freeDist > 40 then
        local probeDist = math.clamp(best.freeDist * 0.45, 50, 260)
        local dAng = math.clamp((best.steer * 0.92 / math.max(profile.turnRadius, 36)) * probeDist, -0.9, 0.9)
        local dx = lx * math.cos(dAng) + (-lz) * math.sin(dAng)
        local dz = lz * math.cos(dAng) + lx * math.sin(dAng)
        local mid = Vector3.new(pos.X + dx * probeDist, seaLevel + 10 + math.max(currentLift * 0.85, 0), pos.Z + dz * probeDist)
        local gapW, hitL, hitR = Hazards.Nav.MeasureGapWidth(mid, dx, dz, profile.width * 2.2 + 85, rayParams, snap)
        if gapW and hitL and hitR then
            best.gap = gapW
        end
    end

    -- Track HarborPath heading alignment (used for 3-point turns & preventing reverse/forward ping-pong)
    local pathFwdDot = lx * targetX + lz * targetZ
    local pathSideDot = targetX * (-lz) + targetZ * lx

    -- Reverse / Pivot 3-point turn recovery (keeps turning toward HarborPath until truly cleared/aligned!)
    local revEnter = math.min(profile.stopDist + profile.length * 0.22, math.max(profile.bowOffset + 18, 95))
    local revExitDist = math.max(revEnter + 95, profile.bowOffset + 125, 220)
    local need3Point = (exitingHarbor and nav.HarborPath and #nav.HarborPath > 0 and pathFwdDot < 0.35 and best.freeDist < revExitDist)
    if Config.NavAutoReverse and (best.freeDist < revEnter or need3Point or now < nav.ReverseUntil) then
        if now >= nav.ReverseUntil then
            local sternVec = Vector3.new(-lx * (profile.sternOffset + 45), 0, -lz * (profile.sternOffset + 45))
            local sternHit = workspace:Raycast(Vector3.new(pos.X, seaLevel + 10, pos.Z), sternVec, rayParams)
            local canBack = (not sternHit) or (sternHit.Distance > profile.sternOffset + 12)
            local rL = workspace:Raycast(Vector3.new(pos.X, seaLevel + 10, pos.Z), Vector3.new(lz * 200, 0, -lx * 200), rayParams)
            local rR = workspace:Raycast(Vector3.new(pos.X, seaLevel + 10, pos.Z), Vector3.new(-lz * 200, 0, lx * 200), rayParams)
            local dL = rL and rL.Distance or 200
            local dR = rR and rR.Distance or 200
            local bu = Boat.GetBoatUtil()
            local isServerBoat = (bu and type(bu.isServerBoat) == "function" and bu.isServerBoat(boat)) or (boat:GetAttribute("ServerSim") == true)
            -- Always pivot toward HarborPath WP side during harbor escape (prevents spinning backward!)
            if exitingHarbor and nav.HarborPath and #nav.HarborPath > 0 then
                nav.ReverseSteer = isServerBoat and ((pathSideDot >= 0) and 1 or -1) or ((pathSideDot >= 0) and -1 or 1)
            elseif isServerBoat then
                nav.ReverseSteer = (dR >= dL) and 1 or -1
            else
                nav.ReverseSteer = (dL >= dR) and 1 or -1
            end
            -- Lock CommitSide to the SAME direction so Forward finishes the turn instead of undoing it!
            nav.CommitSide = isServerBoat and nav.ReverseSteer or -nav.ReverseSteer
            nav.CommitUntil = now + 1.4
            nav.ReverseUntil = canBack and (now + 0.55) or 0
            if not canBack then
                nav.LastSteer = nav.ReverseSteer
                nav.LastThrottle = 0.55
                nav.LastMode = "Pivot"
                nav.LastFreeDist = best.freeDist
                nav.StatusText = "Pivote salida"
                pushMap3D("Pivote salida")
                return {
                    throttle = 0.55,
                    steer = nav.ReverseSteer,
                    flightBoost = false,
                    suppressBoost = true,
                    flightTargetLift = 0,
                    openStraight = false,
                    freeDist = best.freeDist,
                    gap = best.gap,
                    status = "Pivote salida",
                }
            end
        elseif best.freeDist >= revExitDist and (not exitingHarbor or pathFwdDot >= 0.55) then
            nav.ReverseUntil = 0
        end
        if now < nav.ReverseUntil then
            nav.LastSteer = nav.ReverseSteer
            nav.LastThrottle = -0.65
            nav.LastMode = "Reverse"
            nav.LastFreeDist = best.freeDist
            nav.LastGapDist = best.gap
            nav.StatusText = "Reversa"
            pushMap3D("Reversa")
            return {
                throttle = -0.65,
                steer = nav.ReverseSteer,
                flightBoost = false,
                suppressBoost = true,
                flightTargetLift = 0,
                openStraight = false,
                freeDist = best.freeDist,
                gap = best.gap,
                status = "Reversa",
            }
        end
    end

    -- When following HarborPath and severely misaligned (>50 deg) with safe forward clearance,
    -- turn decisively toward the waypoint instead of hugging a dead-end wall in the opposite direction!
    if exitingHarbor and nav.HarborPath and #nav.HarborPath > 0 and pathFwdDot < 0.65 and best.freeDist >= revEnter then
        local wantSide = (pathSideDot >= 0) and 1 or -1
        if (best.steer * wantSide) < 0 then
            best.steer = wantSide * 0.88
        end
    end

    local steer = math.clamp(best.steer, -1, 1)
    local denseField = (tightMode or (snap.reefs and #snap.reefs >= 160))
    local lockDur = denseField and 1.65 or 1.15
    if math.abs(steer) >= 0.38 and best.freeRatio < 0.99 then
        local side = (steer > 0) and 1 or -1
        if nav.CommitSide == 0 then
            nav.CommitSide = side
            nav.CommitUntil = now + lockDur
        elseif nav.CommitSide ~= side then
            -- Only flip locked side if lock expired OR current path is genuinely cramped!
            if now >= nav.CommitUntil or best.freeDist < (revEnter + 45) then
                nav.CommitSide = side
                nav.CommitUntil = now + lockDur
            end
        elseif now >= nav.CommitUntil - 0.35 then
            nav.CommitUntil = now + lockDur * 0.75
        end
        nav.ClearHoldAt = 0
    elseif best.freeRatio >= 0.96 and math.abs(steer) < 0.25 then
        if (nav.ClearHoldAt or 0) == 0 then
            nav.ClearHoldAt = now
        elseif (now - nav.ClearHoldAt) >= 0.65 then
            nav.CommitSide = 0
            nav.CommitUntil = 0
        end
    else
        nav.ClearHoldAt = 0
    end

    -- Quantize final steer above Sim.Steering INPUT_THRESHOLD=0.50 (NO lerp into deadzone!)
    -- Avoid double-quantizing when followingRibbon already quantized directSteer.
    if not followingRibbon then
        steer = Hazards.Nav.QuantizeSteerInput(steer, liveYawRate, hasFixedTR)
    end

    -- Curvature-based throttle profile & AutoBoost gating (slows ahead of sharp turns!)
    local curvDeg = (m3d and m3d.State and tonumber(m3d.State.RouteCurvature)) or 0
    local straightAhead = (m3d and m3d.State and tonumber(m3d.State.RouteStraightDist)) or profile.lookahead
    local throttle = 1.0
    if best.freeDist < profile.lookahead * 0.40 then
        throttle = math.clamp(best.freeDist / math.max(profile.lookahead * 0.40, 1), 0.48, 0.90)
    elseif curvDeg >= 48 then
        throttle = 0.78
    elseif curvDeg >= 26 then
        throttle = 0.90
    elseif math.abs(steer) >= 0.90 and not followingRibbon then
        throttle = 0.72
    elseif math.abs(steer) >= 0.75 and not followingRibbon then
        throttle = 0.86
    end
    if tightMode then
        throttle = math.min(throttle, 0.74)
    end
    if centerEv.freeDist >= 135 and centerEv.freeRatio >= 0.68 and math.abs(steer) < 0.65 and curvDeg < 35 then
        throttle = math.max(throttle, 0.90)
    end

    local suppressBoost = flight.suppressBoost or (math.abs(steer) >= 0.56) or (best.freeDist < profile.stopDist + profile.length * 0.7) or (curvDeg >= 24) or (straightAhead < 600)
    local openStraight = (not flight.suppressBoost and centerEv.freeRatio >= 0.95 and centerEv.hazCost < 0.1 and best.freeRatio >= 0.95 and math.abs(steer) <= 0.28 and best.hazCost < 0.1 and not exitingHarbor and curvDeg < 18 and straightAhead >= 600)

    local status = "Libre"
    if snap.fallsZone ~= "Safe" then
        status = "SeaFalls!"
    elseif tightMode then
        status = "Canal estrecho"
    elseif exitingHarbor then
        status = "Saliendo costa"
    elseif flight.suppressBoost and centerEv.freeRatio < 0.95 then
        status = (steer >= 0) and "Rodeando muro (Der)" or "Rodeando muro (Izq)"
    elseif followingRibbon and math.abs(steer) >= 0.50 then
        status = (steer >= 0) and "Siguiendo ruta (Der)" or "Siguiendo ruta (Izq)"
    elseif centerEv.freeRatio < 0.90 or (math.abs(steer) >= 0.35 and (best.hazCost > 0.2 or best.freeRatio < 0.95)) then
        status = (steer >= 0) and "Esquiva Der" or "Esquiva Izq"
    elseif centerEv.hazCost >= 0.22 and math.abs(steer) >= 0.10 then
        status = (steer >= 0) and "Anticipa Der" or "Anticipa Izq"
    elseif openStraight and Config.CruiseSmoothSteer then
        status = "Cruise OK"
    end
    if best.gap then
        status = string.format("%s (Gap %s)", status, Hazards.Nav.FmtMeters(best.gap))
    end

    nav.LastSteer = steer
    nav.LastThrottle = throttle
    nav.LastMode = status
    nav.LastFreeDist = best.freeDist
    nav.LastGapDist = best.gap
    nav.StatusText = status
    pushMap3D(status)

    return {
        throttle = throttle,
        steer = steer,
        flightBoost = false,
        suppressBoost = suppressBoost,
        flightTargetLift = 0,
        openStraight = openStraight,
        freeDist = best.freeDist,
        gap = best.gap,
        status = status,
    }
end

-- ==============================================================================
-- SEA COMBAT & TARGET SCANNING (SeaBeasts, Terrorshark, KingGravelhead, Ships)
-- ==============================================================================
-- (Combat forward-declared near line 824 so Hazards.Nav.SnapshotObstacles can call Combat.GetSeaBossesMod)

function Combat.GetSeaBossesMod()
    return Util.SafeRequire("SeaBosses", function()
        return gameRequire(ReplicatedStorage.Modules.World.SeaBosses)
    end)
end

function Combat.GetEnemyInfo(model, category)
    if not model or not model.Parent then return nil end
    -- Skip dead/sinking entities (Update 31 Act attribute) and invulnerable ForceField targets in Enemies
    if category ~= "Ship" and model:GetAttribute("Act") == "Death" then return nil end
    if (category == "Terrorshark" or category == "Shark" or category == "FishCrew") and model:FindFirstChildOfClass("ForceField") then
        return nil
    end

    local hum = model:FindFirstChildOfClass("Humanoid")
    local hp = 0
    if hum then
        hp = hum.Health
    else
        local hpVal = model:FindFirstChild("Humanoid")
        if hpVal and (hpVal:IsA("IntValue") or hpVal:IsA("NumberValue")) then
            hp = hpVal.Value
        else
            local attrHp = model:GetAttribute("Health")
            if type(attrHp) == "number" then hp = attrHp end
        end
    end
    if hum and hp <= 0 then return nil end
    if not hum and category == "Ship" and hp <= 0 then return nil end

    local part = nil
    if category == "Ship" then
        part = model:FindFirstChild("Engine") or model.PrimaryPart or model:FindFirstChild("VehicleSeat") or model:FindFirstChildWhichIsA("BasePart", true)
    elseif Polar.Combat and type(Polar.Combat.GetValidHitPart) == "function" then
        -- Link directly to Polar.Combat hitbox resolver (supports Head, UpperTorso & SeaBeast ModelHitbox)
        part = Polar.Combat:GetValidHitPart(model)
    end
    if not part then
        part = model:FindFirstChild("Head") or model:FindFirstChild("ModelHitbox", true) or model:FindFirstChild("UpperTorso") or model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
    end
    if not part then return nil end
    -- CombatUtil:GetAttackAngle checks target.HumanoidRootPart (used for ValidateFrontHits weapons like Sanguine Art)
    local aimPart = model:FindFirstChild("HumanoidRootPart") or part

    return {
        model = model,
        part = part,
        aimPart = aimPart,
        pos = part.Position,
        category = category,
        name = model.Name,
        hp = hp,
    }
end

-- Exact real-time Terrorshark (ChainShark) telegraph watcher:
--   1) workspace._WorldOrigin.ChildAdded (ChargeModel, SharkSlam, SpinSlash, Vortex ChargeUp/Splash, BiteModel)
--   2) Animator.AnimationPlayed (ChainSharkNPC_Cleave 14977820392, Bite/Spin 14977821433)
local TERROR_FX_DODGE = {
    ChargeModel = { reason = "Terror Charge", h = 82, s = 55, dur = 1.35 },
    ChargeUp = { reason = "Terror Vortex!", h = 108, s = 75, dur = 2.15 },
    SpinSlash4 = { reason = "Terror Vortex!", h = 108, s = 75, dur = 1.95 },
    SpinSlash5 = { reason = "Terror Vortex!", h = 108, s = 75, dur = 1.95 },
    ExplosionStartImpact = { reason = "Terror Vortex!", h = 108, s = 75, dur = 1.65 },
    GroundExplosionSplashStart = { reason = "Terror Vortex!", h = 108, s = 75, dur = 1.65 },
    SharkSlam = { reason = "Terror Cleave", h = 72, s = 38, dur = 1.05 },
    SpinSlash = { reason = "Terror Spin", h = 68, s = 44, dur = 0.95 },
    SpinSlash3 = { reason = "Terror Spin", h = 68, s = 44, dur = 0.95 },
    BiteModel = { reason = "Terror Bite", h = 50, s = 32, dur = 0.65 },
}

local function triggerDodge(reason, heightBoost, sideDist, duration, originPos)
    local d = State.CombatDodge
    local now = os.clock()
    local endAt = now + duration
    -- Only overwrite if higher threat or current dodge expired
    if now >= d.ActiveUntil or heightBoost >= (d.HeightBoost or 0) - 4 then
        d.ActiveUntil = math.max(d.ActiveUntil, endAt)
        d.Reason = reason
        d.HeightBoost = math.max(heightBoost, (now < d.ActiveUntil) and d.HeightBoost or 0)
        d.SideDist = sideDist
        d.SideSign = (math.floor(now * 2) % 2 == 0) and 1 or -1
        d.OriginPos = originPos
    end
end

local function handleChainSharkEffect(effName, data)
    if not Config.AutoHuntEvents or not Config.AutoDodgeTerrorshark then return end
    if type(effName) ~= "string" or type(data) ~= "table" then return end
    if not string.find(effName, "ChainShark", 1, true) then return end
    local _, hrp = Util.GetCharacter()
    if not hrp then return end

    local fxPos = nil
    if typeof(data.CFrame) == "CFrame" then fxPos = data.CFrame.Position
    elseif typeof(data.RayPos) == "Vector3" then fxPos = data.RayPos
    elseif typeof(data.HRP) == "Instance" and data.HRP:IsA("BasePart") then fxPos = data.HRP.Position
    elseif typeof(data.Character) == "Instance" then fxPos = Util.GetModelPivotPos(data.Character) end
    if fxPos and (fxPos - hrp.Position).Magnitude > 240 then return end

    local scale = math.clamp(tonumber(data.Scale) or 1, 0.8, 2.2)
    local fullMode = Config.AutoDodgeTerrorsharkFull == true
    if not fullMode then
        -- Modo Balanceado (por defecto): esquiva ataques pesados con ventana compacta para no perder DPS
        if effName == "NPC.ChainShark.Vortex" then
            if data.ID == 2 then
                triggerDodge("Terror Vortex!", math.clamp(66 + 10 * scale, 70, 86), math.clamp(32 + 10 * scale, 36, 52), 0.85, fxPos)
            elseif data.ID == 1 then
                triggerDodge("Terror Vortex!", math.clamp(66 + 10 * scale, 70, 86), math.clamp(32 + 10 * scale, 36, 52), 0.70, fxPos)
            end
        elseif effName == "NPC.ChainShark.Charge" then
            if data.ID == 1 then
                local dur = math.clamp(tonumber(data.Duration) or 1.0, 0.45, 2.20)
                triggerDodge("Terror Charge", math.clamp(54 + 6 * scale, 56, 66), math.clamp(24 + 8 * scale, 28, 38), math.clamp(dur * 0.55, 0.35, 0.90), fxPos)
            end
        elseif effName == "NPC.ChainShark.Cleave" then
            triggerDodge("Terror Cleave", math.clamp(52 + 6 * scale, 54, 64), math.clamp(22 + 6 * scale, 24, 34), 0.48, fxPos)
        elseif effName == "NPC.ChainShark.Spin" and data.Super == true then
            triggerDodge("Terror Spin", 54, 26, 0.50, fxPos)
        end
        return
    end

    if effName == "NPC.ChainShark.Vortex" then
        -- Real Effect timing: ID=2 ChargeUp telegraph (0.60s) -> ID=1 WaterExplosion (0.95s)
        if data.ID == 2 then
            triggerDodge("Terror Vortex!", math.clamp(95 + 15 * scale, 98, 128), math.clamp(60 + 20 * scale, 68, 96), 1.70, fxPos)
        elseif data.ID == 1 then
            triggerDodge("Terror Vortex!", math.clamp(95 + 15 * scale, 98, 128), math.clamp(60 + 20 * scale, 68, 96), 1.10, fxPos)
        end
    elseif effName == "NPC.ChainShark.Charge" then
        -- Real Effect timing: ID=1 follows HRP for data.Duration; ID=2 is charge end impact (NOT Vortex!)
        if data.ID == 1 then
            local dur = math.clamp(tonumber(data.Duration) or 1.25, 0.55, 2.60)
            triggerDodge("Terror Charge", math.clamp(74 + 10 * scale, 78, 102), math.clamp(50 + 12 * scale, 54, 80), dur + 0.15, fxPos)
        elseif data.ID == 2 then
            triggerDodge("Terror Impact", 68, 46, 0.55, fxPos)
        end
    elseif effName == "NPC.ChainShark.Cleave" then
        triggerDodge("Terror Cleave", math.clamp(66 + 8 * scale, 70, 92), math.clamp(38 + 10 * scale, 40, 62), 0.95, fxPos)
    elseif effName == "NPC.ChainShark.Spin" then
        local dur = data.Super and 0.95 or 0.70
        triggerDodge("Terror Spin", math.clamp(62 + 8 * scale, 66, 88), math.clamp(40 + 10 * scale, 44, 66), dur, fxPos)
    elseif effName == "NPC.ChainShark.Bite" then
        triggerDodge("Terror Bite", 50, 32, 0.60, fxPos)
    elseif effName == "NPC.ChainShark.Splash" and data.Super == true then
        triggerDodge("Terror Splash", 64, 42, 0.75, fxPos)
    end
end

function Combat.StartDodgeWatchers()
    local d = State.CombatDodge
    -- Primary: Real Blox Fruits Effect.Bindable stream (0ms exact Name/ID/Duration/Scale/HRP!)
    if not d.EffectBindableConn then
        local effMod = ReplicatedStorage:FindFirstChild("Effect")
        local bind = effMod and effMod:FindFirstChild("Bindable")
        if bind and bind:IsA("BindableEvent") then
            d.EffectBindableConn = bind.Event:Connect(function(action, modInst, data, meta)
                if action ~= "spawn" then return end
                local effName = (type(meta) == "table" and meta.Name)
                    or (typeof(modInst) == "Instance" and ("NPC.ChainShark." .. modInst.Name))
                    or ""
                handleChainSharkEffect(effName, data)
            end)
        end
    end
    -- Fallback only if Effect.Bindable is unavailable
    if not d.EffectBindableConn and not d.WorldOriginConn then
        local wo = workspace:FindFirstChild("_WorldOrigin")
        if not wo then return end
        d.WorldOriginConn = wo.DescendantAdded:Connect(function(desc)
            if not Config.AutoHuntEvents or not Config.AutoDodgeTerrorshark then return end
            local spec = TERROR_FX_DODGE[desc.Name]
            if not spec then return end
            local _, hrp = Util.GetCharacter()
            if not hrp then return end
            local fxPos = Util.GetModelPivotPos(desc)
            if not fxPos and desc:IsA("BasePart") then
                fxPos = desc.Position
            end
            if fxPos and (fxPos - hrp.Position).Magnitude <= 210 then
                triggerDodge(spec.reason, spec.h, spec.s, spec.dur, fxPos)
            end
        end)
    end
end

function Combat.StopDodgeWatchers()
    local d = State.CombatDodge
    if d.EffectBindableConn then
        pcall(function() d.EffectBindableConn:Disconnect() end)
        d.EffectBindableConn = nil
    end
    if d.WorldOriginConn then
        pcall(function() d.WorldOriginConn:Disconnect() end)
        d.WorldOriginConn = nil
    end
    for anim, conn in pairs(d.WatchedAnims) do
        pcall(function() conn:Disconnect() end)
        d.WatchedAnims[anim] = nil
    end
    d.ActiveUntil = 0
    d.Reason = "Ninguno"
    d.HeightBoost = 0
    d.SideDist = 0
    d.OriginPos = nil
    d.Retreating = false
    d.TerrorNearbyAt = 0
    d.LastStatus = "Idle"
end

function Combat.WatchTerrorsharkAnimator(model)
    if not Config.AutoDodgeTerrorshark or not model then return end
    local hum = model:FindFirstChildOfClass("Humanoid")
    local anim = hum and hum:FindFirstChildOfClass("Animator")
    if not anim or State.CombatDodge.WatchedAnims[anim] then return end
    State.CombatDodge.WatchedAnims[anim] = anim.AnimationPlayed:Connect(function(track)
        if not Config.AutoHuntEvents or not Config.AutoDodgeTerrorshark then return end
        local fullMode = Config.AutoDodgeTerrorsharkFull == true
        -- En modo Balanceado evitamos duplicar el dodge si Effect.Bindable ya esta activo
        if not fullMode and State.CombatDodge.EffectBindableConn then return end
        local id = track.Animation and tostring(track.Animation.AnimationId or "") or ""
        local name = track.Name and string.lower(track.Name) or ""
        local pos = Util.GetModelPivotPos(model)
        if not fullMode then
            if string.find(name, "vortex", 1, true) then
                triggerDodge("Terror Vortex!", 72, 38, 0.85, pos)
            elseif string.find(name, "charge", 1, true) then
                triggerDodge("Terror Charge", 58, 28, 0.60, pos)
            elseif string.find(id, "14977820392", 1, true) or string.find(name, "cleave", 1, true) then
                triggerDodge("Terror Cleave", 54, 24, 0.45, pos)
            end
            return
        end
        if string.find(id, "14977820392", 1, true) or string.find(name, "cleave", 1, true) then
            triggerDodge("Terror Cleave", 72, 38, 1.05, pos)
        elseif string.find(id, "14977821433", 1, true) or string.find(name, "bite", 1, true) or string.find(name, "spin", 1, true) then
            triggerDodge("Terror Bite/Spin", 64, 38, 0.90, pos)
        elseif string.find(name, "vortex", 1, true) then
            triggerDodge("Terror Vortex!", 108, 75, 2.00, pos)
        elseif string.find(name, "charge", 1, true) then
            triggerDodge("Terror Charge", 82, 55, 1.35, pos)
        end
    end)
end

-- Exact SeaBeast / Rumbling Waters threat scanner using SeaBeastPose attributes (Act, ActAt, ActAim)
function Combat.EvaluateSeaBeastThreat(myPos)
    if not Config.AutoDodgeSeaBeast then return nil end
    local sbf = workspace:FindFirstChild("SeaBeasts")
    if not sbf then return nil end
    local now = workspace:GetServerTimeNow()
    local bestThreat = nil
    for _, sb in ipairs(sbf:GetChildren()) do
        if sb:IsA("Model") then
            local act = sb:GetAttribute("Act")
            if act == "Beam" or act == "Roar" or act == "Volley" or act == "Coil" or act == "Strike" or act == "Toss" then
                local pos = Util.GetModelPivotPos(sb)
                if pos and (pos - myPos).Magnitude <= 520 then
                    local at = tonumber(sb:GetAttribute("ActAt")) or now
                    local elapsed = math.max(now - at, 0)
                    local h, s, dur, orbit = 92, 55, 1.1, false
                    if act == "Beam" then
                        h, s, dur = 114, 88, math.clamp(2.85 - elapsed, 0.35, 2.9)
                    elseif act == "Roar" then
                        h, s, dur = 108, 72, math.clamp(3.45 - elapsed, 0.35, 3.5)
                    elseif act == "Volley" then
                        h, s, dur, orbit = 86, 72, math.clamp(3.65 - elapsed, 0.35, 3.7), true
                    elseif act == "Coil" or act == "Strike" or act == "Toss" then
                        h, s, dur = 94, 50, math.clamp(1.05 - elapsed, 0.35, 1.1)
                    end
                    if not bestThreat or h > bestThreat.h then
                        bestThreat = { reason = "SB " .. tostring(act), h = h, s = s, dur = dur, pos = pos, orbit = orbit, model = sb }
                    end
                end
            end
        end
    end
    return bestThreat
end

local function isSeaSkillReady(tool, key)
    if not tool then return false end
    local pgui = LocalPlayer:FindFirstChild("PlayerGui")
    local main = pgui and pgui:FindFirstChild("Main")
    local skills = main and main:FindFirstChild("Skills")
    if not skills then return true end
    local folder = skills:FindFirstChild(tool.Name)
    if not folder then return true end
    local kFrame = folder:FindFirstChild(key)
    if not kFrame then return false end
    local cd = kFrame:FindFirstChild("Cooldown")
    if cd and cd.Visible and cd.Size.X.Scale > 0.05 then return false end
    return true
end

function Combat.FindAllTargets(maxRange)
    local _, hrp = Util.GetCharacter()
    local myPos = hrp and hrp.Position or Vector3.zero
    local range = maxRange or Config.EventRange
    local targets = {}

    local function consider(info, priority)
        if not info or not info.pos then return end
        local d = (info.pos - myPos).Magnitude
        if d <= range then
            info.dist = d
            info.priority = priority
            table.insert(targets, info)
        end
    end

    -- 1. KingGravelhead (SeaBoss tag)
    if Config.HuntKingGravelhead then
        local sb = Combat.GetSeaBossesMod()
        if sb and type(sb.getBodies) == "function" then
            local now = workspace:GetServerTimeNow()
            pcall(function()
                for _, body in ipairs(sb.getBodies()) do
                    if body.mode ~= "Dead" then
                        local headPos = sb.headAt(body, now)
                        local rep = body.replicator
                        local bossRoot = rep and rep:FindFirstChild("BossRoot")
                        local part = (bossRoot and bossRoot:IsA("BasePart")) and bossRoot or nil
                        local pos = headPos or (part and part.Position)
                        if pos and rep then
                            consider({
                                model = rep,
                                part = part,
                                pos = pos,
                                category = "SeaBoss",
                                name = body.kind or "KingGravelhead",
                                hp = tonumber(rep:GetAttribute("Health")) or 1,
                            }, 1)
                        end
                    end
                end
            end)
        end
    end

    -- 2. SeaBeasts & Leviathan
    local sbFolder = workspace:FindFirstChild("SeaBeasts")
    if sbFolder then
        for _, child in ipairs(sbFolder:GetChildren()) do
            if child:IsA("Model") then
                local isLevy = string.find(child.Name, "Leviathan", 1, true) ~= nil
                if isLevy and Config.HuntLeviathan and SeaEvents.Leviathan and SeaEvents.Leviathan.Unlocked == true then
                    if not child:FindFirstChild("SegmentOf") then
                        consider(Combat.GetEnemyInfo(child, "Leviathan"), 1)
                    end
                elseif not isLevy and Config.HuntSeaBeast then
                    consider(Combat.GetEnemyInfo(child, "SeaBeast"), 2)
                end
            end
        end
    end

    -- 3. Sea Enemies (Terrorshark, Shark, Piranha, Fish Crew)
    local enemies = workspace:FindFirstChild("Enemies")
    if enemies then
        for _, mob in ipairs(enemies:GetChildren()) do
            if mob:IsA("Model") and mob:GetAttribute("IsBoat") ~= true then
                local lname = string.lower(mob.Name)
                local isTerror = string.find(lname, "terrorshark", 1, true) ~= nil or string.find(lname, "terror shark", 1, true) ~= nil
                if Config.HuntTerrorshark and isTerror then
                    local info = Combat.GetEnemyInfo(mob, "Terrorshark")
                    if info then
                        -- Engage dodge watchers immediately on detection (before AttackTarget's first tick!)
                        Combat.StartDodgeWatchers()
                        Combat.WatchTerrorsharkAnimator(mob)
                        consider(info, 2)
                    end
                elseif Config.HuntSharksPiranhas and (not isTerror) and (string.find(lname, "piranha", 1, true) or string.find(lname, "shark", 1, true)) then
                    consider(Combat.GetEnemyInfo(mob, "Shark"), 3)
                elseif Config.HuntFishCrew and string.find(lname, "fish crew", 1, true) then
                    consider(Combat.GetEnemyInfo(mob, "FishCrew"), 3)
                end
            end
        end
    end

    -- 4. Enemy NPC Ships
    if Config.HuntEnemyShips then
        local boatsFolder = workspace:FindFirstChild("Boats")
        if boatsFolder then
            for _, ship in ipairs(boatsFolder:GetChildren()) do
                if ship:IsA("Model") and Boat.IsNpcShip(ship) then
                    consider(Combat.GetEnemyInfo(ship, "Ship"), 4)
                end
            end
        end
    end

    -- If Terrorshark is present, track proximity and clear nearby Sharks/Piranhas/FishCrew first
    local terrorPositions = {}
    local nearestTerrorDist = math.huge
    for _, t in ipairs(targets) do
        if t.category == "Terrorshark" and t.pos then
            table.insert(terrorPositions, t.pos)
            if t.dist < nearestTerrorDist then
                nearestTerrorDist = t.dist
            end
        end
    end
    if nearestTerrorDist <= 600 then
        State.CombatDodge.TerrorNearbyAt = os.clock()
    end
    if Config.KillEscortsBeforeTerror and #terrorPositions > 0 then
        for _, t in ipairs(targets) do
            if t.category == "Shark" or t.category == "FishCrew" then
                local nearEscort = false
                for _, tp in ipairs(terrorPositions) do
                    if (t.pos - tp).Magnitude <= 480 then
                        nearEscort = true
                        break
                    end
                end
                if not nearEscort and nearestTerrorDist <= 600 and t.dist <= 420 then
                    nearEscort = true
                end
                if nearEscort and t.priority > 1.8 then
                    t.priority = 1.8
                end
            end
        end
    end

    local locked = State.CombatDodge.LockedModel
    table.sort(targets, function(a, b)
        if a.priority ~= b.priority then
            return a.priority < b.priority
        end
        -- Rumbling Waters smart kill order: finish lowest-HP SeaBeast first to drop incoming beams!
        if a.category == "SeaBeast" and b.category == "SeaBeast" and a.hp > 0 and b.hp > 0 then
            if math.abs(a.hp - b.hp) > 5000 then
                return a.hp < b.hp
            end
        end
        -- Hysteresis keeps focus on the active Shark/Piranha/Terrorshark instead of oscillating every 0.04s tick
        if locked and a.category == b.category and (a.model == locked or b.model == locked) then
            if math.abs(a.dist - b.dist) <= 65 then
                return a.model == locked
            end
        end
        return a.dist < b.dist
    end)

    return targets
end

function Combat.AttackTarget(info)
    if not seaEventsOwns("combat") then return end
    local char, hrp, hum = Util.GetCharacter()
    if not char or not hrp or not info or not info.pos then return end
    if hum and hum.Sit then
        Crew.CapturePreCombatSnapshot(Boat.GetActiveTargetBoat())
        Boat.Dismount()
    end

    Combat.StartDodgeWatchers()
    if info.category == "Terrorshark" then
        Combat.WatchTerrorsharkAnimator(info.model)
    end

    -- Ensure Buso Haki is active automatically (linked to PolarAutoBusoEnabled)
    if getgenv().PolarAutoBusoEnabled ~= false and not char:FindFirstChild("HasBuso") and (os.clock() - State.CombatDodge.LastBusoAt) >= 4 then
        State.CombatDodge.LastBusoAt = os.clock()
        pcall(Util.InvokeCommF, "Buso")
    end

    local waterY = Util.GetWaterHeight(info.pos.X, info.pos.Z)
    -- Allow descending slightly below water surface when Sharks/Piranhas/Terrorsharks dive so M1s stay in range
    local minTargetY = (info.category == "Shark") and (waterY - 12)
        or ((info.category == "Terrorshark") and (waterY - 8) or waterY)
    local targetY = math.max(info.pos.Y, minTargetY)
    local now = os.clock()
    local d = State.CombatDodge
    local hpPct = (hum and hum.MaxHealth > 0) and (hum.Health / hum.MaxHealth) or 1
    local terrorContext = (info.category == "Terrorshark") or ((now - (d.TerrorNearbyAt or 0)) <= 6)

    -- Safe sky retreat & HP recovery (applies to BOTH Full and Balanced Terrorshark dodge modes)
    if Config.AutoRetreatTerror and hum and hum.MaxHealth > 0 then
        local startPct = Config.RetreatStartPct or 0.25
        local resumePct = Config.RetreatResumePct or 0.70
        if not d.Retreating and terrorContext and hpPct <= startPct then
            d.Retreating = true
        elseif d.Retreating and hpPct >= resumePct then
            d.Retreating = false
        end
    else
        d.Retreating = false
    end

    if d.Retreating then
        State.FastCombatTarget = nil
        local skyY = math.max(waterY, info.pos.Y) + (Config.RetreatSkyHeight or 360)
        local away = Vector3.new(hrp.Position.X - info.pos.X, 0, hrp.Position.Z - info.pos.Z)
        local awayDir = (away.Magnitude > 1) and away.Unit or Vector3.new(1, 0, 0)
        local retreatPos = Vector3.new(info.pos.X + awayDir.X * 85, skyY, info.pos.Z + awayDir.Z * 85)
        local retreatCF = CFrame.new(retreatPos)
        d.LastStatus = string.format("Recuperando (%d%%/%d%%)", math.floor(hpPct * 100 + 0.5), math.floor((Config.RetreatResumePct or 0.70) * 100 + 0.5))
        if (hrp.Position - retreatPos).Magnitude > 95 then
            Util.SafeMoveTo(retreatCF)
        else
            if Polar.Combat then
                Polar.Combat.TargetHoverCFrame = retreatCF
                if type(Polar.Combat.AcquireHover) == "function" then
                    pcall(Polar.Combat.AcquireHover, Polar.Combat, hrp, { owner = "sea_events", preventFallState = true })
                end
            end
            pcall(function()
                hrp.CFrame = retreatCF
                hrp.AssemblyLinearVelocity = Vector3.zero
                hrp.AssemblyAngularVelocity = Vector3.zero
            end)
        end
        return
    end

    -- Multi-threat dodge fusion (Terrorshark telegraphs + ALL nearby SeaBeasts in Rumbling Waters!)
    local sbThreat = Combat.EvaluateSeaBeastThreat(hrp.Position)
    d.LockedModel = info.model
    local dodging = false
    local dodgeH, dodgeSide, dodgeOrbit, dodgeOrigin, dodgeReason = 0, 0, false, info.pos, "OK"

    if now < d.ActiveUntil then
        if d.PrevActiveUntil ~= d.ActiveUntil then
            d.PrevActiveUntil = d.ActiveUntil
            d.DodgeStartedAt = now
        end
        dodging = true
        dodgeH = d.HeightBoost
        dodgeSide = d.SideDist
        dodgeOrigin = d.OriginPos or info.pos
        dodgeReason = d.Reason
    else
        d.PrevActiveUntil = 0
        d.DodgeStartedAt = 0
        d.HeightBoost = 0
        d.SideDist = 0
    end
    if sbThreat and (not dodging or sbThreat.h >= dodgeH) then
        dodging = true
        dodgeH = sbThreat.h
        dodgeSide = sbThreat.s
        dodgeOrbit = sbThreat.orbit == true
        dodgeOrigin = sbThreat.pos
        dodgeReason = sbThreat.reason
    end

    -- Short velocity lead keeps hover glued over fast-moving Terrorsharks, Sharks & Piranhas!
    local leadPos = info.pos
    if (info.category == "Terrorshark" or info.category == "Shark") and info.part and info.part:IsA("BasePart") then
        local v = info.part.AssemblyLinearVelocity
        local hv = Vector3.new(v.X, 0, v.Z)
        if hv.Magnitude > 6 then
            local maxLead = (info.category == "Terrorshark") and 28 or 22
            local lead = hv * 0.08
            if lead.Magnitude > maxLead then lead = lead.Unit * maxLead end
            leadPos = Vector3.new(info.pos.X + lead.X, info.pos.Y, info.pos.Z + lead.Z)
        end
    end

    -- Equip target weapon first so ValidateFrontHits reads the active tool on the same tick
    local curTool = Util.EquipWeaponByType(Config.WeaponType) or char:FindFirstChildOfClass("Tool")

    -- Detect real WeaponData.ValidateFrontHits (true on Sanguine Art & Divine Art!)
    local needFrontAngle = false
    if curTool then
        local wdMod = Util.SafeRequire("WeaponData", function()
            return gameRequire(ReplicatedStorage.Modules.WeaponData)
        end)
        if wdMod then
            local pure = string.lower((string.gsub(curTool.Name, "%s", "")))
            local wData = wdMod[pure]
            if wData and wData.ValidateFrontHits == true then
                needFrontAngle = true
            end
        end
    end

    local aimPart = (needFrontAngle and info.aimPart and info.aimPart.Parent) and info.aimPart or info.part
    local aimPos = (aimPart and aimPart:IsA("BasePart")) and aimPart.Position or info.pos

    -- Compute hover/dodge target position (linked directly to Polar.Combat:AcquireHover & MaintainHover!)
    local desiredPos
    if dodging then
        local baseY = math.max(waterY, targetY) + dodgeH
        local away = Vector3.new(hrp.Position.X - dodgeOrigin.X, 0, hrp.Position.Z - dodgeOrigin.Z)
        local latDir = (away.Magnitude > 1) and away.Unit or Vector3.new(1, 0, 0)
        if dodgeOrbit then
            local ang = now * 2.4
            latDir = Vector3.new(math.cos(ang), 0, math.sin(ang))
        elseif dodgeSide > 0 then
            -- Perpendicular + slight radial escape
            local perp = Vector3.new(-latDir.Z * d.SideSign, 0, latDir.X * d.SideSign)
            latDir = (perp * 0.78 + latDir * 0.22).Unit
        end
        desiredPos = Vector3.new(leadPos.X + latDir.X * dodgeSide, baseY, leadPos.Z + latDir.Z * dodgeSide)
        d.LastStatus = "Dodge: " .. tostring(dodgeReason)
    else
        -- Safe M1 sweet spot:
        --   Terrorshark: >=34st (capped at 38st) clears upward lunge inside Melee range
        --   Shark/Piranha: <=18st (matches core.lua's 16.5st farm distance!)
        --   FishCrew: <=20st | SeaBeast: <=24st
        local safeH = Config.HoverHeight
        if info.category == "SeaBeast" then
            safeH = math.min(Config.HoverHeight, 24)
        elseif info.category == "Terrorshark" then
            safeH = math.clamp(Config.HoverHeight, 34, 38)
        elseif info.category == "Shark" then
            safeH = math.min(Config.HoverHeight, 18)
        elseif info.category == "FishCrew" then
            safeH = math.min(Config.HoverHeight, 20)
        end
        -- For ValidateFrontHits weapons (Sanguine Art / Divine Art), add compact horizontal stand-off
        -- so CombatUtil:GetAttackAngle stays strictly < 74.5 deg (1.3 rad) while staying close in melee range!
        local offX, offZ = 0, 0
        if needFrontAngle then
            local hd = Vector3.new(hrp.Position.X - leadPos.X, 0, hrp.Position.Z - leadPos.Z)
            local hu = (hd.Magnitude > 1) and hd.Unit or Vector3.new(0, 0, 1)
            local stand = math.clamp(safeH * 0.5, 8, 18)
            offX, offZ = hu.X * stand, hu.Z * stand
        end
        desiredPos = Vector3.new(leadPos.X + offX, targetY + safeH, leadPos.Z + offZ)
        d.LastStatus = "Atacando: " .. tostring(info.name)
    end

    local desiredCF = CFrame.lookAt(desiredPos, aimPos)
    if Polar.Combat and type(Polar.Combat.MaintainHover) == "function" then
        local dist = (hrp.Position - desiredPos).Magnitude
        if dist > 95 then
            Util.SafeMoveTo(desiredCF)
        elseif not dodging and not needFrontAngle and info.part and math.abs(desiredPos.X - info.part.Position.X) < 1 and math.abs(desiredPos.Z - info.part.Position.Z) < 1 then
            pcall(Polar.Combat.MaintainHover, Polar.Combat, info.part, math.max(desiredPos.Y - info.part.Position.Y, 16), { owner = "sea_events", preventFallState = true })
        else
            -- Always hold the shared BodyVelocity anchor + TargetHoverCFrame (prevents falling into sea during Sanguine Art / lead / dodge ticks)
            Polar.Combat.TargetHoverCFrame = desiredCF
            if type(Polar.Combat.AcquireHover) == "function" then
                pcall(Polar.Combat.AcquireHover, Polar.Combat, hrp, { owner = "sea_events", preventFallState = true })
            end
            if not seaEventsOwns("combat") then return end
            pcall(function()
                hrp.CFrame = desiredCF
                hrp.AssemblyLinearVelocity = Vector3.zero
                hrp.AssemblyAngularVelocity = Vector3.zero
            end)
        end
    else
        Util.SafeMoveTo(desiredCF)
    end

    -- Direct link to Polar's main combat engine (25Hz hover/dodge + native Heartbeat M1 pulse!)
    if Polar.Combat and info.part then
        local atkRange = (info.category == "SeaBeast") and 115 or 72
        local actualDist = (hrp.Position - info.part.Position).Magnitude
        local dodgeAge = now - (d.DodgeStartedAt or now)
        local minSwingWait = (Config.AutoDodgeTerrorsharkFull == true or sbThreat ~= nil) and 0.45 or 0.12
        local safeToSwing = (not dodging) or (dodgeH < 95 and dodgeAge >= minSwingWait)
        local atkDelay = (Polar.Combat.FastAttackDelay ~= nil) and Polar.Combat.FastAttackDelay or 0
        pcall(function()
            Polar.Combat:SetAimTarget(aimPart, { preservePitch = true })
            if safeToSwing and actualDist <= atkRange then
                Polar.Combat:ExecuteAttack(info.model, info.part, {
                    owner = "sea_events",
                    includeSeaBeasts = true,
                    range = atkRange,
                    maxAoE = 10,
                    noAim = true,
                    delay = atkDelay,
                    minCooldown = atkDelay,
                })
                State.FastCombatTarget = {
                    model = info.model,
                    part = info.part,
                    aimPart = aimPart,
                    range = atkRange,
                    expiresAt = now + 0.12,
                }
            else
                State.FastCombatTarget = nil
            end
        end)
    else
        State.FastCombatTarget = nil
    end

    -- Skills are restricted ONLY to NPC Ships (no MovesetClientRunner tapCooldown=10s / busy locks on creatures!)
    if not dodging and Config.UseSkills and info.category == "Ship" and Polar.Combat and type(Polar.Combat.CastKey) == "function" and info.part then
        if (now - (d.LastSkillAt or 0)) >= 0.35 then
            local tool = char:FindFirstChildOfClass("Tool")
            local keys = { "Z", "X", "C", "V" }
            for offset = 1, #keys do
                local idx = ((d.SkillIdx or 0) + offset - 1) % #keys + 1
                local key = keys[idx]
                if not tool or isSeaSkillReady(tool, key) then
                    d.SkillIdx = idx
                    d.LastSkillAt = now
                    pcall(function()
                        Polar.Combat:CastKey(key, 0.12, info.part, { owner = "sea_events", preservePitch = true, noHover = true })
                    end)
                    break
                end
            end
        end
    end
end

function Combat.PulseFastCombat()
    if not Util.IsAlive() or not State.ActiveCombat or State.CombatDodge.Retreating or not seaEventsOwns("combat") then
        State.FastCombatTarget = nil
        return
    end
    local targetInfo = State.FastCombatTarget
    if not targetInfo then return end
    local now = os.clock()
    if now > targetInfo.expiresAt or not targetInfo.model or not targetInfo.model.Parent or not targetInfo.part or not targetInfo.part.Parent then
        State.FastCombatTarget = nil
        return
    end
    if not Polar.Combat then return end
    local atkDelay = (Polar.Combat.FastAttackDelay ~= nil) and Polar.Combat.FastAttackDelay or 0
    if atkDelay > 0 and (now - (State.LastFastCombatAt or 0)) < atkDelay then
        return
    end
    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not hrp or not hum or hum.Health <= 0 then return end
    if (hrp.Position - targetInfo.part.Position).Magnitude > targetInfo.range then return end
    State.LastFastCombatAt = now
    local aimP = (targetInfo.aimPart and targetInfo.aimPart.Parent) and targetInfo.aimPart or targetInfo.part
    Polar.Combat:SetAimTarget(aimP, { preservePitch = true })
    Polar.Combat:ExecuteAttack(targetInfo.model, targetInfo.part, {
        owner = "sea_events",
        includeSeaBeasts = true,
        range = targetInfo.range,
        maxAoE = 10,
        noAim = true,
        delay = atkDelay,
        minCooldown = atkDelay,
    })
end

-- ==============================================================================
-- CANNONS & BROADSIDES (Verified CannonAmmo & CannonVolley protocol)
-- ==============================================================================
local Cannons = {}

function Cannons.GetModules()
    local ammo = Util.SafeRequire("CannonAmmoMod", function()
        return gameRequire(ReplicatedStorage.Modules.Boats.CannonAmmo)
    end)
    local seatUtil = Util.SafeRequire("SeatUtil", function()
        return gameRequire(ReplicatedStorage.Util.SeatUtil)
    end)
    local comps = Util.SafeRequire("BoatComponents", function()
        return gameRequire(ReplicatedStorage.Modules.Boats.Components)
    end)
    return ammo, seatUtil, comps
end

function Cannons.StepTurret()
    if not Config.AutoTurretCannon then return end
    if os.clock() - State.LastTurretTick < 0.2 then return end

    local char = LocalPlayer.Character
    if not char then return end
    local ammoMod, seatUtil = Cannons.GetModules()
    if not ammoMod or not seatUtil or type(seatUtil.getCannon) ~= "function" then return end

    local okC, cannon = pcall(seatUtil.getCannon, char)
    if not okC or not cannon then return end
    if cannon:FindFirstChild("Cooldown") then return end

    local okIsAmmo, isAmmo = pcall(ammoMod.isAmmoCannon, cannon)
    if not okIsAmmo or not isAmmo then return end

    local targets = Combat.FindAllTargets(Config.CannonRange)
    local target = targets[1]
    if not target or not target.pos then return end

    local seat = cannon:FindFirstChild("Seat")
    local okRig, rig = pcall(ammoMod.getRig, cannon)
    local okAmmo, ammo = pcall(ammoMod.get, nil)
    if not seat or not seat:IsA("BasePart") or not okRig or not rig or not okAmmo or not ammo then return end

    local arc = nil
    pcall(function() arc = ammoMod.arcOf(ammo) end)
    local okLay, yaw, pitch, speed, isNear = pcall(ammoMod.lay, seat.CFrame, rig, target.pos, ammo.Speed, arc)
    if not okLay or type(yaw) ~= "number" or type(pitch) ~= "number" then return end

    State.LastTurretTick = os.clock()

    local cannonAimEv = Util.GetRemoteEvent("CannonAim")
    if cannonAimEv then
        local aimVec = Vector2.new(yaw, pitch)
        pcall(function() cannonAimEv:FireServer(cannon, aimVec) end)
        State.LastTurretAim = aimVec
    end

    local okMuz, muzzle = pcall(ammoMod.getMuzzle, seat.CFrame, rig, yaw, pitch)
    if okMuz and muzzle then
        Util.InvokeCommF("FireCannonAimed", muzzle.Position, muzzle.LookVector, speed or ammo.Speed, isNear == true)
    end
end

function Cannons.StepBroadside()
    if not Config.AutoBroadsideVolley then return end
    if os.clock() - State.LastVolleyTick < 0.8 then return end

    local driven = Boat.GetDrivenBoat()
    if not driven then return end

    local ammoMod, _, comps = Cannons.GetModules()
    if not ammoMod then return end

    local targets = Combat.FindAllTargets(Config.CannonRange)
    local target = targets[1]
    if not target or not target.pos then return end

    local ready = {}
    for _, child in ipairs(driven:GetChildren()) do
        local okA, isAmmo = pcall(ammoMod.isAmmoCannon, child)
        if okA and isAmmo and not child:FindFirstChild("Cooldown") then
            local destroyed = false
            if comps and type(comps.getState) == "function" then
                local okS, st = pcall(comps.getState, child)
                destroyed = okS and st == "Destroyed"
            end
            if not destroyed then
                table.insert(ready, child)
            end
        end
    end

    if #ready > 0 then
        State.LastVolleyTick = os.clock()
        Util.InvokeCommF("FireVolley", target.pos, ready)
    end
end

-- ==============================================================================
-- SPECIAL ISLANDS & LOOT (Mirage, Kitsune/BlueMoon, Prehistoric, Leviathan, Dig)
-- ==============================================================================
local Islands = {}

function Islands.FindMirageGear()
    local map = workspace:FindFirstChild("Map")
    local mystic = map and map:FindFirstChild("MysticIsland")
    if not mystic then return nil end
    for _, d in ipairs(mystic:GetDescendants()) do
        if d:IsA("BasePart") then
            local lower = string.lower(d.Name)
            if string.find(lower, "gear", 1, true) then
                return d
            end
            if d:IsA("MeshPart") and d.Material == Enum.Material.Neon and d.Size.Magnitude < 20 then
                local c = d.Color
                if c.B > 0.65 and c.R < 0.55 then
                    return d
                end
            end
        end
    end
    return nil
end

function Islands.UpdateMirageESP()
    for inst, hl in pairs(State.MirageHighlights) do
        if not inst or not inst.Parent or not Config.MirageGearESP then
            pcall(function() if hl then hl:Destroy() end end)
            State.MirageHighlights[inst] = nil
        end
    end
    if not Config.MirageGearESP then return end
    local gear = Islands.FindMirageGear()
    if gear and not State.MirageHighlights[gear] then
        local ok, hl = pcall(function()
            local h = Instance.new("Highlight")
            h.Name = "Polar_MirageGearESP"
            h.FillColor = Color3.fromRGB(0, 195, 255)
            h.OutlineColor = Color3.fromRGB(255, 255, 255)
            h.FillTransparency = 0.25
            h.Adornee = gear
            h.Parent = gear
            return h
        end)
        if ok and hl then State.MirageHighlights[gear] = hl end
    end
end

function Islands.GoToMiragePeak()
    local pos, mystic = Util.GetIslandPosition("MysticIsland", "Mirage")
    if not pos then
        Util.Notify("Mirage Island", "Mirage Island no esta activa.", 3)
        return
    end
    local peak = pos + Vector3.new(0, 120, 0)
    if mystic then
        local bestY = -math.huge
        for _, d in ipairs(mystic:GetDescendants()) do
            if d:IsA("BasePart") and d.CanCollide and d.Position.Y > bestY and d.Position.Y < 900 then
                bestY = d.Position.Y
                peak = d.Position + Vector3.new(0, 8, 0)
            end
        end
    end
    Util.SafeMoveTo(CFrame.new(peak))
end

local function findLocExactPos(name)
    local wo = workspace:FindFirstChild("_WorldOrigin")
    local locs = wo and wo:FindFirstChild("Locations")
    if not locs then return nil end
    local direct = locs:FindFirstChild(name)
    if direct then
        local p = Util.GetModelPivotPos(direct)
        if p then return p end
    end
    for _, ch in ipairs(locs:GetChildren()) do
        if string.find(ch.Name, name, 1, true) then
            local p = Util.GetModelPivotPos(ch)
            if p then return p end
        end
    end
    return nil
end

function Islands.DetectStopTarget()
    local _, hrp = Util.GetCharacter()
    local myPos = hrp and hrp.Position or nil

    if Config.StopOnKitsune then
        local p = Util.GetIslandPosition("KitsuneIsland", "Kitsune") or findLocExactPos("Kitsune Island")
        if p then return "Kitsune Island", p end
    end
    if Config.StopOnPrehistoric then
        local p = Util.GetIslandPosition("PrehistoricIsland", "Prehistoric") or findLocExactPos("Prehistoric Island")
        if p then return "Prehistoric Island", p end
    end
    if Config.StopOnMirage then
        local p = Util.GetIslandPosition("MysticIsland", "Mirage") or findLocExactPos("Mirage Island")
        if p then return "Mirage Island", p end
    end
    if Config.StopOnLair then
        local masses = ReplicatedStorage:FindFirstChild("SeaIslandMasses")
        if masses then
            local startAttr = "SinkStart"
            local intelRef = SeaEvents.Intel
            if intelRef and type(intelRef.GetSinkTuning) == "function" then
                local okT, _, _, attr = pcall(intelRef.GetSinkTuning)
                if okT and type(attr) == "string" and attr ~= "" then
                    startAttr = attr
                end
            end
            local bestName, bestPos, bestDist = nil, nil, math.huge
            for _, ch in ipairs(masses:GetChildren()) do
                local frame = ch:GetAttribute("Frame")
                local sinkStart = ch:GetAttribute(startAttr)
                if typeof(frame) == "CFrame" and type(sinkStart) ~= "number" then
                    local pos = frame.Position
                    local d = myPos and (pos - myPos).Magnitude or 0
                    if d < bestDist then
                        bestDist = d
                        bestPos = pos
                        local nm = ch:GetAttribute("IslandName")
                        bestName = (type(nm) == "string" and nm ~= "") and nm or ("#" .. tostring(ch:GetAttribute("Key") or ch.Name))
                    end
                end
            end
            if bestPos then
                return "Lair (" .. tostring(bestName) .. ")", bestPos
            end
        end
    end
    return nil, nil
end

function Islands.CheckAutoSailStop()
    if not Config.AutoSail or not Config.StopOnIsland then return false end
    if not (Config.StopOnKitsune or Config.StopOnPrehistoric or Config.StopOnMirage or Config.StopOnLair) then
        return false
    end
    local now = os.clock()
    if (now - (State.LastIslandStopScan or 0)) < 0.5 then
        return false
    end
    State.LastIslandStopScan = now

    local label, pos = Islands.DetectStopTarget()
    if not label then return false end

    local distTxt = ""
    local _, hrp = Util.GetCharacter()
    if hrp and typeof(pos) == "Vector3" then
        distTxt = string.format(" (%dm)", math.floor((hrp.Position - pos).Magnitude / 3.57))
    end

    State.LastIslandStopReason = label
    Boat.StopDrivingNow()
    if not Config.AutoHuntEvents and not Config.AutoCollectGems then
        getgenv()._PolarForgeWantSeaEvents = false
    end
    State.Nav.StatusText = "Detenido: " .. label

    if (now - (State.LastIslandStopAt or 0)) >= 2.0 then
        State.LastIslandStopAt = now
        Util.Notify("Auto Sail Detenido", string.format("%s detectada%s", label, distTxt), 6)
    end
    return true
end

function Islands.LookAtMoon()
    local cam = workspace.CurrentCamera
    if not cam then return end
    local dir = Lighting:GetMoonDirection()
    local pos = cam.CFrame.Position
    cam.CFrame = CFrame.lookAt(pos, pos + dir * 1000)
end

function Islands.WakeKitsuneShrine()
    local phase = Lighting:GetAttribute("MoonPhase")
    local isBlue = Lighting:GetAttribute("IsBlueMoon")
    if phase == 5 and not isBlue then
        local ev = Util.GetRemoteEvent("TouchKitsuneStatue")
        if ev then
            pcall(function() ev:FireServer() end)
            Util.Notify("Kitsune Shrine", "Estatua tocada (MoonPhase 5).", 3)
        end
    else
        Util.Notify("Kitsune Shrine", "Requiere Luna Llena (fase 5) y no estar en Blue Moon. Fase actual: " .. tostring(phase), 3)
    end
end

function Islands.SubmitKitsuneShrine()
    local rf = Util.GetRemoteFunction("KitsuneStatuePray")
    if not rf then
        Util.Notify("Kitsune Shrine", "Remoto KitsuneStatuePray no encontrado.", 3)
        return
    end
    local ok, res = pcall(function() return rf:InvokeServer() end)
    Util.Notify("Kitsune Shrine", ok and tostring(res or "Enviado") or "Error invocando shrine.", 4)
end

function Islands.StepAzureEmbers()
    if Polar.Kitsune and Polar.Kitsune._Loaded then return false end
    if not Config.AutoAzureEmbers then return false end
    local _, hrp = Util.GetCharacter()
    if not hrp then return false end
    if not Lighting:GetAttribute("IsBlueMoon") then return false end

    local collectEv = Util.GetRemoteEvent("CollectBlueEmber")
    if not collectEv then return false end

    for _, child in ipairs(workspace:GetChildren()) do
        if child:IsA("Model") and child.Name ~= "AttachedAzureEmber" and not State.VisitedEmbers[child] then
            local part = child.PrimaryPart or child:FindFirstChildWhichIsA("BasePart", true)
            if part and part:GetAttribute("ParticleScale") ~= nil and part:GetAttribute("IsPlayerEmber") ~= true then
                State.VisitedEmbers[child] = true
                Util.SafeMoveTo(CFrame.new(part.Position + Vector3.new(0, 2, 0)))
                task.wait(0.12)
                if firetouchinterest then
                    pcall(firetouchinterest, hrp, part, 0)
                    pcall(firetouchinterest, hrp, part, 1)
                end
                pcall(function() collectEv:FireServer() end)
                task.wait(0.2)
                return true
            end
        end
    end
    return false
end

function Islands.StepPrehistoric()
    local preMod = Polar.Prehistoric or getgenv().PolarPrehistoric
    if preMod and type(preMod.IsOwned) == "function" and preMod.IsOwned() then
        return false
    end
    local acted = false
    local map = workspace:FindFirstChild("Map")
    local pre = map and map:FindFirstChild("PrehistoricIsland")
    if not pre then return false end

    -- 1. Collect Dragon Eggs if player is participant
    if Config.AutoPrehistoricEggs and LocalPlayer:GetAttribute("PrehistoricIslandParticipant") == true then
        for _, inst in ipairs(CollectionService:GetTagged("PrehistoricIslandDragonEgg")) do
            if inst.Parent then
                local prompt = inst:FindFirstChildWhichIsA("ProximityPrompt", true)
                local p = Util.GetModelPivotPos(inst)
                if prompt and prompt.Enabled and p then
                    Util.SafeMoveTo(CFrame.new(p + Vector3.new(0, 3, 0)))
                    task.wait(0.25)
                    if fireproximityprompt then
                        pcall(fireproximityprompt, prompt)
                    else
                        pcall(function()
                            prompt:InputHoldBegin()
                            task.wait((prompt.HoldDuration or 0.5) + 0.2)
                            prompt:InputHoldEnd()
                        end)
                    end
                    task.wait(0.25)
                    return true
                end
            end
        end
    end

    -- 2. Defend Prehistoric Relic from nearby enemies (Lava Golems etc.)
    if Config.AutoPrehistoricDefend then
        local core = pre:FindFirstChild("Core")
        local relic = core and core:FindFirstChild("PrehistoricRelic")
        local relicPos = Util.GetModelPivotPos(relic) or Util.GetModelPivotPos(pre)
        local enemies = workspace:FindFirstChild("Enemies")
        if relicPos and enemies then
            local bestMob, bestDist = nil, 550
            for _, mob in ipairs(enemies:GetChildren()) do
                if mob:IsA("Model") then
                    local info = Combat.GetEnemyInfo(mob, "Prehistoric")
                    if info and info.pos then
                        local d = (info.pos - relicPos).Magnitude
                        if d < bestDist then
                            bestDist = d
                            bestMob = info
                        end
                    end
                end
            end
            if bestMob then
                Combat.AttackTarget(bestMob)
                acted = true
            end
        end
    end

    return acted
end

function Islands.StepBuriedTreasure()
    if not Config.AutoDigTreasure then return false end
    if os.clock() - (State.LastTreasureScan or 0) < 2.0 then return false end
    State.LastTreasureScan = os.clock()

    local char, hrp, hum = Util.GetCharacter()
    if not char or not hrp or not hum then return false end

    local bestPrompt, bestPart, bestDist = nil, nil, 900
    for _, inst in ipairs(workspace:GetDescendants()) do
        if inst:IsA("ProximityPrompt") and inst.Name == "DigPrompt" and inst.Enabled then
            local parent = inst.Parent
            if parent and parent.Name == "BuriedTreasure" and parent:IsA("BasePart") then
                local d = (parent.Position - hrp.Position).Magnitude
                if d < bestDist then
                    bestDist = d
                    bestPrompt = inst
                    bestPart = parent
                end
            end
        end
    end

    if bestPrompt and bestPart then
        pcall(function() hum:UnequipTools() end)
        Util.SafeMoveTo(CFrame.new(bestPart.Position + Vector3.new(0, 3.2, 0)))
        task.wait(0.25)
        if fireproximityprompt then
            pcall(fireproximityprompt, bestPrompt)
            task.wait(0.4)
        else
            pcall(function()
                bestPrompt:InputHoldBegin()
                task.wait(3.3)
                bestPrompt:InputHoldEnd()
            end)
        end
        return true
    end
    return false
end

function Islands.StepChefDrops()
    if not Config.AutoChefDrops then return false end
    local _, hrp = Util.GetCharacter()
    if not hrp then return false end
    local now = workspace:GetServerTimeNow()
    local myId = LocalPlayer.UserId

    for _, inst in ipairs(CollectionService:GetTagged("ChefDrop")) do
        if inst.Parent and not State.VisitedDrops[inst] then
            if inst:GetAttribute("Spent") ~= true and inst:GetAttribute("Taken" .. tostring(myId)) ~= true then
                local landsAt = inst:GetAttribute("LandsAt")
                local at = inst:GetAttribute("At")
                if typeof(at) == "Vector3" and (type(landsAt) ~= "number" or now >= landsAt) then
                    if (at - hrp.Position).Magnitude <= 350 then
                        State.VisitedDrops[inst] = true
                        Util.SafeMoveTo(CFrame.new(at + Vector3.new(0, 2.5, 0)))
                        task.wait(0.35)
                        return true
                    end
                end
            end
        end
    end
    return false
end

-- ==============================================================================
-- SEA GEMS & SAILING PERKS TRACKER (Verified Modules.Gems & GemController.Ground)
-- ==============================================================================
local GemsTracker = {}

function GemsTracker.GetGemsMod()
    return Util.SafeRequire("GemsMod", function()
        return gameRequire(ReplicatedStorage.Modules.Gems)
    end)
end

function GemsTracker.GetPowerUpsMod()
    return Util.SafeRequire("PowerUpsMod", function()
        return gameRequire(ReplicatedStorage.Modules.DungeonCombat.PowerUps)
    end)
end

function GemsTracker.GetSailingPerksUI()
    return Util.SafeRequire("SailingPerksUI", function()
        return gameRequire(ReplicatedStorage.Controllers.UI.SailingPerks)
    end)
end

function GemsTracker.EnsureListener()
    if State.GemWatcherConn then return end
    local gemsMod = GemsTracker.GetGemsMod()
    local remoteName = (gemsMod and gemsMod.REMOTE) or "Gems"
    local ev = Util.GetRemoteEvent(remoteName)
    if not ev then return end
    local lifeSec = (gemsMod and gemsMod.LIMITS and gemsMod.LIMITS.LIFE) or 90

    local ok, conn = pcall(function()
        return ev.OnClientEvent:Connect(function(msg)
            if type(msg) ~= "table" then return end
            local now = os.clock()
            local kind = msg.type

            if kind == "Drop" and type(msg.burst) == "table" then
                local b = msg.burst
                -- Never auto-collect gems the local player intentionally shared/dropped
                if b.own == true then return end
                if type(b.id) ~= "number" or typeof(b.at) ~= "Vector3" then return end

                local onModel = (typeof(b.on) == "Instance" and b.on:IsA("Model")) and b.on or nil
                local boatId = (type(b.boatId) == "number") and b.boatId or nil
                local readyAt = now + 0.55
                local untilAt = now + lifeSec

                local function addEntry(gemId)
                    State.GemDrops[gemId] = {
                        id = gemId,
                        on = onModel,
                        boatId = boatId,
                        at = b.at,
                        readyAt = readyAt,
                        untilAt = untilAt,
                        retryAt = 0,
                    }
                end

                if b.slot ~= nil then
                    addEntry(b.id)
                else
                    local kinds = (type(b.kinds) == "table") and b.kinds or {}
                    for i = 1, #kinds do
                        addEntry(b.id + i - 1)
                    end
                    if type(b.big) == "string" then
                        addEntry(b.id + #kinds)
                    end
                end
            elseif kind == "Pickup" then
                if type(msg.ids) == "table" then
                    for _, id in ipairs(msg.ids) do
                        if State.GemDrops[id] then
                            State.GemDrops[id] = nil
                            State.GemsPickedSession = (State.GemsPickedSession or 0) + 1
                        end
                    end
                end
                if type(msg.refused) == "table" then
                    for _, id in ipairs(msg.refused) do
                        local entry = State.GemDrops[id]
                        if entry then
                            entry.retryAt = now + 1.6
                        end
                    end
                end
            elseif kind == "Gone" and type(msg.ids) == "table" then
                for _, id in ipairs(msg.ids) do
                    State.GemDrops[id] = nil
                end
            elseif kind == "Clear" then
                table.clear(State.GemDrops)
            end
        end)
    end)
    if ok and conn then
        State.GemWatcherConn = conn
        table.insert(State.Connections, conn)
    end
end

function GemsTracker.ResolveWorldPos(entry)
    if not entry or typeof(entry.at) ~= "Vector3" then return nil end
    if entry.on ~= nil or entry.boatId ~= nil then
        local bc = Boat.GetBoatController()
        local bu = Boat.GetBoatUtil()
        local model = (entry.on and entry.on.Parent) and entry.on or nil
        if not model and entry.boatId and bc and type(bc.getModelById) == "function" then
            local ok, m = pcall(bc.getModelById, entry.boatId)
            if ok and m and m.Parent then model = m end
        end
        if not model or not model.Parent then return nil end
        local pose = nil
        if bc and type(bc.getPose) == "function" then
            local ok, p = pcall(bc.getPose, model)
            if ok and typeof(p) == "CFrame" then pose = p end
        end
        if not pose and bu and type(bu.getRoot) == "function" then
            local ok, r = pcall(bu.getRoot, model)
            if ok and r and r:IsA("BasePart") then pose = r.CFrame end
        end
        if not pose then return nil end
        return pose * entry.at
    end
    return entry.at
end

function GemsTracker.CountPending()
    local now = os.clock()
    local count = 0
    for id, entry in pairs(State.GemDrops) do
        if now >= entry.untilAt then
            State.GemDrops[id] = nil
        else
            count = count + 1
        end
    end
    return count
end

function GemsTracker.FlushNearby(hrpPos, force)
    if not Config.AutoCollectGems or not hrpPos then return 0 end
    GemsTracker.EnsureListener()
    local now = os.clock()
    if not force and (now - (State.LastGemFlushAt or 0)) < 0.25 then
        return 0
    end

    local gemsMod = GemsTracker.GetGemsMod()
    local reach = math.min(((gemsMod and gemsMod.LIMITS and gemsMod.LIMITS.REACH) or 60) - 5, 55)
    local maxReq = (gemsMod and gemsMod.LIMITS and gemsMod.LIMITS.REQUEST) or 64
    local batch = {}

    for id, entry in pairs(State.GemDrops) do
        if now >= entry.untilAt then
            State.GemDrops[id] = nil
        elseif now >= entry.readyAt and now >= entry.retryAt then
            local wp = GemsTracker.ResolveWorldPos(entry)
            if wp and (wp - hrpPos).Magnitude <= reach then
                table.insert(batch, id)
                entry.retryAt = now + 2.5
                if #batch >= maxReq then
                    break
                end
            end
        end
    end

    if #batch > 0 then
        State.LastGemFlushAt = now
        local ev = Util.GetRemoteEvent((gemsMod and gemsMod.REMOTE) or "Gems")
        if ev then
            pcall(function() ev:FireServer({ ids = batch }) end)
        end
    end
    return #batch
end

function GemsTracker.StepSweep(maxDist)
    if not Config.AutoCollectGems then return false end
    if State.ActiveCombat or State.ActiveRepair or State.ActiveIslandTask then return false end
    if Boat.GetDrivenBoat() then return false end
    local _, hrp = Util.GetCharacter()
    if not hrp then return false end

    GemsTracker.EnsureListener()
    if GemsTracker.FlushNearby(hrp.Position, true) > 0 then
        return false
    end

    local now = os.clock()
    local limitDist = maxDist or 420
    local bestPos, bestDist = nil, limitDist
    for id, entry in pairs(State.GemDrops) do
        if now >= entry.untilAt then
            State.GemDrops[id] = nil
        elseif now >= entry.retryAt then
            local wp = GemsTracker.ResolveWorldPos(entry)
            if wp then
                local d = (wp - hrp.Position).Magnitude
                if d > 52 and d < bestDist then
                    bestDist = d
                    bestPos = wp
                end
            end
        end
    end

    if not bestPos then return false end
    Util.SafeMoveTo(CFrame.new(bestPos + Vector3.new(0, 3, 0)))
    task.wait(0.15)
    local _, hrp2 = Util.GetCharacter()
    if hrp2 then
        GemsTracker.FlushNearby(hrp2.Position, true)
    end
    return true
end

function GemsTracker.PostCombatCollect()
    if not Config.AutoCollectGems then return end
    local _, hrp = Util.GetCharacter()
    if not hrp then return end
    GemsTracker.EnsureListener()

    -- Give server up to 0.40s to replicate kill drop burst if none tracked yet
    if GemsTracker.CountPending() == 0 then
        local waitEnd = os.clock() + 0.40
        while Util.IsAlive() and os.clock() < waitEnd and GemsTracker.CountPending() == 0 do
            task.wait(0.08)
        end
    end

    local deadline = os.clock() + 2.2
    while Util.IsAlive() and os.clock() < deadline do
        if Config.AutoHuntEvents and #Combat.FindAllTargets(Config.EventRange) > 0 then
            break
        end
        local _, curHrp = Util.GetCharacter()
        if not curHrp then break end
        GemsTracker.FlushNearby(curHrp.Position, true)
        if not GemsTracker.StepSweep(420) then
            break
        end
    end
end

function GemsTracker.FormatSummary()
    local gemsMod = GemsTracker.GetGemsMod()
    local pMod = GemsTracker.GetPowerUpsMod()
    local spCtrl = GemsTracker.GetSailingPerksUI()
    local pending = GemsTracker.CountPending()
    local picked = State.GemsPickedSession or 0

    local totalSmall = 0
    local topGems = {}
    local lit = true
    local bigMap = {}

    if gemsMod then
        local attr = LocalPlayer:GetAttribute(gemsMod.ATTRIBUTE or "Gems")
        lit = LocalPlayer:GetAttribute(gemsMod.LIT or "GemsLit") ~= false
        local okD, sm, bg = pcall(gemsMod.decode, attr)
        if okD and type(sm) == "table" then
            totalSmall = (type(gemsMod.total) == "function") and gemsMod.total(sm) or 0
            local sorted = {}
            for id, cnt in pairs(sm) do
                if type(cnt) == "number" and cnt > 0 then
                    table.insert(sorted, { id = id, cnt = cnt })
                end
            end
            table.sort(sorted, function(a, b)
                if a.cnt ~= b.cnt then return a.cnt > b.cnt end
                return a.id < b.id
            end)
            for i = 1, math.min(4, #sorted) do
                local item = sorted[i]
                local def = type(gemsMod.get) == "function" and gemsMod.get(item.id) or nil
                local pct = (def and type(gemsMod.percent) == "function") and gemsMod.percent(def, item.cnt) or tostring(item.cnt)
                local lbl = (def and def.DisplayName) or item.id
                table.insert(topGems, lbl .. " +" .. pct)
            end
        end
        if okD and type(bg) == "table" then
            bigMap = bg
        end
    end

    local perkList = {}
    local suspended = false
    if spCtrl and type(spCtrl.GetView) == "function" then
        local okV, view = pcall(spCtrl.GetView, spCtrl)
        if okV and type(view) == "table" then
            suspended = view.suspended == true
            if type(view.cards) == "table" then
                for _, card in ipairs(view.cards) do
                    if type(card) == "table" and card.Id and (tonumber(card.Stacks) or 0) > 0 then
                        local def = (pMod and type(pMod.get) == "function") and pMod.get(card.Id) or nil
                        local name = (def and def.DisplayName) or tostring(card.Id)
                        table.insert(perkList, name .. " x" .. tostring(card.Stacks))
                    end
                end
            end
        end
    end
    if #perkList == 0 then
        for id, cnt in pairs(bigMap) do
            if type(cnt) == "number" and cnt > 0 then
                local def = (pMod and type(pMod.get) == "function") and pMod.get(id) or nil
                local name = (def and def.DisplayName) or tostring(id)
                table.insert(perkList, name .. " x" .. tostring(cnt))
            end
        end
    end

    local line1 = string.format(
        "Gemas: %d%s | Sueltas: %d | Auto: %d",
        totalSmall, lit and "" or " (Off)", pending, picked
    )
    local line2 = "Bonos: " .. ((#topGems > 0) and table.concat(topGems, ", ") or "Ninguno")
    local perkTxt = (#perkList > 0) and table.concat(perkList, ", ") or (suspended and "Suspendidos" or "Ninguno")
    local line3 = "Perks: " .. perkTxt
    return line1 .. "\n" .. line2 .. "\n" .. line3
end

-- ==============================================================================
-- SHIPWRIGHT & CHEF SUPPORT (RepairHammer, RepairSwing Perfect & ChefPlatter)
-- ==============================================================================
local Support = {}

local REPAIR_MODES = {
    "Auto (Minigame Perfect)",
    "Solo Minigame (Perfect)",
    "Default (Rapido)",
}

local REPAIR_TARGET_MODES = {
    "Mi Barco",
    "Barco Aliado Cercano",
}

local WOODEN_PLANK_ITEM_ID = 556 -- Verified in IdMap.GeneratedSource & ItemConfig.Generated.Configs

function Support.GetSubclassController()
    return Util.SafeRequire("SubclassController", function()
        return gameRequire(ReplicatedStorage.Controllers.SubclassController)
    end)
end

function Support.GetSubclassDefs()
    return Util.SafeRequire("SubclassDefs", function()
        return gameRequire(ReplicatedStorage.Definitions.Subclass)
    end)
end

function Support.GetSubclassProgress()
    return Util.SafeRequire("SubclassProgress", function()
        return gameRequire(ReplicatedStorage.Modules.Data.Subclasses.Progress)
    end)
end

function Support.GetRepairSwingModule()
    return Util.SafeRequire("RepairSwing", function()
        return gameRequire(ReplicatedStorage.Modules.Data.Subclasses.RepairSwing)
    end)
end

function Support.GetRepairShipController()
    return Util.SafeRequire("RepairShipController", function()
        return gameRequire(ReplicatedStorage.Controllers.UI.RepairShip)
    end)
end

function Support.GetInsideShipCheck()
    return Util.SafeRequire("IsPointInsideShipBounds", function()
        return gameRequire(ReplicatedStorage:WaitForChild("IsPointInsideShipBounds", 3))
    end)
end

function Support.GetItemReplicationService()
    return Util.SafeRequire("ItemReplicationService", function()
        return gameRequire(ReplicatedStorage.ItemReplicationService)
    end)
end

function Support.GetItemKeys()
    return Util.SafeRequire("ItemReplicationKEYS", function()
        return gameRequire(ReplicatedStorage.ItemReplicationService.KEYS)
    end)
end

function Support.GetPlankCount()
    local irs = Support.GetItemReplicationService()
    if not irs or irs.IsInitialized ~= true or irs.IS_CLIENT ~= true then
        return nil
    end
    local keys = irs.KEYS or Support.GetItemKeys()
    local qtyKey = keys and keys.QUANTITY
    if qtyKey == nil then
        return nil
    end
    local ok, qty = pcall(function()
        return irs:ReadItem(qtyKey, WOODEN_PLANK_ITEM_ID, nil)
    end)
    if ok then
        local count = math.max(0, math.floor(tonumber(qty) or 0))
        State.RepairStats.planks = count
        return count
    end
    return nil
end

function Support.GetShipwrightProfile()
    local info = {
        equipped = nil,
        isShipwright = false,
        level = nil,
        exp = nil,
        expNext = nil,
        nextMilestone = "MAX",
        hpPerPlank = nil,
        maxHpPerPlank = 0,
        breakChance = nil,
        ignoreStun = false,
        branches = {},
        branchesText = "N/A",
    }
    local sc = Support.GetSubclassController()
    if not sc or type(sc.GetSubclassData) ~= "function" then
        return info
    end
    local ok, data = pcall(function() return sc:GetSubclassData() end)
    if not ok or type(data) ~= "table" then
        return info
    end
    info.equipped = data.Equipped
    info.isShipwright = (data.Equipped == "Shipwright")
    State.RepairStats.subclass = (data.Equipped and data.Equipped ~= "") and data.Equipped or "Ninguna"

    local rec = type(data.Subclasses) == "table" and data.Subclasses.Shipwright or nil
    if type(rec) == "table" then
        info.level = tonumber(rec.Level)
        info.exp = tonumber(rec.Experience) or 0
        if info.level then
            if info.level < 5 then
                info.nextMilestone = "Lv5 Plank Scavenger"
            elseif info.level < 12 then
                info.nextMilestone = "Lv12 Blueprint Spec."
            elseif info.level < 18 then
                info.nextMilestone = "Lv18 Hull Mechanic"
            elseif info.level < 25 then
                info.nextMilestone = "Lv25 Heavy Hammer"
            else
                info.nextMilestone = "MAX (Lv25)"
            end
        end
        local defs = Support.GetSubclassDefs()
        local prog = Support.GetSubclassProgress()
        if defs and prog and type(defs.findSubclass) == "function" and type(prog.resolve) == "function" then
            local okRes, resolved, expNext = pcall(function()
                local swDef = defs.findSubclass("Shipwright")
                if not swDef then return nil, nil end
                local en = (type(prog.expToNext) == "function") and prog.expToNext(swDef, rec) or nil
                return prog.resolve(swDef, rec), en
            end)
            if okRes then
                if type(expNext) == "number" then
                    info.expNext = expNext
                end
                if type(resolved) == "table" then
                    if resolved.WoodPlankRepairHP then
                        info.hpPerPlank = tonumber(resolved.WoodPlankRepairHP.Value)
                    end
                    if resolved.WoodPlankRepairMaxHP then
                        info.maxHpPerPlank = tonumber(resolved.WoodPlankRepairMaxHP.Value) or 0
                    end
                    if resolved.WoodPlankBreakChance then
                        info.breakChance = tonumber(resolved.WoodPlankBreakChance.Value)
                    end
                    if resolved.IgnoreStun and resolved.IgnoreStun.Value == true then
                        info.ignoreStun = true
                    end
                end
            end
        end
        if not info.expNext and info.level and info.level < 25 then
            -- Fallback to exact ReplicatedStorage.EXPFunction formula (docId: 1828)
            info.expNext = math.ceil(2 * (info.level ^ 2.3) + 30) + 54
        end
        if type(rec.Branches) == "table" then
            local parts = {}
            for addr, br in pairs(rec.Branches) do
                if type(br) == "table" and (tonumber(br.Rank) or 0) >= 1 then
                    local segs = string.split(tostring(addr), "/")
                    local short = segs[#segs] or tostring(addr)
                    table.insert(parts, short .. " R" .. tostring(br.Rank))
                end
            end
            table.sort(parts)
            if #parts > 0 then
                info.branches = parts
                info.branchesText = table.concat(parts, ", ")
            end
        end
    end

    State.RepairStats.level = info.level
    State.RepairStats.exp = info.exp
    State.RepairStats.expNext = info.expNext
    State.RepairStats.nextMilestone = info.nextMilestone
    State.RepairStats.hpPerPlank = info.hpPerPlank
    State.RepairStats.maxHpPerPlank = info.maxHpPerPlank
    State.RepairStats.ignoreStun = info.ignoreStun
    State.RepairStats.branches = info.branchesText
    return info
end

function Support.IsCharacterStunned(char)
    if not char then return false end
    local stunVal = char:FindFirstChild("Stun")
    if stunVal and stunVal:IsA("ValueBase") and (tonumber(stunVal.Value) or 0) > 0 then
        return true
    end
    local busyVal = char:FindFirstChild("Busy")
    if busyVal and busyVal:IsA("ValueBase") and busyVal.Value == true then
        return true
    end
    return false
end

function Support.GetBoatHealthExtended(boat)
    local hp, maxHp = Boat.GetHealth(boat)
    local origMax = (boat and tonumber(boat:GetAttribute("OriginalMaxHealth"))) or maxHp
    if origMax < maxHp then origMax = maxHp end
    local lockedHp = math.max(0, origMax - maxHp)
    return hp, maxHp, origMax, lockedHp
end

function Support.GetTargetBoatForRepair()
    local _, hrp = Util.GetCharacter()
    local myPos = hrp and hrp.Position or Vector3.zero

    -- 1. If a hammer is already summoned, always target the exact boat it is bound to
    local existingHammer = Support.FindHammerInstance()
    if existingHammer then
        local bv = existingHammer:FindFirstChild("Boat")
        if bv and bv:IsA("ObjectValue") and bv.Value and bv.Value.Parent then
            return bv.Value
        end
    end

    -- 2. Driven or seated boat takes top priority (supports riding as passenger on selected ally boat)
    local driven = Boat.GetDrivenBoat()
    if driven and not Boat.IsNpcShip(driven) then
        return driven
    end
    local seatedAny = Boat.GetAnySeatedBoat()
    if seatedAny and not Boat.IsNpcShip(seatedAny) and Config.RepairTargetMode == "Barco Aliado Cercano" then
        return seatedAny
    end

    -- 3. Any non-NPC boat we are physically standing inside right now (even friend's/unowned)
    local boatsFolder = workspace:FindFirstChild("Boats")
    local insideFn = Support.GetInsideShipCheck()
    if boatsFolder and hrp and insideFn then
        for _, model in ipairs(boatsFolder:GetChildren()) do
            if model:IsA("Model") and not Boat.IsNpcShip(model) then
                local okIn, isIn = pcall(insideFn, hrp.Position, model)
                if okIn and isIn == true then
                    local hp, maxHp, origMax = Support.GetBoatHealthExtended(model)
                    local refMax = Config.RepairOriginalMaxHP and origMax or maxHp
                    if Config.RepairTargetMode == "Barco Aliado Cercano" or (refMax > 0 and hp > 0 and hp < refMax) then
                        return model
                    end
                end
            end
        end
    end

    -- 4. Own boat
    local own = Boat.FindOwnBoat()
    if Config.RepairTargetMode ~= "Barco Aliado Cercano" then
        return own
    end
    if own then
        local hp, maxHp, origMax = Support.GetBoatHealthExtended(own)
        local refMax = Config.RepairOriginalMaxHP and origMax or maxHp
        if refMax > 0 and hp > 0 and (hp < refMax or (Config.RepairOriginalMaxHP and maxHp < origMax)) then
            return own
        end
    end

    -- 5. Nearest damaged non-NPC boat within 300st
    if not boatsFolder then return own end
    local best, bestDist = nil, 300
    for _, model in ipairs(boatsFolder:GetChildren()) do
        if model:IsA("Model") and not Boat.IsNpcShip(model) then
            local hp, maxHp, origMax = Support.GetBoatHealthExtended(model)
            local refMax = Config.RepairOriginalMaxHP and origMax or maxHp
            if refMax > 0 and hp > 0 and (hp < refMax or (Config.RepairOriginalMaxHP and maxHp < origMax)) then
                local pos = Util.GetModelPivotPos(model)
                if pos then
                    local d = (pos - myPos).Magnitude
                    if d < bestDist then
                        best = model
                        bestDist = d
                    end
                end
            end
        end
    end
    return best or own
end

function Support.ResolveMarkerWorldPos(hammerInst)
    if hammerInst and hammerInst.Parent then
        local mObj = hammerInst:FindFirstChild("Marker")
        local mVal = mObj and mObj.Value
        if mVal and mVal.Parent then
            if mVal:IsA("Attachment") then
                return mVal.WorldPosition, mVal
            elseif mVal:IsA("BasePart") then
                return mVal.Position, mVal
            end
        end
    end
    local wo = workspace:FindFirstChild("_WorldOrigin")
    local wm = wo and wo:FindFirstChild("MiniGameMarker")
    if wm and wm:IsA("BasePart") and wm.Position.Y > -500 then
        return wm.Position, wm
    end
    return nil, nil
end

function Support.StopMarkerTether()
    if State.RepairTetherConn then
        pcall(function() State.RepairTetherConn:Disconnect() end)
        State.RepairTetherConn = nil
    end
end

function Support.StartMarkerTether(boat, hammerInst)
    Support.StopMarkerTether()
    local insideFn = Support.GetInsideShipCheck()
    local function isInside(pos)
        if not insideFn then
            local p = Util.GetModelPivotPos(boat)
            return p ~= nil and (pos - p).Magnitude <= 80
        end
        local ok, res = pcall(insideFn, pos, boat)
        return ok and res == true
    end
    local function computeStandPos(mPos)
        local cands = {
            mPos + Vector3.new(0, 1.8, 0),
            mPos + Vector3.new(0, 0.5, 0),
            mPos,
        }
        for _, c in ipairs(cands) do
            if isInside(c) then return c end
        end
        local helm = Boat.GetHelm(boat)
        if helm then
            local toward = helm.Position - mPos
            if toward.Magnitude > 0.5 then
                local nudged = mPos + toward.Unit * math.min(toward.Magnitude, 3.0) + Vector3.new(0, 1.5, 0)
                if isInside(nudged) then return nudged end
            end
        end
        return mPos + Vector3.new(0, 1.6, 0)
    end

    State.RepairTetherConn = RunService.Heartbeat:Connect(function()
        if not Util.IsAlive() or not State.ActiveRepair or not hammerInst or not hammerInst.Parent or not boat or not boat.Parent then
            Support.StopMarkerTether()
            return
        end
        if hammerInst:GetAttribute("MiniGameEnabled") ~= true then
            return
        end
        local _, hrp, hum = Util.GetCharacter()
        if not hrp or not hum then return end
        local livePos = Support.ResolveMarkerWorldPos(hammerInst)
        if not livePos then return end
        if (hrp.Position - livePos).Magnitude > 3.2 then
            local target = computeStandPos(livePos)
            Boat.StripBodyMovers(hrp)
            pcall(function()
                hum.Jump = false
                hrp.CFrame = CFrame.new(target)
                hrp.AssemblyLinearVelocity = Vector3.zero
                hrp.AssemblyAngularVelocity = Vector3.zero
            end)
        end
    end)
end

function Support.UpdateMiniGameText(hammerInst, modeLabel)
    if not hammerInst then
        State.RepairStats.mgText = modeLabel or "N/A"
        return
    end
    local mgProg = tonumber(hammerInst:GetAttribute("MiniGameProgress"))
    local mgGoal = tonumber(hammerInst:GetAttribute("MiniGameGoal"))
    local mgHp = tonumber(hammerInst:GetAttribute("MiniGameHP"))
    if mgProg and mgGoal then
        State.RepairStats.mgText = string.format("%d/%d (+%d HP)", mgProg, mgGoal, mgHp or 0)
    else
        State.RepairStats.mgText = modeLabel or (hammerInst:GetAttribute("MiniGameEnabled") and "Activo" or "Normal")
    end
end

function Support.DisconnectHammerNet()
    if State.RepairNetConn then
        pcall(function() State.RepairNetConn:Disconnect() end)
        State.RepairNetConn = nil
    end
    if type(State.RepairAttrConns) == "table" then
        for _, c in ipairs(State.RepairAttrConns) do
            pcall(function() c:Disconnect() end)
        end
        table.clear(State.RepairAttrConns)
    else
        State.RepairAttrConns = {}
    end
    State.RepairHammerRef = nil
    State.RepairGoalCache = nil
    State.RepairIsRepairing = false
    State.RepairFrozen = false
end

function Support.AttachHammerNet(hammerInst)
    if State.RepairHammerRef == hammerInst and State.RepairNetConn then
        return
    end
    Support.DisconnectHammerNet()
    State.RepairHammerRef = hammerInst
    if not hammerInst then return end

    State.RepairIsRepairing = hammerInst:GetAttribute("Repairing") == true
    local initGoal = hammerInst:GetAttribute("MiniGameGoalPosition")
    if type(initGoal) == "number" then
        State.RepairGoalCache = initGoal
    end

    local netEv = hammerInst:FindFirstChild("Network")
    if netEv and netEv:IsA("RemoteEvent") then
        State.RepairNetConn = netEv.OnClientEvent:Connect(function(payload)
            if type(payload) ~= "table" then return end
            if payload.Grade then
                local g = tostring(payload.Grade)
                State.RepairStats.lastGrade = g
                if type(payload.Fill) == "number" then
                    State.RepairStats.lastFill = payload.Fill
                end
                if type(payload.Tag) == "string" then
                    State.RepairStats.lastTag = payload.Tag
                end
                if g == "Perfect" then
                    State.RepairStats.perfect = State.RepairStats.perfect + 1
                elseif g == "Regular" then
                    State.RepairStats.regular = State.RepairStats.regular + 1
                elseif g == "Fail" then
                    State.RepairStats.fail = State.RepairStats.fail + 1
                end
            elseif payload.Freeze == 1 then
                State.RepairFrozen = true
            elseif payload.Freeze == 0 then
                State.RepairFrozen = false
                State.RepairFreezeReleased = true
            end
        end)
    end

    -- Mirror RepairHammer's attribute signals so chained swings never desync
    pcall(function()
        table.insert(State.RepairAttrConns, hammerInst:GetAttributeChangedSignal("Restart"):Connect(function()
            State.RepairRestartSeq = (State.RepairRestartSeq or 0) + 1
        end))
        table.insert(State.RepairAttrConns, hammerInst:GetAttributeChangedSignal("MiniGameGoalPosition"):Connect(function()
            local g = hammerInst:GetAttribute("MiniGameGoalPosition")
            if type(g) == "number" then
                State.RepairGoalCache = g
            end
        end))
        table.insert(State.RepairAttrConns, hammerInst:GetAttributeChangedSignal("Repairing"):Connect(function()
            State.RepairIsRepairing = hammerInst:GetAttribute("Repairing") == true
        end))
        table.insert(State.RepairAttrConns, hammerInst:GetAttributeChangedSignal("Update"):Connect(function()
            Support.UpdateMiniGameText(hammerInst, nil)
        end))
    end)
end

function Support.FindHammerInstance()
    local char = LocalPlayer.Character
    if char then
        local direct = char:FindFirstChild("_RepairHammer")
        if direct and direct:GetAttribute("OwnerId") == LocalPlayer.UserId then
            return direct
        end
    end
    for _, inst in ipairs(CollectionService:GetTagged("RepairHammer")) do
        if inst:GetAttribute("OwnerId") == LocalPlayer.UserId then
            return inst
        end
    end
    return nil
end

function Support.WarnOnce(msg)
    if os.clock() - (State.RepairLastWarn or 0) >= 12 then
        State.RepairLastWarn = os.clock()
        Util.Notify("Shipwright", msg, 4)
    end
end

function Support.EnsureOnBoatDeck(boat, hrp, hum, markerWorldPos, waitForModePoll)
    if not boat or not hrp or not hum then return false end
    local insideFn = Support.GetInsideShipCheck()

    local function isInside(pos)
        if not insideFn then
            local p = Util.GetModelPivotPos(boat)
            return p ~= nil and (pos - p).Magnitude <= 55
        end
        local ok, inside = pcall(insideFn, pos, boat)
        return ok and inside == true
    end

    -- Dismount before swinging hammer (LocalSeat/RepairHammer closes hammer if seated/leaving)
    if Boat.GetDrivenBoat() or hum.Sit then
        pcall(function() hum.Jump = false end)
        Boat.Dismount()
        task.wait(0.25)
    end

    -- Use Polar's tween route for a distant boat approach. Only snap for the
    -- final local alignment, where a seat/deck needs an exact contact position.
    local function snapTo(targetPos)
        Util.CancelMovement()
        Boat.StripBodyMovers(hrp)
        local look = hrp.CFrame.LookVector
        local flat = Vector3.new(look.X, 0, look.Z)
        local cf = (flat.Magnitude > 0.01)
            and CFrame.lookAt(targetPos, targetPos + flat.Unit)
            or CFrame.new(targetPos)
        pcall(function()
            hrp.CFrame = cf
            hrp.AssemblyLinearVelocity = Vector3.zero
            hrp.AssemblyAngularVelocity = Vector3.zero
        end)
    end

    local function moveNear(targetPos, maxSnapDist)
        local d = (hrp.Position - targetPos).Magnitude
        if d <= (maxSnapDist or 22) then
            snapTo(targetPos)
            return true
        else
            local moved = Util.SafeMoveTo(CFrame.new(targetPos), { noShortcuts = true })
            if not moved then return false end
            local _, liveHrp = Util.GetCharacter()
            if not liveHrp or (liveHrp.Position - targetPos).Magnitude > 28 then return false end
            Boat.StripBodyMovers(hrp)
            return true
        end
    end

    -- Prefer minigame marker spot on deck if provided
    if markerWorldPos then
        local candidates = {
            markerWorldPos + Vector3.new(0, 1.8, 0),
            markerWorldPos + Vector3.new(0, 0.5, 0),
            markerWorldPos,
        }
        local chosen = nil
        for _, cand in ipairs(candidates) do
            if isInside(cand) then
                chosen = cand
                break
            end
        end
        if not chosen then
            local helm = Boat.GetHelm(boat)
            if helm then
                local toward = helm.Position - markerWorldPos
                if toward.Magnitude > 0.5 then
                    local nudged = markerWorldPos + toward.Unit * math.min(toward.Magnitude, 3.0) + Vector3.new(0, 1.5, 0)
                    if isInside(nudged) then chosen = nudged end
                end
            end
        end
        if not chosen then
            chosen = markerWorldPos + Vector3.new(0, 1.6, 0)
        end

        local moved = false
        if (hrp.Position - markerWorldPos).Magnitude > 3.2 then
            pcall(function() hum.Jump = false end)
            if not moveNear(chosen, 22) then return false end
            moved = true
        else
            pcall(function()
                hrp.AssemblyLinearVelocity = Vector3.zero
                hrp.AssemblyAngularVelocity = Vector3.zero
            end)
        end

        -- RepairHammer polls marker distance every 0.2s in RenderSteppedUpdate
        if moved or waitForModePoll then
            local rsCtrl = Support.GetRepairShipController()
            local waitStart = os.clock()
            local minWait = moved and 0.26 or 0.08
            local maxWait = waitForModePoll and 0.85 or 0.35
            while Util.IsAlive() and (os.clock() - waitStart) < maxWait do
                -- Keep player glued to live rocking marker position so ServerSim waves never push them out
                if (hrp.Position - markerWorldPos).Magnitude > 3.2 then
                    snapTo(chosen)
                end
                if (os.clock() - waitStart) >= minWait then
                    if not waitForModePoll or not rsCtrl or rsCtrl.mode == "Minigame" then
                        break
                    end
                end
                task.wait(0.03)
            end
        end
        return isInside(hrp.Position) or (hrp.Position - markerWorldPos).Magnitude <= 14
    end

    if isInside(hrp.Position) then
        return true
    end

    -- Fallback: tween toward the deck; reserve a direct alignment for the last 22 studs.
    State.RepairStats.status = "Subiendo al barco..."
    local helm = Boat.GetHelm(boat)
    local deckPos = (helm and (helm.Position + Vector3.new(0, 4.0, 0))) or (boat:GetPivot() * CFrame.new(0, 5.5, 0)).Position
    pcall(function() hum.Jump = false end)
    if not moveNear(deckPos, 22) then return false end
    -- Give server time to confirm character is inside ship bounds before RequestHammer!
    task.wait(0.35)
    return isInside(hrp.Position)
end

function Support.EnsureHammerOut(boat, profile)
    local existing = Support.FindHammerInstance()
    if existing then
        local boatObj = existing:FindFirstChild("Boat")
        if boat and boatObj and boatObj:IsA("ObjectValue") and boatObj.Value ~= nil and boatObj.Value ~= boat then
            -- Hammer is bound to another boat (e.g. switched Own <-> Allied): cleanup and re-summon
            local cleanup = existing:FindFirstChild("Cleanup")
            if cleanup and cleanup:IsA("RemoteEvent") then
                pcall(function() cleanup:FireServer() end)
            end
            Support.DisconnectHammerNet()
            task.wait(0.22)
        else
            Support.AttachHammerNet(existing)
            State.RepairReqFails = 0
            return existing
        end
    end

    -- Verify Shipwright subclass (warn clearly if not equipped)
    profile = profile or Support.GetShipwrightProfile()
    if profile.equipped and profile.equipped ~= "" and profile.equipped ~= "Shipwright" then
        State.RepairStats.status = "Equipa Shipwright"
        Support.WarnOnce("Tu subclase equipada es '" .. tostring(profile.equipped) .. "'. Equipa Shipwright para reparar.")
        return nil
    end

    -- Verified Update 31 summon protocol from Controllers.UI.SubclassTool (docId: 1440)
    -- Retry up to 3 times with short wait so dismount / server bounds replicate cleanly
    local sc = Support.GetSubclassController()
    local subRF = Util.GetRemoteFunction("SubclassAction")
    local okReq = false
    local lastMsg = nil
    for attempt = 1, 3 do
        if not Util.IsAlive() then return nil end
        State.RepairStats.status = string.format("Sacando martillo (%d/3)...", attempt)
        if sc and type(sc.UseSubclass) == "function" then
            local ok, res, msg = pcall(function() return sc:UseSubclass({ Action = "RequestHammer" }) end)
            if ok and res == true then
                okReq = true
                break
            end
            if ok and type(msg) == "string" and msg ~= "" then lastMsg = msg end
        end
        if not okReq and subRF then
            local ok, res, msg = pcall(function() return subRF:InvokeServer("RequestHammer", nil) end)
            if ok and res == true then
                okReq = true
                break
            end
            if ok and type(msg) == "string" and msg ~= "" then lastMsg = msg end
        end
        -- Hammer might have appeared even if return value was false/nil
        local check = Support.FindHammerInstance()
        if check then
            okReq = true
            break
        end
        task.wait(0.32)
    end

    if not okReq then
        State.RepairReqFails = (State.RepairReqFails or 0) + 1
        local reasonTxt = lastMsg and ("No salio martillo: " .. tostring(lastMsg)) or ("Sin martillo (" .. tostring(State.RepairReqFails) .. "/6)")
        State.RepairStats.status = reasonTxt
        if lastMsg then Support.WarnOnce(reasonTxt) end
        return nil
    end

    local waitStart = os.clock()
    while Util.IsAlive() and (os.clock() - waitStart) < 2.5 do
        local h = Support.FindHammerInstance()
        if h then
            Support.AttachHammerNet(h)
            State.RepairReqFails = 0
            -- Wait for Boat & Marker ObjectValues to finish replicating before first swing
            local repStart = os.clock()
            while Util.IsAlive() and h.Parent and (os.clock() - repStart) < 1.2 do
                local bv = h:FindFirstChild("Boat")
                local mPos = Support.ResolveMarkerWorldPos(h)
                if bv and bv.Value ~= nil and (h:GetAttribute("MiniGameCanBeEnabled") ~= true or h:GetAttribute("MiniGameEnabled") ~= true or mPos ~= nil) then
                    break
                end
                task.wait(0.05)
            end
            task.wait(0.10)
            return h
        end
        task.wait(0.06)
    end
    State.RepairReqFails = (State.RepairReqFails or 0) + 1
    State.RepairStats.status = "Martillo no replico"
    return nil
end

function Support.StopRepair(sendCleanup)
    Support.StopMarkerTether()
    local h = State.RepairHammerRef or Support.FindHammerInstance()
    if sendCleanup and h and h.Parent then
        local cleanup = h:FindFirstChild("Cleanup")
        if cleanup and cleanup:IsA("RemoteEvent") then
            pcall(function() cleanup:FireServer() end)
        end
    end
    Support.DisconnectHammerNet()
    State.ActiveRepair = false
    if not Config.AutoPerfectClick then
        Support.RestoreRepairM1UpHook()
    end
    State.ManualRepair = false
    State.RepairFreezeReleased = false
    State.RepairNoProgressSwings = 0
    State.RepairReqFails = 0
    State.RepairStats.mode = "Idle"
    if State.RepairStats.status == "Reparando..." then
        State.RepairStats.status = "En espera"
    end
end

function Support.ComputeNextPerfectElapsed(elapsed, speed, goal, maxSafeLate)
    -- Matches RepairSwing.fill(t, speed) triangle wave (period = 2 * speed)
    -- Note: GOAL_RANGE is [0.3, 1.0]; at goal=1.0 both peaks coincide cleanly
    local period = 2 * speed
    if period <= 0.01 then return elapsed end
    local late = maxSafeLate or 0.02
    local cycle = math.floor(math.max(elapsed, 0) / period) * period
    local candidates = {
        cycle + goal * speed,
        cycle + (2 - goal) * speed,
        cycle + period + goal * speed,
        cycle + period + (2 - goal) * speed,
    }
    for _, t in ipairs(candidates) do
        if t >= elapsed - late then
            return t
        end
    end
    return cycle + period + goal * speed
end

function Support.PerformSingleSwing(hammerInst, boat, hrp, hum, profile)
    local m1Down = hammerInst:FindFirstChild("M1Down")
    local m1Up = hammerInst:FindFirstChild("M1UP")
    if not m1Down or not m1Up then return false, "no_remotes" end

    -- Pause cleanly if stunned/busy without Heavy Hammer (IgnoreStun)
    if (not profile or not profile.ignoreStun) and Support.IsCharacterStunned(LocalPlayer.Character) then
        State.RepairStats.status = "Stuneado (sin Heavy Hammer)"
        task.wait(0.15)
        return false, "stunned"
    end

    local miniCapable = hammerInst:GetAttribute("MiniGameCanBeEnabled") == true
    local miniEnabled = hammerInst:GetAttribute("MiniGameEnabled") == true
    local markerPos = Support.ResolveMarkerWorldPos(hammerInst)

    -- Wait briefly for MiniGameEnabled/Marker if server just spawned hammer or just finished a hit
    if miniCapable and (not miniEnabled or not markerPos) and Config.RepairMode ~= "Default (Rapido)" then
        local waitM = os.clock()
        while Util.IsAlive() and hammerInst.Parent and (os.clock() - waitM) < 0.40 do
            miniEnabled = hammerInst:GetAttribute("MiniGameEnabled") == true
            markerPos = Support.ResolveMarkerWorldPos(hammerInst)
            if miniEnabled and markerPos then break end
            task.wait(0.05)
        end
    end

    local hasValidMarker = (markerPos ~= nil)
    local wantMinigame = false
    if Config.RepairMode == "Solo Minigame (Perfect)" then
        if not (miniCapable and miniEnabled and hasValidMarker) then
            State.RepairStats.mode = "Espera"
            State.RepairStats.mgText = "Esperando marca"
            State.RepairStats.status = "Esperando boton rojo..."
            task.wait(0.15)
            return false, "wait_minigame"
        end
        wantMinigame = true
    elseif Config.RepairMode == "Auto (Minigame Perfect)" then
        wantMinigame = miniCapable and miniEnabled and hasValidMarker
    else
        wantMinigame = false
    end

    if wantMinigame then
        local distM = math.floor((markerPos - hrp.Position).Magnitude / 10)
        State.RepairStats.status = string.format("Yendo a marca (%dm)...", distM)
        Support.StartMarkerTether(boat, hammerInst)
    else
        Support.StopMarkerTether()
        State.RepairStats.status = "Reparando (Normal)..."
    end

    if not Support.EnsureOnBoatDeck(boat, hrp, hum, wantMinigame and markerPos or nil, wantMinigame) then
        Support.StopMarkerTether()
        State.RepairStats.status = "Fuera del barco"
        return false, "outside"
    end

    -- Re-read live marker position after moving (waves rock ServerSim boats)
    local mode = "Default"
    if wantMinigame then
        local liveMarkerPos = Support.ResolveMarkerWorldPos(hammerInst)
        local radius = tonumber(hammerInst:GetAttribute("MiniGameRadius")) or 6
        local reach = radius * 0.5 + (hrp.Size.Y * 1.1 + hum.HipHeight)
        if liveMarkerPos and (liveMarkerPos - hrp.Position).Magnitude > reach then
            Support.EnsureOnBoatDeck(boat, hrp, hum, liveMarkerPos, true)
            liveMarkerPos = Support.ResolveMarkerWorldPos(hammerInst)
        end
        if liveMarkerPos and (liveMarkerPos - hrp.Position).Magnitude <= reach + 1.0 then
            mode = "Minigame"
        elseif Config.RepairMode == "Solo Minigame (Perfect)" then
            State.RepairStats.status = "Acercandose a marca..."
            task.wait(0.1)
            return false, "wait_minigame"
        end
    elseif Config.RepairMode == "Solo Minigame (Perfect)" then
        task.wait(0.1)
        return false, "wait_minigame"
    end

    -- Wait for RepairHammer's 0.2s poll to switch RepairShip.mode == "Minigame" (tether holds us glued!)
    if mode == "Minigame" then
        State.RepairStats.status = "Minigame Perfect!"
        local rsCtrl = Support.GetRepairShipController()
        if rsCtrl and rsCtrl.mode ~= "Minigame" then
            local pollStart = os.clock()
            while Util.IsAlive() and hammerInst.Parent and (os.clock() - pollStart) < 0.85 do
                if rsCtrl.mode == "Minigame" then break end
                task.wait(0.04)
            end
        end
    end

    -- CRITICAL: swallow RepairHammer's automatic `if not self.down then RepairShip:M1Up() end`
    -- while we control M1Down/M1UP directly, preventing instant cancel/Fail!
    Support.InstallRepairM1UpHook()

    State.RepairStats.mode = mode
    Support.UpdateMiniGameText(hammerInst, (mode == "Minigame") and "Activo" or "Normal")

    -- Wait official MinSwingTime before firing M1Down (RepairHammer line 165)
    local minSwing = math.clamp(tonumber(hammerInst:GetAttribute("MinSwingTime")) or 0.12, 0.05, 1.0)
    task.wait(minSwing)
    if not Util.IsAlive() or (not Config.AutoRepairBoat and not State.ManualRepair) then
        return false, "stopped"
    end
    if not hammerInst.Parent then
        return false, "despawned"
    end
    if (not profile or not profile.ignoreStun) and Support.IsCharacterStunned(LocalPlayer.Character) then
        State.RepairStats.status = "Stuneado (sin Heavy Hammer)"
        return false, "stunned"
    end

    -- Avoid accidental jump triggering PlayerJumpAttempted -> premature M1Up
    pcall(function() hum.Jump = false end)

    local prevSwingStart = tonumber(hammerInst:GetAttribute("SwingStart")) or 0
    local prevRestartSeq = State.RepairRestartSeq or 0
    State.RepairFreezeReleased = false
    pcall(function() m1Down:FireServer(mode) end)

    local rsMod = Support.GetRepairSwingModule()
    local serverLag = (rsMod and tonumber(rsMod.LAG_ALLOWANCE)) or 0.12
    local lagAllow = math.clamp(serverLag - 0.01, 0.04, 0.15)

    local t0 = os.clock()
    if mode == "Minigame" then
        -- Wait for fresh SwingStart attribute OR Restart signal from server
        local swingStart = prevSwingStart
        while Util.IsAlive() and (os.clock() - t0) < 0.85 do
            local liveP = Support.ResolveMarkerWorldPos(hammerInst)
            if liveP and (liveP - hrp.Position).Magnitude > 4.5 then
                pcall(function()
                    hrp.CFrame = CFrame.new(liveP + Vector3.new(0, 1.8, 0))
                    hrp.AssemblyLinearVelocity = Vector3.zero
                    hrp.AssemblyAngularVelocity = Vector3.zero
                end)
            end
            local cur = tonumber(hammerInst:GetAttribute("SwingStart")) or 0
            local restarted = (State.RepairRestartSeq or 0) ~= prevRestartSeq
            if (cur > 0 and cur ~= prevSwingStart) or restarted then
                swingStart = (cur > 0) and cur or workspace:GetServerTimeNow()
                break
            end
            if not hammerInst.Parent or State.RepairFreezeReleased then break end
            RunService.Heartbeat:Wait()
        end
        if swingStart <= 0 then
            swingStart = workspace:GetServerTimeNow()
        end

        local defaultSpeed = (rsMod and tonumber(rsMod.SPEED)) or 0.8
        local speed = math.max(tonumber(hammerInst:GetAttribute("MiniGameSpeed")) or defaultSpeed, 0.15)
        local maxWait = math.max(speed * 4.0, 3.2)
        local waitStart = os.clock()
        local sent = false
        local lastGoal = 0.6

        while Util.IsAlive() and (Config.AutoRepairBoat or State.ManualRepair) and hammerInst.Parent and (os.clock() - waitStart) < maxWait do
            if State.RepairFreezeReleased then break end
            local rawGoal = State.RepairGoalCache
            if type(rawGoal) ~= "number" then
                rawGoal = tonumber(hammerInst:GetAttribute("MiniGameGoalPosition"))
            end
            -- GOAL_RANGE in RepairSwing is [0.3, 1.0]; do NOT cap at 0.99
            local goal = math.clamp(rawGoal or (rsMod and tonumber(rsMod.GOAL_START)) or 0.6, 0.05, 1.0)
            lastGoal = goal
            speed = math.max(tonumber(hammerInst:GetAttribute("MiniGameSpeed")) or speed, 0.15)

            -- Latency compensation targeting serverArrival ~= tPerfect + 0.03s (center of [tPerfect, tPerfect + 0.12])
            local okPing, rtt = pcall(function() return LocalPlayer:GetNetworkPing() end)
            local oneWay = (okPing and type(rtt) == "number") and math.clamp(rtt * 0.5, 0, 0.15) or 0.04
            local lead = math.clamp(oneWay - 0.03, 0, 0.075)
            local maxSafeLate = math.max(0.0, serverLag - 0.015 - oneWay)

            local elapsed = workspace:GetServerTimeNow() - swingStart
            local tPerfect = Support.ComputeNextPerfectElapsed(elapsed, speed, goal, maxSafeLate)
            local predictedArrival = elapsed + oneWay

            -- Only send when packet is guaranteed to land inside server [tPerfect, tPerfect + LAG_ALLOWANCE]
            -- Otherwise skip this peak and nail the next bounce cleanly!
            if elapsed >= (tPerfect - lead) and predictedArrival >= (tPerfect - 0.004) and predictedArrival <= (tPerfect + serverLag - 0.015) then
                State.RepairStats.lastPingMs = math.floor(oneWay * 2000 + 0.5)
                if rsMod and type(rsMod.fill) == "function" then
                    State.RepairStats.lastErrFill = math.abs(rsMod.fill(tPerfect, speed) - goal)
                else
                    State.RepairStats.lastErrFill = 0
                end
                pcall(function() m1Up:FireServer(tPerfect) end)
                sent = true
                break
            end
            RunService.RenderStepped:Wait()
        end
        if not sent and hammerInst.Parent then
            local elapsed = workspace:GetServerTimeNow() - swingStart
            local bestT = Support.ComputeNextPerfectElapsed(elapsed, speed, lastGoal, lagAllow)
            local safeSend = math.clamp(bestT, math.max(0, elapsed - lagAllow), elapsed)
            pcall(function() m1Up:FireServer(safeSend) end)
        end
    else
        local waitTime = math.clamp(tonumber(hammerInst:GetAttribute("RepairSpeed")) or 0.9, 0.2, 3.0)
        local endAt = os.clock() + waitTime
        while Util.IsAlive() and (Config.AutoRepairBoat or State.ManualRepair) and hammerInst.Parent and os.clock() < endAt do
            if State.RepairFreezeReleased then break end
            task.wait(0.05)
        end
        if hammerInst.Parent then
            pcall(function() m1Up:FireServer() end)
        end
    end

    -- Wait briefly for server Freeze==0 release so next swing doesn't overlap
    local relStart = os.clock()
    while Util.IsAlive() and hammerInst.Parent and not State.RepairFreezeReleased and (os.clock() - relStart) < 0.7 do
        if not State.RepairIsRepairing and hammerInst:GetAttribute("Repairing") == false then
            break
        end
        task.wait(0.03)
    end
    task.wait(0.06)
    return true, "swung"
end

function Support.StepRepair()
    if not Config.AutoRepairBoat and not State.ManualRepair then
        if State.ActiveRepair then
            Support.StopRepair(true)
        end
        return false
    end

    -- Always keep Shipwright profile & exact Wooden Plank count fresh
    local profile = Support.GetShipwrightProfile()
    local planks = Support.GetPlankCount()
    if planks ~= nil and planks > 0 then
        State.RepairNoPlankUntil = 0
    end
    if planks ~= nil and planks <= 0 then
        State.RepairStats.status = "Sin Wooden Planks (0)"
        State.RepairNoPlankUntil = os.clock() + 10
        if Config.AutoRefillPlanks and profile.isShipwright then
            local tf = Support.EnsureTreeFarm()
            if tf and type(tf.IsRunning) == "function" and not tf.IsRunning() then
                State.RepairStats.status = "Refarming Planks (TreeFarm)"
                pcall(tf.Start, "WoodenPlank")
            end
        else
            Support.WarnOnce("No tienes Wooden Planks (0/99). Rompe arboles o activa Tree Farm.")
        end
        if State.ActiveRepair or State.ManualRepair then
            Support.StopRepair(true)
        end
        return false
    end

    if os.clock() < (State.RepairNoPlankUntil or 0) then
        if not State.ManualRepair then
            State.ActiveRepair = false
            return false
        end
    end

    local boat = Support.GetTargetBoatForRepair()
    if not boat then
        State.RepairStats.targetName = "Ninguno"
        State.RepairStats.hpText = "0 / 0"
        State.RepairStats.lockedHp = 0
        if State.ActiveRepair then Support.StopRepair(true) end
        return false
    end

    local hp, maxHp, origMax, lockedHp = Support.GetBoatHealthExtended(boat)
    local refMax = Config.RepairOriginalMaxHP and origMax or maxHp
    local pct = (refMax > 0) and (hp / refMax) * 100 or 100
    State.RepairStats.targetName = boat.Name
    State.RepairStats.lockedHp = lockedHp
    if lockedHp > 0 then
        State.RepairStats.hpText = string.format("%d / %d (Orig %d | Lock %d | %d%%)", math.floor(hp), math.floor(maxHp), math.floor(origMax), math.floor(lockedHp), math.floor(pct))
    else
        State.RepairStats.hpText = string.format("%d / %d (%d%%)", math.floor(hp), math.floor(maxHp), math.floor(pct))
    end

    local startThresh = State.ManualRepair and 100 or Config.RepairThreshold
    local stopThresh = State.ManualRepair and 99.9 or math.max(Config.RepairStopAt, Config.RepairThreshold)
    local needsMaxOnly = Config.RepairOriginalMaxHP and hp >= maxHp and lockedHp > 0

    -- Guard Hull Mechanic requirement when only locked MaxHP remains
    if needsMaxOnly then
        if (profile.maxHpPerPlank or 0) <= 0 then
            State.RepairStats.status = "Max actual (sin Hull Mechanic)"
            if State.ActiveRepair or State.ManualRepair then
                Support.StopRepair(true)
            end
            return false
        elseif Config.RepairMode == "Default (Rapido)" then
            State.RepairStats.status = "Usa Minigame para MaxHP"
            Support.WarnOnce("Hull Mechanic solo recupera MaxHP en modo Minigame.")
            if State.ActiveRepair or State.ManualRepair then
                Support.StopRepair(true)
            end
            return false
        end
    end

    -- Hysteresis: enter repair below startThresh, exit at stopThresh
    -- When startThresh >= 100, ANY missing HP (even 1 HP) triggers RequestHammer immediately.
    -- Also if the player already grabbed _RepairHammer manually while AutoRepairBoat is ON
    -- and the boat is damaged, take over immediately regardless of RepairThreshold.
    local isFullHp = (refMax > 0 and hp >= refMax and not needsMaxOnly)
    local manualHammerOut = (Support.FindHammerInstance() ~= nil) and (hp > 0 and (hp < maxHp or (Config.RepairOriginalMaxHP and lockedHp > 0)))
    if not State.ActiveRepair then
        if refMax <= 0 or hp <= 0 or isFullHp or (pct >= startThresh and not needsMaxOnly and not manualHammerOut) then
            State.RepairStats.status = isFullHp
                and "Barco al 100%"
                or string.format("HP OK (%d%% >= %d%%)", math.floor(pct), math.floor(startThresh))
            return false
        end
        State.ActiveRepair = true
        State.RepairNoProgressSwings = 0
        State.RepairReqFails = 0
    elseif refMax <= 0 or hp <= 0 or isFullHp or (pct >= stopThresh and not needsMaxOnly and not (manualHammerOut and hp < maxHp)) then
        State.RepairStats.status = "Reparado (" .. tostring(math.floor(pct)) .. "%)"
        Support.StopRepair(true)
        return false
    end

    local char, hrp, hum = Util.GetCharacter()
    if not char or not hrp or not hum then return false end

    State.RepairStats.status = "Reparando..."
    State.SailThrottle = 0
    State.SailSteer = 0
    Boat.SetBoost(false)

    -- Make sure player is on deck BEFORE summoning hammer (if hammer is already out, PerformSingleSwing handles marker snap)
    local existingH = Support.FindHammerInstance()
    if not existingH then
        if not Support.EnsureOnBoatDeck(boat, hrp, hum, nil, false) then
            State.RepairStats.status = "Acercandose al barco..."
            return true
        end
    end

    local hammerInst = Support.EnsureHammerOut(boat, profile)
    if not hammerInst then
        if (State.RepairReqFails or 0) >= 6 then
            State.RepairNoPlankUntil = os.clock() + 8
            Support.WarnOnce("No se pudo sacar el martillo tras 6 intentos. Revisa estar cerca/encima del barco danado y tener Shipwright.")
            Support.StopRepair(false)
        end
        return true
    end

    local hpBefore, maxHpBefore = hp, maxHp
    State.LastRepairTick = os.clock()
    local swung, reason = Support.PerformSingleSwing(hammerInst, boat, hrp, hum, profile)
    Support.StopMarkerTether()

    -- Stall safeguard: wait briefly for server HP replication before judging progress
    if swung then
        local repWait = os.clock()
        local hpAfter, maxHpAfter = Support.GetBoatHealthExtended(boat)
        while Util.IsAlive() and (os.clock() - repWait) < 0.45 and hpAfter <= hpBefore and maxHpAfter <= maxHpBefore do
            task.wait(0.05)
            hpAfter, maxHpAfter = Support.GetBoatHealthExtended(boat)
        end
        if hpAfter <= hpBefore and maxHpAfter <= maxHpBefore then
            State.RepairNoProgressSwings = (State.RepairNoProgressSwings or 0) + 1
            if State.RepairNoProgressSwings >= 6 then
                State.RepairNoPlankUntil = os.clock() + 10
                State.RepairStats.status = "Sin progreso (Planks?)"
                Support.WarnOnce("Sin aumento de HP ni MaxHP tras 6 golpes. Revisa Wooden Planks o Hull Mechanic.")
                Support.StopRepair(true)
                return false
            end
        else
            State.RepairNoProgressSwings = 0
        end
    elseif reason ~= "wait_minigame" and reason ~= "stunned" then
        task.wait(0.1)
    end

    return true
end

function Support.EnsureTreeFarm()
    if Polar.TreeFarm and type(Polar.TreeFarm.Start) == "function" then
        return Polar.TreeFarm
    end
    if getgenv().PolarTreeFarm and type(getgenv().PolarTreeFarm.Start) == "function" then
        Polar.TreeFarm = getgenv().PolarTreeFarm
        return Polar.TreeFarm
    end
    if type(getgenv().PolarLoadScript) == "function" then
        pcall(getgenv().PolarLoadScript, "polar_tree_farm.lua")
    elseif readfile then
        for _, p in ipairs({ "polar_tree_farm.lua", "polarhub_repo/polar_tree_farm.lua" }) do
            local okRead, src = pcall(readfile, p)
            if okRead and type(src) == "string" and #src > 100 then
                local fn = loadstring(src)
                if fn then pcall(fn) end
                break
            end
        end
    end
    return Polar.TreeFarm or getgenv().PolarTreeFarm
end

function Support.BuildCampfire()
    local planks = Support.GetPlankCount()
    if planks ~= nil and planks <= 0 then
        Util.Notify("Campfire", "Necesitas al menos 1 Wooden Plank (0/99).", 4)
        return false
    end
    local useRF = Util.GetRemoteFunction("UseMaterial")
    if not useRF then
        Util.Notify("Campfire", "Remoto UseMaterial no disponible.", 3)
        return false
    end
    -- Verified in Controllers.UI.Inventory.RemoteUtil (docId: 1384 line 623) & MaterialActions
    local ok, res = pcall(function()
        return useRF:InvokeServer("Wooden Plank", "Build Campfire")
    end)
    if ok then
        Util.Notify("Campfire", "Fogata solicitada (" .. tostring(res) .. ").", 3)
        return true
    end
    Util.Notify("Campfire", "No se pudo construir la fogata.", 3)
    return false
end

function Support.TryFirePerfectNow(rsCtrl, hammerInst, swingStart, forceAllowSkip)
    if not rsCtrl or not hammerInst or not hammerInst.Parent then return false, "invalid" end
    if type(swingStart) ~= "number" or swingStart <= 0 then return false, "no_start" end
    local m1Up = hammerInst:FindFirstChild("M1UP")
    if not m1Up or not m1Up:IsA("RemoteEvent") then return false, "no_remote" end

    local rsMod = Support.GetRepairSwingModule()
    local serverLag = (rsMod and tonumber(rsMod.LAG_ALLOWANCE)) or 0.12
    local defaultSpeed = (rsMod and tonumber(rsMod.SPEED)) or 0.8
    local speed = math.max(tonumber(hammerInst:GetAttribute("MiniGameSpeed")) or defaultSpeed, 0.15)
    local rawGoal = State.RepairGoalCache
    if type(rawGoal) ~= "number" then
        rawGoal = tonumber(hammerInst:GetAttribute("MiniGameGoalPosition"))
    end
    local goal = math.clamp(rawGoal or (rsMod and tonumber(rsMod.GOAL_START)) or 0.6, 0.05, 1.0)

    local okPing, rtt = pcall(function() return LocalPlayer:GetNetworkPing() end)
    local oneWay = (okPing and type(rtt) == "number") and math.clamp(rtt * 0.5, 0, 0.15) or 0.04
    local lead = math.clamp(oneWay - 0.03, 0, 0.075)
    local maxSafeLate = math.max(0.0, serverLag - 0.015 - oneWay)
    local elapsed = workspace:GetServerTimeNow() - swingStart
    local tPerfect = Support.ComputeNextPerfectElapsed(elapsed, speed, goal, maxSafeLate)
    local predictedArrival = elapsed + oneWay

    if forceAllowSkip then
        -- Immediate check used when player releases M1 manually: snap if ANY peak is inside LAG_ALLOWANCE
        local snapT = Support.ComputeNextPerfectElapsed(elapsed, speed, goal, math.max(0.0, serverLag - 0.01 - oneWay))
        if predictedArrival >= (snapT - 0.008) and predictedArrival <= (snapT + serverLag - 0.01) then
            State.LastAutoPerfectSwingStart = swingStart
            State.PendingPerfectSwing = nil
            State.RepairStats.lastPingMs = math.floor(oneWay * 2000 + 0.5)
            State.RepairStats.lastErrFill = (rsMod and type(rsMod.fill) == "function") and math.abs(rsMod.fill(snapT, speed) - goal) or 0
            pcall(function() rsCtrl:Cancel() end)
            pcall(function() m1Up:FireServer(snapT) end)
            return true, "snapped"
        end
        return false, "out_of_window"
    end

    if elapsed >= (tPerfect - lead) and predictedArrival >= (tPerfect - 0.004) and predictedArrival <= (tPerfect + serverLag - 0.015) then
        State.LastAutoPerfectSwingStart = swingStart
        State.PendingPerfectSwing = nil
        State.RepairStats.lastPingMs = math.floor(oneWay * 2000 + 0.5)
        State.RepairStats.lastErrFill = (rsMod and type(rsMod.fill) == "function") and math.abs(rsMod.fill(tPerfect, speed) - goal) or 0
        pcall(function() rsCtrl:Cancel() end)
        pcall(function() m1Up:FireServer(tPerfect) end)
        return true, "auto_perfect"
    end
    return false, "wait"
end

function Support.InstallRepairM1UpHook()
    if State.RepairM1UpHooked and State.RepairShipHookRef then
        return true
    end
    local rsCtrl = Support.GetRepairShipController()
    if not rsCtrl or type(rsCtrl.M1Up) ~= "function" then
        return false
    end
    local origM1Up = rsCtrl.M1Up
    State.RepairShipHookRef = rsCtrl
    State.OriginalRepairM1Up = origM1Up

    -- Shared safe hook for RepairShip.M1Up:
    --  1) During AutoRepair (State.ActiveRepair): swallows RepairHammer's automatic
    --     `if not self.down then RepairShip:M1Up() end` so PerformSingleSwing controls exact M1UP!
    --  2) During Manual Repair (Config.AutoPerfectClick): snaps/defers to exact Perfect peak!
    rsCtrl.M1Up = function(self, ...)
        if not Util.IsAlive() then
            return origM1Up(self, ...)
        end
        if State.ActiveRepair then
            pcall(function() self:Cancel() end)
            return
        end
        if not Config.AutoPerfectClick or self.mode ~= "Minigame" then
            return origM1Up(self, ...)
        end
        local inst = self.instance
        if not inst or not inst.Parent then
            return origM1Up(self, ...)
        end
        local swingStart = tonumber(self.swingStart) or 0
        if swingStart > 0 and State.LastAutoPerfectSwingStart == swingStart then
            pcall(function() self:Cancel() end)
            return
        end

        local snapped = Support.TryFirePerfectNow(self, inst, swingStart, true)
        if snapped then
            return
        end

        if Config.AutoPerfectRelease and swingStart > 0 then
            local pend = State.PendingPerfectSwing
            if not pend or pend.swingStart ~= swingStart then
                State.PendingPerfectSwing = {
                    rsCtrl = self,
                    inst = inst,
                    swingStart = swingStart,
                    queuedAt = os.clock(),
                }
            end
            return
        end

        return origM1Up(self, ...)
    end

    State.RepairM1UpHooked = true
    return true
end

function Support.RestoreRepairM1UpHook()
    if State.RepairShipHookRef and State.OriginalRepairM1Up then
        pcall(function()
            State.RepairShipHookRef.M1Up = State.OriginalRepairM1Up
        end)
    end
    State.RepairShipHookRef = nil
    State.OriginalRepairM1Up = nil
    State.RepairM1UpHooked = false
end

function Support.RestorePerfectClickAssist()
    if State.AutoPerfectConn then
        pcall(function() State.AutoPerfectConn:Disconnect() end)
        State.AutoPerfectConn = nil
    end
    State.PendingPerfectSwing = nil
    if not State.ActiveRepair then
        Support.RestoreRepairM1UpHook()
    end
    if State.RepairStats.status == "Auto-Perfect activo" then
        State.RepairStats.status = "En espera"
    end
end

function Support.InstallPerfectClickAssist()
    if State.AutoPerfectConn and State.RepairM1UpHooked then
        return true
    end
    if not Support.InstallRepairM1UpHook() then
        Util.Notify("Click Asegurado", "No se pudo cargar RepairShip controller.", 3)
        return false
    end
    local rsCtrl = State.RepairShipHookRef
    if State.AutoPerfectConn then
        pcall(function() State.AutoPerfectConn:Disconnect() end)
        State.AutoPerfectConn = nil
    end

    -- RenderStepped watcher: fires M1UP at exact Perfect even while holding (zero timing needed!)
    State.AutoPerfectConn = RunService.RenderStepped:Connect(function()
        if not Util.IsAlive() or not Config.AutoPerfectClick then
            return
        end
        if State.ActiveRepair then
            State.PendingPerfectSwing = nil
            return
        end

        -- Keep Net/Attribute listeners attached during manual repair so live stats update
        local h = Support.FindHammerInstance()
        if h and State.RepairHammerRef ~= h then
            Support.AttachHammerNet(h)
        end

        local pend = State.PendingPerfectSwing
        if pend then
            if not pend.inst or not pend.inst.Parent or (os.clock() - pend.queuedAt) > 2.5 or pend.rsCtrl.mode ~= "Minigame" then
                State.PendingPerfectSwing = nil
            else
                local fired = Support.TryFirePerfectNow(pend.rsCtrl, pend.inst, pend.swingStart, false)
                if fired then
                    State.RepairStats.status = "Auto-Perfect activo"
                    return
                end
            end
        end

        if Config.AutoPerfectRelease and rsCtrl.mode == "Minigame" and rsCtrl.fillConnection ~= nil then
            local inst = rsCtrl.instance
            local swingStart = tonumber(rsCtrl.swingStart) or 0
            if inst and inst.Parent and swingStart > 0 and State.LastAutoPerfectSwingStart ~= swingStart then
                local fired = Support.TryFirePerfectNow(rsCtrl, inst, swingStart, false)
                if fired then
                    State.RepairStats.status = "Auto-Perfect activo"
                end
            end
        end
    end)

    State.RepairStats.status = "Auto-Perfect activo"
    return true
end

function Support.StepPlatter()
    if not Config.AutoEatPlatter then return end
    if os.clock() - State.LastPlatterTick < 2.5 then return end

    local _, hrp = Util.GetCharacter()
    if not hrp then return end

    local platterMod = Util.SafeRequire("PlatterMod", function()
        return gameRequire(ReplicatedStorage.Modules.Data.Subclasses.Platter)
    end)
    if not platterMod or type(platterMod.read) ~= "function" then return end

    local folder = ReplicatedStorage:FindFirstChild(platterMod.FOLDER or "ChefPlatters")
    if not folder then return end

    local bc = Boat.GetBoatController()
    local rf = Util.GetRemoteFunction(platterMod.REMOTE or "ChefPlatter")
    if not rf then return end

    for _, holder in ipairs(folder:GetChildren()) do
        local ok, data = pcall(platterMod.read, holder)
        if ok and data and data.left > 0 and not data.eaten[LocalPlayer.UserId] then
            local worldPos = nil
            if data.boat and data.boat.Parent then
                local pose = nil
                if bc and type(bc.getDrawnPose) == "function" then
                    local okP, p = pcall(bc.getDrawnPose, data.boat)
                    if okP and typeof(p) == "CFrame" then pose = p end
                end
                if not pose then pose = data.boat:GetPivot() end
                worldPos = (pose * data.spot).Position
            else
                worldPos = data.spot.Position
            end

            if worldPos and (worldPos - hrp.Position).Magnitude <= 12 then
                State.LastPlatterTick = os.clock()
                pcall(function() rf:InvokeServer(data.id) end)
                return
            end
        end
    end
end

-- ==============================================================================
-- AUTO FISHING (Update 31 FishingClient & CatchingMinigame Protocol)
-- ==============================================================================
local Fishing = {}

function Fishing.EnsureListener()
    if State.FishingConn then return end
    local remoteEv = Util.GetRemoteEvent("FishingRemote")
    if not remoteEv then return end
    State.FishingConn = remoteEv.OnClientEvent:Connect(function(plr, key, fishData)
        if plr ~= LocalPlayer then return end
        if key == "SpawnFishOnBob" then
            State.FishingCurrentFish = fishData
            State.FishingBite = true
        elseif key == "ResetBiting" then
            State.FishingBite = false
        elseif key == "ReeledIn" then
            State.FishingBite = false
            State.FishingCurrentFish = nil
        end
    end)
    table.insert(State.Connections, State.FishingConn)
end

function Fishing.GetRequestRF()
    local fr = ReplicatedStorage:FindFirstChild("FishReplicated")
    return fr and fr:FindFirstChild("FishingRequest")
end

function Fishing.GetJobsAPI()
    return Util.SafeRequire("JobsReplicated", function()
        return gameRequire(ReplicatedStorage.JobsReplicated)
    end)
end

function Fishing.FindWaterTarget(hrp)
    local waterY = Util.GetWaterHeight(hrp.Position.X, hrp.Position.Z)
    local fwd = hrp.CFrame.LookVector
    local origin = hrp.Position + Vector3.new(fwd.X, 0, fwd.Z).Unit * 18
    local rayParams = RaycastParams.new()
    rayParams.FilterType = Enum.RaycastFilterType.Exclude
    local ignore = { LocalPlayer.Character }
    for _, name in ipairs({ "Characters", "Enemies" }) do
        local f = workspace:FindFirstChild(name)
        if f then table.insert(ignore, f) end
    end
    rayParams.FilterDescendantsInstances = ignore

    local res = workspace:Raycast(origin + Vector3.new(0, 60, 0), Vector3.new(0, -350, 0), rayParams)
    if res then
        if CollectionService:HasTag(res.Instance, "WaterBody") or res.Position.Y <= waterY + 2 then
            return Vector3.new(res.Position.X, math.max(res.Position.Y, waterY), res.Position.Z), true
        end
    end
    if origin.Y >= waterY - 2 then
        return Vector3.new(origin.X, waterY, origin.Z), true
    end
    return Vector3.new(origin.X, waterY, origin.Z), false
end

function Fishing.SellFish(corrupted)
    local jobs = Fishing.GetJobsAPI()
    if not jobs or type(jobs.InvokeServer) ~= "function" then
        Util.Notify("Fishing", "JobsReplicated no disponible.", 3)
        return
    end
    local action = corrupted and "SellCorruptedFish" or "SellFish"
    local ok, res = pcall(jobs.InvokeServer, "FishingNPC", action)
    Util.Notify("Fishing", ok and tostring(res or "Venta completada.") or "Error al vender peces.", 3)
end

function Fishing.ClaimFreeRod()
    local jobs = Fishing.GetJobsAPI()
    if not jobs or type(jobs.InvokeServer) ~= "function" then return end
    local ok, res = pcall(jobs.InvokeServer, "FishingNPC", "FirstTimeFreeRod")
    Util.Notify("Fishing", ok and tostring(res or "Cana reclamada.") or "No disponible o ya tienes cana.", 3)
end

function Fishing.StepOnce()
    Fishing.EnsureListener()
    local char, hrp = Util.GetCharacter()
    if not char or not hrp then return end

    -- Check bait
    local data = LocalPlayer:FindFirstChild("Data")
    local fishData = data and data:FindFirstChild("FishingData")
    local bait = fishData and fishData:GetAttribute("SelectedBait")
    if (not bait or bait == "None") and not LocalPlayer:GetAttribute("FishingRoomCatch") then
        Util.Notify("Fishing", "Equipa un cebo (Bait) antes de pescar.", 4)
        task.wait(3)
        return
    end

    -- Check combat / busy flags matching FishingClient:IsInCombatOrBusy
    local lastDmg = (char:GetAttribute("LastDamageTakenAt") or 0) + 1
    if workspace:GetServerTimeNow() < lastDmg then
        task.wait(1)
        return
    end
    local busy = char:FindFirstChild("Busy")
    if busy and busy:IsA("BoolValue") and busy.Value then
        task.wait(0.6)
        return
    end

    -- Equip Fishing Rod
    local alreadyEquipped = char:FindFirstChildOfClass("Tool")
    local rod = Util.EquipToolMatching(function(t)
        return t:FindFirstChild("FishingRodData") ~= nil
    end)
    if not rod then
        Util.Notify("Fishing", "No se encontro una cana de pescar en el inventario.", 4)
        task.wait(3)
        return
    end
    if rod ~= alreadyEquipped then
        task.wait(0.35)
    end

    local rf = Fishing.GetRequestRF()
    if not rf then
        task.wait(2)
        return
    end

    local targetPos, validWater = Fishing.FindWaterTarget(hrp)
    if not validWater then
        task.wait(1.5)
        return
    end

    local boat = nil
    local relPos = nil
    local fpMod = Util.SafeRequire("FishingPosition", function()
        return gameRequire(ReplicatedStorage.FishReplicated.FishingPosition)
    end)
    if fpMod and type(fpMod.getBoatFloor) == "function" and type(fpMod.getBoatFromDescendant) == "function" then
        pcall(function()
            local hum = char:FindFirstChildOfClass("Humanoid")
            local seatPart = (hum and hum.SeatPart) or fpMod.getBoatFloor(hrp.CFrame)
            boat = fpMod.getBoatFromDescendant(seatPart)
            if boat then
                relPos = boat:GetPivot():PointToObjectSpace(targetPos)
            end
        end)
    end

    State.FishingBite = false
    State.FishingCurrentFish = nil

    pcall(function() rf:InvokeServer("StartCasting") end)
    task.wait(0.35)
    local okCast, bobberId, rejected = pcall(function()
        return rf:InvokeServer("CastLineAtLocation", targetPos, Config.CastStrength, true, boat, relPos)
    end)
    if not okCast or not bobberId or rejected then
        pcall(function() rf:InvokeServer("ReeledIn") end)
        task.wait(1)
        return
    end

    -- Wait up to 22s for SpawnFishOnBob
    local waitStart = os.clock()
    while Util.IsAlive() and Config.AutoFish and not State.FishingBite and (os.clock() - waitStart) < 22 do
        task.wait(0.1)
    end

    if not Util.IsAlive() or not Config.AutoFish or not State.FishingBite then
        pcall(function() rf:InvokeServer("ReeledIn") end)
        task.wait(0.5)
        return
    end

    local fish = State.FishingCurrentFish
    State.FishingBite = false
    pcall(function() rf:InvokeServer("Catching", true, { fastBite = true }) end)

    task.wait(math.clamp(Config.CatchDelay, 0.8, 5.0))

    if fish and fish.BossBattle then
        Util.Notify("Fishing", "Boss Battle enganchado! Revisa la pantalla.", 5)
        pcall(function() rf:InvokeServer("ProceedBossBattle") end)
        task.wait(3)
        return
    end

    local hasTreasure = (type(fish) == "table" and fish.TreasureData ~= nil) and 1 or 0
    local okCatch, caught = pcall(function()
        return rf:InvokeServer("Catch", 1, hasTreasure, 0.9)
    end)
    task.wait(0.35)
    if okCatch and caught then
        pcall(function() rf:InvokeServer("RemoveBobberFish") end)
    end
    pcall(function() rf:InvokeServer("ReeledIn") end)
    task.wait(0.5)
end

-- ==============================================================================
-- INTEL RADAR & INSTANT DETECTION ENGINE (1: Geography, 2: Spawns & Tags)
-- Pure read-only: zero remotes, zero mutations, per-feature & per-notify toggles
-- ==============================================================================
local Intel = {}

local INTEL_DANGER_NAMES = {
    [0] = "None",
    [1] = "Low",
    [2] = "Medium",
    [3] = "High",
    [4] = "Extreme",
    [5] = "Crazy",
    [6] = "????",
}

local INTEL_SPECIAL_LOCATIONS = {
    ["Frozen Dimension"] = "Frozen",
    ["Kitsune Island"] = "Kitsune",
    ["Mirage Island"] = "Mirage",
    ["Prehistoric Island"] = "Prehistoric",
    ["Treasure Island"] = "Treasure",
}

local INTEL_STATIC_LOCATIONS = {
    ["Sea"] = true,
    ["Port Town"] = true,
    ["Hydra Island"] = true,
    ["Great Tree"] = true,
    ["Floating Turtle"] = true,
    ["Castle on the Sea"] = true,
    ["Haunted Castle"] = true,
    ["Sea of Treats"] = true,
    ["Tiki Outpost"] = true,
    ["Submerged Island"] = true,
    ["Mansion"] = true,
    ["Peanut Island"] = true,
    ["Peanut Land"] = true,
    ["Ice Cream Island"] = true,
    ["Ice Cream Land"] = true,
    ["Cake Island"] = true,
    ["Cake Land"] = true,
    ["Chocolate Island"] = true,
    ["Chocolate Land"] = true,
    ["Candy Island"] = true,
    ["Candy Cane Land"] = true,
    ["Boat Castle"] = true,
    ["Haunted Mansion"] = true,
    ["North Pole"] = true,
    ["Cafe"] = true,
    ["Colosseum"] = true,
    ["Green Zone"] = true,
    ["Snow Mountain"] = true,
    ["Hot and Cold"] = true,
    ["Cursed Ship"] = true,
    ["Forgotten Island"] = true,
    ["Kingdom of Rose"] = true,
    ["Ice Castle"] = true,
}

local INTEL_IMPOSTER_INFO = {
    Shark = { label = "Shark", group = "Shark", notifyKey = "NotifyImpShark" },
    Terrorshark = { label = "Terrorshark", group = "Terrorshark", notifyKey = "NotifyImpTerrorshark" },
    TerrorsharkGreen = { label = "Terrorshark Verde", group = "Terrorshark", notifyKey = "NotifyImpTerrorshark" },
    TerrorsharkOrange = { label = "Terrorshark Naranja", group = "Terrorshark", notifyKey = "NotifyImpTerrorshark" },
    TerrorsharkPurple = { label = "Terrorshark Morado", group = "Terrorshark", notifyKey = "NotifyImpTerrorshark" },
    TerrorsharkRed = { label = "Terrorshark Rojo", group = "Terrorshark", notifyKey = "NotifyImpTerrorshark" },
    SeaBeastNeckCrimson = { label = "Sea Beast Crimson", group = "SeaBeast", notifyKey = "NotifyImpSeaBeast" },
    SeaBeastNeckJade = { label = "Sea Beast Jade", group = "SeaBeast", notifyKey = "NotifyImpSeaBeast" },
    SeaBeastNeckSlate = { label = "Sea Beast Slate", group = "SeaBeast", notifyKey = "NotifyImpSeaBeast" },
    WreckHull = { label = "Wreck Hull (Naufragio)", group = "Wreck", notifyKey = "NotifyImpWreck" },
    MysticIsland = { label = "Mirage Island", group = "Mirage", notifyKey = "NotifyImpMirage" },
    PrehistoricIsland = { label = "Prehistoric Island", group = "Prehistoric", notifyKey = "NotifyImpPrehistoric" },
    LeviathanGate = { label = "Leviathan Gate (Frozen)", group = "LeviathanGate", notifyKey = "NotifyImpLeviathanGate" },
    ShipwreckIsland = { label = "Shipwreck Island (Haunted)", group = "Shipwreck", notifyKey = "NotifyImpShipwreck" },
    TreasureIslandSand = { label = "Treasure Island (Sand)", group = "Treasure", notifyKey = "NotifyImpTreasure" },
    TreasureIslandTiny = { label = "Treasure Island (Tiny)", group = "Treasure", notifyKey = "NotifyImpTreasure" },
    TreasureIslandTree = { label = "Treasure Island (Tree)", group = "Treasure", notifyKey = "NotifyImpTreasure" },
}

local INTEL_FALLBACK_REVEAL = {
    Venom = 16.571428571428573,
    NorthDragon = 11.355,
    Pain = 18.142857142857142,
    Dark = 18.28571428571429,
    Demonic = 0.7,
    Skyward = 0.7,
    Burning = 0.7,
    Crystal = 0.7,
}

local INTEL_COMPASS = { "Norte", "Noreste", "Este", "Sureste", "Sur", "Suroeste", "Oeste", "Noroeste" }
local INTEL_COMPASS_SHORT = { "N", "NE", "E", "SE", "S", "SO", "O", "NO" }

local INTEL_DANGER_ES = {
    [0] = "Ninguno",
    [1] = "Bajo",
    [2] = "Medio",
    [3] = "Alto",
    [4] = "Extremo",
    [5] = "Loco",
    [6] = "????",
}

function Intel.GetSeaMap()
    return Util.SafeRequire("SeaMap", function()
        return gameRequire(ReplicatedStorage.Modules.World.SeaMap)
    end)
end

function Intel.GetSeaChartLogic()
    return Util.SafeRequire("SeaChartLogic", function()
        return gameRequire(ReplicatedStorage.React.Components.SeaChart.Logic)
    end)
end

function Intel.GetFogPlaces()
    return Util.SafeRequire("FogPlaces", function()
        return gameRequire(ReplicatedStorage.Modules.World.SeaWaves.FogPlaces)
    end)
end

function Intel.GetCloudBank()
    return Util.SafeRequire("CloudBank", function()
        return gameRequire(ReplicatedStorage.Modules.VolumetricCloud.Layouts.Bank)
    end)
end

function Intel.GetWildSitesMod()
    return Util.SafeRequire("WildSitesMod", function()
        return gameRequire(ReplicatedStorage.Modules.World.WildIslands.Sites)
    end)
end

function Intel.GetSeaFalls()
    return Util.SafeRequire("SeaFalls", function()
        return gameRequire(ReplicatedStorage.Modules.World.SeaFalls)
    end)
end

function Intel.GetSeaImpostersMod()
    return Util.SafeRequire("SeaImpostersMod", function()
        return gameRequire(ReplicatedStorage.Modules.World.SeaImposters)
    end)
end

function Intel.GetDemonicTimeline()
    return Util.SafeRequire("DemonicTimeline", function()
        return gameRequire(ReplicatedStorage.Modules.Demonic.Timeline)
    end)
end

function Intel.GetSeaBed()
    return Util.SafeRequire("SeaBed", function()
        return gameRequire(ReplicatedStorage.Modules.World.SeaBed)
    end)
end

function Intel.GetSeaSinkMod()
    return Util.SafeRequire("SeaIslandSink", function()
        return gameRequire(ReplicatedStorage.Modules.World.SeaIslandMasses.Sink)
    end)
end

function Intel.GetPlayerPos()
    local _, hrp = Util.GetCharacter()
    if hrp then return hrp.Position end
    local cam = workspace.CurrentCamera
    if cam then return cam.CFrame.Position end
    return Vector3.zero
end

function Intel.FmtMeters(studs)
    local scl = Intel.GetSeaChartLogic()
    if scl and type(scl.meters) == "function" then
        local ok, txt = pcall(scl.meters, studs)
        if ok and type(txt) == "string" and txt ~= "" then
            return txt
        end
    end
    -- Official SeaChart conversion: 10 studs = 1 meter
    local m = math.floor(math.max(tonumber(studs) or 0, 0) / 10)
    if m >= 1000 then
        return string.format("%.1fkm", m / 1000)
    end
    return tostring(m) .. "m"
end

function Intel.BearingShort(fromPos, tx, tz)
    local dx = tx - fromPos.X
    local dz = tz - fromPos.Z
    local d = math.sqrt(dx * dx + dz * dz)
    if d < 1 then return "-", 0 end
    local ang = math.atan2(dx, -dz)
    if ang < 0 then ang = ang + math.pi * 2 end
    local idx = (math.floor((ang + math.pi / 8) / (math.pi / 4)) % 8) + 1
    return INTEL_COMPASS_SHORT[idx] or "N", d
end

function Intel.Bearing(fromPos, tx, tz)
    local dx = tx - fromPos.X
    local dz = tz - fromPos.Z
    local d = math.sqrt(dx * dx + dz * dz)
    if d < 1 then return "-", 0 end
    local ang = math.atan2(dx, -dz)
    if ang < 0 then ang = ang + math.pi * 2 end
    local idx = (math.floor((ang + math.pi / 8) / (math.pi / 4)) % 8) + 1
    return INTEL_COMPASS[idx] or "Norte", d
end

function Intel.FmtDist(fromPos, tx, tz)
    local dir, d = Intel.Bearing(fromPos, tx, tz)
    if d < 1 then return "aqui mismo" end
    return string.format("a %s al %s", Intel.FmtMeters(d), dir)
end

function Intel.FmtClock(sec)
    sec = math.max(0, math.floor(tonumber(sec) or 0))
    local m = math.floor(sec / 60)
    local s = sec % 60
    return string.format("%02d:%02d", m, s)
end

function Intel.DisconnectKey(key)
    local st = State.Intel
    local list = st.Connections[key]
    if list then
        for _, c in ipairs(list) do
            pcall(function() c:Disconnect() end)
        end
        st.Connections[key] = nil
    end
    st.ActiveFlags[key] = false
end

function Intel.AddConn(key, conn)
    if not conn then return end
    local st = State.Intel
    if not st.Connections[key] then
        st.Connections[key] = {}
    end
    table.insert(st.Connections[key], conn)
end

function Intel.ClearInstConns(inst)
    if not inst then return end
    local map = State.Intel.InstConns
    local list = map[inst]
    if list then
        for _, c in ipairs(list) do
            pcall(function() c:Disconnect() end)
        end
        map[inst] = nil
    end
end

function Intel.AddInstConn(inst, conn)
    if not inst or not conn then return end
    local map = State.Intel.InstConns
    if not map[inst] then
        map[inst] = {}
    end
    table.insert(map[inst], conn)
end

function Intel.PushLog(title, desc)
    local st = State.Intel
    local t = os.date("%H:%M:%S")
    local cleanDesc = tostring(desc):gsub("\n", " | ")
    table.insert(st.RecentAlerts, 1, string.format("[%s] %s: %s", t, tostring(title), cleanDesc))
    while #st.RecentAlerts > 8 do
        table.remove(st.RecentAlerts)
    end
end

function Intel.Notify(dedupeKey, notifyCfgKey, title, desc, duration, customCooldown, bypassMaster)
    Intel.PushLog(title, desc)
    if not bypassMaster then
        if not Config.IntelEnabled or not Config.IntelNotifyMaster then
            return false
        end
    end
    if notifyCfgKey and Config[notifyCfgKey] == false then
        return false
    end
    local cd = customCooldown
    if cd == nil then
        cd = tonumber(Config.IntelNotifyCooldown) or 8
    end
    local now = os.clock()
    if dedupeKey and cd > 0 then
        local prev = State.Intel.Cooldowns[dedupeKey]
        if prev and (now - prev) < cd then
            return false
        end
        State.Intel.Cooldowns[dedupeKey] = now
    end
    Util.Notify(title, desc, duration or 4.5)
    return true
end

function Intel.GetRevealDuration(kind)
    local tl = Intel.GetDemonicTimeline()
    if tl and type(tl.REVEAL) == "table" and type(tl.REVEAL[kind]) == "number" then
        return tl.REVEAL[kind]
    end
    return INTEL_FALLBACK_REVEAL[kind]
end

function Intel.GetSinkTuning()
    local sk = Intel.GetSeaSinkMod()
    if sk and type(sk.SETTINGS) == "table" then
        return tonumber(sk.SETTINGS.RUMBLE) or 15, tonumber(sk.SETTINGS.SECONDS) or 35, sk.START or "SinkStart", sk.DROP or "SinkDrop", sk.TAG or "SinkingIsland"
    end
    return 15, 35, "SinkStart", "SinkDrop", "SinkingIsland"
end

function Intel.GetFogBanks()
    local sm = Intel.GetSeaMap()
    local fp = Intel.GetFogPlaces()
    if not sm or not fp or type(sm.get) ~= "function" or type(fp.get) ~= "function" then
        return {}
    end
    local rev = (type(sm.getRevision) == "function") and sm.getRevision() or 0
    local fc = State.Intel.FogCache
    if fc.rev == rev and #fc.banks > 0 then
        return fc.banks
    end
    local ok, mapData = pcall(sm.get)
    if not ok or not mapData then
        return {}
    end
    local ok2, list = pcall(fp.get, mapData)
    if not ok2 or type(list) ~= "table" then
        return {}
    end
    fc.rev = rev
    fc.banks = list
    return list
end

function Intel.BankDistance(bank, x, z)
    local cb = Intel.GetCloudBank()
    if cb and type(cb.outside) == "function" then
        local ok, out = pcall(cb.outside, bank, x, z)
        if ok and type(out) == "number" and out == out then
            return out
        end
    end
    local dx = x - (bank.x or 0)
    local dz = z - (bank.z or 0)
    local r = bank.reach or bank.radius or 3500
    return math.sqrt(dx * dx + dz * dz) - r
end

function Intel.GetWildSitesList()
    local ws = Intel.GetWildSitesMod()
    if ws and type(ws.get) == "function" then
        local ok, list = pcall(ws.get)
        if ok and type(list) == "table" and #list > 0 then
            return list
        end
    end
    local folder = ReplicatedStorage:FindFirstChild("WildSites")
    if not folder then return {} end
    local out = {}
    for _, ch in ipairs(folder:GetChildren()) do
        local attrs = ch:GetAttributes()
        if type(attrs.x) == "number" and type(attrs.z) == "number" then
            table.insert(out, attrs)
        end
    end
    return out
end

function Intel.GetImposterWorldPos(inst)
    if not inst or not inst.Parent then return nil, nil, false end
    local sheet = inst:GetAttribute("Sheet")
    local pivot = inst:GetAttribute("Pivot")
    if type(sheet) ~= "string" or typeof(pivot) ~= "CFrame" then
        return sheet, nil, false
    end
    local pos = pivot.Position
    local sim = Intel.GetSeaImpostersMod()
    if sim and type(sim.sheet) == "function" then
        local ok, info = pcall(sim.sheet, sheet)
        if ok and type(info) == "table" and typeof(info.BoundsOffset) == "CFrame" then
            local offsetPos = (pivot * info.BoundsOffset).Position
            if Vector3.new(offsetPos.X - pivot.X, 0, offsetPos.Z - pivot.Z).Magnitude > 100 then
                pos = offsetPos
            end
        end
    end
    local link = inst:FindFirstChild("Stands")
    local hasModel = (link and link:IsA("ObjectValue") and link.Value ~= nil) == true
    return sheet, pos, hasModel
end

function Intel.GetIslandRadiusAttrName()
    local sb = Intel.GetSeaBed()
    if sb and type(sb.ISLAND_RADIUS_ATTRIBUTE) == "string" then
        return sb.ISLAND_RADIUS_ATTRIBUTE
    end
    return "IslandRadius"
end

function Intel.ClassifyLocation(part)
    if not part or not part:IsA("BasePart") then return nil, nil end
    local name = part.Name
    if name == "Sea" or string.find(name, "Trial", 1, true) then
        return nil, nil
    end
    local specialKind = INTEL_SPECIAL_LOCATIONS[name]
    local radiusAttr = part:GetAttribute(Intel.GetIslandRadiusAttrName())
    local hasRadius = (type(radiusAttr) == "number")
    if specialKind then
        return "Special", specialKind
    end
    if hasRadius and not INTEL_STATIC_LOCATIONS[name] then
        return "Dungeon", "Dungeon"
    end
    return nil, nil
end

function Intel.FmtBiomeName(b)
    if type(b) == "string" then return b end
    if type(b) == "table" then
        return tostring(b.label or b.name or b.key or b.id or "?")
    end
    return "?"
end

-- ---------------------- [2] Event-Driven Watchers ----------------------

function Intel.ProcessImposter(inst, silent)
    if not Config.IntelEnabled or not Config.IntelImposters then return end
    if not inst or not inst.Parent then return end
    local sheet, pos, hasModel = Intel.GetImposterWorldPos(inst)
    if type(sheet) ~= "string" or not pos then
        return
    end
    local seen = State.Intel.ImposterSeen[inst]
    if not seen then
        seen = {}
        State.Intel.ImposterSeen[inst] = seen
    end
    if seen.sheet == sheet and seen.notified then
        seen.pos = pos
        seen.hasModel = hasModel
        return
    end
    seen.sheet = sheet
    seen.pos = pos
    seen.hasModel = hasModel
    seen.parts = inst:GetAttribute("Parts")
    seen.notified = true

    if silent then return end

    local meta = INTEL_IMPOSTER_INFO[sheet]
    local myPos = Intel.GetPlayerPos()
    local distTxt = Intel.FmtDist(myPos, pos.X, pos.Z)
    local partsTxt = (type(seen.parts) == "number") and (" | " .. tostring(seen.parts) .. "p") or ""
    local stageTxt = hasModel and "3D" or "Card"
    if meta then
        local isNoisy = (meta.group == "Shark" or meta.group == "Wreck")
        Intel.Notify(
            "Imp:" .. sheet .. ":" .. tostring(inst.Name),
            meta.notifyKey,
            "Radar: " .. meta.label,
            string.format("%s\nEstado: %s%s", distTxt, hasModel and "Visible 3D" or "Lejano", partsTxt),
            isNoisy and 3.0 or 5.0,
            isNoisy and 5 or 3
        )
    else
        Intel.Notify(
            "Imp:Unknown:" .. sheet,
            "NotifyImpUnknown",
            "Imposter Nuevo: " .. sheet,
            string.format("%s\nEstado: %s%s", distTxt, hasModel and "Visible 3D" or "Lejano", partsTxt),
            5.0,
            4
        )
    end
end

function Intel.BindImposterInst(inst, silent)
    if not inst or not inst.Parent then return end
    Intel.ClearInstConns(inst)
    Intel.ProcessImposter(inst, silent)
    Intel.AddInstConn(inst, inst.AttributeChanged:Connect(function()
        if Util.IsAlive() and Config.IntelEnabled and Config.IntelImposters then
            pcall(Intel.ProcessImposter, inst, false)
        end
    end))
end

function Intel.ProcessMass(inst, silent)
    if not Config.IntelEnabled or not Config.IntelIslandMasses then return end
    if not inst or not inst.Parent then return end
    local frame = inst:GetAttribute("Frame")
    if typeof(frame) ~= "CFrame" then return end
    local key = inst:GetAttribute("Key")
    local width = tonumber(inst:GetAttribute("Width")) or 0
    local iName = inst:GetAttribute("IslandName")
    local displayName = (type(iName) == "string" and iName ~= "") and iName or ("Lair #" .. tostring(key or inst.Name))
    local standing = inst:GetAttribute("Standing") == true
    local riftKind = inst:GetAttribute("RiftKind")
    local riftStart = inst:GetAttribute("RiftStart")
    local rumbleSec, sinkSec, startAttr = Intel.GetSinkTuning()
    local sinkStart = inst:GetAttribute(startAttr)

    local rec = State.Intel.MassSeen[inst]
    if not rec then
        rec = { spawn = false, reveal = false, standing = false, sink = false }
        State.Intel.MassSeen[inst] = rec
    end

    local myPos = Intel.GetPlayerPos()
    local center = frame.Position
    local dir, rawDist = Intel.Bearing(myPos, center.X, center.Z)
    local edgeDist = math.max(rawDist - width * 0.5, 0)
    local distTxt = string.format("a %s al %s", Intel.FmtMeters(edgeDist), dir)
    rec.name = displayName
    rec.pos = center
    rec.width = width
    rec.standing = standing
    rec.riftKind = riftKind

    if not rec.spawn then
        rec.spawn = true
        if not silent then
            Intel.Notify(
                "MassSpawn:" .. tostring(key or inst.Name),
                "NotifyMassSpawn",
                "LAIR Detectada",
                string.format("%s\nBorde %s", displayName, distTxt),
                6.0,
                2
            )
        end
    end

    if type(riftKind) == "string" and type(riftStart) == "number" and not rec.reveal then
        rec.reveal = true
        if not silent then
            local revDur = Intel.GetRevealDuration(riftKind) or 0
            local rem = math.max(0, (riftStart + revDur) - workspace:GetServerTimeNow())
            Intel.Notify(
                "MassReveal:" .. tostring(key or inst.Name) .. ":" .. riftKind,
                "NotifyMassReveal",
                "LAIR Rift: " .. riftKind,
                string.format("%s (%s)\nReveal: %.1fs", displayName, distTxt, rem),
                5.5,
                2
            )
        end
    end

    if standing and not rec.standingAlert then
        rec.standingAlert = true
        if not silent then
            Intel.Notify(
                "MassStand:" .. tostring(key or inst.Name),
                "NotifyMassStanding",
                "LAIR Lista",
                string.format("%s\n%s", displayName, distTxt),
                4.5,
                3
            )
        end
    end

    if type(sinkStart) == "number" and not rec.sink then
        rec.sink = true
        if not silent then
            local elapsed = math.max(0, workspace:GetServerTimeNow() - sinkStart)
            local phaseTxt = (elapsed < rumbleSec)
                and string.format("Temblor (%.0fs/%ds)", elapsed, rumbleSec)
                or string.format("Hundiendo (%.0fs/%ds)", elapsed - rumbleSec, sinkSec)
            Intel.Notify(
                "MassSink:" .. tostring(key or inst.Name),
                "NotifyMassSink",
                "LAIR Hundiendose!",
                string.format("%s | %s\n%s", displayName, distTxt, phaseTxt),
                6.0,
                2
            )
        end
    end
end

function Intel.BindMassInst(inst, silent)
    if not inst or not inst.Parent then return end
    Intel.ClearInstConns(inst)
    Intel.ProcessMass(inst, silent)
    Intel.AddInstConn(inst, inst.AttributeChanged:Connect(function()
        if Util.IsAlive() and Config.IntelEnabled and Config.IntelIslandMasses then
            pcall(Intel.ProcessMass, inst, false)
        end
    end))
end

function Intel.ProcessWildChild(inst, silent)
    if not Config.IntelEnabled or not Config.IntelWildSites then return end
    if not inst or not inst.Parent then return end
    local x = tonumber(inst:GetAttribute("x"))
    local z = tonumber(inst:GetAttribute("z"))
    if not x or not z then return end
    local id = inst:GetAttribute("id") or inst.Name
    local size = tostring(inst:GetAttribute("size") or "?")
    local sight = tonumber(inst:GetAttribute("sight"))
    local key = tostring(id)
    local rec = State.Intel.WildSeen[key]
    if not rec then
        rec = { spawn = false, near = false }
        State.Intel.WildSeen[key] = rec
    end
    rec.x, rec.z, rec.size, rec.sight = x, z, size, sight
    if not rec.spawn then
        rec.spawn = true
        if not silent then
            local myPos = Intel.GetPlayerPos()
            local distTxt = Intel.FmtDist(myPos, x, z)
            if sight then
                Intel.Notify(
                    "WildFog:" .. key,
                    "NotifyWildHiddenInFog",
                    "WildIsland Oculta (Niebla)",
                    string.format("ID %s (%s) | %s\nVisible a menos de %s", key, size, distTxt, Intel.FmtMeters(sight)),
                    5.5,
                    3
                )
            else
                Intel.Notify(
                    "Wild:" .. key,
                    "NotifyWildSpawn",
                    "WildIsland (" .. size .. ")",
                    string.format("ID %s (%s)\n%s", key, size, distTxt),
                    4.0,
                    4
                )
            end
        end
    end
end

function Intel.ProcessLocation(part, silent)
    if not Config.IntelEnabled or not Config.IntelLocations then return end
    local cat, kind = Intel.ClassifyLocation(part)
    if not cat then return end
    if State.Intel.LocSeen[part] then return end
    State.Intel.LocSeen[part] = true
    if silent then return end

    local myPos = Intel.GetPlayerPos()
    local p = part.Position
    local distTxt = Intel.FmtDist(myPos, p.X, p.Z)
    local r = part:GetAttribute(Intel.GetIslandRadiusAttrName())
    local rTxt = (type(r) == "number") and (" | R:" .. tostring(math.floor(r))) or ""
    if cat == "Dungeon" then
        Intel.Notify(
            "LocDng:" .. part.Name .. ":" .. math.floor(p.X),
            "NotifyLocDungeon",
            "Dungeon Island (Loc)",
            string.format("%s\n%s%s", part.Name, distTxt, rTxt),
            6.0,
            3
        )
    else
        Intel.Notify(
            "LocSpec:" .. tostring(kind),
            "NotifyLocSpecial",
            "Isla Especial: " .. tostring(kind),
            string.format("%s\n%s%s", part.Name, distTxt, rTxt),
            5.5,
            4
        )
    end
end

function Intel.ProcessRift(inst, silent)
    if not Config.IntelEnabled or not Config.IntelDungeonRift then return end
    if not inst or not inst.Parent then return end
    local kind = tostring(inst:GetAttribute("RiftKind") or "?")
    local entered = tonumber(inst:GetAttribute("RiftEntered")) or 0
    local deadline = tonumber(inst:GetAttribute("RiftDeadline"))
    local riftClose = inst:GetAttribute("RiftClose")
    local stage = inst.Parent and inst.Parent:GetAttribute("DemonicStage") or nil
    local pos = Util.GetModelPivotPos(inst) or Vector3.zero
    local distTxt = Intel.FmtDist(Intel.GetPlayerPos(), pos.X, pos.Z)

    local rec = State.Intel.RiftSeen[inst]
    if not rec then
        rec = { spawn = false, opened = false, closing = false, entered = entered }
        State.Intel.RiftSeen[inst] = rec
    end

    if not rec.spawn then
        rec.spawn = true
        if not silent then
            local extra = ""
            if deadline then
                extra = string.format(" | %.0fs", math.max(0, deadline - workspace:GetServerTimeNow()))
            end
            Intel.Notify(
                "Rift:" .. inst.Name .. ":" .. kind,
                "NotifyDungeonRift",
                "DungeonRift: " .. kind,
                string.format("%s\nEstado: %s%s", distTxt, tostring(stage or "Abriendo"), extra),
                6.0,
                2
            )
        end
    end

    if stage == "Open" and not rec.opened then
        rec.opened = true
        if not silent then
            Intel.Notify(
                "RiftOpen:" .. kind,
                "NotifyRiftState",
                "Rift ABIERTO: " .. kind,
                string.format("%s | Entraron: %d", distTxt, entered),
                5.0,
                2
            )
        end
    end

    if typeof(riftClose) == "number" and not rec.closing then
        rec.closing = true
        if not silent then
            Intel.Notify(
                "RiftClose:" .. kind,
                "NotifyRiftState",
                "Rift CERRANDO: " .. kind,
                string.format("%s | Entraron: %d", distTxt, entered),
                4.5,
                2
            )
        end
    elseif entered > (rec.entered or 0) then
        rec.entered = entered
        if not silent then
            Intel.Notify(
                "RiftEnter:" .. kind .. ":" .. tostring(entered),
                "NotifyRiftState",
                "Rift " .. kind .. " (+Jugador)",
                string.format("Entraron: %d | %s", entered, distTxt),
                3.5,
                2
            )
        end
    end
end

function Intel.BindRiftInst(inst, silent)
    if not inst or not inst.Parent then return end
    Intel.ClearInstConns(inst)
    Intel.ProcessRift(inst, silent)
    Intel.AddInstConn(inst, inst.AttributeChanged:Connect(function()
        if Util.IsAlive() and Config.IntelEnabled and Config.IntelDungeonRift then
            pcall(Intel.ProcessRift, inst, false)
        end
    end))
    if inst.Parent then
        Intel.AddInstConn(inst, inst.Parent.AttributeChanged:Connect(function(attr)
            if attr == "DemonicStage" and Util.IsAlive() and Config.IntelEnabled and Config.IntelDungeonRift then
                pcall(Intel.ProcessRift, inst, false)
            end
        end))
    end
end

function Intel.ProcessPool(inst, silent)
    if not Config.IntelEnabled or not Config.IntelDemonicPool then return end
    if not inst or not inst.Parent then return end
    if State.Intel.PoolSeen[inst] then return end
    local dng = tostring(inst:GetAttribute("Dungeon") or "?")
    local scale = tonumber(inst:GetAttribute("PoolScale"))
    State.Intel.PoolSeen[inst] = dng
    if silent then return end
    local pos = Util.GetModelPivotPos(inst) or Vector3.zero
    local distTxt = Intel.FmtDist(Intel.GetPlayerPos(), pos.X, pos.Z)
    local scTxt = scale and string.format(" | Esc:%.1f", scale) or ""
    Intel.Notify(
        "Pool:" .. dng .. ":" .. math.floor(pos.X),
        "NotifyDemonicPool",
        "DemonicPool: " .. dng,
        string.format("%s%s", distTxt, scTxt),
        5.5,
        3
    )
end

function Intel.ProcessSinkTag(inst, silent)
    if not Config.IntelEnabled or not Config.IntelSinkingTag then return end
    if not inst or not inst.Parent then return end
    if State.Intel.SinkSeen[inst] then return end
    State.Intel.SinkSeen[inst] = true
    if silent then return end
    local rumbleSec, sinkSec, startAttr = Intel.GetSinkTuning()
    local sinkStart = inst:GetAttribute(startAttr)
    local pos = Util.GetModelPivotPos(inst) or Vector3.zero
    local distTxt = Intel.FmtDist(Intel.GetPlayerPos(), pos.X, pos.Z)
    local phaseTxt = "Iniciando"
    if type(sinkStart) == "number" then
        local elapsed = math.max(0, workspace:GetServerTimeNow() - sinkStart)
        phaseTxt = (elapsed < rumbleSec)
            and string.format("Temblor %.0fs/%ds", elapsed, rumbleSec)
            or string.format("Bajando %.0fs/%ds", elapsed - rumbleSec, sinkSec)
    end
    Intel.Notify(
        "SinkTag:" .. tostring(inst.Name),
        "NotifySinkingTag",
        "Isla Hundiendose!",
        string.format("%s | %s\n%s", inst.Name, distTxt, phaseTxt),
        5.5,
        2
    )
end

function Intel.AttachFolderWatcher(key, parent, folderName, onChild, onRemove, silentInit)
    local st = State.Intel
    if st.ActiveFlags[key] then return end
    local folder = parent and parent:FindFirstChild(folderName)
    if not folder then
        -- Wait passively for folder creation on parent
        if parent and not st.Connections[key .. "_wait"] then
            st.Connections[key .. "_wait"] = {
                parent.ChildAdded:Connect(function(ch)
                    if ch.Name == folderName and Util.IsAlive() then
                        Intel.DisconnectKey(key .. "_wait")
                        pcall(Intel.SyncWatchers, false)
                    end
                end),
            }
        end
        return
    end
    Intel.DisconnectKey(key .. "_wait")
    st.ActiveFlags[key] = true
    for _, ch in ipairs(folder:GetChildren()) do
        pcall(onChild, ch, silentInit)
    end
    Intel.AddConn(key, folder.ChildAdded:Connect(function(ch)
        if Util.IsAlive() then
            pcall(onChild, ch, false)
        end
    end))
    Intel.AddConn(key, folder.ChildRemoved:Connect(function(ch)
        Intel.ClearInstConns(ch)
        if onRemove then pcall(onRemove, ch) end
    end))
end

function Intel.AttachTagWatcher(key, tagName, onInst, onRemove, silentInit)
    local st = State.Intel
    if st.ActiveFlags[key] then return end
    st.ActiveFlags[key] = true
    for _, inst in ipairs(CollectionService:GetTagged(tagName)) do
        pcall(onInst, inst, silentInit)
    end
    Intel.AddConn(key, CollectionService:GetInstanceAddedSignal(tagName):Connect(function(inst)
        if Util.IsAlive() then
            pcall(onInst, inst, false)
        end
    end))
    Intel.AddConn(key, CollectionService:GetInstanceRemovedSignal(tagName):Connect(function(inst)
        Intel.ClearInstConns(inst)
        if onRemove then pcall(onRemove, inst) end
    end))
end

function Intel.SyncWatchers(silentInit)
    local st = State.Intel
    if not Config.IntelEnabled then
        Intel.StopAll()
        return
    end

    -- SeaImposters
    if Config.IntelImposters then
        Intel.AttachFolderWatcher("Imposters", ReplicatedStorage, "SeaImposters",
            function(ch, sil) Intel.BindImposterInst(ch, sil) end,
            function(ch) st.ImposterSeen[ch] = nil end,
            silentInit)
    else
        Intel.DisconnectKey("Imposters")
        Intel.DisconnectKey("Imposters_wait")
    end

    -- SeaIslandMasses (Lairs)
    if Config.IntelIslandMasses then
        Intel.AttachFolderWatcher("Masses", ReplicatedStorage, "SeaIslandMasses",
            function(ch, sil) Intel.BindMassInst(ch, sil) end,
            function(ch) st.MassSeen[ch] = nil end,
            silentInit)
    else
        Intel.DisconnectKey("Masses")
        Intel.DisconnectKey("Masses_wait")
    end

    -- WildSites
    if Config.IntelWildSites then
        Intel.AttachFolderWatcher("WildSites", ReplicatedStorage, "WildSites",
            function(ch, sil)
                Intel.ClearInstConns(ch)
                Intel.ProcessWildChild(ch, sil)
                Intel.AddInstConn(ch, ch.AttributeChanged:Connect(function()
                    if Util.IsAlive() and Config.IntelEnabled and Config.IntelWildSites then
                        pcall(Intel.ProcessWildChild, ch, false)
                    end
                end))
            end,
            function(ch)
                local id = ch:GetAttribute("id") or ch.Name
                st.WildSeen[tostring(id)] = nil
            end,
            silentInit)
    else
        Intel.DisconnectKey("WildSites")
        Intel.DisconnectKey("WildSites_wait")
    end

    -- Locations (_WorldOrigin.Locations)
    local wo = workspace:FindFirstChild("_WorldOrigin")
    if Config.IntelLocations and wo then
        Intel.AttachFolderWatcher("Locations", wo, "Locations",
            function(ch, sil) Intel.ProcessLocation(ch, sil) end,
            function(ch) st.LocSeen[ch] = nil end,
            silentInit)
    else
        Intel.DisconnectKey("Locations")
        Intel.DisconnectKey("Locations_wait")
    end

    -- Tags: DungeonRift, DemonicPool, SinkingIsland
    if Config.IntelDungeonRift then
        Intel.AttachTagWatcher("DungeonRift", "DungeonRift",
            function(inst, sil) Intel.BindRiftInst(inst, sil) end,
            function(inst) st.RiftSeen[inst] = nil end,
            silentInit)
    else
        Intel.DisconnectKey("DungeonRift")
    end

    if Config.IntelDemonicPool then
        Intel.AttachTagWatcher("DemonicPool", "DemonicPool",
            function(inst, sil) Intel.ProcessPool(inst, sil) end,
            function(inst) st.PoolSeen[inst] = nil end,
            silentInit)
    else
        Intel.DisconnectKey("DemonicPool")
    end

    if Config.IntelSinkingTag then
        local _, _, _, _, sinkTag = Intel.GetSinkTuning()
        Intel.AttachTagWatcher("SinkingTag", sinkTag,
            function(inst, sil) Intel.ProcessSinkTag(inst, sil) end,
            function(inst) st.SinkSeen[inst] = nil end,
            silentInit)
    else
        Intel.DisconnectKey("SinkingTag")
    end
end

function Intel.StopAll()
    local st = State.Intel
    local keys = {}
    for k in pairs(st.Connections) do
        table.insert(keys, k)
    end
    for _, k in ipairs(keys) do
        Intel.DisconnectKey(k)
    end
    for inst, list in pairs(st.InstConns) do
        for _, c in ipairs(list) do
            pcall(function() c:Disconnect() end)
        end
        st.InstConns[inst] = nil
    end
    for k in pairs(st.ActiveFlags) do
        st.ActiveFlags[k] = false
    end
end

function Intel.ResetDedupe()
    local st = State.Intel
    table.clear(st.Cooldowns)
    table.clear(st.HazardSeen)
    table.clear(st.FogState.nearNotified)
    table.clear(st.WildSeen)
    table.clear(st.BossSeen)
    st.DangerState.level = nil
    st.DangerState.borderKey = nil
    st.ExploreState.exploring = nil
    st.ExploreState.calm = nil
    st.WeatherState.intensity = nil
    st.WeatherState.windDeg = nil
    st.WeatherState.windSpd = nil
    st.WeatherState.biome = nil
    st.FallsState.zone = "Safe"
    -- Rebind weak caches cleanly
    st.ImposterSeen = setmetatable({}, { __mode = "k" })
    st.MassSeen = setmetatable({}, { __mode = "k" })
    st.LocSeen = setmetatable({}, { __mode = "k" })
    st.RiftSeen = setmetatable({}, { __mode = "k" })
    st.PoolSeen = setmetatable({}, { __mode = "k" })
    st.SinkSeen = setmetatable({}, { __mode = "k" })
end

-- ---------------------- [1 & 2] Periodic Tick (1s) ----------------------

function Intel.Tick(pos)
    if not Config.IntelEnabled then return end
    local st = State.Intel
    local now = workspace:GetServerTimeNow()
    local clk = os.clock()
    local silentInit = not st.StartedOnce

    Intel.SyncWatchers(silentInit)

    local sm = Intel.GetSeaMap()
    local sw = Util.GetSeaWaves()
    local px, pz = pos.X, pos.Z
    local geo = {
        dangerLv = 0,
        dangerName = "None",
        ringShare = 0,
        borderDist = nil,
        borderLevel = nil,
        borderDir = "-",
        toShore = nil,
        toRim = nil,
        inRocky = false,
        exploring = false,
        swell = 0,
        calmFactor = 1,
        fogCount = 0,
        fogInsideIdx = nil,
        fogNearestIdx = nil,
        fogNearestDist = nil,
        fogNearestDir = "-",
        fogHiddenBanks = 0,
        wildTotal = 0,
        wildHidden = 0,
        wildNearTxt = "Ninguna",
        intensity = 0,
        windSpd = 0,
        windDeg = 0,
        biome = "?",
        fallsZone = "Safe",
        hazardsTxt = "0",
    }

    -- 1A. SeaMap & Danger Rings
    if Config.IntelDanger then
        local dInfo = Util.GetDangerInfo(px, pz)
        local scl = Intel.GetSeaChartLogic()
        local near = nil
        if scl and type(scl.near) == "function" then
            local okN, res = pcall(scl.near, px, pz)
            if okN and type(res) == "table" then near = res end
        end
        local lv = near and near.level or dInfo.level or 0
        local share = near and near.share or dInfo.percent or 0
        local dName = INTEL_DANGER_NAMES[lv] or tostring(dInfo.text or "None")
        geo.dangerLv = lv
        geo.dangerName = dName
        geo.ringShare = math.floor(share * 100 + 0.5)

        if sm and type(sm.toShore) == "function" then
            local okS, ts = pcall(sm.toShore, px, pz)
            if okS and type(ts) == "number" and ts < 1e9 then geo.toShore = ts end
        end
        if sm and type(sm.toRim) == "function" then
            local okR, tr = pcall(sm.toRim, px, pz)
            if okR and type(tr) == "number" and tr < 1e9 then geo.toRim = tr end
        end
        if sm and type(sm.inRockySea) == "function" then
            local okRk, rk = pcall(sm.inRockySea, px, pz)
            geo.inRocky = okRk and rk == true
        end

        if near and near.border then
            geo.borderLevel = near.border.level
            geo.borderDist = near.border.distance
            if type(scl.nearestOn) == "function" then
                local okP, bx, bz = pcall(scl.nearestOn, near.border, px, pz)
                if okP and type(bx) == "number" and type(bz) == "number" then
                    geo.borderDir = Intel.Bearing(pos, bx, bz)
                end
            end
        end

        local ds = st.DangerState
        if ds.level == nil then
            ds.level = lv
            ds.lastLevelAt = clk
        elseif lv ~= ds.level and (clk - ds.lastLevelAt) >= 2.5 then
            -- Hysteresis deadband prevents flapping right on a ring seam
            local realChange = (lv > ds.level and share >= 0.03) or (lv < ds.level and share <= 0.96)
            if realChange then
                local prev = ds.level
                ds.level = lv
                ds.lastLevelAt = clk
                local dirWord = (lv > prev) and "Subiste" or "Bajaste"
            local bTxt = (type(geo.borderDist) == "number")
                and string.format("\nSig. Lv%d: a %s al %s", geo.borderLevel or (lv + 1), Intel.FmtMeters(geo.borderDist), geo.borderDir)
                or ""
            Intel.Notify(
                "DangerLv",
                "NotifyDangerLevel",
                string.format("Peligro: Lv%d -> Lv%d (%s)", prev, lv, INTEL_DANGER_ES[lv] or dName),
                string.format("%s | Progreso: %d%%%s", dirWord, geo.ringShare, bTxt),
                4.0,
                2.5
            )
            end
        end

        local thresh = tonumber(Config.DangerBorderAlertDist) or 400
        if Config.NotifyDangerBorder and geo.borderDist and geo.borderDist > 0 and geo.borderDist <= thresh then
            local bKey = tostring(lv) .. "->" .. tostring(geo.borderLevel)
            if ds.borderKey ~= bKey then
                ds.borderKey = bKey
                Intel.Notify(
                    "DangerBorder:" .. bKey,
                    "NotifyDangerBorder",
                    "Cerca de Danger Lv " .. tostring(geo.borderLevel),
                    string.format("Borde a %s al %s", Intel.FmtMeters(geo.borderDist), geo.borderDir),
                    3.5,
                    12
                )
            end
        elseif geo.borderDist and geo.borderDist > thresh + 150 then
            ds.borderKey = nil
        end
    end

    -- 1B. SeaWaves.isExploring / Swell / Calm + session timer
    if Config.IntelExploring and sw then
        local es = st.ExploreState
        local dt = es.lastTick and math.clamp(clk - es.lastTick, 0, 5) or 0
        es.lastTick = clk

        local isExp = false
        local swell = 0
        local calmF = 1
        if type(sw.isExploring) == "function" then
            local okE, res = pcall(sw.isExploring, px, pz)
            isExp = okE and res == true
        end
        if type(sw.getSwell) == "function" then
            local okSw, res = pcall(sw.getSwell, px, pz)
            if okSw and type(res) == "number" then swell = res end
        end
        if type(sw.getCalm) == "function" then
            local okC, res = pcall(sw.getCalm, px, pz)
            if okC and type(res) == "number" then calmF = res end
        end
        geo.exploring = isExp
        geo.swell = swell
        geo.calmFactor = calmF

        if isExp then
            es.totalSec = es.totalSec + dt
            es.runSec = es.runSec + dt
            local lv = geo.dangerLv or 0
            es.byLevel[lv] = (es.byLevel[lv] or 0) + dt
        else
            es.runSec = 0
        end

        if es.exploring == nil then
            es.exploring = isExp
        elseif es.exploring ~= isExp then
            es.exploring = isExp
            Intel.Notify(
                "Exploring:" .. tostring(isExp),
                "NotifyExploring",
                isExp and "Aguas de Exploracion" or "Saliste de Exploracion",
                isExp
                    and string.format("Swell: %.2f | Danger Lv%d (%s)", swell, geo.dangerLv, geo.dangerName)
                    or string.format("Zona costera/segura | Total: %s", Intel.FmtClock(es.totalSec)),
                3.8,
                5
            )
        end

        local inCalm = calmF < 0.35
        if es.calm == nil then
            es.calm = inCalm
        elseif es.calm ~= inCalm then
            es.calm = inCalm
            Intel.Notify(
                "Calm:" .. tostring(inCalm),
                "NotifyCalmZone",
                inCalm and "Entraste a Zona Calma" or "Saliste de Zona Calma",
                string.format("CalmFactor: %.2f", calmF),
                3.2,
                8
            )
        end
    end

    -- 1C. WildSites list (also feeds FogBank hidden-island count)
    local wildList = {}
    if Config.IntelWildSites or Config.IntelFogBanks then
        wildList = Intel.GetWildSitesList()
    end

    -- 1D. FogPlaces (12 banks) + Bank.outside containment
    if Config.IntelFogBanks then
        local banks = Intel.GetFogBanks()
        geo.fogCount = #banks
        local insideIdx = nil
        local bestIdx, bestDist, bestDir = nil, math.huge, "-"
        local bankHasHidden = {}

        for _, w in ipairs(wildList) do
            if w.sight ~= nil and type(w.x) == "number" and type(w.z) == "number" then
                for i, b in ipairs(banks) do
                    local d = Intel.BankDistance(b, w.x, w.z)
                    if d <= (tonumber(w.reach) or 350) then
                        bankHasHidden[i] = (bankHasHidden[i] or 0) + 1
                    end
                end
            end
        end
        for _, cnt in pairs(bankHasHidden) do
            if cnt > 0 then geo.fogHiddenBanks = geo.fogHiddenBanks + 1 end
        end

        for i, b in ipairs(banks) do
            local outDist = Intel.BankDistance(b, px, pz)
            local dir = Intel.Bearing(pos, b.x or 0, b.z or 0)
            if outDist <= 0 then
                insideIdx = i
            end
            if outDist < bestDist then
                bestDist = outDist
                bestIdx = i
                bestDir = dir
            end
        end

        geo.fogInsideIdx = insideIdx
        geo.fogNearestIdx = bestIdx
        geo.fogNearestDist = (bestIdx ~= nil) and math.max(bestDist, 0) or nil
        geo.fogNearestDir = bestDir
        geo.fogInsideHidden = insideIdx and (bankHasHidden[insideIdx] or 0) or 0
        geo.fogNearestHidden = bestIdx and (bankHasHidden[bestIdx] or 0) or 0

        local fs = st.FogState
        if not silentInit then
            if insideIdx and fs.insideIndex ~= insideIdx then
                fs.insideIndex = insideIdx
                local hiddenN = bankHasHidden[insideIdx] or 0
                local extra = (hiddenN > 0) and string.format("\nWildIsland oculta: %d!", hiddenN) or "\nSin WildIsland marcada"
                Intel.Notify(
                    "FogEnter:" .. tostring(insideIdx),
                    "NotifyFogEnter",
                    string.format("Banco de Niebla #%d/%d", insideIdx, #banks),
                    string.format("Dentro | R:%d st%s", math.floor(banks[insideIdx].radius or 0), extra),
                    4.5,
                    4
                )
            elseif not insideIdx and fs.insideIndex ~= nil then
                local prevIdx = fs.insideIndex
                fs.insideIndex = nil
                Intel.Notify(
                    "FogExit:" .. tostring(prevIdx),
                    "NotifyFogEnter",
                    "Saliste de Niebla #" .. tostring(prevIdx),
                    bestIdx and string.format("Mas cercano: #%d (a %s al %s)", bestIdx, Intel.FmtMeters(math.max(bestDist, 0)), bestDir) or "",
                    3.2,
                    4
                )
            end

            local nearThresh = tonumber(Config.FogNearAlertDist) or 900
            if not insideIdx and bestIdx and bestDist <= nearThresh and bestDist > 0 then
                if not fs.nearNotified[bestIdx] then
                    fs.nearNotified[bestIdx] = true
                    local hiddenN = bankHasHidden[bestIdx] or 0
                    Intel.Notify(
                        "FogNear:" .. tostring(bestIdx),
                        "NotifyFogNear",
                        string.format("Niebla #%d Cercana", bestIdx),
                        string.format("Borde a %s al %s%s", Intel.FmtMeters(bestDist), bestDir, hiddenN > 0 and (" | " .. hiddenN .. " oculta") or ""),
                        4.0,
                        15
                    )
                end
            elseif bestIdx and bestDist > nearThresh + 400 then
                fs.nearNotified[bestIdx] = nil
            end
        else
            fs.insideIndex = insideIdx
        end
    end

    -- 1E. WildSites proximity & hidden reveal alerts
    if Config.IntelWildSites then
        geo.wildTotal = #wildList
        local bestW, bestWD = nil, math.huge
        local nearLim = tonumber(Config.WildNearAlertDist) or 1200
        for _, w in ipairs(wildList) do
            if type(w.x) == "number" and type(w.z) == "number" then
                if w.sight ~= nil then geo.wildHidden = geo.wildHidden + 1 end
                local dir, d = Intel.Bearing(pos, w.x, w.z)
                if d < bestWD then
                    bestWD = d
                    bestW = { w = w, dir = dir, dist = d }
                end
                local key = tostring(w.id or (math.floor(w.x) .. "_" .. math.floor(w.z)))
                local rec = st.WildSeen[key]
                if not rec then
                    rec = { spawn = false, near = false }
                    st.WildSeen[key] = rec
                end
                if not silentInit and not rec.near then
                    local revealD = tonumber(w.sight) or nearLim
                    if d <= revealD then
                        rec.near = true
                        Intel.Notify(
                            "WildNear:" .. key,
                            "NotifyWildNear",
                            string.format("WildIsland %s (%s)", tostring(w.size or "?"), w.sight and "NIEBLA" or "Abierta"),
                            string.format("a %s al %s | Tamano: %s", Intel.FmtMeters(d), dir, tostring(w.size or "?")),
                            4.5,
                            10
                        )
                    end
                elseif d > (tonumber(w.sight) or nearLim) + 500 then
                    rec.near = false
                end
            end
        end
        if bestW then
            geo.wildNearTxt = string.format("%s a %s al %s%s", tostring(bestW.w.size or "?"), Intel.FmtMeters(bestW.dist), bestW.dir, bestW.w.sight and " [Niebla]" or "")
        end
    end

    -- 1F. Dynamic Hazards (Storms, Vortices, Twisters, RogueWaves, Blizzards)
    if Config.IntelHazards and sw then
        local cStorm, cVort, cTw, cRogue, cBliz = 0, 0, 0, 0, 0
        local aliveNow = {}

        if sw.Storms and type(sw.Storms.getStorms) == "function" then
            pcall(function()
                for i, s in ipairs(sw.Storms.getStorms()) do
                    if not s.ends or now < s.ends then
                        cStorm = cStorm + 1
                        local k = "Storm:" .. math.floor(s.x or 0) .. ":" .. math.floor(s.z or 0) .. ":" .. tostring(math.floor(s.start or i))
                        aliveNow[k] = true
                        if not st.HazardSeen[k] then
                            st.HazardSeen[k] = true
                            if not silentInit then
                                Intel.Notify(k, "NotifyStorms", "Tormenta Activa",
                                    string.format("%s | R:%d | x%.1f", Intel.FmtDist(pos, s.x or 0, s.z or 0), math.floor(s.radius or 0), 1 + (s.boost or 0)), 4.2, 6)
                            end
                        end
                    end
                end
            end)
        end
        if sw.Vortices and type(sw.Vortices.getVortices) == "function" then
            pcall(function()
                for i, v in ipairs(sw.Vortices.getVortices()) do
                    if type(sw.Vortices.isActive) ~= "function" or sw.Vortices.isActive(v, now) then
                        cVort = cVort + 1
                        local k = "Vortex:" .. math.floor(v.x or 0) .. ":" .. math.floor(v.z or 0) .. ":" .. tostring(math.floor(v.start or i))
                        aliveNow[k] = true
                        if not st.HazardSeen[k] then
                            st.HazardSeen[k] = true
                            if not silentInit then
                                Intel.Notify(k, "NotifyVortices", "Vortice Activo!",
                                    string.format("%s | R:%d", Intel.FmtDist(pos, v.x or 0, v.z or 0), math.floor(v.radius or 0)), 4.5, 6)
                            end
                        end
                    end
                end
            end)
        end
        if sw.Twisters and type(sw.Twisters.getTwisters) == "function" then
            pcall(function()
                for i, tw in ipairs(sw.Twisters.getTwisters()) do
                    if type(sw.Twisters.isActive) ~= "function" or sw.Twisters.isActive(tw, now) then
                        cTw = cTw + 1
                        local tx, tz = tw.x or 0, tw.z or 0
                        if type(sw.Twisters.position) == "function" then
                            local okP, rx, rz = pcall(sw.Twisters.position, tw, now)
                            if okP and type(rx) == "number" and type(rz) == "number" then tx, tz = rx, rz end
                        end
                        local k = "Twister:" .. tostring(tw.id or tw.seed or i)
                        aliveNow[k] = true
                        if not st.HazardSeen[k] then
                            st.HazardSeen[k] = true
                            if not silentInit then
                                Intel.Notify(k, "NotifyTwisters", "Twister Activo!",
                                    string.format("%s | Alt:%d", Intel.FmtDist(pos, tx, tz), math.floor(tw.height or 700)), 4.5, 6)
                            end
                        end
                    end
                end
            end)
        end
        if sw.RogueWaves and type(sw.RogueWaves.getWaves) == "function" then
            pcall(function()
                for i, w in ipairs(sw.RogueWaves.getWaves()) do
                    if type(sw.RogueWaves.isActive) ~= "function" or sw.RogueWaves.isActive(w, now) then
                        cRogue = cRogue + 1
                        local wx, wz = w.x or 0, w.z or 0
                        if type(sw.RogueWaves.center) == "function" then
                            local okP, rx, rz = pcall(sw.RogueWaves.center, w, now)
                            if okP and type(rx) == "number" and type(rz) == "number" then wx, wz = rx, rz end
                        end
                        local k = "Rogue:" .. tostring(w.id or i)
                        aliveNow[k] = true
                        if not st.HazardSeen[k] then
                            st.HazardSeen[k] = true
                            if not silentInit then
                                Intel.Notify(k, "NotifyRogueWaves", "Rogue Wave!",
                                    string.format("%s | Alt:%d", Intel.FmtDist(pos, wx, wz), math.floor(w.height or 210)), 4.5, 6)
                            end
                        end
                    end
                end
            end)
        end
        if sw.Blizzards and type(sw.Blizzards.getBlizzards) == "function" then
            pcall(function()
                for i, b in ipairs(sw.Blizzards.getBlizzards()) do
                    if not b.ends or now < b.ends then
                        cBliz = cBliz + 1
                        local k = "Blizzard:" .. math.floor(b.x or 0) .. ":" .. math.floor(b.z or 0) .. ":" .. tostring(math.floor(b.start or i))
                        aliveNow[k] = true
                        if not st.HazardSeen[k] then
                            st.HazardSeen[k] = true
                            if not silentInit then
                                Intel.Notify(k, "NotifyBlizzards", "Blizzard Activo",
                                    string.format("%s | R:%d", Intel.FmtDist(pos, b.x or 0, b.z or 0), math.floor(b.radius or 0)), 4.2, 6)
                            end
                        end
                    end
                end
            end)
        end

        -- Prune departed hazards so future spawns at same coords alert again
        for k in pairs(st.HazardSeen) do
            if not aliveNow[k] then
                st.HazardSeen[k] = nil
            end
        end
        geo.hazardsTxt = string.format("St:%d Vx:%d Tw:%d Rw:%d Bz:%d", cStorm, cVort, cTw, cRogue, cBliz)
        local hParts = {}
        if cStorm > 0 then table.insert(hParts, "Tormenta:" .. cStorm) end
        if cVort > 0 then table.insert(hParts, "Vortice:" .. cVort) end
        if cTw > 0 then table.insert(hParts, "Tornado:" .. cTw) end
        if cRogue > 0 then table.insert(hParts, "Ola:" .. cRogue) end
        if cBliz > 0 then table.insert(hParts, "Ventisca:" .. cBliz) end
        geo.hazardsEs = (#hParts > 0) and table.concat(hParts, " ") or "Sin peligros"
    end

    -- 1G. Weather (Intensity, Wind, Biome)
    if Config.IntelWeather and sw then
        local ws = st.WeatherState
        if type(sw.getIntensity) == "function" then
            local okI, iv = pcall(sw.getIntensity, now)
            if okI and type(iv) == "number" then
                geo.intensity = iv
                if ws.intensity == nil then
                    ws.intensity = iv
                elseif math.abs(iv - ws.intensity) >= 0.25 then
                    local prev = ws.intensity
                    ws.intensity = iv
                    Intel.Notify("Intensity", "NotifyIntensity", "Intensidad del Mar",
                        string.format("%.2f -> %.2f", prev, iv), 3.2, 12)
                end
            end
        end
        if sw.Wind and type(sw.Wind.sample) == "function" then
            local okW, wx, wz = pcall(sw.Wind.sample, px, pz, now)
            if okW and type(wx) == "number" and type(wz) == "number" then
                local spd = math.sqrt(wx * wx + wz * wz)
                local deg = math.deg(math.atan2(wx, -wz))
                if deg < 0 then deg = deg + 360 end
                geo.windSpd = spd
                geo.windDeg = deg
                if ws.windDeg == nil then
                    ws.windDeg = deg
                    ws.windSpd = spd
                else
                    local diff = math.abs(deg - ws.windDeg)
                    if diff > 180 then diff = 360 - diff end
                    if diff >= 40 or math.abs(spd - (ws.windSpd or 0)) >= 4 then
                        ws.windDeg = deg
                        ws.windSpd = spd
                        local dirIdx = (math.floor((deg + 22.5) / 45) % 8) + 1
                        Intel.Notify("WindShift", "NotifyWind", "Cambio de Viento",
                            string.format("%s (%d deg) | %.1f u/s", INTEL_COMPASS[dirIdx] or "N", math.floor(deg), spd), 3.2, 15)
                    end
                end
            end
        end
        if sw.Biomes and type(sw.Biomes.getDominant) == "function" then
            local okB, b = pcall(sw.Biomes.getDominant, px, pz)
            if okB and b ~= nil then
                local bName = Intel.FmtBiomeName(b)
                geo.biome = bName
                if ws.biome == nil then
                    ws.biome = bName
                elseif ws.biome ~= bName then
                    local prev = ws.biome
                    ws.biome = bName
                    Intel.Notify("Biome", "NotifyBiome", "Cambio de Bioma",
                        string.format("%s -> %s", prev, bName), 3.2, 10)
                end
            end
        end
    end

    -- 1H. SeaFalls Rim safety
    if Config.IntelSeaFalls then
        local sf = Intel.GetSeaFalls()
        local zone = "Safe"
        local pullSpd = 0
        if sf then
            local okOut, isOut = pcall(sf.isOutside, pos)
            local okOv, isOv = pcall(sf.isOver, px, pz)
            local okP, isPull = pcall(sf.isPulled, px, pz)
            if okOut and isOut then zone = "Outside"
            elseif okOv and isOv then zone = "Over"
            elseif okP and isPull then zone = "Pulled" end
            if geo.toRim and type(sf.pullBy) == "function" then
                local okPb, ps = pcall(sf.pullBy, geo.toRim)
                if okPb and type(ps) == "number" then pullSpd = ps end
            end
        end
        geo.fallsZone = zone
        local prevZ = st.FallsState.zone
        if prevZ ~= zone then
            st.FallsState.zone = zone
            if zone ~= "Safe" and not silentInit then
                local rimTxt = geo.toRim and tostring(math.floor(geo.toRim)) or "?"
                local title = (zone == "Pulled") and "PELIGRO: Borde SeaFalls" or "CRITICO: Cayendo en SeaFalls!"
                Intel.Notify("SeaFalls:" .. zone, "NotifySeaFalls", title,
                    string.format("Borde a %s | Arrastre: %.1f u/s", geo.toRim and Intel.FmtMeters(geo.toRim) or "?", pullSpd), 5.5, 4)
            end
        end
    end

    -- 2G. SeaBosses (KingGravelhead up to 9,000+ st)
    local bossCount = 0
    local bossSummary = "Ninguno"
    if Config.IntelSeaBosses then
        local sbMod = Combat.GetSeaBossesMod()
        if sbMod and type(sbMod.getBodies) == "function" then
            local okB, bodies = pcall(sbMod.getBodies)
            if okB and type(bodies) == "table" then
                local aliveIds = {}
                local closestD, closestTxt = math.huge, nil
                for _, body in ipairs(bodies) do
                    bossCount = bossCount + 1
                    local id = tostring(body.id or body.seed or bossCount)
                    aliveIds[id] = true
                    local headPos = nil
                    if type(sbMod.headAt) == "function" then
                        local okH, hp = pcall(sbMod.headAt, body, now)
                        if okH and typeof(hp) == "Vector3" then headPos = hp end
                    end
                    local distTxt = headPos and Intel.FmtDist(pos, headPos.X, headPos.Z) or "?"
                    local dNum = headPos and (Vector3.new(headPos.X - px, 0, headPos.Z - pz).Magnitude) or math.huge
                    if dNum < closestD then
                        closestD = dNum
                        closestTxt = string.format("%s [%s] %s", tostring(body.kind or "Boss"), tostring(body.mode or "?"), distTxt)
                    end
                    local prev = st.BossSeen[id]
                    if not prev then
                        st.BossSeen[id] = { mode = body.mode, kind = body.kind }
                        if not silentInit then
                            Intel.Notify("SeaBoss:" .. id, "NotifySeaBosses",
                                "SeaBoss: " .. tostring(body.kind or "Boss"),
                                string.format("%s | Modo: %s | Esc:%.1f", distTxt, tostring(body.mode or "?"), tonumber(body.scale) or 1), 6.0, 3)
                        end
                    elseif prev.mode ~= body.mode then
                        local oldMode = prev.mode
                        prev.mode = body.mode
                        if not silentInit then
                            Intel.Notify("SeaBossMode:" .. id .. ":" .. tostring(body.mode), "NotifySeaBossMode",
                                tostring(body.kind or "Boss") .. " Modo",
                                string.format("%s -> %s | %s", tostring(oldMode), tostring(body.mode), distTxt), 4.0, 5)
                        end
                    end
                end
                for id in pairs(st.BossSeen) do
                    if not aliveIds[id] then st.BossSeen[id] = nil end
                end
                if closestTxt then bossSummary = closestTxt end
            end
        end
    end

    -- Build live Spawn snapshot counts
    local sp = {
        impIsles = 0,
        impTerror = 0,
        impBeast = 0,
        impShark = 0,
        impWreck = 0,
        impOther = 0,
        masses = 0,
        massesSinking = 0,
        rifts = 0,
        pools = 0,
        sinks = 0,
        locDungeon = 0,
        locSpecial = 0,
        bosses = bossCount,
        bossSummary = bossSummary,
        nearestRare = "Ninguno",
    }
    local rareBestDist, rareBestTxt = math.huge, nil

    local impFolder = ReplicatedStorage:FindFirstChild("SeaImposters")
    if impFolder and Config.IntelImposters then
        for _, ch in ipairs(impFolder:GetChildren()) do
            local sheet, ipos = Intel.GetImposterWorldPos(ch)
            local meta = sheet and INTEL_IMPOSTER_INFO[sheet]
            if meta then
                if meta.group == "Shark" then sp.impShark = sp.impShark + 1
                elseif meta.group == "Terrorshark" then sp.impTerror = sp.impTerror + 1
                elseif meta.group == "SeaBeast" then sp.impBeast = sp.impBeast + 1
                elseif meta.group == "Wreck" then sp.impWreck = sp.impWreck + 1
                else sp.impIsles = sp.impIsles + 1 end
                if ipos and meta.group ~= "Shark" and meta.group ~= "Wreck" then
                    local dir, d = Intel.Bearing(pos, ipos.X, ipos.Z)
                    if d < rareBestDist then
                        rareBestDist = d
                        rareBestTxt = string.format("%s (%s %s)", meta.label, Intel.FmtMeters(d), dir)
                    end
                end
            elseif sheet then
                sp.impOther = sp.impOther + 1
            end
        end
    end

    local massFolder = ReplicatedStorage:FindFirstChild("SeaIslandMasses")
    if massFolder and Config.IntelIslandMasses then
        local _, _, startAttr = Intel.GetSinkTuning()
        for _, ch in ipairs(massFolder:GetChildren()) do
            local fr = ch:GetAttribute("Frame")
            if typeof(fr) == "CFrame" then
                sp.masses = sp.masses + 1
                if type(ch:GetAttribute(startAttr)) == "number" then
                    sp.massesSinking = sp.massesSinking + 1
                end
                local nm = ch:GetAttribute("IslandName")
                local rk = ch:GetAttribute("RiftKind")
                local dir, d = Intel.Bearing(pos, fr.Position.X, fr.Position.Z)
                local w = tonumber(ch:GetAttribute("Width")) or 0
                local ed = math.max(d - w * 0.5, 0)
                if ed < rareBestDist then
                    rareBestDist = ed
                    local tag = (type(rk) == "string") and (" [" .. rk .. "]") or ""
                    rareBestTxt = string.format("LAIR %s%s (%s %s)", tostring(nm or ch:GetAttribute("Key") or "?"), tag, Intel.FmtMeters(ed), dir)
                end
            end
        end
    end

    local wo = workspace:FindFirstChild("_WorldOrigin")
    local locs = wo and wo:FindFirstChild("Locations")
    if locs and Config.IntelLocations then
        for _, ch in ipairs(locs:GetChildren()) do
            local cat = Intel.ClassifyLocation(ch)
            if cat == "Dungeon" then
                sp.locDungeon = sp.locDungeon + 1
                local p = ch.Position
                local dir, d = Intel.Bearing(pos, p.X, p.Z)
                if d < rareBestDist then
                    rareBestDist = d
                    rareBestTxt = string.format("Dungeon %s (%s %s)", ch.Name, Intel.FmtMeters(d), dir)
                end
            elseif cat == "Special" then
                sp.locSpecial = sp.locSpecial + 1
            end
        end
    end

    if Config.IntelDungeonRift then
        local list = CollectionService:GetTagged("DungeonRift")
        sp.rifts = #list
        for _, r in ipairs(list) do
            local rp = Util.GetModelPivotPos(r)
            if rp then
                local dir, d = Intel.Bearing(pos, rp.X, rp.Z)
                if d < rareBestDist then
                    rareBestDist = d
                    rareBestTxt = string.format("Rift %s (%s %s)", tostring(r:GetAttribute("RiftKind") or "?"), Intel.FmtMeters(d), dir)
                end
            end
        end
    end
    if Config.IntelDemonicPool then
        sp.pools = #CollectionService:GetTagged("DemonicPool")
    end
    if Config.IntelSinkingTag then
        local _, _, _, _, sinkTag = Intel.GetSinkTuning()
        sp.sinks = #CollectionService:GetTagged(sinkTag)
    end
    if rareBestTxt then sp.nearestRare = rareBestTxt end

    st.GeoSnapshot = geo
    st.SpawnSnapshot = sp

    -- Single clean summary toast on startup if rare targets already exist
    if silentInit then
        st.StartedOnce = true
        local bits = {}
        if sp.masses > 0 then table.insert(bits, sp.masses .. " Lair") end
        if sp.rifts > 0 then table.insert(bits, sp.rifts .. " Rift") end
        if sp.impIsles > 0 then table.insert(bits, sp.impIsles .. " IslaEsp") end
        if sp.impTerror > 0 then table.insert(bits, sp.impTerror .. " Terror") end
        if sp.impBeast > 0 then table.insert(bits, sp.impBeast .. " SB") end
        if sp.bosses > 0 then table.insert(bits, sp.bosses .. " SeaBoss") end
        if sp.locDungeon > 0 then table.insert(bits, sp.locDungeon .. " LocDng") end
        if #bits > 0 then
            Intel.Notify("InitSummary", nil, "Intel Sea Events Activo", table.concat(bits, " | ") .. "\n" .. sp.nearestRare, 5.0, 2)
        end
    end

    local alertTxt = "Sin alertas."
    if #st.RecentAlerts > 0 then
        local recent = {}
        for i = 1, math.min(4, #st.RecentAlerts) do
            table.insert(recent, st.RecentAlerts[i])
        end
        alertTxt = table.concat(recent, "\n")
    end
    Util.SetPara(UI.ParaIntelAlerts, "Alertas", alertTxt)
end

function Intel.ShowFogSummaryNotify()
    local pos = Intel.GetPlayerPos()
    local banks = Intel.GetFogBanks()
    if #banks == 0 then
        Util.Notify("Bancos de Niebla", "SeaMap/FogPlaces aun no esta listo.", 3.5)
        return
    end
    local wildList = Intel.GetWildSitesList()
    local ranked = {}
    for i, b in ipairs(banks) do
        local outD = Intel.BankDistance(b, pos.X, pos.Z)
        local dir = Intel.Bearing(pos, b.x or 0, b.z or 0)
        local hidden = 0
        for _, w in ipairs(wildList) do
            if w.sight ~= nil and type(w.x) == "number" and type(w.z) == "number" then
                if Intel.BankDistance(b, w.x, w.z) <= (tonumber(w.reach) or 350) then
                    hidden = hidden + 1
                end
            end
        end
        table.insert(ranked, { idx = i, d = outD, dir = dir, hidden = hidden })
    end
    table.sort(ranked, function(a, b) return a.d < b.d end)
    local lines = {}
    for i = 1, math.min(3, #ranked) do
        local r = ranked[i]
        table.insert(lines, string.format("#%d: %s", r.idx, r.d <= 0 and "DENTRO" or ("a " .. Intel.FmtMeters(r.d) .. " al " .. r.dir .. (r.hidden > 0 and (" [Oculta:" .. r.hidden .. "]") or ""))))
    end
    Util.Notify("Niebla (" .. tostring(#banks) .. " bancos)", table.concat(lines, "\n"), 6.0)
end

function Intel.ShowSpawnsSummaryNotify()
    local sp = State.Intel.SpawnSnapshot or {}
    local evParts = {}
    if (sp.masses or 0) > 0 then table.insert(evParts, "Lair:" .. sp.masses) end
    if (sp.rifts or 0) > 0 then table.insert(evParts, "Rift:" .. sp.rifts) end
    if (sp.pools or 0) > 0 then table.insert(evParts, "Pool:" .. sp.pools) end
    if (sp.impTerror or 0) > 0 then table.insert(evParts, "Terror:" .. sp.impTerror) end
    if (sp.impBeast or 0) > 0 then table.insert(evParts, "SB:" .. sp.impBeast) end
    if (sp.impIsles or 0) > 0 then table.insert(evParts, "Isla:" .. sp.impIsles) end
    if (sp.bosses or 0) > 0 then table.insert(evParts, "Boss:" .. sp.bosses) end
    if (sp.locDungeon or 0) > 0 then table.insert(evParts, "Dng:" .. sp.locDungeon) end
    local msg = (#evParts > 0 and table.concat(evParts, " | ") or "Ninguno activo") .. "\nCercano: " .. tostring(sp.nearestRare or "Ninguno")
    Util.Notify("Resumen Spawns", msg, 6.0)
end

function Intel.ShowGeoSummaryNotify()
    local g = State.Intel.GeoSnapshot or {}
    local es = State.Intel.ExploreState
    local lv = g.dangerLv or 0
    local msg = string.format(
        "Peligro: Lv%d %s (%d%%)\nMar abierto: %s (%s)\nSig: %s\n%s",
        lv, INTEL_DANGER_ES[lv] or tostring(g.dangerName or "Ninguno"), g.ringShare or 0,
        g.exploring and "Si" or "No", Intel.FmtClock(es.totalSec),
        g.borderDist and ("a " .. Intel.FmtMeters(g.borderDist) .. " al " .. tostring(g.borderDir)) or "Maximo",
        tostring(g.hazardsEs or "Sin peligros")
    )
    Util.Notify("Resumen Geografia", msg, 6.0)
end

-- ==============================================================================
-- WALK ON WATER (Dynamic SeaWaves Pad)
-- ==============================================================================
local function UpdateWaterPad()
    local needPad = Config.WalkOnWater and not Boat.GetDrivenBoat()
    local _, hrp = Util.GetCharacter()
    if needPad and hrp then
        if not State.WaterPad or not State.WaterPad.Parent then
            local p = Instance.new("Part")
            p.Name = "Polar_SeaWalkPad"
            p.Size = Vector3.new(26, 2, 26)
            p.Anchored = true
            p.CanCollide = true
            p.Transparency = 1
            p.Parent = workspace
            State.WaterPad = p
        end
        local wy = Util.GetWaterHeight(hrp.Position.X, hrp.Position.Z)
        State.WaterPad.CFrame = CFrame.new(hrp.Position.X, wy - 0.8, hrp.Position.Z)
    elseif State.WaterPad then
        pcall(function() State.WaterPad:Destroy() end)
        State.WaterPad = nil
    end
end

-- ==============================================================================
-- CLEANUP HANDLER
-- ==============================================================================
local function FullStopAll()
    Config.AutoSail = false
    Config.AutoReboard = false
    Config.AutoHuntEvents = false
    Config.AutoTurretCannon = false
    Config.AutoBroadsideVolley = false
    Config.AutoAzureEmbers = false
    Config.AutoPrehistoricDefend = false
    Config.AutoPrehistoricEggs = false
    Config.AutoDigTreasure = false
    Config.AutoChefDrops = false
    Config.AutoRepairBoat = false
    Config.AutoPerfectClick = false
    Config.AutoEatPlatter = false
    Config.AutoFish = false
    Config.AutoSellFish = false
    Config.WalkOnWater = false
    Config.StableBoatCamera = false
    Config.AutoCollectGems = false
    Config.MirageGearESP = false
    Config.IntelEnabled = false

    State.ActiveCombat = false
    State.FastCombatTarget = nil
    State.ActiveIslandTask = false
    Crew.ClearMissingWait()
    State.Crew.YieldingToDriver = false
    Combat.StopDodgeWatchers()
    if Polar.Combat and type(Polar.Combat.ReleaseHover) == "function" then
        pcall(Polar.Combat.ReleaseHover, Polar.Combat)
    end
    if SeaEvents.Leviathan and type(SeaEvents.Leviathan.Stop) == "function" then
        pcall(SeaEvents.Leviathan.Stop)
    end
    -- Config.AutoSail=false alone does not release the helm's last throttle/steer.
    if Boat and type(Boat.StopDrivingNow) == "function" then
        pcall(Boat.StopDrivingNow)
    end
    Intel.StopAll()
    Support.RestorePerfectClickAssist()
    Support.RestoreRepairM1UpHook()
    Support.StopRepair(true)
    Boat.RestoreInputHook()
    Boat.RestoreStableCamera()
    table.clear(State.GemDrops)
    Hazards.Nav.Reset()
    Util.CancelMovement()
    Islands.UpdateMirageESP()
    if State.WaterPad then
        pcall(function() State.WaterPad:Destroy() end)
        State.WaterPad = nil
    end
end

function SeaEvents.StopHuntEvents()
    Config.AutoHuntEvents = false
    State.ActiveCombat = false
    State.FastCombatTarget = nil
    if Combat and type(Combat.StopDodgeWatchers) == "function" then
        pcall(Combat.StopDodgeWatchers)
    end
    Util.CancelMovement()
end

getgenv()._PolarSeaEventsCleanup = function()
    FullStopAll()
    if type(getgenv()._PolarSeaMap3DCleanup) == "function" then
        pcall(getgenv()._PolarSeaMap3DCleanup)
    end
    getgenv().PolarSeaMap3D = nil
    getgenv()._PolarSeaMap3DCleanup = nil
    if Polar then Polar.SeaMap3D = nil end
    for _, conn in ipairs(State.Connections) do
        pcall(function() conn:Disconnect() end)
    end
    table.clear(State.Connections)
    State.SeatWatcherConn = nil
    State.GemWatcherConn = nil
end

-- ==============================================================================
-- BACKGROUND LOOPS (All session-guarded & yielding cleanly)
-- ==============================================================================

-- 1. Walk on water pad updater
task.spawn(function()
    while Util.IsAlive() do
        pcall(UpdateWaterPad)
        task.wait(Config.WalkOnWater and 0.08 or 0.4)
    end
end)

-- 2. Main Sea Events Orchestrator (Combat, Islands, Sailing, Reboard)
task.spawn(function()
    while Util.IsAlive() do
        local ok, err = pcall(function()
            local _, hrp = Util.GetCharacter()
            if not hrp then
                State.ActiveCombat = false
                State.ActiveIslandTask = false
                Boat.UpdateStableCamera()
                task.wait(0.6)
                return
            end

            -- Keep stable sailing camera & passive nearby gem pickup synced (zero movement)
            Boat.UpdateStableCamera()
            if Config.AutoCollectGems then
                GemsTracker.FlushNearby(hrp.Position, false)
            end

            -- A. Special island / loot tasks (highest quick-grab priority)
            local islandBusy = false
            if Islands.StepAzureEmbers() then islandBusy = true end
            if not islandBusy and Islands.StepPrehistoric() then islandBusy = true end
            if not islandBusy and Islands.StepBuriedTreasure() then islandBusy = true end
            if not islandBusy and Islands.StepChefDrops() then islandBusy = true end
            State.ActiveIslandTask = islandBusy
            if islandBusy then
                if State.ActiveRepair then
                    Support.StopRepair(true)
                end
                Boat.SetBoost(false)
                return
            end

            -- B. Sea Event Combat now runs on its own fast dedicated loop (#2.2 at 0.04s!)
            if State.ActiveCombat then
                State.SailThrottle = 0
                State.SailSteer = 0
                Boat.SetBoost(false)
                return
            end

            -- B2. Shipwright Repair now runs on its own dedicated loop (#2.5); just pause sail while active
            if State.ActiveRepair and Config.RepairPauseSail then
                State.SailThrottle = 0
                State.SailSteer = 0
                Boat.SetBoost(false)
                return
            end

            -- B3. Stop Auto Sail if an enabled rare island / Lair is detected
            if Config.AutoSail and Config.StopOnIsland and Islands.CheckAutoSailStop() then
                return
            end

            -- C. Auto Reboard / Auto Buy selected boat / Crew & Co-Driver awareness
            local driven = Boat.GetDrivenBoat()
            local activeBoat = driven or Boat.GetActiveTargetBoat()
            if Config.CrewEnabled then
                Crew.Update(activeBoat)
            end
            if not driven and not State.ActiveRepair and Config.AutoCollectGems then
                if GemsTracker.StepSweep(420) then
                    return
                end
            end
            local yieldingToCompanion = false
            if not driven and not State.ActiveRepair and (Config.AutoReboard or Config.AutoSail) then
                local targetBoat = Boat.FindOwnBoat()
                local allowAutoBuy = (Config.BoatTargetMode ~= "Seleccionado")
                if not targetBoat and Config.AutoSail and allowAutoBuy and not State.BuyingBoat and (os.clock() - (State.LastAutoBuyTick or 0)) >= 8 then
                    local resolvedBoat = Boat.ResolveBoatName(Config.SelectedBoat)
                    if not State.AutoBuyBlockedBoats[resolvedBoat] then
                        State.LastAutoBuyTick = os.clock()
                        Boat.BuyBoat(Config.SelectedBoat, { fromAutoSail = true })
                        targetBoat = Boat.FindOwnBoat()
                    end
                end
                if targetBoat then
                    if Crew.ShouldYieldToDriver(targetBoat) then
                        yieldingToCompanion = true
                        if Config.AutoSitPassengerWhenDriven then
                            local needStand = (Config.PassengerRideMode == "De Pie (Barcos Grandes)") and Boat.IsLargeBoat(targetBoat)
                            local alreadyOk = needStand and Boat.IsStandingOnDeck(targetBoat)
                                or (not needStand and (Boat.GetAnySeatedBoat() == targetBoat or Boat.IsStandingOnDeck(targetBoat)))
                            if not alreadyOk then
                                Boat.BoardAsCompanion(targetBoat)
                            end
                        end
                    else
                        Boat.SitOnHelm(targetBoat)
                        driven = Boat.GetDrivenBoat()
                    end
                end
            elseif not driven and activeBoat and Crew.ShouldYieldToDriver(activeBoat) then
                yieldingToCompanion = true
            end

            -- D. Auto Sail (Smart DWA Arc Navigation + Hull Sweep + Gap + Sentinel Flight + Crew Wait & Active Brake)
            local waitingCrew = false
            if Config.CrewEnabled and driven then
                waitingCrew = Crew.EvaluateMissingCrew(driven)
            end
            if Config.AutoSail and driven and not State.ActiveRepair and not yieldingToCompanion and not waitingCrew then
                State.Crew.Braking = false
                Boat.InstallInputHook()
                local root = Boat.GetHelm(driven) or driven.PrimaryPart
                if root then
                    local hx, hz = Hazards.DesiredHeadingVector(root.Position)
                    local tel = Boat.GetSailingTelemetry()
                    local plan = Hazards.Nav.Plan(driven, root, hx, hz, tel)

                    State.SailThrottle = plan.throttle
                    State.SailSteer = plan.steer

                    -- Legacy non-ServerSim VehicleSeat fallback
                    local bu = Boat.GetBoatUtil()
                    local isServerBoat = bu and type(bu.isServerBoat) == "function" and bu.isServerBoat(driven)
                    if not isServerBoat and root:IsA("VehicleSeat") then
                        pcall(function()
                            root.ThrottleFloat = plan.throttle
                            root.SteerFloat = plan.steer
                        end)
                    end

                    -- Smart Boost (Sentinel climb-over + Anti-Glide + wall suppression)
                    Boat.UpdateAutoBoost(Config.AutoBoost, plan)
                end
            elseif Config.AutoSail and driven and waitingCrew and not State.ActiveRepair and not yieldingToCompanion then
                -- Companion fell/jumped off while sailing: actively reverse-brake to stop near them (~3x faster than neutral coasting)
                Boat.InstallInputHook()
                Boat.SetBoost(false)
                local root = Boat.GetHelm(driven) or driven.PrimaryPart
                local tel = Boat.GetSailingTelemetry()
                local fwdSpeed = tonumber(tel.signedSpeed)
                if (not fwdSpeed or fwdSpeed == 0) and root then
                    local okV, vel = pcall(function() return root.AssemblyLinearVelocity end)
                    if okV and typeof(vel) == "Vector3" then
                        fwdSpeed = vel:Dot(root.CFrame.LookVector)
                    end
                end
                fwdSpeed = fwdSpeed or 0
                local brakeThrottle = (Config.CrewBrakeOnWait and fwdSpeed > 6) and -1 or 0
                State.Crew.Braking = (brakeThrottle < 0)
                State.SailThrottle = brakeThrottle
                State.SailSteer = 0
                State.Nav.StatusText = State.Crew.Braking and "Frenando (Tripulacion)" or "Esperando Tripulacion"

                local bu = Boat.GetBoatUtil()
                local isServerBoat = bu and type(bu.isServerBoat) == "function" and bu.isServerBoat(driven)
                if not isServerBoat and root and root:IsA("VehicleSeat") then
                    pcall(function()
                        root.ThrottleFloat = brakeThrottle
                        root.SteerFloat = 0
                    end)
                end
            else
                State.Crew.Braking = false
                State.SailThrottle = 0
                State.SailSteer = 0
                Boat.SetBoost(false)
                if not Config.AutoSail then
                    if State.InputHooked or State.OriginalSampleAxes then
                        Boat.RestoreInputHook()
                        Hazards.Nav.Reset()
                    elseif driven then
                        local helm = Boat.GetHelm(driven)
                        if helm and helm:IsA("VehicleSeat") and (helm.ThrottleFloat ~= 0 or helm.SteerFloat ~= 0) then
                            pcall(function() helm.ThrottleFloat = 0; helm.SteerFloat = 0 end)
                        end
                    end
                end
            end

            -- E. Support Automation
            Cannons.StepTurret()
            Cannons.StepBroadside()
            Support.StepPlatter()
        end)
        if not ok then
            warn("[Polar SeaEvents] Loop warning: " .. tostring(err))
        end
        task.wait(0.15)
    end
end)

-- 2.2 Dedicated Fast Combat & Dodge loop (0.04s / 25 Hz reaction while fighting or dodging!)
task.spawn(function()
    while Util.IsAlive() do
        local waitSec = 0.18
        local ok, err = pcall(function()
            if not Config.AutoHuntEvents or State.ActiveIslandTask then
                if State.ActiveCombat then
                    State.ActiveCombat = false
                    Util.CancelMovement()
                end
                return
            end
            local _, hrp = Util.GetCharacter()
            if not hrp then
                State.ActiveCombat = false
                return
            end
            Combat.StartDodgeWatchers()
            local targets = Combat.FindAllTargets(Config.EventRange)
            local target = targets[1]
            if target then
                waitSec = 0.04
                if State.ActiveRepair then
                    Support.StopRepair(true)
                end
                if not State.ActiveCombat then
                    State.ActiveCombat = true
                    State.SailThrottle = 0
                    State.SailSteer = 0
                    Boat.SetBoost(false)
                    Crew.CapturePreCombatSnapshot(Boat.GetActiveTargetBoat())
                    if Boat.GetDrivenBoat() or Boat.GetAnySeatedBoat() then
                        Boat.Dismount()
                    end
                end
                Combat.AttackTarget(target)
            elseif State.ActiveCombat then
                State.ActiveCombat = false
                State.FastCombatTarget = nil
                State.CombatDodge.LockedModel = nil
                State.CombatDodge.Retreating = false
                State.CombatDodge.TerrorNearbyAt = 0
                Util.CancelMovement()
                if Config.AutoCollectGems then
                    GemsTracker.PostCombatCollect()
                end
                if Config.ReturnToBoat or Config.AutoReboard then
                    local returnBoat = Boat.FindOwnBoat()
                    if returnBoat then
                        Crew.Update(returnBoat)
                        if Crew.ShouldYieldToDriver(returnBoat) then
                            if Config.AutoSitPassengerWhenDriven then
                                local needStand = (Config.PassengerRideMode == "De Pie (Barcos Grandes)") and Boat.IsLargeBoat(returnBoat)
                                local alreadyOk = needStand and Boat.IsStandingOnDeck(returnBoat)
                                    or (not needStand and (Boat.GetAnySeatedBoat() == returnBoat or Boat.IsStandingOnDeck(returnBoat)))
                                if not alreadyOk then
                                    Boat.BoardAsCompanion(returnBoat)
                                end
                            end
                        else
                            Boat.SitOnHelm(returnBoat)
                        end
                    end
                end
            elseif os.clock() < (State.CombatDodge.ActiveUntil or 0) then
                waitSec = 0.04
            end
        end)
        if not ok then
            warn("[Polar SeaEvents] Combat loop warning: " .. tostring(err))
        end
        task.wait(waitSec)
    end
end)

-- 2.2 Frame-rate combat strike pulse while in Sea Events combat range (keeps radar/dodge decoupled at 25Hz)
table.insert(State.Connections, RunService.Heartbeat:Connect(function()
    if State.ActiveCombat and State.FastCombatTarget then
        pcall(Combat.PulseFastCombat)
    end
end))

-- 2.5 Dedicated Autonomous Shipwright Repair loop (never starved by Combat/Sail)
task.spawn(function()
    while Util.IsAlive() do
        if (Config.AutoRepairBoat or State.ManualRepair) and not State.ActiveCombat and not State.ActiveIslandTask then
            local ok, err = pcall(Support.StepRepair)
            if not ok then
                warn("[Polar SeaEvents] Repair loop warning: " .. tostring(err))
            end
            task.wait(State.ActiveRepair and 0.08 or 0.25)
        else
            if State.ActiveRepair and (State.ActiveCombat or State.ActiveIslandTask) then
                pcall(Support.StopRepair, true)
            end
            task.wait(0.25)
        end
    end
end)

-- 3. Auto Fishing loop (isolated so waits don't block radar/combat)
task.spawn(function()
    while Util.IsAlive() do
        if Config.AutoFish then
            pcall(Fishing.StepOnce)
            if Config.AutoSellFish and (os.clock() - State.LastFishSell) >= 60 then
                State.LastFishSell = os.clock()
                pcall(Fishing.SellFish, false)
            end
        else
            if Config.AutoSellFish and (os.clock() - State.LastFishSell) >= 60 then
                State.LastFishSell = os.clock()
                pcall(Fishing.SellFish, false)
            end
            task.wait(0.5)
        end
    end
end)

-- 4. Sea Radar & ESP Updater (1s cadence, zero server spam)
task.spawn(function()
    while Util.IsAlive() do
        pcall(function()
            Islands.UpdateMirageESP()
            local _, hrp = Util.GetCharacter()
            local pos = hrp and hrp.Position or Vector3.zero
            if Config.IntelEnabled then
                pcall(Intel.Tick, pos)
            end
            if not Config.RadarEnabled then return end

        -- Clear human-readable Sea & Intel status card (official game meters: 10 studs = 1m)
        local g = State.Intel.GeoSnapshot or {}
        local es = State.Intel.ExploreState
        local sp = State.Intel.SpawnSnapshot or {}
        local lv = g.dangerLv or 0
        local dEs = INTEL_DANGER_ES[lv] or tostring(g.dangerName or "Ninguno")
        local borderTxt = g.borderDist
            and string.format("Sig. Lv%d: %s al %s", g.borderLevel or (lv + 1), Intel.FmtMeters(g.borderDist), g.borderDir or "-")
            or "Nivel maximo"
        local expTxt = g.exploring and ("Si (" .. Intel.FmtClock(es.runSec) .. ")") or "No (en costa)"
        local shoreTxt = (type(g.toShore) == "number" and g.toShore > 0)
            and ("Costa: " .. Intel.FmtMeters(g.toShore))
            or "En costa"
        local rimTxt = (type(g.toRim) == "number")
            and ("Borde: " .. Intel.FmtMeters(g.toRim))
            or "Borde: ?"
        local windTxt = ((g.windSpd or 0) < 0.5)
            and "Calma"
            or string.format("%.1f al %s", g.windSpd or 0, INTEL_COMPASS[(math.floor(((g.windDeg or 0) + 22.5) / 45) % 8) + 1] or "Norte")
        local hazTxt = g.hazardsEs or "Sin peligros"
        if g.fallsZone and g.fallsZone ~= "Safe" then
            hazTxt = (g.fallsZone == "Pulled") and "ALERTA: Arrastre borde" or "CRITICO: Cayendo!"
        end
        Util.SetPara(
            UI.ParaDanger,
            "Mar y Peligro",
            string.format(
                "Peligro: Lv%d %s (%d%%)\n%s\nMar abierto: %s\n%s | %s\nViento: %s | %s",
                lv, dEs, g.ringShare or 0, borderTxt,
                expTxt, shoreTxt, rimTxt, windTxt, hazTxt
            )
        )

        -- Clear Fog & Instant Spawns card (only shows active events!)
        local fogTxt = "Sin datos"
        if g.fogInsideIdx then
            fogTxt = string.format("Dentro banco #%d (Ocultas: %d)", g.fogInsideIdx, g.fogInsideHidden or 0)
        elseif g.fogNearestIdx then
            fogTxt = string.format("#%d a %s al %s", g.fogNearestIdx, Intel.FmtMeters(g.fogNearestDist or 0), g.fogNearestDir or "-")
        end
        local evParts = {}
        if (sp.masses or 0) > 0 then table.insert(evParts, "Lair:" .. sp.masses) end
        if (sp.rifts or 0) > 0 then table.insert(evParts, "Rift:" .. sp.rifts) end
        if (sp.pools or 0) > 0 then table.insert(evParts, "Pool:" .. sp.pools) end
        if (sp.locDungeon or 0) > 0 then table.insert(evParts, "Dungeon:" .. sp.locDungeon) end
        if (sp.impTerror or 0) > 0 then table.insert(evParts, "Terror:" .. sp.impTerror) end
        if (sp.impBeast or 0) > 0 then table.insert(evParts, "SeaBeast:" .. sp.impBeast) end
        if (sp.impIsles or 0) > 0 then table.insert(evParts, "IslaEsp:" .. sp.impIsles) end
        if (sp.bosses or 0) > 0 then table.insert(evParts, "SeaBoss:" .. sp.bosses) end
        local evLine = (#evParts > 0) and table.concat(evParts, " | ") or "Ninguno activo"
        local wildTxt = ((g.wildTotal or 0) > 0)
            and string.format("%d (%d ocultas)", g.wildTotal, g.wildHidden or 0)
            or "0"
        Util.SetPara(
            UI.ParaIslands,
            "Niebla y Spawns",
            string.format(
                "Niebla: %s\nIslas salvajes: %s\nEventos: %s\nCercano: %s",
                fogTxt, wildTxt, evLine, tostring(sp.nearestRare or "Ninguno")
            )
        )

            -- Compact Boat & Moon card
            local phase = Lighting:GetAttribute("MoonPhase")
            local isBlue = Lighting:GetAttribute("IsBlueMoon") == true
            local miragePos = Util.GetIslandPosition("MysticIsland", "Mirage")
            local kitPos = Util.GetIslandPosition("KitsuneIsland", "Kitsune")
            local prePos = Util.GetIslandPosition("PrehistoricIsland", "Prehistoric")
            local frzPos = Util.GetIslandPosition("Frozen Dimension", "Frozen")
            local activeTags = {}
            if miragePos then table.insert(activeTags, "Mir") end
            if kitPos then table.insert(activeTags, "Kit") end
            if prePos then table.insert(activeTags, "Pre") end
            if frzPos then table.insert(activeTags, "Frz") end
            local islesShort = (#activeTags > 0) and table.concat(activeTags, " ") or "Ninguna"

            local boat = Boat.GetActiveTargetBoat()
            Crew.Update(boat)
            if (os.clock() - (State.LastBoatCatalogScan or 0)) >= 3.0 then
                local cat = Boat.ScanAllBoats()
                if UI.MapBoatsDropdown and type(UI.MapBoatsDropdown.SetValues) == "function" then
                    local optsList = {}
                    for _, e in ipairs(cat) do table.insert(optsList, e.label) end
                    if #optsList == 0 then optsList = { "Sin barcos en mapa" } end
                    local sig = table.concat(optsList, "\n")
                    if sig ~= State.LastMapBoatsDropdownSig then
                        State.LastMapBoatsDropdownSig = sig
                        pcall(UI.MapBoatsDropdown.SetValues, UI.MapBoatsDropdown, optsList)
                    end
                end
                if UI.CrewPlayersDropdown and type(UI.CrewPlayersDropdown.SetValues) == "function" then
                    local pOpts = Crew.BuildPlayerOptions()
                    local pSig = table.concat(pOpts, "\n")
                    if pSig ~= State.Crew.LastPlayerListSig then
                        State.Crew.LastPlayerListSig = pSig
                        pcall(UI.CrewPlayersDropdown.SetValues, UI.CrewPlayersDropdown, pOpts)
                    end
                end
            end
            if UI.ParaCrew then
                Util.SetPara(UI.ParaCrew, "Tripulacion y Barcos", Crew.FormatStatusCard())
            end
            if boat then
                local hp, maxHp = Support.GetBoatHealthExtended(boat)
                local pct = maxHp > 0 and math.floor((hp / maxHp) * 100) or 0
                local tel = Boat.GetSailingTelemetry()
                local owner = Boat.ResolveBoatOwner(boat)
                local fuelStr = (tel.fuelKind and type(tel.fuel) == "number")
                    and string.format("%d%%", math.floor(tel.fuel * 100 + 0.5))
                    or "N/A"
                State.LastBoatFuelText = fuelStr
                local extra = tel.hasBooster
                    and string.format(" | Lift:%.0f", tel.lift)
                    or ((tel.cruiseBonusPct or 0) > 0 and (" | +" .. tostring(tel.cruiseBonusPct) .. "%") or "")
                local navLine = Config.AutoSail
                    and string.format("\nNav: %s | Libre:%s", tostring(State.Nav.StatusText), Intel.FmtMeters(State.Nav.LastFreeDist or 0))
                    or ""
                Util.SetPara(
                    UI.ParaBoat,
                    "Barco y Luna",
                    string.format(
                        "%s (%d%%) [%s] | Fuel:%s%s\nLuna:%s%s | Islas:%s | %s%s",
                        Boat.GetBoatDisplayName(boat), pct, tostring(owner.ownerName or "Libre"), fuelStr, extra,
                        tostring(phase or "?"), isBlue and " Blue" or "", islesShort, tostring(State.Crew.Status), navLine
                    )
                )
            else
                Util.SetPara(
                    UI.ParaBoat,
                    "Barco y Luna",
                    string.format("Sin barco activo (%s)\nLuna:%s%s | Islas:%s", tostring(Config.BoatTargetMode), tostring(phase or "?"), isBlue and " Blue" or "", islesShort)
                )
            end

            -- Compact Sailing Gems & Perks card (read-only Update 31 Modules.Gems + SailingPerks)
            if UI.ParaPerks then
                Util.SetPara(UI.ParaPerks, "Gemas y Perks", GemsTracker.FormatSummary())
            end

            -- Compact Shipwright Repair Status
            Support.GetShipwrightProfile()
            Support.GetPlankCount()
            local rs = State.RepairStats
            local plankStr = (rs.planks ~= nil) and (tostring(rs.planks) .. "/99") or "?"
            local lvStr = (rs.level ~= nil) and tostring(rs.level) or "?"
            local pingStr = (type(rs.lastPingMs) == "number") and string.format(" %dms", rs.lastPingMs) or ""
            Util.SetPara(
                UI.ParaRepair,
                "Reparacion",
                string.format(
                    "%s | Lv:%s | Plank:%s\nHP:%s | MG:%s\nP:%d R:%d F:%d | Ult:%s%s",
                    tostring(rs.status), lvStr, plankStr,
                    tostring(rs.hpText), tostring(rs.mgText),
                    rs.perfect, rs.regular, rs.fail, tostring(rs.lastGrade), pingStr
                )
            )
        end)
        task.wait(1.0)
    end
end)

-- ==============================================================================
-- UI CONSTRUCTION (Polar Hub 'Sea Events' Tab)
-- ==============================================================================
local function BuildUI()
    local Window = Polar.Window or getgenv().PolarWindow
    if not Window or type(Window.MakeTab) ~= "function" then
        warn("[Polar SeaEvents] Polar.Window not available; API loaded headless.")
        return
    end

    local Tab = Window:MakeTab({ Title = "Sea Event", LayoutOrder = 35 })
    -- Place Sea Event cleanly at 4th tab (after Home, Stats, Status) even on older PolarUI builds
    pcall(function()
        local ordered = {
            ["Home"] = 10,
            ["Stats"] = 20,
            ["Status"] = 30,
            ["Sea Event"] = 35,
            ["Events"] = 37,
            ["Shop"] = 40,
            ["Quest Farm"] = 50,
            ["Teleport"] = 60,
            ["Combat PvP"] = 70,
            ["Server Hop"] = 80,
            ["Misc"] = 90,
        }
        if type(Window.TabFrames) == "table" then
            for name, data in pairs(Window.TabFrames) do
                if data and data.Btn and ordered[name] then
                    data.Btn.LayoutOrder = ordered[name]
                end
            end
        elseif Tab and Tab.Btn then
            Tab.Btn.LayoutOrder = 35
        end
        if Window.TabScroll then
            Window.TabScroll.CanvasPosition = Vector2.new(0, 0)
            Window.TabScroll.ScrollingDirection = Enum.ScrollingDirection.X
            local layout = Window.TabScroll:FindFirstChildOfClass("UIListLayout")
            if layout then
                Window.TabScroll.CanvasSize = UDim2.new(0, math.max(0, layout.AbsoluteContentSize.X + 14), 0, 0)
            end
        end
    end)
    Polar.TabSeaEvents = Tab
    getgenv().PolarTabSeaEvents = Tab

    local curSeaUI = (Polar.GetSea and Polar.GetSea()) or 3
    local VoyageTab = (type(Tab.AddSubCategory) == "function")
        and Tab:AddSubCategory({
            Title = "SEA VOYAGE",
            Desc = "Radar, sailing, crew, combat & repair",
        })
        or Tab

    -- ================= VOYAGE: RADAR & INTEL =================
    local SecRadar = VoyageTab:AddSection("Radar e Intel")
    UI.ParaDanger = SecRadar:AddParagraph({ Title = "Mar y Peligro", Text = "Escaneando..." })
    UI.ParaIslands = SecRadar:AddParagraph({ Title = "Niebla y Spawns", Text = "Escaneando..." })
    UI.ParaBoat = SecRadar:AddParagraph({ Title = "Barco y Luna", Text = "Escaneando..." })
    UI.ParaPerks = SecRadar:AddParagraph({ Title = "Gemas y Perks", Text = "Gemas: 0 | Perks: Ninguno" })
    UI.ParaIntelAlerts = SecRadar:AddParagraph({ Title = "Alertas", Text = "Sin alertas." })

    SecRadar:AddToggle({
        Name = "Radar e Intel Activo",
        Default = Config.IntelEnabled,
        Callback = function(v)
            Config.RadarEnabled = v
            Config.IntelEnabled = v
            if v then Intel.SyncWatchers(false) else Intel.StopAll() end
        end,
    })
    SecRadar:AddToggle({
        Name = "Notificaciones Intel",
        Default = Config.IntelNotifyMaster,
        Callback = function(v) Config.IntelNotifyMaster = v end,
    })

    local geoDetMap = {
        ["Danger / Anillos"] = "IntelDanger",
        ["Exploracion / Calm"] = "IntelExploring",
        ["Niebla (12)"] = "IntelFogBanks",
        ["WildSites"] = "IntelWildSites",
        ["Peligros"] = "IntelHazards",
        ["Clima / Bioma"] = "IntelWeather",
        ["SeaFalls"] = "IntelSeaFalls",
    }
    local geoDetOpts = { "Danger / Anillos", "Exploracion / Calm", "Niebla (12)", "WildSites", "Peligros", "Clima / Bioma", "SeaFalls" }
    local geoDetDef = {}
    for lbl, cfgK in pairs(geoDetMap) do geoDetDef[lbl] = Config[cfgK] == true end
    SecRadar:AddDropdown({
        Name = "Detectores Geo",
        Multi = true,
        Options = geoDetOpts,
        Default = geoDetDef,
        Callback = function(sel)
            for lbl, cfgK in pairs(geoDetMap) do Config[cfgK] = sel[lbl] == true end
            Intel.SyncWatchers(false)
        end,
    })

    local geoNotifMap = {
        ["Nivel Danger"] = "NotifyDangerLevel",
        ["Borde Anillo"] = "NotifyDangerBorder",
        ["Exploracion"] = "NotifyExploring",
        ["Zona Calma"] = "NotifyCalmZone",
        ["Niebla Entrar"] = "NotifyFogEnter",
        ["Niebla Cerca"] = "NotifyFogNear",
        ["Wild Nueva"] = "NotifyWildSpawn",
        ["Wild en Niebla"] = "NotifyWildHiddenInFog",
        ["Wild Cerca"] = "NotifyWildNear",
        ["Storms"] = "NotifyStorms",
        ["Vortices"] = "NotifyVortices",
        ["Twisters"] = "NotifyTwisters",
        ["Rogue Waves"] = "NotifyRogueWaves",
        ["Blizzards"] = "NotifyBlizzards",
        ["Intensidad"] = "NotifyIntensity",
        ["Viento"] = "NotifyWind",
        ["Bioma"] = "NotifyBiome",
        ["SeaFalls"] = "NotifySeaFalls",
    }
    local geoNotifOpts = {
        "Nivel Danger", "Borde Anillo", "Exploracion", "Zona Calma",
        "Niebla Entrar", "Niebla Cerca", "Wild Nueva", "Wild en Niebla", "Wild Cerca",
        "Storms", "Vortices", "Twisters", "Rogue Waves", "Blizzards",
        "Intensidad", "Viento", "Bioma", "SeaFalls",
    }
    local geoNotifDef = {}
    for lbl, cfgK in pairs(geoNotifMap) do geoNotifDef[lbl] = Config[cfgK] == true end
    SecRadar:AddDropdown({
        Name = "Alertas Geo",
        Multi = true,
        Options = geoNotifOpts,
        Default = geoNotifDef,
        Callback = function(sel)
            for lbl, cfgK in pairs(geoNotifMap) do Config[cfgK] = sel[lbl] == true end
        end,
    })

    local spDetMap = {
        ["SeaImposters"] = "IntelImposters",
        ["Lairs (Masses)"] = "IntelIslandMasses",
        ["Locations"] = "IntelLocations",
        ["DungeonRift"] = "IntelDungeonRift",
        ["DemonicPool"] = "IntelDemonicPool",
        ["SinkingIsland"] = "IntelSinkingTag",
        ["SeaBoss"] = "IntelSeaBosses",
    }
    local spDetOpts = { "SeaImposters", "Lairs (Masses)", "Locations", "DungeonRift", "DemonicPool", "SinkingIsland", "SeaBoss" }
    local spDetDef = {}
    for lbl, cfgK in pairs(spDetMap) do spDetDef[lbl] = Config[cfgK] == true end
    SecRadar:AddDropdown({
        Name = "Detectores Spawns",
        Multi = true,
        Options = spDetOpts,
        Default = spDetDef,
        Callback = function(sel)
            for lbl, cfgK in pairs(spDetMap) do Config[cfgK] = sel[lbl] == true end
            Intel.SyncWatchers(false)
        end,
    })

    local spNotifMap = {
        ["Shark"] = "NotifyImpShark",
        ["Terrorshark+"] = "NotifyImpTerrorshark",
        ["SeaBeast+"] = "NotifyImpSeaBeast",
        ["WreckHull"] = "NotifyImpWreck",
        ["Mirage"] = "NotifyImpMirage",
        ["Prehistoric"] = "NotifyImpPrehistoric",
        ["Leviathan Gate"] = "NotifyImpLeviathanGate",
        ["Shipwreck"] = "NotifyImpShipwreck",
        ["Treasure"] = "NotifyImpTreasure",
        ["Sheets Nuevos"] = "NotifyImpUnknown",
        ["Lair Spawn"] = "NotifyMassSpawn",
        ["Lair Reveal"] = "NotifyMassReveal",
        ["Lair Lista"] = "NotifyMassStanding",
        ["Lair Hundir"] = "NotifyMassSink",
        ["Loc Dungeon"] = "NotifyLocDungeon",
        ["Loc Especial"] = "NotifyLocSpecial",
        ["Rift Spawn"] = "NotifyDungeonRift",
        ["Rift Estado"] = "NotifyRiftState",
        ["DemonicPool"] = "NotifyDemonicPool",
        ["Tag Sinking"] = "NotifySinkingTag",
        ["SeaBoss"] = "NotifySeaBosses",
        ["Boss Modo"] = "NotifySeaBossMode",
    }
    local spNotifOpts = {
        "Shark", "Terrorshark+", "SeaBeast+", "WreckHull",
        "Mirage", "Prehistoric", "Leviathan Gate", "Shipwreck", "Treasure", "Sheets Nuevos",
        "Lair Spawn", "Lair Reveal", "Lair Lista", "Lair Hundir",
        "Loc Dungeon", "Loc Especial", "Rift Spawn", "Rift Estado",
        "DemonicPool", "Tag Sinking", "SeaBoss", "Boss Modo",
    }
    local spNotifDef = {}
    for lbl, cfgK in pairs(spNotifMap) do spNotifDef[lbl] = Config[cfgK] == true end
    SecRadar:AddDropdown({
        Name = "Alertas Spawns",
        Multi = true,
        Options = spNotifOpts,
        Default = spNotifDef,
        Callback = function(sel)
            for lbl, cfgK in pairs(spNotifMap) do Config[cfgK] = sel[lbl] == true end
        end,
    })

    local radarAction = "Resumen Geo"
    SecRadar:AddDropdown({
        Name = "Accion Radar",
        Options = { "Resumen Geo", "Ver 12 Niebla", "Resumen Spawns", "Re-Escanear" },
        Default = radarAction,
        Callback = function(v) radarAction = v end,
    })
    SecRadar:AddButton({
        Name = "Ejecutar Radar",
        Callback = function()
            if radarAction == "Resumen Geo" then
                Intel.ShowGeoSummaryNotify()
            elseif radarAction == "Ver 12 Niebla" then
                Intel.ShowFogSummaryNotify()
            elseif radarAction == "Resumen Spawns" then
                Intel.ShowSpawnsSummaryNotify()
            else
                Intel.ResetDedupe()
                State.Intel.StartedOnce = true
                Intel.StopAll()
                Intel.SyncWatchers(false)
                Intel.Tick(Intel.GetPlayerPos())
                Util.Notify("Intel Radar", "Cache limpio y escaneado.", 3)
            end
        end,
    })

    -- ================= VOYAGE: BARCO Y PILOTO =================
    local SecBoat = VoyageTab:AddSection("Barco y Piloto")
    SecBoat:AddDropdown({
        Name = "Barco",
        Options = BOAT_OPTIONS,
        Default = BOAT_ID_TO_LABEL[Config.SelectedBoat] or BOAT_OPTIONS[1],
        Callback = function(v)
            Config.SelectedBoat = BOAT_LABEL_TO_ID[v] or v
            State.LastAutoBuyTick = 0
        end,
    })
    local boatAction = "Comprar / Spawnear"
    SecBoat:AddDropdown({
        Name = "Accion Barco",
        Options = { "Comprar / Spawnear", "Abordar", "Cotizar Refit", "Refit (Beli)", "Desbloqueados" },
        Default = boatAction,
        Callback = function(v) boatAction = v end,
    })
    SecBoat:AddButton({
        Name = "Ejecutar Barco",
        Callback = function()
            if boatAction == "Comprar / Spawnear" then
                State.LastAutoBuyTick = os.clock()
                State.AutoBuyBlockedBoats[Boat.ResolveBoatName(Config.SelectedBoat)] = nil
                task.spawn(Boat.BuyBoat, Config.SelectedBoat)
            elseif boatAction == "Abordar" then
                local b = Boat.FindOwnBoat()
                if b then
                    local ok = Boat.SitOnHelm(b)
                    Util.Notify("Sea Event", ok and ("Abordaste " .. b.Name) or ("Acercandote a " .. b.Name), 3)
                else
                    Util.Notify("Sea Event", "Sin barco propio cercano.", 3)
                end
            elseif boatAction == "Cotizar Refit" then
                local cost, bName = Boat.QuoteRefit()
                Util.Notify("Refit", (cost and cost > 0) and (tostring(bName) .. ": $" .. tostring(math.floor(cost))) or State.LastRefitQuote, 4)
            elseif boatAction == "Refit (Beli)" then
                Boat.RefitBoat()
            else
                Boat.CheckUnlockedBoats()
            end
        end,
    })
    local autoSailToggle = SecBoat:AddToggle({
        Name = "Explorar (Auto Sail)",
        Default = Config.AutoSail,
        Callback = function(v)
            Config.AutoSail = (v == true)
            if State._ForgeSavedSeaMode then
                State._ForgeSavedSeaMode.AutoSail = Config.AutoSail
                getgenv()._PolarForgeWantSeaEvents = (State._ForgeSavedSeaMode.AutoSail or State._ForgeSavedSeaMode.AutoHuntEvents or State._ForgeSavedSeaMode.AutoCollectGems) == true
            else
                getgenv()._PolarForgeWantSeaEvents = (Config.AutoSail == true or Config.AutoHuntEvents == true or Config.AutoCollectGems == true)
            end
            if Config.AutoSail then
                State.LastAutoBuyTick = 0
                State.LastIslandStopScan = 0
            else
                if State.BuyingBoat then
                    Util.CancelMovement()
                end
                Boat.RestoreInputHook()
                Hazards.Nav.Reset()
            end
        end,
    })
    State.AutoSailToggle = autoSailToggle
    SecBoat:AddToggle({
        Name = "Parar en Isla",
        Default = Config.StopOnIsland,
        Callback = function(v)
            Config.StopOnIsland = (v == true)
            if Config.StopOnIsland then
                State.LastIslandStopScan = 0
            end
        end,
    })
    local stopIslMap = {
        ["Kitsune"] = "StopOnKitsune",
        ["Prehistoric"] = "StopOnPrehistoric",
        ["Mirage"] = "StopOnMirage",
        ["Lairs"] = "StopOnLair",
    }
    local stopIslDef = {}
    for lbl, cfgK in pairs(stopIslMap) do stopIslDef[lbl] = Config[cfgK] == true end
    SecBoat:AddDropdown({
        Name = "Islas para Parar",
        Multi = true,
        Options = { "Kitsune", "Prehistoric", "Mirage", "Lairs" },
        Default = stopIslDef,
        Callback = function(sel)
            for lbl, cfgK in pairs(stopIslMap) do Config[cfgK] = sel[lbl] == true end
            State.LastIslandStopScan = 0
        end,
    })
    SecBoat:AddToggle({
        Name = "Auto Abordar",
        Default = Config.AutoReboard,
        Callback = function(v) Config.AutoReboard = v end,
    })
    SecBoat:AddDropdown({
        Name = "Rumbo",
        Options = HEADING_MODES,
        Default = Config.HeadingMode,
        Callback = function(v)
            Config.HeadingMode = v
            Hazards.Nav.NotifyConfigChanged("Heading")
        end,
    })
    SecBoat:AddSlider({
        Name = "Danger Objetivo",
        Min = 1, Max = 6, Default = Config.TargetDanger, Step = 1, Decimals = 0,
        Callback = function(v)
            Config.TargetDanger = v
            Hazards.Nav.NotifyConfigChanged("Danger")
        end,
    })
    SecBoat:AddDropdown({
        Name = "Modo Boost",
        Options = BOOST_MODES,
        Default = Config.BoostMode,
        Callback = function(v)
            Config.BoostMode = v
            Hazards.Nav.NotifyConfigChanged("Boost")
        end,
    })
    local boatOptMap = {
        ["Auto Boost"] = "AutoBoost",
        ["Esquivar Peligros"] = "AvoidHazards",
        ["Cruise +20%"] = "CruiseSmoothSteer",
        ["Caminar en Agua"] = "WalkOnWater",
        ["Camara Estable"] = "StableBoatCamera",
    }
    local boatOptDef = {}
    for lbl, cfgK in pairs(boatOptMap) do boatOptDef[lbl] = Config[cfgK] == true end
    SecBoat:AddDropdown({
        Name = "Opciones Barco",
        Multi = true,
        Options = { "Auto Boost", "Esquivar Peligros", "Cruise +20%", "Caminar en Agua", "Camara Estable" },
        Default = boatOptDef,
        Callback = function(sel)
            for lbl, cfgK in pairs(boatOptMap) do Config[cfgK] = sel[lbl] == true end
            if not Config.AutoBoost then Boat.SetBoost(false) end
            Boat.UpdateStableCamera()
            Hazards.Nav.NotifyConfigChanged("AvoidHazards")
        end,
    })
    SecBoat:AddSlider({
        Name = "Max Lift Boost",
        Min = 4, Max = 120, Default = Config.BoostMaxLift, Step = 2, Decimals = 0, Suffix = " st",
        Callback = function(v)
            Config.BoostMaxLift = v
            Hazards.Nav.NotifyConfigChanged("Boost")
        end,
    })
    local navOptMap = {
        ["Rocas y Muros"] = "NavAvoidRocks",
        ["Islas y Costa"] = "NavAvoidIsles",
        ["Olas y Clima"] = "NavAvoidWaves",
        ["SeaFalls (Borde)"] = "NavAvoidFalls",
        ["Otros Barcos (Jug)"] = "NavAvoidShips",
        ["Barcos Enemigos (NPC)"] = "NavAvoidEnemyShips",
        ["Terrorsharks"] = "NavAvoidTerrorshark",
        ["Sea Beasts"] = "NavAvoidSeaBeast",
        ["Sharks / Piranha"] = "NavAvoidSharksPiranhas",
        ["Fish Crew"] = "NavAvoidFishCrew",
        ["KingGravelhead"] = "NavAvoidKingGravelhead",
        ["Leviathan"] = "NavAvoidLeviathan",
        ["Vuelo Sentinel"] = "NavFlightDodge",
        ["Reversa Auto"] = "NavAutoReverse",
        ["Rutas A* 3D"] = "Map3DUseAStar",
        ["Escan Camara 3D"] = "Map3DCamScan",
    }
    local navOptDef = {}
    for lbl, cfgK in pairs(navOptMap) do navOptDef[lbl] = Config[cfgK] == true end
    SecBoat:AddDropdown({
        Name = "Capas Evasion",
        Multi = true,
        Options = {
            "Rocas y Muros", "Islas y Costa", "Olas y Clima", "SeaFalls (Borde)",
            "Otros Barcos (Jug)", "Barcos Enemigos (NPC)", "Terrorsharks", "Sea Beasts",
            "Sharks / Piranha", "Fish Crew", "KingGravelhead", "Leviathan",
            "Vuelo Sentinel", "Reversa Auto", "Rutas A* 3D", "Escan Camara 3D",
        },
        Default = navOptDef,
        Callback = function(sel)
            for lbl, cfgK in pairs(navOptMap) do Config[cfgK] = sel[lbl] == true end
            if not Config.NavFlightDodge then State.Nav.FlightActive = false end
            Hazards.Nav.NotifyConfigChanged("Layers")
        end,
    })
    SecBoat:AddButton({
        Name = "Abrir / Cerrar Mapa 3D",
        Callback = function()
            local m3d = Hazards.Nav.GetMap3D()
            if m3d and type(m3d.Toggle) == "function" then
                m3d.Toggle()
            else
                Util.Notify("Mapa 3D", "No se pudo cargar polar_sea_map3d.lua", 4)
            end
        end,
    })
    SecBoat:AddSlider({
        Name = "Margen Casco",
        Min = 6, Max = 80, Default = Config.NavMargin, Step = 2, Decimals = 0, Suffix = " st",
        Callback = function(v)
            Config.NavMargin = v
            Hazards.Nav.NotifyConfigChanged("Margin")
        end,
    })

    -- ================= VOYAGE: TRIPULACION Y SELECTOR DE BARCOS =================
    local SecCrew = VoyageTab:AddSection("Tripulacion y Barcos")
    UI.ParaCrew = SecCrew:AddParagraph({
        Title = "Tripulacion y Barcos",
        Text = Crew.FormatStatusCard(),
    })
    SecCrew:AddDropdown({
        Name = "Modo Barco Target",
        Options = { "Auto (Mio / Cercano)", "Seleccionado", "Solo Mio" },
        Default = Config.BoatTargetMode,
        Callback = function(v)
            Config.BoatTargetMode = v
            Crew.Update(Boat.GetActiveTargetBoat())
            if UI.ParaCrew then Util.SetPara(UI.ParaCrew, "Tripulacion y Barcos", Crew.FormatStatusCard()) end
        end,
    })
    local initCatalog = Boat.ScanAllBoats()
    local initLabels = {}
    for _, e in ipairs(initCatalog) do table.insert(initLabels, e.label) end
    if #initLabels == 0 then initLabels = { "Sin barcos en mapa" } end
    UI.MapBoatsDropdown = SecCrew:AddDropdown({
        Name = "Barcos en Mapa",
        Options = initLabels,
        Default = initLabels[1],
        Callback = function(lbl)
            local entry = State.BoatCatalogByLabel and State.BoatCatalogByLabel[lbl]
            if entry then
                Config.SelectedBoatRefKey = entry.key
                Config.SelectedBoatDisplay = entry.label
                State.SelectedBoatModel = entry.model
                Config.BoatTargetMode = "Seleccionado"
                Util.Notify("Barco Seleccionado", entry.displayName .. " (" .. tostring(entry.ownerName) .. ")", 3)
                Crew.Update(entry.model)
                if UI.ParaCrew then Util.SetPara(UI.ParaCrew, "Tripulacion y Barcos", Crew.FormatStatusCard()) end
            end
        end,
    })
    SecCrew:AddButton({
        Name = "Actualizar Barcos",
        Callback = function()
            local cat = Boat.ScanAllBoats()
            local optsList = {}
            for _, e in ipairs(cat) do table.insert(optsList, e.label) end
            if #optsList == 0 then optsList = { "Sin barcos en mapa" } end
            if UI.MapBoatsDropdown and type(UI.MapBoatsDropdown.SetValues) == "function" then
                pcall(UI.MapBoatsDropdown.SetValues, UI.MapBoatsDropdown, optsList)
            end
            Util.Notify("Barcos", string.format("%d barco(s) detectados en el mapa.", #cat), 2)
        end,
    })
    SecCrew:AddButton({
        Name = "Abordar Pasajero",
        Callback = function()
            local b = Boat.GetSelectedBoatModel() or Boat.FindOwnBoat()
            if b then
                local ok, why = Boat.BoardAsCompanion(b)
                local disp = Boat.GetBoatDisplayName(b)
                Util.Notify("Tripulacion", ok and ("Abordo en " .. disp .. " (" .. tostring(why) .. ")") or ("No se pudo abordar: " .. tostring(why)), 3)
            else
                Util.Notify("Tripulacion", "No hay barco seleccionado/cercano.", 3)
            end
        end,
    })
    SecCrew:AddButton({
        Name = "De Pie en Cubierta",
        Callback = function()
            local b = Boat.GetSelectedBoatModel() or Boat.GetActiveTargetBoat()
            if not b then
                Util.Notify("Tripulacion", "Sin barco activo.", 3)
                return
            end
            local isLarge, struct = Boat.IsLargeBoat(b)
            if not isLarge then
                Util.Notify("Tripulacion", string.format("%s es %s; de pie solo aplica en barcos grandes.", Boat.GetBoatDisplayName(b), struct and struct.sizeTier or "pequeno"), 4)
                return
            end
            local ok, why = Boat.StandOnDeck(b)
            Util.Notify("Tripulacion", ok and ("De pie confirmado en " .. Boat.GetBoatDisplayName(b)) or ("No se pudo confirmar cubierta: " .. tostring(why)), 3)
        end,
    })
    SecCrew:AddDropdown({
        Name = "Modo Abordaje",
        Options = PASSENGER_RIDE_MODES,
        Default = Config.PassengerRideMode,
        Callback = function(v)
            Config.PassengerRideMode = v
            Crew.Update(Boat.GetActiveTargetBoat())
            if UI.ParaCrew then Util.SetPara(UI.ParaCrew, "Tripulacion y Barcos", Crew.FormatStatusCard()) end
        end,
    })
    SecCrew:AddButton({
        Name = "Escanear Asientos Barco",
        Callback = function()
            local b = Boat.GetSelectedBoatModel() or Boat.GetActiveTargetBoat()
            if not b then
                Util.Notify("Escaner Barco", "Sin barco activo para escanear.", 3)
                return
            end
            local st = Boat.ScanBoatStructure(b, true)
            if st then
                Util.Notify("Escaner Barco", st.summaryText, 6)
            else
                Util.Notify("Escaner Barco", "No se pudo escanear el modelo.", 3)
            end
            Crew.Update(b)
            if UI.ParaCrew then Util.SetPara(UI.ParaCrew, "Tripulacion y Barcos", Crew.FormatStatusCard()) end
        end,
    })
    SecCrew:AddDropdown({
        Name = "Modo Aliado",
        Options = CREW_FILTER_MODES,
        Default = Config.CrewFilterMode,
        Callback = function(v)
            Config.CrewFilterMode = v
            Crew.PruneIneligibleTracking()
            Crew.Update(Boat.GetActiveTargetBoat())
            if UI.ParaCrew then Util.SetPara(UI.ParaCrew, "Tripulacion y Barcos", Crew.FormatStatusCard()) end
            Util.Notify("Modo Aliado", tostring(v), 2)
        end,
    })
    local initPlayerOpts = Crew.BuildPlayerOptions()
    State.Crew.LastPlayerListSig = table.concat(initPlayerOpts, "\n")
    UI.CrewPlayersDropdown = SecCrew:AddDropdown({
        Name = "Jugadores Companeros",
        Multi = true,
        Options = initPlayerOpts,
        Default = {},
        Callback = function(selMap)
            Crew.ApplySelectedPlayerLabels(selMap)
            Crew.Update(Boat.GetActiveTargetBoat())
            if UI.ParaCrew then Util.SetPara(UI.ParaCrew, "Tripulacion y Barcos", Crew.FormatStatusCard()) end
        end,
    })
    SecCrew:AddButton({
        Name = "Actualizar Jugadores",
        Callback = function()
            local pOpts = Crew.BuildPlayerOptions()
            State.Crew.LastPlayerListSig = table.concat(pOpts, "\n")
            if UI.CrewPlayersDropdown and type(UI.CrewPlayersDropdown.SetValues) == "function" then
                pcall(UI.CrewPlayersDropdown.SetValues, UI.CrewPlayersDropdown, pOpts)
            end
            local realCount = (#pOpts == 1 and pOpts[1] == "Sin otros jugadores") and 0 or #pOpts
            Util.Notify("Jugadores", string.format("%d jugador(es) detectados en el servidor.", realCount), 2)
        end,
    })
    SecCrew:AddToggle({
        Name = "Respetar Conductor",
        Default = Config.CrewRespectDriver,
        Callback = function(v) Config.CrewRespectDriver = (v == true) end,
    })
    SecCrew:AddToggle({
        Name = "Permitir Tomar Timon",
        Default = Config.CrewAllowTakeover,
        Callback = function(v)
            Config.CrewAllowTakeover = (v == true)
            if v then Crew.ForceReleaseDriverLock() end
        end,
    })
    SecCrew:AddToggle({
        Name = "Subir de Pasajero",
        Default = Config.AutoSitPassengerWhenDriven,
        Callback = function(v) Config.AutoSitPassengerWhenDriven = (v == true) end,
    })
    SecCrew:AddToggle({
        Name = "Esperar Companeros",
        Default = Config.CrewWaitForMissing,
        Callback = function(v)
            Config.CrewWaitForMissing = (v == true)
            if not v then Crew.ClearMissingWait() end
        end,
    })
    SecCrew:AddToggle({
        Name = "Frenado Rapido al Esperar",
        Default = Config.CrewBrakeOnWait,
        Callback = function(v)
            Config.CrewBrakeOnWait = (v == true)
        end,
    })
    SecCrew:AddSlider({
        Name = "Lock Conductor",
        Min = 1, Max = 20, Default = Config.CrewDriverLockSec, Step = 1, Decimals = 0, Suffix = " s",
        Callback = function(v) Config.CrewDriverLockSec = v end,
    })
    SecCrew:AddSlider({
        Name = "Espera Libera Timon",
        Min = 0, Max = 20, Default = Config.CrewDriverReleaseSec, Step = 1, Decimals = 0, Suffix = " s",
        Callback = function(v) Config.CrewDriverReleaseSec = v end,
    })
    SecCrew:AddSlider({
        Name = "Timeout Companeros",
        Min = 5, Max = 90, Default = Config.CrewWaitTimeoutSec, Step = 5, Decimals = 0, Suffix = " s",
        Callback = function(v) Config.CrewWaitTimeoutSec = v end,
    })
    SecCrew:AddButton({
        Name = "Tomar Timon Ahora",
        Callback = function()
            local b = Boat.GetActiveTargetBoat()
            Crew.ForceReleaseDriverLock(b)
            if b then
                local drv = Boat.GetBoatDriverInfo(b)
                if drv.isOther then
                    Util.Notify("Tripulacion", tostring(drv.name) .. " aun esta en el timon.", 3)
                else
                local ok, why = Boat.SitOnHelm(b)
                Util.Notify("Tripulacion", ok and ("Tomaste el timon (" .. tostring(why) .. ").") or ("No se pudo abordar el timon: " .. tostring(why)), 3)
                end
            else
                Util.Notify("Tripulacion", "Sin barco activo.", 2)
            end
        end,
    })
    SecCrew:AddButton({
        Name = "Continuar Sin Esperar",
        Callback = function()
            Crew.ClearMissingWait()
            Util.Notify("Tripulacion", "Espera cancelada; navegacion libre.", 2)
        end,
    })

    -- ================= VOYAGE: COMBATE MARINO =================
    local SecFarm = VoyageTab:AddSection("Combate Marino")
    State.AutoHuntEventsToggle = SecFarm:AddToggle({
        Name = "Auto Hunt Events",
        Default = Config.AutoHuntEvents,
        Callback = function(v)
            Config.AutoHuntEvents = v == true
            if State._ForgeSavedSeaMode then
                State._ForgeSavedSeaMode.AutoHuntEvents = Config.AutoHuntEvents
                getgenv()._PolarForgeWantSeaEvents = (State._ForgeSavedSeaMode.AutoSail or State._ForgeSavedSeaMode.AutoHuntEvents or State._ForgeSavedSeaMode.AutoCollectGems) == true
            else
                getgenv()._PolarForgeWantSeaEvents = (Config.AutoSail == true or Config.AutoHuntEvents == true or Config.AutoCollectGems == true)
            end
            if not v then State.ActiveCombat = false; Util.CancelMovement() end
            Hazards.Nav.NotifyConfigChanged("HuntSync")
        end,
    })
    local huntMap = {
        ["Sea Beasts"] = "HuntSeaBeast",
        ["Terrorsharks"] = "HuntTerrorshark",
        ["Sharks / Piranha"] = "HuntSharksPiranhas",
        ["Fish Crew"] = "HuntFishCrew",
        ["Barcos Enemigos"] = "HuntEnemyShips",
        ["KingGravelhead"] = "HuntKingGravelhead",
    }
    local huntDef = {}
    for lbl, cfgK in pairs(huntMap) do huntDef[lbl] = Config[cfgK] == true end
    SecFarm:AddDropdown({
        Name = "Objetivos Caza",
        Multi = true,
        Options = { "Sea Beasts", "Terrorsharks", "Sharks / Piranha", "Fish Crew", "Barcos Enemigos", "KingGravelhead" },
        Default = huntDef,
        Callback = function(sel)
            for lbl, cfgK in pairs(huntMap) do Config[cfgK] = sel[lbl] == true end
            Hazards.Nav.NotifyConfigChanged("HuntSync")
        end,
    })
    local combatOptMap = {
        ["Usar Skills (Barcos)"] = "UseSkills",
        ["Auto Dodge Terror"] = "AutoDodgeTerrorshark",
        ["Auto Dodge SB"] = "AutoDodgeSeaBeast",
        ["Escort Antes Terror"] = "KillEscortsBeforeTerror",
        ["Curar <25% HP"] = "AutoRetreatTerror",
        ["Volver al Barco"] = "ReturnToBoat",
        ["Auto Torreta"] = "AutoTurretCannon",
        ["Broadside Volley"] = "AutoBroadsideVolley",
    }
    local combatOptDef = {}
    for lbl, cfgK in pairs(combatOptMap) do combatOptDef[lbl] = Config[cfgK] == true end
    SecFarm:AddDropdown({
        Name = "Opciones Combate",
        Multi = true,
        Options = { "Usar Skills (Barcos)", "Auto Dodge Terror", "Auto Dodge SB", "Escort Antes Terror", "Curar <25% HP", "Volver al Barco", "Auto Torreta", "Broadside Volley" },
        Default = combatOptDef,
        Callback = function(sel)
            for lbl, cfgK in pairs(combatOptMap) do Config[cfgK] = sel[lbl] == true end
        end,
    })
    SecFarm:AddToggle({
        Name = "Dodge Terror Full",
        Default = Config.AutoDodgeTerrorsharkFull,
        Callback = function(v)
            Config.AutoDodgeTerrorsharkFull = v == true
        end,
    })
    State.AutoCollectGemsToggle = SecFarm:AddToggle({
        Name = "Auto Recoger Gemas",
        Default = Config.AutoCollectGems,
        Callback = function(v)
            Config.AutoCollectGems = v == true
            if State._ForgeSavedSeaMode then
                State._ForgeSavedSeaMode.AutoCollectGems = Config.AutoCollectGems
                getgenv()._PolarForgeWantSeaEvents = (State._ForgeSavedSeaMode.AutoSail or State._ForgeSavedSeaMode.AutoHuntEvents or State._ForgeSavedSeaMode.AutoCollectGems) == true
            else
                getgenv()._PolarForgeWantSeaEvents = (Config.AutoSail == true or Config.AutoHuntEvents == true or Config.AutoCollectGems == true)
            end
            if Config.AutoCollectGems then
                GemsTracker.EnsureListener()
            end
        end,
    })
    SecFarm:AddDropdown({
        Name = "Arma",
        Options = WEAPON_LIST,
        Default = Config.WeaponType,
        Callback = function(v) Config.WeaponType = v end,
    })
    SecFarm:AddSlider({
        Name = "Hover Seguro",
        Min = 15, Max = 70, Default = Config.HoverHeight, Step = 1, Decimals = 0, Suffix = " st",
        Callback = function(v) Config.HoverHeight = v end,
    })
    SecFarm:AddSlider({
        Name = "Rango Caza",
        Min = 200, Max = 2500, Default = Config.EventRange, Step = 50, Decimals = 0, Suffix = " st",
        Callback = function(v) Config.EventRange = v end,
    })
    SecFarm:AddSlider({
        Name = "Rango Canones",
        Min = 100, Max = 1200, Default = Config.CannonRange, Step = 25, Decimals = 0, Suffix = " st",
        Callback = function(v) Config.CannonRange = v end,
    })

    -- ================= UNIQUE: SEA ISLANDS SUB-CATEGORY (SEA 3 ONLY) =================
    if curSeaUI ~= 1 and curSeaUI ~= 2 then
    local IslandsSubTab = (type(Tab.AddSubCategory) == "function")
        and Tab:AddSubCategory({
            Title = "SEA ISLANDS",
            Desc = "Kitsune, Mirage & Prehistoric",
        })
        or Tab
    Polar.TabSeaIslandsSub = IslandsSubTab
    getgenv().PolarTabSeaIslandsSub = IslandsSubTab

    local SecIsles = IslandsSubTab:AddSection("Mirage & Prehistoric")
    local isleOptMap = {
        ["ESP Blue Gear"] = "MirageGearESP",
        ["Def. Reliquia"] = "AutoPrehistoricDefend",
        ["Dragon Eggs"] = "AutoPrehistoricEggs",
        ["Cavar Tesoros"] = "AutoDigTreasure",
        ["Chef Drops"] = "AutoChefDrops",
    }
    local isleOptDef = {}
    for lbl, cfgK in pairs(isleOptMap) do isleOptDef[lbl] = Config[cfgK] == true end
    SecIsles:AddDropdown({
        Name = "Auto Islas",
        Multi = true,
        Options = { "ESP Blue Gear", "Def. Reliquia", "Dragon Eggs", "Cavar Tesoros", "Chef Drops" },
        Default = isleOptDef,
        Callback = function(sel)
            for lbl, cfgK in pairs(isleOptMap) do Config[cfgK] = sel[lbl] == true end
        end,
    })
    local isleAction = "Mirage Pico"
    SecIsles:AddDropdown({
        Name = "Accion Isla",
        Options = {
            "Mirage Pico", "Mirage Gear", "Mirar Luna",
            "Ir Prehistoric",
        },
        Default = isleAction,
        Callback = function(v) isleAction = v end,
    })
    SecIsles:AddButton({
        Name = "Ejecutar Isla",
        Callback = function()
            if isleAction == "Mirage Pico" then
                Islands.GoToMiragePeak()
            elseif isleAction == "Mirage Gear" then
                local g = Islands.FindMirageGear()
                if g then Util.SafeMoveTo(CFrame.new(g.Position + Vector3.new(0, 3, 0))) else Util.Notify("Mirage", "Blue Gear no encontrado.", 3) end
            elseif isleAction == "Mirar Luna" then
                Islands.LookAtMoon()
            elseif isleAction == "Ir Prehistoric" then
                local p = Util.GetIslandPosition("PrehistoricIsland", "Prehistoric")
                if p then Util.SafeMoveTo(CFrame.new(p + Vector3.new(0, 45, 0))) else Util.Notify("Prehistoric", "No activa.", 3) end
            end
        end,
    })

    -- ================= UNIQUE: LEVIATHAN (SEA 3 ONLY — polar_leviathan.lua) =================
    local SecLeviathan = Tab:AddSection("Leviathan")
    SecLeviathan:AddParagraph({
        Title = "Leviathan",
        Text = "Coming Soon",
    })
    end -- Sea 3 only (Islas & Leviathan)

    -- ================= VOYAGE: SHIPWRIGHT Y CHEF =================
    local SecSupport = VoyageTab:AddSection("Shipwright y Chef")
    UI.ParaRepair = SecSupport:AddParagraph({
        Title = "Reparacion",
        Text = "Inactivo | Lv:? | Plank:?\nP:0 R:0 F:0",
    })
    SecSupport:AddToggle({
        Name = "Click Asegurado",
        Default = Config.AutoPerfectClick,
        Callback = function(v)
            Config.AutoPerfectClick = v
            if v then
                if Support.InstallPerfectClickAssist() then
                    Util.Notify("Click Asegurado", "Activo! Da Perfect automatico.", 3)
                end
            else
                Support.RestorePerfectClickAssist()
            end
        end,
    })
    SecSupport:AddToggle({
        Name = "Auto Reparar Barco",
        Default = Config.AutoRepairBoat,
        Callback = function(v)
            Config.AutoRepairBoat = v
            if v then
                State.RepairNoPlankUntil = 0
                State.RepairNoProgressSwings = 0
                State.RepairReqFails = 0
            elseif not State.ManualRepair then
                Support.StopRepair(true)
            end
        end,
    })
    SecSupport:AddButton({
        Name = "Reparar Ahora (100%)",
        Callback = function()
            State.RepairNoPlankUntil = 0
            State.RepairNoProgressSwings = 0
            State.RepairReqFails = 0
            State.ManualRepair = true
            Util.Notify("Shipwright", "Iniciando reparacion completa...", 3)
        end,
    })
    local supOptMap = {
        ["Auto-Soltar Perfect"] = "AutoPerfectRelease",
        ["Pausar Navegacion"] = "RepairPauseSail",
        ["MaxHP Original"] = "RepairOriginalMaxHP",
        ["Auto Refill Planks"] = "AutoRefillPlanks",
        ["Comer Chef Platter"] = "AutoEatPlatter",
    }
    local supOptDef = {}
    for lbl, cfgK in pairs(supOptMap) do supOptDef[lbl] = Config[cfgK] == true end
    SecSupport:AddDropdown({
        Name = "Opciones Soporte",
        Multi = true,
        Options = { "Auto-Soltar Perfect", "Pausar Navegacion", "MaxHP Original", "Auto Refill Planks", "Comer Chef Platter" },
        Default = supOptDef,
        Callback = function(sel)
            for lbl, cfgK in pairs(supOptMap) do Config[cfgK] = sel[lbl] == true end
        end,
    })
    SecSupport:AddDropdown({
        Name = "Modo Reparacion",
        Options = REPAIR_MODES,
        Default = Config.RepairMode,
        Callback = function(v) Config.RepairMode = v end,
    })
    SecSupport:AddDropdown({
        Name = "Objetivo",
        Options = REPAIR_TARGET_MODES,
        Default = Config.RepairTargetMode,
        Callback = function(v) Config.RepairTargetMode = v end,
    })
    SecSupport:AddSlider({
        Name = "Iniciar < HP",
        Min = 20, Max = 100, Default = Config.RepairThreshold, Step = 1, Decimals = 0, Suffix = "%",
        Callback = function(v) Config.RepairThreshold = v end,
    })
    SecSupport:AddSlider({
        Name = "Parar >= HP",
        Min = 50, Max = 100, Default = Config.RepairStopAt, Step = 1, Decimals = 0, Suffix = "%",
        Callback = function(v) Config.RepairStopAt = v end,
    })
    local supAction = "Reparar 100%"
    SecSupport:AddDropdown({
        Name = "Accion Soporte",
        Options = { "Reparar 100%", "Detener", "Farm Wooden Plank", "Construir Fogata" },
        Default = supAction,
        Callback = function(v) supAction = v end,
    })
    SecSupport:AddButton({
        Name = "Ejecutar Soporte",
        Callback = function()
            if supAction == "Reparar 100%" then
                State.RepairNoPlankUntil = 0
                State.RepairNoProgressSwings = 0
                State.ManualRepair = true
                Util.Notify("Shipwright", "Iniciando reparacion...", 3)
            elseif supAction == "Detener" then
                Support.StopRepair(true)
                Util.Notify("Shipwright", "Reparacion detenida.", 3)
            elseif supAction == "Farm Wooden Plank" then
                local tf = Support.EnsureTreeFarm()
                if tf and type(tf.Start) == "function" then tf.Start("WoodenPlank") else Util.Notify("Tree Farm", "Modulo no encontrado.", 3) end
            else
                Support.BuildCampfire()
            end
        end,
    })

    -- ================= COL 2: PESCA Y AJUSTES =================
    local SecFish = Tab:AddSection("Pesca y Ajustes")
    SecFish:AddToggle({
        Name = "Auto Pescar",
        Default = Config.AutoFish,
        Callback = function(v) Config.AutoFish = v end,
    })
    SecFish:AddToggle({
        Name = "Auto Vender (60s)",
        Default = Config.AutoSellFish,
        Callback = function(v) Config.AutoSellFish = v end,
    })
    SecFish:AddSlider({
        Name = "Fuerza Lance",
        Min = 30, Max = 100, Default = Config.CastStrength, Step = 5, Decimals = 0,
        Callback = function(v) Config.CastStrength = v end,
    })
    SecFish:AddSlider({
        Name = "Delay Captura",
        Min = 0.8, Max = 5.0, Default = Config.CatchDelay, Step = 0.1, Decimals = 1, Suffix = " s",
        Callback = function(v) Config.CatchDelay = v end,
    })
    local fishAction = "Vender Peces"
    SecFish:AddDropdown({
        Name = "Accion Pesca",
        Options = { "Vender Peces", "Vender Corrompidos", "Cana Gratis" },
        Default = fishAction,
        Callback = function(v) fishAction = v end,
    })
    SecFish:AddButton({
        Name = "Ejecutar Pesca",
        Callback = function()
            if fishAction == "Vender Peces" then Fishing.SellFish(false)
            elseif fishAction == "Vender Corrompidos" then Fishing.SellFish(true)
            else Fishing.ClaimFreeRod() end
        end,
    })
    SecFish:AddSlider({
        Name = "Cooldown Notif",
        Min = 0, Max = 30, Default = Config.IntelNotifyCooldown, Step = 1, Decimals = 0, Suffix = " s",
        Callback = function(v) Config.IntelNotifyCooldown = v end,
    })
    SecFish:AddSlider({
        Name = "Dist. Borde Danger",
        Min = 100, Max = 1200, Default = Config.DangerBorderAlertDist, Step = 50, Decimals = 0, Suffix = " st",
        Callback = function(v) Config.DangerBorderAlertDist = v end,
    })
    SecFish:AddSlider({
        Name = "Dist. Niebla",
        Min = 200, Max = 2500, Default = Config.FogNearAlertDist, Step = 100, Decimals = 0, Suffix = " st",
        Callback = function(v) Config.FogNearAlertDist = v end,
    })
    SecFish:AddSlider({
        Name = "Dist. WildSite",
        Min = 300, Max = 3000, Default = Config.WildNearAlertDist, Step = 100, Decimals = 0, Suffix = " st",
        Callback = function(v) Config.WildNearAlertDist = v end,
    })
    SecFish:AddButton({
        Name = "Detener Todo",
        Callback = function()
            FullStopAll()
            Util.Notify("Sea Event", "Todo detenido y hooks restaurados.", 3)
        end,
    })
end

-- Expose APIs for headless/external calls
SeaEvents.Config = Config
SeaEvents.State = State
SeaEvents.Boat = Boat
SeaEvents.Crew = Crew
SeaEvents.Hazards = Hazards
SeaEvents.Nav = Hazards.Nav
SeaEvents.Combat = Combat
SeaEvents.Cannons = Cannons
SeaEvents.Islands = Islands
SeaEvents.Support = Support
SeaEvents.Gems = GemsTracker
SeaEvents.Fishing = Fishing
SeaEvents.Intel = Intel
SeaEvents.StopAll = FullStopAll

-- Dedicated Leviathan module (locked: Unlocked = false, UI shows Coming Soon only)
local loadedLevi = nil
if type(getgenv().PolarLoadScript) == "function" then
    local ok, res = getgenv().PolarLoadScript("polar_leviathan.lua")
    if ok and type(res) == "table" then
        loadedLevi = res
    end
end
if not loadedLevi and type(readfile) == "function" then
    for _, p in ipairs({ "polar_leviathan.lua", "polarhub_repo/polar_leviathan.lua" }) do
        local okR, src = pcall(readfile, p)
        if okR and type(src) == "string" and #src > 0 then
            local fn = loadstring(src)
            if fn then
                local okE, res = pcall(fn)
                if okE and type(res) == "table" then
                    loadedLevi = res
                    break
                end
            end
        end
    end
end
if not loadedLevi and type(getgenv().PolarLeviathan) == "table" then
    loadedLevi = getgenv().PolarLeviathan
end
if loadedLevi then
    if type(loadedLevi.AttachSeaEvents) == "function" then
        pcall(loadedLevi.AttachSeaEvents, SeaEvents)
    end
    SeaEvents.Leviathan = loadedLevi
end

pcall(BuildUI)

-- Dedicated Kitsune Island & Blue Moon module (Sea 3 only; mounts inside SEA ISLANDS -> KITSUNE ISLAND)
if ((Polar.GetSea and Polar.GetSea()) or 3) == 3 then
    pcall(function()
        local loadedKit = nil
        if type(getgenv().PolarLoadScript) == "function" then
            local ok, res = getgenv().PolarLoadScript("polar_kitsune.lua")
            if ok and type(res) == "table" then loadedKit = res end
        end
        if not loadedKit and type(readfile) == "function" then
            for _, p in ipairs({ "polar_kitsune.lua", "polarhub_repo/polar_kitsune.lua" }) do
                local okR, src = pcall(readfile, p)
                if okR and type(src) == "string" and #src > 100 then
                    local fn = loadstring(src, "@polar_kitsune.lua")
                    if fn then
                        local okE, res = pcall(fn)
                        if okE and type(res) == "table" then loadedKit = res; break end
                    end
                end
            end
        end
        if not loadedKit then
            local base = getgenv().PolarBaseURL or "https://raw.githubusercontent.com/polarzhub/polarhub/refs/heads/main/"
            local buster = getgenv().PolarCacheBuster or ("?t=" .. tostring(os.time()))
            local fn = loadstring(game:HttpGet(base .. "polar_kitsune.lua" .. buster), "@polar_kitsune.lua")
            if fn then loadedKit = fn() end
        end
        if loadedKit then
            SeaEvents.Kitsune = loadedKit
        end
    end)

    -- Dedicated Prehistoric Island & Volcano module (Sea 3 only; mounts inside SEA ISLANDS -> Prehistoric Island)
    pcall(function()
        local loadedPre = nil
        if type(getgenv().PolarLoadScript) == "function" then
            local ok, res = getgenv().PolarLoadScript("polar_prehistoric.lua")
            if ok and type(res) == "table" then loadedPre = res end
        end
        if not loadedPre and type(readfile) == "function" then
            for _, p in ipairs({ "polar_prehistoric.lua", "polarhub_repo/polar_prehistoric.lua" }) do
                local okR, src = pcall(readfile, p)
                if okR and type(src) == "string" and #src > 100 then
                    local fn = loadstring(src, "@polar_prehistoric.lua")
                    if fn then
                        local okE, res = pcall(fn)
                        if okE and type(res) == "table" then loadedPre = res; break end
                    end
                end
            end
        end
        if not loadedPre then
            local base = getgenv().PolarBaseURL or "https://raw.githubusercontent.com/polarzhub/polarhub/refs/heads/main/"
            local buster = getgenv().PolarCacheBuster or ("?t=" .. tostring(os.time()))
            local fn = loadstring(game:HttpGet(base .. "polar_prehistoric.lua" .. buster), "@polar_prehistoric.lua")
            if fn then loadedPre = fn() end
        end
        if loadedPre then
            SeaEvents.Prehistoric = loadedPre
        end
    end)

    -- Dedicated Dojo, Draco, Dragonstorm & NPCs module (mounts inside PREHISTORIC ISLAND -> DOJO & DRACO)
    pcall(function()
        local loadedDojo = nil
        if type(getgenv().PolarLoadScript) == "function" then
            local ok, res = getgenv().PolarLoadScript("polar_dragon_dojo.lua")
            if ok and type(res) == "table" then loadedDojo = res end
        end
        if not loadedDojo and type(readfile) == "function" then
            for _, p in ipairs({ "polar_dragon_dojo.lua", "polarhub_repo/polar_dragon_dojo.lua" }) do
                local okR, src = pcall(readfile, p)
                if okR and type(src) == "string" and #src > 100 then
                    local fn = loadstring(src, "@polar_dragon_dojo.lua")
                    if fn then
                        local okE, res = pcall(fn)
                        if okE and type(res) == "table" then loadedDojo = res; break end
                    end
                end
            end
        end
        if not loadedDojo then
            local base = getgenv().PolarBaseURL or "https://raw.githubusercontent.com/polarzhub/polarhub/refs/heads/main/"
            local buster = getgenv().PolarCacheBuster or ("?t=" .. tostring(os.time()))
            local fn = loadstring(game:HttpGet(base .. "polar_dragon_dojo.lua" .. buster), "@polar_dragon_dojo.lua")
            if fn then loadedDojo = fn() end
        end
        if loadedDojo then
            SeaEvents.DragonDojo = loadedDojo
        end
    end)
end
task.defer(function()
    if Util.IsAlive() then
        pcall(Boat.EnsureSeatWatcher)
        pcall(GemsTracker.EnsureListener)
    end
end)
if Config.IntelEnabled then
    task.defer(function()
        if Util.IsAlive() and Config.IntelEnabled then
            pcall(Intel.SyncWatchers, true)
        end
    end)
end
if Polar.Forge and type(Polar.Forge.Register) == "function" then
    Polar.Forge:Register({
        id = "sea_events",
        name = "Sea Events",
        category = "Sea",
        seas = { 2, 3 },
        priority = 85,
        needs = function()
            local saved = State._ForgeSavedSeaMode
            local autoSail = Config.AutoSail == true
            local autoHunt = Config.AutoHuntEvents == true
            local autoGems = Config.AutoCollectGems == true
            if saved then
                autoSail = saved.AutoSail == true
                autoHunt = saved.AutoHuntEvents == true
                autoGems = saved.AutoCollectGems == true
            end
            return {
                body = (autoHunt == true or autoGems == true),
                boat = (autoSail == true),
                travel = (autoSail == true or autoHunt == true or autoGems == true),
                combat = (autoHunt == true),
                haki = true,
            }
        end,
        requires = { remotes = { "CommF_" } },
        isEnabled = function()
            return Util.IsAlive() and getgenv()._PolarForgeWantSeaEvents == true
        end,
        onYield = function()
            State._ForgeSavedSeaMode = {
                AutoSail = Config.AutoSail == true,
                AutoHuntEvents = Config.AutoHuntEvents == true,
                AutoCollectGems = Config.AutoCollectGems == true,
            }
            Config.AutoSail = false
            Config.AutoHuntEvents = false
            Config.AutoCollectGems = false
            State.ActiveCombat = false
            State.FastCombatTarget = nil
            Util.CancelMovement()
            Boat.RestoreInputHook()
            if Hazards and Hazards.Nav and type(Hazards.Nav.Reset) == "function" then
                Hazards.Nav.Reset()
            end
        end,
        onResume = function()
            if State._ForgeSavedSeaMode then
                Config.AutoSail = State._ForgeSavedSeaMode.AutoSail
                Config.AutoHuntEvents = State._ForgeSavedSeaMode.AutoHuntEvents
                Config.AutoCollectGems = State._ForgeSavedSeaMode.AutoCollectGems
                getgenv()._PolarForgeWantSeaEvents = (Config.AutoSail or Config.AutoHuntEvents or Config.AutoCollectGems) == true
            end
            State._ForgeSavedSeaMode = nil
        end,
        stop = function()
            getgenv()._PolarForgeWantSeaEvents = false
            State._ForgeSavedSeaMode = nil
            pcall(FullStopAll)
        end,
        onSuspend = function()
            State._ForgeSavedSeaMode = {
                AutoSail = Config.AutoSail == true,
                AutoHuntEvents = Config.AutoHuntEvents == true,
                AutoCollectGems = Config.AutoCollectGems == true,
            }
            Config.AutoSail = false
            Config.AutoHuntEvents = false
            Config.AutoCollectGems = false
            State.ActiveCombat = false
            State.FastCombatTarget = nil
            Util.CancelMovement()
            Boat.RestoreInputHook()
            if Hazards and Hazards.Nav and type(Hazards.Nav.Reset) == "function" then
                Hazards.Nav.Reset()
            end
        end,
    })
end

print("[Polar Hub] Sea Events Update 31 module initialized.")

return SeaEvents
