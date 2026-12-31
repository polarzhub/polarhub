--[[
    ==============================================================================
    POLAR HUB | PREHISTORIC ISLAND & VOLCANO ENGINE (polar_prehistoric.lua)
    Verified against Blox Fruits Update 31 via PrehistoricIslandClient,
    UI.RaidStatus, DragonHunter dialogue, Economy.ItemId & live PID 4808.

    Lives inside: Pages -> SEA EVENTS -> SEA ISLANDS -> Prehistoric Island
    Exposed globally via: Polar.Prehistoric / getgenv().PolarPrehistoric

    Verified Remotes (ReplicatedStorage.Modules.Net):
      - RE/PrehistoricEvent      : OnClientEvent(cmd, num)
            "Rocks"              -> Active Rocks count
            "Mobs"               -> Active Mobs count
            "UpdatePressure"     -> Volcano Pressure % (0..100)
            "ListenToRelicHealth"-> binds Core.PrehistoricRelic.{Health,MaxHealth}
            "HideLabels"         -> event ended / labels hidden
      - RE/CollectedDragonEgg    : OnClientEvent() confirms egg collected
      - RE/PlayRelicHitEffect    : OnClientEvent(relicModel) relic damaged
      - RF/DragonHunter          : Check / RequestQuest / PurchaseRecipe
      - RF/Craft                 : Check / PossibleHardcode (Volcanic Magnet,
                                   Dragonheart, Dragonstorm)

    Verified Workspace, Tags, HUD & Attributes:
      - workspace.Map.PrehistoricIsland.Core.PrehistoricRelic.{Health,MaxHealth}
      - workspace.Map.PrehistoricIsland.Core.SpawnedDragonEggs
      - CollectionService Tag: PrehistoricIslandDragonEgg
      - LocalPlayer Attribute: PrehistoricIslandParticipant
      - PlayerGui.Main.TopHUDList.{ActiveRocks,ActiveMobs,
                                   PrehistoricRaidTimer,PrehistoricRelicHealth}

    Verified Economy.ItemId / Polar.Inventory IDs & Caps:
      - Dinosaur Bones (585): cap 99
      - Dragon Egg     (565): cap 99 (strictly 1 per event completion)
      - Volcanic Magnet(550), Dragon Scale(584), Magma Ore(581), Blaze Ember(587)
      - Dino Hood(1274), T-Rex Skull(1275), Dragon Mantle(1259),
        Dragonheart(1264), Dragonstorm(1277), Dojo Belt (Black)(1265)
    ==============================================================================
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local VirtualUser = game:GetService("VirtualUser")

local LocalPlayer = Players.LocalPlayer
while not LocalPlayer do
    task.wait(0.1)
    LocalPlayer = Players.LocalPlayer
end

local Polar = getgenv().Polar or {}
getgenv().Polar = Polar

-- Hot-reload session guard
local mySession = (tonumber(getgenv()._PolarPrehistoricSessionId) or 0) + 1
getgenv()._PolarPrehistoricSessionId = mySession

if type(getgenv()._PolarPrehistoricCleanup) == "function" then
    pcall(getgenv()._PolarPrehistoricCleanup)
end

local function isAlive()
    return getgenv()._PolarPrehistoricSessionId == mySession
end

local function isSea3()
    if Polar and type(Polar.GetSea) == "function" then
        return Polar.GetSea() == 3
    end
    local pid = game.PlaceId
    return pid == 7449423635 or pid == 107567784013444 or pid == 100117331123089 or pid == 100117331123088
end

local MAX_DINO_BONES = 99
local MAX_DRAGON_EGGS = 99

-- Verified directly from ReplicatedStorage.Modules.WeaponData + ShootTypes (Update 31, PID 4808)
-- Only these 3 Guns have M1 Custom/Projectile splash physics (Global.destroyRadiusWithPlayer)
local DESTRUCTIBLE_GUNS = {
    { name = "Skull Guitar", id = "SkullGuitar", shootType = "Custom",     cooldown = 1.5, splash = nil },
    { name = "Bazooka",      id = "Bazooka",     shootType = "Projectile", cooldown = 3.5, splash = 40 },
    { name = "Cannon",       id = "Cannon",      shootType = "Projectile", cooldown = 3.5, splash = 40 },
}

local NPC_COORDS = {
    ["Dragon Hunter"] = Vector3.new(5862, 1205, 807),
    ["Dojo Trainer"] = Vector3.new(5868, 1204, 870),
    ["Dragon Wizard"] = Vector3.new(5771, 1205, 804),
    ["Dragon Tamer"] = Vector3.new(5392, 1109, 959),
    ["Uzoth"] = Vector3.new(5661, 1210, 863),
    ["Draco Statue"] = Vector3.new(-8, -7542, 16),
}

local RECIPE_META = {
    { key = "DinoHood", label = "Dino Hood (Fossil Expert)", npc = "Fossil Expert", short = "Dino Hood" },
    { key = "TRexSkull", label = "T-Rex Skull (Fossil Expert)", npc = "Fossil Expert", short = "T-Rex Skull" },
    { key = "Volcanic Magnet", label = "Volcanic Magnet (Hunter)", npc = "Dragon Hunter", short = "Volc Magnet", reqBelt = "Yellow" },
    { key = "Dragonheart", label = "Dragonheart (Hunter)", npc = "Dragon Hunter", short = "Dragonheart", reqBelt = "Red" },
    { key = "Dragonstorm", label = "Dragonstorm (Hunter)", npc = "Dragon Hunter", short = "Dragonstorm", reqBelt = "Red" },
}

local BELT_ORDER = { "White", "Yellow", "Orange", "Green", "Blue", "Purple", "Red", "Black" }

local Config = {
    FullyPrehistoric = false,
    AlertOnSpawn = true,
    ESPEnabled = false,
    AutoHuntIsland = false,
    AutoStartEvent = true,
    AutoVolcano = false,
    AutoDefend = false,
    AutoEggs = false,
    AutoBones = false,
    AutoBlazeEmbers = false,
    AutoHopIfNoIsland = false,
    HopTimeoutSec = 180,
    StopAtCaps = true,
    MagnetMode = "Auto Craft / Farm", -- "Auto Craft / Farm" | "Hunt Anyway (Low Rate)" | "Pause Without Magnet"
    UseSkullGuitarCracks = true,
    CrackStandoffDist = 34, -- horizontal distance away from volcano wall/lava
    CrackHoverY = 18,       -- vertical clearance above crack/lava

    -- Ally / Squad coordination
    AllyMode = "Auto", -- "Auto" | "Manual" | "Solo"
    PolarRole = "Auto", -- "Auto" | "Volcano" | "Defend"
    ManualRoles = {}, -- [tostring(userId)] = "Auto"|"Volcano"|"Defend"|"Both"|"Ignore"

    -- Safety overrides
    GuaranteeParticipation = true,
    EmergencyRelicOverride = true,
    EmergencyPressureOverride = true,
    HelpOtherWhenIdle = true,
    EmergencyRelicPct = 93,
    EmergencyPressurePct = 78,
    HoverHeight = 18,
}

local State = {
    EventActive = false,
    EventStartAt = 0,
    RaidTimerDeadline = nil,
    LastCrackClosedAt = 0,
    LastCrackGunShotAt = 0,
    LastMagnetCount = nil,
    Pressure = 0,
    ActiveRocks = 0,
    RockUpdateSerial = 0,
    PendingRockPatch = nil,
    RockRetryAt = setmetatable({} :: any, { __mode = "k" }) :: any,
    ActiveMobs = 0,
    RelicPct = 100,
    LastEventMsgAt = 0,
    LastRelicHitAt = 0,
    LastIslandPresent = false,
    LastRelicWarnAt = 0,
    LastPressureWarnAt = 0,
    DidContribute = false,
    EggCollectedThisEvent = false,
    RocksPatchedSession = 0,
    MobsHitSession = 0,
    EggsSession = 0,
    EggConfirmSerial = 0,
    DinoBonesSession = 0,
    LastAction = "Idle",
    LastPolarRole = "Idle",
    LastRoleReason = "",
    LastStartAttemptAt = 0,
    LastEggAttemptAt = 0,
    LastBoneAttemptAt = 0,
    LastAttackAt = 0,
    LastCraftCheckAt = 0,
    CraftReady = {},
    CraftSnapshot = nil,
    DragonQuest = nil,
    LastDataFetchAt = 0,
    NoIslandSince = nil,
    AllyMemory = {}, -- [userId] = { role = "Volcano"|"Defend"|"Flex", at = os.clock(), distRelic = num }
    VisitedBones = setmetatable({} :: any, { __mode = "k" }) :: any,
    FailedEggs = setmetatable({} :: any, { __mode = "k" }) :: any,
    BoneRetryAt = setmetatable({} :: any, { __mode = "k" }) :: any,
    DinoBonesCapacityNotified = false,
    DragonEggsCapacityNotified = false,
    _allyListCache = {},
    _allyNameToId = {},
}

local _conns = {}
local _drawings = {}
local _ui: any = {}
local _savedYield = nil
local syncForgeIntent

local Prehistoric = {
    _Loaded = true,
    Config = Config,
    State = State,
}

-- ==============================================================================
-- HELPERS (Alerts, Logging, Remotes, Movement, Prompt, Combat)
-- ==============================================================================
local function notify(title, msg, dur)
    if Polar and type(Polar.Notify) == "function" then
        pcall(Polar.Notify, title, msg, dur or 3.5)
    elseif getgenv().PolarUI and type(getgenv().PolarUI.Notify) == "function" then
        pcall(function()
            getgenv().PolarUI:Notify({ Title = title, Content = msg, Duration = dur or 3.5 })
        end)
    end
end

local function sendExternalAlert(title, msg, color)
    notify(title, msg, 5)
    local alerts = Polar.Alerts or getgenv().PolarAlerts
    if alerts and type(alerts.Dispatch) == "function" then
        pcall(alerts.Dispatch, title, msg, color or 16744448)
    end
end

local function logError(src, err)
    local forge = Polar.Forge or getgenv().PolarForge
    if forge and type(forge.ReportError) == "function" then
        pcall(forge.ReportError, forge, src, err, { category = "Prehistoric", severity = "ERROR" })
    elseif Polar.Diagnostics and type(Polar.Diagnostics.LogError) == "function" then
        pcall(Polar.Diagnostics.LogError, Polar.Diagnostics, src, err, "Prehistoric", "ERROR")
    end
end

local function getNet()
    local mods = ReplicatedStorage:FindFirstChild("Modules")
    return mods and mods:FindFirstChild("Net") or nil
end

local function getRemote(name)
    local net = getNet()
    return net and net:FindFirstChild(name) or nil
end

local function getChar()
    local c = LocalPlayer.Character
    if not c then return nil, nil, nil end
    return c, c:FindFirstChild("HumanoidRootPart"), c:FindFirstChildOfClass("Humanoid")
end

local function currentAutomationContext()
    local forge = Polar.Forge or getgenv().PolarForge
    return forge and type(forge.GetCurrentContext) == "function" and forge:GetCurrentContext() or nil
end

local function automationCurrent()
    local ctx = currentAutomationContext()
    return ctx == nil or ctx:IsCurrent()
end

local function getInstPos(inst)
    if not inst then return nil, nil end
    if inst:IsA("BasePart") then return inst.Position, inst end
    if inst:IsA("Model") then
        local pp = inst.PrimaryPart or inst:FindFirstChildWhichIsA("BasePart", true)
        if pp then return pp.Position, pp end
        local ok, piv = pcall(inst.GetPivot, inst)
        if ok and typeof(piv) == "CFrame" then return piv.Position, nil end
    end
    local bp = inst:FindFirstChildWhichIsA("BasePart", true)
    return bp and bp.Position or nil, bp
end

local function cancelMove()
    local tp = Polar.Teleport or getgenv().PolarTeleport
    if tp and type(tp.CancelOwner) == "function" then
        pcall(tp.CancelOwner, tp, "prehistoric_island")
    elseif tp and type(tp.Cancel) == "function" then
        pcall(tp.Cancel, tp)
    end
    local tr = Polar.Travel or getgenv().PolarTravel
    if tr and type(tr.CancelOwner) == "function" then
        pcall(tr.CancelOwner, tr, "prehistoric_island")
    elseif tr and type(tr.Cancel) == "function" then
        pcall(tr.Cancel, tr)
    end
end

local function safeMoveTo(cf)
    if typeof(cf) ~= "CFrame" then return false end
    local ctx = currentAutomationContext()
    if ctx and not ctx:IsCurrent() then return false end
    local tp = Polar.Teleport or getgenv().PolarTeleport
    if tp and type(tp.To) == "function" then
        local opts = { speed = 230 }
        if ctx then opts.context = ctx; opts.owner = ctx.id end
        local teleportTo = tp.To :: any
        local ok, moved = pcall(function() return teleportTo(tp, cf, opts) end)
        return ok and moved == true and automationCurrent()
    end
    return false
end

local function firePrompt(prompt, holdExtra)
    if not prompt or not prompt.Parent then return false end
    if type(fireproximityprompt) == "function" then
        local firePromptFn = fireproximityprompt :: any
        local ok = pcall(function()
            firePromptFn(prompt, (prompt.HoldDuration or 0) + (holdExtra or 0.25))
        end)
        if ok then return true end
    end
    local ok = pcall(function()
        prompt:InputHoldBegin()
        task.wait((prompt.HoldDuration or 0.4) + (holdExtra or 0.2))
        prompt:InputHoldEnd()
    end)
    return ok
end

local function ensureBuso()
    local inv = Polar.Inventory or getgenv().PolarInventory
    if inv and type(inv.EnsureBuso) == "function" then
        pcall(inv.EnsureBuso)
        return
    end
    if Polar.Combat and type(Polar.Combat.EnsureBuso) == "function" then
        pcall(Polar.Combat.EnsureBuso)
    end
end

local function equipCombatTool()
    if Polar and type(Polar.EquipTool) == "function" then
        local ok, t = pcall(Polar.EquipTool, "Melee", { fallbacks = { "Sword", "Blox Fruit" }, returnCurrentIfMissing = true, waitSec = 0 })
        if ok and t then return t end
    end
    local char = LocalPlayer.Character
    if char then
        local cur = char:FindFirstChildOfClass("Tool")
        if cur then return cur end
    end
    return nil
end

local function performAttack(targetModel, targetPos)
    if not automationCurrent() then return false end
    ensureBuso()
    local tool = equipCombatTool()

    local cb = Polar.Combat or getgenv().PolarCombat
    if cb and targetModel and type(cb.ExecuteAttack) == "function" then
        local hitPart = (type(cb.GetValidHitPart) == "function" and cb.GetValidHitPart(targetModel)) or targetModel:FindFirstChild("HumanoidRootPart")
        local ctx = currentAutomationContext()
        local ok, did
        if ctx then
            ok, did = ctx:Use("combat", "ExecuteAttack", targetModel, hitPart, { minCooldown = 0.03, skipAutoBuso = true, owner = "prehistoric_island" })
        else
            ok, did = pcall(cb.ExecuteAttack, cb, targetModel, hitPart, { minCooldown = 0.03, skipAutoBuso = true, owner = "prehistoric_island" })
        end
        if ok and did then return true end
    end
    local now = os.clock()
    if (now - State.LastAttackAt) < 0.09 then return false end
    State.LastAttackAt = now
    if tool then
        pcall(function() tool:Activate() end)
    end
    pcall(function()
        VirtualUser:CaptureController()
        VirtualUser:Button1Down(Vector2.new(0, 0), workspace.CurrentCamera and workspace.CurrentCamera.CFrame or CFrame.new())
        task.defer(function()
            pcall(function()
                VirtualUser:Button1Up(Vector2.new(0, 0), workspace.CurrentCamera and workspace.CurrentCamera.CFrame or CFrame.new())
            end)
        end)
    end)
    if targetPos then
        local _, hrp = getChar()
        if hrp then
            pcall(function()
                hrp.CFrame = CFrame.lookAt(hrp.Position, Vector3.new(targetPos.X, hrp.Position.Y, targetPos.Z))
            end)
        end
    end
    return true
end

-- ==============================================================================
-- ISLAND, CORE, RELIC & TOPHUD STATUS
-- ==============================================================================
function Prehistoric.FindIsland()
    local map = workspace:FindFirstChild("Map")
    local isl = map and (map:FindFirstChild("PrehistoricIsland") or map:FindFirstChild("Prehistoric Island"))
    if isl then return isl end
    local wo = workspace:FindFirstChild("_WorldOrigin")
    local locs = wo and wo:FindFirstChild("Locations")
    return locs and locs:FindFirstChild("Prehistoric Island") or nil
end

function Prehistoric.GetCore(isl)
    isl = isl or Prehistoric.FindIsland()
    if not isl then return nil end
    return isl:FindFirstChild("Core")
end

function Prehistoric.GetRelic(isl)
    isl = isl or Prehistoric.FindIsland()
    if not isl then return nil end
    local core = isl:FindFirstChild("Core")
    if core then
        local r = core:FindFirstChild("PrehistoricRelic") or core:FindFirstChild("AncientRelic")
        if r then return r end
    end
    return isl:FindFirstChild("PrehistoricRelic", true)
end

function Prehistoric.GetRelicHealth(isl)
    local relic = Prehistoric.GetRelic(isl)
    if relic then
        local hpObj = relic:FindFirstChild("Health")
        local maxObj = relic:FindFirstChild("MaxHealth")
        if hpObj and maxObj and hpObj:IsA("ValueBase") and maxObj:IsA("ValueBase") then
            local hp = tonumber(hpObj.Value) or 0
            local mx = tonumber(maxObj.Value) or 1
            local pct = (mx > 0) and math.clamp((hp / mx) * 100, 0, 100) or 0
            return hp, mx, pct
        end
    end
    -- Fallback to official TopHUDList label text
    local pg = LocalPlayer:FindFirstChild("PlayerGui")
    local top = pg and pg:FindFirstChild("Main") and pg.Main:FindFirstChild("TopHUDList")
    local lbl = top and top:FindFirstChild("PrehistoricRelicHealth")
    if lbl and lbl:IsA("TextLabel") then
        local n = tonumber(string.match(lbl.Text or "", "(%d+)%%"))
        if n then return n, 100, math.clamp(n, 0, 100) end
    end
    return 100, 100, 100
end

local function parseHUDNumber(name)
    local pg = LocalPlayer:FindFirstChild("PlayerGui")
    local top = pg and pg:FindFirstChild("Main") and pg.Main:FindFirstChild("TopHUDList")
    local lbl = top and top:FindFirstChild(name)
    if lbl and lbl:IsA("TextLabel") and lbl.Visible then
        return tonumber(string.match(lbl.Text or "", "(%d+)")), true
    end
    return nil, false
end

function Prehistoric.GetEventStatus(isl)
    isl = isl or Prehistoric.FindIsland()
    local hudRocks, rVis = parseHUDNumber("ActiveRocks")
    local hudMobs, mVis = parseHUDNumber("ActiveMobs")
    local hudPress, pVis = parseHUDNumber("PrehistoricRaidTimer")
    local _, _, relicPct = Prehistoric.GetRelicHealth(isl)
    local hudHp, hVis = parseHUDNumber("PrehistoricRelicHealth")

    local rocks = rVis and hudRocks or State.ActiveRocks
    local mobs = mVis and hudMobs or State.ActiveMobs
    local pressure = pVis and hudPress or State.Pressure
    if not isl then
        rocks, mobs, pressure = 0, 0, 0
    end
    local minGameAttr = (isl and isl:GetAttribute("IsMinigameActive") == true) or false
    local eventActive = (isl ~= nil) and (minGameAttr or State.EventActive or rVis or mVis or pVis or hVis)
    if hudHp and relicPct == 100 and hudHp < 100 then
        relicPct = hudHp
    end
    State.RelicPct = relicPct

    return {
        islandActive = (isl ~= nil),
        eventActive = eventActive,
        pressure = pressure or 0,
        activeRocks = rocks or 0,
        activeMobs = mobs or 0,
        relicPct = relicPct or 100,
        isParticipant = LocalPlayer:GetAttribute("PrehistoricIslandParticipant") == true,
    }
end

-- ==============================================================================
-- LIVE INVENTORY & CRAFTING (Polar.Inventory — verified Update 31 IDs & caps!)
-- ==============================================================================
function Prehistoric.GetOwnedItems(checkCraft)
    local res = {
        dinoBones = 0,
        dragonEggs = 0,
        maxDinoBones = MAX_DINO_BONES,
        maxDragonEggs = MAX_DRAGON_EGGS,
        volcanicMagnet = 0,
        dragonScale = 0,
        magmaOre = 0,
        blazeEmber = 0,
        scrapMetal = 0,
        hasSkullGuitar = false,
        hasBazooka = false,
        hasCannon = false,
        bestCrackGun = nil,
        hasDinoHood = false,
        hasTrexSkull = false,
        hasDragonMantle = false,
        hasDragonheart = false,
        hasDragonstorm = false,
        hasBlackBelt = false,
        craftReady = State.CraftReady,
    }
    local inv = Polar.Inventory or getgenv().PolarInventory
    local hasLiveMaterialCount = inv ~= nil and type(inv.GetCount) == "function"
    if inv then
        if type(inv.GetMaxStack) == "function" then
            local function getMax(name, fallback)
                local ok, value = pcall(inv.GetMaxStack, name)
                local maxStack = ok and tonumber(value) or nil
                return (maxStack and maxStack > 0) and math.floor(maxStack) or fallback
            end
            res.maxDinoBones = getMax("Dinosaur Bones", MAX_DINO_BONES)
            res.maxDragonEggs = getMax("Dragon Egg", MAX_DRAGON_EGGS)
        end
        if type(inv.GetCount) == "function" then
            local function gc(name)
                local ok, c = pcall(inv.GetCount, name)
                local count = tonumber(c)
                if not ok or not count then return 0 end
                return math.max(0, math.floor(count))
            end
            res.dinoBones = gc("Dinosaur Bones")
            res.dragonEggs = gc("Dragon Egg")
            res.volcanicMagnet = gc("Volcanic Magnet")
            res.dragonScale = gc("Dragon Scale")
            res.magmaOre = gc("Magma Ore")
            res.blazeEmber = gc("Blaze Ember")
            res.scrapMetal = gc("Scrap Metal")
        end
        if type(inv.HasItem) == "function" then
            local function hi(name)
                local ok, b = pcall(inv.HasItem, name, 1)
                return ok and b == true
            end
            res.hasSkullGuitar = hi("Skull Guitar")
            res.hasBazooka = hi("Bazooka")
            res.hasCannon = hi("Cannon")
            if res.hasSkullGuitar then res.bestCrackGun = "Skull Guitar"
            elseif res.hasBazooka then res.bestCrackGun = "Bazooka"
            elseif res.hasCannon then res.bestCrackGun = "Cannon" end
            res.hasDinoHood = hi("Dino Hood")
            res.hasTrexSkull = hi("T-Rex Skull")
            res.hasDragonMantle = hi("Dragon Mantle")
            res.hasDragonheart = hi("Dragonheart")
            res.hasDragonstorm = hi("Dragonstorm")
            res.hasBlackBelt = hi("Dojo Belt (Black)")
        end
    end
    -- Backpack/Character fallback for physical Dragon Egg tool
    if res.dragonEggs == 0 and not hasLiveMaterialCount then
        local bp = LocalPlayer:FindFirstChild("Backpack")
        local ch = LocalPlayer.Character
        if (bp and bp:FindFirstChild("Dragon Egg")) or (ch and ch:FindFirstChild("Dragon Egg")) then
            res.dragonEggs = 1
        end
    end
    -- Optional read-only craftability check (cached 45s to avoid server spam)
    if checkCraft and (os.clock() - State.LastCraftCheckAt) >= 45 then
        State.LastCraftCheckAt = os.clock()
        local rfCraft = getRemote("RF/Craft")
        if rfCraft then
            for _, recipe in ipairs({ "Volcanic Magnet", "Dragonheart", "Dragonstorm" }) do
                local ok, possible = pcall(function()
                    return rfCraft:InvokeServer("PossibleHardcode", recipe)
                end)
                if ok then
                    State.CraftReady[recipe] = (possible == true)
                end
            end
            res.craftReady = State.CraftReady
        end
    end
    return res
end

local function setFeatureOption(key, value, control)
    value = value == true
    Config[key] = value
    if control and type(control.GetValue) == "function" and type(control.Set) == "function" then
        local ok, current = pcall(control.GetValue, control)
        if not ok or current ~= value then
            pcall(control.Set, control, value, true)
        end
    end
end

local function syncFullChildVisibility()
    local visible = Config.FullyPrehistoric == true
    for _, controlKey in ipairs({ "TgAutoStartEvent", "TgAutoHopIfNoIsland" }) do
        local control = _ui[controlKey]
        if control and type(control.Visible) == "function" then
            pcall(control.Visible, control, visible)
        elseif control and control.Instance then
            pcall(function() control.Instance.Visible = visible end)
        end
    end
end

local function enforceMaterialCapacity(items, itemKey, maxKey, optionKey, controlKey, label, notifiedKey)
    local count = math.max(0, tonumber(items[itemKey]) or 0)
    local maximum = math.max(1, tonumber(items[maxKey]) or 99)
    local control = _ui[controlKey]
    local atCapacity = count >= maximum

    if atCapacity then
        local wasEnabled = Config[optionKey] == true
        setFeatureOption(optionKey, false, control)
        if control and type(control.SetEnabled) == "function" then
            pcall(control.SetEnabled, control, false)
        end
        if not State[notifiedKey] then
            State[notifiedKey] = true
            notify("Auto " .. label, string.format("Inventory is full (%d/%d); this collection toggle is off.", count, maximum), 5)
        end
        if wasEnabled and syncForgeIntent then
            syncForgeIntent()
        end
        if wasEnabled and not Config.FullyPrehistoric and not Config.AutoEggs and not Config.AutoBones
            and not Config.AutoVolcano and not Config.AutoDefend then
            cancelMove()
        end
    else
        State[notifiedKey] = false
        if control and type(control.SetEnabled) == "function" then
            pcall(control.SetEnabled, control, true)
        end
    end
    return atCapacity
end

local function getLiveMaterialCount(itemName, fallback)
    local inv = Polar.Inventory or getgenv().PolarInventory
    if inv and type(inv.GetCount) == "function" then
        local ok, value = pcall(inv.GetCount, itemName)
        local count = ok and tonumber(value) or nil
        if count then return math.max(0, math.floor(count)) end
    end
    return math.max(0, math.floor(tonumber(fallback) or 0))
end

local function waitForMaterialIncrease(itemName, before, fallback, timeoutSec)
    local inv = Polar.Inventory or getgenv().PolarInventory
    if inv and type(inv.Refresh) == "function" then
        pcall(inv.Refresh, true)
    end
    local deadline = os.clock() + (tonumber(timeoutSec) or 1.2)
    local current = getLiveMaterialCount(itemName, fallback)
    while automationCurrent() and current <= before and os.clock() < deadline do
        task.wait(0.15)
        current = getLiveMaterialCount(itemName, fallback)
    end
    return current, current > before
end

-- ==============================================================================
-- WORLD DISCOVERY: VOLCANO ROCKS, ENEMIES, DRAGON EGGS, BONES, START PROMPT
-- ==============================================================================
local function isRockActive(inst)
    if not inst or not inst.Parent then return false, nil end
    local hpObj = inst:FindFirstChild("Health", true)
    if hpObj and hpObj:IsA("ValueBase") then
        if (tonumber(hpObj.Value) or 0) <= 0 then return false, nil end
        return true, inst:FindFirstChildWhichIsA("ProximityPrompt", true)
    end
    local pp = inst:FindFirstChildWhichIsA("ProximityPrompt", true)
    if pp and pp.Enabled then
        return true, pp
    end
    -- Visual active crack/leak check (orange/red neon glow, active fire/particles/pointlight/highlight)
    local parts = inst:IsA("BasePart") and { inst } or inst:GetDescendants()
    for _, d in ipairs(parts) do
        if d:IsA("BasePart") and d.Transparency < 0.85 then
            local c = d.Color
            if d.Material == Enum.Material.Neon and (c.R > 0.65 and c.G < 0.65) then
                return true, nil
            end
        elseif (d:IsA("Fire") or d:IsA("PointLight") or d:IsA("Highlight") or d:IsA("ParticleEmitter")) and d.Enabled then
            local nm = string.lower(d.Name)
            if not string.find(nm, "ambient", 1, true) then
                return true, nil
            end
        end
    end
    return false, nil
end

function Prehistoric.GetActiveVolcanoRocks(isl)
    isl = isl or Prehistoric.FindIsland()
    if not isl then return {} end
    local core = isl:FindFirstChild("Core")
    local _, hrp = getChar()
    local myPos = hrp and hrp.Position or nil
    local seen = {}
    local list = {}

    local function consider(inst)
        if not inst or seen[inst] then return end
        seen[inst] = true
        if (tonumber(State.RockRetryAt[inst]) or 0) > os.clock() then return end
        if inst.Name == "PrehistoricRelic" or inst.Name == "AncientRelic" then return end
        if core and inst:IsDescendantOf(core:FindFirstChild("SpawnedDragonEggs") or workspace) then return end
        local nl = string.lower(inst.Name)
        if string.find(nl, "egg", 1, true) or string.find(nl, "bone", 1, true) then return end
        local active, prompt = isRockActive(inst)
        if not active then return end
        local pos, part = getInstPos(inst)
        if not pos or not part then return end
        table.insert(list, {
            inst = inst,
            part = part,
            pos = pos,
            prompt = prompt,
            dist = myPos and (pos - myPos).Magnitude or 0,
        })
    end

    local vr = core and core:FindFirstChild("VolcanoRocks")
    if vr then
        for _, ch in ipairs(vr:GetChildren()) do
            consider(ch)
        end
    end
    -- Fallback scan inside Core / Interior if VolcanoRocks folder is empty or renamed
    if #list == 0 and core then
        local roots = { core:FindFirstChild("Interior") or core }
        for _, root in ipairs(roots) do
            for _, d in ipairs(root:GetChildren()) do
                local nl = string.lower(d.Name)
                if string.find(nl, "volcan", 1, true) or string.find(nl, "rock", 1, true)
                    or string.find(nl, "crack", 1, true) or string.find(nl, "hole", 1, true)
                    or string.find(nl, "leak", 1, true) or string.find(nl, "vent", 1, true) then
                    consider(d)
                end
            end
            if #list == 0 then
                for _, d in ipairs(root:GetDescendants()) do
                    if (d:IsA("Model") or d:IsA("BasePart")) then
                        local nl = string.lower(d.Name)
                        if nl == "volcanorock" or string.find(nl, "volcanorock", 1, true)
                            or string.find(nl, "crack", 1, true) or string.find(nl, "hole", 1, true)
                            or string.find(nl, "leak", 1, true) then
                            consider(d)
                        end
                    end
                end
            end
        end
    end

    table.sort(list, function(a, b) return a.dist < b.dist end)
    return list
end

function Prehistoric.GetRelicEnemies(isl, maxDist)
    isl = isl or Prehistoric.FindIsland()
    local relic = Prehistoric.GetRelic(isl)
    local relicPos = relic and select(1, getInstPos(relic)) or select(1, getInstPos(isl))
    if not relicPos then return {} end
    maxDist = maxDist or 550
    local enemiesFolder = workspace:FindFirstChild("Enemies")
    if not enemiesFolder then return {} end

    local list = {}
    for _, mob in ipairs(enemiesFolder:GetChildren()) do
        if mob:IsA("Model") then
            local hum = mob:FindFirstChildOfClass("Humanoid")
            local hrp = mob:FindFirstChild("HumanoidRootPart")
            if hum and hrp and hum.Health > 0 then
                local dRelic = (hrp.Position - relicPos).Magnitude
                if dRelic <= maxDist then
                    local isGolem = string.find(string.lower(mob.Name), "golem", 1, true) ~= nil
                    table.insert(list, {
                        model = mob,
                        hrp = hrp,
                        hum = hum,
                        pos = hrp.Position,
                        distRelic = dRelic,
                        isGolem = isGolem,
                        score = dRelic - (isGolem and 25 or 0),
                    })
                end
            end
        end
    end
    table.sort(list, function(a, b) return a.score < b.score end)
    return list
end

function Prehistoric.GetDragonEggs(isl)
    isl = isl or Prehistoric.FindIsland()
    local _, hrp = getChar()
    local myPos = hrp and hrp.Position or nil
    local seen = {}
    local list = {}

    local function consider(egg)
        if not egg or seen[egg] or not egg.Parent then return end
        if (tonumber(State.FailedEggs[egg]) or 0) > os.clock() then return end
        seen[egg] = true
        local pp = egg:FindFirstChildWhichIsA("ProximityPrompt", true)
        if not pp or not pp.Enabled then return end
        local pos, part = getInstPos(egg)
        if not pos then return end
        table.insert(list, {
            inst = egg,
            part = part,
            pos = pos,
            prompt = pp,
            dist = myPos and (pos - myPos).Magnitude or 0,
        })
    end

    for _, egg in ipairs(CollectionService:GetTagged("PrehistoricIslandDragonEgg")) do
        if egg:IsDescendantOf(workspace) then consider(egg) end
    end
    local core = isl and isl:FindFirstChild("Core")
    local folder = core and core:FindFirstChild("SpawnedDragonEggs")
    if folder then
        for _, egg in ipairs(folder:GetChildren()) do
            consider(egg)
        end
    end
    table.sort(list, function(a, b) return a.dist < b.dist end)
    return list
end

function Prehistoric.GetDinoBonePickups(isl)
    isl = isl or Prehistoric.FindIsland()
    if not isl then return {} end
    local core = isl:FindFirstChild("Core") or isl
    local relic = Prehistoric.GetRelic(isl)
    local _, hrp = getChar()
    local myPos = hrp and hrp.Position or nil
    local list = {}
    local seen = {}

    for _, d in ipairs(core:GetDescendants()) do
        if (d:IsA("Model") or d:IsA("BasePart")) and not seen[d] and not State.VisitedBones[d]
            and (tonumber(State.BoneRetryAt[d]) or 0) <= os.clock() then
            if not (relic and (d == relic or d:IsDescendantOf(relic))) then
                local nl = string.lower(d.Name)
                if string.find(nl, "bone", 1, true) and not string.find(nl, "relic", 1, true) then
                    local pp = d:FindFirstChildWhichIsA("ProximityPrompt", true)
                    local touch = d:IsA("BasePart") and d:FindFirstChildOfClass("TouchTransmitter") or d:FindFirstChildWhichIsA("TouchTransmitter", true)
                    if (pp and pp.Enabled) or touch then
                        seen[d] = true
                        local pos, part = getInstPos(d)
                        if pos then
                            table.insert(list, {
                                inst = d,
                                part = part,
                                pos = pos,
                                prompt = pp,
                                touch = touch,
                                dist = myPos and (pos - myPos).Magnitude or 0,
                            })
                        end
                    end
                end
            end
        end
    end
    table.sort(list, function(a, b) return a.dist < b.dist end)
    return list
end

function Prehistoric.GetStartEventPrompt(isl)
    isl = isl or Prehistoric.FindIsland()
    if not isl then return nil, nil end
    local core = isl:FindFirstChild("Core") or isl
    local eggFolder = core:FindFirstChild("SpawnedDragonEggs")
    local vr = core:FindFirstChild("VolcanoRocks")
    local relic = Prehistoric.GetRelic(isl)

    -- Check relic first
    if relic then
        local pp = relic:FindFirstChildWhichIsA("ProximityPrompt", true)
        if pp and pp.Enabled then
            return pp, select(1, getInstPos(relic))
        end
    end
    for _, pp in ipairs(core:GetDescendants()) do
        if pp:IsA("ProximityPrompt") and pp.Enabled then
            if (eggFolder and pp:IsDescendantOf(eggFolder)) or (vr and pp:IsDescendantOf(vr)) then
                continue
            end
            local txt = string.lower(tostring(pp.ActionText or "") .. " " .. tostring(pp.ObjectText or ""))
            if string.find(txt, "start", 1, true) or string.find(txt, "begin", 1, true)
                or string.find(txt, "ignite", 1, true) or string.find(txt, "volcano", 1, true)
                or string.find(txt, "relic", 1, true) or string.find(txt, "event", 1, true)
                or string.find(txt, "activate", 1, true) or string.find(txt, "iniciar", 1, true) then
                return pp, select(1, getInstPos(pp.Parent))
            end
        end
    end
    return nil, nil
end

-- ==============================================================================
-- ALLY / SQUAD COORDINATION (Auto Position Detection + Manual Role Assignment)
-- ==============================================================================
local ROLE_LABELS = {
    Auto = "Auto",
    Volcano = "Volcano",
    Defend = "Defend",
    Both = "Flex",
    Ignore = "Ignore",
}

local function normalizeRole(r)
    r = tostring(r or "Auto")
    if string.find(r, "Volcano", 1, true) then return "Volcano" end
    if string.find(r, "Defend", 1, true) then return "Defend" end
    if string.find(r, "Both", 1, true) or string.find(r, "Flex", 1, true) then return "Both" end
    if string.find(r, "Ignore", 1, true) then return "Ignore" end
    return "Auto"
end

local function classifyAllyAuto(plr, hrp, relicPos, activeRocks, enemies)
    local uid = plr.UserId
    local now = os.clock()
    local pos = hrp.Position
    local dRelic = relicPos and (pos - relicPos).Magnitude or math.huge

    local minRock = math.huge
    for _, rk in ipairs(activeRocks) do
        local d = (pos - rk.pos).Magnitude
        if d < minRock then minRock = d end
    end
    local minMob = math.huge
    for _, en in ipairs(enemies) do
        local d = (pos - en.pos).Magnitude
        if d < minMob then minMob = d end
    end

    local volcScore = 0
    local defScore = 0
    if minRock <= 55 then volcScore += 3
    elseif minRock <= 95 then volcScore += 1.5 end
    if dRelic >= 95 and dRelic <= 420 and minMob > 55 then volcScore += 1.5 end

    if minMob <= 45 then defScore += 3
    elseif minMob <= 80 then defScore += 1.5 end
    if dRelic <= 75 then defScore += 2 end

    local detected = "Both"
    if volcScore >= defScore + 1.0 then
        detected = "Volcano"
    elseif defScore >= volcScore + 1.0 then
        detected = "Defend"
    else
        local mem = State.AllyMemory[uid]
        if mem and (now - mem.at) <= 4.0 and mem.role then
            return mem.role, dRelic
        end
    end

    State.AllyMemory[uid] = { role = detected, at = now, distRelic = dRelic }
    return detected, dRelic
end

function Prehistoric.GetIslandAllies(isl, maxDist)
    isl = isl or Prehistoric.FindIsland()
    local anchor = nil
    if isl then
        local r = Prehistoric.GetRelic(isl)
        anchor = (r and select(1, getInstPos(r))) or select(1, getInstPos(isl))
    end
    if not anchor then
        local _, hrp = getChar()
        anchor = hrp and hrp.Position or nil
    end
    maxDist = maxDist or 650
    local list = {}
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer then
            local ch = plr.Character
            local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
            local hum = ch and ch:FindFirstChildOfClass("Humanoid")
            if hrp and hum and hum.Health > 0 and anchor then
                local d = (hrp.Position - anchor).Magnitude
                if d <= maxDist then
                    table.insert(list, { player = plr, hrp = hrp, dist = d })
                end
            end
        end
    end
    table.sort(list, function(a, b) return a.dist < b.dist end)
    return list
end

function Prehistoric.GetSquadStatus(isl, activeRocks, enemies)
    local out = {
        allies = {},
        volcanoCount = 0,
        defendCount = 0,
        bothCount = 0,
    }
    if Config.AllyMode == "Solo" then return out end
    isl = isl or Prehistoric.FindIsland()
    if not isl then return out end
    activeRocks = activeRocks or Prehistoric.GetActiveVolcanoRocks(isl)
    enemies = enemies or Prehistoric.GetRelicEnemies(isl, 550)
    local relic = Prehistoric.GetRelic(isl)
    local relicPos = relic and select(1, getInstPos(relic)) or select(1, getInstPos(isl))

    local rawAllies = Prehistoric.GetIslandAllies(isl, 650)
    for _, a in ipairs(rawAllies) do
        local plr = a.player
        local key = tostring(plr.UserId)
        local manual = Config.ManualRoles[key]
        local role = "Both"
        local source = "auto"

        if Config.AllyMode == "Manual" and manual and manual ~= "Auto" then
            role = manual
            source = "manual"
        elseif manual and manual ~= "Auto" then
            -- Respect explicit manual override even while in Auto mode!
            role = manual
            source = "manual"
        else
            role = classifyAllyAuto(plr, a.hrp, relicPos, activeRocks, enemies)
            source = "auto"
        end

        if role ~= "Ignore" then
            if role == "Volcano" then out.volcanoCount += 1
            elseif role == "Defend" then out.defendCount += 1
            else out.bothCount += 1 end
        end

        table.insert(out.allies, {
            player = plr,
            name = plr.Name,
            displayName = plr.DisplayName,
            userId = plr.UserId,
            hrp = a.hrp,
            dist = a.dist,
            role = role,
            source = source,
        })
    end
    return out
end

function Prehistoric.ComputePolarRole(st, squad, activeRocks, enemies)
    local hasRocks = (#activeRocks > 0) or (st.activeRocks > 0)
    local hasMobs = (#enemies > 0) or (st.activeMobs > 0)

    -- 1. Guarantee event contribution (never miss Egg/Bone eligibility!)
    if Config.GuaranteeParticipation and st.eventActive and not State.DidContribute then
        if #enemies > 0 then return "Defend", "PARTIC" end
        if #activeRocks > 0 then return "Volcano", "PARTIC" end
    end

    -- 2. Emergency Relic override (keep Relic >= 90% so Dragon Egg spawns!)
    if Config.EmergencyRelicOverride and st.eventActive then
        local critRelic = st.relicPct <= (tonumber(Config.EmergencyRelicPct) or 93)
        local mobOnRelic = (#enemies > 0 and enemies[1].distRelic <= 38)
        if critRelic or mobOnRelic then
            return "Defend", critRelic and "RELIC_CRIT" or "MOB_RELIC"
        end
    end

    -- 3. Emergency Volcano Pressure override (prevent eruption fail!)
    if Config.EmergencyPressureOverride and st.eventActive then
        local critPress = st.pressure >= (tonumber(Config.EmergencyPressurePct) or 78)
        local manyRocks = (st.activeRocks >= 4) or (#activeRocks >= 4)
        if critPress or manyRocks then
            return "Volcano", critPress and "PRESS_CRIT" or "ROCKS_CRIT"
        end
    end

    -- 4. User-forced Polar role
    local chosen, reason = "Volcano", "SOLO"
    if Config.PolarRole == "Volcano" or Config.PolarRole == "Defend" then
        chosen, reason = Config.PolarRole, "FORCED"
    elseif Config.AllyMode ~= "Solo" and squad then
        -- 5. Complement allies!
        if squad.volcanoCount > 0 and squad.defendCount == 0 then
            chosen, reason = "Defend", "ALLY_VOLC"
        elseif squad.defendCount > 0 and squad.volcanoCount == 0 then
            chosen, reason = "Volcano", "ALLY_DEF"
        elseif squad.volcanoCount > 0 and squad.defendCount > 0 then
            if hasRocks and (st.pressure >= 50 or st.relicPct >= 95) then
                chosen, reason = "Volcano", "FLEX_SQUAD"
            elseif hasMobs then
                chosen, reason = "Defend", "FLEX_SQUAD"
            else
                chosen, reason = "Volcano", "FLEX_SQUAD"
            end
        elseif hasRocks and (st.pressure >= 45 or st.relicPct >= 96 or not hasMobs) then
            chosen, reason = "Volcano", "AUTO_BAL"
        elseif hasMobs then
            chosen, reason = "Defend", "AUTO_BAL"
        end
    else
        if hasRocks and (st.pressure >= 45 or st.relicPct >= 96 or not hasMobs) then
            chosen, reason = "Volcano", "SOLO"
        elseif hasMobs then
            chosen, reason = "Defend", "SOLO"
        end
    end

    -- 6. Help the other role if current role has zero targets right now
    if Config.HelpOtherWhenIdle then
        if chosen == "Volcano" and #activeRocks == 0 and #enemies > 0 then
            return "Defend", "HELP_IDLE"
        elseif chosen == "Defend" and #enemies == 0 and #activeRocks > 0 then
            return "Volcano", "HELP_IDLE"
        end
    end
    return chosen, reason
end

-- ==============================================================================
-- ACTIONS
-- ==============================================================================
function Prehistoric.TeleportToIsland()
    local isl = Prehistoric.FindIsland()
    if not isl then
        notify("Prehistoric Island", "Prehistoric Island is not active.", 3)
        return false
    end
    local pos = select(1, getInstPos(Prehistoric.GetRelic(isl) or isl))
    if not pos then return false end
    safeMoveTo(CFrame.new(pos + Vector3.new(0, 35, 0)))
    State.LastAction = "TP Island"
    return true
end

function Prehistoric.TeleportToRelic()
    local isl = Prehistoric.FindIsland()
    local relic = Prehistoric.GetRelic(isl)
    if not relic then
        notify("Prehistoric Relic", "Relic not found.", 3)
        return false
    end
    local pos = select(1, getInstPos(relic))
    if not pos then return false end
    safeMoveTo(CFrame.new(pos + Vector3.new(0, 8, 0)))
    State.LastAction = "TP Relic"
    return true
end

function Prehistoric.StartEventOnce(silent)
    if not automationCurrent() then return false end
    local isl = Prehistoric.FindIsland()
    if not isl then
        if not silent then notify("Prehistoric", "Island not active.", 3) end
        return false
    end
    local st = Prehistoric.GetEventStatus(isl)
    if st.eventActive then
        if not silent then notify("Prehistoric", "Event already active.", 2.5) end
        return false
    end
    local pp, pos = Prehistoric.GetStartEventPrompt(isl)
    if not pp or not pos then
        if not silent then notify("Prehistoric", "Start prompt not found.", 3) end
        return false
    end
    State.LastStartAttemptAt = os.clock()
    safeMoveTo(CFrame.new(pos + Vector3.new(0, 4, 0)))
    task.wait(0.2)
    if not automationCurrent() then return false end
    local ok = firePrompt(pp, 0.35)
    if not automationCurrent() then return false end
    if ok then
        State.DidContribute = false
        State.EggCollectedThisEvent = false
        State.LastAction = "Starting Event..."
        if not silent then notify("Prehistoric", "Start prompt triggered!", 3) end
    end
    return ok
end

local function isNearLavaHazard(pos, radius)
    radius = radius or 16
    for _, tag in ipairs({ "CalderaLava" }) do
        for _, inst in ipairs(CollectionService:GetTagged(tag)) do
            local p = select(1, getInstPos(inst))
            if p and (p - pos).Magnitude <= radius then
                return true
            end
        end
    end
    local isl = Prehistoric.FindIsland()
    local core = isl and isl:FindFirstChild("Core")
    if core then
        for _, d in ipairs(core:GetChildren()) do
            local nl = string.lower(d.Name)
            if string.find(nl, "lava", 1, true) or string.find(nl, "magma", 1, true) or string.find(nl, "crater", 1, true) then
                local p = select(1, getInstPos(d))
                if p and (p - pos).Magnitude <= radius then
                    return true
                end
            end
        end
    end
    return false
end

local function computeSafeCrackPos(targetPos, isl)
    local standoff = math.clamp(tonumber(Config.CrackStandoffDist) or 34, 18, 65)
    local hoverY = math.clamp(tonumber(Config.CrackHoverY) or 18, 10, 36)
    local relic = Prehistoric.GetRelic(isl)
    local relicPos = relic and select(1, getInstPos(relic)) or nil
    local outDir = Vector3.new(0, 0, 1)
    if relicPos then
        local flat = Vector3.new(relicPos.X - targetPos.X, 0, relicPos.Z - targetPos.Z)
        if flat.Magnitude > 1 then
            outDir = flat.Unit
        end
    else
        local _, hrp = getChar()
        if hrp then
            local flat = Vector3.new(hrp.Position.X - targetPos.X, 0, hrp.Position.Z - targetPos.Z)
            if flat.Magnitude > 1 then outDir = flat.Unit end
        end
    end
    local candidate = targetPos + outDir * standoff + Vector3.new(0, hoverY, 0)
    if isNearLavaHazard(candidate, 18) then
        candidate = candidate + Vector3.new(0, 12, 0)
    end
    return candidate
end

local function fireDestructibleGunAt(targetPos, targetPart)
    -- 1. Best: Skull Guitar (Custom, 1.5s CD) via Polar.TreeFarm
    if Config.UseSkullGuitarCracks then
        local tf = Polar.TreeFarm or getgenv().PolarTreeFarm
        if tf and type(tf.EnsureSkullGuitarEquipped) == "function" and type(tf.FireSkullGuitarAt) == "function" then
            local okE, sgTool = pcall(tf.EnsureSkullGuitarEquipped)
            if okE and sgTool then
                local okF, shot = pcall(tf.FireSkullGuitarAt, sgTool, targetPos, targetPart)
                if okF and shot == true then
                    return true, "Skull Guitar"
                end
            end
        end
    end
    -- 2. Verified Projectile guns (Bazooka / Cannon -> splash=40, Global.destroyRadiusWithPlayer)
    local inv = Polar.Inventory or getgenv().PolarInventory
    if inv and type(inv.LoadAndEquip) == "function" and type(inv.HasItem) == "function" then
        for _, gName in ipairs({ "Bazooka", "Cannon" }) do
            local okH, has = pcall(inv.HasItem, gName, 1)
            if okH and has then
                if (os.clock() - (State.LastCrackGunShotAt or 0)) < 3.6 then
                    return false, gName .. " (cd)"
                end
                local okL, equipped = pcall(inv.LoadAndEquip, gName)
                if okL and equipped ~= false then
                    local shootEv = getRemote("RE/ShootGunEvent")
                    if shootEv and shootEv:IsA("RemoteEvent") then
                        local okShot = pcall(function() shootEv:FireServer(targetPos) end)
                        if okShot then
                            State.LastCrackGunShotAt = os.clock()
                            return true, gName
                        end
                    end
                end
            end
        end
    end
    return false, nil
end

local function commitRockPatch(pending)
    if not pending or State.PendingRockPatch ~= pending then return false end
    State.PendingRockPatch = nil
    State.RockRetryAt[pending.inst] = nil
    State.RocksPatchedSession += 1
    State.LastCrackClosedAt = os.clock()
    State.DidContribute = true
    State.LastAction = "Volcano crack repaired (server confirmed)"
    return true
end

local function reconcilePendingRockPatch()
    local pending = State.PendingRockPatch
    if not pending then return false, false end
    if pending.context and type(pending.context.IsCurrent) == "function" then
        local okCurrent, isCurrent = pcall(pending.context.IsCurrent, pending.context)
        if not okCurrent or not isCurrent then
            State.PendingRockPatch = nil
            return false, false
        end
    end

    local inst = pending.inst
    local removed = not inst or not inst.Parent
    if not removed then
        local okDesc, inWorld = pcall(function() return inst:IsDescendantOf(workspace) end)
        removed = okDesc and not inWorld
    end

    local health = nil
    if not removed then
        local hpObj = inst:FindFirstChild("Health", true)
        if hpObj and hpObj:IsA("ValueBase") then
            health = tonumber(hpObj.Value)
        end
    end

    local serverCountDropped = pending.activeRocksBefore > 0
        and State.RockUpdateSerial > pending.rockUpdateSerial
        and State.ActiveRocks < pending.activeRocksBefore
    local serverConfirmedTargetGone = removed or (health ~= nil and health <= 0)
    if serverCountDropped or serverConfirmedTargetGone then
        return commitRockPatch(pending), false
    end

    if (os.clock() - pending.startedAt) >= 5 then
        State.RockRetryAt[inst] = os.clock() + 1.5
        State.PendingRockPatch = nil
        State.LastAction = "Crack attempt unconfirmed; will retry"
        return false, false
    end

    State.LastAction = "Waiting for server crack confirmation..."
    return false, true
end

function Prehistoric.PatchVolcanoRockOnce(rocks)
    if not automationCurrent() then return false end
    local confirmed, waiting = reconcilePendingRockPatch()
    if confirmed then return true end
    if waiting then return true end
    rocks = rocks or Prehistoric.GetActiveVolcanoRocks()
    if #rocks == 0 then return false end
    local target = rocks[1]
    local targetIsActive = target and isRockActive(target.inst)
    if not targetIsActive then return false end
    local _, hrp = getChar()
    if not hrp then return false end

    local isl = Prehistoric.FindIsland()
    local safePos = target.prompt
        and (target.pos + Vector3.new(0, 6, 0))
        or computeSafeCrackPos(target.pos, isl)
    local aimCF = CFrame.lookAt(safePos, target.pos)

    State.LastAction = string.format("Volcano Rock (%.0fm safe)", target.dist / 3.57)
    if (hrp.Position - safePos).Magnitude > 14 then
        -- A failed route must never fall through into an attack or be reported
        -- as rock progress. The next Forge step re-evaluates the same target.
        return safeMoveTo(aimCF)
    end
    if not automationCurrent() then return false end
    local okAim = pcall(function() hrp.CFrame = aimCF end)
    if not okAim then return false end

    local pending = {
        inst = target.inst,
        activeRocksBefore = math.max(0, tonumber(State.ActiveRocks) or 0),
        rockUpdateSerial = State.RockUpdateSerial,
        startedAt = os.clock(),
        context = currentAutomationContext(),
    }
    local attempted = false

    if target.prompt and target.prompt.Enabled then
        attempted = firePrompt(target.prompt, 0.25)
    else
        local fired, gunName = fireDestructibleGunAt(target.pos, target.part)
        if fired then
            State.LastAction = "Crack -> " .. tostring(gunName)
            attempted = true
        else
            -- Elevated melee fallback (never stands flat in lava!)
            local okAttack, attackResult = pcall(
                performAttack,
                target.inst:IsA("Model") and target.inst or nil,
                target.pos
            )
            attempted = okAttack and attackResult ~= false
        end
    end
    if not automationCurrent() then return false end
    if not attempted then return false end

    State.PendingRockPatch = pending
    reconcilePendingRockPatch()
    -- true means the action was handled. Contribution counters only change in
    -- commitRockPatch(), after the game reports a lower rock count or removes it.
    return true
end

local function releasePrehistoricHover()
    local cb = Polar.Combat or getgenv().PolarCombat
    if cb and type(cb.ReleaseHover) == "function" then
        pcall(cb.ReleaseHover, cb, "prehistoric_island")
    end
end

function Prehistoric.DefendRelicOnce(enemies)
    if not automationCurrent() then return false end
    enemies = enemies or Prehistoric.GetRelicEnemies(nil, 550)
    if #enemies == 0 then
        releasePrehistoricHover()
        return false
    end
    local target = enemies[1]
    local hoverY = tonumber(Config.HoverHeight) or 18
    State.LastAction = string.format("Defend %s (%.0fm)", target.model.Name, target.distRelic / 3.57)
    local cb = Polar.Combat or getgenv().PolarCombat
    if cb and type(cb.MaintainHover) == "function" then
        local ctx = currentAutomationContext()
        local opts = {
            owner = "prehistoric_island",
            preventFallState = true,
            snapDist = 16,
            usePlatform = true,
        }
        if ctx then ctx:Use("combat", "MaintainHover", target.hrp, hoverY, opts)
        else pcall(cb.MaintainHover, cb, target.hrp, hoverY, opts) end
    else
        local _, hrp = getChar()
        if hrp then
            local hoverPos = target.pos + Vector3.new(0, hoverY, 0)
            if (hrp.Position - hoverPos).Magnitude > 18 then
                safeMoveTo(CFrame.new(hoverPos))
            end
        end
    end
    if not automationCurrent() then return false end
    performAttack(target.model, target.pos)
    State.DidContribute = true
    State.MobsHitSession += 1
    return true
end

function Prehistoric.CollectEggOnce(silent)
    if not automationCurrent() then return false end
    if LocalPlayer:GetAttribute("PrehistoricIslandParticipant") ~= true then
        if not silent then notify("Dragon Egg", "Not marked as event participant.", 3) end
        return false
    end
    if State.EggCollectedThisEvent then
        if not silent then notify("Dragon Egg", "Already collected 1 egg this event.", 3) end
        return false
    end
    local items = Prehistoric.GetOwnedItems(false)
    if enforceMaterialCapacity(
        items, "dragonEggs", "maxDragonEggs", "AutoEggs", "TgAutoEggs",
        "Dragon Egg", "DragonEggsCapacityNotified"
    ) then
        return false
    end
    if not items.hasBlackBelt then
        if not silent then
            notify("Dragon Egg", "Missing Dojo Belt (Black) / Dragon Tether!", 4)
        end
        -- Still try prompt once in case player already attuned via quest state
    end
    local eggs = Prehistoric.GetDragonEggs()
    if #eggs == 0 then
        if not silent then notify("Dragon Egg", "No collectable Dragon Egg found.", 2.5) end
        return false
    end
    local target = eggs[1]
    local _, hrp = getChar()
    if not hrp then return false end
    State.LastEggAttemptAt = os.clock()
    if (hrp.Position - target.pos).Magnitude > 12 then
        if not safeMoveTo(CFrame.new(target.pos + Vector3.new(0, 3, 0))) then
            State.LastAction = "Dragon Egg: movement did not complete"
            return false
        end
        task.wait(0.2)
        if not automationCurrent() then return false end
        _, hrp = getChar()
        if not hrp or (hrp.Position - target.pos).Magnitude > 20 then
            State.LastAction = "Dragon Egg: not in pickup range"
            return false
        end
    end
    if not automationCurrent() then return false end
    State.LastEggAttemptAt = os.clock()
    State.LastAction = "Collecting Dragon Egg..."
    local before = items.dragonEggs
    local eventSerialBefore = State.EggConfirmSerial
    local ok = firePrompt(target.prompt, 0.35)
    if not automationCurrent() then return false end
    if not ok then
        State.FailedEggs[target.inst] = os.clock() + 1.5
        State.LastAction = "Dragon Egg prompt did not fire"
        return false
    end
    local after, inventoryConfirmed = waitForMaterialIncrease(
        "Dragon Egg", before, items.dragonEggs, 1.2
    )
    if not automationCurrent() then return false end
    local eventConfirmed = State.EggConfirmSerial > eventSerialBefore
    if inventoryConfirmed then
        State.EggCollectedThisEvent = true
        State.EggsSession += 1
        State.FailedEggs[target.inst] = nil
        State.LastAction = "Dragon Egg collected (server/inventory confirmed)"
        local db = Polar.DB or getgenv().PolarDB
        if db and type(db.AppendLog) == "function" then
            pcall(db.AppendLog, db, "drops", { source = "PrehistoricIsland", reward = "Dragon Egg" }, 100)
        end
        sendExternalAlert(
            "Dragon Egg Collected!",
            string.format("Inventory: %d/%d", math.max(before, after), items.maxDragonEggs),
            16750848
        )
        return true
    end
    if eventConfirmed then
        State.LastAction = "Egg event finished without a local inventory increase"
        return false
    end
    -- A local prompt disappearing is not proof of a server grant. Retry the
    -- same egg after a short delay unless the official event or inventory moves.
    State.FailedEggs[target.inst] = os.clock() + 1.5
    State.LastAction = "Dragon Egg pickup unconfirmed; retrying"
    return false
end

function Prehistoric.CollectBoneOnce()
    if not automationCurrent() then return false end
    local items = Prehistoric.GetOwnedItems(false)
    if enforceMaterialCapacity(
        items, "dinoBones", "maxDinoBones", "AutoBones", "TgAutoBones",
        "Dinosaur Bones", "DinoBonesCapacityNotified"
    ) then
        return false
    end
    local bones = Prehistoric.GetDinoBonePickups()
    if #bones == 0 then
        State.LastAction = "No collectable Dinosaur Bones nearby"
        return false
    end
    local target = bones[1]
    State.LastBoneAttemptAt = os.clock()
    State.LastAction = string.format("Dino Bone (%.0fm)", target.dist / 3.57)
    local _, hrp = getChar()
    if not hrp then return false end
    if (hrp.Position - target.pos).Magnitude > 10 then
        if not safeMoveTo(CFrame.new(target.pos + Vector3.new(0, 2.5, 0))) then
            State.BoneRetryAt[target.inst] = os.clock() + 0.8
            State.LastAction = "Dino Bone: movement did not complete"
            return false
        end
        task.wait(0.15)
        if not automationCurrent() then return false end
        _, hrp = getChar()
        if not hrp or (hrp.Position - target.pos).Magnitude > 18 then
            State.BoneRetryAt[target.inst] = os.clock() + 0.8
            State.LastAction = "Dino Bone: not in pickup range"
            return false
        end
    end
    if not automationCurrent() then return false end
    local attempted = false
    if target.prompt and target.prompt.Enabled then
        attempted = firePrompt(target.prompt, 0.2)
    elseif target.touch and target.part and type(firetouchinterest) == "function" then
        if hrp then
            local okStart = pcall(firetouchinterest, hrp, target.part, 0)
            local okEnd = pcall(firetouchinterest, hrp, target.part, 1)
            attempted = okStart and okEnd
        end
    end
    if not attempted then
        State.BoneRetryAt[target.inst] = os.clock() + 1.5
        State.LastAction = "Dino Bone pickup could not be triggered"
        return false
    end
    local after, inventoryConfirmed = waitForMaterialIncrease(
        "Dinosaur Bones", items.dinoBones, items.dinoBones, 1.2
    )
    if not automationCurrent() then return false end
    if inventoryConfirmed then
        State.VisitedBones[target.inst] = true
        State.BoneRetryAt[target.inst] = nil
        State.DinoBonesSession += 1
        State.LastAction = string.format("Dinosaur Bone collected (%d/%d)", after, items.maxDinoBones)
        return true
    end
    -- Keep an unconfirmed pickup eligible for retry. Never blacklist it before
    -- the inventory acknowledges the material.
    State.BoneRetryAt[target.inst] = os.clock() + 1.5
    State.LastAction = "Dino Bone pickup unconfirmed; retrying"
    return false
end

function Prehistoric.StopAll()
    getgenv()._PolarForgeWantPrehistoric = false
    Config.FullyPrehistoric = false
    Config.AutoHuntIsland = false
    Config.AutoVolcano = false
    Config.AutoDefend = false
    Config.AutoEggs = false
    Config.AutoBones = false
    Config.AutoBlazeEmbers = false
    Config.AutoStartEvent = false
    Config.AutoHopIfNoIsland = false
    setFeatureOption("FullyPrehistoric", false, _ui.TgFullyPrehistoric)
    setFeatureOption("AutoHuntIsland", false, _ui.TgAutoHuntIsland)
    setFeatureOption("AutoVolcano", false, _ui.TgAutoVolcano)
    setFeatureOption("AutoDefend", false, _ui.TgAutoDefend)
    setFeatureOption("AutoStartEvent", false, _ui.TgAutoStartEvent)
    setFeatureOption("AutoHopIfNoIsland", false, _ui.TgAutoHopIfNoIsland)
    setFeatureOption("AutoEggs", false, _ui.TgAutoEggs)
    setFeatureOption("AutoBones", false, _ui.TgAutoBones)
    syncFullChildVisibility()
    State.PendingRockPatch = nil
    table.clear(State.RockRetryAt)
    table.clear(State.BoneRetryAt)
    releasePrehistoricHover()
    cancelMove()
    State.LastAction = "Stopped"
end

-- ==============================================================================
-- NPCS, CRAFTING & DOJO ENGINE (Fossil Expert, Dragon Hunter, Dojo, Wizard)
-- Verified via CraftingRecipes, CraftWindow.Requests, DojoTrainer, DragonWizard
-- ==============================================================================
function Prehistoric.FindFossilExpert(isl)
    local wn = workspace:FindFirstChild("NPCs")
    local direct = wn and wn:FindFirstChild("Fossil Expert")
    if direct then return direct end
    isl = isl or Prehistoric.FindIsland()
    if isl then
        local inIsl = isl:FindFirstChild("Fossil Expert", true)
        if inIsl then return inIsl end
    end
    local rn = ReplicatedStorage:FindFirstChild("NPCs")
    local stored = rn and rn:FindFirstChild("Fossil Expert")
    if stored then
        local pos = select(1, getInstPos(stored))
        if pos and pos.Y > -2000 then
            return stored
        end
    end
    return nil
end

function Prehistoric.TeleportToNPC(npcName)
    if npcName == "Fossil Expert" then
        local fe = Prehistoric.FindFossilExpert()
        if not fe then
            notify("Fossil Expert", "Not spawned (only appears on Prehistoric Island).", 3.5)
            return false
        end
        local p = select(1, getInstPos(fe))
        if p then
            safeMoveTo(CFrame.new(p + Vector3.new(0, 3, 4)))
            State.LastAction = "TP Fossil Expert"
            return true
        end
        return false
    end
    local wn = workspace:FindFirstChild("NPCs")
    local live = wn and wn:FindFirstChild(npcName)
    if live then
        local p = select(1, getInstPos(live))
        if p then
            safeMoveTo(CFrame.new(p + Vector3.new(0, 3, 4)))
            State.LastAction = "TP " .. npcName
            return true
        end
    end
    local coord = NPC_COORDS[npcName]
    if coord then
        safeMoveTo(CFrame.new(coord + Vector3.new(0, 3, 4)))
        State.LastAction = "TP " .. npcName
        return true
    end
    notify("Prehistoric NPC", npcName .. " position not found.", 3)
    return false
end

function Prehistoric.FetchCraftAndQuestData(force)
    local now = os.clock()
    if not force and State.CraftSnapshot and (now - (State.LastDataFetchAt or 0)) < 30 then
        return State.CraftSnapshot
    end
    State.LastDataFetchAt = now
    local snap = {
        belts = {},
        progress = {},
        foundPrehistoric = false,
        recipes = {},
        fetchedAt = now,
    }
    local rfData = getRemote("RF/GetCraftPlayerData")
    if rfData then
        local ok, data = pcall(function() return rfData:InvokeServer() end)
        if ok and type(data) == "table" and type(data.DragonQuest) == "table" then
            local dq = data.DragonQuest
            State.DragonQuest = dq
            snap.belts = type(dq.Belts) == "table" and dq.Belts or {}
            snap.progress = type(dq.Progress) == "table" and dq.Progress or {}
            snap.foundPrehistoric = dq.FoundPrehistoric == true
        end
    end
    local rfCraft = getRemote("RF/Craft")
    if rfCraft then
        for _, meta in ipairs(RECIPE_META) do
            local okP, poss = pcall(function() return rfCraft:InvokeServer("PossibleHardcode", meta.key) end)
            local okC, chk = pcall(function() return rfCraft:InvokeServer("Check", meta.key) end)
            local entry = {
                key = meta.key,
                short = meta.short,
                npc = meta.npc,
                reqBelt = meta.reqBelt,
                unlocked = okP and poss == true,
                could = false,
                required = {},
            }
            if okC and type(chk) == "table" then
                entry.could = chk.Result and chk.Result.Could == true or false
                entry.required = type(chk.Required) == "table" and chk.Required or {}
            end
            snap.recipes[meta.key] = entry
            State.CraftReady[meta.key] = entry.could
        end
    end
    State.CraftSnapshot = snap
    return snap
end

function Prehistoric.CraftRecipe(recipeKey, qty, silent)
    local meta = nil
    for _, m in ipairs(RECIPE_META) do
        if m.key == recipeKey then meta = m; break end
    end
    if not meta then
        if not silent then notify("Craft", "Unknown recipe: " .. tostring(recipeKey), 3) end
        return false, "unknown_recipe"
    end
    local rfCraft = getRemote("RF/Craft")
    if not rfCraft then
        if not silent then notify("Craft", "RF/Craft missing.", 3) end
        return false, "missing_remote"
    end
    local okP, poss = pcall(function() return rfCraft:InvokeServer("PossibleHardcode", recipeKey) end)
    if okP and poss == false then
        local msg = meta.short .. " locked" .. (meta.reqBelt and (" (need " .. meta.reqBelt .. " Belt)") or "")
        if not silent then notify("Craft Locked", msg, 4) end
        return false, msg
    end
    local okC, chk = pcall(function() return rfCraft:InvokeServer("Check", recipeKey) end)
    if okC and type(chk) == "table" and chk.Result and chk.Result.Could == false then
        local missing = {}
        for _, req in ipairs(chk.Required or {}) do
            local have = tonumber(req.Count) or 0
            local need = tonumber(req.Required) or 0
            if have < need then
                table.insert(missing, string.format("%s %d/%d", tostring(req.Name), have, need))
            end
        end
        local msg = (#missing > 0) and table.concat(missing, ", ") or "Requirements not met"
        if not silent then notify("Missing Mats", meta.short .. ": " .. msg, 4.5) end
        return false, msg
    end
    -- Move near relevant NPC if available (Fossil Expert on island, or Dragon Hunter at Dojo)
    if meta.npc == "Fossil Expert" then
        local fe = Prehistoric.FindFossilExpert()
        if fe then
            local p = select(1, getInstPos(fe))
            local _, hrp = getChar()
            if p and hrp and (hrp.Position - p).Magnitude > 20 then
                safeMoveTo(CFrame.new(p + Vector3.new(0, 3, 4)))
                task.wait(0.25)
            end
        end
    elseif meta.npc == "Dragon Hunter" and NPC_COORDS["Dragon Hunter"] then
        local _, hrp = getChar()
        if hrp and (hrp.Position - NPC_COORDS["Dragon Hunter"]).Magnitude > 25 then
            safeMoveTo(CFrame.new(NPC_COORDS["Dragon Hunter"] + Vector3.new(0, 3, 4)))
            task.wait(0.25)
        end
    end

    local ok, res = pcall(function()
        return rfCraft:InvokeServer("Craft", recipeKey, math.max(1, math.floor(tonumber(qty) or 1)))
    end)
    local inv = Polar.Inventory or getgenv().PolarInventory
    if inv and type(inv.Refresh) == "function" then
        pcall(inv.Refresh, true)
    end
    task.defer(function()
        pcall(Prehistoric.FetchCraftAndQuestData, true)
    end)
    if ok and res ~= false then
        if not silent then notify("Crafted!", meta.short .. " -> " .. tostring(res or "OK"), 4) end
        State.LastAction = "Crafted " .. meta.short
        return true, res
    end
    if not silent then notify("Craft Failed", tostring(res or "Rejected (stand closer to NPC)"), 4) end
    return false, res
end

function Prehistoric.DojoTrainerAction(claim)
    local rf = getRemote("RF/InteractDragonQuest")
    if not rf then
        notify("Dojo Trainer", "RF/InteractDragonQuest missing.", 3)
        return false
    end
    local _, hrp = getChar()
    if hrp and (hrp.Position - NPC_COORDS["Dojo Trainer"]).Magnitude > 25 then
        safeMoveTo(CFrame.new(NPC_COORDS["Dojo Trainer"] + Vector3.new(0, 3, 4)))
        task.wait(0.25)
    end
    local cmd = claim and "ClaimQuest" or "RequestQuest"
    local ok, res = pcall(function()
        return rf:InvokeServer({ NPC = "Dojo Trainer", Command = cmd })
    end)
    if not ok then
        logError("Prehistoric.Dojo", res)
        notify("Dojo Trainer", "Error calling remote.", 3)
        return false
    end
    task.defer(function() pcall(Prehistoric.FetchCraftAndQuestData, true) end)
    if claim then
        notify("Dojo Claim", res and "Belt quest claimed!" or "Quest not ready to claim.", 4)
        return res == true
    end
    if type(res) == "table" and type(res.Quest) == "table" then
        local q = res.Quest
        notify("Dojo " .. tostring(q.BeltName or "") .. " Belt", string.format("%s (%s/%s)", tostring(q.QuestName or "Quest"), tostring(q.Progress or 0), tostring(q.Goal or "?")), 5)
        return true
    elseif type(res) == "table" and res.Completed then
        notify("Dojo Trainer", "All belt trainings completed!", 4)
        return true
    elseif type(res) == "table" and res.Timeout then
        notify("Dojo Trainer", "Daily training limit reached.", 4)
        return false
    end
    notify("Dojo Trainer", tostring(res or "Requires Dragon Talon proficiency."), 4)
    return false
end

function Prehistoric.DragonHunterAction(context)
    local rf = getRemote("RF/DragonHunter")
    if not rf then
        notify("Dragon Hunter", "RF/DragonHunter missing.", 3)
        return false
    end
    local _, hrp = getChar()
    if hrp and (hrp.Position - NPC_COORDS["Dragon Hunter"]).Magnitude > 25 then
        safeMoveTo(CFrame.new(NPC_COORDS["Dragon Hunter"] + Vector3.new(0, 3, 4)))
        task.wait(0.25)
    end
    local ok, res, extra = pcall(function()
        return rf:InvokeServer({ Context = context })
    end)
    if not ok then
        logError("Prehistoric.Hunter", res)
        notify("Dragon Hunter", "Error invoking remote.", 3)
        return false
    end
    if res == false or res == nil then
        notify("Dragon Hunter", "No response (move closer to NPC).", 3.5)
        return false
    end
    if res == "Locked" then
        notify("Dragon Hunter", "Locked: complete more Dojo belts first.", 4)
        return false
    end
    if context == "PurchaseRecipe" then
        if res == true then
            notify("Dragon Hunter", "Skin recipe purchased!", 4)
            return true
        end
        notify("Dragon Hunter", (type(extra) == "table" and extra.Context == "Material") and "Not enough materials." or "Purchase failed.", 3.5)
        return false
    end
    if type(res) == "table" and res.Text then
        notify("Dragon Hunter", tostring(res.Text):gsub("<[^>]+>", ""):sub(1, 120), 5)
    else
        notify("Dragon Hunter", context .. ": OK", 3.5)
    end
    return true
end

function Prehistoric.DragonWizardAction(command)
    local rf = getRemote("RF/InteractDragonQuest")
    if not rf then
        notify("Dragon Wizard", "RF/InteractDragonQuest missing.", 3)
        return false
    end
    local ok, res = pcall(function()
        return rf:InvokeServer({ NPC = "Dragon Wizard", Command = command })
    end)
    if not ok then
        logError("Prehistoric.Wizard", res)
        notify("Dragon Wizard", "Error invoking remote.", 3)
        return false
    end
    if not res then
        notify("Dragon Wizard", "Move closer to Dragon Wizard (Dojo) first.", 4)
        return false
    end
    if command == "LearnTether" then
        task.defer(function() pcall(Prehistoric.FetchCraftAndQuestData, true) end)
        notify("Dragon Wizard", res == true and "Dragon Tether learned!" or "Requirements not met (need Black Belt).", 4.5)
        return res == true
    end
    if type(res) == "table" then
        local bits = {}
        if res.CanLearnTether then table.insert(bits, "Can Learn Tether!") end
        if res.TetherLearned then table.insert(bits, "Tether OK") end
        if res.CanTransform then table.insert(bits, "Can become Draco!") end
        if res.AvailableVQuest then table.insert(bits, "VQuest: " .. tostring(res.AvailableVQuest)) end
        notify("Dragon Wizard", (#bits > 0) and table.concat(bits, " • ") or "Complete Dojo belts first.", 4.5)
    else
        notify("Dragon Wizard", tostring(res), 3.5)
    end
    return true
end

-- ==============================================================================
-- PASSIVE NETWORK LISTENERS (Read-only, zero hooks!)
-- ==============================================================================
local function setupListeners()
    local pe = getRemote("RE/PrehistoricEvent")
    if pe and pe:IsA("RemoteEvent") then
        table.insert(_conns, pe.OnClientEvent:Connect(function(cmd, val)
            if not isAlive() then return end
            State.LastEventMsgAt = os.clock()
            if cmd == "Rocks" and type(val) == "number" then
                State.ActiveRocks = val
                State.RockUpdateSerial += 1
                State.EventActive = true
            elseif cmd == "Mobs" and type(val) == "number" then
                State.ActiveMobs = val
                State.EventActive = true
            elseif cmd == "UpdatePressure" and type(val) == "number" then
                State.Pressure = val
                State.EventActive = true
                if Config.AlertOnSpawn and val >= (tonumber(Config.EmergencyPressurePct) or 78) and (os.clock() - State.LastPressureWarnAt) >= 20 then
                    State.LastPressureWarnAt = os.clock()
                    notify("Volcano Pressure!", string.format("Pressure at %d%%!", math.floor(val)), 4)
                end
            elseif cmd == "ListenToRelicHealth" then
                if not State.EventActive then
                    State.DidContribute = false
                    State.EggCollectedThisEvent = false
                    State.EventStartAt = os.clock()
                    table.clear(State.FailedEggs)
                    table.clear(State.VisitedBones)
                    table.clear(State.BoneRetryAt)
                    table.clear(State.RockRetryAt)
                    State.PendingRockPatch = nil
                end
                State.EventActive = true
            elseif cmd == "HideLabels" then
                State.EventActive = false
                State.EventStartAt = 0
                State.ActiveRocks = 0
                State.ActiveMobs = 0
                State.Pressure = 0
                State.PendingRockPatch = nil
                table.clear(State.FailedEggs)
                table.clear(State.VisitedBones)
                table.clear(State.BoneRetryAt)
                table.clear(State.RockRetryAt)
            end
        end))
    end

    local ce = getRemote("RE/CollectedDragonEgg")
    if ce and ce:IsA("RemoteEvent") then
        table.insert(_conns, ce.OnClientEvent:Connect(function()
            if not isAlive() then return end
            State.EggCollectedThisEvent = true
            State.EggConfirmSerial += 1
            local inv = Polar.Inventory or getgenv().PolarInventory
            if inv and type(inv.Refresh) == "function" then
                pcall(inv.Refresh, true)
            end
        end))
    end

    local rh = getRemote("RE/PlayRelicHitEffect")
    if rh and rh:IsA("RemoteEvent") then
        table.insert(_conns, rh.OnClientEvent:Connect(function()
            if not isAlive() then return end
            State.LastRelicHitAt = os.clock()
            local _, _, pct = Prehistoric.GetRelicHealth()
            State.RelicPct = pct
            if Config.AlertOnSpawn and pct <= (tonumber(Config.EmergencyRelicPct) or 93) and (os.clock() - State.LastRelicWarnAt) >= 12 then
                State.LastRelicWarnAt = os.clock()
                notify("Relic Under Attack!", string.format("Relic HP: %d%% (need 90%%+ for Egg)", math.floor(pct)), 4.5)
            end
        end))
    end

    -- Official Prehistoric Raid Timer (ReplicatedStorage.Remotes.Raids -> TopHUDList.RaidTimer)
    local raidsEv = ReplicatedStorage:FindFirstChild("Remotes") and ReplicatedStorage.Remotes:FindFirstChild("Raids")
    if raidsEv and raidsEv:IsA("RemoteEvent") then
        table.insert(_conns, raidsEv.OnClientEvent:Connect(function(cmd, dur, startTime)
            if not isAlive() then return end
            if cmd == "StartTimer" and type(dur) == "number" then
                State.RaidTimerDeadline = (tonumber(startTime) or workspace:GetServerTimeNow()) + dur
            elseif cmd == "Finished" then
                State.RaidTimerDeadline = nil
            end
        end))
    end

    -- Dragon Hunter Dojo Blaze Embers (from DojoTrainerClient)
    local de = getRemote("RE/DragonDojoEmber")
    if de and de:IsA("RemoteEvent") then
        table.insert(_conns, de.OnClientEvent:Connect(function(args)
            if not isAlive() or not Config.AutoBlazeEmbers then return end
            if type(args) ~= "table" or args.Context ~= "SpawnEmber" or type(args.Embers) ~= "table" then return end
            local function collect(ctx)
                for _, cf in ipairs(args.Embers) do
                    if not isAlive() or not Config.AutoBlazeEmbers or (ctx and not ctx:IsCurrent()) then break end
                    if typeof(cf) == "CFrame" then
                        if not safeMoveTo(cf + Vector3.new(0, 2, 0)) then break end
                        if ctx then
                            if not ctx:Wait(0.28) then break end
                        else
                            task.wait(0.28)
                            if not isAlive() or not Config.AutoBlazeEmbers then break end
                        end
                        if ctx and not ctx:IsCurrent() then break end
                        pcall(function() de:FireServer() end)
                    end
                end
                local inv = Polar.Inventory or getgenv().PolarInventory
                if (not ctx or ctx:IsCurrent()) and inv and type(inv.Refresh) == "function" then
                    pcall(inv.Refresh, true)
                end
            end
            local forge = Polar.Forge or getgenv().PolarForge
            if forge and type(forge.RunTaskCallback) == "function" then
                local ownerId = nil
                for _, candidateId in ipairs({ "dragon_dojo", "prehistoric_island" }) do
                    local candidate = forge.Tasks and forge.Tasks[candidateId]
                    if candidate and candidate.state == "RUNNING" and forge:Owns(candidateId, "travel") then
                        ownerId = candidateId
                        break
                    end
                end
                if ownerId then forge:RunTaskCallback(ownerId, collect) end
            end
        end))
    end
end

-- ==============================================================================
-- LIGHTWEIGHT DRAWING ESP (Relic, Rocks, Eggs, Bones, Golems, Allies + Roles)
-- ==============================================================================
local function clearDrawings()
    for _, d in ipairs(_drawings) do
        pcall(function() d:Remove() end)
    end
    table.clear(_drawings)
end

local function makeText(txt, pos3, col)
    if typeof(Drawing) ~= "table" or type(Drawing.new) ~= "function" then return end
    local cam = workspace.CurrentCamera
    if not cam then return end
    local sp, onScreen = cam:WorldToViewportPoint(pos3)
    if not onScreen then return end
    local t = Drawing.new("Text")
    t.Text = txt
    t.Size = 13
    t.Center = true
    t.Outline = true
    t.Color = col
    t.Position = Vector2.new(sp.X, sp.Y)
    t.Visible = true
    table.insert(_drawings, t)
end

local function updateESP()
    clearDrawings()
    if not Config.ESPEnabled or not isSea3() then return end
    local isl = Prehistoric.FindIsland()
    if not isl then return end
    local _, hrp = getChar()
    local myPos = hrp and hrp.Position or Vector3.new()

    local relic = Prehistoric.GetRelic(isl)
    if relic then
        local p = select(1, getInstPos(relic))
        if p then
            local _, _, pct = Prehistoric.GetRelicHealth(isl)
            local col = (pct >= 93) and Color3.fromRGB(74, 222, 128) or Color3.fromRGB(248, 113, 113)
            makeText(string.format("RELIC %d%% (%.0fm)", math.floor(pct), (p - myPos).Magnitude / 3.57), p + Vector3.new(0, 8, 0), col)
        end
    end

    local rocks = Prehistoric.GetActiveVolcanoRocks(isl)
    for _, rk in ipairs(rocks) do
        makeText(string.format("ROCK (%.0fm)", rk.dist / 3.57), rk.pos + Vector3.new(0, 3, 0), Color3.fromRGB(251, 146, 60))
    end

    for _, egg in ipairs(Prehistoric.GetDragonEggs(isl)) do
        makeText(string.format("DRAGON EGG (%.0fm)", egg.dist / 3.57), egg.pos + Vector3.new(0, 3, 0), Color3.fromRGB(250, 204, 21))
    end

    for _, b in ipairs(Prehistoric.GetDinoBonePickups(isl)) do
        makeText(string.format("BONE (%.0fm)", b.dist / 3.57), b.pos + Vector3.new(0, 2, 0), Color3.fromRGB(229, 231, 235))
    end

    local enemies = Prehistoric.GetRelicEnemies(isl, 550)
    for _, en in ipairs(enemies) do
        makeText(string.format("%s (%.0fm)", en.model.Name, en.distRelic / 3.57), en.pos + Vector3.new(0, 5, 0), Color3.fromRGB(248, 113, 113))
    end

    local squad = Prehistoric.GetSquadStatus(isl, rocks, enemies)
    for _, al in ipairs(squad.allies) do
        local col = (al.role == "Volcano") and Color3.fromRGB(251, 146, 60)
            or (al.role == "Defend" and Color3.fromRGB(56, 189, 248) or Color3.fromRGB(163, 230, 53))
        local tag = ROLE_LABELS[al.role] or al.role
        makeText(string.format("%s [%s%s]", al.displayName, tag, al.source == "manual" and "*" or ""), al.hrp.Position + Vector3.new(0, 4.5, 0), col)
    end
end

-- ==============================================================================
-- STATUS CARD (RichText V4.1)
-- ==============================================================================
function Prehistoric.FormatStatusCard()
    local isl = Prehistoric.FindIsland()
    local st = Prehistoric.GetEventStatus(isl)
    local items = Prehistoric.GetOwnedItems(false)
    local _, hrp = getChar()

    local islStr
    if isl then
        local p = select(1, getInstPos(isl))
        local d = (p and hrp) and string.format(" (%dm)", math.floor((p - hrp.Position).Magnitude / 3.57)) or ""
        local ev = st.eventActive and '<font color="#FB923C">EVENT</font>' or '<font color="#4ADE80">ACTIVE</font>'
        islStr = '<b>' .. ev .. '</b><font color="#9CA3AF">' .. d .. '</font>'
    else
        islStr = '<font color="#9CA3AF">Not spawned</font>'
    end

    local relCol = (st.relicPct >= 93) and "#4ADE80" or ((st.relicPct >= 90) and "#FACC15" or "#F87171")
    local partStr = st.isParticipant and '<font color="#4ADE80">YES</font>' or '<font color="#9CA3AF">NO</font>'
    local beltOk = items.hasBlackBelt or (State.DragonQuest and type(State.DragonQuest.Belts) == "table" and State.DragonQuest.Belts.Black ~= nil)
    local beltStr = beltOk and '<font color="#4ADE80">OK</font>' or '<font color="#F87171">NO</font>'
    local sgStr = items.bestCrackGun
        and ('<font color="#4ADE80">' .. (items.bestCrackGun == "Skull Guitar" and "SG" or (items.bestCrackGun == "Bazooka" and "BZ" or "CN")) .. '</font>')
        or '<font color="#FACC15">NO</font>'
    local contribStr = State.DidContribute and '<font color="#4ADE80">OK</font>' or '<font color="#FACC15">NEED</font>'
    local magCol = (items.volcanicMagnet > 0) and "#4ADE80" or "#F87171"

    -- Real official RaidTimer (Remotes.Raids / TopHUDList.RaidTimer), fallback ~05:00 estimate
    local timerStr = ""
    local realSec, isRealTimer = nil, false
    if State.RaidTimerDeadline then
        local rem = math.floor(State.RaidTimerDeadline - workspace:GetServerTimeNow())
        if rem >= 0 and rem <= 900 then
            realSec, isRealTimer = rem, true
        end
    end
    if not realSec then
        local pg = LocalPlayer:FindFirstChild("PlayerGui")
        local rt = pg and pg:FindFirstChild("Main") and pg.Main:FindFirstChild("TopHUDList") and pg.Main.TopHUDList:FindFirstChild("RaidTimer")
        if rt and rt:IsA("TextLabel") and rt.Visible then
            local mm, ss = string.match(rt.Text or "", "(%d+):(%d+)")
            if mm and ss then
                local minutes = tonumber(mm)
                local seconds = tonumber(ss)
                if minutes and seconds then
                    realSec, isRealTimer = minutes * 60 + seconds, true
                end
            end
        end
    end
    if realSec then
        timerStr = string.format(' <font color="#9CA3AF">•</font> <font color="#38BDF8">%02d:%02d</font>', math.floor(realSec / 60), realSec % 60)
    elseif st.eventActive and State.EventStartAt and State.EventStartAt > 0 then
        local rem = math.max(0, 300 - math.floor(os.clock() - State.EventStartAt))
        timerStr = string.format(' <font color="#9CA3AF">•</font> <font color="#9CA3AF">~%02d:%02d</font>', math.floor(rem / 60), rem % 60)
    end

    local squadLine = "Solo"
    if Config.AllyMode ~= "Solo" then
        local sq = Prehistoric.GetSquadStatus(isl)
        if #sq.allies == 0 then
            squadLine = Config.AllyMode .. " (0 allies)"
        else
            local parts = {}
            for i = 1, math.min(#sq.allies, 3) do
                local a = sq.allies[i]
                table.insert(parts, string.format("%s:%s%s", a.displayName:sub(1, 8), ROLE_LABELS[a.role] or a.role, a.source == "manual" and "*" or ""))
            end
            if #sq.allies > 3 then table.insert(parts, "+" .. tostring(#sq.allies - 3)) end
            squadLine = Config.AllyMode .. " | " .. table.concat(parts, ", ")
        end
    end

    return table.concat({
        '<font color="#9CA3AF">Island</font>  ' .. islStr .. '  <font color="#9CA3AF">Part:</font> ' .. partStr,
        string.format('<font color="#9CA3AF">Event</font>   <font color="#FB923C">P:%d%%</font> <font color="#9CA3AF">•</font> <font color="%s">Relic:%d%%</font> <font color="#9CA3AF">• R:%d M:%d</font>%s', math.floor(st.pressure), relCol, math.floor(st.relicPct), st.activeRocks, st.activeMobs, timerStr),
        string.format('<font color="#9CA3AF">Inv</font>     <font color="#E5E7EB">B:%d/%d • E:%d/%d • </font><font color="%s">Mag:%d</font>',
            items.dinoBones, items.maxDinoBones, items.dragonEggs, items.maxDragonEggs, magCol, items.volcanicMagnet),
        string.format('<font color="#9CA3AF">Check</font>   Belt:%s <font color="#9CA3AF">•</font> Gun:%s <font color="#9CA3AF">•</font> Contrib:%s <font color="#9CA3AF">•</font> <b><font color="#38BDF8">%s</font></b>', beltStr, sgStr, contribStr, tostring(State.LastPolarRole)),
        '<font color="#9CA3AF">Squad</font>   <font color="#E5E7EB">' .. squadLine .. '</font>',
        '<font color="#9CA3AF">State</font>   <font color="#E5E7EB">' .. tostring(State.LastAction) .. '</font>',
    }, "\n")
end

function Prehistoric.FormatCraftCard()
    local snap = State.CraftSnapshot
    if not snap then
        return '<font color="#9CA3AF">Loading NPC &amp; Craft data...</font>'
    end
    local beltShort = { White = "W", Yellow = "Y", Orange = "O", Green = "G", Blue = "B", Purple = "P", Red = "R", Black = "BLK" }
    local ownedBelts = {}
    for _, nm in ipairs(BELT_ORDER) do
        if snap.belts[nm] then
            table.insert(ownedBelts, beltShort[nm] or nm)
        end
    end
    local progParts = {}
    for k, v in pairs(snap.progress or {}) do
        table.insert(progParts, tostring(k) .. ":" .. tostring(v))
    end
    local beltLine = (#ownedBelts > 0 and table.concat(ownedBelts, " ") or "None")
        .. (#progParts > 0 and ("  <font color=\"#FACC15\">(" .. table.concat(progParts, ",") .. ")</font>") or "")
        .. (snap.foundPrehistoric and '  <font color="#4ADE80">Found</font>' or "")

    local lines = {
        '<font color="#9CA3AF">Belts</font>   <font color="#E5E7EB">' .. beltLine .. '</font>',
    }
    for _, meta in ipairs(RECIPE_META) do
        local rec = snap.recipes[meta.key]
        if rec then
            local status
            if rec.could then
                status = '<b><font color="#4ADE80">READY</font></b>'
            elseif not rec.unlocked then
                status = '<font color="#F87171">LOCKED' .. (rec.reqBelt and (" (" .. rec.reqBelt .. ")") or "") .. '</font>'
            else
                local miss = {}
                for _, req in ipairs(rec.required or {}) do
                    local have = tonumber(req.Count) or 0
                    local need = tonumber(req.Required) or 0
                    if have < need then
                        local sn = tostring(req.Name):gsub("Dinosaur Bones", "Bones"):gsub("Dragon Scale", "Scale"):gsub("Blaze Ember", "Ember"):gsub("Dragon Egg", "Egg"):gsub("Scrap Metal", "Scrap"):gsub("Mini Tusk", "Tusk")
                        table.insert(miss, string.format("%s %d/%d", sn, have, need))
                    end
                end
                status = '<font color="#FACC15">' .. ((#miss > 0) and table.concat(miss, ", ") or "Missing") .. '</font>'
            end
            table.insert(lines, string.format('<font color="#9CA3AF">%-11s</font> %s', meta.short, status))
        end
    end
    return table.concat(lines, "\n")
end

-- ==============================================================================
-- AUTOMATION LOOP (Fully Prehistoric + Standalone Modes)
-- ==============================================================================
local function isPrehistoricOwned()
    return (Config.FullyPrehistoric or Config.AutoHuntIsland or Config.AutoVolcano or Config.AutoDefend or Config.AutoEggs or Config.AutoBones) == true
end

syncForgeIntent = function()
    getgenv()._PolarForgeWantPrehistoric = isPrehistoricOwned()
end

local function setSeaAutoSail(seaEvents, enabled)
    if not seaEvents or type(seaEvents.Config) ~= "table" then return false end
    seaEvents.Config.AutoSail = enabled == true
    local dojo = Polar.DragonDojo or getgenv().PolarDragonDojo
    local savedDojoSea = dojo and dojo.State and dojo.State.SavedSeaConfig
    if type(savedDojoSea) == "table" and type(savedDojoSea.AutoSail) == "table" then
        -- This is the delegated Prehistoric navigation policy, not a user edit.
        -- Keep Dojo's compare-and-restore baseline while tracking the value the
        -- Prehistoric task currently owns.
        savedDojoSea.AutoSail.managed = seaEvents.Config.AutoSail
    end
    if seaEvents.State and type(seaEvents.State._ForgeSavedSeaMode) == "table" then
        seaEvents.State._ForgeSavedSeaMode.AutoSail = seaEvents.Config.AutoSail == true
        seaEvents.State._ForgeSavedSeaMode.AutoHuntEvents = seaEvents.Config.AutoHuntEvents == true
        seaEvents.State._ForgeSavedSeaMode.AutoCollectGems = seaEvents.Config.AutoCollectGems == true
    end
    if seaEvents.State and seaEvents.State.AutoSailToggle and type(seaEvents.State.AutoSailToggle.Set) == "function" then
        pcall(seaEvents.State.AutoSailToggle.Set, seaEvents.State.AutoSailToggle, seaEvents.Config.AutoSail == true, true)
    end
    getgenv()._PolarForgeWantSeaEvents = (
        seaEvents.Config.AutoSail == true
        or seaEvents.Config.AutoHuntEvents == true
        or seaEvents.Config.AutoCollectGems == true
    )
    return true
end

local function setPara(p, txt)
    if not p then return end
    if p.SetDesc then pcall(p.SetDesc, p, txt)
    elseif p.Set then pcall(p.Set, p, txt) end
end

local function stepAutomation()
    if not automationCurrent() or not isSea3() then return end
    reconcilePendingRockPatch()
    local isl = Prehistoric.FindIsland()
    local hasIsl = (isl ~= nil)

    if hasIsl and not State.LastIslandPresent and Config.AlertOnSpawn then
        sendExternalAlert("Prehistoric Island Spawned!", "Prehistoric Island detected in Sea 3.", 16744448)
    end
    State.LastIslandPresent = hasIsl

    local st = Prehistoric.GetEventStatus(isl)
    local capacityItems = nil
    local dinoBonesAtCapacity = false
    local dragonEggsAtCapacity = false
    if Config.FullyPrehistoric or Config.AutoEggs or Config.AutoBones then
        capacityItems = Prehistoric.GetOwnedItems(false)
        dinoBonesAtCapacity = enforceMaterialCapacity(
            capacityItems, "dinoBones", "maxDinoBones", "AutoBones", "TgAutoBones",
            "Dinosaur Bones", "DinoBonesCapacityNotified"
        )
        dragonEggsAtCapacity = enforceMaterialCapacity(
            capacityItems, "dragonEggs", "maxDragonEggs", "AutoEggs", "TgAutoEggs",
            "Dragon Egg", "DragonEggsCapacityNotified"
        )
    end

    -- ==================== FULLY PREHISTORIC (ALL-IN-ONE AUTOPILOT) ====================
    if Config.FullyPrehistoric then
        local items = capacityItems or Prehistoric.GetOwnedItems(false)
        dinoBonesAtCapacity = dinoBonesAtCapacity or items.dinoBones >= items.maxDinoBones
        dragonEggsAtCapacity = dragonEggsAtCapacity or items.dragonEggs >= items.maxDragonEggs
        if Config.StopAtCaps and dinoBonesAtCapacity and dragonEggsAtCapacity then
            State.LastAction = string.format("FULLY: Caps reached (%d/%d bones, %d/%d eggs)",
                items.dinoBones, items.maxDinoBones, items.dragonEggs, items.maxDragonEggs)
            setFeatureOption("FullyPrehistoric", false, _ui.TgFullyPrehistoric)
            syncFullChildVisibility()
            syncForgeIntent()
            notify("Fully Prehistoric", string.format(
                "Both material caps are full: Bones %d/%d, Eggs %d/%d.",
                items.dinoBones, items.maxDinoBones, items.dragonEggs, items.maxDragonEggs
            ), 5)
            return
        end

        -- Detect Volcanic Magnet consumption on island spawn
        if hasIsl and State.LastMagnetCount and State.LastMagnetCount > items.volcanicMagnet then
            notify("Volcanic Magnet", "Magnet consumed — Prehistoric Island spawned!", 4.5)
        end
        State.LastMagnetCount = items.volcanicMagnet

        -- Phase 1: Volcanic Magnet prerequisite + Hunt island via Polar.SeaEvents AutoSail
        if not isl then
            local se = Polar.SeaEvents or getgenv().PolarSeaEvents
            if items.volcanicMagnet == 0 then
                if Config.MagnetMode == "Pause Without Magnet" then
                    if se and se.Config and se.Config.AutoSail then setSeaAutoSail(se, false) end
                    State.LastAction = string.format("PAUSED: 0 Magnet (BE:%d/15 SM:%d/10)", items.blazeEmber, items.scrapMetal)
                    return
                elseif Config.MagnetMode == "Auto Craft / Farm" then
                    if se and se.Config and se.Config.AutoSail then setSeaAutoSail(se, false) end
                    local dojo = Polar.DragonDojo or getgenv().PolarDragonDojo
                    local snap = dojo and dojo.State and dojo.State.Snap or State.CraftSnapshot
                    local hasYellow = (snap and snap.belts and snap.belts.Yellow ~= nil)
                        or (State.DragonQuest and State.DragonQuest.Belts and State.DragonQuest.Belts.Yellow ~= nil)
                    if not hasYellow then
                        State.LastAction = "BLOCKED: Need Yellow Belt for Magnet"
                        return
                    end
                    if items.blazeEmber >= 15 and items.scrapMetal >= 10 then
                        State.LastAction = "FULLY: Crafting Volcanic Magnet..."
                        Prehistoric.CraftRecipe("Volcanic Magnet", 1, false)
                        return
                    elseif items.scrapMetal < 10 and dojo and type(dojo.StepScrapMetalFarm) == "function" then
                        State.LastAction = string.format("FULLY: Scrap Metal %d/10 (Magnet)", items.scrapMetal)
                        dojo.StepScrapMetalFarm()
                        return
                    elseif items.blazeEmber < 15 and dojo and type(dojo.StepHunterForEmbers) == "function" then
                        State.LastAction = string.format("FULLY: Blaze Ember %d/15 (Magnet)", items.blazeEmber)
                        dojo.StepHunterForEmbers()
                        return
                    end
                    State.LastAction = string.format("FULLY: Need Magnet (BE:%d/15 SM:%d/10)", items.blazeEmber, items.scrapMetal)
                    return
                end
            end

            State.NoIslandSince = State.NoIslandSince or os.clock()
            if se and se.Config and not se.Config.AutoSail then
                setSeaAutoSail(se, true)
                se.Config.TargetDanger = 6
            end
            State.LastAction = (items.volcanicMagnet > 0)
                and "FULLY: Hunting Island (D6 + Magnet)"
                or "FULLY: Hunting Island (D6, NO Magnet!)"
            if Config.AutoHopIfNoIsland and (os.clock() - State.NoIslandSince) >= (tonumber(Config.HopTimeoutSec) or 180) then
                local hop = Polar.ServerHop or getgenv().PolarServerHop
                if hop and type(hop.HopLowPop) == "function" then
                    State.NoIslandSince = os.clock()
                    notify("Fully Prehistoric", "No island, hopping...", 3)
                    pcall(hop.HopLowPop)
                end
            end
            return
        end

        State.NoIslandSince = nil
        local se = Polar.SeaEvents or getgenv().PolarSeaEvents
        if se and se.Config and se.Config.AutoSail then
            setSeaAutoSail(se, false)
        end

        -- Phase 2: Post-event loot (Dragon Egg + Dinosaur Bones)
        if st.isParticipant and not State.EggCollectedThisEvent and not dragonEggsAtCapacity
            and items.dragonEggs < items.maxDragonEggs then
            local eggs = Prehistoric.GetDragonEggs(isl)
            if #eggs > 0 and (os.clock() - State.LastEggAttemptAt) >= 1.5 then
                Prehistoric.CollectEggOnce(false)
                return
            end
        end
        if not dinoBonesAtCapacity and items.dinoBones < items.maxDinoBones
            and (os.clock() - State.LastBoneAttemptAt) >= 0.8 then
            local bones = Prehistoric.GetDinoBonePickups(isl)
            if #bones > 0 then
                Prehistoric.CollectBoneOnce()
                return
            end
        end

        -- Phase 3: Active Volcano Event (Ally-coordinated Volcano vs Defend)
        local rocks = Prehistoric.GetActiveVolcanoRocks(isl)
        local enemies = Prehistoric.GetRelicEnemies(isl, 550)
        if st.eventActive or #rocks > 0 or #enemies > 0 then
            local squad = Prehistoric.GetSquadStatus(isl, rocks, enemies)
            local role, reason = Prehistoric.ComputePolarRole(st, squad, rocks, enemies)
            State.LastPolarRole = role
            State.LastRoleReason = reason

            if role == "Volcano" and #rocks > 0 then
                Prehistoric.PatchVolcanoRockOnce(rocks)
                return
            elseif role == "Defend" and #enemies > 0 then
                Prehistoric.DefendRelicOnce(enemies)
                return
            end
            State.LastAction = string.format("FULLY: %s [%s] (wait)", role, reason)
            return
        end

        -- Phase 4: Start the Volcano Event if prompt is ready
        if Config.AutoStartEvent and (os.clock() - State.LastStartAttemptAt) >= 3.5 then
            local pp = Prehistoric.GetStartEventPrompt(isl)
            if pp then
                Prehistoric.StartEventOnce(false)
                return
            end
        end

        -- Phase 5: Idle wait on island
        State.LastPolarRole = "Idle"
        State.LastAction = string.format("FULLY: Wait Event (B:%d/99 E:%d/99)", items.dinoBones, items.dragonEggs)
        return
    end

    -- ==================== STANDALONE TOGGLES ====================
    if Config.AutoHuntIsland then
        if isl then
            State.NoIslandSince = nil
            local se = Polar.SeaEvents or getgenv().PolarSeaEvents
            if se and se.Config and se.Config.AutoSail then setSeaAutoSail(se, false) end
        else
            State.NoIslandSince = State.NoIslandSince or os.clock()
            local se = Polar.SeaEvents or getgenv().PolarSeaEvents
            if se and se.Config and not se.Config.AutoSail then
                setSeaAutoSail(se, true)
                se.Config.TargetDanger = 6
                State.LastAction = "Sailing Danger 6"
            end
        end
    end

    if not isl then
        State.LastPolarRole = "Idle"
        return
    end

    if Config.AutoEggs and st.isParticipant and not State.EggCollectedThisEvent and (os.clock() - State.LastEggAttemptAt) >= 1.5 then
        if #Prehistoric.GetDragonEggs(isl) > 0 then
            Prehistoric.CollectEggOnce(false)
            return
        end
    end
    if Config.AutoBones and (os.clock() - State.LastBoneAttemptAt) >= 0.8 then
        if #Prehistoric.GetDinoBonePickups(isl) > 0 then
            Prehistoric.CollectBoneOnce()
            return
        end
    end

    local rocks = Config.AutoVolcano and Prehistoric.GetActiveVolcanoRocks(isl) or {}
    local enemies = Config.AutoDefend and Prehistoric.GetRelicEnemies(isl, 550) or {}
    if Config.AutoVolcano and Config.AutoDefend then
        local squad = Prehistoric.GetSquadStatus(isl, rocks, enemies)
        local role, reason = Prehistoric.ComputePolarRole(st, squad, rocks, enemies)
        State.LastPolarRole = role
        State.LastRoleReason = reason
        if role == "Volcano" and #rocks > 0 then Prehistoric.PatchVolcanoRockOnce(rocks); return end
        if role == "Defend" and #enemies > 0 then Prehistoric.DefendRelicOnce(enemies); return end
    elseif Config.AutoVolcano and #rocks > 0 then
        State.LastPolarRole = "Volcano"
        Prehistoric.PatchVolcanoRockOnce(rocks)
    elseif Config.AutoDefend and #enemies > 0 then
        State.LastPolarRole = "Defend"
        Prehistoric.DefendRelicOnce(enemies)
    end
end

local function prehistoricNeeds()
    local island = Prehistoric.FindIsland()
    local localWork = island ~= nil and (
        Config.FullyPrehistoric == true
        or Config.AutoVolcano == true
        or Config.AutoDefend == true
        or Config.AutoEggs == true
        or Config.AutoBones == true
    )
    if localWork then
        return { body = true, travel = true, combat = true, haki = true }
    end

    -- With no island, sailing belongs to Sea Events. Only claim the avatar when
    -- Fully Prehistoric is deliberately farming materials for a missing magnet.
    if island == nil and Config.FullyPrehistoric == true
        and Config.MagnetMode == "Auto Craft / Farm" then
        local items = Prehistoric.GetOwnedItems(false)
        if items and (tonumber(items.volcanicMagnet) or 0) <= 0 then
            return { body = true, travel = true, combat = true, haki = true }
        end
    end
    return {}
end

-- ==============================================================================
-- POLAR FORGE INTEGRATION (Priority 77: above Kitsune 76 & Dough/Cake 75!)
-- ==============================================================================
if Polar.Forge and type(Polar.Forge.Register) == "function" then
    Polar.Forge:Register({
        id = "prehistoric_island",
        name = "Prehistoric Island",
        category = "Sea",
        contract = {
            id = "prehistoric_island",
            kind = "EventAutomation",
            module = "polar_prehistoric",
            providers = {
                combat = { "ExecuteAttack", "MaintainHover" },
                inventory = { "GetCount", "GetMaxStack" },
            },
            forge = { maxStepSeconds = 180, maxResourceWaitSeconds = 900 },
            ui = { mode = "sync" },
            lifecycle = { disableOnBlock = false },
        },
        seas = { 3 },
        priority = 77,
        needs = prehistoricNeeds,
        requires = {
            remotes = { "RE/PrehistoricEvent", "RE/CollectedDragonEgg", "RE/PlayRelicHitEffect" },
        },
        isEnabled = function()
            return isAlive() and isSea3() and getgenv()._PolarForgeWantPrehistoric == true
        end,
        when = function()
            if Config.FullyPrehistoric or Config.AutoHuntIsland then return true end
            return Prehistoric.FindIsland() ~= nil
        end,
        onYield = function()
            releasePrehistoricHover()
            cancelMove()
        end,
        onResume = function()
            _savedYield = nil
        end,
        stop = function()
            _savedYield = nil
            Prehistoric.StopAll()
        end,
        onSuspend = function()
            releasePrehistoricHover()
            cancelMove()
        end,
        step = stepAutomation,
    })
end

-- ==============================================================================
-- UI BUILDER (Pages -> SEA EVENTS -> SEA ISLANDS -> Prehistoric Island)
-- ==============================================================================
local function buildAllyDropdownOptions()
    local opts = {}
    local map = {}
    local isl = Prehistoric.FindIsland()
    local list = Prehistoric.GetIslandAllies(isl, isl and 800 or 20000)
    for _, a in ipairs(list) do
        local label = string.format("%s (@%s)", a.player.DisplayName, a.player.Name)
        table.insert(opts, label)
        map[label] = a.player.UserId
    end
    if #opts == 0 then
        table.insert(opts, "(No players)")
    end
    State._allyListCache = opts
    State._allyNameToId = map
    return opts
end

local function BuildUI()
    if not isSea3() then return end
    local islandsTab = Polar.TabSeaIslandsSub or getgenv().PolarTabSeaIslandsSub or Polar.TabSeaEvents or getgenv().PolarTabSeaEvents
    if not islandsTab then return end

    local preSubTab = (type(islandsTab.AddSubCategory) == "function")
        and islandsTab:AddSubCategory({
            Title = "PREHISTORIC ISLAND",
            Desc = "Volcano Event, Dojo & Draco",
        })
        or islandsTab
    Polar.TabPrehistoricSub = preSubTab
    getgenv().PolarTabPrehistoricSub = preSubTab

    local Sec = preSubTab:AddSection("Prehistoric Event")
    _ui.ParaStatus = Sec:AddParagraph({
        Title = "Prehistoric Radar",
        Text = Prehistoric.FormatStatusCard(),
    })
    _ui.TgFullyPrehistoric = Sec:AddToggle({
        Name = "Fully Prehistoric",
        Default = Config.FullyPrehistoric,
        Callback = function(v)
            Config.FullyPrehistoric = (v == true)
            syncFullChildVisibility()
            syncForgeIntent()
            if v then
                notify("Fully Prehistoric", "Autopilot ON: Hunt -> Event (Ally-Aware) -> Egg/Bones!", 4)
            else
                cancelMove()
                releasePrehistoricHover()
                State.LastAction = "Idle"
            end
        end,
    })
    _ui.TgAutoStartEvent = Sec:AddToggle({
        Name = "Fully: Auto Start Event",
        Default = Config.AutoStartEvent,
        Callback = function(v) Config.AutoStartEvent = (v == true) end,
    })
    _ui.TgAutoHopIfNoIsland = Sec:AddToggle({
        Name = "Fully: Auto Hop If No Island (Opt In)",
        Default = Config.AutoHopIfNoIsland,
        Callback = function(v) Config.AutoHopIfNoIsland = (v == true) end,
    })
    syncFullChildVisibility()
    Sec:AddToggle({
        Name = "Alert Spawn / Relic",
        Default = Config.AlertOnSpawn,
        Callback = function(v) Config.AlertOnSpawn = (v == true) end,
    })
    Sec:AddToggle({
        Name = "ESP Island / Rocks / Allies",
        Default = Config.ESPEnabled,
        Callback = function(v)
            Config.ESPEnabled = (v == true)
            if not v then clearDrawings() end
        end,
    })

    local function addTaskToggle(name, key, controlKey)
        _ui[controlKey] = Sec:AddToggle({
            Name = name,
            Default = Config[key],
            Callback = function(v)
                local enabled = v == true
                Config[key] = enabled
                if key ~= "StopAtCaps" and not enabled and not Config.FullyPrehistoric and not Config.AutoEggs
                    and not Config.AutoBones and not Config.AutoVolcano and not Config.AutoDefend then
                    cancelMove()
                    releasePrehistoricHover()
                end
                syncForgeIntent()
            end,
        })
    end
    addTaskToggle("Auto Hunt Island", "AutoHuntIsland", "TgAutoHuntIsland")
    addTaskToggle("Auto Volcano Holes", "AutoVolcano", "TgAutoVolcano")
    addTaskToggle("Auto Defend Relic", "AutoDefend", "TgAutoDefend")
    addTaskToggle("Auto Dragon Eggs", "AutoEggs", "TgAutoEggs")
    addTaskToggle("Auto Dino Bones", "AutoBones", "TgAutoBones")
    addTaskToggle("Stop Fully at Both Material Caps", "StopAtCaps", "TgStopAtCaps")

    local contracts = Polar.Contracts or getgenv().PolarContracts
    if contracts and type(contracts.AddInventoryRule) == "function" then
        local items = Prehistoric.GetOwnedItems(false)
        local ruleSpecs = {
            {
                item = "Dinosaur Bones",
                maximum = items.maxDinoBones or MAX_DINO_BONES,
                enabled = { target = Config, key = "AutoBones" },
                control = _ui.TgAutoBones,
                title = "Auto Dinosaur Bones",
            },
            {
                item = "Dragon Egg",
                maximum = items.maxDragonEggs or MAX_DRAGON_EGGS,
                enabled = { target = Config, key = "AutoEggs" },
                control = _ui.TgAutoEggs,
                title = "Auto Dragon Egg",
            },
        }
        for _, rule in ipairs(ruleSpecs) do
            rule.provider = "inventory"
            rule.method = "GetCount"
            rule.maximumProvider = "inventory"
            rule.maximumMethod = "GetMaxStack"
            rule.scope = "feature"
            rule.notify = false -- enforceMaterialCapacity owns the single user notification
            pcall(contracts.AddInventoryRule, contracts, "prehistoric_island", rule)
        end
    end

    Sec:AddDropdown({
        Name = "Magnet Mode",
        Options = { "Auto Craft / Farm", "Hunt Anyway (Low Rate)", "Pause Without Magnet" },
        Default = Config.MagnetMode,
        Callback = function(v) Config.MagnetMode = tostring(v) end,
    })
    Sec:AddToggle({
        Name = "Skull Guitar for Cracks",
        Default = Config.UseSkullGuitarCracks,
        Callback = function(v) Config.UseSkullGuitarCracks = (v == true) end,
    })
    Sec:AddSlider({
        Name = "Crack Standoff (No Lava)",
        Min = 18, Max = 65, Default = Config.CrackStandoffDist, Step = 2, Decimals = 0, Suffix = " st",
        Callback = function(v) Config.CrackStandoffDist = math.clamp(tonumber(v) or 34, 18, 65) end,
    })
    Sec:AddSlider({
        Name = "Crack Hover Height",
        Min = 10, Max = 36, Default = Config.CrackHoverY, Step = 2, Decimals = 0, Suffix = " st",
        Callback = function(v) Config.CrackHoverY = math.clamp(tonumber(v) or 18, 10, 36) end,
    })
    _ui.DdAllyMode = Sec:AddDropdown({
        Name = "Ally Mode",
        Options = { "Auto", "Manual", "Solo" },
        Default = Config.AllyMode,
        Callback = function(v) Config.AllyMode = tostring(v) end,
    })
    _ui.DdPolarRole = Sec:AddDropdown({
        Name = "Polar Role",
        Options = { "Auto", "Volcano", "Defend" },
        Default = Config.PolarRole,
        Callback = function(v) Config.PolarRole = tostring(v) end,
    })

    local allyOpts = buildAllyDropdownOptions()
    local selectedAlly = allyOpts[1]
    local selectedAllyRole = "Volcano (Holes)"
    _ui.DdAllies = Sec:AddDropdown({
        Name = "Manual Ally",
        Options = allyOpts,
        Default = selectedAlly,
        Callback = function(v) selectedAlly = tostring(v) end,
    })
    _ui.SetSelectedAlly = function(v) selectedAlly = tostring(v) end
    _ui.DdAllyRole = Sec:AddDropdown({
        Name = "Ally Role",
        Options = { "Auto", "Volcano (Holes)", "Defend (NPCs)", "Both (Flex)", "Ignore" },
        Default = selectedAllyRole,
        Callback = function(v) selectedAllyRole = tostring(v) end,
    })
    _ui.BtnApplyRole = Sec:AddButton({
        Name = "Apply Role / Refresh Allies",
        Callback = function()
            local uid = State._allyNameToId[selectedAlly]
            if uid then
                local norm = normalizeRole(selectedAllyRole)
                Config.ManualRoles[tostring(uid)] = norm
                notify("Squad Role", string.format("%s -> %s", selectedAlly, ROLE_LABELS[norm] or norm), 3)
            end
            local fresh = buildAllyDropdownOptions()
            if _ui.DdAllies and type(_ui.DdAllies.Refresh) == "function" then
                _ui.DdAllies:Refresh(fresh, true)
                selectedAlly = fresh[1]
            end
        end,
    })
    _ui.BtnClearRoles = Sec:AddButton({
        Name = "Clear Manual Roles",
        Callback = function()
            table.clear(Config.ManualRoles)
            notify("Squad Role", "All manual roles cleared (back to Auto).", 2.5)
        end,
    })

    local safeMap = {
        ["Guarantee Participation"] = "GuaranteeParticipation",
        ["Relic Critical Override"] = "EmergencyRelicOverride",
        ["Pressure Critical Override"] = "EmergencyPressureOverride",
        ["Help When Role Idle"] = "HelpOtherWhenIdle",
    }
    local safeDef = {}
    for lbl, k in pairs(safeMap) do safeDef[lbl] = Config[k] == true end
    _ui.DdSafetyOverrides = Sec:AddDropdown({
        Name = "Safety Overrides",
        Multi = true,
        Options = {
            "Guarantee Participation", "Relic Critical Override",
            "Pressure Critical Override", "Help When Role Idle",
        },
        Default = safeDef,
        Callback = function(sel)
            for lbl, k in pairs(safeMap) do Config[k] = sel[lbl] == true end
        end,
    })
    _ui.SliderEmergencyRelic = Sec:AddSlider({
        Name = "Emergency Relic %",
        Min = 85, Max = 99, Default = Config.EmergencyRelicPct, Step = 1, Decimals = 0, Suffix = "%",
        Callback = function(v) Config.EmergencyRelicPct = math.clamp(tonumber(v) or 93, 85, 99) end,
    })
    _ui.SliderEmergencyPressure = Sec:AddSlider({
        Name = "Emergency Pressure %",
        Min = 50, Max = 95, Default = Config.EmergencyPressurePct, Step = 1, Decimals = 0, Suffix = "%",
        Callback = function(v) Config.EmergencyPressurePct = math.clamp(tonumber(v) or 78, 50, 95) end,
    })

    local forge = Polar.LiveGraph or Polar.Forge or getgenv().PolarForge
    if forge and type(forge.BindUI) == "function" then
        local fullyPrehistoric = function() return Config.FullyPrehistoric == true end
        forge:BindUI(_ui.TgAutoStartEvent, {
            functionId = "prehistoric_island",
            controlId = "prehistoric.auto_start_event",
            mode = "sync",
            visibleWhen = fullyPrehistoric,
        })
        forge:BindUI(_ui.TgAutoHopIfNoIsland, {
            functionId = "prehistoric_island",
            controlId = "prehistoric.auto_hop",
            mode = "sync",
            visibleWhen = fullyPrehistoric,
        })
        local manualOnly = function() return Config.AllyMode == "Manual" end
        local notSolo = function() return Config.AllyMode ~= "Solo" end
        forge:BindUI(_ui.DdAllies, { functionId = "prehistoric_island", controlId = "prehistoric.allies", mode = "sync", visibleWhen = manualOnly })
        forge:BindUI(_ui.DdAllyRole, { functionId = "prehistoric_island", controlId = "prehistoric.ally_role", mode = "sync", visibleWhen = manualOnly })
        forge:BindUI(_ui.BtnApplyRole, { functionId = "prehistoric_island", controlId = "prehistoric.apply_role", mode = "sync", visibleWhen = manualOnly })
        forge:BindUI(_ui.BtnClearRoles, { functionId = "prehistoric_island", controlId = "prehistoric.clear_roles", mode = "sync", visibleWhen = manualOnly })
        forge:BindUI(_ui.DdPolarRole, { functionId = "prehistoric_island", controlId = "prehistoric.polar_role", mode = "sync", visibleWhen = notSolo })
        forge:BindUI(_ui.DdSafetyOverrides, { functionId = "prehistoric_island", controlId = "prehistoric.safety_overrides", mode = "sync", visibleWhen = notSolo })
        forge:BindUI(_ui.SliderEmergencyRelic, { functionId = "prehistoric_island", controlId = "prehistoric.emergency_relic", mode = "sync", visibleWhen = notSolo })
        forge:BindUI(_ui.SliderEmergencyPressure, { functionId = "prehistoric_island", controlId = "prehistoric.emergency_pressure", mode = "sync", visibleWhen = notSolo })
    end

    local selectedAction = "TP Prehistoric Island"
    Sec:AddDropdown({
        Name = "Quick Action",
        Options = {
            "TP Prehistoric Island",
            "TP Relic",
            "Start Event",
            "Patch 1 Volcano Rock",
            "Defend 1 Mob",
            "Collect Dragon Egg",
            "Collect Dino Bone",
            "Refresh Allies",
            "Stop All Prehistoric",
        },
        Default = selectedAction,
        Callback = function(v) selectedAction = tostring(v) end,
    })
    Sec:AddButton({
        Name = "Run Action",
        Callback = function()
            if selectedAction == "TP Prehistoric Island" then
                Prehistoric.TeleportToIsland()
            elseif selectedAction == "TP Relic" then
                Prehistoric.TeleportToRelic()
            elseif selectedAction == "Start Event" then
                Prehistoric.StartEventOnce(false)
            elseif selectedAction == "Patch 1 Volcano Rock" then
                if not Prehistoric.PatchVolcanoRockOnce() then notify("Prehistoric", "No active volcano rocks.", 2.5) end
            elseif selectedAction == "Defend 1 Mob" then
                if not Prehistoric.DefendRelicOnce() then notify("Prehistoric", "No enemies near Relic.", 2.5) end
            elseif selectedAction == "Collect Dragon Egg" then
                Prehistoric.CollectEggOnce(false)
            elseif selectedAction == "Collect Dino Bone" then
                if not Prehistoric.CollectBoneOnce() then notify("Prehistoric", "No bone pickups found.", 2.5) end
            elseif selectedAction == "Refresh Allies" then
                local fresh = buildAllyDropdownOptions()
                if _ui.DdAllies and type(_ui.DdAllies.Refresh) == "function" then
                    _ui.DdAllies:Refresh(fresh, true)
                    selectedAlly = fresh[1]
                end
                notify("Squad", string.format("%d player(s) listed.", (#fresh == 1 and fresh[1] == "(No players)") and 0 or #fresh), 2.5)
            else
                Prehistoric.StopAll()
                notify("Prehistoric Island", "Stopped.", 2.5)
            end
        end,
    })
end

-- ==============================================================================
-- BOOT & CLEANUP
-- ==============================================================================
setupListeners()
pcall(BuildUI)

table.insert(_conns, RunService.RenderStepped:Connect(function()
    if not isAlive() then return end
    if Config.ESPEnabled then
        pcall(updateESP)
    end
end))

task.spawn(function()
    local lastUI = 0
    local lastAllyRefresh = 0
    local lastCraftUI = 0
    if isSea3() then
        task.defer(function()
            if isAlive() then
                pcall(Prehistoric.FetchCraftAndQuestData, true)
                if _ui.ParaCraft then setPara(_ui.ParaCraft, Prehistoric.FormatCraftCard()) end
            end
        end)
    end
    while isAlive() do
        local now = os.clock()
        if (now - lastUI) >= 0.75 then
            lastUI = now
            reconcilePendingRockPatch()
            local items = Prehistoric.GetOwnedItems(false)
            enforceMaterialCapacity(
                items, "dinoBones", "maxDinoBones", "AutoBones", "TgAutoBones",
                "Dinosaur Bones", "DinoBonesCapacityNotified"
            )
            enforceMaterialCapacity(
                items, "dragonEggs", "maxDragonEggs", "AutoEggs", "TgAutoEggs",
                "Dragon Egg", "DragonEggsCapacityNotified"
            )
            if _ui.ParaStatus then
                setPara(_ui.ParaStatus, Prehistoric.FormatStatusCard())
            end
        end
        if (now - lastCraftUI) >= 15.0 then
            lastCraftUI = now
            if _ui.ParaCraft then
                setPara(_ui.ParaCraft, Prehistoric.FormatCraftCard())
            end
        end
        if (now - lastAllyRefresh) >= 5.0 then
            lastAllyRefresh = now
            local fresh = buildAllyDropdownOptions()
            if _ui.DdAllies and type(_ui.DdAllies.Refresh) == "function" then
                local cur = (type(_ui.DdAllies.GetValue) == "function") and _ui.DdAllies:GetValue() or nil
                local missing = (cur == nil) or (table.find(fresh, cur) == nil)
                pcall(function() _ui.DdAllies:Refresh(fresh, missing) end)
                if missing and _ui.SetSelectedAlly and fresh[1] then
                    _ui.SetSelectedAlly(fresh[1])
                end
            end
        end
        task.wait(0.25)
    end
end)

getgenv()._PolarPrehistoricCleanup = function()
    releasePrehistoricHover()
    clearDrawings()
    for _, c in ipairs(_conns) do
        pcall(function() c:Disconnect() end)
    end
    table.clear(_conns)
end

Prehistoric.IsOwned = isPrehistoricOwned
Prehistoric.DestructibleGuns = DESTRUCTIBLE_GUNS
Prehistoric.ComputeSafeCrackPos = computeSafeCrackPos
Polar.Prehistoric = Prehistoric
getgenv().PolarPrehistoric = Prehistoric

return Prehistoric
