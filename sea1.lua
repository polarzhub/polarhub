-- ==================== POLAR HUB | SEA 1 (POWERHOUSE EDITION) ====================
print("[Polar Hub] Cargando datos del Sea 1...")

local Players = game:GetService("Players")
local LocalPlayer = Players.LocalPlayer
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local CommF = ReplicatedStorage:WaitForChild("Remotes", 5) and ReplicatedStorage.Remotes:WaitForChild("CommF_", 5)
local NetFolder = ReplicatedStorage:WaitForChild("Modules", 5) and ReplicatedStorage.Modules:WaitForChild("Net", 5)
local RequestBonusMoment = NetFolder and NetFolder:FindFirstChild("RF/RequestBonusMomentReplication")
local RequestSecretStories = NetFolder and NetFolder:FindFirstChild("RF/RequestSecretStories")
local RequestNextRaidHint = NetFolder and NetFolder:FindFirstChild("RF/RequestNextRaidHint")

local Polar = getgenv().Polar or {}
local Window = Polar.Window or getgenv().PolarWindow
local TabFarm = Polar.TabFarm or getgenv().PolarTabFarm
local TabStatus = Polar.TabStatus or getgenv().PolarTabStatus
local TabQuest = Polar.TabQuest or getgenv().PolarTabQuest
local TabShop = Polar.TabShop or getgenv().PolarTabShop

-- Helper para compra segura con bypass o remoto
local function SafeBuy(action, arg1, arg2, npcName)
 if getgenv().PolarBuyItem then
 getgenv().PolarBuyItem(action, arg1, arg2, npcName)
 elseif CommF then
 pcall(function()
 if arg2 then CommF:InvokeServer(action, arg1, arg2)
 elseif arg1 then CommF:InvokeServer(action, arg1)
 else CommF:InvokeServer(action) end
 end)
 end
end

local function Notify(title, text, duration)
	if Polar and type(Polar.Notify) == "function" then
		Polar.Notify(title or "Polar Hub", text or "", duration or 4, {
			fallbackSetCore = true,
			logPrefix = "[Polar Hub]",
		})
		return
	end
	pcall(function()
		local PolarUI = getgenv().PolarUI or (getgenv().Polar and getgenv().Polar.UI)
		if PolarUI and PolarUI.Notify then
			PolarUI:Notify({
				Title = title or "Polar Hub",
				Description = text or "",
				Duration = duration or 4
			})
		else
			game:GetService("StarterGui"):SetCore("SendNotification", {
				Title = title or "Polar Hub",
				Text = text or "",
				Duration = duration or 4
			})
		end
	end)
	print("[Polar Hub] " .. tostring(text))
end

local function UpdatePara(para, newDesc)
 if not para then return end
 pcall(function()
 if para.SetDesc then para:SetDesc(newDesc)
 elseif para.Set then para:Set({Desc = newDesc}) end
 end)
end

-- ==================== DATA REGISTRY SEA 1 ====================
Polar.Data = Polar.Data or {}
Polar.Data.QuestToIsland = Polar.Data.QuestToIsland or {}
Polar.Data.QuestGiver = Polar.Data.QuestGiver or {}

Polar.Data.AllowedQuests = {
 "BanditQuest1", "JungleQuest", "BuggyQuest1", "DesertQuest", 
 "SnowQuest", "MarineQuest2", "SkyQuest", "PrisonerQuest", 
 "ImpelQuest", "ColosseumQuest", "MagmaQuest", "FishmanQuest", 
 "SkyExp1Quest", "SkyExp2Quest", "FountainQuest"
}

Polar.Data.QuestInfo = {
 {lvl = 1, q = "BanditQuest1", ql = 1, name = "Bandit", giver = "Bandit Quest Giver", island = "Town"},
 {lvl = 10, q = "JungleQuest", ql = 1, name = "Monkey", giver = "Adventurer", island = "Jungle"},
 {lvl = 15, q = "JungleQuest", ql = 2, name = "Gorilla", giver = "Adventurer", island = "Jungle"},
 {lvl = 20, q = "JungleQuest", ql = 3, name = "Gorilla King", giver = "Adventurer", island = "Jungle", isBoss = true},
 {lvl = 30, q = "BuggyQuest1", ql = 1, name = "Pirate", giver = "Pirate Adventurer", island = "Pirate"},
 {lvl = 40, q = "BuggyQuest1", ql = 2, name = "Brute", giver = "Pirate Adventurer", island = "Pirate"},
 {lvl = 55, q = "BuggyQuest1", ql = 3, name = "Chef", giver = "Pirate Adventurer", island = "Pirate", isBoss = true},
 {lvl = 60, q = "DesertQuest", ql = 1, name = "Desert Bandit", giver = "Desert Adventurer", island = "Desert"},
 {lvl = 75, q = "DesertQuest", ql = 2, name = "Desert Officer", giver = "Desert Adventurer", island = "Desert"},
 {lvl = 90, q = "SnowQuest", ql = 1, name = "Snow Bandit", giver = "Villager", island = "Snow"},
 {lvl = 100, q = "SnowQuest", ql = 2, name = "Snowman", giver = "Villager", island = "Snow"},
 {lvl = 105, q = "SnowQuest", ql = 3, name = "Yeti", giver = "Villager", island = "Snow", isBoss = true},
 {lvl = 120, q = "MarineQuest2", ql = 1, name = "Chief Petty Officer", giver = "Marine", island = "Marine"},
 {lvl = 130, q = "MarineQuest2", ql = 2, name = "Vice Admiral", giver = "Marine", island = "Marine", isBoss = true},
 {lvl = 150, q = "SkyQuest", ql = 1, name = "Sky Bandit", giver = "Sky Adventurer", island = "Sky"},
 {lvl = 175, q = "SkyQuest", ql = 2, name = "Dark Master", giver = "Sky Adventurer", island = "Sky"},
 {lvl = 190, q = "PrisonerQuest", ql = 1, name = "Prisoner", giver = "Jail Keeper", island = "Prison"},
 {lvl = 210, q = "PrisonerQuest", ql = 2, name = "Dangerous Prisoner", giver = "Jail Keeper", island = "Prison"},
 {lvl = 225, q = "ImpelQuest", ql = 1, name = "Ruthless Prisoner", giver = "Head Jailer", island = "Prison"},
 {lvl = 230, q = "ImpelQuest", ql = 2, name = "Warden", giver = "Head Jailer", island = "Prison", isBoss = true},
 {lvl = 250, q = "ColosseumQuest", ql = 1, name = "Toga Warrior", giver = "Colosseum Quest Giver", island = "Colosseum"},
 {lvl = 275, q = "ColosseumQuest", ql = 2, name = "Gladiator", giver = "Colosseum Quest Giver", island = "Colosseum"},
 {lvl = 300, q = "MagmaQuest", ql = 1, name = "Military Soldier", giver = "The Mayor", island = "Magma"},
 {lvl = 325, q = "MagmaQuest", ql = 2, name = "Military Spy", giver = "The Mayor", island = "Magma"},
 {lvl = 350, q = "MagmaQuest", ql = 3, name = "Magma Admiral", giver = "The Mayor", island = "Magma", isBoss = true},
 {lvl = 375, q = "FishmanQuest", ql = 1, name = "Fishman Warrior", giver = "King Neptune", island = "Fishman"},
 {lvl = 400, q = "FishmanQuest", ql = 2, name = "Fishman Commando", giver = "King Neptune", island = "Fishman"},
 {lvl = 425, q = "FishmanQuest", ql = 3, name = "Fishman Lord", giver = "King Neptune", island = "Fishman", isBoss = true},
 {lvl = 450, q = "SkyExp1Quest", ql = 1, name = "God\'s Guard", giver = "Mole", island = "Sky"},
 {lvl = 475, q = "SkyExp1Quest", ql = 2, name = "Shanda", giver = "Mole", island = "Sky"},
 {lvl = 500, q = "SkyExp1Quest", ql = 3, name = "Wysper", giver = "Mole", island = "Sky", isBoss = true},
 {lvl = 525, q = "SkyExp2Quest", ql = 1, name = "Royal Squad", giver = "Sky Quest Giver 2", island = "Upper Sky"},
 {lvl = 550, q = "SkyExp2Quest", ql = 2, name = "Royal Soldier", giver = "Sky Quest Giver 2", island = "Upper Sky"},
 {lvl = 575, q = "SkyExp2Quest", ql = 3, name = "Thunder God", giver = "Sky Quest Giver 2", island = "Upper Sky", isBoss = true},
 {lvl = 625, q = "FountainQuest", ql = 1, name = "Galley Pirate", giver = "Freezeburg Quest Giver", island = "Fountain"},
 {lvl = 650, q = "FountainQuest", ql = 2, name = "Galley Captain", giver = "Freezeburg Quest Giver", island = "Fountain"},
 {lvl = 675, q = "FountainQuest", ql = 3, name = "Cyborg", giver = "Freezeburg Quest Giver", island = "Fountain", isBoss = true}
}

Polar.Data.Bosses = {
 {name = "Gorilla King", q = "JungleQuest", ql = 3, giver = "Adventurer", island = "Jungle", lvl = 25, cd = 120, pos = Vector3.new(-1193.9, 10.7, -549.8)},
 {name = "Chef", q = "BuggyQuest1", ql = 3, giver = "Pirate Adventurer", island = "Pirate", lvl = 55, cd = 300, pos = Vector3.new(-1120.5, 54.7, 4121.2)},
 {name = "Yeti", q = "SnowQuest", ql = 3, giver = "Villager", island = "Snow", lvl = 110, cd = 300, pos = Vector3.new(1181.7, 104.0, -1616.9)},
 {name = "Mob Boss", q = nil, ql = nil, giver = nil, island = "Bandit Village", lvl = 120, cd = 300, pos = Vector3.new(-2880.7, 6.7, 5430.9)},
 {name = "Vice Admiral", q = "MarineQuest2", ql = 2, giver = "Marine", island = "Marine", lvl = 130, cd = 600, pos = Vector3.new(-5010.8, 15.1, 4383.7)},
 {name = "Saber Expert", q = nil, ql = nil, giver = nil, island = "Jungle", lvl = 200, cd = 1200, pos = Vector3.new(-1527.2, 34.1, -33.2)},
 {name = "Warden", q = "ImpelQuest", ql = 2, giver = "Head Jailer", island = "Prison", lvl = 230, cd = 300, pos = Vector3.new(5623.2, 1.4, 733.8)},
 {name = "Magma Admiral", q = "MagmaQuest", ql = 3, giver = "The Mayor", island = "Magma", lvl = 350, cd = 600, pos = Vector3.new(-5625.7, 55.4, 8623.0)},
 {name = "Fishman Lord", q = "FishmanQuest", ql = 3, giver = "King Neptune", island = "Fishman", lvl = 425, cd = 600, pos = Vector3.new(61352.9, 67.2, 1029.1)},
 {name = "Wysper", q = "SkyExp1Quest", ql = 3, giver = "Mole", island = "Sky", lvl = 500, cd = 900, pos = Vector3.new(-6271.6, 5472.8, 1887.8)},
 {name = "Thunder God", q = "SkyExp2Quest", ql = 3, giver = "Sky Quest Giver 2", island = "Upper Sky", lvl = 575, cd = 900, pos = Vector3.new(-7125.4, 5596.1, 111.5)},
 {name = "Cyborg", q = "FountainQuest", ql = 3, giver = "Freezeburg Quest Giver", island = "Fountain", lvl = 675, cd = 900, pos = Vector3.new(6252.4, 9.3, 4941.4)},
 {name = "Ice Admiral", q = nil, ql = nil, giver = nil, island = "Snow", lvl = 700, cd = 1200, pos = Vector3.new(1212.4, 20.4, -1429.6)}
}

for _, q in ipairs(Polar.Data.QuestInfo) do
 Polar.Data.QuestToIsland[q.q] = q.island
 Polar.Data.QuestGiver[q.q] = q.giver
end

-- ==================== INVENTARIO & EQUIPADO ====================
local function HasItem(itemName)
 local bp = LocalPlayer:FindFirstChild("Backpack")
 if bp and bp:FindFirstChild(itemName) then return true end
 local char = LocalPlayer.Character
 if char and char:FindFirstChild(itemName) then return true end
 return false
end

local function EquipToolByName(toolName)
 if Polar and type(Polar.EquipTool) == "function" then
  return Polar.EquipTool(toolName, { exactName = true, waitSec = 0 }) ~= nil
 end
 local bp = LocalPlayer:FindFirstChild("Backpack")
 local char = LocalPlayer.Character
 if not bp or not char then return false end
 local tool = bp:FindFirstChild(toolName) or char:FindFirstChild(toolName)
 if tool and tool.Parent == bp then
 local hum = char:FindFirstChild("Humanoid")
 if hum then hum:EquipTool(tool) return true end
 end
 return (tool and tool.Parent == char)
end

-- ==================== COMBATE EXCLUSIVO DE BOSSES ====================
local function ExclusiveTargetLock(targetCF, enemyName, timeoutSecs)
 timeoutSecs = timeoutSecs or 90
 getgenv().PolarFastAttackEnabled = true
 
 local startClock = os.clock()
 while (os.clock() - startClock) < timeoutSecs do
 local char = LocalPlayer.Character
 local hrp = char and char:FindFirstChild("HumanoidRootPart")
 if not hrp then break end
 
 local target = nil
 local enemiesFolder = workspace:FindFirstChild("Enemies") or workspace:FindFirstChild("Characters")
 if enemiesFolder then
 for _, npc in ipairs(enemiesFolder:GetChildren()) do
 if string.find(string.lower(npc.Name), string.lower(enemyName)) and npc:FindFirstChild("Humanoid") and npc.Humanoid.Health > 0 then
 target = npc
 break
 end
 end
 end
 
 if target and target:FindFirstChild("HumanoidRootPart") then
 if Polar.Teleport and Polar.Teleport.To then
 Polar.Teleport:To(target.HumanoidRootPart.CFrame * CFrame.new(0, 12, 0))
 else
 hrp.CFrame = target.HumanoidRootPart.CFrame * CFrame.new(0, 12, 0)
 end
 
 local combat = (Polar and Polar.Combat) or getgenv().PolarCombat
 local atkDelay = (combat and combat.FastAttackDelay ~= nil) and combat.FastAttackDelay or 0
 if combat and type(combat.ExecuteAttack) == "function" then
  local p = combat:GetValidHitPart(target)
  if p then
   combat:ExecuteAttack(target, p, { singleTarget = true, range = 60, delay = atkDelay })
  end
 end
 if atkDelay > 0 then
  task.wait(atkDelay)
 else
  RunService.Heartbeat:Wait()
 end
 else
 if Polar.Teleport and Polar.Teleport.To then
 Polar.Teleport:To(targetCF)
 else
 hrp.CFrame = targetCF
 end
 task.wait(0.4)
 if not Polar.World or not Polar.World:IsEnemyAlive(enemyName) then
 break
 end
 end
 end
 
 getgenv().PolarFastAttackEnabled = false
end

-- ==================== AUTO SABER PUZZLE (SERVER-STATE SYNCHRONIZED) ====================
local AutoSaberRunning = false

local function GetProQuestProgress()
 if not CommF then return nil end
 local s, data = pcall(function() return CommF:InvokeServer("ProQuestProgress") end)
 if s and type(data) == "table" then
 return data
 end
 return nil
end

local function FullAutoSaber()
 if AutoSaberRunning then return end
 
 local lvl = Polar.Player and Polar.Player:GetLevel() or 1
 if lvl < 200 then
 Notify("[BLOQUEADO] Nivel Insuficiente", "Necesitas Nivel 200+ para el Saber Puzzle.", 5)
 return
 end

 AutoSaberRunning = true
 task.spawn(function()
 getgenv().PolarAutoFarmEnabled = false
 getgenv().PolarAutoFarmBossEnabled = false
 getgenv().PolarAutoFarmAllBossesEnabled = false
 
 Notify("Saber Puzzle", "Iniciando resolución 100% automática sincronizada...", 5)

 -- Coordenadas de las 5 placas de la Jungla
 local PlateCFs = {
 CFrame.new(-1206.94, 25.52, 219.00),
 CFrame.new(-1474.89, 57.05, 58.47),
 CFrame.new(-1703.99, 27.05, 473.30),
 CFrame.new(-1525.18, 24.13, -612.97),
 CFrame.new(-1298.48, 2.24, -802.26)
 }

 while AutoSaberRunning do
 local prog = GetProQuestProgress()
 if not prog then
 task.wait(2)
 prog = GetProQuestProgress()
 end
 
 -- Si ya tiene la espada o derrotó a Shanks
 if HasItem("Saber") or (prog and prog.KilledShanks) then
 Notify("[OK] Completado", "Saber obtenida con exito! Puzzle 100% Finalizado.", 6)
 AutoSaberRunning = false
 break
 end

 -- FASE 1: Presionar las 5 Placas de la Jungla
 local platesDone = true
 if prog and prog.Plates then
 for i = 1, 5 do
 if not prog.Plates[i] then
 platesDone = false
 Notify("Paso 1: Botones", "Presionando botón #" .. i .. " de la Jungla...", 3)
 local targetCF = PlateCFs[i]
 Polar.Teleport:To(targetCF)
 task.wait(0.5)
 
 -- Intentar touchinterest y remoto
 local btn = workspace.Map:FindFirstChild("Jungle") and workspace.Map.Jungle:FindFirstChild("QuestPlates") and workspace.Map.Jungle.QuestPlates:FindFirstChild("Plate" .. i)
 local buttonPart = btn and btn:FindFirstChild("Button")
 if buttonPart and firetouchinterest and LocalPlayer.Character:FindFirstChild("HumanoidRootPart") then
 firetouchinterest(LocalPlayer.Character.HumanoidRootPart, buttonPart, 0)
 task.wait(0.1)
 firetouchinterest(LocalPlayer.Character.HumanoidRootPart, buttonPart, 1)
 end
 pcall(function() CommF:InvokeServer("ProQuestProgress", "Plate", i) end)
 task.wait(1)
 end
 end
 else
 -- Fallback si el server no respondió la tabla de placas
 for i, cf in ipairs(PlateCFs) do
 Polar.Teleport:To(cf)
 task.wait(0.5)
 pcall(function() CommF:InvokeServer("ProQuestProgress", "Plate", i) end)
 end
 end

 prog = GetProQuestProgress()
 task.wait(1)

 -- FASE 2: Obtener la Antorcha en el sótano de la Jungla
 if prog and not prog.UsedTorch then
 Notify("Paso 2: Antorcha", "Obteniendo antorcha en el sótano del Quest Giver...", 4)
 local torchBasementCF = CFrame.new(-1679.26, 20.49, 170.77)
 Polar.Teleport:To(torchBasementCF)
 task.wait(1)
 pcall(function() CommF:InvokeServer("ProQuestProgress", "GetTorch") end)
 task.wait(1)

 -- FASE 3: Ir a Desierto, quemar la puerta con la antorcha y tomar la Copa
 Notify("Paso 3: Desierto", "Quemando la puerta de la casa del Desierto...", 4)
 local desertDoorCF = CFrame.new(1120.86, 0.60, 4388.67)
 Polar.Teleport:To(desertDoorCF)
 task.wait(1)
 EquipToolByName("Torch")
 task.wait(1)
 pcall(function() CommF:InvokeServer("ProQuestProgress", "DestroyTorch") end)
 task.wait(2)

 Notify("Paso 3: Copa", "Tomando la Copa en el sótano del Desierto...", 4)
 local cupCF = CFrame.new(1109.47, 2.21, 4402.89)
 Polar.Teleport:To(cupCF)
 task.wait(1)
 pcall(function() CommF:InvokeServer("ProQuestProgress", "GetCup") end)
 task.wait(1)
 end

 prog = GetProQuestProgress()
 task.wait(1)

 -- FASE 4: Llenar la copa en la Cueva Helada y dársela al Sick Man
 if prog and not prog.UsedCup then
 Notify("Paso 4: Agua Helada", "Llenando copa en la Cueva de Nieve...", 4)
 local waterDripCF = CFrame.new(1330.06, 45.46, -1290.63)
 Polar.Teleport:To(waterDripCF)
 task.wait(1)
 EquipToolByName("Cup")
 task.wait(1)
 
 local cupTool = LocalPlayer.Character:FindFirstChild("Cup") or LocalPlayer.Backpack:FindFirstChild("Cup")
 pcall(function() CommF:InvokeServer("ProQuestProgress", "FillCup", cupTool) end)
 task.wait(2)

 Notify("Paso 4: Sick Man", "Entregando agua al Sick Man en Frozen Village...", 4)
 local sickManCF = CFrame.new(1503.40, 77.35, -1297.55)
 Polar.Teleport:To(sickManCF)
 if not EquipToolByName("FilledCup") then
 EquipToolByName("Cup")
 end
 pcall(function() CommF:InvokeServer("ProQuestProgress", "SickMan") end)
 task.wait(2)
 end

 prog = GetProQuestProgress()
 task.wait(1)

 -- FASE 5: Hablar con Rich Man en Pirate Village
 if prog and not prog.TalkedSon then
 Notify("Paso 5: Rich Man", "Hablando con Rich Man en Pirate Village...", 4)
 local richManCF = CFrame.new(-939.34, 26.03, 4114.77)
 Polar.Teleport:To(richManCF)
 task.wait(1)
 pcall(function() CommF:InvokeServer("ProQuestProgress", "RichSon") end)
 task.wait(2)
 end

 prog = GetProQuestProgress()
 task.wait(1)

 -- FASE 6: Derrotar al Mob Leader en la Isla Secreta
 if prog and not prog.KilledMob then
 Notify("Paso 6: Mob Leader", "Cazando al Mob Leader en la Isla Secreta...", 4)
 local mobIslandCF = CFrame.new(-2880.72, 15, 5430.85)
 Polar.Teleport:To(mobIslandCF)
 task.wait(1)
 ExclusiveTargetLock(mobIslandCF, "Mob Leader", 90)
 task.wait(1)

 -- Volver con Rich Man a reclamar la Reliquia
 Notify("Paso 6: Reliquia", "Reclamando la Reliquia con Rich Man...", 4)
 local richManCF = CFrame.new(-939.34, 26.03, 4114.77)
 Polar.Teleport:To(richManCF)
 task.wait(1)
 pcall(function() CommF:InvokeServer("ProQuestProgress", "RichSon") end)
 task.wait(2)
 end

 prog = GetProQuestProgress()
 task.wait(1)

 -- FASE 7: Colocar la Reliquia en el Altar de Shanks
 if prog and not prog.UsedRelic then
 Notify("Paso 7: Altar Shanks", "Colocando Reliquia en la puerta de Shanks (Jungla)...", 4)
 local relicAltarCF = CFrame.new(-1466.66, 44.64, 47.18)
 Polar.Teleport:To(relicAltarCF)
 task.wait(1)
 EquipToolByName("Relic")
 task.wait(1)
 pcall(function() CommF:InvokeServer("ProQuestProgress", "PlaceRelic") end)
 task.wait(2)
 end

 prog = GetProQuestProgress()
 task.wait(1)

 -- FASE 8: Eliminar a Saber Expert (Shanks)
 if prog and not prog.KilledShanks and not HasItem("Saber") then
 Notify("Paso 8: Shanks", "Derrotando a Saber Expert [Lv. 200]...", 5)
 local shanksVaultCF = CFrame.new(-1527.20, 34.09, -33.16)
 Polar.Teleport:To(shanksVaultCF)
 task.wait(1)
 
 ExclusiveTargetLock(shanksVaultCF, "Saber Expert", 120)
 task.wait(2)
 end

 task.wait(2)
 end
 end)
end

-- ==================== SECRETS MASTER & COMBAT ENGINE ====================
local function GetMomentProgressTable()
 if not RequestBonusMoment then return nil end
 local s, res = pcall(function() return RequestBonusMoment:InvokeServer({Type = "GetMomentProgress"}) end)
 if s and type(res) == "table" and res.Data then
 return res.Data
 end
 return nil
end

local function GetSecretStoriesPhase()
 if not RequestSecretStories then return "Locked" end
 local s, res = pcall(function() return RequestSecretStories:InvokeServer({Type = "GetPhase"}) end)
 if s and type(res) == "table" and res.Phase then
 return res.Phase
 end
 return "Locked"
end

local function CalculateCompletedIslandsCount()
 local data = GetMomentProgressTable()
 if not data then return 0, 13 end
 
 local islandMoments = {
 ["Colosseum"] = {"Sea1/Colosseum/Crowd Favorite", "Sea1/Colosseum/King\'s Apprentice", "Sea1/Colosseum/Legendary Creator Statues"},
 ["Desert"] = {"Sea1/Desert/Archaeologist\'s Tablet", "Sea1/Desert/Prickly Harvest", "Sea1/Desert/Rescue Hasan"},
 ["Fountain"] = {"Sea1/Fountain/Fountain Pipe Repair", "Sea1/Fountain/Fountain Wire Repair", "Sea1/Fountain/Sewer Gangs"},
 ["Frozen Village"] = {"Sea1/Frozen Village/Breaking the Ice", "Sea1/Frozen Village/Frozen Defense", "Sea1/Frozen Village/Snowman"},
 ["Jungle"] = {"Sea1/Jungle/Banana Tree", "Sea1/Jungle/The Thieving Monkey", "Sea1/Jungle/Zipline Repair"},
 ["Magma Village"] = {"Sea1/Magma Village/Evil Slimes", "Sea1/Magma Village/Magma Ore Extraction", "Sea1/Magma Village/One Last Eruption"},
 ["Marine Fortress"] = {"Sea1/Marine Fortress/Battle Plans", "Sea1/Marine Fortress/Fortress Flagpole", "Sea1/Marine Fortress/Fortress Under Fire"},
 ["Middle Town"] = {"Sea1/Middle Town/Early Access", "Sea1/Middle Town/Lookout", "Sea1/Middle Town/X Marks The Spot"},
 ["Pirate Village"] = {"Sea1/Pirate Village/Chef\'s Kiss", "Sea1/Pirate Village/Tavern Brawl", "Sea1/Pirate Village/Windmill Maintenance"},
 ["Prison"] = {"Sea1/Prison/Don Megalo", "Sea1/Prison/Escape from Alcatraz", "Sea1/Prison/Lever Jailbreak"},
 ["Sky"] = {"Sea1/Sky/Electric Fighting Teacher", "Sea1/Sky/The Clown\'s Jewels", "Sea1/Sky/Unexpected Guest"},
 ["SkyArea2"] = {"Sea1/SkyArea2/Echoes Through the Clouds", "Sea1/SkyArea2/Temple Intel", "Sea1/SkyArea2/The Tyrant Awakens"},
 ["Underwater City"] = {"Sea1/Underwater City/Beyond the Bubble", "Sea1/Underwater City/Fishman Karate", "Sea1/Underwater City/Pearl of the Deep"}
 }
 
 local completedIslands = 0
 local totalIslands = 0
 for isl, moments in pairs(islandMoments) do
 totalIslands = totalIslands + 1
 local allDone = true
 for _, m in ipairs(moments) do
 if not data[m] then allDone = false break end
 end
 if allDone then completedIslands = completedIslands + 1 end
 end
 return completedIslands, totalIslands
end

local function AutoRollAllStories()
 if not RequestSecretStories then
 Notify("[ERROR] Error", "Remoto RequestSecretStories no encontrado.", 4)
 return
 end
 
 task.spawn(function()
 Notify("Historias", "Iniciando lectura de historias con Secrets Master...", 4)
 for i = 1, 10 do
 local s, res = pcall(function() return RequestSecretStories:InvokeServer({Type = "RollStories"}) end)
 task.wait(1)
 local currentPhase = GetSecretStoriesPhase()
 if currentPhase == "Complete" then
 Notify("[OK] ¡Completado!", "¡Secrets Master completado! Ahora puedes equipar Combat y Advanced Combat.", 6)
 return
 end
 end
 Notify("Fase Actual", "Fase: " .. tostring(GetSecretStoriesPhase()), 4)
 end)
end

-- ==================== AUTO SECOND SEA PUZZLE ====================
local AutoSecondSeaRunning = false
local function AutoSecondSea()
 if AutoSecondSeaRunning then return end
 
 local lvl = Polar.Player and Polar.Player:GetLevel() or 1
 if lvl < 700 then
 Notify("[ERROR] Error", "Necesitas Nivel 700 para acceder al Second Sea.", 5)
 return
 end

 AutoSecondSeaRunning = true
 task.spawn(function()
 Notify("Paso 1: Detective", "Hablando con Military Detective...", 4)
 local detectiveCF = Polar.World and Polar.World:FindNPC("Military Detective") or CFrame.new(4849, 5, 718)
 
 while (LocalPlayer.Character.HumanoidRootPart.Position - detectiveCF.Position).Magnitude > 20 and AutoSecondSeaRunning do
 Polar.Teleport:To(detectiveCF * CFrame.new(0, 50, 0))
 task.wait(0.1)
 end
 LocalPlayer.Character.HumanoidRootPart.CFrame = detectiveCF * CFrame.new(0, 0, 3)
 task.wait(1)
 
 pcall(function() CommF:InvokeServer("DressrosaQuestProgress") end)
 task.wait(1)
 pcall(function() CommF:InvokeServer("DressrosaQuestProgress", "Detective") end)
 
 Notify("Paso 2: Llave", "Esperando llave...", 4)
 local key = nil
 for i = 1, 30 do
 key = LocalPlayer.Backpack:FindFirstChild("Key") or LocalPlayer.Character:FindFirstChild("Key")
 if key then break end
 task.wait(0.5)
 end
 
 Notify("Paso 2: Cueva Helada", "Abriendo puerta en Cueva Helada...", 4)
 local caveTop = CFrame.new(1344.55, 200, -1327.89)
 local doorStand = CFrame.new(1344.55, 42.25, -1327.89)
 
 while (LocalPlayer.Character.HumanoidRootPart.Position - caveTop.Position).Magnitude > 50 and AutoSecondSeaRunning do
 Polar.Teleport:To(caveTop)
 task.wait(0.1)
 end
 LocalPlayer.Character.HumanoidRootPart.CFrame = doorStand
 task.wait(1)
 
 if key and LocalPlayer.Character:FindFirstChild("Humanoid") then
 LocalPlayer.Character.Humanoid:EquipTool(key)
 task.wait(1)
 local realDoor = workspace.Map:FindFirstChild("Ice") and workspace.Map.Ice:FindFirstChild("Door")
 if realDoor and firetouchinterest and key:FindFirstChild("Handle") then
 pcall(function() firetouchinterest(key.Handle, realDoor, 0) end)
 task.wait(0.1)
 pcall(function() firetouchinterest(key.Handle, realDoor, 1) end)
 end
 LocalPlayer.Character.HumanoidRootPart.CFrame = doorStand * CFrame.new(0, 0, -5)
 end
 task.wait(1)
 
 Notify("Paso 3: Ice Admiral", "Eliminando al Ice Admiral...", 4)
 ExclusiveTargetLock(doorStand, "Ice Admiral", 120)
 task.wait(2)

 Notify("Paso 4: Validar Progreso", "Volviendo con Military Detective...", 4)
 while (LocalPlayer.Character.HumanoidRootPart.Position - detectiveCF.Position).Magnitude > 20 and AutoSecondSeaRunning do
 Polar.Teleport:To(detectiveCF * CFrame.new(0, 50, 0))
 task.wait(0.1)
 end
 LocalPlayer.Character.HumanoidRootPart.CFrame = detectiveCF * CFrame.new(0, 0, 3)
 task.wait(1)
 
 pcall(function() CommF:InvokeServer("DressrosaQuestProgress") end)
 task.wait(1)
 pcall(function() CommF:InvokeServer("DressrosaQuestProgress", "Detective") end)
 task.wait(2)
 
 Notify("Paso 5: Viajar", "Viajando a Dressrosa con Experienced Captain...", 4)
 local capCF = Polar.World and Polar.World:FindNPC("Experienced Captain") or CFrame.new(-789, 7, 1515)
 while (LocalPlayer.Character.HumanoidRootPart.Position - capCF.Position).Magnitude > 20 and AutoSecondSeaRunning do
 Polar.Teleport:To(capCF * CFrame.new(0, 50, 0))
 task.wait(0.1)
 end
 LocalPlayer.Character.HumanoidRootPart.CFrame = capCF * CFrame.new(0, 0, 3)
 task.wait(1)
 
 pcall(function() CommF:InvokeServer("TravelDressrosa") end)
 AutoSecondSeaRunning = false
 end)
end

-- ==================== BUCLE AUTO BUSO HAKI (SINCRONIZADO) ====================
if not getgenv().PolarBusoLoopRunning then
 getgenv().PolarBusoLoopRunning = true
 task.spawn(function()
  while true do
   task.wait(1)
   if getgenv().PolarAutoBusoEnabled and CommF then
    local char = LocalPlayer.Character
    if char and not char:FindFirstChild("HasBuso") then
     pcall(function() CommF:InvokeServer("Buso") end)
    end
   end
  end
 end)
end

-- ==================== TAB STATUS: RADAR Y TEMPORIZADORES OFICIALES DEL JUEGO ====================
-- Delegates to Polar.BossSystem (core engine) for all boss detection, markers, and status cards

local BS = Polar.BossSystem
BS.InitTracker()
BS.SetupReactiveListeners()

local BossTracker = BS.GetTracker()
local BossNamesList = {}
for _, b in ipairs(Polar.Data.Bosses) do table.insert(BossNamesList, b.name) end

local SelectedStatusBoss = "Gorilla King"

local function GetBossStatusCard(bossName)
 return BS.GetBossStatusCard(bossName or SelectedStatusBoss)
end

-- -- Interfaz en TabStatus (Sin emojis):
TabStatus:AddSection("Boss Status")

local LabelSelectedBossInfo = TabStatus:AddParagraph({
	Title = "Gorilla King",
	Text = GetBossStatusCard("Gorilla King")
})

TabStatus:AddDropdown({
	Name = "Select Boss to Inspect",
	Options = BossNamesList,
	Default = "Gorilla King",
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
		Notify("Polar Hub", "Boss status actualizado", 2)
	end
})

TabStatus:AddButton({
	Name = "Teleport to Boss",
	Callback = function()
		local bData = BS.FindBossData(SelectedStatusBoss) or Polar.Data.Bosses[1]
		if bData and bData.pos then
			Notify("Polar Hub", "Teleporting to " .. bData.name .. "...", 3)
			local destCF = CFrame.new(bData.pos + Vector3.new(0, 15, 0))
			if Polar.Teleport and Polar.Teleport.To then
				Polar.Teleport:To(destCF)
			elseif PolarBypassTeleport then
				PolarBypassTeleport(destCF)
			else
				local char = LocalPlayer.Character
				local hrp = char and char:FindFirstChild("HumanoidRootPart")
				if hrp then hrp.CFrame = destCF end
			end
		end
	end
})

TabStatus:AddSection("Raid Boss Radar")
local LabelTheSaw = TabStatus:AddParagraph({ Title = "The Saw - Middle Town", Text = "Calculating..." })
local LabelGreybeard = TabStatus:AddParagraph({ Title = "Greybeard - Marine Fortress", Text = "Calculating..." })
local LabelSaberRadar = TabStatus:AddParagraph({ Title = "Saber Expert - Jungle", Text = "Calculating..." })
local LabelActiveMarkers = TabStatus:AddParagraph({ Title = "Active Visual Timers", Text = "Scanning markers..." })
local LabelNextRaid = TabStatus:AddParagraph({ Title = "Next Raid Event", Text = "Calculating..." })

task.spawn(function()
 while true do
 task.wait(5)
 pcall(function()
 local serverUptime = workspace.DistributedGameTime or 0
 
 -- THE SAW
 local sawMarker = BS.GetOfficialBossMarker("The Saw")
 local sawAlive = BS.FindLiveBoss("The Saw")
 if sawAlive then
 UpdatePara(LabelTheSaw, "[VIVO] Spawneado en Middle Town (En combate ahora)")
 elseif sawMarker then
 UpdatePara(LabelTheSaw, string.format("[DERROTADO] Contador Oficial: %s", sawMarker.timerText))
 else
 local sawInterval = 4500
 local nextSawSecs = math.floor(sawInterval - (serverUptime % sawInterval))
 local sawMin = math.floor(nextSawSecs / 60)
 local sawSec = nextSawSecs % 60
 UpdatePara(LabelTheSaw, string.format("[NO SPAWNEADO] Proximo ciclo estimado: ~%02dm %02ds", sawMin, sawSec))
 end
 
 -- GREYBEARD
 local greyMarker = BS.GetOfficialBossMarker("Greybeard")
 local greyAlive = BS.FindLiveBoss("Greybeard")
 if greyAlive then
 UpdatePara(LabelGreybeard, "[VIVO] Spawneado en Marine Fortress (Raid activa ahora)")
 elseif greyMarker then
 UpdatePara(LabelGreybeard, string.format("[DERROTADO] Contador Oficial: %s", greyMarker.timerText))
 else
 local greyInterval = 21600
 local nextGreySecs = math.floor(greyInterval - (serverUptime % greyInterval))
 local greyH = math.floor(nextGreySecs / 3600)
 local greyMin = math.floor((nextGreySecs % 3600) / 60)
 UpdatePara(LabelGreybeard, string.format("[NO SPAWNEADO] Proximo ciclo estimado: ~%02dh %02dm", greyH, greyMin))
 end
 
 -- SABER EXPERT (SHANKS)
 local saberMarker = BS.GetOfficialBossMarker("Saber Expert")
 local shanksAlive = BS.FindLiveBoss("Saber Expert")
 if shanksAlive then
 local hum = shanksAlive:FindFirstChild("Humanoid")
 local hp = hum and math.floor(hum.Health) or 0
 local maxHp = hum and math.floor(hum.MaxHealth) or 11000
 UpdatePara(LabelSaberRadar, string.format("[VIVO] Spawneado en Jungle (Salud: %d/%d)", hp, maxHp))
 elseif saberMarker then
 UpdatePara(LabelSaberRadar, string.format("[DERROTADO] Contador Oficial: %s", saberMarker.timerText))
 else
 UpdatePara(LabelSaberRadar, "[NO DISPONIBLE] En Cooldown (~20m)")
 end
 
 -- LISTA DE TODOS LOS MARCADORES VISUALES ACTIVOS EN EL SERVIDOR
 local allMarkers = BS.GetAllActiveMarkers()
 if #allMarkers > 0 then
 local mTexts = {}
 for _, m in ipairs(allMarkers) do
 table.insert(mTexts, string.format("[ACTIVO] %s: %s", m.name, m.timer))
 end
 UpdatePara(LabelActiveMarkers, table.concat(mTexts, "\n"))
 else
 UpdatePara(LabelActiveMarkers, "[NINGUNO] No hay contadores de jefes activos en este momento.")
 end
 
 -- Raid Hint
 if RequestNextRaidHint then
 local s, hint = pcall(function() return RequestNextRaidHint:InvokeServer() end)
 if s and type(hint) == "table" and hint.Boss and hint.Island then
 local mins = hint.Seconds and math.ceil(hint.Seconds / 60) or 0
 UpdatePara(LabelNextRaid, string.format("[AVISO] %s en %s (Estado: %s, ~%d min)", tostring(hint.Boss), tostring(hint.Island), tostring(hint.State or "Desconocido"), mins))
 else
 UpdatePara(LabelNextRaid, "Sin actividad inminente en el servidor.")
 end
 else
 UpdatePara(LabelNextRaid, "Servidor sin eventos inminentes.")
 end
 end)
 end
end)


-- ==================== TAB FARM BOSSES (UNIFICADO CON CORE) ====================
if Polar.SetBossList then
	Polar.SetBossList(BossNamesList, "Gorilla King")
end

-- ==================== TAB QUEST: SABER PUZZLE ====================
TabQuest:AddSection("Saber Puzzle")
local SaberStatusPara = TabQuest:AddParagraph({
	Title = "Saber Puzzle Progress",
	Text = "Checking progress on server..."
})

task.spawn(function()
	while true do
		task.wait(3)
		pcall(function()
			local prog = GetProQuestProgress()
			if prog then
				local pCount = 0
				if prog.Plates then
					for i = 1, 5 do if prog.Plates[i] then pCount = pCount + 1 end end
				end
				local text = string.format(
					"Plates: %d/5 | Torch: %s | Cup/Sick Man: %s\nRich Son: %s | Mob Boss: %s\nRelic: %s | Shanks: %s",
					pCount,
					prog.UsedTorch and "[OK]" or "[PENDING]",
					prog.UsedCup and "[OK]" or "[PENDING]",
					prog.TalkedSon and "[OK]" or "[PENDING]",
					prog.KilledMob and "[OK]" or "[PENDING]",
					prog.UsedRelic and "[OK]" or "[PENDING]",
					prog.KilledShanks and "[OK]" or "[PENDING]"
				)
				UpdatePara(SaberStatusPara, text)
			end
		end)
	end
end)

TabQuest:AddButton({
	Name = "Start Auto Saber",
	Callback = function()
		FullAutoSaber()
	end
})

TabQuest:AddButton({
	Name = "Stop Auto Saber",
	Callback = function()
		AutoSaberRunning = false
		Notify("Auto Saber", "Auto Saber stopped.", 3)
	end
})

-- ==================== TAB QUEST: SECRETS MASTER & COMBAT ====================
-- ==================== TAB QUEST: SECRET LEVELS (39 SECRETOS) & AWAKENED BOSSES ====================
TabQuest:AddSection("Niveles Secretos")

local PolarSecrets = getgenv().PolarSecrets
if not PolarSecrets and type(getgenv().PolarLoadScript) == "function" then
	pcall(function()
		local ok, res = getgenv().PolarLoadScript("polar_secret_levels.lua")
		if ok then PolarSecrets = res or getgenv().PolarSecrets end
	end)
end
if not PolarSecrets and readfile then
	for _, p in ipairs({"polar_secret_levels.lua", "polarhub_repo/polar_secret_levels.lua"}) do
		pcall(function()
			PolarSecrets = loadstring(readfile(p))()
		end)
		if PolarSecrets then break end
	end
end
if not PolarSecrets then
	pcall(function()
		local base = getgenv().PolarBaseURL or "https://raw.githubusercontent.com/polarzhub/polarhub/refs/heads/main/"
		local buster = getgenv().PolarCacheBuster or ("?t=" .. tostring(os.time()))
		PolarSecrets = loadstring(game:HttpGet(base .. "polar_secret_levels.lua" .. buster))()
	end)
end

local SecretsProgressPara = TabQuest:AddParagraph({
	Title = "Progreso de Secretos",
	Text = "Cargando datos..."
})

local BossRadarPara = TabQuest:AddParagraph({
	Title = "Radar de Jefes",
	Text = "Consultando radar..."
})

-- Hilo de actualizacion en tiempo real de UI
task.spawn(function()
	while true do
		task.wait(3)
		pcall(function()
			if PolarSecrets and PolarSecrets.GetSummary then
				local s = PolarSecrets.GetSummary()
				local progressText = string.format("Completados: %d/%d (%.1f%%)\nCap Actual: Lv. %d/3000\nPendientes: +%d niveles",
					s.Completed, s.Total, (s.Completed / math.max(1, s.Total)) * 100, s.LevelCap, s.Pending * 5)
				UpdatePara(SecretsProgressPara, progressText)
			end

			if PolarSecrets and PolarSecrets.Radar then
				local r = PolarSecrets.Radar
				local mins = math.floor((r.TimeLeft or 0) / 60)
				local secs = (r.TimeLeft or 0) % 60
				local radarText = string.format("Jefe: %s | Isla: %s\nEstado: %s | Tiempo: %02d:%02d\nAuto-Hunt: %s",
					tostring(r.NextBoss or "En reposo"),
					tostring(r.NextIsland or "Ninguna"),
					tostring(r.State or "Dormant"),
					mins, secs,
					r.AutoHuntEnabled and "Activo" or "Inactivo")
				UpdatePara(BossRadarPara, radarText)
			end
		end)
	end
end)

TabQuest:AddToggle({
	Name = "Auto Cazar Jefes",
	Default = false,
	Callback = function(val)
		if PolarSecrets and PolarSecrets.Radar then
			PolarSecrets.Radar.AutoHuntEnabled = val
			if val then
				Notify("Auto-Hunt", "Caza de jefes activada.", 4)
				task.spawn(function()
					PolarSecrets.HuntCurrentAwakenedBoss()
				end)
			else
				Notify("Auto-Hunt", "Caza de jefes desactivada.", 3)
			end
		end
	end
})

TabQuest:AddButton({
	Name = "Iniciar Speedrun (39 Misiones)",
	Callback = function()
		if PolarSecrets and PolarSecrets.RunInstantSpeedrun then
			PolarSecrets.RunInstantSpeedrun()
		else
			Notify("Error", "Motor PolarSecrets no disponible.", 4)
		end
	end
})

TabQuest:AddButton({
	Name = "Detener Speedrun",
	Callback = function()
		if PolarSecrets and PolarSecrets.StopInstantSpeedrun then
			PolarSecrets.StopInstantSpeedrun()
		end
	end
})

TabQuest:AddButton({
	Name = "Cazar Jefe Actual",
	Callback = function()
		if PolarSecrets and PolarSecrets.HuntCurrentAwakenedBoss then
			PolarSecrets.HuntCurrentAwakenedBoss()
		end
	end
})

-- Selector individual con nombres limpios y compactos (39 Misiones de Sea 1)
local SecretOptions = {
	["Hasan (Desert)"] = "Sea1/Desert/Rescue Hasan",
	["Cactus (Desert)"] = "Sea1/Desert/Prickly Harvest",
	["Tableta (Desert)"] = "Sea1/Desert/Archaeologist's Tablet",
	["Iceberg (Snow)"] = "Sea1/Frozen Village/Breaking the Ice",
	["Muñeco Nieve (Snow)"] = "Sea1/Frozen Village/Snowman",
	["Defensa Helada (Snow)"] = "Sea1/Frozen Village/Frozen Defense",
	["Tirolesa (Jungle)"] = "Sea1/Jungle/Zipline Repair",
	["Mono Ladron (Jungle)"] = "Sea1/Jungle/The Thieving Monkey",
	["Arbol Banana (Jungle)"] = "Sea1/Jungle/Banana Tree",
	["Molino (Pirate)"] = "Sea1/Pirate Village/Windmill Maintenance",
	["Taberna (Pirate)"] = "Sea1/Pirate Village/Tavern Brawl",
	["Chef Cald (Pirate)"] = "Sea1/Pirate Village/Chef's Kiss",
	["Bandera (Marine)"] = "Sea1/Marine Fortress/Fortress Flagpole",
	["Planes (Marine)"] = "Sea1/Marine Fortress/Battle Plans",
	["Alarma (Marine)"] = "Sea1/Marine Fortress/Fortress Under Fire",
	["Don Megalo (Prison)"] = "Sea1/Prison/Don Megalo",
	["Fuga Alcatraz (Prison)"] = "Sea1/Prison/Escape from Alcatraz",
	["Palancas (Prison)"] = "Sea1/Prison/Lever Jailbreak",
	["Puerta Dev (Middle)"] = "Sea1/Middle Town/Early Access",
	["Vigia (Middle)"] = "Sea1/Middle Town/Lookout",
	["Mapa Tesoro (Middle)"] = "Sea1/Middle Town/X Marks The Spot",
	["Rey Aprendiz (Coliseum)"] = "Sea1/Colosseum/King's Apprentice",
	["Estatuas (Coliseum)"] = "Sea1/Colosseum/Legendary Creator Statues",
	["Punteria (Coliseum)"] = "Sea1/Colosseum/Crowd Favorite",
	["Slimes (Magma)"] = "Sea1/Magma Village/Evil Slimes",
	["Mineral (Magma)"] = "Sea1/Magma Village/Magma Ore Extraction",
	["Erupcion (Magma)"] = "Sea1/Magma Village/One Last Eruption",
	["Maestro Elect (Sky)"] = "Sea1/Sky/Electric Fighting Teacher",
	["Boveda (Sky)"] = "Sea1/Sky/Unexpected Guest",
	["Joyas Payaso (Sky)"] = "Sea1/Sky/The Clown's Jewels",
	["Campana Dorada (Sky2)"] = "Sea1/SkyArea2/Echoes Through the Clouds",
	["Templo Intel (Sky2)"] = "Sea1/SkyArea2/Temple Intel",
	["Altar Rayo (Sky2)"] = "Sea1/SkyArea2/The Tyrant Awakens",
	["Cofre Burbuja (Fishman)"] = "Sea1/Underwater City/Beyond the Bubble",
	["Puzzle Karate (Fishman)"] = "Sea1/Underwater City/Fishman Karate",
	["Perlas Almeja (Fishman)"] = "Sea1/Underwater City/Pearl of the Deep",
	["Tuberias (Fountain)"] = "Sea1/Fountain/Fountain Pipe Repair",
	["Alcantarillas (Fountain)"] = "Sea1/Fountain/Sewer Gangs",
	["Cables Cyborg (Fountain)"] = "Sea1/Fountain/Fountain Wire Repair"
}

local SecretDropdownKeys = {}
for k, _ in pairs(SecretOptions) do table.insert(SecretDropdownKeys, k) end
table.sort(SecretDropdownKeys)

local SelectedSecretKey = SecretDropdownKeys[1]
TabQuest:AddDropdown({
	Name = "Mision Individual",
	Options = SecretDropdownKeys,
	Default = SelectedSecretKey,
	Callback = function(val)
		SelectedSecretKey = val
	end
})

TabQuest:AddButton({
	Name = "Ejecutar Mision",
	Callback = function()
		local solverId = SecretOptions[SelectedSecretKey]
		if PolarSecrets and PolarSecrets.Solvers and solverId and PolarSecrets.Solvers[solverId] then
			Notify("Secreto", "Iniciando: " .. tostring(SelectedSecretKey), 3)
			task.spawn(function()
				local ok, err = pcall(PolarSecrets.Solvers[solverId])
				if ok then
					Notify("Exito", "Mision completada!", 4)
				else
					Notify("Error", "Fallo: " .. tostring(err), 4)
				end
			end)
		else
			Notify("Error", "Solucionador no encontrado.", 4)
		end
	end
})

-- Estilos de combate secretos y Maestro de los Secretos
TabQuest:AddSection("Secrets Master")

TabQuest:AddButton({
	Name = "Teleport a Secrets Master",
	Callback = function()
		Polar.Teleport:To(CFrame.new(-838.89, 31.77, 1603.10))
	end
})

TabQuest:AddButton({
	Name = "Auto Leer Historias",
	Callback = function()
		AutoRollAllStories()
	end
})

TabQuest:AddButton({
	Name = "Equipar Estilo Combat",
	Callback = function()
		if CommF then
			local r = CommF:InvokeServer("SetSecretStyle", "Combat")
			if r == 1 then
				Notify("Exito", "Estilo Combat equipado.", 4)
			elseif r == 2 then
				Notify("Info", "Estilo Combat ya equipado.", 4)
			else
				Notify("Bloqueado", "Completa secretos de Sea 1 primero.", 4)
			end
		end
	end
})

TabQuest:AddButton({
	Name = "Equipar Advanced Combat",
	Callback = function()
		if CommF then
			local r = CommF:InvokeServer("SetSecretStyle", "Advanced Combat")
			if r == 1 then
				Notify("Exito", "Advanced Combat desbloqueado y equipado!", 5)
			elseif r == 2 then
				Notify("Info", "Advanced Combat ya equipado.", 4)
			else
				Notify("Bloqueado", "Completa los 39 secretos primero.", 4)
			end
		end
	end
})

-- ==================== TAB QUEST: SECOND SEA PUZZLE ====================
TabQuest:AddSection("Second Sea Journey")
TabQuest:AddButton({
	Name = "Start Second Sea Journey",
	Callback = function()
		AutoSecondSea()
	end
})

TabQuest:AddButton({
	Name = "Stop Journey",
	Callback = function()
		AutoSecondSeaRunning = false
	end
})

-- ==================== TAB SHOP: SEA 1 EXCLUSIVES (NO DUPLICATES WITH CORE) ====================
if TabShop then
	TabShop:AddSection("Sea 1 Haki Check & Swords")

	TabShop:AddButton({
		Name = "Check Ken Haki",
		Callback = function()
			if CommF then
				local r = CommF:InvokeServer("KenTalk", "Status")
				Notify("Ken Haki Status", tostring(r or "No data"), 5)
			end
		end
	})

	TabShop:AddButton({
		Name = "Buy Cutlass - $1k",
		Callback = function()
			SafeBuy("BuyItem", "Cutlass", nil, "Sword Dealer of the West")
		end
	})

	TabShop:AddButton({
		Name = "Buy Dual-Headed Blade - $400k",
		Callback = function()
			SafeBuy("BuyItem", "Dual-Headed Blade", nil, "Master Sword Dealer")
		end
	})

	TabShop:AddSection("Sea 1 Extra Guns & Accessories")

	TabShop:AddButton({
		Name = "Buy Refined Slingshot - $30k",
		Callback = function()
			SafeBuy("BuyItem", "Refined Slingshot", nil, "Advanced Weapon Dealer")
		end
	})

	TabShop:AddButton({
		Name = "Buy Dual Flintlock - $65k",
		Callback = function()
			SafeBuy("BuyItem", "Dual Flintlock", nil, "Advanced Weapon Dealer")
		end
	})

	TabShop:AddButton({
		Name = "Buy Cannon - $100k",
		Callback = function()
			SafeBuy("BuyItem", "Cannon", nil, "Advanced Weapon Dealer")
		end
	})

	TabShop:AddButton({
		Name = "Buy Black Cape - $50k",
		Callback = function()
			SafeBuy("BuyItem", "Black Cape", nil, "Parlus")
		end
	})

	TabShop:AddButton({
		Name = "Buy Swordsman Hat - $150k",
		Callback = function()
			SafeBuy("BuyItem", "Swordsman Hat", nil, nil)
		end
	})

	TabShop:AddButton({
		Name = "Buy Tomoe Ring - $500k",
		Callback = function()
			SafeBuy("BuyItem", "Tomoe Ring", nil, "Yoshi")
		end
	})
end

-- ==================== TAB TELEPORT: PORTALES Y ZONAS CLAVE SEA 1 ====================
if Polar and Polar.TabTeleport then
	Polar.TabTeleport:AddSection("Sea 1 Portals & Secret Zones")
	local sea1Spots = {
		{ name = "Middle Town", cf = CFrame.new(-655.0, 15.0, 1550.0) },
		{ name = "Jungle", cf = CFrame.new(-1679.8, 48.7, 175.6) },
		{ name = "Marine Fortress", cf = CFrame.new(-4699.3, 15.0, 4227.6) },
		{ name = "Magma Village", cf = CFrame.new(-5308.9, 20.0, 8482.7) },
		{ name = "Underwater City (Portal)", cf = CFrame.new(61163.9, 15.0, 1819.8) },
		{ name = "Lower Skylands", cf = CFrame.new(-5406.3, 410.1, -694.0) },
		{ name = "Upper Sky (SkyArea2)", cf = CFrame.new(-7033.1, 5590.6, 1353.1) },
		{ name = "Sewers (Underground)", cf = CFrame.new(-196.8, -545.6, 106.8) },
		{ name = "DapperJack Arena", cf = CFrame.new(-627.5, -10988.0, 1630.5) },
	}
	for _, spot in ipairs(sea1Spots) do
		Polar.TabTeleport:AddButton({
			Name = spot.name,
			Callback = function()
				if Polar.Teleport and Polar.Teleport.To then
					Polar.Teleport:To(spot.cf)
				end
			end
		})
	end
end

-- Asegurar que todos los contenedores inicien en la parte superior (0, 0)
pcall(function()
 local rz = (gethui and gethui()) or game:GetService("CoreGui"):FindFirstChild("redz Library V5")
 if rz then
 for _, c in ipairs(rz:GetDescendants()) do
 if c:IsA("ScrollingFrame") and string.find(c.Name, "Container") then
 c.CanvasPosition = Vector2.new(0, 0)
 end
 end
 end
end)

print("[Polar Hub] [OK] Sea 1 cargado e inicializado al 100% con éxito.")
