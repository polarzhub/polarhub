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
    AutoHopIfNoIsland = false,
    HopTimeoutSec = 180,
    StopAtCaps = true,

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
    Pressure = 0,
    ActiveRocks = 0,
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
    LastAction = "Idle",
    LastPolarRole = "Idle",
    LastRoleReason = "",
    LastStartAttemptAt = 0,
    LastEggAttemptAt = 0,
    LastBoneAttemptAt = 0,
    LastAttackAt = 0,
    LastCraftCheckAt = 0,
    CraftReady = {},
    NoIslandSince = nil,
    AllyMemory = {}, -- [userId] = { role = "Volcano"|"Defend"|"Flex", at = os.clock(), distRelic = num }
    VisitedBones = setmetatable({}, { __mode = "k" }),
    FailedEggs = setmetatable({}, { __mode = "k" }),
    _allyListCache = {},
    _allyNameToId = {},
}

local _conns = {}
local _drawings = {}
local _ui = {}
local _savedYield = nil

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
    if tp and type(tp.Cancel) == "function" then pcall(tp.Cancel) end
    local tr = Polar.Travel or getgenv().PolarTravel
    if tr and type(tr.Cancel) == "function" then pcall(tr.Cancel) end
end

local function safeMoveTo(cf)
    if typeof(cf) ~= "CFrame" then return false end
    local tp = Polar.Teleport or getgenv().PolarTeleport
    if tp and type(tp.MoveTo) == "function" then
        local ok = pcall(tp.MoveTo, cf, { Speed = 340, NoClip = true })
        if ok then return true end
    end
    local _, hrp = getChar()
    if hrp then
        hrp.CFrame = cf
        return true
    end
    return false
end

local function firePrompt(prompt, holdExtra)
    if not prompt or not prompt.Parent then return false end
    if type(fireproximityprompt) == "function" then
        local ok = pcall(fireproximityprompt, prompt, (prompt.HoldDuration or 0) + (holdExtra or 0.25))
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
    local now = os.clock()
    if (now - State.LastAttackAt) < 0.14 then return false end
    State.LastAttackAt = now
    ensureBuso()
    local tool = equipCombatTool()

    local cb = Polar.Combat or getgenv().PolarCombat
    if cb and targetModel and type(cb.AttackTarget) == "function" then
        local ok = pcall(cb.AttackTarget, targetModel)
        if ok then return true end
    end
    if cb and type(cb.FastAttack) == "function" then
        pcall(cb.FastAttack)
    end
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
        volcanicMagnet = 0,
        dragonScale = 0,
        magmaOre = 0,
        blazeEmber = 0,
        hasDinoHood = false,
        hasTrexSkull = false,
        hasDragonMantle = false,
        hasDragonheart = false,
        hasDragonstorm = false,
        hasBlackBelt = false,
        craftReady = State.CraftReady,
    }
    local inv = Polar.Inventory or getgenv().PolarInventory
    if inv then
        if type(inv.GetCount) == "function" then
            local function gc(name)
                local ok, c = pcall(inv.GetCount, name)
                return (ok and tonumber(c)) and math.max(0, math.floor(tonumber(c))) or 0
            end
            res.dinoBones = gc("Dinosaur Bones")
            res.dragonEggs = gc("Dragon Egg")
            res.volcanicMagnet = gc("Volcanic Magnet")
            res.dragonScale = gc("Dragon Scale")
            res.magmaOre = gc("Magma Ore")
            res.blazeEmber = gc("Blaze Ember")
        end
        if type(inv.HasItem) == "function" then
            local function hi(name)
                local ok, b = pcall(inv.HasItem, name, 1)
                return ok and b == true
            end
            res.hasDinoHood = hi("Dino Hood")
            res.hasTrexSkull = hi("T-Rex Skull")
            res.hasDragonMantle = hi("Dragon Mantle")
            res.hasDragonheart = hi("Dragonheart")
            res.hasDragonstorm = hi("Dragonstorm")
            res.hasBlackBelt = hi("Dojo Belt (Black)")
        end
    end
    -- Backpack/Character fallback for physical Dragon Egg tool
    if res.dragonEggs == 0 then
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
        if not egg or seen[egg] or not egg.Parent or State.FailedEggs[egg] then return end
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
        if (d:IsA("Model") or d:IsA("BasePart")) and not seen[d] and not State.VisitedBones[d] then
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
    local ok = firePrompt(pp, 0.35)
    if ok then
        State.DidContribute = false
        State.EggCollectedThisEvent = false
        State.LastAction = "Starting Event..."
        if not silent then notify("Prehistoric", "Start prompt triggered!", 3) end
    end
    return ok
end

function Prehistoric.PatchVolcanoRockOnce(rocks)
    rocks = rocks or Prehistoric.GetActiveVolcanoRocks()
    if #rocks == 0 then return false end
    local target = rocks[1]
    local _, hrp = getChar()
    if not hrp then return false end

    local hover = target.pos + Vector3.new(0, target.prompt and 3.5 or 6, 0)
    State.LastAction = string.format("Volcano Rock (%.0fm)", target.dist / 3.57)
    if (hrp.Position - target.pos).Magnitude > 14 then
        safeMoveTo(CFrame.new(hover))
        return true
    end
    if target.prompt and target.prompt.Enabled then
        if firePrompt(target.prompt, 0.25) then
            State.RocksPatchedSession += 1
            State.DidContribute = true
            return true
        end
    else
        performAttack(target.inst:IsA("Model") and target.inst or nil, target.pos)
        State.DidContribute = true
        State.RocksPatchedSession += 1
        return true
    end
    return false
end

function Prehistoric.DefendRelicOnce(enemies)
    enemies = enemies or Prehistoric.GetRelicEnemies(nil, 550)
    if #enemies == 0 then return false end
    local target = enemies[1]
    local _, hrp = getChar()
    if not hrp then return false end

    local hoverY = tonumber(Config.HoverHeight) or 18
    local hoverPos = target.pos + Vector3.new(0, hoverY, 0)
    State.LastAction = string.format("Defend %s (%.0fm)", target.model.Name, target.distRelic / 3.57)
    if (hrp.Position - hoverPos).Magnitude > 18 then
        safeMoveTo(CFrame.new(hoverPos))
    end
    performAttack(target.model, target.pos)
    State.DidContribute = true
    State.MobsHitSession += 1
    return true
end

function Prehistoric.CollectEggOnce(silent)
    if LocalPlayer:GetAttribute("PrehistoricIslandParticipant") ~= true then
        if not silent then notify("Dragon Egg", "Not marked as event participant.", 3) end
        return false
    end
    if State.EggCollectedThisEvent then
        if not silent then notify("Dragon Egg", "Already collected 1 egg this event.", 3) end
        return false
    end
    local items = Prehistoric.GetOwnedItems(false)
    if items.dragonEggs >= MAX_DRAGON_EGGS then
        if not silent then notify("Dragon Egg", "Inventory at 99/99 cap.", 3) end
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
    if hrp and (hrp.Position - target.pos).Magnitude > 12 then
        safeMoveTo(CFrame.new(target.pos + Vector3.new(0, 3, 0)))
        task.wait(0.2)
    end
    State.LastEggAttemptAt = os.clock()
    State.LastAction = "Collecting Dragon Egg..."
    local before = items.dragonEggs
    local ok = firePrompt(target.prompt, 0.35)
    task.wait(0.3)
    local inv = Polar.Inventory or getgenv().PolarInventory
    if inv and type(inv.Refresh) == "function" then
        pcall(inv.Refresh, true)
    end
    local after = Prehistoric.GetOwnedItems(false).dragonEggs
    if after > before then
        State.EggCollectedThisEvent = true
        State.EggsSession += 1
        local db = Polar.DB or getgenv().PolarDB
        if db and type(db.AppendLog) == "function" then
            pcall(db.AppendLog, db, "drops", { source = "PrehistoricIsland", reward = "Dragon Egg" }, 100)
        end
        sendExternalAlert("Dragon Egg Collected!", string.format("Inventory: %d/%d", after, MAX_DRAGON_EGGS), 16750848)
        return true
    end
    -- Mark failed prompt briefly if player isn't attuned so Fully doesn't spin on it forever
    if ok and not target.prompt.Parent then
        State.EggCollectedThisEvent = true
        return true
    end
    if ok then
        State.FailedEggs[target.inst] = true
    end
    return ok
end

function Prehistoric.CollectBoneOnce()
    local items = Prehistoric.GetOwnedItems(false)
    if items.dinoBones >= MAX_DINO_BONES then return false end
    local bones = Prehistoric.GetDinoBonePickups()
    if #bones == 0 then return false end
    local target = bones[1]
    State.VisitedBones[target.inst] = true
    State.LastBoneAttemptAt = os.clock()
    State.LastAction = string.format("Dino Bone (%.0fm)", target.dist / 3.57)
    safeMoveTo(CFrame.new(target.pos + Vector3.new(0, 2.5, 0)))
    task.wait(0.15)
    if target.prompt and target.prompt.Enabled then
        firePrompt(target.prompt, 0.2)
    elseif target.touch and target.part and type(firetouchinterest) == "function" then
        local _, hrp = getChar()
        if hrp then
            pcall(firetouchinterest, hrp, target.part, 0)
            pcall(firetouchinterest, hrp, target.part, 1)
        end
    end
    local inv = Polar.Inventory or getgenv().PolarInventory
    if inv and type(inv.Refresh) == "function" then
        pcall(inv.Refresh, true)
    end
    return true
end

function Prehistoric.StopAll()
    getgenv()._PolarForgeWantPrehistoric = false
    Config.FullyPrehistoric = false
    Config.AutoHuntIsland = false
    Config.AutoVolcano = false
    Config.AutoDefend = false
    Config.AutoEggs = false
    Config.AutoBones = false
    cancelMove()
    State.LastAction = "Stopped"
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
                    table.clear(State.FailedEggs)
                    table.clear(State.VisitedBones)
                end
                State.EventActive = true
            elseif cmd == "HideLabels" then
                State.EventActive = false
                State.ActiveRocks = 0
                State.ActiveMobs = 0
                State.Pressure = 0
                table.clear(State.FailedEggs)
            end
        end))
    end

    local ce = getRemote("RE/CollectedDragonEgg")
    if ce and ce:IsA("RemoteEvent") then
        table.insert(_conns, ce.OnClientEvent:Connect(function()
            if not isAlive() then return end
            State.EggCollectedThisEvent = true
            State.EggsSession += 1
            local inv = Polar.Inventory or getgenv().PolarInventory
            if inv and type(inv.Refresh) == "function" then
                pcall(inv.Refresh, true)
            end
            local db = Polar.DB or getgenv().PolarDB
            if db and type(db.AppendLog) == "function" then
                pcall(db.AppendLog, db, "drops", { source = "PrehistoricIsland", reward = "Dragon Egg" }, 100)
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
    local beltStr = items.hasBlackBelt and '<font color="#4ADE80">OK</font>' or '<font color="#F87171">NO</font>'
    local contribStr = State.DidContribute and '<font color="#4ADE80">OK</font>' or '<font color="#FACC15">NEED</font>'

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
        string.format('<font color="#9CA3AF">Event</font>   <font color="#FB923C">P:%d%%</font> <font color="#9CA3AF">•</font> <font color="%s">Relic:%d%%</font> <font color="#9CA3AF">• R:%d M:%d</font>', math.floor(st.pressure), relCol, math.floor(st.relicPct), st.activeRocks, st.activeMobs),
        string.format('<font color="#9CA3AF">Inv</font>     <font color="#E5E7EB">Bones %d/99 • Eggs %d/99 • Mag %d</font>', items.dinoBones, items.dragonEggs, items.volcanicMagnet),
        string.format('<font color="#9CA3AF">Check</font>   Belt:%s <font color="#9CA3AF">•</font> Contrib:%s <font color="#9CA3AF">• Role:</font> <b><font color="#38BDF8">%s</font></b>', beltStr, contribStr, tostring(State.LastPolarRole)),
        '<font color="#9CA3AF">Squad</font>   <font color="#E5E7EB">' .. squadLine .. '</font>',
        '<font color="#9CA3AF">State</font>   <font color="#E5E7EB">' .. tostring(State.LastAction) .. '</font>',
    }, "\n")
end

-- ==============================================================================
-- AUTOMATION LOOP (Fully Prehistoric + Standalone Modes)
-- ==============================================================================
local function isPrehistoricOwned()
    return (Config.FullyPrehistoric or Config.AutoHuntIsland or Config.AutoVolcano or Config.AutoDefend or Config.AutoEggs or Config.AutoBones) == true
end

local function syncForgeIntent()
    getgenv()._PolarForgeWantPrehistoric = isPrehistoricOwned()
end

local function setPara(p, txt)
    if not p then return end
    if p.SetDesc then pcall(p.SetDesc, p, txt)
    elseif p.Set then pcall(p.Set, p, txt) end
end

local function stepAutomation()
    if not isSea3() then return end
    local isl = Prehistoric.FindIsland()
    local hasIsl = (isl ~= nil)

    if hasIsl and not State.LastIslandPresent and Config.AlertOnSpawn then
        sendExternalAlert("Prehistoric Island Spawned!", "Prehistoric Island detected in Sea 3.", 16744448)
    end
    State.LastIslandPresent = hasIsl

    local st = Prehistoric.GetEventStatus(isl)

    -- ==================== FULLY PREHISTORIC (ALL-IN-ONE AUTOPILOT) ====================
    if Config.FullyPrehistoric then
        local items = Prehistoric.GetOwnedItems(false)
        if Config.StopAtCaps and items.dinoBones >= MAX_DINO_BONES and items.dragonEggs >= MAX_DRAGON_EGGS then
            State.LastAction = "FULLY: Caps reached (99/99)"
            Config.FullyPrehistoric = false
            syncForgeIntent()
            notify("Fully Prehistoric", "Bones & Eggs reached 99/99 cap!", 5)
            return
        end

        -- Phase 1: Find island via Polar.SeaEvents AutoSail
        if not isl then
            State.NoIslandSince = State.NoIslandSince or os.clock()
            local se = Polar.SeaEvents or getgenv().PolarSeaEvents
            if se and se.Config and not se.Config.AutoSail then
                se.Config.AutoSail = true
                se.Config.TargetDanger = 6
            end
            State.LastAction = "FULLY: Hunting Island (D6)"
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
            se.Config.AutoSail = false
        end

        -- Phase 2: Post-event loot (Dragon Egg + Dinosaur Bones)
        if st.isParticipant and not State.EggCollectedThisEvent and items.dragonEggs < MAX_DRAGON_EGGS then
            local eggs = Prehistoric.GetDragonEggs(isl)
            if #eggs > 0 and (os.clock() - State.LastEggAttemptAt) >= 1.5 then
                Prehistoric.CollectEggOnce(false)
                return
            end
        end
        if items.dinoBones < MAX_DINO_BONES and (os.clock() - State.LastBoneAttemptAt) >= 0.8 then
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
            if se and se.Config and se.Config.AutoSail then se.Config.AutoSail = false end
        else
            State.NoIslandSince = State.NoIslandSince or os.clock()
            local se = Polar.SeaEvents or getgenv().PolarSeaEvents
            if se and se.Config and not se.Config.AutoSail then
                se.Config.AutoSail = true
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

-- ==============================================================================
-- POLAR FORGE INTEGRATION (Priority 77: above Kitsune 76 & Dough/Cake 75!)
-- ==============================================================================
if Polar.Forge and type(Polar.Forge.Register) == "function" then
    Polar.Forge:Register({
        id = "prehistoric_island",
        name = "Prehistoric Island",
        category = "Sea",
        seas = { 3 },
        priority = 77,
        needs = { body = true, haki = true },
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
            _savedYield = {
                FullyPrehistoric = Config.FullyPrehistoric,
                AutoHuntIsland = Config.AutoHuntIsland,
                AutoVolcano = Config.AutoVolcano,
                AutoDefend = Config.AutoDefend,
                AutoEggs = Config.AutoEggs,
                AutoBones = Config.AutoBones,
            }
            Config.FullyPrehistoric = false
            Config.AutoHuntIsland = false
            Config.AutoVolcano = false
            Config.AutoDefend = false
            Config.AutoEggs = false
            Config.AutoBones = false
            cancelMove()
        end,
        onResume = function()
            if getgenv()._PolarForgeWantPrehistoric and _savedYield then
                for k, v in pairs(_savedYield) do Config[k] = v end
            end
            _savedYield = nil
        end,
        stop = function()
            _savedYield = nil
            Prehistoric.StopAll()
        end,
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
    local parentTab = Polar.TabSeaIslandsSub or getgenv().PolarTabSeaIslandsSub or Polar.TabSeaEvents or getgenv().PolarTabSeaEvents
    if not parentTab then return end

    local Sec = parentTab:AddSection("Prehistoric Island")
    _ui.ParaStatus = Sec:AddParagraph({
        Title = "Prehistoric Radar",
        Text = Prehistoric.FormatStatusCard(),
    })
    Sec:AddToggle({
        Name = "Fully Prehistoric",
        Default = Config.FullyPrehistoric,
        Callback = function(v)
            Config.FullyPrehistoric = (v == true)
            syncForgeIntent()
            if v then
                notify("Fully Prehistoric", "Autopilot ON: Hunt -> Event (Ally-Aware) -> Egg/Bones!", 4)
            else
                cancelMove()
                State.LastAction = "Idle"
            end
        end,
    })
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

    local taskMap = {
        ["Auto Hunt Island"] = "AutoHuntIsland",
        ["Auto Start Event"] = "AutoStartEvent",
        ["Auto Volcano Holes"] = "AutoVolcano",
        ["Auto Defend Relic"] = "AutoDefend",
        ["Auto Dragon Eggs"] = "AutoEggs",
        ["Auto Dino Bones"] = "AutoBones",
        ["Auto Hop (No Island)"] = "AutoHopIfNoIsland",
        ["Stop at 99/99 Cap"] = "StopAtCaps",
    }
    local taskDef = {}
    for lbl, k in pairs(taskMap) do taskDef[lbl] = Config[k] == true end
    Sec:AddDropdown({
        Name = "Auto Tasks",
        Multi = true,
        Options = {
            "Auto Hunt Island", "Auto Start Event", "Auto Volcano Holes",
            "Auto Defend Relic", "Auto Dragon Eggs", "Auto Dino Bones",
            "Auto Hop (No Island)", "Stop at 99/99 Cap",
        },
        Default = taskDef,
        Callback = function(sel)
            for lbl, k in pairs(taskMap) do Config[k] = sel[lbl] == true end
            syncForgeIntent()
        end,
    })

    Sec:AddDropdown({
        Name = "Ally Mode",
        Options = { "Auto", "Manual", "Solo" },
        Default = Config.AllyMode,
        Callback = function(v) Config.AllyMode = tostring(v) end,
    })
    Sec:AddDropdown({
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
    Sec:AddDropdown({
        Name = "Ally Role",
        Options = { "Auto", "Volcano (Holes)", "Defend (NPCs)", "Both (Flex)", "Ignore" },
        Default = selectedAllyRole,
        Callback = function(v) selectedAllyRole = tostring(v) end,
    })
    Sec:AddButton({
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
    Sec:AddButton({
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
    Sec:AddDropdown({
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
    Sec:AddSlider({
        Name = "Emergency Relic %",
        Min = 85, Max = 99, Default = Config.EmergencyRelicPct, Step = 1, Decimals = 0, Suffix = "%",
        Callback = function(v) Config.EmergencyRelicPct = math.clamp(tonumber(v) or 93, 85, 99) end,
    })
    Sec:AddSlider({
        Name = "Emergency Pressure %",
        Min = 50, Max = 95, Default = Config.EmergencyPressurePct, Step = 1, Decimals = 0, Suffix = "%",
        Callback = function(v) Config.EmergencyPressurePct = math.clamp(tonumber(v) or 78, 50, 95) end,
    })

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
    while isAlive() do
        local ok, err = pcall(stepAutomation)
        if not ok then
            logError("Prehistoric.Step", err)
        end
        local now = os.clock()
        if (now - lastUI) >= 0.75 then
            lastUI = now
            if _ui.ParaStatus then
                setPara(_ui.ParaStatus, Prehistoric.FormatStatusCard())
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
    clearDrawings()
    for _, c in ipairs(_conns) do
        pcall(function() c:Disconnect() end)
    end
    table.clear(_conns)
end

Prehistoric.IsOwned = isPrehistoricOwned
Polar.Prehistoric = Prehistoric
getgenv().PolarPrehistoric = Prehistoric

return Prehistoric
