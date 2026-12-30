--[[
    ==============================================================================
    POLAR HUB | LIVE UPDATE WATCHER & SAFE HOT-UPDATER (polar_updater.lua)
    Exposed globally via:
      - Polar.Updater / getgenv().PolarUpdater

    Features:
      1. Lightweight background read-only update check (initial 8s, then every 120s)
      2. Detects both higher SemVer (v1.5.13 -> v1.5.14) and higher BuildNumber
      3. Pops interactive V4.1 toast for 12s with real UPDATE / CANCEL buttons
      4. Safe in-place hot-updater:
         - Downloads & syntax-checks remote main.lua BEFORE stopping current UI
         - If compile/fetch fails, keeps running hub intact and logs to Forge Black Box
         - Flushes Polar.DB + runs PanicStop before executing the new commit SHA
      5. Deduplicates toast notifications per remote version+build
    ==============================================================================
]]

local HttpService = game:GetService("HttpService")

local Polar = getgenv().Polar or {}
getgenv().Polar = Polar

-- Hot-reload session guard
local mySession = (tonumber(getgenv()._PolarUpdaterSessionId) or 0) + 1
getgenv()._PolarUpdaterSessionId = mySession

if type(getgenv()._PolarUpdaterCleanup) == "function" then
    pcall(getgenv()._PolarUpdaterCleanup)
end

local function isAlive()
    return getgenv()._PolarUpdaterSessionId == mySession
end

local Updater = {
    _Loaded = true,
    AutoCheck = true,
    CheckIntervalSec = 120,
    ToastDurationSec = 12,
    LastCheck = nil,
    LastCheckedAt = 0,
    IsUpdating = false,
    _notifiedKey = nil,
    _onStatusChanged = {},
}

-- Load saved AutoCheck preference from Polar.DB if present
do
    local db = Polar.DB or getgenv().PolarDB
    if db then
        local saved = db:Get("updater", "autoCheck", nil)
        if type(saved) == "boolean" then
            Updater.AutoCheck = saved
        end
    end
end

local function emitStatus()
    for _, fn in ipairs(Updater._onStatusChanged) do
        pcall(fn, Updater.LastCheck)
    end
end

function Updater:OnStatusChanged(fn)
    if type(fn) == "function" then
        table.insert(self._onStatusChanged, fn)
    end
end

function Updater:SetAutoCheck(val)
    self.AutoCheck = (val == true)
    local db = Polar.DB or getgenv().PolarDB
    if db then
        db:Set("updater", "autoCheck", self.AutoCheck)
    end
end

local function getVersionMod()
    return Polar.Version or getgenv().PolarVersion
end

local function notifySimple(title, msg, dur)
    if getgenv().PolarUI and type(getgenv().PolarUI.Notify) == "function" then
        pcall(function()
            getgenv().PolarUI:Notify({ Title = title, Content = msg, Duration = dur or 4 })
        end)
    end
end

local function logError(src, err)
    local forge = Polar.Forge or getgenv().PolarForge
    if forge and type(forge.ReportError) == "function" then
        pcall(forge.ReportError, forge, src, err, { category = "Updater", severity = "ERROR" })
    else
        warn("[" .. src .. "] " .. tostring(err))
    end
end

-- Read-only check returning enriched status (includes fullSha + remoteBuild + highlight)
function Updater:CheckNow(force, showToastIfNew)
    local v = getVersionMod()
    if not v or type(v.CheckRemoteUpdate) ~= "function" then
        return { status = "offline", message = "polar_version.lua unavailable" }
    end
    local ok, res = pcall(v.CheckRemoteUpdate, force == true)
    if not ok or type(res) ~= "table" then
        res = { status = "offline", message = "Check failed" }
    end
    -- Also detect higher BuildNumber even if SemVer string matches
    if res.status == "up_to_date" and tonumber(res.remoteBuild) and tonumber(v.BuildNumber) and tonumber(res.remoteBuild) > tonumber(v.BuildNumber) then
        res.status = "update_available"
        res.message = string.format("New build #%d available (local #%d)", tonumber(res.remoteBuild), tonumber(v.BuildNumber))
    end
    self.LastCheck = res
    self.LastCheckedAt = os.time()
    emitStatus()

    if showToastIfNew and res.status == "update_available" then
        local key = tostring(res.remoteVer or "?") .. ":" .. tostring(res.remoteBuild or 0) .. ":" .. tostring(res.remoteCommit or "")
        if self._notifiedKey ~= key then
            self._notifiedKey = key
            self:ShowUpdateToast(res)
        end
    end
    return res
end

function Updater:ShowUpdateToast(res)
    local v = getVersionMod()
    local curTag = v and (v.Tag or ("v" .. tostring(v.Current))) or "current"
    local nextTag = "v" .. tostring(res.remoteVer or "?")
    local desc = string.format("%s  ->  %s", curTag, nextTag)
    if res.remoteHighlight and res.remoteHighlight ~= "" then
        desc = desc .. "\n" .. tostring(res.remoteHighlight):sub(1, 58)
    elseif res.remoteCommit then
        desc = desc .. "\nCommit: " .. tostring(res.remoteCommit)
    end

    local ui = getgenv().PolarUI
    if ui and type(ui.Notify) == "function" then
        ui:Notify({
            Title = "UPDATE AVAILABLE",
            Content = desc,
            Duration = self.ToastDurationSec,
            AcceptText = "UPDATE",
            DeclineText = "CANCEL",
            OnAccept = function()
                task.spawn(function()
                    self:ApplyUpdate(res.fullSha)
                end)
            end,
            OnDecline = function()
                -- Quietly dismiss; user can still update from Info -> UPDATE
            end,
        })
    end
end

-- Safe in-place hot-updater: validates downloaded main.lua BEFORE stopping running hub!
function Updater:ApplyUpdate(targetSha)
    if self.IsUpdating then
        return false, "Update already running"
    end
    self.IsUpdating = true

    local v = getVersionMod()
    local owner = (v and v.RepoOwner) or "polarzhub"
    local repo = (v and v.RepoName) or "polarhub"
    local branch = (v and v.Branch) or "main"

    -- Resolve exact commit SHA if not supplied
    local sha = (type(targetSha) == "string" and #targetSha >= 7) and targetSha or nil
    if not sha then
        local apiUrl = string.format("https://api.github.com/repos/%s/%s/commits/%s?t=%d", owner, repo, branch, os.time())
        local okApi, body = pcall(function() return game:HttpGet(apiUrl) end)
        if okApi and type(body) == "string" and #body > 20 then
            local okJ, decoded = pcall(HttpService.JSONDecode, HttpService, body)
            if okJ and type(decoded) == "table" and type(decoded.sha) == "string" and #decoded.sha >= 7 then
                sha = decoded.sha
            end
        end
    end

    local mainUrl = sha
        and string.format("https://raw.githubusercontent.com/%s/%s/%s/main.lua", owner, repo, sha)
        or string.format("https://raw.githubusercontent.com/%s/%s/refs/heads/%s/main.lua?t=%d", owner, repo, branch, os.time())

    notifySimple("Polar Updater", "Downloading " .. (sha and sha:sub(1, 7) or "latest") .. "...", 3)

    local okFetch, src = pcall(function() return game:HttpGet(mainUrl) end)
    if not okFetch or type(src) ~= "string" or #src < 200 then
        self.IsUpdating = false
        local msg = "Download failed: " .. tostring(src)
        logError("PolarUpdater.Fetch", msg)
        notifySimple("Update Failed", "Could not download main.lua. Hub kept running.", 5)
        return false, msg
    end

    local fn, compileErr = loadstring(src, "@main.lua")
    if not fn then
        self.IsUpdating = false
        local msg = "Compile failed: " .. tostring(compileErr)
        logError("PolarUpdater.Compile", msg)
        notifySimple("Update Failed", "Remote main.lua syntax error. Hub kept running.", 5)
        return false, msg
    end

    -- Pre-check passed! Flush DB and cleanly stop active tasks before tearing down old UI.
    local db = Polar.DB or getgenv().PolarDB
    if db and type(db.Flush) == "function" then
        pcall(db.AppendLog, db, "events", { type = "hot_update", toSha = sha and sha:sub(1, 7) or "main" }, 100)
        pcall(db.Flush, db, true)
    end
    local forge = Polar.Forge or getgenv().PolarForge
    if forge and type(forge.PanicStop) == "function" then
        pcall(forge.PanicStop, forge, "hot_update")
    elseif Polar.Info and type(Polar.Info.StopAllActive) == "function" then
        pcall(Polar.Info.StopAllActive)
    end

    getgenv().PolarUseLocal = false
    if sha then
        getgenv().PolarBaseURL = string.format("https://raw.githubusercontent.com/%s/%s/%s/", owner, repo, sha)
    end

    local okRun, runErr = pcall(fn)
    self.IsUpdating = false
    if not okRun then
        logError("PolarUpdater.Execute", runErr)
        notifySimple("Update Error", tostring(runErr):sub(1, 70), 5)
        return false, tostring(runErr)
    end
    return true, sha or "main"
end

local function escapeRich(s)
    s = tostring(s or "")
    s = s:gsub("&", "&amp;")
    s = s:gsub("<", "&lt;")
    s = s:gsub(">", "&gt;")
    return s
end

function Updater:FormatStatusCard()
    local v = getVersionMod()
    local curTag = v and tostring(v.Tag or v.Current) or "?"
    local curBuild = v and tonumber(v.BuildNumber) or 0
    local curSha = (v and v.GetCommitShort and v.GetCommitShort()) or "?"
    local lc = self.LastCheck
    local checkedStr = (self.LastCheckedAt > 0) and os.date("%H:%M:%S", self.LastCheckedAt) or "Never"
    local autoBadge = self.AutoCheck and '<font color="#4ADE80">ON</font>' or '<font color="#F87171">OFF</font>'

    if not lc then
        return table.concat({
            string.format('<font color="#9CA3AF">Local</font>  <b><font color="#FFFFFF">%s</font></b>  <font color="#9CA3AF">#%d • %s</font>', escapeRich(curTag), curBuild, escapeRich(curSha)),
            '<font color="#9CA3AF">Status</font>  <font color="#FACC15">Not checked yet</font>',
            '<font color="#9CA3AF">Auto-Check</font>  ' .. autoBadge .. ' <font color="#9CA3AF">• 120s</font>',
        }, "\n")
    end

    local statusBadge
    if lc.status == "up_to_date" then
        statusBadge = '<b><font color="#4ADE80">UP TO DATE</font></b>'
    elseif lc.status == "update_available" then
        statusBadge = '<b><font color="#FACC15">UPDATE AVAILABLE</font></b>'
    elseif lc.status == "ahead" then
        statusBadge = '<b><font color="#60A5FA">LOCAL AHEAD</font></b>'
    else
        statusBadge = '<b><font color="#F87171">OFFLINE</font></b>'
    end

    local nextStr = lc.remoteVer and ("v" .. tostring(lc.remoteVer)) or "?"
    local nextBuild = lc.remoteBuild and ("#" .. tostring(lc.remoteBuild) .. " • ") or ""
    return table.concat({
        string.format('<font color="#9CA3AF">Local</font>   <b><font color="#FFFFFF">%s</font></b>  <font color="#9CA3AF">#%d • %s</font>', escapeRich(curTag), curBuild, escapeRich(curSha)),
        string.format('<font color="#9CA3AF">Remote</font>  <b><font color="#FF4D5A">%s</font></b>  <font color="#9CA3AF">%s%s</font>', escapeRich(nextStr), escapeRich(nextBuild), escapeRich(lc.remoteCommit or "?")),
        '<font color="#9CA3AF">Status</font>  ' .. statusBadge,
        string.format('<font color="#9CA3AF">Checked %s • Auto </font>%s', escapeRich(checkedStr), autoBadge),
    }, "\n")
end

-- Background non-blocking watcher (initial 8s, then every 120s)
task.spawn(function()
    task.wait(8)
    while isAlive() do
        if Updater.AutoCheck and not Updater.IsUpdating then
            pcall(Updater.CheckNow, Updater, true, true)
        end
        local waited = 0
        while isAlive() and waited < Updater.CheckIntervalSec do
            task.wait(2)
            waited += 2
        end
    end
end)

getgenv()._PolarUpdaterCleanup = function()
    table.clear(Updater._onStatusChanged)
end

Polar.Updater = Updater
getgenv().PolarUpdater = Updater

return Updater
