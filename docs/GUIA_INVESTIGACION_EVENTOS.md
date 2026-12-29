# Guia de Investigacion Profunda para Nuevos Eventos en Polar Hub

Este documento define el protocolo obligatorio para investigar, diseñar, implementar y validar eventos nuevos (o actualizaciones de eventos existentes) en **Polar Hub** para Blox Fruits (Update 31+), junto con la base reutilizable ya construida y las lecciones reales aprendidas durante la depuracion de **Navidad 2026**.

---

## 1. Por que es critico investigar a fondo antes de programar

En las actualizaciones recientes de Blox Fruits (Update 31+), los eventos dejaron de ser misiones simples de "hablar con NPC -> farmear mobs". Ahora combinan UI en React, protocolos por tokens en red, cinemáticas con bloqueo de personaje, salas instanciadas bajo el mapa y decenas de minijuegos distintos bajo un mismo sistema.

Cuando se intenta programar un evento "de memoria" o asumiendo comportamientos genericos sin leer primero todos sus scripts reales, aparecen fallos silenciosos en cadena. Ejemplos reales ocurridos y corregidos en **Navidad 2026** ([polar_events.lua](file:///c:/SCRIPT_LUA/polarhub_repo/polar_events.lua)):

| Suposicion generica que fallo | Realidad verificada en el codigo del juego | Solucion definitiva aplicada |
| :--- | :--- | :--- |
| Tag `ChristmasIndoors` en `Character` | El juego etiqueta a `Players.LocalPlayer`, no al `Character` | `IsIndoors()` revisa `LocalPlayer`, luego `Character` y fallback de sala (`Y < -4500`) |
| Botones de dialogo responden a `MouseButton1Click` | La UI React de `DialogueGui` (`OptionsList` / `PageButton`) solo conecta `.Activated` | `FireButtonCleanly()` y `AdvanceIndoorsDialogue()` disparan `.Activated` + failsafe por token |
| Aros interiores (`RoomRings`) se completan con clic fijo en pantalla | El protocolo real usa `ChristmasEvent:FireServer("RoomRing", id)` y datos de `OnClientEvent` | Escuchar `RoomScene` (`Ring`, `Free`, `Give`, `Unwrap`, `Finish`, `End`) en `SetupConnections()` |
| Raycast desde `+18` studs arriba de `ChimneyPointer` detecta el suelo de salida | `ChimneyPointer` esta `+5.6` st sobre `FinishCF` y debajo de `Mantel`/`Ledge`; el raycast caia en el techo/repisa | `ResolveRoomFloorPos()` lanza raycast desde `refY + 3.5` y prioriza `ExitZone` (`TouchInterest`) |
| Cualquier enemigo o prop encontrado en interiores pertenece a tu sala | Varias `ChimneyRoom` coexisten a `Y < -4500` y se cruzaban objetivos entre casas | Aislamiento espacial en `FindIndoorEnemy()` (`+-75` st XZ, `+-30` st Y) y `<= 140` st para props |
| Todas las chimeneas son solo dialogo o combate | `ChristmasLocal.HouseFx` contiene **41 modulos** distintos (`RichMan` con `MingVase`, `SnowGlobe` con cañon y `ButtonR2`, `Inspector` con `Outline.Adornee` y un campo `Outline` de tipo `Color3`, `Nutcracker`, `Decoy` con teclas `1..5`, `Shafi`, `SnowballFight`, etc.) | Auditar los 41 submodulos y construir solvers especificos dentro de `SolveHouseSpecificMinigames()` |
| Cajas y drops se pueden golpear/reclamar al instante | `CandySpill` tiene vuelo parabolico (`0.5 + dist/90`) antes de `CandySpillClaim`; `GiftBox` tarda `~0.7s` (`GIFT_MOB_WINDUP`) en spawnear ladrones | Esperas calculadas exactamente segun las constantes reales del cliente |
| El AutoFarm central y los teleports no interfieren | `BodyVelocity`/`PolarFarmPlat`/`ServerSeated` rompen llamadas oficiales como `ChristmasSleigh:FireServer("Call")` | `Polar.AutoFarmPaused` en [core.lua](file:///c:/SCRIPT_LUA/polarhub_repo/core.lua#L4168-L4183) + `PrepareCharacterForSleigh()` |

**Conclusion practica:** invertir tiempo al inicio en leer **todos** los modulos del evento evita horas de parches a ciegas, elimina crashes de tipo de dato (como `Color3` vs `Instance`) y garantiza compatibilidad con cada variante real.

---

## 2. Base reutilizable ya disponible en Polar Hub

Antes de crear codigo nuevo desde cero, apalancate en la infraestructura ya integrada:

1. **Carga automatica desde el nucleo ([core.lua](file:///c:/SCRIPT_LUA/polarhub_repo/core.lua#L5729-L5750) y [main.lua](file:///c:/SCRIPT_LUA/polarhub_repo/main.lua)):**
   - `core.lua` carga `polar_events.lua` via `getgenv().PolarLoadScript("polar_events.lua")` con fallback local (`readfile`) y remoto (GitHub raw con cache-buster).
   - `PolarUseLocal = true` permite probar cambios locales en caliente sin subir antes a GitHub.

2. **Pausa cooperativa con AutoFarm y FastAttack ([core.lua](file:///c:/SCRIPT_LUA/polarhub_repo/core.lua#L4168-L4183), [core.lua](file:///c:/SCRIPT_LUA/polarhub_repo/core.lua#L4542-L4545)):**
   - Asignar `Polar.AutoFarmPaused = "Events"` detiene temporalmente el bucle principal de AutoFarm y Custom Combat y libera hover/plataforma.
   - Siempre limpiar `if Polar.AutoFarmPaused == "Events" then Polar.AutoFarmPaused = nil end` tanto cuando el evento quede inactivo como dentro de la funcion de limpieza (`_PolarEventsCleanup`).

3. **Ciclo de vida seguro ante Hot-Reload ([polar_events.lua](file:///c:/SCRIPT_LUA/polarhub_repo/polar_events.lua)):**
   - Patron `SESSION_ID = (getgenv()._PolarEventsSession or 0) + 1` con `IsAlive()`.
   - Funcion global de limpieza (`getgenv()._PolarEventsCleanup`) que desconecta todas las conexiones en `State.Connections`, limpia tablas de estado/cache, elimina ESP, suelta `ReleaseCombatHover()` y restaura `Polar.AutoFarmPaused`.

4. **Utilidades de transporte, combate y UI ya probadas:**
   - **Movimiento:** `MoveToCF()` envolviendo `Polar.Teleport:To` y `CancelMove()`.
   - **Desmontaje limpio antes de vehiculos/vehiculos del evento:** `PrepareCharacterForSleigh()` (cancela movimiento, libera hover, borra `Polar_PlayerHover` y `PolarFarmPlat`, desmonta `ServerSeated` via `ServerSeat:FireServer("Stand", nil)`).
   - **Combate:** `EnsureCombatHover()`, `ReleaseCombatHover()`, `FightEnemyModel()`.
   - **Interaccion UI moderna:** `FireButtonCleanly()` (`.Activated` primero, luego fallback), `AdvanceIndoorsDialogue()`, `TriggerIndoorPromptOrClick()`.
   - **Diagnostico:** reporte automatico de errores en `Polar.Diagnostics.ErrorLog` desde el loop principal para poder inspeccionarlos en vivo.

---

## 3. Protocolo obligatorio en 7 fases para investigar un nuevo evento

Cada vez que salga un evento nuevo o cambie uno existente, sigue estas 7 fases en orden estricto usando las herramientas del cliente (`real` MCP) y nunca pases a programar sin completar las fases 1 a 5.

### Fase 1: Inventario estatico de scripts, carpetas y remotes
Objetivo: encontrar **todo** el codigo del evento en el cliente sin asumir nombres.

1. Buscar scripts relacionados con `search-scripts` y `script-grep` usando terminos clave del evento (nombre de festividad, moneda del evento, isla temporal, jefes, gacha o NPCS nuevos) en:
   - `LocalPlayer.PlayerScripts`
   - `ReplicatedStorage` (especialmente submodulos de UI, controllers y configs)
2. Listar remotes relevantes con `search-instances` o inspeccion directa en:
   - `ReplicatedStorage.Remotes` (ej. `CommF_`, eventos propios del evento)
   - `ReplicatedStorage.Modules.Net` (`RE/`, `RF/`, `UE/`)
3. Buscar en `workspace` carpetas de mapa, pads, portales, cajas coleccionables o arenas temporales con `search-instances`.

### Fase 2: Lectura exhaustiva hasta las ultimas hojas (submodulos)
Objetivo: **no leer solo el controlador principal**. Si un script tiene una carpeta de submodulos o variantes (como `ChristmasLocal.HouseFx` con 41 archivos), hay que leerlos **todos**.

1. Usar `get-script-content` en lotes pequenos (maximo **3 llamadas concurrentes por turno** para evitar timeouts del cliente Roblox).
2. Seguir cada `require(...)` hasta llegar a:
   - Tablas de configuracion (`Config`, constantes de tiempos, distancias, alturas, radios de arena, premios).
   - Handlers por variante (`HouseFx.*` o equivalentes): anotar exactamente que modelo, tag, remote, tecla o clic espera cada variante.
3. Si existe interaccion por dialogo o tienda/gacha, leer tambien los modulos compartidos (`DialogueController`, `Shop`, `Gacha`, etc.) para confirmar como enlaza sus eventos de clic o respuestas.

### Fase 3: Mapeo completo de red, tags y atributos
Objetivo: conocer la maquina de estados exacta entre cliente y servidor.

1. Con `script-grep`, buscar en los scripts del evento todas las ocurrencias de:
   - `FireServer`, `InvokeServer`, `OnClientEvent`
   - `HasTag`, `AddTag`, `GetTagged`, `GetInstanceAddedSignal`
   - `GetAttribute`, `SetAttribute`, `GetAttributeChangedSignal`
   - `GetServerTimeNow`
2. Para **cada tag y atributo**, verificar explicitamente sobre **que `Instance` exacta** se coloca:
   - ¿Es `LocalPlayer`? ¿`LocalPlayer.Character`? ¿`HumanoidRootPart`? ¿`workspace`? ¿Un modelo del mapa?
3. Validar firmas en tiempo real usando `remote-spy` e `inbound-spy` mientras activas manualmente una accion del evento (abrir una caja, entrar por un portal, hablar con un NPC, usar el transporte del evento).
4. Anotar todos los comandos y argumentos de `OnClientEvent` (por ejemplo cues, tokens numericos, `CFrame` de retorno o cooldowns por instancia).

### Fase 4: Geometria real, salas instanciadas y bloqueos de personaje
Objetivo: impedir que el personaje se atasque contra techos, paredes, cutscenes o salas vecinas.

1. Inspeccionar la jerarquia real en `workspace` usando `get-descendants-tree`, `get-property` y `eval`:
   - Coordenadas exactas, tamano (`Size`), partes solidas (`CanCollide`) vs visuales, y presencia de `TouchInterest` (`ExitZone`), `ProximityPrompt` o `ClickDetector`.
   - Verificar **donde estan los techos, marcos y vigas** respecto a los marcadores visuales (en Navidad, la flecha visual `ChimneyPointer` estaba debajo de `Ledge`/`Mantel`).
2. Comprobar si el evento crea **varias salas simultaneas en paralelo** (por ejemplo debajo del suelo en `Y < -4500`):
   - Siempre limitar toda busqueda de enemigos, objetos o zonas de salida por ventana espacial estricta en **XZ e Y** relativa al `HumanoidRootPart`.
3. Verificar que hace el juego durante transiciones o cinemáticas:
   - ¿Fija `hrp.Anchored = true`? ¿Pone atributo `DisableMovement`? ¿Aplica transformaciones (`isTransformed`)? ¿Sienta al personaje (`ServerSeated`)?
   - Mientras haya bloqueo activo, el script debe **esperar sin forzar movimientos**.

### Fase 5: Auditoria de UI, botones e inputs de usuario
Objetivo: usar el mecanismo de entrada que realmente dispara los callbacks del juego.

1. Inspeccionar la UI del evento con `dump-visible-ui` o `eval` sobre `PlayerGui` / `CoreGui`.
2. Comprobar que evento tiene conexion real en cada boton (`Activated`, `MouseButton1Click`, `MouseButton1Down`, etc.). En UIs de React recientes, `.Activated` suele ser la unica señal conectada.
3. Verificar si algun minijuego depende de teclas (`UserInputService` / `VirtualInputManager`, ej. `One..Five` o `ButtonR2`) o raycasts desde camara sobre una parte del mundo (`ClickScreenWorldPos`).
4. Siempre verificar tipos reales (`typeof(val) == "Instance"`) antes de leer propiedades como `.Adornee` o `.Parent` cuando se inspeccionan tablas o upvalues.

### Fase 6: Integracion en Polar Hub (sin regresiones)
Objetivo: construir codigo limpio, tolerante a fallos y compatible con todo el resto del hub.

1. Reutilizar las primitivas existentes (`Polar.AutoFarmPaused`, `MoveToCF`, `EnsureCombatHover`/`ReleaseCombatHover`, `PrepareCharacterForSleigh`, `FireButtonCleanly`, `IsAlive()`).
2. Agregar un **failsafe inteligente** para cada bloqueo posible:
   - Cooldown por instancia cuando una accion falle o cancele.
   - Timeout maximo por escena/objetivo para no quedarse congelado indefinidamente.
   - Verificacion constante de `IsAlive()` y limpieza garantizada al recargar.
3. No romper funciones existentes en [core.lua](file:///c:/SCRIPT_LUA/polarhub_repo/core.lua), `sea1.lua`, `sea2.lua`, `sea3.lua` ni `polar_sea_events.lua`.

### Fase 7: Pruebas en vivo, validacion de consola y sincronizacion de espejos
Objetivo: comprobar funcionamiento real en el cliente antes de dar nada por terminado.

1. Sincronizar los archivos editados en los tres puntos requeridos:
   - Repositorio: `c:\SCRIPT_LUA\polarhub_repo\`
   - Espejo raiz: `c:\SCRIPT_LUA\`
   - Workspace vivo del ejecutor: `%LOCALAPPDATA%\Real\workspace\`
2. Verificar en cliente activo (`real` MCP):
   - Compilacion limpia con `loadstring(readfile(...))`.
   - Recarga en caliente y revision de UI real (`TabView_Events` y textos dinamicos).
   - Consola sin errores ni advertencias nuevas (`get-console-output` con `severity: "problems"`).
   - Prueba funcional real de cada flujo (entrada -> resolucion -> salida -> estado limpio posterior como `AutoFarmPaused == nil` y `IsIndoors() == false`) y verificacion del estado de remotes/contadores antes y despues.
3. Verificar hashes `SHA256` identicos entre repositorio, raiz y workspace antes de hacer `git commit` y `git push`.

---

## 4. Checklist rapido antes de aprobar un modulo de evento

- [ ] Se leyeron todos los scripts y submodulos hijos del evento en el cliente (hasta el ultimo nivel).
- [ ] Todos los tags y atributos especifican exactamente en que instancia viven (`LocalPlayer`, `Character`, `workspace`, etc.).
- [ ] Todos los remotes (`FireServer`, `InvokeServer`, `OnClientEvent`) y tokens estan verificados contra codigo real y/o `remote-spy`.
- [ ] Los botones de UI disparan `.Activated` (y no solo `MouseButton1Click`) cuando usan React.
- [ ] Raycasts de suelo/navegacion evitan colisionar con techos o adornos superiores, y todas las busquedas en salas instanciadas filtran en XZ e Y.
- [ ] Se respetan cutscenes (`Anchored`, `DisableMovement`, transformaciones) y se limpia hover/asiento antes de teleports o vehiculos del evento.
- [ ] `Polar.AutoFarmPaused` se activa al intervenir y se libera limpiamente al pausar, desactivar o recargar.
- [ ] Compilacion, consola (`0` errores), pruebas en vivo y espejos `SHA256` verificados antes del push a GitHub.
