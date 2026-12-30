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
    if _ui.ParaChangelog then
        local ver = Polar.Version or getgenv().PolarVersion
        setPara(_ui.ParaChangelog, (ver and ver.FormatChangelog and ver.FormatChangelog(2)) or "Sin changelog")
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

    -- ================= COL 1: VERSION Y SISTEMA =================
    local SecVer = TabInfo:AddSection("Version y Sistema")
    _ui.ParaVersion = SecVer:AddParagraph({
        Title = "Polar Hub Version",
        Text = Info.FormatVersionCard(),
    })
    _ui.ParaModules = SecVer:AddParagraph({
        Title = "Modulos Globales",
        Text = Info.CollectModulesStatus().text,
    })
    local ver = Polar.Version or getgenv().PolarVersion
    _ui.ParaChangelog = SecVer:AddParagraph({
        Title = "Novedades (Changelog)",
        Text = (ver and ver.FormatChangelog and ver.FormatChangelog(2)) or "Sin changelog",
    })
    SecVer:AddButton({
        Name = "Check Updates",
        Callback = function()
            task.spawn(function()
                local v = Polar.Version or getgenv().PolarVersion
                if not v or type(v.CheckRemoteUpdate) ~= "function" then
                    notifyInfo("Version", "polar_version.lua no disponible.", 3)
                    return
                end
                notifyInfo("Version", "Consultando GitHub...", 2)
                local res = v.CheckRemoteUpdate(true)
                Info.RefreshUI()
                notifyInfo("Polar Hub " .. tostring(v.Tag), tostring(res.message), 4)
            end)
        end,
    })
    SecVer:AddButton({
        Name = "Reload Polar Hub",
        Callback = function()
            task.spawn(function()
                notifyInfo("Polar Hub", "Descargando y recargando ultima version...", 3)
                getgenv().PolarUseLocal = false
                local ok, err = pcall(function()
                    local url = "https://raw.githubusercontent.com/polarzhub/polarhub/refs/heads/main/main.lua?t=" .. tostring(os.time())
                    local fn, cErr = loadstring(game:HttpGet(url), "@main.lua")
                    if not fn then error(tostring(cErr), 0) end
                    fn()
                end)
                if not ok then
                    notifyInfo("Polar Hub", "Error al recargar: " .. tostring(err), 4)
                end
            end)
        end,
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
    -- Silent background check once after boot so version card knows remote status
    task.wait(1.5)
    if isInfoSessionAlive() then
        local ver = Polar.Version or getgenv().PolarVersion
        if ver and type(ver.CheckRemoteUpdate) == "function" then
            pcall(ver.CheckRemoteUpdate, false)
        end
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
