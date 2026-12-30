--[[
    ==============================================================================
    POLAR HUB | GLOBAL SERVER HOP & SEA TRAVEL ENGINE (polar_server_hop.lua)
    Standalone, hot-reloadable module exposed globally via:
      - Polar.ServerHop / getgenv().PolarServerHop

    Features:
      1. Live server discovery via Blox Fruits official __ServerBrowser("list")
         with automatic fallback to Roblox Public Servers HTTP API
      2. Smart filters: Max Players (1..12), Preferred Region, Avoid Visited (30m TTL)
      3. Modes: Low Pop, Random, Best Bounty, Join by JobId, Rejoin Current Server
      4. Sea Travel (Sea 1 / Sea 2 / Sea 3) with official InCombat safety check
      5. Persistent visited-server history in polar_visited_servers.json
    ==============================================================================
]]

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TeleportService = game:GetService("TeleportService")

local LocalPlayer = Players.LocalPlayer
while not LocalPlayer do
    task.wait(0.1)
    LocalPlayer = Players.LocalPlayer
end

local Polar = getgenv().Polar or {}
getgenv().Polar = Polar

-- Hot-reload session guard
local mySession = (tonumber(getgenv()._PolarServerHopSessionId) or 0) + 1
getgenv()._PolarServerHopSessionId = mySession

local function isAlive()
    return getgenv()._PolarServerHopSessionId == mySession
end

local VISITED_FILE = "polar_visited_servers.json"
local VISITED_TTL = 1800 -- 30 minutes
local MAX_VISITED = 40

local ServerHop = {
    MaxPlayers = 10,
    SelectedRegion = "Any",
    AvoidVisited = true,
    CheckCombatLock = true,
    TargetJobId = "",
    Servers = {},
    Regions = { "Any" },
    LastSource = "None",
    LastRefreshAt = 0,
    Busy = false,
}

local _ui = {}
local _visited = {}

-- ==============================================================================
-- HELPERS & VISITED HISTORY PERSISTENCE
-- ==============================================================================
local function notify(title, msg, dur)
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
    end
end

local function loadVisited()
    if type(isfile) ~= "function" or type(readfile) ~= "function" then return end
    local okE, exists = pcall(isfile, VISITED_FILE)
    if not okE or not exists then return end
    local okR, raw = pcall(readfile, VISITED_FILE)
    if not okR or type(raw) ~= "string" or #raw < 2 then return end
    local okJ, decoded = pcall(HttpService.JSONDecode, HttpService, raw)
    if okJ and type(decoded) == "table" then
        local now = os.time()
        _visited = {}
        for jobId, ts in pairs(decoded) do
            if type(jobId) == "string" and type(ts) == "number" and (now - ts) < VISITED_TTL then
                _visited[jobId] = ts
            end
        end
    end
end

local function saveVisited()
    if type(writefile) ~= "function" then return end
    pcall(function()
        writefile(VISITED_FILE, HttpService:JSONEncode(_visited))
    end)
end

local function markVisited(jobId)
    if type(jobId) ~= "string" or jobId == "" then return end
    local now = os.time()
    _visited[jobId] = now
    -- Prune expired & cap size
    local arr = {}
    for id, ts in pairs(_visited) do
        if (now - ts) < VISITED_TTL then
            table.insert(arr, { id = id, ts = ts })
        else
            _visited[id] = nil
        end
    end
    if #arr > MAX_VISITED then
        table.sort(arr, function(a, b) return a.ts > b.ts end)
        _visited = {}
        for i = 1, MAX_VISITED do
            _visited[arr[i].id] = arr[i].ts
        end
    end
    saveVisited()
end

loadVisited()
if game.JobId and game.JobId ~= "" then
    markVisited(game.JobId)
end

local function isInCombat()
    local char = LocalPlayer.Character
    return (char and char:GetAttribute("InCombat") == true) or false
end

local function formatShortBounty(n)
    n = tonumber(n) or 0
    if n >= 1e9 then return string.format("%.2fB", n / 1e9) end
    if n >= 1e6 then return string.format("%.1fM", n / 1e6) end
    if n >= 1e3 then return string.format("%.0fK", n / 1e3) end
    return tostring(math.floor(n))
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

-- ==============================================================================
-- LIVE SERVER DISCOVERY (__ServerBrowser + Roblox Public API Fallback)
-- ==============================================================================
local function fetchViaServerBrowser()
    local sb = ReplicatedStorage:FindFirstChild("__ServerBrowser")
    if not sb then return nil, nil end
    local ok, rawList, myJob = pcall(function()
        return sb:InvokeServer("list")
    end)
    if not ok or type(rawList) ~= "table" then return nil, nil end

    local list = {}
    local regionSet = {}
    for jobId, info in pairs(rawList) do
        if type(jobId) == "string" and jobId ~= "" and type(info) == "table" then
            local region = tostring(info.Region or "Unknown")
            local count = tonumber(info.Count) or 0
            local bounty = tonumber(info.Bounty) or 0
            regionSet[region] = true
            table.insert(list, {
                jobId = jobId,
                region = region,
                count = count,
                maxPlayers = Players.MaxPlayers or 12,
                bounty = bounty,
                source = "ServerBrowser",
            })
        end
    end
    if #list == 0 then return nil, nil end
    return list, { regions = regionSet, myJob = myJob, source = "ServerBrowser" }
end

local function fetchViaRobloxAPI()
    local placeId = game.PlaceId
    local url = string.format("https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Asc&limit=100", placeId)
    local okG, body = pcall(function() return game:HttpGet(url) end)
    if not okG or type(body) ~= "string" or #body < 10 then return nil, nil end
    local okJ, decoded = pcall(HttpService.JSONDecode, HttpService, body)
    if not okJ or type(decoded) ~= "table" or type(decoded.data) ~= "table" then return nil, nil end

    local list = {}
    for _, srv in ipairs(decoded.data) do
        if type(srv) == "table" and type(srv.id) == "string" then
            table.insert(list, {
                jobId = srv.id,
                region = "Public",
                count = tonumber(srv.playing) or 0,
                maxPlayers = tonumber(srv.maxPlayers) or 12,
                bounty = 0,
                source = "RobloxAPI",
            })
        end
    end
    if #list == 0 then return nil, nil end
    return list, { regions = { Public = true }, myJob = game.JobId, source = "RobloxAPI" }
end

function ServerHop.RefreshList(silent)
    if ServerHop.Busy then return false, "Busy" end
    ServerHop.Busy = true
    local list, meta = fetchViaServerBrowser()
    if not list then
        list, meta = fetchViaRobloxAPI()
    end
    ServerHop.Busy = false

    if not list then
        ServerHop.LastSource = "Offline"
        if not silent then
            notify("Server Hop", "Could not fetch servers.", 3)
        end
        return false, "Offline"
    end

    ServerHop.Servers = list
    ServerHop.LastSource = meta.source
    ServerHop.LastRefreshAt = os.time()

    local regions = { "Any" }
    local sorted = {}
    for reg in pairs(meta.regions) do
        table.insert(sorted, reg)
    end
    table.sort(sorted)
    for _, reg in ipairs(sorted) do
        table.insert(regions, reg)
    end
    ServerHop.Regions = regions

    if _ui.RegionDrop and type(_ui.RegionDrop.Refresh) == "function" then
        local keep = table.find(regions, ServerHop.SelectedRegion) and ServerHop.SelectedRegion or "Any"
        ServerHop.SelectedRegion = keep
        pcall(function() _ui.RegionDrop:Refresh(regions, keep) end)
    end
    ServerHop.UpdateStatusUI()
    return true, #list
end

function ServerHop.GetCandidates(ignoreVisitedFallback)
    local curJob = tostring(game.JobId or "")
    local maxP = math.clamp(tonumber(ServerHop.MaxPlayers) or 10, 1, Players.MaxPlayers or 12)
    local wantReg = tostring(ServerHop.SelectedRegion or "Any")
    local useVisited = ServerHop.AvoidVisited and (not ignoreVisitedFallback)

    local out = {}
    for _, srv in ipairs(ServerHop.Servers or {}) do
        if srv.jobId ~= curJob and srv.count < (srv.maxPlayers or 12) and srv.count <= maxP then
            local regOk = (wantReg == "Any" or srv.region == wantReg)
            local visOk = (not useVisited) or (not _visited[srv.jobId])
            if regOk and visOk then
                table.insert(out, srv)
            end
        end
    end
    return out
end

function ServerHop.GetStats()
    local total = #(ServerHop.Servers or {})
    local matches = #ServerHop.GetCandidates(false)
    local lowCount, highCount = nil, 0
    for _, s in ipairs(ServerHop.Servers or {}) do
        if lowCount == nil or s.count < lowCount then lowCount = s.count end
        if s.count > highCount then highCount = s.count end
    end
    local visitedCount = 0
    local now = os.time()
    for _, ts in pairs(_visited) do
        if (now - ts) < VISITED_TTL then visitedCount += 1 end
    end
    return {
        total = total,
        matches = matches,
        regions = math.max(0, #(ServerHop.Regions or {}) - 1),
        minPlayers = lowCount or 0,
        maxPlayers = highCount,
        source = ServerHop.LastSource,
        visited = visitedCount,
        jobId = tostring(game.JobId or ""),
    }
end

function ServerHop.UpdateStatusUI()
    if not _ui.ParaStats then return end
    local st = ServerHop.GetStats()
    local shortJob = (#st.jobId > 14) and (st.jobId:sub(1, 13) .. "..") or st.jobId
    local txt = string.format(
        "Source: %s | Total: %d | Match: %d\nPlayers: %d-%d | Regions: %d | Visited: %d\nJobId: %s",
        tostring(st.source), st.total, st.matches,
        st.minPlayers, st.maxPlayers, st.regions, st.visited,
        shortJob
    )
    setPara(_ui.ParaStats, txt)
end

-- ==============================================================================
-- TELEPORT ACTIONS
-- ==============================================================================
local function teleportToJob(jobId, label)
    if type(jobId) ~= "string" or jobId == "" then
        notify("Server Hop", "Invalid JobId.", 3)
        return false
    end
    if ServerHop.CheckCombatLock and isInCombat() then
        notify("Server Hop", "Cannot hop while InCombat.", 3)
        return false
    end
    markVisited(game.JobId)
    markVisited(jobId)
    notify("Server Hop", tostring(label or "Teleporting..."), 4)

    -- Prefer official __ServerBrowser teleport first (fast & native in Blox Fruits)
    local sb = ReplicatedStorage:FindFirstChild("__ServerBrowser")
    if sb then
        local okSb = pcall(function()
            sb:InvokeServer("teleport", jobId)
        end)
        if okSb then
            task.delay(4, function()
                if game.JobId ~= jobId and isAlive() then
                    pcall(function()
                        TeleportService:TeleportToPlaceInstance(game.PlaceId, jobId, LocalPlayer)
                    end)
                end
            end)
            return true
        end
    end

    local okTp, errTp = pcall(function()
        TeleportService:TeleportToPlaceInstance(game.PlaceId, jobId, LocalPlayer)
    end)
    if not okTp then
        notify("Server Hop", "Teleport failed: " .. tostring(errTp):sub(1, 50), 4)
        return false
    end
    return true
end

function ServerHop.Hop(mode)
    if ServerHop.CheckCombatLock and isInCombat() then
        notify("Server Hop", "Cannot hop while InCombat.", 3)
        return false
    end

    if #(ServerHop.Servers or {}) == 0 or (os.time() - (ServerHop.LastRefreshAt or 0)) > 60 then
        ServerHop.RefreshList(true)
    end

    local pool = ServerHop.GetCandidates(false)
    if #pool == 0 and ServerHop.AvoidVisited then
        pool = ServerHop.GetCandidates(true)
    end
    if #pool == 0 then
        notify("Server Hop", "No servers match filters.", 3)
        return false
    end

    mode = string.lower(tostring(mode or "low"))
    local target = nil

    if mode == "low" then
        table.sort(pool, function(a, b)
            if a.count ~= b.count then return a.count < b.count end
            return a.jobId < b.jobId
        end)
        -- Pick among lowest count tie group slightly randomly to prevent everyone stacking
        local bestCount = pool[1].count
        local ties = {}
        for _, s in ipairs(pool) do
            if s.count == bestCount then table.insert(ties, s) else break end
        end
        target = ties[math.random(1, #ties)]
    elseif mode == "bounty" then
        table.sort(pool, function(a, b)
            if a.bounty ~= b.bounty then return a.bounty > b.bounty end
            return a.count < b.count
        end)
        target = pool[1]
    else
        target = pool[math.random(1, #pool)]
    end

    local msg = string.format(
        "Joining %s (%d/%d | %s)",
        tostring(target.region),
        target.count,
        target.maxPlayers,
        target.bounty > 0 and ("B:" .. formatShortBounty(target.bounty)) or mode
    )
    return teleportToJob(target.jobId, msg)
end

function ServerHop.Rejoin()
    if ServerHop.CheckCombatLock and isInCombat() then
        notify("Server Hop", "Cannot rejoin while InCombat.", 3)
        return false
    end
    notify("Server Hop", "Rejoining current server...", 3)
    local ok, err = pcall(function()
        TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, LocalPlayer)
    end)
    if not ok then
        notify("Server Hop", "Rejoin error: " .. tostring(err):sub(1, 50), 4)
        return false
    end
    return true
end

function ServerHop.JoinJobId(rawId)
    local clean = tostring(rawId or ""):gsub("%s+", "")
    if #clean < 8 then
        notify("Server Hop", "Enter a valid JobId.", 3)
        return false
    end
    return teleportToJob(clean, "Joining JobId...")
end

function ServerHop.ClearHistory()
    _visited = {}
    if game.JobId and game.JobId ~= "" then
        _visited[game.JobId] = os.time()
    end
    saveVisited()
    ServerHop.UpdateStatusUI()
    notify("Server Hop", "Visited history cleared.", 2.5)
end

function ServerHop.TravelSea(seaNum)
    if ServerHop.CheckCombatLock and isInCombat() then
        notify("Sea Travel", "Cannot travel while InCombat.", 3)
        return false
    end
    local remoteMap = {
        [1] = "TravelMain",
        [2] = "TravelDressrosa",
        [3] = "TravelZou",
    }
    local cmd = remoteMap[tonumber(seaNum) or 0]
    if not cmd then return false end
    local remotes = ReplicatedStorage:FindFirstChild("Remotes")
    local CommF = remotes and remotes:FindFirstChild("CommF_")
    if not CommF then
        notify("Sea Travel", "CommF_ unavailable.", 3)
        return false
    end
    notify("Sea Travel", "Traveling to Sea " .. tostring(seaNum) .. "...", 4)
    local ok, err = pcall(function()
        return CommF:InvokeServer(cmd)
    end)
    if not ok then
        notify("Sea Travel", "Failed: " .. tostring(err):sub(1, 50), 4)
        return false
    end
    return true
end

-- ==============================================================================
-- UI CONSTRUCTION (TabServers -> SERVER HOP & SEA TRAVEL)
-- ==============================================================================
local function BuildUI()
    local TabServers = Polar.TabServers or getgenv().PolarTabServers
    if not TabServers then return end

    clearTabSections(TabServers)

    -- Mini Card 1: SERVER HOP
    local SecHop = TabServers:AddSection("Server Hop")
    _ui.ParaStats = SecHop:AddParagraph({
        Title = "Server Browser",
        Text = "Source: Idle | Click Refresh List",
    })
    SecHop:AddSlider({
        Name = "Max Players",
        Default = { Min = 1, Max = 12, Default = ServerHop.MaxPlayers },
        Callback = function(v)
            ServerHop.MaxPlayers = math.clamp(math.floor(tonumber(v) or 10), 1, 12)
            ServerHop.UpdateStatusUI()
        end,
    })
    _ui.RegionDrop = SecHop:AddDropdown({
        Name = "Preferred Region",
        Options = ServerHop.Regions,
        Default = ServerHop.SelectedRegion,
        Callback = function(v)
            ServerHop.SelectedRegion = tostring(v or "Any")
            ServerHop.UpdateStatusUI()
        end,
    })
    SecHop:AddToggle({
        Name = "Avoid Visited",
        Default = ServerHop.AvoidVisited,
        Callback = function(v)
            ServerHop.AvoidVisited = (v == true)
            ServerHop.UpdateStatusUI()
        end,
    })
    SecHop:AddToggle({
        Name = "Check Combat Lock",
        Default = ServerHop.CheckCombatLock,
        Callback = function(v)
            ServerHop.CheckCombatLock = (v == true)
        end,
    })
    SecHop:AddButton({
        Name = "Refresh Server List",
        Callback = function()
            task.spawn(function()
                local ok, res = ServerHop.RefreshList(false)
                if ok then
                    notify("Server Hop", "Found " .. tostring(res) .. " servers.", 2.5)
                end
            end)
        end,
    })
    SecHop:AddButton({
        Name = "Hop Low Pop",
        Callback = function() task.spawn(ServerHop.Hop, "low") end,
    })
    SecHop:AddButton({
        Name = "Hop Random",
        Callback = function() task.spawn(ServerHop.Hop, "random") end,
    })
    SecHop:AddButton({
        Name = "Hop Best Bounty",
        Callback = function() task.spawn(ServerHop.Hop, "bounty") end,
    })
    SecHop:AddButton({
        Name = "Rejoin Server",
        Callback = function() task.spawn(ServerHop.Rejoin) end,
    })
    SecHop:AddTextBox({
        Name = "Target JobId",
        Placeholder = "Paste JobId...",
        Default = "",
        Callback = function(v)
            ServerHop.TargetJobId = tostring(v or "")
        end,
    })
    SecHop:AddButton({
        Name = "Join JobId",
        Callback = function() task.spawn(ServerHop.JoinJobId, ServerHop.TargetJobId) end,
    })
    SecHop:AddButton({
        Name = "Copy JobId",
        Callback = function()
            local jid = tostring(game.JobId or "")
            if type(setclipboard) == "function" then
                pcall(setclipboard, jid)
                notify("Server Hop", "JobId copied.", 2)
            else
                print("[Polar ServerHop] JobId:", jid)
                notify("Server Hop", "Printed JobId in console.", 2)
            end
        end,
    })
    SecHop:AddButton({
        Name = "Clear History",
        Callback = function() ServerHop.ClearHistory() end,
    })

    -- Mini Card 2: SEA TRAVEL
    local SecSea = TabServers:AddSection("Sea Travel")
    SecSea:AddButton({
        Name = "Travel Sea 1",
        Callback = function() task.spawn(ServerHop.TravelSea, 1) end,
    })
    SecSea:AddButton({
        Name = "Travel Sea 2",
        Callback = function() task.spawn(ServerHop.TravelSea, 2) end,
    })
    SecSea:AddButton({
        Name = "Travel Sea 3",
        Callback = function() task.spawn(ServerHop.TravelSea, 3) end,
    })
end

pcall(BuildUI)

-- Silent initial fetch once after load so regions & stats are ready immediately
task.spawn(function()
    task.wait(1.0)
    if isAlive() then
        pcall(ServerHop.RefreshList, true)
    end
end)

ServerHop._Loaded = true
ServerHop._SessionId = mySession
Polar.ServerHop = ServerHop
getgenv().PolarServerHop = ServerHop

return ServerHop
