--[[
    ==============================================================================
    POLAR HUB | POLAR FORGE — NATIVE BLOX FRUITS RUNTIME (polar_forge.lua)
    Exposed globally via:
      - Polar.Forge / getgenv().PolarForge
      - Polar.GetSea (single authoritative PlaceId -> Sea resolver)

    Implements the 3 native pillars requested for Polar Hub:
      1. Priority Arbiter + Physical Resource Leases (body, boat, weapon, haki)
         - Higher priority tasks cleanly preempt lower ones (Factory 80 > Boss 60 > Level 20)
         - Lower tasks receive onYield() and auto-resume via onResume() when free
         - Ensures Haki (Buso) / Weapon before running tasks that request them
      2. Deep Black Box Error Engine (persisted in Polar.DB per UserId)
         - Wraps Polar.Diagnostics:LogError automatically (idempotent)
         - Groups by signature (source + normalized message + line) with counts
         - Captures live game context (Sea, PlaceId, Zone, Pos, HP, Dead/Seated/BodyOwner)
         - Deep frame inspection via debug.info / getupvalues / getconstants (secret-redacted!)
         - Automatic async decompile of implicated Roblox Scripts (cached & capped!)
         - Auto-Quarantine (default: 3 consecutive errors -> 30s cooldown, releases body)
      3. Update Drift Probe (Update 31 baseline + declared task `requires`)
         - Checks Remotes, Modules, Attributes, Folders, NPCs & Bosses per Sea
         - Logs exact missing/renamed drift into Black Box
      + Real Panic Stop (releases leases, halts tasks/tweens/BodyMovers, flushes DB)
    ==============================================================================
]]

local HttpService = game:GetService("HttpService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local LocalPlayer = Players.LocalPlayer
while not LocalPlayer do
    task.wait(0.1)
    LocalPlayer = Players.LocalPlayer
end

local Polar = getgenv().Polar or {}
getgenv().Polar = Polar

-- Hot-reload session guard
local mySession = (tonumber(getgenv()._PolarForgeSessionId) or 0) + 1
getgenv()._PolarForgeSessionId = mySession

if type(getgenv()._PolarForgeCleanup) == "function" then
    pcall(getgenv()._PolarForgeCleanup)
end

local function isAlive()
    return getgenv()._PolarForgeSessionId == mySession
end

-- ==============================================================================
-- 0. SINGLE AUTHORITATIVE SEA RESOLVER (Polar.GetSea)
-- ==============================================================================
local SEA_PLACE_IDS = {
    [2753915549] = 1, [85211729168715] = 1,
    [4442272000] = 2, [79091703265657] = 2, [4442272183] = 2,
    [7449423635] = 3, [107567784013444] = 3, [100117331123089] = 3, [100117331123088] = 3,
}

local function getSea(placeIdOverride)
    local pid = tonumber(placeIdOverride) or game.PlaceId
    if SEA_PLACE_IDS[pid] then return SEA_PLACE_IDS[pid] end
    if placeIdOverride ~= nil then return 0 end

    local map = workspace:FindFirstChild("Map")
    if map then
        if map:FindFirstChild("Jungle") or map:FindFirstChild("MarineStart") or map:FindFirstChild("Desert") then return 1 end
        if map:FindFirstChild("Kingdom of Rose") or map:FindFirstChild("Green Zone") or workspace:FindFirstChild("Factory") then return 2 end
        if map:FindFirstChild("Port Town") or map:FindFirstChild("Floating Turtle") or map:FindFirstChild("Sea of Treats") or map:FindFirstChild("Tiki Outpost") then return 3 end
    end
    local d = LocalPlayer:FindFirstChild("Data")
    local lvl = d and d:FindFirstChild("Level") and tonumber(d.Level.Value) or 1
    if lvl >= 1500 then return 3 end
    if lvl >= 700 then return 2 end
    return 1
end

Polar.GetSea = getSea
getgenv().PolarGetSea = getSea

-- ==============================================================================
-- FORGE STATE
-- ==============================================================================
local Forge = {
    _Loaded = true,
    Tasks = {},
    Leases = {
        body = nil,
        boat = nil,
    },
    Errors = {},        -- ordered newest first (grouped entries)
    ErrorsBySig = {},   -- signature -> entry
    MaxErrorGroups = 60,
    DriftReport = nil,
    LastProbeAt = 0,
    _priorityOverrides = {},
    _decompileCache = {}, -- scriptFullName -> snippet string
    _decompileInFlight = {},
    _lastHakiAttempt = 0,
    _lastWeaponAttempt = 0,
}

local function getDB()
    return Polar.DB or getgenv().PolarDB
end

local function notifyForge(title, msg, dur)
    if Polar and type(Polar.Notify) == "function" then
        pcall(Polar.Notify, title, msg, dur or 3.5)
    elseif getgenv().PolarUI and type(getgenv().PolarUI.Notify) == "function" then
        pcall(function()
            getgenv().PolarUI:Notify({ Title = title, Content = msg, Duration = dur or 3.5 })
        end)
    end
end

-- Load persisted error groups & priority overrides from Polar.DB
do
    local db = getDB()
    if db then
        local savedErrs = db:Get("errors", "groups", nil)
        if type(savedErrs) == "table" then
            Forge.Errors = savedErrs
            for _, e in ipairs(Forge.Errors) do
                if type(e) == "table" and e.sig then
                    Forge.ErrorsBySig[e.sig] = e
                end
            end
        end
        local savedPrio = db:Get("forge", "priorities", nil)
        if type(savedPrio) == "table" then
            Forge._priorityOverrides = savedPrio
        end
    end
end

local function persistErrors()
    local db = getDB()
    if db then
        db:Set("errors", "groups", Forge.Errors)
    end
end

-- ==============================================================================
-- 1. SANITIZATION & DEEP FUNCTION / SCRIPT INTROSPECTION (SAFE & CAPPED)
-- ==============================================================================
local function redactSecrets(str)
    str = tostring(str or "")
    str = str:gsub("https://discord%.com/api/webhooks/[%w%-%_%/%.]+", "[WEBHOOK_REDACTED]")
    str = str:gsub("https://discordapp%.com/api/webhooks/[%w%-%_%/%.]+", "[WEBHOOK_REDACTED]")
    str = str:gsub("gh[pousr]_[%w_]+", "[TOKEN_REDACTED]")
    str = str:gsub("POLARDB1:[A-Za-z0-9+/=]+", "[PROFILE_REDACTED]")
    return str
end

local function safePreviewValue(v)
    local t = typeof(v)
    if t == "string" then
        local s = redactSecrets(v):gsub("[\r\n]", " ")
        if #s > 40 then s = s:sub(1, 37) .. "..." end
        return '"' .. s .. '"'
    elseif t == "number" or t == "boolean" or t == "nil" then
        return tostring(v)
    elseif t == "Instance" then
        local ok, fn = pcall(function() return v:GetFullName() end)
        return "Instance<" .. v.ClassName .. ":" .. (ok and fn or v.Name) .. ">"
    elseif t == "Vector3" then
        return string.format("V3(%.0f,%.0f,%.0f)", v.X, v.Y, v.Z)
    elseif t == "CFrame" then
        return string.format("CF(%.0f,%.0f,%.0f)", v.X, v.Y, v.Z)
    elseif t == "table" then
        return "table"
    end
    return t
end

local function findScriptInstanceByPath(pathStr)
    if type(pathStr) ~= "string" or pathStr == "" then return nil end
    -- Clean prefixes like "@", "=", "[string ...]"
    local clean = pathStr:gsub("^[@=]", ""):match('^%[string "([^"]+)"%]$') or pathStr:gsub("^[@=]", "")
    local parts = {}
    for seg in clean:gmatch("[^%.]+") do
        table.insert(parts, seg)
    end
    if #parts < 2 then return nil end

    local rootName = parts[1]
    local cur = nil
    if rootName == "game" then
        cur = game
        table.remove(parts, 1)
    elseif rootName == "ReplicatedStorage" or rootName == "Workspace" or rootName == "workspace" or rootName == "Players" or rootName == "StarterPlayer" or rootName == "StarterGui" or rootName == "Lighting" then
        local svcName = (rootName == "workspace") and "Workspace" or rootName
        local ok, svc = pcall(function() return game:GetService(svcName) end)
        if ok then cur = svc; table.remove(parts, 1) end
    end
    if not cur then return nil end
    for _, seg in ipairs(parts) do
        cur = cur:FindFirstChild(seg)
        if not cur then return nil end
    end
    if cur:IsA("LuaSourceContainer") then return cur end
    return nil
end

local function inspectFrameDeep(fnOrLevel)
    local info = {}
    if type(debug) ~= "table" or type(debug.info) ~= "function" then
        return info
    end
    local ok, src, line, name = pcall(debug.info, fnOrLevel, "sln")
    if ok then
        info.source = src and redactSecrets(tostring(src)) or "?"
        info.line = line
        info.name = (name and name ~= "") and tostring(name) or "<anon>"
    end
    local fn = nil
    if type(fnOrLevel) == "function" then
        fn = fnOrLevel
    else
        local okF, f = pcall(debug.info, fnOrLevel, "f")
        if okF and type(f) == "function" then fn = f end
    end
    if fn then
        local getUp = (type(debug.getupvalues) == "function" and debug.getupvalues) or (type(getupvalues) == "function" and getupvalues) or nil
        if getUp then
            local okU, ups = pcall(getUp, fn)
            if okU and type(ups) == "table" then
                local parts = {}
                local count = 0
                for k, v in pairs(ups) do
                    count += 1
                    if count <= 8 then
                        table.insert(parts, tostring(k) .. "=" .. safePreviewValue(v))
                    end
                end
                info.upvaluesCount = count
                info.upvaluesSample = parts
            end
        end
        local getCo = (type(debug.getconstants) == "function" and debug.getconstants) or (type(getconstants) == "function" and getconstants) or nil
        if getCo then
            local okC, cons = pcall(getCo, fn)
            if okC and type(cons) == "table" then
                local parts = {}
                for _, v in ipairs(cons) do
                    if #parts >= 10 then break end
                    if type(v) == "string" or type(v) == "number" or type(v) == "boolean" then
                        table.insert(parts, safePreviewValue(v))
                    end
                end
                info.constantsSample = parts
            end
        end
    end
    return info
end

local function captureGameContext()
    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local zone = "?"
    if hrp and Polar.World and type(Polar.World.GetNearestIslandName) == "function" then
        local okZ, z = pcall(Polar.World.GetNearestIslandName, Polar.World, hrp.Position)
        if okZ and type(z) == "string" and z ~= "" then zone = z end
    end
    local ver = Polar.Version or getgenv().PolarVersion
    local activeTasks = {}
    for id, t in pairs(Forge.Tasks) do
        if t.state == "RUNNING" or t.state == "PAUSED" then
            table.insert(activeTasks, id .. "(" .. t.state .. ")")
        end
    end
    return {
        sea = getSea(),
        placeId = game.PlaceId,
        placeVersion = game.PlaceVersion,
        version = ver and ver.Tag or "?",
        zone = zone,
        pos = hrp and string.format("%.0f, %.0f, %.0f", hrp.Position.X, hrp.Position.Y, hrp.Position.Z) or "?",
        hp = hum and string.format("%.0f/%.0f", hum.Health, hum.MaxHealth) or "?",
        dead = (not hum) or hum.Health <= 0,
        seated = hum and hum.Sit == true or false,
        inCombat = (LocalPlayer:FindFirstChild("PlayerGui") and LocalPlayer.PlayerGui:FindFirstChild("Main") and LocalPlayer.PlayerGui.Main:FindFirstChild("InCombat") and LocalPlayer.PlayerGui.Main.InCombat.Visible) or false,
        bodyOwner = Forge.Leases.body,
        boatOwner = Forge.Leases.boat,
        activeTasks = activeTasks,
    }
end

local function scheduleAsyncDecompile(entry, scriptInst, targetLine)
    if not scriptInst or type(decompile) ~= "function" then return end
    local okN, fullName = pcall(function() return scriptInst:GetFullName() end)
    local key = okN and fullName or scriptInst.Name
    if Forge._decompileCache[key] then
        entry.decompiledScript = key
        entry.decompiledSnippet = Forge._decompileCache[key]
        persistErrors()
        return
    end
    if Forge._decompileInFlight[key] then return end
    Forge._decompileInFlight[key] = true
    task.spawn(function()
        local okD, code = pcall(decompile, scriptInst)
        Forge._decompileInFlight[key] = nil
        if okD and type(code) == "string" and #code > 10 then
            local snippet = ""
            local lines = {}
            for l in (code .. "\n"):gmatch("([^\n]*)\n") do
                table.insert(lines, l)
            end
            if targetLine and targetLine >= 1 and targetLine <= #lines then
                local s = math.max(1, targetLine - 8)
                local e = math.min(#lines, targetLine + 8)
                local slice = {}
                for i = s, e do
                    local mark = (i == targetLine) and ">> " or "   "
                    table.insert(slice, string.format("%sL%d: %s", mark, i, lines[i]))
                end
                snippet = table.concat(slice, "\n")
            else
                snippet = code:sub(1, 1200)
            end
            snippet = redactSecrets(snippet):sub(1, 1500)
            Forge._decompileCache[key] = snippet
            entry.decompiledScript = key
            entry.decompiledSnippet = snippet
            persistErrors()
        end
    end)
end

-- ==============================================================================
-- 2. BLACK BOX ERROR ENGINE (Grouped, Persistent, Self-Introspecting)
-- ==============================================================================
local function normalizeErrMsg(msg)
    msg = redactSecrets(tostring(msg or "Unknown error"))
    -- Normalize volatile memory addresses / timestamps / numbers so duplicates group cleanly
    msg = msg:gsub("0x[%da-fA-F]+", "0xADDR")
    msg = msg:gsub("%d%d:%d%d:%d%d", "HH:MM:SS")
    return msg:sub(1, 240)
end

local function extractLocation(msg, trace)
    local file, line = tostring(msg or ""):match("([^%s:\n]+):(%d+):")
    if not file and type(trace) == "string" then
        for ln in trace:gmatch("[^\n]+") do
            if not ln:find("polar_forge", 1, true) and not ln:find("polar_integrity", 1, true) then
                local f, l = ln:match("([^%s:\n]+):(%d+)")
                if f and l then
                    file, line = f, l
                    break
                end
            end
        end
    end
    return file or "?", tonumber(line) or nil
end

function Forge:ReportError(source, err, opts)
    opts = type(opts) == "table" and opts or {}
    local rawMsg = redactSecrets(tostring(err or "Unknown"))
    local normMsg = normalizeErrMsg(rawMsg)
    local trace = opts.trace or ((debug and debug.traceback) and redactSecrets(debug.traceback("", 3)) or "")
    local file, line = extractLocation(rawMsg, trace)
    local sig = string.format("%s|%s|%s:%s", tostring(source or "Unknown"), normMsg, tostring(file), tostring(line or 0))
    local severity = tostring(opts.severity or "ERROR")
    local category = tostring(opts.category or "Runtime")
    local now = os.time()

    local entry = self.ErrorsBySig[sig]
    if entry then
        entry.count = (entry.count or 1) + 1
        entry.lastSeen = now
        entry.lastTime = os.date("%H:%M:%S")
        entry.context = captureGameContext()
        -- Move to top
        for i, e in ipairs(self.Errors) do
            if e == entry then
                table.remove(self.Errors, i)
                table.insert(self.Errors, 1, entry)
                break
            end
        end
    else
        entry = {
            sig = sig,
            source = tostring(source or "Unknown"),
            category = category,
            severity = severity,
            message = rawMsg:sub(1, 300),
            file = file,
            line = line,
            count = 1,
            firstSeen = now,
            lastSeen = now,
            lastTime = os.date("%H:%M:%S"),
            trace = tostring(trace):sub(1, 1400),
            context = captureGameContext(),
            frame = opts.frame or inspectFrameDeep(opts.fn or 4),
            decompiledScript = nil,
            decompiledSnippet = nil,
        }
        self.ErrorsBySig[sig] = entry
        table.insert(self.Errors, 1, entry)
        while #self.Errors > self.MaxErrorGroups do
            local removed = table.remove(self.Errors)
            if removed and removed.sig then
                self.ErrorsBySig[removed.sig] = nil
            end
        end
    end

    -- Auto-decompile implicated Roblox Script instance if available (once, cached, async)
    if not entry.decompiledSnippet and type(decompile) == "function" then
        local scr = opts.scriptInstance
        if not scr and entry.file and entry.file ~= "?" then
            scr = findScriptInstanceByPath(entry.file)
        end
        if not scr and entry.frame and entry.frame.source then
            scr = findScriptInstanceByPath(entry.frame.source)
        end
        if scr then
            scheduleAsyncDecompile(entry, scr, entry.line or (entry.frame and entry.frame.line))
        end
    end

    local db = getDB()
    if db and type(db.RecordErrorCount) == "function" then
        pcall(db.RecordErrorCount, db)
    end
    persistErrors()
    return entry
end

-- Wrap Polar.Diagnostics:LogError so ALL legacy errors auto-flow into Black Box!
local function hookDiagnostics()
    local diag = Polar.Diagnostics
    if not diag or type(diag.LogError) ~= "function" then return end
    if diag._ForgeWrapped then return end
    local orig = diag.LogError
    diag._ForgeWrapped = true
    diag.LogError = function(self, source, err, category, severity)
        local res = orig(self, source, err, category, severity)
        pcall(function()
            Forge:ReportError(source, err, {
                category = category or "Diagnostics",
                severity = severity or "ERROR",
                trace = (debug and debug.traceback) and debug.traceback("", 3) or "",
            })
        end)
        return res
    end
end
hookDiagnostics()

function Forge:ClearErrors()
    table.clear(self.Errors)
    table.clear(self.ErrorsBySig)
    persistErrors()
    local db = getDB()
    if db then db:Flush(true) end
end

function Forge:BuildErrorReport(maxEntries)
    maxEntries = tonumber(maxEntries) or 10
    local ver = Polar.Version or getgenv().PolarVersion
    local lines = {
        "=== POLAR HUB BLACK BOX REPORT ===",
        string.format("Version: %s | Sea: %d | PlaceId: %d | PV: %d", tostring(ver and ver.Tag or "?"), getSea(), game.PlaceId, game.PlaceVersion),
        string.format("Grouped Errors: %d | Body Owner: %s", #self.Errors, tostring(self.Leases.body or "None")),
    }
    if self.DriftReport then
        lines[#lines + 1] = string.format("Update Probe: %d OK | %d DRIFT", self.DriftReport.okCount or 0, #(self.DriftReport.issues or {}))
        for i = 1, math.min(6, #(self.DriftReport.issues or {})) do
            lines[#lines + 1] = "  [DRIFT] " .. tostring(self.DriftReport.issues[i])
        end
    end
    for i = 1, math.min(maxEntries, #self.Errors) do
        local e = self.Errors[i]
        local ctx = e.context or {}
        lines[#lines + 1] = ""
        lines[#lines + 1] = string.format("[%d] [%s] %s (x%d) @ %s", i, tostring(e.severity), tostring(e.source), tonumber(e.count) or 1, tostring(e.lastTime))
        lines[#lines + 1] = "  Msg: " .. tostring(e.message)
        lines[#lines + 1] = string.format("  Loc: %s:%s | Zone: %s | Pos: %s | HP: %s | Dead=%s Sit=%s Combat=%s",
            tostring(e.file), tostring(e.line or "?"), tostring(ctx.zone or "?"), tostring(ctx.pos or "?"),
            tostring(ctx.hp or "?"), tostring(ctx.dead), tostring(ctx.seated), tostring(ctx.inCombat))
        if e.frame and (e.frame.upvaluesCount or 0) > 0 then
            lines[#lines + 1] = "  Upvalues(" .. tostring(e.frame.upvaluesCount) .. "): " .. table.concat(e.frame.upvaluesSample or {}, ", ")
        end
        if e.frame and e.frame.constantsSample and #e.frame.constantsSample > 0 then
            lines[#lines + 1] = "  Consts: " .. table.concat(e.frame.constantsSample, ", ")
        end
        if e.decompiledSnippet then
            lines[#lines + 1] = "  Decompiled (" .. tostring(e.decompiledScript) .. "):"
            lines[#lines + 1] = e.decompiledSnippet:sub(1, 600)
        end
    end
    return table.concat(lines, "\n")
end

-- ==============================================================================
-- 3. PRIORITY ARBITER & RESOURCE LEASES (body, boat, weapon, haki)
-- ==============================================================================
local function isTaskAllowedInSea(task)
    if type(task.seas) ~= "table" or #task.seas == 0 then return true end
    local cur = getSea()
    for _, s in ipairs(task.seas) do
        if s == cur then return true end
    end
    return false
end

local function ensureHakiActive()
    local now = os.clock()
    if (now - Forge._lastHakiAttempt) < 2.0 then return end
    local char = LocalPlayer.Character
    if not char or char:FindFirstChild("HasBuso") then return end
    Forge._lastHakiAttempt = now
    local combat = Polar.Combat or getgenv().PolarCombat
    if combat and type(combat.EnsureBuso) == "function" then
        pcall(combat.EnsureBuso, combat)
        return
    end
    local rem = ReplicatedStorage:FindFirstChild("Remotes")
    local comm = rem and rem:FindFirstChild("CommF_")
    if comm then
        pcall(function() comm:InvokeServer("Buso") end)
    end
end

local function ensureWeaponEquipped(weaponSpec)
    local now = os.clock()
    if (now - Forge._lastWeaponAttempt) < 0.75 then return end
    local char = LocalPlayer.Character
    if not char then return end
    local equipped = char:FindFirstChildOfClass("Tool")
    if equipped then
        if weaponSpec == true or weaponSpec == "any" then return end
        if equipped.ToolTip == weaponSpec then return end
    end
    Forge._lastWeaponAttempt = now
    if type(Polar.EquipTool) == "function" then
        local types = (weaponSpec == "Melee" or weaponSpec == "Sword" or weaponSpec == "Gun" or weaponSpec == "Blox Fruit")
            and { weaponSpec }
            or { "Melee", "Sword" }
        pcall(Polar.EquipTool, { types = types, checkCombatChild = true }, { skipIfAnyEquipped = false, waitSec = 0 })
    end
end

local function releaseLeasesFor(taskId)
    if Forge.Leases.body == taskId then Forge.Leases.body = nil end
    if Forge.Leases.boat == taskId then Forge.Leases.boat = nil end
end

local function callTaskHook(taskObj, hookName, ...)
    local fn = taskObj[hookName]
    if type(fn) ~= "function" then return true end
    local args = { ... }
    local errFrame = nil
    local ok, res = xpcall(function()
        return fn(table.unpack(args))
    end, function(err)
        errFrame = inspectFrameDeep(3)
        local tr = (debug and debug.traceback) and debug.traceback("", 2) or ""
        return tostring(err) .. "\n" .. tr
    end)
    if not ok then
        local msg, tr = tostring(res):match("^(.-)\n(.*)$")
        msg = msg or tostring(res)
        taskObj.errorCount = (taskObj.errorCount or 0) + 1
        taskObj.consecutiveErrors = (taskObj.consecutiveErrors or 0) + 1
        taskObj.lastError = msg:sub(1, 120)
        Forge:ReportError("Forge:" .. taskObj.id .. "." .. hookName, msg, {
            category = "ForgeTask",
            severity = "ERROR",
            trace = tr,
            frame = errFrame,
            fn = fn,
        })
        if taskObj.consecutiveErrors >= (taskObj.maxErrors or 3) then
            taskObj.quarantineUntil = os.clock() + (taskObj.cooldownSec or 30)
            taskObj.state = "QUARANTINE"
            releaseLeasesFor(taskObj.id)
            if hookName ~= "stop" and type(taskObj.stop) == "function" then
                pcall(taskObj.stop)
            end
            notifyForge("Forge Quarantine", string.format("%s paused %ds after %d errors.", taskObj.name, taskObj.cooldownSec or 30, taskObj.consecutiveErrors), 4)
        end
        return false, msg
    end
    if hookName == "step" then
        taskObj.consecutiveErrors = 0
    end
    return true, res
end

function Forge:Register(spec)
    assert(type(spec) == "table" and type(spec.id) == "string" and spec.id ~= "", "Forge:Register requires spec.id")
    local id = spec.id
    local prio = tonumber(self._priorityOverrides[id]) or tonumber(spec.priority) or 20
    local obj = {
        id = id,
        name = spec.name or id,
        category = spec.category or "General",
        seas = spec.seas,
        priority = prio,
        defaultPriority = tonumber(spec.priority) or 20,
        needs = type(spec.needs) == "table" and spec.needs or {},
        requires = type(spec.requires) == "table" and spec.requires or nil,
        maxErrors = tonumber(spec.maxErrors) or 3,
        cooldownSec = tonumber(spec.cooldownSec) or 30,
        interval = tonumber(spec.interval) or 0.25,
        when = spec.when,
        isEnabled = spec.isEnabled,
        step = spec.step,
        stop = spec.stop,
        onYield = spec.onYield,
        onResume = spec.onResume,
        state = "IDLE",
        pausedUntil = 0,
        quarantineUntil = 0,
        errorCount = 0,
        consecutiveErrors = 0,
        lastError = nil,
        lastRunAt = 0,
        runCount = 0,
        _hasYielded = false,
    }
    self.Tasks[id] = obj
    return obj
end

function Forge:SetPriority(id, prio)
    local t = self.Tasks[id]
    if not t then return false end
    prio = math.clamp(math.floor(tonumber(prio) or 20), 0, 100)
    t.priority = prio
    self._priorityOverrides[id] = prio
    local db = getDB()
    if db then db:Set("forge", "priorities", self._priorityOverrides) end
    return true
end

function Forge:ExportPriorities()
    local out = {}
    for id, t in pairs(self.Tasks) do
        out[id] = t.priority
    end
    return out
end

function Forge:ImportPriorities(tbl)
    if type(tbl) ~= "table" then return end
    for id, p in pairs(tbl) do
        if type(p) == "number" then
            self._priorityOverrides[id] = math.clamp(math.floor(p), 0, 100)
            if self.Tasks[id] then
                self.Tasks[id].priority = self._priorityOverrides[id]
            end
        end
    end
end

function Forge:PauseTask(id, seconds)
    local t = self.Tasks[id]
    if not t then return false end
    t.pausedUntil = os.clock() + (tonumber(seconds) or 600)
    t.state = "PAUSED"
    releaseLeasesFor(id)
    callTaskHook(t, "stop")
    return true
end

function Forge:ResumeTask(id)
    local t = self.Tasks[id]
    if not t then return false end
    t.pausedUntil = 0
    t.quarantineUntil = 0
    t.consecutiveErrors = 0
    t.state = "IDLE"
    return true
end

function Forge:RetryAllQuarantined()
    local n = 0
    for _, t in pairs(self.Tasks) do
        if t.state == "QUARANTINE" or (t.quarantineUntil or 0) > os.clock() then
            t.quarantineUntil = 0
            t.consecutiveErrors = 0
            t.state = "IDLE"
            n += 1
        end
    end
    return n
end

-- Arbitrator step (lightweight 0.25s scheduler; never sits inside combat/render loops!)
local function arbiterTick()
    local now = os.clock()
    local wantBody = {}
    local wantBoat = {}
    local freeTasks = {}

    for _, t in pairs(Forge.Tasks) do
        if not isTaskAllowedInSea(t) then
            if t.state == "RUNNING" then
                releaseLeasesFor(t.id)
                callTaskHook(t, "stop")
            end
            t.state = "SLEEP_SEA"
        elseif now < (t.quarantineUntil or 0) then
            t.state = "QUARANTINE"
            releaseLeasesFor(t.id)
        elseif now < (t.pausedUntil or 0) then
            t.state = "PAUSED"
            releaseLeasesFor(t.id)
        else
            local enabled = true
            if type(t.isEnabled) == "function" then
                local okE, resE = pcall(t.isEnabled)
                enabled = okE and (resE == true)
            end
            if not enabled then
                if t.state == "RUNNING" or t._hasYielded then
                    releaseLeasesFor(t.id)
                    callTaskHook(t, "stop")
                    t._hasYielded = false
                end
                t.state = "IDLE"
            else
                local ready = true
                if type(t.when) == "function" then
                    local okW, resW = pcall(t.when)
                    ready = okW and (resW == true)
                end
                if not ready then
                    if t.state == "RUNNING" then
                        releaseLeasesFor(t.id)
                        callTaskHook(t, "stop")
                        t._hasYielded = false
                    end
                    t.state = "WATCHING"
                else
                    if t.needs.body then table.insert(wantBody, t) end
                    if t.needs.boat then table.insert(wantBoat, t) end
                    if not t.needs.body and not t.needs.boat then
                        table.insert(freeTasks, t)
                    end
                end
            end
        end
    end

    local function arbitrateResource(resName, candidates)
        if #candidates == 0 then
            Forge.Leases[resName] = nil
            return
        end
        table.sort(candidates, function(a, b)
            if a.priority ~= b.priority then return a.priority > b.priority end
            return a.id < b.id
        end)
        local winner = candidates[1]
        local prevId = Forge.Leases[resName]
        if prevId and prevId ~= winner.id then
            local prev = Forge.Tasks[prevId]
            if prev and prev.state == "RUNNING" then
                prev.state = "PAUSED"
                prev._hasYielded = true
                callTaskHook(prev, "onYield", winner.id)
            end
        end
        Forge.Leases[resName] = winner.id
        for i = 2, #candidates do
            local loser = candidates[i]
            if loser.state ~= "PAUSED" then
                loser.state = "PAUSED"
                loser._hasYielded = true
                callTaskHook(loser, "onYield", winner.id)
            end
        end
        if winner._hasYielded then
            winner._hasYielded = false
            callTaskHook(winner, "onResume")
        end
        winner.state = "RUNNING"
        if winner.needs.haki then pcall(ensureHakiActive) end
        if winner.needs.weapon then pcall(ensureWeaponEquipped, winner.needs.weapon) end
        if type(winner.step) == "function" and (now - (winner.lastRunAt or 0)) >= (winner.interval or 0.25) then
            winner.lastRunAt = now
            winner.runCount = (winner.runCount or 0) + 1
            callTaskHook(winner, "step", { task = winner, forge = Forge, db = getDB() })
        end
    end

    arbitrateResource("body", wantBody)
    arbitrateResource("boat", wantBoat)
    for _, ft in ipairs(freeTasks) do
        ft.state = "RUNNING"
        if ft.needs.haki then pcall(ensureHakiActive) end
        if type(ft.step) == "function" and (now - (ft.lastRunAt or 0)) >= (ft.interval or 0.25) then
            ft.lastRunAt = now
            ft.runCount = (ft.runCount or 0) + 1
            callTaskHook(ft, "step", { task = ft, forge = Forge, db = getDB() })
        end
    end
end

-- ==============================================================================
-- 4. UPDATE DRIFT PROBE (Baseline Update 31 + Registered Task Requirements)
-- ==============================================================================
local function resolveInstancePath(pathStr)
    local cur = nil
    local parts = {}
    for seg in tostring(pathStr):gmatch("[^%.]+") do table.insert(parts, seg) end
    if #parts == 0 then return nil end
    local head = parts[1]
    if head == "ReplicatedStorage" or head == "Players" or head == "Lighting" then
        local ok, s = pcall(function() return game:GetService(head) end)
        if ok then cur = s; table.remove(parts, 1) end
    elseif head == "workspace" or head == "Workspace" then
        cur = workspace; table.remove(parts, 1)
    else
        return nil
    end
    for _, seg in ipairs(parts) do
        if not cur then return nil end
        cur = cur:FindFirstChild(seg)
    end
    return cur
end

function Forge:RunUpdateProbe(silent)
    local sea = getSea()
    local okCount = 0
    local issues = {}

    local function checkObj(label, inst)
        if inst then
            okCount += 1
        else
            table.insert(issues, label .. " missing")
        end
    end

    -- Baseline Update 31 probes (common across all Seas)
    local remotes = ReplicatedStorage:FindFirstChild("Remotes")
    checkObj("Remotes.CommF_", remotes and remotes:FindFirstChild("CommF_"))
    checkObj("Remotes.Redeem", remotes and remotes:FindFirstChild("Redeem"))
    local net = ReplicatedStorage:FindFirstChild("Modules") and ReplicatedStorage.Modules:FindFirstChild("Net")
    checkObj("Modules.Net", net)
    checkObj("Net.UE/BoatInput", net and net:FindFirstChild("UE/BoatInput"))
    checkObj("Net.UE/BoatSnapshot", net and net:FindFirstChild("UE/BoatSnapshot"))
    checkObj("Net.RE/ServerSeat", net and net:FindFirstChild("RE/ServerSeat"))
    checkObj("GuideModule", ReplicatedStorage:FindFirstChild("GuideModule"))
    checkObj("FruitInfo", ReplicatedStorage:FindFirstChild("FruitInfo"))
    checkObj("Remotes.GetFruitData", remotes and remotes:FindFirstChild("GetFruitData"))
    local wo = workspace:FindFirstChild("_WorldOrigin")
    checkObj("_WorldOrigin.Locations", wo and wo:FindFirstChild("Locations"))
    checkObj("_WorldOrigin.EnemySpawns", wo and wo:FindFirstChild("EnemySpawns"))
    checkObj("workspace.Enemies", workspace:FindFirstChild("Enemies"))
    checkObj("workspace.NPCs", workspace:FindFirstChild("NPCs"))

    if Lighting:GetAttribute("MoonPhase") ~= nil then
        okCount += 1
    else
        table.insert(issues, "Lighting.MoonPhase attribute missing")
    end

    -- Sea-specific NPC / Boss drift checks (checks workspace/RS NPCs, plus verified live CommF_ fallback for streamed-out NPCs)
    local function hasNpcAnywhere(name)
        local wNpcs = workspace:FindFirstChild("NPCs")
        if wNpcs and wNpcs:FindFirstChild(name) then return true end
        local rNpcs = ReplicatedStorage:FindFirstChild("NPCs")
        if rNpcs and rNpcs:FindFirstChild(name) then return true end
        local commF = remotes and remotes:FindFirstChild("CommF_")
        if commF then
            if name == "Citizen" then
                local ok, r = pcall(function() return commF:InvokeServer("CitizenQuestProgress") end)
                if ok and r ~= nil then return true end
            elseif name == "Elite Hunter" then
                local ok, r = pcall(function() return commF:InvokeServer("EliteHunter", "Progress") end)
                if ok and type(r) == "number" then return true end
            elseif name == "Horned Man" then
                local ok, r = pcall(function() return commF:InvokeServer("HornedMan") end)
                if ok and r ~= nil then return true end
            end
        end
        return false
    end

    if sea == 2 then
        for _, n in ipairs({ "Area 1 Quest Giver", "Area 2 Quest Giver", "Marine Quest Giver", "Graveyard Quest Giver", "Snow Quest Giver", "Alchemist" }) do
            checkObj("S2 NPC: " .. n, hasNpcAnywhere(n))
        end
    elseif sea == 3 then
        for _, n in ipairs({ "Horned Man", "Citizen", "Elite Hunter" }) do
            checkObj("S3 NPC: " .. n, hasNpcAnywhere(n))
        end
    end

    -- Check all task-declared `requires` for the current Sea
    for _, t in pairs(self.Tasks) do
        if isTaskAllowedInSea(t) and t.requires then
            for _, rName in ipairs(t.requires.remotes or {}) do
                local inst = (remotes and remotes:FindFirstChild(rName)) or (net and net:FindFirstChild(rName))
                checkObj(t.id .. " remote:" .. rName, inst)
            end
            for _, fPath in ipairs(t.requires.folders or {}) do
                checkObj(t.id .. " folder:" .. fPath, resolveInstancePath(fPath))
            end
            for _, npc in ipairs(t.requires.npcs or {}) do
                checkObj(t.id .. " npc:" .. npc, hasNpcAnywhere(npc))
            end
            for _, attr in ipairs(t.requires.attributes or {}) do
                local inst = resolveInstancePath(attr.path)
                checkObj(t.id .. " attr:" .. attr.name, inst and inst:GetAttribute(attr.name) ~= nil)
            end
        end
    end

    self.LastProbeAt = os.time()
    self.DriftReport = {
        at = self.LastProbeAt,
        sea = sea,
        placeVersion = game.PlaceVersion,
        okCount = okCount,
        issues = issues,
    }

    if #issues > 0 then
        self:ReportError("UpdateProbe:Sea" .. tostring(sea), table.concat(issues, "; "), {
            category = "UpdateDrift",
            severity = "DRIFT",
            trace = "Automated Update 31 schema probe detected missing/renamed instances.",
        })
        if not silent then
            notifyForge("Update Probe", string.format("%d OK | %d DRIFT detected!", okCount, #issues), 4)
        end
    elseif not silent then
        notifyForge("Update Probe", string.format("All %d checks passed (Sea %d).", okCount, sea), 3)
    end
    return self.DriftReport
end

-- ==============================================================================
-- 5. REAL PANIC STOP
-- ==============================================================================
function Forge:PanicStop(reason)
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

    for id, t in pairs(self.Tasks) do
        t._hasYielded = false
        t.state = "IDLE"
        releaseLeasesFor(id)
        if type(t.stop) == "function" then
            pcall(t.stop)
        end
    end
    self.Leases.body = nil
    self.Leases.boat = nil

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

    -- Clear stray body movers from character root
    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if hrp then
        for _, ch in ipairs(hrp:GetChildren()) do
            if ch:IsA("BodyVelocity") or ch:IsA("BodyPosition") or ch:IsA("BodyGyro") or ch:IsA("LinearVelocity") or ch:IsA("AlignPosition") then
                pcall(function() ch:Destroy() end)
            end
        end
    end

    local db = getDB()
    if db then
        if reason then
            db:AppendLog("events", { type = "panic_stop", reason = tostring(reason) }, 100)
        end
        pcall(db.Flush, db, true)
    end
    return true
end

-- ==============================================================================
-- 6. STATUS FORMATTERS FOR INFO TAB
-- ==============================================================================
function Forge:FormatTasksSummary()
    local lines = {
        string.format("Sea %d | Body: %s | Boat: %s", getSea(), tostring(self.Leases.body or "Free"), tostring(self.Leases.boat or "Free")),
    }
    local list = {}
    for _, t in pairs(self.Tasks) do table.insert(list, t) end
    table.sort(list, function(a, b)
        if a.priority ~= b.priority then return a.priority > b.priority end
        return a.id < b.id
    end)
    if #list == 0 then
        table.insert(lines, "No tasks registered.")
    else
        for _, t in ipairs(list) do
            table.insert(lines, string.format("[P%d] %s: %s%s",
                t.priority, t.name, t.state,
                (t.errorCount and t.errorCount > 0) and (" (err:" .. tostring(t.errorCount) .. ")") or ""
            ))
        end
    end
    return table.concat(lines, "\n")
end

function Forge:FormatErrorsSummary()
    local lines = {}
    local probeStr = self.DriftReport
        and string.format("Probe: %d OK | %d DRIFT", self.DriftReport.okCount or 0, #(self.DriftReport.issues or {}))
        or "Probe: Pending..."
    table.insert(lines, string.format("Groups: %d | %s", #self.Errors, probeStr))
    if #self.Errors == 0 then
        table.insert(lines, "No errors recorded.")
    else
        for i = 1, math.min(5, #self.Errors) do
            local e = self.Errors[i]
            local dec = e.decompiledSnippet and " [DEC]" or ""
            table.insert(lines, string.format("[%s x%d] %s%s: %s",
                tostring(e.severity), tonumber(e.count) or 1, tostring(e.source), dec, tostring(e.message):sub(1, 56)
            ))
        end
    end
    return table.concat(lines, "\n")
end

-- ==============================================================================
-- 7. BACKGROUND ARBITER & ONE-SHOT STARTUP DRIFT PROBE
-- ==============================================================================
task.spawn(function()
    while isAlive() do
        pcall(hookDiagnostics)
        pcall(arbiterTick)
        task.wait(0.25)
    end
end)

task.spawn(function()
    task.wait(6)
    if isAlive() then
        pcall(Forge.RunUpdateProbe, Forge, true)
    end
end)

getgenv()._PolarForgeCleanup = function()
    for id, t in pairs(Forge.Tasks) do
        releaseLeasesFor(id)
        if type(t.stop) == "function" then
            pcall(t.stop)
        end
    end
end

Polar.Forge = Forge
getgenv().PolarForge = Forge

return Forge
