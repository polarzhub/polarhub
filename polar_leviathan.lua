--[[
    ==============================================================================
    POLAR HUB | LEVIATHAN DEDICATED MODULE (polar_leviathan.lua)
    Built from exhaustive read-only scan of Blox Fruits Sea 3 (PlaceVersion 478):
      - ReplicatedStorage.Assets.Models.Leviathan & FrozenHeart
      - ReplicatedStorage.Modules.CombatUtil (M1HitRegistry check -> 0 tags on Leviathan)
      - ReplicatedStorage.Controllers.BoatController & Cannons.Harpoon
      - ReplicatedStorage.Controllers.ServerSeatController (+ LocalSeat) & SeatController
      - ReplicatedStorage.Util.BoatUtil, ServerSeatUtil, SeatUtil & BeamShaft
      - ReplicatedStorage.EffectContainer.Leviathan.* (FreezeBlast, IceWave,
        IceWave2, Tornado, IceBlock, ImmuneF, HarpoonChain, HarpoonChain2,
        Splash, AwIce, OpenGate)
      - ReplicatedStorage.Effect.Receiver (Bindable:Fire("spawn", mod, data, meta))
      - ReplicatedStorage.Remotes.Leviathan & Remotes.SegmentHit
      - ReplicatedStorage.DialoguesList (Spy, LeviathanGate, BeastHunter)
      - ReplicatedStorage.GuideModule:GetHeartGuide
      - ReplicatedStorage.Modules.Data.CraftingRecipes & CraftWindow.Requests
      - ReplicatedStorage.Modules.World.Locations & SeaAir
      - Workspace.HydraIslandClient (FrozenEventActive, DojoAddition Red/Green/Yellow)
      - PlayerScripts.SyncLeviathan, LeviathanCinematicc, WeatherStuff, NPCStreaming
      - Character["Movement + Swim"] (LeviathanFog dynamic gravity scaling)

    LOCKED STATE:
      Leviathan.Unlocked = false -> UI shows ONLY "Coming Soon" and every
      active/mutating function returns (false, "locked") without spawning
      loops, binding listeners, or invoking remotes.
    ==============================================================================
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Teams = game:GetService("Teams")
local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")

local LocalPlayer = Players.LocalPlayer
local Polar = getgenv().Polar or {}
getgenv().Polar = Polar

-- Clean up any prior instance on hot-reload
if type(getgenv()._PolarLeviathanCleanup) == "function" then
    pcall(getgenv()._PolarLeviathanCleanup)
end

local mySession = (tonumber(getgenv()._PolarLeviathanSession) or 0) + 1
getgenv()._PolarLeviathanSession = mySession

-- ==============================================================================
-- MODULE TABLE & LOCK GATE
-- ==============================================================================
local Leviathan = {
    Unlocked = false, -- Flip to true when unlocking the Leviathan UI/features
    Version = "2.2.0-scan478",
    _seaEvents = nil,
}

local function isUnlocked()
    return Leviathan.Unlocked == true
end

local function isAlive()
    return getgenv()._PolarLeviathanSession == mySession
end

-- ==============================================================================
-- VERIFIED GAME DATA & CONSTANTS (Blox Fruits Sea 3, PlaceVersion 478)
-- ==============================================================================
local DATA = {
    ANIMS = {
        Appear = "rbxassetid://14479307903",
        Blast = "rbxassetid://14519469392",
        Death = "rbxassetid://14514607397",
        FastDive = "rbxassetid://14517389165",
        HeadIdle = "rbxassetid://14479228670",
        MainBackward = "rbxassetid://14477418583",
        MainForward = "rbxassetid://14477413872",
        Panic = "rbxassetid://14514601749",
        RingHit = "rbxassetid://14514580570",
        RingIdleStill = "rbxassetid://14496052332",
        RingSnakeMotion = "rbxassetid://14495821800",
        Roar = "rbxassetid://14516042128",
        TailIdle = "rbxassetid://14477602417",
        TailSwipe = "rbxassetid://14515624875",
        TornadoRoar = "rbxassetid://14514544774",
    },

    -- Hitboxes on Assets.Models.Leviathan: "1".."9" are CanQuery=true (~97x105..136x91)
    -- NOTE: Head, RootPart & HumanoidRootPart have CanQuery=false and 0 M1HitRegistry tags.
    HITBOX_PARTS = { "1", "2", "3", "4", "5", "6", "7", "8", "9" },
    MESH_FALLBACK_PARTS = { "eye", "teeth", "Fin", "Leviathan body", "Leviathan body.001", "Fin top ", "Fin top .001", "Tail fin" },

    -- Verified weapon categories & skill keys (Fruit V strictly excluded!)
    SKILL_KEYS_BY_TYPE = {
        Melee = { "Z", "X", "C", "V" },
        Sword = { "Z", "X", "C", "V" },
        Gun = { "Z", "X", "C", "V" },
        ["Blox Fruit"] = { "Z", "X", "C" },
        ["Demon Fruit"] = { "Z", "X", "C" },
    },
    SKILL_HOLD_SEC = {
        Z = 0.14,
        X = 0.18,
        C = 0.22,
        V = 0.24,
    },
    SKILL_FALLBACK_CD = {
        Z = 4.5,
        X = 6.0,
        C = 8.0,
        V = 10.5,
    },
    -- Verified live Character move cooldown END timestamps (Update 31, UTC epoch = workspace:GetServerTimeNow())
    -- Client-side companions "{Attr}ClientEnd" match tick().
    -- NOTE: "MeleeZCooldown", "MeleeCCooldown", etc. are CDR stat modifiers (0), NOT active move cooldowns!
    SKILL_COOLDOWN_ATTR_MAP = {
        Melee = { Z = "ZMeleeCooldown", X = "XMeleeCooldown", C = "CMeleeCooldown", V = "VMeleeCooldown" },
        Sword = { Z = "ZSwordCooldown", X = "XSwordCooldown", C = "CSwordCooldown", V = "VSwordCooldown" },
        Gun = { Z = "ZGunCooldown", X = "XGunCooldown", C = "CGunCooldown", V = "VGunCooldown" },
        ["Blox Fruit"] = { Z = "ZBloxFruitCooldown", X = "XBloxFruitCooldown", C = "CBloxFruitCooldown", F = "FBloxFruitCooldown" },
        ["Demon Fruit"] = { Z = "ZBloxFruitCooldown", X = "XBloxFruitCooldown", C = "CBloxFruitCooldown", F = "FBloxFruitCooldown" },
    },

    -- Verified community/server requirement hint for Frozen Watcher (exact integer is enforced server-side)
    MIN_ALLIES_FOR_GATE = 5,
    BOSSBAR_VIEW_RANGE = 3500, -- BossBar:130 getViewRange for workspace.SeaBeasts
    IMMUNE_PULSE_SEC = 1.05,   -- ImmuneF TweenInfo(0.5, Quad, In, 0, true) = 1.0s total

    GEAR_STATS = {
        ["Leviathan Crown"] = { SeaMaterialDropRate = 0.40, SeaDamage = 0.35, HealthRegen = 0.25, MeleeDamage = 0.12, DodgeBoost = 1 },
        ["Leviathan Shield"] = { SeaDamageReduction = 0.90, SeaResist = 0.30, MeleeResist = 0.15, SwordResist = 0.15, GunResist = 0.15, Health = 1000 },
        ["LeviathanBallista"] = { Size = 3, Type = "Harpoon", Damage = 1.45, Reload = 1.35, Price = 1400 },
    },

    SHOP_PRICES = {
        BeastHunterBeli = 5000,
        SanguineArtBeli = 5000000,
        SanguineArtFragments = 5000,
        SpyBribeFragments = 1500,
    },

    SPY_CLUES = {
        [-1] = "Sin informacion todavia.",
        [1] = "Tranquilo (sin señales).",
        [2] = "Rumores extraños.",
        [3] = "Empieza a hacer frio.",
        [4] = "Congelado / nubes ominosas.",
        [5] = "Leviathan activo en el mar.",
    },
    SPY_BRIBE_FRAGMENTS = 1500,
    -- Cooldown after encountering Frozen Dimension / Leviathan:
    -- Spy returns -1 ("I don't know anything yet.") until ~20 Sea 3 events are DEFEATED.
    -- Exact cooldown counter is server-side; client tracks delta on replicated Data.SeaEventsCleared.
    SPY_COOLDOWN_SEA_EVENTS = 20,
    SPY_COOLDOWN_TRIGGER_MSG = "I don't know anything yet.",
    TIKI_DOOR_SEA_EVENTS = 50, -- Verified in ClientComponents.TikiIslandDoor:16

    GATE_ERRORS = {
        [-3] = "Ya hay una tripulacion peleando contra el Leviathan.",
    },

    CRAFT_RECIPES = {
        LeviathanBoat = {
            name = "Beast Hunter",
            ingredients = {
                ["Leviathan Scale"] = 20,
                ["Electric Wing"] = 6,
                ["Shark Tooth"] = 6,
                ["Mutant Tooth"] = 2,
                ["Fool's Gold"] = 30,
            },
        },
        LeviathanCrown = {
            name = "Leviathan Crown",
            ingredients = {
                ["Leviathan Scale"] = 10,
                ["Electric Wing"] = 5,
                ["Dark Fragment"] = 1,
            },
        },
        LeviathanShield = {
            name = "Leviathan Shield",
            ingredients = {
                ["Leviathan Scale"] = 30,
                ["Electric Wing"] = 10,
                ["Mirror Fractal"] = 1,
                ["Fool's Gold"] = 20,
            },
        },
        LegendaryScroll = {
            name = "Legendary Scroll",
            progressionRequirement = { ["Rare Scroll"] = 10 },
            ingredients = {
                ["Leviathan Scale"] = 5,
                ["Mutant Tooth"] = 1,
                ["Electric Wing"] = 3,
                ["Fool's Gold"] = 7,
            },
        },
        MythicalScroll = {
            name = "Mythical Scroll",
            progressionRequirement = { ["Legendary Scroll"] = 10 },
            ingredients = {
                ["Leviathan Scale"] = 15,
                ["Leviathan Heart"] = 1,
                ["Fool's Gold"] = 20,
                ["Terror Eyes"] = 1,
            },
        },
    },

    HARPOON = {
        SPEED = 400,
        MIN_PITCH = -0.17453292519943295,      -- -10 deg
        MAX_PITCH = 0.7853981633974483,        -- +45 deg
        MIN_YAW = -1.1344640137963142,         -- -65 deg
        MAX_YAW = 1.1344640137963142,          -- +65 deg
        PITCH_PIVOT_START = 0.4363323129985824, -- 25 deg
        PITCH_PIVOT_SPAN = 0.6108652381980153,  -- 35 deg
        MAX_CHAIN_LENGTH = 550,
        SEAT_APPROVE_DIST = 12,
    },

    -- Verified Sea 3 coordinates (PlaceVersion 478)
    DESTINATIONS = {
        ["Tiki Outpost"] = {
            dropoff = Vector3.new(-15930.103515625, 0.5000152587890625, 432.59814453125),
            center = Vector3.new(-16641.5, 213.3, 435.4),
            docks = {
                Vector3.new(-16133.8, 7.7, 434.7),
                Vector3.new(-16139.4, 7.7, 555.9),
                Vector3.new(-17013.8, 7.7, 438.5),
                Vector3.new(-16994.5, 7.7, 569.6),
            },
            arriveRadius = 90,
        },
        ["Hydra Island"] = {
            dropoff = Vector3.new(3230.6, 7.7, 2350.8), -- Closest coastal BoatSpawn to Hydra center
            center = Vector3.new(5298.9, -989.6, 344.7),
            dojo = Vector3.new(5704.4, 1168.1, 937.0),
            docks = {
                Vector3.new(3230.6, 7.7, 2350.8),
                Vector3.new(3834.0, 7.7, -2630.3),
            },
            arriveRadius = 120,
        },
    },

    HYDRA_LANTERNS = { "Red", "Green", "Yellow" },

    GRAVITY = {
        NORMAL = 196.2,
        LEVIATHAN_ZONE = 278.604,
        FOG_ALT_THRESHOLD = 480, -- 0.6 * 800 in Movement + Swim
        FOG_MAX_ALT_REF = 800,
        MAX_SCALED = 392.4,
    },

    BEAM_SHAFT = {
        THIN = 0.5,
        GATHER_FIRE = 0.72,
    },
}

Leviathan.DATA = DATA

-- ==============================================================================
-- CONFIGURATION & RUNTIME STATE (inactive while Unlocked == false)
-- ==============================================================================
local Config = {
    Enabled = false,
    AutoSpy = false,
    AutoBribeSpy = false,
    AutoOpenGate = false,
    AutoHuntLeviathan = false,
    PreferSegmentsFirst = true,
    DodgeFreezeBlast = true,
    DodgeIceWave = true,
    DodgeTornado = true,
    DodgeTailSwipe = true,
    RespectImmuneF = true,
    AutoRetreatLowHP = true,
    RetreatStartPct = 0.25,
    RetreatResumePct = 0.70,
    RetreatSkyHeight = 360, -- Below 480st LeviathanFog gravity ramp threshold
    HoverHeight = 52,
    MaxSkillRange = 135,
    MaxM1Range = 95,
    UseAllSkillsExceptFruitV = true,
    IncludeFruitF = false, -- Keep F off by default so flight/dash moves don't drop you into water
    UseM1Fallback = false, -- Verified: Assets.Models.Leviathan has 0 M1HitRegistry tags
    SkillWeaponOrder = { "Melee", "Sword", "Blox Fruit", "Gun" },
    AutoHarpoonHeart = false,
    AutoTowHeart = false,
    HeartDestination = "Tiki Outpost", -- "Tiki Outpost" | "Hydra Island"
    AutoIgniteHydraLanterns = false,
    EventRange = 3500, -- Matches BossBar:130 getViewRange for workspace.SeaBeasts
    BoatSearchRange = 2600,
    MinAlliesForGate = 5,
    CooldownTargetEvents = 20, -- Defeated sea events needed to clear post-Leviathan Spy cooldown
}

-- Persist cooldown baseline across hot-reloads per UserId (read-only init while locked)
local _cdCacheAll = getgenv()._PolarLeviathanCooldownCache
if type(_cdCacheAll) ~= "table" then
    _cdCacheAll = {}
    getgenv()._PolarLeviathanCooldownCache = _cdCacheAll
end
local _myUid = LocalPlayer and LocalPlayer.UserId or 0
local _savedCd = _cdCacheAll[_myUid] or {}

local State = {
    Active = false,
    Status = "Locked (Coming Soon)",
    SpyClue = -1,
    SpyText = "Sin consultar",
    SpyLastCheckedAt = 0,
    BribeCount = 0,
    OnSpyCooldown = _savedCd.onSpyCooldown == true,
    CooldownBaselineCleared = tonumber(_savedCd.baselineCleared),
    CooldownTriggerReason = tostring(_savedCd.triggerReason or "none"),
    CooldownStartedAt = tonumber(_savedCd.startedAt) or 0,
    LastHuntCompletedAt = tonumber(_savedCd.lastHuntCompletedAt) or 0,
    HuntCooldownNoted = false,
    GateResult = "Sin consultar",
    LastSegmentHit = nil,
    LastBossHit = nil,
    MainUnlocked = false,
    ImmuneUntil = setmetatable({}, { __mode = "k" }), -- [Model] = os.clock() expiry
    SkillCooldownUntil = {}, -- [toolName .. ":" .. key] = os.clock() expiry
    LastSkillCastAt = 0,
    SkillCursor = 0,
    ActiveBeams = {},     -- { origin, dir, dist, halfWidth, expireAt, targetVal }
    ActiveWaves = {},     -- { pos, radius, expireAt, kind }
    ActiveTornadoes = {}, -- [BasePart] = true
    DiveTelegraphUntil = 0,
    DiveDestPos = nil,
    TailBubblePos = nil,
    TailBubbleUntil = 0,
    MouthChargeUntil = 0,
    MouthChargePos = nil,
    Retreating = false,
    Frozen = false,
    LastAppearAt = 0,
    LastBusoAt = 0,
    LastSeatReqAt = 0,
    LastHarpoonFireAt = 0,
    HeartStage = "none",
    TargetBoat = nil,
    HydraFrozen = false,
    Connections = {},
    WatchedAnims = setmetatable({}, { __mode = "k" }),
    RunningLoop = false,
}

Leviathan.Config = Config
Leviathan.State = State

-- ==============================================================================
-- SHARED HELPERS (Reuse Polar.SeaEvents, Polar.Combat & Polar.EquipTool)
-- ==============================================================================
local function getSE()
    return Leviathan._seaEvents or getgenv().PolarSeaEvents or Polar.SeaEvents
end

local function getCharacter()
    local char = LocalPlayer and LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    return char, hrp, hum
end

local function getWaterY(x, z)
    local se = getSE()
    if se and se.Util and type(se.Util.GetWaterHeight) == "function" then
        local ok, wy = pcall(se.Util.GetWaterHeight, x, z)
        if ok and type(wy) == "number" then return wy end
    end
    return 0
end

local function notify(title, text, dur)
    if type(Polar.Notify) == "function" then
        pcall(Polar.Notify, title, text, dur or 3.5)
    end
end

local function invokeCommF(...)
    local remotes = ReplicatedStorage:FindFirstChild("Remotes")
    local commF = remotes and remotes:FindFirstChild("CommF_")
    if not commF then return false, nil end
    return pcall(commF.InvokeServer, commF, ...)
end

local function getNet()
    local mods = ReplicatedStorage:FindFirstChild("Modules")
    local netMod = mods and mods:FindFirstChild("Net")
    if not netMod then return nil end
    local ok, net = pcall(require, netMod)
    return (ok and net) or nil
end

local function getBoatUtil()
    local util = ReplicatedStorage:FindFirstChild("Util")
    local m = util and util:FindFirstChild("BoatUtil")
    if not m then return nil end
    local ok, res = pcall(require, m)
    return (ok and res) or nil
end

local function getServerSeatUtil()
    local util = ReplicatedStorage:FindFirstChild("Util")
    local m = util and util:FindFirstChild("ServerSeatUtil")
    if not m then return nil end
    local ok, res = pcall(require, m)
    return (ok and res) or nil
end

local function getModelPos(inst)
    if not inst or not inst.Parent then return nil end
    if inst:IsA("BasePart") then return inst.Position end
    if inst:IsA("Model") then
        if inst.PrimaryPart then return inst.PrimaryPart.Position end
        local ok, piv = pcall(function() return inst:GetPivot().Position end)
        if ok and piv then return piv end
    end
    local bp = inst:FindFirstChildWhichIsA("BasePart", true)
    return bp and bp.Position or nil
end

local function stripBodyMovers(hrp)
    local se = getSE()
    if se and se.Boat and type(se.Boat.StripBodyMovers) == "function" then
        pcall(se.Boat.StripBodyMovers, hrp)
        return
    end
    if not hrp then return end
    local movers = {
        BodyVelocity = true, BodyPosition = true, BodyGyro = true,
        BodyAngularVelocity = true, BodyForce = true, BodyThrust = true,
        LinearVelocity = true, AngularVelocity = true, AlignPosition = true,
        AlignOrientation = true, VectorForce = true, LineForce = true, Torque = true,
    }
    for _, ch in ipairs(hrp:GetChildren()) do
        if movers[ch.ClassName] then
            pcall(function() ch:Destroy() end)
        end
    end
end

local function safeMoveTo(cf)
    local se = getSE()
    if se and se.Util and type(se.Util.SafeMoveTo) == "function" then
        pcall(se.Util.SafeMoveTo, cf)
        return
    end
    local _, hrp = getCharacter()
    if not hrp or not cf then return end
    if Polar.Teleport and type(Polar.Teleport.To) == "function" and (hrp.Position - cf.Position).Magnitude > 22 then
        pcall(Polar.Teleport.To, Polar.Teleport, cf)
    else
        pcall(function()
            hrp.CFrame = cf
            hrp.AssemblyLinearVelocity = Vector3.zero
            hrp.AssemblyAngularVelocity = Vector3.zero
        end)
    end
end

-- ==============================================================================
-- 1. FOG & GRAVITY DIAGNOSTICS (WeatherStuff + Movement + Swim)
-- ==============================================================================
local Environment = {}

function Environment.GetFogAndGravityState()
    local ll = Lighting:FindFirstChild("LightingLayers")
    local fogIntensity = 0
    if ll then
        for _, ch in ipairs(ll:GetChildren()) do
            if ch.Name == "LeviathanFog" then
                local iv = ch:FindFirstChild("Intensity")
                if iv and iv:IsA("NumberValue") and iv.Value > fogIntensity then
                    fogIntensity = iv.Value
                end
            end
        end
    end

    local inZone = false
    local zonePos, zoneRadius = nil, nil
    local wo = Workspace:FindFirstChild("_WorldOrigin")
    local lz = wo and wo:FindFirstChild("LightingZones")
    local _, hrp = getCharacter()
    if lz then
        for _, ch in ipairs(lz:GetChildren()) do
            if ch.Name == "Leviathan" and ch:IsA("BasePart") then
                local rad = tonumber(ch:GetAttribute("Radius")) or 0
                if hrp and rad > 0 then
                    local dx = hrp.Position.X - ch.Position.X
                    local dz = hrp.Position.Z - ch.Position.Z
                    if math.sqrt(dx * dx + dz * dz) <= rad then
                        inZone = true
                        zonePos = ch.Position
                        zoneRadius = rad
                    end
                end
            end
        end
    end

    local seaTheme = Workspace.Terrain and Workspace.Terrain:GetAttribute("SeaTheme") or "Default"
    return {
        fogIntensity = fogIntensity,
        inLeviathanFog = fogIntensity > 0,
        inLeviathanZone = inZone,
        zonePos = zonePos,
        zoneRadius = zoneRadius,
        seaTheme = seaTheme,
        gravity = Workspace.Gravity,
        elevatedGravity = Workspace.Gravity > (DATA.GRAVITY.NORMAL + 1),
    }
end

Leviathan.Environment = Environment

-- ==============================================================================
-- 2. SPY, FROZEN DIMENSION & LEVIATHAN GATE (DialoguesList + SeaChart.Isles)
-- ==============================================================================
local SpyGate = {}

function SpyGate.GetFragments()
    local data = LocalPlayer and LocalPlayer:FindFirstChild("Data")
    local frags = data and data:FindFirstChild("Fragments")
    return frags and tonumber(frags.Value) or nil
end

function SpyGate.GetSeaEventsCleared()
    local data = LocalPlayer and LocalPlayer:FindFirstChild("Data")
    local sec = data and data:FindFirstChild("SeaEventsCleared")
    return sec and tonumber(sec.Value) or nil
end

local function persistCooldownCache()
    _cdCacheAll[_myUid] = {
        onSpyCooldown = State.OnSpyCooldown,
        baselineCleared = State.CooldownBaselineCleared,
        triggerReason = State.CooldownTriggerReason,
        startedAt = State.CooldownStartedAt,
        lastHuntCompletedAt = State.LastHuntCompletedAt,
    }
end

function SpyGate.MarkCooldownStarted(reason, forceReset)
    if State.OnSpyCooldown and not forceReset then
        return false, "already_tracking"
    end
    local cur = SpyGate.GetSeaEventsCleared()
    State.OnSpyCooldown = true
    State.CooldownBaselineCleared = cur
    State.CooldownTriggerReason = tostring(reason or "unknown")
    State.CooldownStartedAt = os.time()
    State.HuntCooldownNoted = true
    persistCooldownCache()
    return true, cur
end

function SpyGate.ClearCooldown()
    State.OnSpyCooldown = false
    State.CooldownBaselineCleared = nil
    State.CooldownTriggerReason = "none"
    State.CooldownStartedAt = 0
    State.HuntCooldownNoted = false
    persistCooldownCache()
end

function SpyGate.OnSeaEventsClearedChanged(newValue)
    if not State.OnSpyCooldown then return end
    local cur = tonumber(newValue) or SpyGate.GetSeaEventsCleared()
    if cur == nil or State.CooldownBaselineCleared == nil then return end
    local done = math.max(0, cur - State.CooldownBaselineCleared)
    local target = tonumber(Config.CooldownTargetEvents) or DATA.SPY_COOLDOWN_SEA_EVENTS
    if done >= target then
        notify("Leviathan", string.format("Ya completaste %d/%d eventos marinos desde el cooldown; vuelve a consultar al Spy.", done, target), 5)
    end
end

function SpyGate.GetCooldownStatus()
    -- Server-client boundary (PlaceVersion 478):
    --   - Exposed & replicated: LocalPlayer.Data.SeaEventsCleared (lifetime total) + InfoLeviathan("1") == -1.
    --   - Server-side only: separate post-Leviathan cooldown counter (wiki/server rule: ~20 defeated Sea 3 events).
    local totalCleared = SpyGate.GetSeaEventsCleared()
    local target = tonumber(Config.CooldownTargetEvents) or DATA.SPY_COOLDOWN_SEA_EVENTS
    local doneSince = 0
    if State.OnSpyCooldown and totalCleared ~= nil and State.CooldownBaselineCleared ~= nil then
        doneSince = math.max(0, totalCleared - State.CooldownBaselineCleared)
    end
    local remaining = State.OnSpyCooldown and math.max(0, target - doneSince) or 0
    local readyToRecheck = State.OnSpyCooldown and (doneSince >= target)
    local nowT = os.time()
    return {
        onCooldown = State.OnSpyCooldown,
        serverCounterExposed = false,
        seaEventsClearedTotal = totalCleared,
        baselineCleared = State.CooldownBaselineCleared,
        eventsClearedSinceCooldown = doneSince,
        targetEvents = target,
        eventsRemaining = remaining,
        readyToRecheckSpy = readyToRecheck,
        tikiShipwrightDoorUnlocked = (totalCleared ~= nil and totalCleared >= DATA.TIKI_DOOR_SEA_EVENTS) or false,
        triggerReason = State.CooldownTriggerReason,
        cooldownStartedAt = State.CooldownStartedAt,
        secondsSinceStart = (State.CooldownStartedAt > 0) and math.max(0, nowT - State.CooldownStartedAt) or nil,
        lastHuntCompletedAt = State.LastHuntCompletedAt,
        secondsSinceLastHunt = (State.LastHuntCompletedAt > 0) and math.max(0, nowT - State.LastHuntCompletedAt) or nil,
        spyClue = State.SpyClue,
        spyUnknown = (State.SpyClue == -1),
        bribeCount = State.BribeCount,
        fragments = SpyGate.GetFragments(),
    }
end

function SpyGate.ShouldBribe()
    if State.OnSpyCooldown or (State.SpyLastCheckedAt > 0 and State.SpyClue == -1) then
        return false, "spy_cooldown" -- DialoguesList.Spy hides Bribe when key == -1
    end
    if State.SpyLastCheckedAt == 0 then
        return false, "check_spy_first"
    end
    if State.SpyClue >= 5 then
        return false, "already_active"
    end
    local frags = SpyGate.GetFragments()
    if frags ~= nil and frags < DATA.SPY_BRIBE_FRAGMENTS then
        return false, "no_fragments"
    end
    return true, "ok"
end

function SpyGate.CheckSpy()
    if not isUnlocked() then return false, "locked" end
    local ok, code = invokeCommF("InfoLeviathan", "1")
    if not ok then return false, "remote_error" end
    local n = tonumber(code) or -1
    State.SpyClue = n
    State.SpyLastCheckedAt = os.time()
    State.SpyText = DATA.SPY_CLUES[n] or ("Codigo: " .. tostring(code))
    if n == -1 then
        SpyGate.MarkCooldownStarted("spy_minus_1", false)
    elseif n >= 1 then
        SpyGate.ClearCooldown()
    end
    return true, n, State.SpyText, SpyGate.GetCooldownStatus()
end

function SpyGate.BribeSpy()
    if not isUnlocked() then return false, "locked" end
    local can, reason = SpyGate.ShouldBribe()
    if not can then return false, reason, State.SpyText end
    local ok, code = invokeCommF("InfoLeviathan", "2")
    if not ok then return false, "remote_error" end
    if code == 0 then
        State.SpyText = "Fragmentos insuficientes (1500)."
        return false, "no_fragments", State.SpyText
    end
    State.BribeCount = (State.BribeCount or 0) + 1
    local n = tonumber(code) or -1
    State.SpyClue = n
    State.SpyLastCheckedAt = os.time()
    State.SpyText = DATA.SPY_CLUES[n] or ("Codigo: " .. tostring(code))
    return true, n, State.SpyText
end

-- ==============================================================================
-- 2B. ALLIANCE / CREW READINESS (AllianceUtil + Allies.useRoster + Allies.Card)
-- ==============================================================================
local Crew = {}

function Crew.GetAllianceStatus(minRequired)
    local req = tonumber(minRequired) or Config.MinAlliesForGate or DATA.MIN_ALLIES_FOR_GATE
    local marinesTeam = Teams:FindFirstChild("Marines")
    local piratesTeam = Teams:FindFirstChild("Pirates")
    local myTeam = LocalPlayer and LocalPlayer.Team or nil
    local isMarine = (marinesTeam ~= nil and myTeam == marinesTeam)

    local allies, pending, incoming, invitable = {}, {}, {}, {}
    local myName = LocalPlayer and LocalPlayer.Name or ""
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LocalPlayer then
            local mutualAlly = (p:HasTag("Ally" .. myName) and LocalPlayer:HasTag("Ally" .. p.Name))
            local marineAlly = (isMarine and p.Team == marinesTeam)
            if mutualAlly or marineAlly then
                table.insert(allies, p.Name)
            elseif LocalPlayer:HasTag("Requested" .. p.Name) then
                table.insert(incoming, p.Name)
            elseif p:HasTag("Requested" .. myName) then
                table.insert(pending, p.Name)
            elseif piratesTeam == nil or p.Team == piratesTeam then
                table.insert(invitable, p.Name)
            end
        end
    end

    local totalWithSelf = 1 + #allies
    return {
        team = myTeam and myTeam.Name or "None",
        allies = allies,
        allyCount = #allies,
        totalWithSelf = totalWithSelf,
        minRequired = req,
        ready = (totalWithSelf >= req),
        missing = math.max(0, req - totalWithSelf),
        incomingRequests = incoming,
        pendingInvites = pending,
        invitablePlayers = invitable,
        serverPlayers = #Players:GetPlayers(),
    }
end

function Crew.InvitePlayer(playerName)
    if not isUnlocked() then return false, "locked" end
    if type(playerName) ~= "string" or playerName == "" then return false, "bad_name" end
    local ok, res = invokeCommF("InviteAlly", playerName)
    return ok and res == true, ok and res or "remote_error"
end

function Crew.AcceptAllRequests()
    if not isUnlocked() then return false, "locked" end
    local st = Crew.GetAllianceStatus()
    local accepted = 0
    for _, name in ipairs(st.incomingRequests) do
        local ok, res = invokeCommF("AcceptAlly", name)
        if ok and res == true then
            accepted = accepted + 1
        end
    end
    return accepted > 0, accepted
end

function Crew.InviteAllPirates()
    if not isUnlocked() then return false, "locked" end
    local st = Crew.GetAllianceStatus()
    if st.team ~= "Pirates" then return false, "not_pirate" end
    local sent = 0
    for _, name in ipairs(st.invitablePlayers) do
        local ok, res = invokeCommF("InviteAlly", name)
        if ok and res == true then
            sent = sent + 1
        end
    end
    return sent > 0, sent
end

Leviathan.Crew = Crew

function SpyGate.OpenGate()
    if not isUnlocked() then return false, "locked" end
    local crewInfo = Crew.GetAllianceStatus()
    if not crewInfo.ready then
        State.GateResult = string.format("Aliados insuficientes en cliente (%d/%d, faltan %d); probando servidor...", crewInfo.totalWithSelf, crewInfo.minRequired, crewInfo.missing)
    end
    local ok, r1, r2 = invokeCommF("OpenLeviathanGate")
    if not ok then return false, "remote_error" end
    if r1 then
        State.GateResult = "Puerta abierta."
        return true, r1, State.GateResult
    end
    local msg = DATA.GATE_ERRORS[r2] or string.format("Necesitas mas aliados (%d/%d en cliente).", crewInfo.totalWithSelf, crewInfo.minRequired)
    State.GateResult = msg
    return false, r2, msg
end

function SpyGate.GetFrozenWatcher()
    local wsNpcs = Workspace:FindFirstChild("NPCs")
    if wsNpcs then
        local npc = wsNpcs:FindFirstChild("Frozen Watcher")
        if npc then return npc, getModelPos(npc) end
    end
    local rsNpcs = ReplicatedStorage:FindFirstChild("NPCs")
    if rsNpcs then
        local npc = rsNpcs:FindFirstChild("Frozen Watcher")
        if npc then return npc, getModelPos(npc) end
    end
    return nil, nil
end

function SpyGate.GetFrozenDimensionPos()
    local map = Workspace:FindFirstChild("Map")
    if map then
        local fd = map:FindFirstChild("Frozen Dimension")
        local p = getModelPos(fd)
        if p then return p, fd end
    end
    local se = getSE()
    if se and se.Util and type(se.Util.GetIslandPosition) == "function" then
        local ok, p, inst = pcall(se.Util.GetIslandPosition, "Frozen Dimension", "Frozen")
        if ok and p then return p, inst end
    end
    local si = ReplicatedStorage:FindFirstChild("SeaImposters")
    if si then
        for _, ch in ipairs(si:GetChildren()) do
            if ch:GetAttribute("Sheet") == "LeviathanGate" then
                local pv = ch:GetAttribute("Pivot")
                if typeof(pv) == "CFrame" then
                    return pv.Position, ch
                end
            end
        end
    end
    return nil, nil
end

function SpyGate.GoToFrozenDimension()
    if not isUnlocked() then return false, "locked" end
    local p = SpyGate.GetFrozenDimensionPos()
    if not p then return false, "not_found" end
    safeMoveTo(CFrame.new(p + Vector3.new(0, 35, 0)))
    return true, p
end

Leviathan.SpyGate = SpyGate

-- ==============================================================================
-- 3. DESTINATION NAVIGATION: TIKI OUTPOST & HYDRA ISLAND (+ FrozenEventActive)
-- ==============================================================================
local Navigation = {}

function Navigation.GetDestinationInfo(destName)
    local key = (destName == "Hydra Island") and "Hydra Island" or "Tiki Outpost"
    local base = DATA.DESTINATIONS[key]
    local targetPos = base.dropoff
    local targetInst = nil

    if key == "Tiki Outpost" then
        local map = Workspace:FindFirstChild("Map")
        local tiki = map and map:FindFirstChild("TikiOutpost")
        local hd = tiki and tiki:FindFirstChild("HeartDropoff")
        local part = hd and hd:FindFirstChild("HeartDropoff")
        if part and part:IsA("BasePart") then
            targetPos = part.Position
            targetInst = part
        end
    else
        -- Pick closest verified coastal BoatSpawn on Hydra Island to current position
        local _, hrp = getCharacter()
        local refPos = hrp and hrp.Position or base.dropoff
        local bestD = math.huge
        for _, dockPos in ipairs(base.docks) do
            local d = math.sqrt((dockPos.X - refPos.X) ^ 2 + (dockPos.Z - refPos.Z) ^ 2)
            if d < bestD then
                bestD = d
                targetPos = dockPos
            end
        end
    end

    return {
        name = key,
        pos = targetPos,
        center = base.center,
        dojo = base.dojo,
        docks = base.docks,
        arriveRadius = base.arriveRadius,
        instance = targetInst,
    }
end

function Navigation.SailTo(destName, boatOverride)
    if not isUnlocked() then return false, "locked" end
    local info = Navigation.GetDestinationInfo(destName)
    local se = getSE()
    if not se or not se.Boat then return false, "no_boat_api" end
    local driven = boatOverride or se.Boat.GetDrivenBoat()
    if not driven then return false, "no_driven_boat" end
    local root = se.Boat.GetHelm(driven) or driven.PrimaryPart
    if not root then return false, "no_root" end

    local dx = info.pos.X - root.Position.X
    local dz = info.pos.Z - root.Position.Z
    local dist = math.sqrt(dx * dx + dz * dz)
    if dist <= info.arriveRadius then
        se.State.SailThrottle = 0
        se.State.SailSteer = 0
        State.Status = "Llegada: " .. info.name
        return true, "arrived", dist
    end

    if se.Hazards and se.Hazards.Nav and type(se.Hazards.Nav.Plan) == "function" then
        local tel = se.Boat.GetSailingTelemetry and se.Boat.GetSailingTelemetry() or nil
        local plan = se.Hazards.Nav.Plan(driven, root, dx / dist, dz / dist, tel)
        se.State.SailThrottle = plan.throttle
        se.State.SailSteer = plan.steer
        if se.Boat.InstallInputHook then pcall(se.Boat.InstallInputHook) end
        State.Status = string.format("Navegando a %s (%.0f st)", info.name, dist)
        return true, "sailing", dist
    end
    return false, "no_nav"
end

function Navigation.GoToTiki()
    if not isUnlocked() then return false, "locked" end
    return Navigation.SailTo("Tiki Outpost")
end

function Navigation.GoToHydra()
    if not isUnlocked() then return false, "locked" end
    return Navigation.SailTo("Hydra Island")
end

function Navigation.TeleportToHydraDojo()
    if not isUnlocked() then return false, "locked" end
    local dojo = DATA.DESTINATIONS["Hydra Island"].dojo
    safeMoveTo(CFrame.new(dojo + Vector3.new(0, 6, 0)))
    return true, dojo
end

function Navigation.GetHydraFrozenState()
    local map = Workspace:FindFirstChild("Map")
    local waterfall = map and map:FindFirstChild("Waterfall")
    local frozen = waterfall and waterfall:FindFirstChild("FrozenEventActive") ~= nil or false
    State.HydraFrozen = frozen
    local lanterns = {}
    local islModel = waterfall and waterfall:FindFirstChild("IslandModel")
    local dojoAdd = islModel and islModel:FindFirstChild("DojoAddition")
    if dojoAdd then
        for _, colorName in ipairs(DATA.HYDRA_LANTERNS) do
            local m = dojoAdd:FindFirstChild(colorName)
            if m then
                table.insert(lanterns, {
                    name = colorName,
                    model = m,
                    lit = m:GetAttribute("Lit") == true,
                    interactable = m:GetAttribute("Interactable") ~= false,
                    pos = getModelPos(m),
                })
            end
        end
    end
    return {
        streamed = waterfall ~= nil,
        frozenEventActive = frozen,
        lanterns = lanterns,
    }
end

function Navigation.IgniteHydraLanterns()
    if not isUnlocked() then return false, "locked" end
    local st = Navigation.GetHydraFrozenState()
    if not st.frozenEventActive then return false, "not_frozen" end
    local hydraClient = Workspace:FindFirstChild("HydraIslandClient")
    local rf = hydraClient and hydraClient:FindFirstChild("RemoteFunction")
    if not rf then return false, "no_remote" end
    local okProg, prog = pcall(rf.InvokeServer, rf, "progress")
    if okProg and type(prog) == "table" and prog.complete == true then
        return true, "already_complete"
    end
    local ignited = 0
    for _, l in ipairs(st.lanterns) do
        if not l.lit and l.interactable and l.pos then
            safeMoveTo(CFrame.new(l.pos + Vector3.new(0, 4, 0)))
            local ok, res = pcall(rf.InvokeServer, rf, "Ignite", l.model)
            if ok and res then
                ignited = ignited + 1
                if res == 2 then
                    return true, "door_opened"
                end
            end
        end
    end
    return ignited > 0, ignited
end

Leviathan.Navigation = Navigation

-- ==============================================================================
-- 4. ENTITY, SEGMENT ("COLAS") & IMMUNITY TRACKER (workspace.SeaBeasts + SegmentHit)
-- ==============================================================================
local Targets = {}

function Targets.MarkImmune(model, duration)
    if not model or typeof(model) ~= "Instance" then return end
    State.ImmuneUntil[model] = os.clock() + (tonumber(duration) or DATA.IMMUNE_PULSE_SEC)
end

function Targets.IsImmune(model)
    if not model then return false end
    local exp = State.ImmuneUntil[model]
    return exp ~= nil and os.clock() < exp
end

function Targets.GetBestAttackPart(model, myPos)
    if not model or not model.Parent then return nil end
    local bestPart, bestDist = nil, math.huge

    -- Priority 1: verified CanQuery=true hitboxes "1".."9" (HitboxJoint1..9)
    for _, pName in ipairs(DATA.HITBOX_PARTS) do
        local p = model:FindFirstChild(pName)
        if p and p:IsA("BasePart") and p.CanQuery then
            local d = myPos and (p.Position - myPos).Magnitude or 0
            if d < bestDist then
                bestDist = d
                bestPart = p
            end
        end
    end
    if bestPart then return bestPart end

    -- Priority 2: mesh fallback parts (eye, teeth, Fin, Leviathan body, etc.)
    for _, pName in ipairs(DATA.MESH_FALLBACK_PARTS) do
        local p = model:FindFirstChild(pName)
        if p and p:IsA("BasePart") then
            local d = myPos and (p.Position - myPos).Magnitude or 0
            if d < bestDist then
                bestDist = d
                bestPart = p
            end
        end
    end
    if bestPart then return bestPart end

    if Polar.Combat and type(Polar.Combat.GetValidHitPart) == "function" then
        local ok, p = pcall(Polar.Combat.GetValidHitPart, Polar.Combat, model)
        if ok and p then return p end
    end
    return model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
end

function Targets.GetEntityHealth(model)
    if not model or not model.Parent then return 0, 0 end
    if model:GetAttribute("Act") == "Death" then return 0, 0 end
    local hum = model:FindFirstChildOfClass("Humanoid")
    if hum then
        return hum.Health, hum.MaxHealth
    end
    local hpVal = model:FindFirstChild("Health")
    if hpVal and (hpVal:IsA("NumberValue") or hpVal:IsA("IntValue")) then
        return hpVal.Value, (tonumber(model:GetAttribute("MaxHealth")) or hpVal.Value)
    end
    local attrHp = tonumber(model:GetAttribute("Health")) or 0
    local attrMax = tonumber(model:GetAttribute("MaxHealth")) or attrHp
    return attrHp, attrMax
end

function Targets.GetActiveEntities(maxRange)
    local _, hrp = getCharacter()
    local myPos = hrp and hrp.Position or Vector3.zero
    local range = maxRange or Config.EventRange
    local main, segments = nil, {}

    local sbFolder = Workspace:FindFirstChild("SeaBeasts")
    if not sbFolder then return nil, segments end

    for _, child in ipairs(sbFolder:GetChildren()) do
        if child:IsA("Model") and string.find(child.Name, "Leviathan", 1, true) then
            local hp, maxHp = Targets.GetEntityHealth(child)
            local healthEnabled = child:GetAttribute("HealthEnabled")
            if hp > 0 and healthEnabled ~= false then
                local part = Targets.GetBestAttackPart(child, myPos)
                if part then
                    local dist = (part.Position - myPos).Magnitude
                    if dist <= range then
                        local segOf = child:FindFirstChild("SegmentOf")
                        local info = {
                            model = child,
                            part = part,
                            aimPart = child:FindFirstChild("HumanoidRootPart") or part,
                            pos = part.Position,
                            hp = hp,
                            maxHp = maxHp,
                            dist = dist,
                            isSegment = segOf ~= nil,
                            parentBoss = segOf and segOf:IsA("ObjectValue") and segOf.Value or nil,
                            immune = Targets.IsImmune(child),
                            name = child.Name,
                            category = "Leviathan",
                        }
                        if info.isSegment then
                            table.insert(segments, info)
                        else
                            main = info
                        end
                    end
                end
            end
        end
    end

    table.sort(segments, function(a, b)
        if a.immune ~= b.immune then return not a.immune end
        if math.abs(a.hp - b.hp) > 15000 then return a.hp < b.hp end
        return a.dist < b.dist
    end)

    State.MainUnlocked = (#segments == 0 and main ~= nil and not main.immune)
    return main, segments
end

function Targets.PickTarget(maxRange)
    local main, segments = Targets.GetActiveEntities(maxRange)
    -- Phase 1: clear all vulnerable segments ("colas") first
    if Config.PreferSegmentsFirst and #segments > 0 then
        for _, seg in ipairs(segments) do
            if not (Config.RespectImmuneF and seg.immune) then
                return seg, main, segments
            end
        end
    end
    -- Phase 2: once segments are defeated (or all briefly immune), focus main Leviathan
    if main and not (Config.RespectImmuneF and main.immune) then
        return main, main, segments
    end
    if segments[1] then return segments[1], main, segments end
    return main, main, segments
end

Leviathan.Targets = Targets

-- ==============================================================================
-- 5. TELEGRAPHS, EFFECT.BINDABLE & DODGE ENGINE (FreezeBlast/IceWave/Tornado)
-- ==============================================================================
local Dodge = {}

local function pruneExpiredHazards(now)
    for i = #State.ActiveBeams, 1, -1 do
        if now >= State.ActiveBeams[i].expireAt then
            table.remove(State.ActiveBeams, i)
        end
    end
    for i = #State.ActiveWaves, 1, -1 do
        if now >= State.ActiveWaves[i].expireAt then
            table.remove(State.ActiveWaves, i)
        end
    end
    for part in pairs(State.ActiveTornadoes) do
        if not part or not part.Parent then
            State.ActiveTornadoes[part] = nil
        end
    end
    if now >= State.TailBubbleUntil then
        State.TailBubblePos = nil
    end
    if now >= State.MouthChargeUntil then
        State.MouthChargePos = nil
    end
end

function Dodge.HandleEffect(effName, data)
    if not isUnlocked() or not Config.Enabled then return end
    if type(effName) ~= "string" or type(data) ~= "table" then return end
    if not string.find(effName, "Leviathan", 1, true) then return end

    local now = os.clock()
    if effName == "Leviathan.ImmuneF" then
        if typeof(data.Model) == "Instance" then
            Targets.MarkImmune(data.Model, DATA.IMMUNE_PULSE_SEC)
        end
    elseif effName == "Leviathan.FreezeBlast" then
        local id = data.ID
        if id == 0 and typeof(data.TeleportCFrame) == "CFrame" then
            State.DiveDestPos = data.TeleportCFrame.Position
            State.DiveTelegraphUntil = now + 2.5
        elseif id == 1 and Config.DodgeFreezeBlast then
            local cf = data.SpawnCF
            if data.SpawnPart and typeof(data.SpawnPart) == "Instance" and data.SpawnPart:IsA("BasePart") then
                cf = data.SpawnPart.CFrame
                if typeof(data.SpawnOffset) == "CFrame" then cf = cf * data.SpawnOffset end
            end
            local chargeTime = math.clamp(tonumber(data.ChargeTime) or 1.5, 0.4, 5.0)
            State.MouthChargePos = typeof(cf) == "CFrame" and cf.Position or nil
            State.MouthChargeUntil = now + chargeTime + 0.35
        elseif id == 2 and Config.DodgeFreezeBlast then
            local cf = data.SpawnCF
            if data.SpawnPart and typeof(data.SpawnPart) == "Instance" and data.SpawnPart:IsA("BasePart") then
                cf = data.SpawnPart.CFrame
                if typeof(data.SpawnOffset) == "CFrame" then cf = cf * data.SpawnOffset end
            end
            if typeof(cf) == "CFrame" then
                local dur = math.clamp(tonumber(data.Duration) or 2.2, 0.4, 6.0)
                local dist = math.clamp(tonumber(data.Distance) or 650, 120, 1600)
                local halfW = math.clamp((tonumber(data.Width) or 18) * 1.45 + 18, 28, 120)
                table.insert(State.ActiveBeams, {
                    origin = cf.Position,
                    dir = cf.LookVector,
                    dist = dist,
                    halfWidth = halfW,
                    expireAt = now + dur + DATA.BEAM_SHAFT.THIN,
                    targetVal = data.Object,
                })
            end
        elseif id == 4 and Config.DodgeFreezeBlast and typeof(data.ImpactPosition) == "Vector3" then
            local sc = math.clamp(tonumber(data.Scaler) or 1, 0.5, 3.0)
            table.insert(State.ActiveWaves, {
                pos = data.ImpactPosition,
                radius = 75 * sc + 35,
                expireAt = now + math.clamp(tonumber(data.IceDuration) or 1.5, 0.6, 3.0),
                kind = "FreezeImpact",
            })
        end
    elseif effName == "Leviathan.IceWave" then
        local id = data.ID
        if id == 0 and Config.DodgeTailSwipe and typeof(data.CFrame) == "CFrame" then
            State.TailBubblePos = (data.CFrame * CFrame.new(0, 0, 300)).Position
            State.TailBubbleUntil = now + 4.8
        elseif id == 1 and Config.DodgeIceWave and typeof(data.CFrame) == "CFrame" then
            local rad = math.clamp(tonumber(data.Radius) or 160, 60, 480)
            local life = math.clamp(tonumber(data.Lifetime) or 2.0, 0.6, 5.0)
            table.insert(State.ActiveWaves, {
                pos = data.CFrame.Position,
                radius = rad + 30,
                expireAt = now + life,
                kind = "IceWave",
            })
        elseif id == 3 then
            for i = #State.ActiveWaves, 1, -1 do
                if State.ActiveWaves[i].kind == "IceWave" then
                    table.remove(State.ActiveWaves, i)
                end
            end
        end
    elseif effName == "Leviathan.IceWave2" then
        if data.ID == 1 and Config.DodgeIceWave and typeof(data.CFrame) == "CFrame" then
            local rad = math.clamp(tonumber(data.Radius) or 140, 60, 420)
            local life = math.clamp(tonumber(data.Lifetime) or 1.8, 0.6, 4.5)
            table.insert(State.ActiveWaves, {
                pos = data.CFrame.Position,
                radius = rad + 25,
                expireAt = now + life,
                kind = "IceWave2",
            })
        end
    elseif effName == "Leviathan.Tornado" then
        if data.ID == 3 then
            table.clear(State.ActiveTornadoes)
        elseif Config.DodgeTornado and typeof(data.Part) == "Instance" and data.Part:IsA("BasePart") then
            State.ActiveTornadoes[data.Part] = true
        end
    end
end

function Dodge.WatchAnimator(model)
    if not isUnlocked() or not model then return end
    local hum = model:FindFirstChildOfClass("Humanoid")
    local anim = hum and hum:FindFirstChildOfClass("Animator")
    if not anim or State.WatchedAnims[anim] then return end
    State.WatchedAnims[anim] = anim.AnimationPlayed:Connect(function(track)
        if not isUnlocked() or not Config.Enabled then return end
        local id = track.Animation and tostring(track.Animation.AnimationId or "") or ""
        local pos = getModelPos(model)
        local now = os.clock()
        if id == DATA.ANIMS.Blast and Config.DodgeFreezeBlast then
            State.MouthChargePos = pos
            State.MouthChargeUntil = math.max(State.MouthChargeUntil, now + 1.8)
        elseif id == DATA.ANIMS.TailSwipe and Config.DodgeTailSwipe and pos then
            State.TailBubblePos = pos
            State.TailBubbleUntil = math.max(State.TailBubbleUntil, now + 1.9)
        elseif id == DATA.ANIMS.TornadoRoar and Config.DodgeTornado and pos then
            table.insert(State.ActiveWaves, {
                pos = pos,
                radius = 120,
                expireAt = now + 1.8,
                kind = "TornadoRoar",
            })
        elseif id == DATA.ANIMS.FastDive and pos then
            State.DiveTelegraphUntil = math.max(State.DiveTelegraphUntil, now + 1.5)
        end
    end)
end

local function distanceToSegment(p, a, b)
    local ab = b - a
    local lenSq = ab:Dot(ab)
    if lenSq <= 0.001 then return (p - a).Magnitude, a end
    local t = math.clamp((p - a):Dot(ab) / lenSq, 0, 1)
    local closest = a + ab * t
    return (p - closest).Magnitude, closest
end

function Dodge.ComputeSafePosition(targetInfo, hrpPos, waterY)
    local now = os.clock()
    pruneExpiredHazards(now)

    local tPos = targetInfo.pos
    local baseH = math.clamp(Config.HoverHeight or 52, 30, 88)
    local desired = Vector3.new(tPos.X, math.max(tPos.Y, waterY) + baseH, tPos.Z)
    local dodging = false
    local reason = targetInfo.isSegment and "Cola" or "Boss"

    -- 1. Active FreezeBlast beam ray evasion (perpendicular lateral + lift)
    if Config.DodgeFreezeBlast then
        for _, b in ipairs(State.ActiveBeams) do
            local dir = b.dir
            if b.targetVal and typeof(b.targetVal) == "Instance" and b.targetVal:IsA("Vector3Value") and b.targetVal.Value.Magnitude > 1 then
                local delta = b.targetVal.Value - b.origin
                if delta.Magnitude > 1 then dir = delta.Unit end
            end
            local bEnd = b.origin + dir * b.dist
            local dist, closest = distanceToSegment(desired, b.origin, bEnd)
            if dist <= b.halfWidth then
                local away = desired - closest
                local perp = Vector3.new(-dir.Z, 0, dir.X)
                if perp.Magnitude < 0.05 then perp = Vector3.new(1, 0, 0) else perp = perp.Unit end
                if away:Dot(perp) < 0 then perp = -perp end
                desired = Vector3.new(
                    desired.X + perp.X * (b.halfWidth + 36),
                    math.min(math.max(waterY, tPos.Y) + 145, waterY + 455),
                    desired.Z + perp.Z * (b.halfWidth + 36)
                )
                dodging = true
                reason = "Dodge: FreezeBlast"
            end
        end
        if now < State.MouthChargeUntil and State.MouthChargePos and not dodging then
            local away = Vector3.new(desired.X - State.MouthChargePos.X, 0, desired.Z - State.MouthChargePos.Z)
            local side = (away.Magnitude > 1) and Vector3.new(-away.Z, 0, away.X).Unit or Vector3.new(1, 0, 0)
            desired = desired + side * 52 + Vector3.new(0, 48, 0)
            dodging = true
            reason = "Dodge: MouthCharge"
        end
    end

    -- 2. Active IceWave / FreezeImpact / TailBubble avoidance
    if Config.DodgeIceWave then
        for _, w in ipairs(State.ActiveWaves) do
            local dx = desired.X - w.pos.X
            local dz = desired.Z - w.pos.Z
            local horiz = math.sqrt(dx * dx + dz * dz)
            if horiz <= w.radius and (desired.Y - waterY) < 120 then
                desired = Vector3.new(desired.X, math.max(desired.Y, waterY + 135), desired.Z)
                dodging = true
                reason = "Dodge: " .. w.kind
            end
        end
    end
    if Config.DodgeTailSwipe and State.TailBubblePos and now < State.TailBubbleUntil then
        local dx = desired.X - State.TailBubblePos.X
        local dz = desired.Z - State.TailBubblePos.Z
        if math.sqrt(dx * dx + dz * dz) <= 170 then
            local dir = (dx * dx + dz * dz > 1) and Vector3.new(dx, 0, dz).Unit or Vector3.new(1, 0, 0)
            desired = Vector3.new(desired.X + dir.X * 65, math.max(desired.Y, waterY + 145), desired.Z + dir.Z * 65)
            dodging = true
            reason = "Dodge: TailSwipe"
        end
    end

    -- 3. Moving icy tornadoes exclusion zone
    if Config.DodgeTornado then
        for part in pairs(State.ActiveTornadoes) do
            if part and part.Parent then
                local dx = desired.X - part.Position.X
                local dz = desired.Z - part.Position.Z
                local d = math.sqrt(dx * dx + dz * dz)
                if d < 105 then
                    local push = (d > 1) and Vector3.new(dx / d, 0, dz / d) or Vector3.new(1, 0, 0)
                    desired = Vector3.new(part.Position.X + push.X * 115, math.max(desired.Y, waterY + 110), part.Position.Z + push.Z * 115)
                    dodging = true
                    reason = "Dodge: Tornado"
                end
            end
        end
    end

    -- Keep altitude under LeviathanFog dynamic gravity ramp (480st) during normal combat
    local maxNormalY = waterY + DATA.GRAVITY.FOG_ALT_THRESHOLD - 20
    if desired.Y > maxNormalY then
        desired = Vector3.new(desired.X, maxNormalY, desired.Z)
    end

    return desired, dodging, reason
end

Leviathan.Dodge = Dodge

-- ==============================================================================
-- 6. BEAST HUNTER DETECTION, HARPOON MOUNTING & FROZEN HEART DELIVERY
-- ==============================================================================
local Heart = {}

function Heart.FindFrozenHeart()
    local map = Workspace:FindFirstChild("Map")
    local fh = map and map:FindFirstChild("FrozenHeart")
    if fh and fh:IsA("Model") then return fh end
    return nil
end

function Heart.GetDropoffPos(destName)
    return Navigation.GetDestinationInfo(destName or Config.HeartDestination).pos
end

function Heart.GetState()
    local fh = Heart.FindFrozenHeart()
    if not fh then
        State.HeartStage = "none"
        return "none", nil
    end
    if fh:GetAttribute("DroppedOff") then
        if State.HeartStage ~= "dropped_off" then
            State.LastHuntCompletedAt = os.time()
            SpyGate.MarkCooldownStarted("heart_dropoff", true)
            notify("Leviathan", "Frozen Heart entregado! Tracking de cooldown (~20 eventos marinos) reiniciado.", 5)
        end
        State.HeartStage = "dropped_off"
        return "dropped_off", fh
    end
    if not fh:FindFirstChild(LocalPlayer.Name) then
        State.HeartStage = "not_eligible"
        return "not_eligible", fh
    end
    local inside = fh:FindFirstChild("Inside")
    if inside and inside:GetAttribute("Harpooned") then
        State.HeartStage = "harpooned_ready_to_tow"
        return "harpooned_ready_to_tow", fh
    end
    State.HeartStage = "ready_to_harpoon"
    return "ready_to_harpoon", fh
end

function Heart.IsBeastHunter(boat)
    if not boat or not boat:IsA("Model") then return false end
    if boat:GetAttribute("NpcShip") == true then return false end
    if boat:GetAttribute("BoatTemplate") == "Beast Hunter" then return true end
    if boat.Name == "Beast Hunter" then return true end
    return boat:FindFirstChild("Harpoon") ~= nil
end

function Heart.IsOwnBoat(boat)
    if not boat then return false end
    local ownerVal = boat:FindFirstChild("Owner")
    if ownerVal then
        local v = ownerVal.Value
        if v == LocalPlayer or tostring(v) == LocalPlayer.Name or tonumber(v) == LocalPlayer.UserId then
            return true
        end
    end
    local ownerId = boat:GetAttribute("OwnerId") or boat:GetAttribute("OwnerUserId")
    if ownerId and tonumber(ownerId) == LocalPlayer.UserId then
        return true
    end
    return false
end

function Heart.FindHarpoonSeat(boat)
    if not boat then return nil, nil end
    local hpModel = boat:FindFirstChild("Harpoon")
    local bu = getBoatUtil()
    local ssu = getServerSeatUtil()

    -- Priority 1: ServerSeat tagged part with ServerSeatRole == "Harpoon"
    if bu and ssu then
        for _, desc in ipairs(boat:GetDescendants()) do
            if ssu.isSeatPart(desc) and bu.getSeatRole(desc) == "Harpoon" then
                return desc, hpModel
            end
        end
    end

    -- Priority 2: Seat child directly inside Beast Hunter.Harpoon model
    if hpModel and hpModel:IsA("Model") then
        local s = hpModel:FindFirstChild("Seat")
        if s and s:IsA("BasePart") then
            return s, hpModel
        end
    end
    return nil, hpModel
end

function Heart.FindBeastHunter(nearPos, maxRange)
    local boatsFolder = Workspace:FindFirstChild("Boats")
    if not boatsFolder then return nil, nil, nil end
    local _, hrp = getCharacter()
    local refPos = nearPos or (hrp and hrp.Position) or Vector3.zero
    local range = maxRange or Config.BoatSearchRange or 2400
    local ssu = getServerSeatUtil()
    local myId = LocalPlayer and LocalPlayer.UserId or 0

    local bestMine, bestMineDist = nil, math.huge
    local bestFree, bestFreeDist = nil, math.huge
    local bestAny, bestAnyDist = nil, math.huge

    for _, boat in ipairs(boatsFolder:GetChildren()) do
        if Heart.IsBeastHunter(boat) then
            local pos = getModelPos(boat)
            if pos then
                local dist = (pos - refPos).Magnitude
                if dist <= range then
                    local seat, hpModel = Heart.FindHarpoonSeat(boat)
                    local occId = (seat and ssu and ssu.getOccupantUserId) and ssu.getOccupantUserId(seat) or nil
                    local usable = seat ~= nil and (occId == nil or occId == myId)
                    if Heart.IsOwnBoat(boat) and dist < bestMineDist then
                        bestMine, bestMineDist = { boat = boat, seat = seat, harpoon = hpModel, dist = dist, mine = true }, dist
                    end
                    if usable and dist < bestFreeDist then
                        bestFree, bestFreeDist = { boat = boat, seat = seat, harpoon = hpModel, dist = dist, mine = Heart.IsOwnBoat(boat) }, dist
                    end
                    if dist < bestAnyDist then
                        bestAny, bestAnyDist = { boat = boat, seat = seat, harpoon = hpModel, dist = dist, mine = Heart.IsOwnBoat(boat) }, dist
                    end
                end
            end
        end
    end

    local pick = bestMine or bestFree or bestAny
    if not pick then return nil, nil, nil end
    State.TargetBoat = pick.boat
    return pick.boat, pick.seat, pick.harpoon
end

function Heart.IsSeatedOnHarpoon(boat)
    local char, _, hum = getCharacter()
    if not char or not hum or not hum.Sit then return false end
    local seat, hpModel = Heart.FindHarpoonSeat(boat)
    if not seat then return false end

    local bu = getBoatUtil()
    if bu and type(bu.isSeatedOn) == "function" then
        local ok, res = pcall(bu.isSeatedOn, char, seat)
        if ok and res == true then return true end
    end
    local cc = char:FindFirstChild("CannonController")
    local cVal = cc and cc:FindFirstChild("Cannon")
    if cVal and cVal:IsA("ObjectValue") and cVal.Value == hpModel then
        return true
    end
    return false
end

function Heart.BoardAndSitHarpoon(boat)
    if not isUnlocked() then return false, "locked" end
    if not boat or not boat.Parent then return false, "no_boat" end
    local char, hrp, hum = getCharacter()
    if not char or not hrp or not hum or hum.Health <= 0 then return false, "no_char" end

    local seat, hpModel = Heart.FindHarpoonSeat(boat)
    if not seat then return false, "no_harpoon_seat" end
    if Heart.IsSeatedOnHarpoon(boat) then return true, "already_seated", hpModel end

    local ssu = getServerSeatUtil()
    local occId = (ssu and ssu.getOccupantUserId) and ssu.getOccupantUserId(seat) or nil
    if occId and occId ~= LocalPlayer.UserId then
        return false, "occupied"
    end

    -- If currently seated on Helm or another seat, stand up cleanly first
    if hum.Sit then
        local net = getNet()
        local remote = (ssu and net) and net:RemoteEvent(ssu.REMOTE_NAME) or nil
        if remote then pcall(remote.FireServer, remote, "Stand", nil) end
        pcall(function() hum.Sit = false end)
        task.wait(0.15)
    end

    -- Critical (LocalSeat.u37): strip ALL force movers BEFORE requesting ServerSeat!
    if Polar.Combat and type(Polar.Combat.ReleaseHover) == "function" then
        pcall(Polar.Combat.ReleaseHover, Polar.Combat)
    end
    stripBodyMovers(hrp)

    local targetCF = seat.CFrame * CFrame.new(0, 3.0, 0)
    if ssu and ssu.isSeatPart(seat) and type(ssu.getSitCFrame) == "function" then
        local ok, cf = pcall(ssu.getSitCFrame, seat, char)
        if ok and typeof(cf) == "CFrame" then targetCF = cf end
    end

    if (hrp.Position - seat.Position).Magnitude > DATA.HARPOON.SEAT_APPROVE_DIST then
        safeMoveTo(targetCF)
        task.wait(0.15)
        stripBodyMovers(hrp)
    else
        pcall(function()
            hrp.CFrame = targetCF
            hrp.AssemblyLinearVelocity = Vector3.zero
            hrp.AssemblyAngularVelocity = Vector3.zero
        end)
    end

    if (os.clock() - (State.LastSeatReqAt or 0)) < 0.8 then
        return false, "seat_cooldown"
    end
    State.LastSeatReqAt = os.clock()

    if ssu and ssu.isSeatPart(seat) then
        local net = getNet()
        local remote = net and net:RemoteEvent(ssu.REMOTE_NAME)
        if not remote then return false, "no_seat_remote" end
        pcall(remote.FireServer, remote, "Sit", seat)
    elseif seat:IsA("Seat") or seat:IsA("VehicleSeat") then
        pcall(seat.Sit, seat, hum)
    end

    local t0 = os.clock()
    while (os.clock() - t0) < 1.2 do
        if Heart.IsSeatedOnHarpoon(boat) then
            return true, "seated", hpModel
        end
        task.wait(0.08)
    end
    return false, "sit_pending", hpModel
end

function Heart.SolveHarpoonAngles(harpoonModel, targetPos)
    if not harpoonModel or not targetPos then return nil, nil, nil end
    local seat = harpoonModel:FindFirstChild("Seat")
    local boatWeld = seat and seat:FindFirstChild("BoatWeld")
    local tubeWeld = seat and seat:FindFirstChild("TubeWeld")
    local part0 = boatWeld and boatWeld.Part0
    local muzzle = tubeWeld and tubeWeld.Part1
    if not part0 or not muzzle then return nil, nil, nil end

    local origin = muzzle.Position
    local dx = targetPos.X - origin.X
    local dz = targetPos.Z - origin.Z
    local dy = targetPos.Y - origin.Y
    local horiz = math.sqrt(dx * dx + dz * dz)
    if horiz < 1 then return nil, nil, nil end

    -- Raw yaw in BoatWeld.Part0 local frame (reports out-of-arc if > +/-65 deg).
    -- NOTE: Harpoon writes BoatWeld.C0 = Angles(0, u31, 0) and C1 = Angles(0, 2*u31, 0),
    -- so Part1 rotates by C0 * C1:Inverse() = Angles(0, -u31, 0).
    -- Matching Cannons.Harpoon & HarpoonChain line 100: u31 = -atan2(-x, -z) = atan2(x, -z).
    local localTarget = part0.CFrame:PointToObjectSpace(targetPos)
    local rawYaw = math.atan2(localTarget.X, -localTarget.Z)
    local outOfArc = math.abs(rawYaw) > DATA.HARPOON.MAX_YAW
    local yaw = math.clamp(rawYaw, DATA.HARPOON.MIN_YAW, DATA.HARPOON.MAX_YAW)

    -- Ballistic pitch solving v=400, g=workspace.Gravity (low-arc root)
    local v = DATA.HARPOON.SPEED
    local g = math.max(Workspace.Gravity, 1)
    local v2 = v * v
    local disc = v2 * v2 - g * (g * horiz * horiz + 2 * dy * v2)
    local pitch = (disc >= 0) and math.atan((v2 - math.sqrt(disc)) / (g * horiz)) or math.atan2(dy, horiz)
    pitch = math.clamp(pitch, DATA.HARPOON.MIN_PITCH, DATA.HARPOON.MAX_PITCH)
    return pitch, yaw, outOfArc
end

function Heart.AimAndFireHarpoon(harpoonModel, targetPos)
    if not isUnlocked() then return false, "locked" end
    if not harpoonModel or not targetPos then return false, "missing_args" end
    if harpoonModel:FindFirstChild("Cooldown") then return false, "cooldown" end
    if (os.clock() - (State.LastHarpoonFireAt or 0)) < 0.6 then return false, "rate_limit" end

    local seat = harpoonModel:FindFirstChild("Seat")
    local boatWeld = seat and seat:FindFirstChild("BoatWeld")
    local cannonWeld = seat and seat:FindFirstChild("CannonWeld")
    if not boatWeld or not cannonWeld then return false, "bad_rig" end

    local pitch, yaw, outOfArc = Heart.SolveHarpoonAngles(harpoonModel, targetPos)
    if not pitch or not yaw then return false, "no_solution" end
    if outOfArc then return false, "align_boat_yaw" end

    pcall(function()
        boatWeld.C0 = CFrame.Angles(0, yaw, 0)
        boatWeld.C1 = CFrame.Angles(0, yaw * 2, 0)
        local lift = math.max(pitch - DATA.HARPOON.PITCH_PIVOT_START, 0) / DATA.HARPOON.PITCH_PIVOT_SPAN * 2.5
        cannonWeld.C0 = CFrame.new(0, lift, 0) * CFrame.Angles(pitch, 0, 0) * CFrame.new(0, 0, -lift / 1.4142135623730951)
    end)

    State.LastHarpoonFireAt = os.clock()
    local ok, fired = invokeCommF("FireHarpoon", pitch, yaw, harpoonModel, Workspace:GetServerTimeNow())
    return ok and fired == true, ok and fired or "remote_error"
end

function Heart.StepGrabAndTow()
    if not isUnlocked() then return false, "locked" end
    local stage, fh = Heart.GetState()
    if stage == "none" or stage == "not_eligible" or stage == "dropped_off" then
        return false, stage
    end

    local fhPos = fh and (fh.PrimaryPart and fh.PrimaryPart.Position or getModelPos(fh)) or nil
    if not fhPos then return false, "no_heart_pos" end

    local boat, _, hpModel = Heart.FindBeastHunter(fhPos, Config.BoatSearchRange)
    if not boat then
        State.Status = "Buscando Beast Hunter..."
        return false, "no_beast_hunter"
    end

    -- Detect frozen ship state (BridgeInstruments driveMode == "Frozen")
    local bMode = boat:GetAttribute("DriveMode") or boat:GetAttribute("Mode")
    if bMode == "Frozen" or boat:GetAttribute("Frozen") == true then
        State.Status = "Beast Hunter congelado!"
        return false, "boat_frozen"
    end

    if stage == "ready_to_harpoon" then
        if not Config.AutoHarpoonHeart then
            return false, "harpoon_disabled"
        end
        -- Check chain range (HarpoonChain clamps at 550 st)
        local boatPos = getModelPos(boat)
        if boatPos and (boatPos - fhPos).Magnitude > (DATA.HARPOON.MAX_CHAIN_LENGTH - 80) then
            State.Status = "Acercando Beast Hunter al Heart"
            local se = getSE()
            if se and se.Boat and not se.Boat.GetDrivenBoat() then
                pcall(se.Boat.SitOnHelm, boat)
            end
            local driven = se and se.Boat and se.Boat.GetDrivenBoat() or nil
            if driven and se.Hazards and se.Hazards.Nav then
                local root = se.Boat.GetHelm(driven) or driven.PrimaryPart
                local d = fhPos - root.Position
                local hl = math.sqrt(d.X * d.X + d.Z * d.Z)
                if hl > 1 then
                    local plan = se.Hazards.Nav.Plan(driven, root, d.X / hl, d.Z / hl, se.Boat.GetSailingTelemetry())
                    se.State.SailThrottle = plan.throttle
                    se.State.SailSteer = plan.steer
                end
            end
            return true, "approaching_heart"
        end

        -- If FrozenHeart is outside the Harpoon +/-65 deg yaw arc and nobody else holds the helm,
        -- align our own Beast Hunter bow toward the heart first.
        local _, _, outOfArc = Heart.SolveHarpoonAngles(hpModel, fhPos)
        if outOfArc and Heart.IsOwnBoat(boat) then
            local se = getSE()
            local ssu = getServerSeatUtil()
            local helm = se and se.Boat and se.Boat.GetHelm and se.Boat.GetHelm(boat) or nil
            local helmOcc = (helm and ssu and ssu.getOccupantUserId) and ssu.getOccupantUserId(helm) or nil
            if helm and (helmOcc == nil or helmOcc == LocalPlayer.UserId) then
                State.Status = "Alineando proa hacia Frozen Heart"
                if Heart.IsSeatedOnHarpoon(boat) then
                    local net = getNet()
                    local remote = (ssu and net) and net:RemoteEvent(ssu.REMOTE_NAME) or nil
                    if remote then pcall(remote.FireServer, remote, "Stand", nil) end
                    task.wait(0.15)
                end
                if not se.Boat.GetDrivenBoat() then
                    pcall(se.Boat.SitOnHelm, boat)
                end
                local driven = se.Boat.GetDrivenBoat()
                if driven and se.Hazards and se.Hazards.Nav then
                    local root = se.Boat.GetHelm(driven) or driven.PrimaryPart
                    local d = fhPos - root.Position
                    local hl = math.sqrt(d.X * d.X + d.Z * d.Z)
                    if hl > 1 then
                        local plan = se.Hazards.Nav.Plan(driven, root, d.X / hl, d.Z / hl, se.Boat.GetSailingTelemetry())
                        se.State.SailThrottle = math.clamp(plan.throttle or 0, -0.35, 0.35)
                        se.State.SailSteer = plan.steer
                        if se.Boat.InstallInputHook then pcall(se.Boat.InstallInputHook) end
                    end
                end
                return true, "align_boat_yaw"
            end
        end

        if not Heart.IsSeatedOnHarpoon(boat) then
            State.Status = "Subiendo al Harpoon..."
            return Heart.BoardAndSitHarpoon(boat)
        end

        local okFire, res = Heart.AimAndFireHarpoon(hpModel, fhPos)
        if not okFire and res == "align_boat_yaw" then
            State.Status = "Alineando proa hacia Frozen Heart"
        elseif okFire then
            State.Status = "Harpoon disparado al Frozen Heart!"
        end
        return okFire, res
    end

    if stage == "harpooned_ready_to_tow" then
        if not Config.AutoTowHeart then
            return false, "tow_disabled"
        end
        local se = getSE()
        if not se or not se.Boat then return false, "no_boat_api" end
        if Heart.IsSeatedOnHarpoon(boat) then
            local ssu = getServerSeatUtil()
            local net = getNet()
            local remote = (ssu and net) and net:RemoteEvent(ssu.REMOTE_NAME) or nil
            if remote then pcall(remote.FireServer, remote, "Stand", nil) end
            task.wait(0.15)
        end
        if not se.Boat.GetDrivenBoat() then
            State.Status = "Pasando al timon..."
            pcall(se.Boat.SitOnHelm, boat)
        end
        local okNav, navRes = Navigation.SailTo(Config.HeartDestination, boat)
        if okNav and navRes == "arrived" and Config.HeartDestination == "Hydra Island" and Config.AutoIgniteHydraLanterns then
            Navigation.IgniteHydraLanterns()
        end
        return okNav, navRes
    end

    return false, stage
end

Leviathan.Heart = Heart

-- ==============================================================================
-- 7. CRAFTING HELPERS (Net:RemoteFunction("Craft") & CraftingRecipes)
-- ==============================================================================
local Craft = {}

function Craft.GetPlayerCraftData()
    local net = getNet()
    if not net then return nil end
    local rf = net:RemoteFunction("GetCraftPlayerData")
    if not rf then return nil end
    local ok, data = pcall(rf.InvokeServer, rf)
    return ok and data or nil
end

function Craft.CheckIngredients(recipeKey)
    local recipe = DATA.CRAFT_RECIPES[recipeKey]
    if not recipe then return false, "unknown_recipe" end
    local pData = Craft.GetPlayerCraftData()
    if not pData or not pData.EtcItems then return false, "no_craft_data" end
    local missing = {}
    for itemName, need in pairs(recipe.ingredients) do
        local have = tonumber(pData.EtcItems[itemName]) or 0
        if have < need then
            missing[itemName] = need - have
        end
    end
    local progMissing = {}
    if recipe.progressionRequirement and type(pData.CraftProgress) == "table" then
        for reqName, needCount in pairs(recipe.progressionRequirement) do
            local haveCount = tonumber(pData.CraftProgress[reqName]) or 0
            if haveCount < needCount then
                progMissing[reqName] = needCount - haveCount
            end
        end
    end
    return (next(missing) == nil and next(progMissing) == nil), missing, progMissing
end

function Craft.CraftRecipe(recipeKey, amount, extra)
    if not isUnlocked() then return false, "locked" end
    if not DATA.CRAFT_RECIPES[recipeKey] then return false, "unknown_recipe" end
    local net = getNet()
    if not net then return false, "no_net" end
    local rf = net:RemoteFunction("Craft")
    if not rf then return false, "no_remote" end
    local ok, res = pcall(rf.InvokeServer, rf, "Craft", recipeKey, amount or 1, extra)
    return ok, res
end

Leviathan.Craft = Craft

-- ==============================================================================
-- 8. MULTI-WEAPON SKILL-FIRST COMBAT STEP (ALL skills EXCEPT Fruit V!)
-- ==============================================================================
local CombatStep = {}

function CombatStep.GetToolCategory(tool)
    if not tool or not tool:IsA("Tool") then return nil end
    local tip = tool.ToolTip
    local wtype = tool:GetAttribute("WeaponType")
    if tip == "Blox Fruit" or wtype == "Demon Fruit" then
        return "Blox Fruit"
    end
    if DATA.SKILL_KEYS_BY_TYPE[tip] then
        return tip
    end
    if DATA.SKILL_KEYS_BY_TYPE[wtype] then
        return wtype
    end
    return nil
end

function CombatStep.IsSkillAllowed(tool, key)
    local cat = CombatStep.GetToolCategory(tool)
    if not cat then return false end
    local up = string.upper(tostring(key or ""))
    if cat == "Blox Fruit" then
        if up == "V" then
            return false -- Strict user rule: NEVER cast Fruit V on Leviathan
        end
        if up == "F" and Config.IncludeFruitF then
            return true
        end
    end
    local allowedKeys = DATA.SKILL_KEYS_BY_TYPE[cat]
    for _, k in ipairs(allowedKeys) do
        if k == up then return true end
    end
    return false
end

function CombatStep.IsSkillReady(tool, key, char)
    if not CombatStep.IsSkillAllowed(tool, key) then return false end
    local up = string.upper(key)
    local now = os.clock()
    local cdKey = tool.Name .. ":" .. up
    if (State.SkillCooldownUntil[cdKey] or 0) > now then
        return false
    end
    -- Check REAL Update 31 live cooldown end timestamps on Character:
    -- "{Key}{Cat}Cooldown" matches workspace:GetServerTimeNow(); "{Key}{Cat}CooldownClientEnd" matches tick().
    local cat = CombatStep.GetToolCategory(tool)
    local attrMap = cat and DATA.SKILL_COOLDOWN_ATTR_MAP[cat]
    local attrName = attrMap and attrMap[up]
    if char and attrName then
        local serverNow = 0
        local okSt, st = pcall(function() return Workspace:GetServerTimeNow() end)
        if okSt and type(st) == "number" then serverNow = st end
        local allCd = tonumber(char:GetAttribute("AllCooldown")) or 0
        if allCd > serverNow then return false end
        local cdEnd = tonumber(char:GetAttribute(attrName)) or 0
        if cdEnd > serverNow then return false end
        local clientEnd = tonumber(char:GetAttribute(attrName .. "ClientEnd")) or 0
        if clientEnd > tick() then return false end
    end
    -- Fallback check against legacy PlayerGui.Main.Skills (when present)
    local pgui = LocalPlayer and LocalPlayer:FindFirstChild("PlayerGui")
    local main = pgui and pgui:FindFirstChild("Main")
    local skills = main and main:FindFirstChild("Skills")
    local folder = skills and skills:FindFirstChild(tool.Name)
    local kFrame = folder and folder:FindFirstChild(up)
    if kFrame then
        local cd = kFrame:FindFirstChild("Cooldown")
        if cd and cd.Visible and cd.Size.X.Scale > 0.05 then
            return false
        end
    end
    return true
end

function CombatStep.CollectCombatTools(char)
    local byCat = {}
    local function addFrom(container)
        if not container then return end
        for _, inst in ipairs(container:GetChildren()) do
            if inst:IsA("Tool") then
                local cat = CombatStep.GetToolCategory(inst)
                if cat and not byCat[cat] then
                    byCat[cat] = inst
                end
            end
        end
    end
    addFrom(char)
    addFrom(LocalPlayer and LocalPlayer:FindFirstChild("Backpack"))

    local ordered = {}
    for _, cat in ipairs(Config.SkillWeaponOrder) do
        if byCat[cat] then
            table.insert(ordered, { cat = cat, tool = byCat[cat] })
        end
    end
    return ordered
end

function CombatStep.CastNextAvailableSkill(char, target)
    if not isUnlocked() or not Config.UseAllSkillsExceptFruitV then return false, "disabled" end
    if not Polar.Combat or type(Polar.Combat.CastKey) ~= "function" then return false, "no_combat" end
    local now = os.clock()
    if (now - (State.LastSkillCastAt or 0)) < 0.28 then return false, "gap" end

    local tools = CombatStep.CollectCombatTools(char)
    if #tools == 0 then return false, "no_tools" end

    local hum = char and char:FindFirstChildOfClass("Humanoid")
    for wOff = 1, #tools do
        local wIdx = ((State.SkillCursor or 0) + wOff - 1) % #tools + 1
        local entry = tools[wIdx]
        local keys = DATA.SKILL_KEYS_BY_TYPE[entry.cat]
        if entry.cat == "Blox Fruit" and Config.IncludeFruitF then
            keys = { "Z", "X", "C", "F" }
        end
        for _, key in ipairs(keys) do
            if CombatStep.IsSkillReady(entry.tool, key, char) then
                if entry.tool.Parent ~= char and hum then
                    if type(Polar.EquipTool) == "function" then
                        pcall(Polar.EquipTool, entry.tool, { waitSec = 0 })
                    else
                        pcall(hum.EquipTool, hum, entry.tool)
                    end
                    task.wait(0.04)
                    if entry.tool.Parent ~= char then
                        break
                    end
                end
                State.SkillCursor = wIdx
                State.LastSkillCastAt = now
                local attrMap = DATA.SKILL_COOLDOWN_ATTR_MAP[entry.cat]
                local attrName = attrMap and attrMap[key]
                local hasRealCdAttr = (attrName ~= nil and tonumber(char:GetAttribute(attrName)) ~= nil and tonumber(char:GetAttribute(attrName)) > 0)
                local localGuard = hasRealCdAttr and 0.45 or (DATA.SKILL_FALLBACK_CD[key] or 6.0)
                State.SkillCooldownUntil[entry.tool.Name .. ":" .. key] = now + localGuard
                local hold = DATA.SKILL_HOLD_SEC[key] or 0.16
                pcall(Polar.Combat.CastKey, Polar.Combat, key, hold, target.part or target.aimPart, {
                    preservePitch = true,
                    noHover = true,
                })
                if type(Polar.Combat.ResetDebounces) == "function" then
                    pcall(Polar.Combat.ResetDebounces, Polar.Combat)
                end
                return true, entry.cat .. ":" .. key
            end
        end
    end
    return false, "all_on_cd"
end

function CombatStep.StepOnce()
    if not isUnlocked() or not Config.Enabled or not Config.AutoHuntLeviathan then
        return false, "locked_or_disabled"
    end
    local char, hrp, hum = getCharacter()
    if not char or not hrp or not hum or hum.Health <= 0 then
        return false, "no_char"
    end
    if hum.Sit then
        local se = getSE()
        if se and se.Boat and type(se.Boat.Dismount) == "function" then
            pcall(se.Boat.Dismount)
        else
            pcall(function() hum.Sit = false end)
        end
    end

    -- IceBlock.Server keeps the ObjectValue parented for 5s AFTER unfreezing; check Value + Transparency!
    local iceObj = char:FindFirstChild("IceBlock")
    local icePart = (iceObj and iceObj:IsA("ObjectValue")) and iceObj.Value or nil
    State.Frozen = (icePart ~= nil and icePart:IsA("BasePart") and icePart.Transparency < 0.95)
    if State.Frozen then
        State.Status = "Congelado (IceBlock)"
        return false, "frozen"
    end

    local target = Targets.PickTarget(Config.EventRange)
    if not target then
        State.Retreating = false
        State.Active = false
        State.Status = "Buscando Leviathan..."
        return false, "no_target"
    end

    State.Active = true
    Dodge.WatchAnimator(target.model)
    if target.parentBoss then Dodge.WatchAnimator(target.parentBoss) end

    local waterY = getWaterY(target.pos.X, target.pos.Z)
    local hpPct = (hum.MaxHealth > 0) and (hum.Health / hum.MaxHealth) or 1
    if Config.AutoRetreatLowHP and hum.MaxHealth > 0 then
        if not State.Retreating and hpPct <= Config.RetreatStartPct then
            State.Retreating = true
        elseif State.Retreating and hpPct >= Config.RetreatResumePct then
            State.Retreating = false
        end
    else
        State.Retreating = false
    end

    if State.Retreating then
        local skyY = math.max(waterY, target.pos.Y) + (Config.RetreatSkyHeight or 360)
        local retreatCF = CFrame.new(target.pos.X + 95, skyY, target.pos.Z + 95)
        State.Status = string.format("Recuperando (%d%%/%d%%)", math.floor(hpPct * 100 + 0.5), math.floor(Config.RetreatResumePct * 100 + 0.5))
        if (hrp.Position - retreatCF.Position).Magnitude > 95 then
            safeMoveTo(retreatCF)
        elseif Polar.Combat then
            Polar.Combat.TargetHoverCFrame = retreatCF
            if type(Polar.Combat.AcquireHover) == "function" then
                pcall(Polar.Combat.AcquireHover, Polar.Combat, hrp, { owner = "leviathan", preventFallState = true })
            end
            pcall(function()
                hrp.CFrame = retreatCF
                hrp.AssemblyLinearVelocity = Vector3.zero
                hrp.AssemblyAngularVelocity = Vector3.zero
            end)
        end
        return true, "retreating"
    end

    -- Ensure Buso Haki
    if getgenv().PolarAutoBusoEnabled ~= false and not char:FindFirstChild("HasBuso") and (os.clock() - State.LastBusoAt) >= 4 then
        State.LastBusoAt = os.clock()
        invokeCommF("Buso")
    end

    local desiredPos, dodging, reason = Dodge.ComputeSafePosition(target, hrp.Position, waterY)
    local desiredCF = CFrame.lookAt(desiredPos, target.aimPart.Position)
    State.Status = reason .. ": " .. target.name

    if (hrp.Position - desiredPos).Magnitude > 95 then
        safeMoveTo(desiredCF)
    elseif Polar.Combat then
        Polar.Combat.TargetHoverCFrame = desiredCF
        if type(Polar.Combat.AcquireHover) == "function" then
            pcall(Polar.Combat.AcquireHover, Polar.Combat, hrp, { owner = "leviathan", preventFallState = true })
        end
        pcall(function()
            hrp.CFrame = desiredCF
            hrp.AssemblyLinearVelocity = Vector3.zero
            hrp.AssemblyAngularVelocity = Vector3.zero
        end)
    end

    if not dodging and Polar.Combat and target.part then
        local actualDist = (hrp.Position - target.part.Position).Magnitude
        pcall(Polar.Combat.SetAimTarget, Polar.Combat, target.part or target.aimPart, { preservePitch = true })

        -- Primary damage: multi-weapon skill rotation (Z/X/C/V, strictly skipping Fruit V)
        if actualDist <= (Config.MaxSkillRange or 135) then
            local castOk, castRes = CombatStep.CastNextAvailableSkill(char, target)
            if castOk then
                State.Status = "Skill " .. tostring(castRes) .. " -> " .. target.name
                return true, "skill_cast"
            elseif castRes == "all_on_cd" and not Config.UseM1Fallback then
                State.Status = "CD skills -> " .. target.name
            end
        end

        -- Optional M1 fallback (disabled by default: 0 M1HitRegistry tags on Leviathan template)
        if Config.UseM1Fallback and actualDist <= (Config.MaxM1Range or 95) then
            local atkDelay = (Polar.Combat.FastAttackDelay ~= nil) and Polar.Combat.FastAttackDelay or 0
            pcall(Polar.Combat.ExecuteAttack, Polar.Combat, target.model, target.part, {
                includeSeaBeasts = true,
                range = Config.MaxM1Range or 95,
                maxAoE = 10,
                noAim = true,
                delay = atkDelay,
                minCooldown = atkDelay,
            })
        end
    end

    return true, dodging and "dodging" or "positioning"
end

Leviathan.Combat = CombatStep

-- ==============================================================================
-- 9. LISTENERS, LIFECYCLE & BLUEPRINT SUMMARY
-- ==============================================================================
function Leviathan.AttachSeaEvents(se)
    Leviathan._seaEvents = se
end

function Leviathan.Start()
    if not isUnlocked() then
        return false, "locked"
    end
    if State.RunningLoop then
        return true, "already_running"
    end
    Config.Enabled = true
    State.RunningLoop = true

    -- Effect.Bindable stream (Leviathan.FreezeBlast/IceWave/IceWave2/Tornado/ImmuneF)
    local effMod = ReplicatedStorage:FindFirstChild("Effect")
    local bind = effMod and effMod:FindFirstChild("Bindable")
    if bind and bind:IsA("BindableEvent") then
        table.insert(State.Connections, bind.Event:Connect(function(action, modInst, data, meta)
            if action ~= "spawn" then return end
            local effName = (type(meta) == "table" and meta.Name)
                or (typeof(modInst) == "Instance" and modInst.Parent and modInst.Parent.Name == "Leviathan" and ("Leviathan." .. modInst.Name))
                or ""
            Dodge.HandleEffect(effName, data)
        end))
    end

    -- Remotes.SegmentHit listener
    local remotes = ReplicatedStorage:FindFirstChild("Remotes")
    local segRemote = remotes and remotes:FindFirstChild("SegmentHit")
    if segRemote and segRemote:IsA("RemoteEvent") then
        table.insert(State.Connections, segRemote.OnClientEvent:Connect(function(encoded)
            pcall(function()
                local g = require(ReplicatedStorage.Global)
                local inst = g and g.Encode and g.Encode(encoded)
                if not inst then return end
                local segOf = inst:FindFirstChild("SegmentOf")
                if segOf and segOf:IsA("ObjectValue") and segOf.Value then
                    State.LastSegmentHit = inst
                    State.LastBossHit = segOf.Value
                else
                    State.LastBossHit = inst
                end
            end)
        end))
    end

    -- Remotes.Leviathan cinematic/appear signal
    -- Encountering Leviathan/Frozen Dimension resets the server's Spy sea-event counter.
    local levRemote = remotes and remotes:FindFirstChild("Leviathan")
    if levRemote and levRemote:IsA("RemoteEvent") then
        table.insert(State.Connections, levRemote.OnClientEvent:Connect(function(evName)
            if evName == "Appear" then
                State.LastAppearAt = os.clock()
                SpyGate.MarkCooldownStarted("leviathan_appear", true)
                notify("Leviathan", "Ha aparecido el Leviathan! Baseline de cooldown guardado.", 5)
            end
        end))
    end

    -- Track real server-replicated Data.SeaEventsCleared delta while on Spy cooldown
    local dataFolder = LocalPlayer and LocalPlayer:FindFirstChild("Data")
    local secVal = dataFolder and dataFolder:FindFirstChild("SeaEventsCleared")
    if secVal and secVal:IsA("IntValue") then
        table.insert(State.Connections, secVal.Changed:Connect(function(newVal)
            SpyGate.OnSeaEventsClearedChanged(newVal)
        end))
    end

    task.spawn(function()
        while isAlive() and isUnlocked() and Config.Enabled do
            local ok, err = pcall(function()
                if Config.AutoHuntLeviathan then
                    CombatStep.StepOnce()
                end
                if Config.AutoHarpoonHeart or Config.AutoTowHeart then
                    Heart.StepGrabAndTow()
                end
            end)
            if not ok then
                warn("[Polar Leviathan] Loop warning: " .. tostring(err))
            end
            task.wait(0.04)
        end
        State.RunningLoop = false
    end)

    return true, "started"
end

function Leviathan.Stop()
    Config.Enabled = false
    Config.AutoHuntLeviathan = false
    Config.AutoHarpoonHeart = false
    Config.AutoTowHeart = false
    State.Active = false
    State.Retreating = false
    State.RunningLoop = false
    State.TargetBoat = nil
    State.Status = isUnlocked() and "Inactivo" or "Locked (Coming Soon)"
    table.clear(State.ActiveBeams)
    table.clear(State.ActiveWaves)
    table.clear(State.ActiveTornadoes)
    table.clear(State.SkillCooldownUntil)
    for _, conn in ipairs(State.Connections) do
        pcall(function() conn:Disconnect() end)
    end
    table.clear(State.Connections)
    for anim, conn in pairs(State.WatchedAnims) do
        pcall(function() conn:Disconnect() end)
        State.WatchedAnims[anim] = nil
    end
    if Polar.Combat and type(Polar.Combat.ReleaseHover) == "function" then
        pcall(Polar.Combat.ReleaseHover, Polar.Combat, "leviathan")
    end
end

function Leviathan.GetBlueprintSummary()
    return {
        unlocked = Leviathan.Unlocked,
        version = Leviathan.Version,
        subsystems = { "Environment", "SpyGate", "Crew", "Navigation", "Targets", "Dodge", "Heart", "Craft", "Combat" },
        destinations = { "Tiki Outpost", "Hydra Island" },
        hitboxCount = #DATA.HITBOX_PARTS,
        recipeCount = 5,
        animCount = 15,
        eventRange = Config.EventRange,
        minAlliesForGate = Config.MinAlliesForGate,
        immunePulseSec = DATA.IMMUNE_PULSE_SEC,
        m1HitRegistryTagged = false,
        realCooldownAttrsVerified = true,
        seaEventsClearedTracked = true,
        spyCooldownTargetEvents = Config.CooldownTargetEvents,
        fruitVExcluded = true,
    }
end

getgenv()._PolarLeviathanCleanup = function()
    Leviathan.Stop()
end

Polar.Leviathan = Leviathan
getgenv().PolarLeviathan = Leviathan

return Leviathan
