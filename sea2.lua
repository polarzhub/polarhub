-- ==================== POLAR HUB | SEA 2 (UPDATE 31 VERIFIED) ====================
print("Cargando datos del Sea 2 (Update 31 verificado en vivo)...")

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local VirtualUser = game:GetService("VirtualUser")
local LocalPlayer = Players.LocalPlayer
local CommF = ReplicatedStorage:WaitForChild("Remotes", 5) and ReplicatedStorage.Remotes:WaitForChild("CommF_", 5)

local Polar = getgenv().Polar
local TabFarm = Polar.TabFarm or getgenv().PolarTabFarm
local TabStatus = Polar.TabStatus or getgenv().PolarTabStatus
local TabQuest = Polar.TabQuest or getgenv().PolarTabQuest

-- Hot-reload session guard (prevents duplicate loops on reload)
local mySea2Session = (tonumber(getgenv()._PolarSea2SessionId) or 0) + 1
getgenv()._PolarSea2SessionId = mySea2Session
local function isSea2Alive()
    return getgenv()._PolarSea2SessionId == mySea2Session
end

-- ==================== DATA REGISTRY SEA 2 (VERIFIED LIVE) ====================
Polar.Data.AllowedQuests = {
    "RoseQuest", "RoseQuest2", "MarineQuest3", "ZombieQuest",
    "SnowMountainQuest", "IceSideQuest", "FireSideQuest",
    "ShipQuest1", "FrostQuest", "ForgottenQuest"
}

-- Quest Giver names & positions verified live from GuideModule.Data.NPCList
Polar.Data.QuestInfo = {
    {lvl = 700,  q = "RoseQuest",         ql = 1, name = "Raider",               giver = "Area 1 Quest Giver",     island = "Kingdom of Rose",  pos = CFrame.new(-429.5, 71.8, 1836.2)},
    {lvl = 725,  q = "RoseQuest",         ql = 2, name = "Mercenary",            giver = "Area 1 Quest Giver",     island = "Kingdom of Rose",  pos = CFrame.new(-429.5, 71.8, 1836.2)},
    {lvl = 750,  q = "RoseQuest",         ql = 3, name = "Diamond",              giver = "Area 1 Quest Giver",     island = "Kingdom of Rose",  isBoss = true, pos = CFrame.new(-1711.4, 211.0, -97.1)},
    {lvl = 775,  q = "RoseQuest2",        ql = 1, name = "Swan Pirate",          giver = "Area 2 Quest Giver",     island = "Kingdom of Rose",  pos = CFrame.new(638.4, 71.8, 918.2)},
    {lvl = 800,  q = "RoseQuest2",        ql = 2, name = "Factory Staff",        giver = "Area 2 Quest Giver",     island = "Kingdom of Rose",  pos = CFrame.new(638.4, 71.8, 918.2)},
    {lvl = 850,  q = "RoseQuest2",        ql = 3, name = "Jeremy",               giver = "Area 2 Quest Giver",     island = "Kingdom of Rose",  isBoss = true, pos = CFrame.new(2338.0, 456.4, 700.1)},
    {lvl = 875,  q = "MarineQuest3",      ql = 1, name = "Marine Lieutenant",    giver = "Marine Quest Giver",     island = "Green Zone",       pos = CFrame.new(-2440.8, 71.7, -3216.1)},
    {lvl = 900,  q = "MarineQuest3",      ql = 2, name = "Marine Captain",       giver = "Marine Quest Giver",     island = "Green Zone",       pos = CFrame.new(-2440.8, 71.7, -3216.1)},
    {lvl = 950,  q = "ZombieQuest",       ql = 1, name = "Zombie",               giver = "Graveyard Quest Giver",  island = "Graveyard Island", pos = CFrame.new(-5497.1, 47.6, -795.2)},
    {lvl = 975,  q = "ZombieQuest",       ql = 2, name = "Vampire",              giver = "Graveyard Quest Giver",  island = "Graveyard Island", pos = CFrame.new(-5497.1, 47.6, -795.2)},
    {lvl = 1000, q = "SnowMountainQuest", ql = 1, name = "Snow Trooper",         giver = "Snow Quest Giver",       island = "Snow Mountain",    pos = CFrame.new(609.9, 400.1, -5372.3)},
    {lvl = 1050, q = "SnowMountainQuest", ql = 2, name = "Winter Warrior",       giver = "Snow Quest Giver",       island = "Snow Mountain",    pos = CFrame.new(609.9, 400.1, -5372.3)},
    {lvl = 1100, q = "IceSideQuest",      ql = 1, name = "Lab Subordinate",      giver = "Ice Quest Giver",        island = "Hot and Cold",     pos = CFrame.new(-6231.3, 80.9, -4851.3)},
    {lvl = 1150, q = "IceSideQuest",      ql = 2, name = "Horned Warrior",       giver = "Ice Quest Giver",        island = "Hot and Cold",     pos = CFrame.new(-6231.3, 80.9, -4851.3)},
    {lvl = 1200, q = "FireSideQuest",     ql = 1, name = "Magma Ninja",          giver = "Fire Quest Giver",       island = "Hot and Cold",     pos = CFrame.new(-5403.4, 28.3, -5371.7)},
    {lvl = 1225, q = "FireSideQuest",     ql = 2, name = "Lava Pirate",          giver = "Fire Quest Giver",       island = "Hot and Cold",     pos = CFrame.new(-5403.4, 28.3, -5371.7)},
    {lvl = 1250, q = "ShipQuest1",        ql = 1, name = "Ship Deckhand",        giver = "Rear Crew Quest Giver",  island = "Cursed Ship",      pos = CFrame.new(1040.6, 124.9, 32909.1)},
    {lvl = 1275, q = "ShipQuest1",        ql = 2, name = "Ship Engineer",        giver = "Rear Crew Quest Giver",  island = "Cursed Ship",      pos = CFrame.new(1040.6, 124.9, 32909.1)},
    {lvl = 1275, q = "FireSideQuest",     ql = 3, name = "Smoke Admiral",        giver = "Fire Quest Giver",       island = "Hot and Cold",     isBoss = true, pos = CFrame.new(-4857.4, 238.7, -5583.2)},
    {lvl = 1300, q = "ShipQuest1",        ql = 3, name = "Ship Steward",         giver = "Front Crew Quest Giver", island = "Cursed Ship",      pos = CFrame.new(974.1, 125.0, 33253.6)},
    {lvl = 1325, q = "ShipQuest1",        ql = 4, name = "Ship Officer",         giver = "Front Crew Quest Giver", island = "Cursed Ship",      pos = CFrame.new(974.1, 125.0, 33253.6)},
    {lvl = 1350, q = "FrostQuest",        ql = 1, name = "Arctic Warrior",       giver = "Frost Quest Giver",      island = "Ice Castle",       pos = CFrame.new(5667.7, 26.8, -6486.1)},
    {lvl = 1375, q = "FrostQuest",        ql = 2, name = "Snow Lurker",          giver = "Frost Quest Giver",      island = "Ice Castle",       pos = CFrame.new(5667.7, 26.8, -6486.1)},
    {lvl = 1400, q = "FrostQuest",        ql = 3, name = "Awakened Ice Admiral", giver = "Frost Quest Giver",      island = "Ice Castle",       isBoss = true, pos = CFrame.new(6551.8, 330.3, -6989.9)},
    {lvl = 1425, q = "ForgottenQuest",    ql = 1, name = "Sea Soldier",          giver = "Forgotten Quest Giver",  island = "Forgotten Island", pos = CFrame.new(-3054.4, 238.3, -10142.8)},
    {lvl = 1450, q = "ForgottenQuest",    ql = 2, name = "Water Fighter",        giver = "Forgotten Quest Giver",  island = "Forgotten Island", pos = CFrame.new(-3054.4, 238.3, -10142.8)},
    {lvl = 1475, q = "ForgottenQuest",    ql = 3, name = "Tide Keeper",          giver = "Forgotten Quest Giver",  island = "Forgotten Island", isBoss = true, pos = CFrame.new(-3760.4, 83.3, -11585.7)},
}

-- Cooldowns & positions verified live via _WorldOrigin Respawn Markers (Update 31, PlaceId 4442272183)
-- Note: Fajita was renamed to Orbitus in Blox Fruits Update 31!
Polar.Data.Bosses = {
    {name = "Diamond",              q = "RoseQuest",     ql = 3, giver = "Area 1 Quest Giver", island = "Kingdom of Rose",  lvl = 750,  cd = 900,   pos = Vector3.new(-1711.4, 211.0, -97.1)},
    {name = "Jeremy",               q = "RoseQuest2",    ql = 3, giver = "Area 2 Quest Giver", island = "Kingdom of Rose",  lvl = 850,  cd = 720,   pos = Vector3.new(2338.0, 456.4, 700.1)},
    {name = "Orbitus",              q = nil,             ql = nil, giver = nil,                  island = "Green Zone",       lvl = 925,  cd = 900,   pos = Vector3.new(-2138.5, 80.9, -4326.5)},
    {name = "Don Swan",             q = nil,             ql = nil, giver = nil,                  island = "Kingdom of Rose",  lvl = 1000, cd = 1800,  pos = Vector3.new(2289.9, 22.5, 662.6)},
    {name = "Smoke Admiral",        q = "FireSideQuest", ql = 3, giver = "Fire Quest Giver",     island = "Hot and Cold",     lvl = 1275, cd = 1200,  pos = Vector3.new(-4857.4, 238.7, -5583.2)},
    {name = "Cursed Captain",       q = nil,             ql = nil, giver = nil,                  island = "Cursed Ship",      lvl = 1325, cd = 3600,  pos = Vector3.new(919.8, 200.8, 33135.1)},
    {name = "Awakened Ice Admiral", q = "FrostQuest",    ql = 3, giver = "Frost Quest Giver",    island = "Ice Castle",       lvl = 1400, cd = 1200,  pos = Vector3.new(6551.8, 330.3, -6989.9)},
    {name = "Tide Keeper",          q = "ForgottenQuest",ql = 3, giver = "Forgotten Quest Giver",island = "Forgotten Island", lvl = 1475, cd = 1800,  pos = Vector3.new(-3760.4, 83.3, -11585.7)},
    {name = "Darkbeard",            q = nil,             ql = nil, giver = nil,                  island = "Dark Arena",       lvl = 1000, cd = 14400, pos = Vector3.new(3807.1, 11.8, -3452.2)},
    {name = "Core",                 q = nil,             ql = nil, giver = nil,                  island = "Factory",          lvl = 1000, cd = 5400,  pos = Vector3.new(428.3, 183.9, -429.0)},
}

-- Mapeos Dinamicos
for _, q in ipairs(Polar.Data.QuestInfo) do
    Polar.Data.QuestToIsland[q.q] = q.island
    Polar.Data.QuestGiver[q.q] = q.giver
end

-- ==================== HELPERS ====================
local function clearTabSections(tab)
    if not tab then return end
    for _, col in ipairs({ tab.Col1, tab.Col2 }) do
        if col and typeof(col) == "Instance" then
            for _, ch in ipairs(col:GetChildren()) do
                if ch:IsA("GuiObject") then pcall(function() ch:Destroy() end) end
            end
        end
    end
    tab.SectionCount = 0
    tab.CurrentSection = nil
end

local function setPara(para, text)
    if not para then return end
    if para.SetDesc then pcall(function() para:SetDesc(text) end)
    elseif para.Set then pcall(function() para:Set(text) end) end
end

local function EquipWeaponLocal()
    if Polar and type(Polar.EquipTool) == "function" then
        return Polar.EquipTool({ types = { "Melee", "Sword" }, checkCombatChild = true }, {
            skipIfAnyEquipped = true,
            waitSec = 0,
        })
    end
    local char = LocalPlayer.Character
    if not char then return end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if not hum or hum.Health <= 0 then return end
    if not char:FindFirstChildOfClass("Tool") then
        local bp = LocalPlayer:FindFirstChild("Backpack")
        if bp then
            for _, tool in ipairs(bp:GetChildren()) do
                if tool:IsA("Tool") and (tool.ToolTip == "Melee" or tool.ToolTip == "Sword" or tool:FindFirstChild("Combat")) then
                    hum:EquipTool(tool)
                    break
                end
            end
        end
    end
end

local function formatBossStatusCard(bossName)
    local BS = Polar.BossSystem
    if not BS or type(BS.GetBossStatusInfo) ~= "function" then
        return tostring(bossName) .. "\nBossSystem no disponible"
    end
    local info = BS.GetBossStatusInfo(bossName)
    if not info then return tostring(bossName) .. "\nSin datos" end
    if info.status == "ALIVE" then
        return string.format("%s | %s\nEstado: VIVO (%d%% HP)", tostring(info.name), tostring(info.island), tonumber(info.hpPercent) or 100)
    elseif info.status == "DEAD" and (tonumber(info.remainingSeconds) or 0) > 0 then
        local rem = math.floor(info.remainingSeconds)
        local h = math.floor(rem / 3600)
        local m = math.floor((rem % 3600) / 60)
        local s = rem % 60
        local tStr = (h > 0) and string.format("%02d:%02d:%02d", h, m, s) or string.format("%02d:%02d", m, s)
        local srcTag = (info.source == "official_marker" or info.source == "official_cached") and " [Oficial]" or ""
        return string.format("%s | %s\nEstado: MUERTO\nRespawn: %s%s", tostring(info.name), tostring(info.island), tStr, srcTag)
    end
    local bData = BS.FindBossData and BS.FindBossData(bossName)
    local cdMin = bData and bData.cd and math.floor(bData.cd / 60 + 0.5) or nil
    return string.format("%s | %s\nEstado: LISTO%s", tostring(info.name), tostring(info.island), cdMin and (" (CD " .. cdMin .. "m)") or "")
end

-- ==================== AUTOMATIZACIONES SEA 2 ====================

-- 1. AUTO FACTORY RAID (governed by Polar.Forge Priority 80: preempts Boss 60 & Level 20!)
local _factoryEngaged = false
if Polar.Forge and type(Polar.Forge.Register) == "function" then
    Polar.Forge:Register({
        id = "sea2_factory",
        name = "Factory Core",
        category = "Events",
        seas = { 2 },
        priority = 80,
        interval = 0.25,
        needs = { body = true, haki = true, weapon = "Melee" },
        requires = { remotes = { "CommF_" }, folders = { "workspace.Enemies" } },
        isEnabled = function()
            return isSea2Alive() and getgenv().PolarAutoFactoryEnabled == true
        end,
        when = function()
            local _, coreHRP = Polar.Detection:FindEnemy("Core")
            if coreHRP then
                return true
            end
            if _factoryEngaged then
                _factoryEngaged = false
                getgenv()._PolarLastBossKillAt = getgenv()._PolarLastBossKillAt or {}
                local nowS = os.time()
                if (nowS - (tonumber(getgenv()._PolarLastBossKillAt["Core"]) or 0)) >= 60 then
                    getgenv()._PolarLastBossKillAt["Core"] = nowS
                    if Polar.DB and type(Polar.DB.RecordBossKill) == "function" then
                        pcall(Polar.DB.RecordBossKill, Polar.DB, "Core")
                    end
                end
            end
            return false
        end,
        step = function()
            local _, coreHRP = Polar.Detection:FindEnemy("Core")
            if coreHRP then
                _factoryEngaged = true
                Polar.Teleport:To(coreHRP.CFrame * CFrame.new(0, 15, 0))
                getgenv().PolarFastAttackEnabled = true
                EquipWeaponLocal()
                VirtualUser:CaptureController()
                VirtualUser:ClickButton1(Vector2.new(0, 0))
            end
        end,
        stop = function()
            if not getgenv().PolarAutoFarmEnabled and not getgenv().PolarAutoFarmBossEnabled then
                getgenv().PolarFastAttackEnabled = false
            end
        end,
    })
else
    task.spawn(function()
        while isSea2Alive() do
            task.wait(0.8)
            if getgenv().PolarAutoFactoryEnabled then
                local _, coreHRP = Polar.Detection:FindEnemy("Core")
                if coreHRP then
                    Polar.Teleport:To(coreHRP.CFrame * CFrame.new(0, 15, 0))
                    getgenv().PolarFastAttackEnabled = true
                    EquipWeaponLocal()
                    VirtualUser:CaptureController()
                    VirtualUser:ClickButton1(Vector2.new(0, 0))
                else
                    getgenv().PolarFastAttackEnabled = false
                end
            end
        end
    end)
end

-- 2. AUTO BARTILO QUEST (Coliseo + Jeremy + Plates)
local BartiloQuestRunning = false
task.spawn(function()
    while isSea2Alive() do
        task.wait(1)
        if getgenv().PolarAutoBartiloEnabled and not BartiloQuestRunning then
            if Polar.Player:GetLevel() < 850 then
                Polar.Notify("Bartilo", "Necesitas Nivel 850.", 3)
                getgenv().PolarAutoBartiloEnabled = false
            else
                BartiloQuestRunning = true
                task.spawn(function()
                    while isSea2Alive() and getgenv().PolarAutoBartiloEnabled do
                        local progress = nil
                        pcall(function() progress = CommF:InvokeServer("BartiloQuestProgress", "Bartilo") end)

                        if progress == 0 or progress == nil then
                            pcall(function() CommF:InvokeServer("StartQuest", "BartiloQuest", 1) end)
                            task.wait(1)
                            while isSea2Alive() and getgenv().PolarAutoBartiloEnabled do
                                local title = Polar.QuestEngine and Polar.QuestEngine:GetActiveQuestTitle() or ""
                                if not string.find(string.lower(title), "swan pirate") then
                                    local status = nil
                                    pcall(function() status = CommF:InvokeServer("BartiloQuestProgress", "Bartilo") end)
                                    if status ~= 0 then break end
                                    pcall(function() CommF:InvokeServer("StartQuest", "BartiloQuest", 1) end)
                                    task.wait(1)
                                end
                                local _, hrp = Polar.Detection:FindEnemy("Swan Pirate")
                                if hrp then
                                    Polar.Teleport:To(hrp.CFrame * CFrame.new(0, 10, 0))
                                    EquipWeaponLocal()
                                    getgenv().PolarFastAttackEnabled = true
                                    VirtualUser:CaptureController()
                                    VirtualUser:ClickButton1(Vector2.new(0, 0))
                                else
                                    Polar.Teleport:To(CFrame.new(967.2, 73.0, 1180.8))
                                end
                                task.wait(0.2)
                            end
                            getgenv().PolarFastAttackEnabled = false

                        elseif progress == 1 then
                            pcall(function() CommF:InvokeServer("StartQuest", "BartiloQuest", 2) end)
                            task.wait(2)

                        elseif progress == 2 then
                            while isSea2Alive() and getgenv().PolarAutoBartiloEnabled do
                                local status = nil
                                pcall(function() status = CommF:InvokeServer("BartiloQuestProgress", "Bartilo") end)
                                if status ~= 2 then break end
                                local _, hrp = Polar.Detection:FindEnemy("Jeremy")
                                if hrp then
                                    Polar.Teleport:To(hrp.CFrame * CFrame.new(0, 10, 0))
                                    EquipWeaponLocal()
                                    getgenv().PolarFastAttackEnabled = true
                                    VirtualUser:CaptureController()
                                    VirtualUser:ClickButton1(Vector2.new(0, 0))
                                else
                                    Polar.Teleport:To(CFrame.new(2338.0, 456.4, 700.1))
                                end
                                task.wait(0.2)
                            end
                            getgenv().PolarFastAttackEnabled = false

                        elseif progress == 3 then
                            local colosseum = workspace:FindFirstChild("Colosseum", true) or (workspace:FindFirstChild("Map") and workspace.Map:FindFirstChild("Colosseum", true))
                            if colosseum then
                                local plates = {"Y", "Infinity", "C", "S", "M", "F", "N", "B"}
                                local hrp = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
                                if hrp then
                                    for _, plateName in ipairs(plates) do
                                        if not isSea2Alive() or not getgenv().PolarAutoBartiloEnabled then break end
                                        local plate = colosseum:FindFirstChild(plateName, true)
                                        if plate and plate:IsA("BasePart") then
                                            Polar.Teleport:To(plate.CFrame)
                                            task.wait(0.45)
                                            if type(firetouchinterest) == "function" then
                                                pcall(firetouchinterest, hrp, plate, 0)
                                                task.wait(0.1)
                                                pcall(firetouchinterest, hrp, plate, 1)
                                            end
                                            task.wait(0.45)
                                        end
                                    end
                                end
                            end
                            task.wait(1.5)
                            pcall(function() CommF:InvokeServer("StartQuest", "BartiloQuest", 3) end)
                            Polar.Notify("Bartilo", "Mision de Bartilo completada!", 4)
                            getgenv().PolarAutoBartiloEnabled = false
                            break
                        else
                            Polar.Notify("Bartilo", "Ya completada.", 3)
                            getgenv().PolarAutoBartiloEnabled = false
                            break
                        end
                        task.wait(1)
                    end
                    BartiloQuestRunning = false
                end)
            end
        end
    end
end)

-- 3. AUTO RACE V2 (ALCHEMIST - verified Green Zone coords)
local AlchemistQuestRunning = false
task.spawn(function()
    while isSea2Alive() do
        task.wait(1)
        if getgenv().PolarAutoAlchemistEnabled and not AlchemistQuestRunning then
            if Polar.Player:GetLevel() < 850 then
                Polar.Notify("Race V2", "Necesitas Nivel 850.", 3)
                getgenv().PolarAutoAlchemistEnabled = false
            else
                AlchemistQuestRunning = true
                task.spawn(function()
                    while isSea2Alive() and getgenv().PolarAutoAlchemistEnabled do
                        local st = nil
                        pcall(function() st = CommF:InvokeServer("Alchemist", "1") end)
                        if st == -2 then
                            Polar.Notify("Race V2", "Ya tienes Raza V2.", 3)
                            getgenv().PolarAutoAlchemistEnabled = false
                            break
                        end
                        task.wait(0.8)

                        local hasRed = Polar.Detection:FindObject("Red Flower")
                        local hasBlue = Polar.Detection:FindObject("Blue Flower")
                        local hasYellow = Polar.Detection:FindObject("Yellow Flower")

                        if hasRed and hasBlue and hasYellow then
                            local alchemistCF = Polar.Detection:FindNPC("Alchemist") or CFrame.new(-2774.9, 71.7, -3568.6)
                            Polar.Teleport:To(alchemistCF)
                            task.wait(1)
                            pcall(function() CommF:InvokeServer("Alchemist", "2") end)
                            Polar.Notify("Race V2", "Entregando flores al Alquimista...", 4)
                            getgenv().PolarAutoAlchemistEnabled = false
                            break
                        end

                        if not hasYellow then
                            local _, hrp = Polar.Detection:FindEnemy("Swan Pirate")
                            if hrp then
                                Polar.Teleport:To(hrp.CFrame * CFrame.new(0, 10, 0))
                                EquipWeaponLocal()
                                getgenv().PolarFastAttackEnabled = true
                                VirtualUser:CaptureController()
                                VirtualUser:ClickButton1(Vector2.new(0, 0))
                            else
                                Polar.Teleport:To(CFrame.new(967.2, 73.0, 1180.8))
                            end
                            task.wait(0.2)
                        elseif not hasRed then
                            local time = game.Lighting.ClockTime
                            if time >= 6 and time <= 18 then
                                local flower = workspace:FindFirstChild("Red Flower") or (workspace:FindFirstChild("Map") and workspace.Map:FindFirstChild("Red Flower", true))
                                if flower then
                                    Polar.Teleport:To(flower.CFrame)
                                    task.wait(0.8)
                                else
                                    local spawns = {
                                        CFrame.new(-2544, 256, -429),
                                        CFrame.new(-3046, 239, -961),
                                        CFrame.new(639, 44, -5137),
                                        CFrame.new(-5403.4, 28.3, -5371.7),
                                        CFrame.new(785, 142, 608),
                                    }
                                    for _, sp in ipairs(spawns) do
                                        if not isSea2Alive() or not getgenv().PolarAutoAlchemistEnabled or Polar.Detection:FindObject("Red Flower") then break end
                                        Polar.Teleport:To(sp)
                                        task.wait(1.2)
                                    end
                                end
                            else
                                task.wait(5)
                            end
                        elseif not hasBlue then
                            local time = game.Lighting.ClockTime
                            if time < 6 or time > 18 then
                                local flower = workspace:FindFirstChild("Blue Flower") or (workspace:FindFirstChild("Map") and workspace.Map:FindFirstChild("Blue Flower", true))
                                if flower then
                                    Polar.Teleport:To(flower.CFrame)
                                    task.wait(0.8)
                                else
                                    local spawns = {
                                        CFrame.new(2338.0, 456.4, 700.1),
                                        CFrame.new(-2544, 256, -429),
                                        CFrame.new(-5497.1, 47.6, -795.2),
                                        CFrame.new(943, 121, 1269),
                                    }
                                    for _, sp in ipairs(spawns) do
                                        if not isSea2Alive() or not getgenv().PolarAutoAlchemistEnabled or Polar.Detection:FindObject("Blue Flower") then break end
                                        Polar.Teleport:To(sp)
                                        task.wait(1.2)
                                    end
                                end
                            else
                                task.wait(5)
                            end
                        end
                        task.wait(1)
                    end
                    AlchemistQuestRunning = false
                end)
            end
        end
    end
end)

-- ==================== UI SEA 2 (CRISP V4.1 LABELS) ====================
if TabFarm then
    local BossNamesList = {}
    for _, b in ipairs(Polar.Data.Bosses) do table.insert(BossNamesList, b.name) end
    if Polar.SetBossList then
        Polar.SetBossList(BossNamesList, "Diamond")
    else
        getgenv().PolarSelectedBossToFarm = BossNamesList[1]
    end
end

if TabQuest then
    clearTabSections(TabQuest)
    TabQuest:AddSection("Eventos Especiales (Sea 2)")
    TabQuest:AddToggle({
        Name = "Auto Factory Raid",
        Default = false,
        Callback = function(Value)
            getgenv().PolarAutoFactoryEnabled = Value
        end,
    })
    TabQuest:AddToggle({
        Name = "Auto Bartilo Quest",
        Default = false,
        Callback = function(Value)
            getgenv()._PolarForgeWantBartilo = (Value == true)
            getgenv().PolarAutoBartiloEnabled = Value
        end,
    })
    TabQuest:AddToggle({
        Name = "Auto Race V2",
        Default = false,
        Callback = function(Value)
            getgenv()._PolarForgeWantAlchemist = (Value == true)
            getgenv().PolarAutoAlchemistEnabled = Value
        end,
    })

    if Polar.Forge and type(Polar.Forge.Register) == "function" then
        Polar.Forge:Register({
            id = "sea2_bartilo",
            name = "Bartilo Quest",
            category = "Quest",
            seas = { 2 },
            priority = 50,
            needs = { body = true, haki = true },
            requires = { remotes = { "CommF_" } },
            isEnabled = function() return isSea2Alive() and getgenv()._PolarForgeWantBartilo == true end,
            onYield = function() getgenv().PolarAutoBartiloEnabled = false end,
            onResume = function()
                if getgenv()._PolarForgeWantBartilo then getgenv().PolarAutoBartiloEnabled = true end
            end,
            stop = function()
                getgenv()._PolarForgeWantBartilo = false
                getgenv().PolarAutoBartiloEnabled = false
            end,
        })
        Polar.Forge:Register({
            id = "sea2_alchemist",
            name = "Race V2",
            category = "Quest",
            seas = { 2 },
            priority = 48,
            needs = { body = true, haki = true },
            requires = { remotes = { "CommF_" }, npcs = { "Alchemist" } },
            isEnabled = function() return isSea2Alive() and getgenv()._PolarForgeWantAlchemist == true end,
            onYield = function() getgenv().PolarAutoAlchemistEnabled = false end,
            onResume = function()
                if getgenv()._PolarForgeWantAlchemist then getgenv().PolarAutoAlchemistEnabled = true end
            end,
            stop = function()
                getgenv()._PolarForgeWantAlchemist = false
                getgenv().PolarAutoAlchemistEnabled = false
            end,
        })
    end
end

if TabStatus then
    clearTabSections(TabStatus)

    local BossNames = {}
    for _, b in ipairs(Polar.Data.Bosses) do table.insert(BossNames, b.name) end
    local selectedStatusBoss = BossNames[1] or "Diamond"

    -- Mini Card 1: BOSS STATUS
    local SecBoss = TabStatus:AddSection("Boss Status")
    local ParaBoss = SecBoss:AddParagraph({ Title = "Boss Inspector", Text = formatBossStatusCard(selectedStatusBoss) })
    SecBoss:AddDropdown({
        Name = "Select Boss",
        Options = BossNames,
        Default = selectedStatusBoss,
        Callback = function(v)
            selectedStatusBoss = v
            setPara(ParaBoss, formatBossStatusCard(selectedStatusBoss))
        end,
    })
    SecBoss:AddButton({
        Name = "Refresh Boss Status",
        Callback = function()
            setPara(ParaBoss, formatBossStatusCard(selectedStatusBoss))
            Polar.Notify("Boss Status", "Actualizado.", 2)
        end,
    })
    SecBoss:AddButton({
        Name = "TP to Boss",
        Callback = function()
            local bData = Polar.BossSystem and Polar.BossSystem.FindBossData and Polar.BossSystem.FindBossData(selectedStatusBoss)
            if bData and bData.pos then
                Polar.Teleport:To(CFrame.new(bData.pos))
                Polar.Notify("Boss TP", "Viajando a " .. tostring(bData.name), 2.5)
            end
        end,
    })

    -- Mini Card 2: EVENT RADAR (Sea 2)
    local SecRadar = TabStatus:AddSection("Event Radar")
    local ParaCore = SecRadar:AddParagraph({ Title = "Factory (Core)", Text = "Scanning..." })
    local ParaDark = SecRadar:AddParagraph({ Title = "Darkbeard", Text = "Scanning..." })
    local ParaCursed = SecRadar:AddParagraph({ Title = "Cursed Captain", Text = "Scanning..." })
    local ParaDealers = SecRadar:AddParagraph({ Title = "Sword & Color Dealer", Text = "Scanning..." })
    local ParaProg = SecRadar:AddParagraph({ Title = "Sea 2 Progress", Text = "Scanning..." })

    task.spawn(function()
        local tickN = 0
        local swordTxt, colorTxt, ectoTxt, bartiloTxt = "None", "None", "?", "?"
        while isSea2Alive() do
            tickN += 1
            pcall(function()
                setPara(ParaBoss, formatBossStatusCard(selectedStatusBoss))
                setPara(ParaCore, formatBossStatusCard("Core"))
                setPara(ParaDark, formatBossStatusCard("Darkbeard"))
                setPara(ParaCursed, formatBossStatusCard("Cursed Captain"))

                if tickN == 1 or tickN % 12 == 0 then
                    if CommF then
                        local okS, rS = pcall(function() return CommF:InvokeServer("LegendarySwordDealer", "1") end)
                        swordTxt = (okS and type(rS) == "string" and rS ~= "") and rS or "Not spawned"
                        local okC, rC = pcall(function() return CommF:InvokeServer("ColorsDealer", "1") end)
                        colorTxt = (okC and type(rC) == "string" and rC ~= "") and rC or "Unavailable"
                        local okE, rE = pcall(function() return CommF:InvokeServer("Ectoplasm", "Check") end)
                        ectoTxt = okE and tostring(rE or 0) or "?"
                        local okB, rB = pcall(function() return CommF:InvokeServer("BartiloQuestProgress", "Bartilo") end)
                        bartiloTxt = (okB and (rB == 3 or rB == true)) and "Done" or tostring(rB or 0)
                    end
                end

                local ckTxt = ""
                if Polar.Timers and type(Polar.Timers.GetNextChestKey) == "function" then
                    ckTxt = "\nFist of Darkness: " .. tostring(Polar.Timers.GetNextChestKey().shortText)
                end
                setPara(ParaDealers, string.format("Sword: %s\nAura Color: %s%s", swordTxt, colorTxt, ckTxt))
                setPara(ParaProg, string.format("Ectoplasm: %s | Bartilo: %s", ectoTxt, bartiloTxt))
            end)
            task.wait(2)
        end
    end)
end

print("Sea 2 actualizado con coordenadas, nombres y timers oficiales de Update 31.")
