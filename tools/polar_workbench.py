#!/usr/bin/env python3
"""Project-aware catalog for Polar functions, providers and UI bindings.

The workbench reads Lua/Luau source without executing it. Its index is local,
regenerated on source changes, and intentionally records where information was
declared so a developer can inspect the real source before changing behavior.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import subprocess
import sys
import time
from dataclasses import dataclass
from pathlib import Path
from typing import Any, Iterable


SCHEMA_VERSION = 3
EXCLUDED_DIRS = {".git", ".polar-workbench", "__pycache__", ".venv", "venv"}
REGISTRATION_METHODS = {
    "Register", "RegisterFunction", "RegisterProvider", "RegisterModule",
    "RegisterFeature", "AddInventoryRule", "BindUI",
}


@dataclass(frozen=True)
class Token:
    value: str
    kind: str
    line: int
    start: int
    end: int


def _long_bracket_end(source: str, start: int) -> tuple[int, int] | None:
    match = re.match(r"\[(=*)\[", source[start:])
    if not match:
        return None
    equals = match.group(1)
    close = "]" + equals + "]"
    body_start = start + len(match.group(0))
    body_end = source.find(close, body_start)
    if body_end < 0:
        return len(source), body_start
    return body_end + len(close), body_start


def tokenize(source: str) -> list[Token]:
    tokens: list[Token] = []
    i = 0
    line = 1
    n = len(source)
    multi = ("...", "::", "->", "==", "~=", "<=", ">=", "..", "+=", "-=", "*=", "/=", "//")

    while i < n:
        ch = source[i]
        if ch in " \t\r\f\v":
            i += 1
            continue
        if ch == "\n":
            line += 1
            i += 1
            continue

        if source.startswith("--", i):
            long = _long_bracket_end(source, i + 2)
            if long:
                end, _ = long
                line += source[i:end].count("\n")
                i = end
            else:
                end = source.find("\n", i + 2)
                i = n if end < 0 else end
            continue

        if ch == "[":
            long = _long_bracket_end(source, i)
            if long:
                end, body_start = long
                # The exact body slice is not needed for registrations; preserve it for IDs.
                opener = re.match(r"\[(=*)\[", source[i:])
                close_len = len("]" + (opener.group(1) if opener else "") + "]")
                value = source[body_start:end - close_len]
                if value.startswith("\n"):
                    value = value[1:]
                tokens.append(Token(value, "string", line, i, end))
                line += source[i:end].count("\n")
                i = end
                continue

        if ch in "\"'":
            quote = ch
            start = i
            start_line = line
            i += 1
            out: list[str] = []
            while i < n:
                current = source[i]
                if current == quote:
                    i += 1
                    break
                if current == "\\" and i + 1 < n:
                    nxt = source[i + 1]
                    escapes = {"n": "\n", "r": "\r", "t": "\t", "\\": "\\", "\"": "\"", "'": "'"}
                    out.append(escapes.get(nxt, nxt))
                    if nxt == "\n":
                        line += 1
                    i += 2
                    continue
                if current == "\n":
                    line += 1
                out.append(current)
                i += 1
            tokens.append(Token("".join(out), "string", start_line, start, i))
            continue

        if ch.isalpha() or ch == "_":
            start = i
            start_line = line
            i += 1
            while i < n and (source[i].isalnum() or source[i] == "_"):
                i += 1
            tokens.append(Token(source[start:i], "ident", start_line, start, i))
            continue

        if ch.isdigit():
            start = i
            start_line = line
            i += 1
            while i < n and (source[i].isalnum() or source[i] in "._"):
                i += 1
            tokens.append(Token(source[start:i], "number", start_line, start, i))
            continue

        op = next((candidate for candidate in multi if source.startswith(candidate, i)), None)
        if op:
            tokens.append(Token(op, "symbol", line, i, i + len(op)))
            i += len(op)
            continue

        tokens.append(Token(ch, "symbol", line, i, i + 1))
        i += 1

    return tokens


def _skip_expression(tokens: list[Token], start: int, stop_at_close: bool = True) -> int:
    """Return the first top-level comma/semicolon/closing brace after an expression."""
    i = start
    paren = bracket = brace = 0
    blocks: list[str] = []
    pending_loop = False

    while i < len(tokens):
        token = tokens[i]
        value = token.value
        if paren == bracket == brace == 0 and not blocks and value in {",", ";", "}"}:
            return i
        if value == "(" and token.kind == "symbol":
            paren += 1
        elif value == ")" and token.kind == "symbol":
            if paren == 0:
                return i
            paren -= 1
        elif value == "[" and token.kind == "symbol":
            bracket += 1
        elif value == "]" and token.kind == "symbol":
            bracket = max(0, bracket - 1)
        elif value == "{" and token.kind == "symbol":
            brace += 1
        elif value == "}" and token.kind == "symbol":
            if brace == 0 and stop_at_close and not blocks:
                return i
            brace = max(0, brace - 1)
        elif token.kind == "ident" and paren == bracket == brace == 0:
            if value in {"function", "if"}:
                blocks.append("end")
            elif value in {"for", "while"}:
                blocks.append("loop")
                pending_loop = True
            elif value == "do":
                if pending_loop:
                    pending_loop = False
                else:
                    blocks.append("end")
            elif value == "repeat":
                blocks.append("repeat")
            elif value == "until":
                if blocks and blocks[-1] == "repeat":
                    blocks.pop()
            elif value == "end" and blocks:
                blocks.pop()
        i += 1
    return len(tokens)


def parse_table(tokens: list[Token], start: int) -> tuple[Any, int]:
    if start >= len(tokens) or tokens[start].value != "{":
        return None, start
    result: dict[str, Any] = {}
    array_index = 1
    i = start + 1
    while i < len(tokens) and tokens[i].value != "}":
        if tokens[i].value in {",", ";"}:
            i += 1
            continue

        key: str | None = None
        value_start = i
        if tokens[i].kind == "ident" and i + 1 < len(tokens) and tokens[i + 1].value == "=":
            key = tokens[i].value
            value_start = i + 2
        elif tokens[i].value == "[" and i + 3 < len(tokens) and tokens[i + 2].value == "]" and tokens[i + 3].value == "=":
            key_token = tokens[i + 1]
            key = str(key_token.value)
            value_start = i + 4
        else:
            key = str(array_index)
            array_index += 1

        if value_start >= len(tokens):
            break
        first = tokens[value_start]
        if first.value == "{" and first.kind == "symbol":
            value, next_i = parse_table(tokens, value_start)
        elif first.kind == "string":
            value, next_i = first.value, value_start + 1
        elif first.kind == "number":
            try:
                value = float(first.value) if "." in first.value else int(first.value)
            except ValueError:
                value = first.value
            next_i = value_start + 1
        elif first.kind == "ident" and first.value in {"true", "false", "nil"}:
            value = {"true": True, "false": False, "nil": None}[first.value]
            next_i = value_start + 1
        else:
            next_i = _skip_expression(tokens, value_start)
            raw = " ".join(t.value for t in tokens[value_start:next_i])
            value = {"dynamic": raw[:160] or "expression"}

        result[key] = value
        i = next_i
        if i < len(tokens) and tokens[i].value in {",", ";"}:
            i += 1
        elif i < len(tokens) and tokens[i].value != "}":
            # Avoid a stuck parser if malformed or unsupported syntax is encountered.
            i += 1

    end = min(i + 1, len(tokens))
    if result and all(key.isdigit() for key in result) and set(result) == {str(index) for index in range(1, len(result) + 1)}:
        return [result[str(index)] for index in range(1, len(result) + 1)], end
    if not result:
        return [], end
    return result, end


def _split_call_args(tokens: list[Token], open_index: int) -> list[tuple[int, int]]:
    args: list[tuple[int, int]] = []
    start = open_index + 1
    i = start
    paren = bracket = brace = 0
    while i < len(tokens):
        value = tokens[i].value
        if value == "(" and tokens[i].kind == "symbol":
            paren += 1
        elif value == ")" and tokens[i].kind == "symbol":
            if paren == bracket == brace == 0:
                if start < i:
                    args.append((start, i))
                return args
            paren = max(0, paren - 1)
        elif value == "{" and tokens[i].kind == "symbol":
            brace += 1
        elif value == "}" and tokens[i].kind == "symbol":
            brace = max(0, brace - 1)
        elif value == "[" and tokens[i].kind == "symbol":
            bracket += 1
        elif value == "]" and tokens[i].kind == "symbol":
            bracket = max(0, bracket - 1)
        elif value == "," and paren == bracket == brace == 0:
            args.append((start, i))
            start = i + 1
        i += 1
    return args


def _arg_value(tokens: list[Token], span: tuple[int, int] | None) -> Any:
    if not span:
        return None
    start, end = span
    if end - start == 1:
        token = tokens[start]
        if token.kind == "string":
            return token.value
        if token.value in {"true", "false", "nil"}:
            return {"true": True, "false": False, "nil": None}[token.value]
        if token.kind == "number":
            try:
                return int(token.value)
            except ValueError:
                return token.value
        return {"expression": token.value}
    if tokens[start].value == "{" and tokens[end - 1].value == "}":
        return parse_table(tokens, start)[0]
    if tokens[start].kind == "string" and end == start + 1:
        return tokens[start].value
    return {"expression": " ".join(token.value for token in tokens[start:end])[:160]}


def _receiver(tokens: list[Token], method_index: int) -> str:
    if method_index < 2 or tokens[method_index - 1].value not in {".", ":"}:
        return ""
    parts = [tokens[method_index - 2].value]
    cursor = method_index - 2
    while cursor >= 2 and tokens[cursor - 1].value in {".", ":"} and tokens[cursor - 2].kind == "ident":
        parts.insert(0, tokens[cursor - 2].value)
        cursor -= 2
    return ".".join(parts)


def _provider_methods(raw: Any, default_style: str = "colon") -> dict[str, str]:
    if isinstance(raw, list):
        return {method: default_style for method in raw if isinstance(method, str)}
    if not isinstance(raw, dict):
        return {}
    methods: dict[str, str] = {}
    for key, value in raw.items():
        if key.isdigit():
            if isinstance(value, str):
                methods[value] = default_style
        elif isinstance(value, str) and value in {"colon", "dot"}:
            methods[key] = value
        elif isinstance(value, dict):
            for nested_key, nested_value in value.items():
                if nested_key.isdigit() and isinstance(nested_value, str):
                    methods[nested_value] = default_style
    return methods


def _string_values(raw: Any) -> list[str]:
    if isinstance(raw, str):
        return [raw]
    if isinstance(raw, list):
        return [value for value in raw if isinstance(value, str)]
    if isinstance(raw, dict):
        values: list[str] = []
        for key, value in raw.items():
            if key.isdigit() and isinstance(value, str):
                values.append(value)
            elif isinstance(value, bool) and value is True:
                values.append(key)
            elif isinstance(value, dict):
                values.extend(_string_values(value))
        return values
    return []


def _scan_calls(tokens: list[Token]) -> Iterable[dict[str, Any]]:
    for i, token in enumerate(tokens):
        if token.kind != "ident" or token.value not in REGISTRATION_METHODS:
            continue
        if i < 2 or tokens[i - 1].value not in {".", ":"}:
            continue
        if i + 1 >= len(tokens):
            continue
        wrapped_pcall = False
        open_index = i + 1
        if tokens[open_index].value != "(":
            if tokens[open_index].value != ",":
                continue
            # Recognize pcall(module.Method, module, ...), used by defensive
            # registrations whose method reference is passed as a value.
            depth = 0
            enclosing_open = None
            for cursor in range(i - 1, -1, -1):
                if tokens[cursor].value == ")":
                    depth += 1
                elif tokens[cursor].value == "(":
                    if depth == 0:
                        enclosing_open = cursor
                        break
                    depth -= 1
            if enclosing_open is None or enclosing_open == 0 or tokens[enclosing_open - 1].value != "pcall":
                continue
            open_index = enclosing_open
            wrapped_pcall = True
        # Exclude declarations such as `function Contracts:RegisterProvider(...)`.
        if i >= 3 and tokens[i - 3].value == "function":
            continue
        receiver = _receiver(tokens, i)
        lower_receiver = receiver.lower()
        method = token.value
        if method == "Register" and "forge" not in lower_receiver:
            continue
        if method in {"RegisterFunction", "RegisterFeature", "AddInventoryRule"} and not any(
            word in lower_receiver for word in ("forge", "contract")
        ):
            continue
        if method == "BindUI" and "forge" not in lower_receiver and "contract" not in lower_receiver:
            continue
        if method == "RegisterProvider" and "contract" not in lower_receiver:
            continue
        if method == "RegisterModule" and "forge" not in lower_receiver:
            continue
        arg_spans = _split_call_args(tokens, open_index)
        if wrapped_pcall:
            # Drop pcall's function argument and its explicit method receiver.
            arg_spans = arg_spans[2:]
        args = [_arg_value(tokens, span) for span in arg_spans]
        yield {
            "method": method,
            "receiver": receiver,
            "line": token.line,
            "tokenIndex": i,
            "args": args,
            "tokens": tokens,
            "arg_spans": arg_spans,
        }


def _local_string_constants(tokens: list[Token]) -> dict[str, str]:
    """Resolve simple file-local ID constants such as local TASK_ID = "task.id"."""
    constants: dict[str, str] = {}
    for i in range(len(tokens) - 3):
        if (tokens[i].value == "local" and tokens[i + 1].kind == "ident"
                and tokens[i + 2].value == "=" and tokens[i + 3].kind == "string"):
            constants[tokens[i + 1].value] = tokens[i + 3].value
    return constants


def _local_literal_tables(tokens: list[Token]) -> dict[str, Any]:
    tables: dict[str, Any] = {}
    for i in range(len(tokens) - 3):
        if (tokens[i].value == "local" and tokens[i + 1].kind == "ident"
                and tokens[i + 2].value == "=" and tokens[i + 3].value == "{"):
            value, _ = parse_table(tokens, i + 3)
            tables[tokens[i + 1].value] = {"value": value, "line": tokens[i].line}
    return tables


def _loop_binding_for_variable(tokens: list[Token], call_index: int, variable: str) -> dict[str, Any] | None:
    """Resolve `for _, rule in ipairs(ruleSpecs) do ...` for static rule catalogs."""
    found: dict[str, Any] | None = None
    for i in range(min(call_index, len(tokens))):
        if tokens[i].value != "for":
            continue
        j = i + 1
        loop_variables: list[str] = []
        while j < call_index and tokens[j].value != "in":
            if tokens[j].kind == "ident":
                loop_variables.append(tokens[j].value)
            j += 1
        if j >= call_index or variable not in loop_variables:
            continue
        # Find the iterable call's first argument, e.g. ipairs(ruleSpecs).
        for cursor in range(j + 1, min(call_index, j + 14)):
            if tokens[cursor].value in {"ipairs", "pairs"} and cursor + 2 < len(tokens):
                if tokens[cursor + 1].value == "(" and tokens[cursor + 2].kind == "ident":
                    found = {
                        "tableName": tokens[cursor + 2].value,
                        "variable": variable,
                        "startIndex": i,
                    }
                    break
    return found


def _loop_variable_assignments(tokens: list[Token], binding: dict[str, Any], call_index: int) -> dict[str, Any]:
    variable = binding["variable"]
    values: dict[str, Any] = {}
    for i in range(binding["startIndex"], min(call_index, len(tokens) - 4)):
        if (tokens[i].value != variable or tokens[i + 1].value != "."
                or tokens[i + 2].kind != "ident" or tokens[i + 3].value != "="):
            continue
        token = tokens[i + 4]
        if token.kind == "string":
            values[tokens[i + 2].value] = token.value
        elif token.kind == "number":
            try:
                values[tokens[i + 2].value] = int(token.value)
            except ValueError:
                values[tokens[i + 2].value] = token.value
        elif token.kind == "ident" and token.value in {"true", "false", "nil"}:
            values[tokens[i + 2].value] = {"true": True, "false": False, "nil": None}[token.value]
    return values


def _resolve_constants(value: Any, constants: dict[str, str]) -> Any:
    if isinstance(value, dict):
        if set(value) == {"dynamic"} and isinstance(value["dynamic"], str):
            expression = value["dynamic"].strip()
            if expression in constants:
                return constants[expression]
            return value
        return {key: _resolve_constants(nested, constants) for key, nested in value.items()}
    if isinstance(value, list):
        return [_resolve_constants(nested, constants) for nested in value]
    return value


def _parse_builtin_providers(tokens: list[Token], relative: str) -> list[dict[str, Any]]:
    result: list[dict[str, Any]] = []
    for i, token in enumerate(tokens[:-1]):
        if token.value == "BUILTIN_PROVIDERS" and tokens[i + 1].value == "=":
            if i + 2 >= len(tokens) or tokens[i + 2].value != "{":
                continue
            raw, _ = parse_table(tokens, i + 2)
            entries = raw if isinstance(raw, list) else raw.values() if isinstance(raw, dict) else []
            if isinstance(raw, (dict, list)):
                for entry in entries:
                    if not isinstance(entry, dict):
                        continue
                    provider_id = entry.get("id")
                    if not isinstance(provider_id, str):
                        continue
                    result.append({
                        "id": provider_id,
                        "key": entry.get("key"),
                        "methods": _provider_methods(entry.get("methods")),
                        "aliases": _string_values(entry.get("aliases")),
                        "resource": entry.get("resource"),
                        "source": f"{relative}:{token.line}",
                        "kind": "builtin",
                        "dynamicDiscovery": True,
                    })
            break
    return result


def _extract_function_registration(call: dict[str, Any], relative: str) -> dict[str, Any] | None:
    method = call["method"]
    args = call["args"]
    spec: Any = args[0] if args else None
    if not isinstance(spec, dict):
        return None
    nested = spec.get("contract") if isinstance(spec.get("contract"), dict) else {}
    contract = nested or spec
    function_id = spec.get("id") or contract.get("id")
    if not isinstance(function_id, str):
        return None
    forge = contract.get("forge") if isinstance(contract.get("forge"), dict) else {}
    resources = forge.get("resources") or forge.get("needs") or spec.get("needs")
    provider_uses = call.get("providerUses", [])
    direct_calls = call.get("directCalls", [])
    async_calls = call.get("asyncCalls", [])
    call_edges = call.get("callEdges", [])
    for collection in (provider_uses, direct_calls, async_calls, call_edges):
        for row in collection:
            if isinstance(row, dict) and isinstance(row.get("line"), int):
                row["source"] = f"{relative}:{row['line']}"
    return {
        "id": function_id,
        "name": spec.get("name") or contract.get("name") or function_id,
        "kind": contract.get("kind") or spec.get("category") or "unspecified",
        "module": contract.get("module") or spec.get("module"),
        "version": str(contract.get("version") or spec.get("version") or "1"),
        "registration": f"{call['receiver']}:{method}",
        "explicitContract": method == "RegisterFunction" or bool(nested),
        "providers": contract.get("providers") or contract.get("capabilities") or spec.get("providers") or {},
        "resources": resources if isinstance(resources, (dict, list)) else {"dynamic": True} if resources else {},
        "forge": contract.get("forge") or spec.get("forge") or {},
        "priority": spec.get("priority") or forge.get("priority"),
        "dependsOn": contract.get("dependsOn") or [],
        "availability": contract.get("availability") or {},
        "config": contract.get("config") or {},
        "analysis": contract.get("analysis") if isinstance(contract.get("analysis"), dict) else {},
        "guards": contract.get("guards") or contract.get("policies") or [],
        "inventory": contract.get("inventory"),
        "lifecycleHooks": sorted((contract.get("lifecycle") or {}).keys()) if isinstance(contract.get("lifecycle"), dict) else [],
        "lifecycle": contract.get("lifecycle") or {},
        "cooldown": contract.get("cooldown"),
        "enabledKey": (
            contract.get("config", {}).get("enabled", {}).get("key")
            if isinstance(contract.get("config"), dict)
            and isinstance(contract.get("config", {}).get("enabled"), dict) else None
        ),
        "callbackHooks": call.get("callbackHooks", []),
        "providerUses": provider_uses,
        "directCalls": direct_calls,
        "callEdges": call_edges,
        "unresolvedCallbacks": call.get("unresolvedCallbacks", []),
        "callbackAnalysisComplete": call.get("analysisComplete", True),
        "asyncCalls": async_calls,
        "contextGuards": call.get("contextGuards", []),
        "source": f"{relative}:{call['line']}",
        "sourceEndLine": call.get("endLine", call["line"]),
    }


def _line_text(source: str, line: int) -> str:
    lines = source.splitlines()
    return lines[line - 1].strip()[:240] if 0 < line <= len(lines) else ""


def _clean_module_target(root: Path, source_file: str, load: dict[str, Any], known_sources: set[str]) -> str | None:
    target = load.get("target")
    expression = str(load.get("targetExpression") or "").strip()
    candidates: list[str] = []
    if isinstance(target, str) and target:
        candidates.extend([target.replace("\\", "/"), Path(target).name])
    if expression.startswith("script"):
        parts = expression.split(".")
        parents = 0
        while len(parts) > 1 and parts[1] == "Parent":
            parents += 1
            parts.pop(1)
        if len(parts) >= 2 and parts[0] == "script":
            base = Path(source_file).parent
            for _ in range(parents):
                base = base.parent
            suffix = "/".join(part for part in parts[1:] if part and part != "script")
            if suffix:
                candidates.append((base / (suffix.replace(".", "/") + ".lua")).as_posix())
                candidates.append((base / (suffix.replace(".", "/") + ".luau")).as_posix())
    normalized = {item.replace("\\", "/").lstrip("./") for item in known_sources}
    for candidate in candidates:
        clean = candidate.lstrip("./")
        if clean in normalized:
            return clean
        if not Path(clean).suffix:
            for suffix in (".lua", ".luau", "/init.lua", "/init.luau"):
                if clean + suffix in normalized:
                    return clean + suffix
        matches = [item for item in normalized if Path(item).name == Path(clean).name]
        if len(matches) == 1:
            return matches[0]
    return None


def _build_impact_graph(index: dict[str, Any]) -> dict[str, Any]:
    """Build a provenance-bearing graph from AST and Polar architecture facts."""
    nodes: dict[str, dict[str, Any]] = {}
    edges: list[dict[str, Any]] = []
    unresolved: list[dict[str, Any]] = []

    def add_node(node_id: str, kind: str, label: str, **details: Any) -> str:
        if node_id not in nodes:
            nodes[node_id] = {"id": node_id, "kind": kind, "label": label, **details}
        else:
            for key, value in details.items():
                if value is not None and nodes[node_id].get(key) in (None, [], {}):
                    nodes[node_id][key] = value
        return node_id

    def add_edge(source: str, target: str, relation: str, evidence: str | None,
                 certainty: str = "source-ast", **details: Any) -> None:
        if source not in nodes or target not in nodes:
            return
        edges.append({"source": source, "target": target, "relation": relation,
                      "evidence": evidence, "certainty": certainty, **details})

    code_index = index.get("codeIndex", {})
    code_files = code_index.get("files", []) if isinstance(code_index, dict) else []
    symbols: list[dict[str, Any]] = []
    calls_by_file: dict[str, list[dict[str, Any]]] = {}
    symbol_by_id: dict[str, dict[str, Any]] = {}
    symbols_by_name: dict[str, list[dict[str, Any]]] = {}
    for code_file in code_files:
        source_file = str(code_file.get("source") or "")
        calls_by_file[source_file] = code_file.get("callSites", [])
        file_id = f"source:{source_file}"
        add_node(file_id, "source-file", source_file, source=source_file, sha256=code_file.get("sha256"),
                 parser=code_file.get("parser", "tree-sitter-luau"), symbolCount=len(code_file.get("symbols", [])),
                 callSiteCount=len(code_file.get("callSites", [])))
        for symbol in code_file.get("symbols", []):
            symbol_id = f"symbol:{symbol['id']}"
            node = add_node(symbol_id, "code-symbol", symbol.get("name", "?"), source=symbol.get("source"),
                            endSource=symbol.get("endSource"), symbolKind=symbol.get("kind"),
                            file=source_file)
            symbol["graphId"] = node
            symbols.append(symbol)
            symbol_by_id[symbol["id"]] = symbol
            symbols_by_name.setdefault(str(symbol.get("name") or ""), []).append(symbol)
            normalized_name = str(symbol.get("name") or "").replace(":", ".")
            symbols_by_name.setdefault(normalized_name, []).append(symbol)
            add_edge(node, file_id, "defined-in", symbol.get("source"))

    # Provider implementations are first-class targets even when a function
    # does not currently declare that Provider.
    for provider_id, provider in index.get("providers", {}).items():
        p_node = add_node(f"provider:{provider_id}", "provider", provider_id,
                          aliases=provider.get("aliases", []), sources=provider.get("sources", []),
                          resource=provider.get("resources", []))
        key_names = set(provider.get("keys", [])) | set(provider.get("aliases", [])) | {provider_id}
        for method_name, style in provider.get("methods", {}).items():
            cap_id = add_node(f"capability:{provider_id}.{method_name}", "provider-capability",
                              f"{provider_id}.{method_name}", provider=provider_id, method=method_name,
                              callStyle=style)
            add_edge(p_node, cap_id, "exposes-capability", (provider.get("sources") or [None])[0])
            matches: dict[str, dict[str, Any]] = {}
            for key_name in key_names:
                receiver_names = {key_name}
                if key_name in {"Teleport", "Travel", "World", "Inventory", "Combat"}:
                    receiver_names.add(f"Polar.{key_name}")
                for receiver_name in receiver_names:
                    for candidate_name in (f"{receiver_name}:{method_name}", f"{receiver_name}.{method_name}"):
                        for candidate in symbols_by_name.get(candidate_name, []):
                            matches[candidate["id"]] = candidate
            if len(matches) == 1:
                implementation = next(iter(matches.values()))
                add_edge(cap_id, implementation["graphId"], "implemented-by", implementation.get("source"))
            elif len(matches) > 1:
                unresolved.append({"kind": "provider-implementation-ambiguous", "provider": provider_id,
                                   "capability": method_name,
                                   "candidates": [item.get("source") for item in matches.values()]})
                for implementation in matches.values():
                    add_edge(cap_id, implementation["graphId"], "candidate-implemented-by",
                             implementation.get("source"), "ambiguous-static-match")
            else:
                unresolved.append({
                    "kind": "runtime-discovered-provider-method" if provider.get("dynamicDiscovery")
                             else "provider-implementation-unresolved",
                    "provider": provider_id,
                    "capability": method_name,
                    "providerSources": provider.get("sources", []),
                    "resolution": "provider advertises runtime method discovery; implementation is not statically linked"
                                 if provider.get("dynamicDiscovery") else "no unique source implementation found",
                })

    def symbol_candidates(name: Any, source_file: str) -> tuple[list[dict[str, Any]], list[dict[str, Any]]]:
        if not isinstance(name, str) or not name:
            return [], []
        variants = [name, name.replace(":", "."), name.replace(".", ":")]
        candidates_by_id: dict[str, dict[str, Any]] = {}
        for variant in variants:
            candidates_by_id.update({symbol["id"]: symbol for symbol in symbols_by_name.get(variant, [])})
        candidates = list(candidates_by_id.values())
        same_file = [symbol for symbol in candidates if symbol.get("source", "").rsplit(":", 1)[0] == source_file]
        return candidates, same_file

    def resolve_symbol(name: Any, source_file: str, local_only: bool = False) -> tuple[dict[str, Any] | None, str]:
        if not isinstance(name, str) or not name:
            return None, "dynamic"
        candidates, same_file = symbol_candidates(name, source_file)
        if len(same_file) == 1:
            return same_file[0], "source-ast"
        if len(same_file) > 1:
            return None, "ambiguous-same-file"
        if local_only:
            return None, "local-helper-not-resolved"
        if len(candidates) == 1:
            return candidates[0], "source-ast"
        if len(candidates) > 1:
            return None, "ambiguous-global-symbol"
        return None, "external-or-unresolved"

    # Cross-file call graph from every AST call site. External/unresolved calls
    # remain in the code index and per-function impact; only source-resolvable
    # calls become architecture graph edges.
    for code_file in code_files:
        source_file = str(code_file.get("source") or "")
        for call in code_file.get("callSites", []):
            caller_id = call.get("callerSymbol")
            caller = symbol_by_id.get(caller_id) if caller_id else None
            target, resolution = resolve_symbol(call.get("name"), source_file)
            if caller and target:
                call["resolution"] = "resolved-source-symbol"
                call["resolvedSymbol"] = target.get("id")
                add_edge(caller["graphId"], target["graphId"], "calls", call.get("source"), resolution,
                         expression=call.get("expression"))
            elif target:
                call["resolution"] = "resolved-target-no-caller"
                call["resolvedSymbol"] = target.get("id")
            elif call.get("dynamic"):
                call["resolution"] = resolution
                unresolved.append({"kind": "dynamic-call-target", "source": call.get("source"),
                                   "expression": call.get("expression"), "callerSymbol": caller_id,
                                   "resolution": resolution})
            elif resolution.startswith("ambiguous-"):
                call["resolution"] = resolution
                candidates, same_file = symbol_candidates(call.get("name"), source_file)
                possible = same_file if resolution == "ambiguous-same-file" else candidates
                call["candidateSymbols"] = [item.get("id") for item in possible]
                if caller:
                    for candidate in possible:
                        add_edge(caller["graphId"], candidate["graphId"], "candidate-calls-code",
                                 call.get("source"), "ambiguous-static-match",
                                 expression=call.get("expression"))
                unresolved.append({"kind": "ambiguous-call-target", "source": call.get("source"),
                                   "expression": call.get("expression"), "callerSymbol": caller_id,
                                   "resolution": resolution,
                                   "candidates": [item.get("source") for item in possible]})
            else:
                call["resolution"] = resolution

    # Module loader graph, including literal and dynamically composed targets.
    known_source_paths = set(index.get("sources", {}))
    for code_file in code_files:
        source_file = str(code_file.get("source") or "")
        file_node = f"source:{source_file}"
        for load in code_file.get("moduleLoads", []):
            target = _clean_module_target(Path(index.get("projectRoot") or "."), source_file, load, known_source_paths)
            if target:
                target_node = add_node(f"source:{target}", "source-file", target, source=target,
                                       sha256=index.get("sources", {}).get(target))
                add_edge(file_node, target_node, "loads-module", load.get("source"),
                         "source-ast" if load.get("resolution") == "literal-path" else "inferred",
                         targetExpression=load.get("targetExpression"), loadKind=load.get("kind"))
                load["resolvedPath"] = target
                load["resolution"] = "resolved-source"
            else:
                unresolved.append({"kind": "module-load", "source": load.get("source"),
                                   "targetExpression": load.get("targetExpression"),
                                   "callerSymbol": load.get("callerSymbol"),
                                   "resolution": load.get("resolution", "dynamic-expression")})

    for function_id, function in index.get("functions", {}).items():
        fn_node = add_node(f"function:{function_id}", "polar-function", function.get("name", function_id),
                           functionId=function_id, source=function.get("source"),
                           endLine=function.get("sourceEndLine"), kindName=function.get("kind"),
                           module=function.get("module"), priority=function.get("priority"))
        source_file = str(function.get("source") or "").rsplit(":", 1)[0]
        if source_file:
            file_node = add_node(f"source:{source_file}", "source-file", source_file,
                                 source=source_file, sha256=index.get("sources", {}).get(source_file))
            add_edge(fn_node, file_node, "registered-in", function.get("source"))

        analysis = function.get("analysis") if isinstance(function.get("analysis"), dict) else {}
        dynamic_resource_metadata = analysis.get("dynamicResources") if isinstance(analysis.get("dynamicResources"), dict) else {}
        raw_resources = function.get("resources")
        if isinstance(raw_resources, dict) and raw_resources.get("dynamic"):
            candidate_resources = [item for item in _string_values(dynamic_resource_metadata.get("possible"))
                                   if item in {"body", "boat", "travel", "combat", "haki", "weapon"}]
            for resource in candidate_resources:
                resource_id = add_node(f"resource:{resource}", "forge-resource", resource)
                add_edge(fn_node, resource_id, "may-claim-resource", function.get("source"),
                         "contract-analysis-candidate", resolver=dynamic_resource_metadata.get("resolver"))
            unresolved.append({"kind": "dynamic-forge-resources", "functionId": function_id,
                               "source": function.get("source"), "expression": raw_resources.get("dynamic"),
                               "resolver": dynamic_resource_metadata.get("resolver"),
                               "declaredCandidates": candidate_resources})
        else:
            for resource in _string_values(raw_resources):
                resource_id = add_node(f"resource:{resource}", "forge-resource", resource)
                add_edge(fn_node, resource_id, "claims-resource", function.get("source"))
            if isinstance(raw_resources, dict):
                for resource, enabled in raw_resources.items():
                    if enabled is True:
                        resource_id = add_node(f"resource:{resource}", "forge-resource", resource)
                        add_edge(fn_node, resource_id, "claims-resource", function.get("source"))

        for dependency in _string_values(function.get("dependsOn")):
            dependency_id = f"function:{dependency}"
            if dependency_id in nodes:
                add_edge(fn_node, dependency_id, "depends-on", function.get("source"))

        declarations = function.get("providers") if isinstance(function.get("providers"), dict) else {}
        for provider_id, raw_methods in declarations.items():
            canonical = index.get("providerAliases", {}).get(provider_id, provider_id)
            provider = index.get("providers", {}).get(canonical)
            p_node = add_node(f"provider:{canonical}", "provider", canonical,
                              aliases=provider.get("aliases", []) if provider else [],
                              sources=provider.get("sources", []) if provider else [])
            add_edge(fn_node, p_node, "declares-provider", function.get("source"))
            for method_name in _string_values(raw_methods):
                cap_id = add_node(f"capability:{canonical}.{method_name}", "provider-capability",
                                  f"{canonical}.{method_name}", provider=canonical, method=method_name)
                add_edge(p_node, cap_id, "exposes-capability", (provider or {}).get("sources", [None])[0])
                add_edge(fn_node, cap_id, "declares-capability", function.get("source"))

        for use in function.get("providerUses", []):
            provider_id = use.get("provider")
            method_name = use.get("capability")
            if isinstance(provider_id, str) and isinstance(method_name, str):
                canonical = index.get("providerAliases", {}).get(provider_id, provider_id)
                cap_id = add_node(f"capability:{canonical}.{method_name}", "provider-capability",
                                  f"{canonical}.{method_name}", provider=canonical, method=method_name)
                add_edge(fn_node, cap_id, "calls-provider-capability", use.get("source"), "source-ast",
                         hook=use.get("hook"), expression=use.get("expression"))
            else:
                unresolved.append({"kind": "dynamic-provider-capability", "functionId": function_id,
                                   "source": use.get("source"), "provider": provider_id, "capability": method_name,
                                   "expression": use.get("expression")})

        implementation_hints = analysis.get("providerImplementations")
        if isinstance(implementation_hints, dict):
            for capability, descriptor in implementation_hints.items():
                if not isinstance(capability, str) or "." not in capability or not isinstance(descriptor, dict):
                    unresolved.append({"kind": "invalid-provider-implementation-hint", "functionId": function_id,
                                       "source": function.get("source"), "capability": capability})
                    continue
                provider_id, method_name = capability.split(".", 1)
                canonical = index.get("providerAliases", {}).get(provider_id, provider_id)
                symbol_name = descriptor.get("symbol")
                source_hint = descriptor.get("source")
                cap_id = f"capability:{canonical}.{method_name}"
                candidates = symbols_by_name.get(str(symbol_name), []) if isinstance(symbol_name, str) else []
                if isinstance(source_hint, str):
                    candidates = [symbol for symbol in candidates
                                  if symbol.get("source", "").rsplit(":", 1)[0] == source_hint.replace("\\", "/")]
                candidates_by_id = {symbol["id"]: symbol for symbol in candidates}
                if len(candidates_by_id) == 1 and cap_id in nodes:
                    target = next(iter(candidates_by_id.values()))
                    add_edge(cap_id, target["graphId"], "contract-selected-implementation",
                             function.get("source"), "contract-analysis-hint", functionId=function_id,
                             declaredSymbol=symbol_name, declaredSource=source_hint)
                else:
                    unresolved.append({"kind": "provider-implementation-hint-unresolved",
                                       "functionId": function_id, "source": function.get("source"),
                                       "provider": canonical, "capability": method_name,
                                       "declaredSymbol": symbol_name, "declaredSource": source_hint,
                                       "candidates": [candidate.get("source") for candidate in candidates_by_id.values()]})

        for call in function.get("callEdges", []):
            if call.get("name") == "Use" or call.get("method") == "Use":
                continue
            source_line = call.get("source") or (f"{source_file}:{call.get('line')}" if source_file else None)
            target, resolution = resolve_symbol(call.get("name"), source_file,
                                                local_only=call.get("resolvedLocalHelper") is True)
            if target:
                add_edge(fn_node, target["graphId"], "callback-calls-code", source_line, resolution,
                         hook=call.get("hook"), expression=call.get("expression"))
            elif call.get("dynamic") or call.get("receiver") in {"ctx", "context"} or call.get("resolvedLocalHelper") is True:
                candidates, same_file = symbol_candidates(call.get("name"), source_file)
                possible = same_file if resolution == "ambiguous-same-file" else candidates
                if resolution.startswith("ambiguous-"):
                    for candidate in possible:
                        add_edge(fn_node, candidate["graphId"], "candidate-callback-calls-code",
                                 source_line, "ambiguous-static-match", hook=call.get("hook"),
                                 expression=call.get("expression"))
                unresolved.append({"kind": "callback-call", "functionId": function_id,
                                   "source": source_line, "expression": call.get("expression"),
                                   "target": call.get("name"), "hook": call.get("hook"),
                                   "resolution": resolution,
                                   "candidates": [item.get("source") for item in possible] if resolution.startswith("ambiguous-") else []})

        for unresolved_callback in function.get("unresolvedCallbacks", []):
            unresolved.append({"kind": "callback-reference", "functionId": function_id,
                               "source": f"{source_file}:{unresolved_callback.get('line')}" if source_file else None,
                               **unresolved_callback})
        if function.get("callbackAnalysisComplete") is False:
            unresolved.append({"kind": "callback-analysis-bound", "functionId": function_id,
                               "source": function.get("source"),
                               "reason": "AST traversal reached a documented safety bound"})

        for binding in function.get("uiBindings", []):
            control_id = binding.get("controlId") or binding.get("control") or "unknown-control"
            ui_node = add_node(f"control:{source_file}:{control_id}", "ui-control", str(control_id),
                               source=binding.get("source"), mode=binding.get("mode"))
            add_edge(fn_node, ui_node, "bound-to-control", binding.get("source"))
        for rule in function.get("inventoryRules", []):
            item = str(rule.get("item") or "dynamic-item")
            rule_node = add_node(f"inventory-rule:{function_id}:{item}", "inventory-rule", item,
                                 functionId=function_id, source=rule.get("source"), maximum=rule.get("maximum"),
                                 optionKey=rule.get("optionKey"))
            add_edge(fn_node, rule_node, "has-inventory-rule", rule.get("source"))
        for feature in function.get("features", []):
            feature_node = add_node(f"feature:{feature.get('id')}", "function-feature",
                                    str(feature.get("name") or feature.get("id")), source=feature.get("source"),
                                    parentId=function_id)
            add_edge(fn_node, feature_node, "owns-feature", feature.get("source"))
        for document in index.get("documents", []):
            if function_id in document.get("functionIds", []):
                doc_node = add_node(f"document:{document.get('path')}", "documentation", document.get("title", "document"),
                                    source=document.get("path"), sha256=document.get("sha256"))
                add_edge(fn_node, doc_node, "documented-by", document.get("path"), "documented-intent")
        for knowledge in index.get("knowledgeSources", []):
            if function_id in knowledge.get("functionIds", []):
                evidence_node = add_node(f"knowledge:{knowledge.get('path')}", "knowledge-source",
                                         knowledge.get("path", "knowledge"), source=knowledge.get("path"),
                                         sha256=knowledge.get("sha256"))
                add_edge(fn_node, evidence_node, "has-known-evidence", knowledge.get("path"), "documented-intent")

    for code_file in code_files:
        for dynamic in code_file.get("dynamicReferences", []):
            unresolved.append({"kind": dynamic.get("reason", "dynamic-reference"),
                               "source": dynamic.get("source"), "expression": dynamic.get("expression"),
                               "callerSymbol": dynamic.get("callerSymbol")})

    # Attach controls extracted from UI constructor calls and connect BindUI by
    # exact local variable name. Toggle writes are separately linked to settings.
    control_rows = [row for code_file in code_files for row in code_file.get("uiControls", [])]
    bind_rows = [row for code_file in code_files for row in code_file.get("uiBindings", [])]
    for binding in index.get("uiBindings", []):
        if binding.get("functionId") and binding.get("control"):
            bind_rows.append({"functionId": binding["functionId"], "controlExpression": binding["control"],
                              "controlId": binding.get("controlId"), "mode": binding.get("mode"),
                              "source": binding.get("source")})
    def global_setting_key(raw: Any) -> str | None:
        if not isinstance(raw, str):
            return None
        value = raw.strip()
        for prefix in ("getgenv().", "_G."):
            if value.startswith(prefix):
                value = value[len(prefix):]
                break
        # Bare names such as `enabled` are commonly callback locals. Link only
        # globally namespaced Polar settings unless a contract declares a key.
        if value.startswith(("_Polar", "Polar")) and value.replace("_", "a").isalnum():
            return value
        return None

    for control in control_rows:
        source_file = str(control.get("source") or "").rsplit(":", 1)[0]
        control_id = str(control.get("name") or control.get("variable") or f"unnamed@{control.get('line')}")
        node_id = add_node(f"control:{source_file}:{control_id}", "ui-control", control_id,
                           source=control.get("source"), endLine=control.get("endLine"),
                           controlKind=control.get("kind"), variable=control.get("variable"), writes=control.get("writes", []))
        for key in control.get("writes", []):
            setting = global_setting_key(key)
            if not setting:
                continue
            setting_node = add_node(f"setting:{setting}", "configuration-setting", setting, source=control.get("source"))
            add_edge(node_id, setting_node, "writes-setting", control.get("source"))
    for binding in bind_rows:
        function_id = binding.get("functionId")
        if not isinstance(function_id, str) or f"function:{function_id}" not in nodes:
            continue
        expression = str(binding.get("controlExpression") or binding.get("control") or "")
        variable = expression.strip().split(".")[-1]
        for control in control_rows:
            if control.get("variable") == variable and control.get("source", "").rsplit(":", 1)[0] == str(binding.get("source", "")).rsplit(":", 1)[0]:
                control_id = str(control.get("name") or control.get("variable") or f"unnamed@{control.get('line')}")
                control_node = f"control:{control.get('source', '').rsplit(':', 1)[0]}:{control_id}"
                add_edge(f"function:{function_id}", control_node, "sync-ui-control", binding.get("source"),
                         "source-ast", controlId=binding.get("controlId"), mode=binding.get("mode"))

    for function_id, function in index.get("functions", {}).items():
        enabled = function.get("config", {}).get("enabled") if isinstance(function.get("config"), dict) else None
        key = enabled.get("key") if isinstance(enabled, dict) else function.get("enabledKey")
        if isinstance(key, str):
            setting_id = f"setting:{key}"
            setting_node = add_node(setting_id, "configuration-setting", key, source=function.get("source"))
            add_edge(f"function:{function_id}", setting_node, "configures-enabled-setting", function.get("source"))
            for control in control_rows:
                if any(global_setting_key(write) == key for write in control.get("writes", [])):
                    source_file = str(control.get("source") or "").rsplit(":", 1)[0]
                    control_id = str(control.get("name") or control.get("variable") or f"unnamed@{control.get('line')}")
                    control_node = f"control:{source_file}:{control_id}"
                    if control_node in nodes:
                        add_edge(control_node, setting_node, "controls-setting", control.get("source"), "inferred")

    return {"version": 1, "engine": "tree-sitter-luau + Polar architecture graph",
            "nodes": nodes, "edges": edges, "unresolved": unresolved,
            "summary": {"nodeCount": len(nodes), "edgeCount": len(edges),
                        "unresolvedCount": len(unresolved), "codeSymbolCount": len(symbols),
                        "callSiteCount": sum(len(rows) for rows in calls_by_file.values()),
                        "sourceFileCount": len(code_files)}}


def build_impact_report(root: Path, index: dict[str, Any], function_id: str | None = None,
                        source_path: str | None = None, depth: int = 4,
                        max_code_lines: int = 30000) -> dict[str, Any]:
    graph = index.get("impactGraph") or _build_impact_graph(index)
    nodes = graph.get("nodes", {})
    edges = graph.get("edges", [])
    if function_id:
        start_id = f"function:{function_id}"
        if start_id not in nodes:
            raise ValueError(f"Function not found in impact graph: {function_id}")
        target_description = {"type": "function", "id": function_id}
    elif source_path:
        clean_path = Path(source_path).as_posix().lstrip("./")
        start_id = f"source:{clean_path}"
        if start_id not in nodes:
            matches = [node_id for node_id, node in nodes.items()
                       if node.get("kind") == "source-file" and Path(str(node.get("source") or "")).name == Path(clean_path).name]
            if len(matches) != 1:
                raise ValueError(f"Source file not uniquely indexed: {source_path}")
            start_id = matches[0]
        target_description = {"type": "source-file", "path": nodes[start_id].get("source")}
    else:
        raise ValueError("Specify function_id or source_path")

    max_depth = max(1, min(8, int(depth)))
    resolved_hint_caps = {
        edge.get("source") for edge in edges
        if function_id and edge.get("relation") == "contract-selected-implementation"
        and edge.get("functionId") == function_id
    }
    adjacency: dict[str, list[tuple[str, dict[str, Any], str]]] = {}
    for edge in edges:
        # A function-level impact follows behavior and ownership links. File
        # container/load links are retained in path mode, but must not turn one
        # callback into every symbol and every module in the repository.
        if function_id and edge.get("relation") in {"defined-in", "registered-in", "loads-module", "exposes-capability"}:
            continue
        if function_id and edge.get("relation") == "candidate-implemented-by" and edge.get("source") in resolved_hint_caps:
            continue
        adjacency.setdefault(edge["source"], []).append((edge["target"], edge, "outgoing"))
        if not function_id:
            adjacency.setdefault(edge["target"], []).append((edge["source"], edge, "incoming"))
        elif edge.get("target") == start_id and edge.get("relation") == "depends-on":
            # Include direct Forge dependents of the selected function without
            # reversing through shared Providers, resources, or common helpers.
            adjacency.setdefault(edge["target"], []).append((edge["source"], edge, "incoming"))
    distances = {start_id: 0}
    paths: dict[str, list[dict[str, Any]]] = {start_id: []}
    queue = [start_id]
    while queue:
        current = queue.pop(0)
        current_depth = distances[current]
        if current_depth >= max_depth:
            continue
        for neighbor, edge, direction in adjacency.get(current, []):
            if neighbor in distances:
                continue
            distances[neighbor] = current_depth + 1
            paths[neighbor] = paths[current] + [{
                "from": current, "to": neighbor, "direction": direction,
                "relation": edge.get("relation"), "certainty": edge.get("certainty"),
                "evidence": edge.get("evidence"),
            }]
            queue.append(neighbor)

    affected_nodes = [nodes[node_id] for node_id in distances]
    affected_edges = [edge for edge in edges if edge["source"] in distances and edge["target"] in distances]
    source_files: set[str] = set()
    for node in affected_nodes:
        if node.get("kind") == "source-file" and node.get("source"):
            source_files.add(str(node["source"]))
        if node.get("file"):
            source_files.add(str(node["file"]))
        source = node.get("source")
        if isinstance(source, str) and source.endswith((".lua", ".luau")):
            source_files.add(source)
        elif isinstance(source, str) and ":" in source:
            relative = source.rsplit(":", 1)[0]
            if relative.endswith((".lua", ".luau")):
                source_files.add(relative)
    selected_symbol_ids = {node_id.removeprefix("symbol:") for node_id in distances if node_id.startswith("symbol:")}
    affected_function_ids = {str(node.get("functionId")) for node in affected_nodes if node.get("kind") == "polar-function"}
    affected_capabilities = {(str(node.get("provider")), str(node.get("method")))
                             for node in affected_nodes if node.get("kind") == "provider-capability"}

    relevant_unresolved = []
    for item in graph.get("unresolved", []):
        item_source = item.get("source")
        item_file = item_source.rsplit(":", 1)[0] if isinstance(item_source, str) and ":" in item_source else None
        if (item.get("functionId") in affected_function_ids
                or item.get("callerSymbol") in selected_symbol_ids
                or (item.get("kind") in {"provider-implementation-ambiguous", "provider-implementation-unresolved",
                                          "runtime-discovered-provider-method"}
                    and (str(item.get("provider")), str(item.get("capability"))) in affected_capabilities
                    and f"capability:{item.get('provider')}.{item.get('capability')}" not in resolved_hint_caps)
                or (not function_id and item_file in source_files)
                or (function_id and item.get("functionId") == function_id)):
            relevant_unresolved.append(item)
    for item in index.get("functions", {}).get(function_id, {}).get("unresolvedCallbacks", []) if function_id else []:
        if item not in relevant_unresolved:
            relevant_unresolved.append(item)

    requested_ranges: dict[str, list[tuple[int, int, str]]] = {}
    for node in affected_nodes:
        if node.get("kind") == "source-file" and target_description["type"] == "source-file" and node.get("id") == start_id:
            try:
                line_count = len((root / str(node.get("source"))).read_text(encoding="utf-8-sig").splitlines())
                requested_ranges.setdefault(str(node.get("source")), []).append((1, line_count, "full changed source file"))
            except (OSError, UnicodeDecodeError):
                pass
        source = node.get("source")
        if isinstance(source, str) and ":" in source:
            relative, line_text = source.rsplit(":", 1)
            try:
                start_line = int(line_text)
            except ValueError:
                continue
            end_line = start_line
            end_source = node.get("endSource")
            if isinstance(end_source, str) and end_source.startswith(relative + ":"):
                try:
                    end_line = max(start_line, int(end_source.rsplit(":", 1)[1]))
                except ValueError:
                    pass
            elif isinstance(node.get("endLine"), int):
                end_line = max(start_line, int(node["endLine"]))
            if node.get("kind") in {"code-symbol", "polar-function"} or node.get("controlKind"):
                requested_ranges.setdefault(relative, []).append((start_line, end_line, f"{node.get('kind')} {node.get('label')}"))
    for edge in affected_edges:
        evidence = edge.get("evidence")
        if not isinstance(evidence, str) or ":" not in evidence:
            continue
        relative, line_text = evidence.rsplit(":", 1)
        try:
            line = int(line_text)
        except ValueError:
            continue
        if relative.endswith((".lua", ".luau")):
            requested_ranges.setdefault(relative, []).append((max(1, line - 2), line + 2, edge.get("relation", "relationship evidence")))

    code_slices: list[dict[str, Any]] = []
    lines_budget = max(1, int(max_code_lines))
    omitted_ranges: list[dict[str, Any]] = []
    target_path = str(target_description.get("path") or "") if target_description["type"] == "source-file" else ""
    ordered_ranges = sorted(requested_ranges.items(), key=lambda item: (item[0] != target_path, item[0]))
    for relative, ranges in ordered_ranges:
        try:
            content = (root / relative).read_text(encoding="utf-8-sig").splitlines()
        except (OSError, UnicodeDecodeError):
            relevant_unresolved.append({"kind": "source-unavailable", "source": relative})
            continue
        normalized_ranges = sorted((max(1, start), min(len(content), max(start, end)), label)
                                   for start, end, label in ranges if content)
        merged: list[tuple[int, int, list[str]]] = []
        for start, end, label in normalized_ranges:
            if merged and start <= merged[-1][1] + 2:
                prev_start, prev_end, labels = merged[-1]
                merged[-1] = (prev_start, max(prev_end, end), labels + [label])
            else:
                merged.append((start, end, [label]))
        for start, end, labels in merged:
            if lines_budget <= 0:
                omitted_ranges.append({"source": relative, "startLine": start, "endLine": end, "reason": "code output budget"})
                continue
            actual_end = min(end, start + lines_budget - 1)
            code_slices.append({"source": relative, "startLine": start, "endLine": actual_end,
                                "labels": sorted(set(labels)), "text": "\n".join(content[start - 1:actual_end]),
                                "complete": actual_end == end})
            lines_budget -= actual_end - start + 1
            if actual_end < end:
                omitted_ranges.append({"source": relative, "startLine": actual_end + 1, "endLine": end,
                                       "reason": "code output budget"})

    return {
        "engine": graph.get("engine"),
        "target": target_description,
        "depth": max_depth,
        "summary": {
            "affectedNodeCount": len(affected_nodes),
            "affectedEdgeCount": len(affected_edges),
            "affectedFunctionIds": sorted(affected_function_ids),
            "affectedSourceFiles": sorted(source_files),
            "codeSliceCount": len(code_slices),
            "unresolvedCount": len(relevant_unresolved),
            "graphCoverage": graph.get("summary", {}),
            "codeOutputComplete": not omitted_ranges,
        },
        "nodes": affected_nodes,
        "edges": affected_edges,
        "impactPaths": [{"nodeId": node_id, "distance": distance, "path": paths[node_id]}
                        for node_id, distance in sorted(distances.items(), key=lambda pair: (pair[1], pair[0]))],
        "unresolved": relevant_unresolved,
        "code": code_slices,
        "omittedCode": omitted_ranges,
        "sourceDigests": {relative: index.get("sources", {}).get(relative) for relative in sorted(source_files)},
        "limitations": [
            "Tree-sitter resolves syntax and static references; it cannot prove runtime values created through reflection or server behavior.",
            "Ambiguous and dynamic targets are returned in unresolved instead of being guessed.",
            "Code slices are read from the exact indexed source files and retain inclusive line numbers.",
        ],
    }


def scan_project(root: Path) -> dict[str, Any]:
    lua_files = sorted(
        path for path in root.rglob("*")
        if path.is_file() and path.suffix.lower() in {".lua", ".luau"}
        if not any(part in EXCLUDED_DIRS for part in path.parts)
    )
    functions: dict[str, dict[str, Any]] = {}
    registrations: list[dict[str, Any]] = []
    providers: list[dict[str, Any]] = []
    features: list[dict[str, Any]] = []
    ui_bindings: list[dict[str, Any]] = []
    inventory_rules: list[dict[str, Any]] = []
    documents: list[dict[str, Any]] = []
    knowledge_sources: list[dict[str, Any]] = []
    sources: dict[str, str] = {}
    parse_notes: list[dict[str, str]] = []
    code_files: list[dict[str, Any]] = []
    parser_counts = {"tree-sitter-luau": 0, "lexical-fallback": 0, "syntax-error-files": 0}
    analysis_engine = "tree-sitter-luau"

    for path in lua_files:
        try:
            source = path.read_text(encoding="utf-8-sig")
        except (OSError, UnicodeDecodeError) as exc:
            parse_notes.append({"source": str(path), "message": f"Could not read source: {exc}"})
            continue
        relative = path.relative_to(root).as_posix()
        digest = hashlib.sha256(source.encode("utf-8")).hexdigest()
        sources[relative] = digest
        tokens = tokenize(source)
        constants = _local_string_constants(tokens)
        literal_tables = _local_literal_tables(tokens)
        providers.extend(_parse_builtin_providers(tokens, relative))

        try:
            if __package__:
                from .polar_luau import parse_source
            else:
                from polar_luau import parse_source
            parsed = parse_source(root, source, tokens, relative)
            calls = parsed["calls"]
            analysis_engine = parsed["engine"]
            parser_counts[parsed["engine"]] = parser_counts.get(parsed["engine"], 0) + 1
            code_file = parsed.get("codeIndex") or {"source": relative, "symbols": [], "callSites": [],
                                                      "moduleLoads": [], "dynamicReferences": [], "uiControls": [],
                                                      "uiBindings": [], "syntaxErrors": parsed.get("syntaxErrors", [])}
            code_file["source"] = relative
            code_file["sha256"] = digest
            code_files.append(code_file)
            if parsed["syntaxErrors"]:
                parser_counts["syntax-error-files"] += 1
                parse_notes.append({
                    "source": relative,
                    "message": f"Luau parser found {len(parsed['syntaxErrors'])} syntax error node(s); parsed graph may be incomplete and registrations use lexical fallback",
                })
                calls = list(_scan_calls(tokens))
        except (ImportError, OSError, RuntimeError) as exc:
            calls = list(_scan_calls(tokens))
            parser_counts["lexical-fallback"] += 1
            code_files.append({"source": relative, "sha256": digest, "symbols": [], "callSites": [],
                               "moduleLoads": [], "dynamicReferences": [], "uiControls": [], "uiBindings": [],
                               "syntaxErrors": [], "parser": "lexical-fallback"})
            parse_notes.append({"source": relative, "message": f"Tree-sitter unavailable; lexical fallback used: {exc}"})

        for call in calls:
            call["args"] = [_resolve_constants(value, constants) for value in call["args"]]
            method = call["method"]
            args = call["args"]
            line = call["line"]
            receiver = call["receiver"]
            if method in {"Register", "RegisterFunction"}:
                function = _extract_function_registration(call, relative)
                if function:
                    function_id = function["id"]
                    if function_id not in functions:
                        functions[function_id] = {**function, "registrations": []}
                    else:
                        existing = functions[function_id]
                        if existing.get("kind") == "unspecified" and function.get("kind") != "unspecified":
                            existing["kind"] = function["kind"]
                        if not existing.get("providers") and function.get("providers"):
                            existing["providers"] = function["providers"]
                        existing["explicitContract"] = existing.get("explicitContract") or function.get("explicitContract")
                    functions[function_id]["registrations"].append({
                        "registration": function["registration"], "source": function["source"]
                    })
                    registrations.append({**function, "sourceLine": _line_text(source, line)})
            elif method in {"RegisterProvider", "RegisterModule"}:
                provider_id = args[0] if args and isinstance(args[0], str) else None
                raw_methods = args[2] if len(args) > 2 else None
                options = args[3] if len(args) > 3 and isinstance(args[3], dict) else {}
                default_style = "colon" if method == "RegisterModule" else "colon"
                provider = {
                    "id": provider_id,
                    "methods": _provider_methods(raw_methods, default_style),
                    "aliases": _string_values(options.get("aliases")),
                    "resource": options.get("resource"),
                    "source": f"{relative}:{line}",
                    "kind": "explicit",
                    "dynamicDiscovery": raw_methods is None or bool(options.get("discoverPublicMethods")),
                }
                if provider_id:
                    providers.append(provider)
            elif method == "RegisterFeature":
                parent_id = args[0] if args and isinstance(args[0], str) else None
                spec = args[1] if len(args) > 1 and isinstance(args[1], dict) else {}
                feature_id = spec.get("id")
                if isinstance(feature_id, str):
                    features.append({
                        "id": feature_id,
                        "name": spec.get("name") or feature_id,
                        "parentId": parent_id,
                        "contractId": spec.get("contractId"),
                        "source": f"{relative}:{line}",
                    })
            elif method == "AddInventoryRule":
                function_id = args[0] if args and isinstance(args[0], str) else None
                rule = args[1] if len(args) > 1 and isinstance(args[1], dict) else {}
                if function_id:
                    definitions: list[Any] = [rule]
                    dynamic = rule.get("dynamic") or rule.get("expression")
                    loop_binding = None
                    if isinstance(dynamic, str) and dynamic.isidentifier():
                        loop_binding = _loop_binding_for_variable(tokens, call["tokenIndex"], dynamic)
                        table_name = loop_binding.get("tableName") if loop_binding else None
                        table_info = literal_tables.get(table_name) if table_name else None
                        table_value = table_info.get("value") if isinstance(table_info, dict) else None
                        if isinstance(table_value, list) and table_value:
                            definitions = table_value
                    loop_overrides = _loop_variable_assignments(tokens, loop_binding, call["tokenIndex"]) if loop_binding else {}
                    for definition_index, definition in enumerate(definitions, start=1):
                        if not isinstance(definition, dict):
                            definition = {}
                        definition = {**definition, **loop_overrides}
                        inventory_rules.append({
                            "functionId": function_id,
                            "item": definition.get("item"),
                            "maximum": definition.get("maximum"),
                            "maximumMethod": definition.get("maximumMethod"),
                            "maximumProvider": definition.get("maximumProvider"),
                            "scope": definition.get("scope"),
                            "optionKey": (
                                definition.get("enabled", {}).get("key")
                                if isinstance(definition.get("enabled"), dict) else None
                            ),
                            "definitionIndex": definition_index if len(definitions) > 1 else None,
                            "definitionSource": (
                                f"{relative}:{table_info['line']}"
                                if loop_binding and isinstance(table_info, dict) else None
                            ),
                            "source": f"{relative}:{line}",
                        })
            elif method == "BindUI":
                spec = args[1] if len(args) > 1 and isinstance(args[1], dict) else {}
                function_id = spec.get("functionId")
                if isinstance(function_id, str):
                    control = call.get("argExpressions", [None])[0]
                    if not control:
                        first_span = call["arg_spans"][0] if call.get("arg_spans") else None
                        control = " ".join(token.value for token in tokens[first_span[0]:first_span[1]]) if first_span else None
                    ui_bindings.append({
                        "functionId": function_id,
                        "controlId": spec.get("controlId"),
                        "mode": spec.get("mode"),
                        "control": control,
                        "source": f"{relative}:{line}",
                    })

    # Merge provider declarations for a stable catalog while preserving exact source links.
    provider_map: dict[str, dict[str, Any]] = {}
    aliases: dict[str, str] = {}
    for provider in providers:
        provider_id = provider.get("id")
        if not isinstance(provider_id, str):
            continue
        current = provider_map.setdefault(provider_id, {
            "id": provider_id, "methods": {}, "aliases": [], "keys": [], "resources": [], "sources": [],
            "dynamicDiscovery": False,
        })
        current["methods"].update(provider.get("methods") or {})
        if provider.get("key"):
            current.setdefault("keys", [])
            if provider["key"] not in current["keys"]:
                current["keys"].append(provider["key"])
        current["aliases"] = sorted(set(current["aliases"]) | set(provider.get("aliases") or []))
        if provider.get("resource"):
            current["resources"].append(provider["resource"])
        current["sources"].append(provider.get("source"))
        current["dynamicDiscovery"] = current["dynamicDiscovery"] or bool(provider.get("dynamicDiscovery"))
        for alias in provider.get("aliases") or []:
            aliases[alias] = provider_id

    for function in functions.values():
        function["uiBindings"] = [binding for binding in ui_bindings if binding["functionId"] == function["id"]]
        function["inventoryRules"] = [rule for rule in inventory_rules if rule["functionId"] == function["id"]]
        function["features"] = [feature for feature in features if feature.get("parentId") == function["id"]]

    for function in functions.values():
        dependencies = _string_values(function.get("dependsOn"))
        provider_declarations = function.get("providers") if isinstance(function.get("providers"), dict) else {}
        shared_users = []
        for other in functions.values():
            if other["id"] == function["id"]:
                continue
            other_providers = other.get("providers") if isinstance(other.get("providers"), dict) else {}
            shared = sorted(set(provider_declarations) & set(other_providers))
            if shared:
                shared_users.append({"functionId": other["id"], "providers": shared})
        function["impact"] = {
            "dependsOn": dependencies,
            "dependents": sorted(other["id"] for other in functions.values()
                                  if function["id"] in _string_values(other.get("dependsOn"))),
            "sharedProviderUsers": sorted(shared_users, key=lambda item: item["functionId"]),
        }

    # Index the architecture documentation alongside source. Text is not treated as
    # runtime truth; its links are useful for context packs and drift reviews.
    markdown_files = sorted((root / "docs").rglob("*.md")) if (root / "docs").is_dir() else []
    if (root / "README.md").is_file():
        markdown_files.append(root / "README.md")
    for path in markdown_files:
        try:
            text = path.read_text(encoding="utf-8-sig")
        except (OSError, UnicodeDecodeError) as exc:
            parse_notes.append({"source": path.relative_to(root).as_posix(), "message": f"Could not read documentation: {exc}"})
            continue
        relative = path.relative_to(root).as_posix()
        sources[relative] = hashlib.sha256(text.encode("utf-8")).hexdigest()
        headings = [{"text": match.group(2).strip(), "line": text.count("\n", 0, match.start()) + 1}
                    for match in re.finditer(r"^(#{1,6})\s+(.+?)\s*#*\s*$", text, re.MULTILINE)]
        function_refs = sorted(function_id for function_id in functions if function_id in text)
        provider_refs = sorted(provider_id for provider_id in provider_map if
                               re.search(r"(?<![A-Za-z0-9_])" + re.escape(provider_id) + r"(?![A-Za-z0-9_])", text))
        documents.append({"path": relative, "title": headings[0]["text"] if headings else path.stem,
                          "headings": headings, "functionIds": function_refs, "providerIds": provider_refs,
                          "sha256": sources[relative], "source": relative})

    data_files = sorted((root / "docs").rglob("*.json")) if (root / "docs").is_dir() else []
    for path in data_files:
        try:
            raw = path.read_text(encoding="utf-8-sig")
            value = json.loads(raw)
        except (OSError, UnicodeDecodeError, json.JSONDecodeError) as exc:
            parse_notes.append({"source": path.relative_to(root).as_posix(), "message": f"Could not read structured knowledge file: {exc}"})
            continue
        relative = path.relative_to(root).as_posix()
        sources[relative] = hashlib.sha256(raw.encode("utf-8")).hexdigest()
        refs = set()
        if isinstance(value, dict):
            for row in value.get("failures", []):
                refs.update(row.get("functionIds", []) if isinstance(row, dict) else [])
            for row in value.get("claims", []):
                refs.update(row.get("functionIds", []) if isinstance(row, dict) else [])
        knowledge_sources.append({"path": relative, "kind": "json-knowledge", "functionIds": sorted(refs),
                                  "sha256": sources[relative]})

    index = {
        "schemaVersion": SCHEMA_VERSION,
        "analysisEngine": analysis_engine,
        "parserStats": parser_counts,
        "generatedAt": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
        "project": root.name,
        "sources": sources,
        "codeIndex": {
            "engine": "tree-sitter-luau full-source AST",
            "files": code_files,
            "summary": {
                "fileCount": len(code_files),
                "symbolCount": sum(len(item.get("symbols", [])) for item in code_files),
                "callSiteCount": sum(len(item.get("callSites", [])) for item in code_files),
                "moduleLoadCount": sum(len(item.get("moduleLoads", [])) for item in code_files),
                "dynamicReferenceCount": sum(len(item.get("dynamicReferences", [])) for item in code_files),
                "uiControlCount": sum(len(item.get("uiControls", [])) for item in code_files),
            },
        },
        "functions": functions,
        "registrations": registrations,
        "providers": provider_map,
        "providerAliases": aliases,
        "features": features,
        "uiBindings": ui_bindings,
        "inventoryRules": inventory_rules,
        "documents": documents,
        "knowledgeSources": knowledge_sources,
        "parseNotes": parse_notes,
    }
    index["impactGraph"] = _build_impact_graph(index)
    index["codeIndex"]["summary"]["resolvedCallSiteCount"] = sum(
        1 for code_file in code_files for call in code_file.get("callSites", [])
        if call.get("resolution") == "resolved-source-symbol")
    index["codeIndex"]["summary"]["resolvedTargetWithoutCallerCount"] = sum(
        1 for code_file in code_files for call in code_file.get("callSites", [])
        if call.get("resolution") == "resolved-target-no-caller")
    index["codeIndex"]["summary"]["dynamicCallSiteCount"] = sum(
        1 for code_file in code_files for call in code_file.get("callSites", [])
        if call.get("dynamic") is True)
    index["codeIndex"]["summary"]["ambiguousCallSiteCount"] = sum(
        1 for code_file in code_files for call in code_file.get("callSites", [])
        if call.get("resolution") in {"ambiguous-same-file", "ambiguous-global-symbol"})
    index["codeIndex"]["summary"]["externalOrUnresolvedCallSiteCount"] = sum(
        1 for code_file in code_files for call in code_file.get("callSites", [])
        if call.get("resolution") == "external-or-unresolved")
    index["codeIndex"]["summary"]["callSitesWithoutEnclosingFunctionCount"] = sum(
        1 for code_file in code_files for call in code_file.get("callSites", [])
        if call.get("callerSymbol") is None)
    resolution_counts: dict[str, int] = {}
    for code_file in code_files:
        for call in code_file.get("callSites", []):
            resolution = str(call.get("resolution") or "unclassified")
            resolution_counts[resolution] = resolution_counts.get(resolution, 0) + 1
    index["codeIndex"]["summary"]["callSiteResolutionCounts"] = resolution_counts
    return index


def load_runtime_snapshot(root: Path) -> dict[str, Any] | None:
    path = root / ".polar-workbench" / "runtime-registry-snapshot.json"
    try:
        value = json.loads(path.read_text(encoding="utf-8"))
    except FileNotFoundError:
        return None
    except (OSError, json.JSONDecodeError) as exc:
        raise ValueError(f"Runtime registry snapshot is unreadable: {exc}") from exc
    if not isinstance(value, dict) or value.get("schemaVersion") != 1 or not isinstance(value.get("tasks"), dict):
        raise ValueError("Runtime registry snapshot must use schemaVersion 1 and a task map")
    return value


def save_runtime_snapshot(root: Path, snapshot: Any) -> Path:
    if not isinstance(snapshot, dict) or snapshot.get("schemaVersion") != 1:
        raise ValueError("Expected a Forge DescribeRegistry snapshot with schemaVersion 1")
    tasks = snapshot.get("tasks")
    if not isinstance(tasks, dict) or len(tasks) > 10000:
        raise ValueError("Runtime snapshot tasks must be an object with at most 10,000 entries")
    for task_id, task in tasks.items():
        if not isinstance(task_id, str) or not isinstance(task, dict):
            raise ValueError("Runtime snapshot contains a malformed task entry")
        if task.get("id") not in (None, task_id):
            raise ValueError(f"Runtime snapshot task key does not match task.id: {task_id}")
    try:
        encoded = json.dumps(snapshot, ensure_ascii=False, indent=2, allow_nan=False)
    except (TypeError, ValueError) as exc:
        raise ValueError(f"Runtime snapshot is not JSON-safe: {exc}") from exc
    if len(encoded.encode("utf-8")) > 4_000_000:
        raise ValueError("Runtime snapshot exceeds the 4 MB import limit")
    output = root / ".polar-workbench" / "runtime-registry-snapshot.json"
    output.parent.mkdir(parents=True, exist_ok=True)
    temporary = output.with_suffix(".json.tmp")
    temporary.write_text(encoded + "\n", encoding="utf-8")
    temporary.replace(output)
    return output


def compare_runtime_snapshot(index: dict[str, Any], snapshot: dict[str, Any]) -> dict[str, Any]:
    if not isinstance(snapshot, dict) or snapshot.get("schemaVersion") != 1:
        raise ValueError("Unsupported runtime registry snapshot schema")
    runtime_tasks = snapshot.get("tasks")
    if not isinstance(runtime_tasks, dict):
        raise ValueError("Runtime registry snapshot has no task map")
    static_functions = index.get("functions", {})
    static_ids = set(static_functions)
    runtime_ids = {key for key, value in runtime_tasks.items() if isinstance(key, str) and isinstance(value, dict)}

    def static_providers(value: Any) -> dict[str, tuple[str, ...]]:
        result: dict[str, tuple[str, ...]] = {}
        if not isinstance(value, dict):
            return result
        for provider, methods in value.items():
            if isinstance(provider, str):
                result[provider] = tuple(sorted(_string_values(methods)))
        return result

    def runtime_providers(value: Any) -> dict[str, tuple[str, ...]]:
        result: dict[str, tuple[str, ...]] = {}
        if isinstance(value, list):
            rows = value
        elif isinstance(value, dict):
            rows = [{"id": provider, "methods": methods} for provider, methods in value.items()]
        else:
            rows = []
        for row in rows:
            if isinstance(row, dict) and isinstance(row.get("id"), str):
                result[row["id"]] = tuple(sorted(_string_values(row.get("methods"))))
        return result

    mismatches: list[dict[str, Any]] = []
    dynamic_resources: list[dict[str, Any]] = []
    comparable_fields = ("name", "kind", "module", "priority", "version")
    for function_id in sorted(static_ids & runtime_ids):
        static = static_functions[function_id]
        live = runtime_tasks[function_id]
        fields: dict[str, dict[str, Any]] = {}
        for field in comparable_fields:
            static_value = static.get(field)
            if field == "version":
                live_value = live.get("contractVersion")
            elif field == "priority":
                # Forge's effective priority can be changed by a user override
                # or runtime arbitration. Compare the declared base value.
                live_value = live.get("defaultPriority")
            else:
                live_value = live.get(field)
            if static_value is not None and live_value is not None and str(static_value) != str(live_value):
                fields[field] = {"static": static_value, "runtime": live_value}
        declared_providers = static_providers(static.get("providers"))
        observed_providers = runtime_providers(live.get("providers"))
        if declared_providers != observed_providers:
            fields["providers"] = {"static": declared_providers, "runtime": observed_providers}
        if fields:
            mismatches.append({"functionId": function_id, "fields": fields})

        resource_spec = static.get("resources")
        runtime_resource = live.get("resources") if isinstance(live.get("resources"), dict) else {}
        if isinstance(resource_spec, dict) and resource_spec.get("dynamic"):
            metadata = static.get("analysis", {}).get("dynamicResources", {}) if isinstance(static.get("analysis"), dict) else {}
            possible = set(_string_values(metadata.get("possible"))) if isinstance(metadata, dict) else set()
            effective = set(_string_values(runtime_resource.get("lastEffective")))
            outside = sorted(effective - possible) if possible else []
            dynamic_resources.append({
                "functionId": function_id,
                "resolver": metadata.get("resolver") if isinstance(metadata, dict) else None,
                "runtimeLastEffective": sorted(effective),
                "declaredPossible": sorted(possible),
                "outsideDeclaredPossible": outside,
                "certainty": "runtime-snapshot" if snapshot.get("source") == "Polar.Forge:DescribeRegistry" else "imported-snapshot",
            })

    return {
        "snapshotSource": snapshot.get("source"),
        "generatedAt": snapshot.get("generatedAt"),
        "sessionId": snapshot.get("sessionId"),
        "placeId": snapshot.get("placeId"),
        "placeVersion": snapshot.get("placeVersion"),
        "currentSea": snapshot.get("currentSea"),
        "contractRevision": snapshot.get("contractRevision"),
        "providerRevision": snapshot.get("providerRevision"),
        "staticFunctionCount": len(static_ids),
        "runtimeTaskCount": len(runtime_ids),
        "matchingFunctionCount": len(static_ids & runtime_ids),
        "staticOnlyFunctionIds": sorted(static_ids - runtime_ids),
        "runtimeOnlyTaskIds": sorted(runtime_ids - static_ids),
        "mismatches": mismatches,
        "dynamicResources": dynamic_resources,
        "limits": [
            "The snapshot records the last effective resource set; it does not call dynamic resource resolvers.",
            "A snapshot only describes the loaded session at its generatedAt time; it is not a live subscription.",
        ],
    }


def validate_index(index: dict[str, Any]) -> list[dict[str, str]]:
    issues: list[dict[str, str]] = []
    functions = index.get("functions", {})
    providers = index.get("providers", {})
    aliases = index.get("providerAliases", {})
    parser_stats = index.get("parserStats", {})
    fallback_files = int(parser_stats.get("lexical-fallback", 0) or 0)
    syntax_error_files = int(parser_stats.get("syntax-error-files", 0) or 0)
    if fallback_files:
        issues.append({
            "severity": "warning", "code": "parser_fallback_files", "functionId": "?",
            "source": None,
            "message": f"{fallback_files} Luau source file(s) used lexical fallback; full AST impact coverage is incomplete",
        })
    if syntax_error_files:
        issues.append({
            "severity": "warning", "code": "parser_syntax_error_files", "functionId": "?",
            "source": None,
            "message": f"{syntax_error_files} Luau source file(s) contain parser error nodes; impact links in them may be incomplete",
        })

    for function in functions.values():
        for dependency in _string_values(function.get("dependsOn")):
            if dependency not in functions:
                issues.append({
                    "severity": "error", "code": "dependency_missing", "functionId": function["id"],
                    "source": function.get("source"),
                    "message": f"{function['id']} depends on missing function {dependency}",
                })
        declarations = function.get("providers") if isinstance(function.get("providers"), dict) else {}
        for use in function.get("providerUses", []):
            provider_id = use.get("provider")
            method_name = use.get("capability")
            if not isinstance(provider_id, str) or not isinstance(method_name, str):
                issues.append({
                    "severity": "warning", "code": "dynamic_provider_use", "functionId": function["id"],
                    "source": f"{function.get('source', '').rsplit(':', 1)[0]}:{use.get('line', 1)}",
                    "message": f"{function['id']} uses a dynamic Provider/capability name that Workbench cannot validate",
                })
                continue
            declared = declarations.get(provider_id)
            declared_methods = set(_string_values(declared))
            # Provider method declarations may be arrays (the canonical Polar
            # contract form) or method maps. Accept both parsed shapes here.
            if not isinstance(declared, (dict, list)) or method_name not in declared_methods:
                issues.append({
                    "severity": "error", "code": "provider_use_not_declared", "functionId": function["id"],
                    "source": f"{function.get('source', '').rsplit(':', 1)[0]}:{use.get('line', 1)}",
                    "message": f"{function['id']} calls ctx:Use({provider_id}.{method_name}) without declaring that capability",
                })
        if function.get("asyncCalls") and not any(hook in function.get("callbackHooks", [])
                                                   for hook in ("stop", "onYield", "onSuspend")):
            for async_call in function["asyncCalls"]:
                issues.append({
                    "severity": "warning", "code": "async_cleanup_not_declared", "functionId": function["id"],
                    "source": f"{function.get('source', '').rsplit(':', 1)[0]}:{async_call.get('line', 1)}",
                    "message": f"{function['id']} starts {async_call.get('receiver')}.{async_call.get('method')} in a registered callback without a declared stop/yield/suspend hook",
                })
    visiting: list[str] = []
    visited: set[str] = set()

    def visit(function_id: str) -> None:
        if function_id in visiting:
            cycle = visiting[visiting.index(function_id):] + [function_id]
            issues.append({
                "severity": "error", "code": "dependency_cycle", "functionId": function_id,
                "source": functions.get(function_id, {}).get("source"),
                "message": "Dependency cycle: " + " -> ".join(cycle),
            })
            return
        if function_id in visited or function_id not in functions:
            return
        visiting.append(function_id)
        for dependency in _string_values(functions[function_id].get("dependsOn")):
            visit(dependency)
        visiting.pop()
        visited.add(function_id)

    for function_id in functions:
        visit(function_id)

    # Duplicate Forge registrations are flagged; a contract and Forge registration
    # for the same ID is expected and is merged in `functions`.
    by_id: dict[str, list[dict[str, Any]]] = {}
    for registration in index.get("registrations", []):
        registration_name = registration.get("registration", "")
        if "forge" in registration_name.lower() and (
            ":Register(" in registration_name or ":RegisterFunction(" in registration_name
        ):
            by_id.setdefault(registration["id"], []).append(registration)
    for function_id, rows in by_id.items():
        unique_sources = sorted({row["source"] for row in rows})
        if len(unique_sources) > 1:
            issues.append({
                "severity": "warning",
                "code": "multiple_runtime_registrations",
                "functionId": function_id,
                "message": "Function has multiple runtime registrations: " + ", ".join(unique_sources),
            })

    for binding in index.get("uiBindings", []):
        if binding["functionId"] not in functions:
            issues.append({
                "severity": "error", "code": "ui_function_missing", "functionId": binding["functionId"],
                "source": binding.get("source"),
                "message": f"UI binding {binding.get('controlId') or '?'} references an unindexed function at {binding['source']}",
            })
    for rule in index.get("inventoryRules", []):
        if rule["functionId"] not in functions:
            issues.append({
                "severity": "error", "code": "inventory_function_missing", "functionId": rule["functionId"],
                "source": rule.get("source"),
                "message": f"Inventory rule for {rule.get('item') or '?'} references an unindexed function at {rule['source']}",
            })
    for feature in index.get("features", []):
        if feature.get("parentId") not in functions:
            issues.append({
                "severity": "error", "code": "feature_parent_missing", "functionId": feature.get("parentId") or "?",
                "source": feature.get("source"),
                "message": f"Feature {feature['id']} has no indexed parent at {feature['source']}",
            })
        contract_id = feature.get("contractId")
        if contract_id and contract_id not in functions:
            issues.append({
                "severity": "error", "code": "feature_contract_missing", "functionId": feature.get("parentId") or "?",
                "source": feature.get("source"),
                "message": f"Feature {feature['id']} references missing contract {contract_id} at {feature['source']}",
            })

    for function in functions.values():
        declarations = function.get("providers")
        if not isinstance(declarations, dict):
            continue
        for provider_id, raw_methods in declarations.items():
            if provider_id.isdigit() and isinstance(raw_methods, str):
                provider_id, raw_methods = raw_methods, {}
            canonical = aliases.get(provider_id, provider_id)
            known = providers.get(canonical)
            if not known:
                issues.append({
                    "severity": "warning", "code": "provider_not_indexed", "functionId": function["id"],
                    "source": function.get("source"),
                    "message": f"Provider '{provider_id}' used by {function['id']} is not in the static provider catalog",
                })
                continue
            requested = _string_values(raw_methods)
            if not requested or known.get("dynamicDiscovery"):
                continue
            for method_name in requested:
                if method_name not in known.get("methods", {}):
                    issues.append({
                        "severity": "error", "code": "provider_method_missing", "functionId": function["id"],
                        "source": function.get("source"),
                        "message": f"{function['id']} declares {canonical}.{method_name}, absent from the explicit provider API ({', '.join(known.get('sources', []))})",
                    })

    graph_unresolved = index.get("impactGraph", {}).get("unresolved", [])
    analysis_issue_kinds = {
        "provider-implementation-hint-unresolved": "analysis_implementation_hint_unresolved",
        "invalid-provider-implementation-hint": "analysis_implementation_hint_invalid",
    }
    for item in graph_unresolved:
        code = analysis_issue_kinds.get(item.get("kind"))
        if code:
            function_id = str(item.get("functionId") or "?")
            issues.append({"severity": "warning", "code": code, "functionId": function_id,
                           "source": item.get("source"),
                           "message": f"Workbench analysis metadata for {function_id} could not be resolved: {item.get('declaredSymbol') or item.get('capability') or item.get('kind')}"})
    for function in functions.values():
        analysis = function.get("analysis") if isinstance(function.get("analysis"), dict) else {}
        dynamic = analysis.get("dynamicResources") if isinstance(analysis.get("dynamicResources"), dict) else {}
        raw_resources = function.get("resources")
        if isinstance(raw_resources, dict) and raw_resources.get("dynamic") and dynamic.get("resolver"):
            if str(raw_resources.get("dynamic")) != str(dynamic["resolver"]):
                issues.append({"severity": "warning", "code": "analysis_resource_resolver_mismatch",
                               "functionId": function["id"], "source": function.get("source"),
                               "message": f"Declared resource resolver {dynamic['resolver']} does not match scanned expression {raw_resources['dynamic']}"})
        possible = _string_values(dynamic.get("possible"))
        unknown = sorted(set(possible) - {"body", "boat", "travel", "combat", "haki", "weapon"})
        if unknown:
            issues.append({"severity": "warning", "code": "analysis_resource_candidate_unknown",
                           "functionId": function["id"], "source": function.get("source"),
                           "message": "Analysis metadata lists unknown resource candidate(s): " + ", ".join(unknown)})
    return issues


def _load_previous_index(path: Path) -> dict[str, Any] | None:
    try:
        value = json.loads(path.read_text(encoding="utf-8"))
        return value if isinstance(value, dict) else None
    except (OSError, json.JSONDecodeError):
        return None


def compare_indexes(previous: dict[str, Any] | None, current: dict[str, Any]) -> dict[str, Any]:
    if not previous or not isinstance(previous.get("functions"), dict):
        return {
            "baseline": "first scan",
            "addedFunctions": sorted(current.get("functions", {})),
            "removedFunctions": [],
            "changedFunctions": [],
            "changedProviders": [],
            "changedSourceFiles": sorted(current.get("sources", {})),
            "changedDocuments": sorted(document.get("path", "") for document in current.get("documents", [])),
            "changedKnowledgeFiles": sorted(item.get("path", "") for item in current.get("knowledgeSources", [])),
            "functionsInChangedFiles": [],
            "introducedIssues": [],
        }

    old_functions = previous.get("functions", {})
    new_functions = current.get("functions", {})
    old_sources = previous.get("sources", {})
    new_sources = current.get("sources", {})
    changed_files = sorted(path for path in set(old_sources) | set(new_sources)
                           if old_sources.get(path) != new_sources.get(path))
    fields = ("name", "kind", "module", "providers", "resources", "priority", "dependsOn",
              "lifecycleHooks", "cooldown", "enabledKey", "providerUses", "directCalls",
              "asyncCalls", "uiBindings", "inventoryRules", "features")
    changed_functions = []
    for function_id in sorted(set(old_functions) & set(new_functions)):
        before, after = old_functions[function_id], new_functions[function_id]
        changed = [field for field in fields if before.get(field) != after.get(field)]
        if changed:
            changed_functions.append({"id": function_id, "fields": changed, "source": after.get("source")})

    old_providers = previous.get("providers", {})
    new_providers = current.get("providers", {})
    changed_providers = sorted(provider_id for provider_id in set(old_providers) | set(new_providers)
                               if old_providers.get(provider_id) != new_providers.get(provider_id))
    files = set(changed_files)
    functions_in_files = {function_id for function_id, function in new_functions.items()
                          if function.get("source", "").rsplit(":", 1)[0] in files}
    old_docs = {document.get("path"): document for document in previous.get("documents", [])}
    new_docs = {document.get("path"): document for document in current.get("documents", [])}
    changed_documents = sorted(path for path in files if path in old_docs or path in new_docs)
    for path in changed_documents:
        for document in (old_docs.get(path), new_docs.get(path)):
            if document:
                functions_in_files.update(document.get("functionIds", []))
    old_knowledge = {item.get("path"): item for item in previous.get("knowledgeSources", [])}
    new_knowledge = {item.get("path"): item for item in current.get("knowledgeSources", [])}
    changed_knowledge = sorted(path for path in files if path in old_knowledge or path in new_knowledge)
    for path in changed_knowledge:
        for item in (old_knowledge.get(path), new_knowledge.get(path)):
            if item:
                functions_in_files.update(item.get("functionIds", []))
    old_issue_keys = {(issue.get("code"), issue.get("functionId"), issue.get("message"))
                      for issue in previous.get("issues", [])}
    introduced = [issue for issue in current.get("issues", [])
                  if (issue.get("code"), issue.get("functionId"), issue.get("message")) not in old_issue_keys]
    return {
        "baseline": previous.get("generatedAt", "previous index"),
        "addedFunctions": sorted(set(new_functions) - set(old_functions)),
        "removedFunctions": sorted(set(old_functions) - set(new_functions)),
        "changedFunctions": changed_functions,
        "changedProviders": changed_providers,
        "changedSourceFiles": changed_files,
        "changedDocuments": changed_documents,
        "changedKnowledgeFiles": changed_knowledge,
        "functionsInChangedFiles": sorted(functions_in_files),
        "introducedIssues": introduced,
    }


def save_index(root: Path, index: dict[str, Any]) -> Path:
    output_dir = root / ".polar-workbench"
    output_dir.mkdir(parents=True, exist_ok=True)
    output = output_dir / "function-index.json"
    temporary = output.with_suffix(".json.tmp")
    temporary.write_text(json.dumps(index, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    temporary.replace(output)
    markdown = output_dir / "function-index.md"
    markdown_tmp = markdown.with_suffix(".md.tmp")
    markdown_tmp.write_text(render_markdown(index), encoding="utf-8")
    markdown_tmp.replace(markdown)
    diff_path = output_dir / "last-diff.json"
    diff_tmp = diff_path.with_suffix(".json.tmp")
    diff_tmp.write_text(json.dumps(index.get("changes", {}), indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    diff_tmp.replace(diff_path)
    return output


def _source_link(source: str | None) -> str:
    if not source:
        return "`unknown`"
    relative, separator, line = source.rpartition(":")
    if not separator or not line.isdigit():
        return f"`{source}`"
    return f"[`{source}`](../{relative}#L{line})"


def render_markdown(index: dict[str, Any]) -> str:
    functions = index.get("functions", {})
    providers = index.get("providers", {})
    issues = index.get("issues", [])
    known_failures = index.get("knownFailures", [])
    lines = [
        "# Polar Function Workbench — Live Catalog",
        "",
        f"Updated: `{index.get('generatedAt', '?')}` · {len(functions)} function IDs · "
        f"{len(providers)} providers · {len(index.get('features', []))} features · "
        f"{len(index.get('uiBindings', []))} UI bindings",
        "",
        "This file is generated from saved Lua/Luau source. Open a source link to inspect the declaration.",
        "",
        "## Functions",
        "",
        "| ID | Name | Kind | Source |",
        "| --- | --- | --- | --- |",
    ]
    for function_id, function in sorted(functions.items()):
        safe_id = function_id.replace("|", "\\|")
        safe_name = str(function.get("name") or "").replace("|", "\\|")
        safe_kind = str(function.get("kind") or "").replace("|", "\\|")
        lines.append(f"| `{safe_id}` | {safe_name} | `{safe_kind}` | {_source_link(function.get('source'))} |")

    lines.extend(["", "## Function details", ""])
    for function_id, function in sorted(functions.items()):
        lines.append(f"### `{function_id}` — {function.get('name') or function_id}")
        lines.append("")
        lines.append(f"Kind: `{function.get('kind')}` · Module: `{function.get('module') or 'not declared'}` · "
                     f"Priority: `{function.get('priority') if function.get('priority') is not None else 'dynamic/unspecified'}`")
        lines.append(f"Registration: `{function.get('registration')}` · Source: {_source_link(function.get('source'))}")
        impact = function.get("impact", {})
        dependencies = impact.get("dependsOn", [])
        dependents = impact.get("dependents", [])
        shared_users = impact.get("sharedProviderUsers", [])
        if dependencies or dependents or shared_users:
            lines.append("Impact:")
            if dependencies:
                lines.append("- Depends on: " + ", ".join(f"`{item}`" for item in dependencies))
            if dependents:
                lines.append("- Required by: " + ", ".join(f"`{item}`" for item in dependents))
            for user in shared_users:
                lines.append(f"- Shares {', '.join(f'`{provider}`' for provider in user['providers'])} with `{user['functionId']}`")
        resources = function.get("resources") or {}
        if isinstance(resources, dict) and resources.get("dynamic"):
            lines.append(f"Resources: dynamic (`{resources['dynamic']}`)")
        elif isinstance(resources, dict):
            lines.append("Resources: " + (", ".join(f"`{key}`" for key, enabled in resources.items() if enabled) or "none declared"))
        elif isinstance(resources, list):
            lines.append("Resources: " + (", ".join(f"`{item}`" for item in resources) or "none declared"))

        declared = function.get("providers") or {}
        if isinstance(declared, dict) and declared:
            lines.append("Providers:")
            for provider_id, raw_methods in declared.items():
                methods = _string_values(raw_methods)
                lines.append(f"- `{provider_id}`: " + (", ".join(f"`{method}`" for method in methods) or "provider declared without a method list"))
        else:
            lines.append("Providers: none declared statically")

        feature_rows = function.get("features", [])
        if feature_rows:
            lines.append("Features:")
            for feature in feature_rows:
                contract_link = f" · contract `{feature['contractId']}`" if feature.get("contractId") else ""
                lines.append(f"- `{feature['id']}` — {feature.get('name')}{contract_link} · {_source_link(feature.get('source'))}")

        rule_rows = function.get("inventoryRules", [])
        if rule_rows:
            lines.append("Inventory rules:")
            for rule in rule_rows:
                limit = rule.get("maximum")
                if isinstance(limit, dict) and limit.get("dynamic"):
                    limit = "dynamic fallback"
                if rule.get("maximumMethod"):
                    limit = f"{rule.get('maximumMethod')} (fallback {limit})"
                detail_source = rule.get("definitionSource") or rule.get("source")
                call_source = f" · registered at {_source_link(rule.get('source'))}" if rule.get("definitionSource") else ""
                lines.append(f"- `{rule.get('item') or 'dynamic item'}` · max `{limit or 'dynamic/unspecified'}` · "
                             f"scope `{rule.get('scope') or 'default'}` · {_source_link(detail_source)}{call_source}")

        if function.get("asyncCalls"):
            lines.append("Async actions in registered callbacks:")
            for call in function["asyncCalls"]:
                lines.append(f"- `{call.get('receiver')}.{call.get('method')}` · {_source_link(f'{function.get('source', '').rsplit(':', 1)[0]}:{call.get('line', 1)}')}")

        bindings = function.get("uiBindings", [])
        if bindings:
            lines.append("UI bindings:")
            for binding in bindings:
                lines.append(f"- `{binding.get('controlId') or 'unlabeled'}` ({binding.get('mode') or 'mode unspecified'}) · "
                             f"control `{binding.get('control') or '?'}` · {_source_link(binding.get('source'))}")
        lines.append("")

    lines.extend(["## Providers", ""])
    for provider_id, provider in sorted(providers.items()):
        aliases = ", ".join(f"`{alias}`" for alias in provider.get("aliases", [])) or "none"
        methods = ", ".join(f"`{name}`" for name in sorted(provider.get("methods", {}))) or "dynamic or not listed"
        dynamic = " · discovers additional runtime methods" if provider.get("dynamicDiscovery") else ""
        sources = ", ".join(_source_link(source) for source in provider.get("sources", []))
        lines.append(f"- **`{provider_id}`** — aliases: {aliases}; methods: {methods}{dynamic}. Sources: {sources or '`unknown`'}")

    lines.extend(["", "## Indexed architecture documents", ""])
    for document in sorted(index.get("documents", []), key=lambda item: item.get("path", "")):
        headings = document.get("headings", [])
        functions_in_doc = document.get("functionIds", [])
        lines.append(f"- **{document.get('title')}** — `{document.get('path')}` · "
                     f"{len(headings)} headings · functions: " +
                     (", ".join(f"`{item}`" for item in functions_in_doc) or "no exact function IDs indexed"))

    lines.extend(["", "## Known failure patterns", ""])
    if known_failures:
        for failure in known_failures:
            affected = ", ".join(f"`{item}`" for item in failure.get("functionIds", [])) or "project-wide"
            lines.append(f"- **`{failure.get('status')}` · {failure.get('severity')}** `{failure.get('id')}` — "
                         f"{failure.get('title')} · {affected}")
    else:
        lines.append("No failure catalog is available.")
    if index.get("knowledgeSources"):
        lines.extend(["", "## Structured knowledge sources", ""])
        for item in index["knowledgeSources"]:
            lines.append(f"- `{item.get('path')}` · {len(item.get('functionIds', []))} linked functions · hash `{item.get('sha256', '')[:12]}`")

    lines.extend(["", "## Static findings", ""])
    if issues:
        for issue in issues:
            lines.append(f"- **{issue['severity'].upper()} `{issue['code']}`** `{issue.get('functionId', '')}` — {issue['message']}")
    else:
        lines.append("No definite link errors were found in the declarations this index can resolve.")
    changes = index.get("changes", {})
    if changes:
        lines.extend(["", "## Changes since previous index", ""])
        if changes.get("baseline") == "first scan":
            lines.append("This is the first saved baseline.")
        else:
            lines.append(f"Changed source files: {len(changes.get('changedSourceFiles', []))}; "
                         f"changed documents: {len(changes.get('changedDocuments', []))}; "
                         f"changed knowledge files: {len(changes.get('changedKnowledgeFiles', []))}; "
                         f"affected function IDs: {len(changes.get('functionsInChangedFiles', []))}; "
                         f"function metadata changes: {len(changes.get('changedFunctions', []))}; "
                         f"new static findings: {len(changes.get('introducedIssues', []))}.")
            for function_id in changes.get("addedFunctions", []):
                lines.append(f"- Added function: `{function_id}`")
            for function_id in changes.get("removedFunctions", []):
                lines.append(f"- Removed function: `{function_id}`")
            for function in changes.get("changedFunctions", []):
                lines.append(f"- Changed `{function['id']}` fields: {', '.join(function['fields'])} · {_source_link(function.get('source'))}")
            for document in changes.get("changedDocuments", []):
                lines.append(f"- Changed architecture document: `{document}`")
    lines.append("")
    lines.append("Dynamic Luau expressions remain labeled as dynamic. This catalog is an index and static link check, not proof of game behavior.")
    lines.append("")
    return "\n".join(lines)


def refresh(root: Path) -> tuple[dict[str, Any], list[dict[str, str]], Path]:
    previous = _load_previous_index(root / ".polar-workbench" / "function-index.json")
    index = scan_project(root)
    issues = validate_index(index)
    index["issues"] = issues
    failure_path = root / "docs" / "POLAR_WORKBENCH_FAILURE_CATALOG.json"
    try:
        failure_catalog = json.loads(failure_path.read_text(encoding="utf-8"))
        index["knownFailures"] = failure_catalog.get("failures", []) if isinstance(failure_catalog, dict) else []
    except (OSError, json.JSONDecodeError):
        index["knownFailures"] = []
    index["changes"] = compare_indexes(previous, index)
    output = save_index(root, index)
    return index, issues, output


def print_summary(index: dict[str, Any], issues: list[dict[str, str]], output: Path) -> None:
    print(f"Polar Workbench indexed {len(index['functions'])} function IDs, "
          f"{len(index['providers'])} providers, {len(index['features'])} features, "
          f"{len(index['uiBindings'])} UI bindings, {len(index.get('documents', []))} architecture documents, "
          f"and {len(index.get('knownFailures', []))} known failure patterns.")
    print(f"Saved JSON: {output}")
    print(f"Saved IDE view: {output.with_suffix('.md')}")
    errors = sum(1 for issue in issues if issue["severity"] == "error")
    warnings = sum(1 for issue in issues if issue["severity"] == "warning")
    print(f"Static findings: {errors} error(s), {warnings} warning(s).")
    for issue in issues:
        print(f"[{issue['severity'].upper()}] {issue['code']} {issue.get('functionId', '')}: {issue['message']}")


def _resolve_root(value: str | None) -> Path:
    root = Path(value).resolve() if value else Path(__file__).resolve().parents[1]
    if not root.is_dir():
        raise SystemExit(f"Project root does not exist: {root}")
    return root


def main(argv: list[str] | None = None) -> int:
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    parser = argparse.ArgumentParser(description="Polar-aware function catalog for the local IDE.")
    parser.add_argument("command", choices=("setup", "scan", "list", "show", "impact", "check", "watch"))
    parser.add_argument("function_id", nargs="?", help="Function ID for the show command")
    parser.add_argument("--root", help="Polar project root; defaults to this tool's parent folder")
    parser.add_argument("--interval", type=float, default=0.75, help="File-watch polling interval in seconds")
    parser.add_argument("--path", help="Indexed source file to inspect as a changed node")
    parser.add_argument("--depth", type=int, default=4, help="Maximum graph hops for impact (1–8)")
    parser.add_argument("--max-code-lines", type=int, default=30000, help="Maximum exact source lines included")
    args = parser.parse_args(argv)
    root = _resolve_root(args.root)

    if args.command == "setup":
        try:
            from polar_luau import _parser
            _parser(root)
            print("Polar Workbench Luau parser is ready.")
            return 0
        except (ImportError, OSError, RuntimeError):
            requirements = root / "requirements-workbench.txt"
            target = root / ".polar-workbench" / "pydeps"
            command = [sys.executable, "-m", "pip", "install", "--target", str(target), "-r", str(requirements)]
            result = subprocess.run(command, cwd=root, check=False)
            if result.returncode != 0:
                return result.returncode
            print("Polar Workbench Luau parser installed.")
            return 0

    if args.command == "watch":
        index, issues, output = refresh(root)
        print_summary(index, issues, output)
        print(f"Polar Workbench watching saved Lua/Luau files in {root}", flush=True)
        last_snapshot = index["sources"]
        try:
            while True:
                time.sleep(max(0.2, args.interval))
                updated = scan_project(root)
                if updated["sources"] != last_snapshot:
                    index, issues, output = refresh(root)
                    last_snapshot = index["sources"]
                    print(f"\nSource change detected at {index['generatedAt']}", flush=True)
                    print_summary(index, issues, output)
                    print("Polar Workbench watching saved Lua/Luau files", flush=True)
        except KeyboardInterrupt:
            print("Polar Workbench watcher stopped.")
        return 0

    index, issues, output = refresh(root)
    if args.command in {"scan", "check"}:
        print_summary(index, issues, output)
        return 1 if args.command == "check" and any(item["severity"] == "error" for item in issues) else 0

    if args.command == "list":
        print(f"Polar functions ({len(index['functions'])})")
        for function_id, function in sorted(index["functions"].items()):
            bind_count = len(function.get("uiBindings", []))
            feature_count = len(function.get("features", []))
            print(f"- {function_id} | {function.get('name')} | {function.get('kind')} | "
                  f"{function.get('source')} | UI {bind_count} | features {feature_count}")
        print(f"\nIndex: {output}")
        return 0

    if args.command == "show":
        if not args.function_id:
            parser.error("show requires a function ID")
        function = index["functions"].get(args.function_id)
        if not function:
            print(f"Function not found: {args.function_id}", file=sys.stderr)
            return 2
        print(json.dumps(function, indent=2, ensure_ascii=False))
        return 0
    if args.command == "impact":
        if not args.function_id and not args.path:
            parser.error("impact requires a function ID or --path")
        try:
            report = build_impact_report(root, index, args.function_id, args.path, args.depth, args.max_code_lines)
        except ValueError as exc:
            print(str(exc), file=sys.stderr)
            return 2
        print(json.dumps(report, indent=2, ensure_ascii=False))
        return 0
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
