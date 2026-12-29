-- Polar HUB | loadstring ready
-- Subir a GitHub como archivo raw y usar este comando en tu ejecutor:
-- loadstring(game:HttpGet("https://raw.githubusercontent.com/polarzhub/polarhub/refs/heads/main/main.lua"))()

-- Esperar a que el juego cargue completamente antes de inyectar
repeat task.wait() until game:IsLoaded()

getgenv()._PolarCoreSessionId = (getgenv()._PolarCoreSessionId or 0) + 1
local myCoreSession = getgenv()._PolarCoreSessionId

-- -- Limpiar cualquier instancia previa de la interfaz antes de cargar la librería para evitar ventanas duplicadas
pcall(function()
	local targets = {
		(gethui and gethui()),
		(get_hidden_gui and get_hidden_gui()),
		game:GetService("Players").LocalPlayer:FindFirstChild("PlayerGui"),
		(pcall(function() return game:GetService("CoreGui") end) and game:GetService("CoreGui"))
	}
	for _, container in ipairs(targets) do
		if container then
			for _, child in ipairs(container:GetChildren()) do
				if child.Name == "redz Library V5" or child.Name == "PolarHub_Onyx_UI" or child.Name == "Quantum_Onyx_UI" then
					pcall(function() child:Destroy() end)
				end
			end
		end
	end
end)

-- ==================== POLAR UI LIBRARY ====================
local function LoadPolarUILibrary()
	-- 1. Intentar cargar archivo local si existe en el entorno del ejecutor (salvo que loader.lua fuerce remoto)
	local localPaths = {"polar_ui_library.lua", "polarhub_repo/polar_ui_library.lua"}
	if not getgenv().PolarForceRemote then
		for _, path in ipairs(localPaths) do
			if readfile then
				local ok, content = pcall(readfile, path)
				if ok and content and #content > 100 then
					local fn, err = loadstring(content)
					if fn then
						local libOk, lib = pcall(fn)
						if libOk and lib and type(lib) == "table" and lib.MakeWindow then
							return lib
						end
					end
				end
			end
		end
	end

	-- 2. Cargar desde GitHub usando PolarBaseURL si ya fue resuelto, si no SHA mas reciente
	local remoteBase = getgenv().PolarBaseURL
	if type(remoteBase) == "string" and remoteBase ~= "" then
		local sb, libb = pcall(function()
			return loadstring(game:HttpGet(remoteBase .. "polar_ui_library.lua?t=" .. tostring(os.time())))()
		end)
		if sb and libb and type(libb) == "table" and libb.MakeWindow then
			return libb
		end
	end

	local function GetLatestCommitSHA()
		local s, res = pcall(function()
			return game:HttpGet("https://api.github.com/repos/polarzhub/polarhub/commits/main")
		end)
		if s and res then
			local data = nil
			pcall(function() data = game:GetService("HttpService"):JSONDecode(res) end)
			if data and data.sha then
				return data.sha
			end
		end
		return "refs/heads/main"
	end

	local sha = GetLatestCommitSHA()
	local s, lib = pcall(function()
		return loadstring(game:HttpGet("https://raw.githubusercontent.com/polarzhub/polarhub/" .. sha .. "/polar_ui_library.lua"))()
	end)
	if s and lib then return lib end

	-- Fallback directo a main branch con cache buster
	local s2, lib2 = pcall(function()
		return loadstring(game:HttpGet("https://raw.githubusercontent.com/polarzhub/polarhub/refs/heads/main/polar_ui_library.lua?t=" .. tostring(os.time())))()
	end)
	if s2 and lib2 then return lib2 end

	-- Fallback de seguridad a redzlibV5
	local s3, lib3 = pcall(function()
		return loadstring(game:HttpGet("https://raw.githubusercontent.com/polarzhub/polarhub/refs/heads/main/redzlibV5.lua?t=" .. tostring(os.time())))()
	end)
	if s3 and lib3 then return lib3 end

	error("Error crítico: No se pudo cargar polar_ui_library.lua")
end

local PolarUI = LoadPolarUILibrary()
getgenv().PolarUI = PolarUI

local Window = PolarUI:MakeWindow({
	Name = "POLAR HUB",
	SubTitle = '<font color="#00E5FF">Blox Fruits</font> • <font color="#C084FC">v.Powerhouse</font> • <font color="#FFD700">Official</font>',
	SaveFolder = "PolarHubConfig.json"
})
pcall(function()
	PolarUI:SetScale(650) -- Escala 1.15 calibrada
	PolarUI:SetTheme("Polar Ice")
end)

-- CREACIÓN INMEDIATA DE PESTAÑAS (Garantiza que la UI NUNCA quede en negro)
local TabHome = Window:MakeTab({ Title = "Home", Icon = "rbxassetid://130439434919073" })
local TabFarm = TabHome
local TabStats = Window:MakeTab({ Title = "Stats", Icon = "user" })
local TabStatus = Window:MakeTab({ Title = "Status", Icon = "activity" })
local TabShop = Window:MakeTab({ Title = "Shop", Icon = "shopping-cart" })
local TabQuest = Window:MakeTab({ Title = "Quest Farm", Icon = "map" })
local TabTeleport = Window:MakeTab({ Title = "Teleport", Icon = "globe" })
local TabCombat = Window:MakeTab({ Title = "Combat PvP", Icon = "crosshair" })
local TabServers = Window:MakeTab({ Title = "Server Hop", Icon = "server" })
local TabMisc = Window:MakeTab({ Title = "Misc", Icon = "settings" })

local Polar = getgenv().Polar or {}
getgenv().Polar = Polar
Polar.Window = Window
Polar.TabHome = TabHome
Polar.TabFarm = TabFarm
Polar.TabStats = TabStats
Polar.TabStatus = TabStatus
Polar.TabShop = TabShop
Polar.TabQuest = TabQuest
Polar.TabTeleport = TabTeleport
Polar.TabCombat = TabCombat
Polar.TabServers = TabServers
Polar.TabMisc = TabMisc

getgenv().PolarWindow = Window
getgenv().PolarTabFarm = TabFarm
getgenv().PolarTabStats = TabStats
getgenv().PolarTabStatus = TabStatus
getgenv().PolarTabShop = TabShop
getgenv().PolarTabQuest = TabQuest
getgenv().PolarTabTeleport = TabTeleport
getgenv().PolarTabCombat = TabCombat
getgenv().PolarTabServers = TabServers
getgenv().PolarTabMisc = TabMisc

-- ==================== POLAR INTEGRITY & DIAGNOSTICS ENGINE ====================
local function LoadPolarIntegrity()
	if Polar.Diagnostics and Polar.Diagnostics._IntegrityV2 then
		if PolarUI and Polar and Polar.Registry and type(Polar.Registry.HookUILibrary) == "function" then
			pcall(function() Polar.Registry:HookUILibrary(PolarUI) end)
		end
		return true
	end
	local integrityLoaded = false
	if type(getgenv().PolarLoadScript) == "function" then
		local ok = pcall(function()
			integrityLoaded = getgenv().PolarLoadScript("polar_integrity.lua") and true or false
		end)
		if ok and Polar.Diagnostics and Polar.Diagnostics._IntegrityV2 then
			integrityLoaded = true
		end
	end
	if not integrityLoaded then
		pcall(function()
			if isfile and isfile("polar_integrity.lua") then
				loadstring(readfile("polar_integrity.lua"))()
				integrityLoaded = true
			end
		end)
	end
	if not integrityLoaded then
		pcall(function()
			local base = getgenv().PolarBaseURL or "https://raw.githubusercontent.com/polarzhub/polarhub/refs/heads/main/"
			local buster = getgenv().PolarCacheBuster or ("?t=" .. tostring(os.time()))
			loadstring(game:HttpGet(base .. "polar_integrity.lua" .. buster))()
			integrityLoaded = true
		end)
	end
	if PolarUI and Polar and Polar.Registry and type(Polar.Registry.HookUILibrary) == "function" then
		pcall(function() Polar.Registry:HookUILibrary(PolarUI) end)
	end
	return integrityLoaded
end
LoadPolarIntegrity()

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
local TeleportService = game:GetService("TeleportService")
local VirtualUser = game:GetService("VirtualUser")
local TweenService = game:GetService("TweenService")
local CollectionService = game:GetService("CollectionService")
local LocalPlayer = Players.LocalPlayer

-- ==================== ANTI-AFK ====================
LocalPlayer.Idled:Connect(function()
 VirtualUser:CaptureController()
 VirtualUser:ClickButton2(Vector2.new())
end)


-- ==================== AUTO SCANNER DE REMOTOS DEL JUEGO (NIVEL ATERRADOR) ====================
-- Escanea los archivos internos del juego para detectar remotos de misiones,
-- NPCs activos, y nombres correctos de Quest Givers en tiempo real.
task.spawn(function()
 task.wait(3) -- Esperar a que el juego cargue
 
 -- SCANNER 1: Escanear workspace.NPCs para mapear TODOS los Quest Givers del mapa actual
 pcall(function()
 local NPCsFolder = workspace:FindFirstChild("NPCs")
 if NPCsFolder then
 if not getgenv().PolarNPCCache then getgenv().PolarNPCCache = {} end
 for _, npc in ipairs(NPCsFolder:GetChildren()) do
 local part = npc:FindFirstChild("HumanoidRootPart") or npc:FindFirstChild("Head")
 if part then
 getgenv().PolarNPCCache[npc.Name] = part.CFrame
 end
 end
 print("[Polar Hub] [SCAN] Scanner: " .. #NPCsFolder:GetChildren() .. "NPCs mapeados desde workspace.NPCs")
 end
 end)
 
 -- SCANNER 2: Escanear workspace.Enemies para registrar todos los tipos de enemigos
 pcall(function()
 local Enemies = workspace:FindFirstChild("Enemies")
 if Enemies then
 local enemyTypes = {}
 for _, npc in ipairs(Enemies:GetChildren()) do
 if not enemyTypes[npc.Name] then
 enemyTypes[npc.Name] = true
 end
 end
 local typeList = {}
 for name, _ in pairs(enemyTypes) do table.insert(typeList, name) end
 print("[Polar Hub] [SCAN] Scanner: Tipos de enemigos activos -> " .. table.concat(typeList, ", "))
 end
 end)
 
 -- SCANNER 3: Escanear CommF_ para verificar que el remoto de misiones existe
 pcall(function()
 local Remotes = game:GetService("ReplicatedStorage"):FindFirstChild("Remotes")
 if Remotes then
 local CommF = Remotes:FindFirstChild("CommF_")
 if CommF then
 print("[Polar Hub] [OK] Scanner: CommF_ detectado y operativo")
 else
 warn("[Polar Hub] [WARN] Scanner: CommF_ NO encontrado! Las misiones remotas no funcionarán.")
 end
 end
 end)
 
 -- SCANNER 4: Auto-detectar los quest strings correctos escaneando los datos del jugador
 pcall(function()
 local data = LocalPlayer:FindFirstChild("Data")
 if data then
 print("[Polar Hub] [DATA] Scanner: Nivel del jugador = " .. tostring(data:FindFirstChild("Level") and data.Level.Value or "?"))
 
 -- Escanear si hay una misión activa en el PlayerGui
 local pgui = LocalPlayer:FindFirstChild("PlayerGui")
 if pgui and pgui:FindFirstChild("Main") and pgui.Main:FindFirstChild("Quest") then
 if pgui.Main.Quest.Visible then
 local title = pgui.Main.Quest:FindFirstChild("Container") and pgui.Main.Quest.Container:FindFirstChild("QuestTitle") and pgui.Main.Quest.Container.QuestTitle:FindFirstChild("Title")
 if title and title.Text then
 print("[Polar Hub] [DATA] Scanner: Misión activa detectada -> " .. title.Text)
 end
 end
 end
 end
 end)
 
 -- SCANNER 5: Vigilar workspace.NPCs en tiempo real para actualizar la caché
 pcall(function()
 local NPCsFolder = workspace:FindFirstChild("NPCs")
 if NPCsFolder then
 NPCsFolder.ChildAdded:Connect(function(npc)
 task.wait(0.5)
 local part = npc:FindFirstChild("HumanoidRootPart") or npc:FindFirstChild("Head")
 if part then
 if not getgenv().PolarNPCCache then getgenv().PolarNPCCache = {} end
 getgenv().PolarNPCCache[npc.Name] = part.CFrame
 end
 end)
 print("[Polar Hub] [WATCH] Scanner: Vigilancia de NPCs en tiempo real ACTIVADA")
 end
 end)
end)

-- ==================== BLOX FRUITS REMOTES ====================
local Remotes = ReplicatedStorage:WaitForChild("Remotes", 5)
local CommF = Remotes and Remotes:WaitForChild("CommF_", 5)
local NetModule = ReplicatedStorage:WaitForChild("Modules", 5) and ReplicatedStorage.Modules:WaitForChild("Net", 5)
local Net = nil
pcall(function()
 if NetModule then
 Net = require(NetModule)
 end
end)
local RegisterHit = nil
local RegisterAttack = nil
pcall(function()
 	if Net then
		RegisterHit = Net:RemoteEvent("RegisterHit", true)
		RegisterAttack = Net:RemoteEvent("RegisterAttack")
	end
end)
if setidentity then pcall(setidentity, 8) end
if setthreadidentity then pcall(setthreadidentity, 8) end
local GlobalModule = nil
pcall(function()
	GlobalModule = require(ReplicatedStorage:WaitForChild("Global", 5))
end)
if setidentity then pcall(setidentity, 8) end
if setthreadidentity then pcall(setthreadidentity, 8) end
local SendHitsToServer = function(...)
 if GlobalModule and GlobalModule.SendHitsToServer then
 GlobalModule.SendHitsToServer(...)
 elseif RegisterHit and RegisterHit.FireServer then
 RegisterHit:FireServer(...)
 end
end
local enemiesFolder = workspace:FindFirstChild("Enemies")

-- Helper de seguridad para Humanoids (evita crash con barcos en workspace.Enemies)
local function GetValidHumanoid(model)
 if not model then return nil end
 local hum = model:FindFirstChildOfClass("Humanoid")
 if hum and hum:IsA("Humanoid") and hum.Health > 0 then
 return hum
 end
 return nil
end

-- ==================== CORE PLATFORM FRAMEWORK (POLAR ENGINE) ====================
local Polar = getgenv().Polar or {}
getgenv().Polar = Polar
Polar.Data = Polar.Data or {
 AllowedQuests = {},
 QuestInfo = {},
 QuestGiver = {},
 QuestToIsland = {},
 Bosses = {},
 NPCCache = {},
 SpawnCache = {},
 LastBossCheckedIndex = 1,
 CurrentState = "IDLE",
 ActiveQuestName = nil,
}

-- ==================== DISPATCHER COMPARTIDO DE NOTIFICACIONES Y EQUIPADO ====================
-- Polar.Notify(title, text, duration, opts):
--   opts.fallbackSetCore (bool): usa StarterGui:SetCore si PolarUI.Notify no existe
--   opts.alsoSetCore (bool): dispara SetCore ademas de PolarUI.Notify
--   opts.logPrefix (string): imprime en consola con ese prefijo
function Polar.Notify(title, text, duration, opts)
 opts = type(opts) == "table" and opts or {}
 local t = tostring(title or "Polar Hub")
 local msg = tostring(text or "")
 local dur = tonumber(duration) or 4
 local sentUI = false
 pcall(function()
  local ui = getgenv().PolarUI or PolarUI or (Polar and Polar.UI)
  if ui and type(ui.Notify) == "function" then
   ui:Notify({
    Title = t,
    Content = msg,
    Duration = dur,
   })
   sentUI = true
  end
 end)
 if opts.alsoSetCore or (opts.fallbackSetCore and not sentUI) then
  pcall(function()
   game:GetService("StarterGui"):SetCore("SendNotification", {
    Title = t,
    Text = msg,
    Duration = dur,
   })
  end)
 end
 if opts.logPrefix then
  print(string.format("%s [%s] %s", tostring(opts.logPrefix), t, msg))
 end
 return sentUI
end
getgenv().PolarNotify = Polar.Notify

-- Polar.EquipTool(spec, opts):
--   spec:
--     - string: ToolTip/WeaponType/Name (con opts.exactName = true solo Name)
--     - function(tool) -> bool: predicado personalizado
--     - Instance (Tool): usa ese tool directo
--     - table: { types = {...}, checkCombatChild = bool, allowAny = bool }
--   opts:
--     - forceTool (Tool): equipa esa instancia especifica
--     - exactName (bool): solo coincide tool.Name == spec
--     - matchWeaponTypeAttr (bool): tambien acepta tool:GetAttribute("WeaponType") == spec
--     - allowAny (bool): acepta cualquier Tool
--     - skipIfAnyEquipped (bool): si ya hay un Tool equipado, lo conserva y retorna
--     - unequipDifferent (bool): desequipa si el Tool actual no coincide
--     - exclude (table): mapa { [toolName] = true } de nombres a ignorar
--     - fallbacks (table): lista de ToolTip de respaldo en orden (ej. { "Melee", "Sword" })
--     - allowAnyFallback (bool): respaldo final a cualquier Tool del Backpack
--     - returnCurrentIfMissing (bool): devuelve el Tool equipado si no encuentra coincidencia
--     - waitSec (number): espera fija tras EquipTool
--     - waitTimeout (number): espera activa hasta tool.Parent == char
--     - isAliveFn (function): corta waitTimeout si retorna false
function Polar.EquipTool(spec, opts)
 opts = type(opts) == "table" and opts or {}
 local char = LocalPlayer.Character
 if not char then return nil end
 local hum = char:FindFirstChildOfClass("Humanoid")
 if not hum or hum.Health <= 0 then return nil end
 local backpack = LocalPlayer:FindFirstChild("Backpack")

 local function isExcluded(tool)
  return opts.exclude and opts.exclude[tool.Name] == true
 end

 local function matches(tool)
  if not tool or not tool:IsA("Tool") or isExcluded(tool) then return false end
  if opts.forceTool then return tool == opts.forceTool end
  if opts.allowAny then return true end
  local st = type(spec)
  if st == "function" then
   local ok, res = pcall(spec, tool)
   return ok and res == true
  elseif st == "userdata" or st == "Instance" then
   return tool == spec
  elseif st == "table" then
   if spec.allowAny then return true end
   if spec.checkCombatChild and tool:FindFirstChild("Combat") then return true end
   if spec.types then
    for _, tt in ipairs(spec.types) do
     if tool.ToolTip == tt or tool:GetAttribute("WeaponType") == tt then
      return true
     end
    end
   end
   return false
  elseif st == "string" then
   if opts.exactName then
    return tool.Name == spec
   end
   if spec == "Any" then return true end
   if spec == "Blox Fruit" then
    return tool.ToolTip == "Blox Fruit"
   end
   if tool.ToolTip == spec then return true end
   if opts.matchWeaponTypeAttr and (tool.Name == spec or tool:GetAttribute("WeaponType") == spec) then
    return true
   end
   return false
  end
  return false
 end

 local function doEquip(tool)
  if not tool then return nil end
  if tool.Parent ~= char then
   pcall(function() hum:EquipTool(tool) end)
   if opts.waitTimeout and opts.waitTimeout > 0 then
    local t0 = os.clock()
    while tool.Parent ~= char and (os.clock() - t0) < opts.waitTimeout do
     if opts.isAliveFn and not opts.isAliveFn() then break end
     task.wait(0.05)
    end
   elseif opts.waitSec and opts.waitSec > 0 then
    task.wait(opts.waitSec)
   end
  end
  return tool
 end

 local current = char:FindFirstChildOfClass("Tool")
 if opts.skipIfAnyEquipped and current then
  return current
 end

 if opts.forceTool and opts.forceTool:IsA("Tool") then
  return doEquip(opts.forceTool)
 end

 if current then
  if matches(current) then
   return current
  elseif opts.unequipDifferent then
   pcall(function() hum:UnequipTools() end)
  end
 end

 if backpack then
  for _, tool in ipairs(backpack:GetChildren()) do
   if matches(tool) then
    return doEquip(tool)
   end
  end
  if opts.fallbacks then
   for _, fbType in ipairs(opts.fallbacks) do
    for _, tool in ipairs(backpack:GetChildren()) do
     if tool:IsA("Tool") and not isExcluded(tool) and tool.ToolTip == fbType then
      return doEquip(tool)
     end
    end
   end
  end
  if opts.allowAnyFallback then
   for _, tool in ipairs(backpack:GetChildren()) do
    if tool:IsA("Tool") and not isExcluded(tool) then
     return doEquip(tool)
    end
   end
  end
 end

 if opts.returnCurrentIfMissing then
  return current
 end
 return nil
end
getgenv().PolarEquipTool = Polar.EquipTool

-- ==============================================================================
-- POLAR HUB DIAGNOSTICS & SELF-HEALING ARCHITECTURE (FALLBACK IF V2 NOT LOADED)
-- Real-time validation, Orphan Toggle Detection, Error Logger & Live Telemetry
-- ==============================================================================
if not (Polar.Diagnostics and Polar.Diagnostics._IntegrityV2) then
Polar.Diagnostics = Polar.Diagnostics or {}
Polar.Diagnostics.ErrorLog = Polar.Diagnostics.ErrorLog or {}
Polar.Diagnostics.MaxLogEntries = Polar.Diagnostics.MaxLogEntries or 50
Polar.Diagnostics.Status = "Operational"
Polar.Diagnostics.LastAuditResult = nil

function Polar.Diagnostics:LogError(source, err)
 local timestamp = os.date("%H:%M:%S")
 local entry = {
  time = timestamp,
  source = tostring(source),
  error = tostring(err),
  trace = (debug and debug.traceback and debug.traceback()) or "no trace available"
 }
 table.insert(self.ErrorLog, 1, entry)
 if #self.ErrorLog > self.MaxLogEntries then
  table.remove(self.ErrorLog)
 end
 warn(string.format("[Polar Hub Diagnostics] [%s] Error in [%s]: %s", timestamp, source, tostring(err)))
 Polar.Notify("Polar Integrity Alert", string.format("[%s]: %s", source, tostring(err):sub(1, 80)), 4)
end

function Polar.SafeCall(source, fn, ...)
 local args = {...}
 local ok, res = xpcall(function()
  return fn(table.unpack(args))
 end, function(err)
  Polar.Diagnostics:LogError(source, err)
  return err
 end)
 if ok then return res end
 return nil
end

function Polar.SafeSpawn(source, fn)
 return task.spawn(function()
  local ok, err = pcall(fn)
  if not ok then
   Polar.Diagnostics:LogError(source, err)
  end
 end)
end

-- ==============================================================================
-- POLAR UI CONTROL REGISTRY (GUI-TO-BACKEND INTEGRITY & ERROR DETECTOR)
-- ==============================================================================
Polar.Registry = Polar.Registry or {}
Polar.Registry.Controls = Polar.Registry.Controls or {}
Polar.Registry.Bindings = Polar.Registry.Bindings or {}
Polar.Registry.Orphans = Polar.Registry.Orphans or {}

function Polar.Registry:BindToggle(section, config, backendKey)
 local originalCallback = config.Callback
 local secName = (section and (section.Name or section.Title)) or "General"
 local controlKey = secName .. "/" .. (config.Name or "UnnamedToggle")
 
 local entry = {
  type = "Toggle",
  name = config.Name,
  section = secName,
  backendKey = backendKey,
  default = config.Default or false,
  lastValue = config.Default or false,
  errorCount = 0,
  connected = (backendKey ~= nil and backendKey ~= "")
 }
 
 self.Controls[controlKey] = entry
 if backendKey then
  self.Bindings[backendKey] = self.Bindings[backendKey] or {}
  table.insert(self.Bindings[backendKey], controlKey)
 else
  table.insert(self.Orphans, controlKey)
  warn(string.format("[Polar Registry] [DISCONNECTED] Toggle '%s' in section '%s' has NO backend binding!", config.Name, secName))
 end
 
 config.Callback = function(val)
  entry.lastValue = val
  local ok, err = pcall(function()
   if originalCallback then originalCallback(val) end
  end)
  if not ok then
   entry.errorCount = entry.errorCount + 1
   Polar.Diagnostics:LogError("Toggle:" .. controlKey, err)
  end
 end
 
 local toggleInstance = section:AddToggle(config)
 entry.instance = toggleInstance
 return toggleInstance
end

function Polar.Registry:BindSlider(section, config, backendKey)
 local originalCallback = config.Callback
 local secName = (section and (section.Name or section.Title)) or "General"
 local controlKey = secName .. "/" .. (config.Name or "UnnamedSlider")
 
 local entry = {
  type = "Slider",
  name = config.Name,
  section = secName,
  backendKey = backendKey,
  default = config.Default,
  lastValue = config.Default,
  errorCount = 0,
  connected = (backendKey ~= nil and backendKey ~= "")
 }
 
 self.Controls[controlKey] = entry
 if backendKey then
  self.Bindings[backendKey] = self.Bindings[backendKey] or {}
  table.insert(self.Bindings[backendKey], controlKey)
 else
  table.insert(self.Orphans, controlKey)
 end
 
 config.Callback = function(val)
  entry.lastValue = val
  local ok, err = pcall(function()
   if originalCallback then originalCallback(val) end
  end)
  if not ok then
   entry.errorCount = entry.errorCount + 1
   Polar.Diagnostics:LogError("Slider:" .. controlKey, err)
  end
 end
 
 local sliderInstance = section:AddSlider(config)
 entry.instance = sliderInstance
 return sliderInstance
end

function Polar.Registry:BindDropdown(section, config, backendKey)
 local originalCallback = config.Callback
 local secName = (section and (section.Name or section.Title)) or "General"
 local controlKey = secName .. "/" .. (config.Name or "UnnamedDropdown")
 
 local entry = {
  type = "Dropdown",
  name = config.Name,
  section = secName,
  backendKey = backendKey,
  default = config.Default,
  lastValue = config.Default,
  errorCount = 0,
  connected = (backendKey ~= nil and backendKey ~= "")
 }
 
 self.Controls[controlKey] = entry
 if backendKey then
  self.Bindings[backendKey] = self.Bindings[backendKey] or {}
  table.insert(self.Bindings[backendKey], controlKey)
 else
  table.insert(self.Orphans, controlKey)
 end
 
 config.Callback = function(val)
  entry.lastValue = val
  local ok, err = pcall(function()
   if originalCallback then originalCallback(val) end
  end)
  if not ok then
   entry.errorCount = entry.errorCount + 1
   Polar.Diagnostics:LogError("Dropdown:" .. controlKey, err)
  end
 end
 
 local dropdownInstance = section:AddDropdown(config)
 entry.instance = dropdownInstance
 return dropdownInstance
end

function Polar.Diagnostics:RunAudit()
 local audit = {
  timestamp = os.date("%X"),
  passed = 0,
  failed = 0,
  warnings = 0,
  checks = {}
 }
 
 local function check(category, name, cond, detail, isWarn)
  local status = cond and "PASSED" or (isWarn and "WARNING" or "FAILED")
  if cond then
   audit.passed = audit.passed + 1
  elseif isWarn then
   audit.warnings = audit.warnings + 1
  else
   audit.failed = audit.failed + 1
  end
  table.insert(audit.checks, {
   category = category,
   name = name,
   status = status,
   detail = detail
  })
 end
 
 -- 1. Remotes & Network
 check("Network", "CommF_ RemoteFunction", CommF ~= nil, CommF and "Found in ReplicatedStorage.Remotes" or "CommF_ not detected")
 check("Network", "Net Module", Net ~= nil, Net and "Net module loaded" or "Fallback to direct remotes", true)
 check("Network", "RegisterHit / RegisterAttack", (RegisterAttack ~= nil or GlobalModule ~= nil), "Combat remotes operational")
 
 -- 2. Combat Controllers & Silent Aim
 local ccOk = (CombatController ~= nil) or (GlobalModule ~= nil)
 check("Combat", "Combat Controllers", ccOk, "CombatController / GlobalModule ready")
 local aimHook = (getgenv().__PolarAimHooked == true)
 check("Combat", "Silent Aim Metamethod Hook", aimHook, aimHook and "Silent Aim hooked on __index" or "Not hooked", true)
 
 -- 3. PolarMastery Engine
 local pm = getgenv().PolarMastery
 local pmLoaded = (pm ~= nil and type(pm) == "table")
 check("Engine", "PolarMastery V6 Unified Engine", pmLoaded, pmLoaded and string.format("HoverHeight: %.1f | PosMethod: %s", pm.HoverHeight or 0, pm.PosMethod or "Above") or "PolarMastery not loaded")
 
 -- 4. Sea & Place Detection
 local pId = game.PlaceId
 local seaName = "Sea 1"
 if pId == 4442272183 then seaName = "Sea 2"
 elseif pId == 7449423635 or pId == 100117331123089 or pId == 100117331123088 then seaName = "Sea 3" end
 check("World", "Blox Fruits Sea Identification", true, string.format("PlaceId: %d (%s)", pId, seaName))
 
 -- 5. UI Controls Registry & Orphan Detection
 local totalControls = 0
 local orphanCount = 0
 for _, ctrl in pairs(Polar.Registry.Controls) do
  totalControls = totalControls + 1
  if not ctrl.connected then orphanCount = orphanCount + 1 end
 end
 check("Registry", "GUI Backend Bindings", orphanCount == 0, string.format("%d / %d controls verified (%d orphans)", totalControls - orphanCount, totalControls, orphanCount), orphanCount > 0)
 
 -- 6. Error Log Inspection
 local errCount = #self.ErrorLog
 check("Integrity", "Runtime Error Detector", errCount == 0, string.format("%d runtime errors captured", errCount), errCount > 0)
 
 self.LastAuditResult = audit
 return audit
end
end -- if not Polar.Diagnostics._IntegrityV2

-- Módulo de Jugador
Polar.Player = Polar.Player or {}

function Polar.Player:GetLevel()
 local data = LocalPlayer:FindFirstChild("Data")
 return data and data:FindFirstChild("Level") and data.Level.Value or 1
end

-- ==================== BOSS SYSTEM (SHARED CORE ENGINE) ====================
Polar.BossSystem = Polar.BossSystem or {}

local BossTracker = getgenv().PolarBossTracker or {}
getgenv().PolarBossTracker = BossTracker

function Polar.BossSystem.InitTracker()
 if not Polar.Data.Bosses then return end
 for _, b in ipairs(Polar.Data.Bosses) do
 if not BossTracker[b.name] then
 BossTracker[b.name] = {
 status = "UNKNOWN",
 aliveAt = nil,
 deadAt = nil
 }
 end
 end
end

function Polar.BossSystem.GetTracker()
 return BossTracker
end

function Polar.BossSystem.NormalizeBossName(str)
 if not str then return "" end
 local s = str:lower()
 s = s:gsub("^the%s+", ""):gsub("^el%s+", ""):gsub("^la%s+", "")
 s = s:gsub("%s+respawn%s+marker$", ""):gsub("%s+marker$", "")
 s = s:gsub("rey%s+gorila", "gorillaking"):gsub("gorila", "gorilla")
 s = s:gsub("sierra", "saw")
 s = s:gsub("barbagris", "greybeard"):gsub("barba%s+gris", "greybeard"):gsub("barbablanca", "greybeard"):gsub("whitebeard", "greybeard")
 s = s:gsub("experto%s+en%s+sables?", "saberexpert"):gsub("shanks", "saberexpert")
 s = s:gsub("almirante%s+de%s+hielo", "iceadmiral"):gsub("almirante%s+helado", "iceadmiral")
 s = s:gsub("almirante%s+de%s+magma", "magmaadmiral"):gsub("general%s+de%s+magma", "magmaadmiral"):gsub("magmageneral", "magmaadmiral")
 s = s:gsub("chef", "bobby")
 s = s:gsub("skywarlord", "wysper"):gsub("senor%s+celestial", "wysper")
 s = s:gsub("lightninggod", "thundergod"):gsub("dios%s+del%s+rayo", "thundergod"):gsub("dios%s+del%s+trueno", "thundergod")
 s = s:gsub("senor%s+pez", "fishmanlord"):gsub("hombre%s+pez", "fishmanlord")
 s = s:gsub("jefe%s+de%s+la%s+mafia", "mobleader"):gsub("lider%s+de%s+la%s+mafia", "mobleader"):gsub("mobboss", "mobleader")
 s = s:gsub("jefe%s+alcaide", "chiefwarden"):gsub("alcaide", "warden")
 s = s:gsub("ciborg", "cyborg")
 s = s:gsub("[%s%p%c]", "")
 return s
end

function Polar.BossSystem.FindBossData(bossName)
 if not bossName then return nil end
 local targetNorm = Polar.BossSystem.NormalizeBossName(bossName)
 for _, b in ipairs(Polar.Data.Bosses) do
 if Polar.BossSystem.NormalizeBossName(b.name) == targetNorm then
 return b
 end
 end
 return nil
end

function Polar.BossSystem.GetOfficialBossMarker(bossName)
	local origin = workspace:FindFirstChild("_WorldOrigin")
	if not origin then return nil end
	local targetNorm = Polar.BossSystem.NormalizeBossName(bossName)
	if #targetNorm == 0 then return nil end

	local containers = { origin, origin:FindFirstChild("EnemySpawns") }
	for _, cont in ipairs(containers) do
		if cont then
			for _, child in ipairs(cont:GetChildren()) do
				if child.Name:find("Marker") or child:FindFirstChild("RespawnTimer") then
					local cNorm = Polar.BossSystem.NormalizeBossName(child.Name)
					local timerGui = child:FindFirstChild("RespawnTimer")
					local timerLabel = timerGui and (timerGui:FindFirstChild("Timer", true) or timerGui:FindFirstChildWhichIsA("TextLabel", true))
					local nameLabel = timerGui and timerGui:FindFirstChild("Name", true)
					local internalName = nameLabel and nameLabel.Text:gsub("<[^>]->", "") or child.Name:gsub(" Respawn Marker", "")
					local internalNorm = Polar.BossSystem.NormalizeBossName(internalName)
					if cNorm == targetNorm or internalNorm == targetNorm or cNorm:find(targetNorm, 1, true) or targetNorm:find(cNorm, 1, true) then
						local rawTimer = timerLabel and timerLabel.Text or nil
						local cleanTimer = rawTimer and rawTimer:gsub("<[^>]->", "") or "[00:00]"
						return {
							part = child,
							name = internalName ~= "" and internalName or child.Name:gsub(" Respawn Marker", ""),
							timerText = cleanTimer,
							position = child.Position
						}
					end
				end
			end
		end
	end
	return nil
end

function Polar.BossSystem.GetAllActiveMarkers()
	local origin = workspace:FindFirstChild("_WorldOrigin")
	if not origin then return {} end
	local list = {}
	local containers = { origin, origin:FindFirstChild("EnemySpawns") }
	for _, cont in ipairs(containers) do
		if cont then
			for _, child in ipairs(cont:GetChildren()) do
				if child.Name:find("Marker") or child:FindFirstChild("RespawnTimer") then
					local timerGui = child:FindFirstChild("RespawnTimer")
					local timerLabel = timerGui and (timerGui:FindFirstChild("Timer", true) or timerGui:FindFirstChildWhichIsA("TextLabel", true))
					local nameLabel = timerGui and timerGui:FindFirstChild("Name", true)
					local internalName = nameLabel and nameLabel.Text:gsub("<[^>]->", "") or child.Name:gsub(" Respawn Marker", "")
					local rawTimer = timerLabel and timerLabel.Text or nil
					local cleanTimer = rawTimer and rawTimer:gsub("<[^>]->", "") or "[00:00]"
					table.insert(list, {
						name = internalName,
						timer = cleanTimer,
						part = child
					})
				end
			end
		end
	end
	return list
end

function Polar.BossSystem.FindLiveBoss(bossName)
	local Norm = Polar.BossSystem.NormalizeBossName
	local targetNorm = Norm(bossName)
	if #targetNorm == 0 then return nil end

	local enemies = workspace:FindFirstChild("Enemies")
	local chars = workspace:FindFirstChild("Characters")
	local pool = {}
	if enemies then
		for _, e in ipairs(enemies:GetChildren()) do table.insert(pool, e) end
	end
	if chars then
		for _, e in ipairs(chars:GetChildren()) do table.insert(pool, e) end
	end

	for _, e in ipairs(pool) do
		local hum = e:FindFirstChildOfClass("Humanoid")
		if hum and hum.Health > 0 then
			local eNorm = Norm(e.Name)
			local eName = e.Name:lower()

			-- Aliases específicos de Sea 1
			if targetNorm == "gorillaking" and ((eName:find("gorilla") and eName:find("king")) or eName == "the gorilla king") then
				return e
			elseif targetNorm == "bobby" and (eName:find("bobby") or eName:find("chef")) then
				return e
			elseif targetNorm == "saberexpert" and (eName:find("saber") or eName:find("shanks")) then
				return e
			elseif targetNorm == "saw" and (eName == "the saw" or eName:find("saw")) then
				return e
			elseif targetNorm == "greybeard" and (eName:find("greybeard") or eName:find("whitebeard")) then
				return e
			elseif targetNorm == "iceadmiral" and (eName:find("ice") and eName:find("admiral")) then
				return e
			elseif targetNorm == "magmaadmiral" and (eName:find("magma") and (eName:find("admiral") or eName:find("general"))) then
				return e
			elseif targetNorm == "fishmanlord" and (eName:find("fishman") and eName:find("lord")) then
				return e
			elseif targetNorm == "wysper" and (eName:find("wysper") or (eName:find("sky") and eName:find("warlord"))) then
				return e
			elseif targetNorm == "thundergod" and ((eName:find("thunder") or eName:find("lightning")) and eName:find("god") and not eName:find("guard")) then
				return e
			elseif targetNorm == "warden" and ((eName == "warden" or eName:find("warden")) and not eName:find("chief")) then
				return e
			elseif targetNorm == "chiefwarden" and (eName:find("chief") and eName:find("warden")) then
				return e
			elseif targetNorm == "mobleader" and (eName:find("mob") and (eName:find("leader") or eName:find("boss"))) then
				return e
			-- Coincidencia general para Sea 1, Sea 2 y Sea 3
			elseif eNorm == targetNorm or eNorm:find(targetNorm, 1, true) or targetNorm:find(eNorm, 1, true) or eName:find(bossName:lower(), 1, true) then
				return e
			end
		end
	end
	return nil
end

function Polar.BossSystem.GetBossStatusInfo(bossName)
	local BS = Polar.BossSystem
	local bData = BS.FindBossData(bossName)
	if not bData then
		return {
			status = "UNKNOWN",
			name = tostring(bossName),
			island = "Desconocida",
			remainingSeconds = 0,
			timerText = "00:00",
			hpPercent = 0
		}
	end
	local trk = BossTracker[bData.name] or {}

	-- 1. Verificar si está vivo en el mapa
	local liveBoss = BS.FindLiveBoss(bData.name)
	if liveBoss then
		trk.status = "ALIVE"
		trk.aliveAt = os.time()
		local hum = liveBoss:FindFirstChildOfClass("Humanoid")
		local hp = hum and math.floor(hum.Health) or 0
		local maxHp = hum and math.floor(hum.MaxHealth) or 1
		local pct = math.floor((hp / math.max(1, maxHp)) * 100)
		return {
			status = "ALIVE",
			name = bData.name,
			island = bData.island,
			remainingSeconds = 0,
			timerText = "00:00",
			hpPercent = pct,
			model = liveBoss
		}
	end

	-- 2. Verificar marker oficial en _WorldOrigin
	local marker = BS.GetOfficialBossMarker(bData.name)
	if marker then
		trk.status = "DEAD"
		local remainSec = 0
		if marker.timerText then
			local clean = marker.timerText:gsub("[%[%]]", "")
			local m, s = clean:match("(%d+):(%d+)")
			if m and s then
				remainSec = (tonumber(m) or 0) * 60 + (tonumber(s) or 0)
			end
		end
		return {
			status = "DEAD",
			name = bData.name,
			island = bData.island,
			remainingSeconds = remainSec,
			timerText = marker.timerText or "00:00",
			hpPercent = 0
		}
	end

	-- 3. Verificar tiempo transcurrido desde la muerte registrada
	if trk.deadAt then
		trk.status = "DEAD"
		local elapsed = os.time() - trk.deadAt
		local remaining = math.max(0, (bData.cd or 300) - elapsed)
		local remainM = math.floor(remaining / 60)
		local remainS = remaining % 60
		if remaining > 0 then
			return {
				status = "DEAD",
				name = bData.name,
				island = bData.island,
				remainingSeconds = remaining,
				timerText = string.format("%02d:%02d", remainM, remainS),
				hpPercent = 0
			}
		end
	end

	-- 4. Listo para aparecer / No detectado vivo
	return {
		status = "READY",
		name = bData.name,
		island = bData.island,
		remainingSeconds = 0,
		timerText = "00:00",
		hpPercent = 0
	}
end

function Polar.BossSystem.GetBossStatusCard(bossName)
	local BS = Polar.BossSystem
	local info = BS.GetBossStatusInfo(bossName)
	if not info then return "Boss no encontrado" end
	if info.status == "ALIVE" then
		return string.format("Nombre: %s\nIsla: %s\nEstado: Vivo\nVida: %d%%", info.name, info.island, info.hpPercent or 100)
	elseif info.status == "DEAD" then
		if info.remainingSeconds and info.remainingSeconds > 0 then
			local m = math.floor(info.remainingSeconds / 60)
			local s = info.remainingSeconds % 60
			return string.format("Nombre: %s\nIsla: %s\nEstado: Muerto\nFaltan: %02d:%02d", info.name, info.island, m, s)
		else
			return string.format("Nombre: %s\nIsla: %s\nEstado: Muerto\nFaltan: %s", info.name, info.island, tostring(info.timerText or "00:00"))
		end
	else
		return string.format("Nombre: %s\nIsla: %s\nEstado: Listo para aparecer\nFaltan: 0s", info.name, info.island)
	end
end

function Polar.BossSystem.SetupReactiveListeners()
 local Norm = Polar.BossSystem.NormalizeBossName
 local originFolder = workspace:FindFirstChild("_WorldOrigin")
 if originFolder then
 originFolder.ChildAdded:Connect(function(child)
 if child.Name:find("Marker") or child:FindFirstChild("RespawnTimer") then
 local name = child.Name:gsub(" Respawn Marker", "")
 for _, b in ipairs(Polar.Data.Bosses) do
 if Norm(b.name) == Norm(name) then
 BossTracker[b.name] = BossTracker[b.name] or {}; BossTracker[b.name].status = "DEAD"
 BossTracker[b.name].deadAt = os.time()
 break
 end
 end
 end
 end)
 originFolder.ChildRemoved:Connect(function(child)
 if child.Name:find("Marker") or child:FindFirstChild("RespawnTimer") then
 local name = child.Name:gsub(" Respawn Marker", "")
 for _, b in ipairs(Polar.Data.Bosses) do
 if Norm(b.name) == Norm(name) then
 BossTracker[b.name] = BossTracker[b.name] or {}; BossTracker[b.name].status = "ALIVE"
 BossTracker[b.name].aliveAt = os.time()
 break
 end
 end
 end
 end)
 end
 local enemiesFolder = workspace:FindFirstChild("Enemies") or workspace:FindFirstChild("Characters")
 if enemiesFolder then
 enemiesFolder.ChildAdded:Connect(function(child)
 local cName = child.Name:lower()
 for _, b in ipairs(Polar.Data.Bosses) do
 local normB = Norm(b.name)
 if (normB == "gorillaking" and cName:find("gorilla") and cName:find("king")) or
 (normB == "bobby" and (cName:find("bobby") or cName:find("chef"))) or
 (normB == "saberexpert" and (cName:find("saber") or cName:find("shanks"))) or
 (cName:find(b.name:lower())) then
 BossTracker[b.name] = BossTracker[b.name] or {}; BossTracker[b.name].status = "ALIVE"
 BossTracker[b.name].aliveAt = os.time()
 break
 end
 end
 end)
 enemiesFolder.ChildRemoved:Connect(function(child)
 local cName = child.Name:lower()
 for _, b in ipairs(Polar.Data.Bosses) do
 local normB = Norm(b.name)
 if (normB == "gorillaking" and cName:find("gorilla") and cName:find("king")) or
 (normB == "bobby" and (cName:find("bobby") or cName:find("chef"))) or
 (normB == "saberexpert" and (cName:find("saber") or cName:find("shanks"))) or
 (cName:find(b.name:lower())) then
 BossTracker[b.name] = BossTracker[b.name] or {}; BossTracker[b.name].status = "DEAD"
 BossTracker[b.name].deadAt = os.time()
 break
 end
 end
 end)
 end
end

-- Módulo de Teletransporte
Polar.Teleport = Polar.Teleport or {}
Polar.Teleport.IsTeleporting = false
Polar.Teleport.ActiveTween = nil
Polar.Teleport._moveToken = 0
Polar.Teleport.TweenSpeed = Polar.Teleport.TweenSpeed or getgenv().PolarTweenSpeed or 175
getgenv().PolarTweenSpeed = Polar.Teleport.TweenSpeed

local activeTween = nil

local function CancelActiveTween()
 Polar.Teleport._moveToken = (Polar.Teleport._moveToken or 0) + 1
 if activeTween then
  pcall(function()
   activeTween:Cancel()
  end)
  activeTween = nil
 end
 Polar.Teleport.ActiveTween = nil
end

function Polar.Teleport:Cancel()
 CancelActiveTween()
 self.IsTeleporting = false
end

local CORE_COLLIDABLE_PARTS = {
 HumanoidRootPart = true,
 Torso = true,
 UpperTorso = true,
 LowerTorso = true,
 Head = true
}

local function RestoreLimbCollision(char, savedMap)
 if not char or not savedMap then return end
 for part, origCollide in pairs(savedMap) do
  if part and part.Parent and part:IsA("BasePart") then
   pcall(function()
    part.CanCollide = CORE_COLLIDABLE_PARTS[part.Name] and true or origCollide
   end)
  end
 end
end

local function MoveDirectly(targetCFrame, opts)
 opts = type(opts) == "table" and opts or {}
 if typeof(targetCFrame) == "Vector3" then
  targetCFrame = CFrame.new(targetCFrame)
 end
 local char = LocalPlayer.Character
 local hrp = char and char:FindFirstChild("HumanoidRootPart")
 local hum = char and char:FindFirstChildOfClass("Humanoid")
 if not hrp or not hum or hum.Health <= 0 then return false end

 local snapDist = tonumber(opts.snapDist) or 15
 local dist = (hrp.Position - targetCFrame.Position).Magnitude

 -- Solo hacer TP instantaneo si ya estamos muy cerca (<= snapDist studs)
 if dist <= snapDist then
  CancelActiveTween()
  hrp.CFrame = targetCFrame
  hrp.AssemblyLinearVelocity = Vector3.zero
  hrp.AssemblyAngularVelocity = Vector3.zero
  return true
 end

 CancelActiveTween()
 local myToken = Polar.Teleport._moveToken
 Polar.Teleport.IsTeleporting = true

 local oldPlatformStand = hum.PlatformStand
 hum.PlatformStand = true

 local bp = hrp:FindFirstChild("Polar_MoveVelocity")
 if not bp then
  bp = Instance.new("BodyVelocity")
  bp.Name = "Polar_MoveVelocity"
  bp.Velocity = Vector3.zero
  bp.MaxForce = Vector3.new(1e9, 1e9, 1e9)
  bp.Parent = hrp
 else
  bp.Velocity = Vector3.zero
 end

 -- Cachear partes BasePart del personaje para evitar char:GetDescendants() por frame
 -- y restaurar CanCollide limpio al terminar (seguro ante CheckTeleportGlitchFix)
 local cachedParts = {}
 local savedCanCollide = {}
 local function TrackPart(inst)
  if inst and inst:IsA("BasePart") and savedCanCollide[inst] == nil then
   savedCanCollide[inst] = inst.CanCollide
   table.insert(cachedParts, inst)
  end
 end
 for _, v in ipairs(char:GetDescendants()) do
  TrackPart(v)
 end
 local descAddedConn = char.DescendantAdded:Connect(TrackPart)

 local nclConn = RunService.Stepped:Connect(function()
  if Polar.Teleport._moveToken ~= myToken or not char.Parent or hum.Health <= 0 then
   return
  end
  for _, part in ipairs(cachedParts) do
   if part.Parent then
    part.CanCollide = false
   end
  end
 end)

 local arrived = false
 local function GetConfiguredTweenSpeed()
  if opts.speed and tonumber(opts.speed) and tonumber(opts.speed) > 10 then
   return math.clamp(tonumber(opts.speed), 10, 350)
  end
  local raw = (Polar.Teleport and Polar.Teleport.TweenSpeed) or getgenv().PolarTweenSpeed or 175
  return math.clamp(tonumber(raw) or 175, 10, 250)
 end

 local function DoTween(cframeTarget)
  while Polar.Teleport._moveToken == myToken and hrp.Parent and hum.Parent and hum.Health > 0 do
   local tDist = (hrp.Position - cframeTarget.Position).Magnitude
   if tDist <= 5 then
    arrived = true
    return
   end

   local segSpeed = GetConfiguredTweenSpeed()
   local duration = math.max(0.05, tDist / segSpeed)
   local tInfo = TweenInfo.new(duration, Enum.EasingStyle.Linear)
   local tween = TweenService:Create(hrp, tInfo, {CFrame = cframeTarget})
   activeTween = tween
   Polar.Teleport.ActiveTween = tween

   local finished = false
   local speedChanged = false
   local completedConn = tween.Completed:Connect(function()
    finished = true
   end)
   tween:Play()

   while not finished do
    if Polar.Teleport._moveToken ~= myToken or not hrp.Parent or not hum.Parent or hum.Health <= 0 then
     pcall(function() tween:Cancel() end)
     if completedConn then pcall(function() completedConn:Disconnect() end) end
     if activeTween == tween then activeTween = nil end
     if Polar.Teleport.ActiveTween == tween then Polar.Teleport.ActiveTween = nil end
     return
    end
    local liveSpeed = GetConfiguredTweenSpeed()
    if math.abs(liveSpeed - segSpeed) >= 2 then
     speedChanged = true
     pcall(function() tween:Cancel() end)
     break
    end
    task.wait(0.05)
   end

   if completedConn then pcall(function() completedConn:Disconnect() end) end
   if activeTween == tween then activeTween = nil end
   if Polar.Teleport.ActiveTween == tween then Polar.Teleport.ActiveTween = nil end

   if not speedChanged then
    if (hrp.Position - cframeTarget.Position).Magnitude <= 15 then
     arrived = true
    end
    return
   end
  end
 end

 DoTween(targetCFrame)

 if Polar.Teleport._moveToken == myToken and hrp and hrp.Parent and hum and hum.Parent and hum.Health > 0 then
  if (hrp.Position - targetCFrame.Position).Magnitude <= 15 then
   hrp.CFrame = targetCFrame
   hrp.AssemblyLinearVelocity = Vector3.zero
   hrp.AssemblyAngularVelocity = Vector3.zero
   arrived = true
  end
 end

 if nclConn then pcall(function() nclConn:Disconnect() end) end
 if descAddedConn then pcall(function() descAddedConn:Disconnect() end) end
 RestoreLimbCollision(char, savedCanCollide)
 if bp and bp.Parent then bp:Destroy() end
 if hum and hum.Parent then hum.PlatformStand = oldPlatformStand end
 if Polar.Teleport._moveToken == myToken then
  Polar.Teleport.IsTeleporting = false
 end
 return arrived
end

local function FindCursedShipEntrance()
 local entryPos = Vector3.new(943, 121, 1269)
 local bestDoor = nil
 local bestDist = 999999
 
 for _, obj in ipairs(workspace:GetDescendants()) do
 if obj:IsA("TouchTransmitter") then
 local parent = obj.Parent
 if parent and parent:IsA("BasePart") then
 local dist = (parent.Position - entryPos).Magnitude
 if dist < 400 then
 local pName = string.lower(parent.Name)
 local isEntity = string.find(pName, "npc") or string.find(pName, "quest") or string.find(pName, "giver") or 
 string.find(pName, "enemy") or string.find(pName, "player") or string.find(pName, "character") or
 string.find(pName, "chest") or string.find(pName, "haki")
 if not isEntity and parent.Parent then
 local ppName = string.lower(parent.Parent.Name)
 isEntity = string.find(ppName, "npc") or string.find(ppName, "quest") or string.find(ppName, "giver") or 
 string.find(ppName, "enemy") or string.find(ppName, "player") or string.find(ppName, "character") or
 string.find(ppName, "chest") or string.find(ppName, "haki")
 end
 if not isEntity then
 local hasKeyword = string.find(pName, "ship") or string.find(pName, "cursed") or 
 string.find(pName, "entrance") or string.find(pName, "portal") or 
 string.find(pName, "door")
 if hasKeyword then
 return parent
 elseif dist < bestDist then
 bestDoor = parent
 bestDist = dist
 end
 end
 end
 end
 end
 end
 return bestDoor
end

local function FindCursedShipExit()
 local spawnPos = Vector3.new(920, 125, 32800)
 local bestDoor = nil
 local bestDist = 999999
 
 for _, obj in ipairs(workspace:GetDescendants()) do
 if obj:IsA("TouchTransmitter") then
 local parent = obj.Parent
 if parent and parent:IsA("BasePart") then
 local dist = (parent.Position - spawnPos).Magnitude
 if dist < 500 then
 local pName = string.lower(parent.Name)
 local isEntity = string.find(pName, "npc") or string.find(pName, "quest") or string.find(pName, "giver") or 
 string.find(pName, "enemy") or string.find(pName, "player") or string.find(pName, "character") or
 string.find(pName, "chest") or string.find(pName, "haki")
 if not isEntity and parent.Parent then
 local ppName = string.lower(parent.Parent.Name)
 isEntity = string.find(ppName, "npc") or string.find(ppName, "quest") or string.find(ppName, "giver") or 
 string.find(ppName, "enemy") or string.find(ppName, "player") or string.find(ppName, "character") or
 string.find(ppName, "chest") or string.find(ppName, "haki")
 end
 if not isEntity then
 local hasKeyword = string.find(pName, "exit") or string.find(pName, "leave") or 
 string.find(pName, "door") or string.find(pName, "ship") or 
 string.find(pName, "portal")
 if hasKeyword then
 return parent
 elseif dist < bestDist then
 bestDoor = parent
 bestDist = dist
 end
 end
 end
 end
 end
 end
 return bestDoor
end

local _sea3PortalLockCache = {}

local function IsSea3SubmergedPos(pos)
 return pos and pos.Y < -1000 and (Vector2.new(pos.X - 10533, pos.Z - 9940).Magnitude < 4500)
end

local function IsSea3BeautifulDomainPos(pos)
 if not pos then return false end
 if pos.Y < -50 or pos.Y > 250 then return false end
 local domainCenter = Vector3.new(5366.5, 71.1, -225.9)
 pcall(function()
  local origin = workspace:FindFirstChild("_WorldOrigin")
  local locs = origin and origin:FindFirstChild("Locations")
  local dom = locs and locs:FindFirstChild("Beautiful Pirate Domain")
  if dom and dom:IsA("BasePart") then domainCenter = dom.Position end
 end)
 return (pos - domainCenter).Magnitude <= 320
end

local function EnsureSubmergedMapLoaded()
 local ok = false
 pcall(function()
  local controllers = ReplicatedStorage:FindFirstChild("Controllers")
  local mapServices = controllers and controllers:FindFirstChild("MapServices")
  local mod = mapServices and mapServices:FindFirstChild("SubmergedIslandController")
  if mod then
   local ctrl = require(mod)
   if ctrl then
    if ctrl.IsMapInWorkspace and not ctrl:IsMapInWorkspace() then
     if ctrl.LockState then ctrl:LockState() end
     if ctrl.LoadMap then ctrl:LoadMap() end
     task.wait(0.35)
     if ctrl.UnlockState then ctrl:UnlockState() end
    end
    ok = true
   end
  end
 end)
 return ok
end

local function GetBoatCastleEntryCF(model)
 if not model then return nil end
 local hb = model:FindFirstChild("Hitbox")
 if hb and hb:IsA("BasePart") then return hb.CFrame end
 local piv = model:GetAttribute("Pivot")
 if typeof(piv) == "CFrame" then return piv end
 return nil
end

local function TrySea3BoatCastlePortal(hrp, targetPos)
 if not hrp or not targetPos or not Net then return false end
 local directDist = (hrp.Position - targetPos).Magnitude
 if directDist < 2200 then return false end

 local function IsPortalUnlocked(name)
  local unlocked = _sea3PortalLockCache[name]
  if unlocked == nil then
   local infoOk, info = pcall(function()
    return Net:RemoteFunction("BoatCastleTeleporters"):InvokeServer("GetInfo", name)
   end)
   if infoOk and type(info) == "table" and type(info.isUnlocked) == "boolean" then
    unlocked = info.isUnlocked
    _sea3PortalLockCache[name] = unlocked
   end
  end
  return unlocked == true
 end

 local tagged = {}
 pcall(function()
  tagged = CollectionService:GetTagged("BoatCastleTeleporter")
 end)

 local byName = {}
 for _, model in ipairs(tagged) do
  if model:IsA("Model") and model:GetAttribute("Pivot") then
   byName[model.Name] = byName[model.Name] or {}
   table.insert(byName[model.Name], model)
  end
 end

 local bestName, bestA, bestEntryCF, bestDestCF, bestSave = nil, nil, nil, nil, 800
 for name, list in pairs(byName) do
  if IsPortalUnlocked(name) then
   if #list >= 2 then
    for _, pA in ipairs(list) do
     local entryCF = GetBoatCastleEntryCF(pA)
     if entryCF then
      for _, pB in ipairs(list) do
       if pB ~= pA then
        local pivB = pB:GetAttribute("Pivot")
        if typeof(pivB) == "CFrame" then
         local portalCost = (hrp.Position - entryCF.Position).Magnitude + (pivB.Position - targetPos).Magnitude + 350
         local save = directDist - portalCost
         if save > bestSave then
          bestSave = save
          bestName = name
          bestA = pA
          bestEntryCF = entryCF
          bestDestCF = pivB
         end
        end
       end
      end
     end
    end
   elseif name == "MapTeleportC" and #list == 1 then
    local pA = list[1]
    local entryCF = GetBoatCastleEntryCF(pA)
    local castlePiv = CFrame.new(-5085, 319, -3156)
    local tikiPiv = CFrame.new(-16813.4, 61.6, 304.9)
    if entryCF then
     local destCF = ((entryCF.Position - tikiPiv.Position).Magnitude < 500) and castlePiv or tikiPiv
     local portalCost = (hrp.Position - entryCF.Position).Magnitude + (destCF.Position - targetPos).Magnitude + 350
     local save = directDist - portalCost
     if save > bestSave then
      bestSave = save
      bestName = name
      bestA = pA
      bestEntryCF = entryCF
      bestDestCF = destCF
     end
    end
   end
  end
 end

 -- Allow Castle <-> Tiki routing even when neither island is currently streamed in
 if not byName["MapTeleportC"] and IsPortalUnlocked("MapTeleportC") then
  local cEntry = CFrame.new(-5097.1, 318.5, -3178.4)
  local cPiv = CFrame.new(-5085, 319, -3156)
  local tEntry = CFrame.new(-16799.1, 84.3, 291.1)
  local tPiv = CFrame.new(-16813.4, 61.6, 304.9)

  local cCost = (hrp.Position - cEntry.Position).Magnitude + (tPiv.Position - targetPos).Magnitude + 350
  if (directDist - cCost) > bestSave then
   bestSave = directDist - cCost
   bestName = "MapTeleportC"
   bestA = nil
   bestEntryCF = cEntry
   bestDestCF = tPiv
  end

  local tCost = (hrp.Position - tEntry.Position).Magnitude + (cPiv.Position - targetPos).Magnitude + 350
  if (directDist - tCost) > bestSave then
   bestSave = directDist - tCost
   bestName = "MapTeleportC"
   bestA = nil
   bestEntryCF = tEntry
   bestDestCF = cPiv
  end
 end

 if bestEntryCF and bestDestCF then
  if (hrp.Position - bestEntryCF.Position).Magnitude > 16 then
   MoveDirectly(bestEntryCF)
  end
  local cChar = LocalPlayer.Character
  local cHrp = cChar and cChar:FindFirstChild("HumanoidRootPart")
  if cHrp and (cHrp.Position - bestEntryCF.Position).Magnitude <= 35 then
   if (not bestA or not bestA.Parent) and bestName then
    for _ = 1, 8 do
     local refreshed = {}
     pcall(function() refreshed = CollectionService:GetTagged("BoatCastleTeleporter") end)
     for _, model in ipairs(refreshed) do
      if model.Name == bestName then
       local mCF = GetBoatCastleEntryCF(model)
       if mCF and (mCF.Position - cHrp.Position).Magnitude <= 90 then
        bestA = model
        bestEntryCF = mCF
        break
       end
      end
     end
     if bestA then break end
     task.wait(0.15)
    end
   end

   if bestA then
    cHrp.CFrame = bestEntryCF
    cHrp.AssemblyLinearVelocity = Vector3.zero
    task.wait(0.15)
    local tpOk, tpRes = pcall(function()
     return Net:RemoteFunction("BoatCastleTeleporters"):InvokeServer("InitiateTeleport", bestA)
    end)
    if tpOk and tpRes then
     local destIsland = ((bestDestCF.Position - Vector3.new(-16813.4, 61.6, 304.9)).Magnitude < 500) and "TikiOutpost" or "Boat Castle"
     local wMin = (Polar.Travel and tonumber(Polar.Travel.PortalLoadWaitSec)) or 1.0
     local wMax = math.max(wMin, (Polar.Travel and tonumber(Polar.Travel.PortalMaxStreamWaitSec)) or 3.0)
     local tStart = os.clock()
     while true do
      cHrp.CFrame = bestDestCF
      cHrp.AssemblyLinearVelocity = Vector3.zero
      cHrp.AssemblyAngularVelocity = Vector3.zero
      task.wait(0.1)
      local elapsed = os.clock() - tStart
      local mapF = workspace:FindFirstChild("Map")
      local islandLoaded = (mapF and mapF:FindFirstChild(destIsland) ~= nil) or false
      if elapsed >= wMin and (islandLoaded or elapsed >= wMax) then
       break
      end
     end
     return (cHrp.Position - bestDestCF.Position).Magnitude <= 220
    end
   end
  end
 end
 return false
end

local function PickBestSubmarineDestination(targetPos)
 if not Net then return nil, math.huge end
 local pickName, bestCost = nil, math.huge
 local beli = 0
 pcall(function()
  local d = LocalPlayer:FindFirstChild("Data")
  local b = d and d:FindFirstChild("Beli")
  if b then beli = tonumber(b.Value) or 0 end
 end)
 pcall(function()
  local subRF = Net:RemoteFunction("SubmarineTransportation")
  local avail = subRF:InvokeServer("GetAvailableLocations")
  if type(avail) == "table" then
   for k, entry in pairs(avail) do
    local locName = type(entry) == "table" and (entry.Name or entry.Location or entry.Id) or (type(k) == "string" and k or tostring(entry))
    local price = type(entry) == "table" and (tonumber(entry.TransportationPrice) or 0) or 0
    local endLoc = type(entry) == "table" and entry.EndLocation or nil
    if locName and string.lower(locName) ~= "submerged island" and price <= beli then
     local endPos = nil
     if typeof(endLoc) == "CFrame" then
      endPos = endLoc.Position
     elseif typeof(endLoc) == "Vector3" then
      endPos = endLoc
     else
      local o = workspace:FindFirstChild("_WorldOrigin")
      local locs = o and o:FindFirstChild("Locations")
      local lp = locs and locs:FindFirstChild(locName)
      if lp and lp:IsA("BasePart") then endPos = lp.Position end
     end
     local d = endPos and (endPos - targetPos).Magnitude or 99999
     if d < bestCost then
      bestCost = d
      pickName = locName
     end
    end
   end
  end
 end)
 return pickName, bestCost
end

local function GetExactNpcCFrame(npcName, fallbackPos, requireSubmerged)
 local function checkContainer(folder)
  if not folder then return nil end
  local npc = folder:FindFirstChild(npcName)
  if npc then
   local ok, cf = pcall(function() return npc:GetPivot() end)
   if ok and typeof(cf) == "CFrame" then
    local sub = IsSea3SubmergedPos(cf.Position)
    if requireSubmerged == nil or sub == requireSubmerged then
     return cf
    end
   end
  end
  return nil
 end
 return checkContainer(workspace:FindFirstChild("NPCs"))
  or checkContainer(ReplicatedStorage:FindFirstChild("NPCs"))
  or CFrame.new(fallbackPos)
end

local function ExitSubmergedViaSubmarine(targetPos)
 if not Net then return false end
 local cChar = LocalPlayer.Character
 local cHrp = cChar and cChar:FindFirstChild("HumanoidRootPart")
 if not cHrp or not IsSea3SubmergedPos(cHrp.Position) then return false end

 local sw2CF = GetExactNpcCFrame("Submarine Worker2", Vector3.new(11427.92, -2156.36, 9726.24), true)
 if (cHrp.Position - sw2CF.Position).Magnitude > 14 then
  MoveDirectly(sw2CF * CFrame.new(0, 2, 3))
 end

 cChar = LocalPlayer.Character
 cHrp = cChar and cChar:FindFirstChild("HumanoidRootPart")
 if not cHrp then return false end
 if not IsSea3SubmergedPos(cHrp.Position) then return true end
 if (cHrp.Position - sw2CF.Position).Magnitude > 24 then return false end

 for _ = 1, 6 do
  local npcs = workspace:FindFirstChild("NPCs")
  local npc = npcs and npcs:FindFirstChild("Submarine Worker2")
  if npc then
   sw2CF = npc:GetPivot()
   break
  end
  task.wait(0.1)
 end

 cHrp.CFrame = sw2CF * CFrame.new(0, 2, 3)
 cHrp.AssemblyLinearVelocity = Vector3.zero
 task.wait(0.2)

 local left = false
 local pickName = PickBestSubmarineDestination(targetPos) or "Tiki Outpost"
 for attempt = 1, 2 do
  local okT, resT = pcall(function()
   return Net:RemoteFunction("SubmarineTransportation"):InvokeServer("InitiateTeleport", pickName)
  end)
  if okT and (type(resT) == "table" or resT == true) then
   left = true
   break
  end
  if attempt == 1 then
   cHrp.CFrame = sw2CF * CFrame.new(0, 2, 3)
   cHrp.AssemblyLinearVelocity = Vector3.zero
   task.wait(0.3)
  end
 end

 if not left then
  pcall(function()
   Net:RemoteFunction("SubmarineWorkerSpeak"):InvokeServer("LeaveAbnormally")
  end)
  pcall(function()
   Net:RemoteFunction("SubmarineTransportation"):InvokeServer("LeaveAbnormally")
  end)
 end
 for _ = 1, 12 do
  task.wait(0.25)
  local aChar = LocalPlayer.Character
  local aHrp = aChar and aChar:FindFirstChild("HumanoidRootPart")
  if aHrp and not IsSea3SubmergedPos(aHrp.Position) then
   aHrp.AssemblyLinearVelocity = Vector3.zero
   return true
  end
 end
 return false
end

local function EnterSubmergedViaTiki()
 EnsureSubmergedMapLoaded()
 local cChar = LocalPlayer.Character
 local cHrp = cChar and cChar:FindFirstChild("HumanoidRootPart")
 if not cHrp then return false end
 if IsSea3SubmergedPos(cHrp.Position) then return true end
 if not Net then return false end

 local killedTikiBoss = false
 if Polar.Travel and type(Polar.Travel.GetUnlockState) == "function" then
  killedTikiBoss = (Polar.Travel.GetUnlockState(false).killedTikiBoss == true)
 else
  local okAsk, resAsk = pcall(function()
   return Net:RemoteFunction("SubmarineWorkerSpeak"):InvokeServer("AskKilledTikiBoss")
  end)
  killedTikiBoss = (okAsk and resAsk == true)
 end
 if not killedTikiBoss then return false end

 local swCF = GetExactNpcCFrame("Submarine Worker", Vector3.new(-16269.40, 24.00, 1371.70), false)
 if (cHrp.Position - swCF.Position).Magnitude > 2200 then
  if Polar.Travel and type(Polar.Travel.RunSurfaceShortcuts) == "function" then
   Polar.Travel.RunSurfaceShortcuts(cHrp, swCF.Position, { allowSubmarine = false })
  else
   TrySea3BoatCastlePortal(cHrp, swCF.Position)
  end
  cChar = LocalPlayer.Character
  cHrp = cChar and cChar:FindFirstChild("HumanoidRootPart")
 end
 if cHrp and (cHrp.Position - swCF.Position).Magnitude > 14 then
  MoveDirectly(swCF * CFrame.new(0, 2, 3))
 end

 cChar = LocalPlayer.Character
 cHrp = cChar and cChar:FindFirstChild("HumanoidRootPart")
 if not cHrp then return false end
 if IsSea3SubmergedPos(cHrp.Position) then return true end
 if (cHrp.Position - swCF.Position).Magnitude > 24 then return false end

 -- Wait briefly after arrival so server position and NPC streaming sync before remote invoke
 for _ = 1, 8 do
  local npcs = workspace:FindFirstChild("NPCs")
  local npc = npcs and npcs:FindFirstChild("Submarine Worker")
  if npc then
   swCF = npc:GetPivot()
   break
  end
  task.wait(0.1)
 end

 cHrp.CFrame = swCF * CFrame.new(0, 2, 3)
 cHrp.AssemblyLinearVelocity = Vector3.zero
 task.wait(0.25)

 for attempt = 1, 3 do
  local okTravel, resTravel = pcall(function()
   return Net:RemoteFunction("SubmarineWorkerSpeak"):InvokeServer("TravelToSubmergedIsland")
  end)
  if okTravel and resTravel then
   for _ = 1, 12 do
    task.wait(0.25)
    local aChar = LocalPlayer.Character
    local aHrp = aChar and aChar:FindFirstChild("HumanoidRootPart")
    if aHrp and IsSea3SubmergedPos(aHrp.Position) then
     aHrp.AssemblyLinearVelocity = Vector3.zero
     return true
    end
   end
  end
  if attempt < 3 then
   cChar = LocalPlayer.Character
   cHrp = cChar and cChar:FindFirstChild("HumanoidRootPart")
   if cHrp and (cHrp.Position - swCF.Position).Magnitude <= 24 then
    cHrp.CFrame = swCF * CFrame.new(0, 2, 3)
    cHrp.AssemblyLinearVelocity = Vector3.zero
   end
   task.wait(0.35)
  end
 end
 return false
end

local function MoveViaSea3SurfaceShortcuts(hrp, targetPos, opts)
 if not hrp or not targetPos then return hrp end
 if Polar.Travel and type(Polar.Travel.RunSurfaceShortcuts) == "function" then
  return Polar.Travel.RunSurfaceShortcuts(hrp, targetPos, opts)
 end
 TrySea3BoatCastlePortal(hrp, targetPos)
 local cChar = LocalPlayer.Character
 return (cChar and cChar:FindFirstChild("HumanoidRootPart")) or hrp
end

-- ==================== GLOBAL SMART TRAVEL ROUTER (Polar.Travel) ====================
-- Unifies:
--   0. Home Point (CommF_:InvokeServer("TeleportToSpawn"), Level >= 30, fuera de combate/cooldown, Sea 1/2/3)
--   1. Boat Castle MapTeleportA <-> Turtle.MapTeleportB (Castle <-> Mansion/Turtle, requestEntrance, DefeatedIndraTrueForm)
--   2. Boat Castle MapTeleportB <-> Waterfall.MapTeleportA (Castle <-> Hydra/Waterfall, requestEntrance, DefeatedIndraTrueForm)
--   3. Boat Castle MapTeleportC <-> TikiOutpost.MapTeleportC (Castle <-> Tiki Outpost, BoatCastleTeleporters RF, isUnlocked)
--   4. Submarine Worker (Tiki <-> Submerged Island, AskKilledTikiBoss)
--   5. Submarine Worker2 (Submerged Island -> 15 Sea 3 islands, SubmarineTransportation RF)
-- Automatically chains Home + 1-hop / 2-hop portals and submarine rides via shortest-time Dijkstra.
Polar.Travel = Polar.Travel or {}
getgenv().PolarTravel = Polar.Travel

do
 local Travel = Polar.Travel
 Travel.Enabled = (Travel.Enabled ~= false)
 Travel.AllowHomeTeleport = (Travel.AllowHomeTeleport ~= false)
 Travel.MinSaveSeconds = Travel.MinSaveSeconds or 4.0
 Travel.HomeOverheadSec = 2.4
 Travel.PortalOverheadSec = 3.0
 Travel.PortalLoadWaitSec = Travel.PortalLoadWaitSec or 1.0
 Travel.PortalMaxStreamWaitSec = Travel.PortalMaxStreamWaitSec or 3.0
 Travel.SubDiveOverheadSec = 6.5
 Travel.SubExitOverheadSec = 3.5
 Travel.LastRoute = Travel.LastRoute or nil

 local CACHE_TTL = 120
 local SUB_CACHE_TTL = 60
 local _unlockCache = { checkedAt = 0, indra = false, tikiC = false, killedTikiBoss = false }
 local _subLocCache = { checkedAt = 0, list = nil }
 local _portalCooldown = {}
 local _lodPortalCache = {}
 local _lodPortalScannedAt = 0
 local _homeCooldownUntil = 0
 local _homeRetryAfter = 0

 -- Exact Update 31 Hitbox & Pivot coordinates verified live from Global.fakeIslandMap (PlaceVersion 479)
 local FALLBACK_NODES = {
  CastleHub = Vector3.new(-5084.72705078125, 318.50201416015625, -3155.85791015625),
  CastleA = Vector3.new(-5060.41162109375, 318.50201416015625, -3193.224853515625),
  CastleB = Vector3.new(-5027.0302734375, 318.50201416015625, -3206.70361328125),
  CastleCEntry = Vector3.new(-5097.1318359375, 318.50201416015625, -3178.3984375),
  CastleCPivot = Vector3.new(-5084.72705078125, 318.50201416015625, -3155.85791015625),
  HydraA = Vector3.new(5650.94775390625, 1017.2747802734376, -350.3791809082031),
  MansionB = Vector3.new(-12463.6025390625, 378.3270568847656, -7566.0830078125),
  TikiCEntry = Vector3.new(-16799.091796875, 84.32279968261719, 291.0728454589844),
  TikiCPivot = Vector3.new(-16813.439453125, 61.606449127197266, 304.87396240234375),
  SubWorkerSurface = Vector3.new(-16269.40, 24.00, 1371.70),
  SubWorkerUnderwater = Vector3.new(11427.92, -2156.36, 9726.24),
  SubmergedLanding = Vector3.new(10780.64, -2088.41, 9260.45),
 }

 -- Exact Sea 3 Home SpawnPoint names -> Map island folder & fallback coords
 local HOME_SPAWN_ISLAND_MAP = {
  SeaCastle = "Boat Castle",
  BigMansion = "Turtle",
  PineappleTown = "Turtle",
  Hydra1 = "Waterfall",
  Hydra2 = "Waterfall",
  Hydra3 = "Waterfall",
  Tiki = "TikiOutpost",
  GreatTree = "Great Tree",
  HauntedCastle = "Haunted Castle",
  Default = "Port",
  Peanut = "Peanut Island",
  IceCream = "Ice Cream Island",
  Loaf = "CakeLoaf",
  Chocolate = "ChocolateIsland",
  CandyCane = "CandyCane",
  SubmergedIsland = "Submerged Island",
 }

 local HOME_SPAWN_FALLBACKS = {
  SeaCastle = Vector3.new(-5000, 318, -3011),
  BigMansion = Vector3.new(-12551, 341, -7471),
  PineappleTown = Vector3.new(-11353, 333, -10370),
  Hydra1 = Vector3.new(5337, 1006, 264),
  Hydra2 = Vector3.new(3466, 56, 1829),
  Hydra3 = Vector3.new(4515, 55, -1545),
  Tiki = Vector3.new(-16229, 12, 446),
  GreatTree = Vector3.new(2163, 21, -6779),
  HauntedCastle = Vector3.new(-9555, 141, 5459),
  Default = Vector3.new(-331, 19, 5523),
  Peanut = Vector3.new(-2092, 36, -10298),
  IceCream = Vector3.new(-843, 64, -10942),
  Loaf = Vector3.new(-1970, 36, -11917),
  Chocolate = Vector3.new(99, 21, -12053),
  CandyCane = Vector3.new(-1026, 16, -14259),
  SubmergedIsland = Vector3.new(11310, -2136, 9709),
 }

 -- Live-verified 15 destinations returned by SubmarineTransportation:GetAvailableLocations (PlaceVersion 478)
 local DEFAULT_SUB_STOPS = {
  { name = "Tiki Outpost", price = 0, pos = Vector3.new(-16456.46, 530.25, 436.23) },
  { name = "Sea Castle", price = 10000, pos = Vector3.new(-5502.18, 323.67, -2863.46) },
  { name = "Haunted Castle", price = 10000, pos = Vector3.new(-9515.00, 149.19, 5534.05) },
  { name = "Turtle Center", price = 10000, pos = Vector3.new(-12007.98, 339.16, -9178.58) },
  { name = "Turtle Mansion", price = 10000, pos = Vector3.new(-12538.42, 339.39, -7817.07) },
  { name = "Turtle Mountain", price = 10000, pos = Vector3.new(-12856.61, 852.75, -10715.23) },
  { name = "Turtle Entrance", price = 10000, pos = Vector3.new(-10163.96, 340.29, -8320.77) },
  { name = "Port", price = 15000, pos = Vector3.new(-342.43, 23.83, 5547.35) },
  { name = "Hydra Town", price = 20000, pos = Vector3.new(5288.62, 1011.65, 392.43) },
  { name = "Hydra Arena", price = 20000, pos = Vector3.new(5020.95, 174.09, -2011.19) },
  { name = "Great Tree", price = 20000, pos = Vector3.new(4345.09, 575.05, -6159.00) },
  { name = "Cake Land", price = 20000, pos = Vector3.new(-2098.97, 76.39, -12128.36) },
  { name = "Ice Cream Land", price = 20000, pos = Vector3.new(-917.55, 63.36, -10858.70) },
  { name = "Peanut Land", price = 20000, pos = Vector3.new(-2037.80, 13.65, -9948.20) },
  { name = "Chocolate Land", price = 20000, pos = Vector3.new(379.14, 130.21, -12720.84) },
 }

 local function isSea3Active()
  if game.PlaceId == 7449423635 or game.PlaceId == 107567784013444 or game.PlaceId == 100117331123089 then
   return true
  end
  local map = workspace:FindFirstChild("Map")
  if map and (map:FindFirstChild("Boat Castle") or map:FindFirstChild("TikiOutpost") or map:FindFirstChild("Submerged Island")) then
   return true
  end
  local wsMap = workspace:GetAttribute("MAP")
  return wsMap == "Sea3"
 end

 local function getBeli()
  local d = LocalPlayer and LocalPlayer:FindFirstChild("Data")
  local b = d and d:FindFirstChild("Beli")
  return b and (tonumber(b.Value) or 0) or 0
 end

 local function getPlayerLevel()
  local d = LocalPlayer and LocalPlayer:FindFirstChild("Data")
  local lv = d and d:FindFirstChild("Level")
  return lv and (tonumber(lv.Value) or 0) or 0
 end

 local function getTweenSpeed()
  local raw = (Polar.Teleport and Polar.Teleport.TweenSpeed) or getgenv().PolarTweenSpeed or 175
  return math.clamp(tonumber(raw) or 175, 40, 350)
 end

 -- Indexa una sola vez los 6 portales desde NewIslandLOD (Global.fakeIslandMap)
 -- para tener Hitbox.CFrame.Position exacto incluso cuando la isla esta descargada en nil
 local function refreshLODPortalCache()
  local now = os.clock()
  if next(_lodPortalCache) ~= nil and (now - _lodPortalScannedAt) < 120 then
   return
  end
  _lodPortalScannedAt = now
  local globMod = ReplicatedStorage:FindFirstChild("Global")
  if not globMod or not globMod:IsA("ModuleScript") then return end
  local okG, glob = pcall(require, globMod)
  if not okG or type(glob) ~= "table" or type(glob.fakeIslandMap) ~= "table" then return end

  local function findHitboxPos(node)
   if type(node) ~= "table" then return nil end
   local r = node.Root
   if r and r.Name == "Hitbox" and r:IsA("BasePart") then
    return r.CFrame.Position
   end
   if type(node.Children) == "table" then
    for _, cn in pairs(node.Children) do
     local found = findHitboxPos(cn)
     if found then return found end
    end
   end
   return nil
  end

  local function walk(node, islName)
   if type(node) ~= "table" then return end
   local r = node.Root
   if r and (r.Name == "MapTeleportA" or r.Name == "MapTeleportB" or r.Name == "MapTeleportC") then
    local key = islName .. ":" .. r.Name
    local hbPos = findHitboxPos(node)
    local pivAttr = r:GetAttribute("Pivot")
    local pivPos = (typeof(pivAttr) == "CFrame") and pivAttr.Position or nil
    _lodPortalCache[key] = {
     model = r,
     hitbox = hbPos,
     pivot = pivPos,
    }
    return
   end
   if type(node.Children) == "table" then
    for _, cn in pairs(node.Children) do
     walk(cn, islName)
    end
   end
  end

  for fi, data in pairs(glob.fakeIslandMap) do
   if type(data) == "table" and type(data.Instances) == "table" then
    local islName = (typeof(fi) == "Instance") and fi.Name or tostring(fi)
    walk(data.Instances, islName)
   end
  end
 end

 local function getLivePortalPos(parentName, portalName, wantPivot, fallbackPos)
  local map = workspace:FindFirstChild("Map")
  local parent = map and map:FindFirstChild(parentName)
  local model = parent and parent:FindFirstChild(portalName)
  if model and model:IsA("Model") then
   if wantPivot then
    local piv = model:GetAttribute("Pivot")
    if typeof(piv) == "CFrame" then return piv.Position, model end
   end
   local hb = model:FindFirstChild("Hitbox")
   if hb and hb:IsA("BasePart") then return hb.CFrame.Position, model end
  end
  -- Fallback de alta precision: leer Hitbox/Pivot exactos del arbol de NewIslandLOD aunque la isla este descargada
  refreshLODPortalCache()
  local lod = _lodPortalCache[parentName .. ":" .. portalName]
  if lod then
   if wantPivot and lod.pivot then return lod.pivot, lod.model end
   if lod.hitbox then return lod.hitbox, lod.model end
  end
  return fallbackPos, nil
 end

 local function getLiveSubNpcPos(npcName, fallbackPos)
  local wsNpcs = workspace:FindFirstChild("NPCs")
  local n = wsNpcs and wsNpcs:FindFirstChild(npcName)
  if n then
   local ok, p = pcall(function() return n:GetPivot().Position end)
   if ok and typeof(p) == "Vector3" then return p, n end
  end
  local rsNpcs = ReplicatedStorage:FindFirstChild("NPCs")
  local rn = rsNpcs and rsNpcs:FindFirstChild(npcName)
  if rn then
   local ok, p = pcall(function() return rn:GetPivot().Position end)
   if ok and typeof(p) == "Vector3" then return p, nil end
  end
  return fallbackPos, nil
 end

 local function getLiveAnchors()
  local castleA, castleAModel = getLivePortalPos("Boat Castle", "MapTeleportA", false, FALLBACK_NODES.CastleA)
  local castleB, castleBModel = getLivePortalPos("Boat Castle", "MapTeleportB", false, FALLBACK_NODES.CastleB)
  local castleC, castleCModel = getLivePortalPos("Boat Castle", "MapTeleportC", false, FALLBACK_NODES.CastleCEntry)
  local castleCPiv = getLivePortalPos("Boat Castle", "MapTeleportC", true, FALLBACK_NODES.CastleCPivot)
  local hydraA, hydraAModel = getLivePortalPos("Waterfall", "MapTeleportA", false, FALLBACK_NODES.HydraA)
  local mansionB, mansionBModel = getLivePortalPos("Turtle", "MapTeleportB", false, FALLBACK_NODES.MansionB)
  local tikiC, tikiCModel = getLivePortalPos("TikiOutpost", "MapTeleportC", false, FALLBACK_NODES.TikiCEntry)
  local tikiCPiv = getLivePortalPos("TikiOutpost", "MapTeleportC", true, FALLBACK_NODES.TikiCPivot)
  local subSurf = getLiveSubNpcPos("Submarine Worker", FALLBACK_NODES.SubWorkerSurface)
  local subUnder = getLiveSubNpcPos("Submarine Worker2", FALLBACK_NODES.SubWorkerUnderwater)
  return {
   CastleA = castleA, CastleAModel = castleAModel,
   CastleB = castleB, CastleBModel = castleBModel,
   CastleC = castleC, CastleCModel = castleCModel, CastleCPiv = castleCPiv,
   HydraA = hydraA, HydraAModel = hydraAModel,
   MansionB = mansionB, MansionBModel = mansionBModel,
   TikiC = tikiC, TikiCModel = tikiCModel, TikiCPiv = tikiCPiv,
   SubWorkerSurface = subSurf,
   SubWorkerUnderwater = subUnder,
  }
 end

 -- Resuelve el Home Point actual del jugador (LocalPlayer.Data.SpawnPoint -> _WorldOrigin.PlayerSpawns)
 function Travel.GetHomePointInfo()
  local data = LocalPlayer and LocalPlayer:FindFirstChild("Data")
  local spVal = data and data:FindFirstChild("SpawnPoint")
  local spName = spVal and tostring(spVal.Value or "") or ""
  if spName == "" then return nil end

  local pos = nil
  local wo = workspace:FindFirstChild("_WorldOrigin")
  local pSpawns = wo and wo:FindFirstChild("PlayerSpawns")
  if pSpawns then
   local teamName = (LocalPlayer.Team and LocalPlayer.Team.Name) or "Pirates"
   local folders = { pSpawns:FindFirstChild(teamName) }
   for _, f in ipairs(pSpawns:GetChildren()) do
    if f ~= folders[1] then table.insert(folders, f) end
   end
   for _, folder in ipairs(folders) do
    if folder then
     local sp = folder:FindFirstChild(spName)
     if sp then
      if sp:IsA("BasePart") then
       pos = sp.Position
       break
      elseif sp:IsA("Model") then
       local okP, piv = pcall(sp.GetPivot, sp)
       if okP and typeof(piv) == "CFrame" then
        pos = piv.Position
        break
       end
      end
     end
    end
   end
  end

  if not pos and isSea3Active() then
   pos = HOME_SPAWN_FALLBACKS[spName]
  end

  if not pos then
   local char = LocalPlayer.Character
   local lastVal = data and data:FindFirstChild("LastSpawnPoint")
   if char and lastVal and tostring(lastVal.Value or "") == spName then
    local scf = char:GetAttribute("ServerSpawnCFrame")
    if typeof(scf) == "CFrame" then
     pos = scf.Position
    end
   end
  end

  if not pos then return nil end
  return {
   name = spName,
   pos = pos,
   islandName = HOME_SPAWN_ISLAND_MAP[spName],
   isSubmerged = IsSea3SubmergedPos(pos),
  }
 end

 -- Valida si el jugador puede usar el boton Home (TeleportToSpawn) en este preciso momento
 function Travel.CanUseHomeTeleport(opts)
  opts = type(opts) == "table" and opts or {}
  if Travel.AllowHomeTeleport == false or opts.allowHome == false then
   return false, "disabled", nil
  end
  if not CommF then return false, "no_remote", nil end
  if getPlayerLevel() < 30 then return false, "level_lt_30", nil end

  local okSrv, srvNow = pcall(function() return workspace:GetServerTimeNow() end)
  if okSrv and type(srvNow) == "number" and srvNow < (_homeCooldownUntil or 0) then
   return false, "server_cooldown", nil
  end
  if os.clock() < (_homeRetryAfter or 0) then
   return false, "retry_backoff", nil
  end

  -- Verificar estado del controlador oficial HomePoint (no interferir si ya esta en cooldown/teleporte)
  local homeBusy = false
  pcall(function()
   local ctrls = ReplicatedStorage:FindFirstChild("Controllers")
   local ui = ctrls and ctrls:FindFirstChild("UI")
   local hpMod = ui and ui:FindFirstChild("HomePoint")
   if hpMod and hpMod:IsA("ModuleScript") then
    local hp = require(hpMod)
    if type(hp) == "table" and hp._isTeleporting == true then
     homeBusy = true
    end
   end
  end)
  if homeBusy then return false, "home_busy", nil end

  local char = LocalPlayer.Character
  local hum = char and char:FindFirstChildOfClass("Humanoid")
  if not char or not hum or hum.Health <= 0 then return false, "dead", nil end
  if hum.Sit then return false, "seated", nil end
  if char:GetAttribute("InCombat") == true then return false, "in_combat", nil end
  local okTag, isTp = pcall(CollectionService.HasTag, CollectionService, LocalPlayer, "Teleporting")
  if okTag and isTp then return false, "teleporting", nil end

  -- Verificar indicador visual InCombat en PlayerGui
  local inCombatGui = false
  pcall(function()
   local pg = LocalPlayer:FindFirstChild("PlayerGui")
   local main = pg and pg:FindFirstChild("Main")
   local bh = main and main:FindFirstChild("BottomHUDList")
   local ic = bh and bh:FindFirstChild("InCombat")
   if ic and ic:IsA("GuiObject") and ic.Visible then
    inCombatGui = true
   end
  end)
  if inCombatGui then return false, "in_combat_gui", nil end

  local info = Travel.GetHomePointInfo()
  if not info or not info.pos then return false, "unknown_spawn", nil end
  return true, "ok", info
 end

 function Travel.IsSubmergedPos(pos)
  return IsSea3SubmergedPos(pos)
 end

 function Travel.GetUnlockState(forceRefresh)
  local now = os.clock()
  if not forceRefresh and _unlockCache.checkedAt > 0 and (now - _unlockCache.checkedAt) < CACHE_TTL then
   return _unlockCache
  end
  if not isSea3Active() then return _unlockCache end
  _unlockCache.checkedAt = now
  if not _unlockCache.indra and CommF then
   local okU, u = pcall(function() return CommF:InvokeServer("GetUnlockables") end)
   if okU and type(u) == "table" and u.DefeatedIndraTrueForm == true then
    _unlockCache.indra = true
   end
  end
  if not _unlockCache.tikiC and Net then
   local okC, info = pcall(function()
    return Net:RemoteFunction("BoatCastleTeleporters"):InvokeServer("GetInfo", "MapTeleportC")
   end)
   if okC and type(info) == "table" and info.isUnlocked == true then
    _unlockCache.tikiC = true
    _sea3PortalLockCache["MapTeleportC"] = true
   end
  end
  if not _unlockCache.killedTikiBoss and Net then
   local okK, k = pcall(function()
    return Net:RemoteFunction("SubmarineWorkerSpeak"):InvokeServer("AskKilledTikiBoss")
   end)
   if okK and k == true then
    _unlockCache.killedTikiBoss = true
   end
  end
  return _unlockCache
 end

 function Travel.GetSubmarineLocations(forceRefresh)
  local now = os.clock()
  if not forceRefresh and _subLocCache.list and (now - _subLocCache.checkedAt) < SUB_CACHE_TTL then
   return _subLocCache.list
  end
  local parsed = {}
  if Net and isSea3Active() then
   local ok, avail = pcall(function()
    return Net:RemoteFunction("SubmarineTransportation"):InvokeServer("GetAvailableLocations")
   end)
   if ok and type(avail) == "table" then
    for k, entry in pairs(avail) do
     local locName = type(entry) == "table" and (entry.Name or entry.Location or entry.Id) or (type(k) == "string" and k or tostring(entry))
     local price = type(entry) == "table" and (tonumber(entry.TransportationPrice) or 0) or 0
     local endLoc = type(entry) == "table" and entry.EndLocation or nil
     local endPos = nil
     if typeof(endLoc) == "CFrame" then
      endPos = endLoc.Position
     elseif typeof(endLoc) == "Vector3" then
      endPos = endLoc
     end
     if locName and endPos and string.lower(locName) ~= "submerged island" then
      table.insert(parsed, { name = locName, price = price, pos = endPos })
     end
    end
   end
  end
  if #parsed > 0 then
   _subLocCache.list = parsed
   _subLocCache.checkedAt = now
   return parsed
  end
  return DEFAULT_SUB_STOPS
 end

 function Travel.PlanRoute(fromPos, toPos, opts)
  opts = type(opts) == "table" and opts or {}
  if not fromPos or not toPos then
   return { mode = "direct", totalSec = 0, directSec = 0, savedSec = 0, totalBeli = 0, steps = {}, summary = "Directo" }
  end

  local speed = opts.speed or getTweenSpeed()
  local canHome, _, homeInfo = Travel.CanUseHomeTeleport(opts)

  -- En Sea 1 y Sea 2 tambien aprovechamos Home Point si ahorra suficiente tiempo
  if not isSea3Active() then
   local directSec = (fromPos - toPos).Magnitude / speed
   if canHome and homeInfo and homeInfo.pos and (fromPos - homeInfo.pos).Magnitude > 450 then
    local homeSec = Travel.HomeOverheadSec + ((homeInfo.pos - toPos).Magnitude / speed)
    local saved = directSec - homeSec
    if saved >= (opts.minSaveSec or Travel.MinSaveSeconds) then
     return {
      mode = "home",
      totalSec = homeSec,
      directSec = directSec,
      savedSec = saved,
      totalBeli = 0,
      steps = {
       {
        kind = "home_tp",
        fromPos = fromPos,
        toPos = homeInfo.pos,
        sec = Travel.HomeOverheadSec,
        beli = 0,
        meta = {
         spawnName = homeInfo.name,
         dest = homeInfo.pos,
         destName = homeInfo.islandName,
         label = "Home (" .. homeInfo.name .. ")",
        },
       },
      },
      summary = "Home (" .. homeInfo.name .. ")",
     }
    end
   end
   return { mode = "direct", totalSec = directSec, directSec = directSec, savedSec = 0, totalBeli = 0, steps = {}, summary = "Directo" }
  end

  local fromSub = IsSea3SubmergedPos(fromPos)
  local toSub = IsSea3SubmergedPos(toPos)
  local directSec = (not fromSub and not toSub) and ((fromPos - toPos).Magnitude / speed) or math.huge
  local allowSub = (opts.allowSubmarine ~= false)
  local maxBeli = opts.maxBeli or getBeli()
  local unlocks = Travel.GetUnlockState(false)
  local anchors = getLiveAnchors()
  local now = os.clock()

  local function portalReady(key)
   local exp = _portalCooldown[key]
   return not exp or now >= exp
  end

  -- Build compact graph nodes:
  -- 1 = START, 2 = END, 3 = CastleA, 4 = CastleB, 5 = CastleC, 6 = HydraA, 7 = MansionB,
  -- 8 = TikiC, 9 = SubSurf, 10 = SubUnder, [optional HOME], 11+ = Submarine surface landing stops
  local nodes = {
   { id = "START", pos = fromPos, sub = fromSub },
   { id = "END", pos = toPos, sub = toSub },
   { id = "CastleA", pos = anchors.CastleA, sub = false },
   { id = "CastleB", pos = anchors.CastleB, sub = false },
   { id = "CastleC", pos = anchors.CastleC, piv = anchors.CastleCPiv, sub = false },
   { id = "HydraA", pos = anchors.HydraA, sub = false },
   { id = "MansionB", pos = anchors.MansionB, sub = false },
   { id = "TikiC", pos = anchors.TikiC, piv = anchors.TikiCPiv, sub = false },
   { id = "SubSurf", pos = anchors.SubWorkerSurface, sub = false },
   { id = "SubUnder", pos = anchors.SubWorkerUnderwater, sub = true },
  }

  local homeNodeIdx = nil
  if canHome and homeInfo and homeInfo.pos and (fromPos - homeInfo.pos).Magnitude > 450 then
   table.insert(nodes, { id = "HOME:" .. homeInfo.name, pos = homeInfo.pos, sub = homeInfo.isSubmerged })
   homeNodeIdx = #nodes
  end

  local subStops = Travel.GetSubmarineLocations(false)
  local stopNodeIdx = {}
  for _, st in ipairs(subStops) do
   if st.price <= maxBeli then
    table.insert(nodes, { id = "SubStop:" .. st.name, pos = st.pos, sub = false, stop = st })
    stopNodeIdx[st.name] = #nodes
   end
  end

  local nCount = #nodes
  local adj = {}
  for i = 1, nCount do adj[i] = {} end
  local function addEdge(u, v, sec, beli, kind, meta)
   -- Pequeña penalizacion a Beli para priorizar portales gratuitos y Home frente a submarino de $20k cuando el tiempo es parecido
   table.insert(adj[u], { to = v, cost = sec + (beli * 0.00025), sec = sec, beli = beli, kind = kind, meta = meta })
  end

  -- Walk/tween edges only within same vertical domain (surface <-> surface, submerged <-> submerged)
  for i = 1, nCount do
   for j = i + 1, nCount do
    if nodes[i].sub == nodes[j].sub then
     local dSec = (nodes[i].pos - nodes[j].pos).Magnitude / speed
     addEdge(i, j, dSec, 0, "move")
     addEdge(j, i, dSec, 0, "move")
    end
   end
  end

  -- Free Home Point teleport edge (START -> HOME); puede encadenarse con Portales A/B/C y Submarino!
  if homeNodeIdx and homeInfo then
   addEdge(1, homeNodeIdx, Travel.HomeOverheadSec, 0, "home_tp", {
    spawnName = homeInfo.name,
    dest = homeInfo.pos,
    destName = homeInfo.islandName,
    label = "Home (" .. homeInfo.name .. ")",
   })
  end

  -- Free Castle portal edges verificados en PlayerScripts.AnimateEntrance (Update 31):
  --   * Boat Castle.MapTeleportA (CastleA) <-> Turtle.MapTeleportB (MansionB)
  --   * Boat Castle.MapTeleportB (CastleB) <-> Waterfall.MapTeleportA (HydraA)
  --   * Boat Castle.MapTeleportC (CastleC) <-> TikiOutpost.MapTeleportC (TikiC)
  local pCost = Travel.PortalOverheadSec
  if unlocks.indra and portalReady("CastleMansion") then
   addEdge(3, 7, pCost, 0, "portal_req", { name = "CastleMansion", dest = anchors.MansionB, srcName = "Boat Castle", destName = "Turtle", label = "Castle -> Mansion (Portal A->B)" })
   addEdge(7, 3, pCost, 0, "portal_req", { name = "CastleMansion", dest = anchors.CastleA, srcName = "Turtle", destName = "Boat Castle", label = "Mansion -> Castle (Portal B->A)" })
  end
  if unlocks.indra and portalReady("CastleHydra") then
   addEdge(4, 6, pCost, 0, "portal_req", { name = "CastleHydra", dest = anchors.HydraA, srcName = "Boat Castle", destName = "Waterfall", label = "Castle -> Hydra (Portal B->A)" })
   addEdge(6, 4, pCost, 0, "portal_req", { name = "CastleHydra", dest = anchors.CastleB, srcName = "Waterfall", destName = "Boat Castle", label = "Hydra -> Castle (Portal A->B)" })
  end
  if unlocks.tikiC and portalReady("MapTeleportC") then
   addEdge(5, 8, pCost, 0, "portal_c", { name = "MapTeleportC", dest = anchors.TikiCPiv, srcName = "Boat Castle", destName = "TikiOutpost", label = "Castle -> Tiki (Portal C)" })
   addEdge(8, 5, pCost, 0, "portal_c", { name = "MapTeleportC", dest = anchors.CastleCPiv, srcName = "TikiOutpost", destName = "Boat Castle", label = "Tiki -> Castle (Portal C)" })
  end

  -- Submarine edges (Tiki -> Submerged Island, Submerged Island -> 15 stops)
  if allowSub and unlocks.killedTikiBoss and portalReady("SubEnter") then
   addEdge(9, 10, Travel.SubDiveOverheadSec, 0, "sub_enter", { label = "Tiki -> Submerged (Submarino)" })
  end
  if allowSub and (fromSub or unlocks.killedTikiBoss or (homeInfo and homeInfo.isSubmerged)) then
   for _, st in ipairs(subStops) do
    local sIdx = stopNodeIdx[st.name]
    if sIdx then
     addEdge(10, sIdx, Travel.SubExitOverheadSec, st.price, "sub_exit", {
      locName = st.name,
      price = st.price,
      dest = st.pos,
      label = "Submerged -> " .. st.name .. (st.price > 0 and (" ($" .. tostring(st.price) .. ")") or " (Gratis)"),
     })
    end
   end
  end

  -- Dijkstra from 1 (START) to 2 (END)
  local dist, secArr, beliArr, prev, prevEdge, visited = {}, {}, {}, {}, {}, {}
  for i = 1, nCount do dist[i] = math.huge; secArr[i] = math.huge; beliArr[i] = 0 end
  dist[1] = 0; secArr[1] = 0

  for _ = 1, nCount do
   local u, best = nil, math.huge
   for i = 1, nCount do
    if not visited[i] and dist[i] < best then
     best = dist[i]
     u = i
    end
   end
   if not u or u == 2 then break end
   visited[u] = true
   for _, e in ipairs(adj[u]) do
    local nd = dist[u] + e.cost
    if nd < dist[e.to] then
     dist[e.to] = nd
     secArr[e.to] = secArr[u] + e.sec
     beliArr[e.to] = beliArr[u] + e.beli
     prev[e.to] = u
     prevEdge[e.to] = e
    end
   end
  end

  if dist[2] == math.huge then
   return { mode = "unreachable", totalSec = math.huge, directSec = directSec, savedSec = 0, totalBeli = 0, steps = {}, summary = "Sin ruta" }
  end

  local rawSteps, cur = {}, 2
  while cur and cur ~= 1 do
   local e = prevEdge[cur]
   local u = prev[cur]
   if e and e.kind ~= "move" then
    table.insert(rawSteps, 1, {
     kind = e.kind,
     fromPos = nodes[u].pos,
     toPos = nodes[cur].pos,
     sec = e.sec,
     beli = e.beli,
     meta = e.meta,
    })
   end
   cur = u
  end

  local totalSec = secArr[2]
  local savedSec = (directSec < math.huge) and (directSec - totalSec) or 0
  if (not fromSub and not toSub) and (#rawSteps == 0 or savedSec < (opts.minSaveSec or Travel.MinSaveSeconds)) then
   return { mode = "direct", totalSec = directSec, directSec = directSec, savedSec = 0, totalBeli = 0, steps = {}, summary = "Directo" }
  end

  local labels = {}
  local mode = "direct"
  if #rawSteps > 0 then
   local hasSub, hasPortal, hasHome = false, false, false
   for _, st in ipairs(rawSteps) do
    table.insert(labels, st.meta and st.meta.label or st.kind)
    if st.kind == "sub_enter" or st.kind == "sub_exit" then hasSub = true end
    if st.kind == "portal_req" or st.kind == "portal_c" then hasPortal = true end
    if st.kind == "home_tp" then hasHome = true end
   end
   if hasHome and (hasPortal or hasSub) then mode = "hybrid_home"
   elseif hasHome then mode = "home"
   elseif hasSub and hasPortal then mode = "hybrid_portal_sub"
   elseif hasSub then mode = "submarine"
   elseif #rawSteps > 1 then mode = "multi_portal"
   else mode = "portal" end
  end

  return {
   mode = mode,
   totalSec = totalSec,
   directSec = directSec,
   savedSec = math.max(0, savedSec),
   totalBeli = beliArr[2],
   steps = rawSteps,
   summary = (#labels > 0) and table.concat(labels, " -> ") or "Directo",
  }
 end

 function Travel.ExplainRoute(fromPos, toPos, opts)
  local plan = Travel.PlanRoute(fromPos, toPos, opts)
  return string.format("%s | %.1fs (ahorra %.1fs, $%d)", plan.summary, plan.totalSec, plan.savedSec, plan.totalBeli), plan
 end

 local function isLODIslandReady(islandName)
  if not islandName then return true end
  local mapF = workspace:FindFirstChild("Map")
  local inMap = (mapF and mapF:FindFirstChild(islandName) ~= nil) or false
  local globMod = ReplicatedStorage:FindFirstChild("Global")
  if globMod and globMod:IsA("ModuleScript") then
   local okG, glob = pcall(require, globMod)
   if okG and type(glob) == "table" and type(glob.fakeIslandMap) == "table" then
    for fi, data in pairs(glob.fakeIslandMap) do
     if typeof(fi) == "Instance" and fi.Name == islandName and type(data) == "table" then
      return (data.CurrentState == true) and (data.CurrentlyLoading ~= true) and inMap
     end
    end
   end
  end
  return inMap
 end

 -- Wait stationary for >= 1.0s (up to 3.0s if destination island is still streaming via NewIslandLOD)
 -- after stepping through a Castle portal or Home teleport.
 local function waitForPortalIslandLoad(destCF, destIslandName, clearPadOffset)
  local minWait = tonumber(Travel.PortalLoadWaitSec) or 1.0
  local maxWait = math.max(minWait, tonumber(Travel.PortalMaxStreamWaitSec) or 3.0)
  local holdCF = clearPadOffset and (destCF + clearPadOffset) or destCF
  local tStart = os.clock()
  while true do
   local cChar = LocalPlayer.Character
   local cHrp = cChar and cChar:FindFirstChild("HumanoidRootPart")
   if not cHrp then return false end
   pcall(function()
    cHrp.CFrame = holdCF
    cHrp.AssemblyLinearVelocity = Vector3.zero
    cHrp.AssemblyAngularVelocity = Vector3.zero
   end)
   task.wait(0.1)
   local elapsed = os.clock() - tStart
   local islandLoaded = isLODIslandReady(destIslandName)
   if elapsed >= minWait and (islandLoaded or elapsed >= maxWait) then
    break
   end
  end
  local fChar = LocalPlayer.Character
  local fHrp = fChar and fChar:FindFirstChild("HumanoidRootPart")
  if not fHrp then return false end
  return (fHrp.Position - destCF.Position).Magnitude <= 260
 end
 Travel.WaitForPortalIslandLoad = waitForPortalIslandLoad

 local function execHomeTeleport(step)
  local canHome, _, homeInfo = Travel.CanUseHomeTeleport({})
  if not canHome or not homeInfo then return false end
  local cChar = LocalPlayer.Character
  local cHrp = cChar and cChar:FindFirstChild("HumanoidRootPart")
  if not cHrp or not CommF then return false end

  local meta = step.meta or {}
  local targetHomePos = meta.dest or homeInfo.pos

  -- Si justo venia de un dash o skill breve, esperar hasta 0.5s a que Busy se libere
  local busyVal = cChar:FindFirstChild("Busy")
  if busyVal and busyVal:IsA("ValueBase") and busyVal.Value == true then
   local tBusy = os.clock()
   while busyVal.Parent and busyVal.Value == true and (os.clock() - tBusy) < 0.5 do
    task.wait(0.05)
   end
  end

  local beforePos = cHrp.Position

  pcall(function()
   cHrp.AssemblyLinearVelocity = Vector3.zero
   cHrp.AssemblyAngularVelocity = Vector3.zero
  end)

  local ok, res = pcall(function()
   return CommF:InvokeServer("TeleportToSpawn")
  end)

  if ok and typeof(res) == "number" then
   _homeCooldownUntil = res
  end

  local arrived = false
  local tStart = os.clock()
  while (os.clock() - tStart) < 2.8 do
   task.wait(0.1)
   local nChar = LocalPlayer.Character
   local nHrp = nChar and nChar:FindFirstChild("HumanoidRootPart")
   if nHrp then
    local nearHome = targetHomePos and (nHrp.Position - targetHomePos).Magnitude <= 360
    local movedFar = (nHrp.Position - beforePos).Magnitude >= 300
    if nearHome or (movedFar and (not targetHomePos or (nHrp.Position - targetHomePos).Magnitude < (beforePos - targetHomePos).Magnitude - 250)) then
     arrived = true
     break
    end
   end
  end

  if arrived then
   local aChar = LocalPlayer.Character
   local aHrp = aChar and aChar:FindFirstChild("HumanoidRootPart")
   if aHrp then
    waitForPortalIslandLoad(aHrp.CFrame, meta.destName or homeInfo.islandName, nil)
   end
   return true
  end

  _homeRetryAfter = os.clock() + 12
  return false
 end

 local function execRequestEntrancePortal(step)
  local cChar = LocalPlayer.Character
  local cHrp = cChar and cChar:FindFirstChild("HumanoidRootPart")
  if not cHrp or not CommF then return false end
  local meta = step.meta or {}
  local destVec = meta.dest or step.toPos

  if (cHrp.Position - destVec).Magnitude <= 260 then
   return true
  end

  -- Acercamiento vertical (+18 st sobre el Hitbox destino) para no rozar portales vecinos en Boat Castle (estan a ~36 st entre si)
  local distToEntry = (cHrp.Position - step.fromPos).Magnitude
  if distToEntry > 14 then
   if distToEntry > 20 then
    MoveDirectly(CFrame.new(step.fromPos + Vector3.new(0, 18, 0)))
    cChar = LocalPlayer.Character
    cHrp = cChar and cChar:FindFirstChild("HumanoidRootPart")
    if not cHrp then return false end
    if (cHrp.Position - destVec).Magnitude <= 260 then
     waitForPortalIslandLoad(CFrame.new(destVec), meta.destName, Vector3.new(0, 12, 0))
     return true
    end
   end
   MoveDirectly(CFrame.new(step.fromPos))
  end
  cChar = LocalPlayer.Character
  cHrp = cChar and cChar:FindFirstChild("HumanoidRootPart")
  if not cHrp then return false end

  -- Si el Touched nativo de AnimateEntrance ya nos teleporto al llegar al Hitbox, esperar y confirmar
  if (cHrp.Position - destVec).Magnitude <= 260 then
   waitForPortalIslandLoad(CFrame.new(destVec), meta.destName, Vector3.new(0, 12, 0))
   return true
  end

  local okTag, isNativeTp = pcall(CollectionService.HasTag, CollectionService, LocalPlayer, "Teleporting")
  if okTag and isNativeTp then
   local tWait = os.clock()
   while (os.clock() - tWait) < 1.5 do
    task.wait(0.1)
    cChar = LocalPlayer.Character
    cHrp = cChar and cChar:FindFirstChild("HumanoidRootPart")
    if cHrp and (cHrp.Position - destVec).Magnitude <= 260 then
     waitForPortalIslandLoad(CFrame.new(destVec), meta.destName, Vector3.new(0, 12, 0))
     return true
    end
   end
  end

  if not cHrp or (cHrp.Position - step.fromPos).Magnitude > 45 then
   if meta.name then _portalCooldown[meta.name] = os.clock() + 12 end
   return false
  end

  for attempt = 1, 2 do
   cChar = LocalPlayer.Character
   cHrp = cChar and cChar:FindFirstChild("HumanoidRootPart")
   if not cHrp then return false end
   if (cHrp.Position - destVec).Magnitude <= 260 then
    waitForPortalIslandLoad(CFrame.new(destVec), meta.destName, Vector3.new(0, 12, 0))
    return true
   end
   cHrp.CFrame = CFrame.new(step.fromPos)
   cHrp.AssemblyLinearVelocity = Vector3.zero
   cHrp.AssemblyAngularVelocity = Vector3.zero
   task.wait(0.15)

   local ok, ret = pcall(function()
    return CommF:InvokeServer("requestEntrance", destVec)
   end)
   if ok and typeof(ret) == "Vector3" then
    cHrp.CFrame = CFrame.new(ret)
    cHrp.AssemblyLinearVelocity = Vector3.zero
    task.wait(0.1)
    -- Subir +12 st sobre el pad de destino para no volver a disparar el Hitbox de regreso
    if waitForPortalIslandLoad(CFrame.new(ret), meta.destName, Vector3.new(0, 12, 0)) then
     return true
    end
   else
    cChar = LocalPlayer.Character
    cHrp = cChar and cChar:FindFirstChild("HumanoidRootPart")
    if cHrp and (cHrp.Position - destVec).Magnitude <= 260 then
     waitForPortalIslandLoad(CFrame.new(destVec), meta.destName, Vector3.new(0, 12, 0))
     return true
    end
   end
   if attempt < 2 then task.wait(0.25) end
  end

  -- Briefly back off this portal on rejection/rubberband so fallback routes can run immediately
  if meta.name then _portalCooldown[meta.name] = os.clock() + 18 end
  return false
 end

 local function execBoatCastlePortalC(step)
  local cChar = LocalPlayer.Character
  local cHrp = cChar and cChar:FindFirstChild("HumanoidRootPart")
  if not cHrp or not Net then return false end
  local meta = step.meta or {}
  local destVec = meta.dest or step.toPos

  if (cHrp.Position - destVec).Magnitude <= 260 then
   return true
  end

  -- Acercamiento vertical (+18 st) para evitar rozar MapTeleportA o MapTeleportB en Boat Castle
  local distToC = (cHrp.Position - step.fromPos).Magnitude
  if distToC > 14 then
   if distToC > 20 then
    MoveDirectly(CFrame.new(step.fromPos + Vector3.new(0, 18, 0)))
    cChar = LocalPlayer.Character
    cHrp = cChar and cChar:FindFirstChild("HumanoidRootPart")
    if not cHrp then return false end
    if (cHrp.Position - destVec).Magnitude <= 260 then
     waitForPortalIslandLoad(CFrame.new(destVec), meta.destName, nil)
     return true
    end
   end
   MoveDirectly(CFrame.new(step.fromPos))
  end
  cChar = LocalPlayer.Character
  cHrp = cChar and cChar:FindFirstChild("HumanoidRootPart")
  if not cHrp then return false end
  if (cHrp.Position - destVec).Magnitude <= 260 then
   waitForPortalIslandLoad(CFrame.new(destVec), meta.destName, nil)
   return true
  end
  if (cHrp.Position - step.fromPos).Magnitude > 45 then
   _portalCooldown["MapTeleportC"] = os.clock() + 12
   return false
  end

  local srcModel = nil
  for _ = 1, 10 do
   local refreshed = {}
   pcall(function() refreshed = CollectionService:GetTagged("BoatCastleTeleporter") end)
   for _, m in ipairs(refreshed) do
    if m.Name == "MapTeleportC" then
     local mCF = GetBoatCastleEntryCF(m)
     if mCF and (mCF.Position - cHrp.Position).Magnitude <= 95 then
      srcModel = m
      break
     end
    end
   end
   if srcModel then break end
   if (cHrp.Position - destVec).Magnitude <= 260 then
    waitForPortalIslandLoad(CFrame.new(destVec), meta.destName, nil)
    return true
   end
   task.wait(0.15)
  end
  if not srcModel and meta.srcName then
   refreshLODPortalCache()
   local lod = _lodPortalCache[meta.srcName .. ":MapTeleportC"]
   if lod and lod.model then srcModel = lod.model end
  end
  if not srcModel then
   _portalCooldown["MapTeleportC"] = os.clock() + 15
   return false
  end

  local srcCF = GetBoatCastleEntryCF(srcModel) or CFrame.new(step.fromPos)
  cHrp.CFrame = srcCF
  cHrp.AssemblyLinearVelocity = Vector3.zero
  cHrp.AssemblyAngularVelocity = Vector3.zero
  task.wait(0.15)
  local tpOk, tpRes = pcall(function()
   return Net:RemoteFunction("BoatCastleTeleporters"):InvokeServer("InitiateTeleport", srcModel)
  end)
  if tpOk and tpRes then
   if waitForPortalIslandLoad(CFrame.new(destVec), meta.destName, nil) then
    return true
   end
  end
  _portalCooldown["MapTeleportC"] = os.clock() + 15
  return false
 end

 local function execSubmarineExitStop(locName)
  if not Net or not locName then return false end
  local cChar = LocalPlayer.Character
  local cHrp = cChar and cChar:FindFirstChild("HumanoidRootPart")
  if not cHrp or not IsSea3SubmergedPos(cHrp.Position) then return false end

  local sw2Pos = getLiveSubNpcPos("Submarine Worker2", FALLBACK_NODES.SubWorkerUnderwater)
  if (cHrp.Position - sw2Pos).Magnitude > 14 then
   MoveDirectly(CFrame.new(sw2Pos + Vector3.new(0, 2, 3)))
  end
  cChar = LocalPlayer.Character
  cHrp = cChar and cChar:FindFirstChild("HumanoidRootPart")
  if not cHrp or not IsSea3SubmergedPos(cHrp.Position) then return cHrp ~= nil end
  if (cHrp.Position - sw2Pos).Magnitude > 26 then return false end

  sw2Pos = getLiveSubNpcPos("Submarine Worker2", sw2Pos)
  cHrp.CFrame = CFrame.new(sw2Pos + Vector3.new(0, 2, 3))
  cHrp.AssemblyLinearVelocity = Vector3.zero
  task.wait(0.2)

  local left = false
  for attempt = 1, 2 do
   local okT, resT = pcall(function()
    return Net:RemoteFunction("SubmarineTransportation"):InvokeServer("InitiateTeleport", locName)
   end)
   if okT and (type(resT) == "table" or resT == true) then
    left = true
    break
   end
   if attempt == 1 then
    cHrp.CFrame = CFrame.new(sw2Pos + Vector3.new(0, 2, 3))
    cHrp.AssemblyLinearVelocity = Vector3.zero
    task.wait(0.3)
   end
  end
  if not left then
   pcall(function() Net:RemoteFunction("SubmarineWorkerSpeak"):InvokeServer("LeaveAbnormally") end)
   pcall(function() Net:RemoteFunction("SubmarineTransportation"):InvokeServer("LeaveAbnormally") end)
  end
  for _ = 1, 12 do
   task.wait(0.25)
   local aChar = LocalPlayer.Character
   local aHrp = aChar and aChar:FindFirstChild("HumanoidRootPart")
   if aHrp and not IsSea3SubmergedPos(aHrp.Position) then
    aHrp.AssemblyLinearVelocity = Vector3.zero
    return true
   end
  end
  return false
 end

 function Travel.ExecutePlan(plan)
  if not plan or type(plan.steps) ~= "table" or #plan.steps == 0 then
   return false, false
  end
  Travel.LastRoute = {
   at = os.time(),
   mode = plan.mode,
   summary = plan.summary,
   savedSec = plan.savedSec,
   totalBeli = plan.totalBeli,
  }
  local anyOk = false
  local allOk = true
  for _, step in ipairs(plan.steps) do
   local ok = false
   if step.kind == "home_tp" then
    ok = execHomeTeleport(step)
   elseif step.kind == "portal_req" then
    ok = execRequestEntrancePortal(step)
   elseif step.kind == "portal_c" then
    ok = execBoatCastlePortalC(step)
   elseif step.kind == "sub_enter" then
    ok = EnterSubmergedViaTiki()
    if not ok then _portalCooldown["SubEnter"] = os.clock() + 20 end
   elseif step.kind == "sub_exit" then
    ok = execSubmarineExitStop(step.meta and step.meta.locName or "Tiki Outpost")
   end
   if not ok then
    allOk = false
    break
   end
   anyOk = true
  end
  return anyOk, allOk
 end

 function Travel.RunSurfaceShortcuts(hrp, targetPos, opts)
  if not Travel.Enabled or not hrp or not targetPos then
   return hrp
  end
  -- Hasta 2 intentos: si el 1er paso falla (ej. Home en combate/CD o portal ocupado), replanifica inmediatamente sin caer en tween manual largo
  local curHrp = hrp
  for _ = 1, 2 do
   if not curHrp or not curHrp.Parent then break end
   local plan = Travel.PlanRoute(curHrp.Position, targetPos, opts)
   if #plan.steps == 0 then
    break
   end
   local _, allOk = Travel.ExecutePlan(plan)
   local cChar = LocalPlayer.Character
   curHrp = (cChar and cChar:FindFirstChild("HumanoidRootPart")) or curHrp
   if allOk then
    break
   end
  end
  return curHrp
 end

 function Travel.ExitSubmergedSmart(targetPos, opts)
  if not isSea3Active() then
   return ExitSubmergedViaSubmarine(targetPos)
  end
  local cChar = LocalPlayer.Character
  local cHrp = cChar and cChar:FindFirstChild("HumanoidRootPart")
  if not cHrp or not IsSea3SubmergedPos(cHrp.Position) then return false end
  local plan = Travel.PlanRoute(cHrp.Position, targetPos, opts)
  if #plan.steps > 0 and (plan.steps[1].kind == "sub_exit" or plan.steps[1].kind == "home_tp") then
   if Travel.ExecutePlan(plan) then
    local aChar = LocalPlayer.Character
    local aHrp = aChar and aChar:FindFirstChild("HumanoidRootPart")
    return aHrp ~= nil and not IsSea3SubmergedPos(aHrp.Position)
   end
  end
  return ExitSubmergedViaSubmarine(targetPos)
 end
end

function Polar.Teleport:To(targetCFrame, opts)
 opts = type(opts) == "table" and opts or {}
 if typeof(targetCFrame) == "Vector3" then
  targetCFrame = CFrame.new(targetCFrame)
 end
 local char = LocalPlayer.Character
 local hrp = char and char:FindFirstChild("HumanoidRootPart")
 if not hrp then return end

 local targetPos = targetCFrame.Position

 -- Volcano Cave interior (opcional, activado por modulos que lo requieren)
 if opts.handleMagmaCave and targetPos.X < -60000 and hrp.Position.X > -60000 then
  pcall(function()
   local netFolder = ReplicatedStorage:FindFirstChild("Modules") and ReplicatedStorage.Modules:FindFirstChild("Net")
   local elevRemote = netFolder and netFolder:FindFirstChild("RE/MagmaCaveElevatorFade")
   if elevRemote then
    elevRemote:FireServer()
    task.wait(1.2)
   end
  end)
  local cChar = LocalPlayer.Character
  hrp = (cChar and cChar:FindFirstChild("HumanoidRootPart")) or hrp
 end

 -- Sea 1 Underwater City (X > 50000)
 if targetPos.X > 50000 and hrp.Position.X < 50000 then
  local mapFolder = workspace:FindFirstChild("Map")
  local tpSpawn = mapFolder and mapFolder:FindFirstChild("TeleportSpawn")
  local portal = (tpSpawn and (tpSpawn:FindFirstChild("Entrance") or tpSpawn:FindFirstChild("Whirlpool")))
   or (mapFolder and mapFolder:FindFirstChild("Whirlpool", true))
   or workspace:FindFirstChild("Whirlpool", true)
  local portalCF = portal and (portal:IsA("Model") and portal:GetPivot() or portal.CFrame) or CFrame.new(4050.3, 4.0, -1814.1)
  local dist2D = Vector2.new(hrp.Position.X - portalCF.Position.X, hrp.Position.Z - portalCF.Position.Z).Magnitude
  if dist2D > 12 then
   MoveDirectly(portalCF + Vector3.new(0, 3, 0))
  end
  for i = 1, 8 do
   local cChar = LocalPlayer.Character
   local cHrp = cChar and cChar:FindFirstChild("HumanoidRootPart")
   if cHrp and cHrp.Position.X > 50000 then break end
   if portal and portal:IsA("BasePart") and cHrp then
    pcall(function()
     firetouchinterest(cHrp, portal, 0)
     task.wait(0.05)
     firetouchinterest(cHrp, portal, 1)
    end)
   end
   task.wait(0.25)
  end
  local cChar = LocalPlayer.Character
  local cHrp = cChar and cChar:FindFirstChild("HumanoidRootPart")
  if not cHrp or cHrp.Position.X < 50000 then
   return
  end
  hrp = cHrp
 end

 -- Salida de Sea 1 Underwater City hacia el mapa principal
 if targetPos.X < 50000 and hrp.Position.X > 50000 then
  local mapFolder = workspace:FindFirstChild("Map")
  local tpSpawn = mapFolder and mapFolder:FindFirstChild("TeleportSpawn")
  local exitPortal = tpSpawn and (tpSpawn:FindFirstChild("Exit") or tpSpawn:FindFirstChild("ExitPoint"))
  local exitCF = exitPortal and (exitPortal:IsA("Model") and exitPortal:GetPivot() or exitPortal.CFrame) or CFrame.new(61170.0, 5.0, 1952.8)
  local dist2D = Vector2.new(hrp.Position.X - exitCF.Position.X, hrp.Position.Z - exitCF.Position.Z).Magnitude
  if dist2D > 12 then
   MoveDirectly(exitCF + Vector3.new(0, 3, 0))
  end
  for i = 1, 8 do
   local cChar = LocalPlayer.Character
   local cHrp = cChar and cChar:FindFirstChild("HumanoidRootPart")
   if cHrp and cHrp.Position.X < 50000 then break end
   if exitPortal and exitPortal:IsA("BasePart") and cHrp then
    pcall(function()
     firetouchinterest(cHrp, exitPortal, 0)
     task.wait(0.05)
     firetouchinterest(cHrp, exitPortal, 1)
    end)
   end
   task.wait(0.25)
  end
  local cChar = LocalPlayer.Character
  local cHrp = cChar and cChar:FindFirstChild("HumanoidRootPart")
  if cHrp and cHrp.Position.X > 50000 then
   pcall(function()
    local modNet = ReplicatedStorage:FindFirstChild("Modules") and ReplicatedStorage.Modules:FindFirstChild("Net")
    local exitRem = modNet and modNet:FindFirstChild("RE/FishmenBubbleExit")
    if exitRem then exitRem:FireServer() end
   end)
   task.wait(0.5)
  end
  local aChar = LocalPlayer.Character
  local aHrp = aChar and aChar:FindFirstChild("HumanoidRootPart")
  if not aHrp or aHrp.Position.X > 50000 then
   return
  end
  hrp = aHrp
 end

 -- Sea 2 Cursed Ship (Z > 25000)
 if targetPos.Z > 25000 and hrp.Position.Z < 25000 then
 local door = FindCursedShipEntrance()
 if door then
 MoveDirectly(door.CFrame)
 task.wait(0.2)
 local entered = false
 for i = 1, 6 do
 pcall(function()
 firetouchinterest(hrp, door, 0)
 task.wait(0.05)
 firetouchinterest(hrp, door, 1)
 end)
 task.wait(0.3)
 local cChar = LocalPlayer.Character
 local cHrp = cChar and cChar:FindFirstChild("HumanoidRootPart")
 if cHrp and cHrp.Position.Z > 25000 then
 entered = true
 break
 end
 end
 if entered then
  local cChar = LocalPlayer.Character
  hrp = cChar and cChar:FindFirstChild("HumanoidRootPart") or hrp
 end
 end

 local cChar = LocalPlayer.Character
 local cHrp = cChar and cChar:FindFirstChild("HumanoidRootPart")
 if not cHrp or cHrp.Position.Z < 25000 then
 warn("[Polar Hub] No se pudo entrar al Barco Maldito. Evitando tween directo.")
 task.wait(1.5)
 return
 end
 hrp = cHrp
 end

 -- Salida Cursed Ship
 if targetPos.Z < 25000 and hrp.Position.Z > 25000 then
 local door = FindCursedShipExit()
 local exited = false
 if door then
 MoveDirectly(door.CFrame)
 task.wait(0.2)
 for i = 1, 6 do
 pcall(function()
 firetouchinterest(hrp, door, 0)
 task.wait(0.05)
 firetouchinterest(hrp, door, 1)
 end)
 task.wait(0.3)
 local cChar = LocalPlayer.Character
 local cHrp = cChar and cChar:FindFirstChild("HumanoidRootPart")
 if cHrp and cHrp.Position.Z < 25000 then
 exited = true
 break
 end
 end
 end

 if not exited then
 warn("[Polar Hub] Puerta de salida no detectada o inoperante. Intentando TeleportToSpawn / GoHome...")
 if CommF then
 pcall(function()
 CommF:InvokeServer("TeleportToSpawn")
 end)
 pcall(function()
 CommF:InvokeServer("GoHome")
 end)
 for i = 1, 10 do
 task.wait(0.3)
 local cChar = LocalPlayer.Character
 local cHrp = cChar and cChar:FindFirstChild("HumanoidRootPart")
 if cHrp and cHrp.Position.Z < 25000 then
 exited = true
 break
 end
 end
 end
 end

 if not exited then
 warn("[Polar Hub] No se pudo salir del Barco Maldito. Evitando tween directo al agua.")
 task.wait(1.5)
 return
 end
 local aChar = LocalPlayer.Character
 hrp = aChar and aChar:FindFirstChild("HumanoidRootPart") or hrp
 end

 -- Sea 3 Beautiful Pirate Domain (WaterfallBossHitbox <-> TurtleEntranceBoss)
 if (not IsSea3BeautifulDomainPos(hrp.Position)) and IsSea3BeautifulDomainPos(targetPos) and CommF then
  local ok, ret = pcall(function()
   return CommF:InvokeServer("requestEntrance", "WaterfallBossHitbox")
  end)
  if not (ok and typeof(ret) == "Vector3") then
   local mapF = workspace:FindFirstChild("Map")
   local tDoor = mapF and mapF:FindFirstChild("Turtle") and mapF.Turtle:FindFirstChild("Entrance")
    and mapF.Turtle.Entrance:FindFirstChild("Door") and mapF.Turtle.Entrance.Door:FindFirstChild("BossDoor")
    and mapF.Turtle.Entrance.Door.BossDoor:FindFirstChild("Hitbox")
   local doorCF = (tDoor and tDoor:IsA("BasePart") and tDoor.CFrame) or CFrame.new(-11993.6, 334.8, -8829.2)
   if IsSea3SubmergedPos(hrp.Position) then
    ExitSubmergedViaSubmarine(doorCF.Position)
    local aChar = LocalPlayer.Character
    hrp = (aChar and aChar:FindFirstChild("HumanoidRootPart")) or hrp
   end
   hrp = MoveViaSea3SurfaceShortcuts(hrp, doorCF.Position)
   if (hrp.Position - doorCF.Position).Magnitude > 14 then
    MoveDirectly(doorCF)
   end
   ok, ret = pcall(function()
    return CommF:InvokeServer("requestEntrance", "WaterfallBossHitbox")
   end)
  end
  if ok and typeof(ret) == "Vector3" then
   local aChar = LocalPlayer.Character
   local aHrp = (aChar and aChar:FindFirstChild("HumanoidRootPart")) or hrp
   aHrp.CFrame = CFrame.new(ret)
   aHrp.AssemblyLinearVelocity = Vector3.zero
   task.wait(0.25)
   hrp = aHrp
  end
  if not IsSea3BeautifulDomainPos(hrp.Position) then
   warn("[Polar Hub] No se pudo entrar al dominio de Beautiful Pirate.")
   return false
  end
 elseif IsSea3BeautifulDomainPos(hrp.Position) and (not IsSea3BeautifulDomainPos(targetPos)) and CommF then
  local ok, ret = pcall(function()
   return CommF:InvokeServer("requestEntrance", "TurtleEntranceBoss")
  end)
  if not (ok and typeof(ret) == "Vector3") then
   local mapF = workspace:FindFirstChild("Map")
   local wDoor = mapF and mapF:FindFirstChild("Waterfall") and mapF.Waterfall:FindFirstChild("BossRoom")
    and mapF.Waterfall.BossRoom:FindFirstChild("Door") and mapF.Waterfall.BossRoom.Door:FindFirstChild("BossDoor")
    and mapF.Waterfall.BossRoom.Door.BossDoor:FindFirstChild("Hitbox")
   local exitCF = (wDoor and wDoor:IsA("BasePart") and wDoor.CFrame) or CFrame.new(5369.0, 34.1, -497.1)
   if (hrp.Position - exitCF.Position).Magnitude > 14 then
    MoveDirectly(exitCF)
   end
   ok, ret = pcall(function()
    return CommF:InvokeServer("requestEntrance", "TurtleEntranceBoss")
   end)
  end
  if ok and typeof(ret) == "Vector3" then
   local aChar = LocalPlayer.Character
   local aHrp = (aChar and aChar:FindFirstChild("HumanoidRootPart")) or hrp
   aHrp.CFrame = CFrame.new(ret)
   aHrp.AssemblyLinearVelocity = Vector3.zero
   task.wait(0.25)
   hrp = aHrp
  end
  if IsSea3BeautifulDomainPos(hrp.Position) then
   warn("[Polar Hub] No se pudo salir del dominio de Beautiful Pirate.")
   return false
  end
 end

 -- Sea 3 Submerged Island: mantener cargado en Workspace y usar Home (si esta ahi) o Submarino con proximidad real al NPC
 local _humNow = char:FindFirstChildOfClass("Humanoid")
 local _canUseShortcuts = (not opts.noShortcuts) and (not _humNow or not _humNow.Sit)
 if IsSea3SubmergedPos(targetPos) then
  EnsureSubmergedMapLoaded()
  if not IsSea3SubmergedPos(hrp.Position) then
   local entered = false
   if _canUseShortcuts and Polar.Travel and type(Polar.Travel.CanUseHomeTeleport) == "function" then
    local canH, _, hInfo = Polar.Travel.CanUseHomeTeleport(opts)
    if canH and hInfo and hInfo.isSubmerged then
     Polar.Travel.RunSurfaceShortcuts(hrp, targetPos, opts)
     local hChar = LocalPlayer.Character
     local hHrp = hChar and hChar:FindFirstChild("HumanoidRootPart")
     if hHrp and IsSea3SubmergedPos(hHrp.Position) then
      hrp = hHrp
      entered = true
     end
    end
   end
   if not entered then
    entered = EnterSubmergedViaTiki()
   end
   local aChar = LocalPlayer.Character
   hrp = (aChar and aChar:FindFirstChild("HumanoidRootPart")) or hrp
   if (not entered) or (not hrp) or (not IsSea3SubmergedPos(hrp.Position)) then
    warn("[Polar Hub] No se pudo entrar a Submerged Island via submarino.")
    return false
   end
  end
 elseif IsSea3SubmergedPos(hrp.Position) and not IsSea3SubmergedPos(targetPos) then
  local exited = (Polar.Travel and type(Polar.Travel.ExitSubmergedSmart) == "function")
   and Polar.Travel.ExitSubmergedSmart(targetPos, opts)
   or ExitSubmergedViaSubmarine(targetPos)
  local aChar = LocalPlayer.Character
  hrp = (aChar and aChar:FindFirstChild("HumanoidRootPart")) or hrp
  if (not exited) or (not hrp) or IsSea3SubmergedPos(hrp.Position) then
   warn("[Polar Hub] No se pudo salir de Submerged Island via submarino.")
   return false
  end
 end

 -- Global smart router: Home Point (Sea 1/2/3) + Castle Portals A/B/C (0 Beli, 1-hop/2-hop) & Tiki Submarine shortcut
 if _canUseShortcuts and (not IsSea3SubmergedPos(hrp.Position)) and (not IsSea3SubmergedPos(targetPos)) and (not IsSea3BeautifulDomainPos(hrp.Position)) and (not IsSea3BeautifulDomainPos(targetPos)) then
  hrp = MoveViaSea3SurfaceShortcuts(hrp, targetPos, opts)
 end

 return MoveDirectly(targetCFrame, opts)
end

function Polar.Teleport:ToIsland(islandName)
 if not islandName or islandName == "" then return end

 local lowerIsland = string.lower(islandName)
 local inCursedShip = game.PlaceId == 4442272183 or (LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart") and LocalPlayer.Character.HumanoidRootPart.Position.Z > 25000)
 if inCursedShip and lowerIsland == "cursed ship" then
  return
 end

 -- Fallbacks / Landing coords verificadas en superficie (evita marcadores subterraneos de _WorldOrigin.Locations como Hydra Y=-989 o Turtle Y=-548)
 local fallbacks = {
  ["bandit"] = Vector3.new(1051.8, 16.0, 1557.7),
  ["starter island"] = Vector3.new(1051.8, 16.0, 1557.7),
  ["town"] = Vector3.new(-655.0, 15.0, 1550.0),
  ["middle town"] = Vector3.new(-655.0, 15.0, 1550.0),
  ["jungle"] = Vector3.new(-1461.0, 30.0, -51.0),
  ["pirate"] = Vector3.new(-1151.6, 14.0, 3863.1),
  ["pirate village"] = Vector3.new(-1151.6, 14.0, 3863.1),
  ["desert"] = Vector3.new(1066.8, 16.0, 4430.1),
  ["snow"] = Vector3.new(1400.6, 80.0, -1311.3),
  ["frozen village"] = Vector3.new(1400.6, 80.0, -1311.3),
  ["bandit village"] = Vector3.new(-2880.7, 15.0, 5430.9),
  ["marine"] = Vector3.new(-4699.3, 15.0, 4227.6),
  ["marine fortress"] = Vector3.new(-4699.3, 15.0, 4227.6),
  ["sky"] = Vector3.new(-5406.3, 410.1, -694.0),
  ["skylands"] = Vector3.new(-5406.3, 410.1, -694.0),
  ["prison"] = Vector3.new(5208.3, 16.0, 736.6),
  ["colosseum"] = Vector3.new(-1342.3, 15.0, -2928.6),
  ["magma"] = Vector3.new(-5308.9, 20.0, 8482.7),
  ["magma village"] = Vector3.new(-5308.9, 20.0, 8482.7),
  ["fishman"] = Vector3.new(61163.9, 15.0, 1819.8),
  ["underwater city"] = Vector3.new(61163.9, 15.0, 1819.8),
  ["upper sky"] = Vector3.new(-7033.1, 5590.6, 1353.1),
  ["fountain"] = Vector3.new(5263.5, 75.0, 4087.6),
  ["fountain city"] = Vector3.new(5263.5, 75.0, 4087.6),
  ["sewers"] = Vector3.new(-196.8, -545.6, 106.8),
  ["kingdom of rose"] = Vector3.new(-429, 73, 299),
  ["green zone"] = Vector3.new(-2840, 73, -2990),
  ["graveyard"] = Vector3.new(-5154, 8, -714),
  ["snow mountain"] = Vector3.new(639, 44, -5137),
  ["hot and cold"] = Vector3.new(-312, 190, -4933),
  ["cursed ship"] = Vector3.new(943, 121, 1269),
  ["ice castle"] = Vector3.new(5669, 28, -6482),
  ["forgotten island"] = Vector3.new(-2544, 256, -429),
  -- Sea 3 Landing Positions Verificadas
  ["port town"] = Vector3.new(-450.2, 107.6, 5950.7),
  ["hydra island"] = Vector3.new(5214.3, 1000.4, 759.5),
  ["dragon dojo"] = Vector3.new(5868.4, 1204.6, 870.8),
  ["great tree"] = Vector3.new(2485.7, 73.3, -6788.7),
  ["temple of time"] = Vector3.new(28974.2, 14889.0, -119.1),
  ["ancient clock"] = Vector3.new(29523.0, 15094.0, -88.0),
  ["secret temple"] = Vector3.new(5226.0, 63.0, 858.0),
  ["friendly arena"] = Vector3.new(5012.0, 72.0, -1571.0),
  ["floating turtle"] = Vector3.new(-12680.4, 389.9, -9902.1),
  ["turtle"] = Vector3.new(-12680.4, 389.9, -9902.1),
  ["mansion"] = Vector3.new(-12547.8, 337.2, -7487.1),
  ["beautiful pirate domain"] = Vector3.new(5366.5, 71.1, -225.9),
  ["haunted castle"] = Vector3.new(-9517.0, 172.0, 6078.4),
  ["sea of treats"] = Vector3.new(-2022.3, 36.9, -12031.0),
  ["cake land"] = Vector3.new(-2022.3, 36.9, -12031.0),
  ["peanut land"] = Vector3.new(-2105.6, 37.2, -10195.6),
  ["ice cream land"] = Vector3.new(-819.4, 64.9, -10967.3),
  ["chocolate land"] = Vector3.new(231.7, 23.8, -12200.3),
  ["candy cane land"] = Vector3.new(-1164.5, 59.2, -14492.7),
  ["north pole"] = Vector3.new(-1164.5, 59.2, -14492.7),
  ["tiki outpost"] = Vector3.new(-16548.9, 55.6, -172.9),
  ["submerged island"] = Vector3.new(10780.6, -2088.5, 9260.4),
  ["sealed cavern"] = Vector3.new(10346.0, -2228.0, 9646.0),
  ["sharkman arena"] = Vector3.new(9908.0, -11044.0, 9679.0),
  ["castle on sea"] = Vector3.new(-5116.3, 315.7, -3133.6),
  ["castle on the sea"] = Vector3.new(-5116.3, 315.7, -3133.6)
 }

 local pos = fallbacks[lowerIsland]
 if not pos then
  local origin = workspace:FindFirstChild("_WorldOrigin")
  local locs = origin and origin:FindFirstChild("Locations")
  if locs then
   local exact = locs:FindFirstChild(islandName)
   if exact and exact:IsA("BasePart") then
    pos = exact.Position
   else
    for _, v in ipairs(locs:GetChildren()) do
     if v:IsA("BasePart") and string.find(string.lower(v.Name), lowerIsland, 1, true) then
      pos = v.Position
      break
     end
    end
   end
  end
 end

 if pos then
  print("[Polar Hub] [TP] Viajando hacia isla: " .. islandName)
  local safeY = (pos.Y < -50 or string.find(lowerIsland, "sewer") or string.find(lowerIsland, "fish") or string.find(lowerIsland, "underwater") or string.find(lowerIsland, "submerged")) and (pos.Y + 4) or (pos.Y + 12)
  Polar.Teleport:To(CFrame.new(pos.X, safeY, pos.Z))
  task.wait(0.8)
 end
end

-- ==================== SYSTEM DETECTION ENGINE (DETECCION ABSURDA DE NPCS Y OBJETOS) ====================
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

 -- Sea 2 Quest Givers
 ["Area 1 Quest Giver"] = Vector3.new(-429, 73, 299),
 ["Area 2 Quest Giver"] = Vector3.new(954, 142, 1412),
 ["Marine Quest Giver"] = Vector3.new(-2840, 73, -2990),
 ["Zombie Quest Giver"] = Vector3.new(-5154, 8, -714),
 ["Snowy Quest Giver"] = Vector3.new(639, 44, -5137),
 ["Ice Quest Giver"] = Vector3.new(-312, 190, -4933),
 ["Fire Quest Giver"] = Vector3.new(-312, 190, -4933),
 ["Rear Crew Quest Giver"] = Vector3.new(923, 126, 32852),
 ["Front Crew Quest Giver"] = Vector3.new(920, 125, 33000),
 ["Ship Deckhand"] = Vector3.new(920, 125, 32900),
 ["Ship Engineer"] = Vector3.new(920, 125, 32900),
 ["Ship Steward"] = Vector3.new(920, 125, 33000),
 ["Ship Officer"] = Vector3.new(920, 125, 33100),
 ["Cursed Captain"] = Vector3.new(920, 125, 33200),
 ["Frost Quest Giver"] = Vector3.new(5669, 28, -6482),
 ["Arctic Warrior"] = Vector3.new(5995, 57, -6183),
 ["Snow Lurker"] = Vector3.new(5518, 61, -6828),
 ["Awakened Ice Admiral"] = Vector3.new(5655, 38, -6482),
 ["Forgotten Quest Giver"] = Vector3.new(-2544, 256, -429),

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

Polar.Detection = {
 Cache = {
 NPCs = {},
 Enemies = {},
 Objects = {},
 Spawns = {}
 }
}

function Polar.Detection:FuzzyMatch(str1, str2)
 if not str1 or not str2 then return false end
 local s1 = string.lower(tostring(str1)):gsub("[%s%p]", "")
 local s2 = string.lower(tostring(str2)):gsub("[%s%p]", "")
 if s1 == s2 then return true end
 if string.find(s1, s2, 1, true) or string.find(s2, s1, 1, true) then
 return true
 end
 return false
end

local function ExtractNPCCFrame(npc)
 if not npc then return nil end
 if npc:IsA("BasePart") then
  return npc.Position.Magnitude > 5 and npc.CFrame or nil
 end
 if npc:IsA("Model") then
  local part = npc:FindFirstChild("HumanoidRootPart") or npc:FindFirstChild("Head") or npc.PrimaryPart or npc:FindFirstChildOfClass("BasePart")
  if part and part.Position.Magnitude > 5 then
   return part.CFrame
  end
  local piv = npc:GetPivot()
  if piv and piv.Position.Magnitude > 5 then
   return piv
  end
 end
 return nil
end

function Polar.Detection:FindNPCFromGuideModule(npcName)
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
      local cf = ExtractNPCCFrame(mdl or part)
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
    if (info.NPCName and self:FuzzyMatch(info.NPCName, npcName)) or (info.InternalQuestName and self:FuzzyMatch(info.InternalQuestName, npcName)) then
     if typeof(part) == "Instance" and part:IsDescendantOf(workspace) then
      local mdl = part:FindFirstAncestorOfClass("Model")
      local cf = ExtractNPCCFrame(mdl or part)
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

function Polar.Detection:FindNPC(npcName)
 if not npcName or npcName == "" then return nil end

 local lowerTarget = string.lower(npcName)
 local function hasSameTrailingDigit(candName)
  local dTarget = string.match(npcName, "(%d+)%s*$") or ""
  local dCand = string.match(candName, "(%d+)%s*$") or ""
  return dTarget == dCand
 end

 -- 1. Busqueda en vivo en workspace.NPCs (siempre prioridad sobre cache para detectar streaming actual)
 local npcsFolder = workspace:FindFirstChild("NPCs")
 if npcsFolder then
  for _, npc in ipairs(npcsFolder:GetChildren()) do
   if string.lower(npc.Name) == lowerTarget then
    local cf = ExtractNPCCFrame(npc)
    if cf then
     Polar.Data.NPCCache[npcName] = cf
     if getgenv().PolarNPCCache then getgenv().PolarNPCCache[npcName] = cf end
     return cf
    end
   end
  end
  for _, npc in ipairs(npcsFolder:GetChildren()) do
   if hasSameTrailingDigit(npc.Name) and self:FuzzyMatch(npc.Name, npcName) then
    local cf = ExtractNPCCFrame(npc)
    if cf then
     Polar.Data.NPCCache[npcName] = cf
     if getgenv().PolarNPCCache then getgenv().PolarNPCCache[npcName] = cf end
     return cf
    end
   end
  end
 end

 -- 2. GuideModule.Data.NPCList (registro interno oficial del cliente con Positions reales incluso sin streaming)
 local guideCF = self:FindNPCFromGuideModule(npcName)
 if guideCF then
  Polar.Data.NPCCache[npcName] = guideCF
  if getgenv().PolarNPCCache then getgenv().PolarNPCCache[npcName] = guideCF end
  return guideCF
 end

 -- 3. Cache previo valido (solo si no esta en vivo en workspace.NPCs ni en GuideModule)
 if getgenv().PolarNPCCache and getgenv().PolarNPCCache[npcName] then
  if lowerTarget ~= "submarine worker" or not IsSea3SubmergedPos(getgenv().PolarNPCCache[npcName].Position) then
   return getgenv().PolarNPCCache[npcName]
  end
  getgenv().PolarNPCCache[npcName] = nil
 end
 if Polar.Data.NPCCache and Polar.Data.NPCCache[npcName] then
  if lowerTarget ~= "submarine worker" or not IsSea3SubmergedPos(Polar.Data.NPCCache[npcName].Position) then
   return Polar.Data.NPCCache[npcName]
  end
  Polar.Data.NPCCache[npcName] = nil
 end

 -- 4. Busqueda en ReplicatedStorage.NPCs (Modelos con Pivot sin necesitar Streaming cercano)
 local repNPCs = ReplicatedStorage:FindFirstChild("NPCs")
 if repNPCs then
  for _, npc in ipairs(repNPCs:GetChildren()) do
   if string.lower(npc.Name) == lowerTarget then
    local cf = ExtractNPCCFrame(npc)
    if cf then
     Polar.Data.NPCCache[npcName] = cf
     if getgenv().PolarNPCCache then getgenv().PolarNPCCache[npcName] = cf end
     return cf
    end
   end
  end
  for _, npc in ipairs(repNPCs:GetChildren()) do
   if hasSameTrailingDigit(npc.Name) and self:FuzzyMatch(npc.Name, npcName) then
    local cf = ExtractNPCCFrame(npc)
    if cf then
     Polar.Data.NPCCache[npcName] = cf
     if getgenv().PolarNPCCache then getgenv().PolarNPCCache[npcName] = cf end
     return cf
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
  workspace
 }

 for _, folder in ipairs(containers) do
  if folder then
   for _, child in ipairs(folder:GetChildren()) do
    if child:IsA("Model") and (string.lower(child.Name) == lowerTarget or self:FuzzyMatch(child.Name, npcName)) then
     local cf = ExtractNPCCFrame(child)
     if cf then
      Polar.Data.NPCCache[npcName] = cf
      return cf
     end
    end
   end
  end
 end

 -- 6. Fallback de StreamingEnabled verificado
 if FallbackPositions then
  if FallbackPositions[npcName] then
   local pos = FallbackPositions[npcName]
   local cf = (typeof(pos) == "Vector3" and CFrame.new(pos)) or pos
   Polar.Data.NPCCache[npcName] = cf
   return cf
  end
  for k, pos in pairs(FallbackPositions) do
   if string.lower(k) == lowerTarget then
    local cf = (typeof(pos) == "Vector3" and CFrame.new(pos)) or pos
    Polar.Data.NPCCache[npcName] = cf
    return cf
   end
  end
 end

 return nil
end

function Polar.Detection:FindEnemy(enemyName)
 if not enemyName or enemyName == "" then return nil, nil end
 local enemies = workspace:FindFirstChild("Enemies")
 local chars = workspace:FindFirstChild("Characters")
 
 local containers = {enemies, chars}
 for _, folder in ipairs(containers) do
 if folder then
 for _, npc in ipairs(folder:GetChildren()) do
 if self:FuzzyMatch(npc.Name, enemyName) then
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

Polar.Data.EnemySpawnClusters = Polar.Data.EnemySpawnClusters or {}
Polar.Data._ProvisionalSpawnClusters = Polar.Data._ProvisionalSpawnClusters or {}

local function CleanEnemySpawnName(rawName)
 local s = tostring(rawName or ""):gsub("%s*%[.-%]%s*", ""):gsub("^%s+", ""):gsub("%s+$", "")
 return string.lower(s)
end

local function RecordEnemySpawnPoint(rawName, pos, isProvisional)
 local key = CleanEnemySpawnName(rawName)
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

local function AttachEnemySpawnListener(es)
 if not es or Polar.Data._SpawnChildConn then return end
 Polar.Data._SpawnChildConn = es.ChildAdded:Connect(function(sp)
  task.defer(function()
   if sp and sp.Parent then
    if sp:IsA("BasePart") then
     RecordEnemySpawnPoint(sp.Name, sp.Position, false)
    elseif sp:IsA("Model") then
     RecordEnemySpawnPoint(sp.Name, sp:GetPivot().Position, false)
    end
   end
  end)
 end)
end

local function CaptureCurrentEnemySpawns()
 local worldOrigin = workspace:FindFirstChild("_WorldOrigin")
 local enemySpawns = worldOrigin and worldOrigin:FindFirstChild("EnemySpawns")
 if enemySpawns then
  AttachEnemySpawnListener(enemySpawns)
  for _, sp in ipairs(enemySpawns:GetChildren()) do
   if sp:IsA("BasePart") then
    RecordEnemySpawnPoint(sp.Name, sp.Position, false)
   elseif sp:IsA("Model") then
    RecordEnemySpawnPoint(sp.Name, sp:GetPivot().Position, false)
   end
  end
 end
 return enemySpawns
end

local function ComputeBestClusterCentroid(points)
 if not points or #points == 0 then return nil end
 if #points == 1 then return points[1] end

 local bestCluster = {points[1]}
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

CaptureCurrentEnemySpawns()

local function ResolveStaticClusterPosition(det, enemyName)
 if not enemyName or enemyName == "" then return nil end
 CaptureCurrentEnemySpawns()
 local targetKey = CleanEnemySpawnName(enemyName)

 local pts = Polar.Data.EnemySpawnClusters[targetKey]
 if pts and #pts > 0 then
  return ComputeBestClusterCentroid(pts)
 end

 for key, list in pairs(Polar.Data.EnemySpawnClusters) do
  if #list > 0 and det:FuzzyMatch(key, enemyName) then
   return ComputeBestClusterCentroid(list)
  end
 end

 local prov = Polar.Data._ProvisionalSpawnClusters[targetKey]
 if prov and #prov > 0 then
  return ComputeBestClusterCentroid(prov)
 end

 return nil
end

function Polar.Detection:GetEnemySpawnCFrame(enemyName)
 if not enemyName or enemyName == "" then return nil end
 
 local mob, hrp = self:FindEnemy(enemyName)
 if hrp then
  RecordEnemySpawnPoint(mob.Name, hrp.Position, true)
  return hrp.CFrame
 end

 local clusterPos = ResolveStaticClusterPosition(self, enemyName)
 if clusterPos then
  local cf = CFrame.new(clusterPos)
  Polar.Data.SpawnCache[enemyName] = cf
  return cf
 end
 
 if Polar.Data.SpawnCache[enemyName] then
  local pos = Polar.Data.SpawnCache[enemyName]
  return typeof(pos) == "Vector3" and CFrame.new(pos) or pos
 end

 if FallbackPositions and FallbackPositions[enemyName] then
  local pos = FallbackPositions[enemyName]
  local cf = typeof(pos) == "Vector3" and CFrame.new(pos) or pos
  Polar.Data.SpawnCache[enemyName] = cf
  return cf
 end

 if Polar.Data.QuestInfo then
  for _, qData in ipairs(Polar.Data.QuestInfo) do
   if qData.name and self:FuzzyMatch(qData.name, enemyName) and qData.pos then
    local cf = qData.pos
    Polar.Data.SpawnCache[enemyName] = cf
    return cf
   end
  end
 end

 return nil
end

function Polar.Detection:FindObject(objName)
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
 if self:FuzzyMatch(v.Name, objName) then return v end
 end

 local map = workspace:FindFirstChild("Map")
 if map then
 for _, v in ipairs(map:GetDescendants()) do
 if self:FuzzyMatch(v.Name, objName) then return v end
 end
 end

 return nil
end

-- Módulo del Mundo Compatible
Polar.World = Polar.World or {}

function Polar.World:FindNPC(npcName)
 return Polar.Detection:FindNPC(npcName)
end

function Polar.World:GetEnemySpawnPosition(enemyName)
 local cf = Polar.Detection:GetEnemySpawnCFrame(enemyName)
 return cf and cf.Position or nil
end

function Polar.World:GetEnemySpawnCenter(enemyName)
 local clusterPos = ResolveStaticClusterPosition(Polar.Detection, enemyName)
 if clusterPos then return clusterPos end
 return self:GetEnemySpawnPosition(enemyName)
end

function Polar.World:IsEnemyAlive(enemyName)
 local mob, hrp = Polar.Detection:FindEnemy(enemyName)
 return mob ~= nil
end

-- ==================== UNIFIED QUEST ENGINE (MOTOR MAESTRO DE MISIONES) ====================
Polar.QuestEngine = Polar.QuestEngine or {}

function Polar.QuestEngine:GetGuideQuestData()
 local qd = nil
 pcall(function()
  local gm = ReplicatedStorage:FindFirstChild("GuideModule")
  local gd = gm and gm:FindFirstChild("GuideData")
  if gd then
   local ok, mod = pcall(require, gd)
   if ok and mod and mod.Data and mod.Data.QuestData then
    qd = mod.Data.QuestData
   end
  end
 end)
 return qd
end

function Polar.QuestEngine:GetActiveQuestTitle()
 -- Prioridad 1: GuideData.Data.QuestData (estructura oficial del servidor, inmune a ObjectiveRow nil description y traduccion)
 local qd = self:GetGuideQuestData()
 if qd and qd.Info then
  if type(qd.Info.Task) == "table" then
   for taskKey, taskVal in pairs(qd.Info.Task) do
    if type(taskKey) == "string" and taskKey ~= "" then
     return taskKey
    end
   end
  end
  if qd.Info.CustomTitle and qd.Info.CustomTitle ~= "" then
   return qd.Info.CustomTitle
  end
  if qd.Info.Name and qd.Info.Name ~= "" then
   return qd.Info.Name
  end
  if qd.InternalQuestName and qd.InternalQuestName ~= "" then
   return qd.InternalQuestName
  end
 end

 local pgui = LocalPlayer:FindFirstChild("PlayerGui")
 if not pgui then return nil end

 -- Prioridad 2: Modern Blox Fruits TrackedQuestFrame (header, description y objective:* rows)
 local tq = pgui:FindFirstChild("TrackedQuestFrame")
 if tq then
  local frame = tq:FindFirstChild("Frame")
  if frame and frame.Visible then
   for _, child in ipairs(frame:GetChildren()) do
    if string.sub(child.Name, 1, 10) == "objective:" then
     local lbl = child:FindFirstChild("label")
     if lbl and lbl:IsA("TextLabel") and lbl.Text and lbl.Text ~= "" then
      return lbl.Text
     end
    end
   end
   local desc = frame:FindFirstChild("description")
   if desc and desc:IsA("TextLabel") and desc.Text and desc.Text ~= "" then
    return desc.Text
   end
   local header = frame:FindFirstChild("header")
   local headerText = header and header:FindFirstChild("textLabel")
   if headerText and headerText.Text and headerText.Text ~= "" then
    return headerText.Text
   end
  end
 end

 -- Prioridad 3: Legacy Main.Quest
 local main = pgui:FindFirstChild("Main")
 local questUI = main and main:FindFirstChild("Quest")
 if questUI and questUI.Visible then
  local container = questUI:FindFirstChild("Container")
  if container then
   local title = container:FindFirstChild("QuestTitle") and container.QuestTitle:FindFirstChild("Title")
   if title and title.Text and title.Text ~= "" then
    return title.Text
   end
   local oldTitle = container:FindFirstChild("QuestTitle")
   if oldTitle and oldTitle:IsA("TextLabel") and oldTitle.Text and oldTitle.Text ~= "" then
    return oldTitle.Text
   end
  end
 end
 return nil
end

function Polar.QuestEngine:HasActiveQuest()
 local qd = self:GetGuideQuestData()
 if qd ~= nil then
  return true
 end
 local title = self:GetActiveQuestTitle()
 if not title then return false end
 local lowerTitle = string.lower(title)
 if string.find(lowerTitle, "completed") or string.find(lowerTitle, "completada") then
  return false
 end
 return true
end

function Polar.QuestEngine:GetBestQuest(level)
 level = level or (Polar.Player and Polar.Player:GetLevel() or 1)
 
 local bestQuest = nil
 local maxLvl = -1
 
 local questsModule = nil
 pcall(function()
 questsModule = require(ReplicatedStorage:WaitForChild("Quests", 2))
 end)
 
 local allowed = Polar.Data.AllowedQuests or {}
 
 if questsModule and #allowed > 0 then
 for _, qName in ipairs(allowed) do
 local qList = questsModule[qName]
 if qList then
 for index, qData in ipairs(qList) do
 if qData.LevelReq and level >= qData.LevelReq and qData.LevelReq > maxLvl then
 maxLvl = qData.LevelReq
 bestQuest = {
 qName = qName,
 index = index,
 enemyName = qData.Name,
 giverName = Polar.Data.QuestGiver[qName],
 island = Polar.Data.QuestToIsland[qName] or "",
 levelReq = qData.LevelReq
 }
 end
 end
 end
 end
 end
 
 if not bestQuest and Polar.Data.QuestInfo then
 for _, qData in ipairs(Polar.Data.QuestInfo) do
 if level >= qData.lvl and qData.lvl > maxLvl then
 maxLvl = qData.lvl
 bestQuest = {
 qName = qData.q,
 index = qData.ql,
 enemyName = qData.name,
 giverName = qData.giver or Polar.Data.QuestGiver[qData.q],
 island = qData.island or Polar.Data.QuestToIsland[qData.q] or "",
 levelReq = qData.lvl,
 pos = qData.pos
 }
 end
 end
 end
 
 return bestQuest
end

-- Compatibilidad con Polar.Quest
Polar.Quest = Polar.Quest or {}

function Polar.Quest:GetQuestsModule()
 local success, result = pcall(function()
 return require(ReplicatedStorage:WaitForChild("Quests", 2))
 end)
 return success and result or nil
end

function Polar.Quest:GetBestQuest()
 return Polar.QuestEngine:GetBestQuest()
end

function Polar.Quest:HasQuest()
 return Polar.QuestEngine:HasActiveQuest()
end

function Polar.Quest:GetTargetEnemyNameFromQuest()
 -- 1. Lectura directa desde GuideData.Data.QuestData (taskKey es el nombre exacto de entidad en servidor)
 local qd = Polar.QuestEngine:GetGuideQuestData()
 if qd and qd.Info and type(qd.Info.Task) == "table" then
  local prog = type(qd.Progress) == "table" and qd.Progress or {}
  local fallbackTask = nil
  for taskKey, taskVal in pairs(qd.Info.Task) do
   if type(taskKey) == "string" and taskKey ~= "" then
    if not fallbackTask then fallbackTask = taskKey end
    local reqAmt = type(taskVal) == "number" and taskVal or (type(taskVal) == "table" and taskVal.Amount) or 1
    local cur = prog[taskKey]
    if cur ~= true and (type(cur) ~= "number" or cur < reqAmt) then
     return taskKey
    end
   end
  end
  if fallbackTask then return fallbackTask end
 end

 -- 2. Lectura en TrackedQuestFrame (ObjectiveRow / description / header)
 local uiText = nil
 local pgui = LocalPlayer:FindFirstChild("PlayerGui")
 local tq = pgui and pgui:FindFirstChild("TrackedQuestFrame")
 if tq then
  local frame = tq:FindFirstChild("Frame")
  if frame and frame.Visible then
   for _, child in ipairs(frame:GetChildren()) do
    if string.sub(child.Name, 1, 10) == "objective:" then
     local lbl = child:FindFirstChild("label")
     if lbl and lbl:IsA("TextLabel") and lbl.Text and lbl.Text ~= "" then
      uiText = lbl.Text
      break
     end
    end
   end
   if not uiText then
    local desc = frame:FindFirstChild("description")
    if desc and desc:IsA("TextLabel") and desc.Text and desc.Text ~= "" then
     uiText = desc.Text
    end
   end
  end
 end

 local activeTitle = uiText or Polar.QuestEngine:GetActiveQuestTitle()
 if not activeTitle then return nil end

 local bestMatch = nil
 local bestLen = 0

 if Polar.Data.QuestInfo then
  for _, qData in ipairs(Polar.Data.QuestInfo) do
   if Polar.Detection:FuzzyMatch(activeTitle, qData.name) then
    if #qData.name > bestLen then
     bestLen = #qData.name
     bestMatch = qData.name
    end
   end
  end
 end
 if Polar.Data.Bosses then
  for _, bData in ipairs(Polar.Data.Bosses) do
   if Polar.Detection:FuzzyMatch(activeTitle, bData.name) then
    if #bData.name > bestLen then
     bestLen = #bData.name
     bestMatch = bData.name
    end
   end
  end
 end

 return bestMatch or activeTitle
end

function Polar.World:GetQuestGiverCFrame(questName, index, enemyName)
 local giverName = Polar.Data.QuestGiver[questName]
 
 -- Soporte para misiones del Barco Maldito que se dividen entre dos NPCs distintos
 if questName == "ShipQuest1" or questName == "ShipQuest2" then
 if index == 3 or index == 4 or (enemyName and (string.find(enemyName, "Steward") or string.find(enemyName, "Officer"))) then
 giverName = "Front Crew Quest Giver"
 elseif index == 1 or index == 2 or (enemyName and (string.find(enemyName, "Deckhand") or string.find(enemyName, "Engineer"))) then
 giverName = "Rear Crew Quest Giver"
 end
 end
 
 -- 1. Búsqueda directa en workspace.NPCs
 if giverName then
 local cf = Polar.World:FindNPC(giverName)
 if cf then return cf end
 end
 
 -- 2. Búsqueda exacta en Polar.Data.QuestInfo (con posición pos)
 if Polar.Data.QuestInfo then
 for _, qData in ipairs(Polar.Data.QuestInfo) do
 if (qData.q == questName or (qData.qName and qData.qName == questName)) and (not index or qData.ql == index or qData.index == index) then
 if qData.pos then return qData.pos end
 end
 end
 for _, qData in ipairs(Polar.Data.QuestInfo) do
 if qData.q == questName or (qData.qName and qData.qName == questName) then
 if qData.pos then return qData.pos end
 end
 end
 end
 
 -- 3. Posición de respaldo si el NPC aún no ha sido cargado por streaming
 if giverName and FallbackPositions and FallbackPositions[giverName] then
 return CFrame.new(FallbackPositions[giverName])
 end
 
 local islandName = Polar.Data.QuestToIsland[questName]
 if islandName then
 Polar.Teleport:ToIsland(islandName)
 if giverName then
 local cf = Polar.World:FindNPC(giverName)
 if cf then return cf end
 end
 end
 return nil
end

-- Bypass Global de Distancia no requiere hook metamethod (la teleportación física lo cubre al 100%)
local function InstallGlobalBypass()
 -- Sin hooks metamethod para máxima estabilidad en todos los ejecutores
end

local function BuyItem(action, arg1, arg2, npcName)
 InstallGlobalBypass()
 task.spawn(function()
 local char = LocalPlayer.Character
 local hrp = char and char:FindFirstChild("HumanoidRootPart")
 if not hrp then return end
 
 local oldCFrame = hrp.CFrame
 local npcCF = Polar.World:FindNPC(npcName)
 
 if npcCF then
 Polar.Teleport:To(npcCF * CFrame.new(0, 0, 3))
 task.wait(0.5)
 for _, v in ipairs(workspace:GetDescendants()) do
 if v:IsA("Model") and string.find(string.lower(v.Name), string.lower(npcName)) then
 for _, prompt in ipairs(v:GetDescendants()) do
 if prompt:IsA("ProximityPrompt") and fireproximityprompt then
 pcall(function() fireproximityprompt(prompt) end)
 end
 end
 end
 end
 task.wait(0.5)
 end
 
 pcall(function()
 if arg2 then CommF:InvokeServer(action, arg1, arg2)
 elseif arg1 then CommF:InvokeServer(action, arg1)
 else CommF:InvokeServer(action) end
 end)
 
 if npcCF then
 task.wait(0.5)
 Polar.Teleport:To(oldCFrame)
 end
 end)
end

-- Exportar funciones globales
getgenv().PolarBuyItem = BuyItem
getgenv().PolarBypassTeleport = function(cf) Polar.Teleport:To(cf) end
getgenv().PolarIsEnemyAlive = function(name) return Polar.World:IsEnemyAlive(name) end
getgenv().PolarNPCCache = Polar.Data.NPCCache
getgenv().PolarLevelQuests = Polar.Data.QuestInfo
getgenv().PolarBosses = Polar.Data.Bosses

-- ==================== COMPATIBILIDAD DE VARIABLES ====================
local SelectedWeaponType = "Melee" 
local AutoMasteryEnabled = false
local AutoMasteryItem = "Sword"
local AutoSkillsEnabled = false
local AutoFarmEnabled = false
local AutoFarmNearestEnabled = false
getgenv().PolarAutoFarmBossEnabled = false
getgenv().PolarAutoFarmAllBossesEnabled = false
getgenv().PolarBossWithQuest = false
getgenv().PolarLastBossCheckedIndex = 1
getgenv().PolarSelectedBossToFarm = getgenv().PolarSelectedBossToFarm or "Stone"
getgenv().PolarAutoMobLeaderEnabled = false
getgenv().PolarAutoSaberExpertEnabled = false
getgenv().PolarCurrentBotState = "IDLE"
local STATE_IDLE = "IDLE"
local STATE_FARMING = "FARMING"
local STATE_WAITING = "WAITING"
local STATE_GETTING_QUEST = "GETTING_QUEST"

local request_func = (http_request or request or (syn and syn.request) or (http and http.request) or (fluxus and fluxus.request))

local function SafeHttpGet(url)
 if request_func then
 local success, response = pcall(function()
 return request_func({
 Url = url,
 Method = "GET",
 Headers = {
 ["User-Agent"] = "Roblox"
 },
 Timeout = 2
 })
 end)
 if success and response and response.StatusCode == 200 then
 return response.Body
 end
 else
 local success, body = pcall(function()
 return game:HttpGet(url)
 end)
 if success then
 return body
 end
 end
 return nil
end

local bridgeUrl = getgenv().PolarBridgeURL or "http://127.0.0.1:3000"
task.spawn(function()
 if not getgenv().PolarBridgeURL then
 pcall(function()
 local configUrl = "https://raw.githubusercontent.com/polarzhub/polarhub/refs/heads/main/bridge_config.json"
 local rawConfig = SafeHttpGet(configUrl)
 if rawConfig then
 local decoded = game:GetService("HttpService"):JSONDecode(rawConfig)
 if decoded and decoded.bridgeUrl then
 bridgeUrl = decoded.bridgeUrl
 end
 end
 end)
 end
end)

local function CopyToClipboard(text)
 local setClipboard = setclipboard or toclipboard or (Clipboard and Clipboard.set)
 if setClipboard then
 pcall(setClipboard, text)
 end
end

local function GetServerFromBridge(queryType, placeId)
 local url = bridgeUrl .. "/get_server?type=" .. tostring(queryType) .. "&place_id=" .. tostring(placeId)
 local raw = SafeHttpGet(url)
 if raw then
 local success, result = pcall(function() return HttpService:JSONDecode(raw) end)
 if success and result and result.success then
 return result.jobId, result.placeId
 end
 end
 return nil
end

local function SendDiscordNotification(title, description, fields)
 task.spawn(function()
 pcall(function()
 local payload = {
 embed = {
 title = title,
 description = description,
 color = 378120,
 fields = fields or {},
 footer = "Polar Hub Notificaciones"
 }
 }
 local jsonPayload = HttpService:JSONEncode(payload)
 HttpService:PostAsync(bridgeUrl .. "/log_discord", jsonPayload, Enum.HttpContentType.ApplicationJson)
 end)
 end)
end

local function GetMainPlaceIdForCurrentSea()
 local placeId = game.PlaceId
 if placeId == 2753915549 then return 2753915549 end
 if placeId == 4442272000 or placeId == 79091703265657 or placeId == 4442272183 then return 4442272183 end
 if placeId == 7449423635 then return 7449423635 end
 
 local map = workspace:FindFirstChild("Map")
 if map then
 if map:FindFirstChild("Kingdom of Rose") or map:FindFirstChild("Green Zone") or map:FindFirstChild("Graveyard") or workspace:FindFirstChild("Factory") then
 return 4442272183
 elseif map:FindFirstChild("Port Town") or map:FindFirstChild("Turtle") or map:FindFirstChild("Sea Castle") or map:FindFirstChild("Floating Turtle") then
 return 7449423635
 end
 end
 
 if workspace:FindFirstChild("NPCs") then
 if workspace.NPCs:FindFirstChild("Area 1 Quest Giver") or workspace.NPCs:FindFirstChild("Zombie Quest Giver") or workspace.NPCs:FindFirstChild("Alchemist") or workspace.NPCs:FindFirstChild("Ship Quest Giver") then
 return 4442272183
 end
 end
 
 local data = LocalPlayer and LocalPlayer:FindFirstChild("Data")
 local lvl = data and data:FindFirstChild("Level") and data.Level.Value or 1
 if lvl >= 1500 then
 return 7449423635
 elseif lvl >= 700 then
 return 4442272183
 end
 
 return 2753915549
end

local serverHopCache = {}
local serverHopIndex = 1

TeleportService.TeleportInitFailed:Connect(function(player, teleportResult, errorMessage, placeId)
 if player == LocalPlayer then
 warn("[Polar Hub] Teletransporte falló: " .. tostring(teleportResult) .. " (" .. tostring(errorMessage) .. ")")
 if #serverHopCache > 0 and serverHopIndex < #serverHopCache then
 serverHopIndex = serverHopIndex + 1
 local nextServerId = serverHopCache[serverHopIndex]
 local targetPlaceId = placeId or GetMainPlaceIdForCurrentSea()
 warn("[Polar Hub] Reintentando automático con servidor alternativo (" .. tostring(serverHopIndex) .. "/" .. tostring(#serverHopCache) .. ")...")
 pcall(function()
 TeleportService:TeleportToPlaceInstance(targetPlaceId, nextServerId, LocalPlayer)
 end)
 end
 end
end)

local function ServerHop()
 local placeId = GetMainPlaceIdForCurrentSea()
 local servers = {}
 local url = "https://games.roblox.com/v1/games/" .. placeId .. "/servers/Public?sortOrder=Asc&limit=100"
 local success, result = pcall(function() return HttpService:JSONDecode(game:HttpGet(url)) end)
 if success and result and result.data then
 for _, v in ipairs(result.data) do
 if type(v) == "table" and v.playing and v.maxPlayers and v.playing >= 2 and v.playing < v.maxPlayers - 1 and v.id ~= game.JobId then
 table.insert(servers, v.id)
 end
 end
 end
 if #servers > 0 then
 local shuffled = {}
 while #servers > 0 do
 table.insert(shuffled, table.remove(servers, math.random(1, #servers)))
 end
 serverHopCache = shuffled
 serverHopIndex = 1
 pcall(function()
 TeleportService:TeleportToPlaceInstance(placeId, serverHopCache[1], LocalPlayer)
 end)
 end
end

local function ServerHopLowPlayers()
 local placeId = GetMainPlaceIdForCurrentSea()
 
 local bridgeJobId, bridgePlaceId = GetServerFromBridge("low_players", placeId)
 if bridgeJobId then
 warn("[Polar Hub] Servidor con pocos jugadores obtenido vía Python Bridge!")
 serverHopCache = { bridgeJobId }
 serverHopIndex = 1
 pcall(function()
 TeleportService:TeleportToPlaceInstance(bridgePlaceId or placeId, bridgeJobId, LocalPlayer)
 end)
 return
 end
 
 warn("[Polar Hub] Python Bridge no disponible. Usando escaneo Lua interno...")
 local serverList = {}
 local cursor = ""
 local attempts = 0
 while attempts < 5 do
 local url = "https://games.roblox.com/v1/games/" .. placeId .. "/servers/Public?sortOrder=Asc&limit=100"
 if cursor ~= "" then
 url = url .. "&cursor=" .. cursor
 end
 local success, result = pcall(function() return HttpService:JSONDecode(game:HttpGet(url)) end)
 if success and result and result.data then
 for _, v in ipairs(result.data) do
 if type(v) == "table" and v.playing and v.maxPlayers and v.id ~= game.JobId then
 if v.playing >= 2 and v.playing <= v.maxPlayers - 2 then
 table.insert(serverList, v)
 end
 end
 end
 if #serverList >= 20 or not result.nextPageCursor then
 break
 end
 cursor = result.nextPageCursor
 else
 break
 end
 attempts = attempts + 1
 task.wait(0.1)
 end
 
 if #serverList > 0 then
 table.sort(serverList, function(a, b)
 return a.playing < b.playing
 end)
 local cache = {}
 for _, s in ipairs(serverList) do
 table.insert(cache, s.id)
 end
 serverHopCache = cache
 serverHopIndex = 1
 pcall(function()
 TeleportService:TeleportToPlaceInstance(placeId, serverHopCache[1], LocalPlayer)
 end)
 else
 ServerHop()
 end
end

local function ServerHopBestPing()
 local placeId = GetMainPlaceIdForCurrentSea()
 
 local bridgeJobId, bridgePlaceId = GetServerFromBridge("best_ping", placeId)
 if bridgeJobId then
 warn("[Polar Hub] Servidor con mejor ping obtenido vía Python Bridge!")
 serverHopCache = { bridgeJobId }
 serverHopIndex = 1
 pcall(function()
 TeleportService:TeleportToPlaceInstance(bridgePlaceId or placeId, bridgeJobId, LocalPlayer)
 end)
 return
 end
 
 warn("[Polar Hub] Python Bridge no disponible. Usando escaneo Lua interno...")
 local serverList = {}
 local cursor = ""
 local attempts = 0
 while attempts < 5 do
 local url = "https://games.roblox.com/v1/games/" .. placeId .. "/servers/Public?sortOrder=Asc&limit=100"
 if cursor ~= "" then
 url = url .. "&cursor=" .. cursor
 end
 local success, result = pcall(function() return HttpService:JSONDecode(game:HttpGet(url)) end)
 if success and result and result.data then
 for _, v in ipairs(result.data) do
 if type(v) == "table" and v.playing and v.maxPlayers and v.id ~= game.JobId and v.ping then
 if v.playing >= 2 and v.playing <= v.maxPlayers - 2 then
 table.insert(serverList, v)
 end
 end
 end
 if #serverList >= 20 or not result.nextPageCursor then
 break
 end
 cursor = result.nextPageCursor
 else
 break
 end
 attempts = attempts + 1
 task.wait(0.1)
 end
 
 if #serverList > 0 then
 table.sort(serverList, function(a, b)
 return a.ping < b.ping
 end)
 local cache = {}
 for _, s in ipairs(serverList) do
 table.insert(cache, s.id)
 end
 serverHopCache = cache
 serverHopIndex = 1
 pcall(function()
 TeleportService:TeleportToPlaceInstance(placeId, serverHopCache[1], LocalPlayer)
 end)
 else
 ServerHop()
 end
end

local Sea1EnemyAliases = {
 {"chef", "bobby"},
 {"magma admiral", "magma general"},
 {"wysper", "sky warlord"},
 {"mob leader", "mob boss"},
 -- Sea 3 & Localization/Typo Aliases
 {"posessed mummy", "possessed mummy"},
 {"pirate millionaire", "pirata millonario"},
 {"pistol billionaire", "pistolero multimillonario"},
 {"dragon crew warrior", "guerrero de la tripulacion dragon"},
 {"dragon crew archer", "arquero de la tripulacion dragon"},
 {"forest pirate", "pirata del bosque"},
 {"mythological pirate", "pirata mitologico"},
 {"jungle pirate", "pirata de la jungla"},
 {"musketeer pirate", "pirata mosquetero"},
 {"reborn skeleton", "esqueleto renacido"},
 {"living zombie", "zombi viviente"},
 {"demonic soul", "alma demoniaca"},
 {"posessed mummy", "momia poseida"},
 {"peanut scout", "explorador de mani"},
 {"peanut president", "presidente de mani"},
 {"ice cream chef", "chef de helados"},
 {"ice cream commander", "comandante de helados"},
 {"cookie crafter", "creador de galletas"},
 {"cake guard", "guardia del pastel"},
 {"baking staff", "personal de panaderia"},
 {"head baker", "jefe panadero"},
 {"cocoa warrior", "guerrero del cacao"},
 {"chocolate bar battler", "luchador de barra de chocolate"},
 {"sweet thief", "ladron de dulces"},
 {"candy rebel", "rebelde de caramelo"},
 {"candy pirate", "pirata de caramelo"},
 {"snow demon", "demonio de nieve"},
 {"isle outlaw", "forajido de la isla"},
 {"island boy", "chico de la isla"},
 {"sun-kissed warrior", "guerrero bronceado"},
 {"isle champion", "campeon de la isla"},
 {"serpent hunter", "cazador de serpientes"},
 {"skull slayer", "asesino de calaveras"},
 {"reef bandit", "bandido del arrecife"},
 {"coral pirate", "pirata de coral"},
 {"sea chanter", "cantor del mar"},
 {"ocean prophet", "profeta del oceano"},
 {"high disciple", "alto discipulo"},
 {"grand devotee", "gran devoto"}
}

local function MatchEnemyName(npcName, targetName)
 if not npcName or not targetName then return false end
 if npcName == targetName then return true end
 local lowerNpc = string.lower(npcName)
 local lowerTarget = string.lower(targetName)
 if string.find(lowerNpc, lowerTarget, 1, true) then
 if lowerTarget == "gorilla" and string.find(lowerNpc, "king", 1, true) then return false end
 if lowerTarget == "bandit" and (string.find(lowerNpc, "desert", 1, true) or string.find(lowerNpc, "snow", 1, true) or string.find(lowerNpc, "sky", 1, true)) then return false end
 if lowerTarget == "prisoner" and (string.find(lowerNpc, "dangerous", 1, true) or string.find(lowerNpc, "ruthless", 1, true)) then return false end
 if lowerTarget == "warden" and (string.find(lowerNpc, "chief", 1, true) or string.find(lowerNpc, "ruthless", 1, true)) then return false end
 if lowerTarget == "pirate" and (string.find(lowerNpc, "galley", 1, true) or string.find(lowerNpc, "beautiful", 1, true)) then return false end
 return true
 end
 for _, pair in ipairs(Sea1EnemyAliases) do
 if (lowerTarget == pair[1] and string.find(lowerNpc, pair[2], 1, true))
 or (lowerTarget == pair[2] and string.find(lowerNpc, pair[1], 1, true))
 or (string.find(lowerTarget, pair[1], 1, true) and string.find(lowerNpc, pair[2], 1, true))
 or (string.find(lowerTarget, pair[2], 1, true) and string.find(lowerNpc, pair[1], 1, true)) then
 return true
 end
 end
 return false
end

local function GetCurrentTargetEnemyName()
 if getgenv().PolarAutoSaberExpertEnabled then return "Saber Expert" end
 if getgenv().PolarAutoMobLeaderEnabled then return "Mob Leader" end
 if AutoFarmNearestEnabled then return "NearestNPC" end
 if getgenv().PolarAutoFarmAllBossesEnabled then
 for _, b in ipairs(Polar.Data.Bosses) do
 if Polar.World:IsEnemyAlive(b.name) then return b.name end
 end
 if getgenv().PolarLastBossCheckedIndex > #Polar.Data.Bosses then
 ServerHop()
 return "Searching Bosses..."
 end
 return Polar.Data.Bosses[getgenv().PolarLastBossCheckedIndex].name
 end
 if getgenv().PolarAutoFarmBossEnabled then return getgenv().PolarSelectedBossToFarm end
 
 local bestQuest = Polar.Quest:GetBestQuest()
 return bestQuest and bestQuest.enemyName
end

local function EquipWeapon(targetHealthPercent)
 local char = LocalPlayer.Character
 if not char then return end
 
 local weaponToEquip = SelectedWeaponType
 if AutoMasteryEnabled and targetHealthPercent and targetHealthPercent < 20 then
 weaponToEquip = AutoMasteryItem
 end

 Polar.EquipTool(weaponToEquip, {
  unequipDifferent = true,
  exclude = { ["Fishing Rod"] = true },
  waitSec = 0.1,
 })
end

-- ==================== CEREBRO AUTO FARM CENTRAL ====================
local QuestTryCount = 0
task.spawn(function()
 while getgenv()._PolarCoreSessionId == myCoreSession do
 task.wait(0.1)
 local char = LocalPlayer.Character
 local hrp = char and char:FindFirstChild("HumanoidRootPart")
 local hum = char and char:FindFirstChild("Humanoid")
 if not hrp or not hum or hum.Health <= 0 then continue end
 
 local anyFarmActive = (AutoFarmEnabled and getgenv().PolarAutoFarmEnabled ~= false) or getgenv().PolarAutoFarmBossEnabled or getgenv().PolarAutoFarmAllBossesEnabled or getgenv().PolarAutoSaberExpertEnabled or getgenv().PolarAutoMobLeaderEnabled or AutoFarmNearestEnabled or getgenv().PolarAutoBonesEnabled or getgenv().PolarAutoDoughKingEnabled or getgenv().PolarAutoTyrant

 -- DECONFLICTION: If PolarMastery is active, it handles combat/farming exclusively without collision
 if getgenv().PolarMastery and (getgenv().PolarMastery.AutoBones or getgenv().PolarMastery.AutoFarm or getgenv().PolarMastery.AutoFarmBoss or getgenv().PolarMastery.AutoKillAllBosses) then
  task.wait(0.5)
  continue
 end

 -- DECONFLICTION: Allow seasonal Events module to temporarily yield Core AutoFarm cleanly
 if Polar.AutoFarmPaused then
  if Polar.Combat and type(Polar.Combat.ReleaseHover) == "function" then
   pcall(Polar.Combat.ReleaseHover, Polar.Combat, "core_farm")
  end
  local plat = workspace:FindFirstChild("PolarFarmPlat")
  if plat then plat:Destroy() end
  local hoverBv = hrp:FindFirstChild("Polar_PlayerHover")
  if hoverBv then hoverBv:Destroy() end
  Polar.Data.CurrentState = "PAUSED_" .. tostring(Polar.AutoFarmPaused)
  task.wait(0.4)
  continue
 end
 
 if not anyFarmActive then
 Polar.Data.CurrentState = "IDLE"
 getgenv().PolarCurrentBotState = "IDLE"
 local plat = workspace:FindFirstChild("PolarFarmPlat")
 if plat then plat:Destroy() end
 local hoverBv = hrp:FindFirstChild("Polar_PlayerHover")
 if hoverBv then hoverBv:Destroy() end
 task.wait(1)
 continue
 end

 -- 1. Asegurar plataforma base
 local plat = workspace:FindFirstChild("PolarFarmPlat")
 if not plat then
 plat = Instance.new("Part", workspace)
 plat.Name = "PolarFarmPlat"
 plat.Size = Vector3.new(15, 1, 15)
 plat.Anchored = true
 plat.Transparency = 1
 plat.CFrame = hrp.CFrame * CFrame.new(0, -3.5, 0)
 end

 -- 2. Determinar Objetivo Principal y Misión
 local targetEnemyName = nil
 local activeBossQuestData = nil
 local isHuntingBoss = getgenv().PolarAutoFarmAllBossesEnabled or getgenv().PolarAutoFarmBossEnabled or getgenv().PolarAutoSaberExpertEnabled or getgenv().PolarAutoMobLeaderEnabled
 local needsQuest = not (getgenv().PolarAutoSaberExpertEnabled or getgenv().PolarAutoMobLeaderEnabled or AutoFarmNearestEnabled)
 
 -- Resolver Objetivo
 if getgenv().PolarAutoSaberExpertEnabled then
 targetEnemyName = "Saber Expert"
 elseif getgenv().PolarAutoMobLeaderEnabled then
 targetEnemyName = "Mob Leader"
 elseif AutoFarmNearestEnabled then
 local minDist = math.huge
 local nearestName = nil
 if enemiesFolder then
 for _, npc in ipairs(enemiesFolder:GetChildren()) do
 local nHrp = npc:FindFirstChild("HumanoidRootPart")
 local nHum = GetValidHumanoid(npc)
 if nHrp and nHum and nHrp.Position.Y > -50000 then
 local d = (nHrp.Position - hrp.Position).Magnitude
 if d < minDist then
 minDist = d
 nearestName = npc.Name
 end
 end
 end
 end
 targetEnemyName = nearestName or "Searching Enemies..."
 elseif getgenv().PolarAutoFarmAllBossesEnabled then
 for _, b in ipairs(Polar.Data.Bosses) do
 if Polar.World:IsEnemyAlive(b.name) then
 targetEnemyName = b.name
 activeBossQuestData = b
 break
 end
 end
 if not targetEnemyName then
 if getgenv().PolarLastBossCheckedIndex > #Polar.Data.Bosses then
 ServerHop()
 targetEnemyName = "Searching Bosses..."
 else
 targetEnemyName = Polar.Data.Bosses[getgenv().PolarLastBossCheckedIndex].name
 activeBossQuestData = Polar.Data.Bosses[getgenv().PolarLastBossCheckedIndex]
 end
 end
 elseif getgenv().PolarAutoFarmBossEnabled then
 targetEnemyName = getgenv().PolarSelectedBossToFarm
 for _, b in ipairs(Polar.Data.Bosses) do
 if b.name == targetEnemyName then activeBossQuestData = b break end
 end
 else
 -- AutoFarm de Niveles
 local bestQuest = Polar.Quest:GetBestQuest()
 targetEnemyName = bestQuest and bestQuest.enemyName
 end
 
 -- Control de Misiones para Jefes
 if isHuntingBoss then
 if not getgenv().PolarBossWithQuest or (activeBossQuestData and not activeBossQuestData.q) then
 needsQuest = false
 end
 end
 
 if targetEnemyName == "Searching Bosses..." or targetEnemyName == "Searching Enemies..." or not targetEnemyName then
 Polar.Data.CurrentState = "IDLE"
 getgenv().PolarCurrentBotState = "IDLE"
 task.wait(1)
 continue
 end

 -- ==================== ESTADOS DE LA MÁQUINA DE AUTOFARM ====================
 if Polar.Data.CurrentState == "IDLE" then
 QuestTryCount = 0
 if needsQuest and not Polar.Quest:HasQuest() then
 Polar.Data.CurrentState = "GETTING_QUEST"
 getgenv().PolarCurrentBotState = "GETTING_QUEST"
 else
 Polar.Data.CurrentState = "FARMING"
 getgenv().PolarCurrentBotState = "FARMING"
 end
 end
 
 if Polar.Data.CurrentState == "GETTING_QUEST" then
 if Polar.Quest:HasQuest() then
 Polar.Data.CurrentState = "FARMING"
 getgenv().PolarCurrentBotState = "FARMING"
 continue
 end
 
 local bestQuest = Polar.Quest:GetBestQuest()
 local qData = activeBossQuestData or bestQuest
 
 -- Normalizar qData para dar soporte unificado a BossData y QuestData
 if qData then
 if not qData.qName and qData.q then
 qData.qName = qData.q
 end
 if not qData.index and qData.ql then
 qData.index = qData.ql
 end
 if not qData.enemyName and qData.name then
 qData.enemyName = qData.name
 end
 end
 
 if not qData or not qData.qName then
 Polar.Data.CurrentState = "FARMING"
 getgenv().PolarCurrentBotState = "FARMING"
 continue
 end
 
 local giverCF = Polar.World:GetQuestGiverCFrame(qData.qName, qData.index, qData.enemyName)
 
 if giverCF then
 if (hrp.Position - giverCF.Position).Magnitude > 15 then
 Polar.Teleport:To(giverCF)
 else
 hrp.CFrame = giverCF
 hrp.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
 task.wait(0.2)
 pcall(function() CommF:InvokeServer("StartQuest", qData.qName, qData.index) end)
 QuestTryCount = QuestTryCount + 1
 if QuestTryCount > 10 then
 Polar.Data.CurrentState = "FARMING"
 getgenv().PolarCurrentBotState = "FARMING"
 end
 task.wait(0.25)
 end
 else
 local islandName = Polar.Data.QuestToIsland[qData.qName]
 if islandName then
 Polar.Teleport:ToIsland(islandName)
 else
 Polar.Data.CurrentState = "FARMING"
 getgenv().PolarCurrentBotState = "FARMING"
 end
 end
 continue
 end
 
 if Polar.Data.CurrentState == "FARMING" then
 getgenv().PolarCurrentBotState = "FARMING"
 -- Abandonar misión incorrecta si es necesario
 if needsQuest then
 if Polar.Quest:HasQuest() then
 local currentQuestTarget = Polar.Quest:GetTargetEnemyNameFromQuest()
 local expectedTarget = activeBossQuestData and activeBossQuestData.name or (Polar.Quest:GetBestQuest() and Polar.Quest:GetBestQuest().enemyName)
 
 if currentQuestTarget and expectedTarget and not MatchEnemyName(currentQuestTarget, expectedTarget) and not MatchEnemyName(expectedTarget, currentQuestTarget) then
 pcall(function() CommF:InvokeServer("AbandonQuest") end)
 Polar.Data.CurrentState = "GETTING_QUEST"
 getgenv().PolarCurrentBotState = "GETTING_QUEST"
 QuestTryCount = 0
 task.wait(0.4)
 continue
 end
 else
 Polar.Data.CurrentState = "GETTING_QUEST"
 getgenv().PolarCurrentBotState = "GETTING_QUEST"
 QuestTryCount = 0
 continue
 end
 end

 -- Buscar enemigo
 local firstNPC = nil
 local minDist = math.huge
 
 if enemiesFolder then
 for _, npc in ipairs(enemiesFolder:GetChildren()) do
 if MatchEnemyName(npc.Name, targetEnemyName) then
 local nHrp = npc:FindFirstChild("HumanoidRootPart")
 local nHum = GetValidHumanoid(npc)
 if nHrp and nHum and nHrp.Position.Y > -50000 then
 local d = (nHrp.Position - hrp.Position).Magnitude
 if d < minDist then
 minDist = d
 firstNPC = npc
 end
 end
 end
 end
 end
 
 if firstNPC then
 local nHrp = firstNPC:FindFirstChild("HumanoidRootPart")
 local targetCF = nHrp.CFrame * CFrame.new(0, isHuntingBoss and 18 or 12, 0)
 
 -- Ancla BodyVelocity unificada para que el jugador flote sin caer ni pelear con otros modulos
 if Polar.Combat and type(Polar.Combat.AcquireHover) == "function" then
  Polar.Combat:AcquireHover(hrp, { owner = "core_farm" })
 else
  local hoverBv = hrp:FindFirstChild("Polar_PlayerHover")
  if not hoverBv then
   hoverBv = Instance.new("BodyVelocity")
   hoverBv.Name = "Polar_PlayerHover"
   hoverBv.MaxForce = Vector3.new(1e9, 1e9, 1e9)
   hoverBv.Velocity = Vector3.new(0, 0, 0)
   hoverBv.Parent = hrp
  else
   hoverBv.Velocity = Vector3.new(0, 0, 0)
  end
 end
 
 plat.CFrame = targetCF * CFrame.new(0, -3.5, 0)
 plat.CanCollide = true
 
 local distToTarget = (hrp.Position - targetCF.Position).Magnitude
 if distToTarget > 15 then
 Polar.Teleport:To(targetCF)
 else
 -- Fijar firmemente la posición en el aire mirando hacia el NPC
 hrp.CFrame = CFrame.lookAt(targetCF.Position, nHrp.Position)
 hrp.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
 hrp.AssemblyAngularVelocity = Vector3.new(0, 0, 0)
 end
 
 -- Congelar enemigo principal
 local oHum = GetValidHumanoid(firstNPC)
 if oHum then oHum.WalkSpeed = 0 oHum.JumpPower = 0 end
 
 local primaryBv = nHrp:FindFirstChild("Polar_AntiGlitch")
 if not primaryBv then
 primaryBv = Instance.new("BodyVelocity")
 primaryBv.Name = "Polar_AntiGlitch"
 primaryBv.MaxForce = Vector3.new(math.huge, math.huge, math.huge)
 primaryBv.Velocity = Vector3.new(0, 0, 0)
 primaryBv.Parent = nHrp
 end
 
 -- Agrupar otros enemigos cercanos
 if not isHuntingBoss then
 local broughtCount = 1
 for _, npc in ipairs(enemiesFolder:GetChildren()) do
 if npc ~= firstNPC and MatchEnemyName(npc.Name, targetEnemyName) then
 local tHrp = npc:FindFirstChild("HumanoidRootPart")
 local tHum = GetValidHumanoid(npc)
 if tHrp and tHum then
 pcall(function()
 if setsimulationradius then setsimulationradius(math.huge, math.huge)
 elseif sethiddenproperty then sethiddenproperty(LocalPlayer, "SimulationRadius", math.huge) end
 end)
 
 if (tHrp.Position - nHrp.Position).Magnitude <= 350 then
 if broughtCount < 6 then
 broughtCount = broughtCount + 1
 
 local secBv = tHrp:FindFirstChild("Polar_AntiGlitch")
 if not secBv then
 secBv = Instance.new("BodyVelocity")
 secBv.Name = "Polar_AntiGlitch"
 secBv.MaxForce = Vector3.new(math.huge, math.huge, math.huge)
 secBv.Velocity = Vector3.new(0, 0, 0)
 secBv.Parent = tHrp
 end
 
 for _, part in ipairs(npc:GetDescendants()) do
 if part:IsA("BasePart") then part.CanCollide = false end
 end
 tHrp.CFrame = nHrp.CFrame
 tHrp.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
 tHum.WalkSpeed = 0
 tHum.JumpPower = 0
 tHum.PlatformStand = true
 end
 end
 end
 end
 end
 end
 else
 Polar.Data.CurrentState = "WAITING"
 getgenv().PolarCurrentBotState = "WAITING"
 end
 end
 
 if Polar.Data.CurrentState == "WAITING" then
 getgenv().PolarCurrentBotState = "WAITING"
 -- Verificar reaparición
 local enemySpawned = false
 if enemiesFolder then
 for _, npc in ipairs(enemiesFolder:GetChildren()) do
 if MatchEnemyName(npc.Name, targetEnemyName) then
 local nHrp = npc:FindFirstChild("HumanoidRootPart")
 local nHum = GetValidHumanoid(npc)
 if nHrp and nHum and nHrp.Position.Y > -50000 then
 enemySpawned = true
 break
 end
 end
 end
 end
 
 if enemySpawned then
 Polar.Data.CurrentState = "FARMING"
 getgenv().PolarCurrentBotState = "FARMING"
 else
 local spawnPos = Polar.World:GetEnemySpawnPosition(targetEnemyName)
 if spawnPos then
 local targetCF = CFrame.new(spawnPos) * CFrame.new(0, 30, 0)
 plat.CFrame = targetCF
 if (hrp.Position - targetCF.Position).Magnitude > 20 then
 Polar.Teleport:To(targetCF * CFrame.new(0, 3.5, 0))
 else
 hrp.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
 task.wait(1)
 if getgenv().PolarAutoFarmAllBossesEnabled then
 if not Polar.World:IsEnemyAlive(targetEnemyName) then
 getgenv().PolarLastBossCheckedIndex = getgenv().PolarLastBossCheckedIndex + 1
 Polar.Data.CurrentState = "IDLE"
 getgenv().PolarCurrentBotState = "IDLE"
 end
 end
 end
 else
 -- Si no se encuentra el spawn, volar a la isla para que spawnee
 local bestQuest = Polar.Quest:GetBestQuest()
 local islandName = activeBossQuestData and activeBossQuestData.island or (bestQuest and bestQuest.island)
 if islandName then
 Polar.Teleport:ToIsland(islandName)
 end
 end
 end
 end
 end
end)



-- ==================== POLAR UNCONSTRAINED CUSTOM COMBAT ENGINE ====================
local FastAttackRange = 65
local FastAttackCombo = 1

task.spawn(function()
	while getgenv()._PolarCoreSessionId == myCoreSession do
		local anyNamedFarmActive = (AutoFarmEnabled and getgenv().PolarAutoFarmEnabled ~= false)
			or getgenv().PolarAutoFarmBossEnabled
			or getgenv().PolarAutoFarmAllBossesEnabled
			or getgenv().PolarAutoSaberExpertEnabled
			or getgenv().PolarAutoMobLeaderEnabled
		local anyFarmActive = anyNamedFarmActive
			or AutoFarmNearestEnabled
			or getgenv().PolarAutoBonesEnabled
			or getgenv().PolarAutoDoughKingEnabled
			or getgenv().PolarAutoTyrant
			or getgenv().PolarFastAttackEnabled

		-- DECONFLICTION: If PolarMastery is active, it handles M1 and skill attacks exclusively
		if getgenv().PolarMastery and (getgenv().PolarMastery.AutoBones or getgenv().PolarMastery.AutoFarm or getgenv().PolarMastery.AutoFarmBoss or getgenv().PolarMastery.AutoKillAllBosses) then
			task.wait(0.3)
			continue
		end

		if Polar.AutoFarmPaused then
			task.wait(0.3)
			continue
		end

		if not anyFarmActive then
			task.wait(0.25)
			continue
		end

		local combat = (Polar and Polar.Combat) or getgenv().PolarCombat
		local pm = getgenv().PolarMastery
		local delay = 0
		if combat and combat.FastAttackDelay ~= nil then
			delay = combat.FastAttackDelay
		elseif pm and pm.FastAttackDelay ~= nil then
			delay = pm.FastAttackDelay
		end

		local char = LocalPlayer.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		local hum = GetValidHumanoid(char)
		if not hrp or not hum or hum.Health <= 0 then
			task.wait(0.05)
			continue
		end

		-- 1. Auto-Equipar Arma Válida (Melee, Sword, Blox Fruit)
		local currentTool = char:FindFirstChildOfClass("Tool")
		local validWeapons = {["Melee"]=true, ["Sword"]=true, ["Blox Fruit"]=true, ["Gun"]=true}
		if not currentTool or not validWeapons[currentTool.ToolTip] or currentTool.Name == "Fishing Rod" then
			EquipWeapon(100)
			currentTool = char:FindFirstChildOfClass("Tool")
		end

		if not currentTool or not validWeapons[currentTool.ToolTip] or currentTool.Name == "Fishing Rod" then
			task.wait(0.05)
			continue
		end

		local filterByName = anyNamedFarmActive and not AutoFarmNearestEnabled
		local targetEnemyName = filterByName and GetCurrentTargetEnemyName() or nil
		local targetMob = nil
		local targetPart = nil
		local minDist = FastAttackRange

		if enemiesFolder then
			for _, npc in ipairs(enemiesFolder:GetChildren()) do
				if filterByName and targetEnemyName and targetEnemyName ~= "NearestNPC" and targetEnemyName ~= "Searching Bosses..." and not MatchEnemyName(npc.Name, targetEnemyName) then
					continue
				end

				local nHrp = npc:FindFirstChild("HumanoidRootPart")
				local nHum = GetValidHumanoid(npc)
				local ff = npc:FindFirstChildOfClass("ForceField")

				if nHrp and nHum and not ff then
					local dist = (nHrp.Position - hrp.Position).Magnitude
					if dist <= minDist then
						minDist = dist
						targetMob = npc
						if combat then
							targetPart = combat:GetValidHitPart(npc)
						else
							targetPart = npc:FindFirstChild("Head") or npc:FindFirstChild("UpperTorso") or nHrp
						end
					end
				end
			end
		end

		if targetMob and targetPart then
			if combat then
				combat:ExecuteAttack(targetMob, targetPart, { delay = delay })
			end
			if delay > 0 then
				task.wait(delay)
			else
				RunService.Heartbeat:Wait()
			end
		else
			task.wait(0.04)
		end
	end
end)

-- ==================== AUTO CHEST ====================
local AutoChestEnabled = false
task.spawn(function()
 while getgenv()._PolarCoreSessionId == myCoreSession do
 if not AutoChestEnabled then
 task.wait(1)
 continue
 end
 task.wait(1)
 if AutoChestEnabled then
 local char = LocalPlayer.Character
 local hrp = char and char:FindFirstChild("HumanoidRootPart")
 if hrp then
 local chests = {}
 for _, v in ipairs(workspace:GetDescendants()) do
 if string.find(v.Name, "Chest") and v:IsA("BasePart") and v:FindFirstChild("TouchInterest") then
 table.insert(chests, v)
 end
 end
 
 if #chests > 0 then
 table.sort(chests, function(a, b)
 return (hrp.Position - a.Position).Magnitude < (hrp.Position - b.Position).Magnitude
 end)
 
 for _, chest in ipairs(chests) do
 if not AutoChestEnabled then break end
 if chest and chest.Parent and chest:FindFirstChild("TouchInterest") then
 local chestCF = chest.CFrame
 local dist = (hrp.Position - chestCF.Position).Magnitude
 if dist > 15 then
 Polar.Teleport:To(chestCF)
 else
 hrp.CFrame = chestCF
 end
 task.wait(0.2)
 if firetouchinterest and chest:FindFirstChild("TouchInterest") then
 firetouchinterest(hrp, chest, 0)
 task.wait(0.01)
 firetouchinterest(hrp, chest, 1)
 end
 task.wait(0.2)
 end
 end
 end
 end
 end
 end
end)

-- ==================== AUTO STATS / HAKI ====================
local AutoStatsEnabled = false
local activeStats = {}

task.spawn(function()
 while getgenv()._PolarCoreSessionId == myCoreSession do
 if not AutoStatsEnabled then
 task.wait(1)
 continue
 end
 task.wait(1)
 if AutoStatsEnabled and CommF and #activeStats > 0 then
 local data = LocalPlayer:FindFirstChild("Data")
 local points = data and data:FindFirstChild("Points")
 if points and points.Value > 0 then
 local pts = points.Value
 local n = #activeStats
 local base = math.floor(pts / n)
 local rem = pts % n
 
 for i, statName in ipairs(activeStats) do
 local add = base
 if i <= rem then add = add + 1 end
 if add > 0 then
 pcall(function() CommF:InvokeServer("AddPoint", statName, add) end)
 task.wait(0.2)
 end
 end
 end
 end
 end
end)

-- FIX #1: getgenv().PolarAutoMobLeaderEnabled y getgenv().PolarAutoSaberExpertEnabled ya están declaradas arriba (línea ~498)
-- NOTA: AutoSaberRunning, GlobalPhase1Solved y MaxSaberPhaseReached se declaran en sea1.lua


-- ==================== UTILS ====================

local function ResolveLocationByName(islandName)
 local origin = workspace:FindFirstChild("_WorldOrigin")
 local locs = origin and origin:FindFirstChild("Locations")
 if not locs or not islandName then return nil end
 local best = nil
 local bestDist = -1
 for _, v in ipairs(locs:GetChildren()) do
  if v.Name == islandName and v:IsA("BasePart") and (v.Position.Y > -900 or v.Name == "Submerged Island" or v.Name == "Hydra Island") then
   if v.Position.Magnitude > bestDist then
    best = v
    bestDist = v.Position.Magnitude
   end
  end
 end
 return best
end

local function ScanIslands()
 local islands = {}
 local added = {}
 local origin = workspace:FindFirstChild("_WorldOrigin")
 local locs = origin and origin:FindFirstChild("Locations")
 if locs then
  for _, v in ipairs(locs:GetChildren()) do
   local lower = string.lower(v.Name)
   if v:IsA("BasePart") and lower ~= "sea" and (v.Position.Y > -900 or v.Name == "Submerged Island" or v.Name == "Hydra Island") and not added[v.Name] then
    table.insert(islands, v.Name)
    added[v.Name] = true
   end
  end
 end
 if #islands == 0 then table.insert(islands, "None") end
 table.sort(islands)
 return islands
end

local sAct, sVal, iJ, ncl, walkWaterEnabled = false, 16, false, false, false
RunService.Heartbeat:Connect(function()
 if sAct then
 local char = LocalPlayer.Character
 local hum = char and char:FindFirstChild("Humanoid")
 if hum and hum.MoveDirection.Magnitude > 0 then char:TranslateBy(hum.MoveDirection * (sVal / 55)) end
 end
end)
UserInputService.JumpRequest:Connect(function()
 if iJ then
 local char = LocalPlayer.Character
 local hum = char and char:FindFirstChild("Humanoid")
 if hum then hum:ChangeState(Enum.HumanoidStateType.Jumping) end
 end
end)
RunService.Stepped:Connect(function()
 if ncl then
 local char = LocalPlayer.Character
 if char then for _, v in ipairs(char:GetChildren()) do if v:IsA("BasePart") then v.CanCollide = false end end end
 end
end)
local waterPart = nil
RunService.RenderStepped:Connect(function()
 if walkWaterEnabled then
 local char = LocalPlayer.Character
 local hrp = char and char:FindFirstChild("HumanoidRootPart")
 if hrp and hrp.Position.Y >= 9.5 and hrp.AssemblyLinearVelocity.Y <= 0 then
 if not waterPart then
 waterPart = Instance.new("Part", workspace)
 waterPart.Name = "Polar_Water"
 waterPart.Size, waterPart.Transparency, waterPart.Anchored, waterPart.CanQuery = Vector3.new(30, 1, 30), 1, true, false
 end
 waterPart.CFrame = CFrame.new(hrp.Position.X, 9.2, hrp.Position.Z)
 elseif waterPart then waterPart.CFrame = CFrame.new(0, -5000, 0) end
 elseif waterPart then waterPart:Destroy() waterPart = nil end
end)


-- ==================== WIND UI CONSTRUCCION ====================
-- (Pestañas ya instanciadas arriba de forma blindada para garantizar que la interfaz se muestre de inmediato)

-- Exportar funciones utilitarias de core.lua para sea.lua
-- Nota: PolarBypassTeleport y PolarIsEnemyAlive ya están exportados correctamente en líneas 788-789
getgenv().PolarBuyItem = BuyItem



-- ===== TAB HOME / FARM (ADVANCED AUTO MASTERY & ONYX SYSTEM) =====
if setidentity then pcall(setidentity, 8) end
if setthreadidentity then pcall(setthreadidentity, 8) end

-- Cargar motor de combate (recarga fresco si PolarForceRemote esta activo)
local PolarCombat = (not getgenv().PolarForceRemote) and getgenv().PolarCombat or nil
if not PolarCombat and getgenv().PolarCombat and type(getgenv().PolarCombat.ReleaseHover) == "function" then
	pcall(function() getgenv().PolarCombat:ReleaseHover() end)
end
if not PolarCombat and type(getgenv().PolarLoadScript) == "function" then
	pcall(function()
		local ok, res = getgenv().PolarLoadScript("polar_custom_combat.lua")
		if ok then PolarCombat = res or getgenv().PolarCombat end
	end)
end
if not PolarCombat then
	pcall(function()
		if isfile and isfile("polar_custom_combat.lua") then
			PolarCombat = loadstring(readfile("polar_custom_combat.lua"))()
		end
	end)
end
if not PolarCombat then
	pcall(function()
		local base = getgenv().PolarBaseURL or "https://raw.githubusercontent.com/polarzhub/polarhub/refs/heads/main/"
		local buster = getgenv().PolarCacheBuster or ("?t=" .. tostring(os.time()))
		PolarCombat = loadstring(game:HttpGet(base .. "polar_custom_combat.lua" .. buster))()
	end)
end
if PolarCombat then
	Polar.Combat = PolarCombat
	getgenv().PolarCombat = PolarCombat
end

-- Cargar motor de Auto Mastery (recarga fresco si PolarForceRemote esta activo)
local PolarMastery = (not getgenv().PolarForceRemote) and getgenv().PolarMastery or nil
if not PolarMastery and getgenv().PolarMastery and type(getgenv().PolarMastery.StopAll) == "function" then
	pcall(function() getgenv().PolarMastery:StopAll() end)
end
if not PolarMastery and type(getgenv().PolarLoadScript) == "function" then
	pcall(function()
		local ok, res = getgenv().PolarLoadScript("polar_mastery.lua")
		if ok then PolarMastery = res or getgenv().PolarMastery end
	end)
end
if not PolarMastery then
	pcall(function()
		if isfile and isfile("polar_mastery.lua") then
			PolarMastery = loadstring(readfile("polar_mastery.lua"))()
		end
	end)
end
if not PolarMastery then
	pcall(function()
		local base = getgenv().PolarBaseURL or "https://raw.githubusercontent.com/polarzhub/polarhub/refs/heads/main/"
		local buster = getgenv().PolarCacheBuster or ("?t=" .. tostring(os.time()))
		PolarMastery = loadstring(game:HttpGet(base .. "polar_mastery.lua" .. buster))()
	end)
end
if not PolarMastery then
	PolarMastery = getgenv().PolarMastery or {}
end

-- ==================== COLUMNA 1: MAIN FARM & AUTO BONES ====================
local SecMainFarm = TabHome:AddSection("Main Farm")

SecMainFarm:AddDropdown({
	Name = "Farm Method",
	Options = {"Quest", "Nearest"},
	Default = PolarMastery.FarmMethod or "Quest",
	Callback = function(Value)
		if PolarMastery then PolarMastery.FarmMethod = Value end
	end
})

SecMainFarm:AddDropdown({
	Name = "Quest Farm Mode",
	Options = {"Double Quest", "Normal"},
	Default = PolarMastery.QuestFarmMode or "Double Quest",
	Callback = function(Value)
		if PolarMastery then PolarMastery.QuestFarmMode = Value end
	end
})

SecMainFarm:AddSlider({
	Name = "Nearest (Distance)",
	Min = 100,
	Max = 3000,
	Default = PolarMastery.NearestDistance or 1500,
	Callback = function(Value)
		if PolarMastery then PolarMastery.NearestDistance = Value end
	end
})

Polar.Registry:BindSlider(SecMainFarm, {
	Name = "Fast Attack Delay",
	Min = 0.00,
	Max = 0.25,
	Default = (PolarMastery and PolarMastery.FastAttackDelay ~= nil and PolarMastery.FastAttackDelay) or 0.00,
	Step = 0.01,
	Decimals = 2,
	Suffix = "s",
	Callback = function(Value)
		if PolarMastery then PolarMastery.FastAttackDelay = Value end
		local combat = (Polar and Polar.Combat) or getgenv().PolarCombat
		if combat then combat.FastAttackDelay = Value end
	end
}, "PolarMastery.FastAttackDelay")

Polar.Registry:BindSlider(SecMainFarm, {
	Name = "Hover Height",
	Min = 4.0,
	Max = 24.0,
	Default = (PolarMastery and PolarMastery.HoverHeight) or 16.5,
	Step = 0.5,
	Decimals = 1,
	Callback = function(Value)
		if PolarMastery then PolarMastery.HoverHeight = Value end
		local combat = (Polar and Polar.Combat) or getgenv().PolarCombat
		if combat then combat.HoverHeight = Value end
	end
}, "PolarMastery.HoverHeight")

Polar.Registry:BindToggle(SecMainFarm, {
	Name = "Auto Farm",
	Default = false,
	Callback = function(Value)
		AutoFarmEnabled = Value
		getgenv().PolarAutoFarmEnabled = Value
		getgenv().PolarFastAttackEnabled = Value
		if PolarMastery then
			if Value then
				PolarMastery.AutoBones = false
				PolarMastery.AutoFarmBoss = false
				PolarMastery.AutoFarm = true
			else
				PolarMastery:StopAll()
			end
		end
	end
}, "PolarMastery.AutoFarm")

Polar.Registry:BindToggle(SecMainFarm, {
	Name = "Take Quest",
	Desc = "Accept Quest for Bones/Cakes",
	Default = true,
	Callback = function(Value)
		if PolarMastery then PolarMastery.TakeQuest = Value end
	end
}, "PolarMastery.TakeQuest")

Polar.Registry:BindToggle(SecMainFarm, {
	Name = "Auto Bones",
	Default = false,
	Callback = function(Value)
		getgenv().PolarAutoBonesEnabled = Value
		getgenv().PolarFastAttackEnabled = Value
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
}, "PolarMastery.AutoBones")

Polar.Registry:BindToggle(SecMainFarm, {
	Name = "Enable Mastery",
	Default = true,
	Callback = function(Value)
		AutoMasteryEnabled = Value
		if PolarMastery then PolarMastery.EnableMastery = Value end
	end
}, "PolarMastery.EnableMastery")

SecMainFarm:AddSlider({
	Name = "Health Mob%",
	Min = 5,
	Max = 90,
	Default = PolarMastery.HealthMobThreshold or 25,
	Callback = function(Value)
		if PolarMastery then PolarMastery.HealthMobThreshold = Value end
	end
})

Polar.Registry:BindSlider(SecMainFarm, {
	Name = "Tween Speed",
	Min = 50,
	Max = 250,
	Default = math.clamp((Polar.Teleport and Polar.Teleport.TweenSpeed) or getgenv().PolarTweenSpeed or 175, 50, 250),
	Step = 5,
	Callback = function(Value)
		if Polar.Teleport then Polar.Teleport.TweenSpeed = Value end
		getgenv().PolarTweenSpeed = Value
	end
}, "Polar.Teleport.TweenSpeed")

SecMainFarm:AddDropdown({
	Name = "Primary Weapon",
	Options = {"Melee", "Sword", "Blox Fruit", "Gun"},
	Default = PolarMastery.PrimaryWeapon or "Melee",
	Callback = function(Value)
		SelectedWeaponType = Value
		if PolarMastery then PolarMastery.PrimaryWeapon = Value end
	end
})

SecMainFarm:AddDropdown({
	Name = "Mastery Target",
	Options = {"Blox Fruit", "Sword", "Gun", "Melee"},
	Default = PolarMastery.MasteryTarget or "Blox Fruit",
	Callback = function(Value)
		AutoMasteryItem = Value
		if PolarMastery then PolarMastery.MasteryTarget = Value end
	end
})

-- ==================== COLUMNA 2: SKILLS SETTINGS ====================
local SecSkills = TabHome:AddSection("Skills Settings")

SecSkills:AddSlider({
	Name = "Z Hold Time",
	Min = 0.0,
	Max = 5.0,
	Default = (PolarMastery.HoldTimes and PolarMastery.HoldTimes.Z) or 0.8,
	Step = 0.1,
	Decimals = 1,
	Suffix = "s",
	Callback = function(Value)
		if PolarMastery and PolarMastery.HoldTimes then
			PolarMastery.HoldTimes.Z = Value
		end
	end
})

SecSkills:AddSlider({
	Name = "X Hold Time",
	Min = 0.0,
	Max = 5.0,
	Default = (PolarMastery.HoldTimes and PolarMastery.HoldTimes.X) or 3.8,
	Step = 0.1,
	Decimals = 1,
	Suffix = "s",
	Callback = function(Value)
		if PolarMastery and PolarMastery.HoldTimes then
			PolarMastery.HoldTimes.X = Value
		end
	end
})

SecSkills:AddSlider({
	Name = "C Hold Time",
	Min = 0.0,
	Max = 5.0,
	Default = (PolarMastery.HoldTimes and PolarMastery.HoldTimes.C) or 0.0,
	Step = 0.1,
	Decimals = 1,
	Suffix = "s",
	Callback = function(Value)
		if PolarMastery and PolarMastery.HoldTimes then
			PolarMastery.HoldTimes.C = Value
		end
	end
})

SecSkills:AddSlider({
	Name = "V Hold Time",
	Min = 0.0,
	Max = 5.0,
	Default = (PolarMastery.HoldTimes and PolarMastery.HoldTimes.V) or 0.0,
	Step = 0.1,
	Decimals = 1,
	Suffix = "s",
	Callback = function(Value)
		if PolarMastery and PolarMastery.HoldTimes then
			PolarMastery.HoldTimes.V = Value
		end
	end
})

SecSkills:AddSlider({
	Name = "F Hold Time",
	Min = 0.0,
	Max = 5.0,
	Default = (PolarMastery.HoldTimes and PolarMastery.HoldTimes.F) or 0.0,
	Step = 0.1,
	Decimals = 1,
	Suffix = "s",
	Callback = function(Value)
		if PolarMastery and PolarMastery.HoldTimes then
			PolarMastery.HoldTimes.F = Value
		end
	end
})

SecSkills:AddSlider({
	Name = "Blox Fruit Skill Delay",
	Min = 0.0,
	Max = 2.0,
	Default = (PolarMastery.SkillDelays and PolarMastery.SkillDelays.BloxFruit) or 0.0,
	Step = 0.1,
	Decimals = 1,
	Suffix = "s",
	Callback = function(Value)
		if PolarMastery and PolarMastery.SkillDelays then
			PolarMastery.SkillDelays.BloxFruit = Value
		end
	end
})

SecSkills:AddSlider({
	Name = "Melee Skill Delay",
	Min = 0.0,
	Max = 2.0,
	Default = (PolarMastery.SkillDelays and PolarMastery.SkillDelays.Melee) or 0.0,
	Step = 0.1,
	Decimals = 1,
	Suffix = "s",
	Callback = function(Value)
		if PolarMastery and PolarMastery.SkillDelays then
			PolarMastery.SkillDelays.Melee = Value
		end
	end
})

SecSkills:AddSlider({
	Name = "Sword Skill Delay",
	Min = 0.0,
	Max = 2.0,
	Default = (PolarMastery.SkillDelays and PolarMastery.SkillDelays.Sword) or 0.0,
	Step = 0.1,
	Decimals = 1,
	Suffix = "s",
	Callback = function(Value)
		if PolarMastery and PolarMastery.SkillDelays then
			PolarMastery.SkillDelays.Sword = Value
		end
	end
})

SecSkills:AddSlider({
	Name = "Gun Skill Delay",
	Min = 0.0,
	Max = 2.0,
	Default = (PolarMastery.SkillDelays and PolarMastery.SkillDelays.Gun) or 0.0,
	Step = 0.1,
	Decimals = 1,
	Suffix = "s",
	Callback = function(Value)
		if PolarMastery and PolarMastery.SkillDelays then
			PolarMastery.SkillDelays.Gun = Value
		end
	end
})

-- ==================== BOSS HUNTER ====================
local SecBossFarm = TabHome:AddSection("Boss Hunter")
Polar.SecBossFarm = SecBossFarm

local bossList = {"Stone", "Hydra Leader", "Kilo Admiral", "Captain Elephant", "Beautiful Pirate", "Cake Queen", "Longma"}
local defaultBoss = (PolarMastery and PolarMastery.SelectedBoss) or (Polar.Data and Polar.Data.Bosses and Polar.Data.Bosses[1] and Polar.Data.Bosses[1].name) or "Stone"
getgenv().PolarSelectedBossToFarm = defaultBoss
if PolarMastery then PolarMastery.SelectedBoss = defaultBoss end

local BossDropdown = SecBossFarm:AddDropdown({
	Name = "Select Boss",
	Options = bossList,
	Default = defaultBoss,
	Callback = function(Value)
		getgenv().PolarSelectedBossToFarm = Value
		if PolarMastery then PolarMastery.SelectedBoss = Value end
		if Polar.UpdateBossHunterStatus then
			Polar.UpdateBossHunterStatus(Value)
		end
	end
})
Polar.BossDropdown = BossDropdown

local BossStatusBar = SecBossFarm:AddParagraph({
	Title = "Estado: Stone",
	Text = "Consultando estado..."
})
Polar.BossStatusBar = BossStatusBar

function Polar.SetBossList(bossOptions, defaultBossChoice)
	if type(bossOptions) ~= "table" or #bossOptions == 0 then return end
	local chosen = defaultBossChoice or bossOptions[1]
	if Polar.BossDropdown then
		pcall(function()
			if Polar.BossDropdown.Refresh then
				Polar.BossDropdown:Refresh(bossOptions, chosen)
			elseif Polar.BossDropdown.SetValues then
				Polar.BossDropdown:SetValues(bossOptions)
				if Polar.BossDropdown.Set then Polar.BossDropdown:Set(chosen) end
			end
		end)
	end
	getgenv().PolarSelectedBossToFarm = chosen
	if PolarMastery then PolarMastery.SelectedBoss = chosen end
	if Polar.UpdateBossHunterStatus then
		pcall(function() Polar.UpdateBossHunterStatus(chosen) end)
	end
end

function Polar.UpdateBossHunterStatus(bossName)
	local target = bossName or (Polar.BossDropdown and Polar.BossDropdown.GetValue and Polar.BossDropdown:GetValue()) or getgenv().PolarSelectedBossToFarm or (PolarMastery and PolarMastery.SelectedBoss) or "Stone"
	if not Polar.BossStatusBar then return end
	local BS = Polar.BossSystem
	if not BS or not BS.GetBossStatusInfo then return end

	local info = BS.GetBossStatusInfo(target)
	if not info then return end

	if info.status == "ALIVE" then
		Polar.BossStatusBar:SetTitle("Estado: " .. target)
		Polar.BossStatusBar:SetDesc(string.format("[Vivo] (%d%% HP) | Isla: %s", info.hpPercent or 100, info.island or "Desconocida"))
	elseif info.status == "DEAD" then
		if info.remainingSeconds and info.remainingSeconds > 0 then
			local m = math.floor(info.remainingSeconds / 60)
			local s = info.remainingSeconds % 60
			Polar.BossStatusBar:SetTitle("Estado: " .. target)
			Polar.BossStatusBar:SetDesc(string.format("[Muerto] Faltan: %02d:%02d (%d min %d s)\nIsla: %s", m, s, m, s, info.island or "Desconocida"))
		else
			Polar.BossStatusBar:SetTitle("Estado: " .. target)
			Polar.BossStatusBar:SetDesc(string.format("[Muerto] Faltan: %s\nIsla: %s", tostring(info.timerText or "00:00"), info.island or "Desconocida"))
		end
	else
		Polar.BossStatusBar:SetTitle("Estado: " .. target)
		Polar.BossStatusBar:SetDesc(string.format("[Listo] Listo para aparecer | Faltan: 0s\nIsla: %s", info.island or "Desconocida"))
	end
end

-- Actualización periódica en tiempo real del status del boss seleccionado en Home
task.spawn(function()
	while getgenv()._PolarCoreSessionId == myCoreSession do
		task.wait(2)
		pcall(function()
			if Polar.UpdateBossHunterStatus then
				Polar.UpdateBossHunterStatus()
			end
		end)
	end
end)

Polar.Registry:BindToggle(SecBossFarm, {
	Name = "Auto Farm Selected Boss",
	Default = false,
	Callback = function(Value)
		getgenv().PolarAutoFarmBossEnabled = Value
		getgenv().PolarFastAttackEnabled = Value
		if PolarMastery then
			if Value then
				PolarMastery.AutoFarmBoss = true
			else
				PolarMastery:StopAll()
			end
		end

		-- Notificación al activar si el boss no está disponible o cuánto le falta
		if Value then
			local target = getgenv().PolarSelectedBossToFarm or (PolarMastery and PolarMastery.SelectedBoss) or "Stone"
			local BS = Polar.BossSystem
			if BS and BS.GetBossStatusInfo then
				local info = BS.GetBossStatusInfo(target)
				if info then
					if info.status == "ALIVE" then
						if PolarUI and PolarUI.Notify then
							PolarUI:Notify({
								Title = "Boss Hunter",
								Content = string.format("%s esta VIVO (%d%% HP).\nFarmeando en %s...", target, info.hpPercent or 100, info.island or "Isla"),
								Duration = 4
							})
						end
					elseif info.status == "DEAD" then
						local m = math.floor((info.remainingSeconds or 0) / 60)
						local s = (info.remainingSeconds or 0) % 60
						local timeMsg = (info.remainingSeconds and info.remainingSeconds > 0)
							and string.format("Faltan %d min y %d seg para reaparecer", m, s)
							or string.format("Faltan: %s", tostring(info.timerText or "00:00"))

						if PolarUI and PolarUI.Notify then
							PolarUI:Notify({
								Title = "Boss Hunter",
								Content = string.format("%s no esta disponible.\n%s.\nIsla: %s", target, timeMsg, info.island or "Isla"),
								Duration = 5
							})
						end
					else
						if PolarUI and PolarUI.Notify then
							PolarUI:Notify({
								Title = "Boss Hunter",
								Content = string.format("%s no esta generado actualmente.\nEstado: Listo para reaparecer (0s).\nIsla: %s", target, info.island or "Isla"),
								Duration = 4
							})
						end
					end
				end
			end
		end
	end
}, "PolarMastery.AutoFarmBoss")

Polar.Registry:BindToggle(SecBossFarm, {
	Name = "Auto Farm All Bosses",
	Default = false,
	Callback = function(Value)
		getgenv().PolarAutoFarmAllBossesEnabled = Value
		if PolarMastery then
			if Value then
				PolarMastery.AutoKillAllBosses = true
			else
				PolarMastery:StopAll()
			end
		end
	end
}, "PolarMastery.AutoKillAllBosses")

Polar.Registry:BindToggle(SecBossFarm, {
	Name = "Take Boss Quest",
	Desc = "Automatically takes the boss quest before attacking",
	Default = true,
	Callback = function(Value)
		if PolarMastery then PolarMastery.GetBossQuest = Value end
	end
}, "PolarMastery.GetBossQuest")

-- ==================== COLUMNA 2: SPECIAL EVENTS & TYRANT ====================
local SecSpecialFarm = TabHome:AddSection("Tyrant & Special Farm")

Polar.Registry:BindToggle(SecSpecialFarm, {
	Name = "Auto Summon Kill Tyrant Of The Skies",
	Desc = "turn on auto skill or gun shooting for destroying vases",
	Default = false,
	Callback = function(Value)
		getgenv().PolarAutoTyrant = Value
	end
}, "Polar.AutoTyrant")

Polar.Registry:BindToggle(SecSpecialFarm, {
	Name = "Auto Dough King",
	Default = false,
	Callback = function(Value)
		getgenv().PolarAutoDoughKing = Value
		getgenv().PolarAutoDoughKingEnabled = Value
	end
}, "Polar.AutoDoughKing")

Polar.Registry:BindToggle(SecSpecialFarm, {
	Name = "Ignore Farm Dough King Item",
	Desc = "only focus on boss and will not try to get chalice",
	Default = false,
	Callback = function(Value)
		getgenv().PolarIgnoreDoughKingItem = Value
	end
}, "Polar.IgnoreDoughKingItem")

Polar.Registry:BindToggle(SecSpecialFarm, {
	Name = "Auto Katakuri",
	Default = false,
	Callback = function(Value)
		getgenv().PolarAutoKatakuri = Value
		getgenv().PolarAutoCakePrinceEnabled = Value
	end
}, "Polar.AutoKatakuri")

Polar.Registry:BindToggle(SecSpecialFarm, {
	Name = "Auto Try Luck",
	Default = false,
	Callback = function(Value)
		getgenv().PolarAutoTryLuck = Value
		getgenv().PolarAutoSpinBones = Value
	end
}, "Polar.AutoTryLuck")

-- ==================== TAB FARM (BOSS SECTION) ====================
-- ===== TAB STATS (ESP Global cargado modularmente por polar_esp.lua) =====
local SecDistStats = TabStats:AddSection("Distribute Stats")

local function ToggleStat(statName, value)
	if value then
		if not table.find(activeStats, statName) then table.insert(activeStats, statName) end
	else
		local idx = table.find(activeStats, statName)
		if idx then table.remove(activeStats, idx) end
	end
end

TabStats:AddToggle({ Name = "Melee", Callback = function(v) ToggleStat("Melee", v) end })
TabStats:AddToggle({ Name = "Defense", Callback = function(v) ToggleStat("Defense", v) end })
TabStats:AddToggle({ Name = "Sword", Callback = function(v) ToggleStat("Sword", v) end })
TabStats:AddToggle({ Name = "Gun", Callback = function(v) ToggleStat("Gun", v) end })
TabStats:AddToggle({ Name = "Demon Fruit", Callback = function(v) ToggleStat("Demon Fruit", v) end })

TabStats:AddToggle({
	Name = "Auto Assign Stats",
	Desc = "Evenly distribute stat points",
	Callback = function(Value)
		AutoStatsEnabled = Value
	end
})


-- ===== TAB STATUS (GAME RADAR & BOSS STATUS ONLY) =====
-- Note: Internal diagnostics, leak purger, and telemetry remain active on Polar.Diagnostics and Polar.Safety.
-- Visual controls in TabStatus are reserved strictly for game tracking and radar.

-- ===== TAB SHOP =====
TabShop:AddSection("Abilities")
TabShop:AddButton({ Name = "Buy Geppo - $10k", Callback = function() BuyItem("BuyHaki", "Geppo", nil, "Ability Teacher") end })
TabShop:AddButton({ Name = "Buy Buso - $25k", Callback = function() BuyItem("BuyHaki", "Buso", nil, "Ability Teacher") end })
TabShop:AddButton({ Name = "Buy Soru - $100k", Callback = function() BuyItem("BuyHaki", "Soru", nil, "Ability Teacher") end })
TabShop:AddButton({ Name = "Buy Ken Haki - $750k", Callback = function() BuyItem("KenTalk", "Buy", nil, "Instinct Teacher") end })

TabShop:AddSection("Fighting Styles")
TabShop:AddButton({ Name = "Dark Step - $150k", Callback = function() BuyItem("BuyBlackLeg", nil, nil, "Dark Step Teacher") end })
TabShop:AddButton({ Name = "Electro - $500k", Callback = function() BuyItem("BuyElectro", nil, nil, "Mad Scientist") end })
TabShop:AddButton({ Name = "Water Kung Fu - $750k", Callback = function() BuyItem("BuyFishmanKarate", nil, nil, "Water Kung-fu Teacher") end })

TabShop:AddSection("Swords")
TabShop:AddButton({ Name = "Katana - $1k", Callback = function() BuyItem("BuyItem", "Katana", nil, "Sword Dealer") end })
TabShop:AddButton({ Name = "Dual Katana - $12k", Callback = function() BuyItem("BuyItem", "Dual Katana", nil, "Sword Dealer") end })
TabShop:AddButton({ Name = "Iron Mace - $25k", Callback = function() BuyItem("BuyItem", "Iron Mace", nil, "Sword Dealer") end })
TabShop:AddButton({ Name = "Triple Katana - $60k", Callback = function() BuyItem("BuyItem", "Triple Katana", nil, "Sword Dealer") end })
TabShop:AddButton({ Name = "Pipe - $100k", Callback = function() BuyItem("BuyItem", "Pipe", nil, "Sword Dealer") end })
TabShop:AddButton({ Name = "Soul Cane - $750k", Callback = function() BuyItem("BuyItem", "Soul Cane", nil, "Living Skeleton") end })
TabShop:AddButton({ Name = "Bisento - $1M", Callback = function() BuyItem("BuyItem", "Bisento", nil, "Master Sword Dealer") end })

TabShop:AddSection("Guns")
TabShop:AddButton({ Name = "Slingshot - $5k", Callback = function() BuyItem("BuyItem", "Slingshot", nil, "Weapon Dealer") end })
TabShop:AddButton({ Name = "Musket - $8k", Callback = function() BuyItem("BuyItem", "Musket", nil, "Weapon Dealer") end })
TabShop:AddButton({ Name = "Flintlock - $10k", Callback = function() BuyItem("BuyItem", "Flintlock", nil, "Weapon Dealer") end })


-- ===== TAB QUEST FARM =====

-- ===== TAB TELEPORT =====
TabTeleport:AddSection("Island Teleport")

local SelectedIsland = ""
TabTeleport:AddDropdown({
	Name = "Select Island",
	Options = ScanIslands(),
	Callback = function(Value)
		SelectedIsland = Value
	end
})

TabTeleport:AddButton({
	Name = "Teleport to Island",
	Callback = function()
		if SelectedIsland ~= "" and SelectedIsland ~= "None" then
			Polar.Teleport:ToIsland(SelectedIsland)
		end
	end
})


-- =========================================================
-- ===== TAB COMBAT PVP (ARCHIVADO -> SOON) =====
-- Codigo completo movido fuera del hub a: c:\SCRIPT_LUA\archive\polar_pvp_backup.lua
-- =========================================================
getgenv().PolarAutoBusoEnabled = getgenv().PolarAutoBusoEnabled ~= false

TabCombat:AddSection("Combat PvP")
TabCombat:AddParagraph({
	Title = "Soon",
	Text = "Soon"
})

-- ===== TAB MISC =====
TabMisc:AddSection("Movement")

TabMisc:AddSlider({
	Name = "Walk Speed",
	Default = { Min = 16, Max = 500, Default = 16 },
	Callback = function(Value)
		sVal = Value
	end
})

TabMisc:AddToggle({
	Name = "Speed Boost",
	Callback = function(Value)
		sAct = Value
	end
})

TabMisc:AddToggle({
	Name = "Infinite Jump",
	Callback = function(Value)
		iJ = Value
	end
})

TabMisc:AddToggle({
	Name = "NoClip",
	Callback = function(Value)
		ncl = Value
	end
})

TabMisc:AddToggle({
	Name = "Walk on Water",
	Callback = function(Value)
		walkWaterEnabled = Value
	end
})

TabServers:AddSection("Server Hop")
TabServers:AddParagraph({
	Title = "Server Hop",
	Text = "In progress!"
})

-- ==================== LOGICA DE UTILIDADES Y COMBATE EXTREMO ====================

task.spawn(function()
 while getgenv()._PolarCoreSessionId == myCoreSession do
 task.wait(1)
 if AutoSkillsEnabled and (AutoFarmEnabled or getgenv().PolarAutoFarmBossEnabled or getgenv().PolarAutoFarmAllBossesEnabled or getgenv().PolarAutoSaberExpertEnabled or getgenv().PolarAutoMobLeaderEnabled or AutoFarmNearestEnabled) then
 pcall(function()
 VirtualUser:CaptureController()
 VirtualUser:SetKeyDown("Z") task.wait(0.1) VirtualUser:SetKeyUp("Z") task.wait(0.1)
 VirtualUser:SetKeyDown("X") task.wait(0.1) VirtualUser:SetKeyUp("X") task.wait(0.1)
 VirtualUser:SetKeyDown("C") task.wait(0.1) VirtualUser:SetKeyUp("C") task.wait(0.1)
 VirtualUser:SetKeyDown("V") task.wait(0.1) VirtualUser:SetKeyUp("V") task.wait(0.1)
 VirtualUser:SetKeyDown("F") task.wait(0.1) VirtualUser:SetKeyUp("F")
 end)
 end
 end
end)

task.spawn(function()
 while getgenv()._PolarCoreSessionId == myCoreSession do
 task.wait(2)
 if FruitFinderEnabled then
 for _, v in ipairs(workspace:GetDescendants()) do
 if v:IsA("Tool") and string.find(string.lower(v.Name), "fruit") and not foundFruits[v] then
 foundFruits[v] = true
 Polar.Notify("[FRUTA] ¡FRUTA ENCONTRADA!", "Se ha encontrado: " .. v.Name, 10, { alsoSetCore = true })
 SendDiscordNotification("[FRUTA] ¡FRUTA ENCONTRADA!", "Se ha detectado una fruta libre en el mapa.", {
 {name = "Nombre de la Fruta", value = v.Name, inline = true},
 {name = "Servidor (JobId)", value = "`" .. tostring(game.JobId) .. "`", inline = true},
 {name = "Sea / Place ID", value = tostring(game.PlaceId), inline = true}
 })
 end
 end
 end
 end
end)

-- KillAura está integrado directamente y con máxima potencia en el motor unificado Polar Fast Attack.

RunService.RenderStepped:Connect(function()
 if FlyEnabled and flyBodyMover then
 local char = LocalPlayer.Character
 local hrp = char and char:FindFirstChild("HumanoidRootPart")
 local hum = char and char:FindFirstChild("Humanoid")
 if hrp and hum then
 local dir = Vector3.new()
 local cam = workspace.CurrentCamera
 if UserInputService:IsKeyDown(Enum.KeyCode.W) then dir = dir + cam.CFrame.LookVector end
 if UserInputService:IsKeyDown(Enum.KeyCode.S) then dir = dir - cam.CFrame.LookVector end
 if UserInputService:IsKeyDown(Enum.KeyCode.A) then dir = dir - cam.CFrame.RightVector end
 if UserInputService:IsKeyDown(Enum.KeyCode.D) then dir = dir + cam.CFrame.RightVector end
 
 flyBodyMover.Velocity = dir * flySpeed
 local bg = hrp:FindFirstChild("Polar_FlyG")
 if bg then bg.CFrame = cam.CFrame end
 end
 end
end)

pcall(function()
 local CoreGui = game:GetService("CoreGui")
 local rbxPrompt = CoreGui:FindFirstChild("RobloxPromptGui")
 local promptOverlay = rbxPrompt and rbxPrompt:FindFirstChild("promptOverlay")
 if promptOverlay then
 promptOverlay.ChildAdded:Connect(function(child)
 if child.Name == "ErrorPrompt" and AutoRejoinEnabled then
 task.wait(2)
 TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, LocalPlayer)
 end
 end)
 end
end)

print("[OK] Polar Hub cargado exitosamente.")

-- Authentic Status Toast Notifications (matching Quantum Onyx status alerts)
pcall(function()
    if PolarUI and PolarUI.Notify then
        PolarUI:Notify({
            Title = "Polar Hub Fully Loaded",
            Description = "All Functions, Modules, Dependencies, Successfully loaded.",
            Duration = 3
        })
        task.delay(0.3, function()
            PolarUI:Notify({
                Title = "Polar Hub (INFO)",
                Description = "Polar Hub Script is 100% Free and Keyless",
                Duration = 4
            })
        end)
    end
end)

SendDiscordNotification("[OK] Script Cargado", "El script de Polar Hub ha sido ejecutado con éxito.", {
 {name = "Usuario (Roblox)", value = "`" .. tostring(LocalPlayer.Name) .. "`", inline = true},
 {name = "Nivel", value = LocalPlayer:FindFirstChild("Data") and LocalPlayer.Data:FindFirstChild("Level") and tostring(LocalPlayer.Data.Level.Value) or "N/A", inline = true},
 {name = "Servidor (JobId)", value = "`" .. tostring(game.JobId) .. "`", inline = true},
 {name = "Sea / Place ID", value = tostring(game.PlaceId), inline = true}
})

-- ==================== TELEMETRÍA Y LOGS EN TIEMPO REAL ====================
task.spawn(function()
 local HttpService = pcall(function() return game:GetService("HttpService") end) and game:GetService("HttpService")
 local LogService = game:GetService("LogService")
 local request_func = (http_request or request or (syn and syn.request) or (http and http.request) or (fluxus and fluxus.request))
 
 if request_func and HttpService then
 LogService.MessageOut:Connect(function(message, messageType)
 pcall(function()
 request_func({
 Url = bridgeUrl .. "/log",
 Method = "POST",
 Headers = {
 ["Content-Type"] = "application/json"
 },
 Body = HttpService:JSONEncode({
 message = message,
 type = tostring(messageType)
 })
 })
 end)
 end)
 print("[NET] Polar Hub Telemetría: Puente de logs en tiempo real conectado.")
 
 -- ==================== EVALUACIÓN DE COMANDOS REMOTOS (AI BRIDGE) ====================
 task.spawn(function()
 task.wait(2)
 while getgenv()._PolarCoreSessionId == myCoreSession do
 task.wait(1.5)
 pcall(function()
 local response = request_func({
 Url = bridgeUrl .. "/eval",
 Method = "GET"
 })
 if response and response.StatusCode == 200 and response.Body and response.Body ~= "" and response.Body ~= "NO_COMMAND" then
 local code = response.Body
 print("[Polar Hub AI] Recibido comando remoto para ejecutar...")
 local fn, err = loadstring(code)
 if not fn then
 warn("[ERROR] Error de compilación en comando remoto: " .. tostring(err))
 request_func({
 Url = bridgeUrl .. "/eval_result",
 Method = "POST",
 Headers = { ["Content-Type"] = "application/json" },
 Body = HttpService:JSONEncode({
 success = false,
 error = "Compilation error: " .. tostring(err)
 })
 })
 else
 local success, run_err = pcall(fn)
 if not success then
 warn("[ERROR] Error de ejecución en comando remoto: " .. tostring(run_err))
 request_func({
 Url = bridgeUrl .. "/eval_result",
 Method = "POST",
 Headers = { ["Content-Type"] = "application/json" },
 Body = HttpService:JSONEncode({
 success = false,
 error = "Runtime error: " .. tostring(run_err)
 })
 })
 else
 print("[OK] Comando remoto ejecutado con éxito.")
 request_func({
 Url = bridgeUrl .. "/eval_result",
 Method = "POST",
 Headers = { ["Content-Type"] = "application/json" },
 Body = HttpService:JSONEncode({
 success = true,
 result = "Executed successfully"
 })
 })
 end
 end
 end
 end)
 end
 end)
 end
end)

-- Cargar motor de ESP Global (reemplaza el antiguo toggle de TabStats)
pcall(function()
	local espLoaded = nil
	if type(getgenv().PolarLoadScript) == "function" then
		local ok, res = getgenv().PolarLoadScript("polar_esp.lua")
		if ok then espLoaded = res end
	end
	if not espLoaded and isfile and readfile then
		for _, p in ipairs({ "polar_esp.lua", "polarhub_repo/polar_esp.lua" }) do
			if isfile(p) then
				espLoaded = loadstring(readfile(p))()
				if espLoaded then break end
			end
		end
	end
	if not espLoaded then
		local base = getgenv().PolarBaseURL or "https://raw.githubusercontent.com/polarzhub/polarhub/refs/heads/main/"
		local buster = getgenv().PolarCacheBuster or ("?t=" .. tostring(os.time()))
		espLoaded = loadstring(game:HttpGet(base .. "polar_esp.lua" .. buster))()
	end
end)

-- Cargar motor de Eventos (Navidad 2026 / Eventos Estacionales en todos los Seas)
pcall(function()
	local eventsLoaded = nil
	if type(getgenv().PolarLoadScript) == "function" then
		local ok, res = getgenv().PolarLoadScript("polar_events.lua")
		if ok then eventsLoaded = res end
	end
	if not eventsLoaded and isfile and readfile then
		for _, p in ipairs({ "polar_events.lua", "polarhub_repo/polar_events.lua" }) do
			if isfile(p) then
				eventsLoaded = loadstring(readfile(p))()
				if eventsLoaded then break end
			end
		end
	end
	if not eventsLoaded then
		local base = getgenv().PolarBaseURL or "https://raw.githubusercontent.com/polarzhub/polarhub/refs/heads/main/"
		local buster = getgenv().PolarCacheBuster or ("?t=" .. tostring(os.time()))
		eventsLoaded = loadstring(game:HttpGet(base .. "polar_events.lua" .. buster))()
	end
end)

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