"""Evidence-linked context packs and known-failure lookup for MCP clients."""

from __future__ import annotations

import json
import re
from pathlib import Path
from typing import Any


def load_failures(root: Path) -> list[dict[str, Any]]:
    path = root / "docs" / "POLAR_WORKBENCH_FAILURE_CATALOG.json"
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        return []
    return data.get("failures", []) if isinstance(data, dict) else []


def filtered_failures(root: Path, function_id: str | None = None, status: str | None = None) -> list[dict[str, Any]]:
    rows = load_failures(root)
    return [row for row in rows
            if (not function_id or function_id in row.get("functionIds", []))
            and (not status or status == row.get("status"))]


def _read_report(root: Path, relative: str) -> dict[str, Any]:
    try:
        value = json.loads((root / relative).read_text(encoding="utf-8"))
        return value if isinstance(value, dict) else {}
    except (OSError, json.JSONDecodeError):
        return {}


def _terms(function: dict[str, Any]) -> list[str]:
    terms = {str(function.get("id", "")).strip(), str(function.get("name", "")).strip(),
             str(function.get("kind", "")).strip()}
    for field in ("providers", "resources"):
        raw = function.get(field)
        if isinstance(raw, dict):
            terms.update(str(key) for key in raw)
            for value in raw.values():
                if isinstance(value, list):
                    terms.update(str(item) for item in value)
                elif isinstance(value, str):
                    terms.add(value)
        elif isinstance(raw, list):
            terms.update(str(item) for item in raw)
    for rule in function.get("inventoryRules", []):
        if rule.get("item"):
            terms.add(str(rule["item"]))
    expanded = set()
    for term in terms:
        term = term.strip()
        if len(term) >= 4:
            expanded.add(term)
        expanded.update(word for word in re.findall(r"[A-Za-z][A-Za-z0-9_]{4,}", term))
    return sorted(expanded, key=lambda item: (-len(item), item.lower()))


def _doc_excerpt(root: Path, doc: dict[str, Any], terms: list[str], budget: int) -> dict[str, Any] | None:
    path = root / str(doc.get("path", ""))
    try:
        lines = path.read_text(encoding="utf-8-sig").splitlines()
    except (OSError, UnicodeDecodeError):
        return None
    lower_terms = [(term, term.lower()) for term in terms]
    hits: list[tuple[int, int]] = []
    for i, line in enumerate(lines):
        low = line.lower()
        matched = [term for term, lowered in lower_terms if lowered in low]
        if matched:
            score = sum(3 if term in doc.get("functionIds", []) else 1 for term in matched)
            hits.append((score, i))
    if not hits:
        return None
    hits.sort(reverse=True)
    selected: set[int] = set()
    matched_terms: set[str] = set()
    for _, line_no in hits[:8]:
        start, end = max(0, line_no - 2), min(len(lines), line_no + 4)
        candidate = "\n".join(f"{i + 1}: {lines[i]}" for i in range(start, end))
        if len(candidate) > budget and selected:
            continue
        selected.update(range(start, end))
        matched_terms.update(term for term, lowered in lower_terms if lowered in lines[line_no].lower())
    if not selected:
        return None
    ordered = sorted(selected)
    chunks: list[str] = []
    chunk_start = previous = ordered[0]
    for line_no in ordered[1:] + [None]:
        if line_no is not None and line_no <= previous + 1:
            previous = line_no
            continue
        chunks.append("\n".join(f"{i + 1}: {lines[i]}" for i in range(chunk_start, previous + 1)))
        if line_no is not None:
            chunk_start = previous = line_no
    excerpt = "\n…\n".join(chunks)
    if len(excerpt) > budget:
        excerpt = excerpt[:budget] + "\n[excerpt truncated]"
    first_line = ordered[0] + 1
    return {"path": doc.get("path"), "title": doc.get("title"), "sha256": doc.get("sha256"), "matchedTerms": sorted(matched_terms),
            "lineStart": first_line, "excerpt": excerpt}


def context_bundle(root: Path, index: dict[str, Any], function_id: str) -> dict[str, Any]:
    function = index.get("functions", {}).get(function_id)
    if not function:
        raise ValueError(f"Function not found: {function_id}")
    providers = index.get("providers", {})
    declared = function.get("providers") if isinstance(function.get("providers"), dict) else {}
    canonical_ids = {index.get("providerAliases", {}).get(name, name) for name in declared}
    provider_details = {provider_id: providers.get(provider_id, {"missing": True}) for provider_id in sorted(canonical_ids)}
    consumers = []
    for other_id, other in index.get("functions", {}).items():
        if other_id == function_id:
            continue
        other_declarations = other.get("providers") if isinstance(other.get("providers"), dict) else {}
        shared = sorted(canonical_ids & {index.get("providerAliases", {}).get(name, name) for name in other_declarations})
        depends_on = function_id in other.get("dependsOn", []) or other_id in function.get("dependsOn", [])
        if shared or depends_on:
            consumers.append({"functionId": other_id, "name": other.get("name"), "source": other.get("source"),
                              "sharedProviders": shared, "dependencyLinked": bool(depends_on)})

    terms = _terms(function)
    doc_rows = []
    for doc in index.get("documents", []):
        score = (20 if function_id in doc.get("functionIds", []) else 0)
        if doc.get("path") in {"docs/POLAR_FUNCTION_CONTRACTS.md", "docs/ARQUITECTURA_POLAR_LIVE_GRAPH.md"}:
            score += 5 if function.get("explicitContract") else 2
        score += len(set(doc.get("providerIds", [])) & canonical_ids) * 4
        if score:
            excerpt = _doc_excerpt(root, doc, terms, 5200)
            if excerpt:
                excerpt["rank"] = score
                doc_rows.append(excerpt)
    doc_rows.sort(key=lambda row: (-row["rank"], row["path"]))
    doc_rows = doc_rows[:6]
    total = 0
    compact_docs = []
    for row in doc_rows:
        available = max(0, 21000 - total)
        if not available:
            break
        row["excerpt"] = row["excerpt"][:available]
        total += len(row["excerpt"])
        compact_docs.append(row)

    failures = filtered_failures(root, function_id)
    manifest = _read_report(root, "docs/real-evidence/blox-fruits-prehistoric.json")
    evidence_report = _read_report(root, ".polar-workbench/real-evidence-report.json")
    evidence_claims = [claim for claim in manifest.get("claims", []) if function_id in claim.get("functionIds", [])]
    affected_issues = [issue for issue in index.get("issues", [])
                       if issue.get("functionId") == function_id or any(issue.get("functionId") == row["functionId"] for row in consumers)]
    pointers = [function.get("source")]
    pointers.extend(source for provider in provider_details.values() for source in provider.get("sources", []))
    pointers.extend(row.get("source") for row in consumers)
    pointers.extend(issue.get("source") for issue in affected_issues)
    pointers = sorted({pointer for pointer in pointers if pointer})

    uncertainty = []
    resources = function.get("resources")
    if isinstance(resources, dict) and resources.get("dynamic"):
        uncertainty.append(f"Forge resources are dynamic: {resources['dynamic']}")
    if any(details.get("dynamicDiscovery") for details in provider_details.values() if isinstance(details, dict)):
        uncertainty.append("At least one Provider discovers methods dynamically; the static method list may be incomplete.")
    if index.get("analysisEngine") != "tree-sitter-luau":
        uncertainty.append("Luau grammar parser is unavailable; this scan used the lexical fallback.")
    if index.get("parseNotes"):
        uncertainty.append("One or more source files have parser/read notes; inspect parseNotes and source pointers.")
    if evidence_report.get("state", "unknown") in {"unknown", "stale", "different-place"}:
        uncertainty.append(f"Real evidence freshness is {evidence_report.get('state', 'unknown')}.")
    uncertainty.append("No live Forge/Real runtime bridge is connected; this packet describes source and stored evidence only.")

    return {
        "bundleSchemaVersion": 1,
        "function": function,
        "providers": provider_details,
        "relatedFunctions": sorted(consumers, key=lambda row: row["functionId"]),
        "documents": compact_docs,
        "staticFindings": affected_issues,
        "knownFailures": failures,
        "realEvidence": {"freshness": evidence_report.get("state", "unknown"), "reason": evidence_report.get("reason"),
                         "claims": evidence_claims},
        "sourcePointers": pointers,
        "uncertainty": uncertainty,
        "indexMetadata": {"generatedAt": index.get("generatedAt"), "analysisEngine": index.get("analysisEngine"),
                          "documentCount": len(index.get("documents", []))},
    }
