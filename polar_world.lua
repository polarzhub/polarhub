--[[
    ==============================================================================
    POLAR HUB | GLOBAL WORLD & DETECTION ENGINE (polar_world.lua)
    Standalone, hot-reloadable module exposed globally via:
      - Polar.World      / getgenv().PolarWorld
      - Polar.Detection  / getgenv().PolarDetection
      - getgenv().PolarNPCCache
      - getgenv().PolarIsEnemyAlive
    Provides:
      - Verified Sea 1 / Sea 2 / Sea 3 NPC FallbackPositions
      - 6-tier NPC resolution (workspace.NPCs -> GuideModule -> Cache ->
        ReplicatedStorage.NPCs -> secondary containers -> FallbackPositions)
      - Streaming-aware mob discovery across Enemies, Characters & ReplicatedStorage
      - Live _WorldOrigin.EnemySpawns clustering with leak-free listener lifecycle
      - Safe Global.fakeIslandMap (NewIslandLOD) cached reader
      - Nearest island name resolver & QuestGiver resolver
    ==============================================================================
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LocalPlayer = Players.LocalPlayer
while not LocalPlayer do
    task.wait(0.1)
    LocalPlayer = Players.LocalPlayer
end

local Polar = getgenv().Polar or {}
getgenv().Polar = Polar

Polar.Data = Polar.Data or {}
local sharedNpcCache = Polar.Data.NPCCache or getgenv().PolarNPCCache or {}
Polar.Data.NPCCache = sharedNpcCache
getgenv().PolarNPCCache = sharedNpcCache
Polar.Data.SpawnCache = Polar.Data.SpawnCache or {}
Polar.Data.EnemySpawnClusters = Polar.Data.EnemySpawnClusters or {}
Polar.Data._ProvisionalSpawnClusters = Polar.Data._ProvisionalSpawnClusters or {}
Polar.Data.QuestGiver = Polar.Data.QuestGiver or {}
Polar.Data.QuestToIsland = Polar.Data.QuestToIsland or {}

-- Hot-reload session guard & listener cleanup
local myWorldSession = (tonumber(getgenv()._PolarWorldSessionId) or 0) + 1
getgenv()._PolarWorldSessionId = myWorldSession

if Polar.Data._SpawnChildConn then
    pcall(function() Polar.Data._SpawnChildConn:Disconnect() end)
    Polar.Data._SpawnChildConn = nil
end

local function isWorldSessionAlive()
    return getgenv()._PolarWorldSessionId == myWorldSession
end

-- ==================== VERIFIED NPC FALLBACK POSITIONS (SEA 1 / 2 / 3) ====================
local FallbackPositions = {
 -- Sea 1 Quest Givers & NPCs (Verificados en vivo)
 ["Bandit Quest Giver"] = Vector3.new(1051.8, 11.0, 1557.7),
 ["Marine Leader"] = Vector3.new(-2655.3, 30.6, 2113.7),
 ["Adventurer"] = Vector3.new(-1679.8, 48.7, 175.6),
 ["Jungle Quest Giver"] = Vector3.new(-1679.8, 48.7, 175.6),
 ["Pirate Adventurer"] = Vector3.new(-1151.6, 13.6, 3863.1),
 ["Pirate Quest Giver"] = Vector3.new(-1151.6, 13.6, 3863.1),
 ["Desert Adventurer"] = Vector3.new(897.0, 6.0, 4388.0),
 ["Desert Quest Giver"] = Vector3.new(897.0, 6.0, 4388.0),
 ["Villager"] = Vector3.new(1400.6, 77.4, -1311.3),
 ["Snow Quest Giver"] = Vector3.new(1400.6, 77.4, -1311.3),
 ["Marine"] = Vector3.new(-4699.3, 4.7, 4227.6),
 ["Sky Adventurer"] = Vector3.new(-5406.3, 410.1, -694.0),
 ["Sky Quest Giver"] = Vector3.new(-5406.3, 410.1, -694.0),
 ["Jail Keeper"] = Vector3.new(5208.3, 15.9, 736.6),
 ["Prison Quest Giver"] = Vector3.new(5208.3, 15.9, 736.6),
 ["Head Jailer"] = Vector3.new(5320.7, 18.9, 856.3),
 ["Colosseum Quest Giver"] = Vector3.new(-1342.3, 11.2, -2928.6),
 ["The Mayor"] = Vector3.new(-5308.9, 17.0, 8482.7),
 ["Magma Quest Giver"] = Vector3.new(-5308.9, 17.0, 8482.7),
 ["King Neptune"] = Vector3.new(61406.2, 24.5, 1626.8),
 ["Neptune"] = Vector3.new(61406.2, 24.5, 1626.8),
 ["Fishman Quest Giver"] = Vector3.new(61406.2, 24.5, 1626.8),
 ["Mole"] = Vector3.new(-4309.4, 1085.8, -556.3),
 ["Sky Quest Giver 2"] = Vector3.new(-7033.1, 5590.6, 1353.1),
 ["Upper Sky Quest Giver"] = Vector3.new(-7033.1, 5590.6, 1353.1),
 ["Freezeburg Quest Giver"] = Vector3.new(5263.5, 74.9, 4087.6),
 ["Fountain Quest Giver"] = Vector3.new(5263.5, 74.9, 4087.6),
 ["Ability Teacher"] = Vector3.new(1445.5, 22.3, -1404.3),
 ["Instinct Teacher"] = Vector3.new(-7374.4, 5791.7, 383.2),
 ["Dark Step Teacher"] = Vector3.new(-990.7, 26.0, 4025.7),
 ["Mad Scientist"] = Vector3.new(-4628.9, 12.1, -355.7),
 ["Water Kung-fu Teacher"] = Vector3.new(61715.2, 53.0, 871.9),
 ["Water Kung Fu Teacher"] = Vector3.new(61715.2, 53.0, 871.9),
 ["Sword Dealer"] = Vector3.new(897.4, 13.2, 1454.9),
 ["Weapon Dealer"] = Vector3.new(-628.8, 3.6, 1512.5),
 ["Sword Dealer of the West"] = Vector3.new(-1275.3, 26.0, 4031.7),
 ["Sword Dealer of the East"] = Vector3.new(1395.6, 76.7, -1256.1),
 ["Master Sword Dealer"] = Vector3.new(-4913.7, 926.1, -804.5),
 ["Advanced Weapon Dealer"] = Vector3.new(-4687.0, 4.8, 4070.4),
 ["Living Skeleton"] = Vector3.new(-5564.2, 13.2, 8781.4),
 ["Parlus"] = Vector3.new(-4832.3, 234.1, 3850.9),
 ["Yoshi"] = Vector3.new(-4819.3, 923.7, -895.1),
 ["Military Detective"] = Vector3.new(4875.6, 9.2, 715.2),
 ["Sick Man"] = Vector3.new(1503.4, 77.3, -1297.6),
 ["Rich Man"] = Vector3.new(-939.3, 26.0, 4114.8),

 -- Sea 2 Quest Givers & Key NPCs (Verificados en vivo via GuideModule & ReplicatedStorage.NPCs - Update 31)
 ["Area 1 Quest Giver"] = Vector3.new(-429.5, 71.8, 1836.2),
 ["Area 2 Quest Giver"] = Vector3.new(638.4, 71.8, 918.2),
 ["Marine Quest Giver"] = Vector3.new(-2440.8, 71.7, -3216.1),
 ["Graveyard Quest Giver"] = Vector3.new(-5497.1, 47.6, -795.2),
 ["Zombie Quest Giver"] = Vector3.new(-5497.1, 47.6, -795.2),
 ["Snow Quest Giver"] = Vector3.new(609.9, 400.1, -5372.3),
 ["Snowy Quest Giver"] = Vector3.new(609.9, 400.1, -5372.3),
 ["Ice Quest Giver"] = Vector3.new(-6231.3, 80.9, -4851.3),
 ["Fire Quest Giver"] = Vector3.new(-5403.4, 28.3, -5371.7),
 ["Rear Crew Quest Giver"] = Vector3.new(1040.6, 124.9, 32909.1),
 ["Front Crew Quest Giver"] = Vector3.new(974.1, 125.0, 33253.6),
 ["Ship Deckhand"] = Vector3.new(920, 125, 32900),
 ["Ship Engineer"] = Vector3.new(920, 125, 32900),
 ["Ship Steward"] = Vector3.new(920, 125, 33000),
 ["Ship Officer"] = Vector3.new(920, 125, 33100),
 ["Cursed Captain"] = Vector3.new(919.8, 200.8, 33135.1),
 ["Frost Quest Giver"] = Vector3.new(5667.7, 26.8, -6486.1),
 ["Arctic Warrior"] = Vector3.new(5995, 57, -6183),
 ["Snow Lurker"] = Vector3.new(5518, 61, -6828),
 ["Awakened Ice Admiral"] = Vector3.new(6551.8, 330.3, -6989.9),
 ["Forgotten Quest Giver"] = Vector3.new(-3054.4, 238.3, -10142.8),
 ["Alchemist"] = Vector3.new(-2774.9, 71.7, -3568.6),
 ["Bartilo"] = Vector3.new(-461.5, 72.3, 300.3),
 ["Manager"] = Vector3.new(-384.0, 72.5, 332.5),
 ["Mysterious Scientist"] = Vector3.new(-6561.4, 309.3, -4749.1),
 ["Trevor"] = Vector3.new(-337.5, 331.1, 643.4),

 -- Sea 3 Quest Givers (Verificados en vivo via ReplicatedStorage.NPCs & GuideModule)
 ["Pirate Port Quest Giver"] = Vector3.new(-450.2, 107.6, 5950.7),
 ["Dragon Crew Quest Giver"] = Vector3.new(6735.1, 126.9, -711.1),
 ["Hydra Town Quest Giver"] = Vector3.new(5214.3, 1003.5, 759.5),
 ["Marine Tree Quest Giver"] = Vector3.new(2485.7, 73.3, -6788.7),
 ["Turtle Adventure Quest Giver"] = Vector3.new(-10581.7, 330.8, -8761.2),
 ["Deep Forest Quest Giver"] = Vector3.new(-13234.1, 331.4, -7625.5),
 ["Deep Forest Area 2 Quest Giver"] = Vector3.new(-12680.4, 389.9, -9902.1),
 ["Haunted Castle Quest Giver 1"] = Vector3.new(-9479.3, 141.2, 5566.0),
 ["Haunted Castle Quest Giver 2"] = Vector3.new(-9517.0, 172.0, 6078.4),
 ["Peanut Quest Giver"] = Vector3.new(-2105.6, 37.2, -10195.6),
 ["Ice Cream Quest Giver"] = Vector3.new(-819.4, 64.9, -10967.3),
 ["Cake Quest Giver 1"] = Vector3.new(-2022.3, 36.9, -12031.0),
 ["Cake Quest Giver 2"] = Vector3.new(-1928.3, 37.7, -12840.6),
 ["Chocolate Quest Giver 1"] = Vector3.new(231.7, 23.8, -12200.3),
 ["Chocolate Quest Giver 2"] = Vector3.new(151.1, 23.8, -12774.7),
 ["Candy Cane Quest Giver"] = Vector3.new(-1164.5, 59.2, -14492.7),
 ["Tiki Quest Giver 1"] = Vector3.new(-16548.9, 55.6, -172.9),
 ["Tiki Quest Giver 2"] = Vector3.new(-16541.0, 54.8, 1051.5),
 ["Tiki Quest Giver 3"] = Vector3.new(-16665.2, 104.5, 1579.6),
 ["Submerged Quest Giver 1"] = Vector3.new(10780.6, -2088.5, 9260.4),
 ["Submerged Quest Giver 2"] = Vector3.new(10883.5, -2086.9, 10034.0),
 ["Submerged Quest Giver 3"] = Vector3.new(9637.2, -1993.2, 9616.3),
 -- Sea 3 Special NPCs Verificados
 ["Butler"] = Vector3.new(-5116.3, 315.7, -3133.6),
 ["Elite Hunter"] = Vector3.new(-5417.7, 313.0, -2823.0),
 ["Death King"] = Vector3.new(-8722.2, 141.5, 6247.6),
 ["drip_mama"] = Vector3.new(-2137.7, 66.3, -12326.3),
 ["Cake Scientist"] = Vector3.new(-2711.0, 63.4, -12895.7),
 ["Sweet Crafter"] = Vector3.new(223.1, 23.5, -12770.3),
 ["Citizen"] = Vector3.new(-12441.6, 330.7, -7676.2),
 ["Indra"] = Vector3.new(-12483.6, 332.0, -7769.2),
 ["Previous Hero"] = Vector3.new(-10371.5, 330.7, -10131.5),
 ["Hungry Man"] = Vector3.new(-10921.6, 620.5, -10270.4),
 ["Horned Man"] = Vector3.new(-11893.7, 929.6, -8760.6),
 ["Set Home Point"] = Vector3.new(-1073.2, 20.5, -14179.2),
 ["Submarine Worker"] = Vector3.new(-16270.0, 23.0, 1371.0),
 ["Submarine Worker2"] = Vector3.new(11427.9, -2156.4, 9726.2),
 ["Sharkman Master"] = Vector3.new(10266.9, -2157.7, 9630.9),
 ["Sharkman Teacher"] = Vector3.new(-4972.0, 313.0, -3224.0),
 ["Dojo Trainer"] = Vector3.new(5868.4, 1204.6, 870.8),
 ["Dragon Wizard"] = Vector3.new(5771.8, 1205.7, 804.2),
 ["Dragon Hunter"] = Vector3.new(5862.4, 1205.7, 807.5),
 ["Dragon Talon Sage"] = Vector3.new(-15907.0, 483.0, 945.0),
 ["Dragon Tamer"] = Vector3.new(5392.0, 1109.0, 959.0),
 ["Uzoth"] = Vector3.new(5661.8, 1210.8, 863.1),
 ["Ancient Monk"] = Vector3.new(-13775.0, 333.0, -9880.0),
 ["Shafi"] = Vector3.new(-16516.0, 22.0, -189.0),
 ["Shark Hunter"] = Vector3.new(-16526.0, 107.0, 753.0),
 ["Beast Hunter"] = Vector3.new(-16283.0, 71.0, 259.0),
 ["Shipwright Teacher"] = Vector3.new(-16529.0, 74.0, 310.0),
 ["Spy"] = Vector3.new(-16470.0, 527.0, 537.0),
 ["Gravestone"] = Vector3.new(-8654.0, 140.0, 6170.0),
 ["Skeleton Machine"] = Vector3.new(-9681.0, 5.0, 6347.0),
 ["Angler"] = Vector3.new(4902.0, 973.0, 520.0),
 ["Aura Editor"] = Vector3.new(-4890.0, 370.0, -2861.0),
 ["Crypt Master"] = Vector3.new(-12134.0, 576.0, -6708.0),
 ["Ancient One"] = Vector3.new(28974.2, 14889.0, -119.1),
 ["Mysterious Force"] = Vector3.new(3032.7, 2280.8, -7325.5),
 ["Mysterious Force3"] = Vector3.new(28611.2, 14896.1, 105.4)
}

local _fakeIslandMapCache = nil
local _fakeIslandMapAt = 0
local _islandRefCache = nil
local _islandRefAt = 0
local FAKE_MAP_TTL = 180
local ISLAND_REF_TTL = 60

local SEA3_ISLAND_FALLBACKS = {
    ["Port Town"] = Vector3.new(-450.2, 107.6, 5950.7),
    ["Hydra Island"] = Vector3.new(5500.0, 600.0, 0.0),
    ["Great Tree"] = Vector3.new(2485.7, 73.3, -6788.7),
    ["Floating Turtle"] = Vector3.new(-12164.6, 331.0, -8454.9),
    ["Castle on the Sea"] = Vector3.new(-5116.3, 315.7, -3133.6),
    ["Haunted Castle"] = Vector3.new(-9500.0, 150.0, 5800.0),
    ["Sea of Treats"] = Vector3.new(-2022.3, 36.9, -12031.0),
    ["Tiki Outpost"] = Vector3.new(-16548.9, 55.6, -172.9),
    ["Submerged Island"] = Vector3.new(10780.6, -2088.5, 9260.4),
}

local function isSubmergedPos(pos)
    if not pos then return false end
    if Polar.Travel and type(Polar.Travel.IsSubmergedPos) == "function" then
        local ok, res = pcall(Polar.Travel.IsSubmergedPos, pos)
        if ok then return res == true end
    end
    return pos.Y < -1000 and (Vector2.new(pos.X - 10533, pos.Z - 9940).Magnitude < 4500)
end

local function safeGetPivotPos(inst)
    if not inst then return nil end
    if inst:IsA("BasePart") then
        return inst.Position
    end
    local ok, cf = pcall(function() return inst:GetPivot() end)
    if ok and typeof(cf) == "CFrame" then
        return cf.Position
    end
    return nil
end

local function extractNPCCFrame(npc)
    if not npc then return nil end
    if npc:IsA("BasePart") then
        return npc.Position.Magnitude > 5 and npc.CFrame or nil
    end
    if npc:IsA("Model") then
        local part = npc:FindFirstChild("HumanoidRootPart")
            or npc:FindFirstChild("Head")
            or npc.PrimaryPart
            or npc:FindFirstChildOfClass("BasePart")
        if part and part.Position.Magnitude > 5 then
            return part.CFrame
        end
        local ok, piv = pcall(function() return npc:GetPivot() end)
        if ok and typeof(piv) == "CFrame" and piv.Position.Magnitude > 5 then
            return piv
        end
    end
    return nil
end

local function hasSameTrailingDigit(candName, targetName)
    local dTarget = string.match(tostring(targetName or ""), "(%d+)%s*$") or ""
    local dCand = string.match(tostring(candName or ""), "(%d+)%s*$") or ""
    return dTarget == dCand
end

local function cacheNPC(npcName, cf)
    if not npcName or not cf then return end
    Polar.Data.NPCCache[npcName] = cf
    if getgenv().PolarNPCCache and getgenv().PolarNPCCache ~= Polar.Data.NPCCache then
        getgenv().PolarNPCCache[npcName] = cf
    end
end

-- ==================== POLAR DETECTION (100% BACKWARD COMPATIBLE) ====================
local prevDet = type(Polar.Detection) == "table" and Polar.Detection or {}
local Detection = prevDet
Detection.Cache = Detection.Cache or {
    NPCs = {},
    Enemies = {},
    Objects = {},
    Spawns = {},
}
Detection.FallbackPositions = FallbackPositions

function Detection:FuzzyMatch(str1, str2)
    if not str1 or not str2 then return false end
    local s1 = string.lower(tostring(str1)):gsub("[%s%p]", "")
    local s2 = string.lower(tostring(str2)):gsub("[%s%p]", "")
    if s1 == "" or s2 == "" then return false end
    if s1 == s2 then return true end
    if #s1 >= 3 and #s2 >= 3 then
        if string.find(s1, s2, 1, true) or string.find(s2, s1, 1, true) then
            return true
        end
    end
    return false
end

function Detection:FindNPCFromGuideModule(npcName)
    local det = self or Detection
    if not npcName or npcName == "" then return nil end
    local lowerTarget = string.lower(npcName)
    local bestCF = nil
    pcall(function()
        local gm = ReplicatedStorage:FindFirstChild("GuideModule")
        if not gm then return end
        local ok, guide = pcall(require, gm)
        local npcList = ok and guide and guide.Data and guide.Data.NPCList
        if type(npcList) ~= "table" then return end

        -- 1. Coincidencia exacta primero (NPCName o InternalQuestName)
        for part, info in pairs(npcList) do
            if type(info) == "table" then
                local gName = info.NPCName and string.lower(tostring(info.NPCName)) or ""
                local qName = info.InternalQuestName and string.lower(tostring(info.InternalQuestName)) or ""
                if gName == lowerTarget or qName == lowerTarget then
                    if typeof(part) == "Instance" and part:IsDescendantOf(workspace) then
                        local mdl = part:FindFirstAncestorOfClass("Model")
                        local cf = extractNPCCFrame(mdl or part)
                        if cf then bestCF = cf return end
                    end
                    if typeof(info.Position) == "Vector3" and info.Position.Magnitude > 5 then
                        bestCF = CFrame.new(info.Position)
                        return
                    end
                end
            end
        end

        -- 2. FuzzyMatch fallback en GuideModule
        for part, info in pairs(npcList) do
            if type(info) == "table" then
                if (info.NPCName and det:FuzzyMatch(info.NPCName, npcName))
                    or (info.InternalQuestName and det:FuzzyMatch(info.InternalQuestName, npcName)) then
                    if typeof(part) == "Instance" and part:IsDescendantOf(workspace) then
                        local mdl = part:FindFirstAncestorOfClass("Model")
                        local cf = extractNPCCFrame(mdl or part)
                        if cf then bestCF = cf return end
                    end
                    if typeof(info.Position) == "Vector3" and info.Position.Magnitude > 5 then
                        bestCF = CFrame.new(info.Position)
                        return
                    end
                end
            end
        end
    end)
    return bestCF
end

local function findNPCWithSource(det, npcName)
    if not npcName or npcName == "" then return nil, nil end
    local lowerTarget = string.lower(npcName)

    -- 1. Busqueda en vivo en workspace.NPCs (siempre prioridad sobre cache para detectar streaming actual)
    local npcsFolder = workspace:FindFirstChild("NPCs")
    if npcsFolder then
        for _, npc in ipairs(npcsFolder:GetChildren()) do
            if string.lower(npc.Name) == lowerTarget then
                local cf = extractNPCCFrame(npc)
                if cf then
                    cacheNPC(npcName, cf)
                    return cf, "workspace.NPCs"
                end
            end
        end
        for _, npc in ipairs(npcsFolder:GetChildren()) do
            if hasSameTrailingDigit(npc.Name, npcName) and det:FuzzyMatch(npc.Name, npcName) then
                local cf = extractNPCCFrame(npc)
                if cf then
                    cacheNPC(npcName, cf)
                    return cf, "workspace.NPCs:fuzzy"
                end
            end
        end
    end

    -- 2. GuideModule.Data.NPCList (registro interno oficial del cliente con Positions reales incluso sin streaming)
    local guideCF = det:FindNPCFromGuideModule(npcName)
    if guideCF then
        cacheNPC(npcName, guideCF)
        return guideCF, "GuideModule"
    end

    -- 3. Cache previo valido (solo si no esta en vivo en workspace.NPCs ni en GuideModule)
    local gCache = getgenv().PolarNPCCache
    if gCache and gCache[npcName] then
        if lowerTarget ~= "submarine worker" or not isSubmergedPos(gCache[npcName].Position) then
            return gCache[npcName], "cache"
        end
        gCache[npcName] = nil
    end
    if Polar.Data.NPCCache and Polar.Data.NPCCache[npcName] then
        if lowerTarget ~= "submarine worker" or not isSubmergedPos(Polar.Data.NPCCache[npcName].Position) then
            return Polar.Data.NPCCache[npcName], "cache"
        end
        Polar.Data.NPCCache[npcName] = nil
    end

    -- 4. Busqueda en ReplicatedStorage.NPCs (Modelos con Pivot sin necesitar Streaming cercano)
    local repNPCs = ReplicatedStorage:FindFirstChild("NPCs")
    if repNPCs then
        for _, npc in ipairs(repNPCs:GetChildren()) do
            if string.lower(npc.Name) == lowerTarget then
                local cf = extractNPCCFrame(npc)
                if cf then
                    cacheNPC(npcName, cf)
                    return cf, "ReplicatedStorage.NPCs"
                end
            end
        end
        for _, npc in ipairs(repNPCs:GetChildren()) do
            if hasSameTrailingDigit(npc.Name, npcName) and det:FuzzyMatch(npc.Name, npcName) then
                local cf = extractNPCCFrame(npc)
                if cf then
                    cacheNPC(npcName, cf)
                    return cf, "ReplicatedStorage.NPCs:fuzzy"
                end
            end
        end
    end

    -- 5. Busqueda en contenedores secundarios
    local containers = {
        workspace:FindFirstChild("Enemies"),
        workspace:FindFirstChild("Characters"),
        workspace:FindFirstChild("Map"),
        workspace:FindFirstChild("Locations"),
        workspace,
    }
    for _, folder in ipairs(containers) do
        if folder then
            for _, child in ipairs(folder:GetChildren()) do
                if child:IsA("Model") and (string.lower(child.Name) == lowerTarget or det:FuzzyMatch(child.Name, npcName)) then
                    local cf = extractNPCCFrame(child)
                    if cf then
                        Polar.Data.NPCCache[npcName] = cf
                        return cf, folder.Name
                    end
                end
            end
        end
    end

    -- 6. Fallback de StreamingEnabled verificado
    if FallbackPositions[npcName] then
        local pos = FallbackPositions[npcName]
        local cf = (typeof(pos) == "Vector3" and CFrame.new(pos)) or pos
        Polar.Data.NPCCache[npcName] = cf
        return cf, "fallback"
    end
    for k, pos in pairs(FallbackPositions) do
        if string.lower(k) == lowerTarget then
            local cf = (typeof(pos) == "Vector3" and CFrame.new(pos)) or pos
            Polar.Data.NPCCache[npcName] = cf
            return cf, "fallback"
        end
    end

    return nil, nil
end

function Detection:FindNPC(npcName)
    local cf = findNPCWithSource(self or Detection, npcName)
    return cf
end

function Detection:FindEnemy(enemyName)
    local det = self or Detection
    if not enemyName or enemyName == "" then return nil, nil end
    local enemies = workspace:FindFirstChild("Enemies")
    local chars = workspace:FindFirstChild("Characters")
    for _, folder in ipairs({ enemies, chars }) do
        if folder then
            for _, npc in ipairs(folder:GetChildren()) do
                if det:FuzzyMatch(npc.Name, enemyName) then
                    local hum = npc:FindFirstChildOfClass("Humanoid")
                    local hrp = npc:FindFirstChild("HumanoidRootPart")
                    if hum and hrp and hum.Health > 0 then
                        return npc, hrp
                    end
                end
            end
        end
    end
    return nil, nil
end

-- ==================== ENEMY SPAWN CLUSTERING ENGINE ====================
local function cleanEnemySpawnName(rawName)
    local s = tostring(rawName or ""):gsub("%s*%[.-%]%s*", ""):gsub("^%s+", ""):gsub("%s+$", "")
    return string.lower(s)
end

local function recordEnemySpawnPoint(rawName, pos, isProvisional)
    local key = cleanEnemySpawnName(rawName)
    if key == "" or not pos then return end
    if isProvisional then
        if Polar.Data.EnemySpawnClusters[key] and #Polar.Data.EnemySpawnClusters[key] > 0 then
            return
        end
        Polar.Data._ProvisionalSpawnClusters[key] = Polar.Data._ProvisionalSpawnClusters[key] or {}
        local bucket = Polar.Data._ProvisionalSpawnClusters[key]
        for _, existing in ipairs(bucket) do
            if (existing - pos).Magnitude < 12 then return end
        end
        table.insert(bucket, pos)
        return
    end

    Polar.Data._ProvisionalSpawnClusters[key] = nil
    Polar.Data.EnemySpawnClusters[key] = Polar.Data.EnemySpawnClusters[key] or {}
    local bucket = Polar.Data.EnemySpawnClusters[key]
    for _, existing in ipairs(bucket) do
        if (existing - pos).Magnitude < 12 then return end
    end
    table.insert(bucket, pos)
end

local function attachEnemySpawnListener(es)
    if not es or Polar.Data._SpawnChildConn then return end
    Polar.Data._SpawnChildConn = es.ChildAdded:Connect(function(sp)
        if not isWorldSessionAlive() then return end
        task.defer(function()
            if not isWorldSessionAlive() or not sp or not sp.Parent then return end
            local pos = safeGetPivotPos(sp)
            if pos then
                recordEnemySpawnPoint(sp.Name, pos, false)
            end
        end)
    end)
end

local function captureCurrentEnemySpawns()
    local worldOrigin = workspace:FindFirstChild("_WorldOrigin")
    local enemySpawns = worldOrigin and worldOrigin:FindFirstChild("EnemySpawns")
    if enemySpawns then
        attachEnemySpawnListener(enemySpawns)
        for _, sp in ipairs(enemySpawns:GetChildren()) do
            local pos = safeGetPivotPos(sp)
            if pos then
                recordEnemySpawnPoint(sp.Name, pos, false)
            end
        end
    end
    return enemySpawns
end

local function computeBestClusterCentroid(points)
    if not points or #points == 0 then return nil end
    if #points == 1 then return points[1] end

    local bestCluster = { points[1] }
    for _, anchor in ipairs(points) do
        local group = {}
        for _, p in ipairs(points) do
            if (p - anchor).Magnitude <= 500 then
                table.insert(group, p)
            end
        end
        if #group > #bestCluster then
            bestCluster = group
        end
    end

    local sum = Vector3.zero
    for _, p in ipairs(bestCluster) do
        sum = sum + p
    end
    return sum / #bestCluster
end

captureCurrentEnemySpawns()

local function resolveStaticClusterPosition(det, enemyName)
    if not enemyName or enemyName == "" then return nil end
    captureCurrentEnemySpawns()
    local targetKey = cleanEnemySpawnName(enemyName)

    local pts = Polar.Data.EnemySpawnClusters[targetKey]
    if pts and #pts > 0 then
        return computeBestClusterCentroid(pts)
    end

    for key, list in pairs(Polar.Data.EnemySpawnClusters) do
        if #list > 0 and det:FuzzyMatch(key, enemyName) then
            return computeBestClusterCentroid(list)
        end
    end

    local prov = Polar.Data._ProvisionalSpawnClusters[targetKey]
    if prov and #prov > 0 then
        return computeBestClusterCentroid(prov)
    end

    return nil
end

function Detection:GetEnemySpawnCFrame(enemyName)
    local det = self or Detection
    if not enemyName or enemyName == "" then return nil end

    local mob, hrp = det:FindEnemy(enemyName)
    if hrp then
        recordEnemySpawnPoint(mob.Name, hrp.Position, true)
        return hrp.CFrame
    end

    local clusterPos = resolveStaticClusterPosition(det, enemyName)
    if clusterPos then
        local cf = CFrame.new(clusterPos)
        Polar.Data.SpawnCache[enemyName] = cf
        return cf
    end

    if Polar.Data.SpawnCache[enemyName] then
        local pos = Polar.Data.SpawnCache[enemyName]
        return typeof(pos) == "Vector3" and CFrame.new(pos) or pos
    end

    if FallbackPositions[enemyName] then
        local pos = FallbackPositions[enemyName]
        local cf = typeof(pos) == "Vector3" and CFrame.new(pos) or pos
        Polar.Data.SpawnCache[enemyName] = cf
        return cf
    end

    if Polar.Data.QuestInfo then
        for _, qData in ipairs(Polar.Data.QuestInfo) do
            if qData.name and det:FuzzyMatch(qData.name, enemyName) and qData.pos then
                local cf = qData.pos
                Polar.Data.SpawnCache[enemyName] = cf
                return cf
            end
        end
    end

    return nil
end

function Detection:FindObject(objName)
    local det = self or Detection
    if not objName or objName == "" then return nil end

    local char = LocalPlayer.Character
    local backpack = LocalPlayer:FindFirstChild("Backpack")
    if char then
        local tool = char:FindFirstChild(objName)
        if tool then return tool end
    end
    if backpack then
        local tool = backpack:FindFirstChild(objName)
        if tool then return tool end
    end

    for _, v in ipairs(workspace:GetChildren()) do
        if det:FuzzyMatch(v.Name, objName) then return v end
    end

    local map = workspace:FindFirstChild("Map")
    if map then
        for _, v in ipairs(map:GetDescendants()) do
            if det:FuzzyMatch(v.Name, objName) then return v end
        end
    end

    return nil
end

-- ==================== POLAR WORLD (UNIFIED GLOBAL API) ====================
local World = type(Polar.World) == "table" and Polar.World or {}
World.FallbackPositions = FallbackPositions

function World:FindNPC(npcName)
    return Detection:FindNPC(npcName)
end

function World:FindNPCWithSource(npcName)
    return findNPCWithSource(Detection, npcName)
end

function World:GetEnemySpawnPosition(enemyName)
    local cf = Detection:GetEnemySpawnCFrame(enemyName)
    return cf and cf.Position or nil
end

function World:GetEnemySpawnCenter(enemyName)
    local clusterPos = resolveStaticClusterPosition(Detection, enemyName)
    if clusterPos then return clusterPos end
    return (self or World):GetEnemySpawnPosition(enemyName)
end

function World:GetEnemySpawnPoints(enemyName)
    if not enemyName or enemyName == "" then return {} end
    captureCurrentEnemySpawns()
    local targetKey = cleanEnemySpawnName(enemyName)
    local list = Polar.Data.EnemySpawnClusters[targetKey]
    if not list or #list == 0 then
        for key, pts in pairs(Polar.Data.EnemySpawnClusters) do
            if #pts > 0 and Detection:FuzzyMatch(key, enemyName) then
                list = pts
                break
            end
        end
    end
    if not list or #list == 0 then
        list = Polar.Data._ProvisionalSpawnClusters[targetKey]
    end
    local copy = {}
    if list then
        for i, p in ipairs(list) do copy[i] = p end
    end
    return copy
end

function World:IsEnemyAlive(enemyName)
    local mob = Detection:FindEnemy(enemyName)
    return mob ~= nil
end

function World:RefreshEnemySpawns()
    if Polar.Data._SpawnChildConn then
        pcall(function() Polar.Data._SpawnChildConn:Disconnect() end)
        Polar.Data._SpawnChildConn = nil
    end
    return captureCurrentEnemySpawns()
end

-- Streaming-aware search across Enemies, Characters, and ReplicatedStorage (NPCStreaming)
function World:FindLiveMobAnywhere(names, opts)
    opts = type(opts) == "table" and opts or {}
    local nameList = type(names) == "table" and names or { names }
    local exactOnly = opts.exact == true
    local includeRS = (opts.includeReplicatedStorage ~= false)
    local containers = {
        { inst = workspace:FindFirstChild("Enemies"), tag = "Enemies" },
        { inst = workspace:FindFirstChild("Characters"), tag = "Characters" },
    }
    if includeRS then
        table.insert(containers, { inst = ReplicatedStorage, tag = "ReplicatedStorage" })
    end

    for _, entry in ipairs(containers) do
        local cont = entry.inst
        if cont then
            for _, child in ipairs(cont:GetChildren()) do
                if child:IsA("Model") then
                    for _, wanted in ipairs(nameList) do
                        local matched = false
                        if type(wanted) == "string" and wanted ~= "" then
                            if child.Name == wanted then
                                matched = true
                            elseif not exactOnly and string.find(child.Name, wanted, 1, true) then
                                matched = true
                            end
                        end
                        if matched then
                            local hum = child:FindFirstChildOfClass("Humanoid")
                            local hp = hum and hum.Health or nil
                            local maxHp = hum and hum.MaxHealth or nil
                            if not hum or hp > 0 then
                                local hrp = child:FindFirstChild("HumanoidRootPart")
                                local pos = (hrp and hrp:IsA("BasePart") and hrp.Position) or safeGetPivotPos(child)
                                if pos then
                                    return child, entry.tag, pos, hp, maxHp
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    return nil, nil, nil, nil, nil
end

function World:FindAllLiveMobsAnywhere(names, opts)
    opts = type(opts) == "table" and opts or {}
    local nameList = type(names) == "table" and names or { names }
    local exactOnly = opts.exact == true
    local includeRS = (opts.includeReplicatedStorage ~= false)
    local results = {}
    local containers = {
        { inst = workspace:FindFirstChild("Enemies"), tag = "Enemies" },
        { inst = workspace:FindFirstChild("Characters"), tag = "Characters" },
    }
    if includeRS then
        table.insert(containers, { inst = ReplicatedStorage, tag = "ReplicatedStorage" })
    end

    for _, entry in ipairs(containers) do
        local cont = entry.inst
        if cont then
            for _, child in ipairs(cont:GetChildren()) do
                if child:IsA("Model") then
                    for _, wanted in ipairs(nameList) do
                        local matched = false
                        if type(wanted) == "string" and wanted ~= "" then
                            if child.Name == wanted then
                                matched = true
                            elseif not exactOnly and string.find(child.Name, wanted, 1, true) then
                                matched = true
                            end
                        end
                        if matched then
                            local hum = child:FindFirstChildOfClass("Humanoid")
                            local hp = hum and hum.Health or nil
                            local maxHp = hum and hum.MaxHealth or nil
                            if not hum or hp > 0 then
                                local hrp = child:FindFirstChild("HumanoidRootPart")
                                local pos = (hrp and hrp:IsA("BasePart") and hrp.Position) or safeGetPivotPos(child)
                                if pos then
                                    table.insert(results, {
                                        model = child,
                                        container = entry.tag,
                                        pos = pos,
                                        hp = hp,
                                        maxHp = maxHp,
                                        name = child.Name,
                                    })
                                    break
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    return results
end

-- Cached safe reader for ReplicatedStorage.Global.fakeIslandMap (NewIslandLOD)
function World:GetFakeIslandMap(forceRefresh)
    local now = os.clock()
    if not forceRefresh and _fakeIslandMapCache and (now - _fakeIslandMapAt) < FAKE_MAP_TTL then
        return _fakeIslandMapCache
    end
    _fakeIslandMapAt = now
    local globMod = ReplicatedStorage:FindFirstChild("Global")
    if not globMod or not globMod:IsA("ModuleScript") then
        return nil
    end
    local ok, glob = pcall(require, globMod)
    if ok and type(glob) == "table" and type(glob.fakeIslandMap) == "table" then
        _fakeIslandMapCache = glob.fakeIslandMap
        return _fakeIslandMapCache
    end
    return nil
end

function World:GetIslandEntryFromFakeMap(islandName)
    if not islandName or islandName == "" then return nil end
    local fmap = (self or World):GetFakeIslandMap(false)
    if not fmap then return nil end
    local lower = string.lower(islandName)
    for fi, data in pairs(fmap) do
        local name = (typeof(fi) == "Instance" and fi.Name) or tostring(fi)
        if name == islandName or string.lower(name) == lower then
            return data, fi
        end
    end
    return nil
end

-- Nearest island resolver using _WorldOrigin.Locations (with Sea 3 surface fallbacks)
function World:GetNearestIslandName(pos, opts)
    opts = type(opts) == "table" and opts or {}
    if typeof(pos) == "CFrame" then pos = pos.Position end
    if typeof(pos) ~= "Vector3" then return "Sea" end

    -- Prioritize live KitsuneIsland (not listed in _WorldOrigin.Locations!)
    local mapFolder = workspace:FindFirstChild("Map")
    local kIsl = mapFolder and mapFolder:FindFirstChild("KitsuneIsland")
    if kIsl then
        local okK, kPiv = pcall(kIsl.GetPivot, kIsl)
        if okK and typeof(kPiv) == "CFrame" then
            local dk = (kPiv.Position - pos).Magnitude
            if dk <= 1500 then
                return "Kitsune Island"
            end
        end
    end

    local now = os.clock()
    if not _islandRefCache or (now - _islandRefAt) >= ISLAND_REF_TTL then
        _islandRefAt = now
        local refs = {}
        local wo = workspace:FindFirstChild("_WorldOrigin")
        local locs = wo and wo:FindFirstChild("Locations")
        if locs then
            local seen = {}
            for _, v in ipairs(locs:GetChildren()) do
                if v:IsA("BasePart") then
                    local lower = string.lower(v.Name)
                    local isOverlay = (v:GetAttribute("Group") == "IslandEvent")
                        or (v:GetAttribute("NoPlace") == true)
                        or (string.find(lower, "festive snow", 1, true) ~= nil)
                        or (string.sub(lower, 1, 9) == "trial of ")
                        or (v.Name:match("[0-9a-f][0-9a-f][0-9a-f][0-9a-f]%-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]%-") ~= nil)
                    if lower ~= "sea" and not isOverlay and not seen[v.Name] then
                        if v.Position.Y > -900 or v.Name == "Submerged Island" or v.Name == "Hydra Island" then
                            seen[v.Name] = true
                            refs[v.Name] = v.Position
                        end
                    end
                end
            end
        end
        if next(refs) == nil then
            for k, p in pairs(SEA3_ISLAND_FALLBACKS) do
                refs[k] = p
            end
        end
        _islandRefCache = refs
    end

    local dyScale = tonumber(opts.dyScale) or 0.35
    local bestName, bestDist = "Sea", math.huge
    for name, refPos in pairs(_islandRefCache) do
        local dx = pos.X - refPos.X
        local dy = (pos.Y - refPos.Y) * dyScale
        local dz = pos.Z - refPos.Z
        local d = math.sqrt(dx * dx + dy * dy + dz * dz)
        if d < bestDist then
            bestDist = d
            bestName = name
        end
    end
    if opts.maxDistance and bestDist > opts.maxDistance then
        return "Sea", bestDist
    end
    return bestName, bestDist
end

function World:GetQuestGiverCFrame(questName, index, enemyName)
    local giverName = Polar.Data.QuestGiver and Polar.Data.QuestGiver[questName]

    -- Soporte para misiones del Barco Maldito que se dividen entre dos NPCs distintos
    if questName == "ShipQuest1" or questName == "ShipQuest2" then
        if index == 3 or index == 4 or (enemyName and (string.find(enemyName, "Steward") or string.find(enemyName, "Officer"))) then
            giverName = "Front Crew Quest Giver"
        elseif index == 1 or index == 2 or (enemyName and (string.find(enemyName, "Deckhand") or string.find(enemyName, "Engineer"))) then
            giverName = "Rear Crew Quest Giver"
        end
    end

    -- 1. Busqueda directa en workspace.NPCs / GuideModule / RS / fallback
    if giverName then
        local cf = (self or World):FindNPC(giverName)
        if cf then return cf end
    end

    -- 2. Busqueda exacta en Polar.Data.QuestInfo (con posicion pos)
    if Polar.Data.QuestInfo then
        for _, qData in ipairs(Polar.Data.QuestInfo) do
            if (qData.q == questName or (qData.qName and qData.qName == questName))
                and (not index or qData.ql == index or qData.index == index) then
                if qData.pos then return qData.pos end
            end
        end
        for _, qData in ipairs(Polar.Data.QuestInfo) do
            if qData.q == questName or (qData.qName and qData.qName == questName) then
                if qData.pos then return qData.pos end
            end
        end
    end

    -- 3. Posicion de respaldo si el NPC aun no ha sido cargado por streaming
    if giverName and FallbackPositions[giverName] then
        return CFrame.new(FallbackPositions[giverName])
    end

    local islandName = Polar.Data.QuestToIsland and Polar.Data.QuestToIsland[questName]
    if islandName and Polar.Teleport and type(Polar.Teleport.ToIsland) == "function" then
        Polar.Teleport:ToIsland(islandName)
        if giverName then
            local cf = (self or World):FindNPC(giverName)
            if cf then return cf end
        end
    end
    return nil
end

function World:ClearCaches()
    table.clear(Polar.Data.NPCCache)
    table.clear(Polar.Data.SpawnCache)
    _fakeIslandMapCache = nil
    _fakeIslandMapAt = 0
    _islandRefCache = nil
    _islandRefAt = 0
end

-- ==================== GLOBAL EXPORTS ====================
Detection._Loaded = true
Detection._SessionId = myWorldSession
World._Loaded = true
World._SessionId = myWorldSession

Polar.Detection = Detection
Polar.World = World
getgenv().PolarDetection = Detection
getgenv().PolarWorld = World
getgenv().PolarNPCCache = Polar.Data.NPCCache
getgenv().PolarIsEnemyAlive = function(name)
    return Polar.World:IsEnemyAlive(name)
end

return Polar.World
