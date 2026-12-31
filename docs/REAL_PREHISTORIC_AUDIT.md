# Auditoría de Prehistoric Island

## Alcance y evidencia

La revisión cubre el evento de Prehistoric Island en Blox Fruits, Sea 3, `placeId 7449423635`, `placeVersion 479`, y el sistema de Polar que lo detecta, inicia, navega y ejecuta tareas. El Dojo queda fuera salvo cuando Fully Prehistoric lo invoca como proveedor de materiales para el Volcanic Magnet.

Se hizo un rebuild fresco del índice MCP de Real en la sesión actual: 4,690 scripts, 41,671,763 bytes, cero fallos de decompilación. RealIndexer hizo una pasada con fuente y strings sobre rutas de Prehistoric, Volcano, DragonEgg, RaidStatus, IslandLocationLookup, CraftingRecipes y DragonHunter: 14 scripts, 77,831 bytes, 884 strings y cero fallos. Usé `Search`, `GetSource`, `InspectConnections`, `ListRemotes` y `FindTagged`.

La inspección viva encontró el remote `RE/PrehistoricEvent` y una conexión activa a `OnClientEvent`, pero no encontró una instancia viva de la isla, un participante local ni huevos etiquetados. La mecánica del evento se pudo revisar por código; no se reprodujo un evento activo.

## Qué confirma el cliente del juego

`ReplicatedStorage.Controllers.PrehistoricIslandClient` observa el tag `PrehistoricIslandDragonEgg`. Si el jugador no tiene el atributo `PrehistoricIslandParticipant`, el cliente elimina el `ProximityPrompt` local del huevo. Al recibir `CollectedDragonEgg`, elimina los prompts de los huevos restantes. `PlayRelicHitEffect` solo muestra el highlight, movimiento y sonido del golpe a la reliquia.

`ReplicatedStorage.Controllers.UI.RaidStatus` escucha `RE/PrehistoricEvent` y actualiza el HUD para `Rocks`, `Mobs`, `UpdatePressure`, `ListenToRelicHealth` y `HideLabels`. Al escuchar `ListenToRelicHealth`, enlaza la vida y la vida máxima de `Core.PrehistoricRelic`. El timer oficial llega por `Remotes.Raids` con `StartTimer` y `Finished`.

Estos módulos exponen estado y efectos del evento, no la decisión del servidor sobre quién puede iniciar, reparar una grieta, dañar una reliquia o recibir un huevo. Esas validaciones no están en el código de cliente indexado.

## Cómo lo organiza Polar

- **Fully Prehistoric** coordina la búsqueda de isla, el evento, los huevos y los huesos. Sin magnet, el modo elegido puede pausar, navegar de todos modos o intentar fabricarlo; la fabricación exige Yellow Belt, 15 Blaze Embers y 10 Scrap Metal. La ruta de materiales delega al módulo de Dojo.
- **Auto Hunt Island** pide `AutoSail` a Sea Events y ajusta el peligro a 6 mientras no hay isla. Al detectar la isla, apaga `AutoSail`.
- **Auto Volcano Holes** y **Auto Defend Relic** se ejecutan sobre la isla. Si ambos están activos, `ComputePolarRole` considera participación, vida de reliquia, presión, número de rocas activas y roles de aliados.
- **Auto Dragon Eggs** exige `PrehistoricIslandParticipant`; el módulo también evita volver a intentar el mismo huevo después de un fallo.
- **Auto Dino Bones** localiza pickups con prompt o `TouchTransmitter`, los ordena por distancia y los recoge.
- La estrategia de aliados ofrece `Auto`, `Manual` y `Solo`; `PolarRole` puede forzar Volcano o Defend. Los overrides de reliquia y presión pueden superar la distribución normal de roles.
- La tarea `prehistoric_island` se registra en Forge con prioridad 77. Cuando trabaja localmente pide `body`, `travel`, `combat` y `haki`. `onYield` y `onSuspend` sueltan el hover y cancelan movimiento. Las opciones de aliados y ajustes se enlazan a SyncUI: aliados y roles manuales solo en Manual; rol y overrides mientras no sea Solo.

## Hallazgos de lógica

### 1. Dos controles del dropdown no funcionan como tareas independientes

`Auto Start Event` y `Auto Hop (No Island)` aparecen en la lista `Auto Tasks`, pero `isPrehistoricOwned()` no los incluye. Además, `stepAutomation()` solo consulta `AutoStartEvent` y `AutoHopIfNoIsland` dentro de la rama `FullyPrehistoric`.

Resultado: activar solo `Auto Start Event` no habilita la tarea Forge. Activar `Auto Hunt Island` junto con `Auto Hop` tampoco dispara el salto de servidor si Fully Prehistoric está apagado. Si se pretendían usar como modificadores de Fully Prehistoric, la UI no expresa esa dependencia ni oculta esos controles fuera de ese modo. `StopAll()` tampoco limpia esos dos valores, por lo que quedan preferencias guardadas para el siguiente arranque.

Referencias: `polar_prehistoric.lua`, `isPrehistoricOwned` cerca de línea 2001, las comprobaciones en `stepAutomation` cerca de 2100 y 2154, `StopAll` cerca de 1350 y el dropdown cerca de 2365.

### 2. Reparar una roca se considera éxito antes de confirmar el resultado

`PatchVolcanoRockOnce()` incrementa `RocksPatchedSession` y marca `DidContribute` después de invocar un prompt o intentar atacar/disparar. En la ruta Bazooka/Cannon, el resultado de `ShootGunEvent:FireServer(targetPos)` se ignora. En la ruta de respaldo, tampoco se comprueba el retorno de `performAttack()`.

No se espera a que desaparezca o cambie la roca, ni a que baje el contador `ActiveRocks`. Si el tiro falla o el objetivo no era una grieta, Polar puede informar contribución y cierre sin que el juego haya confirmado ninguno. Como `DidContribute` participa en la prioridad de `GuaranteeParticipation`, ese falso positivo también puede impedir que la función siga buscando una contribución real.

La selección de rocas es heurística: acepta vida positiva, prompt activo, neon naranja/rojo o efectos activos; si la carpeta esperada falta, busca nombres parecidos en `Core`/`Interior`. Puede clasificar una pieza visual como objetivo sin una etiqueta inequívoca de evento.

Referencias: `isRockActive` y `GetActiveVolcanoRocks` cerca de líneas 570–650; `fireDestructibleGunAt` y `PatchVolcanoRockOnce` cerca de 1120–1205.

### 3. Un pickup de hueso fallido puede quedar descartado hasta el siguiente evento

`CollectBoneOnce()` agrega el objeto a `VisitedBones` antes de intentar moverse o interactuar. Luego no comprueba que el conteo de inventario haya aumentado y devuelve éxito tras el intento. Si el movimiento está bloqueado, el prompt falla o el objeto no se recoge, ese pickup se filtra de búsquedas posteriores mientras la instancia siga viva.

El movimiento también se ignora en esta función y en las rutas de roca/huevo: se llama a `safeMoveTo`, pero no siempre se verifica su retorno antes de seguir con la interacción. Un bloqueo de Forge o una ruta cancelada puede convertirse en intentos repetidos desde una posición incorrecta.

Referencia: `CollectBoneOnce` cerca de línea 1321; llamadas a `safeMoveTo` en `PatchVolcanoRockOnce` y `CollectEggOnce` cerca de líneas 1165–1319.

### 4. Estado de «contribución» y estado autoritativo del evento están mezclados

`DidContribute` se actualiza a partir de que Polar intentó la acción. En cambio, las señales del juego son los contadores `Rocks`/`Mobs`, la presión, la vida de reliquia y el evento de huevo. El código actual no vincula la confirmación de contribución a un cambio observado en esas señales. Esto hace que la tarjeta de estado y las prioridades puedan adelantarse al resultado del servidor.

## Conclusión

La estructura general sí separa la isla, el evento, la recolección y la defensa, y los recursos de movimiento/combate están declarados ante Forge. Los problemas más concretos están en la frontera entre intención y confirmación: dos toggles del dropdown dependen de Fully Prehistoric sin que la UI lo declare, y las acciones de roca/hueso pueden reportar avance antes de comprobar el cambio real.

La auditoría original fue de lectura: no se activó el evento ni se dispararon remotes. La siguiente sección registra la corrección local.

## Corrección local posterior (v1.8.2)

- polar_inventory.lua ahora expone GetMaxStack() leyendo ItemConfig.Generated.Configs; las entradas de Dinosaur Bones (585) y Dragon Egg material (565) se siembran incluso con cantidad cero. polar_contracts.lua declara el método.
- polar_prehistoric.lua toma conteo y máximo desde Polar Inventory y declara ambas reglas feature-scoped en Contracts. Al llegar al máximo apaga y bloquea el toggle individual de ese material, notifica una vez y lo vuelve a habilitar cuando el inventario baja del límite. El modo Fully solo se apaga por tope si ambos materiales llegan al máximo y StopAtCaps está activo.
- Las reparaciones solo suman contribución después de observar una baja del contador Rocks recibido del evento, la desaparición del objetivo o su Health llegando a cero. Los intentos sin señal vencen y quedan en pausa breve para permitir reintento.
- Los huevos requieren aumento local de inventario para contarse como obtenidos. CollectedDragonEgg marca el evento como consumido y refresca el inventario, pero por sí solo no afirma que el jugador local recibió el material.
- Los huesos solo pasan a VisitedBones al aumentar Dinosaur Bones en el inventario; un movimiento fallido o un intento sin cambio conserva el pickup elegible para reintentar.
- Auto Start Event y Auto Hop son controles hijos de Fully Prehistoric y se ocultan al apagarlo. Auto Hop mantiene valor predeterminado apagado y solo puede correr dentro de Fully.
- Stop All Prehistoric también sincroniza esos controles con el estado apagado.

El cambio queda registrado en v1.8.2. No se ejecutó la automatización durante esta revisión. El índice de Real cubrió 4,690 scripts de Blox Fruits (place version 479). Real reportó cero errores en Prehistoric, Contracts y Version; Inventory conserva cuatro diagnósticos de referencias require dinámicas preexistentes para Global e ItemReplicationService. La revisión estática no sustituye una reproducción del evento en vivo.
