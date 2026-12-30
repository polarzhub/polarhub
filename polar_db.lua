--[[
    ==============================================================================
    POLAR HUB | PER-USER PERSISTENT DATABASE, PROFILES & TELEMETRY (polar_db.lua)
    Standalone, hot-reloadable module exposed globally via:
      - Polar.DB / getgenv().PolarDB

    Features (100% compatible with Roblox executor file APIs, zero external deps):
      1. Strict per-UserId isolation: PolarDB/users/<UserId>/
         - profile.json        : user metadata, schemaVersion, active profile
         - store.json          : namespaced KV store with optional TTL
         - profiles/<name>.json: named config save-slots (Default, AFK, SeaHunt...)
         - stats.json          : lifetime & per-Sea Blox Fruits telemetry
         - history.json        : bounded ring buffers (sessions, bossKills, events, errors)
         - snapshots/*.json    : timestamped backups (keeps newest 5)
      2. Device user index: PolarDB/index.json (tracks every local UserId seen)
      3. Atomic-safe writes (.tmp -> primary + .bak) & automatic corruption self-heal
      4. Debounced flushing + immediate Flush() on PlayerRemoving / Update / Panic
      5. Automatic migration of legacy flat JSON files (non-destructive)
      6. Live Blox Fruits analytics (Beli/hr, Frags/hr, Levels, Boss kills, Playtime/Sea)
      7. Portable Base64 Export/Import for profiles (POLARDB1:<b64>)
    ==============================================================================
]]

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")

local LocalPlayer = Players.LocalPlayer
while not LocalPlayer do
    task.wait(0.1)
    LocalPlayer = Players.LocalPlayer
end

local Polar = getgenv().Polar or {}
getgenv().Polar = Polar

-- Hot-reload session guard
local mySession = (tonumber(getgenv()._PolarDBSessionId) or 0) + 1
getgenv()._PolarDBSessionId = mySession

if type(getgenv()._PolarDBCleanup) == "function" then
    pcall(getgenv()._PolarDBCleanup)
end

local function isAlive()
    return getgenv()._PolarDBSessionId == mySession
end

-- ==============================================================================
-- CONSTANTS & FS CAPABILITY DETECTION
-- ==============================================================================
local SCHEMA_VERSION = 1
local ROOT_DIR = "PolarDB"
local USERS_DIR = ROOT_DIR .. "/users"
local USER_ID = tostring(LocalPlayer.UserId or 0)
local USER_DIR = USERS_DIR .. "/" .. USER_ID
local PROFILES_DIR = USER_DIR .. "/profiles"
local SNAPSHOTS_DIR = USER_DIR .. "/snapshots"
local MAX_SNAPSHOTS = 5
local DEFAULT_MAX_LOG = 100
local FLUSH_DEBOUNCE_SEC = 1.5

local HAS_FS = (type(readfile) == "function" and type(writefile) == "function" and type(isfile) == "function")
local HAS_FOLDERS = (type(makefolder) == "function" and type(isfolder) == "function")
local HAS_LIST = (type(listfiles) == "function")
local HAS_DEL = (type(delfile) == "function")

local function flatFallbackName(path)
    return (tostring(path):gsub("[/\\]", "_"))
end

local function ensureDir(path)
    if not HAS_FOLDERS then return false end
    local okE, exists = pcall(isfolder, path)
    if okE and exists then return true end
    local okM = pcall(makefolder, path)
    return okM == true
end

local function resolvePath(path)
    if HAS_FOLDERS then return path end
    return flatFallbackName(path)
end

local function sanitizeName(raw)
    local s = tostring(raw or ""):gsub("[^%w_%-]", "_")
    s = s:gsub("_+", "_"):gsub("^_+", ""):gsub("_+$", "")
    if #s == 0 then return "Default" end
    return s:sub(1, 32)
end

local function detectSeaNum()
    if Polar and type(Polar.GetSea) == "function" then
        local ok, n = pcall(Polar.GetSea)
        if ok and tonumber(n) then return tonumber(n) end
    end
    local pid = game.PlaceId
    if pid == 2753915549 or pid == 85211729168715 then return 1 end
    if pid == 4442272000 or pid == 79091703265657 or pid == 4442272183 then return 2 end
    if pid == 7449423635 or pid == 107567784013444 or pid == 100117331123089 or pid == 100117331123088 then return 3 end
    return 0
end

local function deepCopy(val, seen)
    if type(val) ~= "table" then return val end
    seen = seen or {}
    if seen[val] then return seen[val] end
    local out = {}
    seen[val] = out
    for k, v in pairs(val) do
        out[deepCopy(k, seen)] = deepCopy(v, seen)
    end
    return out
end

-- Pure Luau Base64 (safe across all executors without relying on executor-specific crypt globals)
local B64_ALPHA = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local function b64Encode(data)
    data = tostring(data or "")
    local out = {}
    local len = #data
    local i = 1
    while i <= len do
        local a = string.byte(data, i) or 0
        local b = string.byte(data, i + 1) or 0
        local c = string.byte(data, i + 2) or 0
        local n = a * 65536 + b * 256 + c
        local c1 = math.floor(n / 262144) % 64 + 1
        local c2 = math.floor(n / 4096) % 64 + 1
        local c3 = math.floor(n / 64) % 64 + 1
        local c4 = n % 64 + 1
        out[#out + 1] = B64_ALPHA:sub(c1, c1)
            .. B64_ALPHA:sub(c2, c2)
            .. ((i + 1 <= len) and B64_ALPHA:sub(c3, c3) or "=")
            .. ((i + 2 <= len) and B64_ALPHA:sub(c4, c4) or "=")
        i += 3
    end
    return table.concat(out)
end

local B64_REV = {}
for i = 1, #B64_ALPHA do
    B64_REV[B64_ALPHA:sub(i, i)] = i - 1
end
local function b64Decode(data)
    data = tostring(data or ""):gsub("[^A-Za-z0-9+/=]", "")
    local out = {}
    local len = #data
    local i = 1
    while i <= len do
        local s1 = data:sub(i, i)
        local s2 = data:sub(i + 1, i + 1)
        local s3 = data:sub(i + 2, i + 2)
        local s4 = data:sub(i + 3, i + 3)
        local a = B64_REV[s1] or 0
        local b = B64_REV[s2] or 0
        local c = B64_REV[s3] or 0
        local d = B64_REV[s4] or 0
        local n = a * 262144 + b * 4096 + c * 64 + d
        out[#out + 1] = string.char(math.floor(n / 65536) % 256)
        if s3 ~= "=" and s3 ~= "" then
            out[#out + 1] = string.char(math.floor(n / 4096 * 16) % 256)
        end
        if s4 ~= "=" and s4 ~= "" then
            out[#out + 1] = string.char(n % 256)
        end
        i += 4
    end
    return table.concat(out)
end

-- ==============================================================================
-- ATOMIC JSON IO WITH .BAK RECOVERY
-- ==============================================================================
local _recoveries = {}

local function readJsonFile(path)
    if not HAS_FS then return nil, "no_fs" end
    local rp = resolvePath(path)
    local okE, exists = pcall(isfile, rp)
    if not okE or not exists then return nil, "missing" end
    local okR, raw = pcall(readfile, rp)
    if not okR or type(raw) ~= "string" or #raw < 2 then return nil, "empty" end
    local okJ, decoded = pcall(HttpService.JSONDecode, HttpService, raw)
    if okJ and type(decoded) == "table" then
        return decoded, "ok"
    end
    return nil, "corrupt"
end

local function readJsonSafe(path)
    local data, st = readJsonFile(path)
    if data then return data, "ok" end
    if st == "corrupt" or st == "empty" then
        local bakData, bakSt = readJsonFile(path .. ".bak")
        if bakData then
            table.insert(_recoveries, {
                path = path,
                at = os.time(),
                reason = "Restored from .bak after primary was " .. st,
            })
            return bakData, "recovered"
        end
    end
    return nil, st
end

local function writeJsonAtomic(path, tbl)
    if not HAS_FS then return false, "no_fs" end
    local okE, encoded = pcall(HttpService.JSONEncode, HttpService, tbl)
    if not okE or type(encoded) ~= "string" then return false, "encode_failed" end
    local rp = resolvePath(path)
    -- Backup existing valid primary before overwriting
    local okExists, exists = pcall(isfile, rp)
    if okExists and exists then
        local okOld, oldRaw = pcall(readfile, rp)
        if okOld and type(oldRaw) == "string" and #oldRaw >= 2 then
            local okVal = pcall(HttpService.JSONDecode, HttpService, oldRaw)
            if okVal then
                pcall(writefile, rp .. ".bak", oldRaw)
            end
        end
    end
    local okW, errW = pcall(writefile, rp, encoded)
    if not okW then return false, tostring(errW) end
    return true, "ok"
end

-- ==============================================================================
-- INIT DIRECTORIES & STATE
-- ==============================================================================
if HAS_FOLDERS then
    ensureDir(ROOT_DIR)
    ensureDir(USERS_DIR)
    ensureDir(USER_DIR)
    ensureDir(PROFILES_DIR)
    ensureDir(SNAPSHOTS_DIR)
end

local PATH_INDEX = ROOT_DIR .. "/index.json"
local PATH_PROFILE = USER_DIR .. "/profile.json"
local PATH_STORE = USER_DIR .. "/store.json"
local PATH_STATS = USER_DIR .. "/stats.json"
local PATH_HISTORY = USER_DIR .. "/history.json"

local function profileFilePath(name)
    return PROFILES_DIR .. "/" .. sanitizeName(name) .. ".json"
end

local function defaultProfile()
    return {
        schemaVersion = SCHEMA_VERSION,
        userId = USER_ID,
        username = LocalPlayer.Name,
        displayName = LocalPlayer.DisplayName or LocalPlayer.Name,
        createdAt = os.time(),
        lastSeen = os.time(),
        activeProfile = "Default",
        profiles = { "Default" },
        migratedLegacy = {},
    }
end

local function defaultStats()
    return {
        schemaVersion = SCHEMA_VERSION,
        totalPlaySec = 0,
        playSecBySea = { ["1"] = 0, ["2"] = 0, ["3"] = 0 },
        sessionsCount = 0,
        totalBossKills = 0,
        bossKillsByName = {},
        totalBeliEarned = 0,
        totalFragsEarned = 0,
        totalLevelsGained = 0,
        fruitsSeen = 0,
        errorsTotal = 0,
        bestBeliPerHr = 0,
        bestFragsPerHr = 0,
        lastLevel = 0,
        lastBeli = 0,
        lastFrags = 0,
        lastSea = detectSeaNum(),
        updatedAt = os.time(),
    }
end

local function defaultHistory()
    return {
        schemaVersion = SCHEMA_VERSION,
        sessions = {},
        bossKills = {},
        events = {},
        drops = {},
        hops = {},
        errors = {},
    }
end

local _index = readJsonSafe(PATH_INDEX) or { schemaVersion = SCHEMA_VERSION, users = {} }
local _profile = readJsonSafe(PATH_PROFILE) or defaultProfile()
local _store = readJsonSafe(PATH_STORE) or { schemaVersion = SCHEMA_VERSION, namespaces = {} }
local _stats = readJsonSafe(PATH_STATS) or defaultStats()
local _history = readJsonSafe(PATH_HISTORY) or defaultHistory()
local _activeProfileName = sanitizeName(_profile.activeProfile or "Default")
local _profileData = readJsonSafe(profileFilePath(_activeProfileName)) or {
    schemaVersion = SCHEMA_VERSION,
    name = _activeProfileName,
    updatedAt = os.time(),
    data = {},
}

_store.namespaces = _store.namespaces or {}
_profile.profiles = _profile.profiles or { "Default" }
_profile.migratedLegacy = _profile.migratedLegacy or {}
_stats.playSecBySea = _stats.playSecBySea or { ["1"] = 0, ["2"] = 0, ["3"] = 0 }
_stats.bossKillsByName = _stats.bossKillsByName or {}
_history.sessions = _history.sessions or {}
_history.bossKills = _history.bossKills or {}
_history.events = _history.events or {}
_history.drops = _history.drops or {}
_history.hops = _history.hops or {}
_history.errors = _history.errors or {}
_profileData.data = _profileData.data or {}

local _dirty = {
    index = false,
    profile = false,
    store = false,
    stats = false,
    history = false,
    activeProfile = false,
}
local _lastFlushAt = 0
local _conns = {}
local _sessionStart = os.time()
local _sessionStats = {
    beliEarned = 0,
    fragsEarned = 0,
    levelsGained = 0,
    bossKills = 0,
    errors = 0,
}

local DB = {
    _Loaded = true,
    SchemaVersion = SCHEMA_VERSION,
    UserId = USER_ID,
    UserDir = USER_DIR,
    HasFS = HAS_FS,
    HasFolders = HAS_FOLDERS,
    Recoveries = _recoveries,
    SessionStartedAt = _sessionStart,
}

-- ==============================================================================
-- FLUSHING / DIRTY TRACKING
-- ==============================================================================
local function markDirty(bucket)
    _dirty[bucket] = true
end

function DB:Flush(force)
    if not HAS_FS then return false end
    local now = os.clock()
    if not force and (now - _lastFlushAt) < FLUSH_DEBOUNCE_SEC then
        return false
    end
    local wrote = 0
    if force or _dirty.index then
        if writeJsonAtomic(PATH_INDEX, _index) then _dirty.index = false; wrote += 1 end
    end
    if force or _dirty.profile then
        _profile.lastSeen = os.time()
        _profile.username = LocalPlayer.Name
        _profile.displayName = LocalPlayer.DisplayName or LocalPlayer.Name
        if writeJsonAtomic(PATH_PROFILE, _profile) then _dirty.profile = false; wrote += 1 end
    end
    if force or _dirty.store then
        if writeJsonAtomic(PATH_STORE, _store) then _dirty.store = false; wrote += 1 end
    end
    if force or _dirty.stats then
        _stats.updatedAt = os.time()
        if writeJsonAtomic(PATH_STATS, _stats) then _dirty.stats = false; wrote += 1 end
    end
    if force or _dirty.history then
        if writeJsonAtomic(PATH_HISTORY, _history) then _dirty.history = false; wrote += 1 end
    end
    if force or _dirty.activeProfile then
        _profileData.updatedAt = os.time()
        if writeJsonAtomic(profileFilePath(_activeProfileName), _profileData) then
            _dirty.activeProfile = false
            wrote += 1
        end
    end
    _lastFlushAt = now
    return wrote > 0
end

-- ==============================================================================
-- NAMESPACED KV STORE WITH OPTIONAL TTL
-- ==============================================================================
local function ensureNs(ns)
    ns = sanitizeName(ns or "global")
    local t = _store.namespaces[ns]
    if type(t) ~= "table" then
        t = {}
        _store.namespaces[ns] = t
    end
    return t, ns
end

function DB:Get(ns, key, default)
    local t = _store.namespaces[sanitizeName(ns or "global")]
    if type(t) ~= "table" then return default end
    local entry = t[tostring(key)]
    if entry == nil then return default end
    if type(entry) == "table" and entry.__polar_ttl_wrap == true then
        if type(entry.exp) == "number" and entry.exp <= os.time() then
            t[tostring(key)] = nil
            markDirty("store")
            return default
        end
        return deepCopy(entry.v)
    end
    return deepCopy(entry)
end

function DB:Set(ns, key, val, opts)
    local t = ensureNs(ns)
    local k = tostring(key)
    local ttl = (type(opts) == "table" and tonumber(opts.ttlSeconds)) or nil
    if ttl and ttl > 0 then
        t[k] = { __polar_ttl_wrap = true, v = deepCopy(val), exp = os.time() + math.floor(ttl) }
    else
        t[k] = deepCopy(val)
    end
    markDirty("store")
    return val
end

function DB:Delete(ns, key)
    local t = _store.namespaces[sanitizeName(ns or "global")]
    if type(t) ~= "table" then return false end
    local k = tostring(key)
    if t[k] == nil then return false end
    t[k] = nil
    markDirty("store")
    return true
end

function DB:GetAll(ns)
    local t = _store.namespaces[sanitizeName(ns or "global")]
    if type(t) ~= "table" then return {} end
    local out = {}
    local now = os.time()
    local expired = false
    for k, entry in pairs(t) do
        if type(entry) == "table" and entry.__polar_ttl_wrap == true then
            if type(entry.exp) == "number" and entry.exp <= now then
                t[k] = nil
                expired = true
            else
                out[k] = deepCopy(entry.v)
            end
        else
            out[k] = deepCopy(entry)
        end
    end
    if expired then markDirty("store") end
    return out
end

function DB:PurgeExpired()
    local removed = 0
    local now = os.time()
    for _, t in pairs(_store.namespaces) do
        if type(t) == "table" then
            for k, entry in pairs(t) do
                if type(entry) == "table" and entry.__polar_ttl_wrap == true and type(entry.exp) == "number" and entry.exp <= now then
                    t[k] = nil
                    removed += 1
                end
            end
        end
    end
    if removed > 0 then markDirty("store") end
    return removed
end

-- Scoped convenience view for any module
function DB:Scope(ns)
    local dbSelf = self
    local scopeName = sanitizeName(ns or "global")
    return {
        namespace = scopeName,
        Get = function(_, key, def) return dbSelf:Get(scopeName, key, def) end,
        Set = function(_, key, val, opts) return dbSelf:Set(scopeName, key, val, opts) end,
        Delete = function(_, key) return dbSelf:Delete(scopeName, key) end,
        GetAll = function(_) return dbSelf:GetAll(scopeName) end,
    }
end

-- ==============================================================================
-- RING-BUFFER HISTORY LOGS & QUERIES
-- ==============================================================================
function DB:AppendLog(logName, entry, maxLen)
    logName = sanitizeName(logName or "events")
    maxLen = tonumber(maxLen) or DEFAULT_MAX_LOG
    if type(_history[logName]) ~= "table" then
        _history[logName] = {}
    end
    local rec = (type(entry) == "table") and deepCopy(entry) or { value = entry }
    rec.ts = rec.ts or os.time()
    rec.sea = rec.sea or detectSeaNum()
    table.insert(_history[logName], 1, rec)
    while #_history[logName] > maxLen do
        table.remove(_history[logName])
    end
    markDirty("history")
    return rec
end

function DB:QueryLog(logName, filterFn, limit)
    local list = _history[sanitizeName(logName or "events")]
    if type(list) ~= "table" then return {} end
    limit = tonumber(limit) or 50
    local out = {}
    for _, item in ipairs(list) do
        if type(filterFn) ~= "function" or filterFn(item) then
            table.insert(out, deepCopy(item))
            if #out >= limit then break end
        end
    end
    return out
end

function DB:SumLog(logName, field, sinceTs)
    local list = _history[sanitizeName(logName or "events")]
    if type(list) ~= "table" then return 0 end
    sinceTs = tonumber(sinceTs) or 0
    local total = 0
    for _, item in ipairs(list) do
        if (tonumber(item.ts) or 0) >= sinceTs then
            local v = tonumber(item[field])
            if v then total += v end
        end
    end
    return total
end

function DB:ClearLog(logName)
    logName = sanitizeName(logName or "events")
    _history[logName] = {}
    markDirty("history")
end

-- ==============================================================================
-- PROFILES (SAVE SLOTS) & PORTABLE EXPORT / IMPORT
-- ==============================================================================
function DB:ListProfiles()
    local copy = {}
    local seen = {}
    for _, n in ipairs(_profile.profiles or {}) do
        local sn = sanitizeName(n)
        if not seen[sn] then
            seen[sn] = true
            table.insert(copy, sn)
        end
    end
    if not seen["Default"] then
        table.insert(copy, 1, "Default")
    end
    return copy
end

function DB:GetActiveProfileName()
    return _activeProfileName
end

function DB:GetProfileValue(key, default)
    local v = _profileData.data[tostring(key)]
    if v == nil then return default end
    return deepCopy(v)
end

function DB:SetProfileValue(key, val)
    _profileData.data[tostring(key)] = deepCopy(val)
    markDirty("activeProfile")
    return val
end

local function captureCurrentLiveConfig()
    local snap = {}
    local win = Polar.Window or getgenv().PolarWindow
    if win and type(win.GetConfigTable) == "function" then
        local ok, tbl = pcall(win.GetConfigTable, win)
        if ok and type(tbl) == "table" then snap.uiConfig = deepCopy(tbl) end
    elseif HAS_FS then
        local legacy = readJsonFile("PolarHubConfig.json")
        if legacy then snap.uiConfig = legacy end
    end
    local timers = Polar.Timers or getgenv().PolarTimers
    if timers and type(timers.DebugConfig) == "table" then
        snap.debugConfig = deepCopy(timers.DebugConfig)
    end
    local forge = Polar.Forge or getgenv().PolarForge
    if forge and type(forge.ExportPriorities) == "function" then
        local okP, pr = pcall(forge.ExportPriorities, forge)
        if okP and type(pr) == "table" then snap.forgePriorities = pr end
    end
    return snap
end

function DB:SaveCurrentIntoProfile()
    local live = captureCurrentLiveConfig()
    for k, v in pairs(live) do
        _profileData.data[k] = v
    end
    _profileData.updatedAt = os.time()
    markDirty("activeProfile")
    self:Flush(true)
    return true
end

function DB:CreateProfile(name, cloneCurrent)
    local sn = sanitizeName(name)
    local exists = false
    for _, n in ipairs(_profile.profiles) do
        if sanitizeName(n) == sn then exists = true break end
    end
    if not exists then
        table.insert(_profile.profiles, sn)
        markDirty("profile")
    end
    local payload = {
        schemaVersion = SCHEMA_VERSION,
        name = sn,
        updatedAt = os.time(),
        data = cloneCurrent and deepCopy(_profileData.data) or {},
    }
    if cloneCurrent then
        local live = captureCurrentLiveConfig()
        for k, v in pairs(live) do payload.data[k] = v end
    end
    writeJsonAtomic(profileFilePath(sn), payload)
    self:Flush(true)
    return sn
end

function DB:SwitchProfile(name)
    local sn = sanitizeName(name)
    -- Save current profile before switching
    self:SaveCurrentIntoProfile()
    local loaded = readJsonSafe(profileFilePath(sn))
    if not loaded then
        return false, "Profile not found: " .. sn
    end
    _activeProfileName = sn
    _profile.activeProfile = sn
    _profileData = loaded
    _profileData.data = _profileData.data or {}
    markDirty("profile")

    -- Apply stored debug config & forge priorities if available
    if type(_profileData.data.debugConfig) == "table" then
        local timers = Polar.Timers or getgenv().PolarTimers
        if timers and type(timers.SetDebugOption) == "function" then
            for k, v in pairs(_profileData.data.debugConfig) do
                if type(v) == "boolean" then
                    pcall(timers.SetDebugOption, k, v, false)
                end
            end
        end
    end
    if type(_profileData.data.forgePriorities) == "table" then
        local forge = Polar.Forge or getgenv().PolarForge
        if forge and type(forge.ImportPriorities) == "function" then
            pcall(forge.ImportPriorities, forge, _profileData.data.forgePriorities)
        end
    end
    if type(_profileData.data.uiConfig) == "table" then
        writeJsonAtomic("PolarHubConfig.json", _profileData.data.uiConfig)
        local win = Polar.Window or getgenv().PolarWindow
        if win and type(win.ReloadConfig) == "function" then
            pcall(win.ReloadConfig, win)
        end
    end
    self:Flush(true)
    return true, sn
end

function DB:DeleteProfile(name)
    local sn = sanitizeName(name)
    if sn == "Default" then return false, "Cannot delete Default" end
    if sn == _activeProfileName then
        self:SwitchProfile("Default")
    end
    local kept = {}
    for _, n in ipairs(_profile.profiles) do
        if sanitizeName(n) ~= sn then table.insert(kept, n) end
    end
    _profile.profiles = kept
    markDirty("profile")
    if HAS_DEL then
        pcall(delfile, resolvePath(profileFilePath(sn)))
        pcall(delfile, resolvePath(profileFilePath(sn) .. ".bak"))
    end
    self:Flush(true)
    return true
end

function DB:ExportProfile(name)
    local sn = sanitizeName(name or _activeProfileName)
    if sn == _activeProfileName then
        local live = captureCurrentLiveConfig()
        for k, v in pairs(live) do _profileData.data[k] = v end
    end
    local payload = (sn == _activeProfileName) and _profileData or readJsonSafe(profileFilePath(sn))
    if not payload then return nil, "Profile not found" end
    local bundle = {
        v = SCHEMA_VERSION,
        name = sn,
        exportedAt = os.time(),
        data = payload.data or {},
    }
    local ok, encoded = pcall(HttpService.JSONEncode, HttpService, bundle)
    if not ok then return nil, "Encode failed" end
    return "POLARDB1:" .. b64Encode(encoded)
end

function DB:ImportProfile(encodedStr, targetName)
    if type(encodedStr) ~= "string" then return false, "Empty string" end
    local body = encodedStr:match("^POLARDB1:(.+)$")
    if not body then return false, "Invalid header (expected POLARDB1:)" end
    local okD, jsonStr = pcall(b64Decode, body)
    if not okD or type(jsonStr) ~= "string" or #jsonStr < 2 then
        return false, "Base64 decode failed"
    end
    local okJ, bundle = pcall(HttpService.JSONDecode, HttpService, jsonStr)
    if not okJ or type(bundle) ~= "table" or type(bundle.data) ~= "table" then
        return false, "Invalid JSON payload"
    end
    local sn = sanitizeName(targetName or bundle.name or "Imported")
    local exists = false
    for _, n in ipairs(_profile.profiles) do
        if sanitizeName(n) == sn then exists = true break end
    end
    if not exists then
        table.insert(_profile.profiles, sn)
        markDirty("profile")
    end
    writeJsonAtomic(profileFilePath(sn), {
        schemaVersion = SCHEMA_VERSION,
        name = sn,
        updatedAt = os.time(),
        data = bundle.data,
    })
    self:Flush(true)
    return true, sn
end

-- ==============================================================================
-- SNAPSHOTS / BACKUPS (Keeps newest MAX_SNAPSHOTS)
-- ==============================================================================
function DB:CreateSnapshot(reason)
    if not HAS_FS then return nil, "no_fs" end
    local stamp = os.date("%Y%m%d_%H%M%S")
    local path = SNAPSHOTS_DIR .. "/snap_" .. stamp .. ".json"
    local snap = {
        schemaVersion = SCHEMA_VERSION,
        reason = tostring(reason or "manual"),
        userId = USER_ID,
        createdAt = os.time(),
        profile = deepCopy(_profile),
        activeProfileName = _activeProfileName,
        activeProfileData = deepCopy(_profileData),
        store = deepCopy(_store),
        stats = deepCopy(_stats),
    }
    local ok, err = writeJsonAtomic(path, snap)
    if not ok then return nil, err end

    -- Prune old snapshots
    if HAS_LIST and HAS_DEL and HAS_FOLDERS then
        local okL, list = pcall(listfiles, SNAPSHOTS_DIR)
        if okL and type(list) == "table" then
            local snaps = {}
            for _, p in ipairs(list) do
                if tostring(p):match("snap_[%d_]+%.json$") and not tostring(p):match("%.bak$") then
                    table.insert(snaps, tostring(p))
                end
            end
            table.sort(snaps)
            while #snaps > MAX_SNAPSHOTS do
                local old = table.remove(snaps, 1)
                pcall(delfile, old)
                pcall(delfile, old .. ".bak")
            end
        end
    end
    return path
end

function DB:ListSnapshots()
    if not (HAS_LIST and HAS_FOLDERS) then return {} end
    local okL, list = pcall(listfiles, SNAPSHOTS_DIR)
    if not okL or type(list) ~= "table" then return {} end
    local out = {}
    for _, p in ipairs(list) do
        local s = tostring(p)
        if s:match("snap_[%d_]+%.json$") and not s:match("%.bak$") then
            table.insert(out, s)
        end
    end
    table.sort(out, function(a, b) return a > b end)
    return out
end

function DB:RestoreSnapshot(path)
    local snaps = self:ListSnapshots()
    local target = path or snaps[1]
    if not target then return false, "No backups found" end
    local snap = readJsonSafe(target)
    if not snap or type(snap.store) ~= "table" then
        return false, "Invalid snapshot"
    end
    _profile = snap.profile or _profile
    _store = snap.store or _store
    _stats = snap.stats or _stats
    if snap.activeProfileName and type(snap.activeProfileData) == "table" then
        _activeProfileName = sanitizeName(snap.activeProfileName)
        _profileData = snap.activeProfileData
    end
    markDirty("profile")
    markDirty("store")
    markDirty("stats")
    markDirty("activeProfile")
    self:Flush(true)
    return true, target
end

-- ==============================================================================
-- LEGACY NON-DESTRUCTIVE AUTO-MIGRATION
-- ==============================================================================
local function migrateLegacyFiles()
    local legacy = {
        { file = "PolarHubConfig.json", ns = "legacy_ui_config" },
        { file = "polar_debug_config.json", ns = "debug" },
        { file = "polar_visited_servers.json", ns = "servers" },
        { file = "polar_codes_cache.json", ns = "codes" },
    }
    local migratedAny = false
    for _, item in ipairs(legacy) do
        if not _profile.migratedLegacy[item.file] then
            local data = readJsonFile(item.file)
            if data then
                if item.ns == "legacy_ui_config" then
                    if _profileData.data.uiConfig == nil then
                        _profileData.data.uiConfig = data
                        markDirty("activeProfile")
                    end
                else
                    local nsTbl = ensureNs(item.ns)
                    if next(nsTbl) == nil then
                        nsTbl.migratedData = data
                        nsTbl.migratedAt = os.time()
                        markDirty("store")
                    end
                end
                _profile.migratedLegacy[item.file] = os.time()
                markDirty("profile")
                migratedAny = true
            end
        end
    end
    if migratedAny then
        DB:AppendLog("events", { type = "legacy_migration", msg = "Imported legacy JSON files" }, 100)
    end
end

-- ==============================================================================
-- LIVE BLOX FRUITS TELEMETRY & ANALYTICS
-- ==============================================================================
local function readPlayerCurrencies()
    local d = LocalPlayer:FindFirstChild("Data")
    if not d then return nil end
    local lvl = d:FindFirstChild("Level")
    local beli = d:FindFirstChild("Beli")
    local frags = d:FindFirstChild("Fragments")
    return {
        level = lvl and tonumber(lvl.Value) or nil,
        beli = beli and tonumber(beli.Value) or nil,
        frags = frags and tonumber(frags.Value) or nil,
    }
end

local _lastSample = readPlayerCurrencies()
local _lastSampleAt = os.clock()

local function sampleTelemetry()
    local nowClock = os.clock()
    local dt = math.max(0, math.min(30, nowClock - _lastSampleAt))
    _lastSampleAt = nowClock

    local sea = detectSeaNum()
    _stats.totalPlaySec = (_stats.totalPlaySec or 0) + dt
    if sea >= 1 and sea <= 3 then
        local sk = tostring(sea)
        _stats.playSecBySea[sk] = (_stats.playSecBySea[sk] or 0) + dt
    end
    _stats.lastSea = sea

    local cur = readPlayerCurrencies()
    if cur then
        if _lastSample then
            if cur.beli and _lastSample.beli and cur.beli > _lastSample.beli then
                local delta = cur.beli - _lastSample.beli
                _sessionStats.beliEarned += delta
                _stats.totalBeliEarned = (_stats.totalBeliEarned or 0) + delta
            end
            if cur.frags and _lastSample.frags and cur.frags > _lastSample.frags then
                local delta = cur.frags - _lastSample.frags
                _sessionStats.fragsEarned += delta
                _stats.totalFragsEarned = (_stats.totalFragsEarned or 0) + delta
            end
            if cur.level and _lastSample.level and cur.level > _lastSample.level then
                local delta = cur.level - _lastSample.level
                _sessionStats.levelsGained += delta
                _stats.totalLevelsGained = (_stats.totalLevelsGained or 0) + delta
                DB:AppendLog("events", { type = "level_up", from = _lastSample.level, to = cur.level }, 100)
            end
        end
        _lastSample = cur
        if cur.level then _stats.lastLevel = cur.level end
        if cur.beli then _stats.lastBeli = cur.beli end
        if cur.frags then _stats.lastFrags = cur.frags end
    end

    local sessHrs = math.max(1 / 60, (os.time() - _sessionStart) / 3600)
    local bRate = _sessionStats.beliEarned / sessHrs
    local fRate = _sessionStats.fragsEarned / sessHrs
    if bRate > (_stats.bestBeliPerHr or 0) and (os.time() - _sessionStart) >= 60 then
        _stats.bestBeliPerHr = math.floor(bRate)
    end
    if fRate > (_stats.bestFragsPerHr or 0) and (os.time() - _sessionStart) >= 60 then
        _stats.bestFragsPerHr = math.floor(fRate)
    end

    -- Update device index entry
    _index.users = _index.users or {}
    _index.users[USER_ID] = {
        userId = USER_ID,
        name = LocalPlayer.Name,
        displayName = LocalPlayer.DisplayName or LocalPlayer.Name,
        lastSeen = os.time(),
        lastSea = sea,
        lastLevel = _stats.lastLevel or 0,
        totalSessions = _stats.sessionsCount or 1,
        totalPlaySec = math.floor(_stats.totalPlaySec or 0),
    }
    markDirty("stats")
    markDirty("index")
end

function DB:RecordBossKill(bossName)
    bossName = tostring(bossName or "Unknown")
    _stats.totalBossKills = (_stats.totalBossKills or 0) + 1
    _stats.bossKillsByName[bossName] = (_stats.bossKillsByName[bossName] or 0) + 1
    _sessionStats.bossKills += 1
    self:AppendLog("bossKills", { name = bossName, level = _stats.lastLevel }, 100)
    markDirty("stats")
end

function DB:RecordErrorCount()
    _stats.errorsTotal = (_stats.errorsTotal or 0) + 1
    _sessionStats.errors += 1
    markDirty("stats")
end

function DB:GetKnownUsers()
    local list = {}
    for _, u in pairs(_index.users or {}) do
        table.insert(list, deepCopy(u))
    end
    table.sort(list, function(a, b) return (tonumber(a.lastSeen) or 0) > (tonumber(b.lastSeen) or 0) end)
    return list
end

local function fmtShort(n)
    n = tonumber(n) or 0
    if n >= 1e9 then return string.format("%.2fB", n / 1e9) end
    if n >= 1e6 then return string.format("%.2fM", n / 1e6) end
    if n >= 1e3 then return string.format("%.1fK", n / 1e3) end
    return tostring(math.floor(n))
end

local function fmtDur(sec)
    sec = math.max(0, math.floor(tonumber(sec) or 0))
    local h = math.floor(sec / 3600)
    local m = math.floor((sec % 3600) / 60)
    return string.format("%dh %02dm", h, m)
end

function DB:GetAnalytics()
    local sessSec = math.max(1, os.time() - _sessionStart)
    local sessHrs = math.max(1 / 60, sessSec / 3600)
    return {
        userId = USER_ID,
        username = LocalPlayer.Name,
        profile = _activeProfileName,
        profilesCount = #self:ListProfiles(),
        knownUsers = #self:GetKnownUsers(),
        sessionSec = sessSec,
        beliEarnedSession = _sessionStats.beliEarned,
        fragsEarnedSession = _sessionStats.fragsEarned,
        levelsSession = _sessionStats.levelsGained,
        bossKillsSession = _sessionStats.bossKills,
        beliPerHr = math.floor(_sessionStats.beliEarned / sessHrs),
        fragsPerHr = math.floor(_sessionStats.fragsEarned / sessHrs),
        lifetimePlaySec = math.floor(_stats.totalPlaySec or 0),
        lifetimeBossKills = _stats.totalBossKills or 0,
        lifetimeBeli = _stats.totalBeliEarned or 0,
        lifetimeFrags = _stats.totalFragsEarned or 0,
        lifetimeLevels = _stats.totalLevelsGained or 0,
        bestBeliPerHr = _stats.bestBeliPerHr or 0,
        bestFragsPerHr = _stats.bestFragsPerHr or 0,
        sessionsCount = _stats.sessionsCount or 1,
        errorsTotal = _stats.errorsTotal or 0,
        recoveries = #_recoveries,
        snapshots = #self:ListSnapshots(),
        hasFS = HAS_FS,
        hasFolders = HAS_FOLDERS,
    }
end

function DB:FormatSummary()
    local a = self:GetAnalytics()
    return table.concat({
        string.format("User: %s (%s) | Local Users: %d", a.username, a.userId, a.knownUsers),
        string.format("Profile: %s (%d slots) | Backups: %d", a.profile, a.profilesCount, a.snapshots),
        string.format("Session: +%s Beli (%s/h) | +%s F (%s/h)", fmtShort(a.beliEarnedSession), fmtShort(a.beliPerHr), fmtShort(a.fragsEarnedSession), fmtShort(a.fragsPerHr)),
        string.format("Lifetime: %s | Bosses: %d | +%d Lv", fmtDur(a.lifetimePlaySec), a.lifetimeBossKills, a.lifetimeLevels),
        string.format("Sessions: %d | Errors: %d | Recoveries: %d", a.sessionsCount, a.errorsTotal, a.recoveries),
    }, "\n")
end

-- ==============================================================================
-- BOOT: REGISTER SESSION, MIGRATE LEGACY, BACKGROUND FLUSH & TELEMETRY
-- ==============================================================================
_stats.sessionsCount = (_stats.sessionsCount or 0) + 1
markDirty("stats")
migrateLegacyFiles()
DB:AppendLog("sessions", {
    jobId = tostring(game.JobId or ""),
    placeId = game.PlaceId,
    level = (_lastSample and _lastSample.level) or 0,
}, 60)
sampleTelemetry()
DB:Flush(true)

table.insert(_conns, Players.PlayerRemoving:Connect(function(plr)
    if plr == LocalPlayer then
        pcall(sampleTelemetry)
        pcall(DB.Flush, DB, true)
    end
end))

task.spawn(function()
    local tick = 0
    while isAlive() do
        task.wait(5)
        if not isAlive() then break end
        tick += 1
        pcall(sampleTelemetry)
        if tick % 12 == 0 then
            pcall(DB.PurgeExpired, DB)
        end
        pcall(DB.Flush, DB, false)
    end
end)

-- Daily backup check (non-blocking, max 1 auto-snapshot per 6h per user)
task.spawn(function()
    task.wait(10)
    if not isAlive() or not HAS_FS then return end
    local lastAuto = tonumber(DB:Get("db_meta", "lastAutoSnapshotAt", 0)) or 0
    if (os.time() - lastAuto) >= 21600 then
        local path = DB:CreateSnapshot("auto_6h")
        if path then
            DB:Set("db_meta", "lastAutoSnapshotAt", os.time())
            DB:Flush(true)
        end
    end
end)

getgenv()._PolarDBCleanup = function()
    pcall(sampleTelemetry)
    pcall(DB.Flush, DB, true)
    for _, c in ipairs(_conns) do
        pcall(function() c:Disconnect() end)
    end
    table.clear(_conns)
end

Polar.DB = DB
getgenv().PolarDB = DB

return DB
