--[[
    ==============================================================================
    POLAR HUB | ALERTS & DISCORD WEBHOOK ENGINE (polar_alerts.lua)
    Standalone, hot-reloadable module exposed globally via:
      - Polar.Alerts / getgenv().PolarAlerts

    Directly powered by Polar.Timers (polar_timers.lua) + live Blox Fruits stock
    queries (CommF_:InvokeServer("GetFruits", false/true)):
      - Full Moon / Blue Moon (Active now / Tonight)
      - Chest Key Ready (God's Chalice / Fist of Darkness)
      - Special Islands (Mirage / Kitsune / Frozen Dim / Prehistoric)
      - Ground Fruit Spawned
      - Secret / Raid Boss Spawned
      - Normal Stock (4h UTC) & Mirage Stock (2h UTC) refresh + watched fruit highlights
    Deduplicates events cleanly so alerts never spam. Zero hardcoded webhook URLs.
    ==============================================================================
]]

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local LocalPlayer = Players.LocalPlayer
while not LocalPlayer do
    task.wait(0.1)
    LocalPlayer = Players.LocalPlayer
end

local Polar = getgenv().Polar or {}
getgenv().Polar = Polar

-- Hot-reload session guard
local mySession = (tonumber(getgenv()._PolarAlertsSessionId) or 0) + 1
getgenv()._PolarAlertsSessionId = mySession

local function isAlive()
    return getgenv()._PolarAlertsSessionId == mySession
end

local Alerts = {
    Enabled = false,
    InGameNotify = true,
    SoundCue = false,
    WebhookEnabled = false,
    WebhookURL = "",
    PingEveryone = false,
    -- Alert filters
    AlertFullMoon = true,
    AlertChestKey = true,
    AlertSpecialIslands = true,
    AlertFruitSpawned = true,
    AlertSecretBoss = true,
    AlertNormalStock = true,
    AlertMirageStock = true,
    WatchedFruits = "Kitsune,Dragon,Leopard,Dough,Buddha,Gas,Yeti,Control",
    -- Live stock cache
    NormalStock = {},
    MirageStock = {},
    LastSentSummary = "None",
    LastStockCheckAt = 0,
}

local _ui = {}
local _lastSeen = {
    moonKey = "",
    chestKey = "",
    islandsKey = "",
    fruitKey = "",
    secretKey = "",
    normalWindow = nil,
    mirageWindow = nil,
}

local function notify(title, msg, dur)
    if Polar and type(Polar.Notify) == "function" then
        Polar.Notify(title, msg, dur or 5)
    elseif getgenv().PolarUI and type(getgenv().PolarUI.Notify) == "function" then
        pcall(function()
            getgenv().PolarUI:Notify({ Title = title, Content = msg, Duration = dur or 5 })
        end)
    end
end

local function setPara(para, text)
    if not para then return end
    if para.SetDesc then pcall(function() para:SetDesc(text) end)
    elseif para.Set then pcall(function() para:Set(text) end) end
end

local function playCue()
    if not Alerts.SoundCue then return end
    pcall(function()
        local s = Instance.new("Sound")
        s.SoundId = "rbxassetid://4590662766"
        s.Volume = 0.6
        s.Parent = SoundService
        s:Play()
        task.delay(2.5, function() if s and s.Parent then s:Destroy() end end)
    end)
end

local function getRequestFn()
    return (syn and syn.request) or (http and http.request) or http_request or request
end

local function getSeaLabel()
    local pid = game.PlaceId
    if pid == 2753915549 or pid == 85211729168715 then return "Sea 1" end
    if pid == 4442272000 or pid == 79091703265657 or pid == 4442272183 then return "Sea 2" end
    if pid == 7449423635 or pid == 107567784013444 or pid == 100117331123089 or pid == 100117331123088 then return "Sea 3" end
    return "Place " .. tostring(pid)
end

local function parseWatchedList()
    local out = {}
    for token in string.gmatch(tostring(Alerts.WatchedFruits or ""), "[^,]+") do
        local clean = token:gsub("^%s+", ""):gsub("%s+$", ""):lower()
        if clean ~= "" then table.insert(out, clean) end
    end
    return out
end

local function formatFruitName(raw)
    local s = tostring(raw or "")
    local left = s:match("^([^-]+)-")
    return left or s
end

-- ==============================================================================
-- LIVE STOCK FETCHING (CommF_:InvokeServer("GetFruits", false/true))
-- ==============================================================================
local function fetchStock(isMirage)
    local remotes = ReplicatedStorage:FindFirstChild("Remotes")
    local CommF = remotes and remotes:FindFirstChild("CommF_")
    if not CommF then return {} end
    local ok, res = pcall(function() return CommF:InvokeServer("GetFruits", isMirage == true) end)
    if not ok or type(res) ~= "table" then return {} end
    local items = {}
    for _, f in ipairs(res) do
        if type(f) == "table" and f.OnSale == true then
            table.insert(items, {
                name = formatFruitName(f.Name),
                rawName = tostring(f.Name),
                price = tonumber(f.Price) or 0,
            })
        end
    end
    table.sort(items, function(a, b) return a.price > b.price end)
    return items
end

local function stockMatchesWatched(items)
    local watched = parseWatchedList()
    local hits = {}
    for _, f in ipairs(items) do
        local nl = string.lower(f.name)
        for _, w in ipairs(watched) do
            if string.find(nl, w, 1, true) then
                table.insert(hits, f.name)
                break
            end
        end
    end
    return hits
end

local function stockNamesString(items)
    if #items == 0 then return "None" end
    local names = {}
    for _, f in ipairs(items) do table.insert(names, f.name) end
    return table.concat(names, ", ")
end

local function getSeaNum()
    local pid = game.PlaceId
    if pid == 2753915549 or pid == 85211729168715 then return 1 end
    if pid == 4442272000 or pid == 79091703265657 or pid == 4442272183 then return 2 end
    if pid == 7449423635 or pid == 107567784013444 or pid == 100117331123089 or pid == 100117331123088 then return 3 end
    return 0
end

function Alerts.RefreshStocks()
    Alerts.NormalStock = fetchStock(false)
    if getSeaNum() == 3 then
        Alerts.MirageStock = fetchStock(true)
    else
        Alerts.MirageStock = {}
    end
    Alerts.LastStockCheckAt = os.time()
    Alerts.UpdateStockUI()
    return Alerts.NormalStock, Alerts.MirageStock
end

function Alerts.UpdateStockUI()
    if not _ui.ParaStock then return end
    local nHits = stockMatchesWatched(Alerts.NormalStock)
    local lines = {
        string.format(
            "Normal: %s%s",
            stockNamesString(Alerts.NormalStock),
            (#nHits > 0) and (" [HIT: " .. table.concat(nHits, ",") .. "]") or ""
        ),
    }
    if getSeaNum() == 3 then
        local mHits = stockMatchesWatched(Alerts.MirageStock)
        table.insert(lines, string.format(
            "Mirage: %s%s",
            stockNamesString(Alerts.MirageStock),
            (#mHits > 0) and (" [HIT: " .. table.concat(mHits, ",") .. "]") or ""
        ))
    end
    table.insert(lines, "Last Alert: " .. tostring(Alerts.LastSentSummary))
    setPara(_ui.ParaStock, table.concat(lines, "\n"))
end

-- ==============================================================================
-- DISPATCHER (In-Game + Sound + Discord Webhook)
-- ==============================================================================
function Alerts.SendDiscordWebhook(title, desc, colorDec, fields)
    local url = tostring(Alerts.WebhookURL or ""):gsub("%s+", "")
    if not string.find(url, "^https://") then
        return false, "Invalid URL"
    end
    local req = getRequestFn()
    if not req then
        return false, "No HTTP request fn"
    end
    local embedFields = fields or {}
    table.insert(embedFields, { name = "Sea / Players", value = string.format("%s | %d players", getSeaLabel(), #Players:GetPlayers()), inline = true })
    table.insert(embedFields, { name = "JobId", value = "`" .. tostring(game.JobId or "?") .. "`", inline = false })

    local payload = {
        content = Alerts.PingEveryone and "@everyone" or nil,
        username = "Polar Hub Alerts",
        embeds = { {
            title = tostring(title or "Polar Hub Alert"),
            description = tostring(desc or ""),
            color = tonumber(colorDec) or 16254000,
            fields = embedFields,
            footer = { text = "Polar Hub v" .. tostring((Polar.Version and Polar.Version.Current) or "1.5.9") },
            timestamp = os.date("!%Y-%m-%dT%H:%M:%SZ"),
        } },
    }
    local ok, resp = pcall(function()
        return req({
            Url = url,
            Method = "POST",
            Headers = { ["Content-Type"] = "application/json" },
            Body = HttpService:JSONEncode(payload),
        })
    end)
    if not ok then
        return false, tostring(resp):sub(1, 50)
    end
    local code = resp and (resp.StatusCode or resp.Status) or 200
    if code >= 200 and code < 300 then
        return true, tostring(code)
    end
    return false, "HTTP " .. tostring(code)
end

function Alerts.Dispatch(title, desc, colorDec, fields)
    Alerts.LastSentSummary = tostring(title) .. " (" .. os.date("%H:%M:%S") .. ")"
    if Alerts.InGameNotify then
        notify(tostring(title), tostring(desc), 6)
    end
    playCue()
    if Alerts.WebhookEnabled then
        task.spawn(function()
            Alerts.SendDiscordWebhook(title, desc, colorDec, fields)
        end)
    end
    Alerts.UpdateStockUI()
end

-- ==============================================================================
-- LIVE WATCHER LOOP (Driven directly by Polar.Timers)
-- ==============================================================================
local function checkOnce(forceInit)
    local timers = Polar.Timers or getgenv().PolarTimers
    if not timers or type(timers.GetSnapshot) ~= "function" then return end
    local snap = timers.GetSnapshot()
    if not snap then return end

    -- Track current UTC stock window numbers (4h / 2h)
    local nowUnix = math.floor(os.time())
    local okSt, srvNow = pcall(function() return workspace:GetServerTimeNow() end)
    if okSt and type(srvNow) == "number" and srvNow > 1000000000 then
        nowUnix = math.floor(srvNow)
    end
    local curNormalWin = math.floor(nowUnix / 14400)
    local curMirageWin = math.floor(nowUnix / 7200)

    if forceInit then
        _lastSeen.normalWindow = curNormalWin
        _lastSeen.mirageWindow = curMirageWin
        return
    end

    -- 1. Full Moon / Blue Moon (Sea 2 & Sea 3 only)
    local curSea = getSeaNum()
    if (curSea == 2 or curSea == 3) and Alerts.AlertFullMoon and snap.fullMoon then
        local fm = snap.fullMoon
        local key = ""
        if fm.isFullMoonNow then
            key = fm.isBlueMoon and "BLUE_NOW" or "FULL_NOW"
        elseif fm.nightsAway == 0 then
            key = "TONIGHT"
        end
        if key ~= "" and key ~= _lastSeen.moonKey then
            _lastSeen.moonKey = key
            Alerts.Dispatch(
                fm.isBlueMoon and "Blue Moon Active!" or (fm.isFullMoonNow and "Full Moon Active!" or "Full Moon Tonight!"),
                string.format("%s | Phase: %s", tostring(fm.shortText), tostring(fm.phaseName)),
                16766720
            )
        elseif key == "" then
            _lastSeen.moonKey = ""
        end
    end

    -- 2. Chest Key (God's Chalice / Fist of Darkness)
    if Alerts.AlertChestKey and snap.chestKey and snap.chestKey.applicable then
        local ck = snap.chestKey
        local key = ck.holder and ("HELD:" .. ck.holder) or (ck.ready and "READY" or "")
        if key ~= "" and key ~= _lastSeen.chestKey then
            _lastSeen.chestKey = key
            Alerts.Dispatch(
                "Chest Key: " .. tostring(ck.itemName),
                tostring(ck.shortText),
                ck.ready and 3789651 or 15844367
            )
        elseif key == "" then
            _lastSeen.chestKey = ""
        end
    end

    -- 3. Special Islands (Sea 3 only: Mirage / Kitsune / Frozen Dim / Prehistoric)
    if curSea == 3 and Alerts.AlertSpecialIslands and snap.specialIslands then
        local list = snap.specialIslands.list or {}
        local key = table.concat(list, ",")
        if key ~= "" and key ~= _lastSeen.islandsKey then
            _lastSeen.islandsKey = key
            Alerts.Dispatch("Special Island Spawned!", "Active: " .. key, 3447003)
        elseif key == "" then
            _lastSeen.islandsKey = ""
        end
    end

    -- 4. Ground Fruit Spawned
    if Alerts.AlertFruitSpawned then
        local fr = tostring(snap.spawnedFruit or "")
        if fr ~= "" and fr ~= _lastSeen.fruitKey then
            _lastSeen.fruitKey = fr
            Alerts.Dispatch("Fruit Spawned!", "Detected in workspace: " .. fr, 5763719)
        elseif fr == "" then
            _lastSeen.fruitKey = ""
        end
    end

    -- 5. Secret / Raid Boss
    if Alerts.AlertSecretBoss and snap.secretBoss then
        local sb = snap.secretBoss
        local key = sb.found and tostring(sb.name or "") or ""
        if key ~= "" and key ~= _lastSeen.secretKey then
            _lastSeen.secretKey = key
            Alerts.Dispatch("Secret / Raid Boss!", tostring(sb.shortText), 15548997)
        elseif key == "" then
            _lastSeen.secretKey = ""
        end
    end

    -- 6. Normal Stock window rolled over (every 4h UTC)
    if _lastSeen.normalWindow ~= nil and curNormalWin ~= _lastSeen.normalWindow then
        _lastSeen.normalWindow = curNormalWin
        local items = fetchStock(false)
        Alerts.NormalStock = items
        Alerts.UpdateStockUI()
        if Alerts.AlertNormalStock then
            local hits = stockMatchesWatched(items)
            local desc = "In Stock: " .. stockNamesString(items)
            if #hits > 0 then desc = desc .. "\nWATCHED HIT: " .. table.concat(hits, ", ") end
            Alerts.Dispatch("Normal Stock Refreshed", desc, (#hits > 0) and 16766720 or 10181046)
        end
    end

    -- 7. Mirage Stock window rolled over (Sea 3 only, every 2h UTC)
    if curSea == 3 and _lastSeen.mirageWindow ~= nil and curMirageWin ~= _lastSeen.mirageWindow then
        _lastSeen.mirageWindow = curMirageWin
        local items = fetchStock(true)
        Alerts.MirageStock = items
        Alerts.UpdateStockUI()
        if Alerts.AlertMirageStock then
            local hits = stockMatchesWatched(items)
            local desc = "In Stock: " .. stockNamesString(items)
            if #hits > 0 then desc = desc .. "\nWATCHED HIT: " .. table.concat(hits, ", ") end
            Alerts.Dispatch("Mirage Stock Refreshed", desc, (#hits > 0) and 16766720 or 3066993)
        end
    end
end

-- ==============================================================================
-- UI CONSTRUCTION (TabMisc -> ALERTS & WEBHOOK)
-- ==============================================================================
local function BuildUI()
    local TabMisc = Polar.TabMisc or getgenv().PolarTabMisc
    if not TabMisc then return end

    local Sec = TabMisc:AddSection("Alerts & Webhook")
    _ui.ParaStock = Sec:AddParagraph({ Title = "Stock & Alerts", Text = "Click Check Stock Now" })
    Sec:AddToggle({
        Name = "Enable Alerts",
        Default = Alerts.Enabled,
        Callback = function(v)
            Alerts.Enabled = (v == true)
            if Alerts.Enabled then
                checkOnce(true)
                task.spawn(Alerts.RefreshStocks)
            end
        end,
    })
    Sec:AddToggle({
        Name = "In-Game Notify",
        Default = Alerts.InGameNotify,
        Callback = function(v) Alerts.InGameNotify = (v == true) end,
    })
    Sec:AddToggle({
        Name = "Sound Cue",
        Default = Alerts.SoundCue,
        Callback = function(v) Alerts.SoundCue = (v == true) end,
    })
    Sec:AddToggle({
        Name = "Discord Webhook",
        Default = Alerts.WebhookEnabled,
        Callback = function(v) Alerts.WebhookEnabled = (v == true) end,
    })
    Sec:AddTextBox({
        Name = "Webhook URL",
        Placeholder = "https://discord.com/api/webhooks/...",
        Default = "",
        Callback = function(v) Alerts.WebhookURL = tostring(v or "") end,
    })
    Sec:AddToggle({
        Name = "Ping @everyone",
        Default = Alerts.PingEveryone,
        Callback = function(v) Alerts.PingEveryone = (v == true) end,
    })
    local curSeaUI = getSeaNum()
    if curSeaUI == 2 or curSeaUI == 3 then
        Sec:AddToggle({
            Name = "Alert Full Moon",
            Default = Alerts.AlertFullMoon,
            Callback = function(v) Alerts.AlertFullMoon = (v == true) end,
        })
        Sec:AddToggle({
            Name = "Alert Chest Key",
            Default = Alerts.AlertChestKey,
            Callback = function(v) Alerts.AlertChestKey = (v == true) end,
        })
    end
    if curSeaUI == 3 then
        Sec:AddToggle({
            Name = "Alert Special Islands",
            Default = Alerts.AlertSpecialIslands,
            Callback = function(v) Alerts.AlertSpecialIslands = (v == true) end,
        })
    end
    Sec:AddToggle({
        Name = "Alert Fruit Spawned",
        Default = Alerts.AlertFruitSpawned,
        Callback = function(v) Alerts.AlertFruitSpawned = (v == true) end,
    })
    Sec:AddToggle({
        Name = "Alert Secret Boss",
        Default = Alerts.AlertSecretBoss,
        Callback = function(v) Alerts.AlertSecretBoss = (v == true) end,
    })
    Sec:AddToggle({
        Name = "Alert Normal Stock",
        Default = Alerts.AlertNormalStock,
        Callback = function(v) Alerts.AlertNormalStock = (v == true) end,
    })
    if curSeaUI == 3 then
        Sec:AddToggle({
            Name = "Alert Mirage Stock",
            Default = Alerts.AlertMirageStock,
            Callback = function(v) Alerts.AlertMirageStock = (v == true) end,
        })
    end
    Sec:AddTextBox({
        Name = "Watched Fruits",
        Placeholder = "Kitsune,Dragon,Dough...",
        Default = Alerts.WatchedFruits,
        Callback = function(v)
            Alerts.WatchedFruits = tostring(v or "")
            Alerts.UpdateStockUI()
        end,
    })
    Sec:AddButton({
        Name = "Check Stock Now",
        Callback = function()
            task.spawn(function()
                Alerts.RefreshStocks()
                notify("Stock", "Updated Normal & Mirage stock.", 2.5)
            end)
        end,
    })
    Sec:AddButton({
        Name = "Test Alert & Webhook",
        Callback = function()
            task.spawn(function()
                local timers = Polar.Timers or getgenv().PolarTimers
                local desc = (timers and type(timers.FormatSummary) == "function") and timers.FormatSummary() or "Polar Hub Alerts test."
                if Alerts.InGameNotify then notify("Polar Alerts Test", "Alert pipeline active!", 4) end
                playCue()
                if Alerts.WebhookEnabled then
                    local ok, code = Alerts.SendDiscordWebhook("Polar Hub Test Alert", desc, 16254000)
                    notify("Webhook Test", ok and ("Sent OK (" .. code .. ")") or ("Failed: " .. tostring(code)), 3.5)
                end
            end)
        end,
    })
end

pcall(BuildUI)

-- Background silent initial stock fetch + 3s watcher loop
task.spawn(function()
    task.wait(2.0)
    if isAlive() then
        pcall(checkOnce, true)
        pcall(Alerts.RefreshStocks)
    end
    while isAlive() do
        if Alerts.Enabled then
            pcall(checkOnce, false)
        end
        task.wait(3)
    end
end)

Alerts._Loaded = true
Alerts._SessionId = mySession
Polar.Alerts = Alerts
getgenv().PolarAlerts = Alerts

return Alerts
