# Polar Live Graph + Function Contracts — v1.7.0

**Estado:** implementado en Forge y conectado a contratos, servicios proveedores, controles UI y tareas de Dojo/Draco y Prehistoric.

Polar Live Graph organiza funciones, recursos y módulos alrededor de un solo supervisor. La lógica de cada función conserva sus pasos, mientras Forge decide cuándo puede actuar y revoca su permiso cuando cambian sus condiciones.

## Funciones vivas

Cada tarea registrada puede declarar:

- `when`: condiciones de disponibilidad.
- `needs`: recursos exclusivos que requiere, como `body`, `boat`, `travel` y `combat`.
- `step(ctx)`: un avance pequeño y supervisado de su trabajo.
- `onYield`, `onResume`, `onSuspend` y `stop`: transiciones explícitas de su ciclo de vida.

Forge concede todos los recursos solicitados como una unidad. Si una tarea pierde cualquiera de ellos, su generación queda revocada, se cancela el viaje de su propietario y la tarea ya no puede iniciar otra acción con un contexto viejo. Una tarea no puede usar Polar Combat o Polar Teleport si no posee el recurso correspondiente.

Dojo/Draco, Prehistoric y Sea Events declaran sus recursos ante Forge. Así, una ruta de Sea Events, una actividad local de Prehistoric y un objetivo de Dojo no mueven el personaje a la vez. Cuando una tarea cede, mantiene la configuración que inició para que su tarea dependiente pueda terminar; al detener Dojo, se restauran las opciones que Dojo había tomado prestadas.

## Polar SyncUI

`Polar.SyncUI` enlaza controles con condiciones que determinan su visibilidad. Forge vuelve a evaluar esos enlaces durante el ciclo del supervisor. Los controles de modo Manual y de configuración de aliados en Prehistoric aparecen solo cuando el modo seleccionado los necesita; al elegir Solo, quedan ocultos sin borrar las preferencias guardadas.

La tarea también valida su modo antes de actuar. Ocultar un control no es el único control de seguridad: una preferencia guardada no puede autorizar una acción que el modo actual excluye.

## Módulos proveedores

Los servicios Polar publican sus capacidades en `Polar.Contracts`: combate, inventario, teleport/travel, mundo/detección, misiones, mastery, tree farm, DB, server hop, timers, alerts, ESP, eventos y utilidades globales. Cada proveedor registra métodos existentes y si usan llamada `:` o `.`. Una función explícita declara el proveedor y los métodos permitidos; `ctx:Use` rechaza capacidades no declaradas, exige el recurso correspondiente y vuelve a validar el contexto al terminar la llamada.

Polar Teleport recibe el contexto y el propietario de la tarea. Sus atajos existentes, incluido Home, se conservan. Al revocar el permiso de viaje se cancela la ruta del propietario antes de que pueda comenzar otro movimiento. Un viaje manual invalida y pausa al dueño actual de `travel`, y la concesión vuelve a las automatizaciones cuando el viaje termina. Home comprueba si existe una ruta en curso y se ejecuta después de revocarla. El tween mantiene el máximo de 230.

## Reglas de transición

1. Forge evalúa políticas y guardas del contrato, dependencias, condiciones y recursos pedidos.
2. Concede el conjunto completo de recursos a una sola tarea.
3. Al pausar, cambiar la condición o detener una tarea, invalida su generación y cancela sus movimientos.
4. Libera los recursos y permite avanzar a la siguiente tarea elegible.
5. Al reanudar, crea un contexto nuevo; el contexto revocado nunca vuelve a ser válido.
6. Los callbacks y tareas hijas asociados al contexto se invalidan al cancelar; las operaciones externas deben cooperar con su contexto o exponer cancelación por propietario.

Las rutinas que todavía usan `Forge:Register` reciben un contrato adaptador con sus recursos, prioridad y transiciones. `Polar.Contracts:Audit()` distingue adaptadores de contratos explícitos, lista proveedores o capacidades ausentes y detecta dependencias colgantes. Las funciones nuevas deben usar `Forge:RegisterFunction` y declarar sus capacidades.

Los tipos exactos aplican reglas compartidas: `InventoryBoundFarm` apaga una opción al alcanzar su máximo declarado y `CooldownBound` puede bloquear una tarea mientras dure su cooldown. Se pueden añadir tipos con `RegisterTypeRule`. Los enlaces `SyncUI` declaran función, control y modo; las preferencias manuales persistidas tienen prioridad sobre las reglas automáticas, y las guardas de seguridad conservan la prioridad final.

## Verificación de la versión

Real analiza los módulos cambiados antes de publicar. El reporte debe distinguir errores previos del proyecto de errores introducidos por el cambio; el archivo de implementación y Forge deben quedar sin diagnósticos.
