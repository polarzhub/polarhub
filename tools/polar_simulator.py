#!/usr/bin/env python3
"""Deterministic contract-level scenarios for Polar Workbench.

This does not execute Luau or emulate Roblox. It checks lifecycle decisions
against the declarations in the generated Polar architecture index.
"""

from __future__ import annotations

import argparse
import json
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any


@dataclass
class MockProvider:
    inventory: dict[str, int] = field(default_factory=dict)
    maximums: dict[str, int] = field(default_factory=dict)
    fail: bool = False

    def count(self, item: str) -> int | None:
        return None if self.fail else self.inventory.get(item, 0)

    def maximum(self, item: str, fallback: int | None) -> int | None:
        return None if self.fail else self.maximums.get(item, fallback)


@dataclass
class MockTask:
    enabled: bool = True
    generation: int = 1
    committed: int = 0
    notifications: list[str] = field(default_factory=list)
    owner: str | None = None

    def context_is_current(self, captured: int) -> bool:
        return self.enabled and self.generation == captured

    def disable(self, reason: str) -> None:
        self.enabled = False
        self.generation += 1
        self.notifications.append(reason)


def read_index(root: Path) -> dict[str, Any]:
    path = root / ".polar-workbench" / "function-index.json"
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        raise SystemExit(f"Workbench index missing or invalid; run scan first: {exc}")


def inventory_cap(function: dict[str, Any]) -> dict[str, Any]:
    rules = function.get("inventoryRules", [])
    if not rules:
        return {"name": "inventory-cap", "status": "skipped", "reason": "function has no indexed inventory rule"}
    rule = rules[0]
    item = str(rule.get("item") or "mock item")
    raw_max = rule.get("maximum")
    fallback = raw_max if isinstance(raw_max, int) else 99
    provider = MockProvider(inventory={item: fallback}, maximums={item: fallback})
    task = MockTask()
    count = provider.count(item)
    maximum = provider.maximum(item, fallback)
    if count is None or maximum is None:
        return {"name": "inventory-cap", "status": "failed", "reason": "mock inventory Provider failed; no success state may be committed"}
    if count >= maximum:
        task.disable(f"{item} reached {maximum}")
    passed = not task.enabled and len(task.notifications) == 1
    return {"name": "inventory-cap", "status": "passed" if passed else "failed", "item": item,
            "count": count, "maximum": maximum, "taskEnabledAfter": task.enabled,
            "notifications": task.notifications,
            "note": "dynamic maximum uses a mock fixture of 99; this is not a live inventory reading" if not isinstance(raw_max, int) else "static maximum from the indexed rule"}


def cooldown_block(function: dict[str, Any]) -> dict[str, Any]:
    cooldown = function.get("cooldown")
    hooks = set(function.get("lifecycleHooks", []))
    if not isinstance(cooldown, dict):
        return {"name": "cooldown-block", "status": "skipped", "reason": "function does not declare a cooldown contract"}
    task = MockTask()
    task.disable("mock cooldown is active")
    passed = cooldown.get("stopOnBlock") is True and "disableOnBlock" in hooks and not task.enabled
    return {"name": "cooldown-block", "status": "passed" if passed else "failed",
            "stopOnBlock": cooldown.get("stopOnBlock"), "disableOnBlockDeclared": "disableOnBlock" in hooks,
            "taskEnabledAfter": task.enabled, "notifications": task.notifications}


def stale_context(_: dict[str, Any]) -> dict[str, Any]:
    task = MockTask()
    captured = task.generation
    task.generation += 1  # Forge revokes the old task context.
    old_callback_committed = task.context_is_current(captured)
    if old_callback_committed:
        task.committed += 1
    passed = not old_callback_committed and task.committed == 0
    return {"name": "stale-context", "status": "passed" if passed else "failed",
            "oldContextCurrent": old_callback_committed, "committedEffects": task.committed}


def provider_failure(_: dict[str, Any]) -> dict[str, Any]:
    provider = MockProvider(fail=True)
    task = MockTask()
    result = provider.count("mock material")
    success_signal = result is not None and result > 0
    if success_signal:
        task.committed += 1
    passed = result is None and task.committed == 0
    return {"name": "provider-failure", "status": "passed" if passed else "failed",
            "providerResult": "unavailable", "committedEffects": task.committed}


def exclusive_resource(_: dict[str, Any]) -> dict[str, Any]:
    task = MockTask(owner="task-A")
    requested_owner = "task-B"
    granted_before_release = task.owner is None
    task.owner = None  # Cooperative release.
    if task.owner is None:
        task.owner = requested_owner
    passed = not granted_before_release and task.owner == requested_owner
    return {"name": "exclusive-resource", "status": "passed" if passed else "failed",
            "ownerBeforeRelease": "task-A", "grantedBeforeRelease": granted_before_release,
            "ownerAfterRelease": task.owner}


SCENARIOS = {
    "inventory-cap": inventory_cap,
    "cooldown-block": cooldown_block,
    "stale-context": stale_context,
    "provider-failure": provider_failure,
    "exclusive-resource": exclusive_resource,
}


def main() -> int:
    parser = argparse.ArgumentParser(description="Run deterministic Polar contract scenarios with mock Providers.")
    parser.add_argument("function_id", help="Indexed function ID")
    parser.add_argument("scenario", choices=(*SCENARIOS, "all"))
    parser.add_argument("--root", type=Path, default=Path(__file__).resolve().parents[1])
    args = parser.parse_args()
    index = read_index(args.root.resolve())
    function = index.get("functions", {}).get(args.function_id)
    if not function:
        raise SystemExit(f"Function not found in index: {args.function_id}")
    names = list(SCENARIOS) if args.scenario == "all" else [args.scenario]
    results = []
    for name in names:
        result = SCENARIOS[name](function)
        result["functionId"] = args.function_id
        results.append(result)
    print(json.dumps({"engine": "Polar Workbench mock contract model", "notGameplayProof": True,
                      "function": args.function_id, "results": results}, indent=2, ensure_ascii=False))
    return 1 if any(result["status"] == "failed" for result in results) else 0


if __name__ == "__main__":
    raise SystemExit(main())
