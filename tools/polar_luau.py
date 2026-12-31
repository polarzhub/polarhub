"""Syntax-aware Luau registration reader used by Polar Function Workbench."""

from __future__ import annotations

import ast
import bisect
import sys
from pathlib import Path
from typing import Any, Iterable


REGISTRATION_METHODS = {
    "Register", "RegisterFunction", "RegisterProvider", "RegisterModule",
    "RegisterFeature", "AddInventoryRule", "BindUI",
}


def _parser(root: Path):
    dependency_dir = root / ".polar-workbench" / "pydeps"
    if dependency_dir.is_dir() and str(dependency_dir) not in sys.path:
        sys.path.insert(0, str(dependency_dir))
    from tree_sitter import Language, Parser
    import tree_sitter_luau

    return Parser(Language(tree_sitter_luau.language()))


def _text(node: Any, source: bytes) -> str:
    return source[node.start_byte:node.end_byte].decode("utf-8", "replace")


def _string_value(node: Any, source: bytes) -> str:
    raw = _text(node, source)
    if raw.startswith("["):
        first = raw.find("[")
        close = raw.rfind("]")
        return raw[first + 1:close].lstrip("=").strip("[]\n") if close > first else raw
    try:
        return ast.literal_eval(raw)
    except (SyntaxError, ValueError):
        return raw[1:-1] if len(raw) >= 2 else raw


def _static_value(node: Any, source: bytes, constants: dict[str, Any]) -> Any:
    if node is None:
        return None
    kind = node.type
    if kind == "string":
        return _string_value(node, source)
    if kind == "number":
        raw = _text(node, source).replace("_", "")
        try:
            return float(raw) if any(mark in raw.lower() for mark in (".", "e")) else int(raw, 0)
        except ValueError:
            return raw
    if kind == "true":
        return True
    if kind == "false":
        return False
    if kind == "nil":
        return None
    if kind == "identifier":
        name = _text(node, source)
        return constants.get(name, {"dynamic": name})
    if kind == "parenthesized_expression":
        children = node.named_children
        return _static_value(children[0], source, constants) if len(children) == 1 else {"dynamic": _text(node, source)}
    if kind == "table_constructor":
        result: dict[str, Any] = {}
        array_index = 1
        has_named = False
        for field in node.named_children:
            if field.type != "field":
                continue
            key_node = field.child_by_field_name("name")
            value_node = field.child_by_field_name("value")
            value = _static_value(value_node, source, constants)
            if key_node is None:
                result[str(array_index)] = value
                array_index += 1
            else:
                has_named = True
                key_value = _static_value(key_node, source, constants)
                key = str(key_value) if isinstance(key_value, (str, int, float)) else _text(key_node, source)
                result[key] = value
        if not result:
            return []
        if not has_named and set(result) == {str(i) for i in range(1, len(result) + 1)}:
            return [result[str(i)] for i in range(1, len(result) + 1)]
        return result
    return {"dynamic": _text(node, source)[:180]}


def _walk(root: Any) -> Iterable[Any]:
    stack = [root]
    while stack:
        node = stack.pop()
        yield node
        stack.extend(reversed(node.children))


def _local_bindings(root: Any, source: bytes) -> list[tuple[int, str, Any]]:
    bindings: list[tuple[int, str, Any]] = []
    known: dict[str, Any] = {}
    declarations = sorted((n for n in _walk(root) if n.type == "variable_declaration"), key=lambda n: n.start_byte)
    for declaration in declarations:
        for assignment in declaration.named_children:
            if assignment.type != "assignment_statement":
                continue
            name_node = assignment.child_by_field_name("name")
            value_node = assignment.child_by_field_name("value")
            if name_node is None or name_node.type != "identifier" or value_node is None:
                continue
            name = _text(name_node, source)
            value = _static_value(value_node, source, known)
            bindings.append((assignment.end_byte, name, value))
            if not (isinstance(value, dict) and "dynamic" in value):
                known[name] = value
    return bindings


def _receiver_and_method(name_node: Any, source: bytes) -> tuple[str, str] | None:
    if name_node is None or name_node.type not in {"method_index_expression", "dot_index_expression"}:
        return None
    method_node = name_node.child_by_field_name("method") or name_node.child_by_field_name("field")
    table_node = name_node.child_by_field_name("table")
    if method_node is None or table_node is None:
        return None
    return _text(table_node, source), _text(method_node, source)


def _is_target_method(method: str, receiver: str) -> bool:
    lower = receiver.lower()
    if method not in REGISTRATION_METHODS:
        return False
    if method == "Register":
        return "forge" in lower
    if method in {"RegisterFeature", "AddInventoryRule", "RegisterFunction"}:
        return "forge" in lower or "contract" in lower
    if method == "RegisterProvider":
        return "contract" in lower
    if method == "RegisterModule":
        return "forge" in lower
    return method == "BindUI" and ("forge" in lower or "contract" in lower)


def _assigned_function_path(node: Any, source: bytes) -> str | None:
    """Resolve a function expression assigned directly or into a named table."""
    field_path: list[str] = []
    current = node.parent
    while current is not None:
        if current.type == "field":
            field = current.child_by_field_name("name")
            if field is not None:
                field_path.append(_text(field, source).strip("[]\"'"))
        elif current.type == "assignment_statement":
            value = current.child_by_field_name("value")
            name = current.child_by_field_name("name")
            if value is not None and name is not None and value.start_byte <= node.start_byte <= value.end_byte:
                base = _text(name, source)
                return ".".join([base, *reversed(field_path)]) if field_path else base
            return None
        elif current.type in {"function_declaration", "function_definition", "block", "arguments", "function_call", "return_statement"}:
            return None
        current = current.parent
    return None


def _function_map(root: Any, source: bytes) -> dict[str, Any]:
    functions: dict[str, Any] = {}
    for node in _walk(root):
        if node.type == "function_declaration":
            name_node = node.child_by_field_name("name")
            if name_node is not None:
                name = _text(name_node, source)
                functions[name] = node
                functions[name.replace(":", ".")] = node
                if name_node.type == "identifier":
                    functions[name] = node
        elif node.type == "function_definition":
            name = _assigned_function_path(node, source)
            if name:
                functions[name] = node
                functions[name.replace(":", ".")] = node
                functions[name.split(".")[-1]] = node
    return functions


def _code_index(root_node: Any, source: bytes, relative: str, constants: dict[str, Any]) -> dict[str, Any]:
    """Build a source-level Luau symbol/call/load index from the complete AST.

    This index is deliberately separate from Polar registrations: ordinary
    helpers, Provider implementations, anonymous callbacks, imports and dynamic
    calls are all represented, including unresolved edges.
    """
    function_nodes = [node for node in _walk(root_node)
                      if node.type in {"function_declaration", "function_definition"}]
    # Tree-sitter Node wrappers are not guaranteed to retain Python object
    # identity across separate traversals. Byte ranges are stable for a parse
    # and let call sites reliably link to their enclosing function symbol.
    node_symbols: dict[tuple[int, int], dict[str, Any]] = {}
    symbols: list[dict[str, Any]] = []
    for node in function_nodes:
        name_node = node.child_by_field_name("name") if node.type == "function_declaration" else None
        assigned_name = _assigned_function_path(node, source) if name_node is None and node.type == "function_definition" else None
        name = _text(name_node, source) if name_node is not None else assigned_name
        name = name or f"<anonymous@{node.start_point.row + 1}>"
        symbol = {
            "id": f"{relative}::{name}@{node.start_point.row + 1}",
            "name": name,
            "line": node.start_point.row + 1,
            "endLine": node.end_point.row + 1,
            "kind": "function-declaration" if node.type == "function_declaration" else ("assigned-function" if assigned_name else "anonymous-function"),
            "source": f"{relative}:{node.start_point.row + 1}",
            "endSource": f"{relative}:{node.end_point.row + 1}",
        }
        node_symbols[(node.start_byte, node.end_byte)] = symbol
        symbols.append(symbol)

    call_sites: list[dict[str, Any]] = []
    module_loads: list[dict[str, Any]] = []
    dynamic_references: list[dict[str, Any]] = []
    ui_controls: list[dict[str, Any]] = []
    ui_bindings: list[dict[str, Any]] = []
    for node in _walk(root_node):
        if node.type != "function_call":
            continue
        name_node = node.child_by_field_name("name")
        arguments = node.child_by_field_name("arguments")
        if name_node is None:
            continue
        args = list(arguments.named_children) if arguments is not None else []
        values = [_static_value(arg, source, constants) for arg in args]
        target = _receiver_and_method(name_node, source)
        if target:
            receiver, method = target
            static_name = f"{receiver}:{method}" if name_node.type == "method_index_expression" else f"{receiver}.{method}"
            dynamic = False
            call_kind = "method" if name_node.type == "method_index_expression" else "member"
        elif name_node.type == "identifier":
            receiver = None
            method = _text(name_node, source)
            static_name = method
            dynamic = False
            call_kind = "global"
        else:
            receiver = None
            method = None
            static_name = None
            dynamic = True
            call_kind = "dynamic"

        caller_node = node.parent
        while caller_node is not None and caller_node.type not in {"function_declaration", "function_definition"}:
            caller_node = caller_node.parent
        caller = node_symbols.get((caller_node.start_byte, caller_node.end_byte)) if caller_node is not None else None
        row = {
            "name": static_name,
            "receiver": receiver,
            "method": method,
            "kind": call_kind,
            "dynamic": dynamic,
            "line": node.start_point.row + 1,
            "source": f"{relative}:{node.start_point.row + 1}",
            "callerSymbol": caller["id"] if caller else None,
            "args": values,
            "expression": _text(node, source)[:320],
        }
        call_sites.append(row)

        if method in {"AddToggle", "AddButton", "AddDropdown", "AddSlider", "AddInput", "AddParagraph", "AddSection"} and args:
            spec_node = args[0]
            spec_fields = _table_fields(spec_node, source) if spec_node.type == "table_constructor" else {}
            raw_control_name = spec_fields.get("Name") or spec_fields.get("Title")
            control_name = _static_value(raw_control_name, source, constants) if raw_control_name is not None else None
            assigned_variable = None
            current = node.parent
            while current is not None and current.type not in {"assignment_statement", "variable_declaration", "block"}:
                current = current.parent
            if current is not None and current.type == "assignment_statement":
                rhs = current.child_by_field_name("value")
                lhs = current.child_by_field_name("name")
                if rhs is not None and rhs.start_byte <= node.start_byte <= rhs.end_byte and lhs is not None:
                    assigned_variable = _text(lhs, source)
            callback_node = spec_fields.get("Callback")
            written_keys: list[str] = []
            if callback_node is not None:
                for child in _walk(callback_node):
                    if child.type != "assignment_statement":
                        continue
                    lhs = child.child_by_field_name("name")
                    if lhs is not None:
                        key = _text(lhs, source)
                        if key not in written_keys:
                            written_keys.append(key)
            ui_controls.append({
                "kind": method.removeprefix("Add").lower(),
                "name": control_name if isinstance(control_name, str) else None,
                "variable": assigned_variable,
                "writes": written_keys,
                "line": node.start_point.row + 1,
                "endLine": node.end_point.row + 1,
                "source": f"{relative}:{node.start_point.row + 1}",
                "resolution": "ast-table" if spec_node.type == "table_constructor" else "dynamic-spec",
            })
        if method == "BindUI" and len(args) >= 2:
            spec_node = args[1]
            spec_fields = _table_fields(spec_node, source) if spec_node.type == "table_constructor" else {}
            ui_bindings.append({
                "controlExpression": _text(args[0], source),
                "functionId": _static_value(spec_fields["functionId"], source, constants) if "functionId" in spec_fields else None,
                "controlId": _static_value(spec_fields["controlId"], source, constants) if "controlId" in spec_fields else None,
                "mode": _static_value(spec_fields["mode"], source, constants) if "mode" in spec_fields else None,
                "line": node.start_point.row + 1,
                "source": f"{relative}:{node.start_point.row + 1}",
            })

        if method == "Use" and receiver and receiver.split(".")[-1] in {"ctx", "context"}:
            provider = values[0] if values else None
            capability = values[1] if len(values) > 1 else None
            if not isinstance(provider, str) or not isinstance(capability, str):
                dynamic_references.append({**row, "reason": "dynamic-provider-capability", "provider": provider, "capability": capability})

        is_require = static_name == "require"
        is_script_loader = method == "PolarLoadScript"
        is_dynamic_loader = method in {"loadstring", "loadfile", "dofile"}
        if is_require or is_script_loader or is_dynamic_loader:
            expression = _text(args[0], source) if args else ""
            value = values[0] if values else None
            direct_target = value if isinstance(value, str) else None
            if direct_target is None and is_dynamic_loader:
                import re
                path_match = re.search(r"['\"]([^'\"]+\.(?:lua|luau))(?:\?[^'\"]*)?['\"]", expression, re.IGNORECASE)
                direct_target = path_match.group(1) if path_match else None
            module_loads.append({
                "kind": "require" if is_require else ("polar-load-script" if is_script_loader else "dynamic-loader"),
                "target": direct_target,
                "targetExpression": expression,
                "line": node.start_point.row + 1,
                "source": f"{relative}:{node.start_point.row + 1}",
                "callerSymbol": caller["id"] if caller else None,
                "resolution": "literal-path" if direct_target else "dynamic-expression",
            })
        elif dynamic:
            dynamic_references.append({**row, "reason": "dynamic-call-target"})

    return {
        "source": relative,
        "symbols": symbols,
        "callSites": call_sites,
        "moduleLoads": module_loads,
        "dynamicReferences": dynamic_references,
        "uiControls": ui_controls,
        "uiBindings": ui_bindings,
        "syntaxErrors": [],
    }


def _table_fields(node: Any, source: bytes) -> dict[str, Any]:
    fields: dict[str, Any] = {}
    if node is None or node.type != "table_constructor":
        return fields
    for field in node.named_children:
        if field.type != "field":
            continue
        name = field.child_by_field_name("name")
        value = field.child_by_field_name("value")
        if name is not None:
            fields[_text(name, source)] = value
    return fields


def _callback_analysis(spec_node: Any, source: bytes, constants: dict[str, Any], local_functions: dict[str, Any]) -> dict[str, Any]:
    if spec_node is None or spec_node.type != "table_constructor":
        return {"callbackHooks": [], "providerUses": [], "directCalls": [], "asyncCalls": [], "contextGuards": [], "callEdges": [], "analysisComplete": False}
    fields = _table_fields(spec_node, source)
    for parent in ("lifecycle", "availability", "forge"):
        nested = fields.get(parent)
        if nested is not None and nested.type == "table_constructor":
            nested_fields = _table_fields(nested, source)
            for key, value in nested_fields.items():
                fields.setdefault(f"{parent}.{key}", value)
                fields.setdefault(key, value)
    hook_names = {"run", "step", "stop", "onYield", "onResume", "onSuspend", "onBlock", "onUnblock",
                  "enabled", "isEnabled", "when", "resources", "needs", "onEnable", "onDisable"}
    callbacks = [(name, value) for name, value in fields.items() if name.split(".")[-1] in hook_names]
    provider_uses: list[dict[str, Any]] = []
    direct_calls: list[dict[str, Any]] = []
    async_calls: list[dict[str, Any]] = []
    context_guards: list[dict[str, Any]] = []
    call_edges: list[dict[str, Any]] = []
    unresolved_callbacks: list[dict[str, Any]] = []
    analysis_complete = True

    for hook, callback in callbacks:
        callback_nodes: list[tuple[Any, int]] = []
        if callback.type == "function_definition":
            callback_nodes.append((callback, 0))
        elif callback.type == "identifier":
            target = local_functions.get(_text(callback, source))
            if target is not None:
                callback_nodes.append((target, 0))
            else:
                unresolved_callbacks.append({"hook": hook, "expression": _text(callback, source),
                                             "line": callback.start_point.row + 1,
                                             "reason": "callback-reference-not-resolved"})
        elif callback.type not in {"nil", "false"}:
            unresolved_callbacks.append({"hook": hook, "expression": _text(callback, source)[:180],
                                         "line": callback.start_point.row + 1,
                                         "reason": "dynamic-callback-expression"})
        seen_functions: set[int] = set()
        while callback_nodes:
            if len(seen_functions) >= 256:
                analysis_complete = False
                break
            function_node, depth = callback_nodes.pop()
            if function_node.start_byte in seen_functions:
                continue
            seen_functions.add(function_node.start_byte)
            body = function_node.child_by_field_name("body")
            if body is None and function_node.type == "function_definition":
                body = next((child for child in function_node.named_children if child.type == "block"), None)
            if body is None:
                continue
            node_stack = [body]
            visited_nodes = 0
            while node_stack and visited_nodes < 20000:
                call = node_stack.pop()
                visited_nodes += 1
                if call.type != "function_call":
                    node_stack.extend(reversed(call.children))
                    continue
                name_node = call.child_by_field_name("name")
                arguments = call.child_by_field_name("arguments")
                if name_node is None:
                    node_stack.extend(reversed(call.children))
                    continue
                call_target = _receiver_and_method(name_node, source)
                arg_nodes = list(arguments.named_children) if arguments is not None else []
                values = [_static_value(arg, source, constants) for arg in arg_nodes]
                if call_target:
                    receiver, method = call_target
                    static_name = f"{receiver}:{method}" if name_node.type == "method_index_expression" else f"{receiver}.{method}"
                    row = {"hook": hook, "receiver": receiver, "method": method, "args": values,
                           "name": static_name, "line": call.start_point.row + 1,
                           "source": call.start_point.row + 1,
                           "expression": _text(call, source)[:320], "resolvedLocalHelper": False}
                    if method == "Use" and receiver.split(".")[-1] in {"ctx", "context"} and len(values) >= 2:
                        provider_uses.append({**row, "provider": values[0], "capability": values[1]})
                    elif method == "IsCurrent" and receiver.split(".")[-1] in {"ctx", "context"}:
                        context_guards.append(row)
                    elif method in {"MoveTo", "Wait", "Spawn", "Connect", "BindToRenderStep"} and receiver.split(".")[-1] in {"ctx", "context"}:
                        direct_calls.append(row)
                    elif any(mark in receiver.lower() for mark in ("polar.combat", "polar.teleport", "polar.travel", "polar.mastery")):
                        direct_calls.append(row)
                    elif receiver.split(".")[-1] == "task" and method in {"spawn", "defer", "delay"}:
                        async_calls.append(row)
                    call_edges.append(row)
                elif name_node.type == "identifier":
                    function_name = _text(name_node, source)
                    target_function = local_functions.get(function_name)
                    row = {"hook": hook, "receiver": None, "method": function_name, "name": function_name,
                           "args": values, "line": call.start_point.row + 1, "source": call.start_point.row + 1,
                           "expression": _text(call, source)[:320], "resolvedLocalHelper": target_function is not None}
                    call_edges.append(row)
                    if target_function is not None and depth < 32:
                        callback_nodes.append((target_function, depth + 1))
                    elif target_function is not None:
                        analysis_complete = False
                else:
                    call_edges.append({"hook": hook, "receiver": None, "method": None, "name": None,
                                       "args": values, "line": call.start_point.row + 1, "source": call.start_point.row + 1,
                                       "expression": _text(call, source)[:320], "dynamic": True,
                                       "resolvedLocalHelper": False})
                node_stack.extend(reversed(call.children))
            if node_stack:
                analysis_complete = False

    deduped_edges: list[dict[str, Any]] = []
    seen_edges: set[tuple[Any, ...]] = set()
    for row in call_edges:
        signature = (row.get("hook"), row.get("name"), row.get("line"), row.get("expression"))
        if signature not in seen_edges:
            seen_edges.add(signature)
            deduped_edges.append(row)

    return {
        "callbackHooks": [name for name, _ in callbacks],
        "providerUses": provider_uses,
        "directCalls": direct_calls,
        "asyncCalls": async_calls,
        "contextGuards": context_guards,
        "callEdges": deduped_edges,
        "unresolvedCallbacks": unresolved_callbacks,
        "analysisComplete": analysis_complete,
    }


def _call_record(node: Any, source: bytes, bindings: list[tuple[int, str, Any]], token_starts: list[int], local_functions: dict[str, Any]) -> dict[str, Any] | None:
    if node.type != "function_call":
        return None
    name_node = node.child_by_field_name("name")
    arguments = node.child_by_field_name("arguments")
    if name_node is None or arguments is None:
        return None
    argument_nodes = list(arguments.named_children)
    wrapped = name_node.type == "identifier" and _text(name_node, source) == "pcall"
    if wrapped:
        if not argument_nodes:
            return None
        target = _receiver_and_method(argument_nodes[0], source)
        if target is None:
            return None
        receiver, method = target
        argument_nodes = argument_nodes[2:]
    else:
        target = _receiver_and_method(name_node, source)
        if target is None:
            return None
        receiver, method = target
    if not _is_target_method(method, receiver):
        return None

    constants: dict[str, Any] = {}
    for end_byte, name, value in bindings:
        if end_byte <= node.start_byte:
            constants[name] = value
    args = [_static_value(arg, source, constants) for arg in argument_nodes]
    expressions = [_text(arg, source) for arg in argument_nodes]
    start = node.start_byte
    callback_data: dict[str, Any] = {}
    if method in {"Register", "RegisterFunction"} and argument_nodes:
        callback_data = _callback_analysis(argument_nodes[0], source, constants, local_functions)
    return {
        "method": method,
        "receiver": receiver,
        "line": node.start_point.row + 1,
        "endLine": node.end_point.row + 1,
        "args": args,
        "argExpressions": expressions,
        "tokenIndex": max(0, bisect.bisect_left(token_starts, start)),
        **callback_data,
    }


def parse_source(root: Path, source: str, tokens: list[Any], relative: str = "") -> dict[str, Any]:
    """Parse saved source with tree-sitter-luau and return registration calls."""
    parser = _parser(root)
    encoded = source.encode("utf-8")
    tree = parser.parse(encoded)
    root_node = tree.root_node
    bindings = _local_bindings(root_node, encoded)
    local_functions = _function_map(root_node, encoded)
    token_starts = [token.start for token in tokens]
    calls = [record for node in _walk(root_node)
             if (record := _call_record(node, encoded, bindings, token_starts, local_functions)) is not None]
    constants: dict[str, Any] = {}
    for end_byte, name, value in bindings:
        if not (isinstance(value, dict) and "dynamic" in value):
            constants[name] = value
    code_index = _code_index(root_node, encoded, relative, constants)
    errors: list[dict[str, Any]] = []
    if root_node.has_error:
        for node in _walk(root_node):
            if node.type == "ERROR" or node.is_missing:
                errors.append({"line": node.start_point.row + 1, "kind": node.type})
    code_index["syntaxErrors"] = errors
    return {"calls": calls, "syntaxErrors": errors, "engine": "tree-sitter-luau", "codeIndex": code_index}
