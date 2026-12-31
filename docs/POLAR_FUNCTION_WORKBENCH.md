# Polar Function Workbench

Polar Function Workbench is a local architecture IDE for Polar Hub. It has a Luau-aware code and documentation index, static link diagnostics, change-impact views, mock contract scenarios, a known-failure catalog, and a versioned evidence ledger. It reads source but never executes Polar or Roblox code.

The full next-generation architecture, including Function Builder, runtime observation/control and update security, is specified in [POLAR_FUNCTION_WORKBENCH_V2_SPEC.md](POLAR_FUNCTION_WORKBENCH_V2_SPEC.md). This file describes the current implementation.

## Architecture map

The pinned `tree-sitter-luau` grammar parses all Luau source files, including registrations, symbols, call sites and callback tables. The index records Forge tasks, Function Contracts, Providers and their methods, feature declarations, UI bindings, inventory rules, lifecycle hooks, module loads and source locations. Computed expressions are marked dynamic; Workbench does not execute them to guess a value. If the grammar is unavailable it uses a lexical fallback and records that fact.

Each scan indexes Markdown under `docs/` and the root `README.md`, including titles, headings, exact function IDs, Provider IDs and content hashes. It also hashes structured JSON knowledge such as the failure catalog and Real evidence claims. A change appears in the diff and marks linked functions as affected. Documentation supplies design intent and investigation references; source registrations remain the runtime declaration. A mismatch becomes a review lead, not proof that one side is correct.

Outputs are written to `.polar-workbench/` and ignored by Git:

- `function-index.json` — complete machine-readable graph.
- `function-index.md` — clickable catalog and findings.
- `last-diff.json` — change impact against the previous saved index.
- `real-evidence-report.json` — evidence freshness report.
- `current-game.json` — optional imported Real snapshot.
- `function-index.json` `documents` — heading and reference index for project guides.
- `docs/POLAR_WORKBENCH_FAILURE_CATALOG.json` — versioned known failures and regression records.

## Install and use in VS Code

1. Open the Polar Hub repository as the workspace.
2. Run **Polar Workbench: Setup Luau parser** once, then **Polar Workbench: Refresh index**.
3. Open the **Polar** icon in the Activity Bar. The views show Functions, Providers, and Changes & Findings.
4. Right-click a function to inspect impact or run a mock contract scenario.

The included `.vscode/tasks.json` also offers refresh and watch tasks. The extension refreshes its index after Lua/Luau edits are saved.

CLI equivalents:

```powershell
py tools/polar_workbench.py scan
py tools/polar_workbench.py list
py tools/polar_workbench.py show prehistoric_island
py tools/polar_workbench.py check
py tools/polar_workbench.py watch
py tools/polar_simulator.py prehistoric_island all
py tools/polar_evidence.py check
```

## Static diagnostics and impact

`check` identifies dependency cycles and missing dependencies, duplicate runtime registrations, UI or inventory links without an indexed function, features without a parent or contract, declared Provider methods absent from a static API, and `ctx:Use` calls that do not match the declared capability list. It also records callback hooks, explicit async starts, direct calls into known Polar services, and dynamic names when the parser can resolve them. A lexical fallback or Luau parser error is reported as a coverage warning instead of being hidden.

The analyzer is conservative. A warning means the code needs review, not that the runtime definitely fails. Reflection, dynamically assembled IDs, callback behavior hidden in unrecognized helper patterns, server-side conditions, and game outcomes cannot be proven from source declarations. No check here guarantees gameplay correctness.

### Full-source Luau index

The Workbench parses every `.lua` and `.luau` file with the pinned `tree-sitter-luau` grammar. The AST index stores named and anonymous function symbols, each call site and its enclosing symbol, module loads, dynamic references, UI constructors, and `BindUI` calls. The architecture graph adds Forge registrations, Provider capabilities and implementations, resource claims, settings, inventory rules, Features, documentation, and known evidence. Each edge carries a source location and a certainty label; source-file digests identify the exact indexed contents.

Calls are classified as resolved to a workspace symbol, dynamic, ambiguous, or not resolved to a workspace symbol. The last category includes Roblox APIs and executor functions that are external to this repository; it does not claim those functions are broken. Providers that discover methods at runtime are labeled as runtime-discovered when the implementation cannot be linked to one source symbol. Parser fallback, syntax errors, dynamic references, and ambiguous matches appear in diagnostics or the impact report.

`py tools/polar_workbench.py impact FUNCTION_ID` and MCP `polar_impact` return the graph neighborhood plus exact source excerpts. The report includes affected nodes and edges, impact paths, source hashes, unresolved links, and any code ranges left out by the line budget. Function reports follow dependencies outward from the selected task, so a shared helper or Provider does not pull every unrelated caller into the same result. A changed-file report (`impact --path sea3.lua`) follows file-level relationships in both directions to find consumers and dependencies. Increase `--depth` or `--max-code-lines` when reviewing a broad change; `codeOutputComplete` and `omittedCode` show whether the returned excerpts fit the requested budget.

The VS Code **Inspect function impact** view shows that same report, including code, evidence paths, uncertainty, and output limits. MCP also exposes `polar_code_graph` to search graph nodes and edges and page through source call sites with their resolution labels. The generated graph and reports never execute Luau.

Every indexed function also has a compact impact summary with dependent functions, shared Providers, resources, UI controls, inventory rules, Features, and source links. The diff compares function metadata, Providers, changed files, affected function IDs, and newly introduced static findings with the last saved index.

Static impact cannot prove runtime behavior. Reflection, dynamically assembled function names, module URLs assembled at runtime, behavior in external libraries, server decisions, and game outcomes can remain unresolved. Those gaps are returned with their available source expressions and are not silently presented as verified links. Important findings should still be checked against the source and, where appropriate, current Real evidence.

### Optional contract analysis metadata

Contracts may carry an optional `analysis` table for relationships that are real in the implementation but cannot be proven from a static registration expression alone. `Polar.Contracts` copies only the supported plain-data fields; Forge and the scheduler do not consume them. They do not change task activation, priority, resource ownership, Provider calls, or UI behavior.

```lua
analysis = {
    version = 1,
    providerImplementations = {
        ["inventory.EquipTool"] = {
            symbol = "Inventory.EquipTool",
            source = "polar_inventory.lua",
        },
    },
    dynamicResources = {
        resolver = "castleRaidNeeds",
        possible = { "body", "travel", "combat", "haki" },
    },
},
```

`providerImplementations` links a declared `provider.method` capability to a source symbol and optional source file. Workbench accepts the hint only when it resolves uniquely; otherwise it reports the unresolved hint. `dynamicResources.possible` names candidate Forge resources for a dynamic resolver. Those edges are explicitly uncertain candidates, not proof that the function claims every listed resource. The Auto Pirate Raid registration contains the first example of this metadata. Keep the list aligned with the resolver and verify it when either changes.

### Forge registry snapshot

`Polar.Forge:DescribeRegistry()` returns a point-in-time, read-only copy of registered task metadata and current leases. It does not invoke task callbacks, Provider methods, or dynamic resource resolvers. For dynamic resources it reports the static declaration, the resolver name when documented, and Forge's last effective resource set. It also includes task state, generations, wait time, declared Providers, lifecycle-hook presence, and stable UI control IDs when available.

This is an explicit export/import path, not a live subscription:

1. In an already loaded Polar session, retrieve `Polar.Forge:DescribeRegistry()` through the available Real inspection workflow and export/copy its JSON-safe result.
2. Give that object to MCP tool `polar_import_runtime_snapshot` as its `snapshot` argument.
3. Use `polar_runtime_snapshot` to compare the saved observation with the current source index. Import a new snapshot whenever you want a newer point-in-time comparison.

The import is size-limited and writes only `.polar-workbench/runtime-registry-snapshot.json`, which is ignored by Git. A snapshot records the session, place/version, revisions, task registry, and leases; it does not include live UI visibility, player inventory, server state, or proof that an action succeeded. A runtime priority override is shown in the snapshot, while comparisons use Forge's declared base priority to avoid treating an intentional runtime override as a contract mismatch. Static-only and runtime-only task IDs are observations that need review; they can arise from conditional registration or from comparing a different build.

The Workbench does not connect to or control Real automatically. The current MCP server only accepts an exported snapshot and compares it locally. It cannot execute Lua in the game, start or stop tasks, change controls, or publish a hub update.

## Mock Provider scenarios

The simulator runs deterministic contract-level scenarios for inventory caps, cooldown blocks, stale contexts, failed Provider calls, and exclusive resource ownership. It reads the selected function's indexed contract to decide which scenarios apply.

The simulator does **not** execute the function's Luau body and does not connect to Roblox. It checks the model's lifecycle expectations, not the function's real branching or server outcome. A skipped scenario means that contract is not declared for the selected function; it is not a pass.

## Real evidence ledger

`docs/real-evidence/blox-fruits-prehistoric.json` stores claims linked to the existing Real audit, with place ID, recorded place version, source and confidence. The tool compares that record with an optional current snapshot. Without a current snapshot it reports `unknown`, never “up to date”. A changed place version is `stale`; a matching version is `same-version` and still calls for a live behavior check.

The known-failure records distinguish `source-fix-present-live-unverified`, `contract-present-live-unverified`, `partially-covered`, `residual-design-risk`, and `coverage-gap`. The catalog appears in the generated Markdown, the VS Code Changes & Findings view and MCP. A record is never marked fixed in live gameplay solely because a source edit exists. Context bundles include matching failure records and their evidence references.

To import a current snapshot exported or recorded from Real, create JSON with `placeId` and `placeVersion`, then run:

```powershell
py tools/polar_evidence.py import-current .\current-game.json
py tools/polar_evidence.py check
```

The extension has matching commands **Check Real evidence freshness** and **Import Real game snapshot**. The game-evidence snapshot is local and ignored. Real MCP was unavailable without an injected client during this Workbench build, so the bundled Prehistoric claims remain historical until a fresh snapshot and evidence review are recorded. Forge registry snapshots use the separate MCP tools described above.

## Use from Gemini / Antigravity

The VS Code extension is not the Workbench engine. The shared engine is the Python catalog and its local data. `tools/polar_workbench_mcp.py` exposes that engine over MCP stdio, so a compatible Gemini/Antigravity client can use the same scan, function lookup, impact graph, Provider catalog, context bundle, known failures, diagnostics, mock simulator, evidence report, bounded source reader, and manual Forge snapshot comparison.

Add a local MCP server entry in Antigravity's MCP settings (the exact settings screen or file can vary by build):

```json
{
  "mcpServers": {
    "polar-workbench": {
      "command": "py",
      "args": [
        "C:\\SCRIPT_LUA\\polarhub_repo\\tools\\polar_workbench_mcp.py",
        "--root",
        "C:\\SCRIPT_LUA\\polarhub_repo"
      ]
    }
  }
}
```

Before connecting, run `py tools/polar_workbench.py setup` once so the pinned Luau parser is installed locally. After adding the MCP server, restart/reload the MCP connection and ask Gemini to call `polar_scan` first. It can then call `polar_context_bundle` for the function's contract, Provider APIs, consumers, docs excerpts, known failures, evidence freshness and source pointers in one packet. It should still verify important claims with `polar_read_source`, `polar_code_graph`, `polar_impact` and `polar_check`; the packet reports uncertainty and is not an authority override. Other tools are `polar_list_functions`, `polar_show_function`, `polar_list_providers`, `polar_failures`, `polar_simulate`, `polar_evidence`, `polar_import_runtime_snapshot` and `polar_runtime_snapshot`. MCP writes only local generated reports, indexes and the ignored snapshot; there is no tool to edit function source or make a Roblox action. Gemini still needs workspace access and permission to start the configured local process.

This gives Gemini the Workbench's current capabilities through a common tool interface. It does not automatically grant it live access to Real or Forge's in-game state. Forge state can be compared only after an exported `DescribeRegistry()` result is explicitly imported with `polar_import_runtime_snapshot`; there is no automatic live bridge.

## Combinar Workbench, archivos del proyecto y Real

Una IA puede coordinar tres fuentes dentro de la misma tarea:

1. **Polar Workbench** prepara el mapa: contrato, Providers, recursos, controles, consumidores, documentación, fallos conocidos, diagnósticos y evidencia enlazada.
2. **Las herramientas nativas del proyecto** abren y editan los archivos Luau reales. El MCP actual del Workbench analiza y entrega contexto, pero no escribe una función en el código principal.
3. **Real** investiga señales del juego y ayuda a revisar el comportamiento en vivo cuando hay un cliente Roblox inyectado.

Para crear una función, usa este orden:

1. Ejecuta `polar_scan` y `polar_context_bundle` para conocer la arquitectura actual.
2. Comprueba con `polar_read_source` las reglas importantes y abre con herramientas del proyecto los archivos que vas a modificar.
3. Usa Real para investigar las condiciones del juego que el código local no puede demostrar. Anota placeId, placeVersion, observaciones y límites.
4. Edita los archivos con las herramientas nativas del proyecto. No tomes el Context Bundle como autorización para escribir o controlar el juego.
5. Vuelve a ejecutar `polar_scan`, `polar_check`, `polar_failures` y los escenarios aplicables. Revisa el diff y el radio de impacto.
6. Si Real está conectado, comprueba en vivo la señal de éxito y actualiza el estado de evidencia. Una simulación mock no sustituye esta comprobación.

Las consultas independientes de lectura pueden correr en paralelo. Las decisiones basadas en sus resultados, las ediciones y la verificación final van en secuencia para que cada etapa use el estado actualizado.

Workbench no reemplaza las herramientas nativas ni Real. Las herramientas nativas son la vía para editar y leer el código exacto; Workbench conecta declaraciones y dependencias y señala omisiones; Real aporta evidencia sobre el juego. La respuesta más confiable combina los tres y contrasta las afirmaciones importantes con sus fuentes originales.

El acceso de cada pieza es distinto. La IA puede editar el proyecto con sus herramientas nativas si tiene esos permisos. Las herramientas MCP actuales de Workbench solo leen el repo y generan índices/reportes locales. El acceso de Real al estado vivo requiere una sesión inyectada; sin ella, Workbench conserva la evidencia como `unknown` o histórica.

## Live connection roadmap

There are two meanings of “live”:

- **Live source map:** already available. VS Code rescans after saves; `watch` polls the project when run from a terminal. An MCP client can call `polar_scan` whenever it needs a fresh graph.
- **Live running Polar/Roblox state:** not connected yet. A safe next layer is an optional read-only Forge diagnostics bridge that publishes normalized events: function registered/enabled/blocked/stopped, blocking reason, current resource owner, context generation, Provider outcome, and observed game version. Workbench and Real adapters could consume the same event schema. It must not issue movement, attacks, remotes, or setting changes.

That bridge would make runtime diagnoses evidence-based and correlate source declarations with actual task state. It should be opt-in, bounded, and read-only; Real is currently unavailable without an injected client.

## Polar desktop application

This repository contains a VS Code extension, which is the quickest way to use the Workbench inside an existing VS Code install. A standalone **Polar IDE** can be built from Code OSS with this extension preinstalled, Polar branding, and sensible defaults. That is a separate desktop product build: it needs a Code OSS fork/build pipeline, platform packaging, updates, signing and a license/trademark review. The extension and CLI here are the architecture layer that such an app would bundle; this repository does not yet contain a complete Code OSS desktop fork.
