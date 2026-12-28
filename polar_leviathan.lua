--[[
    ==============================================================================
    POLAR HUB | LEVIATHAN DEDICATED MODULE (polar_leviathan.lua)
    Built from read-only scan of Blox Fruits Sea 3 (PlaceVersion 478):
      - ReplicatedStorage.Assets.Models.Leviathan & FrozenHeart
      - ReplicatedStorage.Controllers.BoatController.Cannons.Harpoon
      - ReplicatedStorage.EffectContainer.Leviathan.* (FreezeBlast, IceWave,
        IceWave2, Tornado, IceBlock, ImmuneF, HarpoonChain, HarpoonChain2,
        Splash, AwIce, OpenGate)
      - ReplicatedStorage.Effect.Receiver (Bindable:Fire("spawn", mod, data, meta))
      - ReplicatedStorage.Remotes.Leviathan & Remotes.SegmentHit
      - ReplicatedStorage.DialoguesList (Spy, LeviathanGate, BeastHunter)
      - ReplicatedStorage.GuideModule:GetHeartGuide
      - ReplicatedStorage.Modules.Data.CraftingRecipes & CraftWindow.Requests
      - ReplicatedStorage.Util.BeamShaft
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
    Version = "1.0.0-scan478",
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

    -- Hitboxes on Assets.Models.Leviathan: "1".."9" are CanQuery=true (~97x116x91..97x136x91)
    -- NOTE: Head, RootPart and HumanoidRootPart have CanQuery=false in template!
    HITBOX_PARTS = { "1", "2", "3", "4", "5", "6", "7", "8", "9" },
    MESH_FALLBACK_PARTS = { "eye", "teeth", "Fin", "Leviathan body", "Leviathan body.001", "Fin top ", "Fin top .001", "Tail fin" },

    SPY_CLUES = {
        [-1] = "Sin informacion todavia.",
        [1] = "Tranquilo (sin señales).",
        [2] = "Rumores extraños.",
        [3] = "Empieza a hacer frio.",
        [4] = "Congelado / nubes ominosas.",
        [5] = "Leviathan activo en el mar.",
    },
    SPY_BRIBE_FRAGMENTS = 1500,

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
            ingredients = {
                ["Leviathan Scale"] = 5,
                ["Mutant Tooth"] = 1,
                ["Electric Wing"] = 3,
                ["Fool's Gold"] = 7,
            },
        },
        MythicalScroll = {
            name = "Mythical Scroll",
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
        MIN_PITCH = -0.17453292519943295, -- -10 deg
        MAX_PITCH = 0.7853981633974483,   -- +45 deg
        MIN_YAW = -1.1344640137963142,    -- -65 deg
        MAX_YAW = 1.1344640137963142,     -- +65 deg
        PITCH_PIVOT_START = 0.4363323129985824, -- 25 deg
        PITCH_PIVOT_SPAN = 0.6108652381980153,  -- 35 deg
        MAX_CHAIN_LENGTH = 550,
    },

    TIKI_HEART_DROPOFF = Vector3.new(-15930.103515625, 0.5000152587890625, 432.59814453125),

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
-- CONFIGURATION & RUNTIME STATE (all inactive while Unlocked == false)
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
    HoverHeight = 48,
    MaxAttackRange = 95,
    AutoHarpoonHeart = false,
    AutoTowHeartToTiki = false,
    WeaponType = "Melee",
    EventRange = 2200,
}

local State = {
    Active = false,
    Status = "Locked (Coming Soon)",
    SpyClue = -1,
    SpyText = "Sin consultar",
    GateResult = "Sin consultar",
    LastSegmentHit = nil,
    LastBossHit = nil,
    ImmuneUntil = setmetatable({}, { __mode = "k" }), -- [Model] = os.clock() expiry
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
    Connections = {},
    WatchedAnims = setmetatable({}, { __mode = "k" }),
    HeartStage = "none",
    RunningLoop = false,
}

Leviathan.Config = Config
Leviathan.State = State

-- ==============================================================================
-- SHARED HELPERS (Reuse Polar.SeaEvents & Polar.Combat whenever attached)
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

function SpyGate.CheckSpy()
    if not isUnlocked() then return false, "locked" end
    local ok, code = invokeCommF("InfoLeviathan", "1")
    if not ok then return false, "remote_error" end
    local n = tonumber(code) or -1
    State.SpyClue = n
    State.SpyText = DATA.SPY_CLUES[n] or ("Codigo: " .. tostring(code))
    return true, n, State.SpyText
end

function SpyGate.BribeSpy()
    if not isUnlocked() then return false, "locked" end
    local ok, code = invokeCommF("InfoLeviathan", "2")
    if not ok then return false, "remote_error" end
    if code == 0 then
        State.SpyText = "Fragmentos insuficientes (1500)."
        return false, "no_fragments", State.SpyText
    end
    local n = tonumber(code) or -1
    State.SpyClue = n
    State.SpyText = DATA.SPY_CLUES[n] or ("Codigo: " .. tostring(code))
    return true, n, State.SpyText
end

function SpyGate.OpenGate()
    if not isUnlocked() then return false, "locked" end
    local ok, r1, r2 = invokeCommF("OpenLeviathanGate")
    if not ok then return false, "remote_error" end
    if r1 then
        State.GateResult = "Puerta abierta."
        return true, r1, State.GateResult
    end
    local msg = DATA.GATE_ERRORS[r2] or "Necesitas mas aliados en la tripulacion (5+)."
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
-- 3. ENTITY, SEGMENT & IMMUNITY TRACKER (workspace.SeaBeasts + Remotes.SegmentHit)
-- ==============================================================================
local Targets = {}

function Targets.MarkImmune(model, duration)
    if not model or typeof(model) ~= "Instance" then return end
    State.ImmuneUntil[model] = os.clock() + (tonumber(duration) or 2.8)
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

    -- Priority 3: Polar.Combat generic resolver / PrimaryPart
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

    return main, segments
end

function Targets.PickTarget(maxRange)
    local main, segments = Targets.GetActiveEntities(maxRange)
    if Config.PreferSegmentsFirst and #segments > 0 then
        for _, seg in ipairs(segments) do
            if not (Config.RespectImmuneF and seg.immune) then
                return seg, main, segments
            end
        end
    end
    if main and not (Config.RespectImmuneF and main.immune) then
        return main, main, segments
    end
    -- Fallback if everything briefly flashed immune
    if segments[1] then return segments[1], main, segments end
    return main, main, segments
end

Leviathan.Targets = Targets

-- ==============================================================================
-- 4. TELEGRAPHS, EFFECT.BINDABLE & DODGE ENGINE (FreezeBlast/IceWave/Tornado)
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
            Targets.MarkImmune(data.Model, 2.8)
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
            -- Bubble telegraph pulses 2.0s before TailSwipe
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
    local baseH = math.clamp(Config.HoverHeight or 48, 30, 85)
    local desired = Vector3.new(tPos.X, math.max(tPos.Y, waterY) + baseH, tPos.Z)
    local dodging = false
    local reason = "Atacando"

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
-- 5. HARPOON BALLISTICS & FROZEN HEART DELIVERY (Cannons.Harpoon + GuideModule)
-- ==============================================================================
local Heart = {}

function Heart.FindFrozenHeart()
    local map = Workspace:FindFirstChild("Map")
    local fh = map and map:FindFirstChild("FrozenHeart")
    if fh and fh:IsA("Model") then return fh end
    return nil
end

function Heart.GetDropoffPos()
    local map = Workspace:FindFirstChild("Map")
    local tiki = map and map:FindFirstChild("TikiOutpost")
    local hd = tiki and tiki:FindFirstChild("HeartDropoff")
    local part = hd and hd:FindFirstChild("HeartDropoff")
    if part and part:IsA("BasePart") then
        return part.Position, part
    end
    return DATA.TIKI_HEART_DROPOFF, nil
end

function Heart.GetState()
    local fh = Heart.FindFrozenHeart()
    if not fh then
        State.HeartStage = "none"
        return "none", nil
    end
    if fh:GetAttribute("DroppedOff") then
        State.HeartStage = "dropped_off"
        return "dropped_off", fh
    end
    if not fh:FindFirstChild(LocalPlayer.Name) then
        State.HeartStage = "not_eligible"
        return "not_eligible", fh
    end
    local inside = fh:FindFirstChild("Inside")
    if inside and inside:GetAttribute("Harpooned") then
        State.HeartStage = "towing_to_tiki"
        return "towing_to_tiki", fh
    end
    State.HeartStage = "ready_to_harpoon"
    return "ready_to_harpoon", fh
end

function Heart.FindBoatHarpoon(boat)
    if not boat then
        local se = getSE()
        boat = se and se.Boat and (se.Boat.GetDrivenBoat() or se.Boat.FindOwnBoat()) or nil
    end
    if not boat then return nil end
    local hp = boat:FindFirstChild("Harpoon")
    if hp and hp:IsA("Model") then return hp end
    return nil
end

function Heart.SolveHarpoonAngles(harpoonModel, targetPos)
    if not harpoonModel or not targetPos then return nil, nil end
    local seat = harpoonModel:FindFirstChild("Seat")
    local boatWeld = seat and seat:FindFirstChild("BoatWeld")
    local tubeWeld = seat and seat:FindFirstChild("TubeWeld")
    local part0 = boatWeld and boatWeld.Part0
    local muzzle = tubeWeld and tubeWeld.Part1
    if not part0 or not muzzle then return nil, nil end

    local origin = muzzle.Position
    local dx = targetPos.X - origin.X
    local dz = targetPos.Z - origin.Z
    local dy = targetPos.Y - origin.Y
    local horiz = math.sqrt(dx * dx + dz * dz)
    if horiz < 1 then return nil, nil end

    -- Yaw in BoatWeld.Part0 local frame (clamped to +/-65 deg)
    local localTarget = part0.CFrame:PointToObjectSpace(targetPos)
    local yaw = math.atan2(-localTarget.X, -localTarget.Z)
    yaw = math.clamp(yaw, DATA.HARPOON.MIN_YAW, DATA.HARPOON.MAX_YAW)

    -- Ballistic pitch solving v=400, g=workspace.Gravity (low-arc root)
    local v = DATA.HARPOON.SPEED
    local g = math.max(Workspace.Gravity, 1)
    local v2 = v * v
    local disc = v2 * v2 - g * (g * horiz * horiz + 2 * dy * v2)
    local pitch
    if disc >= 0 then
        pitch = math.atan((v2 - math.sqrt(disc)) / (g * horiz))
    else
        pitch = math.atan2(dy, horiz)
    end
    pitch = math.clamp(pitch, DATA.HARPOON.MIN_PITCH, DATA.HARPOON.MAX_PITCH)
    return pitch, yaw
end

function Heart.AimAndFireHarpoon(harpoonModel, targetPos)
    if not isUnlocked() then return false, "locked" end
    if not harpoonModel or not targetPos then return false, "missing_args" end
    if harpoonModel:FindFirstChild("Cooldown") then return false, "cooldown" end
    local seat = harpoonModel:FindFirstChild("Seat")
    local boatWeld = seat and seat:FindFirstChild("BoatWeld")
    local cannonWeld = seat and seat:FindFirstChild("CannonWeld")
    if not boatWeld or not cannonWeld then return false, "bad_rig" end

    local pitch, yaw = Heart.SolveHarpoonAngles(harpoonModel, targetPos)
    if not pitch or not yaw then return false, "no_solution" end

    pcall(function()
        boatWeld.C0 = CFrame.Angles(0, yaw, 0)
        boatWeld.C1 = CFrame.Angles(0, yaw * 2, 0)
        local lift = math.max(pitch - DATA.HARPOON.PITCH_PIVOT_START, 0) / DATA.HARPOON.PITCH_PIVOT_SPAN * 2.5
        cannonWeld.C0 = CFrame.new(0, lift, 0) * CFrame.Angles(pitch, 0, 0) * CFrame.new(0, 0, -lift / 1.4142135623730951)
    end)

    local ok, fired = invokeCommF("FireHarpoon", pitch, yaw, harpoonModel, Workspace:GetServerTimeNow())
    return ok and fired == true, ok and fired or "remote_error"
end

function Heart.StepTowToTiki()
    if not isUnlocked() then return false, "locked" end
    local stage, fh = Heart.GetState()
    if stage ~= "towing_to_tiki" or not fh then return false, stage end
    local dropPos = Heart.GetDropoffPos()
    local se = getSE()
    if not se or not se.Boat then return false, "no_boat_api" end
    local driven = se.Boat.GetDrivenBoat()
    if not driven then return false, "no_boat" end
    local root = se.Boat.GetHelm(driven) or driven.PrimaryPart
    if not root then return false, "no_root" end

    local delta = Vector3.new(dropPos.X - root.Position.X, 0, dropPos.Z - root.Position.Z)
    if delta.Magnitude <= 65 then
        State.Status = "Corazon entregado en Tiki!"
        return true, "arrived"
    end
    local dir = delta.Unit
    local tel = se.Boat.GetSailingTelemetry and se.Boat.GetSailingTelemetry() or nil
    if se.Hazards and se.Hazards.Nav and type(se.Hazards.Nav.Plan) == "function" then
        local plan = se.Hazards.Nav.Plan(driven, root, dir.X, dir.Z, tel)
        se.State.SailThrottle = plan.throttle
        se.State.SailSteer = plan.steer
        State.Status = string.format("Remolcando Heart a Tiki (%.0f st)", delta.Magnitude)
        return true, "towing"
    end
    return false, "no_nav"
end

Leviathan.Heart = Heart

-- ==============================================================================
-- 6. CRAFTING HELPERS (Net:RemoteFunction("Craft") & CraftingRecipes)
-- ==============================================================================
local Craft = {}

function Craft.GetPlayerCraftData()
    local netMod = ReplicatedStorage:FindFirstChild("Modules") and ReplicatedStorage.Modules:FindFirstChild("Net")
    if not netMod then return nil end
    local ok, net = pcall(require, netMod)
    if not ok or not net then return nil end
    local rf = net:RemoteFunction("GetCraftPlayerData")
    if not rf then return nil end
    local ok2, data = pcall(rf.InvokeServer, rf)
    return ok2 and data or nil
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
    return next(missing) == nil, missing
end

function Craft.CraftRecipe(recipeKey, amount, extra)
    if not isUnlocked() then return false, "locked" end
    if not DATA.CRAFT_RECIPES[recipeKey] then return false, "unknown_recipe" end
    local netMod = ReplicatedStorage:FindFirstChild("Modules") and ReplicatedStorage.Modules:FindFirstChild("Net")
    if not netMod then return false, "no_net" end
    local ok, net = pcall(require, netMod)
    if not ok or not net then return false, "net_error" end
    local rf = net:RemoteFunction("Craft")
    if not rf then return false, "no_remote" end
    local ok2, res = pcall(rf.InvokeServer, rf, "Craft", recipeKey, amount or 1, extra)
    return ok2, res
end

Leviathan.Craft = Craft

-- ==============================================================================
-- 7. COMBAT STEP (Reuses Polar.Combat directly; zero duplicate engine)
-- ==============================================================================
local CombatStep = {}

function CombatStep.StepOnce()
    if not isUnlocked() or not Config.Enabled or not Config.AutoHuntLeviathan then
        return false, "locked_or_disabled"
    end
    local char, hrp, hum = getCharacter()
    if not char or not hrp or not hum or hum.Health <= 0 then
        return false, "no_char"
    end
    State.Frozen = char:FindFirstChild("IceBlock") ~= nil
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

    local se = getSE()
    if se and se.Util and type(se.Util.EquipWeaponByType) == "function" then
        pcall(se.Util.EquipWeaponByType, Config.WeaponType)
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
        local atkDelay = Polar.Combat.FastAttackDelay or 0.10
        if actualDist <= (Config.MaxAttackRange or 95) then
            pcall(function()
                Polar.Combat:SetAimTarget(target.aimPart, { preservePitch = true })
                Polar.Combat:ExecuteAttack(target.model, target.part, {
                    includeSeaBeasts = true,
                    range = Config.MaxAttackRange or 95,
                    maxAoE = 10,
                    noAim = true,
                    delay = atkDelay,
                    minCooldown = math.max(atkDelay, 0.08),
                })
            end)
        end
    end

    return true, dodging and "dodging" or "attacking"
end

Leviathan.Combat = CombatStep

-- ==============================================================================
-- 8. LISTENERS, LIFECYCLE & BLUEPRINT SUMMARY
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
    local levRemote = remotes and remotes:FindFirstChild("Leviathan")
    if levRemote and levRemote:IsA("RemoteEvent") then
        table.insert(State.Connections, levRemote.OnClientEvent:Connect(function(evName)
            if evName == "Appear" then
                State.LastAppearAt = os.clock()
                notify("Leviathan", "Ha aparecido el Leviathan!", 5)
            end
        end))
    end

    task.spawn(function()
        while isAlive() and isUnlocked() and Config.Enabled do
            local ok, err = pcall(function()
                if Config.AutoHuntLeviathan then
                    CombatStep.StepOnce()
                end
                if Config.AutoTowHeartToTiki then
                    Heart.StepTowToTiki()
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
    Config.AutoTowHeartToTiki = false
    State.Active = false
    State.Retreating = false
    State.RunningLoop = false
    State.Status = isUnlocked() and "Inactivo" or "Locked (Coming Soon)"
    table.clear(State.ActiveBeams)
    table.clear(State.ActiveWaves)
    table.clear(State.ActiveTornadoes)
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
        subsystems = { "Environment", "SpyGate", "Targets", "Dodge", "Heart", "Craft", "Combat" },
        hitboxCount = #DATA.HITBOX_PARTS,
        recipeCount = 5,
        animCount = 15,
    }
end

getgenv()._PolarLeviathanCleanup = function()
    Leviathan.Stop()
end

Polar.Leviathan = Leviathan
getgenv().PolarLeviathan = Leviathan

return Leviathan
