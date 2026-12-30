-- Polar HUB | loadstring ready
-- Subir a GitHub como archivo raw y usar este comando en tu ejecutor:
-- loadstring(game:HttpGet("https://raw.githubusercontent.com/polarzhub/polarhub/refs/heads/main/main.lua"))()

-- Esperar a que el juego cargue completamente antes de inyectar
repeat task.wait() until game:IsLoaded()

getgenv()._PolarCoreSessionId = (getgenv()._PolarCoreSessionId or 0) + 1
local myCoreSession = getgenv()._PolarCoreSessionId

-- -- Limpiar cualquier instancia previa de la interfaz antes de cargar la librería para evitar ventanas duplicadas
pcall(function()
	if type(getgenv()._PolarUIv4Destroy) == "function" then
		pcall(getgenv()._PolarUIv4Destroy)
	end
	if getgenv()._PolarUIv4Preview and type(getgenv()._PolarUIv4Preview.Destroy) == "function" then
		pcall(getgenv()._PolarUIv4Preview.Destroy)
		getgenv()._PolarUIv4Preview = nil
	end
	local targets = {
		(gethui and gethui()),
		(get_hidden_gui and get_hidden_gui()),
		game:GetService("Players").LocalPlayer:FindFirstChild("PlayerGui"),
		(pcall(function() return game:GetService("CoreGui") end) and game:GetService("CoreGui"))
	}
	for _, container in ipairs(targets) do
		if container then
			for _, child in ipairs(container:GetChildren()) do
				if child.Name == "redz Library V5"
					or child.Name == "PolarHub_Onyx_UI"
					or child.Name == "Quantum_Onyx_UI"
					or child.Name == "PolarUI_V4"
					or child.Name == "PolarUI_V4_Topbar"
					or child.Name == "PolarUI_V4_Preview"
				then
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
			return game:HttpGet("https://api.github.com/repos/polarzhub/polarhub/commits/main?t=" .. tostring(os.time()))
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

-- Cargar registro global de versiones antes de construir la ventana (para mostrar v1.5.1+ en el header)
local PolarVersion = nil
pcall(function()
	if type(getgenv().PolarLoadScript) == "function" then
		local ok, res = getgenv().PolarLoadScript("polar_version.lua")
		if ok then PolarVersion = res or getgenv().PolarVersion end
	end
	if not PolarVersion and isfile and readfile then
		for _, p in ipairs({ "polar_version.lua", "polarhub_repo/polar_version.lua" }) do
			if isfile(p) then
				local fn = loadstring(readfile(p), "@polar_version.lua")
				if fn then PolarVersion = fn() or getgenv().PolarVersion end
				if PolarVersion then break end
			end
		end
	end
	if not PolarVersion then
		local base = getgenv().PolarBaseURL or "https://raw.githubusercontent.com/polarzhub/polarhub/refs/heads/main/"
		local buster = getgenv().PolarCacheBuster or ("?t=" .. tostring(os.time()))
		local fn = loadstring(game:HttpGet(base .. "polar_version.lua" .. buster), "@polar_version.lua")
		if fn then PolarVersion = fn() or getgenv().PolarVersion end
	end
end)

-- Cargar Base de Datos por usuario (polar_db.lua) y Polar Forge (polar_forge.lua) antes de los modulos
local function LoadPolarModuleSafe(fileName)
	local loaded = nil
	pcall(function()
		if type(getgenv().PolarLoadScript) == "function" then
			local ok, res = getgenv().PolarLoadScript(fileName)
			if ok then loaded = res end
		end
		if not loaded and isfile and readfile then
			for _, p in ipairs({ fileName, "polarhub_repo/" .. fileName }) do
				if isfile(p) then
					local fn = loadstring(readfile(p), "@" .. fileName)
					if fn then loaded = fn() end
					if loaded then break end
				end
			end
		end
		if not loaded then
			local base = getgenv().PolarBaseURL or "https://raw.githubusercontent.com/polarzhub/polarhub/refs/heads/main/"
			local buster = getgenv().PolarCacheBuster or ("?t=" .. tostring(os.time()))
			local fn = loadstring(game:HttpGet(base .. fileName .. buster), "@" .. fileName)
			if fn then loaded = fn() end
		end
	end)
	local currentPolar = getgenv().Polar
	if loaded and currentPolar and currentPolar.Contracts and type(currentPolar.Contracts.RefreshProviders) == "function" then
		pcall(currentPolar.Contracts.RefreshProviders, currentPolar.Contracts, currentPolar)
	end
	return loaded
end

LoadPolarModuleSafe("polar_db.lua")
LoadPolarModuleSafe("polar_contracts.lua")
LoadPolarModuleSafe("polar_forge.lua")

local Window = PolarUI:MakeWindow({
	Name = "POLAR HUB",
	SubTitle = (PolarVersion and type(PolarVersion.GetSubTitle) == "function" and PolarVersion.GetSubTitle())
		or '<font color="#00E5FF">Blox Fruits</font> • <font color="#C084FC">v1.5.1</font> • <font color="#FFD700">Official</font>',
	SaveFolder = "PolarHubConfig.json"
})
pcall(function()
	PolarUI:SetScale(650) -- Escala 1.15 calibrada
	PolarUI:SetTheme("Polar Ice")
end)

-- CREACIÓN INMEDIATA DE PESTAÑAS (Garantiza que la UI NUNCA quede en negro)
local TabHome = Window:MakeTab({ Title = "Home", Icon = "rbxassetid://130439434919073" })
local TabFarm = TabHome
local TabInfo = Window:MakeTab({ Title = "Info", Icon = "rbxassetid://83474083071373" })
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
Polar.UI = PolarUI
Polar.Window = Window
Polar.TabHome = TabHome
Polar.TabFarm = TabFarm
Polar.TabInfo = TabInfo
Polar.TabStats = TabStats
Polar.TabStatus = TabStatus
Polar.TabShop = TabShop
Polar.TabQuest = TabQuest
Polar.TabTeleport = TabTeleport
Polar.TabCombat = TabCombat
Polar.TabServers = TabServers
Polar.TabMisc = TabMisc

pcall(function()
	local forge = Polar.Forge or getgenv().PolarForge
	if forge and type(forge.AttachConflictUI) == "function" then
		forge:AttachConflictUI(TabInfo)
	end
end)

getgenv().PolarWindow = Window
getgenv().PolarTabFarm = TabFarm
getgenv().PolarTabInfo = TabInfo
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
 if getgenv()._PolarMiscReplaced or getgenv().PolarAntiAfkEnabled == false then return end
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

-- ==================== GLOBAL INVENTORY & EQUIP ENGINE (polar_inventory.lua) ====================
local function LoadPolarInventory()
	local loaded = nil
	if type(getgenv().PolarLoadScript) == "function" then
		local ok, res = pcall(function()
			local s, r = getgenv().PolarLoadScript("polar_inventory.lua")
			if s then return r end
			return nil
		end)
		if ok and res then loaded = res end
	end
	if not loaded and isfile and readfile then
		for _, p in ipairs({ "polar_inventory.lua", "polarhub_repo/polar_inventory.lua" }) do
			if isfile(p) then
				local okR, src = pcall(readfile, p)
				if okR and type(src) == "string" and #src > 100 then
					local fn, cErr = loadstring(src, "@polar_inventory.lua")
					if fn then
						local okRun, res = pcall(fn)
						if okRun then loaded = res or Polar.Inventory break
						else warn("[Polar Hub] Error ejecutando polar_inventory.lua: " .. tostring(res)) end
					else
						warn("[Polar Hub] Error compilando polar_inventory.lua: " .. tostring(cErr))
					end
				end
			end
		end
	end
	if not loaded then
		pcall(function()
			local base = getgenv().PolarBaseURL or "https://raw.githubusercontent.com/polarzhub/polarhub/refs/heads/main/"
			local buster = getgenv().PolarCacheBuster or ("?t=" .. tostring(os.time()))
			local src = game:HttpGet(base .. "polar_inventory.lua" .. buster)
			local fn = loadstring(src, "@polar_inventory.lua")
			if fn then loaded = fn() or Polar.Inventory end
		end)
	end
	Polar.Inventory = Polar.Inventory or loaded or {
		IsReady = function() return false end,
		HasItem = function() return false end,
		GetCount = function() return 0 end,
		EquipTool = function() return nil end,
	}
	if type(Polar.EquipTool) ~= "function" then
		Polar.EquipTool = Polar.Inventory.EquipTool
	end
	getgenv().PolarInventory = Polar.Inventory
	getgenv().PolarEquipTool = Polar.EquipTool
	if not loaded then
		warn("[Polar Hub] No se pudo cargar polar_inventory.lua; usando stubs seguros.")
	end
end
LoadPolarInventory()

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
 s = s:gsub("fajita", "orbitus")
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

-- Parses official Blox Fruits boss marker timer strings ("[MM:SS]" or "[HH:MM:SS]", stripping RichText)
function Polar.BossSystem.ParseMarkerSeconds(rawTimer)
	if not rawTimer then return nil end
	local clean = tostring(rawTimer):gsub("<[^>]->", ""):gsub("[%[%]]", "")
	local h, m, s = clean:match("(%d+):(%d+):(%d+)")
	if h then
		return (tonumber(h) or 0) * 3600 + (tonumber(m) or 0) * 60 + (tonumber(s) or 0)
	end
	local mm, ss = clean:match("(%d+):(%d+)")
	if mm then
		return (tonumber(mm) or 0) * 60 + (tonumber(ss) or 0)
	end
	return nil
end

local function resolveMarkerVisualData(child)
	if not child or not child:IsA("BasePart") then return nil, nil end
	local timerGui = child:FindFirstChild("RespawnTimer") or child:FindFirstChildWhichIsA("BillboardGui", true)
	local nameLbl, timerLbl
	if timerGui then
		nameLbl = timerGui:FindFirstChild("Name", true)
		timerLbl = timerGui:FindFirstChild("Timer", true) or timerGui:FindFirstChildWhichIsA("TextLabel", true)
	end
	if not timerLbl or not timerLbl:IsA("TextLabel") or timerLbl.Text == "" then
		local pg = LocalPlayer and LocalPlayer:FindFirstChild("PlayerGui")
		if pg then
			for _, g in ipairs(pg:GetDescendants()) do
				if g:IsA("BillboardGui") and g.Adornee and (g.Adornee == child or g.Adornee:IsDescendantOf(child)) then
					if not nameLbl then nameLbl = g:FindFirstChild("Name", true) end
					timerLbl = g:FindFirstChild("Timer", true) or g:FindFirstChildWhichIsA("TextLabel", true)
					if timerLbl then break end
				end
			end
		end
	end
	local internalName = (nameLbl and nameLbl:IsA("TextLabel") and nameLbl.Text ~= "" and nameLbl.Text:gsub("<[^>]->", ""))
		or child.Name:gsub("%s*Respawn Marker", "")
	local cleanTimer = (timerLbl and timerLbl:IsA("TextLabel") and timerLbl.Text ~= "" and timerLbl.Text:gsub("<[^>]->", ""))
		or "[00:00]"
	return internalName, cleanTimer
end

local function cacheOfficialMarker(internalName, cleanTimer)
	local secs = Polar.BossSystem.ParseMarkerSeconds(cleanTimer)
	if not secs or secs <= 0 then return end
	local bData = Polar.BossSystem.FindBossData(internalName)
	local key = (bData and bData.name) or internalName
	BossTracker[key] = BossTracker[key] or {}
	local trk = BossTracker[key]
	trk.status = "DEAD"
	trk.officialExpiresDgt = (tonumber(workspace.DistributedGameTime) or 0) + secs
	trk.officialLastTimer = cleanTimer
	trk.officialSeenAt = os.time()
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
				if child:IsA("BasePart") and (child.Name:find("Marker") or child:FindFirstChild("RespawnTimer")) then
					local cNorm = Polar.BossSystem.NormalizeBossName(child.Name)
					local internalName, cleanTimer = resolveMarkerVisualData(child)
					local internalNorm = Polar.BossSystem.NormalizeBossName(internalName or "")
					local match = (internalNorm ~= "" and internalNorm == targetNorm)
						or (cNorm ~= "" and cNorm == targetNorm)
						or (#cNorm >= 4 and #targetNorm >= 4 and (cNorm:find(targetNorm, 1, true) or targetNorm:find(cNorm, 1, true)))
						or (#internalNorm >= 4 and #targetNorm >= 4 and (internalNorm:find(targetNorm, 1, true) or targetNorm:find(internalNorm, 1, true)))
					if match then
						cacheOfficialMarker(internalName or bossName, cleanTimer)
						return {
							part = child,
							name = (internalName and internalName ~= "") and internalName or child.Name:gsub("%s*Respawn Marker", ""),
							timerText = cleanTimer,
							remainingSeconds = Polar.BossSystem.ParseMarkerSeconds(cleanTimer) or 0,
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
				if child:IsA("BasePart") and (child.Name:find("Marker") or child:FindFirstChild("RespawnTimer")) then
					local internalName, cleanTimer = resolveMarkerVisualData(child)
					cacheOfficialMarker(internalName, cleanTimer)
					table.insert(list, {
						name = internalName,
						timer = cleanTimer,
						remainingSeconds = Polar.BossSystem.ParseMarkerSeconds(cleanTimer) or 0,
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

local BOOT_EST_EXCLUDED = {
	ripindratrueform = true,
	ripindra = true,
	doughking = true,
	cakeprince = true,
	soulreaper = true,
	tyrantoftheskies = true,
	darkbeard = true,
	cursedcaptain = true,
	greybeard = true,
	core = true,
	leviathan = true,
}

local function formatBossCountdown(sec)
	sec = math.max(0, math.floor(tonumber(sec) or 0))
	local h = math.floor(sec / 3600)
	local m = math.floor((sec % 3600) / 60)
	local s = sec % 60
	if h > 0 then
		return string.format("%02d:%02d:%02d", h, m, s)
	end
	return string.format("%02d:%02d", m, s)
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
	BossTracker[bData.name] = trk

	-- 1. Verificar si está vivo en el mapa
	local liveBoss = BS.FindLiveBoss(bData.name)
	if liveBoss then
		trk.status = "ALIVE"
		trk.verifiedAlive = true
		trk.aliveAt = os.time()
		trk.deadAt = nil
		trk.officialExpiresDgt = nil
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

	-- 2. Verificar marker oficial en _WorldOrigin (con soporte HH:MM:SS y PlayerGui Adornee)
	local marker = BS.GetOfficialBossMarker(bData.name)
	if marker then
		trk.status = "DEAD"
		local remainSec = marker.remainingSeconds or BS.ParseMarkerSeconds(marker.timerText) or 0
		if remainSec > 0 then
			trk.officialExpiresDgt = (tonumber(workspace.DistributedGameTime) or 0) + remainSec
		end
		return {
			status = "DEAD",
			name = bData.name,
			island = bData.island,
			remainingSeconds = remainSec,
			timerText = marker.timerText or "00:00",
			hpPercent = 0,
			source = "official_marker"
		}
	end

	-- 2b. Si el marker oficial salio de streaming, seguir usando el reloj del servidor cacheado
	local dgtNow = tonumber(workspace.DistributedGameTime) or 0
	if type(trk.officialExpiresDgt) == "number" then
		local remainSec = math.floor(trk.officialExpiresDgt - dgtNow)
		if remainSec > 0 then
			trk.status = "DEAD"
			return {
				status = "DEAD",
				name = bData.name,
				island = bData.island,
				remainingSeconds = remainSec,
				timerText = formatBossCountdown(remainSec),
				hpPercent = 0,
				source = "official_cached"
			}
		else
			trk.officialExpiresDgt = nil
		end
	end

	-- 3. Verificar tiempo transcurrido desde una muerte real registrada
	if trk.deadAt then
		trk.status = "DEAD"
		local elapsed = os.time() - trk.deadAt
		local remaining = math.max(0, (bData.cd or 300) - elapsed)
		if remaining > 0 then
			return {
				status = "DEAD",
				name = bData.name,
				island = bData.island,
				remainingSeconds = remaining,
				timerText = formatBossCountdown(remaining),
				hpPercent = 0,
				source = "tracked_kill"
			}
		end
	end

	-- 3b. Bosses de mundo lejanos sin marker replicado en servidor nuevo (Update 31 inicia su CD en dgt=0)
	local bNorm = BS.NormalizeBossName(bData.name)
	local cdSec = tonumber(bData.cd) or 0
	if cdSec > 0 and not BOOT_EST_EXCLUDED[bNorm] and not trk.verifiedAlive and not trk.officialSeenAt and dgtNow < cdSec then
		local remEst = math.max(1, math.floor(cdSec - dgtNow))
		return {
			status = "DEAD",
			name = bData.name,
			island = bData.island,
			remainingSeconds = remEst,
			timerText = "Est. " .. formatBossCountdown(remEst),
			hpPercent = 0,
			source = "boot_estimate"
		}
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
	-- Clean previous listener connections on hot-reload so we never leak duplicate handlers
	if type(getgenv()._PolarBossListenerConns) == "table" then
		for _, c in ipairs(getgenv()._PolarBossListenerConns) do
			pcall(function() c:Disconnect() end)
		end
	end
	local conns = {}
	getgenv()._PolarBossListenerConns = conns

	local function matchBossEntry(rawName)
		local n = Norm(rawName)
		if #n == 0 or not Polar.Data or not Polar.Data.Bosses then return nil end
		for _, b in ipairs(Polar.Data.Bosses) do
			local bn = Norm(b.name)
			if bn == n or (bn == "gorillaking" and n:find("gorillaking")) or (bn == "bobby" and (n:find("bobby") or n:find("chef"))) or (bn == "saberexpert" and (n:find("saber") or n:find("shanks"))) then
				return b
			end
		end
		return nil
	end

	local function recordBossKillOnce(bossName)
		if not bossName or bossName == "" then return end
		getgenv()._PolarLastBossKillAt = getgenv()._PolarLastBossKillAt or {}
		local now = os.time()
		local last = tonumber(getgenv()._PolarLastBossKillAt[bossName]) or 0
		if (now - last) < 60 then return end
		getgenv()._PolarLastBossKillAt[bossName] = now
		local db = Polar.DB or getgenv().PolarDB
		if db and type(db.RecordBossKill) == "function" then
			pcall(db.RecordBossKill, db, bossName)
		end
	end

	local originFolder = workspace:FindFirstChild("_WorldOrigin")
	if originFolder then
		table.insert(conns, originFolder.ChildAdded:Connect(function(child)
			if child.Name:find("Marker") or child:FindFirstChild("RespawnTimer") then
				local b = matchBossEntry(child.Name:gsub("%s*Respawn Marker", ""))
				if b then
					local prev = BossTracker[b.name]
					if prev and prev.verifiedAlive then
						prev.verifiedAlive = false
						recordBossKillOnce(b.name)
					end
					BossTracker[b.name] = BossTracker[b.name] or {}
					BossTracker[b.name].status = "DEAD"
					task.defer(function()
						if child and child.Parent then
							local iname, ctm = resolveMarkerVisualData(child)
							cacheOfficialMarker(iname or b.name, ctm)
						end
					end)
				end
			end
		end))
		table.insert(conns, originFolder.ChildRemoved:Connect(function(child)
			if child.Name:find("Marker") or child:FindFirstChild("RespawnTimer") then
				local b = matchBossEntry(child.Name:gsub("%s*Respawn Marker", ""))
				if b and BossTracker[b.name] then
					-- Do NOT blindly mark ALIVE when marker leaves; clear only if cached server timer expired
					local exp = BossTracker[b.name].officialExpiresDgt
					if type(exp) == "number" and exp <= (tonumber(workspace.DistributedGameTime) or 0) then
						BossTracker[b.name].officialExpiresDgt = nil
						BossTracker[b.name].status = "READY"
					end
				end
			end
		end))
	end

	local enemiesFolder = workspace:FindFirstChild("Enemies")
	if enemiesFolder then
		table.insert(conns, enemiesFolder.ChildAdded:Connect(function(child)
			local b = matchBossEntry(child.Name)
			if b then
				BossTracker[b.name] = BossTracker[b.name] or {}
				BossTracker[b.name].status = "ALIVE"
				BossTracker[b.name].verifiedAlive = true
				BossTracker[b.name].aliveAt = os.time()
				BossTracker[b.name].deadAt = nil
				BossTracker[b.name].officialExpiresDgt = nil
			end
		end))
		table.insert(conns, enemiesFolder.ChildRemoved:Connect(function(child)
			local b = matchBossEntry(child.Name)
			if b then
				-- Only record a death when the boss actually died (HP <= 0), not on despawn/streaming
				local hum = child:FindFirstChildOfClass("Humanoid")
				if hum and hum.Health <= 0 then
					BossTracker[b.name] = BossTracker[b.name] or {}
					BossTracker[b.name].status = "DEAD"
					BossTracker[b.name].verifiedAlive = false
					BossTracker[b.name].deadAt = os.time()
					recordBossKillOnce(b.name)
				end
			end
		end))
	end
end

-- ==================== GLOBAL TELEPORT & SMART TRAVEL (polar_teleport.lua) ====================
local function LoadPolarTeleport()
	local loaded = nil
	if type(getgenv().PolarLoadScript) == "function" then
		local ok, res = pcall(function()
			local s, r = getgenv().PolarLoadScript("polar_teleport.lua")
			if s then return r end
			return nil
		end)
		if ok and res then loaded = res end
	end
	if not loaded and isfile and readfile then
		for _, p in ipairs({ "polar_teleport.lua", "polarhub_repo/polar_teleport.lua" }) do
			if isfile(p) then
				local okR, src = pcall(readfile, p)
				if okR and type(src) == "string" and #src > 100 then
					local fn, cErr = loadstring(src, "@polar_teleport.lua")
					if fn then
						local okRun, res = pcall(fn)
						if okRun then loaded = res or Polar.Teleport break
						else warn("[Polar Hub] Error ejecutando polar_teleport.lua: " .. tostring(res)) end
					else
						warn("[Polar Hub] Error compilando polar_teleport.lua: " .. tostring(cErr))
					end
				end
			end
		end
	end
	if not loaded then
		pcall(function()
			local base = getgenv().PolarBaseURL or "https://raw.githubusercontent.com/polarzhub/polarhub/refs/heads/main/"
			local buster = getgenv().PolarCacheBuster or ("?t=" .. tostring(os.time()))
			local src = game:HttpGet(base .. "polar_teleport.lua" .. buster)
			local fn = loadstring(src, "@polar_teleport.lua")
			if fn then loaded = fn() or Polar.Teleport end
		end)
	end
	Polar.Teleport = Polar.Teleport or loaded or {
		IsTeleporting = false,
		ActiveTween = nil,
		_moveToken = 0,
		TweenSpeed = getgenv().PolarTweenSpeed or 175,
		Cancel = function() end,
		To = function() warn("[Polar Hub] polar_teleport.lua no cargado") return false end,
		ToIsland = function() warn("[Polar Hub] polar_teleport.lua no cargado") return false end,
	}
	Polar.Travel = Polar.Travel or {
		Enabled = false,
		IsSubmergedPos = function() return false end,
		IsBeautifulDomainPos = function() return false end,
	}
	getgenv().PolarTeleport = Polar.Teleport
	getgenv().PolarTravel = Polar.Travel
	if not loaded then
		warn("[Polar Hub] No se pudo cargar polar_teleport.lua; usando stubs seguros.")
	end
end
LoadPolarTeleport()

-- ==================== GLOBAL WORLD & DETECTION ENGINE (polar_world.lua) ====================
local function LoadPolarWorld()
	local loaded = nil
	if type(getgenv().PolarLoadScript) == "function" then
		local ok, res = pcall(function()
			local s, r = getgenv().PolarLoadScript("polar_world.lua")
			if s then return r end
			return nil
		end)
		if ok and res then loaded = res end
	end
	if not loaded and isfile and readfile then
		for _, p in ipairs({ "polar_world.lua", "polarhub_repo/polar_world.lua" }) do
			if isfile(p) then
				local okR, src = pcall(readfile, p)
				if okR and type(src) == "string" and #src > 100 then
					local fn, cErr = loadstring(src, "@polar_world.lua")
					if fn then
						local okRun, res = pcall(fn)
						if okRun then loaded = res or Polar.World break
						else warn("[Polar Hub] Error ejecutando polar_world.lua: " .. tostring(res)) end
					else
						warn("[Polar Hub] Error compilando polar_world.lua: " .. tostring(cErr))
					end
				end
			end
		end
	end
	if not loaded then
		pcall(function()
			local base = getgenv().PolarBaseURL or "https://raw.githubusercontent.com/polarzhub/polarhub/refs/heads/main/"
			local buster = getgenv().PolarCacheBuster or ("?t=" .. tostring(os.time()))
			local src = game:HttpGet(base .. "polar_world.lua" .. buster)
			local fn = loadstring(src, "@polar_world.lua")
			if fn then loaded = fn() or Polar.World end
		end)
	end
	Polar.Detection = Polar.Detection or {
		Cache = { NPCs = {}, Enemies = {}, Objects = {}, Spawns = {} },
		FuzzyMatch = function(_, a, b) return tostring(a or ""):lower() == tostring(b or ""):lower() end,
		FindNPC = function() return nil end,
		FindNPCFromGuideModule = function() return nil end,
		FindEnemy = function() return nil, nil end,
		GetEnemySpawnCFrame = function() return nil end,
		FindObject = function() return nil end,
	}
	Polar.World = Polar.World or loaded or {
		FindNPC = function() return nil end,
		GetEnemySpawnPosition = function() return nil end,
		GetEnemySpawnCenter = function() return nil end,
		GetQuestGiverCFrame = function() return nil end,
		IsEnemyAlive = function() return false end,
	}
	getgenv().PolarDetection = Polar.Detection
	getgenv().PolarWorld = Polar.World
	if not loaded then
		warn("[Polar Hub] No se pudo cargar polar_world.lua; usando stubs seguros.")
	end
end
LoadPolarWorld()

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

-- Polar.World:GetQuestGiverCFrame se carga globalmente desde polar_world.lua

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
 if getgenv()._PolarMiscReplaced then return end
 if sAct then
 local char = LocalPlayer.Character
 local hum = char and char:FindFirstChild("Humanoid")
 if hum and hum.MoveDirection.Magnitude > 0 then char:TranslateBy(hum.MoveDirection * (sVal / 55)) end
 end
end)
UserInputService.JumpRequest:Connect(function()
 if getgenv()._PolarMiscReplaced then return end
 if iJ then
 local char = LocalPlayer.Character
 local hum = char and char:FindFirstChild("Humanoid")
 if hum then hum:ChangeState(Enum.HumanoidStateType.Jumping) end
 end
end)
RunService.Stepped:Connect(function()
 if getgenv()._PolarMiscReplaced then return end
 if ncl then
 local char = LocalPlayer.Character
 if char then for _, v in ipairs(char:GetChildren()) do if v:IsA("BasePart") then v.CanCollide = false end end end
 end
end)
local waterPart = nil
RunService.RenderStepped:Connect(function()
 if getgenv()._PolarMiscReplaced then
  if waterPart then waterPart:Destroy() waterPart = nil end
  return
 end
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
		getgenv()._PolarForgeWantLevelFarm = (Value == true)
		AutoFarmEnabled = Value
		getgenv().PolarAutoFarmEnabled = Value
		getgenv().PolarFastAttackEnabled = Value
		if PolarMastery then
			if Value then
				getgenv()._PolarForgeWantBossHunter = false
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
	Max = 230,
	Default = math.clamp((Polar.Teleport and Polar.Teleport.TweenSpeed) or getgenv().PolarTweenSpeed or 175, 50, 230),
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

-- ==================== BOSS HUNTER (populated per-Sea by sea1/sea2/sea3 via Polar.SetBossList) ====================
local function detectCurrentSeaCore()
	local pid = game.PlaceId
	if pid == 2753915549 or pid == 85211729168715 then return 1 end
	if pid == 4442272000 or pid == 79091703265657 or pid == 4442272183 then return 2 end
	if pid == 7449423635 or pid == 107567784013444 or pid == 100117331123089 or pid == 100117331123088 then return 3 end
	return 0
end
local currentSeaCore = detectCurrentSeaCore()

local SecBossFarm = TabHome:AddSection("Boss Hunter")
Polar.SecBossFarm = SecBossFarm

local bossList = (currentSeaCore == 1 and { "Gorilla King", "Chef", "Yeti", "Vice Admiral", "Saber Expert", "Warden", "Magma Admiral", "Fishman Lord", "Wysper", "Thunder God", "Cyborg", "Ice Admiral" })
	or (currentSeaCore == 2 and { "Diamond", "Jeremy", "Orbitus", "Don Swan", "Smoke Admiral", "Cursed Captain", "Awakened Ice Admiral", "Tide Keeper", "Darkbeard", "Core" })
	or { "Stone", "Hydra Leader", "Kilo Admiral", "Captain Elephant", "Beautiful Pirate", "Cake Queen", "Longma" }
local defaultBoss = (PolarMastery and PolarMastery.SelectedBoss) or (Polar.Data and Polar.Data.Bosses and Polar.Data.Bosses[1] and Polar.Data.Bosses[1].name) or bossList[1]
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
		getgenv()._PolarForgeWantBossHunter = (Value == true)
		getgenv().PolarAutoFarmBossEnabled = Value
		getgenv().PolarFastAttackEnabled = Value
		if PolarMastery then
			if Value then
				getgenv()._PolarForgeWantLevelFarm = false
				PolarMastery.AutoFarm = false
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

-- Register core Level Farm & Boss Hunter tasks with Polar.Forge priority arbiter
if Polar.Forge and type(Polar.Forge.Register) == "function" then
	Polar.Forge:Register({
		id = "level_farm",
		name = "Level Farm",
		category = "Farm",
		seas = { 1, 2, 3 },
		priority = 20,
		needs = { body = true, haki = true },
		requires = { remotes = { "CommF_" }, folders = { "workspace.Enemies" } },
		isEnabled = function()
			return getgenv()._PolarForgeWantLevelFarm == true
		end,
		onYield = function()
			getgenv().PolarAutoFarmEnabled = false
			if PolarMastery then PolarMastery.AutoFarm = false end
		end,
		onResume = function()
			if getgenv()._PolarForgeWantLevelFarm then
				getgenv().PolarAutoFarmEnabled = true
				getgenv().PolarFastAttackEnabled = true
				if PolarMastery then PolarMastery.AutoFarm = true end
			end
		end,
		stop = function()
			getgenv()._PolarForgeWantLevelFarm = false
			getgenv().PolarAutoFarmEnabled = false
			if PolarMastery then PolarMastery.AutoFarm = false end
		end,
	})
	Polar.Forge:Register({
		id = "boss_hunter",
		name = "Boss Hunter",
		category = "Boss",
		seas = { 1, 2, 3 },
		priority = 60,
		needs = { body = true, haki = true },
		requires = { remotes = { "CommF_" }, folders = { "workspace.Enemies" } },
		isEnabled = function()
			return getgenv()._PolarForgeWantBossHunter == true
		end,
		when = function()
			local target = getgenv().PolarSelectedBossToFarm or (PolarMastery and PolarMastery.SelectedBoss)
			if not target or target == "" then return false end
			local BS = Polar.BossSystem
			if BS and type(BS.GetBossStatusInfo) == "function" then
				local ok, info = pcall(BS.GetBossStatusInfo, target)
				if ok and info and info.status == "DEAD" and (tonumber(info.remainingSeconds) or 0) > 2 then
					return false
				end
			end
			return true
		end,
		onYield = function()
			getgenv().PolarAutoFarmBossEnabled = false
			if PolarMastery then PolarMastery.AutoFarmBoss = false end
		end,
		onResume = function()
			if getgenv()._PolarForgeWantBossHunter then
				getgenv().PolarAutoFarmBossEnabled = true
				getgenv().PolarFastAttackEnabled = true
				if PolarMastery then PolarMastery.AutoFarmBoss = true end
			end
		end,
		stop = function()
			getgenv()._PolarForgeWantBossHunter = false
			getgenv().PolarAutoFarmBossEnabled = false
			if PolarMastery then PolarMastery.AutoFarmBoss = false end
		end,
	})
end

-- ==================== COLUMNA 2: SPECIAL EVENTS & TYRANT (SEA 3 ONLY) ====================
if currentSeaCore == 3 then
local SecSpecialFarm = TabHome:AddSection("Tyrant & Special Farm")

Polar.Registry:BindToggle(SecSpecialFarm, {
	Name = "Auto Tyrant Skies",
	Desc = "turn on auto skill or gun shooting for destroying vases",
	Default = false,
	Callback = function(Value)
		getgenv()._PolarForgeWantTyrant = (Value == true)
		getgenv().PolarAutoTyrant = Value
	end
}, "Polar.AutoTyrant")

Polar.Registry:BindToggle(SecSpecialFarm, {
	Name = "Auto Dough King",
	Default = false,
	Callback = function(Value)
		getgenv()._PolarForgeWantDoughKing = (Value == true)
		getgenv().PolarAutoDoughKing = Value
		getgenv().PolarAutoDoughKingEnabled = Value
	end
}, "Polar.AutoDoughKing")

Polar.Registry:BindToggle(SecSpecialFarm, {
	Name = "Ignore Dough Items",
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
		getgenv()._PolarForgeWantCakePrince = (Value == true)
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
end -- Sea 3 only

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

-- TabMisc populated dynamically by polar_misc.lua & polar_alerts.lua

-- TabServers populated dynamically by polar_server_hop.lua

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
 if child.Name == "ErrorPrompt" and (AutoRejoinEnabled or getgenv().PolarAutoRejoinEnabled == true) then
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

-- Cargar motor global de World Timers (Full Moon, Chest Key, Fruit Spawn, Stock, True Server Uptime)
pcall(function()
	local timersLoaded = nil
	if type(getgenv().PolarLoadScript) == "function" then
		local ok, res = getgenv().PolarLoadScript("polar_timers.lua")
		if ok then timersLoaded = res end
	end
	if not timersLoaded and isfile and readfile then
		for _, p in ipairs({ "polar_timers.lua", "polarhub_repo/polar_timers.lua" }) do
			if isfile(p) then
				timersLoaded = loadstring(readfile(p), "@polar_timers.lua")()
				if timersLoaded then break end
			end
		end
	end
	if not timersLoaded then
		local base = getgenv().PolarBaseURL or "https://raw.githubusercontent.com/polarzhub/polarhub/refs/heads/main/"
		local buster = getgenv().PolarCacheBuster or ("?t=" .. tostring(os.time()))
		timersLoaded = loadstring(game:HttpGet(base .. "polar_timers.lua" .. buster), "@polar_timers.lua")()
	end
end)

-- Cargar motor global de Server Hop & Sea Travel (TabServers)
pcall(function()
	local hopLoaded = nil
	if type(getgenv().PolarLoadScript) == "function" then
		local ok, res = getgenv().PolarLoadScript("polar_server_hop.lua")
		if ok then hopLoaded = res end
	end
	if not hopLoaded and isfile and readfile then
		for _, p in ipairs({ "polar_server_hop.lua", "polarhub_repo/polar_server_hop.lua" }) do
			if isfile(p) then
				hopLoaded = loadstring(readfile(p), "@polar_server_hop.lua")()
				if hopLoaded then break end
			end
		end
	end
	if not hopLoaded then
		local base = getgenv().PolarBaseURL or "https://raw.githubusercontent.com/polarzhub/polarhub/refs/heads/main/"
		local buster = getgenv().PolarCacheBuster or ("?t=" .. tostring(os.time()))
		hopLoaded = loadstring(game:HttpGet(base .. "polar_server_hop.lua" .. buster), "@polar_server_hop.lua")()
	end
end)

-- Cargar motor global de Misc QoL, Movement V2, Visuals & Redeem Codes (TabMisc)
pcall(function()
	local miscLoaded = nil
	if type(getgenv().PolarLoadScript) == "function" then
		local ok, res = getgenv().PolarLoadScript("polar_misc.lua")
		if ok then miscLoaded = res end
	end
	if not miscLoaded and isfile and readfile then
		for _, p in ipairs({ "polar_misc.lua", "polarhub_repo/polar_misc.lua" }) do
			if isfile(p) then
				miscLoaded = loadstring(readfile(p), "@polar_misc.lua")()
				if miscLoaded then break end
			end
		end
	end
	if not miscLoaded then
		local base = getgenv().PolarBaseURL or "https://raw.githubusercontent.com/polarzhub/polarhub/refs/heads/main/"
		local buster = getgenv().PolarCacheBuster or ("?t=" .. tostring(os.time()))
		miscLoaded = loadstring(game:HttpGet(base .. "polar_misc.lua" .. buster), "@polar_misc.lua")()
	end
end)

-- Cargar motor global de Codigos categorizados y auto-escaner 1x/servidor (TabMisc -> CODES)
pcall(function()
	local codesLoaded = nil
	if type(getgenv().PolarLoadScript) == "function" then
		local ok, res = getgenv().PolarLoadScript("polar_codes.lua")
		if ok then codesLoaded = res end
	end
	if not codesLoaded and isfile and readfile then
		for _, p in ipairs({ "polar_codes.lua", "polarhub_repo/polar_codes.lua" }) do
			if isfile(p) then
				codesLoaded = loadstring(readfile(p), "@polar_codes.lua")()
				if codesLoaded then break end
			end
		end
	end
	if not codesLoaded then
		local base = getgenv().PolarBaseURL or "https://raw.githubusercontent.com/polarzhub/polarhub/refs/heads/main/"
		local buster = getgenv().PolarCacheBuster or ("?t=" .. tostring(os.time()))
		codesLoaded = loadstring(game:HttpGet(base .. "polar_codes.lua" .. buster), "@polar_codes.lua")()
	end
end)

-- Cargar motor global de Alertas & Discord Webhook conectado a Polar.Timers (TabMisc)
pcall(function()
	local alertsLoaded = nil
	if type(getgenv().PolarLoadScript) == "function" then
		local ok, res = getgenv().PolarLoadScript("polar_alerts.lua")
		if ok then alertsLoaded = res end
	end
	if not alertsLoaded and isfile and readfile then
		for _, p in ipairs({ "polar_alerts.lua", "polarhub_repo/polar_alerts.lua" }) do
			if isfile(p) then
				alertsLoaded = loadstring(readfile(p), "@polar_alerts.lua")()
				if alertsLoaded then break end
			end
		end
	end
	if not alertsLoaded then
		local base = getgenv().PolarBaseURL or "https://raw.githubusercontent.com/polarzhub/polarhub/refs/heads/main/"
		local buster = getgenv().PolarCacheBuster or ("?t=" .. tostring(os.time()))
		alertsLoaded = loadstring(game:HttpGet(base .. "polar_alerts.lua" .. buster), "@polar_alerts.lua")()
	end
end)

-- Cargar detector de actualizaciones en vivo y recarga segura en caliente (polar_updater.lua)
LoadPolarModuleSafe("polar_updater.lua")

-- Cargar modulo global Info, Versionado y Monitor de Funciones Activas (TabInfo)
pcall(function()
	local infoLoaded = nil
	if type(getgenv().PolarLoadScript) == "function" then
		local ok, res = getgenv().PolarLoadScript("polar_info.lua")
		if ok then infoLoaded = res end
	end
	if not infoLoaded and isfile and readfile then
		for _, p in ipairs({ "polar_info.lua", "polarhub_repo/polar_info.lua" }) do
			if isfile(p) then
				infoLoaded = loadstring(readfile(p), "@polar_info.lua")()
				if infoLoaded then break end
			end
		end
	end
	if not infoLoaded then
		local base = getgenv().PolarBaseURL or "https://raw.githubusercontent.com/polarzhub/polarhub/refs/heads/main/"
		local buster = getgenv().PolarCacheBuster or ("?t=" .. tostring(os.time()))
		infoLoaded = loadstring(game:HttpGet(base .. "polar_info.lua" .. buster), "@polar_info.lua")()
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
