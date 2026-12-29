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
    ESPEnabled = false,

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
    LastRingClick = 0,
    LastDlgClick = 0,
    IndoorsStartedAt = 0,
    CooldownChimneys = {}, -- [BasePart] = expireServerTime
    Connections = {},
    ESPObjects = {}, -- [Instance] = { Highlight?, Billboard?, Label? }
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

local function IsIndoors()
    local char = LocalPlayer.Character
    if not char then return false end
    local ok, res = pcall(CollectionService.HasTag, CollectionService, char, CONST.INDOORS_TAG)
    return ok and res == true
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
    if IsIndoors() then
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
        pcall(Polar.Combat.ReleaseHover, Polar.Combat)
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

    CancelMove()
    local sleighRemote = GetRemote(CONST.SLEIGH_REMOTE)
    if sleighRemote and sleighRemote:IsA("RemoteEvent") then
        if now - State.LastSleighCall < 2.0 then
            return false
        end
        State.LastSleighCall = now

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

    Notify("Eventos", "Usando fallback TeleportToSpawn -> Christmas...", 3)
    InvokeCommF("TeleportToSpawn", "Christmas")
    return IsAtNorthPole()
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
    local boxes = workspace:FindFirstChild(CONST.GIFT_FOLDER)
    if boxes then
        for _, m in ipairs(boxes:GetChildren()) do
            if m:IsA("Model") and m:GetAttribute("GiftBoxState") ~= "Broken" then
                idleBoxes = idleBoxes + 1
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
    return idleBoxes, thieves, openMouths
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

    local boxesCnt, thievesCnt, mouthsCnt = CountGiftBoxesAndThieves()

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

    local function scanTag(tagName)
        for _, folder in ipairs(CollectionService:GetTagged(tagName)) do
            if not seenFolder[folder] and folder:IsDescendantOf(workspace) then
                seenFolder[folder] = true
                local owner = folder:GetAttribute("SpillOwner")
                if owner == nil or owner == LocalPlayer.UserId then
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
                                local d = (restPos - hrp.Position).Magnitude
                                if d <= (maxDist or 350) then
                                    table.insert(found, {
                                        folder = folder,
                                        folderName = folder.Name,
                                        id = pieceId,
                                        pos = restPos,
                                        dist = d,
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
            _, hrp = GetCharParts()
            if hrp then
                local flat = Vector3.new(item.pos.X - hrp.Position.X, 0, item.pos.Z - hrp.Position.Z).Magnitude
                local dy = math.abs(item.pos.Y - hrp.Position.Y)
                if flat <= reach + 2 and dy <= CONST.SPILL_REACH.Height then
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
        MoveToCF(desiredCF, { stopDistance = 8 })
    elseif Polar and Polar.Combat and type(Polar.Combat.MaintainHover) == "function" then
        pcall(Polar.Combat.MaintainHover, Polar.Combat, ePart, hoverH, { owner = "events", preventFallState = true })
    else
        hrp.CFrame = desiredCF
    end

    if Polar and Polar.Combat and type(Polar.Combat.ExecuteAttack) == "function" then
        pcall(Polar.Combat.ExecuteAttack, Polar.Combat, model, ePart, {
            owner = "events",
            hoverHeight = hoverH,
            useSkills = opts.useSkills == true,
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
    return true
end

-- ==============================================================================
-- 9. CHIMENEAS E INDOORS (Santa + RoomRings + DialogueController)
-- ==============================================================================
local function FindBestOpenChimney(maxDist)
    local _, hrp = GetCharParts()
    if not hrp then return nil, math.huge end
    local now = GetServerNow()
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

local function AdvanceIndoorsScene()
    local now = os.clock()

    -- 1. Si existe un ChristmasTalkRings activo, moverse al anillo y enviar clic/tap tras entrar
    local talkFolder = workspace:FindFirstChild("ChristmasTalkRings")
    if talkFolder then
        local _, hrp = GetCharParts()
        for _, child in ipairs(talkFolder:GetChildren()) do
            if child:IsA("BasePart") and child.Name == "TalkHint" and hrp then
                local pos = child.Position
                if (hrp.Position - pos).Magnitude > 6 then
                    MoveToCF(CFrame.new(pos + Vector3.new(0, 2, 0)), { stopDistance = 3 })
                    task.wait(0.2)
                elseif now - State.LastRingClick >= 0.65 then
                    State.LastRingClick = now
                    pcall(function()
                        VirtualInputManager:SendMouseButtonEvent(400, 300, 0, true, game, 1)
                        task.wait(0.05)
                        VirtualInputManager:SendMouseButtonEvent(400, 300, 0, false, game, 1)
                    end)
                end
                break
            end
        end
    end

    -- 2. Avanzar dialogos / opciones de RoomScene cuando estamos adentro (ChristmasIndoors)
    if now - State.LastDlgClick < 0.35 then return end
    local pg = LocalPlayer:FindFirstChildOfClass("PlayerGui")
    if not pg then return end

    local main = pg:FindFirstChild("Main")
    local legacyDlg = main and main:FindFirstChild("Dialogue")
    if legacyDlg and legacyDlg.Visible then
        local opt1 = legacyDlg:FindFirstChild("Option1") or legacyDlg:FindFirstChild("Next")
        if opt1 and opt1:IsA("GuiButton") and opt1.Visible then
            State.LastDlgClick = now
            pcall(function()
                if firesignal then
                    firesignal(opt1.MouseButton1Click)
                    firesignal(opt1.Activated)
                end
            end)
            return
        end
    end

    for _, gui in ipairs(pg:GetDescendants()) do
        if gui:IsA("TextButton") and gui.Visible and gui.Active then
            local up = gui:FindFirstAncestorWhichIsA("ScreenGui")
            local upName = up and up.Name:lower() or ""
            if upName:find("dialogue") then
                local txt = (gui.Text or ""):lower()
                if txt ~= "cancel" and txt ~= "close" and txt ~= "x" and txt ~= "no" then
                    State.LastDlgClick = now
                    pcall(function()
                        if firesignal then
                            firesignal(gui.MouseButton1Click)
                            firesignal(gui.Activated)
                        end
                    end)
                    break
                end
            end
        end
    end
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
                local testPos = crystalPos + windUnit * 16 + Vector3.new(0, 2, 0)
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
-- 11. ESP NAVIDAD 2026
-- ==============================================================================
local function ClearAllESP()
    for _, entry in pairs(State.ESPObjects) do
        if entry.Highlight then pcall(entry.Highlight.Destroy, entry.Highlight) end
        if entry.Billboard then pcall(entry.Billboard.Destroy, entry.Billboard) end
    end
    table.clear(State.ESPObjects)
end

local function EnsureESP(targetInst, titleText, color)
    if not targetInst or not targetInst.Parent then return end
    local entry = State.ESPObjects[targetInst]
    if entry and entry.Highlight and entry.Highlight.Parent then
        entry.Highlight.FillColor = color
        entry.Highlight.OutlineColor = color
        if entry.Label then entry.Label.Text = titleText end
        return
    end

    local hl = Instance.new("Highlight")
    hl.Name = "PolarEventESP"
    hl.FillColor = color
    hl.OutlineColor = color
    hl.FillTransparency = 0.65
    hl.OutlineTransparency = 0
    hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
    hl.Adornee = targetInst
    hl.Parent = targetInst

    local adorneePart = targetInst:IsA("BasePart") and targetInst
        or (targetInst:IsA("Model") and (targetInst.PrimaryPart or targetInst:FindFirstChildWhichIsA("BasePart")))

    local bb, lbl
    if adorneePart then
        bb = Instance.new("BillboardGui")
        bb.Name = "PolarEventESPBillboard"
        bb.Size = UDim2.new(0, 140, 0, 34)
        bb.StudsOffset = Vector3.new(0, 4.5, 0)
        bb.AlwaysOnTop = true
        bb.Adornee = adorneePart
        bb.Parent = adorneePart

        lbl = Instance.new("TextLabel")
        lbl.Size = UDim2.new(1, 0, 1, 0)
        lbl.BackgroundTransparency = 1
        lbl.Font = Enum.Font.GothamBold
        lbl.TextSize = 12
        lbl.TextColor3 = color
        lbl.TextStrokeTransparency = 0.2
        lbl.Text = titleText
        lbl.Parent = bb
    end

    State.ESPObjects[targetInst] = { Highlight = hl, Billboard = bb, Label = lbl }
end

local function StepESP()
    if not Config.ESPEnabled then
        if next(State.ESPObjects) ~= nil then ClearAllESP() end
        return
    end

    local _, hrp = GetCharParts()
    local myPos = hrp and hrp.Position
    local aliveSet = {}

    local boxes = workspace:FindFirstChild(CONST.GIFT_FOLDER)
    if boxes then
        for _, m in ipairs(boxes:GetChildren()) do
            if m:IsA("Model") and m:GetAttribute("GiftBoxState") ~= "Broken" then
                aliveSet[m] = true
                local d = myPos and math.floor((m:GetPivot().Position - myPos).Magnitude) or 0
                EnsureESP(m, string.format("Caja Regalo (%dm)", d), Color3.fromRGB(255, 200, 75))
            end
        end
    end

    for _, mouth in ipairs(CollectionService:GetTagged(CONST.CHIMNEY_TAG)) do
        if mouth:IsA("BasePart") and mouth:IsDescendantOf(workspace) and mouth:GetAttribute("Open") == true then
            aliveSet[mouth] = true
            local d = myPos and math.floor((mouth.Position - myPos).Magnitude) or 0
            EnsureESP(mouth, string.format("Chimenea Abierta (%dm)", d), Color3.fromRGB(95, 235, 255))
        end
    end

    for _, thief in ipairs(CollectionService:GetTagged(CONST.GIFT_MOB_TAG)) do
        if thief:IsDescendantOf(workspace) then
            local hum = thief:FindFirstChildOfClass("Humanoid")
            if hum and hum.Health > 0 then
                aliveSet[thief] = true
                local d = myPos and math.floor((thief:GetPivot().Position - myPos).Magnitude) or 0
                EnsureESP(thief, string.format("Ladron Regalo (%dm)", d), Color3.fromRGB(255, 85, 95))
            end
        end
    end

    for inst, entry in pairs(State.ESPObjects) do
        if not aliveSet[inst] or not inst.Parent then
            if entry.Highlight then pcall(entry.Highlight.Destroy, entry.Highlight) end
            if entry.Billboard then pcall(entry.Billboard.Destroy, entry.Billboard) end
            State.ESPObjects[inst] = nil
        end
    end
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
    local _, hrp = GetCharParts()
    if not hrp then
        SetStatus("Esperando personaje...")
        return
    end

    local anyEnabled = Config.AutoGiftBoxes or Config.AutoChimneys or Config.AutoCandyMobs
        or Config.AutoGiantPresent or Config.AutoKrampusBoss or Config.AutoCollectSpills

    if not anyEnabled then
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

    Polar.AutoFarmPaused = "Events"

    -- 1. Manejo automatico dentro de casas (Chimeneas)
    if IsIndoors() then
        CancelMove()
        if State.IndoorsStartedAt == 0 then
            State.IndoorsStartedAt = os.clock()
        end
        SetStatus("Entregando regalo dentro de casa...")
        if Config.AutoCompleteIndoors then
            AdvanceIndoorsScene()
        end
        return
    else
        State.IndoorsStartedAt = 0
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
    if Config.AutoCollectSpills then
        local spills = FindUnclaimedSpills(260)
        if #spills > 0 then
            SetStatus(string.format("Recogiendo recompensas (%d)...", #spills))
            ClaimSpillList(spills)
            return
        end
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
                MoveToCF(gateCF, { stopDistance = 5 })
                _, hrp = GetCharParts()
                if hrp and (hrp.Position - gateCF.Position).Magnitude <= 16 then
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
                SetStatus("Entrando en chimenea abierta...")
                local aboveCF = mouth.CFrame * CFrame.new(0, 7, 0)
                local dropCF = mouth.CFrame * CFrame.new(0, 1.5, 0)
                MoveToCF(aboveCF, { stopDistance = 4 })
                _, hrp = GetCharParts()
                if hrp and (hrp.Position - aboveCF.Position).Magnitude <= 10 then
                    hrp.AssemblyLinearVelocity = Vector3.zero
                    hrp.CFrame = dropCF
                    local chimeRemote = GetRemote(CONST.CHIMNEY_REMOTE)
                    if chimeRemote and chimeRemote:IsA("RemoteEvent") then
                        pcall(chimeRemote.FireServer, chimeRemote, "ChimneyJump", mouth, GetServerNow())
                    end
                    task.wait(0.35)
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

    -- COLUMNA 1: RADAR NAVIDAD 2026
    local SecRadar = Tab:AddSection("Navidad 2026 - Radar")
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
    local SecTP = Tab:AddSection("Teleports Oficiales (Navidad)")
    SecTP:AddButton({
        Name = "TP Oficial Isla Navidad (Trineo Santa)",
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
        Name = "Ir al Destino Seleccionado",
        Callback = function()
            task.spawn(EventsAPI.TeleportDestination, Config.SelectedDestination)
        end,
    })
    SecTP:AddButton({
        Name = "Canjear 10 Stockings con Santa",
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

    -- COLUMNA 1: AUTO FARM NAVIDAD 2026
    local SecFarm = Tab:AddSection("Auto Farm Navidad 2026")
    SecFarm:AddToggle({
        Name = "Auto Cajas Regalo + Ladrones",
        Default = Config.AutoGiftBoxes,
        Callback = function(v)
            Config.AutoGiftBoxes = v
            if not v then CancelMove(); ReleaseCombatHover() end
        end,
    })
    SecFarm:AddToggle({
        Name = "Solo Cajas Cercanas (< 1500 st)",
        Default = Config.OnlyNearBoxes,
        Callback = function(v) Config.OnlyNearBoxes = v end,
    })
    SecFarm:AddToggle({
        Name = "Auto Entregar Chimeneas",
        Default = Config.AutoChimneys,
        Callback = function(v)
            Config.AutoChimneys = v
            if v then PollRemoteState(true) else CancelMove() end
        end,
    })
    SecFarm:AddToggle({
        Name = "Auto Canjear Stockings (Santa)",
        Default = Config.AutoRestockSanta,
        Callback = function(v) Config.AutoRestockSanta = v end,
    })
    SecFarm:AddToggle({
        Name = "Auto Completar Escena Interior",
        Default = Config.AutoCompleteIndoors,
        Callback = function(v) Config.AutoCompleteIndoors = v end,
    })
    SecFarm:AddToggle({
        Name = "Auto Recoger Drops / Candies",
        Default = Config.AutoCollectSpills,
        Callback = function(v) Config.AutoCollectSpills = v end,
    })
    SecFarm:AddToggle({
        Name = "Auto Farm Mobs Cercanos (Candies)",
        Default = Config.AutoCandyMobs,
        Callback = function(v)
            Config.AutoCandyMobs = v
            if not v then CancelMove(); ReleaseCombatHover() end
        end,
    })
    SecFarm:AddToggle({
        Name = "ESP Cajas / Chimeneas / Ladrones",
        Default = Config.ESPEnabled,
        Callback = function(v)
            Config.ESPEnabled = v
            if not v then ClearAllESP() end
        end,
    })

    -- COLUMNA 2: REGALO GIGANTE & KRAMPUS BOSS
    local SecBoss = Tab:AddSection("Regalo Gigante & Krampus Boss")
    SecBoss:AddToggle({
        Name = "Auto Ir al Regalo Gigante (Hora)",
        Default = Config.AutoGiantPresent,
        Callback = function(v) Config.AutoGiantPresent = v end,
    })
    SecBoss:AddToggle({
        Name = "Auto Farm Krampus Boss",
        Default = Config.AutoKrampusBoss,
        Callback = function(v)
            Config.AutoKrampusBoss = v
            if not v then CancelMove(); ReleaseCombatHover() end
        end,
    })
    SecBoss:AddToggle({
        Name = "Auto Invocar Krampus (Tree Elf)",
        Default = Config.AutoSummonKrampus,
        Callback = function(v) Config.AutoSummonKrampus = v end,
    })
    SecBoss:AddToggle({
        Name = "Auto Entrar Portal Krampus",
        Default = Config.AutoEnterKrampusGate,
        Callback = function(v) Config.AutoEnterKrampusGate = v end,
    })
    SecBoss:AddToggle({
        Name = "Refugio Automatico Blizzard",
        Default = Config.AutoBlizzardShelter,
        Callback = function(v) Config.AutoBlizzardShelter = v end,
    })
    SecBoss:AddToggle({
        Name = "Usar Habilidades (Z/X/C) vs Krampus",
        Default = Config.UseSkillsOnKrampus,
        Callback = function(v) Config.UseSkillsOnKrampus = v end,
    })
    SecBoss:AddButton({
        Name = "Invocar Krampus Ahora (Tree Elf)",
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
        Name = "Entrar al Portal de Krampus",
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
    local SecShop = Tab:AddSection("Tienda Candy (Navidad)")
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
        Name = "Comprar Articulo Seleccionado",
        Callback = function()
            EventsAPI.BuySelectedCandyItem()
        end,
    })

    -- COLUMNA 2: FESTIVE GACHA (WINTER 2026)
    local SecGacha = Tab:AddSection("Festive Gacha (Winter 2026)")
    UI.ParaGacha = SecGacha:AddParagraph({ Title = "Estado Festive Gacha", Text = "Presiona Consultar para ver estado/pity." })
    SecGacha:AddButton({
        Name = "Consultar Festive Gacha",
        Callback = function()
            EventsAPI.CheckFestiveGacha()
        end,
    })
    SecGacha:AddButton({
        Name = "Tirar Festive Gacha (Winter26)",
        Callback = function()
            EventsAPI.RollFestiveGacha()
        end,
    })
end

-- ==============================================================================
-- 15. CONEXIONES, BUCLE Y TEARDOWN SEGURO
-- ==============================================================================
local function SetupConnections()
    local chimneyRemote = GetRemote(CONST.CHIMNEY_REMOTE)
    if chimneyRemote and chimneyRemote:IsA("RemoteEvent") then
        local conn = chimneyRemote.OnClientEvent:Connect(function(cmd, part, untilTime)
            if not IsAlive() then return end
            if cmd == "ChimneyRest" and typeof(part) == "Instance" and part:IsA("BasePart") then
                State.CooldownChimneys[part] = (type(untilTime) == "number" and untilTime) or (GetServerNow() + 60)
            end
        end)
        table.insert(State.Connections, conn)
    end
end

getgenv()._PolarEventsCleanup = function()
    State.Running = false
    for _, conn in ipairs(State.Connections) do
        pcall(function() conn:Disconnect() end)
    end
    table.clear(State.Connections)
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
    local lastUI, lastESP = 0, 0
    while IsAlive() and State.Running do
        local now = os.clock()
        if Config.RadarEnabled then
            PollRemoteState(false)
            if now - lastUI >= 0.75 then
                lastUI = now
                pcall(UpdateRadarUI)
            end
        end
        if now - lastESP >= 0.6 then
            lastESP = now
            pcall(StepESP)
        end
        pcall(StepEventsAutomation)
        task.wait(0.2)
    end
end)

EventsAPI.Config = Config
EventsAPI.State = State
Polar.Events = EventsAPI
getgenv().PolarEvents = EventsAPI

return EventsAPI
