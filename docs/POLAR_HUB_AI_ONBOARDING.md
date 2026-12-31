# Polar Hub — paquete de contexto para IA

## Para qué sirve este documento

Esta introducción está escrita para una IA que recibe estos archivos sin historial de conversación. Explica qué versión y arquitectura está documentando el repo, qué materiales leer, cómo usar el Workbench y qué afirmaciones requieren verificar el código o investigar el juego.

Este paquete describe Polar Hub desde la arquitectura introducida en 1.6.0 hasta el estado de fuente registrado como 1.9.2 en polar_version.lua. El repo de trabajo puede incluir cambios locales todavía no publicados; no infieras que el remoto ya contiene todo lo que ves aquí.

## Resumen rápido

Polar Hub es un script modular Luau para Blox Fruits. Su lógica se organiza alrededor de:

- **Forge**, que agenda tareas y arbitra recursos y ciclo de vida.
- **Polar Function Contracts**, que declaran qué es una función, qué Providers y capacidades puede usar, qué recursos necesita y qué condiciones la bloquean.
- **Providers**, que exponen interfaces globales como combate, inventario, viaje, mundo o navegación con estilo de llamada y permisos declarados.
- **SyncUI**, que vincula visibilidad y estado de controles con opciones y modos.
- **Polar Function Workbench**, que indexa código y documentos, diagnostica enlaces, arma contexto verificable para IA y conserva fallos y evidencia.

El modelo correcto es: una función conserva su lógica específica; Contracts declara su forma; Forge controla cuándo puede avanzar; los Providers median capacidades compartidas; SyncUI expresa condiciones de interfaz. La arquitectura no demuestra por sí sola las reglas del servidor de Roblox.

## Evolución desde 1.6.0

La versión actual declarada en polar_version.lua es 1.9.2, Build 192. Para entender el repo evita leerlo como si todo empezara en la versión actual:

- **1.6.0:** Polar Live Graph puso movimiento y automatización bajo recursos y contextos revocables; SyncUI añadió visibilidad condicional; Combat y Teleport recibieron rutas con owner y cancelación.
- **1.7.0:** Polar Function Contracts formalizó tipos, capacidades/providers, dependencias, condiciones, recursos y lifecycle. Forge incorporó límites de espera y validaciones. Las funciones nuevas debían declarar sus capacidades.
- **1.8.0:** Forge incorporó solicitudes cooperativas de cambio de prioridad; Contracts añadió Features subordinadas para que subfunciones compartan un padre sin duplicar tareas.
- **1.8.1:** Polar Combat centralizó ClusterMobs y restauración de NPCs por owner; Mastery conserva una fachada compatible.
- **1.8.2:** Prehistoric pasó a confirmar reparación y recolección mediante señales de evento o inventario. Auto Start Event y Auto Hop quedaron como opciones hijas de Fully Prehistoric; Auto Hop sigue siendo opt-in.
- **1.9.0:** Auto Pirate Raid y clustering para Castle; el Dojo reconcilia progreso vivo de todos los cinturones; el Workbench compara contratos con snapshots de Forge y ofrece un mapa de impacto más preciso.
- **1.9.1:** Dojo aplica perfiles temporales de objetivos por cinturón; los acercamientos de Sea Events al barco usan tween sin atajos de Home/portal y cancelan acciones cuando falla la ruta.
- **1.9.2:** Black deja la fase de navegación bajo Prehistoric; Sea Events aproxima al timón con el tween Polar incluso durante un bloqueo temporal del asiento y reintenta sentarse cuando se libera.

Estos son resúmenes del registro de versiones del repo. Para afirmar comportamiento actual, confirma los archivos fuente y ejecuta el Workbench; para una mecánica del juego, consulta evidencia de Real.

## Lectura recomendada

Lee en este orden:

1. **POLAR_HUB_AI_ONBOARDING.md** — este mapa del paquete, límites y flujo recomendado.
2. **ARQUITECTURA_POLAR_LIVE_GRAPH.md** — cómo Forge, Contracts, SyncUI, Providers y cancelación se relacionan.
3. **POLAR_FUNCTION_CONTRACTS.md** — campos reales, tipos, proveedores, creación/migración de funciones y carga de módulos.
4. **POLAR_FUNCTION_WORKBENCH.md** — comandos, panel VS Code, MCP, simulación e importación de evidencia.
5. **POLAR_FUNCTION_WORKBENCH_V2_SPEC.md** — diseño objetivo del Builder, Runtime Bridge, control y updates; cada sección marca qué no está implementado.
6. **POLAR_WORKBENCH_FAILURE_CATALOG.json** — fallos históricos y riesgos, cada uno con estado explícito. Un fix local no significa verificación en vivo.
7. **REAL_PREHISTORIC_AUDIT.md** y **real-evidence/blox-fruits-prehistoric.json** — afirmaciones investigadas sobre Prehistoric, sus límites y la versión registrada.
8. **GUIA_INVESTIGACION_EVENTOS.md** — método de investigación de eventos del juego y cómo separar evidencia de hipótesis.

Las guías explican intención y proceso. El código actual determina qué está declarado. Real aporta evidencia del cliente del juego; el código de cliente no revela necesariamente validaciones del servidor.

## Archivos de fuente útiles

Cuando el cambio lo requiera, contrasta documentación con estos archivos:

- polar_version.lua — versión, build y changelog.
- polar_contracts.lua — APIs de Contracts, tipos, Providers y SyncUI.
- polar_forge.lua — registro y scheduler de funciones, leases, contextos y transiciones.
- polar_updater.lua — detección y aplicación del update del hub.
- polar_inventory.lua — conteos y máximos de inventario.
- polar_dragon_dojo.lua — Dojo, cinturones, Draco, Blaze y Dragon Scale.
- polar_prehistoric.lua — evento, roles, roca, huevo y huesos.
- polar_custom_combat.lua — capacidades de combate, agrupado y restauración.
- core.lua, main.lua, loader.lua y sea*.lua — inicialización, orden de carga y funciones específicas de cada mar.

Los nombres y rutas del proyecto se pueden mover. Usa rg o polar_read_source para confirmar la ruta actual antes de editar.

## Cómo usar Polar Workbench

El Workbench no reemplaza las herramientas nativas de edición ni Real; los coordina:

1. Ejecuta polar_scan para refrescar código, docs y datos estructurados.
2. Usa polar_context_bundle con el ID de función para recibir contrato, Providers, consumidores, UI, fuentes documentales, fallos y evidencia.
3. Contrasta una regla crítica con polar_read_source y abre los archivos completos con las herramientas nativas del repo.
4. Usa polar_failures para conocer regresiones o límites de protección.
5. Investiga con Real los hechos del juego que el código no puede demostrar.
6. Edita con las herramientas nativas del proyecto; el MCP actual de Workbench es de análisis/lectura y genera índices locales, no cambia el código principal.
7. Ejecuta polar_scan y polar_check; revisa diff, impacto y simulaciones aplicables.
8. Solo declara una función verificada en juego si hay una señal observada y evidencia de esa sesión.

Consultas independientes se pueden hacer en paralelo. Las ediciones y decisiones que dependan de esos resultados deben ocurrir después, con el índice actualizado.

El Context Bundle acelera la lectura, pero no es fuente de verdad incuestionable. La IA debe abrir las fuentes, indicar si algo fue inferido y reportar dinámicos o unknown.

## Capacidades MCP actuales

El servidor local tools/polar_workbench_mcp.py ofrece:

- polar_scan
- polar_list_functions
- polar_show_function
- polar_impact
- polar_code_graph
- polar_import_runtime_snapshot
- polar_runtime_snapshot
- polar_context_bundle
- polar_list_providers
- polar_failures
- polar_check
- polar_simulate
- polar_evidence
- polar_read_source

Gemini/Antigravity necesita configurar el servidor MCP con el ejemplo de POLAR_FUNCTION_WORKBENCH.md y tener permiso para ejecutar Python en la carpeta del repo. Puede comparar un snapshot de Forge exportado manualmente con `Polar.Forge:DescribeRegistry()`; no tiene conexión viva, no edita fuente, no publica a GitHub y no controla una sesión de Roblox.

## Simulación, fallos y evidencia

Las simulaciones usan mocks para revisar reglas de contrato como máximo de inventario, cooldown, contexto invalidado, fallo de Provider y exclusión de recursos. No ejecutan el cuerpo Luau ni reproducen la lógica de Roblox. Un escenario pasado confirma el modelo de prueba, no gameplay.

El catálogo distingue, entre otros, corrección en fuente sin confirmar en vivo, contrato presente sin confirmar en vivo, cobertura parcial y riesgo residual. No conviertas source-fix-present-live-unverified en verified-live sin observación.

La evidencia de Prehistoric del paquete registra Blox Fruits placeId 7449423635 y placeVersion 479 como observación histórica. Sin snapshot vivo importado, frescura es unknown. Mismo placeVersion tampoco prueba todas las mecánicas; versiones o hashes cambiados invalidan claims relacionados y requieren revisión.

## Polar en vivo y actualizaciones

Forge actualmente ejecuta y arbitra tareas dentro del proceso de Polar. Workbench puede recibir una observación puntual exportada por `Polar.Forge:DescribeRegistry()` y compararla con los contratos estáticos. No tiene un Runtime Bridge conectado al estado vivo, así que no puede leer automáticamente qué función corre ni detenerla desde MCP.

Polar sí contiene polar_updater.lua. Ese updater consulta versiones y puede descargar main.lua de un SHA, compilarlo, guardar la base, invocar Forge:PanicStop y volver a ejecutar el hub. Es un reload del hub completo, no un parche de una función individual. El Workbench no debe inventar otro cargador ni decir que una actualización funcionó sin observar la nueva sesión. La integración de control y apply, junto al rollback completo, está descrita como diseño futuro en POLAR_FUNCTION_WORKBENCH_V2_SPEC.md.

## Límites y reglas para la IA

- No prometas cero errores: declara los hallazgos y las partes que el parser no resolvió.
- No cambies estilo de método, nombre de Provider o resource sin verificar su implementación y registro.
- No hagas que una Feature cree una tarea Forge duplicada si pertenece a una tarea padre.
- Toda acción larga requiere owner, cancelación cooperativa y comprobación de contexto vigente.
- No cuentes una interacción como éxito sin señal observable apropiada.
- No trates documentación histórica como evidencia actual del juego.
- No asumas que el estado local está publicado en GitHub.
- No envíes acciones a Real o al juego desde el Context Bundle. Las herramientas con efectos requieren permisos propios y aprobación explícita.
- Si código, docs y evidencia discrepan, presenta el conflicto con enlaces y no rellenes el hueco con una suposición.

## Qué puede afirmar la IA al terminar

Al reportar un cambio, separa:

1. Qué archivos editó.
2. Qué contratos, Providers, UI o recursos se ven afectados.
3. Qué verificaciones estáticas y escenarios mock pasaron.
4. Qué evidencia Real se obtuvo y en qué juego/versión.
5. Qué quedó dinámico, sin cliente inyectado o no confirmado.

Ese formato permite que la siguiente IA continúe desde hechos rastreables en vez de volver a inferir la arquitectura.
