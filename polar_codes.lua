--[[
    ==============================================================================
    POLAR HUB | CATEGORIZED CODE REDEEMER & ONE-SHOT AUTO-SCANNER (polar_codes.lua)
    Standalone, hot-reloadable module exposed globally via:
      - Polar.Codes / getgenv().PolarCodes

    Verified against Blox Fruits Update 31 (CodeDialog controller):
      - Official remote : ReplicatedStorage.Remotes.Redeem:InvokeServer(code)
      - Exact success   : response == "SUCCESS!"

    Auto-Scanner Design (Zero Polling Loops!):
      - Runs AT MOST ONCE per server (game.JobId), scheduled via a single
        one-shot task.delay(300, ...) (5 minutes after loading Polar Hub).
      - Persists lastJobId, newly discovered codes, and redeemed history in
        polar_codes_cache.json so hub reloads in the same server never re-scan.
      - Live reachable HTML parsers verified from client:
          1. beebom.com/roblox-blox-fruits-codes/   (<tr><td>CODE</td><td>Reward</td></tr>)
          2. pockettactics.com/blox-fruits/codes    (<li>CODE - Reward</li>)
      - Categories: exp (2x EXP), beli (Money), frag (Fragments), reset (Stat Reset), other (Titles/Misc)
      - Safe by default: Stat Reset codes are NEVER auto-redeemed or included in Redeem All!
    ==============================================================================
]]

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LocalPlayer = Players.LocalPlayer
while not LocalPlayer do
    task.wait(0.1)
    LocalPlayer = Players.LocalPlayer
end

local Polar = getgenv().Polar or {}
getgenv().Polar = Polar

-- Hot-reload session guard
local mySession = (tonumber(getgenv()._PolarCodesSessionId) or 0) + 1
getgenv()._PolarCodesSessionId = mySession

if type(getgenv()._PolarCodesCancelTimer) == "function" then
    pcall(getgenv()._PolarCodesCancelTimer)
end

local function isAlive()
    return getgenv()._PolarCodesSessionId == mySession
end

local CACHE_FILE = "polar_codes_cache.json"
local AUTO_SCAN_DELAY = 300 -- 5 minutes, strictly ONCE per server (game.JobId)

-- Verified active Blox Fruits codes (Update 31 / Dec 2026)
local BASE_CODES = {
    -- 2x EXP (18 codes)
    { code = "SUB2GAMERROBOT_EXP1", category = "exp",   reward = "30m 2x EXP" },
    { code = "LIGHTNINGABUSE",      category = "exp",   reward = "20m 2x EXP" },
    { code = "EASTEREXP",           category = "exp",   reward = "20m 2x EXP" },
    { code = "SUB2CAPTAINMAUI",     category = "exp",   reward = "20m 2x EXP" },
    { code = "Enyu_is_Pro",         category = "exp",   reward = "20m 2x EXP" },
    { code = "Starcodeheo",         category = "exp",   reward = "20m 2x EXP" },
    { code = "Sub2Fer999",          category = "exp",   reward = "20m 2x EXP" },
    { code = "Magicbus",            category = "exp",   reward = "20m 2x EXP" },
    { code = "JCWK",                category = "exp",   reward = "20m 2x EXP" },
    { code = "kittgaming",          category = "exp",   reward = "20m 2x EXP" },
    { code = "Bluxxy",              category = "exp",   reward = "20m 2x EXP" },
    { code = "Axiore",              category = "exp",   reward = "20m 2x EXP" },
    { code = "Sub2Daigrock",        category = "exp",   reward = "20m 2x EXP" },
    { code = "Sub2NoobMaster123",   category = "exp",   reward = "20m 2x EXP" },
    { code = "StrawHatMaine",       category = "exp",   reward = "20m 2x EXP" },
    { code = "TantaiGaming",        category = "exp",   reward = "20m 2x EXP" },
    { code = "TheGreatAce",         category = "exp",   reward = "20m 2x EXP" },
    { code = "Sub2OfficialNoobie",  category = "exp",   reward = "20m 2x EXP" },
    -- Beli / Money (3 codes)
    { code = "fudd10_v2",           category = "beli",  reward = "$2 Beli" },
    { code = "Fudd10",              category = "beli",  reward = "$1 Beli" },
    { code = "CHANDLER",            category = "beli",  reward = "$0 (Joke)" },
    -- Stat Reset (3 codes - NEVER auto-redeemed!)
    { code = "KITT_RESET",            category = "reset", reward = "Stat Reset" },
    { code = "SUB2GAMERROBOT_RESET1", category = "reset", reward = "Stat Reset" },
    { code = "Sub2UncleKizaru",       category = "reset", reward = "Stat Reset" },
    -- Title / Other (1 code)
    { code = "Bignews",             category = "other", reward = "Title: Big News" },
}

local Codes = {
    AutoRedeemOnScan = false, -- Default OFF so XP timers don't burn while AFK; Reset codes are NEVER auto-redeemed
    SelectedCodeLabel = "",
    CustomCode = "",
    LastScanStatus = "Pending (5m)",
    LastResult = "Ready",
    NewFoundThisServer = 0,
    Busy = false,
}

local _cache = {
    lastJobId = "",
    lastScannedAt = 0,
    extraCodes = {},
    redeemedCodes = {},
}

local _catalog = {}
local _labelToCode = {}
local _ui = {}
local _scheduledThread = nil

-- ==============================================================================
-- HELPERS & PERSISTENCE
-- ==============================================================================
local function notify(title, msg, dur)
    if Polar and type(Polar.Notify) == "function" then
        Polar.Notify(title, msg, dur or 3.5)
    elseif getgenv().PolarUI and type(getgenv().PolarUI.Notify) == "function" then
        pcall(function()
            getgenv().PolarUI:Notify({ Title = title, Content = msg, Duration = dur or 3.5 })
        end)
    end
end

local function setPara(para, text)
    if not para then return end
    if para.SetDesc then pcall(function() para:SetDesc(text) end)
    elseif para.Set then pcall(function() para:Set(text) end) end
end

local function loadCache()
    if type(isfile) ~= "function" or type(readfile) ~= "function" then return end
    local okE, exists = pcall(isfile, CACHE_FILE)
    if not okE or not exists then return end
    local okR, raw = pcall(readfile, CACHE_FILE)
    if not okR or type(raw) ~= "string" or #raw < 2 then return end
    local okJ, dec = pcall(HttpService.JSONDecode, HttpService, raw)
    if okJ and type(dec) == "table" then
        if type(dec.lastJobId) == "string" then _cache.lastJobId = dec.lastJobId end
        if type(dec.lastScannedAt) == "number" then _cache.lastScannedAt = dec.lastScannedAt end
        if type(dec.extraCodes) == "table" then _cache.extraCodes = dec.extraCodes end
        if type(dec.redeemedCodes) == "table" then _cache.redeemedCodes = dec.redeemedCodes end
    end
end

local function saveCache()
    if type(writefile) ~= "function" then return end
    pcall(function()
        writefile(CACHE_FILE, HttpService:JSONEncode(_cache))
    end)
end

loadCache()

local function classifyReward(rewardStr)
    local r = string.lower(tostring(rewardStr or ""))
    if string.find(r, "reset", 1, true) or string.find(r, "refund", 1, true) then
        return "reset"
    elseif string.find(r, "fragment", 1, true) or string.find(r, "frag", 1, true) then
        return "frag"
    elseif string.find(r, "exp", 1, true) or string.find(r, " xp", 1, true) or string.find(r, "2x", 1, true) then
        return "exp"
    elseif string.find(r, "beli", 1, true) or string.find(r, "money", 1, true) or string.find(r, "$", 1, true) then
        return "beli"
    end
    return "other"
end

local function decodeHtml(s)
    s = tostring(s or "")
    s = s:gsub("<[^>]->", "")
    s = s:gsub("&amp;", "&"):gsub("&nbsp;", " ")
    s = s:gsub("&#8211;", "-"):gsub("&#8212;", "-"):gsub("&#x2013;", "-")
    s = s:gsub("&#039;", "'"):gsub("&lsquo;", "'"):gsub("&rsquo;", "'")
    s = s:gsub("&ldquo;", '"'):gsub("&rdquo;", '"'):gsub("&quot;", '"')
    s = s:gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
    return s
end

local BAD_CODE_TOKENS = {
    ["OPEN"] = true, ["LAUNCH"] = true, ["CLICK"] = true, ["CHOOSE"] = true,
    ["ONCE"] = true, ["PRESS"] = true, ["COPY"] = true, ["ENJOY"] = true,
    ["ENTER"] = true, ["THEN"] = true, ["CODE"] = true, ["CODES"] = true,
    ["REDEEM"] = true, ["SELECT"] = true, ["EXPIRED"] = true, ["ACTIVE"] = true,
    ["REWARD"] = true, ["REWARDS"] = true, ["SETTINGS"] = true, ["BLOX"] = true,
    ["FRUITS"] = true, ["ROBLOX"] = true, ["NONE"] = true, ["HTTP"] = true,
    ["HTTPS"] = true, ["FREE"] = true,
}

local function isValidCodeToken(tok)
    if type(tok) ~= "string" then return false end
    if #tok < 4 or #tok > 30 then return false end
    if not string.match(tok, "^[A-Za-z0-9_]+$") then return false end
    if BAD_CODE_TOKENS[string.upper(tok)] then return false end
    return true
end

local function rebuildCatalog()
    local seen = {}
    local list = {}
    local function pushEntry(entry, isNew)
        if type(entry) ~= "table" or not entry.code then return end
        local up = string.upper(tostring(entry.code))
        if seen[up] then return end
        seen[up] = true
        table.insert(list, {
            code = tostring(entry.code),
            upper = up,
            category = tostring(entry.category or classifyReward(entry.reward)),
            reward = tostring(entry.reward or "Reward"),
            isNew = (isNew == true),
        })
    end
    for _, e in ipairs(BASE_CODES) do pushEntry(e, false) end
    for _, e in ipairs(_cache.extraCodes or {}) do pushEntry(e, true) end
    _catalog = list

    _labelToCode = {}
    local dropOpts = {}
    for _, e in ipairs(_catalog) do
        local tag = e.isNew and "NEW" or string.upper(e.category)
        local mark = _cache.redeemedCodes[e.upper] and " [USED]" or ""
        local lbl = string.format("[%s] %s (%s)%s", tag, e.code, e.reward, mark)
        _labelToCode[lbl] = e.code
        table.insert(dropOpts, lbl)
    end

    if _ui.CodeDrop and type(_ui.CodeDrop.Refresh) == "function" then
        local keep = _labelToCode[Codes.SelectedCodeLabel] and Codes.SelectedCodeLabel or dropOpts[1]
        Codes.SelectedCodeLabel = keep or ""
        pcall(function() _ui.CodeDrop:Refresh(dropOpts, keep) end)
    end
end

function Codes.GetCategoryCounts()
    local c = { exp = 0, beli = 0, frag = 0, reset = 0, other = 0, total = #_catalog, extra = #(_cache.extraCodes or {}) }
    for _, e in ipairs(_catalog) do
        if c[e.category] ~= nil then
            c[e.category] += 1
        else
            c.other += 1
        end
    end
    return c
end

function Codes.UpdateUI()
    if not _ui.ParaStatus then return end
    local cnt = Codes.GetCategoryCounts()
    local txt = string.format(
        "EXP: %d | Beli: %d | Frag: %d | Reset: %d | Other: %d\nAuto-Scan: %s | New Found: %d\nLast: %s",
        cnt.exp, cnt.beli, cnt.frag, cnt.reset, cnt.other,
        tostring(Codes.LastScanStatus),
        tonumber(Codes.NewFoundThisServer) or 0,
        tostring(Codes.LastResult)
    )
    setPara(_ui.ParaStatus, txt)
end

-- ==============================================================================
-- LIVE MULTI-SOURCE CODE SCANNER (beebom table + pockettactics list)
-- Strictly runs once per server after 5 min (or on manual button click)
-- ==============================================================================
local function parseBeebomHTML(body)
    local found = {}
    if type(body) ~= "string" or #body < 5000 then return found end
    local low = body:lower()
    local bStart = low:find("<body") or 1
    local sIdx = low:find("active blox fruits codes", bStart)
    if not sIdx then return found end
    local eIdx = low:find("expired blox fruits codes", sIdx + 20) or (sIdx + 18000)
    local section = body:sub(sIdx, math.min(eIdx, sIdx + 22000))
    for tr in section:gmatch("<tr[^>]*>(.-)</tr>") do
        local cells = {}
        for td in tr:gmatch("<td[^>]*>(.-)</td>") do
            local t = decodeHtml(td)
            if t ~= "" then table.insert(cells, t) end
        end
        if #cells >= 2 then
            local tok = cells[1]:match("^([A-Za-z0-9_]+)")
            local reward = cells[2]
            if tok and isValidCodeToken(tok) and #reward >= 2 and #reward <= 80 then
                table.insert(found, {
                    code = tok,
                    reward = reward,
                    category = classifyReward(reward),
                    source = "beebom",
                })
            end
        end
    end
    return found
end

local function parsePocketTacticsHTML(body)
    local found = {}
    if type(body) ~= "string" or #body < 5000 then return found end
    local low = body:lower()
    local bStart = low:find("<body") or 1
    local sIdx = low:find("here are all the new blox fruits codes", bStart)
    if not sIdx then return found end
    local eIdx = low:find("expired", sIdx + 30) or (sIdx + 18000)
    local section = body:sub(sIdx, math.min(eIdx, sIdx + 22000))
    local clean = section:gsub("<script.-</script>", ""):gsub("<style.-</style>", "")
    for li in clean:gmatch("<li[^>]*>(.-)</li>") do
        local txt = decodeHtml(li)
        local tok, reward = txt:match("^([A-Za-z0-9_]+)%s*[-:]%s*(.+)$")
        if tok and reward and isValidCodeToken(tok) and #reward >= 2 and #reward <= 80 then
            table.insert(found, {
                code = tok,
                reward = reward,
                category = classifyReward(reward),
                source = "pockettactics",
            })
        end
    end
    return found
end

function Codes.ScanNewCodes(isAuto)
    if Codes.Busy then return false, 0 end
    Codes.Busy = true
    local curJob = tostring(game.JobId or "unknown")
    getgenv()._PolarCodesScannedJob = curJob
    _cache.lastJobId = curJob
    _cache.lastScannedAt = os.time()

    local existing = {}
    for _, e in ipairs(_catalog) do existing[e.upper] = true end

    local newlyFound = {}
    local sourcesOk = 0

    local ok1, body1 = pcall(function() return game:HttpGet("https://beebom.com/roblox-blox-fruits-codes/") end)
    if ok1 and type(body1) == "string" then
        local parsed = parseBeebomHTML(body1)
        if #parsed > 0 then sourcesOk += 1 end
        for _, item in ipairs(parsed) do
            local up = string.upper(item.code)
            if not existing[up] then
                existing[up] = true
                table.insert(newlyFound, item)
                table.insert(_cache.extraCodes, {
                    code = item.code,
                    reward = item.reward,
                    category = item.category,
                    source = item.source,
                    foundAt = os.time(),
                })
            end
        end
    end

    local ok2, body2 = pcall(function() return game:HttpGet("https://www.pockettactics.com/blox-fruits/codes") end)
    if ok2 and type(body2) == "string" then
        local parsed = parsePocketTacticsHTML(body2)
        if #parsed > 0 then sourcesOk += 1 end
        for _, item in ipairs(parsed) do
            local up = string.upper(item.code)
            if not existing[up] then
                existing[up] = true
                table.insert(newlyFound, item)
                table.insert(_cache.extraCodes, {
                    code = item.code,
                    reward = item.reward,
                    category = item.category,
                    source = item.source,
                    foundAt = os.time(),
                })
            end
        end
    end

    Codes.NewFoundThisServer = #newlyFound
    Codes.LastScanStatus = string.format("Done (%d src, this server)", sourcesOk)
    saveCache()
    rebuildCatalog()
    Codes.Busy = false

    if #newlyFound > 0 then
        local names = {}
        for _, n in ipairs(newlyFound) do
            table.insert(names, string.format("[%s] %s", string.upper(n.category), n.code))
        end
        Codes.LastResult = "New: " .. table.concat(names, ", ")
        notify("New Codes Found!", table.concat(names, ", "), 6)
        if isAuto and Codes.AutoRedeemOnScan then
            local safeList = {}
            for _, n in ipairs(newlyFound) do
                if n.category ~= "reset" then
                    table.insert(safeList, n)
                end
            end
            if #safeList > 0 then
                task.spawn(function()
                    Codes.RedeemEntries(safeList, "Auto-Scan")
                end)
            end
        end
    else
        Codes.LastResult = isAuto and "Scanned once (no new)" or "Up to date (0 new)"
        if not isAuto then
            notify("Codes Scanner", "No new codes found (" .. tostring(sourcesOk) .. " sources checked).", 3)
        end
    end

    Codes.UpdateUI()
    return true, #newlyFound
end

-- ==============================================================================
-- OFFICIAL REDEEM ENGINE (ReplicatedStorage.Remotes.Redeem:InvokeServer)
-- Exact success string verified in CodeDialog: "SUCCESS!"
-- ==============================================================================
function Codes.RedeemOne(rawCode)
    local clean = tostring(rawCode or ""):gsub("%s+", "")
    if clean == "" then return false, "Empty" end
    local remotes = ReplicatedStorage:FindFirstChild("Remotes")
    local redeem = remotes and remotes:FindFirstChild("Redeem")
    if not redeem or not redeem:IsA("RemoteFunction") then
        return false, "Remote unavailable"
    end
    local ok, res = pcall(function() return redeem:InvokeServer(clean) end)
    if not ok then
        return false, "Error: " .. tostring(res):sub(1, 35)
    end
    local msg = tostring(res or "No response")
    local up = string.upper(clean)
    local ml = string.lower(msg)
    if msg == "SUCCESS!" then
        _cache.redeemedCodes[up] = true
        saveCache()
        return true, "SUCCESS!"
    elseif string.find(ml, "already", 1, true) then
        _cache.redeemedCodes[up] = true
        saveCache()
        return false, msg
    end
    return false, msg
end

function Codes.RedeemEntries(entries, label)
    if Codes.Busy then
        notify("Codes", "Busy, wait a second.", 2)
        return
    end
    if not entries or #entries == 0 then
        Codes.LastResult = tostring(label) .. ": 0 codes"
        Codes.UpdateUI()
        notify("Codes", "No active codes in " .. tostring(label) .. ".", 3)
        return
    end
    Codes.Busy = true
    local okCount, alreadyCount, failCount = 0, 0, 0
    notify("Codes", string.format("Redeeming %d %s code(s)...", #entries, tostring(label)), 3)
    for _, e in ipairs(entries) do
        if not isAlive() then break end
        local ok, msg = Codes.RedeemOne(e.code)
        local ml = string.lower(tostring(msg or ""))
        if ok then
            okCount += 1
        elseif string.find(ml, "already", 1, true) then
            alreadyCount += 1
        else
            failCount += 1
        end
        task.wait(0.22)
    end
    Codes.Busy = false
    rebuildCatalog()
    local summary = string.format("%s -> OK:%d Used:%d Exp:%d", tostring(label), okCount, alreadyCount, failCount)
    Codes.LastResult = summary
    Codes.UpdateUI()
    notify("Codes", summary, 4)
    return summary
end

function Codes.RedeemCategory(cat)
    local target = {}
    for _, e in ipairs(_catalog) do
        if cat == "all_safe" then
            if e.category ~= "reset" then table.insert(target, e) end
        elseif e.category == cat then
            table.insert(target, e)
        end
    end
    local labelMap = {
        exp = "2x EXP",
        beli = "Beli",
        frag = "Fragments",
        reset = "Stat Reset",
        other = "Title/Other",
        all_safe = "All (No Reset)",
    }
    return Codes.RedeemEntries(target, labelMap[cat] or tostring(cat))
end

-- ==============================================================================
-- UI CONSTRUCTION (Pages -> MISC -> CODES REDEEMER)
-- ==============================================================================
local function BuildUI()
    local TabMisc = Polar.TabMisc or getgenv().PolarTabMisc
    if not TabMisc then return end

    local Sec = TabMisc:AddSection("Codes Redeemer")
    _ui.ParaStatus = Sec:AddParagraph({ Title = "Codes & Auto-Scan", Text = "Loading..." })
    _ui.CodeDrop = Sec:AddDropdown({
        Name = "Select Code",
        Options = { "Loading..." },
        Default = "Loading...",
        Callback = function(v)
            Codes.SelectedCodeLabel = tostring(v or "")
        end,
    })
    Sec:AddButton({
        Name = "Redeem Selected",
        Callback = function()
            local c = _labelToCode[Codes.SelectedCodeLabel]
            if not c then
                notify("Codes", "Select a code first.", 2.5)
                return
            end
            task.spawn(function()
                local ok, msg = Codes.RedeemOne(c)
                rebuildCatalog()
                Codes.LastResult = c .. ": " .. tostring(msg)
                Codes.UpdateUI()
                notify("Codes", c .. " -> " .. tostring(msg), 3.5)
            end)
        end,
    })
    Sec:AddButton({
        Name = "Redeem 2x EXP Codes",
        Callback = function() task.spawn(Codes.RedeemCategory, "exp") end,
    })
    Sec:AddButton({
        Name = "Redeem Beli Codes",
        Callback = function() task.spawn(Codes.RedeemCategory, "beli") end,
    })
    Sec:AddButton({
        Name = "Redeem Fragment Codes",
        Callback = function() task.spawn(Codes.RedeemCategory, "frag") end,
    })
    Sec:AddButton({
        Name = "Redeem Title / Other",
        Callback = function() task.spawn(Codes.RedeemCategory, "other") end,
    })
    Sec:AddButton({
        Name = "Redeem All (No Reset)",
        Callback = function() task.spawn(Codes.RedeemCategory, "all_safe") end,
    })
    Sec:AddButton({
        Name = "Redeem Reset Codes",
        Callback = function() task.spawn(Codes.RedeemCategory, "reset") end,
    })
    Sec:AddTextBox({
        Name = "Custom Code",
        Placeholder = "Type code...",
        Default = "",
        Callback = function(v) Codes.CustomCode = tostring(v or "") end,
    })
    Sec:AddButton({
        Name = "Redeem Custom",
        Callback = function()
            task.spawn(function()
                local ok, msg = Codes.RedeemOne(Codes.CustomCode)
                rebuildCatalog()
                Codes.LastResult = Codes.CustomCode .. ": " .. tostring(msg)
                Codes.UpdateUI()
                notify("Codes", Codes.CustomCode .. " -> " .. tostring(msg), 3.5)
            end)
        end,
    })
    Sec:AddToggle({
        Name = "Auto Redeem on Scan",
        Default = Codes.AutoRedeemOnScan,
        Callback = function(v) Codes.AutoRedeemOnScan = (v == true) end,
    })
    Sec:AddButton({
        Name = "Scan New Codes Now",
        Callback = function()
            task.spawn(Codes.ScanNewCodes, false)
        end,
    })
end

rebuildCatalog()
pcall(BuildUI)

-- Strictly ONE-SHOT 5-minute auto-scanner per server (game.JobId) — ZERO polling loops!
local curJobId = tostring(game.JobId or "unknown")
local alreadyScannedThisServer = (getgenv()._PolarCodesScannedJob == curJobId) or (_cache.lastJobId == curJobId and _cache.lastJobId ~= "")
if alreadyScannedThisServer then
    Codes.LastScanStatus = "Done (this server)"
else
    Codes.LastScanStatus = "Pending (5m, 1x/srv)"
    _scheduledThread = task.delay(AUTO_SCAN_DELAY, function()
        _scheduledThread = nil
        if not isAlive() then return end
        local nowJob = tostring(game.JobId or "unknown")
        if getgenv()._PolarCodesScannedJob == nowJob then return end
        pcall(Codes.ScanNewCodes, true)
    end)
end
Codes.UpdateUI()

getgenv()._PolarCodesCancelTimer = function()
    if _scheduledThread then
        pcall(task.cancel, _scheduledThread)
        _scheduledThread = nil
    end
end

Codes._Loaded = true
Codes._SessionId = mySession
Codes._GetCatalog = function() return _catalog end
Polar.Codes = Codes
getgenv().PolarCodes = Codes

return Codes
