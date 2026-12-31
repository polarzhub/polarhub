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
        travel = nil,
        combat = nil,
    },
    Modules = {},
    _contexts = setmetatable({}, { __mode = "k" }),
    _UIBindings = {},
    Errors = {},        -- ordered newest first (grouped entries)
    ErrorsBySig = {},   -- signature -> entry
    MaxErrorGroups = 60,
    DriftReport = nil,
    LastProbeAt = 0,
    _priorityOverrides = {},
    _conflictRequest = nil,
    _conflictQueue = {},
    _conflictSequence = 0,
    _conflictUI = nil,
    _oneShotPreemptions = {},
    _decompileCache = {}, -- scriptFullName -> snippet string
    _decompileInFlight = {},
    _lastHakiAttempt = 0,
    _lastWeaponAttempt = 0,
}

local Contracts = Polar.Contracts or getgenv().PolarContracts
if Contracts and type(Contracts.Providers) == "table" then
    Forge.Modules = Contracts.Providers
end

local RESOURCE_NAMES = { body = true, boat = true, travel = true, combat = true }
local AUX_NEED_NAMES = { haki = true, weapon = true }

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

local function conflictRequestIsValid(request)
    if type(request) ~= "table" then return false end
    if type(request.isValid) ~= "function" then return true end
    local ok, valid = pcall(request.isValid)
    return ok and valid == true
end

local function refreshConflictUI()
    local ui = Forge._conflictUI
    if not ui then return end
    local request = Forge._conflictRequest
    local visible = request ~= nil
    pcall(ui.section.Visible, ui.section, visible)
    pcall(ui.paragraph.Visible, ui.paragraph, visible)
    pcall(ui.accept.Visible, ui.accept, visible)
    pcall(ui.cancel.Visible, ui.cancel, visible)
    if not request then return end
    local left = math.max(0, math.ceil((request.expiresAt or os.clock()) - os.clock()))
    if request._lastDisplayedSeconds ~= left then
        request._lastDisplayedSeconds = left
        local resourceText = (#(request.resources or {}) > 0) and table.concat(request.resources, ", ") or "función Dojo"
        local body = string.format("Actual: %s\nSolicita: %s\nRecurso/modo: %s\nTiempo para decidir: %ds", request.incumbentName, request.requesterName, resourceText, left)
        pcall(ui.paragraph.Set, ui.paragraph, "Forge: cambio temporal", body)
        pcall(ui.accept.Set, ui.accept, request.acceptLabel or "Aceptar cambio una vez")
        pcall(ui.cancel.Set, ui.cancel, request.cancelLabel or "Mantener actual y cancelar")
    end
end

local function openNextConflictRequest()
    if Forge._conflictRequest then
        refreshConflictUI()
        return
    end
    while #Forge._conflictQueue > 0 do
        local request = table.remove(Forge._conflictQueue, 1)
        if conflictRequestIsValid(request) then
            request.expiresAt = os.clock() + 45
            Forge._conflictRequest = request
            notifyForge("Forge: decisión de cambio", string.format("%s pide los recursos/modo de %s. Abre Info y decide en 45 segundos.", request.requesterName, request.incumbentName), 45)
            break
        elseif type(request.onCancel) == "function" then
            pcall(request.onCancel, "stale")
        end
    end
    refreshConflictUI()
end

function Forge:AttachConflictUI(tab)
    if type(tab) ~= "table" or type(tab.AddSection) ~= "function"
        or type(tab.AddParagraph) ~= "function" or type(tab.AddButton) ~= "function" then
        return false, "info_tab_api_missing"
    end
    if self._conflictUI then return true end
    local ok, ui = pcall(function()
        local section = tab:AddSection("Cambio de tarea Forge")
        local paragraph = tab:AddParagraph({ Title = "Forge: cambio temporal", Text = "No hay solicitudes." })
        local accept = tab:AddButton({ Name = "Aceptar cambio una vez", Callback = function()
            self:ResolveConflictRequest(nil, true, "accepted")
        end })
        local cancel = tab:AddButton({ Name = "Mantener actual y cancelar", Callback = function()
            self:ResolveConflictRequest(nil, false, "user_cancel")
        end })
        return { section = section, paragraph = paragraph, accept = accept, cancel = cancel }
    end)
    if not ok or type(ui) ~= "table" then return false, "info_conflict_ui_failed" end
    self._conflictUI = ui
    refreshConflictUI()
    return true
end

function Forge:GetConflictRequest()
    return self._conflictRequest
end

function Forge:RequestConflict(spec)
    if type(spec) ~= "table" or type(spec.requesterId) ~= "string" or type(spec.incumbentId) ~= "string" then
        return false, "invalid_conflict_request"
    end
    local function sameRequest(request)
        return request and request.kind == spec.kind
            and request.requesterId == spec.requesterId
            and request.incumbentId == spec.incumbentId
            and request.requesterFeatureId == spec.requesterFeatureId
            and request.incumbentFeatureId == spec.incumbentFeatureId
    end
    if sameRequest(self._conflictRequest) then return true, self._conflictRequest end
    for _, queued in ipairs(self._conflictQueue) do
        if sameRequest(queued) then return true, queued end
    end
    self._conflictSequence += 1
    local request = {
        id = self._conflictSequence,
        kind = spec.kind or "task",
        requesterId = spec.requesterId,
        incumbentId = spec.incumbentId,
        requesterName = spec.requesterName or spec.requesterId,
        incumbentName = spec.incumbentName or spec.incumbentId,
        requesterFeatureId = spec.requesterFeatureId,
        incumbentFeatureId = spec.incumbentFeatureId,
        resources = type(spec.resources) == "table" and table.clone(spec.resources) or {},
        metadata = type(spec.metadata) == "table" and table.clone(spec.metadata) or {},
        acceptLabel = spec.acceptLabel,
        cancelLabel = spec.cancelLabel,
        isValid = spec.isValid,
        onAccept = spec.onAccept,
        onCancel = spec.onCancel,
        createdAt = os.clock(),
    }
    table.insert(self._conflictQueue, request)
    openNextConflictRequest()
    return true, request
end

function Forge:ResolveConflictRequest(requestId, accepted, reason)
    local request = self._conflictRequest
    if not request then return false, "no_conflict_request" end
    if requestId ~= nil and tonumber(requestId) ~= request.id then return false, "stale_conflict_request" end
    if not conflictRequestIsValid(request) then
        accepted = false
        reason = "stale"
    elseif os.clock() >= (request.expiresAt or math.huge) then
        accepted = false
        reason = "timeout"
    end
    self._conflictRequest = nil
    if accepted then
        if type(request.onAccept) == "function" then
            local ok, err = pcall(request.onAccept, request)
            if not ok then
                notifyForge("Forge switch failed", tostring(err), 5)
                if type(request.onCancel) == "function" then pcall(request.onCancel, "accept_failed") end
            end
        end
    elseif type(request.onCancel) == "function" then
        pcall(request.onCancel, reason or "user_cancel")
    end
    if reason == "timeout" then
        notifyForge("Forge request expired", string.format("%s keeps its resources; %s was canceled.", request.incumbentName, request.requesterName), 5)
    elseif reason == "user_cancel" then
        notifyForge("Forge request canceled", string.format("%s keeps its resources; %s was canceled.", request.incumbentName, request.requesterName), 4)
    end
    openNextConflictRequest()
    return true
end

local function setFeatureEnabled(feature, enabled)
    if not feature then return false end
    if not enabled and type(feature.onDisable) == "function" then
        local ok = pcall(feature.onDisable, feature)
        if ok then return true end
    elseif enabled and type(feature.onEnable) == "function" then
        local ok = pcall(feature.onEnable, feature)
        if ok then return true end
    end
    local binding = feature.config and feature.config.enabled
    if type(binding) == "table" and type(binding.target) == "table" and type(binding.key) == "string" then
        binding.target[binding.key] = enabled == true
    end
    local control = feature.control or (feature.ui and feature.ui.control)
    if control and type(control.Set) == "function" then pcall(control.Set, control, enabled == true, true) end
    return true
end

function Forge:RequestFeatureSwitch(parentId, requesterFeatureId, incumbentFeatureId, options)
    options = type(options) == "table" and options or {}
    local features = Contracts and Contracts.Features
    local requester = features and features[requesterFeatureId]
    local incumbent = features and features[incumbentFeatureId]
    if not requester or not incumbent or requester.parentId ~= parentId or incumbent.parentId ~= parentId
        or requester.group ~= incumbent.group then
        return false, "feature_switch_contract_mismatch"
    end
    local requesterEnabled = requester.config.enabled.target[requester.config.enabled.key] == true
    local incumbentEnabled = incumbent.config.enabled.target[incumbent.config.enabled.key] == true
    if not requesterEnabled or not incumbentEnabled then return false, "feature_switch_not_needed" end
    local parentTask = self.Tasks[parentId]
    if not parentTask then return false, "feature_parent_task_missing" end
    local req = requester.config.enabled
    local old = incumbent.config.enabled
    return self:RequestConflict({
        kind = "feature",
        requesterId = parentId,
        incumbentId = parentId,
        requesterFeatureId = requesterFeatureId,
        incumbentFeatureId = incumbentFeatureId,
        requesterName = requester.name,
        incumbentName = incumbent.name,
        resources = options.resources or { "Dojo route" },
        acceptLabel = options.acceptLabel or "Cambiar a la nueva función",
        cancelLabel = options.cancelLabel or "Mantener la actual",
        metadata = {
            parentId = parentId,
            requesterFeatureId = requesterFeatureId,
            incumbentFeatureId = incumbentFeatureId,
            requesterKey = req.key,
            incumbentKey = old.key,
        },
        isValid = function()
            return req.target[req.key] == true and old.target[old.key] == true
        end,
        onAccept = function()
            setFeatureEnabled(incumbent, false)
        end,
        onCancel = function(why)
            if why == "timeout" or why == "user_cancel" or why == "accept_failed" then
                setFeatureEnabled(requester, false)
            end
        end,
    })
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
    local debugInfo = debug.info :: any
    local ok, src, line, name = pcall(function() return debugInfo(fnOrLevel, "sln") end)
    if ok then
        info.source = src and redactSecrets(tostring(src)) or "?"
        info.line = line
        info.name = (name and name ~= "") and tostring(name) or "<anon>"
    end
    local fn = nil
    if type(fnOrLevel) == "function" then
        fn = fnOrLevel
    else
        local okF, f = pcall(function() return debugInfo(fnOrLevel, "f") end)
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
    for resource, owner in pairs(Forge.Leases) do
        if owner == taskId then Forge.Leases[resource] = nil end
    end
end

function Forge:GetCurrentContext()
    local thread = coroutine.running()
    return thread and self._contexts[thread] or nil
end

function Forge:Owns(taskId, resource)
    if resource then return self.Leases[resource] == taskId end
    local taskObj = self.Tasks[taskId]
    return taskObj ~= nil and taskObj.state == "RUNNING"
end

function Forge:RegisterModule(id, module, methods)
    assert(type(id) == "string" and id ~= "", "Forge:RegisterModule requires an id")
    assert(type(module) == "table", "Forge:RegisterModule requires a module table")
    if Contracts and type(Contracts.RegisterProvider) == "function" then
        local discovery = type(methods) ~= "table" or next(methods) == nil
        return Contracts:RegisterProvider(id, module, methods or {}, {
            source = "Forge:RegisterModule",
            discoverPublicMethods = discovery,
            defaultStyle = "colon",
        })
    end
    local verified = {}
    if type(methods) == "table" then
        for _, name in ipairs(methods) do
            assert(type(module[name]) == "function", "Module " .. id .. " is missing " .. tostring(name))
            verified[name] = { style = "colon" }
        end
    end
    self.Modules[id] = { id = id, module = module, methods = verified, resource = RESOURCE_NAMES[id] and id or nil }
    return true
end

function Forge:BindUI(control, spec)
    if type(control) ~= "table" or type(spec) ~= "table" then return false end
    local functionId = spec.functionId or spec.contractId
    if functionId and Contracts and type(Contracts.BindUI) == "function" then
        if not Contracts.Functions[functionId] then
            Contracts:EnsureForgeTask({ id = functionId, name = functionId, category = "UI" })
        end
        local ok = Contracts:BindUI(functionId, control, spec)
        if ok then return true end
    end
    for _, binding in ipairs(self._UIBindings) do
        if binding.control == control then
            binding.visibleWhen = spec.visibleWhen
            binding.enabledWhen = spec.enabledWhen
            binding.lastVisible = nil
            binding.lastEnabled = nil
            return true
        end
    end
    table.insert(self._UIBindings, { control = control, visibleWhen = spec.visibleWhen, enabledWhen = spec.enabledWhen, lastVisible = nil, lastEnabled = nil })
    return true
end

function Forge:RefreshUIBindings()
    if Contracts and type(Contracts.RefreshUIBindings) == "function" then
        pcall(Contracts.RefreshUIBindings, Contracts)
    end
    for i = #self._UIBindings, 1, -1 do
        local binding = self._UIBindings[i]
        local instance = binding.control and binding.control.Instance
        if instance and typeof(instance) == "Instance" and instance.Parent == nil then
            table.remove(self._UIBindings, i)
        else
        local visible = true
        if type(binding.visibleWhen) == "function" then
            local ok, value = pcall(binding.visibleWhen)
            visible = ok and value == true
        end
        if visible ~= binding.lastVisible then
            local control = binding.control
            local ok = false
            if type(control.Visible) == "function" then
                ok = pcall(control.Visible, control, visible)
            end
            if ok then binding.lastVisible = visible end
        end
        if type(binding.enabledWhen) == "function" then
            local ok, value = pcall(binding.enabledWhen)
            local enabled = ok and value == true
            if enabled ~= binding.lastEnabled and type(binding.control.SetEnabled) == "function" then
                local setOk = pcall(binding.control.SetEnabled, binding.control, enabled)
                if setOk then binding.lastEnabled = enabled end
            end
        end
        end
    end
end

local function effectiveNeeds(taskObj)
    local needs = taskObj.needs
    if type(needs) == "function" then
        local ok, value = pcall(needs)
        if not ok or type(value) ~= "table" then return nil end
        needs = value
    end
    return type(needs) == "table" and needs or {}
end

local function makeTaskContext(taskObj, generation, persistent)
    local contextGeneration = persistent and taskObj._lifecycleGeneration or generation
    local ctx = { id = taskObj.id, name = taskObj.name, generation = contextGeneration, forge = Forge, persistent = persistent == true }
    function ctx:IsCurrent()
        local generationCurrent = persistent
            and taskObj._lifecycleGeneration == contextGeneration
            or (not persistent and taskObj._generation == generation)
        if not generationCurrent or taskObj.state ~= "RUNNING" then return false end
        local needs = taskObj._effectiveNeeds or {}
        for resource, requested in pairs(needs) do
            if RESOURCE_NAMES[resource] and requested == true and Forge.Leases[resource] ~= taskObj.id then return false end
        end
        return true
    end
    function ctx:Owns(resource)
        return self:IsCurrent() and Forge.Leases[resource] == taskObj.id
    end
    function ctx:Wait(seconds)
        task.wait(math.max(0, tonumber(seconds) or 0))
        return self:IsCurrent()
    end
    function ctx:Guard(fn)
        if type(fn) ~= "function" then return nil end
        local expectedGeneration = contextGeneration
        return function(...)
            local current = persistent and taskObj._lifecycleGeneration == expectedGeneration or (not persistent and taskObj._generation == expectedGeneration)
            if not current or not self:IsCurrent() then return false, "stale_context" end
            return fn(...)
        end
    end
    function ctx:Connect(signal, fn)
        if not self:IsCurrent() or type(fn) ~= "function" or not signal or type(signal.Connect) ~= "function" then
            return nil, "invalid_connection"
        end
        local callbackContext = makeTaskContext(taskObj, taskObj._generation, true)
        local guarded = callbackContext:Guard(function(...)
            local thread = coroutine.running()
            local previous = Forge._contexts[thread]
            taskObj._threads = taskObj._threads or {}
            taskObj._threads[thread] = true
            Forge._contexts[thread] = callbackContext
            local results = table.pack(pcall(fn, ...))
            Forge._contexts[thread] = previous
            if taskObj._threads then taskObj._threads[thread] = nil end
            if not results[1] then
                if callbackContext:IsCurrent() then Forge:ReportError("Forge:" .. self.id .. ".connection", results[2], { category = "ForgeTask", severity = "ERROR" }) end
                return false, results[2]
            end
            return table.unpack(results, 2, results.n)
        end)
        local ok, connection = pcall(signal.Connect, signal, guarded)
        if not ok then return nil, connection end
        taskObj._connections = taskObj._connections or {}
        taskObj._connections[connection] = true
        return connection
    end
    function ctx:ConfigWrite(target, key, value)
        if not self:IsCurrent() or type(target) ~= "table" then return false, "stale_context" end
        taskObj._configWrites = taskObj._configWrites or {}
        table.insert(taskObj._configWrites, { target = target, key = key, before = target[key], written = value, generation = generation })
        target[key] = value
        return true
    end
    function ctx:Use(moduleId, methodName, ...)
        if not self:IsCurrent() then return false, "stale_context" end
        local contract = taskObj.contract
        if contract and contract.registration == "explicit" then
            local allowed = false
            for key, value in pairs(contract.providers or {}) do
                local providerId = type(key) == "number" and value or key
                local methods = nil
                if type(key) ~= "number" then methods = value end
                if providerId == moduleId then
                    if type(methods) == "string" then
                        allowed = methods == methodName
                    elseif type(methods) ~= "table" then allowed = true
                    else
                        for methodKey, methodValue in pairs(methods) do
                            local declared = type(methodKey) == "number" and methodValue or (methodValue == true and methodKey or nil)
                            if declared == methodName then
                                allowed = true
                                break
                            end
                        end
                    end
                    break
                end
            end
            if not allowed then return false, "capability_not_declared" end
        end
        if Contracts and type(Contracts.InvokeProvider) == "function" and Contracts:GetProvider(moduleId) then
            return Contracts:InvokeProvider(self, moduleId, methodName, ...)
        end
        local provider = Forge.Modules[moduleId]
        if not provider or (next(provider.methods) ~= nil and not provider.methods[methodName]) then
            return false, "capability_unavailable"
        end
        if provider.resource and not self:Owns(provider.resource) then
            return false, "resource_not_owned"
        end
        local fn = provider.module[methodName]
        if type(fn) ~= "function" then return false, "capability_unavailable" end
        local args = { ... }
        local last = args[#args]
        if type(last) == "table" then
            local opts = table.clone(last)
            opts.context = self
            opts.owner = self.id
            args[#args] = opts
        end
        local results = table.pack(pcall(fn, provider.module, table.unpack(args)))
        if not self:IsCurrent() then return false, "stale_context" end
        return table.unpack(results, 1, results.n)
    end
    function ctx:Spawn(fn, ...)
        if type(fn) ~= "function" or not self:IsCurrent() then return nil end
        local args = table.pack(...)
        local childContext = makeTaskContext(taskObj, taskObj._generation, true)
        return task.spawn(function()
            if not childContext:IsCurrent() then return end
            local thread = coroutine.running()
            taskObj._threads = taskObj._threads or {}
            taskObj._threads[thread] = true
            Forge._contexts[thread] = childContext
            local ok, err = xpcall(function() return fn(childContext, table.unpack(args, 1, args.n)) end, debug.traceback)
            Forge._contexts[thread] = nil
            if taskObj._threads then taskObj._threads[thread] = nil end
            if not ok and childContext:IsCurrent() then Forge:ReportError("Forge:" .. self.id .. ".spawn", err, { category = "ForgeTask", severity = "ERROR" }) end
        end)
    end
    function ctx:MoveTo(target, opts)
        if not self:Owns("travel") then return false, "resource_not_owned" end
        local teleport = Polar.Teleport or getgenv().PolarTeleport
        if not teleport or type(teleport.To) ~= "function" then return false, "teleport_unavailable" end
        opts = type(opts) == "table" and table.clone(opts) or {}
        opts.context = self
        return teleport:To(target, opts)
    end
    return ctx
end

function Forge:RunTaskCallback(id, fn, ...)
    local taskObj = self.Tasks[id]
    if not taskObj or taskObj.state ~= "RUNNING" or type(fn) ~= "function" then return nil, "task_not_running" end
    local ctx = makeTaskContext(taskObj, taskObj._generation, true)
    if not ctx:IsCurrent() then return nil, "stale_context" end
    local args = table.pack(...)
    return task.spawn(function()
        local thread = coroutine.running()
        taskObj._threads = taskObj._threads or {}
        taskObj._threads[thread] = true
        Forge._contexts[thread] = ctx
        local ok, err = xpcall(function() return fn(ctx, table.unpack(args, 1, args.n)) end, debug.traceback)
        Forge._contexts[thread] = nil
        if taskObj._threads then taskObj._threads[thread] = nil end
        if not ok and ctx:IsCurrent() then Forge:ReportError("Forge:" .. id .. ".callback", err, { category = "ForgeTask", severity = "ERROR" }) end
    end)
end

local function releaseTaskOwnedWork(taskObj, reason)
    for connection in pairs(taskObj._connections or {}) do
        pcall(function() connection:Disconnect() end)
    end
    taskObj._connections = {}
    for thread in pairs(taskObj._threads or {}) do
        if thread ~= coroutine.running() and type(task.cancel) == "function" then pcall(task.cancel, thread) end
    end
    taskObj._threads = {}
    for i = #(taskObj._configWrites or {}), 1, -1 do
        local write = taskObj._configWrites[i]
        if write.target and write.target[write.key] == write.written then
            write.target[write.key] = write.before
        end
    end
    taskObj._configWrites = {}
end

local function invalidateTask(taskObj, reason)
    taskObj._generation = (taskObj._generation or 0) + 1
    taskObj._lifecycleGeneration = (taskObj._lifecycleGeneration or 0) + 1
    taskObj._cancelReason = reason
    releaseTaskOwnedWork(taskObj, reason)
    if Contracts and type(Contracts.CancelOwner) == "function" then
        pcall(Contracts.CancelOwner, Contracts, taskObj.id, reason)
    end
    if Polar.Teleport and type(Polar.Teleport.CancelOwner) == "function" then
        pcall(Polar.Teleport.CancelOwner, Polar.Teleport, taskObj.id)
    end
    if Polar.Travel and type(Polar.Travel.CancelOwner) == "function" then
        pcall(Polar.Travel.CancelOwner, Polar.Travel, taskObj.id)
    end
end

local callTaskHook

local function sameNeeds(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return false end
    for key, value in pairs(a) do
        if b[key] ~= value then return false end
    end
    for key, value in pairs(b) do
        if a[key] ~= value then return false end
    end
    return true
end

local function releaseTask(taskObj, reason, invokeStop, status)
    local wasActive = taskObj.state == "RUNNING" or taskObj._hasYielded == true
    if wasActive then invalidateTask(taskObj, reason) end
    releaseLeasesFor(taskObj.id)
    taskObj._effectiveNeeds = {}
    taskObj._resourceWaitStartedAt = nil
    if invokeStop and wasActive then
        callTaskHook(taskObj, "stop", reason)
    elseif wasActive then
        callTaskHook(taskObj, "onSuspend", reason)
    end
    taskObj._hasYielded = false
    taskObj.state = status or "IDLE"
end

local function startTaskStep(taskObj, now)
    if type(taskObj.step) ~= "function" or taskObj._stepRunning then return end
    if (now - (taskObj.lastRunAt or 0)) < (taskObj.interval or 0.25) then return end

    taskObj.lastRunAt = now
    taskObj.runCount = (taskObj.runCount or 0) + 1
    taskObj._generation = (taskObj._generation or 0) + 1
    local generation = taskObj._generation
    local ctx = makeTaskContext(taskObj, generation)
    taskObj._stepRunning = true
    taskObj._stepGeneration = generation
    taskObj._stepStartedAt = now

    task.delay(math.max(1, tonumber(taskObj.maxStepSeconds) or 180), function()
        if taskObj._stepGeneration == generation and taskObj._stepRunning and taskObj._generation == generation then
            releaseTask(taskObj, "step_timeout", true, "STUCK")
            notifyForge("Forge Step Timeout", string.format("%s exceeded %.0fs and was stopped. Resume it after the old operation exits.", taskObj.name, taskObj.maxStepSeconds or 180), 5)
        end
    end)

    task.spawn(function()
        local thread = coroutine.running()
        Forge._contexts[thread] = ctx
        if ctx:IsCurrent() then
            callTaskHook(taskObj, "step", ctx)
        end
        Forge._contexts[thread] = nil
        if taskObj._stepGeneration == generation then
            taskObj._stepRunning = false
            taskObj._stepGeneration = nil
            taskObj._stepStartedAt = nil
        end
    end)
end

callTaskHook = function(taskObj, hookName, ...)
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
            invalidateTask(taskObj, "quarantined")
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

function Forge:YieldForExternalTravel(owner)
    if type(owner) ~= "string" or owner == "" then return false end
    for id, taskObj in pairs(self.Tasks) do
        local ownsMovement = self.Leases.body == id or self.Leases.travel == id or self.Leases.combat == id
        if ownsMovement and taskObj.state == "RUNNING" then
            invalidateTask(taskObj, "external_travel")
            taskObj._effectiveNeeds = {}
            taskObj._hasYielded = true
            callTaskHook(taskObj, "onYield", owner)
            taskObj.state = "PAUSED"
            releaseLeasesFor(id)
        end
    end
    self.Leases.body = owner
    self.Leases.travel = owner
    self.Leases.combat = owner
    return true
end

function Forge:Register(spec)
    assert(type(spec) == "table" and type(spec.id) == "string" and spec.id ~= "", "Forge:Register requires spec.id")
    local id = spec.id
    local contract = nil
    if Contracts and type(Contracts.EnsureForgeTask) == "function" then
        local contractErr
        contract, contractErr = Contracts:EnsureForgeTask(spec)
        assert(contract ~= nil, "Forge contract rejected " .. id .. ": " .. tostring(contractErr))
    end
    local previous = self.Tasks[id]
    if previous then
        invalidateTask(previous, "replaced")
        releaseLeasesFor(id)
        callTaskHook(previous, "stop", "replaced")
    end
    local prio = tonumber(self._priorityOverrides[id]) or tonumber(spec.priority) or 20
    local obj = {
        id = id,
        name = spec.name or id,
        contract = contract,
        contractId = contract and contract.id or id,
        category = spec.category or "General",
        seas = spec.seas,
        priority = prio,
        defaultPriority = tonumber(spec.priority) or 20,
        needs = type(spec.needs) == "function" and spec.needs or (type(spec.needs) == "table" and spec.needs or {}),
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
        onSuspend = spec.onSuspend,
        state = "IDLE",
        pausedUntil = 0,
        quarantineUntil = 0,
        errorCount = 0,
        consecutiveErrors = 0,
        lastError = nil,
        lastRunAt = 0,
        runCount = 0,
        _hasYielded = false,
        _generation = 0,
        _lifecycleGeneration = 0,
        _stepRunning = false,
        _effectiveNeeds = {},
        _resourceWaitStartedAt = nil,
        maxResourceWaitSeconds = math.max(1, tonumber(spec.maxResourceWaitSeconds)
            or (contract and tonumber(contract.forge.maxResourceWaitSeconds)) or 900),
        maxDependencyWaitSeconds = math.max(1, tonumber(spec.maxDependencyWaitSeconds)
            or (contract and tonumber(contract.forge.maxDependencyWaitSeconds)) or 900),
        maxStepSeconds = math.max(1, tonumber(spec.maxStepSeconds)
            or (contract and tonumber(contract.forge.maxStepSeconds)) or 180),
        _connections = {},
        _threads = {},
        _configWrites = {},
    }
    self.Tasks[id] = obj
    return obj
end

function Forge:RegisterFunction(spec)
    assert(type(spec) == "table", "Forge:RegisterFunction requires a contract spec")
    assert(type(spec.id) == "string" and type(spec.run or spec.step) == "function", "Function contract requires id and run(ctx)")
    local forgeSpec = type(spec.forge) == "table" and spec.forge or {}
    local lifecycle = type(spec.lifecycle) == "table" and spec.lifecycle or {}
    local availability = type(spec.availability) == "table" and spec.availability or {}
    return self:Register({
        id = spec.id,
        name = spec.name or spec.id,
        category = spec.kind or "Function",
        module = spec.module,
        priority = forgeSpec.priority,
        needs = forgeSpec.resources or forgeSpec.needs or {},
        requires = forgeSpec.requires,
        seas = forgeSpec.seas,
        interval = forgeSpec.interval or spec.interval,
        maxErrors = forgeSpec.maxErrors,
        cooldownSec = forgeSpec.cooldownSec,
        maxStepSeconds = forgeSpec.maxStepSeconds,
        maxResourceWaitSeconds = forgeSpec.maxResourceWaitSeconds,
        maxDependencyWaitSeconds = forgeSpec.maxDependencyWaitSeconds,
        dependsOn = spec.dependsOn,
        providers = spec.providers or spec.capabilities,
        contract = spec,
        isEnabled = spec.isEnabled or availability.enabled,
        when = spec.when or availability.when,
        step = spec.run or spec.step,
        stop = lifecycle.stop or spec.stop,
        onYield = lifecycle.onYield or spec.onYield,
        onSuspend = lifecycle.onSuspend or spec.onSuspend,
        onResume = lifecycle.onResume or spec.onResume,
    })
end

function Forge:CancelTask(id, reason)
    local taskObj = self.Tasks[id]
    if not taskObj then return false end
    invalidateTask(taskObj, reason or "cancelled")
    releaseLeasesFor(id)
    if taskObj.state == "RUNNING" or taskObj._hasYielded then
        callTaskHook(taskObj, "stop", reason or "cancelled")
    end
    taskObj._hasYielded = false
    taskObj.state = "IDLE"
    return true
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
    invalidateTask(t, "paused")
    t.pausedUntil = os.clock() + (tonumber(seconds) or 600)
    t.state = "PAUSED"
    releaseLeasesFor(id)
    callTaskHook(t, "stop")
    return true
end

function Forge:ResumeTask(id)
    local t = self.Tasks[id]
    if not t then return false end
    if t._stepRunning then return false, "step_still_running" end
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
local function taskCurrentlyEnabled(taskObj)
    if not taskObj then return false end
    if type(taskObj.isEnabled) ~= "function" then return true end
    local ok, value = pcall(taskObj.isEnabled)
    return ok and value == true
end

local function updateTaskEnabledEdge(taskObj, enabled)
    enabled = enabled == true
    taskObj._newlyEnabled = enabled and taskObj._lastEnabled == false
    taskObj._lastEnabled = enabled
end

local function disableTaskAfterConflict(taskObj)
    if not taskObj then return end
    taskObj._switchDeclined = true
    local contract = taskObj.contract
    local config = contract and contract.config and contract.config.enabled
    if type(config) == "table" and type(config.target) == "table" and type(config.key) == "string" then
        config.target[config.key] = false
    end
    local control = contract and contract.ui and contract.ui.control
    if control and type(control.Set) == "function" then
        task.spawn(function()
            pcall(control.Set, control, false, true)
        end)
    end
end

local function requestTaskSwitch(requester, incumbent, resources)
    local resourceNames = {}
    for resource in pairs(resources) do table.insert(resourceNames, resource) end
    table.sort(resourceNames)
    local requestRef
    local ok, request = Forge:RequestConflict({
        kind = "task",
        requesterId = requester.id,
        incumbentId = incumbent.id,
        requesterName = requester.name,
        incumbentName = incumbent.name,
        resources = resourceNames,
        isValid = function()
            local currentRequester = Forge.Tasks[requester.id]
            if currentRequester ~= requester or not taskCurrentlyEnabled(currentRequester) then return false end
            for _, resource in ipairs(resourceNames) do
                local ownerId = Forge.Leases[resource]
                local currentIncumbent = ownerId and Forge.Tasks[ownerId] or nil
                if currentIncumbent and currentIncumbent ~= requester and currentIncumbent.state == "RUNNING" then
                    if requestRef then
                        requestRef.incumbentId = currentIncumbent.id
                        requestRef.incumbentName = currentIncumbent.name
                    end
                    return true
                end
            end
            return false
        end,
        onAccept = function()
            local currentIncumbentId = requestRef and requestRef.incumbentId or incumbent.id
            Forge._oneShotPreemptions[requester.id] = {
                incumbentId = currentIncumbentId,
                resources = table.clone(resources),
                acceptedAt = os.clock(),
            }
        end,
        onCancel = function(reason)
            if reason == "timeout" or reason == "user_cancel" or reason == "accept_failed" then
                disableTaskAfterConflict(requester)
            end
        end,
    })
    requestRef = request
    return ok, request
end

local function expireOrRefreshConflictRequests(now)
    local request = Forge._conflictRequest
    if request then
        if not conflictRequestIsValid(request) then
            Forge:ResolveConflictRequest(request.id, false, "stale")
        elseif now >= (request.expiresAt or math.huge) then
            Forge:ResolveConflictRequest(request.id, false, "timeout")
        else
            refreshConflictUI()
        end
    elseif #Forge._conflictQueue > 0 then
        openNextConflictRequest()
    end
    for requesterId, grant in pairs(Forge._oneShotPreemptions) do
        local requester = Forge.Tasks[requesterId]
        if not requester or requester._lastEnabled == false then
            Forge._oneShotPreemptions[requesterId] = nil
        elseif type(grant) ~= "table" or type(grant.resources) ~= "table" then
            Forge._oneShotPreemptions[requesterId] = nil
        elseif type(requester._requestedNeeds) == "table" then
            local stillNeedsResource = false
            for resource in pairs(grant.resources) do
                if requester._requestedNeeds[resource] == true then
                    stillNeedsResource = true
                    break
                end
            end
            if not stillNeedsResource then Forge._oneShotPreemptions[requesterId] = nil end
        end
    end
end

local function arbiterTick()
    local now = os.clock()
    expireOrRefreshConflictRequests(now)
    pcall(Forge.RefreshUIBindings, Forge)
    local candidates = {}

    for _, t in pairs(Forge.Tasks) do
        local policyAllowed, policyReason, policyTerminal = true, nil, false
        if Contracts and t.contract and t.state ~= "STUCK" and t.state ~= "WAIT_TIMEOUT" then
            policyAllowed, policyReason, policyTerminal = Contracts:EvaluateFunction(t.id)
        end
        if t._switchDeclined then
            local enabled = taskCurrentlyEnabled(t)
            updateTaskEnabledEdge(t, enabled)
            if not enabled then t._switchDeclined = false end
            releaseTask(t, "switch_declined", true, enabled and "WAITING_APPROVAL" or "IDLE")
        elseif not policyAllowed then
            t._waitingReason = policyReason
            if Contracts then pcall(Contracts.HandleBlock, Contracts, t.id, policyReason) end
            local stillEnabled = true
            if type(t.isEnabled) == "function" then
                local okEnabled, valueEnabled = pcall(t.isEnabled)
                stillEnabled = okEnabled and valueEnabled == true
            end
            releaseTask(t, policyReason or "contract_blocked", policyTerminal == true, stillEnabled and "WATCHING" or "IDLE")
        elseif t.state == "STUCK" then
            local enabled = true
            if type(t.isEnabled) == "function" then
                local okEnabled, valueEnabled = pcall(t.isEnabled)
                enabled = okEnabled and valueEnabled == true
            end
            if not enabled and not t._stepRunning then
                updateTaskEnabledEdge(t, false)
                t.state = "IDLE"
            else
                updateTaskEnabledEdge(t, enabled)
                releaseLeasesFor(t.id)
            end
        elseif t.state == "WAIT_TIMEOUT" then
            local enabled = true
            if type(t.isEnabled) == "function" then
                local okEnabled, valueEnabled = pcall(t.isEnabled)
                enabled = okEnabled and valueEnabled == true
            end
            if not enabled then
                updateTaskEnabledEdge(t, false)
                t.state = "IDLE"
                t._resourceWaitStartedAt = nil
                t._dependencyWaitStartedAt = nil
            else
                releaseLeasesFor(t.id)
            end
        elseif not isTaskAllowedInSea(t) then
            releaseTask(t, "sea_changed", true, "SLEEP_SEA")
            t.state = "SLEEP_SEA"
        elseif now < (t.quarantineUntil or 0) then
            if t.state ~= "QUARANTINE" then invalidateTask(t, "quarantined") end
            t.state = "QUARANTINE"
            releaseLeasesFor(t.id)
        elseif now < (t.pausedUntil or 0) then
            if t.state ~= "PAUSED" then invalidateTask(t, "paused") end
            t.state = "PAUSED"
            releaseLeasesFor(t.id)
        else
            if Contracts and t.contract then pcall(Contracts.ClearBlock, Contracts, t.id) end
            local enabled = true
            if type(t.isEnabled) == "function" then
                local okE, resE = pcall(t.isEnabled)
                enabled = okE and (resE == true)
                updateTaskEnabledEdge(t, enabled)
            else
                updateTaskEnabledEdge(t, false)
            end
            if not enabled then
                releaseTask(t, "disabled", true, "IDLE")
            else
                local ready = true
                if type(t.when) == "function" then
                    local okW, resW = pcall(t.when)
                    ready = okW and (resW == true)
                end
                if not ready then
                    t._dependencyWaitStartedAt = nil
                    releaseTask(t, "conditions_not_met", false, "WATCHING")
                else
                    local contractReady, contractReason = true, nil
                    if Contracts and t.contract then
                        contractReady, contractReason = Contracts:CheckDependencies(t.id)
                        if contractReady then contractReady, contractReason = Contracts:CheckRequirements(t.id) end
                    end
                    if not contractReady then
                        t._waitingReason = contractReason
                        t._dependencyWaitStartedAt = t._dependencyWaitStartedAt or now
                        local dependencyLimit = tonumber(t.maxDependencyWaitSeconds) or 900
                        if dependencyLimit > 0 and (now - t._dependencyWaitStartedAt) >= dependencyLimit then
                            releaseTask(t, "dependency_wait_timeout", true, "WAIT_TIMEOUT")
                            notifyForge("Forge Dependency Timeout", string.format("%s waited %.0fs for %s and was stopped.", t.name, dependencyLimit, tostring(contractReason)), 5)
                        else
                            releaseTask(t, "contract_wait", false, "WATCHING")
                        end
                    else
                    t._dependencyWaitStartedAt = nil
                    t._waitingReason = nil
                    local needs = effectiveNeeds(t)
                    if needs == nil then
                        releaseTask(t, "invalid_resource_claim", false, "ERROR")
                        Forge:ReportError("Forge:" .. t.id .. ".needs", "needs(ctx) must return a table", { category = "ForgeTask", severity = "ERROR" })
                    else
                        local invalidResource = nil
                        for resource, value in pairs(needs) do
                            if value == true and not RESOURCE_NAMES[resource] and not AUX_NEED_NAMES[resource] then
                                invalidResource = resource
                                break
                            end
                        end
                        if invalidResource then
                            releaseTask(t, "unknown_resource", false, "ERROR")
                            Forge:ReportError("Forge:" .. t.id .. ".needs", "Unknown resource claim: " .. tostring(invalidResource), { category = "ForgeTask", severity = "ERROR" })
                        else
                            if not sameNeeds(t._requestedNeeds or {}, needs) then
                                if t.state == "RUNNING" then
                                    invalidateTask(t, "resource_claim_changed")
                                    callTaskHook(t, "onSuspend", "resource_claim_changed")
                                    t._hasYielded = true
                                    t.state = "PAUSED"
                                end
                                releaseLeasesFor(t.id)
                            end
                            t._requestedNeeds = needs
                            table.insert(candidates, { task = t, needs = needs })
                        end
                    end
                    end
                end
            end
        end
    end

    -- A newly enabled task asks before preempting a task that already owns a
    -- live lease. The incumbent keeps its normal scheduler lane until approval.
    for _, entry in ipairs(candidates) do
        local requester = entry.task
        if requester._newlyEnabled then
            local incumbent, contested = nil, {}
            for resource, wanted in pairs(entry.needs) do
                local ownerId = wanted == true and Forge.Leases[resource] or nil
                local owner = ownerId and Forge.Tasks[ownerId] or nil
                if owner and owner ~= requester and owner.state == "RUNNING" then
                    incumbent = owner
                    contested[resource] = true
                    break
                end
            end
            if incumbent then requestTaskSwitch(requester, incumbent, contested) end
            requester._newlyEnabled = false
        end
    end

    table.sort(candidates, function(a, b)
        local function effectivePriority(taskObj)
            local priority = tonumber(taskObj.priority) or 20
            local grant = Forge._oneShotPreemptions[taskObj.id]
            if grant then
                local incumbent = Forge.Tasks[grant.incumbentId]
                if incumbent then priority = math.max(priority, (tonumber(incumbent.priority) or 20) + 0.1) end
            end
            local function applyRequest(request)
                if request and request.kind == "task" then
                    if taskObj.id == request.requesterId then
                        local incumbent = Forge.Tasks[request.incumbentId]
                        if incumbent then priority = math.min(priority, (tonumber(incumbent.priority) or 20) - 0.1) end
                    elseif request == Forge._conflictRequest and taskObj.id == request.incumbentId then
                        priority = 101
                    end
                end
            end
            applyRequest(Forge._conflictRequest)
            for _, queued in ipairs(Forge._conflictQueue) do applyRequest(queued) end
            return priority
        end
        local aPriority, bPriority = effectivePriority(a.task), effectivePriority(b.task)
        if aPriority ~= bPriority then return aPriority > bPriority end
        return a.task.id < b.task.id
    end)

    local grants = {}
    local owners = {}
    local travel = Polar.Travel or getgenv().PolarTravel
    local externalTravelOwner = travel and travel._activeOwner
    local externalTravelTask = externalTravelOwner and Forge.Tasks[externalTravelOwner]
    local hasExternalTravel = externalTravelOwner ~= nil
        and (not externalTravelTask or externalTravelTask.state ~= "RUNNING" or Forge.Leases.travel ~= externalTravelOwner)
    if hasExternalTravel then
        owners.body = externalTravelOwner
        owners.travel = externalTravelOwner
        owners.combat = externalTravelOwner
    end
    for _, entry in ipairs(candidates) do
        local t = entry.task
        local blockedBy = nil
        for resource, wanted in pairs(entry.needs) do
            if wanted == true and owners[resource] then
                blockedBy = owners[resource]
                break
            end
        end
        if not blockedBy then
            grants[t.id] = entry
            for resource, wanted in pairs(entry.needs) do
                if wanted == true then owners[resource] = t.id end
            end
        else
            t._blockedBy = blockedBy
        end
    end

    -- Released leases are stored as nil, which removes their keys from the table.
    -- Iterate the canonical resource set or the first released lease would leave
    -- the table empty and no task context could ever become current again.
    for resource in pairs(RESOURCE_NAMES) do
        Forge.Leases[resource] = owners[resource]
    end
    for _, entry in ipairs(candidates) do
        local t = entry.task
        local grant = grants[t.id]
        if grant then
            local resumed = t.state ~= "RUNNING"
            if resumed then
                if t.state == "PAUSED" and t._hasYielded then
                    t._generation = (t._generation or 0) + 1
                    t._hasYielded = false
                    callTaskHook(t, "onResume")
                end
                t.state = "RUNNING"
            end
            t._effectiveNeeds = entry.needs
            t._blockedBy = nil
            t._resourceWaitStartedAt = nil
            local oneShot = Forge._oneShotPreemptions[t.id]
            if oneShot then oneShot.granted = true end
            if entry.needs.haki then pcall(ensureHakiActive) end
            if entry.needs.weapon then pcall(ensureWeaponEquipped, entry.needs.weapon) end
            startTaskStep(t, now)
        else
            local previousState = t.state
            t._resourceWaitStartedAt = t._resourceWaitStartedAt or now
            if previousState == "RUNNING" or (previousState ~= "PAUSED" and previousState ~= "WATCHING") then
                invalidateTask(t, "resource_conflict")
                t._hasYielded = true
                t._effectiveNeeds = {}
                callTaskHook(t, "onYield", t._blockedBy)
            end
            t.state = "PAUSED"
            local waitLimit = tonumber(t.maxResourceWaitSeconds) or 900
            if waitLimit > 0 and (now - t._resourceWaitStartedAt) >= waitLimit then
                releaseTask(t, "resource_wait_timeout", true, "WAIT_TIMEOUT")
                notifyForge("Forge Resource Timeout", string.format("%s waited %.0fs for %s and was stopped.", t.name, waitLimit, tostring(t._blockedBy or "a resource")), 5)
            end
        end
        if Contracts and type(Contracts.SetFunctionState) == "function" then
            pcall(Contracts.SetFunctionState, Contracts, t.id, t.state, { waiting = t._waitingReason, blockedBy = t._blockedBy })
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
        invalidateTask(t, reason or "panic_stop")
        t._hasYielded = false
        t.state = "IDLE"
        releaseLeasesFor(id)
        if type(t.stop) == "function" then
            pcall(t.stop)
        end
    end
    for resource in pairs(self.Leases) do self.Leases[resource] = nil end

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
local function snapshotArray(value)
    local out = {}
    if type(value) == "table" then
        for _, item in ipairs(value) do
            if type(item) == "string" then table.insert(out, item) end
        end
    end
    return out
end

local function snapshotResourceFlags(value)
    local out = {}
    if type(value) ~= "table" then return out end
    for key, wanted in pairs(value) do
        if type(key) == "string" and (wanted == true or type(wanted) == "string" or type(wanted) == "number") then
            out[key] = wanted
        end
    end
    return out
end

local function snapshotProviders(value)
    local out = {}
    if type(value) ~= "table" then return out end
    for key, rawMethods in pairs(value) do
        local providerId = type(key) == "number" and rawMethods or key
        if type(providerId) == "string" then
            local methods = {}
            if type(key) ~= "number" then
                if type(rawMethods) == "string" then
                    table.insert(methods, rawMethods)
                elseif type(rawMethods) == "table" then
                    for methodKey, methodValue in pairs(rawMethods) do
                        local methodName
                        if type(methodKey) == "number" then
                            methodName = methodValue
                        elseif type(methodKey) == "string" and methodValue ~= false
                            and (methodValue == true or type(methodValue) == "string" or type(methodValue) == "table") then
                            methodName = methodKey
                        end
                        if type(methodName) == "string" then table.insert(methods, methodName) end
                    end
                end
            end
            table.sort(methods)
            table.insert(out, { id = providerId, methods = methods })
        end
    end
    table.sort(out, function(a, b) return a.id < b.id end)
    return out
end

local function snapshotAnalysis(value)
    if type(value) ~= "table" then return nil end
    local out = { version = tonumber(value.version) or 1 }
    if type(value.providerImplementations) == "table" then
        out.providerImplementations = {}
        for key, target in pairs(value.providerImplementations) do
            if type(key) == "string" and type(target) == "table" and type(target.symbol) == "string" then
                out.providerImplementations[key] = { symbol = target.symbol, source = target.source }
            end
        end
    end
    if type(value.dynamicResources) == "table" then
        out.dynamicResources = {
            resolver = value.dynamicResources.resolver,
            possible = snapshotArray(value.dynamicResources.possible),
        }
    end
    return out
end

-- Returns plain copied data only. It never evaluates task callbacks, dynamic
-- resource resolvers, or Provider methods, and it exposes no mutable task refs.
function Forge:DescribeRegistry()
    local snapshot = {
        schemaVersion = 1,
        source = "Polar.Forge:DescribeRegistry",
        generatedAt = os.time(),
        sessionId = mySession,
        placeId = tonumber(game.PlaceId) or 0,
        placeVersion = tonumber(game.PlaceVersion) or 0,
        currentSea = getSea(),
        contractRevision = Contracts and tonumber(Contracts.ContractRevision) or 0,
        providerRevision = Contracts and tonumber(Contracts.ProviderRevision) or 0,
        taskCount = 0,
        leases = {},
        tasks = {},
    }
    for resource, owner in pairs(self.Leases or {}) do
        if type(resource) == "string" and type(owner) == "string" then snapshot.leases[resource] = owner end
    end

    for id, taskObj in pairs(self.Tasks or {}) do
        if type(id) == "string" and type(taskObj) == "table" then
            local contract = type(taskObj.contract) == "table" and taskObj.contract or {}
            local forgeSpec = type(contract.forge) == "table" and contract.forge or {}
            local resourceSpec = forgeSpec.resources or forgeSpec.needs
            if resourceSpec == nil then resourceSpec = taskObj.needs end
            local dynamicResources = type(resourceSpec) == "function" or type(taskObj.needs) == "function"
            local declaredResources = type(resourceSpec) == "table" and snapshotResourceFlags(resourceSpec) or {}
            local effectiveResources = snapshotResourceFlags(taskObj._effectiveNeeds)
            local lifecycleHooks = {}
            local lifecycle = type(contract.lifecycle) == "table" and contract.lifecycle or {}
            for _, hook in ipairs({ "stop", "onYield", "onSuspend", "onResume" }) do
                if type(lifecycle[hook]) == "function" or type(taskObj[hook]) == "function" then
                    table.insert(lifecycleHooks, hook)
                end
            end
            local ui = type(contract.ui) == "table" and contract.ui or {}
            local taskSnapshot = {
                id = id,
                name = tostring(taskObj.name or contract.name or id),
                kind = tostring(contract.kind or taskObj.category or "unknown"),
                module = type(contract.module) == "string" and contract.module or nil,
                contractVersion = tostring(contract.version or "unknown"),
                state = tostring(taskObj.state or "UNKNOWN"),
                priority = tonumber(taskObj.priority) or 0,
                defaultPriority = tonumber(taskObj.defaultPriority) or 0,
                generation = tonumber(taskObj._generation) or 0,
                runCount = tonumber(taskObj.runCount) or 0,
                errorCount = tonumber(taskObj.errorCount) or 0,
                blockedBy = type(taskObj._blockedBy) == "string" and taskObj._blockedBy or nil,
                resourceWaitSeconds = type(taskObj._resourceWaitStartedAt) == "number"
                    and math.max(0, os.clock() - taskObj._resourceWaitStartedAt) or 0,
                dependsOn = snapshotArray(contract.dependsOn),
                providers = snapshotProviders(contract.providers),
                resources = {
                    dynamic = dynamicResources,
                    declared = declaredResources,
                    lastEffective = effectiveResources,
                },
                lifecycleHooks = lifecycleHooks,
                ui = {
                    mode = type(ui.mode) == "string" and ui.mode or nil,
                    controlId = type(ui.controlId) == "string" and ui.controlId or nil,
                },
                analysis = snapshotAnalysis(contract.analysis),
            }
            if dynamicResources and type(contract.analysis) == "table"
                and type(contract.analysis.dynamicResources) == "table" then
                taskSnapshot.resources.resolver = contract.analysis.dynamicResources.resolver
            end
            snapshot.tasks[id] = taskSnapshot
            snapshot.taskCount += 1
        end
    end
    return snapshot
end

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
        invalidateTask(t, "forge_cleanup")
        releaseLeasesFor(id)
        if type(t.stop) == "function" then
            pcall(t.stop)
        end
    end
end

Polar.Forge = Forge
Forge.LiveGraph = Forge
Forge.SyncUI = Forge
Polar.LiveGraph = Forge
Polar.SyncUI = Forge
getgenv().PolarForge = Forge

return Forge
