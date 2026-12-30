--[[
    ==============================================================================
    POLAR HUB | GLOBAL WORLD TIMERS & DEBUG OVERLAY ENGINE (polar_timers.lua)
    Standalone, hot-reloadable module exposed globally via:
      - Polar.Timers / getgenv().PolarTimers

    Verified against Blox Fruits Update 31:
      1. True Server Uptime     : workspace.DistributedGameTime (+ boot UTC time)
      2. Client Time Played     : persistent client session timer (distinct from server)
      3. Next Full Moon         : Lighting:GetAttribute("MoonPhase") (1..8, Full=5)
                                  + TrueClockTime/ClockTime + live rate calibrator
      4. Next Fruit Spawn       : 60m weekday / 45m weekend UTC cycle + live spawn anchor
      5. Next Chest Key Spawn   : 4h (14400s) God's Chalice (Sea 3) / Fist of Darkness (Sea 2)
                                  + live player backpack/character & banner reset detector
      6. Normal & Mirage Stock  : exact UTC formulas from Fruit.useRestockTime (4h / 2h)
      7. Perf Telemetry         : EMA FPS + rolling Ping ms + CV% jitter
      8. World Trackers         : Secret/Raid Boss, Elite Boss, Cake Prince, Special Islands
      9. DebugConfig            : per-row toggles for DEBUG_FRAME with JSON persistence
    ==============================================================================
]]

local HttpService = game:GetService("HttpService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StatsService = game:GetService("Stats")
local TextChatService = game:GetService("TextChatService")

local LocalPlayer = Players.LocalPlayer
while not LocalPlayer do
    task.wait(0.1)
    LocalPlayer = Players.LocalPlayer
end

local Polar = getgenv().Polar or {}
getgenv().Polar = Polar

-- Hot-reload session guard
local mySession = (tonumber(getgenv()._PolarTimersSessionId) or 0) + 1
getgenv()._PolarTimersSessionId = mySession

if type(getgenv()._PolarTimersCleanup) == "function" then
    pcall(getgenv()._PolarTimersCleanup)
end

local function isAlive()
    return getgenv()._PolarTimersSessionId == mySession
end

-- Persist client join clock & observed anchors across Polar Hub reloads
if type(getgenv()._PolarClientJoinClock) ~= "number" then
    getgenv()._PolarClientJoinClock = os.clock()
end

local SharedState = getgenv()._PolarTimersState
if type(SharedState) ~= "table" then
    SharedState = {
        LastChestKeyResetUptime = nil,
        ChestKeyHolder = nil,
        ChestKeyHolderItem = nil,
        ChestKeyResetReason = nil,
        LastFruitSpawnUptime = nil,
        VipFruitSpawnsSeen = 0,
        SecPerGameHour = 60.0, -- Empirically verified on Update 31: 1.0 real min / game hour (24m cycle)
        MoonAdvanceHour = 12.0, -- Auto-calibrated if Lighting MoonPhase changes during session
        MoonAdvanceCalibrated = false,
        CakePrinceText = nil,
        CakePrinceCheckedAt = 0,
        AuraColorName = nil,
        SwordDealerText = nil,
        DealerCheckedAt = 0,
    }
    getgenv()._PolarTimersState = SharedState
end

local Timers = {}
local _conns = {}
local _listeners = {}
local CONFIG_FILE = "polar_debug_config.json"

-- Default Debug Overlay configuration:
-- Core compact rows ON by default; ALL new advanced timers start OFF so the user
-- explicitly adds/removes whichever rows they want from Info -> DEBUG OVERLAY.
local DEFAULT_DEBUG_CONFIG = {
    ShowPanel      = true,
    -- Core compact rows
    Active         = true,
    Perf           = true,
    Player         = true,
    Zone           = true,
    Sea            = true,
    TimePlayed     = true,
    FruitSpawned   = true,
    -- Optional advanced timers & trackers (OFF by default)
    ServerUptime   = false,
    NextFullMoon   = false,
    NextFruitSpawn = false,
    NextChestKey   = false,
    NormalStock    = false,
    MirageStock    = false,
    SecretBoss     = false,
    CakeElite      = false,
    SpecialIslands = false,
}

local DebugConfig = {}
for k, v in pairs(DEFAULT_DEBUG_CONFIG) do
    DebugConfig[k] = v
end

local function loadDebugConfig()
    if type(isfile) ~= "function" or type(readfile) ~= "function" then return end
    local okE, exists = pcall(isfile, CONFIG_FILE)
    if not okE or not exists then return end
    local okR, raw = pcall(readfile, CONFIG_FILE)
    if not okR or type(raw) ~= "string" or #raw < 2 then return end
    local okJ, decoded = pcall(HttpService.JSONDecode, HttpService, raw)
    if okJ and type(decoded) == "table" then
        for k, def in pairs(DEFAULT_DEBUG_CONFIG) do
            if type(decoded[k]) == "boolean" then
                DebugConfig[k] = decoded[k]
            else
                DebugConfig[k] = def
            end
        end
    end
end

local function saveDebugConfig()
    if type(writefile) ~= "function" then return end
    pcall(function()
        writefile(CONFIG_FILE, HttpService:JSONEncode(DebugConfig))
    end)
end

loadDebugConfig()
Timers.DebugConfig = DebugConfig
Timers.DefaultDebugConfig = DEFAULT_DEBUG_CONFIG

local function notifyConfigChanged(key, val)
    for _, fn in ipairs(_listeners) do
        pcall(fn, key, val, DebugConfig)
    end
end

function Timers.GetDebugOption(key)
    return DebugConfig[key] == true
end

function Timers.SetDebugOption(key, val, skipSave)
    if DEFAULT_DEBUG_CONFIG[key] == nil then return false end
    local b = (val == true)
    if DebugConfig[key] == b then return b end
    DebugConfig[key] = b
    if not skipSave then
        saveDebugConfig()
    end
    notifyConfigChanged(key, b)
    return b
end

function Timers.ApplyPreset(mode)
    if mode == "all_timers" then
        DebugConfig.ShowPanel = true
        DebugConfig.ServerUptime = true
        DebugConfig.NextFullMoon = true
        DebugConfig.NextFruitSpawn = true
        DebugConfig.NextChestKey = true
        DebugConfig.NormalStock = true
        DebugConfig.MirageStock = true
        DebugConfig.SecretBoss = true
        DebugConfig.CakeElite = true
        DebugConfig.SpecialIslands = true
    elseif mode == "default" then
        for k, v in pairs(DEFAULT_DEBUG_CONFIG) do
            DebugConfig[k] = v
        end
    elseif mode == "timers_only" then
        for k in pairs(DEFAULT_DEBUG_CONFIG) do
            DebugConfig[k] = false
        end
        DebugConfig.ShowPanel = true
        DebugConfig.Active = true
        DebugConfig.Perf = true
        DebugConfig.TimePlayed = true
        DebugConfig.ServerUptime = true
        DebugConfig.NextFullMoon = true
        DebugConfig.NextFruitSpawn = true
        DebugConfig.NextChestKey = true
        DebugConfig.NormalStock = true
        DebugConfig.FruitSpawned = true
    end
    saveDebugConfig()
    notifyConfigChanged("*", nil)
end

function Timers.OnDebugConfigChanged(fn)
    if type(fn) == "function" then
        table.insert(_listeners, fn)
    end
end

-- ==============================================================================
-- HELPERS: FORMATTING, SEA DETECTION, SERVER CLOCK
-- ==============================================================================
local function fmtHMS(sec)
    sec = math.max(0, math.floor(tonumber(sec) or 0))
    local h = math.floor(sec / 3600)
    local m = math.floor((sec % 3600) / 60)
    local s = sec % 60
    return string.format("%02d:%02d:%02d", h, m, s)
end

local function fmtMS(sec)
    sec = math.max(0, math.floor(tonumber(sec) or 0))
    local m = math.floor(sec / 60)
    local s = sec % 60
    if m >= 60 then
        return fmtHMS(sec)
    end
    return string.format("%dm %02ds", m, s)
end

local function getSeaNumber()
    local pid = game.PlaceId
    if pid == 2753915549 or pid == 85211729168715 then return 1 end
    if pid == 4442272000 or pid == 79091703265657 or pid == 4442272183 then return 2 end
    if pid == 7449423635 or pid == 107567784013444 or pid == 100117331123089 or pid == 100117331123088 then return 3 end
    return 0
end

local function getServerUnixNow()
    local ok, t = pcall(function() return workspace:GetServerTimeNow() end)
    if ok and type(t) == "number" and t > 1000000000 then
        return t
    end
    return os.time()
end

local function getCommF()
    local remotes = ReplicatedStorage:FindFirstChild("Remotes")
    return remotes and remotes:FindFirstChild("CommF_") or nil
end

local function isRowAllowedForSea(key, seaOverride)
    local sea = tonumber(seaOverride) or getSeaNumber()
    if key == "MirageStock" or key == "CakeElite" or key == "SpecialIslands" then
        return sea == 3
    end
    if key == "NextChestKey" or key == "NextFullMoon" then
        return sea == 2 or sea == 3
    end
    return true
end

Timers.FormatHMS = fmtHMS
Timers.FormatMS = fmtMS
Timers.GetSeaNumber = getSeaNumber
Timers.IsRowAllowedForSea = isRowAllowedForSea

-- ==============================================================================
-- 1. FPS + PING + CV% JITTER TRACKER
-- ==============================================================================
local _smoothedFps = 60
local _pingSamples = {}
local _pingMaxSamples = 20
local _lastPingVal = 0
local _lastPingCv = 0

table.insert(_conns, RunService.RenderStepped:Connect(function(dt)
    if not isAlive() then return end
    if dt and dt > 0.0005 and dt < 1.0 then
        _smoothedFps = _smoothedFps * 0.92 + (1 / dt) * 0.08
    end
end))

local function samplePing()
    local raw = nil
    pcall(function()
        local net = StatsService and StatsService:FindFirstChild("Network")
        local ssi = net and net:FindFirstChild("ServerStatsItem")
        local dp = ssi and ssi:FindFirstChild("Data Ping")
        if dp then raw = dp:GetValue() end
    end)
    if type(raw) == "number" and raw > 0 and raw < 10000 then
        _lastPingVal = raw
        table.insert(_pingSamples, raw)
        if #_pingSamples > _pingMaxSamples then
            table.remove(_pingSamples, 1)
        end
        local n = #_pingSamples
        if n >= 2 then
            local sum = 0
            for i = 1, n do sum += _pingSamples[i] end
            local mean = sum / n
            if mean > 0.01 then
                local varSum = 0
                for i = 1, n do
                    local d = _pingSamples[i] - mean
                    varSum += d * d
                end
                local stddev = math.sqrt(varSum / n)
                _lastPingCv = math.clamp(math.floor((stddev / mean) * 100 + 0.5), 0, 99)
            end
        end
    end
end

function Timers.GetPerfStats()
    local fps = math.floor(_smoothedFps + 0.5)
    local ping = _lastPingVal
    local cv = _lastPingCv
    return {
        fps = fps,
        ping = ping,
        cv = cv,
        text = string.format("Fps: %d Ping: %.1f (%d%%CV)", fps, ping, cv),
    }
end

-- ==============================================================================
-- 2. TRUE SERVER UPTIME vs CLIENT TIME PLAYED
-- ==============================================================================
function Timers.GetServerUptime()
    local dgt = tonumber(workspace.DistributedGameTime) or 0
    local nowUnix = getServerUnixNow()
    local bootUnix = math.floor(nowUnix - dgt)
    return {
        seconds = dgt,
        formatted = fmtHMS(dgt),
        bootUnix = bootUnix,
        bootUTC = os.date("!%H:%M:%S UTC", bootUnix),
        text = "Server Uptime: " .. fmtHMS(dgt),
    }
end

function Timers.GetTimePlayed()
    local elapsed = math.max(0, os.clock() - (tonumber(getgenv()._PolarClientJoinClock) or os.clock()))
    return {
        seconds = elapsed,
        formatted = fmtHMS(elapsed),
        text = "Time Played: " .. fmtHMS(elapsed),
    }
end

-- ==============================================================================
-- 3. EXACT NEXT FULL MOON CALCULATOR (BLOX FRUITS UPDATE 31)
-- Uses native Lighting:GetAttribute("MoonPhase") (1..8, Full = 5) + TrueClockTime
-- + live ClockTime speed auto-calibration + MoonTextureId fallback.
-- ==============================================================================
local MOON_PHASE_NAMES = {
    [1] = "New Moon (0%)",
    [2] = "Waxing Crescent (25%)",
    [3] = "First Quarter (50%)",
    [4] = "Waxing Gibbous (75%)",
    [5] = "Full Moon (100%)",
    [6] = "Waning Gibbous (75%)",
    [7] = "Third Quarter (50%)",
    [8] = "Waning Crescent (25%)",
}

local MOON_TEX_TO_PHASE = {
    ["9709139597"] = 1,
    ["9709135895"] = 2,
    ["9709143733"] = 3,
    ["9709149052"] = 4,
    ["9709149431"] = 5,
    ["9709150401"] = 6,
    ["9709150086"] = 7,
    ["9709149680"] = 8,
}

local function getTrueClockTime()
    local tct = Lighting:GetAttribute("TrueClockTime")
    if type(tct) == "number" then
        return tct % 24
    end
    return (tonumber(Lighting.ClockTime) or 0) % 24
end

local function readMoonPhase()
    local attr = Lighting:GetAttribute("MoonPhase")
    if type(attr) == "number" then
        return math.clamp(math.floor(attr), 1, 8), true
    end
    local sky = Lighting:FindFirstChildOfClass("Sky")
    local tex = sky and tostring(sky.MoonTextureId or "") or ""
    for idStr, ph in pairs(MOON_TEX_TO_PHASE) do
        if string.find(tex, idStr, 1, true) then
            return ph, false
        end
    end
    return nil, false
end

-- Auto-calibrate MoonAdvanceHour when MoonPhase attribute ticks live
table.insert(_conns, Lighting:GetAttributeChangedSignal("MoonPhase"):Connect(function()
    if not isAlive() then return end
    local ct = getTrueClockTime()
    -- Snap to nearest sensible boundary if within 1h of 12:00, 18:00, or 06:00
    if math.abs(ct - 12) <= 1.2 then
        SharedState.MoonAdvanceHour = 12.0
        SharedState.MoonAdvanceCalibrated = true
    elseif math.abs(ct - 18) <= 1.2 then
        SharedState.MoonAdvanceHour = 18.0
        SharedState.MoonAdvanceCalibrated = true
    elseif math.abs(ct - 6) <= 1.2 or math.abs(ct - 5) <= 1.0 then
        SharedState.MoonAdvanceHour = math.floor(ct + 0.5)
        SharedState.MoonAdvanceCalibrated = true
    else
        SharedState.MoonAdvanceHour = ct
        SharedState.MoonAdvanceCalibrated = true
    end
end))

-- Auto-calibrate SecPerGameHour smoothly over >= 15s windows
local _calAnchorClock = getTrueClockTime()
local _calAnchorTime = os.clock()
local function updateClockRateCalibration()
    local nowT = os.clock()
    local dt = nowT - _calAnchorTime
    if dt < 15 then return end
    local curCt = getTrueClockTime()
    local dCt = (curCt - _calAnchorClock) % 24
    -- Only calibrate when clock moved forward cleanly (no frozen world event / jump)
    if dCt > 0.05 and dCt < 4.0 and not workspace:GetAttribute("WorldEventTimeFrozen") then
        local measured = dt / dCt -- real seconds per 1.0 game hour
        if measured >= 20 and measured <= 120 then
            SharedState.SecPerGameHour = SharedState.SecPerGameHour * 0.7 + measured * 0.3
        end
    end
    _calAnchorClock = curCt
    _calAnchorTime = nowT
end

function Timers.GetFullMoonInfo()
    local sea = getSeaNumber()
    if sea ~= 2 and sea ~= 3 then
        return {
            applicable = false,
            phase = nil,
            phaseName = "N/A",
            isFullMoonNow = false,
            isBlueMoon = false,
            nightsAway = nil,
            secondsUntil = nil,
            text = "Next Full Moon: N/A (Sea 2/3)",
            shortText = "N/A (Sea 2/3)",
        }
    end

    local mp, isExactAttr = readMoonPhase()
    local isBlueMoon = Lighting:GetAttribute("IsBlueMoon") == true
    local ct = getTrueClockTime()
    local secPerHr = SharedState.SecPerGameHour or 60.0
    local advHour = SharedState.MoonAdvanceHour or 12.0
    local isNight = (ct >= 18 or ct < 5)

    if not mp then
        return {
            phase = nil,
            phaseName = "Unknown",
            isFullMoonNow = false,
            isBlueMoon = isBlueMoon,
            nightsAway = nil,
            secondsUntil = nil,
            text = "Next Full Moon: Unknown",
            shortText = "Unknown",
        }
    end

    local phaseName = MOON_PHASE_NAMES[mp] or ("Phase " .. tostring(mp))
    local FULL = 5

    -- Case 1: Full Moon (or Blue Moon) active right now during night (18:00 - 05:00)
    if (mp == FULL or isBlueMoon) and isNight then
        local remHrs = (ct >= 18) and (29 - ct) or (5 - ct)
        local remSec = math.max(0, remHrs * secPerHr)
        local label = isBlueMoon and "BLUE MOON NOW!" or "FULL MOON NOW!"
        local shortStr = string.format("%s (%s)", label, fmtMS(remSec))
        return {
            applicable = true,
            phase = mp,
            phaseName = isBlueMoon and "Blue Moon" or phaseName,
            isExact = isExactAttr,
            isFullMoonNow = true,
            isBlueMoon = isBlueMoon,
            nightsAway = 0,
            secondsUntil = 0,
            remainingSeconds = remSec,
            clockTime = ct,
            shortText = shortStr,
            text = "Next Full Moon: " .. shortStr,
        }
    end

    -- Case 2: Phase 5 during daytime
    if mp == FULL then
        if ct >= advHour and ct < 18 then
            -- Already rolled to Phase 5 for tonight -> Full Moon begins at 18:00!
            local hrsUntil = math.max(0, 18 - ct)
            local secUntil = hrsUntil * secPerHr
            local shortStr = string.format("Tonight (%s)", fmtMS(secUntil))
            return {
                applicable = true,
                phase = mp,
                phaseName = phaseName,
                isExact = isExactAttr,
                isFullMoonNow = false,
                isBlueMoon = false,
                nightsAway = 0,
                secondsUntil = secUntil,
                clockTime = ct,
                shortText = shortStr,
                text = "Next Full Moon: " .. shortStr,
            }
        else
            -- Morning after Full Moon ended before rollover -> 8 nights away
            local hrsUntil = math.max(0, 18 - ct) + 7 * 24
            local secUntil = hrsUntil * secPerHr
            local mins = math.max(1, math.floor(secUntil / 60 + 0.5))
            local shortStr = string.format("8 Nights (%dm)", mins)
            return {
                applicable = true,
                phase = mp,
                phaseName = phaseName,
                isExact = isExactAttr,
                isFullMoonNow = false,
                isBlueMoon = false,
                nightsAway = 8,
                secondsUntil = secUntil,
                clockTime = ct,
                shortText = shortStr,
                text = "Next Full Moon: " .. shortStr,
            }
        end
    end

    -- Case 3: mp ~= 5 (continuous across 05:00, advHour, and 18:00)
    local delta = (FULL - mp) % 8 -- 1..7
    local hrsUntil = 0
    local nightsAway = delta

    if isNight then
        local hToNext18 = (18 - ct) % 24
        if hToNext18 < 0.001 then hToNext18 = 24 end
        hrsUntil = hToNext18 + (delta - 1) * 24
        nightsAway = delta
    elseif ct >= 5 and ct < advHour then
        -- Before today's rollover: tonight will be mp + 1
        hrsUntil = (18 - ct) + (delta - 1) * 24
        nightsAway = (delta == 1) and 0 or delta
    else
        -- After today's rollover (advHour <= ct < 18): tonight is mp, Full Moon is delta nights after tonight
        hrsUntil = (18 - ct) + delta * 24
        nightsAway = delta + 1
    end

    local secUntil = math.max(0, hrsUntil * secPerHr)
    local mins = math.max(1, math.floor(secUntil / 60 + 0.5))
    local shortStr
    if nightsAway == 0 then
        shortStr = string.format("Tonight (%s)", fmtMS(secUntil))
    elseif nightsAway == 1 then
        shortStr = string.format("1 Night (%dm)", mins)
    else
        shortStr = string.format("%d Nights (%dm)", nightsAway, mins)
    end

    return {
        applicable = true,
        phase = mp,
        phaseName = phaseName,
        isExact = isExactAttr,
        isFullMoonNow = false,
        isBlueMoon = false,
        nightsAway = nightsAway,
        secondsUntil = secUntil,
        clockTime = ct,
        shortText = shortStr,
        text = "Next Full Moon: " .. shortStr,
    }
end

-- ==============================================================================
-- 4. NEXT CHEST KEY SPAWN (GOD'S CHALICE / FIST OF DARKNESS - 4H CYCLE)
-- ==============================================================================
local CHEST_KEY_CYCLE = 14400 -- 4 hours

local function getChestKeyItemLabel()
    local sea = getSeaNumber()
    if sea == 3 then return "God's Chalice" end
    if sea == 2 then return "Fist of Darkness" end
    return nil
end

local function registerChestKeyReset(reason)
    SharedState.LastChestKeyResetUptime = tonumber(workspace.DistributedGameTime) or 0
    SharedState.ChestKeyResetReason = tostring(reason or "Detected")
end

local function scanPlayersForChestKey()
    local holderName, foundItem = nil, nil
    for _, plr in ipairs(Players:GetPlayers()) do
        local function checkBox(container)
            if not container then return end
            for _, item in ipairs(container:GetChildren()) do
                if item:IsA("Tool") then
                    local nl = string.lower(item.Name)
                    if string.find(nl, "god's chalice", 1, true)
                        or string.find(nl, "sweet chalice", 1, true)
                        or string.find(nl, "fist of darkness", 1, true)
                    then
                        holderName = plr.Name
                        foundItem = item.Name
                        return
                    end
                end
            end
        end
        checkBox(plr:FindFirstChild("Backpack"))
        if not holderName then checkBox(plr.Character) end
        if holderName then break end
    end

    if holderName and SharedState.ChestKeyHolder ~= holderName then
        SharedState.ChestKeyHolder = holderName
        SharedState.ChestKeyHolderItem = foundItem
        registerChestKeyReset("Held by " .. holderName)
    elseif not holderName then
        SharedState.ChestKeyHolder = nil
        SharedState.ChestKeyHolderItem = nil
    end
end

-- Passive banner & chat listeners (read-only, zero hooks)
pcall(function()
    if TextChatService and TextChatService.TextChannels then
        for _, ch in ipairs(TextChatService.TextChannels:GetChildren()) do
            if ch:IsA("TextChannel") then
                table.insert(_conns, ch.MessageReceived:Connect(function(msg)
                    if not isAlive() then return end
                    local t = string.lower(tostring(msg and msg.Text or ""))
                    if string.find(t, "chest", 1, true) and (string.find(t, "chalice", 1, true) or string.find(t, "fist of darkness", 1, true)) then
                        registerChestKeyReset("Chat Banner")
                    end
                end))
            end
        end
    end
    local pgui = LocalPlayer:FindFirstChild("PlayerGui")
    local notifGui = pgui and pgui:FindFirstChild("Notifications")
    if notifGui then
        table.insert(_conns, notifGui.DescendantAdded:Connect(function(desc)
            if not isAlive() or not desc:IsA("TextLabel") then return end
            task.defer(function()
                if not desc or not desc.Parent then return end
                local t = string.lower(tostring(desc.Text or ""))
                if string.find(t, "chest", 1, true) and (string.find(t, "chalice", 1, true) or string.find(t, "fist of darkness", 1, true)) then
                    registerChestKeyReset("UI Notification")
                end
            end)
        end))
    end
end)

function Timers.GetNextChestKey()
    local itemLabel = getChestKeyItemLabel()
    if not itemLabel then
        return {
            applicable = false,
            itemName = "None",
            ready = false,
            remainingSeconds = nil,
            shortText = "N/A (Sea 1)",
            text = "Next Chest Key: N/A (Sea 1)",
        }
    end

    local uptime = tonumber(workspace.DistributedGameTime) or 0
    if SharedState.ChestKeyHolder then
        local s = "Held (" .. tostring(SharedState.ChestKeyHolder) .. ")"
        return {
            applicable = true,
            itemName = itemLabel,
            ready = false,
            holder = SharedState.ChestKeyHolder,
            remainingSeconds = CHEST_KEY_CYCLE,
            shortText = s,
            text = "Next Chest Key: " .. s,
        }
    end

    local anchor = SharedState.LastChestKeyResetUptime
    if type(anchor) == "number" then
        local elapsed = math.max(0, uptime - anchor)
        if elapsed >= CHEST_KEY_CYCLE then
            local nextBoundary = CHEST_KEY_CYCLE - (elapsed % CHEST_KEY_CYCLE)
            local s = "READY! (Next " .. fmtHMS(nextBoundary) .. ")"
            return {
                applicable = true,
                itemName = itemLabel,
                ready = true,
                remainingSeconds = 0,
                shortText = s,
                text = "Next Chest Key: " .. s,
            }
        else
            local rem = CHEST_KEY_CYCLE - elapsed
            return {
                applicable = true,
                itemName = itemLabel,
                ready = false,
                remainingSeconds = rem,
                shortText = fmtHMS(rem),
                text = "Next Chest Key: " .. fmtHMS(rem),
            }
        end
    end

    -- No reset observed yet: anchor from server boot (DistributedGameTime)
    local remCycle = CHEST_KEY_CYCLE - (uptime % CHEST_KEY_CYCLE)
    if uptime >= CHEST_KEY_CYCLE then
        local s = "READY+ (" .. fmtHMS(remCycle) .. ")"
        return {
            applicable = true,
            itemName = itemLabel,
            ready = true,
            remainingSeconds = remCycle,
            shortText = s,
            text = "Next Chest Key: " .. s,
        }
    end

    return {
        applicable = true,
        itemName = itemLabel,
        ready = false,
        remainingSeconds = remCycle,
        shortText = fmtHMS(remCycle),
        text = "Next Chest Key: " .. fmtHMS(remCycle),
    }
end

-- ==============================================================================
-- 5. NEXT FRUIT SPAWN & SPAWNED FRUIT DETECTOR
-- Weekdays UTC: 60m (3600s) | Weekends UTC: 45m (2700s)
-- ==============================================================================
local function isFruitInstance(inst)
    if not inst then return false end
    local nl = string.lower(inst.Name or "")
    if inst:IsA("Tool") and string.find(nl, "fruit", 1, true) then
        return true
    end
    if inst:IsA("Model") and (inst.Name == "Fruit " or string.find(nl, "fruit", 1, true)) then
        if inst:FindFirstChild("Handle") or inst:FindFirstChild("Fruit") then
            return true
        end
    end
    return false
end

function Timers.GetSpawnedFruit()
    local found = nil
    pcall(function()
        for _, ch in ipairs(workspace:GetChildren()) do
            if isFruitInstance(ch) then
                local orig = ch:GetAttribute("OriginalName")
                found = (type(orig) == "string" and orig ~= "" and orig) or ch.Name
                break
            end
        end
    end)
    return found
end

table.insert(_conns, workspace.ChildAdded:Connect(function(ch)
    if not isAlive() then return end
    task.defer(function()
        if ch and ch.Parent == workspace and isFruitInstance(ch) then
            SharedState.LastFruitSpawnUptime = tonumber(workspace.DistributedGameTime) or 0
            SharedState.FruitSpawnsSeen = (SharedState.FruitSpawnsSeen or 0) + 1
        end
    end)
end))

function Timers.GetNextFruitSpawn()
    local serverNow = getServerUnixNow()
    local utc = os.date("!*t", serverNow)
    local isWeekend = (utc and (utc.wday == 1 or utc.wday == 7))
    local interval = isWeekend and 2700 or 3600
    local uptime = tonumber(workspace.DistributedGameTime) or 0

    local rem
    if type(SharedState.LastFruitSpawnUptime) == "number" then
        local elapsed = math.max(0, uptime - SharedState.LastFruitSpawnUptime)
        rem = interval - (elapsed % interval)
    else
        rem = interval - (uptime % interval)
    end

    local suffix = isWeekend and " (45m)" or ""
    local shortStr = fmtHMS(rem) .. suffix
    return {
        remainingSeconds = rem,
        intervalSeconds = interval,
        isWeekend = isWeekend,
        shortText = shortStr,
        text = "Next Fruit Spawn: " .. shortStr,
    }
end

-- ==============================================================================
-- 6. NORMAL STOCK (4H UTC) & MIRAGE / ADVANCED STOCK (2H UTC)
-- Exact formulas verified in ReplicatedStorage.React.Hooks.Fruit.useRestockTime
-- ==============================================================================
function Timers.GetStockRefresh()
    local nowSec = math.floor(getServerUnixNow())
    local normalRem = 14400 - (nowSec % 14400)
    local mirageRem = 7200 - (nowSec % 7200)
    return {
        normalSeconds = normalRem,
        normalFormatted = fmtHMS(normalRem),
        normalText = "Normal Stock: " .. fmtHMS(normalRem),
        mirageSeconds = mirageRem,
        mirageFormatted = fmtHMS(mirageRem),
        mirageText = "Mirage Stock: " .. fmtHMS(mirageRem),
    }
end

-- ==============================================================================
-- 7. SECRET / RAID BOSS, ELITE & CAKE PRINCE, SPECIAL ISLANDS
-- ==============================================================================
local SECRET_BOSS_PATTERNS = {
    { match = "rip_indra",   label = "rip_indra" },
    { match = "dough king",  label = "Dough King" },
    { match = "soul reaper", label = "Soul Reaper" },
    { match = "tyrant",      label = "Tyrant of the Skies" },
    { match = "darkbeard",   label = "Darkbeard" },
    { match = "cursed captain", label = "Cursed Captain" },
    { match = "greybeard",   label = "Greybeard" },
    { match = "the saw",     label = "The Saw" },
    { match = "cake prince", label = "Cake Prince" },
}

local ELITE_BOSS_NAMES = {
    ["Diablo"] = true,
    ["Deandre"] = true,
    ["Urban"] = true,
}

local function findAliveBossInContainers(checkFn)
    local containers = { workspace:FindFirstChild("Enemies"), ReplicatedStorage }
    for _, folder in ipairs(containers) do
        if folder then
            for _, ch in ipairs(folder:GetChildren()) do
                if ch:IsA("Model") then
                    local res = checkFn(ch)
                    if res then
                        local hum = ch:FindFirstChildOfClass("Humanoid")
                        if not hum or hum.Health > 0 then
                            return res
                        end
                    end
                end
            end
        end
    end
    return nil
end

function Timers.GetSecretBossInfo()
    local sea = getSeaNumber()
    local liveBoss = findAliveBossInContainers(function(m)
        local nl = string.lower(m.Name or "")
        for _, p in ipairs(SECRET_BOSS_PATTERNS) do
            if string.find(nl, p.match, 1, true) then
                -- Avoid false positive from Sea 2 storyline rip_indra NPC/model in ReplicatedStorage
                if p.match == "rip_indra" and sea ~= 3 and m.Parent ~= workspace:FindFirstChild("Enemies") then
                    return nil
                end
                return p.label
            end
        end
        return nil
    end)

    if liveBoss then
        return {
            found = true,
            name = liveBoss,
            shortText = liveBoss .. " (ALIVE)",
            text = "Secret Boss: " .. liveBoss .. " (ALIVE)",
        }
    end

    if SharedState.SwordDealerText and SharedState.SwordDealerText ~= "" then
        return {
            found = true,
            name = SharedState.SwordDealerText,
            shortText = SharedState.SwordDealerText,
            text = "Secret Boss: " .. SharedState.SwordDealerText,
        }
    end

    return {
        found = false,
        name = nil,
        shortText = "None",
        text = "Secret Boss: None",
    }
end

function Timers.GetCakeEliteInfo()
    if getSeaNumber() ~= 3 then
        return {
            applicable = false,
            elite = nil,
            cakeText = nil,
            shortText = "N/A (Sea 3)",
            text = "N/A (Sea 3)",
        }
    end

    local elite = findAliveBossInContainers(function(m)
        for name in pairs(ELITE_BOSS_NAMES) do
            if string.find(m.Name or "", name, 1, true) then
                return name
            end
        end
        return nil
    end)

    local parts = {}
    if elite then
        table.insert(parts, "Elite: " .. elite)
    else
        table.insert(parts, "Elite: None")
    end

    if SharedState.CakePrinceText then
        table.insert(parts, SharedState.CakePrinceText)
    end

    local joined = table.concat(parts, " | ")
    return {
        applicable = true,
        elite = elite,
        cakeText = SharedState.CakePrinceText,
        shortText = joined,
        text = joined,
    }
end

function Timers.GetSpecialIslandsInfo()
    if getSeaNumber() ~= 3 then
        return {
            applicable = false,
            list = {},
            shortText = "N/A (Sea 3)",
            text = "N/A (Sea 3)",
        }
    end

    local active = {}
    local locFolder = workspace:FindFirstChild("_WorldOrigin") and workspace._WorldOrigin:FindFirstChild("Locations")
    local mapFolder = workspace:FindFirstChild("Map")

    local function hasAny(name)
        if locFolder and locFolder:FindFirstChild(name) then return true end
        if mapFolder and mapFolder:FindFirstChild(name) then return true end
        return false
    end

    if hasAny("Mirage Island") then table.insert(active, "Mirage") end
    if hasAny("Kitsune Island") or (mapFolder and mapFolder:FindFirstChild("KitsuneIsland")) then table.insert(active, "Kitsune") end
    if hasAny("Frozen Dimension") then table.insert(active, "Frozen Dim") end
    if hasAny("Prehistoric Island") then table.insert(active, "Prehistoric") end

    local shortStr = (#active > 0) and table.concat(active, ", ") or "None"
    return {
        applicable = true,
        list = active,
        shortText = shortStr,
        text = "Islands: " .. shortStr,
    }
end

-- Lightweight read-only background poller for Cake Prince / Sword Dealer (throttled!)
local function pollSlowServerTrackers()
    local now = os.clock()
    local CommF = getCommF()
    if not CommF then return end
    local sea = getSeaNumber()

    -- Cake Prince counter (Sea 3 only, every 20s)
    if sea == 3 and (now - (SharedState.CakePrinceCheckedAt or 0)) >= 20 then
        SharedState.CakePrinceCheckedAt = now
        local ok, res = pcall(function() return CommF:InvokeServer("CakePrinceSpawner", true) end)
        if ok and type(res) == "string" then
            local num = res:match("(%d+)%s*<Color=/>%s*more") or res:match("(%d+)%s+more")
            if num then
                SharedState.CakePrinceText = "Cake: " .. num .. " left"
            elseif string.find(string.lower(res), "open", 1, true) then
                SharedState.CakePrinceText = "Cake: OPEN!"
            else
                SharedState.CakePrinceText = "Cake: Active"
            end
        end
    end

    -- Sea 2 Legendary Sword Dealer (every 30s)
    if sea == 2 and (now - (SharedState.DealerCheckedAt or 0)) >= 30 then
        SharedState.DealerCheckedAt = now
        local ok, res = pcall(function() return CommF:InvokeServer("LegendarySwordDealer", "1") end)
        if ok and type(res) == "string" and res ~= "" then
            local rl = string.lower(res)
            if string.find(rl, "shisui", 1, true) or string.find(rl, "saddi", 1, true) or string.find(rl, "wando", 1, true) then
                SharedState.SwordDealerText = "Sword: " .. res
            elseif string.find(rl, "here", 1, true) or string.find(rl, "soon", 1, true) then
                SharedState.SwordDealerText = "Sword Dealer Soon"
            else
                SharedState.SwordDealerText = nil
            end
        else
            SharedState.SwordDealerText = nil
        end
    end
end

-- ==============================================================================
-- 8. COMBINED SNAPSHOT & SUMMARY FOR INFO TAB / DEBUG OVERLAY
-- ==============================================================================
function Timers.GetSnapshot()
    local perf = Timers.GetPerfStats()
    local srv = Timers.GetServerUptime()
    local play = Timers.GetTimePlayed()
    local moon = Timers.GetFullMoonInfo()
    local fruit = Timers.GetNextFruitSpawn()
    local chest = Timers.GetNextChestKey()
    local stock = Timers.GetStockRefresh()
    local secret = Timers.GetSecretBossInfo()
    local cakeElite = Timers.GetCakeEliteInfo()
    local islands = Timers.GetSpecialIslandsInfo()
    local spawned = Timers.GetSpawnedFruit()

    return {
        perf = perf,
        serverUptime = srv,
        timePlayed = play,
        fullMoon = moon,
        nextFruit = fruit,
        chestKey = chest,
        stock = stock,
        secretBoss = secret,
        cakeElite = cakeElite,
        specialIslands = islands,
        spawnedFruit = spawned,
    }
end

function Timers.FormatSummary()
    local s = Timers.GetSnapshot()
    local fruitStr = s.spawnedFruit and ("YES (" .. tostring(s.spawnedFruit) .. ")") or "None"
    local sea = getSeaNumber()
    local lines = {
        string.format("Server Uptime: %s (Boot %s)", s.serverUptime.formatted, s.serverUptime.bootUTC),
        string.format("Time Played: %s | %s", s.timePlayed.formatted, s.perf.text),
    }
    if isRowAllowedForSea("NextFullMoon", sea) then
        table.insert(lines, string.format("Next Full Moon: %s [%s]", s.fullMoon.shortText, tostring(s.fullMoon.phaseName or "?")))
    end
    table.insert(lines, string.format("Next Fruit Spawn: %s | Spawned: %s", s.nextFruit.shortText, fruitStr))
    if isRowAllowedForSea("NextChestKey", sea) then
        table.insert(lines, string.format("Next Chest Key (%s): %s", tostring(s.chestKey.itemName), s.chestKey.shortText))
    end
    if isRowAllowedForSea("MirageStock", sea) then
        table.insert(lines, string.format("Normal Stock: %s | Mirage Stock: %s", s.stock.normalFormatted, s.stock.mirageFormatted))
    else
        table.insert(lines, string.format("Normal Stock: %s", s.stock.normalFormatted))
    end
    if isRowAllowedForSea("CakeElite", sea) then
        table.insert(lines, string.format("Secret Boss: %s | %s", s.secretBoss.shortText, s.cakeElite.shortText))
    else
        table.insert(lines, string.format("Secret Boss: %s", s.secretBoss.shortText))
    end
    if isRowAllowedForSea("SpecialIslands", sea) then
        table.insert(lines, string.format("Special Islands: %s", s.specialIslands.shortText))
    end
    return table.concat(lines, "\n")
end

-- ==============================================================================
-- 9. BACKGROUND LIGHTWEIGHT LOOP (1s ping/cal + 4s chest scan + throttled polls)
-- ==============================================================================
task.spawn(function()
    local tickCount = 0
    while isAlive() do
        tickCount += 1
        pcall(samplePing)
        pcall(updateClockRateCalibration)
        if tickCount == 1 or (tickCount % 4 == 0) then
            pcall(scanPlayersForChestKey)
        end
        if tickCount == 2 or (tickCount % 10 == 0) then
            if DebugConfig.CakeElite or DebugConfig.SecretBoss or (Polar.Info and Polar.Info.AutoRefresh) then
                pcall(pollSlowServerTrackers)
            end
        end
        task.wait(1)
    end
end)

getgenv()._PolarTimersCleanup = function()
    for _, c in ipairs(_conns) do
        pcall(function() c:Disconnect() end)
    end
    table.clear(_conns)
    table.clear(_listeners)
end

Timers._Loaded = true
Timers._SessionId = mySession
Polar.Timers = Timers
getgenv().PolarTimers = Timers

return Timers
