#!/usr/bin/env python3
"""Local stdio MCP adapter for Polar Function Workbench.

The adapter exposes the same read-oriented architecture engine to any MCP
client (including IDE agents) without requiring the VS Code extension.
"""

from __future__ import annotations

import argparse
import json
import subprocess
import sys
from pathlib import Path
from typing import Any

if __package__:
    from . import polar_simulator, polar_knowledge, polar_workbench
else:
    import polar_simulator
    import polar_knowledge
    import polar_workbench


SERVER_VERSION = "0.2.0"
PROTOCOL_VERSION = "2024-11-05"

TOOLS = [
    {"name": "polar_scan", "description": "Refresh the full tree-sitter Luau symbol/call/load graph, Polar architecture links, diagnostics, uncertainty ledger and source diff.", "inputSchema": {"type": "object", "properties": {}, "additionalProperties": False}},
    {"name": "polar_list_functions", "description": "List indexed Polar functions, optionally filtering by a substring or kind.", "inputSchema": {"type": "object", "properties": {"query": {"type": "string"}, "kind": {"type": "string"}}, "additionalProperties": False}},
    {"name": "polar_show_function", "description": "Return the full indexed contract and source links for one function ID.", "inputSchema": {"type": "object", "properties": {"function_id": {"type": "string"}}, "required": ["function_id"], "additionalProperties": False}},
    {"name": "polar_impact", "description": "Build a provenance-linked, multi-hop code impact report for a Polar function or changed source path. Includes affected code nodes, graph edges, exact source excerpts, source digests, Providers, resources, UI/settings, module loads, docs and unresolved dynamic relations.", "inputSchema": {"type": "object", "properties": {"function_id": {"type": "string"}, "path": {"type": "string"}, "depth": {"type": "integer", "minimum": 1, "maximum": 8}, "max_code_lines": {"type": "integer", "minimum": 1, "maximum": 100000}}, "additionalProperties": False}},
    {"name": "polar_code_graph", "description": "Search the indexed Luau graph and inspect paged call sites. Returns node/edge provenance, call target resolution, and relevant unresolved links. Use polar_impact for exact source excerpts.", "inputSchema": {"type": "object", "properties": {"kind": {"type": "string"}, "query": {"type": "string"}, "call_limit": {"type": "integer", "minimum": 1, "maximum": 5000}, "call_offset": {"type": "integer", "minimum": 0}}, "additionalProperties": False}},
    {"name": "polar_import_runtime_snapshot", "description": "Store a JSON-safe, read-only snapshot returned by Polar.Forge:DescribeRegistry and compare it with the current static index. Writes only .polar-workbench/runtime-registry-snapshot.json.", "inputSchema": {"type": "object", "properties": {"snapshot": {"type": "object", "additionalProperties": True}}, "required": ["snapshot"], "additionalProperties": False}},
    {"name": "polar_runtime_snapshot", "description": "Compare the most recently imported Forge registry snapshot with current static function contracts. Reports that snapshot's time and game version; it is not a live subscription.", "inputSchema": {"type": "object", "properties": {}, "additionalProperties": False}},
    {"name": "polar_context_bundle", "description": "Build one evidence-linked context packet from current source index, provider APIs, impact, docs, findings, known failures and Real evidence. Dynamic facts remain labeled uncertain.", "inputSchema": {"type": "object", "properties": {"function_id": {"type": "string"}}, "required": ["function_id"], "additionalProperties": False}},
    {"name": "polar_list_providers", "description": "List indexed Providers, methods, aliases and resource ownership declarations.", "inputSchema": {"type": "object", "properties": {"query": {"type": "string"}}, "additionalProperties": False}},
    {"name": "polar_failures", "description": "Search the versioned known-failure and regression catalog. Source fixes are distinct from live-game confirmation.", "inputSchema": {"type": "object", "properties": {"function_id": {"type": "string"}, "status": {"type": "string"}}, "additionalProperties": False}},
    {"name": "polar_check", "description": "Run static Polar architecture checks and return errors, warnings and uncertainty notes.", "inputSchema": {"type": "object", "properties": {}, "additionalProperties": False}},
    {"name": "polar_simulate", "description": "Run deterministic mock contract scenarios; this does not execute Luau or Roblox gameplay.", "inputSchema": {"type": "object", "properties": {"function_id": {"type": "string"}, "scenario": {"type": "string", "enum": ["all", "inventory-cap", "cooldown-block", "stale-context", "provider-failure", "exclusive-resource"]}}, "required": ["function_id", "scenario"], "additionalProperties": False}},
    {"name": "polar_evidence", "description": "Check recorded Real evidence freshness against an imported current-game snapshot.", "inputSchema": {"type": "object", "properties": {}, "additionalProperties": False}},
    {"name": "polar_read_source", "description": "Read a bounded range from a repository source file. Paths must remain inside the Polar workspace.", "inputSchema": {"type": "object", "properties": {"path": {"type": "string"}, "start_line": {"type": "integer", "minimum": 1}, "line_count": {"type": "integer", "minimum": 1, "maximum": 300}}, "required": ["path"], "additionalProperties": False}},
]


def _json_result(value: Any) -> dict[str, Any]:
    return {"content": [{"type": "text", "text": json.dumps(value, ensure_ascii=False, indent=2)}]}


def _load_index(root: Path) -> dict[str, Any]:
    index_path = root / ".polar-workbench" / "function-index.json"
    if not index_path.is_file():
        index, issues, _ = polar_workbench.refresh(root)
        return index
    try:
        return json.loads(index_path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        index, _, _ = polar_workbench.refresh(root)
        return index


def _function(index: dict[str, Any], function_id: str) -> dict[str, Any]:
    item = index.get("functions", {}).get(function_id)
    if not item:
        raise ValueError(f"Function not found: {function_id}")
    return item


def call_tool(root: Path, name: str, arguments: dict[str, Any]) -> Any:
    if name == "polar_scan":
        index, issues, output = polar_workbench.refresh(root)
        return {"functionCount": len(index["functions"]), "providerCount": len(index["providers"]),
                "featureCount": len(index["features"]), "uiBindingCount": len(index["uiBindings"]),
                "documentCount": len(index.get("documents", [])),
                "knowledgeSourceCount": len(index.get("knowledgeSources", [])),
                "knownFailureCount": len(polar_knowledge.load_failures(root)),
                "codeIndex": index.get("codeIndex", {}).get("summary", {}),
                "impactGraph": index.get("impactGraph", {}).get("summary", {}),
                "parserStats": index.get("parserStats", {}),
                "issues": issues, "index": str(output)}

    if name == "polar_import_runtime_snapshot":
        output = polar_workbench.save_runtime_snapshot(root, arguments.get("snapshot"))
        index, _, _ = polar_workbench.refresh(root)
        snapshot = polar_workbench.load_runtime_snapshot(root)
        return {"stored": str(output),
                "comparison": polar_workbench.compare_runtime_snapshot(index, snapshot)}

    if name == "polar_runtime_snapshot":
        snapshot = polar_workbench.load_runtime_snapshot(root)
        if snapshot is None:
            return {"available": False,
                    "message": "No Forge snapshot imported. Call Polar.Forge:DescribeRegistry in the loaded session, then import its JSON result."}
        index, _, _ = polar_workbench.refresh(root)
        return {"available": True, "comparison": polar_workbench.compare_runtime_snapshot(index, snapshot),
                "snapshot": snapshot}

    index = _load_index(root)
    functions = index.get("functions", {})
    if name == "polar_list_functions":
        query = str(arguments.get("query", "")).lower()
        kind = str(arguments.get("kind", "")).lower()
        rows = [{"id": fn_id, "name": fn.get("name"), "kind": fn.get("kind"), "source": fn.get("source")}
                for fn_id, fn in functions.items()
                if query in fn_id.lower() or query in str(fn.get("name", "")).lower()
                if not kind or kind == str(fn.get("kind", "")).lower()]
        return {"count": len(rows), "functions": sorted(rows, key=lambda row: row["id"])}

    if name == "polar_show_function":
        return _function(index, str(arguments["function_id"]))

    if name == "polar_impact":
        # Impact must describe the current workspace, not the last cached scan.
        index, _, _ = polar_workbench.refresh(root)
        function_id = str(arguments.get("function_id", "")) or None
        source_path = str(arguments.get("path", "")) or None
        if bool(function_id) == bool(source_path):
            raise ValueError("Provide exactly one of function_id or path")
        return polar_workbench.build_impact_report(
            root, index, function_id=function_id, source_path=source_path,
            depth=int(arguments.get("depth", 4)),
            max_code_lines=int(arguments.get("max_code_lines", 30000)),
        )

    if name == "polar_code_graph":
        index, _, _ = polar_workbench.refresh(root)
        graph = index.get("impactGraph", {})
        kind = str(arguments.get("kind", "")).lower()
        query = str(arguments.get("query", "")).lower()
        nodes = [node for node in graph.get("nodes", {}).values()
                 if (not kind or kind == str(node.get("kind", "")).lower())
                 and (not query or query in str(node.get("id", "")).lower()
                      or query in str(node.get("label", "")).lower()
                      or query in str(node.get("source", "")).lower())]
        selected_ids = {node["id"] for node in nodes}
        edges = [edge for edge in graph.get("edges", [])
                 if edge.get("source") in selected_ids or edge.get("target") in selected_ids]
        selected_source_files = {str(node.get("source")) for node in nodes
                                 if node.get("kind") == "source-file" and node.get("source")}
        source_paths = set(selected_source_files)
        source_paths.update(str(node.get("source")).rsplit(":", 1)[0] for node in nodes
                            if node.get("kind") == "source-file" and isinstance(node.get("source"), str)
                            and ":" in str(node.get("source")))
        selected_symbols = {node_id.removeprefix("symbol:") for node_id in selected_ids if node_id.startswith("symbol:")}
        selected_functions = {str(node.get("functionId")) for node in nodes if node.get("kind") == "polar-function"}
        call_rows = [{"source": call.get("source"), "callerSymbol": call.get("callerSymbol"),
                      "name": call.get("name"), "expression": call.get("expression"),
                      "resolution": call.get("resolution"), "resolvedSymbol": call.get("resolvedSymbol")}
                     for code_file in index.get("codeIndex", {}).get("files", [])
                     for call in code_file.get("callSites", [])
                     if (code_file.get("source") in selected_source_files
                         or call.get("callerSymbol") in selected_symbols
                         or call.get("resolvedSymbol") in selected_symbols)]
        call_offset = max(0, int(arguments.get("call_offset", 0)))
        call_limit = max(1, min(5000, int(arguments.get("call_limit", 500))))
        page = call_rows[call_offset:call_offset + call_limit]
        unresolved = [item for item in graph.get("unresolved", [])
                      if (not kind and not query)
                      or item.get("functionId") in selected_functions
                      or item.get("callerSymbol") in selected_symbols
                      or (isinstance(item.get("source"), str)
                          and item["source"].rsplit(":", 1)[0] in source_paths)]
        return {"engine": graph.get("engine"), "summary": graph.get("summary", {}),
                "nodeCount": len(nodes), "edgeCount": len(edges), "nodes": nodes, "edges": edges,
                "calls": page, "callCount": len(call_rows), "callOffset": call_offset,
                "nextCallOffset": call_offset + len(page) if call_offset + len(page) < len(call_rows) else None,
                "unresolved": unresolved}

    if name == "polar_context_bundle":
        # A context bundle is expected to be fresh, so rebuild code and Markdown
        # hashes immediately before combining its evidence and source pointers.
        index, issues, _ = polar_workbench.refresh(root)
        index["issues"] = issues
        return polar_knowledge.context_bundle(root, index, str(arguments["function_id"]))

    if name == "polar_list_providers":
        query = str(arguments.get("query", "")).lower()
        rows = [provider for provider_id, provider in index.get("providers", {}).items()
                if query in provider_id.lower()]
        return {"count": len(rows), "providers": sorted(rows, key=lambda row: row["id"])}

    if name == "polar_failures":
        function_id = str(arguments.get("function_id", "")) or None
        status = str(arguments.get("status", "")) or None
        rows = polar_knowledge.filtered_failures(root, function_id, status)
        return {"count": len(rows), "failures": rows}

    if name == "polar_check":
        fresh = polar_workbench.scan_project(root)
        issues = polar_workbench.validate_index(fresh)
        return {"analysisEngine": fresh.get("analysisEngine"), "parserStats": fresh.get("parserStats", {}),
                "codeIndex": fresh.get("codeIndex", {}).get("summary", {}),
                "impactGraph": fresh.get("impactGraph", {}).get("summary", {}),
                "parseNotes": fresh.get("parseNotes", []),
                "issueCount": len(issues), "issues": issues,
                "limits": ["Static analysis cannot prove game/server outcomes.",
                           "Dynamic Luau expressions and unresolved callback flows remain uncertain."]}

    if name == "polar_simulate":
        fn = _function(index, str(arguments["function_id"]))
        scenario = str(arguments["scenario"])
        names = list(polar_simulator.SCENARIOS) if scenario == "all" else [scenario]
        if any(item not in polar_simulator.SCENARIOS for item in names):
            raise ValueError(f"Unsupported scenario: {scenario}")
        results = []
        for item in names:
            result = polar_simulator.SCENARIOS[item](fn)
            result["functionId"] = fn["id"]
            results.append(result)
        return {"engine": "Polar Workbench mock contract model", "notGameplayProof": True, "results": results}

    if name == "polar_evidence":
        script = root / "tools" / "polar_evidence.py"
        result = subprocess.run([sys.executable, str(script), "check", "--root", str(root)], cwd=root,
                                capture_output=True, text=True, check=False)
        report_path = root / ".polar-workbench" / "real-evidence-report.json"
        report = json.loads(report_path.read_text(encoding="utf-8")) if report_path.exists() else {}
        return {"exitCode": result.returncode, "summary": result.stdout.strip(), "report": report}

    if name == "polar_read_source":
        relative = Path(str(arguments["path"]))
        if relative.is_absolute():
            raise ValueError("Source path must be relative to the Polar workspace")
        target = (root / relative).resolve()
        try:
            target.relative_to(root.resolve())
        except ValueError as exc:
            raise ValueError("Source path escapes the Polar workspace") from exc
        if not target.is_file():
            raise ValueError(f"Source file not found: {relative.as_posix()}")
        start = max(1, int(arguments.get("start_line", 1)))
        count = max(1, min(300, int(arguments.get("line_count", 120))))
        lines = target.read_text(encoding="utf-8-sig").splitlines()
        selected = lines[start - 1:start - 1 + count]
        return {"path": relative.as_posix(), "startLine": start, "endLine": start + len(selected) - 1,
                "text": "\n".join(selected)}

    raise ValueError(f"Unknown Workbench tool: {name}")


def respond(message: dict[str, Any], root: Path) -> dict[str, Any] | None:
    request_id = message.get("id")
    method = message.get("method")
    if method is None:
        return None
    params = message.get("params") or {}
    if method == "initialize":
        requested = params.get("protocolVersion", PROTOCOL_VERSION)
        version = requested if requested in {"2024-11-05", "2025-03-26", "2025-06-18"} else PROTOCOL_VERSION
        result = {"protocolVersion": version, "capabilities": {"tools": {"listChanged": False}},
                  "serverInfo": {"name": "polar-function-workbench", "version": SERVER_VERSION}}
    elif method == "ping":
        result = {}
    elif method == "tools/list":
        result = {"tools": TOOLS}
    elif method == "tools/call":
        try:
            result = call_tool(root, str(params.get("name", "")), params.get("arguments") or {})
            result = _json_result(result)
        except Exception as exc:
            result = {"content": [{"type": "text", "text": str(exc)}], "isError": True}
    elif method == "shutdown":
        result = None
    elif method.startswith("notifications/"):
        return None
    else:
        if request_id is None:
            return None
        return {"jsonrpc": "2.0", "id": request_id, "error": {"code": -32601, "message": f"Method not found: {method}"}}
    if request_id is None:
        return None
    return {"jsonrpc": "2.0", "id": request_id, "result": result}


def main() -> int:
    parser = argparse.ArgumentParser(description="Polar Function Workbench MCP server (stdio).")
    parser.add_argument("--root", type=Path, default=Path(__file__).resolve().parents[1])
    args = parser.parse_args()
    root = args.root.resolve()
    if not root.is_dir():
        print(f"Polar workspace does not exist: {root}", file=sys.stderr)
        return 2
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8", line_buffering=True)
    for line in sys.stdin:
        try:
            message = json.loads(line)
            response = respond(message, root)
        except Exception as exc:
            response = {"jsonrpc": "2.0", "id": None,
                        "error": {"code": -32700, "message": f"Invalid request: {exc}"}}
        if response is not None:
            sys.stdout.write(json.dumps(response, ensure_ascii=False, separators=(",", ":")) + "\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
