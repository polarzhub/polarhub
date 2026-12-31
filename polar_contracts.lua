--[[
    POLAR HUB | FUNCTION CONTRACTS
    Shared declarations for service providers, Forge tasks, UI bindings,
    dependencies, limits and lifecycle ownership.

    Forge remains the scheduler. Contracts validate and connect the feature
    declarations to Forge, provider APIs, Polar UI and persistent overrides.
]]

local env = getgenv()
local Polar = env.Polar or {}
env.Polar = Polar

local Contracts = {
    _Loaded = true,
    Version = 1,
    Providers = {},
    Functions = {},
    Features = {},
    Linkages = {},
    Controls = {},
    UIBindings = {},
    UIOverrides = {},
    UIAutoEnabled = true,
    ProviderRevision = 0,
    ContractRevision = 0,
    Types = {},
}

local RESOURCE_NAMES = {
    body = true,
    boat = true,
    travel = true,
    combat = true,
    haki = true,
    weapon = true,
}

local AUX_NEED_NAMES = { haki = true, weapon = true }

local function copyArray(value)
    local out = {}
    if type(value) == "table" then
        for i, item in ipairs(value) do out[i] = item end
    end
    return out
end

local function normalizeMethods(methods)
    local out = {}
    if type(methods) ~= "table" then return out end
    for key, value in pairs(methods) do
        if type(key) == "number" and type(value) == "string" then
            out[value] = { style = "colon" }
        elseif type(key) == "string" then
            local style = "colon"
            local enabled = true
            if type(value) == "string" then
                style = value
            elseif type(value) == "table" then
                style = value.style or "colon"
                enabled = value.enabled ~= false
            elseif value == false then
                enabled = false
            end
            if enabled and (style == "colon" or style == "dot") then
                out[key] = { style = style }
            end
        end
    end
    return out
end

-- Optional static-analysis hints. These values describe code; they never
-- participate in task scheduling, resource arbitration, or Provider calls.
local function copyFunctionAnalysis(value)
    if type(value) ~= "table" then return nil end
    local out = { version = tonumber(value.version) or 1 }

    if type(value.providerImplementations) == "table" then
        out.providerImplementations = {}
        for capability, target in pairs(value.providerImplementations) do
            if type(capability) == "string" and capability ~= "" then
                local symbol, source
                if type(target) == "string" then
                    symbol = target
                elseif type(target) == "table" then
                    symbol = target.symbol
                    source = target.source
                end
                if type(symbol) == "string" and symbol ~= "" then
                    out.providerImplementations[capability] = {
                        symbol = symbol,
                        source = type(source) == "string" and source or nil,
                    }
                end
            end
        end
        if next(out.providerImplementations) == nil then out.providerImplementations = nil end
    end

    if type(value.dynamicResources) == "table" then
        local resources = {}
        if type(value.dynamicResources.resolver) == "string" and value.dynamicResources.resolver ~= "" then
            resources.resolver = value.dynamicResources.resolver
        end
        if type(value.dynamicResources.possible) == "table" then
            resources.possible = {}
            local seen = {}
            for _, resource in ipairs(value.dynamicResources.possible) do
                if type(resource) == "string" and resource ~= "" and not seen[resource] then
                    seen[resource] = true
                    table.insert(resources.possible, resource)
                end
            end
            if #resources.possible == 0 then resources.possible = nil end
        end
        if resources.resolver or resources.possible then out.dynamicResources = resources end
    end

    if not out.providerImplementations and not out.dynamicResources then return nil end
    return out
end

local function getDB()
    return Polar.DB or env.PolarDB
end

local function persistOverride(key, value)
    local db = getDB()
    if not db or type(db.Set) ~= "function" then return false end
    local ok = pcall(db.Set, db, "function_ui_overrides", key, value)
    return ok
end

local function loadOverrides()
    local db = getDB()
    if not db or type(db.GetAll) ~= "function" then return end
    local ok, values = pcall(db.GetAll, db, "function_ui_overrides")
    if ok and type(values) == "table" then
        for key, value in pairs(values) do
            if type(key) == "string" and type(value) == "table" then
                Contracts.UIOverrides[key] = value
            end
        end
    end
end

function Contracts:RegisterProvider(id, module, methods, options)
    assert(type(id) == "string" and id ~= "", "Contracts:RegisterProvider requires a provider id")
    assert(type(module) == "table", "Contracts:RegisterProvider requires a module table")
    options = type(options) == "table" and options or {}

    local verified = normalizeMethods(methods)
    if next(verified) == nil and options.discoverPublicMethods == true then
        for name, fn in pairs(module) do
            if type(name) == "string" and string.sub(name, 1, 1) ~= "_" and type(fn) == "function" then
                verified[name] = { style = options.defaultStyle or "colon" }
            end
        end
    end

    for methodName in pairs(verified) do
        assert(type(module[methodName]) == "function", "Provider " .. id .. " is missing method " .. methodName)
    end

    local provider = {
        id = id,
        module = module,
        methods = verified,
        resource = options.resource or (RESOURCE_NAMES[id] and id or nil),
        apiVersion = tostring(options.apiVersion or "1"),
        contextAware = options.contextAware ~= false,
        cancellation = options.cancellation,
        source = options.source or "module",
        updatedAt = os.clock(),
    }
    self.Providers[id] = provider
    for alias, canonical in pairs(self.ProviderAliases or {}) do
        if canonical == id then self.Providers[alias] = provider end
    end
    self.ProviderRevision += 1

    local forge = Polar.Forge or env.PolarForge
    if forge and type(forge.Modules) == "table" then
        forge.Modules[id] = provider
    end
    return true, provider
end

function Contracts:GetProvider(id)
    return self.Providers[id]
end

function Contracts:RegisterProviderAlias(alias, id)
    if type(alias) ~= "string" or alias == "" or type(id) ~= "string" or not self.Providers[id] then
        return false, "provider_alias_target_missing"
    end
    self.ProviderAliases = self.ProviderAliases or {}
    self.ProviderAliases[alias] = id
    self.Providers[alias] = self.Providers[id]
    return true
end

function Contracts:HasProvider(id, methodName)
    local provider = self.Providers[id]
    if not provider then return false end
    return methodName == nil or provider.methods[methodName] ~= nil
end

function Contracts:InvokeProvider(context, id, methodName, ...)
    if type(context) ~= "table" or type(context.IsCurrent) ~= "function" or not context:IsCurrent() then
        return false, "stale_context"
    end
    local provider = self.Providers[id]
    local method = provider and provider.methods[methodName]
    if not provider or not method then return false, "capability_unavailable" end
    if provider.resource and (type(context.Owns) ~= "function" or not context:Owns(provider.resource)) then
        return false, "resource_not_owned"
    end
    local fn = provider.module[methodName]
    if type(fn) ~= "function" then return false, "capability_unavailable" end

    local args = table.pack(...)
    local last = args[args.n]
    if type(last) == "table" then
        local opts = table.clone(last)
        opts.context = context
        opts.owner = context.id
        args[args.n] = opts
    end

    local callArgs = table.create(args.n + 1)
    local offset = 0
    if method.style == "colon" then
        callArgs[1] = provider.module
        offset = 1
    end
    for i = 1, args.n do callArgs[i + offset] = args[i] end
    local results = table.pack(pcall(fn, table.unpack(callArgs, 1, args.n + offset)))
    if not context:IsCurrent() then return false, "stale_context" end
    if not results[1] then return false, results[2] end
    return true, table.unpack(results, 2, results.n)
end

function Contracts:CancelOwner(owner, reason)
    if owner == nil then return 0 end
    local seen, cancelled = {}, 0
    for _, provider in pairs(self.Providers) do
        if not seen[provider] then
            seen[provider] = true
            local methodName = provider.cancellation
            if type(methodName) ~= "string" and provider.methods.CancelOwner then methodName = "CancelOwner" end
            local method = methodName and provider.methods[methodName]
            local fn = methodName and provider.module[methodName]
            if method and type(fn) == "function" then
                local args = method.style == "colon" and { provider.module, owner, reason } or { owner, reason }
                local ok, result = pcall(fn, table.unpack(args))
                if ok and result ~= false then cancelled += 1 end
            end
        end
    end
    return cancelled
end

local function dependencyList(spec)
    return copyArray(spec.dependsOn or spec.dependencies)
end

local function hasDependencyPath(functions, startId, soughtId, seen)
    if startId == soughtId then return true end
    if seen[startId] then return false end
    seen[startId] = true
    local node = functions[startId]
    if not node then return false end
    for _, depId in ipairs(node.dependsOn or {}) do
        if hasDependencyPath(functions, depId, soughtId, seen) then return true end
    end
    return false
end

local function hasCycle(functions, id, deps)
    for _, depId in ipairs(deps) do
        if type(depId) ~= "string" or depId == "" then return true, "invalid_dependency" end
        if depId == id or hasDependencyPath(functions, depId, id, {}) then
            return true, "dependency_cycle:" .. id .. "->" .. depId
        end
    end
    return false
end

function Contracts:ValidateFunction(spec)
    if type(spec) ~= "table" then return false, "contract_not_table" end
    if type(spec.id) ~= "string" or spec.id == "" then return false, "missing_id" end
    if type(spec.kind) ~= "string" or spec.kind == "" then return false, "missing_kind" end

    local forgeSpec = type(spec.forge) == "table" and spec.forge or {}
    for _, timeoutKey in ipairs({ "maxStepSeconds", "maxResourceWaitSeconds", "maxDependencyWaitSeconds" }) do
        local timeoutValue = forgeSpec[timeoutKey] or spec[timeoutKey]
        if timeoutValue ~= nil then
            local timeoutNumber = tonumber(timeoutValue)
            if not timeoutNumber or timeoutNumber <= 0 or timeoutNumber == math.huge then
                return false, "invalid_timeout:" .. timeoutKey
            end
        end
    end
    local resources = forgeSpec.resources or forgeSpec.needs
    if resources ~= nil and type(resources) ~= "table" and type(resources) ~= "function" then
        return false, "resources_not_table_or_function"
    end
    if type(resources) == "table" then
        for resource, wanted in pairs(resources) do
            if wanted == true and not RESOURCE_NAMES[resource] and not AUX_NEED_NAMES[resource] then
                return false, "unknown_resource:" .. tostring(resource)
            end
        end
    end

    local providers = spec.providers or spec.capabilities or {}
    if type(providers) ~= "table" then return false, "providers_not_table" end
    for key, value in pairs(providers) do
        local providerId, methods
        if type(key) == "number" then
            providerId = value
            methods = nil
        else
            providerId = key
            methods = value
        end
        if type(providerId) ~= "string" then return false, "invalid_provider_id" end
        if methods ~= nil and type(methods) ~= "table" then return false, "invalid_provider_methods:" .. providerId end
    end

    local cycle, cycleReason = hasCycle(self.Functions, spec.id, dependencyList(spec))
    if cycle then return false, cycleReason end
    return true
end

function Contracts:RegisterFunction(spec)
    local ok, reason = self:ValidateFunction(spec)
    if not ok then return nil, reason end

    local deps = dependencyList(spec)
    local contract = {
        id = spec.id,
        name = spec.name or spec.id,
        kind = spec.kind,
        version = tostring(spec.version or "1"),
        module = spec.module or spec.owner or "unknown",
        description = spec.description,
        providers = spec.providers or spec.capabilities or {},
        availability = spec.availability or { enabled = spec.isEnabled, when = spec.when },
        dependsOn = deps,
        dependencyStates = spec.dependencyStates or {},
        forge = spec.forge or {},
        guards = spec.guards or spec.policies or {},
        inventory = spec.inventory,
        inventoryRules = spec.inventoryRules or {},
        cooldown = spec.cooldown,
        ui = spec.ui or { mode = "manual" },
        config = spec.config or {},
        lifecycle = spec.lifecycle or {},
        telemetry = spec.telemetry or {},
        analysis = copyFunctionAnalysis(spec.analysis),
        run = spec.run or spec.step,
        registration = spec.registration or "explicit",
        status = "REGISTERED",
        errors = {},
        registeredAt = os.clock(),
        source = spec.source,
    }

    self.Functions[contract.id] = contract
    self.ContractRevision += 1
    return contract
end

-- A feature is a contract-backed mode inside a parent function. It does not
-- create another Forge task or compete for leases by itself.
function Contracts:RegisterFeature(parentId, spec)
    if type(parentId) ~= "string" or type(spec) ~= "table" then
        return nil, "invalid_feature_spec"
    end
    local parent = self.Functions[parentId]
    if not parent then return nil, "feature_parent_missing:" .. parentId end
    local id = spec.id
    if type(id) ~= "string" or id == "" then return nil, "feature_id_missing" end
    if self.Features[id] and self.Features[id].parentId ~= parentId then
        return nil, "feature_id_already_owned:" .. id
    end
    local config = type(spec.config) == "table" and spec.config or {}
    local enabled = type(config.enabled) == "table" and config.enabled or nil
    if not enabled or type(enabled.target) ~= "table" or type(enabled.key) ~= "string" then
        return nil, "feature_enabled_binding_missing:" .. id
    end
    local feature = {
        id = id,
        name = spec.name or id,
        parentId = parentId,
        group = spec.group or "default",
        mode = spec.mode or "exclusive",
        config = { enabled = enabled },
        ui = type(spec.ui) == "table" and spec.ui or {},
        control = spec.control,
        contractId = spec.contractId,
        onDisable = spec.onDisable,
        onEnable = spec.onEnable,
        registeredAt = os.clock(),
    }
    self.Features[id] = feature
    parent.features = parent.features or {}
    local found = false
    for _, oldId in ipairs(parent.features) do
        if oldId == id then
            found = true
            break
        end
    end
    if not found then table.insert(parent.features, id) end
    self.ContractRevision += 1
    return feature
end

function Contracts:GetFeature(id)
    return self.Features[id]
end

function Contracts:RegisterTypeRule(kind, evaluator)
    if type(kind) ~= "string" or kind == "" or type(evaluator) ~= "function" then
        return false, "invalid_type_rule"
    end
    self.Types[kind] = evaluator
    return true
end

function Contracts:AddInventoryRule(functionId, rule)
    local contract = self.Functions[functionId]
    if not contract or type(rule) ~= "table" then return false, "function_or_rule_missing" end
    local item = tostring(rule.item or "")
    local maximum = tonumber(rule.maximum)
    if item == "" or not maximum or maximum <= 0 then return false, "invalid_inventory_rule" end
    contract.inventoryRules = contract.inventoryRules or {}
    local entry = table.clone(rule)
    entry.item = item
    entry.maximum = maximum
    entry.provider = entry.provider or "inventory"
    entry.method = entry.method or "GetCount"
    entry._wasMaxed = false
    entry._maxNotified = false
    table.insert(contract.inventoryRules, entry)
    return true, entry
end

local function evaluateInventoryRule(contract, rule)
    local provider = Contracts.Providers[rule.provider]
    local method = provider and provider.methods[rule.method]
    local fn = provider and provider.module[rule.method]
    if not method or type(fn) ~= "function" then return false, "inventory_provider_wait:" .. rule.provider .. "." .. rule.method end
    local ok, count
    if method.style == "colon" then ok, count = pcall(fn, provider.module, rule.item)
    else ok, count = pcall(fn, rule.item) end
    if not ok or tonumber(count) == nil then return false, "inventory_count_unavailable:" .. rule.item end
    count = tonumber(count)
    rule.lastCount = count
    local maximum = tonumber(rule.maximum)
    if type(rule.maximumMethod) == "string" and rule.maximumMethod ~= "" then
        local maxProvider = Contracts.Providers[rule.maximumProvider or rule.provider]
        local maxMethod = maxProvider and maxProvider.methods[rule.maximumMethod]
        local maxFn = maxProvider and maxProvider.module[rule.maximumMethod]
        if maxMethod and type(maxFn) == "function" then
            local okMax, value
            if maxMethod.style == "colon" then
                okMax, value = pcall(maxFn, maxProvider.module, rule.item)
            else
                okMax, value = pcall(maxFn, rule.item)
            end
            local liveMaximum = okMax and tonumber(value) or nil
            if liveMaximum and liveMaximum > 0 then maximum = liveMaximum end
        end
    end
    if not maximum or maximum <= 0 then
        return false, "inventory_maximum_unavailable:" .. rule.item
    end
    maximum = math.floor(maximum)
    rule.lastMaximum = maximum
    local maxed = count >= maximum
    if maxed then
        if type(rule.enabled) == "table" and type(rule.enabled.target) == "table" and type(rule.enabled.key) == "string" then
            rule.enabled.target[rule.enabled.key] = false
        end
        if rule.control then
            if type(rule.control.Set) == "function" then pcall(rule.control.Set, rule.control, false, true) end
            if type(rule.control.SetEnabled) == "function" then pcall(rule.control.SetEnabled, rule.control, false) end
        end
        if not rule._maxNotified then
            rule._maxNotified = true
            if type(rule.onMax) == "function" then
                pcall(rule.onMax, count, maximum, rule.item)
            elseif rule.notify ~= false and Polar and type(Polar.Notify) == "function" then
                pcall(Polar.Notify, tostring(rule.title or "Inventory limit reached"), string.format("%s is full (%d/%d); the option was turned off.", rule.item, count, maximum), 5)
            end
        end
        rule._wasMaxed = true
        return false, "inventory_maximum:" .. rule.item, true
    end
    if rule._wasMaxed and rule.control and type(rule.control.SetEnabled) == "function" then
        pcall(rule.control.SetEnabled, rule.control, true)
    end
    rule._wasMaxed = false
    rule._maxNotified = false
    return true
end

Contracts:RegisterTypeRule("InventoryBoundFarm", function(contract)
    if contract.inventory then
        local ok, reason, terminal = evaluateInventoryRule(contract, contract.inventory)
        if not ok then return false, reason, terminal end
    end
    return true
end)

Contracts:RegisterTypeRule("CooldownBound", function(contract)
    local cooldown = contract.cooldown
    if type(cooldown) ~= "table" then return true end
    local untilAt = cooldown.untilAt
    if type(untilAt) == "function" then
        local ok, value = pcall(untilAt)
        if not ok then return false, "cooldown_state_error" end
        untilAt = value
    end
    local untilNumber = tonumber(untilAt)
    local remaining = untilNumber and (untilNumber - os.time()) or 0
    if remaining > 0 then return false, "cooldown_active:" .. tostring(math.ceil(remaining)), cooldown.stopOnBlock == true end
    return true
end)

function Contracts:EvaluateFunction(functionId)
    local contract = self.Functions[functionId]
    if not contract then return false, "contract_missing" end
    for _, rule in ipairs(contract.inventoryRules or {}) do
        local ok, reason, terminal = evaluateInventoryRule(contract, rule)
        if not ok and rule.scope ~= "feature" then return false, reason, terminal end
    end
    local evaluator = self.Types[contract.kind]
    if evaluator then
        local ok, allowed, reason, terminal = pcall(evaluator, contract, Polar, self)
        if not ok then return false, "contract_rule_error:" .. tostring(allowed) end
        if allowed ~= true then return false, reason or "contract_rule_blocked", terminal == true end
    end
    local guards = contract.guards
    if type(guards) == "function" then guards = { guards } end
    if type(guards) == "table" then
        for _, guard in pairs(guards) do
            if type(guard) == "function" then
                local ok, allowed, reason = pcall(guard, contract, Polar, self)
                if not ok or allowed ~= true then return false, reason or "contract_guard_blocked" end
            end
        end
    end
    return true
end

function Contracts:HandleBlock(functionId, reason)
    local contract = self.Functions[functionId]
    if not contract then return false end
    if contract._lastBlockReason == reason then return true end
    contract._lastBlockReason = reason
    local lifecycle = contract.lifecycle or {}
    if type(lifecycle.onBlock) == "function" then pcall(lifecycle.onBlock, reason, contract) end
    if lifecycle.disableOnBlock == true and type(contract.config.enabled) == "table" then
        local enabled = contract.config.enabled
        if type(enabled.target) == "table" and type(enabled.key) == "string" then enabled.target[enabled.key] = false end
        local control = contract.ui and contract.ui.control
        if control then
            if type(control.Set) == "function" then pcall(control.Set, control, false, true) end
            if type(control.SetEnabled) == "function" and lifecycle.disableControlOnBlock == true then pcall(control.SetEnabled, control, false) end
        end
    end
    if lifecycle.notifyOnBlock == true and Polar and type(Polar.Notify) == "function" then
        pcall(Polar.Notify, contract.name or contract.id, tostring(lifecycle.blockMessage or reason), 5)
    end
    return true
end

function Contracts:ClearBlock(functionId)
    local contract = self.Functions[functionId]
    if not contract or contract._lastBlockReason == nil then return false end
    local previous = contract._lastBlockReason
    contract._lastBlockReason = nil
    local lifecycle = contract.lifecycle or {}
    if type(lifecycle.onUnblock) == "function" then pcall(lifecycle.onUnblock, previous, contract) end
    local control = contract.ui and contract.ui.control
    if control and type(control.SetEnabled) == "function" then pcall(control.SetEnabled, control, true) end
    return true
end

function Contracts:EnsureForgeTask(spec)
    local id = spec.id
    local explicit = type(spec.contract) == "table" and spec.contract or nil
    if explicit then
        local merged = table.clone(explicit)
        if merged.id ~= nil and merged.id ~= id then return nil, "contract_id_mismatch:" .. tostring(merged.id) end
        merged.id = id
        merged.module = merged.module or spec.module or spec.category or "Forge"
        merged.forge = type(merged.forge) == "table" and table.clone(merged.forge) or {}
        merged.forge.resources = merged.forge.resources or spec.needs
        merged.forge.priority = merged.forge.priority or spec.priority
        merged.forge.seas = merged.forge.seas or spec.seas
        merged.forge.requires = merged.forge.requires or spec.requires
        merged.forge.maxStepSeconds = merged.forge.maxStepSeconds or spec.maxStepSeconds
        merged.forge.maxResourceWaitSeconds = merged.forge.maxResourceWaitSeconds or spec.maxResourceWaitSeconds
        merged.forge.maxDependencyWaitSeconds = merged.forge.maxDependencyWaitSeconds or spec.maxDependencyWaitSeconds
        merged.dependsOn = merged.dependsOn or spec.dependsOn
        merged.availability = merged.availability or { enabled = spec.isEnabled, when = spec.when }
        merged.lifecycle = type(merged.lifecycle) == "table" and merged.lifecycle or {}
        for _, hook in ipairs({ "stop", "onYield", "onSuspend", "onResume" }) do
            if merged.lifecycle[hook] == nil and type(spec[hook]) == "function" then merged.lifecycle[hook] = spec[hook] end
        end
        merged.ui = type(merged.ui) == "table" and merged.ui or { mode = "legacy" }
        merged.registration = merged.registration or "explicit"
        local contract, err = self:RegisterFunction(merged)
        return contract, err
    end

    local existing = self.Functions[id]
    if existing then return existing end
    local category = tostring(spec.category or "General")
    local contract = {
        id = id,
        kind = spec.kind or (category .. "Task"),
        module = spec.module or category,
        description = spec.name or id,
        providers = spec.providers or {},
        dependsOn = spec.dependsOn or {},
        forge = {
            resources = spec.needs or {},
            priority = spec.priority,
            seas = spec.seas,
            requires = spec.requires,
            maxStepSeconds = spec.maxStepSeconds or 120,
            maxResourceWaitSeconds = spec.maxResourceWaitSeconds,
            maxDependencyWaitSeconds = spec.maxDependencyWaitSeconds or 900,
            waitMode = spec.waitMode or "preemptible",
        },
        guards = {},
        ui = { mode = "legacy", controls = copyArray(spec.uiControls) },
        config = {},
        lifecycle = {
            stop = type(spec.stop) == "function",
            onYield = type(spec.onYield) == "function",
            onSuspend = type(spec.onSuspend) == "function",
            onResume = type(spec.onResume) == "function",
        },
        telemetry = {},
        analysis = copyFunctionAnalysis(spec.analysis),
        registration = "legacy_adapter",
        status = "LEGACY_ADAPTED",
        errors = {},
        registeredAt = os.clock(),
        source = "Forge:Register",
    }
    self.Functions[id] = contract
    self.ContractRevision += 1
    return contract
end

function Contracts:CheckDependencies(functionId)
    local contract = self.Functions[functionId]
    if not contract then return false, "contract_missing" end
    local forge = Polar.Forge or env.PolarForge
    local tasks = forge and forge.Tasks or {}
    for _, depId in ipairs(contract.dependsOn or {}) do
        local dependency = self.Functions[depId]
        local task = tasks[depId]
        if not dependency then return false, "dependency_missing:" .. depId end
        local expected = (type(contract.dependencyStates) == "table" and contract.dependencyStates[depId]) or "RUNNING"
        local state = task and task.state or dependency.runtimeState
        if state ~= expected then return false, "dependency_wait:" .. depId end
    end
    return true
end

function Contracts:CheckRequirements(functionId)
    local contract = self.Functions[functionId]
    if not contract then return false, "contract_missing" end
    local providers = contract.providers or {}
    for key, value in pairs(providers) do
        local providerId = type(key) == "number" and value or key
        local methods = nil
        if type(key) ~= "number" then methods = value end
        local provider = type(providerId) == "string" and self.Providers[providerId] or nil
        if not provider then return false, "provider_wait:" .. tostring(providerId) end
        if type(methods) == "string" then
            if not provider.methods[methods] then
                return false, "capability_wait:" .. tostring(providerId) .. "." .. methods
            end
        elseif type(methods) == "table" then
            for methodKey, methodValue in pairs(methods) do
                local methodName = type(methodKey) == "number" and methodValue or (methodValue == true and methodKey or nil)
                if methodName and not provider.methods[methodName] then
                    return false, "capability_wait:" .. tostring(providerId) .. "." .. tostring(methodName)
                end
            end
        end
    end
    return true
end

function Contracts:ResolveFunction(functionId)
    return self.Functions[functionId]
end

function Contracts:RegisterLinkage(moduleName, functionName, fnRef)
    if type(moduleName) ~= "string" or moduleName == "" or type(functionName) ~= "string" or functionName == "" then
        return false, "invalid_linkage"
    end
    local key = moduleName .. "." .. functionName
    self.Linkages[key] = { module = moduleName, name = functionName, callable = type(fnRef) == "function", checkedAt = os.clock() }
    return self.Linkages[key].callable
end

function Contracts:SetFunctionState(functionId, state, details)
    local contract = self.Functions[functionId]
    if not contract then return false end
    contract.runtimeState = state
    contract.runtimeDetails = details
    contract.stateChangedAt = os.clock()
    return true
end

function Contracts:RegisterControl(controlId, control, spec)
    assert(type(controlId) == "string" and controlId ~= "", "Contracts:RegisterControl requires a control id")
    spec = type(spec) == "table" and spec or {}
    local entry = self.Controls[controlId] or { id = controlId, registeredAt = os.clock() }
    entry.control = control or entry.control
    entry.kind = spec.kind or spec.type or entry.kind or "control"
    entry.functionId = spec.functionId or spec.contractId or entry.functionId
    entry.mode = spec.mode or spec.syncMode or entry.mode or "manual"
    entry.section = spec.section or entry.section
    entry.name = spec.name or entry.name
    entry.configKey = spec.configKey or spec.backendKey or entry.configKey
    self.Controls[controlId] = entry
    return entry
end

function Contracts:RecordManualControlChange(controlId, property, value)
    local control = self.Controls[controlId]
    if not control then return false, "control_not_registered" end
    return self:SetUIOverride(controlId, property, value)
end

function Contracts:BindUI(functionId, control, spec)
    if type(control) ~= "table" or type(spec) ~= "table" then return false, "invalid_binding" end
    local contract = self.Functions[functionId]
    if not contract then return false, "function_contract_missing:" .. tostring(functionId) end
    local controlId = spec.controlId
    if type(controlId) ~= "string" or controlId == "" then
        controlId = (control.Name or (control.Instance and control.Instance.Name) or "control")
    end
    self:RegisterControl(controlId, control, {
        functionId = functionId,
        mode = spec.mode or (contract.ui and contract.ui.mode) or "sync",
        name = control.Name or controlId,
    })
    local instance = control.Instance
    local originalVisible = nil
    if instance then pcall(function() originalVisible = instance.Visible end) end
    local originalEnabled = true
    if type(control.GetEnabled) == "function" then
        local ok, value = pcall(control.GetEnabled, control)
        if ok then originalEnabled = value == true end
    end
    local binding = {
        id = functionId .. "::" .. controlId,
        functionId = functionId,
        controlId = controlId,
        control = control,
        mode = spec.mode or (contract.ui and contract.ui.mode) or "sync",
        visibleWhen = spec.visibleWhen,
        enabledWhen = spec.enabledWhen,
        safetyWhen = spec.safetyWhen,
        originalVisible = originalVisible,
        originalEnabled = originalEnabled,
        lastVisible = nil,
        lastEnabled = nil,
    }
    contract.ui = contract.ui or {}
    contract.ui.control = control
    contract.ui.controlId = controlId
    for i, old in ipairs(self.UIBindings) do
        if old.id == binding.id then self.UIBindings[i] = binding; return true end
    end
    table.insert(self.UIBindings, binding)
    return true
end

local function overrideKey(controlId, property)
    return controlId .. "::" .. property
end

function Contracts:SetUIOverride(controlId, property, value)
    if type(controlId) ~= "string" or controlId == "" then return false, "invalid_control_id" end
    if property ~= "visible" and property ~= "enabled" then return false, "invalid_ui_property" end
    if type(value) ~= "boolean" then return false, "override_must_be_boolean" end
    local key = overrideKey(controlId, property)
    local record = { controlId = controlId, property = property, value = value, mode = "manual", updatedAt = os.time() }
    self.UIOverrides[key] = record
    persistOverride(key, record)
    return true
end

function Contracts:ClearUIOverride(controlId, property)
    if type(controlId) ~= "string" or (property ~= "visible" and property ~= "enabled") then return false end
    local key = overrideKey(controlId, property)
    self.UIOverrides[key] = nil
    local db = getDB()
    if db and type(db.Delete) == "function" then pcall(db.Delete, db, "function_ui_overrides", key) end
    return true
end

function Contracts:SetSyncUIEnabled(enabled)
    self.UIAutoEnabled = enabled == true
    local db = getDB()
    if db and type(db.Set) == "function" then
        pcall(db.Set, db, "function_ui_overrides", "__auto_enabled", self.UIAutoEnabled)
    end
    return self.UIAutoEnabled
end

function Contracts:RefreshUIBindings()
    for i = #self.UIBindings, 1, -1 do
        local binding = self.UIBindings[i]
        local control: any = binding.control
        local instance: any = control and control.Instance
        if not control or (instance and typeof(instance) == "Instance" and instance.Parent == nil) then
            table.remove(self.UIBindings, i)
        else
            local autoAllowed = self.UIAutoEnabled and binding.mode ~= "manual" and binding.mode ~= "none"
            local visibleOverride = self.UIOverrides[overrideKey(binding.controlId, "visible")]
            local enabledOverride = self.UIOverrides[overrideKey(binding.controlId, "enabled")]

            if visibleOverride then
                local visible = visibleOverride.value
                if visible ~= binding.lastVisible then
                    if type(control.Visible) == "function" then pcall(control.Visible, control, visible)
                    elseif instance then pcall(function() (instance :: any).Visible = visible end) end
                    binding.lastVisible = visible
                end
            elseif autoAllowed and type(binding.visibleWhen) == "function" then
                local ok, value = pcall(binding.visibleWhen)
                local visible = ok and value == true
                if visible ~= binding.lastVisible then
                    if type(control.Visible) == "function" then pcall(control.Visible, control, visible)
                    elseif instance then pcall(function() (instance :: any).Visible = visible end) end
                    binding.lastVisible = visible
                end
            elseif not autoAllowed and binding.lastVisible ~= nil and binding.originalVisible ~= nil then
                if type(control.Visible) == "function" then pcall(control.Visible, control, binding.originalVisible)
                elseif instance then pcall(function() (instance :: any).Visible = binding.originalVisible end) end
                binding.lastVisible = binding.originalVisible
            end

            if enabledOverride or (autoAllowed and type(binding.enabledWhen) == "function") or type(binding.safetyWhen) == "function" then
                local enabled = true
                if enabledOverride then
                    enabled = enabledOverride.value
                elseif autoAllowed and type(binding.enabledWhen) == "function" then
                    local ok, value = pcall(binding.enabledWhen)
                    enabled = ok and value == true
                end
                if type(binding.safetyWhen) == "function" then
                    local ok, safe = pcall(binding.safetyWhen)
                    if not ok or safe ~= true then enabled = false end
                end
                if enabled ~= binding.lastEnabled then
                    if type(control.SetEnabled) == "function" then
                        pcall(control.SetEnabled, control, enabled)
                    elseif instance then
                        pcall(function()
                            local gui: any = instance
                            if gui:IsA("GuiButton") then
                                gui.Active = enabled
                                gui.Selectable = enabled
                            end
                        end)
                    end
                    binding.lastEnabled = enabled
                end
            elseif binding.lastEnabled ~= nil then
                if type(control.SetEnabled) == "function" then pcall(control.SetEnabled, control, binding.originalEnabled)
                elseif instance then
                    pcall(function()
                        local gui: any = instance
                        if gui:IsA("GuiButton") then gui.Active = binding.originalEnabled; gui.Selectable = binding.originalEnabled end
                    end)
                end
                binding.lastEnabled = binding.originalEnabled
            end
        end
    end
end

local BUILTIN_PROVIDERS = {
    { id = "combat", key = "Combat", aliases = { "PolarCombat" }, resource = "combat", methods = {
        MaintainHover = "colon", ReleaseHover = "colon", ExecuteAttack = "colon", CastKey = "colon",
        GetValidHitPart = "colon", SetAimTarget = "colon", EnsureBuso = "colon",
        ClusterMobs = "colon", ReleaseMobCluster = "colon", ReleaseAllMobClusters = "colon",
    } },
    { id = "inventory", key = "Inventory", aliases = { "PolarInventory" }, methods = {
        IsReady = "dot", Refresh = "dot", GetCount = "dot", GetMaxStack = "dot", HasItem = "dot", GetItemInfo = "dot",
        GetMastery = "dot", GetCombatData = "dot", GetAll = "dot", GetMaterials = "dot", GetWeapons = "dot",
        GetAccessories = "dot", GetConsumables = "dot", GetFruits = "dot", GetEquippedItems = "dot",
        ResolveItem = "dot", IsInHands = "dot", EquipTool = "dot", EnsureBuso = "dot",
    } },
    { id = "teleport", key = "Teleport", aliases = { "PolarTeleport" }, resource = "travel", methods = {
        To = "colon", ToIsland = "colon", Cancel = "colon", CancelOwner = "colon", MoveDirectly = "dot",
    } },
    { id = "travel", key = "Travel", aliases = { "PolarTravel" }, resource = "travel", methods = {
        Cancel = "colon", CancelOwner = "colon", IsSubmergedPos = "dot", IsBeautifulDomainPos = "dot",
        EnsureSubmergedMapLoaded = "dot", EnterSubmergedViaTiki = "dot", ExitSubmergedViaSubmarine = "dot",
        TrySea3BoatCastlePortal = "dot", FindCursedShipEntrance = "dot", FindCursedShipExit = "dot",
    } },
    { id = "world", key = "World", aliases = { "PolarWorld" }, methods = {
        FindNPC = "colon", FindNPCWithSource = "colon", FindEnemy = "colon", FindObject = "colon",
        GetEnemySpawnPosition = "colon", GetEnemySpawnCenter = "colon", GetEnemySpawnPoints = "colon",
        IsEnemyAlive = "colon", FindLiveMobAnywhere = "colon", FindAllLiveMobsAnywhere = "colon",
        GetNearestIslandName = "colon", GetQuestGiverCFrame = "colon", ClearCaches = "colon",
    } },
    { id = "detection", key = "Detection", aliases = { "PolarDetection" }, methods = {
        FindNPC = "colon", FindEnemy = "colon", FindObject = "colon", FindNPCFromGuideModule = "colon",
        GetEnemySpawnCFrame = "colon", FuzzyMatch = "colon",
    } },
    { id = "quest", key = "Quest", aliases = { "PolarQuest" }, methods = {
        GetBestQuest = "colon", HasQuest = "colon", GetTargetEnemyNameFromQuest = "colon",
    } },
    { id = "quest_engine", key = "QuestEngine", aliases = { "PolarQuestEngine" }, methods = {
        GetGuideQuestData = "colon", GetActiveQuestTitle = "colon", HasActiveQuest = "colon", GetBestQuest = "colon",
    } },
    { id = "mastery", key = "Mastery", aliases = { "PolarMastery" }, resource = "combat", methods = {
        SetAimTarget = "colon", TeleportTo = "colon", StopAll = "colon", EquipWeapon = "colon",
        PerformM1 = "colon", CastKey = "colon", ExecuteSkillBurst = "colon", IsSkillReady = "colon",
    } },
    { id = "tree_farm", key = "TreeFarm", aliases = { "PolarTreeFarm" }, methods = {
        Start = "colon", Stop = "colon", SetTarget = "colon",
    } },
    { id = "database", key = "DB", aliases = { "PolarDB" }, methods = {
        Get = "colon", Set = "colon", Delete = "colon", GetAll = "colon", Scope = "colon",
        AppendLog = "colon", QueryLog = "colon", GetProfileValue = "colon", SetProfileValue = "colon",
    } },
    { id = "server_hop", key = "ServerHop", aliases = { "PolarServerHop" }, methods = {
        Hop = "colon", FindBestServer = "colon", Stop = "colon",
    } },
    { id = "timers", key = "Timers", aliases = { "PolarTimers" }, methods = {
        Get = "colon", GetAll = "colon", Start = "colon", Stop = "colon",
    } },
    { id = "alerts", key = "Alerts", aliases = { "PolarAlerts" }, methods = {
        Notify = "colon", Send = "colon", Start = "colon", Stop = "colon",
    } },
    { id = "esp", key = "ESP", aliases = { "PolarESP" }, methods = {
        SetEnabled = "colon", SetLayerEnabled = "colon", RegisterLayer = "colon", UnregisterLayer = "colon",
        SetTarget = "colon", RemoveTarget = "colon", ClearCustomTargets = "colon", GetStats = "colon",
    } },
    { id = "events", key = "Events", aliases = { "PolarEvents" }, methods = {
        StopAll = "colon", SetEnabled = "colon", Start = "colon",
    } },
    { id = "sea_events", key = "SeaEvents", aliases = { "PolarSeaEvents" }, methods = {
        StopAll = "colon", FindIsland = "colon", SetMode = "colon", Start = "colon",
    } },
    { id = "prehistoric", key = "Prehistoric", aliases = { "PolarPrehistoric" }, methods = {
        StopAll = "dot", FindIsland = "dot", StartEventOnce = "dot", PatchVolcanoRockOnce = "dot",
        DefendRelicOnce = "dot", CollectEggOnce = "dot", CollectBoneOnce = "dot", FetchCraftAndQuestData = "dot",
    } },
    { id = "dragon_dojo", key = "DragonDojo", aliases = { "PolarDragonDojo" }, methods = {
        StopAll = "dot", FetchSnapshot = "dot", DojoTrainer = "dot", DragonHunter = "dot",
        DragonWizard = "dot", CraftRecipe = "dot", StepHunterForEmbers = "dot",
    } },
    { id = "kitsune", key = "Kitsune", aliases = { "PolarKitsune" }, methods = {
        StopAll = "dot", FetchSnapshot = "dot", Step = "dot",
    } },
    { id = "leviathan", key = "Leviathan", aliases = { "PolarLeviathan" }, methods = {
        StopAll = "dot", Start = "dot", Stop = "dot", GetStatus = "dot",
    } },
    { id = "safety", key = "Safety", aliases = { "PolarSafety" }, methods = {
        GetIslandSafeCFrame = "colon", EvacuateToSafety = "colon",
    } },
    { id = "diagnostics", key = "Diagnostics", methods = { LogError = "colon", ClearErrorLog = "colon", ScanPhysicsLeaks = "colon", PurgeLeaks = "colon", RunAudit = "colon" } },
    { id = "telemetry", key = "Telemetry", methods = { GetMetrics = "colon" } },
    { id = "registry", key = "Registry", methods = { RegisterControl = "colon", BindToggle = "colon", BindSlider = "colon", BindDropdown = "colon", ScanDuplicates = "colon", ScanOrphans = "colon" } },
    { id = "function_registry", key = "FunctionRegistry", methods = { Register = "colon", VerifyCoreLinkages = "colon" } },
    { id = "boss_system", key = "BossSystem", methods = { InitTracker = "dot", GetTracker = "dot", NormalizeBossName = "dot", FindBossData = "dot", GetOfficialBossMarker = "dot", GetAllActiveMarkers = "dot", FindLiveBoss = "dot", GetBossStatusInfo = "dot", GetBossStatusCard = "dot" } },
    { id = "misc", key = "Misc", methods = { ResetMovementAttrs = "dot", SetNoFog = "dot", SetFPSBoost = "dot", RestoreVisuals = "dot", Set3DRenderDisabled = "dot", SetBlackAFK = "dot", ApplyFPSCap = "dot", SetTeam = "dot", RedeemCode = "dot", RedeemAllCodes = "dot", GetAccountText = "dot" } },
    { id = "codes", key = "Codes", methods = { GetCategoryCounts = "dot", UpdateUI = "dot", ScanNewCodes = "dot", RedeemOne = "dot", RedeemEntries = "dot", RedeemCategory = "dot" } },
    { id = "info", key = "Info", methods = { CollectActiveFeatures = "dot", CollectModulesStatus = "dot", CollectSessionStats = "dot", FormatVersionCard = "dot", BuildDiagnosticReport = "dot", StopAllActive = "dot", RefreshUI = "dot" } },
    { id = "updater", key = "Updater", methods = { OnStatusChanged = "colon", SetAutoCheck = "colon", CheckNow = "colon", ShowUpdateToast = "colon", ApplyUpdate = "colon", FormatStatusCard = "colon" } },
    { id = "version", key = "Version", methods = { Parse = "dot", Compare = "dot", FormatNext = "dot", GetCommitShort = "dot", GetSubTitle = "dot", GetLastRemoteCheck = "dot", CheckRemoteUpdate = "dot", FormatChangelog = "dot" } },
    { id = "sea_map", key = "SeaMap3D", methods = {} },
    { id = "player", key = "Player", methods = { GetLevel = "colon" } },
    { id = "sea3_functions", key = "Functions", methods = {
        GetActiveQuest = "colon", AutoAcceptQuest = "colon", AutoPullYama = "colon", AutoKillLongma = "colon",
        GetHornedManStatus = "colon", GetCitizenStatus = "colon", TravelToHornedMan = "colon",
        TravelToCitizen = "colon", TravelToCitizenTreasure = "colon",
    } },
}

local DOT_STYLE_PROVIDERS = {
    inventory = true, detection = true, travel = true, tree_farm = true, server_hop = true, timers = true,
    alerts = true, esp = true, events = true, sea_events = true, prehistoric = true,
    dragon_dojo = true, kitsune = true, leviathan = true, boss_system = true, misc = true,
    codes = true, info = true, version = true, sea_map = true,
}

local function resolveProviderModule(spec, polar)
    local module = polar[spec.key]
    if type(module) == "table" then return module end
    for _, alias in ipairs(spec.aliases or {}) do
        local candidate = env[alias]
        if type(candidate) == "table" then return candidate end
    end
    return nil
end

function Contracts:RefreshProviders(polar)
    polar = type(polar) == "table" and polar or (env.Polar or Polar)
    local loaded = 0
    for _, spec in ipairs(BUILTIN_PROVIDERS) do
        local module = resolveProviderModule(spec, polar)
        if module then
            local methods = {}
            for method, style in pairs(spec.methods) do
                if type(module[method]) == "function" then methods[method] = style end
            end
            local defaultStyle = DOT_STYLE_PROVIDERS[spec.id] and "dot" or "colon"
            for method, fn in pairs(module) do
                if type(method) == "string" and string.sub(method, 1, 1) ~= "_" and type(fn) == "function" and methods[method] == nil then
                    methods[method] = defaultStyle
                end
            end
            if next(methods) then
                local ok = pcall(self.RegisterProvider, self, spec.id, module, methods, {
                    resource = spec.resource,
                    source = "builtin:" .. spec.key,
                    apiVersion = "1",
                })
                if ok then
                    loaded += 1
                    for _, alias in ipairs(spec.aliases or {}) do
                        self:RegisterProviderAlias(alias, spec.id)
                    end
                end
            end
        end
    end
    self.LastProviderRefreshAt = os.clock()
    return loaded
end

function Contracts:Audit()
    local report = {
        functions = 0,
        legacyFunctions = 0,
        completeFunctions = 0,
        providers = 0,
        controls = 0,
        unboundControls = 0,
        unresolvedProviders = {},
        unresolvedCapabilities = {},
        dependencyErrors = {},
        missingDependencies = {},
        linkages = 0,
        missingLinkages = {},
        timestamp = os.time(),
    }
    for _, contract in pairs(self.Functions) do
        report.functions += 1
        if contract.registration == "legacy_adapter" then report.legacyFunctions += 1 else report.completeFunctions += 1 end
        if type(contract.providers) == "table" then
            for key, value in pairs(contract.providers) do
                local providerId = type(key) == "number" and value or key
                if type(providerId) == "string" then
                    local provider = self.Providers[providerId]
                    if not provider then
                        table.insert(report.unresolvedProviders, contract.id .. ":" .. providerId)
                    elseif type(key) ~= "number" and type(value) == "table" then
                        for methodKey, methodValue in pairs(value) do
                            local methodName = type(methodKey) == "number" and methodValue or (methodValue == true and methodKey or nil)
                            if methodName and not provider.methods[methodName] then
                                table.insert(report.unresolvedCapabilities, contract.id .. ":" .. providerId .. "." .. tostring(methodName))
                            end
                        end
                    elseif type(key) ~= "number" and type(value) == "string" and not provider.methods[value] then
                        table.insert(report.unresolvedCapabilities, contract.id .. ":" .. providerId .. "." .. value)
                    end
                end
            end
        end
        local cyclic, reason = hasCycle(self.Functions, contract.id, contract.dependsOn or {})
        if cyclic then table.insert(report.dependencyErrors, reason) end
        for _, depId in ipairs(contract.dependsOn or {}) do
            if not self.Functions[depId] then table.insert(report.missingDependencies, contract.id .. ":" .. depId) end
        end
    end
    local canonicalProviders = {}
    for _, provider in pairs(self.Providers) do
        if provider and not canonicalProviders[provider.id] then
            canonicalProviders[provider.id] = true
            report.providers += 1
        end
    end
    for _, control in pairs(self.Controls) do
        report.controls += 1
        if not control.functionId then report.unboundControls += 1 end
    end
    for key, linkage in pairs(self.Linkages) do
        report.linkages += 1
        if linkage.callable ~= true then table.insert(report.missingLinkages, key) end
    end
    return report
end

loadOverrides()
local db = getDB()
if db and type(db.Get) == "function" then
    local ok, value = pcall(db.Get, db, "function_ui_overrides", "__auto_enabled", true)
    if ok then Contracts.UIAutoEnabled = value ~= false end
end

Polar.Contracts = Contracts
Polar.FunctionContracts = Contracts
env.PolarContracts = Contracts

return Contracts
