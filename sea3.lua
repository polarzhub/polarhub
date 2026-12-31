-- ==================== POLAR HUB | SEA 3 ====================
print("Cargando datos del Sea 3...")

local Players = game:GetService("Players")
local LocalPlayer = Players.LocalPlayer
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local VirtualUser = game:GetService("VirtualUser")
local RunService = game:GetService("RunService")
local TextChatService = game:GetService("TextChatService")
local StarterGui = game:GetService("StarterGui")

local CommF = ReplicatedStorage:WaitForChild("Remotes", 5) and ReplicatedStorage.Remotes:WaitForChild("CommF_", 5)

-- Session token para limpiar bucles previos al recargar sea3.lua en caliente
local mySea3Session = (tonumber(getgenv()._PolarSea3SessionId) or 0) + 1
getgenv()._PolarSea3SessionId = mySea3Session

local function isSea3SessionAlive()
    return getgenv()._PolarSea3SessionId == mySea3Session
end

local function clearTabSections(tab)
    if not tab then return end
    for _, col in ipairs({ tab.Col1, tab.Col2 }) do
        if col and typeof(col) == "Instance" then
            for _, ch in ipairs(col:GetChildren()) do
                if ch:IsA("GuiObject") then
                    pcall(function() ch:Destroy() end)
                end
            end
        end
    end
    tab.SectionCount = 0
    tab.CurrentSection = nil
end

local function findLiveMobAnywhere(names)
    local nameList = type(names) == "table" and names or { names }
    local containers = {
        { inst = workspace:FindFirstChild("Enemies"), tag = "Enemies" },
        { inst = workspace:FindFirstChild("Characters"), tag = "Characters" },
        { inst = ReplicatedStorage, tag = "ReplicatedStorage" },
    }
    for _, entry in ipairs(containers) do
        local cont = entry.inst
        if cont then
            for _, child in ipairs(cont:GetChildren()) do
                if child:IsA("Model") then
                    for _, wanted in ipairs(nameList) do
                        if child.Name == wanted or string.find(child.Name, wanted, 1, true) then
                            local hum = child:FindFirstChildOfClass("Humanoid")
                            local hp = hum and hum.Health or nil
                            local maxHp = hum and hum.MaxHealth or nil
                            if not hum or hp > 0 then
                                local okP, cf = pcall(function() return child:GetPivot() end)
                                local pos = okP and cf and cf.Position or nil
                                local hrp = child:FindFirstChild("HumanoidRootPart")
                                if hrp and hrp:IsA("BasePart") then
                                    pos = hrp.Position
                                end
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

local Polar = getgenv().Polar or {}
getgenv().Polar = Polar
local PolarUI = getgenv().PolarUI or Polar.UI
local PolarMastery = getgenv().PolarMastery
Polar.Data = Polar.Data or {}
Polar.Data.QuestToIsland = Polar.Data.QuestToIsland or {}
Polar.Data.QuestGiver = Polar.Data.QuestGiver or {}

local Window = Polar.Window or getgenv().PolarWindow
local TabFarm = Polar.TabFarm or getgenv().PolarTabFarm
local TabStatus = Polar.TabStatus or getgenv().PolarTabStatus
local TabQuest = Polar.TabQuest or getgenv().PolarTabQuest
local AutoPirateRaidToggle = nil

-- Variables Globales de Estado Sea 3
getgenv().PolarEliteKillsCount = getgenv().PolarEliteKillsCount or 0
getgenv().PolarDoughMobsKilled = getgenv().PolarDoughMobsKilled or 0
getgenv().PolarMirageActive = false

-- ==================== DATA REGISTRY SEA 3 (NIVEL 1500 A 2700+) ====================
-- Verified against ReplicatedStorage.Quests, ReplicatedStorage.NPCs, and _WorldOrigin.Locations
Polar.Data.AllowedQuests = {
    "PiratePortQuest", "DragonCrewQuest", "VenomCrewQuest", "MarineTreeIsland",
    "DeepForestIsland3", "DeepForestIsland", "DeepForestIsland2",
    "HauntedQuest1", "HauntedQuest2",
    "NutsIslandQuest", "IceCreamIslandQuest", "CakeQuest1", "CakeQuest2",
    "ChocQuest1", "ChocQuest2", "CandyQuest1",
    "TikiQuest1", "TikiQuest2", "TikiQuest3",
    "SubmergedQuest1", "SubmergedQuest2", "SubmergedQuest3"
}

Polar.Data.QuestInfo = {
    -- Port Town (1500-1550)
    {lvl = 1500, q = "PiratePortQuest", ql = 1, name = "Pirate Millionaire", giver = "Pirate Port Quest Giver", island = "Port Town", pos = CFrame.new(-450.2, 107.6, 5950.7)},
    {lvl = 1525, q = "PiratePortQuest", ql = 2, name = "Pistol Billionaire", giver = "Pirate Port Quest Giver", island = "Port Town", pos = CFrame.new(-450.2, 107.6, 5950.7)},
    {lvl = 1550, q = "PiratePortQuest", ql = 3, name = "Stone", giver = "Pirate Port Quest Giver", island = "Port Town", isBoss = true, pos = CFrame.new(-1109.9, 53.4, 6811.7)},

    -- Hydra Island (1575-1675)
    {lvl = 1575, q = "DragonCrewQuest", ql = 1, name = "Dragon Crew Warrior", giver = "Dragon Crew Quest Giver", island = "Hydra Island", pos = CFrame.new(6735.1, 126.9, -711.1)},
    {lvl = 1600, q = "DragonCrewQuest", ql = 2, name = "Dragon Crew Archer", giver = "Dragon Crew Quest Giver", island = "Hydra Island", pos = CFrame.new(6735.1, 126.9, -711.1)},
    {lvl = 1625, q = "VenomCrewQuest", ql = 1, name = "Hydra Enforcer", giver = "Hydra Town Quest Giver", island = "Hydra Island", pos = CFrame.new(5214.3, 1003.5, 759.5)},
    {lvl = 1650, q = "VenomCrewQuest", ql = 2, name = "Venomous Assailant", giver = "Hydra Town Quest Giver", island = "Hydra Island", pos = CFrame.new(5214.3, 1003.5, 759.5)},
    {lvl = 1675, q = "VenomCrewQuest", ql = 3, name = "Hydra Leader", giver = "Hydra Town Quest Giver", island = "Hydra Island", isBoss = true, pos = CFrame.new(5888.8, 1020.1, -117.8)},

    -- Great Tree (1700-1750)
    {lvl = 1700, q = "MarineTreeIsland", ql = 1, name = "Marine Commodore", giver = "Marine Tree Quest Giver", island = "Great Tree", pos = CFrame.new(2485.7, 73.3, -6788.7)},
    {lvl = 1725, q = "MarineTreeIsland", ql = 2, name = "Marine Rear Admiral", giver = "Marine Tree Quest Giver", island = "Great Tree", pos = CFrame.new(2485.7, 73.3, -6788.7)},
    {lvl = 1750, q = "MarineTreeIsland", ql = 3, name = "Kilo Admiral", giver = "Marine Tree Quest Giver", island = "Great Tree", isBoss = true, pos = CFrame.new(2998.3, 508.8, -7344.3)},

    -- Floating Turtle (1775-1950)
    {lvl = 1775, q = "DeepForestIsland3", ql = 1, name = "Fishman Raider", giver = "Turtle Adventure Quest Giver", island = "Floating Turtle", pos = CFrame.new(-10581.7, 330.8, -8761.2)},
    {lvl = 1800, q = "DeepForestIsland3", ql = 2, name = "Fishman Captain", giver = "Turtle Adventure Quest Giver", island = "Floating Turtle", pos = CFrame.new(-10581.7, 330.8, -8761.2)},
    {lvl = 1825, q = "DeepForestIsland", ql = 1, name = "Forest Pirate", giver = "Deep Forest Quest Giver", island = "Floating Turtle", pos = CFrame.new(-13234.1, 331.4, -7625.5)},
    {lvl = 1850, q = "DeepForestIsland", ql = 2, name = "Mythological Pirate", giver = "Deep Forest Quest Giver", island = "Floating Turtle", pos = CFrame.new(-13234.1, 331.4, -7625.5)},
    {lvl = 1875, q = "DeepForestIsland", ql = 3, name = "Captain Elephant", giver = "Deep Forest Quest Giver", island = "Floating Turtle", isBoss = true, pos = CFrame.new(-13366.0, 321.0, -8485.0)},
    {lvl = 1900, q = "DeepForestIsland2", ql = 1, name = "Jungle Pirate", giver = "Deep Forest Area 2 Quest Giver", island = "Floating Turtle", pos = CFrame.new(-12680.4, 389.9, -9902.1)},
    {lvl = 1925, q = "DeepForestIsland2", ql = 2, name = "Musketeer Pirate", giver = "Deep Forest Area 2 Quest Giver", island = "Floating Turtle", pos = CFrame.new(-12680.4, 389.9, -9902.1)},
    {lvl = 1950, q = "DeepForestIsland2", ql = 3, name = "Beautiful Pirate", giver = "Deep Forest Area 2 Quest Giver", island = "Floating Turtle", isBoss = true, pos = CFrame.new(5366.5, 71.1, -225.9)},

    -- Haunted Castle (1975-2050)
    {lvl = 1975, q = "HauntedQuest1", ql = 1, name = "Reborn Skeleton", giver = "Haunted Castle Quest Giver 1", island = "Haunted Castle", pos = CFrame.new(-9479.3, 141.2, 5566.0)},
    {lvl = 2000, q = "HauntedQuest1", ql = 2, name = "Living Zombie", giver = "Haunted Castle Quest Giver 1", island = "Haunted Castle", pos = CFrame.new(-9479.3, 141.2, 5566.0)},
    {lvl = 2025, q = "HauntedQuest2", ql = 1, name = "Demonic Soul", giver = "Haunted Castle Quest Giver 2", island = "Haunted Castle", pos = CFrame.new(-9517.0, 172.0, 6078.4)},
    {lvl = 2050, q = "HauntedQuest2", ql = 2, name = "Posessed Mummy", giver = "Haunted Castle Quest Giver 2", island = "Haunted Castle", pos = CFrame.new(-9517.0, 172.0, 6078.4)},

    -- Sea of Treats - Peanut Land (2075-2100)
    {lvl = 2075, q = "NutsIslandQuest", ql = 1, name = "Peanut Scout", giver = "Peanut Quest Giver", island = "Sea of Treats", pos = CFrame.new(-2105.6, 37.2, -10195.6)},
    {lvl = 2100, q = "NutsIslandQuest", ql = 2, name = "Peanut President", giver = "Peanut Quest Giver", island = "Sea of Treats", pos = CFrame.new(-2105.6, 37.2, -10195.6)},

    -- Sea of Treats - Ice Cream Land (2125-2175)
    {lvl = 2125, q = "IceCreamIslandQuest", ql = 1, name = "Ice Cream Chef", giver = "Ice Cream Quest Giver", island = "Sea of Treats", pos = CFrame.new(-819.4, 64.9, -10967.3)},
    {lvl = 2150, q = "IceCreamIslandQuest", ql = 2, name = "Ice Cream Commander", giver = "Ice Cream Quest Giver", island = "Sea of Treats", pos = CFrame.new(-819.4, 64.9, -10967.3)},
    {lvl = 2175, q = "IceCreamIslandQuest", ql = 3, name = "Cake Queen", giver = "Ice Cream Quest Giver", island = "Sea of Treats", isBoss = true, pos = CFrame.new(-678.5, 381.9, -11114.3)},

    -- Sea of Treats - Cake Land (2200-2275)
    {lvl = 2200, q = "CakeQuest1", ql = 1, name = "Cookie Crafter", giver = "Cake Quest Giver 1", island = "Sea of Treats", pos = CFrame.new(-2022.3, 36.9, -12031.0)},
    {lvl = 2225, q = "CakeQuest1", ql = 2, name = "Cake Guard", giver = "Cake Quest Giver 1", island = "Sea of Treats", pos = CFrame.new(-2022.3, 36.9, -12031.0)},
    {lvl = 2250, q = "CakeQuest2", ql = 1, name = "Baking Staff", giver = "Cake Quest Giver 2", island = "Sea of Treats", pos = CFrame.new(-1928.3, 37.7, -12840.6)},
    {lvl = 2275, q = "CakeQuest2", ql = 2, name = "Head Baker", giver = "Cake Quest Giver 2", island = "Sea of Treats", pos = CFrame.new(-1928.3, 37.7, -12840.6)},

    -- Sea of Treats - Chocolate Land (2300-2375)
    {lvl = 2300, q = "ChocQuest1", ql = 1, name = "Cocoa Warrior", giver = "Chocolate Quest Giver 1", island = "Sea of Treats", pos = CFrame.new(231.7, 23.8, -12200.3)},
    {lvl = 2325, q = "ChocQuest1", ql = 2, name = "Chocolate Bar Battler", giver = "Chocolate Quest Giver 1", island = "Sea of Treats", pos = CFrame.new(231.7, 23.8, -12200.3)},
    {lvl = 2350, q = "ChocQuest2", ql = 1, name = "Sweet Thief", giver = "Chocolate Quest Giver 2", island = "Sea of Treats", pos = CFrame.new(151.1, 23.8, -12774.7)},
    {lvl = 2375, q = "ChocQuest2", ql = 2, name = "Candy Rebel", giver = "Chocolate Quest Giver 2", island = "Sea of Treats", pos = CFrame.new(151.1, 23.8, -12774.7)},

    -- Sea of Treats - Candy Cane Land (2400-2425)
    {lvl = 2400, q = "CandyQuest1", ql = 1, name = "Candy Pirate", giver = "Candy Cane Quest Giver", island = "Sea of Treats", pos = CFrame.new(-1164.5, 59.2, -14492.7)},
    {lvl = 2425, q = "CandyQuest1", ql = 2, name = "Snow Demon", giver = "Candy Cane Quest Giver", island = "Sea of Treats", pos = CFrame.new(-1164.5, 59.2, -14492.7)},

    -- Tiki Outpost (2450-2575)
    {lvl = 2450, q = "TikiQuest1", ql = 1, name = "Isle Outlaw", giver = "Tiki Quest Giver 1", island = "Tiki Outpost", pos = CFrame.new(-16548.9, 55.6, -172.9)},
    {lvl = 2475, q = "TikiQuest1", ql = 2, name = "Island Boy", giver = "Tiki Quest Giver 1", island = "Tiki Outpost", pos = CFrame.new(-16548.9, 55.6, -172.9)},
    {lvl = 2500, q = "TikiQuest2", ql = 1, name = "Sun-kissed Warrior", giver = "Tiki Quest Giver 2", island = "Tiki Outpost", pos = CFrame.new(-16541.0, 54.8, 1051.5)},
    {lvl = 2525, q = "TikiQuest2", ql = 2, name = "Isle Champion", giver = "Tiki Quest Giver 2", island = "Tiki Outpost", pos = CFrame.new(-16541.0, 54.8, 1051.5)},
    {lvl = 2550, q = "TikiQuest3", ql = 1, name = "Serpent Hunter", giver = "Tiki Quest Giver 3", island = "Tiki Outpost", pos = CFrame.new(-16665.2, 104.5, 1579.6)},
    {lvl = 2575, q = "TikiQuest3", ql = 2, name = "Skull Slayer", giver = "Tiki Quest Giver 3", island = "Tiki Outpost", pos = CFrame.new(-16665.2, 104.5, 1579.6)},

    -- Submerged Island (2600-2700)
    {lvl = 2600, q = "SubmergedQuest1", ql = 1, name = "Reef Bandit", giver = "Submerged Quest Giver 1", island = "Submerged Island", pos = CFrame.new(10780.6, -2088.5, 9260.4)},
    {lvl = 2625, q = "SubmergedQuest1", ql = 2, name = "Coral Pirate", giver = "Submerged Quest Giver 1", island = "Submerged Island", pos = CFrame.new(10780.6, -2088.5, 9260.4)},
    {lvl = 2650, q = "SubmergedQuest2", ql = 1, name = "Sea Chanter", giver = "Submerged Quest Giver 2", island = "Submerged Island", pos = CFrame.new(10883.5, -2086.9, 10034.0)},
    {lvl = 2675, q = "SubmergedQuest2", ql = 2, name = "Ocean Prophet", giver = "Submerged Quest Giver 2", island = "Submerged Island", pos = CFrame.new(10883.5, -2086.9, 10034.0)},
    {lvl = 2675, q = "SubmergedQuest3", ql = 1, name = "High Disciple", giver = "Submerged Quest Giver 3", island = "Submerged Island", pos = CFrame.new(9637.2, -1993.2, 9616.3)},
    {lvl = 2700, q = "SubmergedQuest3", ql = 2, name = "Grand Devotee", giver = "Submerged Quest Giver 3", island = "Submerged Island", pos = CFrame.new(9637.2, -1993.2, 9616.3)}
}

Polar.Data.Bosses = {
    {name = "Stone", q = "PiratePortQuest", ql = 3, giver = "Pirate Port Quest Giver", island = "Port Town", lvl = 1550, cd = 1200, pos = Vector3.new(-1109.9, 53.4, 6811.7)},
    {name = "Hydra Leader", q = "VenomCrewQuest", ql = 3, giver = "Hydra Town Quest Giver", island = "Hydra Island", lvl = 1675, cd = 1800, pos = Vector3.new(5888.8, 1020.1, -117.8)},
    {name = "Kilo Admiral", q = "MarineTreeIsland", ql = 3, giver = "Marine Tree Quest Giver", island = "Great Tree", lvl = 1750, cd = 1800, pos = Vector3.new(2998.3, 508.8, -7344.3)},
    {name = "Captain Elephant", q = "DeepForestIsland", ql = 3, giver = "Deep Forest Quest Giver", island = "Floating Turtle", lvl = 1875, cd = 1800, pos = Vector3.new(-13366.0, 321.0, -8485.0)},
    {name = "Beautiful Pirate", q = "DeepForestIsland2", ql = 3, giver = "Deep Forest Area 2 Quest Giver", island = "Floating Turtle", lvl = 1950, cd = 2700, pos = Vector3.new(5366.5, 71.1, -225.9)},
    {name = "Cake Queen", q = "IceCreamIslandQuest", ql = 3, giver = "Ice Cream Quest Giver", island = "Sea of Treats", lvl = 2175, cd = 1800, pos = Vector3.new(-678.5, 381.9, -11114.3)},
    {name = "Longma", q = nil, ql = nil, giver = nil, island = "Floating Turtle", lvl = 2000, cd = 1800, pos = Vector3.new(-10156.2, 337.8, -9445.9)},
    {name = "Soul Reaper", q = nil, ql = nil, giver = nil, island = "Haunted Castle", lvl = 2100, cd = 3600, pos = Vector3.new(-9517.0, 172.0, 6078.4)},
    {name = "Cake Prince", q = nil, ql = nil, giver = nil, island = "Sea of Treats", lvl = 2300, cd = 3600, pos = Vector3.new(-2137.7, 66.3, -12326.3)},
    {name = "Dough King", q = nil, ql = nil, giver = nil, island = "Sea of Treats", lvl = 2300, cd = 3600, pos = Vector3.new(-2137.7, 66.3, -12326.3)},
    {name = "Tyrant of the Skies", q = nil, ql = nil, giver = nil, island = "Tiki Outpost", lvl = 2200, cd = 1200, pos = Vector3.new(-16234.5, 60.1, 452.3)},
    {name = "rip_indra True Form", q = nil, ql = nil, giver = nil, island = "Castle on the Sea", lvl = 5000, cd = 7200, pos = Vector3.new(-5333.1, 423.8, -2672.9)}
}

-- Mapeos Dinámicos
for _, q in ipairs(Polar.Data.QuestInfo) do
    Polar.Data.QuestToIsland[q.q] = q.island
    Polar.Data.QuestGiver[q.q] = q.giver
end

-- ==================== MOTOR HELPER DE ARMAS Y MISIONES ====================
Polar.Functions = Polar.Functions or {}

local function EquipWeaponLocal()
    if Polar and type(Polar.EquipTool) == "function" then
        return Polar.EquipTool({ types = { "Melee", "Sword", "Blox Fruit" }, checkCombatChild = true }, {
            skipIfAnyEquipped = true,
            waitSec = 0,
        })
    end
    local char = LocalPlayer.Character
    if not char then return nil end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if not hum or hum.Health <= 0 then return nil end
    
    local currentTool = char:FindFirstChildOfClass("Tool")
    if not currentTool then
        local backpack = LocalPlayer:FindFirstChild("Backpack")
        if backpack then
            for _, tool in ipairs(backpack:GetChildren()) do
                if tool:IsA("Tool") and (tool.ToolTip == "Melee" or tool.ToolTip == "Sword" or tool:FindFirstChild("Combat") or tool.ToolTip == "Blox Fruit") then
                    hum:EquipTool(tool)
                    break
                end
            end
        end
    end
    return nil
end

function Polar.Functions:GetActiveQuest()
    if Polar.QuestEngine and Polar.QuestEngine.GetActiveQuestTitle then
        local title = Polar.QuestEngine:GetActiveQuestTitle()
        if title and title ~= "" then
            return title
        end
    end
    local playerGui = LocalPlayer:FindFirstChild("PlayerGui")
    if not playerGui then return nil end
    local mainUI = playerGui:FindFirstChild("Main")
    if not mainUI then return nil end
    local questUI = mainUI:FindFirstChild("Quest")
    if questUI and questUI.Visible then
        local container = questUI:FindFirstChild("Container")
        if container then
            local title = container:FindFirstChild("QuestTitle")
            local titleLbl = (title and title:FindFirstChild("Title")) or title
            if titleLbl and titleLbl:IsA("TextLabel") and titleLbl.Text ~= "" then
                return titleLbl.Text
            end
        end
    end
    return nil
end

function Polar.Functions:AutoAcceptQuest()
    if not getgenv().PolarAutoQuestEnabled then return end
    -- Yield to PolarMastery when it owns the active AutoFarm loop so quests never conflict
    local pm = getgenv().PolarMastery
    if pm and pm.AutoFarm then return end

    local bestQuest = (Polar.QuestEngine and Polar.QuestEngine.GetBestQuest and Polar.QuestEngine:GetBestQuest()) or nil
    if not bestQuest then
        local lvl = Polar.Player and Polar.Player:GetLevel() or 1
        for _, q in ipairs(Polar.Data.QuestInfo) do
            if lvl >= q.lvl and not q.isBoss then
                bestQuest = q
            end
        end
    end
    if not bestQuest then return end

    if Polar.Quest and Polar.Quest.GetTargetEnemyNameFromQuest then
        local currentTarget = Polar.Quest:GetTargetEnemyNameFromQuest()
        if currentTarget and string.lower(currentTarget) == string.lower(bestQuest.name) then
            return
        end
    end

    local hasAny = Polar.QuestEngine and Polar.QuestEngine.HasActiveQuest and Polar.QuestEngine:HasActiveQuest()
    if hasAny and CommF then
        pcall(function() CommF:InvokeServer("AbandonQuest") end)
        task.wait(0.25)
    end

    local giverCF = (Polar.World and Polar.World.GetQuestGiverCFrame and Polar.World:GetQuestGiverCFrame(bestQuest.q, bestQuest.ql, bestQuest.name))
        or (bestQuest.giver and Polar.World and Polar.World.FindNPC and Polar.World:FindNPC(bestQuest.giver))
        or bestQuest.pos
    if giverCF and Polar.Teleport then
        Polar.Teleport:To(giverCF * CFrame.new(0, 2, 3))
        task.wait(0.35)
        pcall(function()
            if CommF then CommF:InvokeServer("StartQuest", bestQuest.q, bestQuest.ql) end
        end)
        task.wait(0.4)
    end
end

-- Only run legacy quest loop if PolarMastery is not loaded
task.spawn(function()
    while isSea3SessionAlive() do
        task.wait(1)
        if not getgenv().PolarMastery and getgenv().PolarAutoQuestEnabled and getgenv().PolarAutoFarmEnabled then
            pcall(function()
                Polar.Functions:AutoAcceptQuest()
            end)
        end
    end
end)

-- ==================== 1. ELITE HUNTER & YAMA AUTOMATION ====================
local EliteNames = {"Urban", "Deandre", "Diablo"}
local AutoEliteRunning = false
local LastEliteTravelAt = 0
local LastEliteTravelIsland = nil

Polar.LastEliteRawResponse = nil
Polar.LastEliteInfo = nil
getgenv().PolarSuppressQuestUpdate = false

-- Restore any previously hooked QuestUpdate callbacks from older hub loads so GuideData/TrackedQuestFrame never break
pcall(function()
    local remotes = ReplicatedStorage:FindFirstChild("Remotes")
    local questUpdate = remotes and remotes:FindFirstChild("QuestUpdate")
    if questUpdate and getconnections and restorefunction and isfunctionhooked then
        for _, c in ipairs(getconnections(questUpdate.OnClientEvent)) do
            if c.Function and isfunctionhooked(c.Function) then
                pcall(restorefunction, c.Function)
            end
        end
    end
end)

local function MatchEliteQuestText(text)
    if type(text) ~= "string" or text == "" then return false end
    local lower = string.lower(text)
    for _, name in ipairs(EliteNames) do
        if string.find(lower, string.lower(name), 1, true) then
            return true
        end
    end
    if string.find(lower, "elite", 1, true) or string.find(lower, "élite", 1, true) then
        return true
    end
    return false
end

function Polar.HasEliteQuest()
    if Polar.QuestEngine and Polar.QuestEngine.GetGuideQuestData then
        local qd = Polar.QuestEngine:GetGuideQuestData()
        if qd then
            if MatchEliteQuestText(qd.Title) or MatchEliteQuestText(qd.QuestName) or MatchEliteQuestText(qd.Name) or MatchEliteQuestText(qd.Description) then
                return true
            end
            if type(qd.Objectives) == "table" then
                for _, obj in pairs(qd.Objectives) do
                    if type(obj) == "table" and (MatchEliteQuestText(obj.Name) or MatchEliteQuestText(obj.Title) or MatchEliteQuestText(obj.Text) or MatchEliteQuestText(obj.Description)) then
                        return true
                    end
                end
            end
        end
    end

    local pgui = LocalPlayer and LocalPlayer:FindFirstChild("PlayerGui")
    if not pgui then return false end
    local tq = pgui:FindFirstChild("TrackedQuestFrame")
    if tq then
        for _, inst in ipairs(tq:GetDescendants()) do
            if inst:IsA("TextLabel") and inst.Text ~= "" and MatchEliteQuestText(inst.Text) then
                return true
            end
        end
    end
    local mainUI = pgui:FindFirstChild("Main")
    local questUI = mainUI and mainUI:FindFirstChild("Quest")
    if questUI and questUI.Visible then
        for _, inst in ipairs(questUI:GetDescendants()) do
            if inst:IsA("TextLabel") and inst.Text ~= "" and MatchEliteQuestText(inst.Text) then
                return true
            end
        end
    end
    return false
end

function Polar.IsNearEliteNPC()
    local char = LocalPlayer and LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if not hrp then return false end
    local npcCF = (Polar.World and Polar.World.FindNPC and Polar.World:FindNPC("Elite Hunter"))
    local npcPos = (npcCF and npcCF.Position) or Vector3.new(-5417.6, 313.1, -2822.9)
    return (hrp.Position - npcPos).Magnitude < 45
end

local function FindNearestSea3IslandName(pos)
    if not pos then return "Sea" end
    local bestName, bestDist = "Sea", math.huge
    local candidates = {
        ["Floating Turtle"] = Vector3.new(-12164.6, 331.0, -8454.9),
        ["Hydra Island"] = Vector3.new(5500.0, 600.0, 0.0),
        ["Port Town"] = Vector3.new(-450.2, 107.6, 5950.7),
        ["Great Tree"] = Vector3.new(2485.7, 73.3, -6788.7),
        ["Castle on the Sea"] = Vector3.new(-5417.6, 313.1, -2822.9),
        ["Haunted Castle"] = Vector3.new(-9500.0, 150.0, 5800.0),
    }
    for name, refPos in pairs(candidates) do
        local d = (pos - refPos).Magnitude
        if d < bestDist then
            bestDist = d
            bestName = name
        end
    end
    return bestName
end

local function ScanLiveEliteMob()
    local enemies = workspace:FindFirstChild("Enemies")
    local chars = workspace:FindFirstChild("Characters")
    for _, container in ipairs({enemies, chars}) do
        if container then
            for _, mob in ipairs(container:GetChildren()) do
                for _, ename in ipairs(EliteNames) do
                    if string.find(mob.Name, ename, 1, true) then
                        local hum = mob:FindFirstChildOfClass("Humanoid")
                        local hrp = mob:FindFirstChild("HumanoidRootPart")
                        if hum and hrp and hum.Health > 0 then
                            return mob, ename, FindNearestSea3IslandName(hrp.Position)
                        end
                    end
                end
            end
        end
    end
    return nil, nil, nil
end

function Polar.SafeQueryEliteHunter(allowQuest)
    if not CommF then return false, nil end

    -- 1. If already holding an Elite quest, return active cached or live info without remote spam
    if Polar.HasEliteQuest and Polar.HasEliteQuest() then
        local _, liveName, liveIsland = ScanLiveEliteMob()
        if liveName then
            local msg = liveName .. " seen near " .. tostring(liveIsland)
            Polar.LastEliteRawResponse = msg
            return true, msg
        end
        return true, Polar.LastEliteRawResponse or "Active Quest"
    end

    -- 2. Read-only mode: NEVER invoke CommF_("EliteHunter", ...) because any non-"Progress" arg accepts the quest and overwrites active quests!
    if not allowQuest then
        local _, liveName, liveIsland = ScanLiveEliteMob()
        if liveName then
            local msg = liveName .. " seen near " .. tostring(liveIsland)
            Polar.LastEliteRawResponse = msg
            return true, msg
        end
        return false, nil
    end

    -- 3. Explicit accept mode (only when Auto Elite Hunter toggle is actively running)
    if Polar.IsNearEliteNPC and not Polar.IsNearEliteNPC() then
        local npcCF = Polar.World and Polar.World.FindNPC and Polar.World:FindNPC("Elite Hunter")
        if npcCF and Polar.Teleport then
            Polar.Teleport:To(npcCF * CFrame.new(0, 2, 3))
            task.wait(0.25)
        end
    end

    local ok, res = pcall(function()
        return CommF:InvokeServer("EliteHunter")
    end)
    if ok and type(res) == "string" then
        Polar.LastEliteRawResponse = res
    end
    return ok, res
end

local EliteIslandFallbacks = {
    ["Floating Turtle"] = CFrame.new(-12528.0, 337.2, -7489.5),
    ["Hydra Island"] = CFrame.new(5749.0, 610.4, -276.0),
    ["Port Town"] = CFrame.new(-450.2, 107.6, 5950.7),
    ["Great Tree"] = CFrame.new(2485.7, 73.3, -6788.7),
    ["Haunted Castle"] = CFrame.new(-9479.3, 141.2, 5566.0),
    ["Castle on the Sea"] = CFrame.new(-5116.3, 315.7, -3133.6),
    ["Castle on Sea"] = CFrame.new(-5116.3, 315.7, -3133.6)
}

local function ExtractActiveEliteInfo(text)
    if type(text) ~= "string" then return nil, nil end
    local lowerText = string.lower(text)
    local foundName, foundIsland = nil, nil
    for _, name in ipairs(EliteNames) do
        if string.find(lowerText, string.lower(name), 1, true) then
            foundName = name
            break
        end
    end
    local islands = {"Floating Turtle", "Hydra Island", "Port Town", "Great Tree", "Haunted Castle", "Castle on the Sea", "Castle on Sea"}
    for _, isl in ipairs(islands) do
        if string.find(lowerText, string.lower(isl), 1, true) then
            foundIsland = isl
            break
        end
    end
    return foundName, foundIsland
end

local function IsEliteUnavailableResponse(text)
    if type(text) ~= "string" then return false end
    local lowerText = string.lower(text)
    return string.find(lowerText, "don't have anything for you", 1, true) ~= nil
        or string.find(lowerText, "come back later", 1, true) ~= nil
        or string.find(lowerText, "nothing for you right now", 1, true) ~= nil
end

task.spawn(function()
    while isSea3SessionAlive() do
        task.wait(1)
        if getgenv().PolarAutoElitePiratesEnabled and not AutoEliteRunning then
            AutoEliteRunning = true
            task.spawn(function()
                while isSea3SessionAlive() and getgenv().PolarAutoElitePiratesEnabled do
                    pcall(function()
                        if not CommF then return end

                        -- 1. Ensure Elite quest is accepted (or read from active GuideData/TrackedQuest)
                        local activeEliteName, activeIsland = nil, nil
                        local eliteUnavailable = false
                        if Polar.HasEliteQuest and Polar.HasEliteQuest() then
                            activeEliteName, activeIsland = ExtractActiveEliteInfo(Polar.LastEliteRawResponse)
                            if not activeEliteName and Polar.QuestEngine and Polar.QuestEngine.GetActiveQuestTitle then
                                activeEliteName = ExtractActiveEliteInfo(Polar.QuestEngine:GetActiveQuestTitle())
                            end
                        end

                        if not activeEliteName then
                            local ok, res = Polar.SafeQueryEliteHunter(true)
                            if ok and type(res) == "string" then
                                activeEliteName, activeIsland = ExtractActiveEliteInfo(res)
                                eliteUnavailable = IsEliteUnavailableResponse(res)
                            end
                        end

                        -- Also check streamed workspace in case Elite Hunter is already nearby
                        if not activeEliteName then
                            local _, liveName, liveIsland = ScanLiveEliteMob()
                            activeEliteName = liveName
                            activeIsland = liveIsland
                        end

                        if not activeEliteName then
                            if eliteUnavailable then
                                getgenv().PolarFastAttackEnabled = false
                                Polar.LastEliteInfo = { Available = false, Reason = "No Elite quest available yet" }
                                task.wait(8)
                                return
                            end
                            task.wait(4)
                            return
                        end

                        Polar.LastEliteInfo = { name = activeEliteName, island = activeIsland or "Unknown" }

                        -- 2. Locate and hunt the active Elite mob
                        local targetElite = nil
                        local enemies = workspace:FindFirstChild("Enemies")
                        local chars = workspace:FindFirstChild("Characters")
                        for _, container in ipairs({enemies, chars}) do
                            if container and not targetElite then
                                for _, npc in ipairs(container:GetChildren()) do
                                    if string.find(npc.Name, activeEliteName, 1, true) then
                                        local hum = npc:FindFirstChildOfClass("Humanoid")
                                        local hrp = npc:FindFirstChild("HumanoidRootPart")
                                        if hum and hrp and hum.Health > 0 then
                                            targetElite = npc
                                            break
                                        end
                                    end
                                end
                            end
                        end

                        if targetElite and targetElite:FindFirstChild("HumanoidRootPart") then
                            LastEliteTravelAt = 0
                            LastEliteTravelIsland = nil
                            local char = LocalPlayer.Character
                            local myHrp = char and char:FindFirstChild("HumanoidRootPart")
                            local eHrp = targetElite.HumanoidRootPart
                            local hoverCF = eHrp.CFrame * CFrame.new(0, 12, 0)
                            if myHrp and (myHrp.Position - hoverCF.Position).Magnitude > 18 then
                                if Polar.Teleport then Polar.Teleport:To(hoverCF) end
                            elseif myHrp then
                                myHrp.CFrame = CFrame.lookAt(hoverCF.Position, eHrp.Position)
                            end
                            EquipWeaponLocal()
                            getgenv().PolarFastAttackEnabled = true
                            VirtualUser:CaptureController()
                            VirtualUser:ClickButton1(Vector2.new(0, 0))
                        else
                            getgenv().PolarFastAttackEnabled = false
                            local islandKey = activeIsland or "Castle on the Sea"
                            local targetCF = EliteIslandFallbacks[islandKey] or CFrame.new(-5417.6, 313.1, -2822.9)
                            local char = LocalPlayer.Character
                            local myHrp = char and char:FindFirstChild("HumanoidRootPart")
                            local needsTravel = not myHrp or (myHrp.Position - targetCF.Position).Magnitude > 1400
                            local now = os.clock()
                            local teleport = Polar.Teleport
                            local teleportBusy = teleport and teleport.IsTeleporting == true
                            local islandChanged = LastEliteTravelIsland ~= islandKey
                            local retryReady = (now - LastEliteTravelAt) >= 18
                            local routeStalled = teleportBusy and (now - LastEliteTravelAt) >= 30
                            if needsTravel and (not teleportBusy or routeStalled) and (islandChanged or retryReady) then
                                LastEliteTravelAt = now
                                LastEliteTravelIsland = islandKey
                                if activeIsland and teleport and teleport.ToIsland then
                                    teleport:ToIsland(activeIsland)
                                elseif teleport then
                                    teleport:To(targetCF)
                                end
                            end
                        end
                    end)
                    task.wait(0.3)
                end
                getgenv().PolarFastAttackEnabled = false
                if Polar.Teleport and Polar.Teleport.Cancel then Polar.Teleport:Cancel() end
                AutoEliteRunning = false
            end)
        end
    end
end)

-- ==================== 2. AUTO RIP_INDRA ====================
local RipIndraRunning = false

task.spawn(function()
    while isSea3SessionAlive() do
        task.wait(1)
        if getgenv().PolarAutoRipIndraEnabled and not RipIndraRunning then
            local lvl = Polar.Player and Polar.Player:GetLevel() or 1
            if lvl < 1500 then
                warn("Polar Hub: Need level 1500+ (Sea 3) for rip_indra.")
                getgenv().PolarAutoRipIndraEnabled = false
            else
                RipIndraRunning = true
                task.spawn(function()
                    while isSea3SessionAlive() and getgenv().PolarAutoRipIndraEnabled do
                        pcall(function()
                            local char = LocalPlayer.Character
                            local myHrp = char and char:FindFirstChild("HumanoidRootPart")
                            local myHum = char and char:FindFirstChildOfClass("Humanoid")
                            if not myHrp or not myHum or myHum.Health <= 0 then
                                task.wait(0.8)
                                return
                            end

                            local enemies = workspace:FindFirstChild("Enemies")
                            local chars = workspace:FindFirstChild("Characters")
                            local enemy = (enemies and (enemies:FindFirstChild("rip_indra True Form") or enemies:FindFirstChild("rip_indra")))
                                or (chars and (chars:FindFirstChild("rip_indra True Form") or chars:FindFirstChild("rip_indra")))
                            local hrp = enemy and enemy:FindFirstChild("HumanoidRootPart")
                            local hum = enemy and enemy:FindFirstChildOfClass("Humanoid")

                            if enemy and hrp and hum and hum.Health > 0 then
                                local hoverCF = hrp.CFrame * CFrame.new(0, 20, 0)
                                if (myHrp.Position - hoverCF.Position).Magnitude > 20 then
                                    if Polar.Teleport then Polar.Teleport:To(hoverCF) end
                                else
                                    myHrp.CFrame = CFrame.lookAt(hoverCF.Position, hrp.Position)
                                end
                                EquipWeaponLocal()
                                getgenv().PolarFastAttackEnabled = true
                                VirtualUser:CaptureController()
                                VirtualUser:ClickButton1(Vector2.new(0, 0))
                            else
                                local backpack = LocalPlayer:FindFirstChild("Backpack")
                                local chalice = (backpack and backpack:FindFirstChild("God's Chalice")) or (char and char:FindFirstChild("God's Chalice"))
                                local mapFolder = workspace:FindFirstChild("Map")
                                local boatCastle = mapFolder and mapFolder:FindFirstChild("Boat Castle")
                                local summoner = boatCastle and (boatCastle:FindFirstChild("Summoner") or boatCastle:FindFirstChild("Detection", true))
                                local summonCF = nil
                                if chalice and summoner then
                                    if summoner:IsA("BasePart") then
                                        summonCF = summoner.CFrame * CFrame.new(0, 3, 0)
                                    elseif summoner:IsA("Model") then
                                        local det = summoner:FindFirstChild("Detection") or summoner.PrimaryPart or summoner:FindFirstChildWhichIsA("BasePart")
                                        if det then summonCF = det.CFrame * CFrame.new(0, 3, 0) end
                                    end
                                end
                                local targetCF = summonCF or CFrame.new(-5333.1, 423.8, -2672.9)
                                if (myHrp.Position - targetCF.Position).Magnitude > 15 then
                                    if Polar.Teleport then Polar.Teleport:To(targetCF) end
                                end
                                if chalice and chalice:IsA("Tool") then
                                    if Polar and type(Polar.EquipTool) == "function" then
                                        Polar.EquipTool(chalice, { forceTool = chalice, waitSec = 0 })
                                    else
                                        pcall(function() myHum:EquipTool(chalice) end)
                                    end
                                end
                            end
                        end)
                        task.wait(0.25)
                    end
                    getgenv().PolarFastAttackEnabled = false
                    if Polar.Teleport and Polar.Teleport.Cancel then Polar.Teleport:Cancel() end
                    RipIndraRunning = false
                end)
            end
        end
    end
end)

-- ==================== 3. AUTO DOUGH KING & CAKE PRINCE ====================
local DoughKingRunning = false

local function GetCocoaCount()
    if Polar and Polar.Inventory and type(Polar.Inventory.GetCount) == "function" then
        local ok, cnt = pcall(Polar.Inventory.GetCount, "Cocoa")
        if ok and type(cnt) == "number" then
            return cnt
        end
    end
    if not CommF then return 0 end
    local ok, inv = pcall(function() return CommF:InvokeServer("getInventory") end)
    if ok and type(inv) == "table" then
        for _, item in ipairs(inv) do
            if type(item) == "table" and (item.Name == "Cocoa" or item.Name == "Conjured Cocoa") then
                return tonumber(item.Count) or tonumber(item.Amount) or 0
            end
        end
    end
    return 0
end

local lastCakeStatusCheck = 0
local lastSweetCraftTry = 0

task.spawn(function()
    while isSea3SessionAlive() do
        task.wait(1)
        if (getgenv().PolarAutoDoughKingEnabled or getgenv().PolarAutoCakePrinceEnabled) and not DoughKingRunning then
            DoughKingRunning = true
            task.spawn(function()
                while isSea3SessionAlive() and (getgenv().PolarAutoDoughKingEnabled or getgenv().PolarAutoCakePrinceEnabled) do
                    pcall(function()
                        local char = LocalPlayer.Character
                        local myHrp = char and char:FindFirstChild("HumanoidRootPart")
                        local myHum = char and char:FindFirstChildOfClass("Humanoid")
                        if not myHrp or not myHum or myHum.Health <= 0 then
                            task.wait(0.8)
                            return
                        end

                        local enemies = workspace:FindFirstChild("Enemies")
                        local chars = workspace:FindFirstChild("Characters")

                        local doughKing = (enemies and enemies:FindFirstChild("Dough King")) or (chars and chars:FindFirstChild("Dough King"))
                        local cakePrince = (enemies and enemies:FindFirstChild("Cake Prince")) or (chars and chars:FindFirstChild("Cake Prince"))
                        local boss = doughKing or cakePrince

                        if boss and boss:FindFirstChild("HumanoidRootPart") then
                            local hum = boss:FindFirstChildOfClass("Humanoid")
                            if hum and hum.Health > 0 then
                                local hoverCF = boss.HumanoidRootPart.CFrame * CFrame.new(0, 18, 0)
                                if (myHrp.Position - hoverCF.Position).Magnitude > 20 then
                                    if Polar.Teleport then Polar.Teleport:To(hoverCF) end
                                else
                                    myHrp.CFrame = CFrame.lookAt(hoverCF.Position, boss.HumanoidRootPart.Position)
                                end
                                EquipWeaponLocal()
                                getgenv().PolarFastAttackEnabled = true
                                VirtualUser:CaptureController()
                                VirtualUser:ClickButton1(Vector2.new(0, 0))
                                return
                            end
                        end

                        -- Auto craft Sweet Chalice via Sweet Crafter when holding God's Chalice + 10 Cocoa
                        local backpack = LocalPlayer:FindFirstChild("Backpack")
                        local hasGodChalice = (backpack and backpack:FindFirstChild("God's Chalice")) or (char and char:FindFirstChild("God's Chalice"))
                        local hasSweetChalice = (backpack and backpack:FindFirstChild("Sweet Chalice")) or (char and char:FindFirstChild("Sweet Chalice"))

                        if getgenv().PolarAutoDoughKingEnabled and not getgenv().PolarIgnoreDoughKingItem and hasGodChalice and not hasSweetChalice and CommF then
                            if tick() - lastSweetCraftTry > 3 and GetCocoaCount() >= 10 then
                                lastSweetCraftTry = tick()
                                local crafterCF = (Polar.World and Polar.World.FindNPC and Polar.World:FindNPC("Sweet Crafter"))
                                    or CFrame.new(223.1, 23.5, -12770.3)
                                if (myHrp.Position - crafterCF.Position).Magnitude > 18 and Polar.Teleport then
                                    Polar.Teleport:To(crafterCF * CFrame.new(0, 2, 3))
                                    task.wait(0.3)
                                end
                                CommF:InvokeServer("SweetChaliceNpc")
                                task.wait(0.4)
                            end
                        end

                        -- Query CakePrinceSpawner status before trying to open Mirror Dimension
                        if CommF and (tick() - lastCakeStatusCheck > 2.5) then
                            lastCakeStatusCheck = tick()
                            local okStatus, status = pcall(function() return CommF:InvokeServer("CakePrinceSpawner", true) end)
                            if okStatus and type(status) == "string" and string.find(string.lower(status), "open the portal") then
                                local shouldOpen = true
                                if getgenv().PolarAutoDoughKingEnabled and not getgenv().PolarAutoCakePrinceEnabled and not getgenv().PolarIgnoreDoughKingItem then
                                    -- In pure Dough King mode, wait for Sweet Chalice unless ignoring Chalice requirement
                                    shouldOpen = hasSweetChalice ~= nil
                                end
                                if shouldOpen then
                                    local dripCF = (Polar.World and Polar.World.FindNPC and Polar.World:FindNPC("drip_mama"))
                                        or CFrame.new(-2137.7, 66.3, -12326.3)
                                    if (myHrp.Position - dripCF.Position).Magnitude > 20 and Polar.Teleport then
                                        Polar.Teleport:To(dripCF * CFrame.new(0, 2, 3))
                                        task.wait(0.3)
                                    end
                                    CommF:InvokeServer("CakePrinceSpawner")
                                    task.wait(0.4)
                                end
                            end
                        end

                        -- Farm Cake Land mobs to decrement portal counter
                        local cakeMobs = {"Cookie Crafter", "Cake Guard", "Baking Staff", "Head Baker"}
                        local targetMob = nil
                        if enemies then
                            local bestDist = math.huge
                            for _, mob in ipairs(enemies:GetChildren()) do
                                for _, name in ipairs(cakeMobs) do
                                    if mob.Name == name then
                                        local hum = mob:FindFirstChildOfClass("Humanoid")
                                        local hrp = mob:FindFirstChild("HumanoidRootPart")
                                        if hum and hrp and hum.Health > 0 then
                                            local d = (myHrp.Position - hrp.Position).Magnitude
                                            if d < bestDist then
                                                bestDist = d
                                                targetMob = mob
                                            end
                                            break
                                        end
                                    end
                                end
                            end
                        end

                        if targetMob and targetMob:FindFirstChild("HumanoidRootPart") then
                            local tHrp = targetMob.HumanoidRootPart
                            local hoverCF = tHrp.CFrame * CFrame.new(0, 12, 0)
                            if (myHrp.Position - hoverCF.Position).Magnitude > 18 then
                                if Polar.Teleport then Polar.Teleport:To(hoverCF) end
                            else
                                myHrp.CFrame = CFrame.lookAt(hoverCF.Position, tHrp.Position)
                            end
                            EquipWeaponLocal()
                            getgenv().PolarFastAttackEnabled = true
                            VirtualUser:CaptureController()
                            VirtualUser:ClickButton1(Vector2.new(0, 0))
                        else
                            local waitCF = CFrame.new(-2022.3, 36.9, -12031.0)
                            if (myHrp.Position - waitCF.Position).Magnitude > 25 and Polar.Teleport then
                                Polar.Teleport:To(waitCF)
                            end
                        end
                    end)
                    task.wait(0.25)
                end
                getgenv().PolarFastAttackEnabled = false
                if Polar.Teleport and Polar.Teleport.Cancel then Polar.Teleport:Cancel() end
                DoughKingRunning = false
            end)
        end
    end
end)

-- ==================== 4. AUTO BONES & DEATH KING (HAUNTED CASTLE) ====================
local AutoBonesRunning = false

local function MatchHauntedTarget(text, expectedName)
    if type(text) ~= "string" or text == "" then return false end
    local lower = string.lower(text)
    if expectedName then
        local lowerExp = string.lower(expectedName)
        if string.find(lower, lowerExp, 1, true) then return true end
        if string.find(lowerExp, "mummy", 1, true) and (string.find(lower, "momi", 1, true) or string.find(lower, "possessed", 1, true) or string.find(lower, "posessed", 1, true)) then return true end
        if string.find(lowerExp, "skeleton", 1, true) and string.find(lower, "esquelet", 1, true) then return true end
        if string.find(lowerExp, "zombie", 1, true) and string.find(lower, "zomb", 1, true) then return true end
        if string.find(lowerExp, "soul", 1, true) and string.find(lower, "alma", 1, true) then return true end
        return false
    end
    for _, kw in ipairs({"skeleton", "zombie", "soul", "mummy", "esquelet", "zomb", "alma", "momi", "haunted"}) do
        if string.find(lower, kw, 1, true) then return true end
    end
    return false
end

local function HasHauntedQuestActive(expectedName)
    if Polar.QuestEngine and Polar.QuestEngine.GetGuideQuestData then
        local qd = Polar.QuestEngine:GetGuideQuestData()
        if qd then
            if Polar.Quest and Polar.Quest.GetTargetEnemyNameFromQuest then
                local currentTarget = Polar.Quest:GetTargetEnemyNameFromQuest()
                if currentTarget and MatchHauntedTarget(currentTarget, expectedName) then
                    return true
                end
            end
        end
    end

    local pgui = LocalPlayer:FindFirstChild("PlayerGui")
    local tq = pgui and pgui:FindFirstChild("TrackedQuestFrame")
    if tq then
        local frame = tq:FindFirstChild("Frame")
        if frame and frame.Visible then
            local descText = ""
            local matchedObjective = false
            for _, inst in ipairs(frame:GetDescendants()) do
                if inst:IsA("TextLabel") and inst.Text ~= "" then
                    local c, m = inst.Text:match("(%d+)%s*/%s*(%d+)")
                    if c and m and tonumber(m) > 0 and tonumber(c) >= tonumber(m) then
                        return false
                    end
                    descText = descText .. " " .. inst.Text
                    if MatchHauntedTarget(inst.Text, expectedName) then
                        matchedObjective = true
                    end
                end
            end
            if matchedObjective then return true end
            if not expectedName and descText ~= "" then return MatchHauntedTarget(descText, nil) end
            return false
        end
    end
    local mainUI = pgui and pgui:FindFirstChild("Main")
    local questUI = mainUI and mainUI:FindFirstChild("Quest")
    if questUI and questUI.Visible then
        local container = questUI:FindFirstChild("Container")
        local title = container and (container:FindFirstChild("QuestTitle") and container.QuestTitle:FindFirstChild("Title") or container:FindFirstChild("QuestTitle"))
        if title and title.Text and title.Text ~= "" then
            return MatchHauntedTarget(title.Text, expectedName)
        end
    end
    return false
end

-- Bucle Independiente de Auto Spin Huesos (Death King) - Verifica saldo antes de girar
task.spawn(function()
    while isSea3SessionAlive() do
        task.wait(2.5)
        if getgenv().PolarAutoSpinBones then
            pcall(function()
                if not CommF then return end
                local ok, checkRes = pcall(function() return CommF:InvokeServer("Bones", "Check") end)
                local canSpin = true
                if ok and type(checkRes) == "number" and checkRes < 50 then
                    canSpin = false
                elseif ok and type(checkRes) == "table" then
                    local bones = tonumber(checkRes.Bones or checkRes.Count or checkRes[1])
                    local spinsLeft = tonumber(checkRes.Spins or checkRes.SpinsLeft or checkRes[2])
                    if (bones and bones < 50) or (spinsLeft and spinsLeft <= 0) then
                        canSpin = false
                    end
                end
                if canSpin then
                    CommF:InvokeServer("Bones", "Buy", 1, 1)
                end
            end)
        end
    end
end)

-- Bucle fallback de Auto Farm Huesos si PolarMastery no esta activo
task.spawn(function()
    while isSea3SessionAlive() do
        task.wait(0.5)
        if getgenv().PolarAutoBonesEnabled and not AutoBonesRunning then
            AutoBonesRunning = true
            task.spawn(function()
                while isSea3SessionAlive() and getgenv().PolarAutoBonesEnabled do
                    pcall(function()
                        local pm = getgenv().PolarMastery
                        if pm and pm.AutoBones then
                            task.wait(0.5)
                            return
                        end
                        local char = LocalPlayer.Character
                        local hrp = char and char:FindFirstChild("HumanoidRootPart")
                        local hum = char and char:FindFirstChildOfClass("Humanoid")
                        if not hrp or not hum or hum.Health <= 0 then
                            task.wait(1)
                            return
                        end

                        local lvl = Polar.Player and Polar.Player:GetLevel() or 1
                        local qName = "HauntedQuest2"
                        local qIndex = 2
                        local targetMobName = "Posessed Mummy"
                        local fallbackQuestPos = CFrame.new(-9517.0, 172.0, 6078.4)

                        if lvl < 2000 then
                            qName = "HauntedQuest1"
                            qIndex = 1
                            targetMobName = "Reborn Skeleton"
                            fallbackQuestPos = CFrame.new(-9479.3, 141.2, 5566.0)
                        elseif lvl < 2025 then
                            qName = "HauntedQuest1"
                            qIndex = 2
                            targetMobName = "Living Zombie"
                            fallbackQuestPos = CFrame.new(-9479.3, 141.2, 5566.0)
                        elseif lvl < 2050 then
                            qName = "HauntedQuest2"
                            qIndex = 1
                            targetMobName = "Demonic Soul"
                            fallbackQuestPos = CFrame.new(-9517.0, 172.0, 6078.4)
                        end

                        local questPos = (Polar.World and Polar.World.GetQuestGiverCFrame and Polar.World:GetQuestGiverCFrame(qName, qIndex, targetMobName)) or fallbackQuestPos

                        local backpack = LocalPlayer:FindFirstChild("Backpack")
                        local hasEssence = (backpack and backpack:FindFirstChild("Hallow Essence")) or (char and char:FindFirstChild("Hallow Essence"))
                        if hasEssence then
                            if Polar.Teleport then Polar.Teleport:To(CFrame.new(-8925.4, 147.2, 6055.1)) end
                            task.wait(0.8)
                            if CommF then pcall(function() CommF:InvokeServer("SummonSoulReaper") end) end
                        end

                        local hasQuest = HasHauntedQuestActive(targetMobName)
                        if not hasQuest then
                            if (hrp.Position - questPos.Position).Magnitude > 15 then
                                if Polar.Teleport then Polar.Teleport:To(questPos * CFrame.new(0, 2, 3)) end
                            end
                            if CommF then
                                local res = CommF:InvokeServer("StartQuest", qName, qIndex)
                                if res == 0 then
                                    task.wait(0.3)
                                end
                            end
                            task.wait(0.3)
                            return
                        end

                        local enemies = workspace:FindFirstChild("Enemies")
                        local chars = workspace:FindFirstChild("Characters")
                        local soulReaper = (enemies and enemies:FindFirstChild("Soul Reaper")) or (chars and chars:FindFirstChild("Soul Reaper"))
                        local targetNpc = nil

                        if soulReaper and soulReaper:FindFirstChild("HumanoidRootPart") and soulReaper:FindFirstChildOfClass("Humanoid") and soulReaper.Humanoid.Health > 0 then
                            targetNpc = soulReaper
                        elseif enemies then
                            local bestDist = math.huge
                            local lowerMob = string.lower(targetMobName)
                            for _, npc in ipairs(enemies:GetChildren()) do
                                if string.find(string.lower(npc.Name), lowerMob, 1, true) then
                                    local nHrp = npc:FindFirstChild("HumanoidRootPart")
                                    local nHum = npc:FindFirstChildOfClass("Humanoid")
                                    if nHrp and nHum and nHum.Health > 0 then
                                        local d = (hrp.Position - nHrp.Position).Magnitude
                                        if d < bestDist then
                                            bestDist = d
                                            targetNpc = npc
                                        end
                                    end
                                end
                            end
                        end

                        if targetNpc and targetNpc:FindFirstChild("HumanoidRootPart") then
                            local tHrp = targetNpc.HumanoidRootPart
                            local targetHoverCF = tHrp.CFrame * CFrame.new(0, (Polar.Combat and Polar.Combat.HoverHeight) or 12.5, 0)

                            if Polar.Combat and type(Polar.Combat.AcquireHover) == "function" then
                                Polar.Combat:AcquireHover(hrp, { owner = "sea3" })
                            else
                                local hoverBv = hrp:FindFirstChild("Polar_PlayerHover")
                                if not hoverBv then
                                    hoverBv = Instance.new("BodyVelocity")
                                    hoverBv.Name = "Polar_PlayerHover"
                                    hoverBv.MaxForce = Vector3.new(1e9, 1e9, 1e9)
                                    hoverBv.Velocity = Vector3.zero
                                    hoverBv.Parent = hrp
                                else
                                    hoverBv.Velocity = Vector3.zero
                                end
                            end

                            local dist = (hrp.Position - targetHoverCF.Position).Magnitude
                            if dist > 15 then
                                if Polar.Teleport then Polar.Teleport:To(targetHoverCF) end
                            else
                                hrp.CFrame = CFrame.lookAt(targetHoverCF.Position, tHrp.Position)
                                hrp.AssemblyLinearVelocity = Vector3.zero
                                hrp.AssemblyAngularVelocity = Vector3.zero
                            end

                            if enemies and targetNpc ~= soulReaper then
                                local brought = 1
                                for _, other in ipairs(enemies:GetChildren()) do
                                    if other ~= targetNpc and string.find(string.lower(other.Name), string.lower(targetMobName), 1, true) then
                                        local oHrp = other:FindFirstChild("HumanoidRootPart")
                                        local oHum = other:FindFirstChildOfClass("Humanoid")
                                        if oHrp and oHum and oHum.Health > 0 and (oHrp.Position - tHrp.Position).Magnitude <= 300 then
                                            if brought < 4 then
                                                brought = brought + 1
                                                for _, p in ipairs(other:GetDescendants()) do
                                                    if p:IsA("BasePart") then p.CanCollide = false end
                                                end
                                                local angle = brought * (2 * math.pi / 4)
                                                oHrp.CFrame = tHrp.CFrame * CFrame.new(math.cos(angle) * 2.5, 0, math.sin(angle) * 2.5)
                                                oHrp.AssemblyLinearVelocity = Vector3.zero
                                                oHum.WalkSpeed = 0
                                            end
                                        end
                                    end
                                end
                            end

                            EquipWeaponLocal()
                            getgenv().PolarFastAttackEnabled = true
                        else
                            local hoverBv = hrp:FindFirstChild("Polar_PlayerHover")
                            if hoverBv then hoverBv:Destroy() end
                            local waitPos = (Polar.World and Polar.World.GetEnemySpawnPosition and Polar.World:GetEnemySpawnPosition(targetMobName)) or questPos
                            if (hrp.Position - waitPos.Position).Magnitude > 25 and Polar.Teleport then
                                Polar.Teleport:To(waitPos * CFrame.new(0, 15, 0))
                            end
                        end
                    end)
                    task.wait(0.15)
                end

                local char = LocalPlayer.Character
                local hrp = char and char:FindFirstChild("HumanoidRootPart")
                if hrp then
                    local hoverBv = hrp:FindFirstChild("Polar_PlayerHover")
                    if hoverBv then hoverBv:Destroy() end
                end
                getgenv().PolarFastAttackEnabled = false
                if Polar.Teleport and Polar.Teleport.Cancel then Polar.Teleport:Cancel() end
                AutoBonesRunning = false
            end)
        end
    end
end)

-- ==================== 5. AUTO PULL YAMA & LONGMA (TUSHITA) ====================
function Polar.Functions:AutoPullYama()
    pcall(function()
        local mapFolder = workspace:FindFirstChild("Map")
        local waterfall = mapFolder and mapFolder:FindFirstChild("Waterfall")
        local sealedKatana = waterfall and waterfall:FindFirstChild("SealedKatana")
        local hitbox = sealedKatana and (sealedKatana:FindFirstChild("Hitbox") or sealedKatana:FindFirstChildWhichIsA("BasePart"))
        local caveCF = (hitbox and (hitbox.CFrame * CFrame.new(0, 2, 0))) or CFrame.new(5229.8, 2.3, 983.4)

        if Polar.Teleport then Polar.Teleport:To(caveCF) end
        task.wait(0.6)

        -- Check Elite Hunter progress first and trigger interactive ClickDetector / ProximityPrompt in Waterfall
        local okProg, progRes = false, nil
        if CommF then
            okProg, progRes = pcall(function() return CommF:InvokeServer("EliteHunter", "Progress") end)
        end

        local interacted = false
        if sealedKatana then
            for _, d in ipairs(sealedKatana:GetDescendants()) do
                if d:IsA("ClickDetector") and fireclickdetector then
                    pcall(fireclickdetector, d)
                    interacted = true
                elseif d:IsA("ProximityPrompt") and fireproximityprompt then
                    pcall(fireproximityprompt, d)
                    interacted = true
                end
            end
        end

        local msg = interacted and "Triggered Yama SealedKatana interaction." or "Moved to Yama SealedKatana cavern."
        if okProg and progRes ~= nil then
            msg = msg .. " Progress: " .. tostring(progRes)
        end
        if Polar and type(Polar.Notify) == "function" then
            Polar.Notify("Polar Hub", msg, 4)
        elseif PolarUI and PolarUI.Notify then
            PolarUI:Notify({ Title = "Polar Hub", Content = msg, Duration = 4 })
        end
    end)
end

function Polar.Functions:AutoKillLongma()
    pcall(function()
        local char = LocalPlayer.Character
        local myHrp = char and char:FindFirstChild("HumanoidRootPart")
        local longmaRoom = CFrame.new(-10220.5, 333.1, -9420.2)
        local enemies = workspace:FindFirstChild("Enemies")
        local longma = enemies and enemies:FindFirstChild("Longma")

        if longma and longma:FindFirstChild("HumanoidRootPart") then
            local hoverCF = longma.HumanoidRootPart.CFrame * CFrame.new(0, 12, 0)
            if myHrp and (myHrp.Position - hoverCF.Position).Magnitude > 18 then
                if Polar.Teleport then Polar.Teleport:To(hoverCF) end
            elseif myHrp then
                myHrp.CFrame = CFrame.lookAt(hoverCF.Position, longma.HumanoidRootPart.Position)
            end
            EquipWeaponLocal()
            getgenv().PolarFastAttackEnabled = true
            VirtualUser:CaptureController()
            VirtualUser:ClickButton1(Vector2.new(0, 0))
        else
            if Polar.Teleport then Polar.Teleport:To(longmaRoom) end
        end
    end)
end

-- ==================== 5.5 HORNED MAN (RAINBOW SAVIOR) & CITIZEN (MUSKETEER HAT) ====================
-- Verified against Update 31 DialoguesList.HornedMan, DialoguesList.Citizen,
-- PlayerScripts.CitizenQuestPro, ReplicatedStorage.Quests.CitizenQuest, and live NPC coordinates.
local HORNED_MAN_FALLBACK = Vector3.new(-11893.66, 929.66, -8760.6)
local CITIZEN_FALLBACK = Vector3.new(-12441.6, 330.77, -7676.2)
local CITIZEN_TREASURE_POS = Vector3.new(-12513.28, 334.00, -9871.69)

local HORNED_MAN_STAGES = {
    { idx = 1, name = "Stone", island = "Port Town", pos = Vector3.new(-1109.9, 53.4, 6811.7), patterns = { "stone" } },
    { idx = 2, name = "Hydra Leader", island = "Hydra Island", pos = Vector3.new(5888.8, 1020.1, -117.8), patterns = { "hydra leader", "island empress", "empress" } },
    { idx = 3, name = "Kilo Admiral", island = "Great Tree", pos = Vector3.new(2998.3, 508.8, -7344.3), patterns = { "kilo admiral", "kilo" } },
    { idx = 4, name = "Captain Elephant", island = "Floating Turtle", pos = Vector3.new(-13366.0, 321.0, -8485.0), patterns = { "captain elephant", "elephant" } },
    { idx = 5, name = "Beautiful Pirate", island = "Floating Turtle", pos = Vector3.new(5366.5, 71.1, -225.9), patterns = { "beautiful pirate", "beautiful" } },
}

local FOREST_PIRATE_SPAWNS = {
    Vector3.new(-13601, 332, -7742),
    Vector3.new(-13280, 332, -7898),
    Vector3.new(-13652, 332, -7895),
    Vector3.new(-13514, 332, -8009),
    Vector3.new(-13106, 332, -7706),
    Vector3.new(-13346, 332, -7631),
}

local function notifySea3(msg, dur)
    if Polar and type(Polar.Notify) == "function" then
        Polar.Notify("Polar Hub", msg, dur or 3)
    elseif PolarUI and PolarUI.Notify then
        PolarUI:Notify({ Title = "Polar Hub", Content = msg, Duration = dur or 3 })
    end
end

local function formatMMSS(sec)
    sec = math.max(0, math.floor(tonumber(sec) or 0))
    return string.format("%02d:%02d", math.floor(sec / 60), sec % 60)
end

local function getNPCPos(npcName, fallbackPos)
    if Polar.World and Polar.World.FindNPC then
        local ok, cf = pcall(function() return Polar.World:FindNPC(npcName) end)
        if ok and cf then
            if typeof(cf) == "CFrame" then return cf.Position end
            if typeof(cf) == "Vector3" then return cf end
        end
    end
    for _, root in ipairs({ workspace:FindFirstChild("NPCs"), ReplicatedStorage:FindFirstChild("NPCs") }) do
        local npc = root and root:FindFirstChild(npcName)
        if npc then
            local ok, cf = pcall(function() return npc:GetPivot() end)
            if ok and cf then return cf.Position end
        end
    end
    return fallbackPos
end

local function releaseQuestHover()
    local char = LocalPlayer and LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if Polar.Combat and type(Polar.Combat.ReleaseHover) == "function" then
        pcall(function() Polar.Combat:ReleaseHover("sea3_quest") end)
    end
    if hrp then
        local bv = hrp:FindFirstChild("Polar_PlayerHover")
        if bv then bv:Destroy() end
    end
end

local function engageQuestTarget(targetMob, hoverY)
    local char = LocalPlayer and LocalPlayer.Character
    local myHrp = char and char:FindFirstChild("HumanoidRootPart")
    local myHum = char and char:FindFirstChildOfClass("Humanoid")
    if not myHrp or not myHum or myHum.Health <= 0 then return false end
    local tHrp = targetMob and (targetMob:FindFirstChild("HumanoidRootPart") or targetMob:FindFirstChild("Head") or targetMob.PrimaryPart)
    if not tHrp then return false end

    hoverY = hoverY or 14
    local hoverCF = CFrame.new(tHrp.Position + Vector3.new(0, hoverY, 0))
    if Polar.Combat and type(Polar.Combat.AcquireHover) == "function" then
        pcall(function() Polar.Combat:AcquireHover(myHrp, { owner = "sea3_quest" }) end)
    else
        local bv = myHrp:FindFirstChild("Polar_PlayerHover")
        if not bv then
            bv = Instance.new("BodyVelocity")
            bv.Name = "Polar_PlayerHover"
            bv.MaxForce = Vector3.new(1e9, 1e9, 1e9)
            bv.Velocity = Vector3.zero
            bv.Parent = myHrp
        else
            bv.Velocity = Vector3.zero
        end
    end

    if (myHrp.Position - hoverCF.Position).Magnitude > 18 then
        if Polar.Teleport and Polar.Teleport.To then
            Polar.Teleport:To(hoverCF)
        else
            myHrp.CFrame = CFrame.lookAt(hoverCF.Position, tHrp.Position)
        end
    else
        myHrp.CFrame = CFrame.lookAt(hoverCF.Position, tHrp.Position)
        myHrp.AssemblyLinearVelocity = Vector3.zero
        myHrp.AssemblyAngularVelocity = Vector3.zero
    end

    EquipWeaponLocal()
    if Polar.Combat and type(Polar.Combat.ExecuteAttack) == "function" then
        local hitPart = (type(Polar.Combat.GetValidHitPart) == "function" and Polar.Combat:GetValidHitPart(targetMob)) or tHrp
        pcall(function() Polar.Combat:ExecuteAttack(targetMob, hitPart, { range = 65 }) end)
    else
        getgenv().PolarFastAttackEnabled = true
        pcall(function()
            VirtualUser:CaptureController()
            VirtualUser:ClickButton1(Vector2.new(0, 0))
        end)
    end
    return true
end

local function parseHornedManResponse(res)
    if res == 1 then
        return {
            ok = true,
            done = true,
            raw = res,
            stage = nil,
            summary = "Completada (Rainbow Savior desbloqueado)",
        }
    end
    if type(res) ~= "string" or res == "" then
        return {
            ok = false,
            done = false,
            raw = res,
            stage = nil,
            summary = "Sin respuesta de Horned Man (" .. tostring(res) .. ")",
        }
    end
    local lower = string.lower(res)
    local matched = nil
    for _, st in ipairs(HORNED_MAN_STAGES) do
        for _, pat in ipairs(st.patterns) do
            if string.find(lower, pat, 1, true) then
                matched = st
                break
            end
        end
        if matched then break end
    end
    if matched then
        return {
            ok = true,
            done = false,
            raw = res,
            stage = matched,
            summary = string.format("Etapa %d/5: %s (%s)", matched.idx, matched.name, matched.island),
        }
    end
    return {
        ok = true,
        done = false,
        raw = res,
        stage = nil,
        summary = res,
    }
end

local function describeBossState(bossName)
    local mob, container, _, hp, maxHp = findLiveMobAnywhere(bossName)
    if mob then
        local pct = (hp and maxHp and maxHp > 0) and math.floor((hp / maxHp) * 100) or nil
        if container == "ReplicatedStorage" then
            return pct and string.format("Vivo (Streaming, %d%%)", pct) or "Vivo (Streaming)"
        end
        return pct and string.format("Vivo (%d%%)", pct) or "Vivo"
    end
    local BS = Polar.BossSystem
    if BS and BS.GetBossStatusInfo then
        local ok, info = pcall(function() return BS.GetBossStatusInfo(bossName) end)
        if ok and type(info) == "table" then
            local rem = tonumber(info.remainingSeconds or info.remaining or info.Remaining or info.secondsLeft or info.timer)
            if rem and rem > 0 then
                return "Respawn en " .. formatMMSS(rem)
            end
            if info.status == "DEAD" and type(info.timerText) == "string" and info.timerText ~= "" and info.timerText ~= "00:00" then
                return "Respawn en " .. info.timerText
            end
            if type(info.status) == "string" and info.status ~= "" then
                return info.status
            end
        end
    end
    return "No detectado / Esperando respawn"
end

function Polar.Functions:GetHornedManStatus()
    if not CommF then
        return { ok = false, done = false, summary = "CommF_ no disponible" }
    end
    local ok, res = pcall(function() return CommF:InvokeServer("HornedMan") end)
    if not ok then
        return { ok = false, done = false, summary = "Error consultando Horned Man" }
    end
    local info = parseHornedManResponse(res)
    if info.stage then
        info.bossState = describeBossState(info.stage.name)
    end
    Polar.LastHornedManStatus = info
    return info
end

function Polar.Functions:GetCitizenStatus()
    if not CommF then
        return { ok = false, done = false, summary = "CommF_ no disponible" }
    end
    local ok1, prog = pcall(function() return CommF:InvokeServer("CitizenQuestProgress") end)
    local ok2, step = pcall(function() return CommF:InvokeServer("CitizenQuestProgress", "Citizen") end)
    if not ok1 or type(prog) ~= "table" then
        return { ok = false, done = false, summary = "Error consultando Citizen" }
    end
    local kb = prog.KilledBandits == true
    local ko = prog.KilledBoss == true
    local ft = prog.FoundTreasure == true
    local stepNum = (ok2 and type(step) == "number") and step or nil
    local done = kb and ko and ft
    local info = {
        ok = true,
        done = done,
        step = stepNum,
        prog = { KilledBandits = kb, KilledBoss = ko, FoundTreasure = ft },
    }
    if done then
        info.stage = 3
        info.summary = (stepNum == 4)
            and "Completada (Musketeer Hat + Instinct V2)"
            or "Completada (Musketeer Hat obtenida)"
    elseif not kb then
        info.stage = 0
        info.summary = "Etapa 1/3: Derrotar 50 Forest Pirates (Lv. 1800+)"
    elseif not ko then
        info.stage = 1
        info.bossState = describeBossState("Captain Elephant")
        info.summary = "Etapa 2/3: Captain Elephant (" .. info.bossState .. ")"
    else
        info.stage = 2
        info.summary = "Etapa 3/3: Recoger tesoro oculto en Floating Turtle"
    end
    Polar.LastCitizenStatus = info
    return info
end

function Polar.Functions:TravelToHornedMan()
    local pos = getNPCPos("Horned Man", HORNED_MAN_FALLBACK)
    if Polar.Teleport and Polar.Teleport.To then
        Polar.Teleport:To(CFrame.new(pos + Vector3.new(0, 3, 4)))
    end
end

function Polar.Functions:TravelToCitizen()
    local pos = getNPCPos("Citizen", CITIZEN_FALLBACK)
    if Polar.Teleport and Polar.Teleport.To then
        Polar.Teleport:To(CFrame.new(pos + Vector3.new(0, 3, 4)))
    end
end

function Polar.Functions:TravelToCitizenTreasure()
    if Polar.Teleport and Polar.Teleport.To then
        Polar.Teleport:To(CFrame.new(CITIZEN_TREASURE_POS + Vector3.new(0, 3, 0)))
    end
end

local function hasForestPirateQuestActive()
    if Polar.QuestEngine and Polar.QuestEngine.GetGuideQuestData then
        local qd = Polar.QuestEngine:GetGuideQuestData()
        if qd and qd.Info and type(qd.Info.Task) == "table" then
            for taskKey in pairs(qd.Info.Task) do
                if type(taskKey) == "string" and string.find(string.lower(taskKey), "forest pirate", 1, true) then
                    return true
                end
            end
        end
    end
    local activeTitle = Polar.Functions:GetActiveQuest()
    if type(activeTitle) == "string" and string.find(string.lower(activeTitle), "forest pirate", 1, true) then
        return true
    end
    local pgui = LocalPlayer and LocalPlayer:FindFirstChild("PlayerGui")
    local tq = pgui and pgui:FindFirstChild("TrackedQuestFrame")
    if tq then
        for _, inst in ipairs(tq:GetDescendants()) do
            if inst:IsA("TextLabel") and type(inst.Text) == "string" and string.find(string.lower(inst.Text), "forest pirate", 1, true) then
                return true
            end
        end
    end
    return false
end

local function formatHornedManCard(info)
    if not info then return "Sin datos" end
    if info.done then
        return "Estado: Completada\nRecompensa: Rainbow Savior Aura"
    end
    local lines = { info.summary or "Sin datos" }
    if info.stage then
        lines[#lines + 1] = "Jefe: " .. info.stage.name .. " | " .. (info.bossState or describeBossState(info.stage.name))
    end
    if type(info.raw) == "string" and info.raw ~= "" and info.raw ~= info.summary then
        lines[#lines + 1] = "NPC: " .. info.raw
    end
    return table.concat(lines, "\n")
end

local function formatCitizenCard(info)
    if not info then return "Sin datos" end
    if not info.ok then return info.summary or "Sin datos" end
    local p = info.prog or {}
    return string.format(
        "%s\nBandidos (50): %s | Jefe: %s | Tesoro: %s",
        info.summary or "",
        p.KilledBandits and "Listo" or "Pendiente",
        p.KilledBoss and "Listo" or "Pendiente",
        p.FoundTreasure and "Listo" or "Pendiente"
    )
end

local function UpdateSea3Para(para, text)
    if not para then return end
    if para.SetDesc then para:SetDesc(text)
    elseif para.Set then para:Set(text)
    elseif type(para) == "table" and para.Desc then para.Desc.Text = text end
end

local HornedManStatusPara = nil
local CitizenStatusPara = nil
local HornedManToggleObj = nil
local CitizenToggleObj = nil
local HornedManRunning = false
local CitizenRunning = false

local function startHornedManLoop()
    if HornedManRunning then return end
    HornedManRunning = true
    task.spawn(function()
        local acceptedStage = nil
        local activeStage = nil
        local sawAliveStage = nil
        local lastQueryAt = 0
        local currentInfo = nil
        local lastUiText = ""
        local function setCard(txt)
            if txt ~= lastUiText then
                lastUiText = txt
                UpdateSea3Para(HornedManStatusPara, txt)
            end
        end

        while isSea3SessionAlive() and getgenv().PolarAutoHornedManEnabled do
            local okStep, errStep = pcall(function()
                local char = LocalPlayer and LocalPlayer.Character
                local myHrp = char and char:FindFirstChild("HumanoidRootPart")
                local myHum = char and char:FindFirstChildOfClass("Humanoid")
                if not myHrp or not myHum or myHum.Health <= 0 then
                    task.wait(0.8)
                    return
                end

                if not currentInfo or (os.clock() - lastQueryAt) >= 4 then
                    currentInfo = Polar.Functions:GetHornedManStatus()
                    lastQueryAt = os.clock()
                end

                if currentInfo.done then
                    setCard(formatHornedManCard(currentInfo))
                    getgenv().PolarAutoHornedManEnabled = false
                    if HornedManToggleObj and HornedManToggleObj.Set then
                        pcall(function() HornedManToggleObj:Set(false) end)
                    end
                    notifySea3("Horned Man completada (Rainbow Savior)", 4)
                    return
                end

                local stage = currentInfo.stage
                if stage then
                    activeStage = stage
                elseif activeStage and type(currentInfo.raw) == "string" then
                    local lowerRaw = string.lower(currentInfo.raw)
                    if string.find(lowerRaw, "talk to me", 1, true) or string.find(lowerRaw, "when you're done", 1, true) then
                        stage = activeStage
                        currentInfo.stage = activeStage
                    end
                end
                if not stage then
                    setCard(formatHornedManCard(currentInfo) .. "\nAccion: Yendo a Horned Man...")
                    local hPos = getNPCPos("Horned Man", HORNED_MAN_FALLBACK)
                    if (myHrp.Position - hPos).Magnitude > 22 then
                        if Polar.Teleport and Polar.Teleport.To then
                            Polar.Teleport:To(CFrame.new(hPos + Vector3.new(0, 3, 4)))
                        end
                    end
                    if CommF then
                        pcall(function() CommF:InvokeServer("HornedMan", "Bet") end)
                    end
                    task.wait(1.0)
                    currentInfo = Polar.Functions:GetHornedManStatus()
                    lastQueryAt = os.clock()
                    return
                end

                -- Ensure current stage prompt is accepted via CommF_("HornedMan", "Bet") once per stage
                if acceptedStage ~= stage.idx then
                    setCard(formatHornedManCard(currentInfo) .. "\nAccion: Aceptando etapa en Horned Man...")
                    local hPos = getNPCPos("Horned Man", HORNED_MAN_FALLBACK)
                    if (myHrp.Position - hPos).Magnitude > 22 then
                        if Polar.Teleport and Polar.Teleport.To then
                            Polar.Teleport:To(CFrame.new(hPos + Vector3.new(0, 3, 4)))
                        end
                    end
                    if CommF then
                        pcall(function() CommF:InvokeServer("HornedMan", "Bet") end)
                    end
                    acceptedStage = stage.idx
                    activeStage = stage
                    task.wait(0.5)
                    currentInfo = Polar.Functions:GetHornedManStatus()
                    lastQueryAt = os.clock()
                    if currentInfo.done then return end
                    if currentInfo.stage and currentInfo.stage.idx ~= stage.idx then
                        acceptedStage = nil
                        activeStage = currentInfo.stage
                        return
                    end
                end

                -- Hunt stage boss (checks Enemies, Characters, and ReplicatedStorage)
                local boss, container, bossPos = findLiveMobAnywhere(stage.name)
                if boss and container == "ReplicatedStorage" and bossPos then
                    releaseQuestHover()
                    setCard(formatHornedManCard(currentInfo) .. "\nAccion: Acercando para cargar " .. stage.name)
                    if Polar.Teleport and Polar.Teleport.To then
                        Polar.Teleport:To(CFrame.new(bossPos + Vector3.new(0, 18, 0)))
                    end
                    task.wait(0.8)
                    return
                elseif boss then
                    sawAliveStage = stage.idx
                    local bState = describeBossState(stage.name)
                    currentInfo.bossState = bState
                    setCard(formatHornedManCard(currentInfo) .. "\nAccion: Atacando " .. stage.name)
                    engageQuestTarget(boss, 14)
                    task.wait(0.08)
                    return
                end

                -- Boss disappeared after being alive -> verify progression immediately
                releaseQuestHover()
                if sawAliveStage == stage.idx then
                    sawAliveStage = nil
                    acceptedStage = nil
                    activeStage = nil
                    task.wait(0.8)
                    currentInfo = Polar.Functions:GetHornedManStatus()
                    lastQueryAt = os.clock()
                    setCard(formatHornedManCard(currentInfo))
                    return
                end

                local bState = describeBossState(stage.name)
                currentInfo.bossState = bState
                setCard(formatHornedManCard(currentInfo) .. "\nAccion: Esperando en spawn")
                local spawnCF = CFrame.new(stage.pos + Vector3.new(0, 22, 0))
                if (myHrp.Position - spawnCF.Position).Magnitude > 35 then
                    if Polar.Teleport and Polar.Teleport.To then
                        Polar.Teleport:To(spawnCF)
                    end
                end
                task.wait(1.0)
            end)
            if not okStep then
                warn("[Polar Hub] Horned Man error: " .. tostring(errStep))
                task.wait(1.0)
            end
        end

        releaseQuestHover()
        getgenv().PolarFastAttackEnabled = false
        if Polar.Teleport and Polar.Teleport.Cancel then pcall(function() Polar.Teleport:Cancel() end) end
        HornedManRunning = false
    end)
end

-- Keep the UI and cross-module callers on the same activation path. In particular,
-- setting only PolarAutoHornedManEnabled does not start the worker or request its
-- Forge lease.
local function setAutoHornedManEnabled(value)
    local enabled = value == true
    getgenv()._PolarForgeWantHornedMan = enabled
    getgenv().PolarAutoHornedManEnabled = enabled
    if enabled then
        getgenv()._PolarForgeWantCitizen = false
        getgenv().PolarAutoCitizenEnabled = false
        if CitizenToggleObj and CitizenToggleObj.Set then
            pcall(function() CitizenToggleObj:Set(false) end)
        end
        startHornedManLoop()
    else
        releaseQuestHover()
    end
    return true
end

Polar.SetAutoHornedManEnabled = setAutoHornedManEnabled

local function setAutoEliteHunterEnabled(value)
    local enabled = value == true
    getgenv()._PolarForgeWantElite = enabled
    getgenv().PolarAutoElitePiratesEnabled = enabled
    return true
end

Polar.SetAutoEliteHunterEnabled = setAutoEliteHunterEnabled

local function startCitizenLoop()
    if CitizenRunning then return end
    CitizenRunning = true
    task.spawn(function()
        local lastProgAt = 0
        local currentInfo = nil
        local spawnIdx = 1
        local lastUiText = ""
        local function setCard(txt)
            if txt ~= lastUiText then
                lastUiText = txt
                UpdateSea3Para(CitizenStatusPara, txt)
            end
        end

        while isSea3SessionAlive() and getgenv().PolarAutoCitizenEnabled do
            local okStep, errStep = pcall(function()
                local char = LocalPlayer and LocalPlayer.Character
                local myHrp = char and char:FindFirstChild("HumanoidRootPart")
                local myHum = char and char:FindFirstChildOfClass("Humanoid")
                if not myHrp or not myHum or myHum.Health <= 0 then
                    task.wait(0.8)
                    return
                end

                if not currentInfo or (os.clock() - lastProgAt) >= 1.5 then
                    currentInfo = Polar.Functions:GetCitizenStatus()
                    lastProgAt = os.clock()
                end

                if currentInfo.done then
                    setCard(formatCitizenCard(currentInfo))
                    getgenv().PolarAutoCitizenEnabled = false
                    if CitizenToggleObj and CitizenToggleObj.Set then
                        pcall(function() CitizenToggleObj:Set(false) end)
                    end
                    notifySea3("Citizen Quest completada (Musketeer Hat)", 4)
                    return
                end

                local p = currentInfo.prog or {}

                -- Stage 0: 50 Forest Pirates (CitizenQuest, 1)
                if not p.KilledBandits then
                    local lvl = (Polar.Player and Polar.Player.GetLevel and Polar.Player:GetLevel()) or 1
                    if lvl < 1800 then
                        setCard("Requiere nivel 1800+ (actual: " .. tostring(lvl) .. ")")
                        getgenv().PolarAutoCitizenEnabled = false
                        if CitizenToggleObj and CitizenToggleObj.Set then
                            pcall(function() CitizenToggleObj:Set(false) end)
                        end
                        return
                    end

                    if not hasForestPirateQuestActive() then
                        releaseQuestHover()
                        setCard(formatCitizenCard(currentInfo) .. "\nAccion: Aceptando CitizenQuest...")
                        local cPos = getNPCPos("Citizen", CITIZEN_FALLBACK)
                        if (myHrp.Position - cPos).Magnitude > 22 then
                            if Polar.Teleport and Polar.Teleport.To then
                                Polar.Teleport:To(CFrame.new(cPos + Vector3.new(0, 3, 4)))
                            end
                        end
                        local hasAny = Polar.QuestEngine and Polar.QuestEngine.HasActiveQuest and Polar.QuestEngine:HasActiveQuest()
                        if hasAny and CommF then
                            pcall(function() CommF:InvokeServer("AbandonQuest") end)
                            task.wait(0.25)
                        end
                        if CommF then
                            pcall(function() CommF:InvokeServer("StartQuest", "CitizenQuest", 1) end)
                        end
                        task.wait(0.5)
                        return
                    end

                    local enemies = workspace:FindFirstChild("Enemies")
                    local targetMob, bestDist = nil, math.huge
                    if enemies then
                        for _, mob in ipairs(enemies:GetChildren()) do
                            if mob.Name == "Forest Pirate" then
                                local mHrp = mob:FindFirstChild("HumanoidRootPart")
                                local mHum = mob:FindFirstChildOfClass("Humanoid")
                                if mHrp and mHum and mHum.Health > 0 then
                                    local d = (myHrp.Position - mHrp.Position).Magnitude
                                    if d < bestDist then
                                        bestDist = d
                                        targetMob = mob
                                    end
                                end
                            end
                        end
                    end

                    if targetMob then
                        setCard(formatCitizenCard(currentInfo) .. "\nAccion: Atacando Forest Pirate")
                        local tHrp = targetMob:FindFirstChild("HumanoidRootPart")
                        if enemies and tHrp then
                            local brought = 1
                            for _, other in ipairs(enemies:GetChildren()) do
                                if other ~= targetMob and other.Name == "Forest Pirate" and brought < 4 then
                                    local oHrp = other:FindFirstChild("HumanoidRootPart")
                                    local oHum = other:FindFirstChildOfClass("Humanoid")
                                    if oHrp and oHum and oHum.Health > 0 and (oHrp.Position - tHrp.Position).Magnitude <= 220 then
                                        brought = brought + 1
                                        for _, bp in ipairs(other:GetDescendants()) do
                                            if bp:IsA("BasePart") then bp.CanCollide = false end
                                        end
                                        local ang = brought * (2 * math.pi / 4)
                                        oHrp.CFrame = tHrp.CFrame * CFrame.new(math.cos(ang) * 2.5, 0, math.sin(ang) * 2.5)
                                        oHrp.AssemblyLinearVelocity = Vector3.zero
                                        oHum.WalkSpeed = 0
                                    end
                                end
                            end
                        end
                        engageQuestTarget(targetMob, 15)
                        task.wait(0.08)
                    else
                        releaseQuestHover()
                        setCard(formatCitizenCard(currentInfo) .. "\nAccion: Buscando Forest Pirate...")
                        local sp = FOREST_PIRATE_SPAWNS[spawnIdx] or FOREST_PIRATE_SPAWNS[1]
                        spawnIdx = (spawnIdx % #FOREST_PIRATE_SPAWNS) + 1
                        if Polar.Teleport and Polar.Teleport.To then
                            Polar.Teleport:To(CFrame.new(sp + Vector3.new(0, 18, 0)))
                        end
                        task.wait(0.8)
                    end
                    return
                end

                -- Stage 1: Captain Elephant
                if not p.KilledBoss then
                    local boss, container, bossPos = findLiveMobAnywhere("Captain Elephant")
                    if boss and container == "ReplicatedStorage" and bossPos then
                        releaseQuestHover()
                        setCard(formatCitizenCard(currentInfo) .. "\nAccion: Acercando para cargar Captain Elephant")
                        if Polar.Teleport and Polar.Teleport.To then
                            Polar.Teleport:To(CFrame.new(bossPos + Vector3.new(0, 18, 0)))
                        end
                        task.wait(0.8)
                        return
                    elseif boss then
                        setCard(formatCitizenCard(currentInfo) .. "\nAccion: Atacando Captain Elephant")
                        engageQuestTarget(boss, 14)
                        task.wait(0.08)
                        return
                    end
                    releaseQuestHover()
                    setCard(formatCitizenCard(currentInfo) .. "\nAccion: Esperando respawn Captain Elephant")
                    local spawnCF = CFrame.new(Vector3.new(-13366.0, 321.0, -8485.0) + Vector3.new(0, 22, 0))
                    if (myHrp.Position - spawnCF.Position).Magnitude > 35 then
                        if Polar.Teleport and Polar.Teleport.To then
                            Polar.Teleport:To(spawnCF)
                        end
                    end
                    task.wait(1.0)
                    return
                end

                -- Stage 2: Hidden Treasure in Floating Turtle
                releaseQuestHover()
                setCard(formatCitizenCard(currentInfo) .. "\nAccion: Recogiendo tesoro en Floating Turtle")
                if (myHrp.Position - CITIZEN_TREASURE_POS).Magnitude > 14 then
                    if Polar.Teleport and Polar.Teleport.To then
                        Polar.Teleport:To(CFrame.new(CITIZEN_TREASURE_POS + Vector3.new(0, 2, 0)))
                    end
                    task.wait(0.6)
                end

                local map = workspace:FindFirstChild("Map")
                local turtle = map and map:FindFirstChild("Turtle")
                local tr = turtle and turtle:FindFirstChild("Treasure", true)
                local trPart = tr and (tr:IsA("BasePart") and tr or tr:FindFirstChildWhichIsA("BasePart", true))
                if trPart then
                    if firetouchinterest then
                        pcall(firetouchinterest, myHrp, trPart, 0)
                        task.wait(0.05)
                        pcall(firetouchinterest, myHrp, trPart, 1)
                    end
                    myHrp.CFrame = trPart.CFrame + Vector3.new(0, 1.5, 0)
                end
                if CommF then
                    pcall(function() CommF:InvokeServer("CitizenQuestProgress", "FoundTreasure") end)
                end
                task.wait(0.6)
                currentInfo = Polar.Functions:GetCitizenStatus()
                lastProgAt = os.clock()
                setCard(formatCitizenCard(currentInfo))
            end)
            if not okStep then
                warn("[Polar Hub] Citizen error: " .. tostring(errStep))
                task.wait(1.0)
            end
        end

        releaseQuestHover()
        getgenv().PolarFastAttackEnabled = false
        if Polar.Teleport and Polar.Teleport.Cancel then pcall(function() Polar.Teleport:Cancel() end) end
        CitizenRunning = false
    end)
end

-- ==================== INTERFAZ Y CONTROLES SEA 3 ====================

local BossNamesList = {}
for _, b in ipairs(Polar.Data.Bosses) do
    if b.q or b.name == "Longma" then
        table.insert(BossNamesList, b.name)
    end
end

-- Sync Sea 3 bosses with Boss Hunter dropdown in TabHome
if Polar.SetBossList then
    Polar.SetBossList(BossNamesList, "Stone")
elseif Polar.BossDropdown and Polar.BossDropdown.SetValues then
    Polar.BossDropdown:SetValues(BossNamesList)
    if Polar.BossDropdown.Set then
        Polar.BossDropdown:Set("Stone")
    end
end
getgenv().PolarSelectedBossToFarm = "Stone"
if PolarMastery then PolarMastery.SelectedBoss = "Stone" end
if Polar.UpdateBossHunterStatus then
    Polar.UpdateBossHunterStatus("Stone")
end

if TabQuest then
    clearTabSections(TabQuest)

    TabQuest:AddSection("Misiones Sea 3")

    HornedManStatusPara = TabQuest:AddParagraph({
        Title = "Horned Man (Rainbow Haki)",
        Text = "Cargando estado..."
    })

    HornedManToggleObj = TabQuest:AddToggle({
        Name = "Auto Horned Man",
        Default = getgenv().PolarAutoHornedManEnabled == true,
        Callback = function(Value)
            setAutoHornedManEnabled(Value)
        end
    })

    TabQuest:AddButton({
        Name = "Ir a Horned Man",
        Callback = function()
            Polar.Functions:TravelToHornedMan()
            notifySea3("Yendo a Horned Man", 2)
        end
    })

    CitizenStatusPara = TabQuest:AddParagraph({
        Title = "Citizen (Musketeer Hat)",
        Text = "Cargando estado..."
    })

    CitizenToggleObj = TabQuest:AddToggle({
        Name = "Auto Citizen Quest",
        Default = getgenv().PolarAutoCitizenEnabled == true,
        Callback = function(Value)
            getgenv()._PolarForgeWantCitizen = (Value == true)
            getgenv().PolarAutoCitizenEnabled = Value
            if Value then
                getgenv()._PolarForgeWantHornedMan = false
                getgenv().PolarAutoHornedManEnabled = false
                if HornedManToggleObj and HornedManToggleObj.Set then
                    pcall(function() HornedManToggleObj:Set(false) end)
                end
                startCitizenLoop()
            else
                releaseQuestHover()
            end
        end
    })

    TabQuest:AddButton({
        Name = "Ir a Citizen",
        Callback = function()
            Polar.Functions:TravelToCitizen()
            notifySea3("Yendo a Citizen", 2)
        end
    })

    TabQuest:AddButton({
        Name = "Ir a Tesoro Citizen",
        Callback = function()
            Polar.Functions:TravelToCitizenTreasure()
            notifySea3("Yendo a tesoro en Floating Turtle", 2)
        end
    })

    TabQuest:AddButton({
        Name = "Actualizar Misiones",
        Callback = function()
            task.spawn(function()
                local hInfo = Polar.Functions:GetHornedManStatus()
                local cInfo = Polar.Functions:GetCitizenStatus()
                UpdateSea3Para(HornedManStatusPara, formatHornedManCard(hInfo))
                UpdateSea3Para(CitizenStatusPara, formatCitizenCard(cInfo))
                notifySea3("Estados de Horned Man y Citizen actualizados", 2)
            end)
        end
    })

    -- Selector de misiones generales Sea 3 (Lv. 1500 - 2700+)
    local sea3QuestOptions = {}
    local sea3QuestByLabel = {}
    for _, q in ipairs(Polar.Data.QuestInfo) do
        local tag = q.isBoss and " [Boss]" or ""
        local lbl = string.format("Lv.%d - %s (%s)%s", q.lvl, q.name, q.island, tag)
        table.insert(sea3QuestOptions, lbl)
        sea3QuestByLabel[lbl] = q
    end
    local selectedSea3Quest = sea3QuestByLabel[sea3QuestOptions[1]]

    local function formatQuestInfo(q)
        if not q then return "Selecciona una mision." end
        return string.format(
            "Enemigo: %s%s\nNivel Req: %d | Isla: %s\nNPC: %s | Quest: %s (#%d)",
            q.name, q.isBoss and " (Boss)" or "", q.lvl, q.island,
            tostring(q.giver or "N/A"), tostring(q.q), tonumber(q.ql) or 1
        )
    end

    local QuestDetailPara = TabQuest:AddParagraph({
        Title = "Mision Seleccionada",
        Text = formatQuestInfo(selectedSea3Quest)
    })

    TabQuest:AddDropdown({
        Name = "Seleccionar Mision Sea 3",
        Options = sea3QuestOptions,
        Default = sea3QuestOptions[1],
        Callback = function(val)
            selectedSea3Quest = sea3QuestByLabel[val] or selectedSea3Quest
            UpdateSea3Para(QuestDetailPara, formatQuestInfo(selectedSea3Quest))
        end
    })

    TabQuest:AddButton({
        Name = "Ir a NPC de Mision",
        Callback = function()
            if not selectedSea3Quest then return end
            local targetCF = (Polar.World and Polar.World.GetQuestGiverCFrame and Polar.World:GetQuestGiverCFrame(selectedSea3Quest.q, selectedSea3Quest.ql, selectedSea3Quest.name))
                or (selectedSea3Quest.giver and Polar.World and Polar.World.FindNPC and Polar.World:FindNPC(selectedSea3Quest.giver))
                or selectedSea3Quest.pos
            if typeof(targetCF) == "Vector3" then targetCF = CFrame.new(targetCF) end
            if targetCF and Polar.Teleport and Polar.Teleport.To then
                Polar.Teleport:To(targetCF * CFrame.new(0, 2, 3))
                notifySea3("Yendo a " .. tostring(selectedSea3Quest.giver or selectedSea3Quest.island), 2)
            end
        end
    })

    TabQuest:AddButton({
        Name = "Aceptar Mision",
        Callback = function()
            if not selectedSea3Quest or not CommF then return end
            task.spawn(function()
                local targetCF = (Polar.World and Polar.World.GetQuestGiverCFrame and Polar.World:GetQuestGiverCFrame(selectedSea3Quest.q, selectedSea3Quest.ql, selectedSea3Quest.name))
                    or (selectedSea3Quest.giver and Polar.World and Polar.World.FindNPC and Polar.World:FindNPC(selectedSea3Quest.giver))
                    or selectedSea3Quest.pos
                if typeof(targetCF) == "Vector3" then targetCF = CFrame.new(targetCF) end
                if targetCF and Polar.Teleport and Polar.Teleport.To then
                    Polar.Teleport:To(targetCF * CFrame.new(0, 2, 3))
                    task.wait(0.35)
                end
                local hasAny = Polar.QuestEngine and Polar.QuestEngine.HasActiveQuest and Polar.QuestEngine:HasActiveQuest()
                if hasAny then
                    pcall(function() CommF:InvokeServer("AbandonQuest") end)
                    task.wait(0.2)
                end
                local ok, res = pcall(function() return CommF:InvokeServer("StartQuest", selectedSea3Quest.q, selectedSea3Quest.ql) end)
                notifySea3(ok and ("Mision solicitada: " .. selectedSea3Quest.name) or ("Error: " .. tostring(res)), 3)
            end)
        end
    })

    TabQuest:AddSection("Special Events")

    TabQuest:AddToggle({
        Name = "Auto Elite Hunter",
        Default = false,
        Callback = function(Value)
            setAutoEliteHunterEnabled(Value)
        end
    })

    AutoPirateRaidToggle = TabQuest:AddToggle({
        Name = "Auto Pirate Raid",
        Default = getgenv()._PolarForgeWantPirateRaid == true,
        Callback = function(Value)
            local enabled = Value == true
            getgenv()._PolarForgeWantPirateRaid = enabled
            getgenv().PolarAutoPirateRaidEnabled = enabled
            if not enabled and Polar.Forge and type(Polar.Forge.CancelTask) == "function" then
                Polar.Forge:CancelTask("castle_pirate_raid", "user_disabled")
            end
        end
    })

    TabQuest:AddToggle({
        Name = "Auto rip_indra",
        Default = false,
        Callback = function(Value)
            getgenv().PolarAutoRipIndraEnabled = Value
        end
    })

    TabQuest:AddToggle({
        Name = "Auto Dough King",
        Default = false,
        Callback = function(Value)
            getgenv()._PolarForgeWantDoughKing = (Value == true)
            getgenv().PolarAutoDoughKingEnabled = Value
        end
    })

    TabQuest:AddToggle({
        Name = "Auto Cake Prince",
        Default = false,
        Callback = function(Value)
            getgenv()._PolarForgeWantCakePrince = (Value == true)
            getgenv().PolarAutoCakePrinceEnabled = Value
        end
    })

    TabQuest:AddToggle({
        Name = "Auto Bones",
        Default = false,
        Callback = function(Value)
            getgenv()._PolarForgeWantBones = (Value == true)
            getgenv().PolarAutoBonesEnabled = Value
            if PolarMastery then
                if Value then
                    PolarMastery.AutoFarm = false
                    PolarMastery.AutoFarmBoss = false
                    PolarMastery.AutoBones = true
                else
                    PolarMastery:StopAll()
                end
            end
        end
    })

    TabQuest:AddToggle({
        Name = "Auto Spin Bones",
        Default = false,
        Callback = function(Value)
            getgenv().PolarAutoSpinBones = Value
        end
    })

    TabQuest:AddButton({
        Name = "Pull Yama Sword",
        Callback = function()
            Polar.Functions:AutoPullYama()
        end
    })

    TabQuest:AddButton({
        Name = "Kill Longma",
        Callback = function()
            Polar.Functions:AutoKillLongma()
        end
    })
    -- Refresh inicial asincrono de Horned Man y Citizen en TabQuest
    task.spawn(function()
        if not isSea3SessionAlive() then return end
        local hInfo = Polar.Functions:GetHornedManStatus()
        local cInfo = Polar.Functions:GetCitizenStatus()
        UpdateSea3Para(HornedManStatusPara, formatHornedManCard(hInfo))
        UpdateSea3Para(CitizenStatusPara, formatCitizenCard(cInfo))
    end)
end

if TabStatus then
    clearTabSections(TabStatus)

    local BS = Polar.BossSystem
    if BS and BS.InitTracker then
        BS.InitTracker()
        BS.SetupReactiveListeners()
    end

    local SelectedStatusBoss = "Stone"

    local function GetBossStatusCard(bossName)
        if BS and BS.GetBossStatusCard then
            return BS.GetBossStatusCard(bossName or SelectedStatusBoss)
        end
        return "Loading..."
    end

    local function UpdatePara(para, text)
        if not para then return end
        if para.SetDesc then para:SetDesc(text)
        elseif para.Set then para:Set(text)
        elseif type(para) == "table" and para.Desc then para.Desc.Text = text end
    end

    TabStatus:AddSection("Boss Status")

    local LabelSelectedBossInfo = TabStatus:AddParagraph({
        Title = "Stone",
        Text = GetBossStatusCard("Stone")
    })

    TabStatus:AddDropdown({
        Name = "Select Boss to Inspect",
        Options = BossNamesList,
        Default = "Stone",
        Callback = function(value)
            local resolved = BS and BS.FindBossData(value)
            SelectedStatusBoss = resolved and resolved.name or value
            if LabelSelectedBossInfo and LabelSelectedBossInfo.SetTitle then
                LabelSelectedBossInfo:SetTitle(tostring(SelectedStatusBoss))
            end
            UpdatePara(LabelSelectedBossInfo, GetBossStatusCard(SelectedStatusBoss))
        end
    })

    TabStatus:AddButton({
        Name = "Refresh Boss Status",
        Callback = function()
            if LabelSelectedBossInfo and LabelSelectedBossInfo.SetTitle then
                LabelSelectedBossInfo:SetTitle(tostring(SelectedStatusBoss))
            end
            UpdatePara(LabelSelectedBossInfo, GetBossStatusCard(SelectedStatusBoss))
            if Polar and type(Polar.Notify) == "function" then
                Polar.Notify("Polar Hub", "Boss status actualizado", 2)
            elseif PolarUI and PolarUI.Notify then
                PolarUI:Notify({ Title = "Polar Hub", Content = "Boss status actualizado", Duration = 2 })
            end
        end
    })

    TabStatus:AddButton({
        Name = "Teleport to Boss",
        Callback = function()
            local bData = (BS and BS.FindBossData(SelectedStatusBoss)) or Polar.Data.Bosses[1]
            if bData and bData.pos then
                if Polar and type(Polar.Notify) == "function" then
                    Polar.Notify("Polar Hub", "Teleporting to " .. bData.name .. "...", 3)
                elseif PolarUI and PolarUI.Notify then
                    PolarUI:Notify({ Title = "Polar Hub", Content = "Teleporting to " .. bData.name .. "...", Duration = 3 })
                end
                local destCF = CFrame.new(bData.pos + Vector3.new(0, 15, 0))
                if Polar.Teleport and Polar.Teleport.To then
                    Polar.Teleport:To(destCF)
                elseif getgenv().PolarBypassTeleport then
                    getgenv().PolarBypassTeleport(destCF)
                else
                    local char = LocalPlayer.Character
                    local hrp = char and char:FindFirstChild("HumanoidRootPart")
                    if hrp then hrp.CFrame = destCF end
                end
            end
        end
    })

    TabStatus:AddSection("Event Radar")

    local LabelRipIndra = TabStatus:AddParagraph({ Title = "rip_indra", Text = "Scanning..." })
    local LabelCakePrince = TabStatus:AddParagraph({ Title = "Cake Prince", Text = "Scanning..." })
    local LabelDoughKing = TabStatus:AddParagraph({ Title = "Dough King", Text = "Scanning..." })
    local LabelElitePirates = TabStatus:AddParagraph({ Title = "Elite Hunter", Text = "Scanning..." })
    local LabelMirage = TabStatus:AddParagraph({ Title = "Mirage Island", Text = "Scanning ocean..." })
    local LabelSoulReaper = TabStatus:AddParagraph({ Title = "Soul Reaper", Text = "Scanning..." })
    local LabelSea3Quests = TabStatus:AddParagraph({ Title = "Misiones Sea 3", Text = "Scanning..." })

    local function getMoonPhase()
        local lighting = game:GetService("Lighting")
        local clock = lighting.ClockTime
        local sky = lighting:FindFirstChildOfClass("Sky")
        local moonTex = sky and sky.MoonTextureId or ""
        if moonTex:find("9709149431") or moonTex:find("Full") or moonTex:find("full") then
            return "Luna Llena"
        end
        local isNight = (clock < 6 or clock > 18)
        return isNight and "Noche" or "Dia"
    end

    local EliteNames = {"Urban", "Deandre", "Diablo"}
    local lastQuestSummaryAt = 0
    local lastQuestSummaryText = "Misiones Sea 3: Consultando..."

    task.spawn(function()
        while isSea3SessionAlive() do
            pcall(function()
                local map = workspace:FindFirstChild("Map") or workspace

                -- Helper de formato con soporte ReplicatedStorage (NPCStreaming)
                local function formatBossRadar(displayName, islandFallback, names)
                    local mob, container, _, hp, maxHp = findLiveMobAnywhere(names)
                    if mob then
                        local pct = (hp and maxHp and maxHp > 0) and math.floor((hp / maxHp) * 100) or nil
                        local st = (container == "ReplicatedStorage") and "Vivo (Streaming)" or "Vivo"
                        if pct then
                            return string.format("Nombre: %s\nIsla: %s\nEstado: %s\nVida: %d%%", displayName, islandFallback, st, pct)
                        end
                        return string.format("Nombre: %s\nIsla: %s\nEstado: %s", displayName, islandFallback, st)
                    end
                    return string.format("Nombre: %s\nIsla: %s\nEstado: Muerto", displayName, islandFallback)
                end

                -- 1. rip_indra
                UpdatePara(LabelRipIndra, formatBossRadar("rip_indra", "Castle on Sea", {"rip_indra True Form", "rip_indra"}))

                -- 2. Cake Prince
                UpdatePara(LabelCakePrince, formatBossRadar("Cake Prince", "Sea of Treats", "Cake Prince"))

                -- 3. Dough King
                UpdatePara(LabelDoughKing, formatBossRadar("Dough King", "Sea of Treats", "Dough King"))

                -- 4. Elite Hunter (Escaneo seguro local incluyendo ReplicatedStorage)
                local eliteInfo = nil
                local hasQuest = Polar.HasEliteQuest and Polar.HasEliteQuest()
                pcall(function()
                    local ok, res = Polar.SafeQueryEliteHunter(false)
                    if ok and type(res) == "string" then
                        local foundName, foundIsland = ExtractActiveEliteInfo(res)
                        if foundName then
                            eliteInfo = {
                                name = foundName,
                                island = foundIsland or "Mar"
                            }
                            Polar.LastEliteInfo = eliteInfo
                        end
                    end
                end)

                local liveElite, eliteContainer, elitePos, eHp, eMaxHp = findLiveMobAnywhere(EliteNames)
                if not eliteInfo and liveElite then
                    eliteInfo = {
                        name = liveElite.Name,
                        island = FindNearestSea3IslandName(elitePos),
                    }
                    Polar.LastEliteInfo = eliteInfo
                end

                if not eliteInfo and hasQuest and Polar.LastEliteInfo then
                    eliteInfo = Polar.LastEliteInfo
                end

                if eliteInfo then
                    local suffix = hasQuest and " (Misión Activa)" or ""
                    if liveElite then
                        local st = (eliteContainer == "ReplicatedStorage") and "Vivo (Streaming)" or "Vivo"
                        local pct = (eHp and eMaxHp and eMaxHp > 0) and math.floor((eHp / eMaxHp) * 100) or nil
                        if pct then
                            UpdatePara(LabelElitePirates, string.format("Nombre: %s\nIsla: %s\nEstado: %s%s\nVida: %d%%", eliteInfo.name, eliteInfo.island, st, suffix, pct))
                        else
                            UpdatePara(LabelElitePirates, string.format("Nombre: %s\nIsla: %s\nEstado: %s%s", eliteInfo.name, eliteInfo.island, st, suffix))
                        end
                    else
                        UpdatePara(LabelElitePirates, string.format("Nombre: %s\nIsla: %s\nEstado: Vivo%s", eliteInfo.name, eliteInfo.island, suffix))
                    end
                else
                    UpdatePara(LabelElitePirates, "Nombre: Elite Hunter\nIsla: Desconocida\nEstado: Muerto")
                end

                -- 5. Mirage Island
                local worldOrigin = workspace:FindFirstChild("_WorldOrigin")
                local worldLocations = worldOrigin and worldOrigin:FindFirstChild("Locations")
                local localLocations = workspace:FindFirstChild("Locations")
                local mirageFound = (map and map:FindFirstChild("MysticIsland"))
                    or (workspace:FindFirstChild("MysticIsland"))
                    or (worldLocations and worldLocations:FindFirstChild("Mirage"))
                    or (localLocations and localLocations:FindFirstChild("Mirage Island"))

                if mirageFound then
                    UpdatePara(LabelMirage, "Nombre: Mirage Island\nIsla: Mar\nEstado: Activa")
                else
                    UpdatePara(LabelMirage, "Nombre: Mirage Island\nIsla: Mar\nEstado: No detectada")
                end

                -- 6. Soul Reaper
                UpdatePara(LabelSoulReaper, formatBossRadar("Soul Reaper", "Haunted Castle", "Soul Reaper"))

                -- 7. Live Horned Man / Citizen / Luna resumen
                if (os.clock() - lastQuestSummaryAt) >= 12 then
                    lastQuestSummaryAt = os.clock()
                    local hInfo = Polar.Functions:GetHornedManStatus()
                    local cInfo = Polar.Functions:GetCitizenStatus()
                    lastQuestSummaryText = string.format(
                        "Horned Man: %s\nCitizen: %s\nLuna: %s",
                        hInfo.summary or "N/A",
                        cInfo.summary or "N/A",
                        getMoonPhase()
                    )
                    UpdatePara(HornedManStatusPara, formatHornedManCard(hInfo))
                    UpdatePara(CitizenStatusPara, formatCitizenCard(cInfo))
                end
                UpdatePara(LabelSea3Quests, lastQuestSummaryText)

                -- Actualizar tarjeta de boss seleccionado en vivo
                if LabelSelectedBossInfo then
                    UpdatePara(LabelSelectedBossInfo, GetBossStatusCard(SelectedStatusBoss))
                end
            end)
            task.wait(4)
        end
    end)
end

print("Sea 3 active: Boss Inspector & World Radar initialized.")


-- ==================== 6. AUTO TYRANT OF THE SKIES ====================
-- ==================== 6.0 POLAR FORGE REGISTRATION (SEA 3 TASKS) ====================
if Polar.Forge and type(Polar.Forge.Register) == "function" then
    Polar.Forge:Register({
        id = "s3_tyrant",
        name = "Tyrant Skies",
        category = "Events",
        seas = { 3 },
        priority = 78,
        needs = { body = true, haki = true },
        requires = { remotes = { "CommF_" }, folders = { "workspace.Enemies" } },
        isEnabled = function() return isSea3SessionAlive() and getgenv()._PolarForgeWantTyrant == true end,
        onYield = function()
            getgenv().PolarAutoTyrant = false
            if Polar.Teleport and Polar.Teleport.Cancel then pcall(Polar.Teleport.Cancel) end
        end,
        onResume = function()
            if getgenv()._PolarForgeWantTyrant then getgenv().PolarAutoTyrant = true end
        end,
        stop = function()
            getgenv()._PolarForgeWantTyrant = false
            getgenv().PolarAutoTyrant = false
        end,
    })
    Polar.Forge:Register({
        id = "s3_dough_cake",
        name = "Dough/Cake Prince",
        category = "Events",
        seas = { 3 },
        priority = 75,
        needs = { body = true, haki = true },
        requires = { remotes = { "CommF_" }, folders = { "workspace.Enemies" } },
        isEnabled = function()
            return isSea3SessionAlive() and (getgenv()._PolarForgeWantDoughKing == true or getgenv()._PolarForgeWantCakePrince == true)
        end,
        onYield = function()
            getgenv().PolarAutoDoughKingEnabled = false
            getgenv().PolarAutoCakePrinceEnabled = false
        end,
        onResume = function()
            if getgenv()._PolarForgeWantDoughKing then getgenv().PolarAutoDoughKingEnabled = true end
            if getgenv()._PolarForgeWantCakePrince then getgenv().PolarAutoCakePrinceEnabled = true end
        end,
        stop = function()
            getgenv()._PolarForgeWantDoughKing = false
            getgenv()._PolarForgeWantCakePrince = false
            getgenv().PolarAutoDoughKingEnabled = false
            getgenv().PolarAutoCakePrinceEnabled = false
        end,
    })
    Polar.Forge:Register({
        id = "s3_elite",
        name = "Elite Hunter",
        category = "Quest",
        seas = { 3 },
        priority = 65,
        needs = { body = true, haki = true },
        requires = { remotes = { "CommF_" }, npcs = { "Elite Hunter" } },
        isEnabled = function() return isSea3SessionAlive() and getgenv()._PolarForgeWantElite == true end,
        onYield = function() getgenv().PolarAutoElitePiratesEnabled = false end,
        onResume = function()
            if getgenv()._PolarForgeWantElite then getgenv().PolarAutoElitePiratesEnabled = true end
        end,
        stop = function()
            getgenv()._PolarForgeWantElite = false
            getgenv().PolarAutoElitePiratesEnabled = false
        end,
    })
    Polar.Forge:Register({
        id = "s3_horned_man",
        name = "Horned Man",
        category = "Quest",
        seas = { 3 },
        priority = 55,
        needs = { body = true, haki = true },
        requires = { remotes = { "CommF_" }, npcs = { "Horned Man" } },
        isEnabled = function() return isSea3SessionAlive() and getgenv()._PolarForgeWantHornedMan == true end,
        onYield = function()
            getgenv().PolarAutoHornedManEnabled = false
            pcall(releaseQuestHover)
        end,
        onResume = function()
            if getgenv()._PolarForgeWantHornedMan then
                getgenv().PolarAutoHornedManEnabled = true
                pcall(startHornedManLoop)
            end
        end,
        stop = function()
            getgenv()._PolarForgeWantHornedMan = false
            getgenv().PolarAutoHornedManEnabled = false
            pcall(releaseQuestHover)
        end,
    })
    Polar.Forge:Register({
        id = "s3_citizen",
        name = "Citizen Quest",
        category = "Quest",
        seas = { 3 },
        priority = 52,
        needs = { body = true, haki = true },
        requires = { remotes = { "CommF_" }, npcs = { "Citizen" } },
        isEnabled = function() return isSea3SessionAlive() and getgenv()._PolarForgeWantCitizen == true end,
        onYield = function()
            getgenv().PolarAutoCitizenEnabled = false
            pcall(releaseQuestHover)
        end,
        onResume = function()
            if getgenv()._PolarForgeWantCitizen then
                getgenv().PolarAutoCitizenEnabled = true
                pcall(startCitizenLoop)
            end
        end,
        stop = function()
            getgenv()._PolarForgeWantCitizen = false
            getgenv().PolarAutoCitizenEnabled = false
            pcall(releaseQuestHover)
        end,
    })
    Polar.Forge:Register({
        id = "s3_bones",
        name = "Auto Bones",
        category = "Farm",
        seas = { 3 },
        priority = 35,
        needs = { body = true, haki = true },
        requires = { remotes = { "CommF_" }, folders = { "workspace.Enemies" } },
        isEnabled = function() return isSea3SessionAlive() and getgenv()._PolarForgeWantBones == true end,
        onYield = function()
            getgenv().PolarAutoBonesEnabled = false
            if PolarMastery then PolarMastery.AutoBones = false end
        end,
        onResume = function()
            if getgenv()._PolarForgeWantBones then
                getgenv().PolarAutoBonesEnabled = true
                if PolarMastery then PolarMastery.AutoBones = true end
            end
        end,
        stop = function()
            getgenv()._PolarForgeWantBones = false
            getgenv().PolarAutoBonesEnabled = false
            if PolarMastery then PolarMastery.AutoBones = false end
        end,
    })

    -- Castle Pirate Raid detector. The live client exposes no stable raid flag
    -- in the inspected scripts, so this task uses a bounded Castle spawn-group
    -- signature and keeps the event alive through short gaps between waves.
    if type(Polar.Forge.RegisterFunction) == "function" then
        local CASTLE_RAID_CENTER = Vector3.new(-5116.3, 315.7, -3133.6)
        local CASTLE_RAID_RADIUS = 520
        local CASTLE_RAID_MAX_Y_OFFSET = 300
        local CASTLE_RAID_QUIET_SECONDS = 35
        local raidState = {
            active = false,
            lastEnemyAt = 0,
            priorityTarget = nil,
        }

        local function emitRaidChat(message)
            local line = "[Polar Hub] " .. tostring(message)
            local channels = TextChatService and TextChatService:FindFirstChild("TextChannels")
            local general = channels and (channels:FindFirstChild("RBXGeneral") or channels:FindFirstChild("RBXSystem"))
            if general and type(general.DisplaySystemMessage) == "function" then
                local ok = pcall(general.DisplaySystemMessage, general, line)
                if ok then return end
            end
            pcall(function()
                StarterGui:SetCore("ChatMakeSystemMessage", {
                    Text = line,
                    Color = Color3.fromRGB(255, 90, 105),
                    Font = Enum.Font.SourceSansBold,
                    TextSize = 18,
                })
            end)
        end

        local function notifyPirateRaid(message, duration)
            notifySea3(message, duration or 4)
            emitRaidChat(message)
        end

        local function isUnrelatedCastleBoss(name)
            local lower = string.lower(tostring(name or ""))
            for _, excluded in ipairs({ "rip_indra", "soul reaper", "tyrant of the skies", "cake prince", "dough king" }) do
                if string.find(lower, excluded, 1, true) then return true end
            end
            return false
        end

        local function readCastleRaidCandidates()
            local result = {}
            local enemies = workspace:FindFirstChild("Enemies")
            if not enemies then return result end
            for _, mob in ipairs(enemies:GetChildren()) do
                if mob:IsA("Model") and not isUnrelatedCastleBoss(mob.Name) then
                    local humanoid = mob:FindFirstChildOfClass("Humanoid")
                    local root = mob:FindFirstChild("HumanoidRootPart")
                    if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
                        local offset = root.Position - CASTLE_RAID_CENTER
                        if offset.Magnitude <= CASTLE_RAID_RADIUS and math.abs(offset.Y) <= CASTLE_RAID_MAX_Y_OFFSET then
                            local lowerName = string.lower(mob.Name)
                            local likelyFinal = string.find(lowerName, "tank", 1, true) ~= nil
                                or string.find(lowerName, "thank", 1, true) ~= nil
                            result[#result + 1] = {
                                model = mob,
                                root = root,
                                humanoid = humanoid,
                                name = mob.Name,
                                maxHealth = math.max(0, tonumber(humanoid.MaxHealth) or 0),
                                likelyFinal = likelyFinal,
                            }
                        end
                    end
                end
            end
            return result
        end

        local function hasRaidStartSignature(candidates)
            if #candidates >= 2 then return true end
            if #candidates ~= 1 then return false end
            local only = candidates[1]
            -- The final enemy may be the only streamed NPC when joining late.
            return only.likelyFinal or only.maxHealth >= 80000
        end

        local function observeCastleRaid()
            local candidates = readCastleRaidCandidates()
            local now = os.clock()
            local startSignal = hasRaidStartSignature(candidates)
            if startSignal then
                raidState.lastEnemyAt = now
                if not raidState.active then
                    raidState.active = true
                    raidState.priorityTarget = nil
                    notifyPirateRaid("Pirate Raid detectada en Castle on the Sea; iniciando limpieza de enemigos.", 5)
                end
            elseif raidState.active and #candidates > 0 then
                -- A last non-boss enemy after a large wave still belongs to the
                -- currently observed encounter.
                raidState.lastEnemyAt = now
            elseif raidState.active and (now - raidState.lastEnemyAt) >= CASTLE_RAID_QUIET_SECONDS then
                raidState.active = false
                raidState.priorityTarget = nil
                notifyPirateRaid("No se detectan enemigos de la raid en Castle desde hace 35 s; quedo esperando otra oleada.", 5)
            end
            return candidates, raidState.active
        end

        local function chooseCastleRaidTarget(candidates)
            if #candidates == 0 then return nil, false end
            local namedFinal = nil
            for _, candidate in ipairs(candidates) do
                if candidate.likelyFinal and (not namedFinal or candidate.maxHealth > namedFinal.maxHealth) then
                    namedFinal = candidate
                end
            end
            if namedFinal then return namedFinal, true end

            local byHealth = table.clone(candidates)
            table.sort(byHealth, function(a, b) return a.maxHealth > b.maxHealth end)
            local strongest = byHealth[1]
            local medianHealth = byHealth[math.ceil(#byHealth / 2)].maxHealth
            local isHealthOutlier = strongest.maxHealth >= 50000
                and ((#byHealth == 1 and strongest.maxHealth >= 80000)
                    or (#byHealth > 1 and strongest.maxHealth >= medianHealth * 1.6))
            if isHealthOutlier then return strongest, true end

            local character = LocalPlayer.Character
            local playerRoot = character and character:FindFirstChild("HumanoidRootPart")
            table.sort(candidates, function(a, b)
                if not playerRoot then return a.name < b.name end
                return (a.root.Position - playerRoot.Position).Magnitude < (b.root.Position - playerRoot.Position).Magnitude
            end)
            return candidates[1], false
        end

        local function releaseCastleRaidCluster()
            if Polar.Combat and type(Polar.Combat.ReleaseMobCluster) == "function" then
                pcall(Polar.Combat.ReleaseMobCluster, Polar.Combat, "castle_pirate_raid")
            end
        end

        local function castleRaidNeeds()
            if getgenv()._PolarForgeWantPirateRaid ~= true then return {} end
            local candidates, active = observeCastleRaid()
            local needs = { body = true, travel = true }
            if active and #candidates > 0 then
                needs.combat = true
                needs.haki = true
            end
            return needs
        end

        Polar.Forge:RegisterFunction({
            id = "castle_pirate_raid",
            name = "Auto Pirate Raid",
            version = "1.9.0",
            kind = "CastleAreaEventFarm",
            module = "sea3",
            description = "Detects Pirate Raid enemy groups around Castle on the Sea, handles wave gaps, prioritizes the final high-health target, and farms with owner-aware Polar Providers.",
            providers = {
                inventory = { "EquipTool" },
                combat = {
                    "ClusterMobs",
                    "ReleaseMobCluster",
                    "GetValidHitPart",
                    "ExecuteAttack",
                },
                teleport = { "To" },
            },
            forge = {
                priority = 76,
                resources = castleRaidNeeds,
                seas = { 3 },
                interval = 0.2,
                maxStepSeconds = 180,
                maxResourceWaitSeconds = 900,
                maxDependencyWaitSeconds = 60,
            },
            availability = {
                enabled = function()
                    return isSea3SessionAlive() and getgenv()._PolarForgeWantPirateRaid == true
                end,
                when = function() return isSea3SessionAlive() end,
            },
            config = {
                enabled = { target = getgenv(), key = "_PolarForgeWantPirateRaid" },
            },
            -- Optional Workbench hints only. Contracts stores a sanitized copy;
            -- Forge never uses these values to schedule or execute the task.
            analysis = {
                version = 1,
                providerImplementations = {
                    ["inventory.EquipTool"] = {
                        symbol = "Inventory.EquipTool",
                        source = "polar_inventory.lua",
                    },
                    ["teleport.To"] = {
                        symbol = "Polar.Teleport:To",
                        source = "polar_teleport.lua",
                    },
                },
                dynamicResources = {
                    resolver = "castleRaidNeeds",
                    possible = { "body", "travel", "combat", "haki" },
                },
            },
            ui = { mode = "sync", control = AutoPirateRaidToggle },
            lifecycle = {
                onYield = releaseCastleRaidCluster,
                onSuspend = releaseCastleRaidCluster,
                onResume = function() end,
                stop = function(reason)
                    releaseCastleRaidCluster()
                    raidState.active = false
                    raidState.priorityTarget = nil
                    if reason ~= "replaced" then
                        getgenv()._PolarForgeWantPirateRaid = false
                        getgenv().PolarAutoPirateRaidEnabled = false
                        if AutoPirateRaidToggle and type(AutoPirateRaidToggle.Set) == "function" then
                            pcall(AutoPirateRaidToggle.Set, AutoPirateRaidToggle, false, true)
                        end
                    end
                end,
            },
            run = function(ctx)
                if not ctx:IsCurrent() or getgenv()._PolarForgeWantPirateRaid ~= true then return end
                local character = LocalPlayer.Character
                local playerRoot = character and character:FindFirstChild("HumanoidRootPart")
                local playerHumanoid = character and character:FindFirstChildOfClass("Humanoid")
                if not playerRoot or not playerHumanoid or playerHumanoid.Health <= 0 then return end

                local candidates, active = observeCastleRaid()
                local castleDistance = (playerRoot.Position - CASTLE_RAID_CENTER).Magnitude
                if castleDistance > 420 then
                    ctx:MoveTo(CFrame.new(CASTLE_RAID_CENTER + Vector3.new(0, 18, 0)), {
                        speed = 230,
                        snapDist = 14,
                    })
                    return
                end
                if not active or #candidates == 0 then
                    releaseCastleRaidCluster()
                    return
                end

                local target, isFinalPriority = chooseCastleRaidTarget(candidates)
                if not target or not target.model.Parent or target.humanoid.Health <= 0 then return end
                if isFinalPriority and raidState.priorityTarget ~= target.model then
                    raidState.priorityTarget = target.model
                    notifyPirateRaid("Prioridad de raid: " .. target.name .. " (" .. tostring(math.floor(target.humanoid.Health)) .. "/" .. tostring(math.floor(target.maxHealth)) .. " HP).", 4)
                elseif not isFinalPriority then
                    raidState.priorityTarget = nil
                end

                if (playerRoot.Position - target.root.Position).Magnitude > 62 then
                    ctx:MoveTo(CFrame.new(target.root.Position + Vector3.new(0, 16, 0)), {
                        speed = 230,
                        snapDist = 14,
                    })
                    return
                end

                ctx:Use("inventory", "EquipTool",
                    { types = { "Melee", "Sword", "Blox Fruit" }, checkCombatChild = true },
                    { skipIfAnyEquipped = false, waitSec = 0.1 })

                local acceptedNames = {}
                for _, candidate in ipairs(candidates) do
                    acceptedNames[#acceptedNames + 1] = candidate.name
                end
                local cluster = {}
                local clustered, clusterResult = ctx:Use("combat", "ClusterMobs", target.root.Position, acceptedNames, {
                    primaryTarget = target.model,
                    maxTotal = 8,
                    radius = 150,
                    yTolerance = 80,
                    offsetRadius = 0.7,
                    idleTimeout = 0.8,
                })
                if clustered and type(clusterResult) == "table" then cluster = clusterResult end

                local hitOk, hitPart = ctx:Use("combat", "GetValidHitPart", target.model)
                if not hitOk or not hitPart then return end
                ctx:Use("combat", "ExecuteAttack", target.model, hitPart, {
                    range = 62,
                    maxAoE = 8,
                    extraMobs = cluster,
                    requireTargetInRange = true,
                    minCooldown = 0.12,
                })
            end,
        })

        if AutoPirateRaidToggle then
            Polar.Forge:BindUI(AutoPirateRaidToggle, {
                functionId = "castle_pirate_raid",
                controlId = "sea3.auto_pirate_raid",
                mode = "sync",
            })
        end
    end
end

local TyrantWasRunning = false
task.spawn(function()
    while isSea3SessionAlive() do
        task.wait(0.4)
        if getgenv().PolarAutoTyrant then
            TyrantWasRunning = true
            pcall(function()
                local char = LocalPlayer.Character
                local hrp = char and char:FindFirstChild("HumanoidRootPart")
                local hum = char and char:FindFirstChildOfClass("Humanoid")
                if not hrp or not hum or hum.Health <= 0 then return end

                local enemies = workspace:FindFirstChild("Enemies")
                local chars = workspace:FindFirstChild("Characters")
                local tyrant = (enemies and enemies:FindFirstChild("Tyrant of the Skies")) or (chars and chars:FindFirstChild("Tyrant of the Skies"))

                if tyrant and tyrant:FindFirstChild("HumanoidRootPart") and tyrant:FindFirstChildOfClass("Humanoid") and tyrant.Humanoid.Health > 0 then
                    local tRoot = tyrant.HumanoidRootPart
                    local hoverCF = tRoot.CFrame * CFrame.new(0, 13, 0)
                    local dist = (hrp.Position - hoverCF.Position).Magnitude
                    if dist > 20 then
                        if Polar.Teleport then Polar.Teleport:To(hoverCF) end
                    else
                        hrp.CFrame = CFrame.lookAt(hoverCF.Position, tRoot.Position)
                    end
                    EquipWeaponLocal()
                    getgenv().PolarFastAttackEnabled = true
                else
                    local templeCF = CFrame.new(-16234.5, 120.0, 452.3)
                    if (hrp.Position - templeCF.Position).Magnitude > 120 then
                        if Polar.Teleport then Polar.Teleport:To(templeCF) end
                    end
                end
            end)
        elseif TyrantWasRunning then
            TyrantWasRunning = false
            getgenv().PolarFastAttackEnabled = false
            if Polar.Teleport and Polar.Teleport.Cancel then Polar.Teleport:Cancel() end
        end
    end
end)

-- ==================== 6.5 GLOBAL TREE & DESTRUCTIBLE FARM ====================
pcall(function()
    if type(getgenv().PolarLoadScript) == "function" then
        local ok, res = getgenv().PolarLoadScript("polar_tree_farm.lua")
        if not ok then
            warn("[Polar Hub] Tree Farm load warning: " .. tostring(res))
        end
    elseif readfile then
        for _, p in ipairs({ "polar_tree_farm.lua", "polarhub_repo/polar_tree_farm.lua" }) do
            local okRead, content = pcall(readfile, p)
            if okRead and type(content) == "string" and #content > 100 then
                local fn, err = loadstring(content)
                if fn then
                    local okRun, runErr = pcall(fn)
                    if not okRun then
                        warn("[Polar Hub] Tree Farm runtime warning: " .. tostring(runErr))
                    end
                    return
                else
                    warn("[Polar Hub] Tree Farm compile warning: " .. tostring(err))
                end
            end
        end
    end
end)

-- ==================== 7. UPDATE 31 SEA EVENTS MODULE ====================
pcall(function()
    if type(getgenv().PolarLoadScript) == "function" then
        local ok, res = getgenv().PolarLoadScript("polar_sea_events.lua")
        if not ok then
            warn("[Polar Hub] Sea Events load warning: " .. tostring(res))
        end
    elseif readfile then
        for _, p in ipairs({ "polar_sea_events.lua", "polarhub_repo/polar_sea_events.lua" }) do
            local okRead, content = pcall(readfile, p)
            if okRead and type(content) == "string" and #content > 100 then
                local fn, err = loadstring(content)
                if fn then
                    local okRun, runErr = pcall(fn)
                    if not okRun then
                        warn("[Polar Hub] Sea Events runtime warning: " .. tostring(runErr))
                    end
                    return
                else
                    warn("[Polar Hub] Sea Events compile warning: " .. tostring(err))
                end
            end
        end
    end
end)

