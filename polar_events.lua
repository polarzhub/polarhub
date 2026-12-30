--[[
    ==============================================================================
    POLAR HUB | EVENTS ENGINE (CHRISTMAS / WINTER 2026)
    ==============================================================================
    Modulo dedicado para eventos estacionales (Navidad 2026 / North Pole / CandyCane).
    Compatible con Sea 1, Sea 2 y Sea 3; integrado con Polar.Combat, Polar.Teleport
    y Polar.Notify. Usa unicamente mecanicas y remotes reales de Blox Fruits Update 31.
    ==============================================================================
]]

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local VirtualInputManager = game:GetService("VirtualInputManager")

local LocalPlayer = Players.LocalPlayer
while not LocalPlayer do
    task.wait(0.1)
    LocalPlayer = Players.LocalPlayer
end

local Polar = getgenv().Polar or {}
getgenv().Polar = Polar

-- Limpieza segura de sesiones previas (hot-reload sin fugas)
if type(getgenv()._PolarEventsCleanup) == "function" then
    pcall(getgenv()._PolarEventsCleanup)
end
local SESSION_ID = (getgenv()._PolarEventsSession or 0) + 1
getgenv()._PolarEventsSession = SESSION_ID

local function IsAlive()
    return getgenv()._PolarEventsSession == SESSION_ID
end

-- ==============================================================================
-- 1. CONSTANTES VERIFICADAS DE NAVIDAD 2026 (BLOX FRUITS UPDATE 31)
-- ==============================================================================
local CONST = {
    ISLAND_LOCATION = "North Pole",
    ISLAND_MODEL = "CandyCane",
    ARENA_NAME = "KrampusArena",
    BOSS_NAME = "Krampus",
    SLEIGH_REMOTE = "ChristmasSleigh",
    SANTA_REMOTE = "ChristmasSanta",
    TREE_ELF_REMOTE = "ChristmasTreeElf",
    KRAMPUS_GATE_REMOTE = "ChristmasKrampusGate",
    CHIMNEY_REMOTE = "ChristmasEvent",
    SPILL_CLAIM_REMOTE = "HalloweenEvent",
    SPILL_CLAIM_CMD = "CandySpillClaim",
    GACHA_BOX = "Winter26Gacha",
    GACHA_NPC = "Blox Fruit Gacha",

    GIFT_FOLDER = "ChristmasGiftBoxes",
    GIFT_MOB_TAG = "ChristmasGiftMob",
    M1_HIT_TAG = "M1HitRegistry",
    CHIMNEY_TAG = "ChristmasChimneyMouth",
    INDOORS_TAG = "ChristmasIndoors",
    REWARD_SPILL_TAG = "HolidayRewardSpill",
    CANDY_SPILL_TAG = "HalloweenCandySpill",

    PRESENT_PAD_FALLBACK = Vector3.new(-1095, 21, -14528),
    SLEIGH_STAND_FALLBACK = Vector3.new(-1082.5, 22, -14480),
    SANTA_CF = CFrame.new(-1042, 24, -14507),
    MAGIC_ELF_CF = CFrame.new(-1163.5, 21, -14411),
    GREEDY_ELF_CF = CFrame.new(-1061.5, 20, -14311),
    SANTA_CLAWS_CF = CFrame.new(-1069, 21, -14698),
    TREE_ELF_CF = CFrame.lookAt(Vector3.new(-1311, 31.9, -14694.5), Vector3.new(-1300, 31.9, -14660)),
    KRAMPUS_GATE_REF = CFrame.new(-1096.9974, 122.6257, -14576.17, -1, 0, 0, 0, 1, 0, 0, 0, -1),
    KRAMPUS_GATE_AT = CFrame.lookAlong(Vector3.new(-1284.2, 41.93, -14689.1), Vector3.new(0.7614, 0, 0.6484)),

    ARENA_RADIUS = 420,
    ARENA_HEIGHT = 450,
    ARENA_DEPTH = 150,
    STORM = {
        Name = "Blizzard",
        Crystals = "BlizzardCrystals",
        ShelterSide = 34,
        ShelterBack = 40,
        ShelterHeight = 26,
        Offset = 44,
    },
    SPILL_REACH = {
        Pickup = 7,
        Chest = 9,
        Height = 14,
    },
    SPILL_FLIGHT = {
        Base = 0.5,
        PerStud = 1 / 90,
    },
    GIFT_MOB_WINDUP = 0.7,
    GACHA_LOCATIONS = {
        Sea3 = Vector3.new(-12488.67, 336.26, -7445.76),
        Sea2 = Vector3.new(-380.5, 73.2, 299.9),
        Sea1 = Vector3.new(-1461.0, 30.0, -51.0),
    },
    DECOY_KEYCODES = {
        Enum.KeyCode.One,
        Enum.KeyCode.Two,
        Enum.KeyCode.Three,
        Enum.KeyCode.Four,
        Enum.KeyCode.Five,
    },
}

-- ==============================================================================
-- 2. ESTADO Y CONFIGURACION
-- ==============================================================================
local Config = {
    RadarEnabled = true,
    AutoGiftBoxes = false,
    OnlyNearBoxes = false,
    AutoChimneys = false,
    AutoRestockSanta = true,
    AutoCompleteIndoors = true,
    AutoCollectSpills = true,
    AutoCandyMobs = false,
    AutoGiantPresent = false,
    AutoKrampusBoss = false,
    AutoSummonKrampus = false,
    AutoEnterKrampusGate = true,
    AutoBlizzardShelter = true,
    UseSkillsOnKrampus = true,
    AutoTPFestiveGacha = true,
    ESPBoxes = false,
    ESPEnabled = false,
    ESPTracers = false,
    ESPLayers = {
        ["Cajas de Regalo"] = true,
        ["Chimeneas Abiertas"] = true,
        ["Ladrones de Regalo"] = true,
        ["Drops / Candies"] = true,
        ["Regalo Gigante"] = true,
        ["Krampus / Portal / Blizzard"] = true,
        ["NPCs / Tiendas / Gacha"] = true,
        ["Mobs Navidad"] = true,
    },

    SelectedDestination = "PresentPad (Regalo Gigante)",
    SelectedShopEntry = nil,
}

local State = {
    Running = true,
    ActiveActivity = "Inactivo",
    Candies = nil,
    Catalog = {},
    ShopFlat = {}, -- lista de { Label, Tier, Index, Name, Price }
    SantaStatus = nil,
    ElfStatus = nil,
    LastRemotePoll = 0,
    LastSleighCall = 0,
    LastGateEnter = 0,
    LastSummonCall = 0,
    LastRestockCall = 0,
    LastBoxHit = 0,
    LastBrokenBoxPos = nil,
    LastBrokenBoxAt = 0,
    LastBrokenHadMob = false,
    LastRingClick = 0,
    LastDlgClick = 0,
    LastPromptAt = 0,
    LastSkillAt = 0,
    SkillCycle = 0,
    IndoorsStartedAt = 0,
    ChimneyTransitionUntil = 0,
    SleighBusyUntil = 0,
    LastEnteredMouth = nil,
    LastEnteredAt = 0,
    CurrentHouse = nil,
    FinishCF = nil,
    PendingHouse = nil, -- { house, cue, token, args, receivedAt }
    RichManOrigin = nil,
    DecoyTrackedModel = nil,
    DecoyLastModels = nil,
    DecoyAttemptedTokens = {},
    SnowballFightUntil = 0,
    LastSnowballMoveAt = 0,
    ActiveRings = {}, -- [id] = { id, spotCF, parts, radius, raw }
    ClaimCooldown = {}, -- [key] = expireClock
    CooldownChimneys = {}, -- [BasePart] = expireServerTime
    ModuleCache = {},
    Connections = {},
    ESPObjects = {}, -- [Instance] = Highlight (hasta 22 cercanos para no romper limite de Roblox)
    ESPBillboards = {}, -- [key] = BillboardGui (solo fallback si no hay Drawing)
    ESPTargets = {}, -- Lista recolectada para renderizado 2D sin limites en todo el mapa
    ESPDrawings = {}, -- Pool de { dot = Circle, text = Text }
    ESPTracerLines = {}, -- Pool de Line tracers
    ESPStats = { boxes = 0, nearestBox = nil, chimneys = 0, thieves = 0, spills = 0, shown = 0 },
}

local UI = {}

-- ==============================================================================
-- 3. UTILIDADES Y REMOTES SEGUROS
-- ==============================================================================
local function Notify(title, text, duration)
    if Polar and type(Polar.Notify) == "function" then
        pcall(Polar.Notify, title or "Events", tostring(text or ""), duration or 3)
    elseif type(getgenv().PolarNotify) == "function" then
        pcall(getgenv().PolarNotify, title or "Events", tostring(text or ""), duration or 3)
    end
end

local function SetStatus(msg)
    State.ActiveActivity = tostring(msg or "Inactivo")
end

local function GetCharParts()
    local char = LocalPlayer.Character
    if not char or not char.Parent then return nil, nil, nil end
    local hrp = char:FindFirstChild("HumanoidRootPart")
    local hum = char:FindFirstChildOfClass("Humanoid")
    if not hrp or not hrp:IsA("BasePart") or not hum or hum.Health <= 0 then
        return nil, nil, nil
    end
    return char, hrp, hum
end

local function GetRemotesFolder()
    return ReplicatedStorage:FindFirstChild("Remotes")
end

local function GetRemote(name)
    local r = GetRemotesFolder()
    return r and r:FindFirstChild(name)
end

local function GetNetRemote(name, isFn)
    local ok, res = pcall(function()
        local Net = require(ReplicatedStorage.Modules.Net)
        if isFn then
            return Net:RemoteFunction(name)
        end
        return Net:RemoteEvent(name)
    end)
    if ok and res then return res end
    local modNet = ReplicatedStorage:FindFirstChild("Modules") and ReplicatedStorage.Modules:FindFirstChild("Net")
    if modNet then
        local direct = modNet:FindFirstChild((isFn and "RF/" or "RE/") .. name) or modNet:FindFirstChild(name)
        if direct then return direct end
    end
    return nil
end

local function InvokeCommF(...)
    local comm = GetRemote("CommF_")
    if not comm or not comm:IsA("RemoteFunction") then return nil end
    local args = { ... }
    local results
    local ok = pcall(function()
        results = { comm:InvokeServer(table.unpack(args)) }
    end)
    if ok and results then
        return table.unpack(results)
    end
    return nil
end

local function GetServerNow()
    local ok, now = pcall(function() return workspace:GetServerTimeNow() end)
    return (ok and type(now) == "number") and now or os.time()
end

local function FormatDuration(seconds)
    seconds = math.max(0, math.floor(tonumber(seconds) or 0))
    local h = math.floor(seconds / 3600)
    local m = math.floor((seconds % 3600) / 60)
    local s = seconds % 60
    if h > 0 then
        return string.format("%dh %02dm %02ds", h, m, s)
    end
    return string.format("%02dm %02ds", m, s)
end

local function IsAtNorthPole()
    local cur = LocalPlayer:GetAttribute("CurrentLocation")
    local exact = LocalPlayer:GetAttribute("ExactLocation")
    if cur == CONST.ISLAND_LOCATION or exact == CONST.ISLAND_LOCATION then
        return true
    end
    local _, hrp = GetCharParts()
    local pad = workspace:FindFirstChild("PresentPad")
    if hrp and pad and pad:IsA("BasePart") then
        if (hrp.Position - pad.Position).Magnitude <= 950 then
            return true
        end
    end
    local map = workspace:FindFirstChild("Map")
    local cc = map and map:FindFirstChild(CONST.ISLAND_MODEL)
    if hrp and cc and (hrp.Position - cc:GetPivot().Position).Magnitude <= 1100 then
        return true
    end
    return false
end

local function GetChristmasScriptModule(relPath)
    if State.ModuleCache[relPath] ~= nil then
        return State.ModuleCache[relPath] or nil
    end
    local ok, mod = pcall(function()
        local cl = LocalPlayer:FindFirstChild("PlayerScripts") and LocalPlayer.PlayerScripts:FindFirstChild("ChristmasLocal")
        if not cl then return false end
        local cur = cl
        for seg in string.gmatch(relPath, "[^%.]+") do
            cur = cur and cur:FindFirstChild(seg)
        end
        if cur and cur:IsA("ModuleScript") then
            return require(cur)
        end
        return false
    end)
    if ok and type(mod) == "table" then
        State.ModuleCache[relPath] = mod
        return mod
    end
    State.ModuleCache[relPath] = false
    return nil
end

local function GetDialogueController()
    if State.ModuleCache._DialogueController ~= nil then
        return State.ModuleCache._DialogueController or nil
    end
    local ok, dc = pcall(function()
        local m = ReplicatedStorage:FindFirstChild("DialogueController")
        return m and require(m) or false
    end)
    State.ModuleCache._DialogueController = (ok and type(dc) == "table") and dc or false
    return State.ModuleCache._DialogueController or nil
end

local function IsSleighBusy()
    if LocalPlayer:GetAttribute("ChristmasSleighRider") ~= nil then
        return true
    end
    return os.clock() < (State.SleighBusyUntil or 0)
end

local function IsIndoors()
    local char = LocalPlayer.Character
    local okLp, resLp = pcall(CollectionService.HasTag, CollectionService, LocalPlayer, CONST.INDOORS_TAG)
    if okLp and resLp == true then
        return true
    end
    if char then
        local okCh, resCh = pcall(CollectionService.HasTag, CollectionService, char, CONST.INDOORS_TAG)
        if okCh and resCh == true then
            return true
        end
        local hrp = char:FindFirstChild("HumanoidRootPart")
        local map = workspace:FindFirstChild("Map")
        if hrp and hrp:IsA("BasePart") and hrp.Position.Y < -4500 and map and map:FindFirstChild("ChristmasChimneyRooms") then
            return true
        end
    end
    return false
end

local function IsSceneCutsceneLocked(char, hrp)
    if os.clock() < (State.ChimneyTransitionUntil or 0) then
        return true
    end
    if hrp and hrp.Anchored then
        return true
    end
    if char then
        local dm = char:GetAttribute("DisableMovement")
        if dm ~= nil and dm ~= false and dm ~= 0 then
            return true
        end
    end
    return false
end

local function IsKrampusOpen()
    return workspace:GetAttribute("ChristmasKrampusFight") == "Open"
end

local function CancelMove()
    if Polar and Polar.Teleport and type(Polar.Teleport.Cancel) == "function" then
        pcall(Polar.Teleport.Cancel, Polar.Teleport)
    end
end

local function MoveToCF(targetCF, opts)
    if not targetCF then return false end
    if IsIndoors() and not (opts and opts.allowIndoors) then
        CancelMove()
        return false
    end
    local _, hrp = GetCharParts()
    if not hrp then return false end
    if typeof(targetCF) == "Vector3" then
        targetCF = CFrame.new(targetCF)
    end
    local stopDist = (opts and opts.stopDistance) or 6
    if (hrp.Position - targetCF.Position).Magnitude <= stopDist then
        return true
    end
    if Polar and Polar.Teleport and type(Polar.Teleport.To) == "function" then
        local tpOpts = {
            stopDistance = stopDist,
            speed = opts and opts.speed,
        }
        pcall(Polar.Teleport.To, Polar.Teleport, targetCF, tpOpts)
        return true
    end
    hrp.CFrame = targetCF
    return true
end

local function EnsureCombatHover(hrp)
    if Polar and Polar.Combat and type(Polar.Combat.AcquireHover) == "function" then
        pcall(Polar.Combat.AcquireHover, Polar.Combat, hrp, { owner = "events", preventFallState = true })
    end
end

local function ReleaseCombatHover()
    if Polar and Polar.Combat and type(Polar.Combat.ReleaseHover) == "function" then
        pcall(Polar.Combat.ReleaseHover, Polar.Combat, "events")
    end
end

local function PrepareCharacterForSleigh()
    CancelMove()
    ReleaseCombatHover()
    local char, hrp, hum = GetCharParts()
    if not char or not hrp or not hum then return end
    local legacyBv = hrp:FindFirstChild("Polar_PlayerHover")
    if legacyBv then pcall(legacyBv.Destroy, legacyBv) end
    local corePlat = workspace:FindFirstChild("PolarFarmPlat")
    if corePlat then pcall(corePlat.Destroy, corePlat) end

    if hum.Sit then
        hum.Sit = false
        local okTag, seated = pcall(CollectionService.HasTag, CollectionService, char, "ServerSeated")
        if okTag and seated then
            local seatRemote = GetNetRemote("ServerSeat", false)
            if seatRemote and seatRemote:IsA("RemoteEvent") then
                pcall(seatRemote.FireServer, seatRemote, "Stand", nil)
            end
        end
        task.wait(0.15)
    end
    if hrp.Parent then
        hrp.AssemblyLinearVelocity = Vector3.zero
        hrp.AssemblyAngularVelocity = Vector3.zero
    end
end

-- ==============================================================================
-- 4. RESOLUCION DE LANDMARKS E INSTANCIAS DE NAVIDAD 2026
-- ==============================================================================
local function GetPresentPadCF()
    local pad = workspace:FindFirstChild("PresentPad")
    if pad then
        local pos = pad:IsA("BasePart") and pad.Position or pad:GetPivot().Position
        return CFrame.new(pos + Vector3.new(0, 4, 0))
    end
    local map = workspace:FindFirstChild("Map")
    local cc = map and map:FindFirstChild(CONST.ISLAND_MODEL)
    if cc then
        return cc:GetPivot() * CFrame.new(0, 6, 0)
    end
    return CFrame.new(CONST.PRESENT_PAD_FALLBACK + Vector3.new(0, 4, 0))
end

local function FindLiveNPC(npcName)
    local npcs = workspace:FindFirstChild("NPCs")
    if npcs then
        local found = npcs:FindFirstChild(npcName)
        if found then return found end
    end
    return nil
end

local function GetGachaCF()
    local live = FindLiveNPC(CONST.GACHA_NPC)
    if live then
        return CFrame.new(live:GetPivot().Position + Vector3.new(0, 2, 5))
    end
    local rsNpcs = ReplicatedStorage:FindFirstChild("NPCs")
    local template = rsNpcs and rsNpcs:FindFirstChild(CONST.GACHA_NPC)
    if template then
        return CFrame.new(template:GetPivot().Position + Vector3.new(0, 2, 5))
    end
    local pId = game.PlaceId
    if pId == 7449423635 or pId == 100117331123089 or pId == 100117331123088 then
        return CFrame.new(CONST.GACHA_LOCATIONS.Sea3 + Vector3.new(0, 2, 5))
    elseif pId == 4442272183 or pId == 79091703265657 then
        return CFrame.new(CONST.GACHA_LOCATIONS.Sea2 + Vector3.new(0, 2, 5))
    end
    return CFrame.new(CONST.GACHA_LOCATIONS.Sea1 + Vector3.new(0, 2, 5))
end

local function GetNPCOrFallbackCF(npcName, fallbackCF)
    local npc = FindLiveNPC(npcName)
    if npc then
        local root = npc:FindFirstChild("HumanoidRootPart") or npc:FindFirstChildWhichIsA("BasePart") or npc
        local pos = root:IsA("BasePart") and root.Position or root:GetPivot().Position
        return CFrame.new(pos + Vector3.new(0, 2, 4))
    end
    if getgenv().PolarNPCCache and getgenv().PolarNPCCache[npcName] then
        return getgenv().PolarNPCCache[npcName] * CFrame.new(0, 2, 4)
    end
    return fallbackCF
end

local function GetKrampusGateCF()
    local map = workspace:FindFirstChild("Map")
    local cc = map and map:FindFirstChild(CONST.ISLAND_MODEL)
    if cc then
        local ok, cf = pcall(function()
            return cc:GetPivot() * CONST.KRAMPUS_GATE_REF:ToObjectSpace(CONST.KRAMPUS_GATE_AT)
        end)
        if ok and typeof(cf) == "CFrame" then
            return cf
        end
    end
    return CONST.KRAMPUS_GATE_AT
end

local function GetTreeElfCF()
    local npc = FindLiveNPC("Tree Elf")
    if npc then
        return npc:GetPivot() * CFrame.new(0, 2, 5)
    end
    local map = workspace:FindFirstChild("Map")
    local cc = map and map:FindFirstChild(CONST.ISLAND_MODEL)
    if cc then
        local ok, cf = pcall(function()
            return cc:GetPivot() * CONST.KRAMPUS_GATE_REF:ToObjectSpace(CONST.TREE_ELF_CF)
        end)
        if ok and typeof(cf) == "CFrame" then
            return cf * CFrame.new(0, 2, 5)
        end
    end
    return CONST.TREE_ELF_CF * CFrame.new(0, 2, 5)
end

local function GetKrampusArenaInfo()
    local map = workspace:FindFirstChild("Map")
    local arena = map and map:FindFirstChild(CONST.ARENA_NAME)
    if not arena then return nil, nil end
    local center = arena:GetAttribute("KrampusArenaCenter")
    if typeof(center) ~= "Vector3" then
        center = arena:GetPivot().Position
    end
    return arena, center
end

local function IsInKrampusArena(pos)
    local arena, center = GetKrampusArenaInfo()
    if not arena or not center or not pos then return false, nil, nil end
    local delta = pos - center
    local inside = (-CONST.ARENA_DEPTH < delta.Y)
        and (delta.Y < CONST.ARENA_HEIGHT)
        and (Vector2.new(delta.X, delta.Z).Magnitude <= CONST.ARENA_RADIUS)
    return inside, arena, center
end

-- ==============================================================================
-- 5. TELEPORT OFICIAL (TRINEO DE SANTA / BRUJULA) + DESTINOS
-- ==============================================================================
local EventsAPI = {}

function EventsAPI.CallOfficialSleigh(waitForArrival)
    local now = os.clock()
    if IsIndoors() then
        Notify("Eventos", "Sal de la casa antes de llamar el trineo.", 3)
        return false
    end

    if IsAtNorthPole() then
        if not waitForArrival then
            Notify("Eventos", "Ya estas en North Pole. Moviendo a PresentPad...", 3)
            MoveToCF(GetPresentPadCF(), { stopDistance = 8 })
        end
        return true
    end

    if IsSleighBusy() then
        if waitForArrival then
            local deadline = os.clock() + 14
            while os.clock() < deadline and IsAlive() do
                if IsAtNorthPole() then
                    task.wait(0.4)
                    return true
                end
                task.wait(0.25)
            end
            return IsAtNorthPole()
        end
        return true
    end

    PrepareCharacterForSleigh()
    local sleighRemote = GetRemote(CONST.SLEIGH_REMOTE)
    if sleighRemote and sleighRemote:IsA("RemoteEvent") then
        if now - State.LastSleighCall < 2.5 then
            return false
        end
        State.LastSleighCall = now
        State.SleighBusyUntil = now + 10

        local char = LocalPlayer.Character
        if char then
            pcall(function() char:SetAttribute("CastLock", (char:GetAttribute("CastLock") or 0) + 1) end)
            task.delay(0.5, function()
                if char and char.Parent then
                    local cur = tonumber(char:GetAttribute("CastLock")) or 0
                    char:SetAttribute("CastLock", cur > 1 and (cur - 1) or nil)
                end
            end)
        end

        SetStatus("Llamando Trineo Oficial...")
        pcall(function() sleighRemote:FireServer("Call") end)
        Notify("Eventos", "Trineo Oficial de Santa activado rumbo a North Pole.", 4)

        if waitForArrival then
            local deadline = os.clock() + 15
            while os.clock() < deadline and IsAlive() do
                if IsAtNorthPole() then
                    State.SleighBusyUntil = 0
                    task.wait(0.4)
                    return true
                end
                task.wait(0.25)
            end
            State.SleighBusyUntil = 0
            return IsAtNorthPole()
        end
        return true
    end

    Notify("Eventos", "Usando fallback TeleportToSpawn -> Christmas...", 3)
    InvokeCommF("TeleportToSpawn", "Christmas")
    return IsAtNorthPole()
end

function EventsAPI.TeleportToGacha()
    if IsIndoors() then
        Notify("Festive Gacha", "Sal de la casa antes de viajar al Gacha.", 3)
        return false
    end
    local _, hrp = GetCharParts()
    if not hrp then return false end
    local targetCF = GetGachaCF()
    if (hrp.Position - targetCF.Position).Magnitude <= 14 then
        return true
    end
    ReleaseCombatHover()
    SetStatus("Viajando al Blox Fruit Gacha...")
    MoveToCF(targetCF, { stopDistance = 7 })
    return true
end

function EventsAPI.TeleportDestination(destName)
    destName = destName or Config.SelectedDestination
    local _, hrp = GetCharParts()
    if not hrp then
        Notify("Eventos", "Personaje no disponible.", 3)
        return false
    end

    if destName == "Caja de Regalo Cercana" then
        local boxes = workspace:FindFirstChild(CONST.GIFT_FOLDER)
        local bestBox, bestDist = nil, math.huge
        if boxes then
            for _, model in ipairs(boxes:GetChildren()) do
                if model:IsA("Model") and model:GetAttribute("GiftBoxState") ~= "Broken" then
                    local d = (model:GetPivot().Position - hrp.Position).Magnitude
                    if d < bestDist then
                        bestDist = d
                        bestBox = model
                    end
                end
            end
        end
        if not bestBox then
            Notify("Eventos", "No hay cajas de regalo activas ahora.", 3)
            return false
        end
        Notify("Eventos", string.format("Yendo a Caja de Regalo (%.0f st)...", bestDist), 3)
        return MoveToCF(bestBox:GetPivot() * CFrame.new(0, 4, 4), { stopDistance = 6 })
    end

    if destName == "Chimenea Abierta Cercana" then
        local bestMouth, bestDist = nil, math.huge
        for _, m in ipairs(CollectionService:GetTagged(CONST.CHIMNEY_TAG)) do
            if m:IsA("BasePart") and m:IsDescendantOf(workspace) and m:GetAttribute("Open") == true then
                local d = (m.Position - hrp.Position).Magnitude
                if d < bestDist then
                    bestDist = d
                    bestMouth = m
                end
            end
        end
        if not bestMouth and not IsAtNorthPole() then
            Notify("Eventos", "Viajando primero a North Pole para cargar chimeneas...", 3)
            EventsAPI.CallOfficialSleigh(true)
            for _, m in ipairs(CollectionService:GetTagged(CONST.CHIMNEY_TAG)) do
                if m:IsA("BasePart") and m:IsDescendantOf(workspace) and m:GetAttribute("Open") == true then
                    local d = (m.Position - hrp.Position).Magnitude
                    if d < bestDist then
                        bestDist = d
                        bestMouth = m
                    end
                end
            end
        end
        if not bestMouth then
            Notify("Eventos", "No hay chimeneas abiertas cargadas cerca.", 3)
            return false
        end
        Notify("Eventos", string.format("Yendo a chimenea abierta (%.0f st)...", bestDist), 3)
        return MoveToCF(bestMouth.CFrame * CFrame.new(0, 8, 0), { stopDistance = 5 })
    end

    if not IsAtNorthPole() then
        local okSleigh = EventsAPI.CallOfficialSleigh(true)
        if not okSleigh then
            Notify("Eventos", "No se pudo completar el viaje en Trineo aun.", 3)
            return false
        end
        task.wait(0.4)
    end

    if destName == "PresentPad (Regalo Gigante)" then
        return MoveToCF(GetPresentPadCF(), { stopDistance = 6 })
    elseif destName == "Santa Claus" then
        return MoveToCF(GetNPCOrFallbackCF("Santa Claus", CONST.SANTA_CF), { stopDistance = 6 })
    elseif destName == "Tree Elf (Krampus)" then
        return MoveToCF(GetTreeElfCF(), { stopDistance = 6 })
    elseif destName == "Portal Krampus Gate" then
        return MoveToCF(GetKrampusGateCF(), { stopDistance = 5 })
    elseif destName == "Magic Elf (Shop 1)" then
        return MoveToCF(GetNPCOrFallbackCF("Magic Elf", CONST.MAGIC_ELF_CF), { stopDistance = 6 })
    elseif destName == "Greedy Elf (Shop 2)" then
        return MoveToCF(GetNPCOrFallbackCF("Greedy Elf", CONST.GREEDY_ELF_CF), { stopDistance = 6 })
    elseif destName == "Santa Claws (Shop 3)" then
        return MoveToCF(GetNPCOrFallbackCF("Santa Claws", CONST.SANTA_CLAWS_CF), { stopDistance = 6 })
    end
    return false
end

-- ==============================================================================
-- 6. RECONOCIMIENTO DE ESTADO / RADAR EN TIEMPO REAL
-- ==============================================================================
local function RebuildShopCatalog()
    local flat = {}
    if type(State.Catalog) == "table" then
        local tierNames = { [1] = "Magic Elf", [2] = "Greedy Elf", [3] = "Santa Claws", [4] = "Cousin" }
        local keys = {}
        for k in pairs(State.Catalog) do
            table.insert(keys, k)
        end
        table.sort(keys, function(a, b) return (tonumber(a) or 99) < (tonumber(b) or 99) end)

        for _, tierKey in ipairs(keys) do
            local tierTbl = State.Catalog[tierKey]
            if type(tierTbl) == "table" then
                local itemKeys = {}
                for ik in pairs(tierTbl) do table.insert(itemKeys, ik) end
                table.sort(itemKeys, function(a, b) return (tonumber(a) or 99) < (tonumber(b) or 99) end)
                for _, itemKey in ipairs(itemKeys) do
                    local entry = tierTbl[itemKey]
                    if type(entry) == "table" and entry[1] then
                        local price = tonumber(entry[2]) or 0
                        local label = string.format("[%s] %s (%d Candies)", tierNames[tierKey] or ("Tier " .. tostring(tierKey)), tostring(entry[1]), price)
                        table.insert(flat, {
                            Label = label,
                            Tier = tierKey,
                            Index = itemKey,
                            Name = tostring(entry[1]),
                            Price = price,
                        })
                    end
                end
            end
        end
    end
    State.ShopFlat = flat
    if UI.DropShop and type(UI.DropShop.Refresh) == "function" then
        local labels = {}
        for _, it in ipairs(flat) do table.insert(labels, it.Label) end
        if #labels == 0 then labels = { "Sin catalogo disponible" } end
        local def = Config.SelectedShopEntry or labels[1]
        if not table.find(labels, def) then def = labels[1] end
        Config.SelectedShopEntry = def
        pcall(UI.DropShop.Refresh, UI.DropShop, labels, def)
    end
end

local function PollRemoteState(force)
    local now = os.clock()
    if not force and (now - State.LastRemotePoll) < 4.5 then
        return
    end
    State.LastRemotePoll = now

    task.spawn(function()
        if not IsAlive() then return end

        local candies, catalog = InvokeCommF("Candies", "Check")
        if type(candies) == "number" then
            State.Candies = candies
            if type(catalog) == "table" then
                local prevCount = #State.ShopFlat
                State.Catalog = catalog
                RebuildShopCatalog()
                if prevCount == 0 and #State.ShopFlat > 0 and UI.ParaShop then
                    UI.ParaShop:Set(string.format("Candies actuales: %d | Articulos: %d", State.Candies, #State.ShopFlat))
                end
            end
        end

        local santaRemote = GetRemote(CONST.SANTA_REMOTE)
        if santaRemote and santaRemote:IsA("RemoteFunction") then
            local ok, res = pcall(santaRemote.InvokeServer, santaRemote, "Status")
            if ok and type(res) == "table" then
                State.SantaStatus = res
            end
        end

        local elfRemote = GetRemote(CONST.TREE_ELF_REMOTE)
        if elfRemote and elfRemote:IsA("RemoteFunction") then
            local ok, res = pcall(elfRemote.InvokeServer, elfRemote, "Status")
            if ok and type(res) == "table" then
                State.ElfStatus = res
            end
        end
    end)
end

local function CountGiftBoxesAndThieves()
    local idleBoxes, openMouths, thieves = 0, 0, 0
    local nearestBoxDist = math.huge
    local _, hrp = GetCharParts()
    local myPos = hrp and hrp.Position
    local boxes = workspace:FindFirstChild(CONST.GIFT_FOLDER)
    if boxes then
        for _, m in ipairs(boxes:GetChildren()) do
            if m:IsA("Model") and m:GetAttribute("GiftBoxState") ~= "Broken" then
                idleBoxes = idleBoxes + 1
                if myPos then
                    local okP, pos = pcall(function() return m:GetPivot().Position end)
                    if okP and typeof(pos) == "Vector3" then
                        local d = (pos - myPos).Magnitude
                        if d < nearestBoxDist then nearestBoxDist = d end
                    end
                end
            end
        end
    end
    for _, mob in ipairs(CollectionService:GetTagged(CONST.GIFT_MOB_TAG)) do
        if mob:IsDescendantOf(workspace) then
            local hum = mob:FindFirstChildOfClass("Humanoid")
            if hum and hum.Health > 0 then
                thieves = thieves + 1
            end
        end
    end
    for _, mouth in ipairs(CollectionService:GetTagged(CONST.CHIMNEY_TAG)) do
        if mouth:IsA("BasePart") and mouth:IsDescendantOf(workspace) and mouth:GetAttribute("Open") == true then
            openMouths = openMouths + 1
        end
    end
    return idleBoxes, thieves, openMouths, (nearestBoxDist < math.huge and nearestBoxDist or nil)
end

local function UpdateRadarUI()
    local now = GetServerNow()
    local activeEvent = workspace:GetAttribute("ChristmasEventActive") == true
    local curLoc = LocalPlayer:GetAttribute("CurrentLocation") or (IsAtNorthPole() and "North Pole" or "Desconocido")
    local presentsAt = tonumber(workspace:GetAttribute("ChristmasPresentsAt"))
    local presentLine = "--"
    if presentsAt then
        local rem = presentsAt - now
        if rem > 0 then
            presentLine = FormatDuration(rem)
        elseif rem > -12 then
            presentLine = "CAYENDO AHORA!"
        else
            presentLine = "Finalizado / Esperando siguiente"
        end
    end

    local krampusAttr = tostring(workspace:GetAttribute("ChristmasKrampusFight") or "Cerrado")
    local arena, _ = GetKrampusArenaInfo()
    local arenaState = arena and tostring(arena:GetAttribute("KrampusArenaState") or "Activa") or "Sin Arena"

    if UI.ParaStatus then
        UI.ParaStatus:Set(string.format(
            "Evento: %s | Zona: %s | Estado: %s\nRegalo Gigante (PresentPad): %s\nKrampus Portal: %s | Arena: %s",
            activeEvent and "ACTIVO" or "INACTIVO",
            tostring(curLoc),
            State.ActiveActivity,
            presentLine,
            krampusAttr,
            arenaState
        ))
    end

    local stockingsOwned, ornamentsOwned = 0, 0
    if type(State.ElfStatus) == "table" and type(State.ElfStatus.Items) == "table" then
        for _, it in ipairs(State.ElfStatus.Items) do
            if it.Item == "Christmas Stocking" then stockingsOwned = tonumber(it.Have) or 0 end
            if it.Item == "Christmas Ornament" then ornamentsOwned = tonumber(it.Have) or 0 end
        end
    elseif type(State.SantaStatus) == "table" and State.SantaStatus.Owned then
        stockingsOwned = tonumber(State.SantaStatus.Owned) or 0
    end

    local delivText = "--"
    if type(State.SantaStatus) == "table" then
        local resetRem = type(State.SantaStatus.Reset) == "number" and math.max(0, math.ceil((State.SantaStatus.Reset - now) / 60)) or 0
        delivText = string.format("%d/%d (reset ~%dm%s)",
            tonumber(State.SantaStatus.Left) or 0,
            tonumber(State.SantaStatus.Limit) or 8,
            resetRem,
            State.SantaStatus.Round and "" or " | Ronda Cerrada"
        )
    end

    local boxesCnt, thievesCnt, mouthsCnt, nearestBoxDist = CountGiftBoxesAndThieves()

    if UI.ParaProgress then
        UI.ParaProgress:Set(string.format(
            "Candies: %s | Stockings: %d/10 | Ornaments: %d/30\nEntregas Santa: %s\nCajas: %d | Ladrones: %d | Chimeneas Abiertas: %d",
            State.Candies ~= nil and tostring(State.Candies) or "--",
            stockingsOwned,
            ornamentsOwned,
            delivText,
            boxesCnt,
            thievesCnt,
            mouthsCnt
        ))
    end

    if UI.ParaESP then
        local modeText = "Apagado"
        if Config.ESPEnabled and Config.ESPBoxes then
            modeText = "Todo + Cajas"
        elseif Config.ESPEnabled then
            modeText = "Mapa Completo"
        elseif Config.ESPBoxes then
            modeText = "Solo Cajas"
        end
        local minText = nearestBoxDist and (tostring(math.floor(nearestBoxDist)) .. "m") or "--"
        local dropsCnt = (State.ESPStats and State.ESPStats.spills) or 0
        local shownCnt = (State.ESPStats and State.ESPStats.shown) or 0
        UI.ParaESP:Set(string.format(
            "Modo: %s | Marcadores visibles: %d\nCajas Mapa: %d (cercana: %s) | Chimeneas: %d | Ladrones: %d | Drops: %d",
            modeText,
            shownCnt,
            boxesCnt,
            minText,
            mouthsCnt,
            thievesCnt,
            dropsCnt
        ))
    end

    if UI.ParaShop then
        UI.ParaShop:Set(string.format("Candies actuales: %s | Articulos en catalogo: %d",
            State.Candies ~= nil and tostring(State.Candies) or "--",
            #State.ShopFlat))
    end
end

-- ==============================================================================
-- 7. RECOLECCION DE DROPS (HolidayRewardSpill / CandySpill)
-- ==============================================================================
local function FindUnclaimedSpills(maxDist)
    local _, hrp = GetCharParts()
    if not hrp then return {} end
    local found = {}
    local seenFolder = {}
    local clkNow = os.clock()

    local function scanTag(tagName)
        for _, folder in ipairs(CollectionService:GetTagged(tagName)) do
            if not seenFolder[folder] and folder:IsDescendantOf(workspace) then
                seenFolder[folder] = true
                local owner = folder:GetAttribute("SpillOwner")
                if owner == nil or owner == LocalPlayer.UserId then
                    local origin = folder:GetAttribute("SpillOrigin")
                    local started = tonumber(folder:GetAttribute("SpillStarted"))
                    for attrName, restPos in pairs(folder:GetAttributes()) do
                        if typeof(restPos) == "Vector3" then
                            local pieceId = nil
                            local isChest = false
                            if string.sub(attrName, 1, 6) == "Candy_" then
                                pieceId = tonumber(string.sub(attrName, 7))
                            elseif string.sub(attrName, 1, 6) == "Chest_" then
                                local _, idStr = string.match(string.sub(attrName, 7), "^(.+)_(%d+)$")
                                pieceId = tonumber(idStr)
                                isChest = true
                            end
                            if pieceId then
                                local key = folder.Name .. ":" .. tostring(pieceId)
                                local cd = State.ClaimCooldown[key]
                                if not cd or clkNow >= cd then
                                    local d = (restPos - hrp.Position).Magnitude
                                    if d <= (maxDist or 350) then
                                        local readyAt = 0
                                        if started and typeof(origin) == "Vector3" then
                                            local flatDist = Vector2.new(restPos.X - origin.X, restPos.Z - origin.Z).Magnitude
                                            readyAt = started + CONST.SPILL_FLIGHT.Base + flatDist * CONST.SPILL_FLIGHT.PerStud + 0.08
                                        end
                                        table.insert(found, {
                                            folder = folder,
                                            folderName = folder.Name,
                                            key = key,
                                            id = pieceId,
                                            pos = restPos,
                                            dist = d,
                                            readyAt = readyAt,
                                            isChest = isChest,
                                        })
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    scanTag(CONST.REWARD_SPILL_TAG)
    scanTag(CONST.CANDY_SPILL_TAG)
    table.sort(found, function(a, b) return a.dist < b.dist end)
    return found
end

local function ClaimSpillList(spills)
    local claimRemote = GetRemote(CONST.SPILL_CLAIM_REMOTE)
    if not claimRemote or not claimRemote:IsA("RemoteEvent") then return false end
    local _, hrp = GetCharParts()
    if not hrp then return false end

    local claimedAny = false
    for _, item in ipairs(spills) do
        if not IsAlive() then break end
        if item.folder and item.folder.Parent then
            local reach = item.isChest and CONST.SPILL_REACH.Chest or CONST.SPILL_REACH.Pickup
            local d = (item.pos - hrp.Position).Magnitude
            if d > reach then
                MoveToCF(CFrame.new(item.pos + Vector3.new(0, 2, 0)), { stopDistance = math.max(2, reach - 2) })
            end
            if item.readyAt > 0 then
                local waitFlight = item.readyAt - GetServerNow()
                if waitFlight > 0 and waitFlight <= 1.35 then
                    task.wait(waitFlight)
                elseif waitFlight > 1.35 then
                    State.ClaimCooldown[item.key] = os.clock() + 0.35
                    continue
                end
            end
            _, hrp = GetCharParts()
            if hrp and item.folder and item.folder.Parent then
                local flat = Vector3.new(item.pos.X - hrp.Position.X, 0, item.pos.Z - hrp.Position.Z).Magnitude
                local dy = math.abs(item.pos.Y - hrp.Position.Y)
                if flat <= reach + 2 and dy <= CONST.SPILL_REACH.Height then
                    State.ClaimCooldown[item.key] = os.clock() + 0.45
                    pcall(claimRemote.FireServer, claimRemote, CONST.SPILL_CLAIM_CMD, item.folderName, item.id)
                    claimedAny = true
                    task.wait(0.06)
                end
            end
        end
    end
    return claimedAny
end

-- ==============================================================================
-- 8. COMBATE NAVIDAD (VINCULADO A POLAR.COMBAT & REGISTERHIT)
-- ==============================================================================
local function FindBestHitPart(model)
    if Polar and Polar.Combat and type(Polar.Combat.GetValidHitPart) == "function" then
        local ok, part = pcall(Polar.Combat.GetValidHitPart, Polar.Combat, model, { allowAnyBasePart = true })
        if ok and part then return part end
    end
    return model:FindFirstChild("HumanoidRootPart")
        or model:FindFirstChild("UpperTorso")
        or model:FindFirstChild("Torso")
        or model:FindFirstChildWhichIsA("BasePart")
end

local function FightEnemyModel(model, opts)
    opts = opts or {}
    local _, hrp, hum = GetCharParts()
    if not hrp or not hum or not model or not model.Parent then return false end

    local eHum = model:FindFirstChildOfClass("Humanoid")
    local ePart = FindBestHitPart(model)
    if not eHum or eHum.Health <= 0 or not ePart then return false end

    if type(Polar.EquipTool) == "function" then
        pcall(Polar.EquipTool, "Melee")
    end

    EnsureCombatHover(hrp)
    local hoverH = opts.hoverHeight or (Polar.Combat and Polar.Combat.HoverHeight) or 14
    local desiredCF = ePart.CFrame * CFrame.new(0, hoverH, 0)

    if (hrp.Position - desiredCF.Position).Magnitude > 22 then
        MoveToCF(desiredCF, { stopDistance = 8, allowIndoors = opts.allowIndoors == true })
    elseif Polar and Polar.Combat and type(Polar.Combat.MaintainHover) == "function" then
        pcall(Polar.Combat.MaintainHover, Polar.Combat, ePart, hoverH, { owner = "events", preventFallState = true })
    else
        hrp.CFrame = desiredCF
    end

    if opts.useSkills == true and Polar and Polar.Combat and type(Polar.Combat.CastKey) == "function" then
        local now = os.clock()
        if now - (State.LastSkillAt or 0) >= 0.95 then
            State.LastSkillAt = now
            local keys = { "Z", "X", "C" }
            State.SkillCycle = (State.SkillCycle % #keys) + 1
            local key = keys[State.SkillCycle]
            task.spawn(function()
                pcall(Polar.Combat.CastKey, Polar.Combat, key, 0.22, ePart, { owner = "events" })
            end)
        end
    end

    if Polar and Polar.Combat and type(Polar.Combat.ExecuteAttack) == "function" then
        pcall(Polar.Combat.ExecuteAttack, Polar.Combat, model, ePart, {
            owner = "events",
            hoverHeight = hoverH,
            allowAnyBasePart = true,
        })
        return true
    end

    local hitRemote = GetNetRemote("RegisterHit", false)
    local atkRemote = GetNetRemote("RegisterAttack", false)
    if atkRemote then pcall(atkRemote.FireServer, atkRemote, 0) end
    if hitRemote then pcall(hitRemote.FireServer, hitRemote, ePart, {}) end
    return true
end

local function FindGiftBoxHitPart(boxModel)
    for _, d in ipairs(boxModel:GetDescendants()) do
        if d:IsA("BasePart") then
            local ok, tagged = pcall(CollectionService.HasTag, CollectionService, d, CONST.M1_HIT_TAG)
            if ok and tagged then
                return d
            end
        end
    end
    return boxModel:FindFirstChild("BoxBody") or boxModel:FindFirstChild("BoxLid") or boxModel:FindFirstChildWhichIsA("BasePart")
end

local function HitGiftBox(boxModel)
    local char, hrp = GetCharParts()
    if not char or not hrp or not boxModel or not boxModel.Parent then return false end
    local boxPos = boxModel:GetPivot().Position
    if (hrp.Position - boxPos).Magnitude > 12 then
        MoveToCF(CFrame.new(boxPos + Vector3.new(0, 3.5, 3)), { stopDistance = 6 })
    end
    char, hrp = GetCharParts()
    if not char or not hrp or (hrp.Position - boxPos).Magnitude > 16 then
        return false
    end

    if type(Polar.EquipTool) == "function" then
        pcall(Polar.EquipTool, "Melee")
    end

    local hitPart = FindGiftBoxHitPart(boxModel)
    local regHit = GetNetRemote("RegisterHit", false)
    local regAtk = GetNetRemote("RegisterAttack", false)
    if hitPart and regHit then
        -- Orden oficial CombatUtil: primero RegisterAttack para abrir ventana M1 y luego RegisterHit(part)
        if regAtk then pcall(regAtk.FireServer, regAtk, 0) end
        pcall(regHit.FireServer, regHit, hitPart)
    end

    local now = os.clock()
    if now - State.LastBoxHit >= 0.45 then
        State.LastBoxHit = now
        local tool = char:FindFirstChildOfClass("Tool")
        if tool then
            pcall(tool.Activate, tool)
        end
    end

    -- Registrar si la caja se rompio para esperar el spawn del ladron (MOB_WINDUP = 0.7s)
    if boxModel:GetAttribute("GiftBoxState") == "Broken" or (tonumber(boxModel:GetAttribute("GiftBoxHits")) or 0) >= 2 then
        State.LastBrokenBoxPos = boxPos
        State.LastBrokenBoxAt = now
        State.LastBrokenHadMob = (boxModel:GetAttribute("GiftBoxMob") == true)
    end
    return true
end

-- ==============================================================================
-- 9. CHIMENEAS E INDOORS (SOLVER COMPLETO PARA LAS 41 VARIANTES DE HOUSEFX)
-- ==============================================================================
local function FindBestOpenChimney(maxDist)
    local _, hrp = GetCharParts()
    if not hrp then return nil, math.huge end
    local now = GetServerNow()

    -- Podar entradas viejas / removidas
    for mouthPart, cdUntil in pairs(State.CooldownChimneys) do
        if not mouthPart or not mouthPart.Parent or now >= cdUntil then
            State.CooldownChimneys[mouthPart] = nil
        end
    end

    local best, bestDist = nil, maxDist or math.huge
    for _, mouth in ipairs(CollectionService:GetTagged(CONST.CHIMNEY_TAG)) do
        if mouth:IsA("BasePart") and mouth:IsDescendantOf(workspace) and mouth:GetAttribute("Open") == true then
            local cdUntil = State.CooldownChimneys[mouth]
            if not cdUntil or now >= cdUntil then
                local d = (mouth.Position - hrp.Position).Magnitude
                if d < bestDist then
                    bestDist = d
                    best = mouth
                end
            end
        end
    end
    return best, bestDist
end

local function IsCharacterTransformed(char)
    if not char then return false end
    local ok, isT = pcall(function()
        local b = require(ReplicatedStorage.Util.BonusMomentInteraction)
        return b and type(b.isTransformed) == "function" and b.isTransformed(char)
    end)
    return ok and isT == true
end

local function FireButtonCleanly(btn)
    if not btn or not btn:IsA("GuiButton") then return false end
    if firesignal then
        local fired = false
        if getconnections then
            local ok1, c1 = pcall(getconnections, btn.Activated)
            if ok1 and type(c1) == "table" and #c1 > 0 then
                pcall(firesignal, btn.Activated)
                fired = true
            end
            local ok2, c2 = pcall(getconnections, btn.MouseButton1Click)
            if not fired and ok2 and type(c2) == "table" and #c2 > 0 then
                pcall(firesignal, btn.MouseButton1Click)
                fired = true
            end
            if fired then return true end
        end
        pcall(firesignal, btn.Activated)
        pcall(firesignal, btn.MouseButton1Click)
        return true
    end
    return false
end

local function AdvanceIndoorsDialogue()
    local now = os.clock()
    if now - State.LastDlgClick < 0.28 then return false end

    local pg = LocalPlayer:FindFirstChildOfClass("PlayerGui")
    if pg then
        -- 1. UI React oficial (DialogueGui): Activated en Option* y PageButton
        local dGui = pg:FindFirstChild("DialogueGui")
        if dGui and dGui.Enabled then
            local optList = dGui:FindFirstChild("OptionsList", true)
            if optList then
                for _, d in ipairs(optList:GetDescendants()) do
                    if d:IsA("GuiButton") and d.Visible and d.Active then
                        local lbl = d:FindFirstChildWhichIsA("TextLabel")
                        local txt = string.lower((d:IsA("TextButton") and d.Text or "") .. " " .. (lbl and lbl.Text or "") .. " " .. (d.Parent and d.Parent.Name or ""))
                        if not string.find(txt, "cancel") and not string.find(txt, "nevermind") and not string.find(txt, "close") then
                            State.LastDlgClick = now
                            if FireButtonCleanly(d) then return true end
                        end
                    end
                end
            end

            local win = dGui:FindFirstChild("DialogueWindow", true)
            if win then
                local pageBtn = win:FindFirstChild("PageButton", true)
                if pageBtn and pageBtn:IsA("GuiButton") and pageBtn.Visible then
                    State.LastDlgClick = now
                    if FireButtonCleanly(pageBtn) then return true end
                end
                for _, d in ipairs(win:GetDescendants()) do
                    if d:IsA("GuiButton") and d.Visible then
                        State.LastDlgClick = now
                        if FireButtonCleanly(d) then return true end
                    end
                end
            end
        end

        -- 2. Legacy Dialogue (Main.Dialogue)
        local main = pg:FindFirstChild("Main")
        local legacyDlg = main and main:FindFirstChild("Dialogue")
        if legacyDlg and legacyDlg.Visible then
            local opt1 = legacyDlg:FindFirstChild("Option1") or legacyDlg:FindFirstChild("Next")
            if opt1 and opt1:IsA("GuiButton") and opt1.Visible then
                State.LastDlgClick = now
                if FireButtonCleanly(opt1) then return true end
            end
        end
    end

    -- 3. Failsafe si RoomHouse Reply/Say con token lleva > 2.4s pendiente
    local pend = State.PendingHouse
    if pend and (pend.cue == "Say" or pend.cue == "Reply") and type(pend.token) == "number" then
        if now - (pend.receivedAt or now) >= 2.4 then
            local remote = GetRemote(CONST.CHIMNEY_REMOTE)
            if remote and remote:IsA("RemoteEvent") then
                State.LastDlgClick = now
                State.PendingHouse = nil
                pcall(remote.FireServer, remote, "RoomHouse", pend.token, true)
                return true
            end
        end
    end

    return false
end

local function GetFootHeight(char, hum, hrp)
    local hip = (hum and hum.RigType ~= Enum.HumanoidRigType.R6) and (hum.HipHeight or 2) or 2
    local rootH = (hrp and hrp.Size.Y or 2) * 0.5
    return hip + rootH
end

local function ResolveRoomFloorPos(x, yHint, z, char, hum, hrp)
    local refY = yHint or -5980
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.RespectCanCollide = true
    params.IgnoreWater = true
    local filter = {}
    if char then table.insert(filter, char) end
    local fx = workspace:FindFirstChild("ChristmasRoomFx")
    if fx then table.insert(filter, fx) end
    local tr = workspace:FindFirstChild("ChristmasTalkRings")
    if tr then table.insert(filter, tr) end
    params.FilterDescendantsInstances = filter

    -- Iniciar el raycast cerca de yHint (+3.5 st, nunca +18 st) para no golpear techos, lamparas ni cornisas (Mantel/Ledge)
    local hit = workspace:Raycast(Vector3.new(x, refY + 3.5, z), Vector3.new(0, -16, 0), params)
    local baseY = (hit and hit.Position.Y <= refY + 2.5) and hit.Position.Y or refY
    return Vector3.new(x, baseY + GetFootHeight(char, hum, hrp) + 0.4, z)
end

local function ReadActiveRoomRings()
    local rings = {}
    local rrFloorById = {}
    local rr = GetChristmasScriptModule("RoomRings")
    if rr and debug and type(debug.getupvalues) == "function" then
        for _, fn in pairs(rr) do
            if type(fn) == "function" then
                local okU, uvs = pcall(debug.getupvalues, fn)
                if okU and type(uvs) == "table" then
                    for _, uv in pairs(uvs) do
                        if type(uv) == "table" then
                            for _, entry in pairs(uv) do
                                if type(entry) == "table" and entry.Id and entry.Center and entry.Radius then
                                    rrFloorById[entry.Id] = entry
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    local seenId = {}
    for id, info in pairs(State.ActiveRings) do
        if info and info.spotCF then
            seenId[id] = true
            local liveEntry = rrFloorById[id]
            table.insert(rings, {
                id = id,
                spotCF = info.spotCF,
                floorY = (liveEntry and liveEntry.Floor) or info.floorY or info.spotCF.Position.Y,
                radius = info.radius,
            })
        end
    end
    for id, entry in pairs(rrFloorById) do
        if not seenId[id] then
            table.insert(rings, {
                id = id,
                spotCF = CFrame.new(entry.Center),
                floorY = entry.Floor or entry.Center.Y,
                radius = entry.Radius,
            })
        end
    end
    return rings
end

local function FindClosestDescendantByName(root, name, maxDist, hrpPos)
    if not root or not hrpPos then return nil, math.huge end
    local best, bestDist = nil, maxDist or 140
    for _, d in ipairs(root:GetDescendants()) do
        if d.Name == name and (d:IsA("BasePart") or d:IsA("Model")) then
            local pos = d:IsA("BasePart") and d.Position or d:GetPivot().Position
            local dist = (pos - hrpPos).Magnitude
            if dist < bestDist then
                bestDist = dist
                best = d
            end
        end
    end
    return best, bestDist
end

local function FindIndoorEnemy(hrp)
    local enemies = workspace:FindFirstChild("Enemies")
    if not enemies or not hrp then return nil end
    local myPos = hrp.Position
    local best, bestDist = nil, 85
    for _, mob in ipairs(enemies:GetChildren()) do
        if mob:IsA("Model") and mob.Name ~= CONST.BOSS_NAME then
            local mHum = mob:FindFirstChildOfClass("Humanoid")
            local mPart = FindBestHitPart(mob)
            if mHum and mHum.Health > 0 and mPart then
                local mp = mPart.Position
                if math.abs(mp.X - myPos.X) <= 75 and math.abs(mp.Z - myPos.Z) <= 75 and math.abs(mp.Y - myPos.Y) <= 30 then
                    local d = (mp - myPos).Magnitude
                    if d < bestDist then
                        bestDist = d
                        best = mob
                    end
                end
            end
        end
    end
    return best
end

local function TriggerIndoorPromptOrClick(hrp)
    local now = os.clock()
    if now - (State.LastPromptAt or 0) < 0.35 then return false end

    local containers = {}
    local map = workspace:FindFirstChild("Map")
    local rooms = map and map:FindFirstChild("ChristmasChimneyRooms")
    if rooms then table.insert(containers, rooms) end
    local roomFx = workspace:FindFirstChild("ChristmasRoomFx")
    if roomFx then table.insert(containers, roomFx) end

    local bestObj, bestKind, bestPos, bestDist, bestMax = nil, nil, nil, 140, 10
    for _, root in ipairs(containers) do
        for _, inst in ipairs(root:GetDescendants()) do
            if inst:IsA("ProximityPrompt") and inst.Enabled then
                local p = inst.Parent
                local pos = p and (p:IsA("BasePart") and p.Position or (p:IsA("Model") and p:GetPivot().Position))
                if pos then
                    local d = (pos - hrp.Position).Magnitude
                    if d < bestDist then
                        bestDist, bestObj, bestKind, bestPos, bestMax = d, inst, "Prompt", pos, inst.MaxActivationDistance or 10
                    end
                end
            elseif inst:IsA("ClickDetector") and (inst.MaxActivationDistance or 0) > 0 then
                local p = inst.Parent
                local pos = p and (p:IsA("BasePart") and p.Position or (p:IsA("Model") and p:GetPivot().Position))
                if pos then
                    local d = (pos - hrp.Position).Magnitude
                    if d < bestDist then
                        bestDist, bestObj, bestKind, bestPos, bestMax = d, inst, "Click", pos, inst.MaxActivationDistance or 16
                    end
                end
            end
        end
    end

    if not bestObj or not bestPos then return false end

    local reach = math.max(3.5, math.min(bestMax * 0.65, 8))
    if bestDist > reach then
        local standPos = ResolveRoomFloorPos(bestPos.X, bestPos.Y, bestPos.Z + math.min(4, reach * 0.6), LocalPlayer.Character, LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Humanoid"), hrp)
        hrp.CFrame = CFrame.lookAt(standPos, bestPos)
        hrp.AssemblyLinearVelocity = Vector3.zero
        return true
    end

    State.LastPromptAt = now
    if bestKind == "Prompt" then
        local holdDur = bestObj.HoldDuration or 0
        if fireproximityprompt then
            pcall(fireproximityprompt, bestObj)
        end
        if holdDur > 0 and bestObj.Parent and bestObj.Enabled then
            pcall(function()
                bestObj:InputHoldBegin()
                task.wait(holdDur + 0.12)
                bestObj:InputHoldEnd()
            end)
        end
        return true
    elseif bestKind == "Click" and fireclickdetector then
        pcall(fireclickdetector, bestObj)
        return true
    end
    return false
end

local function ClickScreenWorldPos(worldPos)
    local cam = workspace.CurrentCamera
    if not cam or not worldPos then return false end
    local pt, onScreen = cam:WorldToViewportPoint(worldPos)
    if not onScreen then
        cam.CFrame = CFrame.lookAt(cam.CFrame.Position, worldPos)
        pt, onScreen = cam:WorldToViewportPoint(worldPos)
    end
    if not onScreen then return false end
    local x, y = math.floor(pt.X), math.floor(pt.Y)
    pcall(function()
        VirtualInputManager:SendMouseMoveEvent(x, y, game)
        task.wait(0.02)
        VirtualInputManager:SendMouseButtonEvent(x, y, 0, true, game, 1)
        task.wait(0.04)
        VirtualInputManager:SendMouseButtonEvent(x, y, 0, false, game, 1)
    end)
    return true
end

local function DetectCurrentHouseFallback(hrpPos)
    if State.CurrentHouse then return State.CurrentHouse end
    if workspace:FindFirstChild("ShafiDupes") then return "Shafi" end
    local map = workspace:FindFirstChild("Map")
    local rooms = map and map:FindFirstChild("ChristmasChimneyRooms")
    if rooms and hrpPos then
        if FindClosestDescendantByName(rooms, "RichManMing", 140, hrpPos) then return "RichMan" end
        if FindClosestDescendantByName(rooms, "InspectorButton", 140, hrpPos) then return "Inspector" end
        if FindClosestDescendantByName(rooms, "SnowGlobeCannon", 140, hrpPos) then return "SnowGlobe" end
    end
    return nil
end

local function SolveHouseSpecificMinigames(char, hrp, hum)
    local now = os.clock()
    local pend = State.PendingHouse
    local house = DetectCurrentHouseFallback(hrp.Position)

    -- 1. Shafi (Dupes): caminar sobre cada copia en workspace.ShafiDupes
    local shafiFolder = workspace:FindFirstChild("ShafiDupes")
    if shafiFolder then
        local closest, cDist = nil, math.huge
        for _, child in ipairs(shafiFolder:GetChildren()) do
            if child:IsA("Model") or child:IsA("BasePart") then
                local pos = child:IsA("BasePart") and child.Position or child:GetPivot().Position
                local d = (pos - hrp.Position).Magnitude
                if d < cDist then
                    cDist = d
                    closest = pos
                end
            end
        end
        if closest then
            SetStatus("Chimenea [Shafi]: tocando clones...")
            hrp.CFrame = CFrame.new(closest + Vector3.new(0, 2.2, 0))
            hrp.AssemblyLinearVelocity = Vector3.zero
            ClickScreenWorldPos(closest)
            return true
        end
    end

    -- 2. Decoy (Picker): seleccionar caja rastreada / valida
    if pend and pend.house == "Decoy" and pend.cue == "Pick" and type(pend.token) == "number" and not State.DecoyAttemptedTokens[pend.token] then
        local elapsed = now - (pend.receivedAt or now)
        if elapsed >= 0.45 then
            State.DecoyAttemptedTokens[pend.token] = true
            local models = (type(pend.args) == "table" and type(pend.args[1]) == "table") and pend.args[1] or State.DecoyLastModels or {}
            local chosenIdx = 1
            if State.DecoyTrackedModel and #models > 0 then
                for idx, m in ipairs(models) do
                    if m == State.DecoyTrackedModel then
                        chosenIdx = idx
                        break
                    end
                end
            end
            chosenIdx = math.clamp(chosenIdx, 1, math.max(1, #models))
            -- Mapear a orden visual izquierda->derecha igual que Decoy.Picker.across
            local cam = workspace.CurrentCamera
            local order = {}
            for i, m in ipairs(models) do
                local pos = typeof(m) == "Instance" and m:IsA("Model") and m:GetBoundingBox().Position
                local sx = (cam and pos) and cam:WorldToScreenPoint(pos).X or i
                table.insert(order, { idx = i, x = sx })
            end
            table.sort(order, function(a, b) return a.x < b.x end)
            local visualSlot = 1
            for slot, entry in ipairs(order) do
                if entry.idx == chosenIdx then visualSlot = slot; break end
            end
            local kc = CONST.DECOY_KEYCODES[visualSlot]
            if kc then
                pcall(function()
                    VirtualInputManager:SendKeyEvent(true, kc, false, game)
                    task.wait(0.05)
                    VirtualInputManager:SendKeyEvent(false, kc, false, game)
                end)
            end
            -- Failsafe directo por token si el picker estuviera bloqueado por UI
            task.delay(2.2, function()
                if IsAlive() and IsIndoors() and State.PendingHouse and State.PendingHouse.token == pend.token then
                    local remote = GetRemote(CONST.CHIMNEY_REMOTE)
                    if remote and remote:IsA("RemoteEvent") then
                        State.PendingHouse = nil
                        pcall(remote.FireServer, remote, "RoomHouse", pend.token, chosenIdx)
                    end
                end
            end)
            return true
        end
    end

    -- 3. RichMan (Butler + RichManMing vase + Errand):
    -- Mientras Butler esta en Mode == "Guard", golpea RichManMing.MingVase (M1HitRegistry) para distraerlo;
    -- una vez en "Errand", entra directo al objetivo Ring/Near para obtener "Passed".
    if house == "RichMan" then
        local rm = GetChristmasScriptModule("HouseFx.RichMan")
        local rmMode = nil
        if rm and debug and type(debug.getupvalues) == "function" then
            for _, fn in pairs(rm) do
                if type(fn) == "function" then
                    local okU, uvs = pcall(debug.getupvalues, fn)
                    if okU and type(uvs) == "table" then
                        for _, uv in pairs(uvs) do
                            if type(uv) == "table" and type(uv.Show) == "table" and uv.Show.Mode then
                                rmMode = uv.Show.Mode
                                break
                            end
                        end
                    end
                end
                if rmMode then break end
            end
        end

        if rmMode == "Guard" then
            local map = workspace:FindFirstChild("Map")
            local rooms = map and map:FindFirstChild("ChristmasChimneyRooms")
            local ming = FindClosestDescendantByName(rooms, "RichManMing", 140, hrp.Position)
            local vase = ming and (ming:FindFirstChild("MingVase") or ming:FindFirstChildWhichIsA("BasePart"))
            if vase then
                SetStatus("Chimenea [RichMan]: golpeando jarron para distraer al Butler...")
                local vPos = vase.Position
                if (hrp.Position - vPos).Magnitude > 10 then
                    local standPos = ResolveRoomFloorPos(vPos.X, vPos.Y, vPos.Z + 4, char, hum, hrp)
                    hrp.CFrame = CFrame.lookAt(standPos, vPos)
                    hrp.AssemblyLinearVelocity = Vector3.zero
                    task.wait(0.15)
                end
                if type(Polar.EquipTool) == "function" then
                    pcall(Polar.EquipTool, "Melee")
                end
                local regAtk = GetNetRemote("RegisterAttack", false)
                local regHit = GetNetRemote("RegisterHit", false)
                if regAtk then pcall(regAtk.FireServer, regAtk, 0) end
                if regHit then pcall(regHit.FireServer, regHit, vase) end
                task.wait(0.35)
                return true
            end
        elseif (rmMode == "Errand" or (pend and pend.cue == "Errand")) and typeof(State.RichManOrigin) == "CFrame" then
            SetStatus("Chimenea [RichMan]: Butler distraido, cruzando al objetivo...")
            local rawGoal = (State.RichManOrigin * CFrame.new(0, 0, 34.95)).Position
            local safeGoal = ResolveRoomFloorPos(rawGoal.X, rawGoal.Y, rawGoal.Z, char, hum, hrp)
            hrp.CFrame = CFrame.new(safeGoal)
            hrp.AssemblyLinearVelocity = Vector3.zero
            -- Tambien disparar RoomRing si esta listo mientras pasa
            local rings = ReadActiveRoomRings()
            if #rings > 0 and os.clock() - (State.LastRingClick or 0) >= 0.45 then
                State.LastRingClick = os.clock()
                local remote = GetRemote(CONST.CHIMNEY_REMOTE)
                if remote and remote:IsA("RemoteEvent") then
                    pcall(remote.FireServer, remote, "RoomRing", rings[1].id)
                end
            end
            return true
        end
    end

    -- 4. Inspector (Course / Swing / Press): acercarse al boton resaltado y pulsarlo (sin tocar Color3.Outline)
    if house == "Inspector" then
        local sw = GetChristmasScriptModule("HouseFx.Inspector.Swing")
        local targetBtn, activeCourse = nil, nil
        if sw and debug and type(debug.getupvalues) == "function" then
            for _, fn in pairs(sw) do
                if type(fn) == "function" then
                    local okU, uvs = pcall(debug.getupvalues, fn)
                    if okU and type(uvs) == "table" then
                        for _, uv in pairs(uvs) do
                            if type(uv) == "table" then
                                if type(uv.Course) == "table" and typeof(uv.Course.Button) == "Instance" and not uv.Course.Pressed then
                                    activeCourse = uv.Course
                                    targetBtn = uv.Course.Button
                                    break
                                elseif not targetBtn and typeof(uv.Outline) == "Instance" and uv.Outline:IsA("Highlight") and typeof(uv.Outline.Adornee) == "Instance" then
                                    targetBtn = uv.Outline.Adornee
                                end
                            end
                        end
                    end
                end
                if activeCourse and targetBtn then break end
            end
        end
        if targetBtn and targetBtn:IsA("PVInstance") and activeCourse then
            SetStatus("Chimenea [Inspector]: presionando boton...")
            local bPos = targetBtn:IsA("BasePart") and targetBtn.Position or targetBtn:GetPivot().Position
            if (hrp.Position - bPos).Magnitude > 6 then
                local standPos = ResolveRoomFloorPos(bPos.X, bPos.Y - 1, bPos.Z + 2.5, char, hum, hrp)
                hrp.CFrame = CFrame.lookAt(standPos, bPos)
                hrp.AssemblyLinearVelocity = Vector3.zero
                task.wait(0.1)
            end
            ClickScreenWorldPos(bPos)
            if not activeCourse.Pressed and ((hrp.Position - bPos) * Vector3.new(1, 0, 1)).Magnitude <= (activeCourse.Tap or 12) then
                activeCourse.Pressed = true
            end
            return true
        end
    end

    -- 5. Nutcracker (Volley / Tap): colocarse junto a Nut y golpear cuando Open == true
    if house == "Nutcracker" then
        local nv = GetChristmasScriptModule("HouseFx.Nutcracker.Volley")
        local bout = nil
        if nv and debug and type(debug.getupvalues) == "function" then
            for _, fn in pairs(nv) do
                if type(fn) == "function" then
                    local okU, uvs = pcall(debug.getupvalues, fn)
                    if okU and type(uvs) == "table" then
                        for _, uv in pairs(uvs) do
                            if type(uv) == "table" and type(uv.Bout) == "table" and typeof(uv.Bout.Nut) == "Instance" then
                                bout = uv.Bout
                                break
                            end
                        end
                    end
                end
                if bout then break end
            end
        end
        if bout and bout.Nut and bout.Nut.Parent and not bout.Whacked then
            local nutPos = bout.Nut:GetPivot().Position
            SetStatus(bout.Open and "Chimenea [Nutcracker]: golpeando!" or "Chimenea [Nutcracker]: esperando apertura...")
            if (hrp.Position - nutPos).Magnitude > 5.5 then
                local standPos = ResolveRoomFloorPos(nutPos.X, nutPos.Y - 1, nutPos.Z + 3.5, char, hum, hrp)
                hrp.CFrame = CFrame.lookAt(standPos, nutPos)
                hrp.AssemblyLinearVelocity = Vector3.zero
            end
            if bout.Open then
                if nv.press then
                    pcall(nv.press, bout)
                end
                local tool = char:FindFirstChildOfClass("Tool")
                if tool then pcall(tool.Activate, tool) end
                ClickScreenWorldPos(nutPos)
            end
            return true
        end
    end

    -- 6. SnowGlobe (Cannon): abordar CannonSeat cuando aparezca la guia y disparar al cristal
    if house == "SnowGlobe" then
        local sg = GetChristmasScriptModule("HouseFx.SnowGlobe")
        local show = nil
        if sg and debug and type(debug.getupvalues) == "function" then
            for _, fn in pairs(sg) do
                if type(fn) == "function" then
                    local okU, uvs = pcall(debug.getupvalues, fn)
                    if okU and type(uvs) == "table" then
                        for _, uv in pairs(uvs) do
                            if type(uv) == "table" and type(uv.Show) == "table" and type(uv.Show.Deck) == "table" then
                                show = uv.Show
                                break
                            end
                        end
                    end
                end
                if show then break end
            end
        end
        local deck = show and show.Deck
        if deck and deck.Running then
            SetStatus("Chimenea [SnowGlobe]: disparando canon...")
            if not hum.Sit then
                local map = workspace:FindFirstChild("Map")
                local rooms = map and map:FindFirstChild("ChristmasChimneyRooms")
                local cannonSeat = FindClosestDescendantByName(rooms, "CannonSeat", 140, hrp.Position)
                local seat = FindClosestDescendantByName(rooms, "Seat", 140, hrp.Position)
                if cannonSeat and cannonSeat:IsA("BasePart") then
                    hrp.CFrame = cannonSeat.CFrame * CFrame.new(0, GetFootHeight(char, hum, hrp) * 0.5, 0)
                    hrp.AssemblyLinearVelocity = Vector3.zero
                    if firetouchinterest then pcall(firetouchinterest, hrp, cannonSeat, 0); task.wait(0.03); pcall(firetouchinterest, hrp, cannonSeat, 1) end
                elseif seat and seat:IsA("Seat") then
                    pcall(seat.Sit, seat, hum)
                end
                task.wait(0.15)
            end
            local glassMod = GetChristmasScriptModule("HouseFx.SnowGlobe.Glass")
            if glassMod and type(glassMod.spot) == "function" and deck.Glass then
                local spotPos = glassMod.spot(deck.Glass, (deck.Hits or 0) + 1)
                if typeof(spotPos) == "Vector3" then
                    ClickScreenWorldPos(spotPos)
                    -- ButtonR2 en SnowGlobe.Cannon ignora gameProcessedEvent incluso si hay UI encima
                    pcall(function()
                        VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.ButtonR2, false, game)
                        task.wait(0.04)
                        VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.ButtonR2, false, game)
                    end)
                    return true
                end
            end
        elseif show and show.Boarding and type(show.Boarding.Glows) == "table" and #show.Boarding.Glows > 0 then
            local map = workspace:FindFirstChild("Map")
            local rooms = map and map:FindFirstChild("ChristmasChimneyRooms")
            local cannonSeat = FindClosestDescendantByName(rooms, "CannonSeat", 140, hrp.Position)
            if cannonSeat and cannonSeat:IsA("BasePart") then
                SetStatus("Chimenea [SnowGlobe]: subiendo al canon...")
                local dist = (hrp.Position - cannonSeat.Position).Magnitude
                if dist > 6 then
                    local standPos = ResolveRoomFloorPos(cannonSeat.Position.X, cannonSeat.Position.Y, cannonSeat.Position.Z, char, hum, hrp)
                    hrp.CFrame = CFrame.new(standPos)
                    hrp.AssemblyLinearVelocity = Vector3.zero
                end
                if firetouchinterest then pcall(firetouchinterest, hrp, cannonSeat, 0); task.wait(0.03); pcall(firetouchinterest, hrp, cannonSeat, 1) end
                return true
            end
        end
    end

    -- 7. SnowballFight: mantener movimiento suave para esquivar bolas (Hits == 0)
    if house == "SnowballFight" and now < (State.SnowballFightUntil or 0) then
        if now - (State.LastSnowballMoveAt or 0) >= 0.45 then
            State.LastSnowballMoveAt = now
            SetStatus("Chimenea [SnowballFight]: esquivando...")
            local dir = (math.floor(now * 2) % 2 == 0) and 8 or -8
            hum:MoveTo(hrp.Position + Vector3.new(dir, 0, 2))
        end
        return true
    end

    return false
end

local function AdvanceIndoorsScene()
    local char, hrp, hum = GetCharParts()
    if not char or not hrp or not hum then return end

    -- A. Avanzar siempre dialogos React/Legacy (Say y Reply funcionan incluso con DisableMovement)
    AdvanceIndoorsDialogue()

    -- B. Nunca pelear contra cinemáticas oficiales (Arrive / Give / Walk / Leave)
    if IsSceneCutsceneLocked(char, hrp) then
        CancelMove()
        return
    end

    -- C. Salir automaticamente apenas se active RoomFinish (ExitZone / ChimneyPointer / FinishCF)
    -- Prioridad sobre combate para salir al instante cuando la entrega termina.
    local ptr = workspace:FindFirstChild("ChimneyPointer")
    if (ptr and ptr:IsA("BasePart")) or (State.FinishCF and typeof(State.FinishCF) == "CFrame") then
        if Polar._EventsHovering then
            Polar._EventsHovering = false
            ReleaseCombatHover()
        end
        SetStatus("Entrega lista, saliendo por chimenea...")
        local map = workspace:FindFirstChild("Map")
        local rooms = map and map:FindFirstChild("ChristmasChimneyRooms")
        local exitZone = FindClosestDescendantByName(rooms, "ExitZone", 150, hrp.Position)
        local targetPos = nil
        if exitZone and exitZone:IsA("BasePart") then
            local floorY = exitZone.Position.Y - exitZone.Size.Y * 0.5
            targetPos = ResolveRoomFloorPos(exitZone.Position.X, floorY, exitZone.Position.Z, char, hum, hrp)
        elseif State.FinishCF and typeof(State.FinishCF) == "CFrame" then
            local raw = (State.FinishCF * CFrame.new(0, 0, -4.5)).Position
            targetPos = ResolveRoomFloorPos(raw.X, State.FinishCF.Position.Y, raw.Z, char, hum, hrp)
        elseif ptr and ptr:IsA("BasePart") then
            -- ptr esta a +5.6 st arriba del FinishCF; buscar piso partiendo desde ptr.Y - 5.6
            targetPos = ResolveRoomFloorPos(ptr.Position.X, ptr.Position.Y - 5.6, ptr.Position.Z, char, hum, hrp)
        end
        if targetPos then
            if (hrp.Position - targetPos).Magnitude > 4 then
                hrp.CFrame = CFrame.new(targetPos)
                hrp.AssemblyLinearVelocity = Vector3.zero
            else
                hum:MoveTo(targetPos)
            end
            if exitZone and exitZone:IsA("BasePart") and firetouchinterest then
                pcall(firetouchinterest, hrp, exitZone, 0)
                task.wait(0.03)
                pcall(firetouchinterest, hrp, exitZone, 1)
            end
        end
        return
    end

    -- D. Limpiar enemigos vivos dentro de la habitacion (MagmaAdmiral slimes, Snowmen, etc.)
    local enemy = FindIndoorEnemy(hrp)
    if enemy then
        SetStatus("Eliminando enemigo en casa: " .. enemy.Name)
        Polar._EventsHovering = true
        FightEnemyModel(enemy, { hoverHeight = 5, useSkills = false, allowIndoors = true })
        return
    elseif Polar._EventsHovering then
        Polar._EventsHovering = false
        ReleaseCombatHover()
    end

    -- E. Resolver minijuegos especificos (Shafi, Decoy, RichMan, Inspector, Nutcracker, SnowGlobe, SnowballFight)
    if SolveHouseSpecificMinigames(char, hrp, hum) then
        return
    end

    -- F. Prompts / ClickDetectors dentro de la casa (Ignatius palanca, ToyTrain switches, GiveGift, etc.)
    if TriggerIndoorPromptOrClick(hrp) then
        return
    end

    -- G. Anillos activos (RoomScene Ring -> RoomRing FireServer directo, con piso raycasted seguro)
    local dc = GetDialogueController()
    local dlgActive = dc and type(dc.getActiveDialogue) == "function" and dc.getActiveDialogue() ~= nil
    if not dlgActive then
        local rings = ReadActiveRoomRings()
        if #rings > 0 then
            local ring = rings[1]
            local cx, cy, cz = ring.spotCF.Position.X, ring.floorY or ring.spotCF.Position.Y, ring.spotCF.Position.Z
            local targetPos = ResolveRoomFloorPos(cx, cy, cz, char, hum, hrp)
            local flatDist = Vector2.new(hrp.Position.X - targetPos.X, hrp.Position.Z - targetPos.Z).Magnitude
            local dy = math.abs(hrp.Position.Y - targetPos.Y)
            if flatDist > math.max(2, (ring.radius or 6) * 0.6) or dy > 8 then
                hrp.CFrame = CFrame.new(targetPos)
                hrp.AssemblyLinearVelocity = Vector3.zero
                return
            end
            local now = os.clock()
            if now - (State.LastRingClick or 0) >= 0.7 then
                State.LastRingClick = now
                SetStatus("Activando punto en casa (" .. tostring(State.CurrentHouse or "...") .. ")...")
                local remote = GetRemote(CONST.CHIMNEY_REMOTE)
                if remote and remote:IsA("RemoteEvent") then
                    pcall(remote.FireServer, remote, "RoomRing", ring.id)
                end
            end
            return
        end
    end

    SetStatus("Dentro de casa (" .. tostring(State.CurrentHouse or "...") .. ")...")
end

-- ==============================================================================
-- 10. KRAMPUS ARENA + REFUGIO BLIZZARD
-- ==============================================================================
local function FindBlizzardShelterCF(arena, _center, hrp)
    local blizzard = arena and arena:FindFirstChild(CONST.STORM.Name)
    if not blizzard then return nil end
    local wind = blizzard:GetAttribute("Wind")
    if typeof(wind) ~= "Vector3" or wind.Magnitude < 0.05 then return nil end
    local windUnit = Vector3.new(wind.X, 0, wind.Z)
    if windUnit.Magnitude < 0.05 then return nil end
    windUnit = windUnit.Unit

    local bestCF, bestDist = nil, math.huge
    for _, val in ipairs(blizzard:GetChildren()) do
        if val:IsA("Vector3Value") then
            local owner = val:GetAttribute("Owner")
            if owner == nil or owner == LocalPlayer.UserId then
                local crystalPos = val.Value
                -- Sheltered check: -44 <= dot(wind) <= +40, lateral <= 34, |dY| <= 26
                local testPos = crystalPos + windUnit * 16 + Vector3.new(0, 2.5, 0)
                local d = (testPos - hrp.Position).Magnitude
                if d < bestDist then
                    bestDist = d
                    bestCF = CFrame.new(testPos)
                end
            end
        end
    end
    return bestCF
end

local function FindKrampusBoss(arenaCenter)
    local enemies = workspace:FindFirstChild("Enemies")
    if not enemies then return nil end
    for _, e in ipairs(enemies:GetChildren()) do
        if e:IsA("Model") and string.find(e.Name, CONST.BOSS_NAME) then
            local hum = e:FindFirstChildOfClass("Humanoid")
            if hum and hum.Health > 0 then
                local p = FindBestHitPart(e)
                if p and (not arenaCenter or (p.Position - arenaCenter).Magnitude <= CONST.ARENA_RADIUS + 80) then
                    return e
                end
            end
        end
    end
    return nil
end

-- ==============================================================================
-- 11. ESP NAVIDAD 2026 (MAPA COMPLETO + CAJAS SIN LIMITE DE DISTANCIA)
-- ==============================================================================
local ESP_MAX_HIGHLIGHTS = 22
local ESP_MAX_TRACERS = 6
local ESP_TEXT_FONT = (type(Drawing) == "table" and Drawing.Fonts and Drawing.Fonts.Plex) or 2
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

local ESP_COLORS = {
    Box = Color3.fromRGB(255, 215, 70),
    BoxActive = Color3.fromRGB(255, 160, 45),
    Chimney = Color3.fromRGB(85, 235, 255),
    ChimneyCD = Color3.fromRGB(115, 165, 200),
    Thief = Color3.fromRGB(255, 80, 95),
    SpillCandy = Color3.fromRGB(255, 130, 230),
    SpillChest = Color3.fromRGB(255, 195, 120),
    PresentPad = Color3.fromRGB(195, 130, 255),
    Krampus = Color3.fromRGB(255, 95, 45),
    KrampusGate = Color3.fromRGB(185, 90, 255),
    Blizzard = Color3.fromRGB(135, 240, 255),
    NPC = Color3.fromRGB(115, 255, 170),
    Mob = Color3.fromRGB(255, 175, 95),
}

local function IsESPAnyEnabled()
    return (Config.ESPBoxes == true) or (Config.ESPEnabled == true)
end

local function IsESPLayerEnabled(layerName)
    if layerName == "Cajas de Regalo" and Config.ESPBoxes then
        return true
    end
    if not Config.ESPEnabled then
        return false
    end
    if type(Config.ESPLayers) ~= "table" then
        return true
    end
    return Config.ESPLayers[layerName] == true
end

local function GetESPGuiFolder()
    local root = (gethui and gethui()) or game:GetService("CoreGui")
    if not root then return nil end
    local folder = root:FindFirstChild("PolarEventsESP_Folder")
    if not folder then
        folder = Instance.new("Folder")
        folder.Name = "PolarEventsESP_Folder"
        folder.Parent = root
    end
    return folder
end

local function GetTargetWorldPos(inst)
    if not inst or not inst.Parent then return nil end
    if inst:IsA("BasePart") then
        return inst.Position
    end
    if inst:IsA("Model") then
        local core = inst.PrimaryPart or inst:FindFirstChild("Core") or inst:FindFirstChild("HumanoidRootPart") or inst:FindFirstChildWhichIsA("BasePart")
        if core and core:IsA("BasePart") then
            return core.Position
        end
        local okP, pos = pcall(function() return inst:GetPivot().Position end)
        if okP and typeof(pos) == "Vector3" then
            return pos
        end
    end
    return nil
end

local function ClearAllESP()
    for _, hl in pairs(State.ESPObjects) do
        if hl then pcall(hl.Destroy, hl) end
    end
    table.clear(State.ESPObjects)

    for _, bb in pairs(State.ESPBillboards) do
        if bb then pcall(bb.Destroy, bb) end
    end
    table.clear(State.ESPBillboards)

    local root = (gethui and gethui()) or game:GetService("CoreGui")
    local guiFolder = root and root:FindFirstChild("PolarEventsESP_Folder")
    if guiFolder then pcall(guiFolder.Destroy, guiFolder) end

    for _, pair in ipairs(State.ESPDrawings) do
        if pair.dot then pcall(function() pair.dot.Visible = false; pair.dot:Remove() end) end
        if pair.text then pcall(function() pair.text.Visible = false; pair.text:Remove() end) end
    end
    table.clear(State.ESPDrawings)

    for _, line in ipairs(State.ESPTracerLines) do
        if line then pcall(function() line.Visible = false; line:Remove() end) end
    end
    table.clear(State.ESPTracerLines)

    table.clear(State.ESPTargets)
    State.ESPStats.shown = 0
end

local function HideDrawingPool()
    for _, pair in ipairs(State.ESPDrawings) do
        if pair.dot and pair.dot.Visible then pair.dot.Visible = false end
        if pair.text and pair.text.Visible then pair.text.Visible = false end
    end
    for _, line in ipairs(State.ESPTracerLines) do
        if line and line.Visible then line.Visible = false end
    end
end

local function SyncHighlights(targets)
    local candidates = {}
    for _, t in ipairs(targets) do
        if t.inst and t.inst.Parent then
            table.insert(candidates, t)
        end
    end
    table.sort(candidates, function(a, b)
        local pa = (a.prio or 3) * 10000 + (a.dist or 99999)
        local pb = (b.prio or 3) * 10000 + (b.dist or 99999)
        return pa < pb
    end)

    local keep = {}
    local limit = math.min(#candidates, ESP_MAX_HIGHLIGHTS)
    for i = 1, limit do
        local t = candidates[i]
        keep[t.inst] = t.color
    end

    for inst, hl in pairs(State.ESPObjects) do
        if not keep[inst] or not inst.Parent or not hl.Parent then
            if hl then pcall(hl.Destroy, hl) end
            State.ESPObjects[inst] = nil
        end
    end

    for inst, col in pairs(keep) do
        local hl = State.ESPObjects[inst]
        if hl and hl.Parent then
            if hl.FillColor ~= col then hl.FillColor = col end
            if hl.OutlineColor ~= col then hl.OutlineColor = col end
        else
            local newHl = Instance.new("Highlight")
            newHl.Name = "PolarEventESP"
            newHl.FillColor = col
            newHl.OutlineColor = col
            newHl.FillTransparency = 0.58
            newHl.OutlineTransparency = 0
            newHl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
            newHl.Adornee = inst
            newHl.Parent = inst
            State.ESPObjects[inst] = newHl
        end
    end
end

local function SyncFallbackBillboards(targets)
    if HAS_DRAWING then
        if next(State.ESPBillboards) ~= nil then
            for _, bb in pairs(State.ESPBillboards) do
                if bb then pcall(bb.Destroy, bb) end
            end
            table.clear(State.ESPBillboards)
        end
        return
    end

    local folder = GetESPGuiFolder()
    local keep = {}
    for _, t in ipairs(targets) do
        if t.inst and t.inst.Parent then
            local adorneePart = t.inst:IsA("BasePart") and t.inst
                or (t.inst:IsA("Model") and (t.inst.PrimaryPart or t.inst:FindFirstChild("Core") or t.inst:FindFirstChildWhichIsA("BasePart", true)))
            if adorneePart then
                keep[t.inst] = true
                local bb = State.ESPBillboards[t.inst]
                if not bb or not bb.Parent then
                    bb = Instance.new("BillboardGui")
                    bb.Name = "PolarEventESPBillboard"
                    bb.Size = UDim2.new(0, 175, 0, 34)
                    bb.StudsOffset = Vector3.new(0, 4.5, 0)
                    bb.MaxDistance = math.huge
                    bb.AlwaysOnTop = true
                    bb.LightInfluence = 0
                    bb.Adornee = adorneePart
                    bb.Parent = folder or adorneePart

                    local lbl = Instance.new("TextLabel")
                    lbl.Name = "Txt"
                    lbl.Size = UDim2.new(1, 0, 1, 0)
                    lbl.BackgroundTransparency = 1
                    lbl.Font = Enum.Font.GothamBold
                    lbl.TextSize = 12
                    lbl.TextColor3 = t.color
                    lbl.TextStrokeTransparency = 0.2
                    lbl.Text = t.label
                    lbl.Parent = bb

                    State.ESPBillboards[t.inst] = bb
                else
                    bb.Adornee = adorneePart
                    local lbl = bb:FindFirstChild("Txt")
                    if lbl and lbl:IsA("TextLabel") then
                        lbl.Text = t.label
                        lbl.TextColor3 = t.color
                    end
                end
            end
        end
    end

    for inst, bb in pairs(State.ESPBillboards) do
        if not keep[inst] or not inst.Parent then
            if bb then pcall(bb.Destroy, bb) end
            State.ESPBillboards[inst] = nil
        end
    end
end

local function CollectESPTargets()
    local targets = {}
    local _, hrp = GetCharParts()
    local cam = workspace.CurrentCamera
    local refPos = (hrp and hrp.Position) or (cam and cam.CFrame.Position)
    local serverNow = GetServerNow()

    local boxCount, nearestBox, chimneyCount, thiefCount, spillCount = 0, nil, 0, 0, 0
    local wantBoxes = IsESPLayerEnabled("Cajas de Regalo")
    local wantChimneys = IsESPLayerEnabled("Chimeneas Abiertas")
    local wantThieves = IsESPLayerEnabled("Ladrones de Regalo")
    local wantSpills = IsESPLayerEnabled("Drops / Candies")
    local wantPresent = IsESPLayerEnabled("Regalo Gigante")
    local wantKrampus = IsESPLayerEnabled("Krampus / Portal / Blizzard")
    local wantNPCs = IsESPLayerEnabled("NPCs / Tiendas / Gacha")
    local wantMobs = IsESPLayerEnabled("Mobs Navidad")

    local function getDist(pos)
        return refPos and (pos - refPos).Magnitude or 0
    end

    -- 1. Cajas de Regalo (TODO EL MAPA: 0 a 25,000+ st)
    if wantBoxes then
        local boxes = workspace:FindFirstChild(CONST.GIFT_FOLDER)
        if boxes then
            local boxItems = {}
            for _, m in ipairs(boxes:GetChildren()) do
                if m:IsA("Model") and m:GetAttribute("GiftBoxState") ~= "Broken" then
                    local pos = GetTargetWorldPos(m)
                    if pos then
                        boxCount = boxCount + 1
                        local d = getDist(pos)
                        if not nearestBox or d < nearestBox then nearestBox = d end
                        local hits = tonumber(m:GetAttribute("GiftBoxHits")) or 0
                        local isMobBox = m:GetAttribute("GiftBoxMob") == true
                        local tagText = "Caja Regalo"
                        local col = ESP_COLORS.Box
                        if hits > 0 then
                            tagText = string.format("Caja Regalo [%d/3]", hits)
                            col = ESP_COLORS.BoxActive
                        elseif isMobBox then
                            tagText = "Caja+Ladron"
                            col = ESP_COLORS.BoxActive
                        end
                        table.insert(boxItems, {
                            inst = m,
                            pos = pos,
                            dist = d,
                            prio = 3,
                            dynamic = false,
                            color = col,
                            label = string.format("%s (%dm)", tagText, math.floor(d)),
                            boxRank = d,
                        })
                    end
                end
            end
            table.sort(boxItems, function(a, b) return a.dist < b.dist end)
            for idx, item in ipairs(boxItems) do
                item.tracer = (idx <= 5)
                table.insert(targets, item)
            end
        end
    end

    -- 2. Chimeneas Abiertas
    if wantChimneys then
        for _, mouth in ipairs(CollectionService:GetTagged(CONST.CHIMNEY_TAG)) do
            if mouth:IsA("BasePart") and mouth:IsDescendantOf(workspace) and mouth:GetAttribute("Open") == true then
                chimneyCount = chimneyCount + 1
                local pos = mouth.Position
                local d = getDist(pos)
                local cdUntil = State.CooldownChimneys[mouth]
                local onCD = cdUntil and serverNow < cdUntil
                table.insert(targets, {
                    inst = mouth,
                    pos = pos,
                    dist = d,
                    prio = 2,
                    dynamic = false,
                    tracer = false,
                    color = onCD and ESP_COLORS.ChimneyCD or ESP_COLORS.Chimney,
                    label = string.format("%s (%dm)", onCD and "Chimenea [CD]" or "Chimenea Abierta", math.floor(d)),
                })
            end
        end
    end

    -- 3. Ladrones de Regalo (ChristmasGiftMob)
    if wantThieves then
        for _, thief in ipairs(CollectionService:GetTagged(CONST.GIFT_MOB_TAG)) do
            if thief:IsDescendantOf(workspace) then
                local hum = thief:FindFirstChildOfClass("Humanoid")
                if hum and hum.Health > 0 then
                    local pos = GetTargetWorldPos(thief)
                    if pos then
                        thiefCount = thiefCount + 1
                        local d = getDist(pos)
                        local pct = hum.MaxHealth > 0 and math.clamp(math.floor((hum.Health / hum.MaxHealth) * 100 + 0.5), 0, 100) or 100
                        table.insert(targets, {
                            inst = thief,
                            pos = pos,
                            dist = d,
                            prio = 1,
                            dynamic = true,
                            tracer = true,
                            color = ESP_COLORS.Thief,
                            label = string.format("Ladron [%d%%] (%dm)", pct, math.floor(d)),
                        })
                    end
                end
            end
        end
    end

    -- 4. Drops / Candies / Cofres en suelo (Vector3 attributes en tagged folders)
    if wantSpills then
        local seenFolder = {}
        local function collectTag(tagName)
            for _, folder in ipairs(CollectionService:GetTagged(tagName)) do
                if not seenFolder[folder] and folder:IsDescendantOf(workspace) then
                    seenFolder[folder] = true
                    local owner = folder:GetAttribute("SpillOwner")
                    if owner == nil or owner == LocalPlayer.UserId then
                        for attrName, restPos in pairs(folder:GetAttributes()) do
                            if typeof(restPos) == "Vector3" then
                                local isChest = string.sub(attrName, 1, 6) == "Chest_"
                                local isCandy = string.sub(attrName, 1, 6) == "Candy_"
                                if isChest or isCandy then
                                    spillCount = spillCount + 1
                                    local d = getDist(restPos)
                                    table.insert(targets, {
                                        inst = nil,
                                        pos = restPos,
                                        dist = d,
                                        prio = 2,
                                        dynamic = false,
                                        tracer = false,
                                        color = isChest and ESP_COLORS.SpillChest or ESP_COLORS.SpillCandy,
                                        label = string.format("%s (%dm)", isChest and "Cofre Evento" or "Candy Drop", math.floor(d)),
                                    })
                                end
                            end
                        end
                    end
                end
            end
        end
        collectTag(CONST.REWARD_SPILL_TAG)
        collectTag(CONST.CANDY_SPILL_TAG)
    end

    -- 5. Regalo Gigante (PresentPad + timer)
    if wantPresent then
        local pad = workspace:FindFirstChild("PresentPad")
        local pos = pad and (pad:IsA("BasePart") and pad.Position or pad:GetPivot().Position) or CONST.PRESENT_PAD_FALLBACK
        local d = getDist(pos)
        local presentsAt = tonumber(workspace:GetAttribute("ChristmasPresentsAt"))
        local timerTxt = ""
        if presentsAt then
            local rem = presentsAt - serverNow
            if rem > 0 then
                timerTxt = " [" .. FormatDuration(rem) .. "]"
            elseif rem > -12 then
                timerTxt = " [CAIDA ACTIVA!]"
            end
        end
        table.insert(targets, {
            inst = pad,
            pos = pos,
            dist = d,
            prio = 2,
            dynamic = false,
            tracer = false,
            color = ESP_COLORS.PresentPad,
            label = string.format("Regalo Gigante%s (%dm)", timerTxt, math.floor(d)),
        })
    end

    -- 6. Krampus Boss + Portal + Refugios Blizzard
    if wantKrampus then
        local gatePos = GetKrampusGateCF().Position
        local gateOpen = IsKrampusOpen()
        table.insert(targets, {
            inst = nil,
            pos = gatePos,
            dist = getDist(gatePos),
            prio = 2,
            dynamic = false,
            tracer = false,
            color = ESP_COLORS.KrampusGate,
            label = string.format("Portal Krampus [%s] (%dm)", gateOpen and "ABIERTO" or "Cerrado", math.floor(getDist(gatePos))),
        })

        local arena, center = GetKrampusArenaInfo()
        local boss = FindKrampusBoss(center)
        if boss then
            local pos = GetTargetWorldPos(boss)
            local hum = boss:FindFirstChildOfClass("Humanoid")
            if pos and hum then
                local d = getDist(pos)
                local pct = hum.MaxHealth > 0 and math.clamp(math.floor((hum.Health / hum.MaxHealth) * 100 + 0.5), 0, 100) or 100
                table.insert(targets, {
                    inst = boss,
                    pos = pos,
                    dist = d,
                    prio = 1,
                    dynamic = true,
                    tracer = true,
                    color = ESP_COLORS.Krampus,
                    label = string.format("KRAMPUS BOSS [%d%%] (%dm)", pct, math.floor(d)),
                })
            end
        end

        if arena then
            local blizzard = arena:FindFirstChild(CONST.STORM.Name)
            local wind = blizzard and blizzard:GetAttribute("Wind")
            if blizzard and typeof(wind) == "Vector3" and wind.Magnitude >= 0.05 then
                for _, val in ipairs(blizzard:GetChildren()) do
                    if val:IsA("Vector3Value") then
                        local owner = val:GetAttribute("Owner")
                        if owner == nil or owner == LocalPlayer.UserId then
                            local cpos = val.Value
                            table.insert(targets, {
                                inst = nil,
                                pos = cpos,
                                dist = getDist(cpos),
                                prio = 2,
                                dynamic = false,
                                tracer = false,
                                color = ESP_COLORS.Blizzard,
                                label = string.format("Refugio Blizzard (%dm)", math.floor(getDist(cpos))),
                            })
                        end
                    end
                end
            end
        end
    end

    -- 7. NPCs, Tiendas Candy y Festive Gacha
    if wantNPCs then
        local npcDefs = {
            { name = "Santa Claus", pos = GetNPCOrFallbackCF("Santa Claus", CONST.SANTA_CF).Position },
            { name = "Tree Elf", pos = GetTreeElfCF().Position },
            { name = "Magic Elf (Shop)", pos = GetNPCOrFallbackCF("Magic Elf", CONST.MAGIC_ELF_CF).Position },
            { name = "Greedy Elf (Shop)", pos = GetNPCOrFallbackCF("Greedy Elf", CONST.GREEDY_ELF_CF).Position },
            { name = "Santa Claws (Shop)", pos = GetNPCOrFallbackCF("Santa Claws", CONST.SANTA_CLAWS_CF).Position },
            { name = "Winter Gacha", pos = GetGachaCF().Position },
        }
        for _, def in ipairs(npcDefs) do
            local d = getDist(def.pos)
            table.insert(targets, {
                inst = nil,
                pos = def.pos,
                dist = d,
                prio = 4,
                dynamic = false,
                tracer = false,
                color = ESP_COLORS.NPC,
                label = string.format("%s (%dm)", def.name, math.floor(d)),
            })
        end
    end

    -- 8. Mobs de la isla Navidad (North Pole)
    if wantMobs then
        local enemies = workspace:FindFirstChild("Enemies")
        if enemies then
            local padPos = CONST.PRESENT_PAD_FALLBACK
            local pad = workspace:FindFirstChild("PresentPad")
            if pad then
                padPos = pad:IsA("BasePart") and pad.Position or pad:GetPivot().Position
            end
            for _, e in ipairs(enemies:GetChildren()) do
                if e:IsA("Model") and e.Name ~= CONST.BOSS_NAME then
                    local okTag, isThief = pcall(CollectionService.HasTag, CollectionService, e, CONST.GIFT_MOB_TAG)
                    if not (okTag and isThief) then
                        local hum = e:FindFirstChildOfClass("Humanoid")
                        local pos = GetTargetWorldPos(e)
                        if hum and hum.Health > 0 and pos then
                            local nearEvent = (e.Name == "Snow Demon" or e.Name == "Candy Pirate")
                                or ((pos - padPos).Magnitude <= 1050)
                            if nearEvent then
                                local d = getDist(pos)
                                local pct = hum.MaxHealth > 0 and math.clamp(math.floor((hum.Health / hum.MaxHealth) * 100 + 0.5), 0, 100) or 100
                                table.insert(targets, {
                                    inst = e,
                                    pos = pos,
                                    dist = d,
                                    prio = 3,
                                    dynamic = true,
                                    tracer = false,
                                    color = ESP_COLORS.Mob,
                                    label = string.format("%s [%d%%] (%dm)", e.Name, pct, math.floor(d)),
                                })
                            end
                        end
                    end
                end
            end
        end
    end

    State.ESPStats.boxes = boxCount
    State.ESPStats.nearestBox = nearestBox
    State.ESPStats.chimneys = chimneyCount
    State.ESPStats.thieves = thiefCount
    State.ESPStats.spills = spillCount
    State.ESPStats.shown = #targets
    State.ESPTargets = targets

    return targets
end

local function EnsureDrawingSlot(idx)
    local slot = State.ESPDrawings[idx]
    if slot then return slot end
    local dot = Drawing.new("Circle")
    dot.NumSides = 12
    dot.Filled = true
    dot.Thickness = 1
    dot.Transparency = 1
    dot.Visible = false

    local txt = Drawing.new("Text")
    txt.Center = true
    txt.Outline = true
    txt.OutlineColor = Color3.new(0, 0, 0)
    txt.Font = ESP_TEXT_FONT
    txt.Transparency = 1
    txt.Visible = false

    slot = { dot = dot, text = txt }
    State.ESPDrawings[idx] = slot
    return slot
end

local function EnsureTracerSlot(idx)
    local line = State.ESPTracerLines[idx]
    if line then return line end
    line = Drawing.new("Line")
    line.Thickness = 1.5
    line.Transparency = 0.85
    line.Visible = false
    State.ESPTracerLines[idx] = line
    return line
end

local function RenderESPFrame()
    if not IsAlive() or not State.Running or not IsESPAnyEnabled() then
        if #State.ESPDrawings > 0 or #State.ESPTracerLines > 0 then
            HideDrawingPool()
        end
        return
    end
    if not HAS_DRAWING then return end

    local cam = workspace.CurrentCamera
    if not cam then
        HideDrawingPool()
        return
    end

    local targets = State.ESPTargets
    local count = #targets
    local vs = cam.ViewportSize
    local tracerIdx = 0
    local wantTracers = (Config.ESPTracers == true)

    for i = 1, count do
        local t = targets[i]
        local worldPos = (t.dynamic and t.inst and t.inst.Parent) and GetTargetWorldPos(t.inst) or t.pos
        local slot = EnsureDrawingSlot(i)
        if worldPos then
            local vpos, inFront = cam:WorldToViewportPoint(worldPos)
            local onScreen = inFront and vpos.Z > 0
                and vpos.X >= -60 and vpos.X <= (vs.X + 60)
                and vpos.Y >= -40 and vpos.Y <= (vs.Y + 40)

            if onScreen then
                local isClose = (t.dist or 9999) < 600
                slot.dot.Position = Vector2.new(vpos.X, vpos.Y)
                slot.dot.Radius = isClose and 4.5 or 3
                slot.dot.Color = t.color
                slot.dot.Visible = true

                slot.text.Position = Vector2.new(vpos.X, vpos.Y - (isClose and 18 or 15))
                slot.text.Size = isClose and 14 or 12
                slot.text.Color = t.color
                slot.text.Text = t.label
                slot.text.Visible = true
            else
                slot.dot.Visible = false
                slot.text.Visible = false
            end

            if wantTracers and t.tracer and tracerIdx < ESP_MAX_TRACERS then
                tracerIdx = tracerIdx + 1
                local line = EnsureTracerSlot(tracerIdx)
                local tx, ty = vpos.X, vpos.Y
                if not inFront or vpos.Z <= 0 then
                    tx = vs.X - tx
                    ty = vs.Y - ty
                end
                tx = math.clamp(tx, 10, math.max(10, vs.X - 10))
                ty = math.clamp(ty, 10, math.max(10, vs.Y - 10))
                line.From = Vector2.new(vs.X * 0.5, vs.Y - 36)
                line.To = Vector2.new(tx, ty)
                line.Color = t.color
                line.Visible = true
            end
        else
            slot.dot.Visible = false
            slot.text.Visible = false
        end
    end

    for i = count + 1, #State.ESPDrawings do
        local pair = State.ESPDrawings[i]
        if pair.dot.Visible then pair.dot.Visible = false end
        if pair.text.Visible then pair.text.Visible = false end
    end

    for i = tracerIdx + 1, #State.ESPTracerLines do
        local line = State.ESPTracerLines[i]
        if line.Visible then line.Visible = false end
    end
end

local function StepESP()
    if not IsESPAnyEnabled() then
        if next(State.ESPObjects) ~= nil or next(State.ESPBillboards) ~= nil or #State.ESPDrawings > 0 or #State.ESPTracerLines > 0 then
            ClearAllESP()
        end
        return
    end

    local targets = CollectESPTargets()
    SyncHighlights(targets)
    SyncFallbackBillboards(targets)
end

-- ==============================================================================
-- 12. BUCLE PRINCIPAL DE EVENTOS (PRIORIDAD COORDINADA CON POLAR FARM)
-- ==============================================================================
local function FindNearestGiftBox(maxDist)
    local _, hrp = GetCharParts()
    if not hrp then return nil, math.huge end
    local boxes = workspace:FindFirstChild(CONST.GIFT_FOLDER)
    if not boxes then return nil, math.huge end

    local best, bestDist = nil, maxDist or math.huge
    for _, m in ipairs(boxes:GetChildren()) do
        if m:IsA("Model") and m:GetAttribute("GiftBoxState") ~= "Broken" then
            local d = (m:GetPivot().Position - hrp.Position).Magnitude
            if d < bestDist then
                bestDist = d
                best = m
            end
        end
    end
    return best, bestDist
end

local function FindNearestGiftThief(maxDist)
    local _, hrp = GetCharParts()
    if not hrp then return nil, math.huge end
    local best, bestDist = nil, maxDist or math.huge
    for _, mob in ipairs(CollectionService:GetTagged(CONST.GIFT_MOB_TAG)) do
        if mob:IsDescendantOf(workspace) then
            local hum = mob:FindFirstChildOfClass("Humanoid")
            local part = FindBestHitPart(mob)
            if hum and hum.Health > 0 and part then
                local d = (part.Position - hrp.Position).Magnitude
                if d < bestDist then
                    bestDist = d
                    best = mob
                end
            end
        end
    end
    return best, bestDist
end

local function FindNearestRegularEnemy(maxDist)
    local _, hrp = GetCharParts()
    local enemies = workspace:FindFirstChild("Enemies")
    if not hrp or not enemies then return nil, math.huge end
    local northPole = IsAtNorthPole()
    local bestPrio, bestPrioDist = nil, maxDist or 1400
    local best, bestDist = nil, maxDist or 1200
    for _, e in ipairs(enemies:GetChildren()) do
        if e:IsA("Model") and e.Name ~= CONST.BOSS_NAME then
            local hum = e:FindFirstChildOfClass("Humanoid")
            local part = FindBestHitPart(e)
            if hum and hum.Health > 0 and part then
                local d = (part.Position - hrp.Position).Magnitude
                if northPole and (e.Name == "Snow Demon" or e.Name == "Candy Pirate") then
                    if d < bestPrioDist then
                        bestPrioDist = d
                        bestPrio = e
                    end
                elseif d < bestDist then
                    bestDist = d
                    best = e
                end
            end
        end
    end
    if bestPrio then return bestPrio, bestPrioDist end
    return best, bestDist
end

local function StepEventsAutomation()
    local char, hrp, hum = GetCharParts()
    if not hrp then
        SetStatus("Esperando personaje...")
        return
    end

    if IsSleighBusy() then
        SetStatus("Viajando en Trineo Oficial...")
        return
    end

    local mainEventsEnabled = Config.AutoGiftBoxes or Config.AutoChimneys or Config.AutoCandyMobs
        or Config.AutoGiantPresent or Config.AutoKrampusBoss
    local nearbySpills = Config.AutoCollectSpills and FindUnclaimedSpills(260) or nil
    local hasSpillsToClaim = nearbySpills and #nearbySpills > 0

    if not mainEventsEnabled and not hasSpillsToClaim and not IsIndoors() then
        if Polar._EventsHovering then
            Polar._EventsHovering = false
            ReleaseCombatHover()
        end
        if Polar.AutoFarmPaused == "Events" then
            Polar.AutoFarmPaused = nil
        end
        SetStatus("Inactivo")
        return
    end

    if mainEventsEnabled or hasSpillsToClaim or IsIndoors() then
        Polar.AutoFarmPaused = "Events"
    end

    -- 1. Manejo automatico dentro de casas (Chimeneas)
    if IsIndoors() then
        CancelMove()
        if State.IndoorsStartedAt == 0 then
            State.IndoorsStartedAt = os.clock()
        end
        if IsSceneCutsceneLocked(char, hrp) then
            SetStatus("Cinematica en casa (" .. tostring(State.CurrentHouse or "...") .. ")...")
        end
        if Config.AutoCompleteIndoors then
            AdvanceIndoorsScene()
        end
        return
    else
        State.IndoorsStartedAt = 0
        if os.clock() < (State.ChimneyTransitionUntil or 0) or IsSceneCutsceneLocked(char, hrp) then
            SetStatus("Transicion de chimenea...")
            return
        end
    end

    -- 2. Regalo Gigante Horario
    if Config.AutoGiantPresent then
        local presentsAt = tonumber(workspace:GetAttribute("ChristmasPresentsAt"))
        if presentsAt then
            local rem = presentsAt - GetServerNow()
            if rem <= 45 and rem >= -12 then
                SetStatus(rem > 0 and string.format("Esperando Regalo Gigante (%ds)", math.ceil(rem)) or "Recogiendo Regalo Gigante...")
                if not IsAtNorthPole() then
                    EventsAPI.CallOfficialSleigh(true)
                    return
                end
                local padCF = GetPresentPadCF()
                if (hrp.Position - padCF.Position).Magnitude > 22 then
                    MoveToCF(padCF, { stopDistance = 8 })
                end
                local spills = FindUnclaimedSpills(180)
                if #spills > 0 then ClaimSpillList(spills) end
                return
            end
        end
    end

    -- 3. Auto Recoger Recompensas cercanas (HolidayRewardSpill)
    if hasSpillsToClaim then
        SetStatus(string.format("Recogiendo recompensas (%d)...", #nearbySpills))
        ClaimSpillList(nearbySpills)
        return
    end

    -- 4. Auto Krampus Boss + Refugio Blizzard
    if Config.AutoKrampusBoss then
        local inArena, arena, center = IsInKrampusArena(hrp.Position)
        if inArena then
            local shelterCF = Config.AutoBlizzardShelter and FindBlizzardShelterCF(arena, center, hrp) or nil
            if shelterCF then
                SetStatus("Refugio Blizzard (Krampus)...")
                ReleaseCombatHover()
                Polar._EventsHovering = false
                if (hrp.Position - shelterCF.Position).Magnitude > 5 then
                    MoveToCF(shelterCF, { stopDistance = 3 })
                end
                return
            end

            local boss = FindKrampusBoss(center)
            if boss then
                SetStatus("Atacando a Krampus...")
                Polar._EventsHovering = true
                FightEnemyModel(boss, { hoverHeight = 16, useSkills = Config.UseSkillsOnKrampus })
                return
            end

            local arenaSpills = FindUnclaimedSpills(300)
            if #arenaSpills > 0 then
                SetStatus("Recogiendo botin de Krampus...")
                ClaimSpillList(arenaSpills)
                return
            end
        else
            if Config.AutoSummonKrampus and type(State.ElfStatus) == "table" and State.ElfStatus.Open == true and not State.ElfStatus.Fight then
                local canSummon = true
                if type(State.ElfStatus.Items) == "table" then
                    for _, it in ipairs(State.ElfStatus.Items) do
                        if (tonumber(it.Have) or 0) < (tonumber(it.Need) or 999) then
                            canSummon = false
                            break
                        end
                    end
                else
                    canSummon = false
                end
                if canSummon and (os.clock() - State.LastSummonCall) > 8 then
                    SetStatus("Invocando a Krampus (Tree Elf)...")
                    if not IsAtNorthPole() then EventsAPI.CallOfficialSleigh(true) end
                    local elfCF = GetTreeElfCF()
                    MoveToCF(elfCF, { stopDistance = 8 })
                    _, hrp = GetCharParts()
                    if hrp and (hrp.Position - elfCF.Position).Magnitude <= 18 then
                        State.LastSummonCall = os.clock()
                        local elfRemote = GetRemote(CONST.TREE_ELF_REMOTE)
                        if elfRemote and elfRemote:IsA("RemoteFunction") then
                            pcall(elfRemote.InvokeServer, elfRemote, "Summon")
                        end
                    end
                    return
                end
            end

            if Config.AutoEnterKrampusGate and IsKrampusOpen() and (os.clock() - State.LastGateEnter) > 5 then
                SetStatus("Entrando al Portal de Krampus...")
                if not IsAtNorthPole() then EventsAPI.CallOfficialSleigh(true) end
                local gateCF = GetKrampusGateCF()
                MoveToCF(gateCF, { stopDistance = 2 })
                _, hrp = GetCharParts()
                if hrp and (hrp.Position - gateCF.Position).Magnitude <= 10 then
                    State.LastGateEnter = os.clock()
                    local gateRemote = GetRemote(CONST.KRAMPUS_GATE_REMOTE)
                    if gateRemote and gateRemote:IsA("RemoteEvent") then
                        pcall(gateRemote.FireServer, gateRemote, "Enter")
                    end
                end
                return
            end
        end
    end

    -- 5. Auto Cajas de Regalo + Ladrones
    if Config.AutoGiftBoxes then
        local thief = FindNearestGiftThief(400)
        if thief then
            SetStatus("Eliminando ladron de regalo...")
            Polar._EventsHovering = true
            FightEnemyModel(thief, { hoverHeight = 14, useSkills = false })
            return
        end

        -- Esperar brevemente el spawn de ChristmasGiftMob (MOB_WINDUP = 0.7s) tras romper caja
        if State.LastBrokenBoxPos and (os.clock() - (State.LastBrokenBoxAt or 0)) <= (State.LastBrokenHadMob and 1.25 or 0.9) then
            if (hrp.Position - State.LastBrokenBoxPos).Magnitude <= 45 then
                SetStatus("Esperando ladron / drops de caja...")
                return
            end
        end

        local box, boxDist = FindNearestGiftBox(Config.OnlyNearBoxes and 1500 or math.huge)
        if box then
            SetStatus(string.format("Rompiendo caja de regalo (%.0f st)...", boxDist))
            if Polar._EventsHovering then
                Polar._EventsHovering = false
                ReleaseCombatHover()
            end
            HitGiftBox(box)
            return
        end
    end

    -- 6. Auto Chimeneas (Entregas a Santa)
    if Config.AutoChimneys then
        local spentAt = tonumber(LocalPlayer:GetAttribute("ChristmasDeliveriesSpent")) or 0
        local onCooldown = spentAt > GetServerNow()
        local left = (type(State.SantaStatus) == "table" and tonumber(State.SantaStatus.Left)) or nil

        if (onCooldown or left == 0) and Config.AutoRestockSanta then
            local owned = (type(State.SantaStatus) == "table" and tonumber(State.SantaStatus.Owned)) or 0
            if owned >= 10 and (os.clock() - State.LastRestockCall) > 8 then
                SetStatus("Canjeando 10 Stockings con Santa...")
                if not IsAtNorthPole() then EventsAPI.CallOfficialSleigh(true) end
                local santaCF = GetNPCOrFallbackCF("Santa Claus", CONST.SANTA_CF)
                MoveToCF(santaCF, { stopDistance = 8 })
                _, hrp = GetCharParts()
                if hrp and (hrp.Position - santaCF.Position).Magnitude <= 16 then
                    State.LastRestockCall = os.clock()
                    local santaRemote = GetRemote(CONST.SANTA_REMOTE)
                    if santaRemote and santaRemote:IsA("RemoteFunction") then
                        local ok = pcall(santaRemote.InvokeServer, santaRemote, "Restock")
                        if ok then PollRemoteState(true) end
                    end
                end
                return
            end
        end

        if not onCooldown and (left == nil or left > 0) then
            local mouth = FindBestOpenChimney(nil)
            if not mouth and not IsAtNorthPole() then
                SetStatus("Viajando a North Pole para chimeneas...")
                EventsAPI.CallOfficialSleigh(true)
                return
            end
            if mouth then
                if IsCharacterTransformed(char) then
                    SetStatus("Desactiva transformacion para entrar por chimenea")
                    return
                end
                SetStatus("Entrando en chimenea abierta...")
                local edgeCF = mouth.CFrame * CFrame.new(mouth.Size.X * 0.5 + 5.5, 4.5, 0)
                if (hrp.Position - mouth.Position).Magnitude > 16 then
                    MoveToCF(edgeCF, { stopDistance = 4 })
                    return
                end
                CancelMove()
                ReleaseCombatHover()
                -- Paso 1: colocar fuera del borde para activar u41 en ChimneyWatch
                hrp.AssemblyLinearVelocity = Vector3.zero
                hrp.CFrame = edgeCF
                task.wait(0.22)
                _, hrp, hum = GetCharParts()
                if not hrp or not hum or not mouth.Parent or mouth:GetAttribute("Open") ~= true then
                    return
                end
                -- Paso 2: descender por la boca para que ChimneyWatch active la secuencia oficial sin doble Jump
                local footH = (hum.RigType ~= Enum.HumanoidRigType.R6 and hum.HipHeight or 2) + hrp.Size.Y * 0.5
                local bottomCF = mouth.CFrame * CFrame.new(0, -mouth.Size.Y * 0.5, 0)
                State.ChimneyTransitionUntil = os.clock() + 3.8
                State.LastEnteredMouth = mouth
                State.LastEnteredAt = os.clock()
                hrp.CFrame = bottomCF * CFrame.new(0, footH + 0.35, 0)
                hrp.AssemblyLinearVelocity = Vector3.new(0, -10, 0)
                task.wait(0.95)
                if not IsIndoors() and not IsSceneCutsceneLocked(char, hrp) and mouth.Parent and mouth:GetAttribute("Open") == true then
                    local chimeRemote = GetRemote(CONST.CHIMNEY_REMOTE)
                    if chimeRemote and chimeRemote:IsA("RemoteEvent") then
                        pcall(chimeRemote.FireServer, chimeRemote, "ChimneyJump", mouth, GetServerNow())
                    end
                    task.wait(0.6)
                end
                return
            end
        end
    end

    -- 7. Auto Farm Mobs Cercanos (Candies)
    if Config.AutoCandyMobs then
        local mob = FindNearestRegularEnemy(1500)
        if mob then
            SetStatus("Farmando mobs cercanos (Candies)...")
            Polar._EventsHovering = true
            FightEnemyModel(mob, { hoverHeight = 14, useSkills = false })
            return
        end
    end

    if Polar._EventsHovering then
        Polar._EventsHovering = false
        ReleaseCombatHover()
    end
    SetStatus("Escaneando objetivo...")
end

-- ==============================================================================
-- 13. COMPRA EN TIENDA CANDY & FESTIVE GACHA
-- ==============================================================================
function EventsAPI.BuySelectedCandyItem()
    local selected = Config.SelectedShopEntry
    local item = nil
    for _, it in ipairs(State.ShopFlat) do
        if it.Label == selected then
            item = it
            break
        end
    end
    if not item then
        Notify("Tienda Candy", "Actualiza la tienda y selecciona un articulo valido.", 3)
        return
    end
    task.spawn(function()
        local res = InvokeCommF("Candies", "Buy", item.Tier, item.Index)
        if res == 1 then
            Notify("Tienda Candy", "Compra completada: " .. item.Name, 4)
            PollRemoteState(true)
        elseif res == 2 then
            Notify("Tienda Candy", "No tienes suficientes Candies para " .. item.Name, 3)
        elseif res == 3 then
            Notify("Tienda Candy", "Ya posees este articulo: " .. item.Name, 3)
        else
            Notify("Tienda Candy", "Respuesta servidor: " .. tostring(res), 3)
        end
    end)
end

function EventsAPI.CheckFestiveGacha()
    task.spawn(function()
        local rf = GetNetRemote("GachaNetworkRF", true)
        if not rf then
            Notify("Festive Gacha", "Remote GachaNetworkRF no encontrado.", 3)
            return
        end
        local ok, res = pcall(rf.InvokeServer, rf, {
            Context = "Check",
            BoxName = CONST.GACHA_BOX,
            SpokeNPC = CONST.GACHA_NPC,
        })
        if ok and type(res) == "table" then
            local keys = res.Keys and res.Keys.Silver and tonumber(res.Keys.Silver.Current) or 0
            local cdEnds = res.Cooldown and tonumber(res.Cooldown.TimeEnds)
            local cdText = (cdEnds and cdEnds > GetServerNow()) and FormatDuration(cdEnds - GetServerNow()) or "Listo"
            local errMsg = res.ErrorMessage and tostring(res.ErrorMessage) or "Disponible"
            local msg = string.format("Llaves Plata: %d | Cooldown: %s\nEstado: %s", keys, cdText, res.RequirementsMet and "Listo para tirar" or errMsg)
            if UI.ParaGacha then UI.ParaGacha:Set(msg) end
            Notify("Festive Gacha", res.RequirementsMet and "Listo para tirar." or errMsg, 3)
        else
            if UI.ParaGacha then UI.ParaGacha:Set("Estado: " .. tostring(res)) end
            Notify("Festive Gacha", "Respuesta: " .. tostring(res), 3)
        end
    end)
end

function EventsAPI.RollFestiveGacha()
    task.spawn(function()
        local _, hrp = GetCharParts()
        local gachaCF = GetGachaCF()
        if Config.AutoTPFestiveGacha and hrp and (hrp.Position - gachaCF.Position).Magnitude > 22 then
            Notify("Festive Gacha", "Viajando al Blox Fruit Gacha antes de tirar...", 3)
            EventsAPI.TeleportToGacha()
            task.wait(0.35)
        end
        local rf = GetNetRemote("GachaNetworkRF", true)
        if not rf then
            Notify("Festive Gacha", "Remote GachaNetworkRF no encontrado.", 3)
            return
        end
        local ok, res = pcall(rf.InvokeServer, rf, {
            Context = "Purchase",
            BoxName = CONST.GACHA_BOX,
            SpokeNPC = CONST.GACHA_NPC,
        })
        if ok and type(res) == "table" then
            local reward = res.Reward or res.Item or res.Result or res.Error or HttpService:JSONEncode(res)
            if UI.ParaGacha then UI.ParaGacha:Set("Ultimo tiro: " .. tostring(reward)) end
            Notify("Festive Gacha", tostring(reward), 4)
            PollRemoteState(true)
        else
            if UI.ParaGacha then UI.ParaGacha:Set("Resultado: " .. tostring(res)) end
            Notify("Festive Gacha", tostring(res), 4)
        end
    end)
end

-- ==============================================================================
-- 14. INTERFAZ POLAR HUB ("Events" TAB)
-- ==============================================================================
local function BuildUI()
    local Window = Polar.Window or getgenv().PolarWindow
    if not Window or type(Window.MakeTab) ~= "function" then
        warn("[Polar Events] Polar.Window no disponible; modulo cargado en modo API.")
        return
    end

    local Tab = Window:MakeTab({ Title = "Events", LayoutOrder = 37 })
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
            Tab.Btn.LayoutOrder = 37
        end
        if Window.TabScroll then
            Window.TabScroll.ScrollingDirection = Enum.ScrollingDirection.X
            local layout = Window.TabScroll:FindFirstChildOfClass("UIListLayout")
            if layout then
                Window.TabScroll.CanvasSize = UDim2.new(0, math.max(0, layout.AbsoluteContentSize.X + 14), 0, 0)
            end
        end
    end)

    Polar.TabEvents = Tab
    getgenv().PolarTabEvents = Tab

    -- Remove previous CHRISTMAS 2026 sub-category on hot-reload to avoid duplicates
    if Tab._Sections then
        for i = #Tab._Sections, 1, -1 do
            local oldSub = Tab._Sections[i]
            if oldSub and oldSub.IsSubCategory and oldSub.Name == "CHRISTMAS 2026" then
                if oldSub.Sentinel and oldSub.Sentinel.Parent then
                    pcall(function() oldSub.Sentinel:Destroy() end)
                end
                table.remove(Tab._Sections, i)
            end
        end
    end

    local XmasTab = (type(Tab.AddSubCategory) == "function")
        and Tab:AddSubCategory({
            Title = "CHRISTMAS 2026",
            Desc = "Gifts, chimneys, Santa & Krampus",
        })
        or Tab

    -- COLUMNA 1: RADAR NAVIDAD 2026
    local SecRadar = XmasTab:AddSection("Navidad 2026 - Radar")
    UI.ParaStatus = SecRadar:AddParagraph({ Title = "Estado y Timers", Text = "Escaneando evento..." })
    UI.ParaProgress = SecRadar:AddParagraph({ Title = "Progreso e Inventario", Text = "Consultando servidor..." })

    SecRadar:AddToggle({
        Name = "Radar en Tiempo Real",
        Default = Config.RadarEnabled,
        Callback = function(v)
            Config.RadarEnabled = v
            if v then PollRemoteState(true) end
        end,
    })
    SecRadar:AddButton({
        Name = "Actualizar Estado Ahora",
        Callback = function()
            PollRemoteState(true)
            UpdateRadarUI()
            Notify("Eventos", "Estado de Navidad 2026 actualizado.", 2)
        end,
    })

    -- COLUMNA 2: TELEPORT OFICIAL (TRINEO) & NPCs
    local SecTP = XmasTab:AddSection("Teleports Oficiales (Navidad)")
    SecTP:AddButton({
        Name = "Santa Sleigh TP",
        Callback = function()
            task.spawn(EventsAPI.CallOfficialSleigh, false)
        end,
    })
    SecTP:AddDropdown({
        Name = "Destino Rapido",
        Options = {
            "PresentPad (Regalo Gigante)",
            "Santa Claus",
            "Tree Elf (Krampus)",
            "Portal Krampus Gate",
            "Chimenea Abierta Cercana",
            "Caja de Regalo Cercana",
            "Magic Elf (Shop 1)",
            "Greedy Elf (Shop 2)",
            "Santa Claws (Shop 3)",
        },
        Default = Config.SelectedDestination,
        Callback = function(v)
            Config.SelectedDestination = v
        end,
    })
    SecTP:AddButton({
        Name = "Ir al Destino",
        Callback = function()
            task.spawn(EventsAPI.TeleportDestination, Config.SelectedDestination)
        end,
    })
    SecTP:AddButton({
        Name = "Canjear Stockings",
        Callback = function()
            task.spawn(function()
                if not IsAtNorthPole() then EventsAPI.CallOfficialSleigh(true) end
                local santaCF = GetNPCOrFallbackCF("Santa Claus", CONST.SANTA_CF)
                MoveToCF(santaCF, { stopDistance = 8 })
                task.wait(0.25)
                local santaRemote = GetRemote(CONST.SANTA_REMOTE)
                if santaRemote and santaRemote:IsA("RemoteFunction") then
                    local ok, res = pcall(santaRemote.InvokeServer, santaRemote, "Restock")
                    Notify("Santa Claus", ok and ("Resultado: " .. tostring(res)) or "Error al canjear", 3)
                    PollRemoteState(true)
                end
            end)
        end,
    })

    local function syncXmasIntent()
        getgenv()._PolarForgeWantXmas = (Config.AutoGiftBoxes or Config.AutoChimneys or Config.AutoCandyMobs or Config.AutoGiantPresent or Config.AutoKrampusBoss) == true
    end

    -- COLUMNA 1: AUTO FARM NAVIDAD 2026
    local SecFarm = XmasTab:AddSection("Auto Farm Navidad 2026")
    SecFarm:AddToggle({
        Name = "Auto Gift Boxes",
        Default = Config.AutoGiftBoxes,
        Callback = function(v)
            Config.AutoGiftBoxes = v
            syncXmasIntent()
            if not v then CancelMove(); ReleaseCombatHover() end
        end,
    })
    SecFarm:AddToggle({
        Name = "Solo Cajas Cercanas",
        Default = Config.OnlyNearBoxes,
        Callback = function(v) Config.OnlyNearBoxes = v end,
    })
    SecFarm:AddToggle({
        Name = "Auto Chimeneas",
        Default = Config.AutoChimneys,
        Callback = function(v)
            Config.AutoChimneys = v
            syncXmasIntent()
            if v then PollRemoteState(true) else CancelMove() end
        end,
    })
    SecFarm:AddToggle({
        Name = "Auto Restock Santa",
        Default = Config.AutoRestockSanta,
        Callback = function(v) Config.AutoRestockSanta = v end,
    })
    SecFarm:AddToggle({
        Name = "Auto Escena Interior",
        Default = Config.AutoCompleteIndoors,
        Callback = function(v) Config.AutoCompleteIndoors = v end,
    })
    SecFarm:AddToggle({
        Name = "Auto Drops Candies",
        Default = Config.AutoCollectSpills,
        Callback = function(v) Config.AutoCollectSpills = v end,
    })
    SecFarm:AddToggle({
        Name = "Auto Candy Mobs",
        Default = Config.AutoCandyMobs,
        Callback = function(v)
            Config.AutoCandyMobs = v
            syncXmasIntent()
            if not v then CancelMove(); ReleaseCombatHover() end
        end,
    })

    -- COLUMNA 2: REGALO GIGANTE & KRAMPUS BOSS
    local SecBoss = XmasTab:AddSection("Regalo Gigante & Krampus Boss")
    SecBoss:AddToggle({
        Name = "Auto Regalo Gigante",
        Default = Config.AutoGiantPresent,
        Callback = function(v)
            Config.AutoGiantPresent = v
            syncXmasIntent()
        end,
    })
    SecBoss:AddToggle({
        Name = "Auto Krampus Boss",
        Default = Config.AutoKrampusBoss,
        Callback = function(v)
            Config.AutoKrampusBoss = v
            syncXmasIntent()
            if not v then CancelMove(); ReleaseCombatHover() end
        end,
    })
    SecBoss:AddToggle({
        Name = "Auto Invocar Krampus",
        Default = Config.AutoSummonKrampus,
        Callback = function(v) Config.AutoSummonKrampus = v end,
    })
    SecBoss:AddToggle({
        Name = "Auto Portal Krampus",
        Default = Config.AutoEnterKrampusGate,
        Callback = function(v) Config.AutoEnterKrampusGate = v end,
    })
    SecBoss:AddToggle({
        Name = "Refugio Blizzard",
        Default = Config.AutoBlizzardShelter,
        Callback = function(v) Config.AutoBlizzardShelter = v end,
    })
    SecBoss:AddToggle({
        Name = "Skills vs Krampus",
        Default = Config.UseSkillsOnKrampus,
        Callback = function(v) Config.UseSkillsOnKrampus = v end,
    })
    SecBoss:AddButton({
        Name = "Invocar Krampus",
        Callback = function()
            task.spawn(function()
                if not IsAtNorthPole() then EventsAPI.CallOfficialSleigh(true) end
                local elfCF = GetTreeElfCF()
                MoveToCF(elfCF, { stopDistance = 8 })
                task.wait(0.25)
                local elfRemote = GetRemote(CONST.TREE_ELF_REMOTE)
                if elfRemote and elfRemote:IsA("RemoteFunction") then
                    local ok, res = pcall(elfRemote.InvokeServer, elfRemote, "Summon")
                    Notify("Tree Elf", ok and ("Resultado: " .. tostring(res)) or "Error al invocar", 3)
                    PollRemoteState(true)
                end
            end)
        end,
    })
    SecBoss:AddButton({
        Name = "Entrar Portal Krampus",
        Callback = function()
            task.spawn(function()
                if not IsAtNorthPole() then EventsAPI.CallOfficialSleigh(true) end
                local gateCF = GetKrampusGateCF()
                MoveToCF(gateCF, { stopDistance = 5 })
                task.wait(0.2)
                local gateRemote = GetRemote(CONST.KRAMPUS_GATE_REMOTE)
                if gateRemote and gateRemote:IsA("RemoteEvent") then
                    pcall(gateRemote.FireServer, gateRemote, "Enter")
                    Notify("Krampus Gate", "Peticion de entrada enviada.", 3)
                end
            end)
        end,
    })

    -- COLUMNA 1: TIENDA DE CANDIES
    local SecShop = XmasTab:AddSection("Tienda Candy (Navidad)")
    UI.ParaShop = SecShop:AddParagraph({ Title = "Balance Candy", Text = "Cargando catalogo..." })
    SecShop:AddButton({
        Name = "Actualizar Tienda Candy",
        Callback = function()
            PollRemoteState(true)
            Notify("Tienda Candy", "Consultando catalogo...", 2)
        end,
    })
    UI.DropShop = SecShop:AddDropdown({
        Name = "Articulo / Buff Candy",
        Options = { "Presiona Actualizar Tienda Candy" },
        Default = "Presiona Actualizar Tienda Candy",
        Callback = function(v)
            Config.SelectedShopEntry = v
        end,
    })
    SecShop:AddButton({
        Name = "Comprar Seleccionado",
        Callback = function()
            EventsAPI.BuySelectedCandyItem()
        end,
    })

    -- COLUMNA 2: FESTIVE GACHA (WINTER 2026)
    local SecGacha = XmasTab:AddSection("Festive Gacha (Winter 2026)")
    UI.ParaGacha = SecGacha:AddParagraph({ Title = "Estado Festive Gacha", Text = "Presiona Consultar para ver estado/pity." })
    SecGacha:AddToggle({
        Name = "Auto TP a Gacha",
        Default = Config.AutoTPFestiveGacha,
        Callback = function(v) Config.AutoTPFestiveGacha = v end,
    })
    SecGacha:AddButton({
        Name = "Ir a Fruit Gacha",
        Callback = function()
            task.spawn(EventsAPI.TeleportToGacha)
        end,
    })
    SecGacha:AddButton({
        Name = "Check Festive Gacha",
        Callback = function()
            EventsAPI.CheckFestiveGacha()
        end,
    })
    SecGacha:AddButton({
        Name = "Roll Festive Gacha",
        Callback = function()
            EventsAPI.RollFestiveGacha()
        end,
    })

    -- COLUMNA 1: ESP MAPA COMPLETO (NAVIDAD 2026)
    local SecESP = XmasTab:AddSection("ESP Mapa Completo (Navidad)")
    UI.ParaESP = SecESP:AddParagraph({ Title = "Resumen ESP Mapa", Text = "Escaneando todo el mapa..." })
    SecESP:AddToggle({
        Name = "ESP Cajas Regalo",
        Default = Config.ESPBoxes,
        Callback = function(v)
            Config.ESPBoxes = v
            StepESP()
            UpdateRadarUI()
        end,
    })
    SecESP:AddToggle({
        Name = "ESP Todo Navidad",
        Default = Config.ESPEnabled,
        Callback = function(v)
            Config.ESPEnabled = v
            StepESP()
            UpdateRadarUI()
        end,
    })
    SecESP:AddDropdown({
        Name = "Capas ESP Todo",
        Multi = true,
        Options = {
            "Cajas de Regalo",
            "Chimeneas Abiertas",
            "Ladrones de Regalo",
            "Drops / Candies",
            "Regalo Gigante",
            "Krampus / Portal / Blizzard",
            "NPCs / Tiendas / Gacha",
            "Mobs Navidad",
        },
        Default = {
            "Cajas de Regalo",
            "Chimeneas Abiertas",
            "Ladrones de Regalo",
            "Drops / Candies",
            "Regalo Gigante",
            "Krampus / Portal / Blizzard",
            "NPCs / Tiendas / Gacha",
            "Mobs Navidad",
        },
        Callback = function(selectedMap)
            Config.ESPLayers = selectedMap
            if IsESPAnyEnabled() then
                StepESP()
                UpdateRadarUI()
            end
        end,
    })
    SecESP:AddToggle({
        Name = "Trazadores ESP (Lineas)",
        Default = Config.ESPTracers,
        Callback = function(v)
            Config.ESPTracers = v
            if IsESPAnyEnabled() then StepESP() end
        end,
    })
end

-- ==============================================================================
-- 15. CONEXIONES, BUCLE Y TEARDOWN SEGURO
-- ==============================================================================
local function SetupConnections()
    local chimneyRemote = GetRemote(CONST.CHIMNEY_REMOTE)
    if chimneyRemote and chimneyRemote:IsA("RemoteEvent") then
        local conn = chimneyRemote.OnClientEvent:Connect(function(cmd, a1, a2, a3, a4, a5)
            if not IsAlive() then return end
            if cmd == "ChimneyRest" and typeof(a1) == "Instance" and a1:IsA("BasePart") then
                State.CooldownChimneys[a1] = (type(a2) == "number" and a2) or (GetServerNow() + 60)
            elseif cmd == "ChimneyArrive" then
                if a1 == "Ride" then
                    State.ChimneyTransitionUntil = os.clock() + 2.6
                    State.FinishCF = nil
                    table.clear(State.ActiveRings)
                    State.PendingHouse = nil
                    State.RichManOrigin = nil
                    State.DecoyTrackedModel = nil
                    State.DecoyLastModels = nil
                elseif a1 == "Pop" then
                    State.ChimneyTransitionUntil = 0
                    State.CurrentHouse = nil
                    State.FinishCF = nil
                    table.clear(State.ActiveRings)
                    State.PendingHouse = nil
                end
            elseif cmd == "ChimneyLeave" then
                State.ChimneyTransitionUntil = os.clock() + 2.2
                State.FinishCF = nil
                table.clear(State.ActiveRings)
                State.PendingHouse = nil
            elseif cmd == "ChimneyCancel" then
                State.ChimneyTransitionUntil = 0
                if State.LastEnteredMouth and (os.clock() - (State.LastEnteredAt or 0)) < 6 then
                    State.CooldownChimneys[State.LastEnteredMouth] = GetServerNow() + 20
                end
            elseif cmd == "RoomScene" then
                if a1 == "Ring" and a2 ~= nil then
                    if type(a3) == "table" and typeof(a3.Spot) == "CFrame" then
                        State.ActiveRings[a2] = {
                            id = a2,
                            spotCF = a3.Spot,
                            floorY = a3.Spot.Position.Y,
                            radius = tonumber(a4) or 7,
                        }
                    else
                        State.ActiveRings[a2] = nil
                    end
                elseif a1 == "Free" then
                    State.ChimneyTransitionUntil = 0
                    if State.PendingHouse and (State.PendingHouse.cue == "Say" or State.PendingHouse.cue == "Reply") then
                        State.PendingHouse = nil
                    end
                elseif a1 == "Give" or a1 == "Unwrap" then
                    if State.PendingHouse and (State.PendingHouse.cue == "Say" or State.PendingHouse.cue == "Reply") then
                        State.PendingHouse = nil
                    end
                elseif a1 == "Finish" and typeof(a2) == "CFrame" then
                    State.FinishCF = a2
                elseif a1 == "End" then
                    State.CurrentHouse = nil
                    State.FinishCF = nil
                    table.clear(State.ActiveRings)
                    State.PendingHouse = nil
                    State.RichManOrigin = nil
                    State.DecoyTrackedModel = nil
                    State.DecoyLastModels = nil
                    State.SnowballFightUntil = 0
                end
            elseif cmd == "RoomHouse" and type(a1) == "string" then
                State.CurrentHouse = a1
                if type(a3) == "number" then
                    State.PendingHouse = {
                        house = a1,
                        cue = a2,
                        token = a3,
                        args = { a4, a5 },
                        receivedAt = os.clock(),
                    }
                end
                if a1 == "RichMan" and a2 == "Open" and typeof(a5) == "CFrame" then
                    State.RichManOrigin = a5
                elseif a1 == "Decoy" then
                    if (a2 == "Take" or a2 == "Put" or a2 == "Squeeze") and typeof(a4) == "Instance" then
                        State.DecoyTrackedModel = a4
                    elseif (a2 == "Rob" or a2 == "Spill") and typeof(a4) == "Instance" and State.DecoyTrackedModel == a4 then
                        State.DecoyTrackedModel = nil
                    elseif a2 == "Pick" and type(a4) == "table" then
                        State.DecoyLastModels = a4
                    end
                elseif a1 == "SnowballFight" then
                    if a2 == "Muster" or a2 == "Battle" or a2 == "Hits" then
                        State.SnowballFightUntil = os.clock() + (tonumber(a4) or 8)
                    elseif a2 == "Cease" or a2 == "Stop" then
                        State.SnowballFightUntil = 0
                    end
                end
            end
        end)
        table.insert(State.Connections, conn)
    end

    if RunService and RunService.RenderStepped then
        local renderConn = RunService.RenderStepped:Connect(function()
            if not IsAlive() or not State.Running then return end
            RenderESPFrame()
        end)
        table.insert(State.Connections, renderConn)
    end
end

getgenv()._PolarEventsCleanup = function()
    State.Running = false
    for _, conn in ipairs(State.Connections) do
        pcall(function() conn:Disconnect() end)
    end
    table.clear(State.Connections)
    table.clear(State.ActiveRings)
    table.clear(State.ClaimCooldown)
    table.clear(State.ModuleCache)
    ClearAllESP()
    if Polar._EventsHovering then
        Polar._EventsHovering = false
        ReleaseCombatHover()
    end
    if Polar.AutoFarmPaused == "Events" then
        Polar.AutoFarmPaused = nil
    end
end

BuildUI()
SetupConnections()
PollRemoteState(true)

task.spawn(function()
    local lastUI, lastESP, lastErrLog = 0, 0, 0
    while IsAlive() and State.Running do
        local now = os.clock()
        if Config.RadarEnabled then
            PollRemoteState(false)
            if now - lastUI >= 0.75 then
                lastUI = now
                pcall(UpdateRadarUI)
            end
        end
        if now - lastESP >= 0.45 then
            lastESP = now
            pcall(StepESP)
        end
        local okStep, errStep = pcall(StepEventsAutomation)
        if not okStep then
            State.LastStepError = tostring(errStep)
            if now - lastErrLog >= 5 then
                lastErrLog = now
                warn("[Polar Events] Step error: " .. tostring(errStep))
                if Polar and Polar.Diagnostics and type(Polar.Diagnostics.LogError) == "function" then
                    pcall(Polar.Diagnostics.LogError, Polar.Diagnostics, "PolarEvents.Step", errStep, "Events", "ERROR")
                elseif Polar and Polar.Diagnostics and type(Polar.Diagnostics.ErrorLog) == "table" then
                    table.insert(Polar.Diagnostics.ErrorLog, "[Events] " .. tostring(errStep))
                end
            end
        end
        task.wait(0.2)
    end
end)

EventsAPI.Config = Config
EventsAPI.State = State
EventsAPI.RefreshESP = StepESP
Polar.Events = EventsAPI
getgenv().PolarEvents = EventsAPI

if Polar.Forge and type(Polar.Forge.Register) == "function" then
    local _savedXmas = nil
    Polar.Forge:Register({
        id = "events_xmas",
        name = "Christmas 2026",
        category = "Events",
        seas = { 1, 2, 3 },
        priority = 72,
        needs = { body = true, haki = true },
        isEnabled = function()
            return IsAlive() and State.Running and getgenv()._PolarForgeWantXmas == true
        end,
        onYield = function()
            _savedXmas = {
                AutoGiftBoxes = Config.AutoGiftBoxes,
                AutoChimneys = Config.AutoChimneys,
                AutoCandyMobs = Config.AutoCandyMobs,
                AutoGiantPresent = Config.AutoGiantPresent,
                AutoKrampusBoss = Config.AutoKrampusBoss,
            }
            Config.AutoGiftBoxes = false
            Config.AutoChimneys = false
            Config.AutoCandyMobs = false
            Config.AutoGiantPresent = false
            Config.AutoKrampusBoss = false
            CancelMove()
            ReleaseCombatHover()
        end,
        onResume = function()
            if getgenv()._PolarForgeWantXmas and _savedXmas then
                for k, v in pairs(_savedXmas) do Config[k] = v end
            end
            _savedXmas = nil
        end,
        stop = function()
            getgenv()._PolarForgeWantXmas = false
            _savedXmas = nil
            Config.AutoGiftBoxes = false
            Config.AutoChimneys = false
            Config.AutoCandyMobs = false
            Config.AutoGiantPresent = false
            Config.AutoKrampusBoss = false
            CancelMove()
            ReleaseCombatHover()
        end,
    })
end

return EventsAPI
