# Polar Function Contracts — v1.7.0

Polar Function Contracts is the declaration layer shared by Forge, global service providers, UI bindings, dependency checks, and feature policies. Forge remains the scheduler and resource owner. A contract says what a function is, what it may use, and what conditions must hold before its work may proceed.

## Contract shape

```lua
Forge:RegisterFunction({
    id = "material.blaze_embers",
    name = "Auto Blaze Embers",
    kind = "InventoryBoundFarm",
    module = "polar_dragon_dojo",
    providers = {
        inventory = { "GetCount" },
        combat = { "ExecuteAttack" },
    },
    dependsOn = {},
    forge = {
        resources = { body = true, travel = true, combat = true },
        priority = 30,
        maxStepSeconds = 180,
        maxResourceWaitSeconds = 900,
        maxDependencyWaitSeconds = 900,
    },
    inventory = {
        item = "Blaze Ember",
        maximum = 99,
        enabled = { target = Config, key = "AutoBlazeEmbers" },
        title = "Auto Blaze Embers",
    },
    ui = { mode = "sync" },
    config = {},
    lifecycle = {},
    run = function(ctx)
        -- One bounded step. Check ctx after waits and before external actions.
    end,
})
```

`kind` is the exact function type. `providers` names allowed provider capabilities. `forge` holds arbitration, resource, dependency-wait, and step-time rules. `ui` selects manual or synchronized visibility/enablement. `config` and `lifecycle` describe settings and transitions. Function-specific data such as `inventory`, `cooldown`, or extra guards remains next to the function that owns it.

## Providers

`Polar.Contracts:RegisterProvider(id, module, methods, options)` validates that every declared method exists and records whether it is called with `:` (`colon`) or `.` (`dot`). `RefreshProviders` discovers public methods on the known Polar service tables after module loads and refreshes aliases. The built-in catalog covers combat, inventory, teleport and travel, world and detection, quests, mastery, tree farming, database, server hopping, timers, alerts, ESP, events, Prehistoric, Dojo, Kitsune, Leviathan, diagnostics, safety, telemetry, UI registry, updater, version, and other core services.

Tasks call a provider through `ctx:Use(providerId, method, ...)`. Explicit contracts may call only methods they declared. Forge checks the task context and provider resource before a call, passes the context/owner through an options table when the provider accepts one, and checks the context again after the operation returns. Providers that start owner-scoped work should expose `CancelOwner(owner)` or declare a cancellation method. Direct calls from older code remain compatible while that code is migrated.

## Function types and policies

Type rules are registered once with `Contracts:RegisterTypeRule(kind, evaluator)`. The built-in `InventoryBoundFarm` rule reads its count through the Inventory provider, turns off the configured option at its declared maximum, disables the linked control, and calls a one-time completion callback or notification. `Contracts:AddInventoryRule` attaches the same rule to one feature inside a larger task, so reaching a material cap does not stop other Dojo work. `CooldownBound` can block work using an absolute deadline or a deadline callback. Additional exact types can be added without changing Forge’s arbiter.

Contract `guards` are functions evaluated before a Forge task is eligible. `dependsOn` forms a directed task graph; registration rejects self-dependencies and cycles. A dependency or provider that never becomes available times out using `maxDependencyWaitSeconds`. Resource contention uses `maxResourceWaitSeconds`. Both defaults are 15 minutes and can be overridden per contract. A step exceeding `maxStepSeconds` is invalidated and marked `STUCK`; Forge cannot forcibly undo an operation already running outside its control, so the old operation must exit cooperatively before the task can be resumed.

## Context and cleanup

Forge contexts expose `IsCurrent`, `Owns`, `Wait`, `Use`, `MoveTo`, `Spawn`, `Guard`, `Connect`, and `ConfigWrite`. `Guard` rejects callbacks carrying an old context. `Connect` tracks and disconnects its listener when the task is invalidated. `Spawn` tracks child work for cancellation. `ConfigWrite` restores a previous value only if the task’s written value is still present, which avoids overwriting a newer manual setting. `RunTaskCallback` gives a remote-event callback a task-lifecycle context so it can use the same checks and owner-aware movement APIs.

These helpers provide cooperative cancellation. They cannot stop a remote request already sent, or arbitrary old callbacks that never pass through Forge and never recheck their owner. Legacy adapters are intentionally retained for existing tasks; `Polar.Contracts:Audit()` reports how many are adapted versus explicitly contracted so the migration can be measured.

## Synchronized UI and manual control

`Forge:BindUI(control, { functionId, controlId, mode, visibleWhen, enabledWhen, safetyWhen })` links a control to its function. `mode = "sync"` enables automatic visibility and enablement; `mode = "manual"` leaves the layout under the feature’s normal UI. `safetyWhen` has final priority and cannot be overridden. `SetUIOverride` and `ClearUIOverride` persist explicit manual visibility/enablement choices through Polar DB. The global switch is `Contracts:SetSyncUIEnabled(boolean)`.

Controls created through Polar’s registry are also recorded with their section, type, config key, and optional contract ID. A condition changing a control’s visibility never deletes its saved value.

## Migration rule

New functions should use `Forge:RegisterFunction` and declare every provider they call. Existing `Forge:Register` tasks receive a `legacy_adapter` contract automatically, keeping their current behavior while exposing their resources, lifecycle hooks, dependencies, and UI control coverage to the audit. Migrate one function at a time by moving its metadata into a contract and routing its service calls through `ctx:Use`; do not register a second scheduler or a second owner for the same work.
