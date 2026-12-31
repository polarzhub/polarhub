# Polar Function Workbench — arquitectura completa

**Documento de diseño:** Polar Function Workbench 2.0
**Proyecto:** Polar Hub
**Objetivo:** que una persona o una IA pueda entender la arquitectura real de Polar, proponer funciones compatibles, anticipar el impacto de cambios, revisar regresiones y, con autorización explícita, observar y controlar una sesión activa.

Este documento separa la capacidad que ya existe de la que requiere trabajo futuro. El Workbench analiza código, declaraciones y evidencia recibida. No puede deducir por sí solo reglas ocultas del servidor ni demostrar que una rutina funciona dentro del juego.

## 1. Resumen ejecutivo

El Workbench tiene un motor común, adaptadores y una frontera de permisos:

1. **Polar Knowledge Graph** indexa código Luau, documentos, contratos, Providers, UI, recursos, fallos y evidencia.
2. **Context Bundle** reúne la información comprobable de una función. Gemini lo recibe por MCP y puede abrir las fuentes originales para contrastarlo.
3. **Function Builder** convierte una intención en un borrador con contrato, Providers, ciclo de vida, UI y escenarios que exige la arquitectura actual.
4. **Impact Engine** estima el radio de un cambio y explica cada relación encontrada; los vínculos dinámicos quedan identificados.
5. **Failure & Evidence Ledger** conserva regresiones, estado de corrección, versiones, fuentes y confianza.
6. **Runtime Bridge** puede observar y controlar Polar activo mediante una interfaz limitada. Lectura y control se habilitan por separado.
7. **MCP** comparte herramientas con Gemini/Antigravity y otros clientes. VS Code es la interfaz visual del mismo motor; un IDE basado en Code OSS puede empaquetarlo después.

El mapa estático describe lo declarado. El puente informa qué ocurrió en una sesión. La evidencia de Real respalda afirmaciones del juego. Cada dato conserva su fuente y certeza.

## 2. Estado actual y límites

| Parte | Estado actual | Límite actual |
| --- | --- | --- |
| Parser e índice Luau | Implementado con tree-sitter-luau sobre todos los `.lua`/`.luau`: símbolos, llamadas con llamador, cargas de módulos, UI y relaciones AST; fallback y errores se advierten | No evalúa reflexión, callbacks construidos dinámicamente ni efectos externos |
| Índice de documentación | Indexa títulos, headings, IDs de función, Providers y hashes Markdown | La selección de secciones usa coincidencias léxicas; no es comprensión semántica |
| Mapa e impacto | Grafo de código y arquitectura con procedencia, rutas, hashes y fragmentos exactos; CLI, MCP y webview de VS Code | Un impacto por función sigue dependencias salientes; llamadas ambiguas/dinámicas y efectos del servidor quedan como incertidumbre |
| Diagnósticos | Revisa enlaces, dependencias, contratos, Providers y ciertos callbacks | No prueba resultados de Roblox ni todo el código heredado |
| Simulador | Ejecuta escenarios deterministas con Providers falsos | No ejecuta el cuerpo Luau ni emula Roblox |
| Fallos conocidos | Catálogo inicial versionado, visible en MCP y Changes & Findings | Los estados requieren evidencia; no se detectan automáticamente en producción |
| Evidencia Real | Registro histórico, importación de snapshot y comparación de versión | No hay conexión viva a Real ni correlación automática de scripts investigados |
| Gemini/Antigravity | Servidor MCP local con scan, contexto, fallos, impacto y simulación | Hay que configurar MCP en Antigravity |
| Runtime y controles | `Polar.Forge:DescribeRegistry()` exporta un snapshot de registro de solo lectura; MCP permite importarlo y compararlo con los contratos estáticos | Es una observación puntual y manual. No hay suscripción viva, lectura de UI/inventario del jugador ni órdenes MCP para cambiar el juego |
| Constructor de funciones | Especificado aquí | La interfaz de generación todavía no está implementada |

La implementación actual está en tools/, la extensión en polar-workbench-vscode/ y la guía de uso en docs/POLAR_FUNCTION_WORKBENCH.md.

## 3. Fuentes de conocimiento y confianza

### 3.1 Fuentes indexadas

El Knowledge Graph abarca:

- Registros Forge, contratos de función y Features.
- Providers, métodos, estilo de llamada, alias, recursos y reglas de cancelación.
- Dependencias, disponibilidad, prioridad, recursos, lifecycle y validadores por tipo.
- Controles, settings, enlaces SyncUI, reglas de visibilidad y propietarios.
- Configuración, orden de carga y registros de módulos.
- Archivos Luau y ubicaciones precisas.
- Markdown de docs/, incluidas POLAR_FUNCTION_CONTRACTS.md, ARQUITECTURA_POLAR_LIVE_GRAPH.md, auditorías de Real y este documento.
- Catálogo de fallos, escenarios simulados y evidencia/versiones.
- Eventos de Runtime Bridge cuando exista una conexión autorizada.

El scan guarda hashes de código y documentación. Un cambio de guía aparece en el diff y relaciona con ella las funciones citadas.

### 3.2 Procedencia

Cada dato debe etiquetarse:

- **source-ast:** el parser resolvió la estructura Luau.
- **source-lexical:** encontrado por fallback de tokens; menos preciso.
- **runtime-observed:** recibido del Forge activo con sesión y hora.
- **real-observed:** observado con Real y vinculado a juego, placeId, placeVersion y captura.
- **documented-intent:** escrito como intención en una guía.
- **inferred:** relación probable que necesita revisión.
- **dynamic:** el código es válido, pero su valor no se pudo resolver estáticamente.
- **unknown:** evidencia insuficiente.

Los documentos explican intención, el código declara comportamiento y la sesión activa aporta observaciones. Si discrepan, Workbench enlaza ambas versiones y señala el conflicto; no borra una ni presenta una inferencia como hecho.

### 3.3 Sincronización

- VS Code actualiza el índice al guardar Luau o Markdown.
- watch actualiza cuando detecta cambios guardados.
- MCP ofrece polar_scan.
- polar_context_bundle fuerza un scan actual antes de construir el paquete.
- El estado cargado en Roblox se mantiene separado del hash local. Un mapa fresco no demuestra que ese commit esté en ejecución.

## 4. Context Bundle para Gemini y otras IA

polar_context_bundle(function_id) es la entrada de alto contexto. Reúne datos verificables y referencias para que la IA no dependa de explicaciones sueltas ni trate el paquete como autoridad final.

### 4.1 Contenido

El paquete incluye:

- Identidad, kind, módulo, registro, prioridad, recursos, dependencias y lifecycle.
- Providers declarados, métodos, estilo : o ., alias, fuente y descubrimiento dinámico.
- Consumidores, dependencias, recursos compartidos y controles UI.
- Reglas de inventario, Features y claves de configuración.
- Fragmentos de guías relevantes con archivo y líneas.
- Diagnósticos, limitaciones del parser y punteros a código.
- Fallos conocidos, estado, escenario recomendado y evidencia.
- Claims de Real, versión investigada y frescura.
- Incertidumbres, incluidos recursos dinámicos, APIs descubiertas y falta de estado vivo.

El paquete tiene límite de tamaño. Si no cabe un fragmento, entrega un puntero para pedirlo con polar_read_source.

### 4.2 Verificación obligatoria

La IA debe:

1. Contrastar una regla importante con el archivo original mediante polar_read_source.
2. Ejecutar polar_check y escenarios aplicables.
3. Separar una corrección en fuente de una confirmación viva.
4. Informar lo dinámico o desconocido.
5. No inferir autorización para escribir o controlar el juego a partir del Context Bundle.

## 5. Knowledge Graph e impacto

### 5.0 Implementación del índice Luau actual

`tools/polar_luau.py` usa el parser `tree-sitter-luau` fijado en `requirements-workbench.txt`. `tools/polar_workbench.py` recorre los AST de cada archivo y crea nodos de funciones nombradas, asignadas y anónimas; llamadas y sus funciones contenedoras; `require`, loaders; controles UI; y referencias dinámicas. El grafo añade las funciones registradas, declaraciones y usos de Provider, recursos Forge, settings, inventario, Features, documentación y evidencia disponibles en el repo.

Las llamadas se enlazan a la función contenedora por rango estable de bytes del AST. Los destinos encontrados en el repo se etiquetan `resolved-source-symbol`; los destinos dinámicos, ambiguos y externos/sin destino del repo permanecen distinguibles. El Workbench no llama “roto” a un `game:GetService` solo porque su definición no exista en Polar. Un método de Provider con descubrimiento runtime y sin implementación única queda como `runtime-discovered-provider-method`.

`polar_impact` y `py tools/polar_workbench.py impact` devuelven nodos, aristas con origen y certeza, caminos, código exacto, hashes y enlaces no resueltos. El modo función recorre enlaces salientes de la tarea hacia su código y capacidades: así evita que un helper compartido expanda el radio a todos sus llamadores no relacionados. El modo `--path ARCHIVO.lua` sigue relaciones en ambas direcciones porque el archivo cambiado puede afectar a sus consumidores. El límite de líneas se reporta en `codeOutputComplete` y `omittedCode`; el consumidor puede pedir más código o profundidad. `polar_code_graph` permite inspeccionar nodos y aristas del índice.

La cobertura AST se reporta con cantidad de archivos, símbolos, llamadas, loaders, controles y referencias dinámicas. Una resolución estática es evidencia del enlace en el código indexado, no prueba de que se ejecute en juego. La carga remota dinámica, metatables, reflexión, nombres concatenados, código externo y respuesta del servidor pueden impedir una resolución completa; esos casos se conservan en el índice o en `unresolved` con la expresión y la fuente disponibles.

### 5.1 Nodos

El grafo representa funciones, Features, contratos, módulos, Providers, métodos, recursos, settings, controles, archivos, documentos, escenarios, fallos, evidencia, commits y sesiones vivas.

### 5.2 Relaciones

Relaciones que el diseño admite (la implementación actual aporta el subconjunto que puede extraer de fuente):

- registers, loads-before, owned-by, uses-provider, calls-capability.
- requires-resource, depends-on, yields-to, cancels-owner.
- controls, sync-ui-child-of, reads-config, has-inventory-rule.
- documented-by, investigated-by, covered-by-scenario, known-failure.
- observed-in-session, loaded-from-commit, evidence-for.

Cada relación lleva origen, línea, versión y confianza. Relaciones AST, léxicas e inferidas se presentan separadas.

### 5.3 Vista previa “si cambia X, afecta Y”

Antes de integrar una propuesta o cambio, el Workbench debe mostrar:

- Diff exacto y nodos modificados.
- Relaciones directas y dependencias transitivas.
- Tareas, consumidores, recursos, módulos, controles y pruebas afectadas.
- Riesgos de contrato: Provider ausente, recurso no declarado, callback sin limpieza, UI desincronizada o regla sin señal de éxito.
- Documentación y claims de evidencia que podrían quedar desactualizados.
- Relaciones dinámicas no resueltas y por qué.
- Escenarios recomendados y la señal de éxito esperada.

Una relación dinámica no se adivina. Por ejemplo, ctx:Use("combat", methodName) aparece como capacidad dinámica y lleva al código para revisión.

## 6. Constructor de funciones

El Constructor produce un borrador revisable. No promete inventar la semántica correcta de una mecánica nueva.

### 6.1 Preguntas guiadas

Pregunta lo necesario:

- Objetivo y señal observable de éxito.
- Si será tarea Forge, Feature subordinada, Provider o integración UI.
- Tipo existente o motivo para añadir un tipo.
- Progreso, inventario, cooldown y respuesta al bloqueo/completado.
- Capacidades, recursos y acciones permitidas.
- Opciones de usuario, visibilidad condicional y preferencias conservadas.
- Fin, reintentos, suspensión, cancelación y restauración de estado prestado.
- Hechos que necesitan investigación en Real.

Si una respuesta semántica falta, queda como pregunta o unknown; no se rellena con una suposición.

### 6.2 Plantillas derivadas de registros

Las plantillas se construyen del catálogo actual de Contracts, TypeRules, Providers, recursos, SyncUI, loaders y lifecycle:

- InventoryBoundFarm con conteo, máximo y apagado del control.
- CooldownBound con tiempo, bloqueo, limpieza y control vinculado.
- Automatización de NPC con world/combat, recursos y cancelación.
- Evento con señales observables, roles, UI dependiente y evidencia.
- Feature subordinada a la tarea padre.
- Provider nuevo o capacidad existente, con estilo de llamada y CancelOwner si inicia trabajo largo.

Un TypeRule o Provider nuevo puede alimentar futuras bases. Workbench verifica descriptor y puntos de integración. Escribir el nombre de un tipo no lo registra ni crea soporte de Forge.

### 6.3 Salida y aprobación

El primer resultado vive en .polar-workbench/drafts/<id>/:

- Esqueleto Luau con el registro correcto.
- Descriptor de capacidades, recursos, condiciones y lifecycle.
- Enlaces UI/SyncUI si hacen falta.
- Propuesta de Provider o carga de módulo si falta una capacidad.
- Escenarios de contrato y señal esperada.
- Cambios documentales y evidencia que faltan.
- Diff, Context Bundle e Impact Preview.

El draft no toca archivos principales ni GitHub. Integrarlo es una operación separada con revisión humana. El Builder no reemplaza la implementación manual de lógica específica del juego.

## 7. Fallos y regresiones

docs/POLAR_WORKBENCH_FAILURE_CATALOG.json es el registro inicial. Cada entrada conserva ID, categoría, funciones, síntoma, señal esperada, fuente, regresión, severidad, confianza y estado.

Estados:

- **open:** falta una corrección registrada.
- **source-fix-present-live-unverified:** existe una corrección documentada en fuente, pero falta reproducción viva.
- **contract-present-live-unverified:** contrato y análisis están presentes; no prueba runtime.
- **partially-covered:** algunas rutas están cubiertas y otras no.
- **residual-design-risk:** la arquitectura no puede parar una operación externa no cooperativa.
- **coverage-gap:** hay rutas que pueden saltarse la mediación.
- **verified-live:** observación reciente y ligada a sesión confirmó el comportamiento.
- **regressed:** evidencia nueva demuestra que reapareció.
- **retired:** ya no aplica, conservando historial.

Casos iniciales: confirmación de rocas y pickups de Prehistoric, opciones subordinadas al modo, apagado y cancelación de Dojo por cooldown, contexto revocado con operaciones externas, módulos heredados fuera de ctx:Use y liveness de leases. El catálogo distingue el cambio local de la verificación en juego. Un mock que pasa nunca marca verified-live.

## 8. Evidencia y vigencia

Cada claim Real debe registrar juego, placeId, placeVersion, fecha UTC, sesión, herramienta, commit del hub, hashes de fuentes, scripts investigados, afirmación concreta, señal observada y confianza.

Estados:

- **unknown:** no hay snapshot actual comparable.
- **same-game-version:** coinciden placeId y placeVersion; no confirma todas las mecánicas.
- **stale-game-version:** cambió placeVersion.
- **different-place:** la sesión corresponde a otro lugar.
- **stale-polar-source:** cambió el commit/hash de las funciones investigadas.
- **needs-review:** venció la revisión o cambió una dependencia importante.
- **live-rechecked:** se repitió la observación con evidencia enlazada.

Si falta la versión actual, queda unknown. Cambios de juego o fuente invalidan claims afectados sin borrar el historial. Metadatos pueden actualizarse automáticamente; mecánicas vivas necesitan observación Real.

## 9. Polar activo: observación y control

### 9.1 Runtime Bridge de lectura

Polar ya tiene Forge, Contracts, diagnósticos y Polar.Updater. El puente reutiliza esos sistemas y publica:

- Sesión: versión Polar, commit, juego/place/version e ID de sesión.
- Función: registrada, elegible, bloqueada con razón, activa, cedida, reanudada o detenida.
- Recurso y dueño de Forge al conceder/liberar.
- Provider, método, duración y resultado categorizado.
- Revocación de contexto, cancelación, error y resultado observable.
- Update preparado, aplicado o fallido.

Cada evento lleva secuencia, timestamp y sesión. Se omiten argumentos sensibles que no hagan falta.

### 9.2 Permisos separados

1. source_read: archivos del proyecto.
2. runtime_read: diagnóstico vivo.
3. runtime_control: pausa, reanuda o detiene tareas permitidas.
4. release_publish_apply: publica/aplica un release.

Los tres últimos empiezan apagados. Permitir observación no habilita control ni publicación. El transporte debe ser local, autenticado, con token de sesión, expiración, límite y desconexión segura.

### 9.3 Control en vivo

La UI muestra tareas, recursos, owners, bloqueos y errores. Las acciones permitidas se limitan a pausar/reanudar/detener una tarea u owner exacto. Stop All requiere una acción explícita y muestra el alcance.

Se usa prepare → aprobación visible → commit:

- prepare describe objetivo, estado, consecuencia, versión de sesión y solicitud temporal.
- Workbench muestra esos datos y la persona aprueba.
- commit aplica solo esa solicitud si sesión/owner/estado/nonce siguen iguales.
- El resultado se confirma leyendo el nuevo estado. Enviar la orden no equivale a éxito.

Si cambia la sesión o el owner, la solicitud caduca. No hay una herramienta MCP para ejecutar Luau arbitrario.

## 10. Updates y Polar Updater

El repo ya usa polar_version.lua y polar_updater.lua. Updater consulta GitHub; ApplyUpdate descarga main.lua de un SHA, lo compila antes de parar el hub, guarda la base de datos, llama Forge:PanicStop y vuelve a ejecutar el entrypoint.

El Workbench debe orquestar ese sistema, no crear un segundo cargador:

1. **Prepare Release:** escanea fuentes y docs, valida, corre escenarios disponibles, revisa versión/changelog y calcula commit/hash e impacto.
2. **Publish:** escribe al repo remoto solo con autorización y credenciales del usuario.
3. **Apply:** muestra SHA y diff, prepara la solicitud y llama el actualizador existente tras aprobación.
4. **Verify:** observa la sesión y versión nuevas, y confirma el estado real.

El updater actual recarga el hub desde main.lua; no actualiza una función individual en memoria. Tampoco se debe suponer rollback integral si el entrypoint nuevo falla después de PanicStop. Antes de automatizar apply, hay que diseñar y comprobar staged handover/rollback. Una respuesta MCP nunca transmite un bloque Luau para ejecutarlo directamente.

## 11. MCP para Gemini/Antigravity

Herramientas actuales: polar_scan, polar_list_functions, polar_show_function, polar_impact, polar_code_graph, polar_import_runtime_snapshot, polar_runtime_snapshot, polar_context_bundle, polar_list_providers, polar_failures, polar_check, polar_simulate, polar_evidence y polar_read_source. Las dos herramientas de runtime solo importan y comparan un snapshot exportado manualmente; no mantienen una conexión viva.

Herramientas futuras con permisos: polar_prepare_function_draft, polar_validate_draft, polar_preview_impact, polar_runtime_status, polar_runtime_events, polar_prepare_task_control, polar_commit_task_control, polar_prepare_release, polar_publish_release, polar_prepare_update y polar_commit_update.

Las herramientas de lectura no pueden invocar control por debajo. Gemini puede analizar el Workbench sin tener permiso para detener tareas o publicar.

## 12. Uso recomendado por una IA

Una IA coordina tres fuentes. Workbench entrega el mapa y referencias; las herramientas nativas del proyecto leen y editan archivos; Real investiga el juego y permite observarlo cuando hay un cliente inyectado. Ninguna fuente sustituye a las otras.

1. Llama polar_scan al empezar o después de editar.
2. Llama polar_context_bundle para la función objetivo.
3. Contrasta decisiones importantes con polar_read_source y con lectura nativa de los archivos que vas a cambiar.
4. Busca regresiones con polar_failures.
5. Usa Real para confirmar señales del juego que el repo no puede demostrar; registra placeId, placeVersion y límites.
6. Edita el proyecto con herramientas nativas; el MCP actual del Workbench no escribe código fuente.
7. Corre polar_scan, polar_check y escenarios pertinentes; revisa el diff y el radio de impacto.
8. Si Real está conectado, confirma la señal de éxito en vivo y actualiza evidencia.
9. Informa qué verificó, resultados, evidencia y preguntas sin resolver.

Las consultas de lectura independientes pueden ir en paralelo. Las ediciones y decisiones que dependan de sus resultados se hacen en secuencia.

Una IA debe indicar procedencia, reconocer conflictos y pedir evidencia cuando la semántica de juego no está en el código.

## 13. Límites

- El parser no ejecuta ni evalúa Luau arbitrario.
- Reflexión, callbacks ocultos y efectos asíncronos pueden quedar sin resolver.
- El simulador actual valida modelos, no una función real en Roblox.
- Un evento del cliente no vuelve autoritativa una decisión del servidor.
- Coincidir placeVersion no reproduce todas las mecánicas.
- El Constructor no puede inventar la señal de éxito correcta.
- Runtime Bridge continuo y controles MCP aún no están implementados; el snapshot de Forge de solo lectura se importa manualmente.
- El updater actual no tiene una transacción completa de rollback.
- No hace falta una app Code OSS para que Gemini use MCP.

## 14. Criterios de listo

**Contexto y documentos:** excerpts con ruta/línea/hash; cambios Markdown visibles; conflictos código/guía explícitos; incertidumbre enumerada.

**Constructor e impacto:** APIs existentes con estilo correcto; owners y cancelación declarados; borradores aislados; impacto y escenarios listados; dinámicos marcados.

**Fallos y evidencia:** ningún source fix se declara verified-live sin observación; cambios de versión invalidan claims afectados; historial preservado; mocks separados de evidencia Real.

**Runtime y update:** desconexión da unknown y caduca controles; permisos separados y opt-in; update muestra SHA/diff; éxito confirmado por estado observado; rollback diseñado antes de activar apply automático.
