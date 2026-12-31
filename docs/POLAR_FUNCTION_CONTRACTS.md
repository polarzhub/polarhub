# Polar Function Contracts — guía de creación y migración

Esta guía explica cómo construir una función nueva que trabaje con Forge, cómo migrar una función existente y cómo añadir un módulo proveedor cuando una capacidad Polar todavía no existe.

Polar Function Contracts es la capa de declaración compartida por Forge, los proveedores globales, SyncUI, las dependencias y las políticas por tipo. Forge sigue siendo quien agenda las tareas y concede recursos. El contrato declara qué es una función, qué servicios puede usar y bajo qué condiciones puede actuar.

## 1. Contrato de una función

El identificador debe ser estable y único. `kind` expresa el tipo exacto de función; los proveedores y capacidades declaran qué APIs puede invocar; `forge` establece recursos y límites; `availability` indica cuándo puede ejecutarse; `ui`, `config` y `lifecycle` describen su enlace con la interfaz y sus transiciones.

```lua
local Forge = Polar.Forge

Forge:RegisterFunction({
    id = "sample.npc_farm",
    name = "Sample NPC Farm",
    kind = "NpcFarm",
    module = "polar_sample_farm",

    providers = {
        world = { "FindNPC" },
        combat = { "GetValidHitPart", "ExecuteAttack" },
    },

    dependsOn = {},
    forge = {
        resources = { body = true, travel = true, combat = true },
        priority = 30,
        interval = 0.25,
        maxStepSeconds = 180,
        maxResourceWaitSeconds = 900,
        maxDependencyWaitSeconds = 900,
    },

    availability = {
        enabled = function() return Config.AutoNpcFarm == true end,
        when = function() return Polar.GetSea() == 3 end,
    },

    ui = { mode = "sync" },
    config = { enabled = { target = Config, key = "AutoNpcFarm" } },
    lifecycle = {
        stop = function(reason) end,
        onYield = function(owner) end,
        onResume = function() end,
        onSuspend = function(reason) end,
    },

    run = function(ctx)
        if not ctx:IsCurrent() then return end

        local okNpc, npc = ctx:Use("world", "FindNPC", Config.TargetNpc)
        if not okNpc or not npc then return end

        local root = npc:FindFirstChild("HumanoidRootPart")
        if not root then return end
        if not ctx:MoveTo(root.CFrame + Vector3.new(0, 4, 0), { speed = 230 }) then return end
        if not ctx:Wait(0.2) then return end

        local okPart, hitPart = ctx:Use("combat", "GetValidHitPart", npc)
        if not okPart or not hitPart or not ctx:IsCurrent() then return end

        local okAttack = ctx:Use("combat", "ExecuteAttack", npc, hitPart, {
            minCooldown = 0.1,
            owner = ctx.id,
        })
        if not okAttack or not ctx:IsCurrent() then return end
    end,
})
```

`run(ctx)` debe avanzar el trabajo de forma acotada y volver al supervisor. Después de cada espera, tween o llamada que pueda tardar, comprueba `ctx:IsCurrent()` antes de iniciar la siguiente acción. `ctx:Use` devuelve primero `ok`; el resto son los valores que devolvió el proveedor. Por eso hay que distinguir una llamada fallida (`ok == false`) de una llamada correcta cuyo resultado sea `nil`.

### Agrupado de NPCs por Polar Combat

Polar Combat es el dueño de la selección, agrupado, estabilización y restauración temporal de NPCs. Un consumidor declara `ClusterMobs` y entrega el objetivo, un predicado de nombres opcional y un dueño estable. La llamada devuelve la lista que se puede pasar a `ExecuteAttack` mediante `extraMobs`:

```lua
local okCluster, cluster = ctx:Use("combat", "ClusterMobs", root.Position, { "venomous assailant" }, {
    primaryTarget = target,
    bring = true,
    maxTotal = 4,
    radius = 250,
    yTolerance = 45,
})
if not okCluster or not ctx:IsCurrent() then return end

ctx:Use("combat", "ExecuteAttack", target, hitPart, {
    owner = ctx.id,
    extraMobs = cluster,
    maxAoE = 6,
})
```

`ClusterMobs(pivot, names, opts)` acepta `primaryTarget`, `bring`, `maxTotal`, `radius`, `yTolerance`, `offsetRadius`, `idleTimeout`, `matches`, `excludeUntil` e `isActive`. Mantiene el tope predeterminado de cuatro NPCs y solo agrupa NPCs vivos con network ownership local dentro del radio y la altura indicados. `idleTimeout` libera automáticamente un cluster si el consumidor deja de renovarlo. Las opciones que se pasan como último argumento a `ctx:Use` reciben el contexto actual automáticamente. La estabilización queda vinculada al dueño Forge y al lease de `combat`, así que no depende de guardar un contexto de un solo paso.

Al cambiar de objetivo, terminar o suspender, llama `combat:ReleaseMobCluster(ctx.id)` desde el ciclo de limpieza. Polar Combat restaura los valores que guardó de velocidad, salto y colisiones cuando el último dueño libera ese NPC. `PolarMastery:ClusterMobs` queda como fachada compatible y delega en la misma API; no mantengas una segunda implementación de agrupado dentro de un consumidor.

### Campos del contrato

| Campo | Uso |
| --- | --- |
| `id`, `name`, `kind`, `module` | Identidad, nombre visible, clase exacta y módulo propietario. |
| `providers` | Proveedores y métodos permitidos. Una lista como `{ "GetCount" }` limita métodos; un proveedor sin lista permite sus capacidades registradas. |
| `dependsOn` | IDs de funciones que deben estar en el estado requerido. El predeterminado es `RUNNING`; `dependencyStates` puede indicar otro estado por ID. |
| `forge.resources` | Recursos exclusivos: `body`, `boat`, `travel`, `combat`, `haki` y `weapon`. |
| `forge.priority`, `interval` | Orden y frecuencia de los pasos. |
| `forge.maxStepSeconds` | Tiempo máximo de un paso. Al vencerse, se invalida y la tarea queda `STUCK`. |
| `forge.maxResourceWaitSeconds` | Espera máxima por un recurso ocupado. |
| `forge.maxDependencyWaitSeconds` | Espera máxima por una dependencia o proveedor que no aparece. |
| `availability.enabled`, `availability.when` | Interruptor de usuario y condiciones previas. También se aceptan `isEnabled` y `when` en el nivel superior. |
| `guards` | Una función o una lista/mapa de funciones. Cada guarda debe devolver `true`; `false`, `nil` o un error bloquea la tarea. |
| `ui.mode` | `sync` permite reglas reactivas; `manual` conserva el layout manual. |
| `config` | Referencias runtime a opciones que debe cambiar una política, por ejemplo `{ enabled = { target = Config, key = "AutoNpcFarm" } }`. |
| `lifecycle` | `stop`, `onYield`, `onResume`, `onSuspend`, `onBlock` y `onUnblock`. |
| `run` | Función de paso, recibe `ctx`. `step` es un alias aceptado. |

Forge rechaza dependencias circulares y una función que se dependa a sí misma. Los límites de espera no deben ponerse a cero: los contratos nuevos deben usar límites finitos.

## 2. Tipos y reglas compartidas

El tipo es deliberadamente exacto. `InventoryBoundFarm` sirve para una función que depende de un material con un máximo definido. El contrato describe el artículo y el límite; el motor lee Polar Inventory, apaga la opción, desactiva el control enlazado y notifica una vez al alcanzar el máximo.

```lua
kind = "InventoryBoundFarm",
inventory = {
    item = "Blaze Ember",
    maximum = 99,
    provider = "inventory",
    method = "GetCount",
    enabled = { target = Config, key = "AutoBlazeEmbers" },
    control = _ui.TgAutoBlaze, -- opcional: control concreto que también se apaga
    title = "Auto Blaze Embers",
},
```

Para añadir una regla de inventario a una función grande que contiene varias opciones, usa `Contracts:AddInventoryRule`. `scope = "feature"` apaga solo esa subfunción y deja activa la tarea padre para sus otras responsabilidades.

```lua
Polar.Contracts:AddInventoryRule("dragon_dojo", {
    item = "Blaze Ember",
    maximum = 99,
    enabled = { target = Config, key = "AutoBlazeEmbers" },
    control = _ui.TgAutoBlaze,
    title = "Auto Blaze Embers",
    scope = "feature",
})
```

`onMax` es opcional. Si lo usas, llama únicamente a métodos reales del módulo que inició el trabajo y cancela por el mismo `owner`; el apagado de `enabled`, del control y la notificación ya los hace la regla común. Para tipos de inventario con más de una opción, declara una regla por artículo y usa `scope = "feature"`.

`CooldownBound` acepta `cooldown.untilAt` como hora Unix absoluta o una función que devuelva esa hora. `cooldown.stopOnBlock = true` detiene el paso activo. Para apagar también el control, declara `config.enabled` y configura `lifecycle.disableOnBlock = true`; `onBlock` puede limpiar movimiento o estado secundario.

```lua
kind = "CooldownBound",
cooldown = { untilAt = function() return State.NextAllowedAt end, stopOnBlock = true },
config = { enabled = { target = Config, key = "AutoDojoBelts" } },
lifecycle = {
    disableOnBlock = true,
    onBlock = function(reason) Polar.Teleport:CancelOwner("dojo_belts") end,
},
```

Los tipos nuevos se añaden sin modificar el árbitro:

```lua
Polar.Contracts:RegisterTypeRule("QuestProgressBound", function(contract)
    local ok, ready = contract.progressCheck()
    if not ok then return false, "progress_unavailable" end
    return ready == true, "quest_not_ready", false
end)
```

El evaluador devuelve `true` para permitir actuar o `false, reason, terminal` para bloquear. Guarda el estado compartido dentro de `contract` o de una tabla runtime propia; no cambies campos internos de Forge.

## 3. Crear un módulo proveedor

Un proveedor publica una interfaz pequeña y verificada. No publiques una tabla entera sin decidir qué métodos son API. Define si cada método usa `.` o `:`, qué recurso necesita y cómo cancela trabajo con propietario.

### 3.1 Módulo nuevo con capacidad nueva

1. Crea `polar_sample_scout.lua` y coloca el servicio en `Polar.SampleScout`.
2. Expón métodos públicos cortos y valida sus argumentos dentro del módulo.
3. Si una operación empieza tween, bucle o trabajo asíncrono, acepta un `opts.context`/`opts.owner` o registra el propietario. Añade `CancelOwner(owner)` si el trabajo puede seguir tras devolver.
4. Registra las capacidades al final del archivo, después de definirlas:

```lua
local Polar = getgenv().Polar or {}
getgenv().Polar = Polar

local SampleScout = Polar.SampleScout or {}
Polar.SampleScout = SampleScout

function SampleScout.FindTarget(name)
    -- Consultar el mundo; no iniciar una segunda tarea global aquí.
    return nil
end

function SampleScout:StartRoute(target, opts)
    opts = type(opts) == "table" and opts or {}
    if opts.context and not opts.context:IsCurrent() then return false, "stale_context" end
    -- El trabajo debe conservar opts.owner y cooperar con opts.context.
    return true
end

function SampleScout:CancelOwner(owner, reason)
    -- Cancelar solo trabajo que tenga exactamente este owner.
    return true
end

Polar.Contracts:RegisterProvider("sample_scout", SampleScout, {
    FindTarget = "dot",
    StartRoute = "colon",
    CancelOwner = "colon",
}, {
    source = "polar_sample_scout",
    resource = "travel",       -- omite si no todos los métodos necesitan este recurso
    cancellation = "CancelOwner",
    apiVersion = "1",
})

return SampleScout
```

Usa `dot` para `function SampleScout.Method(...)` y `colon` para `function SampleScout:Method(...)`. Los métodos que mezclan estilos se declaran uno por uno como arriba. Las funciones de `CancelOwner` deben tener el mismo estilo declarado. Un proveedor debe limitarse a cancelar trabajo del propietario recibido, no detener otras funciones.

### 3.2 Integrar un módulo que ya existe

Si el servicio ya está en `Polar.ExistingService`, no crees un segundo módulo ni una segunda implementación. Regístralo con un ID estable y una lista explícita:

```lua
Polar.Contracts:RegisterProvider("existing_service", Polar.ExistingService, {
    ReadState = "dot",
    BeginOwnedWork = "colon",
    CancelOwner = "colon",
}, { source = "polar_existing_service", cancellation = "CancelOwner" })
```

Si el módulo solo expone métodos `:` y la llamada existente `Forge:RegisterModule(id, module, { "Method" })` ya los enumera, Forge conserva compatibilidad. Para funciones nuevas, declara los estilos explícitamente con `Contracts:RegisterProvider`.

### 3.3 Añadir una capacidad a un proveedor existente

Si la implementación ya existe pero no está registrada como capacidad, no copies su lógica. Primero confirma que la función pública esté definida en la tabla correcta de `Polar` y que su estilo sea inequívoco. Después:

1. Añade el método a `methods` de `Contracts:RegisterProvider`, con `"colon"` o `"dot"` según su definición.
2. Declara `resource` en el proveedor solo si todos sus métodos requieren ese mismo recurso. Si el grupo mezcla recursos, separa las APIs en proveedores distintos o deja el recurso a nivel de proveedor vacío y exige `ctx:Owns(...)` en las rutas que lo necesitan.
3. Declara el proveedor y el método exactos en `providers` del contrato consumidor. Mantén su implementación original dentro del módulo.
4. Si el servicio es uno de los módulos globales incorporados, añade el método a su entrada de `BUILTIN_PROVIDERS` en `polar_contracts.lua` cuando su estilo no coincida con el estilo predeterminado. El refresco descubre otros métodos públicos, pero declararlo ahí deja explícitos el estilo y la API prevista.
5. Si la función global también debe aparecer en el registro de linkages de Polar Integrity, registra la referencia mediante `Polar.FunctionRegistry:Register(moduleName, functionName, fnRef)` o amplía su lista de verificaciones centrales.

Luego confirma `Contracts:HasProvider(id, method)`, ejecuta `Contracts:Audit()` y revisa que el consumidor no tenga capacidades sin resolver. Una función privada, un método que no existe o una llamada con estilo equivocado no debe incorporarse como proveedor.

### 3.4 Conectar el archivo al cargador

Registra el módulo desde su propio archivo como en el ejemplo. Después agrégalo al cargador que corresponde a su alcance: al bloque de carga global en `core.lua` si el servicio sirve a todos los mares, o al módulo de Sea correspondiente si solo vive allí. La carga central de Contracts debe ocurrir antes del proveedor y de las funciones consumidoras. `LoadPolarModuleSafe` refresca los proveedores después de cada módulo; `main.lua` y `loader.lua` hacen un refresco después del archivo de Sea.

La lista `BUILTIN_PROVIDERS` de `polar_contracts.lua` se usa para descubrir y refrescar servicios globales conocidos. Añade ahí el módulo cuando quieras que el refresco central vuelva a descubrir sus métodos. Para proveedores específicos o plugin, el registro explícito en el archivo del proveedor es suficiente.

Si la capacidad necesita un recurso exclusivo que todavía no existe, no uses un nombre arbitrario en `forge.resources`: Forge solo reconoce `body`, `boat`, `travel` y `combat` como leases, además de `haki` y `weapon` como necesidades auxiliares. Añadir un lease nuevo requiere definirlo tanto en el registro de recursos de `polar_contracts.lua` como en el de `polar_forge.lua`, y conectar su adquisición, arbitraje, cesión y liberación al ciclo de vida. Hasta completar ese soporte, usa un recurso existente que represente la exclusión real o implementa el servicio dentro de un proveedor que ya sea dueño de esa operación.

### 3.5 Consumir una capacidad nueva

El contrato enumera solo los métodos que la función necesita. La función llama al proveedor con `ctx:Use`; no repite la lógica interna ni llama a la API de juego directamente si el proveedor ya la representa.

```lua
providers = { sample_scout = { "FindTarget", "StartRoute" } },
forge = { resources = { body = true, travel = true }, maxStepSeconds = 120 },
run = function(ctx)
    local okTarget, target = ctx:Use("sample_scout", "FindTarget", Config.TargetName)
    if not okTarget or not target or not ctx:IsCurrent() then return end

    local okRoute = ctx:Use("sample_scout", "StartRoute", target, {
        context = ctx,
        owner = ctx.id,
    })
    if not okRoute or not ctx:IsCurrent() then return end
end,
```

Forge valida que existan el proveedor y sus capacidades antes de ejecutar la función. Si la función intenta usar un método que no declaró, `ctx:Use` devuelve `capability_not_declared`.

## 4. UI sincronizada y configuración manual

Una opción normal se registra en la UI y actualiza su `Config`. Enlázala después de crear el control. `functionId` tiene que coincidir con el ID del contrato y `controlId` debe ser estable y único.

```lua
_ui.ToggleScout = Section:AddToggle({
    Name = "Auto Scout",
    Default = Config.AutoScout,
    Callback = function(value) Config.AutoScout = value == true end,
})

Forge:BindUI(_ui.ToggleScout, {
    functionId = "sample.scout",
    controlId = "sample_scout.auto_scout",
    mode = "sync",
    visibleWhen = function() return Config.ScoutMode ~= "Off" end,
    enabledWhen = function() return Config.AutoScoutAllowed == true end,
    safetyWhen = function() return not State.InCutscene end,
})
```

`visibleWhen` y `enabledWhen` solo devuelven `true` cuando la regla se cumple. `safetyWhen` tiene prioridad final: una preferencia manual no puede habilitar una acción insegura. Los overrides manuales explícitos se guardan en Polar DB:

```lua
Polar.Contracts:SetUIOverride("sample_scout.auto_scout", "visible", true)
Polar.Contracts:ClearUIOverride("sample_scout.auto_scout", "visible")
Polar.Contracts:SetSyncUIEnabled(false)
```

Cuando SyncUI se apaga, los controles vuelven a su estado visual inicial. Ocultar controles no borra los valores guardados. Para una UI manejada por la propia función, usa `mode = "manual"`.

### 4.1 Modos que viven dentro de una función

Si varias opciones son rutas excluyentes de una misma automatización, decláralas como features del contrato padre. No registres otro `Forge:Register` para cada ruta: el padre conserva el único ciclo de vida y el único lease.

```lua
Polar.Contracts:RegisterFeature("dragon_dojo", {
    id = "dragon_dojo.route.dragon_scale",
    name = "Auto Dragon Scale",
    group = "dojo_route",
    config = { enabled = { target = Config, key = "AutoDragonScale" } },
    ui = { mode = "sync" },
    control = _ui.TgAutoDragonScale,
    onDisable = function()
        setAutomationOption("AutoDragonScale", false)
    end,
})
```

`RegisterFeature(parentId, spec)` exige un `config.enabled` que apunte al valor real de `Config`. `group` identifica modos que se excluyen; `contractId` puede vincular una feature con un contrato de política ya existente, como un cooldown. La feature queda listada en `Contracts.Features` y en `parent.features`, pero no se convierte en una tarea Forge ni reclama recursos por separado.

Cuando el usuario enciende una ruta que compite con otra activa, la función puede solicitar un cambio con `Forge:RequestFeatureSwitch(parentId, requestedFeatureId, incumbentFeatureId)`. El modo actual sigue siendo el que ejecuta el loop. Forge muestra una solicitud en Info durante 45 segundos. Aceptarla apaga el modo actual y deja que el padre ejecute la nueva ruta; cancelarla o dejarla vencer apaga solo la solicitante. Si el modo actual deja de estar habilitado mientras la solicitud espera, Forge descarta la solicitud sin apagar la ruta nueva.

Para tareas Forge separadas, el árbitro abre la misma solicitud cuando una tarea recién activada pide un lease que ya usa una tarea en ejecución. Aceptar aplica una preferencia de prioridad temporal, cooperativa y no guardada en Polar DB; cancelar o vencer mantiene al dueño actual y apaga la solicitante. El permiso temporal dura mientras la solicitante siga habilitada y reclame ese recurso. No uses esta ruta para detener remotos o proveedores que no cooperan con el contexto.

## 5. Contexto, callbacks y limpieza

Usa el contexto en todo trabajo que pueda sobrevivir al paso actual:

- `ctx:Use(...)` para proveedores declarados.
- `ctx:MoveTo(...)` para movimiento que debe pertenecer a `travel`.
- `ctx:Wait(seconds)` para esperar y comprobar vigencia al terminar.
- `ctx:Spawn(fn, ...)` para una tarea hija con dueño Forge.
- `ctx:Connect(signal, fn)` para listeners que Forge desconecta al invalidar la tarea.
- `ctx:Guard(fn)` para rechazar callbacks con contexto vencido. Dentro de callbacks que esperan, vuelve a comprobar `ctx:IsCurrent()` tras cada espera.
- `ctx:ConfigWrite(table, key, value)` para un valor runtime que deba restaurarse al cancelar; se restaura solo si sigue presente el valor escrito por esa tarea.
- `Forge:RunTaskCallback(id, fn, ...)` para un evento externo que deba trabajar bajo el contexto persistente de una tarea activa. La propia función debe confirmar el dueño del recurso que necesita.

Llama a la limpieza de módulo en `stop`, `onSuspend` o `onYield`, según corresponda. Cancela el trabajo por el mismo `owner` con el proveedor que lo inició. No uses un listener global para disparar viajes, combate o remotos después de que la función se haya apagado.

Forge puede invalidar el contexto y cancelar tween, hilos y proveedores cooperativos. No puede deshacer un remoto que ya llegó al servidor ni detener una operación externa que ignora su contexto y su propietario. Por eso, antes de enviar cada remoto o empezar otra acción después de una espera, vuelve a validar `ctx:IsCurrent()`.

## 6. Migrar una función existente

1. Busca la llamada `Forge:Register` y conserva su ID. No registres otra tarea que haga el mismo trabajo.
2. Describe su tipo exacto, dependencias, recursos y requisitos en `contract`.
3. Declara los métodos de proveedor que usa. Sustituye las llamadas directas de la ruta automatizada por `ctx:Use` o `ctx:MoveTo`.
4. Conserva las opciones del usuario en `Config`; enlaza los controles con `Forge:BindUI`.
5. Mueve cada listener, `task.spawn` y operación cancelable al contexto. Comprueba el contexto tras esperas.
6. Define `stop`, `onYield`, `onResume` y `onSuspend` para limpiar solo el estado que posee la función.
7. Ejecuta `Polar.Contracts:Audit()` y revisa proveedores, capacidades, dependencias y linkages ausentes.
8. Pasa Real `check_script` al módulo y al contrato nuevo antes de cargarlo.

Las tareas antiguas que aún usan `Forge:Register` reciben automáticamente `legacy_adapter`. Conservan compatibilidad y aparecen en el conteo de auditoría. Ese adaptador documenta la tarea y sus recursos; no convierte por sí solo sus llamadas directas en llamadas de proveedor. Una función queda plenamente compatible cuando sus acciones y callbacks pasan por el contexto Forge.

Una función nueva está integrada de extremo a extremo cuando tiene un ID y tipo estables, declara sus dependencias y capacidades, reclama sus recursos en Forge, enruta acciones por el contexto, cancela el trabajo externo por propietario, enlaza la UI que corresponda y aparece sin errores en la auditoría. Que el contrato se registre no garantiza por sí solo que un callback antiguo o un remoto ya enviado se pueda cancelar; esas rutas deben cooperar explícitamente con el contexto.

## 7. Diagnóstico del contrato

```lua
local report = Polar.Contracts:Audit()
print(report.functions, report.completeFunctions, report.legacyFunctions)
print(report.providers, report.controls)
print(#report.unresolvedProviders, #report.unresolvedCapabilities)
print(#report.missingDependencies, #report.dependencyErrors, #report.missingLinkages)
```

`completeFunctions` cuenta contratos explícitos; `legacyFunctions` cuenta adaptadores. `unresolvedProviders` y `unresolvedCapabilities` indican una dependencia ausente o mal escrita. `missingDependencies` detecta IDs aún no registrados y `dependencyErrors` reporta ciclos. `missingLinkages` reporta referencias globales no invocables.

## Máximo de inventario dinámico

InventoryBoundFarm y AddInventoryRule pueden declarar maximumMethod junto a un máximo numérico de respaldo. El evaluador lee el conteo con el método method del proveedor y, si maximumMethod está disponible, usa su resultado como límite actual. Para inventario, declara maximumProvider = "inventory" y maximumMethod = "GetMaxStack"; conserva maximum como respaldo si el proveedor todavía no ofrece metadatos. Con scope = "feature", el tope apaga solo esa opción y deja la tarea padre activa para sus demás trabajos.

Prehistoric usa esta regla para Dinosaur Bones y Dragon Egg. Cada control también se revisa desde la actualización de estado para que el máximo lo desactive aunque la tarea todavía no esté ejecutándose.

## Regla de diseño

Forge tiene un solo dueño para cada automatización. Los módulos publican capacidades; los contratos las seleccionan; el proveedor conserva la implementación original; la función define su configuración y condiciones; Forge concede recursos y revoca contexto. Añade un contrato o proveedor estrecho por responsabilidad, no un segundo scheduler ni una copia del módulo que ya existe.
