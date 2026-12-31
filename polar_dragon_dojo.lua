--[[
    ==============================================================================
    POLAR HUB | DOJO, DRACO, DRAGONSTORM & NPCS ENGINE (polar_dragon_dojo.lua)
    Verified against Blox Fruits Update 31 via decompiles of:
      - DialoguesList.NPCs.{DojoTrainer,DragonHunter,DragonWizard,
                            TalonTeacher,DragonTamer,DracoV4Upgrader}
      - Controllers.{DojoTrainerClient,UI.CraftWindow.Requests}
      - Modules.{Data.CraftingRecipes,CraftUtil}
      - Live RF/GetCraftPlayerData & RF/Craft on PID 4808
      - Blox Fruits Wiki (8 Dojo Belts, Draco V1-V4, Dragonstorm, Blaze Embers)

    Lives inside:
      Pages -> SEA EVENTS -> SEA ISLANDS -> PREHISTORIC ISLAND -> DOJO & DRACO
    Exposed globally via: Polar.DragonDojo / getgenv().PolarDragonDojo
    ==============================================================================
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local VirtualUser = game:GetService("VirtualUser")

local LocalPlayer = Players.LocalPlayer
while not LocalPlayer do
    task.wait(0.1)
    LocalPlayer = Players.LocalPlayer
end

local Polar = getgenv().Polar or {}
getgenv().Polar = Polar

local mySession = (tonumber(getgenv()._PolarDragonDojoSessionId) or 0) + 1
getgenv()._PolarDragonDojoSessionId = mySession

if type(getgenv()._PolarDragonDojoCleanup) == "function" then
    pcall(getgenv()._PolarDragonDojoCleanup)
end

local function isAlive()
    return getgenv()._PolarDragonDojoSessionId == mySession
end

local function isSea3()
    if Polar and type(Polar.GetSea) == "function" then
        return Polar.GetSea() == 3
    end
    local pid = game.PlaceId
    return pid == 7449423635 or pid == 107567784013444 or pid == 100117331123089 or pid == 100117331123088
end

-- ==============================================================================
-- VERIFIED CONSTANTS (Coords, Belts, Recipes, Dragon Crew / Venom Crew Spots)
-- ==============================================================================
local BELT_ORDER = { "White", "Yellow", "Orange", "Green", "Blue", "Purple", "Red", "Black" }
local BELT_SHORT = { White = "W", Yellow = "Y", Orange = "O", Green = "G", Blue = "B", Purple = "P", Red = "R", Black = "BLK" }
local BELT_DESC = {
    White = "20-30 NPCs +-100 lvl",
    Yellow = "5 Sharks/Piranhas (Sea)",
    Orange = "MANUAL: 1 Player Trade [12h CD]",
    Green = "Stay Danger 4-6 (5-10 min)",
    Blue = "MANUAL: Fruit Swap w/ Player",
    Purple = "3 Elite Pirates [12h CD]",
    Red = "Terrorshark / Rumbling Waters",
    Black = "Prehistoric + 3 Dino Bones",
}

local MANUAL_BELTS = {
    Orange = "Orange Belt requires 1 real trade with another player.",
    Blue = "Blue Belt requires picking up & returning a dropped fruit with another player.",
}

-- Verified Sea 3 Scrap Metal & level-matched mob spots (from sea3.lua)
local SCRAP_SPOTS = {
    { names = { "pirate millionaire", "pistol billionaire" }, cf = CFrame.new(-450.2, 107.6, 5950.7) }, -- Port Town
    { names = { "forest pirate" }, cf = CFrame.new(-13234.1, 331.4, -7625.5) },                       -- Floating Turtle
    { names = { "jungle pirate" }, cf = CFrame.new(-12680.4, 389.9, -9902.1) },                       -- Floating Turtle
}

local LEVEL_SPOTS = {
    { minLvl = 2600, names = { "grand devotee", "high disciple", "ocean prophet", "sea chanter", "coral pirate", "reef bandit" }, cf = CFrame.new(9637.2, -1993.2, 9616.3) },
    { minLvl = 2450, names = { "skull slayer", "serpent hunter", "isle champion", "sun-kissed warrior", "island boy", "isle outlaw" }, cf = CFrame.new(-16665.2, 104.5, 1579.6) },
    { minLvl = 2200, names = { "head baker", "baking staff", "cake guard", "cookie crafter", "candy rebel", "sweet thief" }, cf = CFrame.new(-1928.3, 37.7, -12840.6) },
    { minLvl = 1975, names = { "posessed mummy", "demonic soul", "living zombie", "reborn skeleton" }, cf = CFrame.new(-9517.0, 172.0, 6078.4) },
    { minLvl = 1775, names = { "musketeer pirate", "jungle pirate", "mythological pirate", "forest pirate" }, cf = CFrame.new(-12680.4, 389.9, -9902.1) },
    { minLvl = 1500, names = { "venomous assailant", "hydra enforcer", "dragon crew archer", "dragon crew warrior", "pirate millionaire" }, cf = CFrame.new(5214.3, 1003.5, 759.5) },
}

local NPC_POS = {
    ["Dojo Trainer"] = Vector3.new(5868, 1204, 870),
    ["Dragon Hunter"] = Vector3.new(5862, 1205, 807),
    ["Dragon Wizard"] = Vector3.new(5771, 1205, 804), -- Verified live Hydra Dojo (PID 4808)
    ["Dragon Tamer"] = Vector3.new(5392, 1109, 959),  -- Verified live Hydra Island (PID 4808)
    ["Uzoth"] = Vector3.new(5661, 1210, 863),         -- Verified live Hydra Island (PID 4808)
    ["Draco Statue"] = Vector3.new(-8, -7542, 16),
}

local HYDRA_SPOTS = {
    DragonCrew = CFrame.new(6735.1, 126.9, -711.1), -- Dragon Crew Warrior & Archer (Dragon Scale)
    VenomCrew = CFrame.new(5214.3, 1003.5, 759.5),  -- Hydra Enforcer & Venomous Assailant (Blaze Ember)
}

local RECIPE_META = {
    { key = "DinoHood", label = "Dino Hood (Fossil Expert)", short = "Dino Hood", npc = "Fossil Expert" },
    { key = "TRexSkull", label = "T-Rex Skull (Fossil Expert)", short = "T-Rex Skull", npc = "Fossil Expert" },
    { key = "Volcanic Magnet", label = "Volcanic Magnet (Hunter)", short = "Volc Magnet", npc = "Dragon Hunter", reqBelt = "Yellow" },
    { key = "Dragonheart", label = "Dragonheart (Hunter)", short = "Dragonheart", npc = "Dragon Hunter", reqBelt = "Red" },
    { key = "Dragonstorm", label = "Dragonstorm (Hunter)", short = "Dragonstorm", npc = "Dragon Hunter", reqBelt = "Red" },
}

local Config = {
    AutoDojoBelts = false,
    AutoBlazeEmbers = false,
    AutoDragonScale = false,
    AutoUnlockDraco = false,
    DracoGoal = "V1 (Draco Race)", -- "V1 (Draco Race)" | "V2 (5 Fire Flowers)" | "V3 (Terrorshark)"
    AutoTransformDraco = false,     -- Explicit opt-in before switching player's race!
    AutoFarmDragonstorm = false,
    AutoCraftWhenReady = false,     -- Explicit opt-in before spending materials!
    HoverHeight = 20,
}

local DRAGON_DOJO_CENTER = Vector3.new(5280.21, 1007.665, 391.7) -- Verified from EffectContainer.Ember

local State = {
    Snap = nil,
    LastFetchAt = 0,
    ActiveBeltQuest = nil,   -- { BeltName, QuestName, Progress, Goal, Description }
    LastBeltClaimAttemptAt = 0,
    BeltTimeout = false,
    BeltCooldownObservedAt = nil,
    BeltCooldownUntilAt = nil,
    BeltCompleted = false,
    BeltRecheckRequested = false,
    BlazeAtCapacity = false,
    BlazeCapacityNotified = false,
    HunterQuestType = nil,   -- "trees" | "venom" | "enforcer" | "unknown"
    HunterQuestText = "None",
    HunterStartEmbers = nil,
    HunterEmbersThisQuest = 0,
    HunterQuestStartedAt = 0,
    HunterDoneSignal = false,
    LastEmberNotifAt = 0,
    LastDoneNotifAt = 0,
    InCombatNow = false,
    StartedTreeFarm = false,
    WizardStatus = nil,
    LastWizardSpeakAt = 0,
    LastHornedManCheckAt = 0,
    DracoTrackedGoal = nil,
    LastQuestCheckAt = 0,
    LastHunterCallAt = 0,
    LastAttackAt = 0,
    LastAction = "Idle",
    Blocker = nil,
    LastManualNotifyAt = 0,
    _savedYield = nil,
    SavedSeaConfig = nil,
    StartedElite = false,
    StartedHornedMan = false,
    EliteBaseline = nil,
    HornedManBaseline = nil,
    StartedPrehistoric = false,
    PrehistoricBaseline = nil,
    DelegatedAutomation = nil,
    DracoV2Begun = false,
    DracoV2FlowersReadySeen = false,
    DracoV2CompletePending = false,
    DracoV3TerrorSeen = false,
    DracoV3Begun = false,
    DracoV3CompletePending = false,
    LastDracoV3StatusCheckAt = 0,
    LastAscensionBeginAt = 0,
    LastAscensionCompleteAt = 0,
    DojoModeSwitchReady = false,
}

local DOJO_BELT_COOLDOWN_SECONDS = 12 * 60 * 60
local DRACO_UNLOCK_CONTRACT_ID = "dragon_dojo.draco_unlock"
local DOJO_FEATURE_UNLOCK_ID = "dragon_dojo.route.draco_unlock"
local DOJO_FEATURE_SCALE_ID = "dragon_dojo.route.dragon_scale"

local function beltCooldownUntilAt()
    if State.BeltTimeout ~= true then return 0 end
    local untilAt = tonumber(State.BeltCooldownUntilAt)
    if not untilAt or untilAt <= 0 then
        State.BeltCooldownObservedAt = os.time()
        untilAt = State.BeltCooldownObservedAt + DOJO_BELT_COOLDOWN_SECONDS
        State.BeltCooldownUntilAt = untilAt
    end
    return untilAt
end

local function beltCooldownIsActive()
    return State.BeltTimeout == true and beltCooldownUntilAt() > os.time()
end

local _conns = {}
local _ui: { [string]: any } = {}

local Dojo = {
    _Loaded = true,
    Config = Config,
    State = State,
}

local function isDojoOwned()
    return (Config.AutoDojoBelts or Config.AutoBlazeEmbers or Config.AutoDragonScale or Config.AutoUnlockDraco or Config.AutoFarmDragonstorm) == true
end

local function syncForgeIntent()
    getgenv()._PolarForgeWantDojo = isDojoOwned()
end

local function currentAutomationContext()
    local forge = Polar.Forge or getgenv().PolarForge
    return forge and type(forge.GetCurrentContext) == "function" and forge:GetCurrentContext() or nil
end

local function automationCurrent()
    local ctx = currentAutomationContext()
    return ctx == nil or ctx:IsCurrent()
end

-- ==============================================================================
-- HELPERS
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

local function logError(src, err)
    local forge = Polar.Forge or getgenv().PolarForge
    if forge and type(forge.ReportError) == "function" then
        pcall(forge.ReportError, forge, src, err, { category = "DragonDojo", severity = "ERROR" })
    elseif Polar.Diagnostics and type(Polar.Diagnostics.LogError) == "function" then
        pcall(Polar.Diagnostics.LogError, Polar.Diagnostics, src, err, "DragonDojo", "ERROR")
    end
end

local function setPara(p, txt)
    if not p then return end
    if p.SetDesc then pcall(p.SetDesc, p, txt)
    elseif p.Set then pcall(p.Set, p, txt) end
end

local function getRemote(name)
    local mods = ReplicatedStorage:FindFirstChild("Modules")
    local net = mods and mods:FindFirstChild("Net")
    return net and net:FindFirstChild(name) or nil
end

local function getCommF()
    local rem = ReplicatedStorage:FindFirstChild("Remotes")
    return rem and rem:FindFirstChild("CommF_") or nil
end

local function getChar()
    local c = LocalPlayer.Character
    if not c then return nil, nil, nil end
    return c, c:FindFirstChild("HumanoidRootPart"), c:FindFirstChildOfClass("Humanoid")
end

local DojoMoveGeneration = 0

local function safeMoveTo(cf)
    if typeof(cf) ~= "CFrame" then return false end
    local ctx = currentAutomationContext()
    if ctx and not ctx:IsCurrent() then return false end
    local moveGeneration = DojoMoveGeneration
    if ctx and type(ctx.MoveTo) == "function" then
        -- Use Forge's lease-aware movement entry point in an automation task.
        -- Polar's shortcuts remain available for ordinary Dojo movement.
        local ok, moved = pcall(ctx.MoveTo, ctx, cf, {})
        if moveGeneration ~= DojoMoveGeneration then return false end
        return ok and moved == true and automationCurrent()
    end
    local tp = Polar.Teleport or getgenv().PolarTeleport
    if tp and type(tp.To) == "function" then
        local ok, moved = pcall(tp.To, tp, cf, {})
        if moveGeneration ~= DojoMoveGeneration then return false end
        return ok and moved == true and automationCurrent()
    end
    return false
end

local function cancelMove()
    DojoMoveGeneration += 1
    local tp = Polar.Teleport or getgenv().PolarTeleport
    if tp and type(tp.CancelOwner) == "function" then
        pcall(tp.CancelOwner, tp, "dragon_dojo")
    elseif tp and type(tp.Cancel) == "function" then
        pcall(tp.Cancel, tp)
    end
    local tr = Polar.Travel or getgenv().PolarTravel
    if tr and type(tr.CancelOwner) == "function" then
        pcall(tr.CancelOwner, tr, "dragon_dojo")
    elseif tr and type(tr.Cancel) == "function" then
        pcall(tr.Cancel, tr)
    end
end

local function getLiveNPCPos(npcName)
    local wn = workspace:FindFirstChild("NPCs")
    local live = wn and wn:FindFirstChild(npcName)
    if live then
        local ok, piv = pcall(live.GetPivot, live)
        if ok and typeof(piv) == "CFrame" then return piv.Position end
    end
    if npcName == "Fossil Expert" then
        local pre = Polar.Prehistoric or getgenv().PolarPrehistoric
        if pre and type(pre.FindFossilExpert) == "function" then
            local okFind, fe = pcall(pre.FindFossilExpert)
            if not okFind then fe = nil end
            if fe then
                local ok, piv = pcall(fe.GetPivot, fe)
                if ok and typeof(piv) == "CFrame" and piv.Position.Y > -2000 then
                    return piv.Position
                end
            end
        end
        return nil
    end
    return NPC_POS[npcName]
end

local function ensureNearNPC(npcName, maxDist)
    if not automationCurrent() then return false end
    local pos = getLiveNPCPos(npcName)
    if not pos then return false end
    local _, hrp = getChar()
    if not hrp then return false end
    if (hrp.Position - pos).Magnitude > (maxDist or 24) then
        safeMoveTo(CFrame.new(pos + Vector3.new(0, 3, 4)))
        local t0 = os.clock()
        while isAlive() and (os.clock() - t0) < 3.0 do
            if not automationCurrent() then return false end
            local _, hNow = getChar()
            if hNow and (hNow.Position - pos).Magnitude <= (maxDist or 24) then return true end
            task.wait(0.1)
        end
        if not automationCurrent() then return false end
        local _, hNow = getChar()
        return hNow ~= nil and (hNow.Position - pos).Magnitude <= (maxDist or 24)
    end
    return true
end

local function releaseCombatHover()
    State.InCombatNow = false
    local cb = Polar.Combat or getgenv().PolarCombat
    if cb and type(cb.ReleaseHover) == "function" then
        pcall(cb.ReleaseHover, cb, "dragon_dojo")
    end
    if cb and type(cb.ReleaseMobCluster) == "function" then
        pcall(cb.ReleaseMobCluster, cb, "dragon_dojo")
    end
end

local function combatCall(methodName, ...)
    local cb = Polar.Combat or getgenv().PolarCombat
    if not cb or type(cb[methodName]) ~= "function" then return false, "capability_unavailable" end
    local ctx = currentAutomationContext()
    if ctx and type(ctx.Use) == "function" then
        return ctx:Use("combat", methodName, ...)
    end
    return pcall(cb[methodName], cb, ...)
end

local function attackMob(mob, hrpTarget, extraMobs)
    if not automationCurrent() then return false end
    local tool = nil
    if Polar and type(Polar.EquipTool) == "function" then
        local ok, t = pcall(Polar.EquipTool, "Melee", { fallbacks = { "Sword", "Blox Fruit" }, returnCurrentIfMissing = true, waitSec = 0 })
        if ok then tool = t end
    end
    local cb = Polar.Combat or getgenv().PolarCombat
    if cb and type(cb.ExecuteAttack) == "function" then
        local hitPart = hrpTarget
        if type(cb.GetValidHitPart) == "function" then
            local okPart, validPart = combatCall("GetValidHitPart", mob, {})
            if okPart and validPart then hitPart = validPart end
        end
        local okA, did = combatCall("ExecuteAttack", mob, hitPart, {
            minCooldown = 0.03,
            owner = "dragon_dojo",
            extraMobs = extraMobs,
            maxAoE = 6,
        })
        if okA and did then return true end
    end
    local now = os.clock()
    if (now - State.LastAttackAt) < 0.09 then return false end
    State.LastAttackAt = now
    if tool then pcall(function() tool:Activate() end) end
    pcall(function()
        VirtualUser:CaptureController()
        VirtualUser:Button1Down(Vector2.new(0, 0), workspace.CurrentCamera and workspace.CurrentCamera.CFrame or CFrame.new())
        task.defer(function()
            pcall(function()
                VirtualUser:Button1Up(Vector2.new(0, 0), workspace.CurrentCamera and workspace.CurrentCamera.CFrame or CFrame.new())
            end)
        end)
    end)
    return true
end

local function findNearestEnemy(nameSubstrings, fallbackCF, maxDist)
    local enemies = workspace:FindFirstChild("Enemies")
    local _, hrp = getChar()
    if not hrp then return nil, nil end
    local bestMob, bestHrp, bestD = nil, nil, maxDist or 1800
    if enemies then
        for _, m in ipairs(enemies:GetChildren()) do
            if m:IsA("Model") then
                local nl = string.lower(m.Name)
                local match = (nameSubstrings == nil)
                if not match then
                    for _, sub in ipairs(nameSubstrings) do
                        if string.find(nl, sub, 1, true) then match = true; break end
                    end
                end
                if match then
                    local h = m:FindFirstChildOfClass("Humanoid")
                    local r = m:FindFirstChild("HumanoidRootPart")
                    if h and r and h.Health > 0 then
                        local d = (r.Position - hrp.Position).Magnitude
                        if d < bestD then
                            bestD, bestMob, bestHrp = d, m, r
                        end
                    end
                end
            end
        end
    end
    if bestMob then return bestMob, bestHrp end
    if fallbackCF and (hrp.Position - fallbackCF.Position).Magnitude > 120 then
        safeMoveTo(fallbackCF + Vector3.new(0, 20, 0))
    end
    return nil, nil
end

local function findNearbyFireFlower()
    local _, hrp = getChar()
    if not hrp then return nil, nil end
    local best, bestPos, bestD = nil, nil, 2500
    for _, ch in ipairs(workspace:GetChildren()) do
        if string.find(string.lower(ch.Name), "fireflower", 1, true) or string.find(string.lower(ch.Name), "fire flower", 1, true) then
            local p = ch:IsA("BasePart") and ch.Position or (ch:IsA("Model") and ch:GetPivot().Position) or nil
            if p then
                local d = (p - hrp.Position).Magnitude
                if d < bestD then best, bestPos, bestD = ch, p, d end
            end
        end
    end
    return best, bestPos
end

-- ==============================================================================
-- LIVE SNAPSHOT: BELTS, RECIPES, INVENTORY, RACE, MASTERY
-- ==============================================================================
function Dojo.FetchSnapshot(force)
    local now = os.clock()
    if not force and State.Snap and (now - (State.LastFetchAt or 0)) < 20 then
        return State.Snap
    end
    State.LastFetchAt = now
    local inv = Polar.Inventory or getgenv().PolarInventory
    local function gc(nm)
        if inv and type(inv.GetCount) == "function" then
            local ok, v = pcall(inv.GetCount, nm)
            local amount = tonumber(v)
            if ok and amount then return math.max(0, math.floor(amount)) end
        end
        return 0
    end
    local dataFolder = LocalPlayer:FindFirstChild("Data")
    local race = dataFolder and dataFolder:FindFirstChild("Race") and tostring(dataFolder.Race.Value) or "?"
    local beli = dataFolder and dataFolder:FindFirstChild("Beli") and tonumber(dataFolder.Beli.Value) or 0
    local frags = dataFolder and dataFolder:FindFirstChild("Fragments") and tonumber(dataFolder.Fragments.Value) or 0
    local talonMas = (inv and inv.GetMastery) and select(2, pcall(inv.GetMastery, "Dragon Talon")) or 0
    talonMas = tonumber(talonMas) or 0

    local snap = {
        belts = {},
        progress = {},
        foundPrehistoric = false,
        upZ = false,
        upX = false,
        upC = false,
        race = race,
        beli = beli,
        frags = frags,
        talonMas = talonMas,
        bones = gc("Dinosaur Bones"),
        eggs = gc("Dragon Egg"),
        fireFlowers = gc("Fire Flower"),
        scales = gc("Dragon Scale"),
        embers = gc("Blaze Ember"),
        tusk = gc("Mini Tusk"),
        scrap = gc("Scrap Metal"),
        magnet = gc("Volcanic Magnet"),
        hasDH = (inv and inv.HasItem) and select(2, pcall(inv.HasItem, "Dragonheart", 1)) == true or false,
        hasDS = (inv and inv.HasItem) and select(2, pcall(inv.HasItem, "Dragonstorm", 1)) == true or false,
        hasHood = (inv and inv.HasItem) and select(2, pcall(inv.HasItem, "Dino Hood", 1)) == true or false,
        hasSkull = (inv and inv.HasItem) and select(2, pcall(inv.HasItem, "T-Rex Skull", 1)) == true or false,
        recipes = {},
        nextBelt = nil,
    }

    local rfData = getRemote("RF/GetCraftPlayerData")
    if rfData then
        local ok, d = pcall(function() return rfData:InvokeServer() end)
        if ok and type(d) == "table" and type(d.DragonQuest) == "table" then
            local dq = d.DragonQuest
            snap.belts = type(dq.Belts) == "table" and dq.Belts or {}
            snap.progress = type(dq.Progress) == "table" and dq.Progress or {}
            snap.foundPrehistoric = dq.FoundPrehistoric == true
            snap.upZ = dq.UpgradedDragonTalonZ == true
            snap.upX = dq.UpgradedDragonTalonX == true
            snap.upC = dq.UpgradedDragonTalonC == true
            if type(d.EtcItems) == "table" then
                snap.bones = tonumber(d.EtcItems["Dinosaur Bones"]) or snap.bones
                snap.eggs = tonumber(d.EtcItems["Dragon Egg"]) or snap.eggs
                snap.fireFlowers = tonumber(d.EtcItems["Fire Flower"]) or snap.fireFlowers
                snap.scales = tonumber(d.EtcItems["Dragon Scale"]) or snap.scales
                snap.embers = tonumber(d.EtcItems["Blaze Ember"]) or snap.embers
                snap.tusk = tonumber(d.EtcItems["Mini Tusk"]) or snap.tusk
                snap.scrap = tonumber(d.EtcItems["Scrap Metal"]) or snap.scrap
            end
        end
    end

    for _, bn in ipairs(BELT_ORDER) do
        if not snap.belts[bn] then
            snap.nextBelt = bn
            break
        end
    end

    local rfCraft = getRemote("RF/Craft")
    if rfCraft then
        for _, meta in ipairs(RECIPE_META) do
            local okP, poss = pcall(function() return rfCraft:InvokeServer("PossibleHardcode", meta.key) end)
            local okC, chk = pcall(function() return rfCraft:InvokeServer("Check", meta.key) end)
            snap.recipes[meta.key] = {
                unlocked = okP and poss == true,
                could = (okC and type(chk) == "table" and chk.Result and chk.Result.Could == true) or false,
                required = (okC and type(chk) == "table" and type(chk.Required) == "table") and chk.Required or {},
                short = meta.short,
                reqBelt = meta.reqBelt,
            }
        end
    end

    State.Snap = snap
    return snap
end

-- ==============================================================================
-- NPC ACTIONS (Dojo Trainer, Hunter, Wizard, Uzoth, Fossil, Tamer, DracoV4)
-- ==============================================================================
function Dojo.DojoTrainer(claim, silent)
    local ctx = currentAutomationContext()
    if ctx and (not ctx:Owns("body") or not ctx:Owns("travel")) then
        return false, "resource_not_owned"
    end
    local rf = getRemote("RF/InteractDragonQuest")
    if not rf then return false, "missing_remote" end
    if not ensureNearNPC("Dojo Trainer", 24) then return false, "too_far" end
    local cmd = claim and "ClaimQuest" or "RequestQuest"
    local ok, res = pcall(function()
        return rf:InvokeServer({ NPC = "Dojo Trainer", Command = cmd })
    end)
    if not ok then
        logError("Dojo.Trainer", res)
        return false, tostring(res)
    end
    State.LastQuestCheckAt = os.clock()
    if claim then
        if res then
            State.ActiveBeltQuest = nil
            task.defer(function() pcall(Dojo.FetchSnapshot, true) end)
            if not silent then notify("Dojo Trainer", "Belt claimed!", 4) end
            return true, "claimed"
        end
        if not silent then notify("Dojo Trainer", "Quest not ready to claim.", 3) end
        return false, "not_ready"
    end
    if type(res) == "table" then
        State.BeltTimeout = (res.Timeout == true)
        if State.BeltTimeout then
            local untilAt = tonumber(State.BeltCooldownUntilAt)
            if not untilAt or untilAt <= os.time() then
                State.BeltCooldownObservedAt = os.time()
                State.BeltCooldownUntilAt = State.BeltCooldownObservedAt + DOJO_BELT_COOLDOWN_SECONDS
            end
        else
            State.BeltCooldownObservedAt = nil
            State.BeltCooldownUntilAt = nil
        end
        State.BeltCompleted = (res.Completed == true)
        if type(res.Quest) == "table" then
            State.ActiveBeltQuest = res.Quest
            if not silent then
                local q = res.Quest
                notify("Dojo " .. tostring(q.BeltName or "") .. " Belt", string.format("%s (%s/%s)", tostring(q.QuestName or "Quest"), tostring(q.Progress or 0), tostring(q.Goal or "?")), 4.5)
            end
            return true, res.Quest
        elseif res.Timeout then
            State.ActiveBeltQuest = nil
            if not silent then notify("Dojo Trainer", "12h cooldown active (max 3 belts/12h).", 4) end
            return false, "timeout"
        elseif res.Completed then
            State.ActiveBeltQuest = nil
            if not silent then notify("Dojo Trainer", "All 8 belts completed!", 4) end
            return true, "completed"
        end
    end
    if not silent then notify("Dojo Trainer", "Need Dragon Talon 500 Mastery.", 4) end
    return false, "locked"
end

local function classifyHunterText(txt)
    local tl = string.lower(tostring(txt or ""))
    if string.find(tl, "tree", 1, true) then return "trees" end
    if string.find(tl, "venom", 1, true) or string.find(tl, "assailant", 1, true) then return "venom" end
    if string.find(tl, "enforcer", 1, true) or string.find(tl, "hydra enforcer", 1, true) then return "enforcer" end
    return "unknown"
end

function Dojo.DragonHunter(context, silent)
    local rf = getRemote("RF/DragonHunter")
    if not rf then return false, "missing_remote" end
    if not ensureNearNPC("Dragon Hunter", 24) then return false, "too_far" end
    State.LastHunterCallAt = os.clock()
    local ok, res, extra = pcall(function() return rf:InvokeServer({ Context = context }) end)
    if not ok then
        local errStr = tostring(res or "")
        -- Server throws "bruh?" when RequestQuest is invoked while a quest is already active!
        if context == "RequestQuest" and (string.find(string.lower(errStr), "bruh", 1, true) or string.find(string.lower(errStr), "quest", 1, true)) then
            local ok2, r2 = pcall(function() return rf:InvokeServer({ Context = "Check" }) end)
            if ok2 and type(r2) == "table" and r2.Text then
                local clean = tostring(r2.Text):gsub("<[^>]+>", "")
                State.HunterQuestText = clean:sub(1, 90)
                State.HunterQuestType = classifyHunterText(clean)
                if not silent then notify("Dragon Hunter", clean:sub(1, 130), 4.5) end
                return true, r2
            end
        end
        logError("Dojo.Hunter", res)
        return false, errStr
    end
    if res == "Locked" then
        if not silent then notify("Dragon Hunter", "Locked (need Yellow Belt).", 4) end
        return false, "locked"
    end
    if res == false or res == nil then
        if not silent then notify("Dragon Hunter", "Move closer to Dragon Hunter.", 3.5) end
        return false, "too_far"
    end
    if context == "PurchaseRecipe" then
        if not silent then
            notify("Dragon Hunter", res == true and "Skin recipe purchased!" or ((type(extra) == "table" and extra.Context == "Material") and "Missing materials." or "Purchase failed."), 4)
        end
        return res == true, extra
    end
    if type(res) == "table" then
        if res.Text then
            local clean = tostring(res.Text):gsub("<[^>]+>", "")
            State.HunterQuestText = clean:sub(1, 90)
            State.HunterQuestType = classifyHunterText(clean)
            if not silent then notify("Dragon Hunter", clean:sub(1, 130), 4.5) end
        else
            State.HunterQuestText = "None"
            State.HunterQuestType = nil
        end
    end
    return true, res
end

function Dojo.DragonWizard(command, action, silent)
    local rf = getRemote("RF/InteractDragonQuest")
    if not rf then return false, "missing_remote" end
    if not ensureNearNPC("Dragon Wizard", 28) then return false, "too_far" end
    local payload = { NPC = "Dragon Wizard", Command = command }
    if action then payload.Action = action end
    if command == "Speak" then State.LastWizardSpeakAt = os.clock() end
    local ok, res = pcall(function() return rf:InvokeServer(payload) end)
    if not ok then
        logError("Dojo.Wizard", res)
        return false, tostring(res)
    end
    if not res then
        if not silent then notify("Dragon Wizard", "Move closer to Dragon Wizard (Dojo).", 4) end
        return false, "too_far"
    end
    if command == "Speak" and type(res) == "table" then
        State.WizardStatus = res
        local bits = {}
        if res.CanLearnTether then table.insert(bits, "Can Learn Tether") end
        if res.TetherLearned then table.insert(bits, "Tether OK") end
        if res.CanTransform then table.insert(bits, res.CanTransformFree and "Draco FREE" or "Draco (1 Egg)") end
        if res.AvailableVQuest then table.insert(bits, "VQuest: " .. tostring(res.AvailableVQuest)) end
        if not silent then notify("Dragon Wizard", (#bits > 0) and table.concat(bits, " • ") or "Complete Black Belt first.", 4.5) end
    elseif command == "LearnTether" then
        if not silent then notify("Dragon Wizard", res == true and "Dragon Tether learned!" or "Need Black Belt.", 4.5) end
    elseif command == "DragonRace" then
        task.defer(function() pcall(Dojo.FetchSnapshot, true) end)
        if not silent then notify("Dragon Wizard", res == true and "Race changed to Draco!" or "Cannot transform yet.", 4.5) end
    elseif command == "Ascension" then
        if not silent then notify("Dragon Wizard", (res == true or type(res) == "table") and ("Ascension " .. tostring(action) .. " OK!") or "Requirements not met.", 4.5) end
    end
    return res == true or type(res) == "table", res
end

local function refreshWizardStatus(force)
    local now = os.clock()
    if not force and (now - (State.LastWizardSpeakAt or 0)) < 12 then
        return State.WizardStatus
    end
    local ok, response = Dojo.DragonWizard("Speak", nil, true)
    if ok and type(response) == "table" then return response end
    return nil
end

local function findLiveTerrorshark()
    local enemies = workspace:FindFirstChild("Enemies")
    if not enemies then return false end
    for _, model in ipairs(enemies:GetChildren()) do
        if model:IsA("Model") and string.find(string.lower(model.Name), "terrorshark", 1, true) then
            local hum = model:FindFirstChildOfClass("Humanoid")
            local root = model:FindFirstChild("HumanoidRootPart")
            if hum and root and hum.Health > 0 then return true end
        end
    end
    return false
end

function Dojo.UzothAction(mode)
    if not ensureNearNPC("Uzoth", 28) then return false end
    if mode == "Buy/Equip Dragon Talon" then
        local cf = getCommF()
        if not cf then return false end
        local ok, res = pcall(function() return cf:InvokeServer("BuyDragonTalon") end)
        local bought = ok and (res == 1 or res == true)
        notify("Uzoth", bought and "Dragon Talon purchase accepted." or (ok and ("Purchase rejected: " .. tostring(res)) or "Error calling BuyDragonTalon"), 4)
        return bought
    elseif mode == "Upgrade Move (Z/X/C)" then
        local rf = getRemote("RF/InteractDragonQuest")
        if not rf then return false end
        local ok, res = pcall(function() return rf:InvokeServer({ NPC = "Uzoth", Command = "Upgrade" }) end)
        task.defer(function() pcall(Dojo.FetchSnapshot, true) end)
        notify("Uzoth Upgrade", (ok and res) and "Dragon Talon move upgraded!" or "Need materials / Blue Belt / mastery.", 4)
        return ok and res == true
    end
    local rf = getRemote("RF/InteractDragonQuest")
    if rf then
        local ok, res = pcall(function() return rf:InvokeServer({ NPC = "Uzoth", Command = "Speak" }) end)
        if ok and type(res) == "table" and res.Hotkey then
            notify("Uzoth Next", string.format("[%s] needs %s %s", tostring(res.Hotkey), tostring(res.Cost and res.Cost[1] and res.Cost[1].Amount or "?"), tostring(res.Cost and res.Cost[1] and res.Cost[1].Name or "")), 4.5)
        elseif ok and res == "Completed" then
            notify("Uzoth", "Dragon Talon fully upgraded (Z/X/C)!", 4)
        else
            notify("Uzoth", "Move closer or unlock Blue Belt first.", 4)
        end
        return ok
    end
    return false
end

function Dojo.DracoV4CheckOrBuy(buy)
    local cf = getCommF()
    if not cf then return false end
    local ok, v1, v2, price = pcall(function()
        return cf:InvokeServer("UpgradeRace", buy and "Buy" or "Check", 2)
    end)
    if not ok then
        notify("Draco V4", "Error querying Red Essence.", 3.5)
        return false
    end
    if buy then
        local purchased = v1 == true or v1 == 1
        notify("Draco V4", purchased and "Upgrade purchased!" or "Cannot purchase right now.", 4)
        return purchased
    else
        notify("Draco V4 Status", string.format("Stage:%s Prog:%s Cost:%s Frags", tostring(v1), tostring(v2), tostring(price or "?")), 4.5)
    end
    return true
end

function Dojo.CraftRecipe(recipeKey)
    local pre = Polar.Prehistoric or getgenv().PolarPrehistoric
    if pre and type(pre.CraftRecipe) == "function" then
        local ok, result = pcall(pre.CraftRecipe, recipeKey, 1, false)
        if ok then return result ~= false end
        logError("Dojo.CraftRecipe", result)
    end
    local rf = getRemote("RF/Craft")
    if not rf then return false end
    local ok, res = pcall(function() return rf:InvokeServer("Craft", recipeKey, 1) end)
    notify("Craft", ok and tostring(res or "OK") or "Failed", 4)
    return ok and res ~= false
end

-- ==============================================================================
-- SMART AUTOMATION HELPERS (Sea Events, Elite, Horned Man, Hydra Mobs, Trees)
-- ==============================================================================
local SEA_EVENT_HUNT_TARGET_KEYS = {
    "HuntSeaBeast",
    "HuntTerrorshark",
    "HuntSharksPiranhas",
    "HuntFishCrew",
    "HuntEnemyShips",
    "HuntKingGravelhead",
    "HuntLeviathan",
}

-- Sea Events owns several independent movement/combat loops. Dojo route profiles
-- temporarily suspend those side jobs so they cannot steal the route's leases.
local SEA_EVENT_SIDE_AUTOMATION_KEYS = {
    "AutoCollectGems",
    "AutoAzureEmbers",
    "AutoPrehistoricDefend",
    "AutoPrehistoricEggs",
    "AutoDigTreasure",
    "AutoChefDrops",
    "AutoRepairBoat",
    "AutoTurretCannon",
    "AutoBroadsideVolley",
    "AutoFish",
    "AutoSellFish",
    "AutoEatPlatter",
    "StopOnIsland",
}

local function exclusiveSeaEventOptions(allowedTargets)
    local opts = {}
    for _, key in ipairs(SEA_EVENT_HUNT_TARGET_KEYS) do
        opts[key] = allowedTargets and allowedTargets[key] == true or false
    end
    for _, key in ipairs(SEA_EVENT_SIDE_AUTOMATION_KEYS) do
        opts[key] = false
    end
    -- Escorts are not a belt objective. The terror route must not widen its
    -- target set to nearby sharks or Fish Crew while this profile is active.
    opts.KillEscortsBeforeTerror = false
    return opts
end

local function setSeaEventsMode(sail, danger, hunt, opts)
    local se = Polar.SeaEvents or getgenv().PolarSeaEvents
    if not se or not se.Config then return false end
    local wasSailing = se.Config.AutoSail == true
    local wasHunting = se.Config.AutoHuntEvents == true
    local wasCollectingGems = se.Config.AutoCollectGems == true
    local wasAutoRepairing = se.Config.AutoRepairBoat == true
    local wasSideEnabled = {}
    State.SavedSeaConfig = State.SavedSeaConfig or {}
    local function remember(key)
        if State.SavedSeaConfig[key] == nil then
            State.SavedSeaConfig[key] = { value = se.Config[key] }
        end
        return State.SavedSeaConfig[key]
    end
    local function apply(key, value)
        local saved = remember(key)
        local current = se.Config[key]
        -- Dojo may call this every Forge tick. If the user changed the setting
        -- after our last write, record that as their new preference and stop
        -- enforcing the temporary profile for this key.
        if saved.managed ~= nil and current ~= saved.managed then
            saved.value = current
            saved.managed = current
            saved.manualOverride = true
            return
        end
        if saved.manualOverride then return end
        se.Config[key] = value
        saved.managed = value
    end
    remember("AutoSail")
    remember("TargetDanger")
    remember("AutoHuntEvents")
    if type(opts) == "table" then
        for k in pairs(opts) do
            remember(k)
            wasSideEnabled[k] = se.Config[k] == true
        end
    end
    -- Black Belt delegates sailing to Fully Prehistoric: it needs AutoSail
    -- while searching for the island and turns it off once the island is found.
    -- A nil value leaves that one setting under the delegated function's control.
    if sail ~= nil then apply("AutoSail", sail) end
    if danger then apply("TargetDanger", danger) end
    if hunt ~= nil then apply("AutoHuntEvents", hunt) end
    if type(opts) == "table" then
        for k, v in pairs(opts) do
            apply(k, v)
        end
    end
    local nowSailing = se.Config.AutoSail == true
    local nowHunting = se.Config.AutoHuntEvents == true
    local nowCollectingGems = se.Config.AutoCollectGems == true
    local revokeSeaRoute = (wasSailing and not nowSailing)
        or (wasHunting and not nowHunting)
        or (wasCollectingGems and not nowCollectingGems)
    for key, wasEnabled in pairs(wasSideEnabled) do
        if wasEnabled and se.Config[key] ~= true then revokeSeaRoute = true end
    end
    if revokeSeaRoute and se.Util and type(se.Util.CancelMovement) == "function" then
        pcall(se.Util.CancelMovement)
    end
    if wasSailing and not nowSailing and se.Boat and type(se.Boat.StopDrivingNow) == "function" then
        pcall(se.Boat.StopDrivingNow)
    end
    if wasHunting and not nowHunting and type(se.StopHuntEvents) == "function" then
        pcall(se.StopHuntEvents)
    end
    if wasAutoRepairing and se.Config.AutoRepairBoat ~= true
        and se.State and se.State.ManualRepair ~= true
        and se.Support and type(se.Support.StopRepair) == "function" then
        pcall(se.Support.StopRepair, true)
    end
    if se.State and type(se.State._ForgeSavedSeaMode) == "table" then
        se.State._ForgeSavedSeaMode.AutoSail = nowSailing
        se.State._ForgeSavedSeaMode.AutoHuntEvents = nowHunting
        se.State._ForgeSavedSeaMode.AutoCollectGems = nowCollectingGems
    end
    local controls = se.State and {
        { se.State.AutoSailToggle, wasSailing, nowSailing },
        { se.State.AutoHuntEventsToggle, wasHunting, nowHunting },
        { se.State.AutoCollectGemsToggle, wasCollectingGems, nowCollectingGems },
    } or {}
    for _, entry in ipairs(controls) do
        local control, before, after = entry[1], entry[2], entry[3]
        if before ~= after and control and type(control.Set) == "function" then
            pcall(control.Set, control, after, true)
        end
    end
    getgenv()._PolarForgeWantSeaEvents = (
        nowSailing or nowHunting or nowCollectingGems
    )
    return true
end

local function restoreSeaEventsMode()
    local se = Polar.SeaEvents or getgenv().PolarSeaEvents
    local savedConfig = State.SavedSeaConfig
    local stopOwnedSail = false
    local stopOwnedHunt = false
    if savedConfig and se and se.Config then
        for key, saved in pairs(savedConfig) do
            if key == "AutoSail" and saved.value ~= true and saved.managed == true then
                stopOwnedSail = true
            elseif key == "AutoHuntEvents" and saved.value ~= true and saved.managed == true then
                stopOwnedHunt = true
            end
            if saved.managed ~= nil and se.Config[key] == saved.managed then
                se.Config[key] = saved.value
            end
        end
    end
    State.SavedSeaConfig = nil
    if se and se.State and type(se.State._ForgeSavedSeaMode) == "table" then
        se.State._ForgeSavedSeaMode.AutoSail = se.Config.AutoSail == true
        se.State._ForgeSavedSeaMode.AutoHuntEvents = se.Config.AutoHuntEvents == true
        se.State._ForgeSavedSeaMode.AutoCollectGems = se.Config.AutoCollectGems == true
    end
    if se and se.Config then
        getgenv()._PolarForgeWantSeaEvents = (
            se.Config.AutoSail == true
            or se.Config.AutoHuntEvents == true
            or se.Config.AutoCollectGems == true
        )
        local controls = se.State and {
            { se.State.AutoSailToggle, se.Config.AutoSail == true },
            { se.State.AutoHuntEventsToggle, se.Config.AutoHuntEvents == true },
            { se.State.AutoCollectGemsToggle, se.Config.AutoCollectGems == true },
        } or {}
        for _, entry in ipairs(controls) do
            local control, value = entry[1], entry[2]
            if control and type(control.Set) == "function" then
                pcall(control.Set, control, value, true)
            end
        end
    end
    if stopOwnedSail and se and se.Boat and type(se.Boat.StopDrivingNow) == "function" then
        pcall(se.Boat.StopDrivingNow)
    end
    if stopOwnedHunt and se and type(se.StopHuntEvents) == "function" then
        pcall(se.StopHuntEvents)
    end
end

local function setEliteAutomation(enabled)
    local env = getgenv()
    if enabled and not State.EliteBaseline then
        State.EliteBaseline = {
            enabled = env.PolarAutoElitePiratesEnabled == true,
            wanted = env._PolarForgeWantElite == true,
        }
        State.StartedElite = not (State.EliteBaseline.enabled and State.EliteBaseline.wanted)
    end
    if type(Polar.SetAutoEliteHunterEnabled) == "function" then
        local ok = pcall(Polar.SetAutoEliteHunterEnabled, enabled)
        if ok then return end
    end
    env._PolarForgeWantElite = enabled == true
    env.PolarAutoElitePiratesEnabled = enabled == true
end

local function setHornedManAutomation(enabled)
    local env = getgenv()
    if enabled and not State.HornedManBaseline then
        State.HornedManBaseline = {
            enabled = env.PolarAutoHornedManEnabled == true,
            wanted = env._PolarForgeWantHornedMan == true,
        }
        State.StartedHornedMan = not (State.HornedManBaseline.enabled and State.HornedManBaseline.wanted)
    end
    if type(Polar.SetAutoHornedManEnabled) == "function" then
        local ok = pcall(Polar.SetAutoHornedManEnabled, enabled)
        if ok then return end
    end
    env._PolarForgeWantHornedMan = enabled == true
    env.PolarAutoHornedManEnabled = enabled == true
end

local function restoreEliteAutomation()
    local env = getgenv()
    local baseline = State.EliteBaseline
    if baseline then
        env._PolarForgeWantElite = baseline.wanted
        env.PolarAutoElitePiratesEnabled = baseline.enabled
        if baseline.enabled and baseline.wanted and type(Polar.SetAutoEliteHunterEnabled) == "function" then
            pcall(Polar.SetAutoEliteHunterEnabled, true)
        end
    elseif State.StartedElite then
        setEliteAutomation(false)
    end
    State.StartedElite = false
    State.EliteBaseline = nil
end

local function restoreHornedManAutomation()
    local env = getgenv()
    local baseline = State.HornedManBaseline
    if baseline then
        env._PolarForgeWantHornedMan = baseline.wanted
        env.PolarAutoHornedManEnabled = baseline.enabled
        if baseline.enabled and baseline.wanted and type(Polar.SetAutoHornedManEnabled) == "function" then
            pcall(Polar.SetAutoHornedManEnabled, true)
        end
    elseif State.StartedHornedMan then
        setHornedManAutomation(false)
    end
    State.StartedHornedMan = false
    State.HornedManBaseline = nil
end

local function enablePrehistoricForDojo()
    local pre = Polar.Prehistoric or getgenv().PolarPrehistoric
    if not pre or not pre.Config then return false end
    if not State.PrehistoricBaseline then
        State.PrehistoricBaseline = {
            fully = pre.Config.FullyPrehistoric == true,
            wanted = getgenv()._PolarForgeWantPrehistoric == true,
        }
        State.StartedPrehistoric = true
    end
    pre.Config.FullyPrehistoric = true
    getgenv()._PolarForgeWantPrehistoric = true
    return true
end

local function stopOwnedSideAutomations()
    restoreEliteAutomation()
    restoreHornedManAutomation()

    if State.StartedPrehistoric then
        local pre = Polar.Prehistoric or getgenv().PolarPrehistoric
        if pre and pre.Config then
            local cfg = pre.Config
            local baseline = State.PrehistoricBaseline or {}
            if baseline.fully ~= true then cfg.FullyPrehistoric = false end
            getgenv()._PolarForgeWantPrehistoric = baseline.wanted == true
                or cfg.FullyPrehistoric == true
                or cfg.AutoHuntIsland == true or cfg.AutoVolcano == true
                or cfg.AutoDefend == true or cfg.AutoEggs == true or cfg.AutoBones == true
        else
            getgenv()._PolarForgeWantPrehistoric = false
        end
    end
    State.StartedPrehistoric = false
    State.PrehistoricBaseline = nil
    State.DelegatedAutomation = nil
    restoreSeaEventsMode()
end

local function releaseSideAutomationsIfIdle()
    if not isDojoOwned() then stopOwnedSideAutomations() end
end

local function stepHydraMobFarm(substrings, fallbackCF, label)
    local mob, hrpM = findNearestEnemy(substrings, fallbackCF, 2200)
    if not mob or not hrpM then
        releaseCombatHover()
        State.LastAction = label .. " (waiting spawn)"
        return false
    end
    State.InCombatNow = true
    local height = tonumber(Config.HoverHeight) or 20
    local cb = Polar.Combat or getgenv().PolarCombat
    if cb and type(cb.MaintainHover) == "function" then
        combatCall("MaintainHover", hrpM, height, {
            owner = "dragon_dojo",
            preventFallState = true,
            snapDist = 16,
            usePlatform = true,
        })
    else
        local _, hrp = getChar()
        if hrp then
            local dest = hrpM.Position + Vector3.new(0, height, 0)
            if (hrp.Position - dest).Magnitude > 18 then
                safeMoveTo(CFrame.new(dest))
            end
        end
    end
    State.LastAction = label .. ": " .. mob.Name
    if not automationCurrent() then return false end
    local clustered = nil
    local okCluster, clusterResult = combatCall("ClusterMobs", hrpM.Position, substrings, {
        owner = "dragon_dojo",
        primaryTarget = mob,
        bring = true,
        maxTotal = 4,
        radius = 250,
        yTolerance = 45,
        offsetRadius = 0.75,
    })
    if okCluster and type(clusterResult) == "table" then
        clustered = clusterResult
    end
    if not automationCurrent() then
        releaseCombatHover()
        return false
    end
    attackMob(mob, hrpM, clustered)
    return true
end

local function getLiveEmberCount()
    local inv = Polar.Inventory or getgenv().PolarInventory
    if inv and type(inv.GetCount) == "function" then
        local ok, v = pcall(inv.GetCount, "Blaze Ember")
        local amount = tonumber(v)
        if ok and amount then return math.max(0, math.floor(amount)) end
    end
    return nil
end

local function stopOwnedTreeFarm(reason)
    if not State.StartedTreeFarm then return end
    State.StartedTreeFarm = false
    local tf = Polar.TreeFarm or getgenv().PolarTreeFarm
    if tf and type(tf.Stop) == "function" then
        pcall(tf.Stop, reason or "Dojo Hunter done")
    end
end

local AUTOMATION_UI = {
    AutoDojoBelts = "TgAutoDojoBelts",
    AutoBlazeEmbers = "TgAutoBlaze",
    AutoDragonScale = "TgAutoDragonScale",
    AutoUnlockDraco = "TgAutoUnlockDraco",
    AutoFarmDragonstorm = "TgAutoDragonstorm",
}

local function setAutomationOption(key, value)
    local wasEnabled = Config[key] == true
    Config[key] = value == true
    local control = _ui[AUTOMATION_UI[key]]
    if not control or type(control.Set) ~= "function" then return end
    local uiEnabled = type(control.GetValue) == "function" and control:GetValue() == true
    if uiEnabled ~= (value == true) or (wasEnabled and value ~= true) then
        -- Wait for an in-flight toggle animation so Redz does not drop the state update.
        pcall(control.Set, control, value == true, true)
    end
end

local function enforceBlazeEmberCapacity()
    local count = getLiveEmberCount()
    if count == nil then return false end
    if count < 99 then
        State.BlazeAtCapacity = false
        State.BlazeCapacityNotified = false
        local control = _ui.TgAutoBlaze
        if control and type(control.SetEnabled) == "function" then
            pcall(control.SetEnabled, control, true)
        end
        return false
    end

    local wasActive = Config.AutoBlazeEmbers == true
        or State.HunterQuestType ~= nil
        or State.StartedTreeFarm == true
    State.BlazeAtCapacity = true
    setAutomationOption("AutoBlazeEmbers", false)
    if wasActive then
        stopOwnedTreeFarm("Blaze Embers maxed")
        releaseCombatHover()
        cancelMove()
        State.HunterQuestType = nil
        State.HunterQuestText = "Blaze Embers maxed (99/99)"
        State.HunterDoneSignal = false
        State.HunterEmbersThisQuest = 0
        State.HunterStartEmbers = 99
        State.LastAction = "Blaze Embers maxed (99/99)"
    end
    syncForgeIntent()

    local control = _ui.TgAutoBlaze
    if control and type(control.SetEnabled) == "function" then
        pcall(control.SetEnabled, control, false)
    end
    if not State.BlazeCapacityNotified then
        State.BlazeCapacityNotified = true
        notify("Auto Blaze Embers", "Inventory is full (99/99 Blaze Embers); farming has been disabled.", 5)
    end
    return true
end

local function findLiveBlazeEmbers()
    local list = {}
    local _, hrp = getChar()
    local myPos = hrp and hrp.Position or DRAGON_DOJO_CENTER
    for _, ch in ipairs(workspace:GetChildren()) do
        if ch:IsA("Model") and ch.Name ~= "Map" and ch.Name ~= "Enemies" and ch.Name ~= "Characters" and ch.Name ~= "_WorldOrigin" then
            local pp = ch.PrimaryPart or ch:FindFirstChildWhichIsA("BasePart", true)
            if pp and pp:GetAttribute("ParticleScale") ~= nil and pp:GetAttribute("IsPlayerEmber") ~= true then
                if (pp.Position - DRAGON_DOJO_CENTER).Magnitude <= 950 then
                    table.insert(list, { model = ch, part = pp, dist = (pp.Position - myPos).Magnitude })
                end
            end
        end
    end
    table.sort(list, function(a, b) return a.dist < b.dist end)
    return list
end

local function chaseLiveBlazeEmberOnce()
    local embers = findLiveBlazeEmbers()
    if #embers == 0 then return false end
    local target = embers[1]
    local _, hrp = getChar()
    if not hrp or not target.part or not target.part.Parent then return false end
    stopOwnedTreeFarm("Chasing Blaze Ember")
    releaseCombatHover()
    State.LastAction = string.format("Blaze Ember (%.0fm)", target.dist / 3.57)
    local de = getRemote("RE/DragonDojoEmber")
    local t0 = os.clock()
    while isAlive() and automationCurrent() and target.model.Parent and target.part.Parent and (os.clock() - t0) < 2.2 do
        local _, hNow = getChar()
        if not hNow then break end
        safeMoveTo(CFrame.new(target.part.Position + Vector3.new(0, 1.0, 0)))
        if not automationCurrent() then return false end
        if (hNow.Position - target.part.Position).Magnitude <= 14 then
            if type(firetouchinterest) == "function" then
                pcall(firetouchinterest, hNow, target.part, 0)
                pcall(firetouchinterest, hNow, target.part, 1)
            end
            if de and de:IsA("RemoteEvent") then
                pcall(function() de:FireServer() end)
            end
            task.wait(0.1)
            if not automationCurrent() then return false end
            break
        end
        task.wait(0.08)
    end
    return true
end

local function stepDestroyTreesHydra()
    local tf = Polar.TreeFarm or getgenv().PolarTreeFarm
    if tf and type(tf.Start) == "function" then
        -- CRITICAL: Do NOT call tf.Start() repeatedly (causes notification spam)!
        local running = (type(tf.IsRunning) == "function") and tf.IsRunning() == true or false
        local status = (type(tf.GetStatus) == "function") and tf.GetStatus() or nil
        if running and status and status.preset == "TreesAndCacti" then
            State.StartedTreeFarm = true
            State.LastAction = "Hunter: Trees (" .. tostring(State.HunterEmbersThisQuest) .. "/3 BE)"
            return true
        end
        local _, hrp = getChar()
        if hrp and (hrp.Position - DRAGON_DOJO_CENTER).Magnitude > 950 then
            safeMoveTo(CFrame.new(DRAGON_DOJO_CENTER + Vector3.new(0, 20, 0)))
            return true
        end
        State.StartedTreeFarm = true
        -- Verified real preset in polar_tree_farm.lua + Silent = true (zero toast spam!)
        pcall(tf.Start, { Preset = "TreesAndCacti", SearchRadius = 900, TargetCount = 999, StopAtTarget = false, Silent = true })
        State.LastAction = "Hunter: Destroying Trees"
        return true
    end
    local _, hrp = getChar()
    if hrp and (hrp.Position - NPC_POS["Dragon Hunter"]).Magnitude > 600 then
        safeMoveTo(CFrame.new(NPC_POS["Dragon Hunter"] + Vector3.new(0, 18, 0)))
        return true
    end
    State.LastAction = "Hunter: Destroy 10 Trees (Hydra)"
    return false
end

local function stepScrapMetalFarm()
    local spot = SCRAP_SPOTS[1]
    State.LastAction = "Scrap Metal (Port Town)"
    return stepHydraMobFarm(spot.names, spot.cf, "Scrap Metal")
end

local function stepWhiteBeltNearLevel()
    local d = LocalPlayer:FindFirstChild("Data")
    local lvl = d and d:FindFirstChild("Level") and tonumber(d.Level.Value) or 2500
    local pick = LEVEL_SPOTS[#LEVEL_SPOTS]
    for _, sp in ipairs(LEVEL_SPOTS) do
        if lvl >= sp.minLvl then pick = sp; break end
    end
    State.LastAction = string.format("White Belt (Lv.%d)", lvl)
    return stepHydraMobFarm(pick.names, pick.cf, "White Belt")
end

local function readBeltProgress(snap, belt)
    if type(snap) ~= "table" or type(snap.progress) ~= "table" or type(belt) ~= "string" then
        return nil, nil
    end
    local raw = snap.progress[belt]
    if raw == nil then raw = snap.progress[belt .. " Belt"] end
    if type(raw) == "table" then
        local progress = tonumber(raw.Progress or raw.Current or raw.Value or raw.Count)
        local goal = tonumber(raw.Goal or raw.Required)
        return progress, goal
    end
    return tonumber(raw), nil
end

local function haltWithBlocker(msg, stopOptions)
    State.Blocker = msg
    State.LastAction = "BLOCKED: " .. msg
    State.BeltRecheckRequested = false
    for _, key in ipairs(stopOptions or {}) do
        setAutomationOption(key, false)
    end
    syncForgeIntent()
    stopOwnedSideAutomations()
    syncForgeIntent()
    cancelMove()
    if (os.clock() - State.LastManualNotifyAt) >= 8 then
        State.LastManualNotifyAt = os.clock()
        notify("Polar Blocked (Manual Step)", msg, 6)
    end
end

local function dracoUnlockNeedsBelt(snap)
    snap = snap or State.Snap
    return Config.DracoGoal == "V1 (Draco Race)"
        and type(snap) == "table"
        and snap.nextBelt ~= nil
end

local function registerDracoUnlockContract()
    local contracts = Polar.Contracts
    if not contracts or type(contracts.RegisterFunction) ~= "function" then return false end

    local registered = contracts:RegisterFunction({
        id = DRACO_UNLOCK_CONTRACT_ID,
        name = "Auto Unlock Draco",
        kind = "CooldownBound",
        module = "polar_dragon_dojo",
        availability = { enabled = function() return Config.AutoUnlockDraco == true end },
        ui = { mode = "sync" },
        config = { enabled = { target = Config, key = "AutoUnlockDraco" } },
        cooldown = {
            untilAt = function()
                if dracoUnlockNeedsBelt(State.Snap) and State.BeltTimeout == true then
                    return beltCooldownUntilAt()
                end
                return 0
            end,
            stopOnBlock = true,
        },
        lifecycle = {
            disableOnBlock = true,
            notifyOnBlock = true,
            blockMessage = "Dojo Trainer cooldown is active. Auto Unlock Draco was turned off.",
        },
    })
    return registered ~= nil
end

local function enforceDracoUnlockContract(snap)
    local contracts = Polar.Contracts
    local contract = contracts and contracts.Functions and contracts.Functions[DRACO_UNLOCK_CONTRACT_ID]
    local allowed, reason
    if contract and type(contracts.EvaluateFunction) == "function" then
        allowed, reason = contracts:EvaluateFunction(DRACO_UNLOCK_CONTRACT_ID)
        if allowed then
            if type(contracts.ClearBlock) == "function" then contracts:ClearBlock(DRACO_UNLOCK_CONTRACT_ID) end
            return true
        end
    else
        allowed = not (dracoUnlockNeedsBelt(snap) and beltCooldownIsActive())
        reason = "cooldown_active:dojo_belt"
        if allowed then return true end
    end

    local message = "12h Dojo cooldown active (max 3 belts/12h)"
    if contract and type(contracts.HandleBlock) == "function" then
        pcall(contracts.HandleBlock, contracts, DRACO_UNLOCK_CONTRACT_ID, reason or "cooldown_active:dojo_belt")
    else
        if (os.clock() - (State.LastManualNotifyAt or 0)) >= 8 then
            State.LastManualNotifyAt = os.clock()
            notify("Auto Unlock Draco", "Dojo Trainer cooldown is active. Auto Unlock Draco was turned off.", 5)
        end
    end

    -- The feature contract owns this option. Keep the parent Dojo task and other
    -- independent farms available, then release only work owned by this feature.
    setAutomationOption("AutoUnlockDraco", false)
    State.BeltRecheckRequested = false
    State.Blocker = message
    State.LastAction = "BLOCKED: " .. message
    cancelMove()
    syncForgeIntent()
    releaseSideAutomationsIfIdle()
    syncForgeIntent()
    return false
end

local function stepDragonHunterLoop(snap)
    if enforceBlazeEmberCapacity() then return false end
    if snap and not snap.belts.Yellow then
        stopOwnedTreeFarm("Hunter locked")
        State.LastAction = "Hunter: Locked (need Yellow Belt)"
        return false
    end

    -- 1. Always chase any live spawned Blaze Ember first (EffectContainer.Ember runs away!)
    if chaseLiveBlazeEmberOnce() then
        return true
    end

    -- 2. Detect completion immediately (exact server ember count +3 OR debounced Dojo toast!)
    local curEmbers = getLiveEmberCount() or (snap and tonumber(snap.embers)) or 0
    if State.HunterQuestType and (
        State.HunterDoneSignal == true
        or (State.HunterStartEmbers ~= nil and curEmbers >= State.HunterStartEmbers + 3)
        or (State.HunterEmbersThisQuest >= 3 and (os.clock() - (State.HunterQuestStartedAt or 0)) >= 2.5)
    ) then
        stopOwnedTreeFarm("Dragon Hunter quest completed")
        releaseCombatHover()
        State.HunterQuestType = nil
        State.HunterQuestText = "Completed (+3)"
        State.HunterDoneSignal = false
        State.HunterEmbersThisQuest = 0
        State.HunterStartEmbers = curEmbers
        State.LastQuestCheckAt = os.clock()
        State.LastAction = "Hunter: Returning to Dojo"
        task.defer(function() pcall(Dojo.FetchSnapshot, true) end)
        ensureNearNPC("Dragon Hunter", 20)
        return true
    end

    -- 3. Check active quest FIRST before ever calling RequestQuest (server throws error if quest already active!)
    if not State.HunterQuestType or State.HunterQuestText == "None" or State.HunterQuestText == "Completed (+3)" then
        releaseCombatHover()
        if (os.clock() - (State.LastHunterCallAt or 0)) < 2.0 then
            return true
        end
        stopOwnedTreeFarm("Checking Dragon Hunter")
        State.HunterStartEmbers = curEmbers
        State.HunterEmbersThisQuest = 0
        State.HunterDoneSignal = false
        State.HunterQuestStartedAt = os.clock()
        local okChk, chkRes = Dojo.DragonHunter("Check", true)
        if okChk and type(chkRes) == "table" then
            if chkRes.Text then
                State.LastAction = "Hunter: Active -> " .. tostring(State.HunterQuestType)
                return true
            end
            -- No active quest on server: safe to request a new one now!
            local okReq = Dojo.DragonHunter("RequestQuest", true)
            if okReq then
                State.LastAction = "Hunter: Accepted -> " .. tostring(State.HunterQuestType)
            else
                State.LastAction = "Hunter: Waiting at Dragon Hunter"
            end
            return true
        end
        State.LastAction = "Hunter: Moving to Dragon Hunter"
        return true
    end

    -- 4. Run the active quest task (shows live X/3 progress!)
    local progTag = string.format("%d/3", math.max(State.HunterEmbersThisQuest, (State.HunterStartEmbers and (curEmbers - State.HunterStartEmbers)) or 0))
    if State.HunterQuestType == "trees" then
        releaseCombatHover()
        -- Safety re-check if trees ran >55s with 0 progress
        if (os.clock() - (State.HunterQuestStartedAt or 0)) >= 55 and State.HunterEmbersThisQuest == 0 and (os.clock() - (State.LastQuestCheckAt or 0)) >= 30 then
            stopOwnedTreeFarm("Rechecking Hunter quest")
            State.LastQuestCheckAt = os.clock()
            State.HunterQuestStartedAt = os.clock()
            Dojo.DragonHunter("Check", true)
            return true
        end
        local r = stepDestroyTreesHydra()
        State.LastAction = "Hunter: Trees (" .. progTag .. " BE)"
        return r
    elseif State.HunterQuestType == "venom" then
        stopOwnedTreeFarm("Switching to Venom")
        return stepHydraMobFarm({ "venomous assailant" }, HYDRA_SPOTS.VenomCrew, "Hunter Venom (" .. progTag .. ")")
    elseif State.HunterQuestType == "enforcer" then
        stopOwnedTreeFarm("Switching to Enforcer")
        return stepHydraMobFarm({ "hydra enforcer" }, HYDRA_SPOTS.VenomCrew, "Hunter Enforcer (" .. progTag .. ")")
    end

    if (os.clock() - State.LastQuestCheckAt) >= 12 then
        State.LastQuestCheckAt = os.clock()
        Dojo.DragonHunter("RequestQuest", true)
    end
    return false
end

local function stepDojoBeltLoop(snap)
    if snap.talonMas < 500 then
        haltWithBlocker(
            string.format("Need Dragon Talon 500 Mastery (%d/500)", snap.talonMas),
            { "AutoDojoBelts", "AutoUnlockDraco", "AutoFarmDragonstorm" }
        )
        return false
    end
    if snap.nextBelt == nil then
        State.Blocker = nil
        State.LastAction = "Belts: ALL 8 UNLOCKED!"
        stopOwnedSideAutomations()
        setAutomationOption("AutoDojoBelts", false)
        syncForgeIntent()
        notify("Dojo Belts", "All 8 Dojo Belts unlocked!", 5)
        return false
    end

    if State.BeltTimeout then
        if State.BeltRecheckRequested then
            State.BeltRecheckRequested = false
            Dojo.DojoTrainer(false, true)
        end
    end
    if State.BeltTimeout then
        haltWithBlocker(
            "12h Dojo cooldown active (max 3 belts/12h)",
            { "AutoDojoBelts", "AutoUnlockDraco", "AutoFarmDragonstorm" }
        )
        return false
    end
    if not State.ActiveBeltQuest and (os.clock() - State.LastQuestCheckAt) >= 6 then
        Dojo.DojoTrainer(false, true)
        if State.BeltTimeout then
            haltWithBlocker(
                "12h Dojo cooldown active (max 3 belts/12h)",
                { "AutoDojoBelts", "AutoUnlockDraco", "AutoFarmDragonstorm" }
            )
            return false
        end
    end

    local q = State.ActiveBeltQuest
    -- GetCraftPlayerData is the live server-backed progress source. A cached
    -- RequestQuest response can keep its initial Progress forever, which used
    -- to strand completed Red belts after a Terrorshark/Rumbling objective.
    -- Also discard the cached quest once Forge's snapshot says that belt was
    -- already claimed, so Draco can immediately move on to the next belt.
    if q and type(q.BeltName) == "string" and snap.belts[q.BeltName] then
        State.ActiveBeltQuest = nil
        q = nil
    end
    local belt = (q and q.BeltName) or snap.nextBelt
    local serverProgress, serverGoal = readBeltProgress(snap, belt)
    if q and serverProgress ~= nil then q.Progress = serverProgress end
    if q and tonumber(q.Goal) == nil and serverGoal ~= nil then q.Goal = serverGoal end
    if State.DelegatedAutomation == "Elite" and belt == "Purple" then
        local progress = serverProgress or tonumber(q and q.Progress)
        local goal = tonumber(q and q.Goal) or serverGoal or 3
        if q and progress then q.Progress = progress end
        if not progress or progress < goal then
            State.LastAction = "Purple Belt: Elite Hunter " .. tostring(progress or (q and q.Progress) or 0) .. "/" .. tostring(goal)
            return true
        end
        restoreEliteAutomation()
        State.DelegatedAutomation = nil
        q = q or { BeltName = "Purple", QuestName = "Defeat 3 Elite Pirates", Progress = progress, Goal = goal }
        q.Progress = progress
        q.Goal = goal
        State.ActiveBeltQuest = q
    end
    if q and tonumber(q.Progress) and tonumber(q.Goal) and tonumber(q.Progress) >= tonumber(q.Goal) then
        State.Blocker = nil
        local ctx = currentAutomationContext()
        if ctx and (not ctx:Owns("body") or not ctx:Owns("travel")) then
            if State.StartedPrehistoric then
                stopOwnedSideAutomations()
            elseif State.SavedSeaConfig then
                restoreSeaEventsMode()
            end
            State.LastAction = "Belts: ready to claim; waiting for movement access"
            return true
        end
        State.LastAction = "Belts: Claiming " .. tostring(belt)
        if (os.clock() - (State.LastBeltClaimAttemptAt or 0)) >= 5 then
            State.LastBeltClaimAttemptAt = os.clock()
            Dojo.DojoTrainer(true, false)
        end
        return true
    end

    -- Explicit STOP on belts that require a second real player!
    if MANUAL_BELTS[belt] then
        haltWithBlocker(
            MANUAL_BELTS[belt],
            { "AutoDojoBelts", "AutoUnlockDraco", "AutoFarmDragonstorm" }
        )
        return false
    end
    State.Blocker = nil

    if belt == "White" then
        return stepWhiteBeltNearLevel()
    elseif belt == "Yellow" then
        State.LastAction = "Yellow Belt: 5 Sharks/Piranhas"
        return setSeaEventsMode(true, 3, true, exclusiveSeaEventOptions({ HuntSharksPiranhas = true }))
    elseif belt == "Green" then
        State.LastAction = "Green Belt: Stay Danger 4-6 (5-10m)"
        return setSeaEventsMode(true, 5, false)
    elseif belt == "Purple" then
        State.LastAction = "Purple Belt: Hunting 3 Elites"
        setEliteAutomation(true)
        State.DelegatedAutomation = "Elite"
        return true
    elseif belt == "Red" then
        State.LastAction = "Red Belt: Terrorshark / Rumbling"
        return setSeaEventsMode(true, 6, true, exclusiveSeaEventOptions({
            HuntTerrorshark = true,
            HuntSeaBeast = true,
        }))
    elseif belt == "Black" then
        State.LastAction = "Black Belt: Prehistoric + 3 Bones"
        local pre = Polar.Prehistoric or getgenv().PolarPrehistoric
        if pre and pre.Config and not pre.Config.FullyPrehistoric then
            enablePrehistoricForDojo()
        end
        -- Prehistoric owns the sail phase: it needs Sea Events to navigate
        -- toward a spawn, then stops sailing once the island is present. Dojo
        -- only suppresses unrelated event targets and side jobs here.
        local sea = Polar.SeaEvents or getgenv().PolarSeaEvents
        if sea and sea.Config then
            local opts = exclusiveSeaEventOptions({})
            opts.AutoReboard = false
            setSeaEventsMode(nil, 6, false, opts)
        end
        return true
    end
    return false
end

local function stepDracoLoop(snap)
    if not enforceDracoUnlockContract(snap) then return false end

    local goal = Config.DracoGoal
    if State.DracoTrackedGoal ~= goal then
        State.DracoTrackedGoal = goal
        State.WizardStatus = nil
        State.LastWizardSpeakAt = 0
        State.LastHornedManCheckAt = 0
        State.DracoV2Begun = false
        State.DracoV2FlowersReadySeen = false
        State.DracoV2CompletePending = false
        State.LastAscensionBeginAt = 0
        State.LastAscensionCompleteAt = 0
        State.DracoV3Begun = false
        State.DracoV3TerrorSeen = false
        State.DracoV3CompletePending = false
        State.LastDracoV3StatusCheckAt = 0
    end
    if string.find(tostring(goal), "V4", 1, true) then
        haltWithBlocker("Draco V4 NOT automated (needs Leviathan Heart + 5p; Leviathan WIP)", { "AutoUnlockDraco" })
        return false
    end
    if goal == "V1 (Draco Race)" then
        if snap.race == "Draco" then
            State.Blocker = nil
            State.LastAction = "Draco V1: Already Draco!"
            setAutomationOption("AutoUnlockDraco", false)
            syncForgeIntent()
            releaseSideAutomationsIfIdle()
            return false
        end
        if snap.nextBelt ~= nil then
            State.LastAction = "Draco V1 -> Need " .. tostring(snap.nextBelt) .. " Belt"
            return stepDojoBeltLoop(snap)
        end
        local wizard = refreshWizardStatus(false)
        if wizard and wizard.CanLearnTether then
            State.LastAction = "Draco V1: Learning Tether"
            return Dojo.DragonWizard("LearnTether", nil, false)
        end
        if snap.eggs < 1 then
            State.LastAction = "Draco V1: Farming 1 Dragon Egg"
            enablePrehistoricForDojo()
            return true
        end
        if Config.AutoTransformDraco then
            State.LastAction = "Draco V1: Transforming!"
            return Dojo.DragonWizard("DragonRace", nil, false)
        end
        State.LastAction = "Draco V1: READY (enable Transform)"
        return false
    elseif goal == "V2 (5 Fire Flowers)" then
        if snap.race ~= "Draco" then
            haltWithBlocker("Draco V2 requires Draco race active first", { "AutoUnlockDraco" })
            return false
        end
        local wizard = State.WizardStatus
        if not wizard then wizard = refreshWizardStatus(true) end
        if State.DracoV2CompletePending and (os.clock() - (State.LastWizardSpeakAt or 0)) >= 15 then
            wizard = refreshWizardStatus(true) or wizard
        end
        if not wizard then
            State.LastAction = "Draco V2: Checking Dragon Wizard status"
            return false
        end
        local stage = tostring(wizard.AvailableVQuest or "")
        if stage == "V3" or stage == "V3InProgress" or stage == "V3TurnInReady" or stage == "V3Complete"
            or (State.DracoV2CompletePending and stage == "") then
            setAutomationOption("AutoUnlockDraco", false)
            State.DracoV2Begun = false
            State.DracoV2CompletePending = false
            syncForgeIntent()
            releaseSideAutomationsIfIdle()
            task.defer(function() pcall(Dojo.FetchSnapshot, true) end)
            notify("Draco V2", "Ascension already completed.", 4)
            State.LastAction = "Draco V2: Complete"
            return false
        end
        if stage == "V2" and State.DracoV2Begun then stage = "V2InProgress" end
        if stage == "V2" then
            State.LastAction = "Draco V2: Starting ascension"
            if (os.clock() - (State.LastAscensionBeginAt or 0)) >= 12 then
                State.LastAscensionBeginAt = os.clock()
                if Dojo.DragonWizard("Ascension", "Begin", true) then
                    State.DracoV2Begun = true
                    State.DracoV2FlowersReadySeen = false
                end
            end
            return false
        elseif stage == "V2InProgress" then
            State.DracoV2Begun = true
            State.Blocker = nil
            if snap.fireFlowers >= 5 then
                State.LastAction = "Draco V2: Checking flower turn-in (5/5)"
                if not State.DracoV2FlowersReadySeen or (os.clock() - (State.LastWizardSpeakAt or 0)) >= 15 then
                    State.DracoV2FlowersReadySeen = true
                    local refreshed = refreshWizardStatus(true)
                    if refreshed then stage = tostring(refreshed.AvailableVQuest or "") end
                end
                if tostring(stage) ~= "V2TurnInReady" then
                    State.LastAction = "Draco V2: Waiting for server turn-in state"
                    return false
                end
            else
                State.DracoV2FlowersReadySeen = false
                local fl, flPos = findNearbyFireFlower()
                if fl and flPos then
                    State.LastAction = string.format("Draco V2: Picking Fire Flower (%d/5)", snap.fireFlowers)
                    local _, hrp = getChar()
                    if hrp and (hrp.Position - flPos).Magnitude <= 12 then return true end
                    return safeMoveTo(CFrame.new(flPos + Vector3.new(0, 2, 0)))
                end
                State.LastAction = string.format("Draco V2: Farming for flowers (%d/5)", snap.fireFlowers)
                return stepWhiteBeltNearLevel()
            end
        end
        if stage == "V2TurnInReady" then
            State.DracoV2Begun = true
            State.Blocker = nil
            if snap.beli < 1000000 then
                State.Blocker = string.format("Draco V2 needs $1,000,000 Beli (you have $%s)", tostring(snap.beli))
                State.LastAction = "Draco V2: Waiting for $1,000,000"
                return false
            end
            State.LastAction = "Draco V2: Completing ascension"
            if not State.DracoV2CompletePending or (os.clock() - (State.LastAscensionCompleteAt or 0)) >= 30 then
                if (os.clock() - (State.LastAscensionCompleteAt or 0)) >= 8 then
                    State.LastAscensionCompleteAt = os.clock()
                    State.DracoV2CompletePending = Dojo.DragonWizard("Ascension", "Complete", true) == true
                end
            end
            return false
        end
        State.Blocker = nil
        State.LastAction = "Draco V2: Dragon Wizard reports " .. (stage ~= "" and stage or "unknown state")
        return false
    else -- V3 (Terrorshark + Horned Man / Rainbow Saviour)
        if snap.race ~= "Draco" then
            haltWithBlocker("Draco V3 requires Draco race active first", { "AutoUnlockDraco" })
            return false
        end
        -- Check Horned Man live even if Polar.LastHornedManStatus was never populated!
        if (os.clock() - (State.LastHornedManCheckAt or 0)) >= 20 then
            State.LastHornedManCheckAt = os.clock()
            local cf = getCommF()
            if cf then
                local okHM, hmRes = pcall(function() return cf:InvokeServer("HornedMan") end)
                if okHM and type(hmRes) == "string" then
                    local hl = string.lower(hmRes)
                    local done = string.find(hl, "already", 1, true) ~= nil
                        or string.find(hl, "no more", 1, true) ~= nil
                        or string.find(hl, "rainbow", 1, true) ~= nil
                        or string.find(hl, "thanks", 1, true) ~= nil
                    State.HornedManDone = done
                end
            end
        end
        local hmDone = (State.HornedManDone == true)
            or (Polar.LastHornedManStatus and Polar.LastHornedManStatus.Completed == true)
        if not hmDone then
            State.LastAction = "Draco V3: Horned Man (Rainbow Aura)"
            setHornedManAutomation(true)
            State.DelegatedAutomation = "HornedMan"
            return true
        end
        restoreHornedManAutomation()
        if State.DelegatedAutomation == "HornedMan" then State.DelegatedAutomation = nil end
        local terrorLive = findLiveTerrorshark()
        if terrorLive then State.DracoV3TerrorSeen = true end
        local stage = State.WizardStatus and tostring(State.WizardStatus.AvailableVQuest or "") or ""
        local sinceStatus = os.clock() - (State.LastDracoV3StatusCheckAt or 0)
        local needStatus = (stage == "" and sinceStatus >= 12)
            or (State.DracoV3TerrorSeen and not terrorLive)
            or (stage == "V3InProgress" and sinceStatus >= 120)
            or (State.DracoV3CompletePending and (os.clock() - (State.LastWizardSpeakAt or 0)) >= 15)
        if needStatus then
            if State.DracoV3TerrorSeen and not terrorLive then
                restoreSeaEventsMode()
                State.DracoV3TerrorSeen = false
            end
            State.LastDracoV3StatusCheckAt = os.clock()
            local refreshed = refreshWizardStatus(true)
            if refreshed then stage = tostring(refreshed.AvailableVQuest or "") end
        end
        if stage == "V3" and State.DracoV3Begun then stage = "V3InProgress" end
        if stage == "V3" then
            State.LastAction = "Draco V3: Starting ascension"
            if (os.clock() - (State.LastAscensionBeginAt or 0)) >= 12 then
                State.LastAscensionBeginAt = os.clock()
                if Dojo.DragonWizard("Ascension", "Begin", true) then
                    State.DracoV3Begun = true
                    State.LastDracoV3StatusCheckAt = 0
                end
            end
            return false
        elseif stage == "V3InProgress" then
            State.Blocker = nil
            State.LastAction = "Draco V3: Hunting Terrorshark"
            return setSeaEventsMode(true, 6, true, exclusiveSeaEventOptions({ HuntTerrorshark = true }))
        elseif stage == "V3TurnInReady" then
            restoreSeaEventsMode()
            State.Blocker = nil
            if snap.beli < 3000000 then
                State.Blocker = string.format("Draco V3 needs $3,000,000 Beli (you have $%s)", tostring(snap.beli))
                State.LastAction = "Draco V3: Waiting for $3,000,000"
                return false
            end
            State.LastAction = "Draco V3: Completing ascension"
            if not State.DracoV3CompletePending or (os.clock() - (State.LastAscensionCompleteAt or 0)) >= 30 then
                if (os.clock() - (State.LastAscensionCompleteAt or 0)) >= 8 then
                    State.LastAscensionCompleteAt = os.clock()
                    State.DracoV3CompletePending = Dojo.DragonWizard("Ascension", "Complete", true) == true
                end
            end
            return false
        elseif State.DracoV3CompletePending and stage ~= "V3" and stage ~= "V3InProgress" and stage ~= "V3TurnInReady" then
            setAutomationOption("AutoUnlockDraco", false)
            syncForgeIntent()
            releaseSideAutomationsIfIdle()
            task.defer(function() pcall(Dojo.FetchSnapshot, true) end)
            notify("Draco V3", "Ascension completed.", 4)
            State.LastAction = "Draco V3: Complete"
            State.DracoV3CompletePending = false
            return false
        end
        local stageLabel = tostring(stage)
        State.LastAction = "Draco V3: Dragon Wizard reports " .. (stageLabel ~= "" and stageLabel or "unknown state")
        return false
    end
end

local function stepDragonstormLoop(snap)
    if snap.hasDS then
        State.Blocker = nil
        State.LastAction = "Dragonstorm: ALREADY OWNED!"
        setAutomationOption("AutoFarmDragonstorm", false)
        syncForgeIntent()
        releaseSideAutomationsIfIdle()
        notify("Dragonstorm", "You already own Dragonstorm!", 5)
        return false
    end
    if not snap.belts.Red then
        State.LastAction = "Dragonstorm -> Need Red Belt"
        return stepDojoBeltLoop(snap)
    end
    if snap.scales < 5 then
        State.LastAction = string.format("Dragonstorm: Scales %d/5", snap.scales)
        return stepHydraMobFarm({ "dragon crew" }, HYDRA_SPOTS.DragonCrew, "Dragon Scale")
    end
    -- Dragonheart is NOT required to craft Dragonstorm (only for Draco V4!)
    if snap.embers < 30 then
        State.LastAction = string.format("Dragonstorm: Embers %d/30", snap.embers)
        return stepDragonHunterLoop(snap)
    end
    if snap.bones < 10 or snap.eggs < 2 then
        State.LastAction = string.format("Dragonstorm: B:%d/10 E:%d/2", snap.bones, snap.eggs)
        local pre = Polar.Prehistoric or getgenv().PolarPrehistoric
        if pre and pre.Config then
            enablePrehistoricForDojo()
        end
        return true
    end
    if Config.AutoCraftWhenReady then
        State.LastAction = "Dragonstorm: Crafting!"
        return Dojo.CraftRecipe("Dragonstorm")
    end
    State.LastAction = "Dragonstorm: READY TO CRAFT!"
    return false
end

function Dojo.StopAll()
    getgenv()._PolarForgeWantDojo = false
    State.BeltRecheckRequested = false
    setAutomationOption("AutoDojoBelts", false)
    setAutomationOption("AutoBlazeEmbers", false)
    setAutomationOption("AutoDragonScale", false)
    setAutomationOption("AutoUnlockDraco", false)
    setAutomationOption("AutoFarmDragonstorm", false)
    State.DracoV2Begun = false
    State.DracoV2FlowersReadySeen = false
    State.DracoV2CompletePending = false
    State.DracoV3Begun = false
    State.DracoV3TerrorSeen = false
    State.DracoV3CompletePending = false
    State.WizardStatus = nil
    State.LastWizardSpeakAt = 0
    stopOwnedTreeFarm("Dojo stopped")
    stopOwnedSideAutomations()
    releaseCombatHover()
    cancelMove()
    State.LastAction = "Stopped"
end

-- ==============================================================================
-- PASSIVE BLAZE EMBER & COMPLETION LISTENERS (DojoTrainerClient + Notifications)
-- ==============================================================================
local function setupListeners()
    local de = getRemote("RE/DragonDojoEmber")
    if de and de:IsA("RemoteEvent") then
        table.insert(_conns, de.OnClientEvent:Connect(function(args)
            if not isAlive() then return end
            if not (Config.AutoBlazeEmbers or Config.AutoFarmDragonstorm) then return end
            if type(args) ~= "table" or args.Context ~= "SpawnEmber" or type(args.Embers) ~= "table" then return end
            task.spawn(function()
                -- Brief wait for EffectContainer.Ember to clone the moving model into workspace
                task.wait(0.15)
                if not isAlive() or enforceBlazeEmberCapacity()
                    or not (Config.AutoBlazeEmbers or Config.AutoFarmDragonstorm) then
                    return
                end
                local chased = false
                for _ = 1, 5 do
                    if not isAlive() or enforceBlazeEmberCapacity()
                        or not (Config.AutoBlazeEmbers or Config.AutoFarmDragonstorm) then
                        break
                    end
                    if chaseLiveBlazeEmberOnce() then
                        chased = true
                    else
                        break
                    end
                end
                if not chased and (Config.AutoBlazeEmbers or Config.AutoFarmDragonstorm) then
                    for _, cf in ipairs(args.Embers) do
                        if not isAlive() or enforceBlazeEmberCapacity()
                            or not (Config.AutoBlazeEmbers or Config.AutoFarmDragonstorm) then
                            break
                        end
                        if typeof(cf) == "CFrame" then
                            safeMoveTo(cf + Vector3.new(0, 1.5, 0))
                            task.wait(0.25)
                            if Config.AutoBlazeEmbers or Config.AutoFarmDragonstorm then
                                pcall(function() de:FireServer() end)
                            end
                        end
                    end
                end
                local inv = Polar.Inventory or getgenv().PolarInventory
                if inv and type(inv.Refresh) == "function" then pcall(inv.Refresh, true) end
                task.defer(function() pcall(Dojo.FetchSnapshot, true) end)
            end)
        end))
    end

    -- Exact official Dragon Hunter completion / ember pickup detector (read-only!)
    local pg = LocalPlayer:FindFirstChild("PlayerGui")
    local nStack = pg and pg:FindFirstChild("Notifications") and pg.Notifications:FindFirstChild("NotificationStack")
    if nStack then
        table.insert(_conns, nStack.DescendantAdded:Connect(function(inst)
            if not isAlive() then return end
            if not (Config.AutoBlazeEmbers or Config.AutoFarmDragonstorm) then return end
            if not inst:IsA("TextLabel") then return end
            task.defer(function()
                if not inst.Parent then return end
                -- Ignore when no Hunter quest is active (prevents recycled toasts from triggering!)
                if not State.HunterQuestType or (os.clock() - (State.HunterQuestStartedAt or 0)) < 1.2 then
                    return
                end
                local now = os.clock()
                local txt = string.lower(tostring(inst.Text or ""))
                if string.find(txt, "head back to the dojo", 1, true) then
                    -- NotificationStack emits duplicate TextLabels per toast -> 2.0s dedup!
                    if (now - (State.LastDoneNotifAt or 0)) >= 2.0 then
                        State.LastDoneNotifAt = now
                        State.HunterDoneSignal = true
                        stopOwnedTreeFarm("Head back to Dojo")
                        releaseCombatHover()
                    end
                elseif string.find(txt, "obtained", 1, true) and string.find(txt, "blaze ember", 1, true) then
                    -- NotificationStack emits duplicate TextLabels per toast -> 0.45s dedup!
                    if (now - (State.LastEmberNotifAt or 0)) >= 0.45 then
                        State.LastEmberNotifAt = now
                        State.HunterEmbersThisQuest += 1
                        local inv = Polar.Inventory or getgenv().PolarInventory
                        if inv and type(inv.Refresh) == "function" then pcall(inv.Refresh, true) end
                    end
                end
            end)
        end))
    end
end

-- ==============================================================================
-- RICH STATUS CARDS
-- ==============================================================================
function Dojo.FormatProgressCard()
    local s = State.Snap
    if not s then
        return '<font color="#9CA3AF">Loading Dojo, Draco &amp; Dragonstorm data...</font>'
    end
    local beltTags = {}
    for _, bn in ipairs(BELT_ORDER) do
        local st = BELT_SHORT[bn]
        if s.belts[bn] then
            table.insert(beltTags, '<font color="#4ADE80">' .. st .. '</font>')
        elseif s.progress[bn] then
            table.insert(beltTags, '<font color="#FACC15">' .. st .. ':' .. tostring(s.progress[bn]) .. '</font>')
        else
            table.insert(beltTags, '<font color="#6B7280">' .. st .. '</font>')
        end
    end
    local talonCol = (s.talonMas >= 500) and "#4ADE80" or "#F87171"
    local ups = (s.upZ and "Z" or "-") .. (s.upX and "X" or "-") .. (s.upC and "C" or "-")
    local nextInfo = s.nextBelt and (s.nextBelt .. " (" .. (BELT_DESC[s.nextBelt] or "") .. ")") or "ALL 8 DONE!"

    local dracoStr = (s.race == "Draco")
        and '<font color="#4ADE80">UNLOCKED</font>'
        or string.format('<font color="#FACC15">%s -> Need %s</font>', s.race, s.nextBelt and "Black Belt" or (s.eggs < 1 and "1 Egg" or "Wizard"))
    local dsStr = s.hasDS
        and '<font color="#4ADE80">OWNED</font>'
        or (not s.belts.Red and '<font color="#F87171">LOCKED (Red Belt)</font>'
            or string.format('<font color="#FACC15">E:%d/2 B:%d/10 BE:%d/30 DS:%d/5</font>', s.eggs, s.bones, s.embers, s.scales))

    return table.concat({
        string.format('<font color="#9CA3AF">Talon</font>   <font color="%s">%d/500</font>  <font color="#9CA3AF">Up:</font> <font color="#E5E7EB">%s</font>  <font color="#9CA3AF">Race:</font> <font color="#38BDF8">%s</font>', talonCol, s.talonMas, ups, s.race),
        '<font color="#9CA3AF">Belts</font>   ' .. table.concat(beltTags, " "),
        '<font color="#9CA3AF">Next</font>    <font color="#E5E7EB">' .. nextInfo .. '</font>',
        '<font color="#9CA3AF">Draco</font>   ' .. dracoStr,
        '<font color="#9CA3AF">DStorm</font>  ' .. dsStr,
        string.format('<font color="#9CA3AF">Mats</font>    <font color="#E5E7EB">B:%d E:%d BE:%d DS:%d T:%d SM:%d</font>', s.bones, s.eggs, s.embers, s.scales, s.tusk, s.scrap),
        '<font color="#9CA3AF">V4</font>      <font color="#F87171">NOT AUTO (Leviathan WIP + 5p)</font>',
        State.Blocker and ('<font color="#F87171">Block</font>   <font color="#FACC15">' .. tostring(State.Blocker) .. '</font>')
            or ('<font color="#9CA3AF">State</font>   <font color="#E5E7EB">' .. tostring(State.LastAction) .. '</font>'),
    }, "\n")
end

function Dojo.FormatCraftCard()
    local s = State.Snap
    if not s or not s.recipes then return '<font color="#9CA3AF">Loading recipes...</font>' end
    local lines = {}
    for _, meta in ipairs(RECIPE_META) do
        local rec = s.recipes[meta.key]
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
-- MAIN STEP LOOP
-- ==============================================================================
local function stepAutomation()
    if not automationCurrent() or not isSea3() or not isDojoOwned() then return end
    local snap = Dojo.FetchSnapshot(false)
    if not automationCurrent() then return end
    local modeKey
    local forge = Polar.Forge or getgenv().PolarForge
    local request = forge and type(forge.GetConflictRequest) == "function" and forge:GetConflictRequest() or nil
    local featureHold = request and request.kind == "feature"
        and request.metadata and request.metadata.parentId == "dragon_dojo"
        and request.metadata.incumbentKey or nil
    if featureHold and Config[featureHold] == true then modeKey = featureHold end
    if not modeKey then
        for _, key in ipairs({ "AutoFarmDragonstorm", "AutoUnlockDraco", "AutoDojoBelts", "AutoBlazeEmbers", "AutoDragonScale" }) do
            if Config[key] == true then
                modeKey = key
                break
            end
        end
    end
    if modeKey == "AutoFarmDragonstorm" then
        stepDragonstormLoop(snap)
    elseif modeKey == "AutoUnlockDraco" then
        stepDracoLoop(snap)
    elseif modeKey == "AutoDojoBelts" then
        stepDojoBeltLoop(snap)
    elseif modeKey == "AutoBlazeEmbers" then
        stepDragonHunterLoop(snap)
    elseif modeKey == "AutoDragonScale" then
        stepHydraMobFarm({ "dragon crew" }, HYDRA_SPOTS.DragonCrew, "Dragon Scale")
    end
end

-- ==============================================================================
local function dojoNeeds()
    local sea = Polar.SeaEvents or getgenv().PolarSeaEvents
    local pre = Polar.Prehistoric or getgenv().PolarPrehistoric
    if State.DelegatedAutomation ~= nil
        or (sea and sea.Config and (sea.Config.AutoSail == true or sea.Config.AutoHuntEvents == true or sea.Config.AutoCollectGems == true))
        or (pre and pre.Config and pre.Config.FullyPrehistoric == true) then
        return {}
    end
    return { body = true, travel = true, combat = true, haki = true }
end

-- POLAR FORGE REGISTRATION (Priority 73: below Prehistoric 77 & Kitsune 76)
-- ==============================================================================
registerDracoUnlockContract()

if Polar.Forge and type(Polar.Forge.Register) == "function" then
    Polar.Forge:Register({
        id = "dragon_dojo",
        name = "Dojo & Draco",
        category = "Sea",
        contract = {
            id = "dragon_dojo",
            kind = "DojoAutomation",
            module = "polar_dragon_dojo",
            providers = { combat = { "ExecuteAttack", "GetValidHitPart", "MaintainHover", "ClusterMobs" } },
            forge = { maxStepSeconds = 180, maxResourceWaitSeconds = 900 },
            ui = { mode = "sync" },
            lifecycle = { disableOnBlock = false },
        },
        seas = { 3 },
        priority = 73,
        needs = dojoNeeds,
        requires = {
            remotes = { "RF/InteractDragonQuest", "RF/DragonHunter", "RF/Craft", "RF/GetCraftPlayerData", "RE/DragonDojoEmber" },
        },
        isEnabled = function()
            return isAlive() and isSea3() and getgenv()._PolarForgeWantDojo == true
        end,
        when = function() return isDojoOwned() end,
        onYield = function()
            stopOwnedTreeFarm("Yielded")
            releaseCombatHover()
            cancelMove()
        end,
        onResume = function()
            State._savedYield = nil
        end,
        stop = function()
            Dojo.StopAll()
        end,
        onSuspend = function()
            stopOwnedTreeFarm("Dojo waiting for conditions")
            releaseCombatHover()
            cancelMove()
        end,
        step = stepAutomation,
    })
end

-- ==============================================================================
-- UI BUILDER (Inside PREHISTORIC ISLAND -> DOJO & DRACO panel!)
-- ==============================================================================
local function BuildUI()
    if not isSea3() then return end
    local parentTab = Polar.TabPrehistoricSub or getgenv().PolarTabPrehistoricSub
        or Polar.TabSeaIslandsSub or getgenv().PolarTabSeaIslandsSub
    if not parentTab then return end

    local Sec = parentTab:AddSection("Dojo, Draco & NPCs")
    if Polar.Contracts and type(Polar.Contracts.RegisterFeature) == "function" then
        Polar.Contracts:RegisterFeature("dragon_dojo", {
            id = DOJO_FEATURE_UNLOCK_ID,
            name = "Auto Unlock Draco",
            group = "dojo_route",
            contractId = DRACO_UNLOCK_CONTRACT_ID,
            config = { enabled = { target = Config, key = "AutoUnlockDraco" } },
            ui = { mode = "sync" },
            onDisable = function() setAutomationOption("AutoUnlockDraco", false) end,
        })
        Polar.Contracts:RegisterFeature("dragon_dojo", {
            id = DOJO_FEATURE_SCALE_ID,
            name = "Auto Dragon Scale",
            group = "dojo_route",
            config = { enabled = { target = Config, key = "AutoDragonScale" } },
            ui = { mode = "sync" },
            onDisable = function() setAutomationOption("AutoDragonScale", false) end,
        })
    end
    _ui.ParaProg = Sec:AddParagraph({
        Title = "Dojo & Unlock Tracker",
        Text = Dojo.FormatProgressCard(),
    })
    _ui.ParaCraft = Sec:AddParagraph({
        Title = "Recipes & Crafts",
        Text = Dojo.FormatCraftCard(),
    })

    _ui.TgAutoDojoBelts = Sec:AddToggle({
        Name = "Auto Dojo Belts",
        Default = Config.AutoDojoBelts,
        Callback = function(v)
            Config.AutoDojoBelts = (v == true)
            if v and State.BeltTimeout then
                State.BeltRecheckRequested = true
                syncForgeIntent()
                return
            end
            syncForgeIntent()
            if v then
                Dojo.DojoTrainer(false, false)
            else
                cancelMove()
                releaseSideAutomationsIfIdle()
            end
        end,
    })
    _ui.TgAutoBlaze = Sec:AddToggle({
        Name = "Auto Blaze Embers",
        Default = Config.AutoBlazeEmbers,
        Callback = function(v)
            Config.AutoBlazeEmbers = (v == true)
            if v and enforceBlazeEmberCapacity() then return end
            syncForgeIntent()
            if v then
                State.HunterStartEmbers = getLiveEmberCount()
                State.HunterEmbersThisQuest = 0
                State.HunterDoneSignal = false
                State.HunterQuestType = nil
                State.HunterQuestText = "None"
                State.HunterQuestStartedAt = os.clock()
            else
                stopOwnedTreeFarm("Auto Blaze Embers OFF")
                cancelMove()
                releaseSideAutomationsIfIdle()
            end
        end,
    })
    _ui.TgAutoDragonScale = Sec:AddToggle({
        Name = "Auto Dragon Scale",
        Default = Config.AutoDragonScale,
        Callback = function(v)
            Config.AutoDragonScale = (v == true)
            syncForgeIntent()
            if State.DojoModeSwitchReady and v and Config.AutoUnlockDraco then
                if dracoUnlockNeedsBelt(State.Snap) and beltCooldownIsActive() then
                    notify("Auto Unlock Draco", "Dojo Trainer cooldown is active. Dragon Scale can continue; Auto Unlock Draco was turned off.", 5)
                    task.defer(function() setAutomationOption("AutoUnlockDraco", false) end)
                else
                    local forge = Polar.Forge or getgenv().PolarForge
                    if forge and type(forge.RequestFeatureSwitch) == "function" then
                        forge:RequestFeatureSwitch("dragon_dojo", DOJO_FEATURE_SCALE_ID, DOJO_FEATURE_UNLOCK_ID)
                    end
                end
            end
            if not v then releaseSideAutomationsIfIdle() end
        end,
    })
    _ui.TgAutoUnlockDraco = Sec:AddToggle({
        Name = "Auto Unlock Draco",
        Default = Config.AutoUnlockDraco,
        Callback = function(v)
            Config.AutoUnlockDraco = (v == true)
            if v then
                -- Let the toggle callback finish before the contract can turn
                -- this control back off; Set(false, true) waits for this callback.
                if State.BeltTimeout and not beltCooldownIsActive() then State.BeltRecheckRequested = true end
                State.DracoTrackedGoal = nil
                State.WizardStatus = nil
                State.LastWizardSpeakAt = 0
            else
                State.DracoV2Begun = false
                State.DracoV2FlowersReadySeen = false
                State.DracoV2CompletePending = false
                State.DracoV3Begun = false
                State.DracoV3TerrorSeen = false
                State.DracoV3CompletePending = false
                State.WizardStatus = nil
                State.LastWizardSpeakAt = 0
            end
            syncForgeIntent()
            if State.DojoModeSwitchReady and v and Config.AutoDragonScale then
                if dracoUnlockNeedsBelt(State.Snap) and beltCooldownIsActive() then
                    notify("Auto Unlock Draco", "Dojo Trainer cooldown is active. Dragon Scale can continue; Auto Unlock Draco was turned off.", 5)
                    task.defer(function() setAutomationOption("AutoUnlockDraco", false) end)
                else
                    local forge = Polar.Forge or getgenv().PolarForge
                    if forge and type(forge.RequestFeatureSwitch) == "function" then
                        forge:RequestFeatureSwitch("dragon_dojo", DOJO_FEATURE_UNLOCK_ID, DOJO_FEATURE_SCALE_ID)
                    end
                end
            end
            if not v then releaseSideAutomationsIfIdle() end
        end,
    })
    _ui.DdDracoGoal = Sec:AddDropdown({
        Name = "Draco Goal",
        Options = { "V1 (Draco Race)", "V2 (5 Fire Flowers)", "V3 (Terrorshark)", "V4: LOCKED (Leviathan)" },
        Default = Config.DracoGoal,
        Callback = function(v)
            Config.DracoGoal = tostring(v)
            State.DracoTrackedGoal = nil
        end,
    })
    _ui.TgAutoTransformDraco = Sec:AddToggle({
        Name = "Auto Transform Draco",
        Default = Config.AutoTransformDraco,
        Callback = function(v) Config.AutoTransformDraco = (v == true) end,
    })
    _ui.TgAutoDragonstorm = Sec:AddToggle({
        Name = "Auto Unlock Dragonstorm",
        Default = Config.AutoFarmDragonstorm,
        Callback = function(v)
            Config.AutoFarmDragonstorm = (v == true)
            if v and State.BeltTimeout then State.BeltRecheckRequested = true end
            syncForgeIntent()
            if not v then releaseSideAutomationsIfIdle() end
        end,
    })
    _ui.TgAutoCraftWhenReady = Sec:AddToggle({
        Name = "Auto Craft When Ready",
        Default = Config.AutoCraftWhenReady,
        Callback = function(v) Config.AutoCraftWhenReady = (v == true) end,
    })

    local recipeLabels, lblToKey = {}, {}
    for _, m in ipairs(RECIPE_META) do
        table.insert(recipeLabels, m.label)
        lblToKey[m.label] = m.key
    end
    local selRecipe = recipeLabels[1]
    Sec:AddDropdown({
        Name = "Craft Recipe",
        Options = recipeLabels,
        Default = selRecipe,
        Callback = function(v) selRecipe = tostring(v) end,
    })
    Sec:AddButton({
        Name = "Craft Selected",
        Callback = function()
            local rk = lblToKey[selRecipe]
            if rk then Dojo.CraftRecipe(rk) end
        end,
    })

    local forge = Polar.LiveGraph or Polar.Forge or getgenv().PolarForge
    if Polar.Contracts and type(Polar.Contracts.GetFeature) == "function" then
        local unlockFeature = Polar.Contracts:GetFeature(DOJO_FEATURE_UNLOCK_ID)
        local scaleFeature = Polar.Contracts:GetFeature(DOJO_FEATURE_SCALE_ID)
        if unlockFeature then unlockFeature.control = _ui.TgAutoUnlockDraco end
        if scaleFeature then scaleFeature.control = _ui.TgAutoDragonScale end
    end
    if forge and type(forge.BindUI) == "function" then
        forge:BindUI(_ui.TgAutoUnlockDraco, {
            functionId = DRACO_UNLOCK_CONTRACT_ID,
            controlId = "dojo.auto_unlock_draco",
            mode = "sync",
            visibleWhen = function() return true end,
        })
        forge:BindUI(_ui.TgAutoBlaze, {
            functionId = "dragon_dojo",
            controlId = "dojo.auto_blaze",
            mode = "sync",
            enabledWhen = function()
                return not enforceBlazeEmberCapacity()
            end,
            safetyWhen = function()
                local count = getLiveEmberCount()
                return count ~= nil and count < 99
            end,
        })
        forge:BindUI(_ui.DdDracoGoal, { functionId = "dragon_dojo", controlId = "dojo.draco_goal", mode = "sync", visibleWhen = function() return Config.AutoUnlockDraco == true end })
        forge:BindUI(_ui.TgAutoTransformDraco, {
            functionId = "dragon_dojo",
            controlId = "dojo.auto_transform_draco",
            mode = "sync",
            visibleWhen = function() return Config.AutoUnlockDraco == true and Config.DracoGoal == "V1 (Draco Race)" end,
        })
        forge:BindUI(_ui.TgAutoCraftWhenReady, { functionId = "dragon_dojo", controlId = "dojo.auto_craft_when_ready", mode = "sync", visibleWhen = function() return Config.AutoFarmDragonstorm == true end })
        if Polar.Contracts and type(Polar.Contracts.AddInventoryRule) == "function" then
            Polar.Contracts:AddInventoryRule("dragon_dojo", {
                item = "Blaze Ember",
                maximum = 99,
                enabled = { target = Config, key = "AutoBlazeEmbers" },
                control = _ui.TgAutoBlaze,
                title = "Auto Blaze Embers",
                scope = "feature",
                onMax = function() enforceBlazeEmberCapacity() end,
            })
        end
    end

    local npcAction = "Refresh Tracker"
    Sec:AddDropdown({
        Name = "NPC Action",
        Options = {
            "Refresh Tracker",
            "TP Dojo Trainer",
            "TP Dragon Hunter",
            "TP Dragon Wizard",
            "TP Dragon Tamer",
            "TP Uzoth",
            "TP Fossil Expert",
            "Dojo: Check / Request Belt",
            "Dojo: Claim Belt",
            "Hunter: Check Quest",
            "Hunter: Request Quest",
            "Hunter: Skin Gacha",
            "Wizard: Speak / Status",
            "Wizard: Learn Tether",
            "Wizard: Become Draco",
            "Wizard: V2/V3 Begin",
            "Wizard: V2/V3 Complete",
            "Uzoth: Status",
            "Uzoth: Buy/Equip Talon",
            "Uzoth: Upgrade Z/X/C",
            "Draco V4: Check",
            "Draco V4: Buy Upgrade",
            "Stop All Dojo",
        },
        Default = npcAction,
        Callback = function(v) npcAction = tostring(v) end,
    })
    Sec:AddButton({
        Name = "Run NPC Action",
        Callback = function()
            if npcAction == "Refresh Tracker" then
                Dojo.FetchSnapshot(true)
                setPara(_ui.ParaProg, Dojo.FormatProgressCard())
                setPara(_ui.ParaCraft, Dojo.FormatCraftCard())
                notify("Dojo & Draco", "Tracker refreshed.", 2.5)
            elseif npcAction == "TP Dojo Trainer" then ensureNearNPC("Dojo Trainer", 10)
            elseif npcAction == "TP Dragon Hunter" then ensureNearNPC("Dragon Hunter", 10)
            elseif npcAction == "TP Dragon Wizard" then ensureNearNPC("Dragon Wizard", 10)
            elseif npcAction == "TP Dragon Tamer" then ensureNearNPC("Dragon Tamer", 10)
            elseif npcAction == "TP Uzoth" then ensureNearNPC("Uzoth", 10)
            elseif npcAction == "TP Fossil Expert" then
                if not ensureNearNPC("Fossil Expert", 10) then notify("Fossil Expert", "Not spawned (Prehistoric only).", 3) end
            elseif npcAction == "Dojo: Check / Request Belt" then Dojo.DojoTrainer(false, false)
            elseif npcAction == "Dojo: Claim Belt" then Dojo.DojoTrainer(true, false)
            elseif npcAction == "Hunter: Check Quest" then Dojo.DragonHunter("Check", false)
            elseif npcAction == "Hunter: Request Quest" then Dojo.DragonHunter("RequestQuest", false)
            elseif npcAction == "Hunter: Skin Gacha" then Dojo.DragonHunter("PurchaseRecipe", false)
            elseif npcAction == "Wizard: Speak / Status" then Dojo.DragonWizard("Speak", nil, false)
            elseif npcAction == "Wizard: Learn Tether" then Dojo.DragonWizard("LearnTether", nil, false)
            elseif npcAction == "Wizard: Become Draco" then Dojo.DragonWizard("DragonRace", nil, false)
            elseif npcAction == "Wizard: V2/V3 Begin" then Dojo.DragonWizard("Ascension", "Begin", false)
            elseif npcAction == "Wizard: V2/V3 Complete" then Dojo.DragonWizard("Ascension", "Complete", false)
            elseif npcAction == "Uzoth: Status" then Dojo.UzothAction("Status")
            elseif npcAction == "Uzoth: Buy/Equip Talon" then Dojo.UzothAction("Buy/Equip Dragon Talon")
            elseif npcAction == "Uzoth: Upgrade Z/X/C" then Dojo.UzothAction("Upgrade Move (Z/X/C)")
            elseif npcAction == "Draco V4: Check" then Dojo.DracoV4CheckOrBuy(false)
            elseif npcAction == "Draco V4: Buy Upgrade" then Dojo.DracoV4CheckOrBuy(true)
            else
                Dojo.StopAll()
                notify("Dojo & Draco", "Stopped.", 2.5)
            end
        end,
    })
end

-- ==============================================================================
-- BOOT & CLEANUP
-- ==============================================================================
setupListeners()
pcall(BuildUI)
task.defer(function()
    task.wait()
    State.DojoModeSwitchReady = true
end)

task.spawn(function()
    local lastUI = 0
    if isSea3() then
        task.defer(function()
            if isAlive() then
                pcall(Dojo.FetchSnapshot, true)
                setPara(_ui.ParaProg, Dojo.FormatProgressCard())
                setPara(_ui.ParaCraft, Dojo.FormatCraftCard())
            end
        end)
    end
    while isAlive() do
        local now = os.clock()
        if (now - lastUI) >= 1.5 then
            lastUI = now
            setPara(_ui.ParaProg, Dojo.FormatProgressCard())
            setPara(_ui.ParaCraft, Dojo.FormatCraftCard())
        end
        task.wait(0.25)
    end
end)

getgenv()._PolarDragonDojoCleanup = function()
    Dojo.StopAll()
    releaseCombatHover()
    for _, c in ipairs(_conns) do
        pcall(function() c:Disconnect() end)
    end
    table.clear(_conns)
end

Dojo.IsOwned = isDojoOwned
Dojo.StepScrapMetalFarm = stepScrapMetalFarm
Dojo.StepHunterForEmbers = function()
    return stepDragonHunterLoop(Dojo.FetchSnapshot(false))
end
Dojo.MANUAL_BELTS = MANUAL_BELTS
Polar.DragonDojo = Dojo
getgenv().PolarDragonDojo = Dojo

return Dojo
