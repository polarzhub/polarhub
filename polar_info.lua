--[[
    ==============================================================================
    POLAR HUB | LIVE INFO, VERSIONING & ACTIVE FEATURES MONITOR (polar_info.lua)
    Standalone, hot-reloadable module exposed globally via:
      - Polar.Info / getgenv().PolarInfo
    Populates the 'Info' tab (Polar.TabInfo) with:
      1. Version & Release status (SemVer v1.5.1+, commit SHA, remote update check)
      2. Global Modules health matrix (12 core/global modules in real time)
      3. Changelog viewer (latest releases)
      4. Real-time Active Features scanner across ALL Polar Hub systems
      5. Session, Performance & Player live telemetry (FPS, Ping, RAM, Sea, Home)
      6. Quick controls: Check Updates, Reload Hub, Copy Diagnostics, Emergency Stop
    ==============================================================================
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local StatsService = game:GetService("Stats")

local LocalPlayer = Players.LocalPlayer
while not LocalPlayer do
    task.wait(0.1)
    LocalPlayer = Players.LocalPlayer
end

local Polar = getgenv().Polar or {}
getgenv().Polar = Polar

-- Clean hot-reload lifecycle
local myInfoSession = (tonumber(getgenv()._PolarInfoSessionId) or 0) + 1
getgenv()._PolarInfoSessionId = myInfoSession

if type(getgenv()._PolarInfoCleanup) == "function" then
    pcall(getgenv()._PolarInfoCleanup)
end

local function isInfoSessionAlive()
    return getgenv()._PolarInfoSessionId == myInfoSession
end

local Info = {}
Info.AutoRefresh = true
Info.RefreshInterval = 1.0
Info.StartedAt = getgenv()._PolarHubStartedAt or os.time()
getgenv()._PolarHubStartedAt = Info.StartedAt

local _conns = {}
local _smoothedFps = 60
local _ui = {}

-- Smooth FPS tracker (lightweight EMA, zero allocations)
local _fpsConn = RunService.RenderStepped:Connect(function(dt)
    if not isInfoSessionAlive() then return end
    if dt and dt > 0.0005 and dt < 1.0 then
        local inst = 1 / dt
        _smoothedFps = _smoothedFps * 0.92 + inst * 0.08
    end
end)
table.insert(_conns, _fpsConn)

getgenv()._PolarInfoCleanup = function()
    for _, c in ipairs(_conns) do
        pcall(function() c:Disconnect() end)
    end
    table.clear(_conns)
end

-- ==============================================================================
-- HELPERS
-- ==============================================================================
local function notifyInfo(title, msg, dur)
    if Polar and type(Polar.Notify) == "function" then
        Polar.Notify(title, msg, dur or 3)
    elseif getgenv().PolarUI and type(getgenv().PolarUI.Notify) == "function" then
        pcall(function()
            getgenv().PolarUI:Notify({ Title = title, Content = msg, Duration = dur or 3 })
        end)
    end
end

local function setPara(para, text)
    if not para then return end
    if para.SetDesc then
        pcall(function() para:SetDesc(text) end)
    elseif para.Set then
        pcall(function() para:Set(text) end)
    elseif type(para) == "table" and para.Desc then
        pcall(function() para.Desc.Text = text end)
    end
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

local function formatUptime(sec)
    sec = math.max(0, math.floor(tonumber(sec) or 0))
    local h = math.floor(sec / 3600)
    local m = math.floor((sec % 3600) / 60)
    local s = sec % 60
    if h > 0 then
        return string.format("%02d:%02d:%02d", h, m, s)
    end
    return string.format("%02d:%02d", m, s)
end

local function formatShortNumber(n)
    n = tonumber(n) or 0
    if n >= 1e9 then return string.format("%.2fB", n / 1e9) end
    if n >= 1e6 then return string.format("%.2fM", n / 1e6) end
    if n >= 1e3 then return string.format("%.1fK", n / 1e3) end
    return tostring(math.floor(n))
end

local function detectSeaLabel()
    local pid = game.PlaceId
    if pid == 2753915549 or pid == 85211729168715 then return "Sea 1" end
    if pid == 4442272000 or pid == 79091703265657 or pid == 4442272183 then return "Sea 2" end
    if pid == 7449423635 or pid == 107567784013444 or pid == 100117331123089 or pid == 100117331123088 then return "Sea 3" end
    return "Place " .. tostring(pid)
end

local function getPingMs()
    local ping = nil
    pcall(function()
        local net = StatsService and StatsService:FindFirstChild("Network")
        local ssi = net and net:FindFirstChild("ServerStatsItem")
        local dp = ssi and ssi:FindFirstChild("Data Ping")
        if dp then ping = dp:GetValue() end
    end)
    return ping and math.floor(ping + 0.5) or nil
end

local function syncHeaderSubtitle()
    local ver = Polar.Version or getgenv().PolarVersion
    if not ver then return end
    local sub = (type(ver.GetSubTitle) == "function") and ver.GetSubTitle() or tostring(ver.Tag or "")
    pcall(function()
        local root = (gethui and gethui()) or game:GetService("CoreGui")
        local guiV4 = root and root:FindFirstChild("PolarUI_V4")
        if guiV4 then
            local dbg = guiV4:FindFirstChild("DEBUG_FRAME")
            local dbgTitle = dbg and dbg:FindFirstChild("TopBar") and dbg.TopBar:FindFirstChild("Title")
            if dbgTitle and dbgTitle:IsA("TextLabel") then
                dbgTitle.RichText = true
                dbgTitle.Text = string.format('POLAR <font color="#181818">DEBUG %s</font>', tostring(ver.Tag or ver.Current))
            end
            local speedTag = guiV4:FindFirstChild("SpeedTag", true)
            if speedTag and speedTag:IsA("TextLabel") then
                speedTag.Text = string.upper(tostring(ver.Tag or ver.Current)) .. " • U31"
            end
        end
        local gui = root and root:FindFirstChild("PolarHub_Onyx_UI")
        if gui then
            local lbl = gui:FindFirstChild("SubtitleHub", true)
            if lbl and lbl:IsA("TextLabel") then
                lbl.RichText = true
                lbl.Text = sub
            end
        end
    end)
end

-- ==============================================================================
-- 1. LIVE ACTIVE FEATURES SCANNER (Covers ALL Polar Hub subsystems)
-- ==============================================================================
function Info.CollectActiveFeatures()
    local env = getgenv()
    local pm = env.PolarMastery
    local se = env.PolarSeaEvents or Polar.SeaEvents
    local tf = env.PolarTreeFarm or Polar.TreeFarm
    local ev = env.PolarEvents or Polar.Events
    local esp = env.PolarGlobalESP or Polar.ESP
    local combat = Polar.Combat or env.PolarCombat

    local byCat = {}
    local flat = {}
    local function add(cat, label)
        byCat[cat] = byCat[cat] or {}
        table.insert(byCat[cat], label)
        table.insert(flat, label)
    end

    -- 1. Farm & Combate
    if env.PolarAutoFarmEnabled or (pm and pm.AutoFarm) then add("Farm", "Auto Farm") end
    if env.PolarAutoFarmNearestEnabled then add("Farm", "Auto Farm Nearest") end
    if env.PolarAutoFarmBossEnabled or (pm and pm.AutoFarmBoss) then
        local bn = tostring((pm and pm.SelectedBoss) or env.PolarSelectedBossToFarm or "Boss")
        add("Farm", "Auto Boss (" .. bn .. ")")
    end
    if env.PolarAutoFarmAllBossesEnabled or (pm and pm.AutoKillAllBosses) then add("Farm", "Auto All Bosses") end
    if pm and pm.AutoMastery then
        add("Farm", "Auto Mastery (" .. tostring(pm.MasteryTarget or "?") .. ")")
    end
    if env.PolarAutoBonesEnabled or (pm and pm.AutoBones) then add("Farm", "Auto Bones") end
    if env.PolarAutoSpinBones then add("Farm", "Auto Spin Bones") end
    if env.PolarAutoChestEnabled then add("Farm", "Auto Chest") end
    if env.PolarFastAttackEnabled then add("Farm", "Fast Attack") end
    if env.PolarAutoBusoEnabled ~= false and combat and combat.AutoBuso ~= false then
        add("Combate", "Auto Buso Haki")
    end

    -- 2. Misiones Sea 1/2/3
    if env.PolarAutoQuestEnabled then add("Misiones", "Auto Quest") end
    if env.PolarAutoHornedManEnabled then add("Misiones", "Auto Horned Man") end
    if env.PolarAutoCitizenEnabled then add("Misiones", "Auto Citizen") end
    if env.PolarAutoElitePiratesEnabled then add("Misiones", "Auto Elite Hunter") end
    if env.PolarAutoRipIndraEnabled then add("Misiones", "Auto rip_indra") end
    if env.PolarAutoDoughKingEnabled then add("Misiones", "Auto Dough King") end
    if env.PolarAutoCakePrinceEnabled then add("Misiones", "Auto Cake Prince") end
    if env.PolarAutoTyrant then add("Misiones", "Auto Tyrant") end
    if env.PolarAutoSaberExpertEnabled then add("Misiones", "Auto Saber") end
    if env.PolarAutoMobLeaderEnabled then add("Misiones", "Auto Mob Leader") end
    if env.PolarAutoBartiloEnabled then add("Misiones", "Auto Bartilo") end
    if env.PolarAutoAlchemistEnabled then add("Misiones", "Auto Alchemist") end
    if env.PolarAutoFactoryEnabled then add("Misiones", "Auto Factory") end

    -- 3. Sea Events, Barco & Tripulacion
    if se and type(se.Config) == "table" then
        local c = se.Config
        if c.AutoSail then
            add("Sea Events", string.format("Auto Sail (Lv%d)", tonumber(c.TargetDanger) or 5))
        end
        if c.AutoReboard then add("Sea Events", "Auto Abordar") end
        if c.AutoHuntEvents then add("Sea Events", "Auto Hunt Events") end
        if c.AutoBoost then add("Sea Events", "Auto Boost") end
        if c.AutoDodgeTerrorsharkFull then
            add("Sea Events", "Dodge Terror (Full)")
        elseif c.AutoHuntEvents and c.AutoDodgeTerrorshark then
            add("Sea Events", "Dodge Terror (Balanceado)")
        end
        if c.AutoCollectGems then add("Sea Events", "Auto Gemas") end
        if c.AutoTurretCannon or c.AutoBroadsideVolley then add("Sea Events", "Auto Canones") end
        if c.AutoRepairBoat then add("Sea Events", "Auto Reparar Barco") end
        if c.AutoPerfectClick then add("Sea Events", "Click Asegurado") end
        if c.AutoEatPlatter then add("Sea Events", "Auto Platter") end
        if c.AutoFish then add("Sea Events", "Auto Pesca") end
        if c.AutoSellFish then add("Sea Events", "Auto Vender Peces") end
        if c.WalkOnWater then add("Sea Events", "Caminar en Agua") end
        if c.StableBoatCamera then add("Sea Events", "Camara Estable") end
        if c.AutoAzureEmbers then add("Sea Events", "Auto Azure Embers") end
        if c.AutoPrehistoricDefend or c.AutoPrehistoricEggs then add("Sea Events", "Auto Prehistoric") end
        local preMod = Polar.Prehistoric or env.PolarPrehistoric
        if preMod and preMod.Config then
            if preMod.Config.FullyPrehistoric then
                add("Sea Events", "Fully Prehistoric")
            elseif type(preMod.IsOwned) == "function" and preMod.IsOwned() then
                add("Sea Events", "Prehistoric (" .. tostring(preMod.State and preMod.State.LastPolarRole or "ON") .. ")")
            end
        end
        local dojoMod = Polar.DragonDojo or env.PolarDragonDojo
        if dojoMod and dojoMod.Config then
            if dojoMod.Config.AutoFarmDragonstorm then add("Sea Events", "Unlock Dragonstorm")
            elseif dojoMod.Config.AutoUnlockDraco then add("Sea Events", "Unlock Draco")
            elseif dojoMod.Config.AutoDojoBelts then add("Sea Events", "Auto Dojo Belts")
            elseif dojoMod.Config.AutoBlazeEmbers then add("Sea Events", "Auto Blaze Embers")
            elseif dojoMod.Config.AutoDragonScale then add("Sea Events", "Auto Dragon Scale") end
        end
        if c.AutoDigTreasure then add("Sea Events", "Auto Tesoros") end
        if c.AutoChefDrops then add("Sea Events", "Auto Chef Drops") end
        if c.BoatTargetMode == "Seleccionado" and c.SelectedBoatRefKey then
            add("Sea Events", "Barco Fijado")
        end
        if se.State and se.State.Crew and se.State.Crew.YieldingToDriver then
            add("Sea Events", "Cedido a " .. tostring(se.State.Crew.DriverName or "Conductor"))
        elseif se.State and se.State.Crew and se.State.Crew.MissingNames and #se.State.Crew.MissingNames > 0 then
            add("Sea Events", "Esperando Tripulacion")
        end
    end
    local m3d = env.PolarSeaMap3D or Polar.SeaMap3D
    if m3d and type(m3d.IsOpen) == "function" then
        local okOpen, isOpen = pcall(m3d.IsOpen)
        if okOpen and isOpen then add("Sea Events", "Mapa 3D Abierto") end
    end

    -- 4. Tree Farm
    if tf and type(tf.Config) == "table" and tf.Config.Enabled then
        add("Tree Farm", "Auto Tree Farm (" .. tostring(tf.Config.Preset or "WoodenPlank") .. ")")
    end

    -- 5. Eventos Estacionales (Navidad 2026)
    if ev and type(ev.Config) == "table" then
        local ec = ev.Config
        if ec.AutoGiftBoxes then add("Eventos", "Auto Cajas Navidad") end
        if ec.AutoChimneys then add("Eventos", "Auto Chimeneas") end
        if ec.AutoCandyMobs then add("Eventos", "Auto Candy Mobs") end
        if ec.AutoGiantPresent then add("Eventos", "Auto Regalo Gigante") end
        if ec.AutoKrampusBoss then add("Eventos", "Auto Krampus") end
        if ec.ESPEnabled or ec.ESPBoxes then add("Eventos", "ESP Navidad") end
    end

    -- 6. ESP Global
    if esp and type(esp.Config) == "table" and esp.Config.Enabled then
        local ec = esp.Config
        local layers = {
            { "Players", "Jugadores" },
            { "Bosses", "Bosses" },
            { "RaidBosses", "Raid Boss" },
            { "Mobs", "Mobs" },
            { "NPCs", "NPCs" },
            { "Boats", "Barcos" },
            { "Fruits", "Frutas" },
            { "InstinctFruits", "Frutas V2" },
            { "Berries", "Bayas" },
            { "Chests", "Cofres" },
            { "Islands", "Islas" },
            { "Specials", "Raros" },
        }
        for _, pair in ipairs(layers) do
            if ec[pair[1]] == true then
                add("ESP", pair[2])
            end
        end
    end

    local order = { "Farm", "Combate", "Misiones", "Sea Events", "Tree Farm", "Eventos", "ESP" }
    local lines = { string.format("Activas: %d", #flat) }
    if #flat == 0 then
        table.insert(lines, "Ninguna funcion automatizada activa.")
    else
        for _, cat in ipairs(order) do
            local items = byCat[cat]
            if items and #items > 0 then
                table.insert(lines, cat .. ": " .. table.concat(items, ", "))
            end
        end
    end

    return {
        total = #flat,
        byCategory = byCat,
        flat = flat,
        text = table.concat(lines, "\n"),
    }
end

-- ==============================================================================
-- 2. GLOBAL MODULES HEALTH MATRIX
-- ==============================================================================
function Info.CollectModulesStatus()
    local env = getgenv()
    local ver = Polar.Version or env.PolarVersion
    local inv = Polar.Inventory or env.PolarInventory
    local invCount = nil
    if inv and type(inv.IsReady) == "function" and inv.IsReady() and type(inv.GetAll) == "function" then
        local okA, all = pcall(inv.GetAll)
        if okA and type(all) == "table" then invCount = #all end
    end

    local entries = {
        { name = "Database", ok = ((Polar.DB or env.PolarDB) ~= nil and (Polar.DB or env.PolarDB)._Loaded == true) },
        { name = "Polar Forge", ok = ((Polar.Forge or env.PolarForge) ~= nil and (Polar.Forge or env.PolarForge)._Loaded == true) },
        { name = "Live Updater", ok = ((Polar.Updater or env.PolarUpdater) ~= nil and (Polar.Updater or env.PolarUpdater)._Loaded == true) },
        { name = "Version", ok = (ver ~= nil and ver._Loaded == true), extra = ver and ver.Tag or nil },
        { name = "World Timers", ok = ((Polar.Timers or env.PolarTimers) ~= nil and (Polar.Timers or env.PolarTimers)._Loaded == true) },
        { name = "Server Hop", ok = ((Polar.ServerHop or env.PolarServerHop) ~= nil and (Polar.ServerHop or env.PolarServerHop)._Loaded == true) },
        { name = "Misc QoL", ok = ((Polar.Misc or env.PolarMisc) ~= nil and (Polar.Misc or env.PolarMisc)._Loaded == true) },
        { name = "Codes", ok = ((Polar.Codes or env.PolarCodes) ~= nil and (Polar.Codes or env.PolarCodes)._Loaded == true) },
        { name = "Alerts/Webhook", ok = ((Polar.Alerts or env.PolarAlerts) ~= nil and (Polar.Alerts or env.PolarAlerts)._Loaded == true) },
        { name = "Info", ok = true, extra = "v" .. tostring(myInfoSession) },
        { name = "Integrity V2", ok = (Polar.Diagnostics ~= nil and Polar.Diagnostics._IntegrityV2 == true) },
        { name = "Inventory", ok = (inv ~= nil and inv._Loaded == true), extra = invCount and (tostring(invCount) .. " items") or nil },
        { name = "Teleport/Travel", ok = (Polar.Teleport ~= nil and Polar.Teleport._Loaded == true and Polar.Travel ~= nil) },
        { name = "World/Detection", ok = (Polar.World ~= nil and Polar.World._Loaded == true) },
        { name = "Combat", ok = ((Polar.Combat or env.PolarCombat) ~= nil) },
        { name = "Mastery", ok = (env.PolarMastery ~= nil) },
        { name = "ESP Global", ok = ((env.PolarGlobalESP or Polar.ESP) ~= nil) },
        { name = "Sea Events", ok = ((env.PolarSeaEvents or Polar.SeaEvents) ~= nil), extra = ((env.PolarSeaEvents and env.PolarSeaEvents.Crew) and "Crew ON" or nil) },
        { name = "Events", ok = ((env.PolarEvents or Polar.Events) ~= nil) },
        { name = "Tree Farm", ok = ((env.PolarTreeFarm or Polar.TreeFarm) ~= nil) },
    }
    if (Polar.GetSea and Polar.GetSea()) == 3 then
        local kit = Polar.Kitsune or env.PolarKitsune
        table.insert(entries, { name = "Kitsune Island", ok = (kit ~= nil and kit._Loaded == true) })
        local pre = Polar.Prehistoric or env.PolarPrehistoric
        table.insert(entries, { name = "Prehistoric Island", ok = (pre ~= nil and pre._Loaded == true) })
        local dojo = Polar.DragonDojo or env.PolarDragonDojo
        table.insert(entries, { name = "Dojo & Draco", ok = (dojo ~= nil and dojo._Loaded == true) })
    end

    local loaded = 0
    local rows = {}
    for _, e in ipairs(entries) do
        if e.ok then loaded = loaded + 1 end
        local tag = e.ok and "ON" or "OFF"
        local suffix = (e.ok and e.extra) and (" (" .. e.extra .. ")") or ""
        table.insert(rows, string.format("[%s] %s%s", tag, e.name, suffix))
    end

    -- Format compactly in 2 items per line so it stays neat and scannable
    local compact = { string.format("Cargados: %d/%d", loaded, #entries) }
    for i = 1, #rows, 2 do
        if rows[i + 1] then
            table.insert(compact, rows[i] .. "  |  " .. rows[i + 1])
        else
            table.insert(compact, rows[i])
        end
    end

    return {
        loaded = loaded,
        total = #entries,
        entries = entries,
        text = table.concat(compact, "\n"),
    }
end

-- ==============================================================================
-- 3. SESSION, PERFORMANCE & PLAYER TELEMETRY
-- ==============================================================================
function Info.CollectSessionStats()
    local timers = Polar.Timers or getgenv().PolarTimers
    local playedStr = (timers and type(timers.GetTimePlayed) == "function")
        and timers.GetTimePlayed().formatted
        or formatUptime(os.time() - (Info.StartedAt or os.time()))
    local srvUptimeStr = (timers and type(timers.GetServerUptime) == "function")
        and timers.GetServerUptime().formatted
        or formatUptime(workspace.DistributedGameTime)
    local perf = (timers and type(timers.GetPerfStats) == "function") and timers.GetPerfStats() or nil
    local fps = perf and perf.fps or math.floor(_smoothedFps + 0.5)
    local ping = perf and math.floor((perf.ping or 0) + 0.5) or getPingMs()
    local cvStr = (perf and perf.cv) and string.format(" (%d%%CV)", perf.cv) or ""
    local memMb = (type(gcinfo) == "function") and (gcinfo() / 1024) or 0
    local sea = detectSeaLabel()
    local pv = game.PlaceVersion

    local lvl, beli, frags, fruit, bones = "?", "?", "?", "?", "?"
    local inv = Polar.Inventory or getgenv().PolarInventory
    if inv and type(inv.GetCurrencies) == "function" then
        local okC, cur = pcall(inv.GetCurrencies)
        if okC and type(cur) == "table" then
            lvl = tostring(cur.Level or "?")
            beli = "$" .. formatShortNumber(cur.Beli or 0)
            frags = formatShortNumber(cur.Fragments or 0)
            fruit = (cur.DevilFruit ~= "" and cur.DevilFruit) or "Ninguna"
            bones = tostring(cur.Bones or 0)
        end
    else
        local d = LocalPlayer:FindFirstChild("Data")
        if d then
            lvl = d:FindFirstChild("Level") and tostring(d.Level.Value) or "?"
            beli = d:FindFirstChild("Beli") and ("$" .. formatShortNumber(d.Beli.Value)) or "?"
            frags = d:FindFirstChild("Fragments") and formatShortNumber(d.Fragments.Value) or "?"
            fruit = d:FindFirstChild("DevilFruit") and tostring(d.DevilFruit.Value) or "?"
        end
    end

    local homeName = "N/A"
    if Polar.Travel and type(Polar.Travel.GetHomePointInfo) == "function" then
        local okH, hInfo = pcall(Polar.Travel.GetHomePointInfo)
        if okH and type(hInfo) == "table" and hInfo.name then
            homeName = hInfo.name
        end
    end

    local islandName = "?"
    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if hrp and Polar.World and type(Polar.World.GetNearestIslandName) == "function" then
        local okI, iName = pcall(Polar.World.GetNearestIslandName, Polar.World, hrp.Position)
        if okI and type(iName) == "string" and iName ~= "" then
            islandName = iName
        end
    end

    local pingStr = ping and (tostring(ping) .. "ms" .. cvStr) or "N/A"
    local text = string.format(
        "Played: %s | Server: %s\nFPS: %d | Ping: %s | RAM: %.1f MB\nServidor: %s (PV %d) | Jugadores: %d\nLv.%s | %s | Frags: %s | Bones: %s\nFruta: %s | Home: %s | Zona: %s",
        playedStr, srvUptimeStr,
        fps, pingStr, memMb,
        sea, tonumber(pv) or 0, #Players:GetPlayers(),
        lvl, beli, frags, bones,
        fruit, homeName, islandName
    )

    return {
        uptime = playedStr,
        serverUptime = srvUptimeStr,
        fps = fps,
        ping = ping,
        memMb = memMb,
        sea = sea,
        placeVersion = pv,
        text = text,
    }
end

-- ==============================================================================
-- 4. VERSION CARD, DIAGNOSTIC REPORT & EMERGENCY GLOBAL STOP
-- ==============================================================================
function Info.FormatVersionCard()
    local ver = Polar.Version or getgenv().PolarVersion
    if not ver then
        return "Version: No cargada (polar_version.lua)"
    end
    local commit = ver.GetCommitShort and ver.GetCommitShort() or "?"
    local lastCheck = ver.GetLastRemoteCheck and ver.GetLastRemoteCheck() or nil
    local updLine = "Actualizacion: Sin comprobar (pulsa Buscar)"
    if lastCheck then
        if lastCheck.status == "up_to_date" then
            updLine = "Actualizacion: Al dia (" .. tostring(lastCheck.remoteCommit or commit) .. ")"
        elseif lastCheck.status == "update_available" then
            updLine = string.format("Actualizacion: Disponible v%s!", tostring(lastCheck.remoteVer))
        elseif lastCheck.status == "ahead" then
            updLine = string.format("Actualizacion: Build local adelantada (remoto v%s)", tostring(lastCheck.remoteVer))
        else
            updLine = "Actualizacion: " .. tostring(lastCheck.message or "Offline")
        end
    end

    return string.format(
        "Version: %s (%s • %s) | Build #%d\nCommit: %s | Fecha: %s\nJuego: %s\n%s",
        tostring(ver.Tag or ver.Current),
        tostring(ver.Codename or "Powerhouse"),
        tostring(ver.Channel or "Official"),
        tonumber(ver.BuildNumber) or 0,
        tostring(commit),
        tostring(ver.ReleaseDate or "?"),
        tostring(ver.GameTarget or "Blox Fruits"),
        updLine
    )
end

function Info.BuildDiagnosticReport()
    local ver = Polar.Version or getgenv().PolarVersion
    local mods = Info.CollectModulesStatus()
    local active = Info.CollectActiveFeatures()
    local sess = Info.CollectSessionStats()
    return table.concat({
        "=== POLAR HUB DIAGNOSTIC ===",
        "Version: " .. tostring(ver and ver.Tag or "N/A") .. " | Commit: " .. tostring(ver and ver.GetCommitShort() or "?"),
        "Sea: " .. sess.sea .. " | PlaceId: " .. tostring(game.PlaceId) .. " | PlaceVersion: " .. tostring(game.PlaceVersion),
        string.format("FPS: %d | Ping: %s | RAM: %.1f MB | Uptime: %s", sess.fps, tostring(sess.ping or "N/A"), sess.memMb, sess.uptime),
        "Modulos (" .. tostring(mods.loaded) .. "/" .. tostring(mods.total) .. "): " .. table.concat((function()
            local t = {}
            for _, e in ipairs(mods.entries) do
                table.insert(t, e.name .. "=" .. (e.ok and "ON" or "OFF"))
            end
            return t
        end)(), ", "),
        "Activas (" .. tostring(active.total) .. "): " .. (#active.flat > 0 and table.concat(active.flat, ", ") or "Ninguna"),
    }, "\n")
end

function Info.StopAllActive()
    local forge = Polar.Forge or getgenv().PolarForge
    if forge and type(forge.PanicStop) == "function" then
        pcall(forge.PanicStop, forge, "info_stop_all")
        Info.RefreshUI()
        return
    end
    local env = getgenv()
    local flags = {
        "PolarAutoFarmEnabled", "PolarAutoFarmNearestEnabled", "PolarAutoFarmBossEnabled",
        "PolarAutoFarmAllBossesEnabled", "PolarAutoBonesEnabled", "PolarAutoSpinBones",
        "PolarAutoChestEnabled", "PolarFastAttackEnabled", "PolarAutoQuestEnabled",
        "PolarAutoHornedManEnabled", "PolarAutoCitizenEnabled", "PolarAutoElitePiratesEnabled",
        "PolarAutoRipIndraEnabled", "PolarAutoDoughKingEnabled", "PolarAutoCakePrinceEnabled",
        "PolarAutoTyrant", "PolarAutoSaberExpertEnabled", "PolarAutoMobLeaderEnabled",
        "PolarAutoBartiloEnabled", "PolarAutoAlchemistEnabled", "PolarAutoFactoryEnabled",
    }
    for _, k in ipairs(flags) do
        env[k] = false
    end

    if env.PolarMastery and type(env.PolarMastery.StopAll) == "function" then
        pcall(env.PolarMastery.StopAll, env.PolarMastery)
    end
    local se = env.PolarSeaEvents or Polar.SeaEvents
    if se and type(se.StopAll) == "function" then
        pcall(se.StopAll)
    end
    local tf = env.PolarTreeFarm or Polar.TreeFarm
    if tf and type(tf.Stop) == "function" then
        pcall(tf.Stop)
    elseif tf and type(tf.Config) == "table" then
        tf.Config.Enabled = false
    end
    local ev = env.PolarEvents or Polar.Events
    if ev and type(ev.Config) == "table" then
        ev.Config.AutoGiftBoxes = false
        ev.Config.AutoChimneys = false
        ev.Config.AutoCandyMobs = false
        ev.Config.AutoGiantPresent = false
        ev.Config.AutoKrampusBoss = false
    end
    if Polar.Teleport and type(Polar.Teleport.Cancel) == "function" then
        pcall(Polar.Teleport.Cancel, Polar.Teleport)
    end
    local combat = Polar.Combat or env.PolarCombat
    if combat and type(combat.ReleaseHover) == "function" then
        pcall(combat.ReleaseHover, combat)
    end
    Info.RefreshUI()
end

function Info.RefreshUI()
    if _ui.ParaVersion then
        setPara(_ui.ParaVersion, Info.FormatVersionCard())
    end
    if _ui.ParaModules then
        setPara(_ui.ParaModules, Info.CollectModulesStatus().text)
    end
    if _ui.ParaActive then
        setPara(_ui.ParaActive, Info.CollectActiveFeatures().text)
    end
    if _ui.ParaSession then
        setPara(_ui.ParaSession, Info.CollectSessionStats().text)
    end
    if _ui.ParaTimers then
        local timers = Polar.Timers or getgenv().PolarTimers
        if timers and type(timers.FormatSummary) == "function" then
            setPara(_ui.ParaTimers, timers.FormatSummary())
        end
    end
    if _ui.ParaUpdater then
        local upd = Polar.Updater or getgenv().PolarUpdater
        if upd and type(upd.FormatStatusCard) == "function" then
            setPara(_ui.ParaUpdater, upd:FormatStatusCard())
        end
    end
    if _ui.ParaForge then
        local forge = Polar.Forge or getgenv().PolarForge
        if forge and type(forge.FormatTasksSummary) == "function" then
            setPara(_ui.ParaForge, forge:FormatTasksSummary())
        end
    end
    if _ui.ParaErrors then
        local forge = Polar.Forge or getgenv().PolarForge
        if forge and type(forge.FormatErrorsSummary) == "function" then
            setPara(_ui.ParaErrors, forge:FormatErrorsSummary())
        end
    end
    if _ui.ParaDB then
        local db = Polar.DB or getgenv().PolarDB
        if db and type(db.FormatSummary) == "function" then
            setPara(_ui.ParaDB, db:FormatSummary())
        end
    end
    if _ui.ParaChangelog then
        local ver = Polar.Version or getgenv().PolarVersion
        setPara(_ui.ParaChangelog, (ver and ver.FormatChangelogEntry and ver.FormatChangelogEntry(1)) or ((ver and ver.FormatChangelog and ver.FormatChangelog(1)) or "Sin changelog"))
    end
    if _ui.ParaChangelogPrev then
        local ver = Polar.Version or getgenv().PolarVersion
        setPara(_ui.ParaChangelogPrev, (ver and ver.FormatChangelogRange and ver.FormatChangelogRange(2, 3)) or "")
    end
end

-- ==============================================================================
-- 5. UI CONSTRUCTION (Tab 'Info')
-- ==============================================================================
local function BuildUI()
    local TabInfo = Polar.TabInfo or getgenv().PolarTabInfo
    if not TabInfo then
        local Window = Polar.Window or getgenv().PolarWindow
        if Window and type(Window.MakeTab) == "function" then
            TabInfo = Window:MakeTab({ Title = "Info", Icon = "rbxassetid://83474083071373" })
            Polar.TabInfo = TabInfo
            getgenv().PolarTabInfo = TabInfo
        end
    end
    if not TabInfo then return end

    clearTabSections(TabInfo)
    syncHeaderSubtitle()

    -- ================= SECTION 1: SYSTEM INFO =================
    local SecVer = TabInfo:AddSection("System Info")
    _ui.ParaVersion = SecVer:AddParagraph({
        Title = "Polar Hub Version",
        Text = Info.FormatVersionCard(),
    })
    _ui.ParaModules = SecVer:AddParagraph({
        Title = "Modulos Globales",
        Text = Info.CollectModulesStatus().text,
    })
    SecVer:AddButton({
        Name = "Copy Diagnostics",
        Callback = function()
            local report = Info.BuildDiagnosticReport()
            if type(setclipboard) == "function" then
                pcall(setclipboard, report)
                notifyInfo("Diagnostico", "Resumen copiado al portapapeles.", 3)
            else
                print(report)
                notifyInfo("Diagnostico", "Impreso en consola (sin setclipboard).", 3)
            end
        end,
    })

    -- ================= SECTION 2: UPDATE CENTER (DEDICATED & POLISHED) =================
    local SecUpd = TabInfo:AddSection("Update")
    local upd = Polar.Updater or getgenv().PolarUpdater
    local ver = Polar.Version or getgenv().PolarVersion
    -- Col 1: Live Updater | Col 2: Latest Release
    _ui.ParaUpdater = SecUpd:AddParagraph({
        Title = "Live Updater",
        Text = (upd and upd.FormatStatusCard and upd:FormatStatusCard()) or Info.FormatVersionCard(),
    })
    _ui.ParaChangelog = SecUpd:AddParagraph({
        Title = "What's New",
        Text = (ver and ver.FormatChangelogEntry and ver.FormatChangelogEntry(1)) or ((ver and ver.FormatChangelog and ver.FormatChangelog(1)) or "Sin changelog"),
    })
    -- Col 1: Auto-Check | Col 2: Previous Releases
    SecUpd:AddToggle({
        Name = "Auto-Check (2m)",
        Default = (upd == nil) or (upd.AutoCheck ~= false),
        Callback = function(v)
            local u = Polar.Updater or getgenv().PolarUpdater
            if u and type(u.SetAutoCheck) == "function" then
                u:SetAutoCheck(v)
            end
            Info.RefreshUI()
        end,
    })
    _ui.ParaChangelogPrev = SecUpd:AddParagraph({
        Title = "Previous",
        Text = (ver and ver.FormatChangelogRange and ver.FormatChangelogRange(2, 3)) or "",
    })
    -- Col 1: Check Updates | Col 2: Update Now
    SecUpd:AddButton({
        Name = "Check Updates",
        Callback = function()
            task.spawn(function()
                local u = Polar.Updater or getgenv().PolarUpdater
                if u and type(u.CheckNow) == "function" then
                    notifyInfo("Update", "Checking GitHub...", 2)
                    local res = u:CheckNow(true, true)
                    Info.RefreshUI()
                    if res.status ~= "update_available" then
                        notifyInfo("Update", tostring(res.message or res.status), 3.5)
                    end
                else
                    local v = Polar.Version or getgenv().PolarVersion
                    if v and type(v.CheckRemoteUpdate) == "function" then
                        local res = v.CheckRemoteUpdate(true)
                        Info.RefreshUI()
                        notifyInfo("Update", tostring(res.message), 3.5)
                    end
                end
            end)
        end,
    })
    SecUpd:AddButton({
        Name = "Update Now",
        Callback = function()
            task.spawn(function()
                local u = Polar.Updater or getgenv().PolarUpdater
                if u and type(u.ApplyUpdate) == "function" then
                    local sha = u.LastCheck and u.LastCheck.fullSha or nil
                    u:ApplyUpdate(sha)
                else
                    notifyInfo("Update", "Updater module not loaded.", 3)
                end
            end)
        end,
    })
    -- Col 1: Reload Latest
    SecUpd:AddButton({
        Name = "Reload Latest",
        Callback = function()
            task.spawn(function()
                local u = Polar.Updater or getgenv().PolarUpdater
                if u and type(u.ApplyUpdate) == "function" then
                    u:ApplyUpdate(nil)
                else
                    notifyInfo("Polar Hub", "Reloading latest...", 3)
                    getgenv().PolarUseLocal = false
                    local ok, err = pcall(function()
                        local url = "https://raw.githubusercontent.com/polarzhub/polarhub/refs/heads/main/main.lua?t=" .. tostring(os.time())
                        local fn, cErr = loadstring(game:HttpGet(url), "@main.lua")
                        if not fn then error(tostring(cErr), 0) end
                        fn()
                    end)
                    if not ok then
                        notifyInfo("Polar Hub", "Reload error: " .. tostring(err), 4)
                    end
                end
            end)
        end,
    })
    if upd and type(upd.OnStatusChanged) == "function" then
        upd:OnStatusChanged(function()
            if _ui.ParaUpdater then
                setPara(_ui.ParaUpdater, upd:FormatStatusCard())
            end
        end)
    end

    -- ================= SECTION 3: FORGE TASKS (PRIORITY ARBITER) =================
    local SecForge = TabInfo:AddSection("Forge Tasks")
    local forge = Polar.Forge or getgenv().PolarForge
    _ui.ParaForge = SecForge:AddParagraph({
        Title = "Priority Arbiter",
        Text = (forge and forge.FormatTasksSummary and forge:FormatTasksSummary()) or "Forge unavailable.",
    })
    local selectedTaskId = "level_farm"
    local taskIds = {}
    if forge and type(forge.Tasks) == "table" then
        for id in pairs(forge.Tasks) do table.insert(taskIds, id) end
    end
    local curSeaForTasks = (Polar.GetSea and Polar.GetSea()) or 0
    local defaultsForSea = (curSeaForTasks == 2)
        and { "sea_events", "sea2_factory", "events_xmas", "boss_hunter", "sea2_bartilo", "sea2_alchemist", "tree_farm", "level_farm" }
        or ((curSeaForTasks == 3)
            and { "sea_events", "prehistoric_island", "s3_tyrant", "kitsune_island", "s3_dough_cake", "dragon_dojo", "events_xmas", "s3_elite", "boss_hunter", "s3_horned_man", "s3_citizen", "s3_bones", "tree_farm", "level_farm" }
            or { "events_xmas", "boss_hunter", "tree_farm", "level_farm" })
    for _, did in ipairs(defaultsForSea) do
        local exists = false
        for _, x in ipairs(taskIds) do if x == did then exists = true break end end
        if not exists then table.insert(taskIds, did) end
    end
    table.sort(taskIds)
    if #taskIds > 0 then selectedTaskId = taskIds[1] end
    SecForge:AddDropdown({
        Name = "Select Task",
        Options = taskIds,
        Default = selectedTaskId,
        Callback = function(v) selectedTaskId = tostring(v) end,
    })
    SecForge:AddSlider({
        Name = "Task Priority",
        Min = 0,
        Max = 100,
        Default = (forge and forge.Tasks and forge.Tasks[selectedTaskId] and forge.Tasks[selectedTaskId].priority) or 20,
        Step = 5,
        Callback = function(v)
            local f = Polar.Forge or getgenv().PolarForge
            if f and type(f.SetPriority) == "function" then
                f:SetPriority(selectedTaskId, v)
                Info.RefreshUI()
            end
        end,
    })
    SecForge:AddButton({
        Name = "Pause Task 5m",
        Callback = function()
            local f = Polar.Forge or getgenv().PolarForge
            if f and type(f.PauseTask) == "function" then
                f:PauseTask(selectedTaskId, 300)
                Info.RefreshUI()
                notifyInfo("Forge", selectedTaskId .. " paused 5m.", 2.5)
            end
        end,
    })
    SecForge:AddButton({
        Name = "Resume Task",
        Callback = function()
            local f = Polar.Forge or getgenv().PolarForge
            if f and type(f.ResumeTask) == "function" then
                f:ResumeTask(selectedTaskId)
                Info.RefreshUI()
                notifyInfo("Forge", selectedTaskId .. " resumed.", 2.5)
            end
        end,
    })
    SecForge:AddButton({
        Name = "Panic Stop",
        Callback = function()
            Info.StopAllActive()
            notifyInfo("Panic Stop", "All tasks, leases & tweens stopped.", 3)
        end,
    })

    -- ================= SECTION 4: ERROR BOX (BLACK BOX & UPDATE PROBE) =================
    local SecErr = TabInfo:AddSection("Error Box")
    _ui.ParaErrors = SecErr:AddParagraph({
        Title = "Black Box (Grouped)",
        Text = (forge and forge.FormatErrorsSummary and forge:FormatErrorsSummary()) or "No Black Box.",
    })
    SecErr:AddButton({
        Name = "Run Update Probe",
        Callback = function()
            task.spawn(function()
                local f = Polar.Forge or getgenv().PolarForge
                if f and type(f.RunUpdateProbe) == "function" then
                    f:RunUpdateProbe(false)
                    Info.RefreshUI()
                end
            end)
        end,
    })
    SecErr:AddButton({
        Name = "Copy Error Report",
        Callback = function()
            local f = Polar.Forge or getgenv().PolarForge
            local rep = (f and type(f.BuildErrorReport) == "function") and f:BuildErrorReport(12) or Info.BuildDiagnosticReport()
            if type(setclipboard) == "function" then
                pcall(setclipboard, rep)
                notifyInfo("Error Box", "Report copied to clipboard.", 3)
            else
                print(rep)
                notifyInfo("Error Box", "Printed to console.", 3)
            end
        end,
    })
    SecErr:AddButton({
        Name = "Retry Quarantined",
        Callback = function()
            local f = Polar.Forge or getgenv().PolarForge
            local n = (f and type(f.RetryAllQuarantined) == "function") and f:RetryAllQuarantined() or 0
            Info.RefreshUI()
            notifyInfo("Error Box", "Cleared quarantine on " .. tostring(n) .. " task(s).", 2.5)
        end,
    })
    SecErr:AddButton({
        Name = "Clear Errors",
        Callback = function()
            local f = Polar.Forge or getgenv().PolarForge
            if f and type(f.ClearErrors) == "function" then
                f:ClearErrors()
                Info.RefreshUI()
                notifyInfo("Error Box", "Error history cleared.", 2.5)
            end
        end,
    })

    -- ================= SECTION 5: DATABASE (PER-USER PROFILES & TELEMETRY) =================
    local SecDB = TabInfo:AddSection("Database")
    local db = Polar.DB or getgenv().PolarDB
    _ui.ParaDB = SecDB:AddParagraph({
        Title = "PolarDB (Per-User)",
        Text = (db and db.FormatSummary and db:FormatSummary()) or "PolarDB unavailable.",
    })
    local profileList = (db and type(db.ListProfiles) == "function") and db:ListProfiles() or { "Default" }
    local activeProf = (db and type(db.GetActiveProfileName) == "function") and db:GetActiveProfileName() or "Default"
    local selectedProf = activeProf
    SecDB:AddDropdown({
        Name = "Profile Slot",
        Options = profileList,
        Default = activeProf,
        Callback = function(v)
            selectedProf = tostring(v)
            local d = Polar.DB or getgenv().PolarDB
            if d and type(d.SwitchProfile) == "function" and selectedProf ~= d:GetActiveProfileName() then
                local ok, msg = d:SwitchProfile(selectedProf)
                Info.RefreshUI()
                notifyInfo("Database", ok and ("Switched to " .. selectedProf) or tostring(msg), 3)
            end
        end,
    })
    local newProfName = ""
    SecDB:AddTextBox({
        Name = "New Profile Name",
        Placeholder = "AFK_Farm",
        Default = "",
        Callback = function(v) newProfName = tostring(v or "") end,
    })
    SecDB:AddButton({
        Name = "Create/Clone Slot",
        Callback = function()
            local d = Polar.DB or getgenv().PolarDB
            if d and type(d.CreateProfile) == "function" and newProfName ~= "" then
                local created = d:CreateProfile(newProfName, true)
                Info.RefreshUI()
                notifyInfo("Database", "Saved slot: " .. tostring(created), 3)
            else
                notifyInfo("Database", "Enter a profile name first.", 2.5)
            end
        end,
    })
    SecDB:AddButton({
        Name = "Save & Backup Now",
        Callback = function()
            local d = Polar.DB or getgenv().PolarDB
            if d then
                if type(d.SaveCurrentIntoProfile) == "function" then d:SaveCurrentIntoProfile() end
                local snap = (type(d.CreateSnapshot) == "function") and d:CreateSnapshot("manual") or nil
                Info.RefreshUI()
                notifyInfo("Database", snap and "Saved + backup created." or "Saved.", 2.5)
            end
        end,
    })
    SecDB:AddButton({
        Name = "Restore Last Backup",
        Callback = function()
            local d = Polar.DB or getgenv().PolarDB
            if d and type(d.RestoreSnapshot) == "function" then
                local ok, info = d:RestoreSnapshot()
                Info.RefreshUI()
                notifyInfo("Database", ok and "Backup restored." or tostring(info), 3)
            end
        end,
    })
    SecDB:AddButton({
        Name = "Export Profile",
        Callback = function()
            local d = Polar.DB or getgenv().PolarDB
            if d and type(d.ExportProfile) == "function" then
                local str, err = d:ExportProfile(selectedProf)
                if str then
                    if type(setclipboard) == "function" then
                        pcall(setclipboard, str)
                        notifyInfo("Database", "POLARDB1 string copied (" .. tostring(#str) .. "B).", 3)
                    else
                        print(str)
                        notifyInfo("Database", "Printed POLARDB1 string to console.", 3)
                    end
                else
                    notifyInfo("Database", tostring(err), 3)
                end
            end
        end,
    })
    local importBuf = ""
    SecDB:AddTextBox({
        Name = "Import POLARDB1",
        Placeholder = "POLARDB1:...",
        Default = "",
        Callback = function(v) importBuf = tostring(v or "") end,
    })
    SecDB:AddButton({
        Name = "Import Profile",
        Callback = function()
            local d = Polar.DB or getgenv().PolarDB
            if d and type(d.ImportProfile) == "function" and importBuf ~= "" then
                local ok, res = d:ImportProfile(importBuf)
                Info.RefreshUI()
                notifyInfo("Database", ok and ("Imported: " .. tostring(res)) or ("Error: " .. tostring(res)), 3.5)
            else
                notifyInfo("Database", "Paste a POLARDB1 string first.", 2.5)
            end
        end,
    })

    -- ================= COL 2: MONITOR EN VIVO =================
    local SecLive = TabInfo:AddSection("Monitor en Vivo")
    _ui.ParaActive = SecLive:AddParagraph({
        Title = "Funciones Activas",
        Text = Info.CollectActiveFeatures().text,
    })
    _ui.ParaSession = SecLive:AddParagraph({
        Title = "Sesion y Rendimiento",
        Text = Info.CollectSessionStats().text,
    })
    SecLive:AddToggle({
        Name = "Auto Refresco (1s)",
        Default = Info.AutoRefresh,
        Callback = function(v)
            Info.AutoRefresh = (v == true)
        end,
    })
    SecLive:AddButton({
        Name = "Refresh Monitor",
        Callback = function()
            Info.RefreshUI()
            notifyInfo("Info", "Monitor actualizado.", 2)
        end,
    })
    SecLive:AddButton({
        Name = "Stop All Features",
        Callback = function()
            Info.StopAllActive()
            notifyInfo("Polar Hub", "Todas las funciones detenidas.", 3)
        end,
    })

    -- ================= SECTION 3: DEBUG OVERLAY CONFIG =================
    local SecDebug = TabInfo:AddSection("Debug Overlay")
    local timers = Polar.Timers or getgenv().PolarTimers
    local function getDbgOpt(key, fallback)
        if timers and type(timers.GetDebugOption) == "function" then
            return timers.GetDebugOption(key)
        end
        return fallback == true
    end
    local function setDbgOpt(key, val)
        local t = Polar.Timers or getgenv().PolarTimers
        if t and type(t.SetDebugOption) == "function" then
            t.SetDebugOption(key, val == true)
        end
    end

    _ui.ParaTimers = SecDebug:AddParagraph({
        Title = "World Timers (Live)",
        Text = (timers and type(timers.FormatSummary) == "function" and timers.FormatSummary()) or "Loading timers...",
    })

    _ui.DebugToggles = {}
    local function addDebugToggle(label, optKey, fallbackDefault)
        local tog = SecDebug:AddToggle({
            Name = label,
            Default = getDbgOpt(optKey, fallbackDefault),
            Callback = function(v)
                setDbgOpt(optKey, v)
            end,
        })
        _ui.DebugToggles[optKey] = tog
        return tog
    end

    local function syncDebugTogglesFromEngine()
        local t = Polar.Timers or getgenv().PolarTimers
        if not t or type(t.GetDebugOption) ~= "function" then return end
        for k, tog in pairs(_ui.DebugToggles or {}) do
            if tog and type(tog.Set) == "function" then
                pcall(function() tog:Set(t.GetDebugOption(k), true) end)
            end
        end
    end

    local seaNum = 0
    do
        local pid = game.PlaceId
        if pid == 2753915549 or pid == 85211729168715 then seaNum = 1
        elseif pid == 4442272000 or pid == 79091703265657 or pid == 4442272183 then seaNum = 2
        elseif pid == 7449423635 or pid == 107567784013444 or pid == 100117331123089 or pid == 100117331123088 then seaNum = 3 end
    end
    local function allowedInSea(key)
        if timers and type(timers.IsRowAllowedForSea) == "function" then
            return timers.IsRowAllowedForSea(key, seaNum)
        end
        if key == "MirageStock" or key == "CakeElite" or key == "SpecialIslands" then return seaNum == 3 end
        if key == "NextChestKey" or key == "NextFullMoon" then return seaNum == 2 or seaNum == 3 end
        return true
    end

    -- Master toggle & presets
    addDebugToggle("Show Debug Panel", "ShowPanel", true)

    -- New World Timers & Trackers (default OFF & auto-filtered to current Sea!)
    addDebugToggle("Server Uptime", "ServerUptime", false)
    if allowedInSea("NextFullMoon") then addDebugToggle("Next Full Moon", "NextFullMoon", false) end
    addDebugToggle("Next Fruit Spawn", "NextFruitSpawn", false)
    if allowedInSea("NextChestKey") then addDebugToggle("Next Chest Key", "NextChestKey", false) end
    addDebugToggle("Normal Stock Timer", "NormalStock", false)
    if allowedInSea("MirageStock") then addDebugToggle("Mirage Stock Timer", "MirageStock", false) end
    addDebugToggle("Secret Boss", "SecretBoss", false)
    if allowedInSea("CakeElite") then addDebugToggle("Cake & Elite Boss", "CakeElite", false) end
    if allowedInSea("SpecialIslands") then addDebugToggle("Special Islands", "SpecialIslands", false) end

    -- Core Debug Rows (default ON, also removable)
    addDebugToggle("Active Status", "Active", true)
    addDebugToggle("FPS & Ping (CV%)", "Perf", true)
    addDebugToggle("Time Played", "TimePlayed", true)
    addDebugToggle("Fruit Spawned", "FruitSpawned", true)
    addDebugToggle("Player Stats", "Player", true)
    addDebugToggle("Current Zone", "Zone", true)
    addDebugToggle("Sea & Players", "Sea", true)

    SecDebug:AddButton({
        Name = "Enable All Timers",
        Callback = function()
            local t = Polar.Timers or getgenv().PolarTimers
            if t and type(t.ApplyPreset) == "function" then
                t.ApplyPreset("all_timers")
                syncDebugTogglesFromEngine()
                notifyInfo("Debug Overlay", "All world timers added to Debug Panel.", 3)
            end
        end,
    })
    SecDebug:AddButton({
        Name = "Reset Default Debug",
        Callback = function()
            local t = Polar.Timers or getgenv().PolarTimers
            if t and type(t.ApplyPreset) == "function" then
                t.ApplyPreset("default")
                syncDebugTogglesFromEngine()
                notifyInfo("Debug Overlay", "Debug Panel reset to compact defaults.", 3)
            end
        end,
    })

    if timers and type(timers.OnDebugConfigChanged) == "function" then
        timers.OnDebugConfigChanged(function(changedKey)
            if changedKey == "ShowPanel" or changedKey == "*" then
                syncDebugTogglesFromEngine()
            end
        end)
    end

    -- ================= SECTION 4: HUB CONFIG (GLOBAL AUTO-SAVE) =================
    local SecCfg = TabInfo:AddSection("Hub Config")
    local win = Polar.Window or getgenv().PolarWindow
    local function fmtCfgStatus()
        if win and type(win.GetConfigStats) == "function" then
            local st = win:GetConfigStats()
            return string.format(
                "File: %s\nSaved Controls: %d | Favorites: %d\nAutoSave: %s | AutoLoad: %s | Farm: %s",
                tostring(st.file), tonumber(st.controls) or 0, tonumber(st.favorites) or 0,
                st.autoSave and "ON" or "OFF",
                st.autoLoad and "ON" or "OFF",
                st.restoreFarm and "ON" or "OFF"
            )
        end
        return "Auto-Save unavailable."
    end
    local ParaCfg = SecCfg:AddParagraph({ Title = "PolarHubConfig.json", Text = fmtCfgStatus() })
    local cfgStats = (win and type(win.GetConfigStats) == "function") and win:GetConfigStats() or {}
    SecCfg:AddToggle({
        Name = "Auto Save Config",
        Default = (cfgStats.autoSave ~= false),
        Callback = function(v)
            if win and type(win.SetAutoSave) == "function" then win:SetAutoSave(v) end
            setPara(ParaCfg, fmtCfgStatus())
        end,
    })
    SecCfg:AddToggle({
        Name = "Auto Restore UI",
        Default = (cfgStats.autoLoad ~= false),
        Callback = function(v)
            if win and type(win.SetAutoLoad) == "function" then win:SetAutoLoad(v) end
            setPara(ParaCfg, fmtCfgStatus())
        end,
    })
    SecCfg:AddToggle({
        Name = "Restore Farm Toggles",
        Default = (cfgStats.restoreFarm == true),
        Callback = function(v)
            if win and type(win.SetRestoreFarmToggles) == "function" then win:SetRestoreFarmToggles(v) end
            setPara(ParaCfg, fmtCfgStatus())
        end,
    })
    SecCfg:AddButton({
        Name = "Save Config Now",
        Callback = function()
            if win and type(win.SaveConfigNow) == "function" then
                win:SaveConfigNow()
                setPara(ParaCfg, fmtCfgStatus())
                notifyInfo("Hub Config", "Configuration saved.", 2.5)
            end
        end,
    })
    SecCfg:AddButton({
        Name = "Reset Saved Config",
        Callback = function()
            if win and type(win.ResetConfig) == "function" then
                win:ResetConfig()
                setPara(ParaCfg, fmtCfgStatus())
                notifyInfo("Hub Config", "Saved config cleared.", 3)
            end
        end,
    })
end

pcall(BuildUI)

-- Background non-blocking 1s live monitor loop
task.spawn(function()
    -- Update checks are now driven exclusively by polar_updater.lua (auto-check + 12s toast)
    task.wait(1.5)
    if isInfoSessionAlive() then
        pcall(Info.RefreshUI)
    end
    while isInfoSessionAlive() do
        if Info.AutoRefresh then
            pcall(Info.RefreshUI)
        end
        task.wait(Info.RefreshInterval or 1.0)
    end
end)

Info._Loaded = true
Info._SessionId = myInfoSession
Polar.Info = Info
getgenv().PolarInfo = Info

return Info
