#!/usr/bin/env python3
"""Compare recorded Real game evidence with an optional current game snapshot."""

from __future__ import annotations

import argparse
import json
from datetime import datetime, timezone
from pathlib import Path
from typing import Any


def read_json(path: Path) -> dict[str, Any]:
    try:
        value = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        raise SystemExit(f"Could not read JSON at {path}: {exc}")
    if not isinstance(value, dict):
        raise SystemExit(f"Expected a JSON object at {path}")
    return value


def main() -> int:
    root = Path(__file__).resolve().parents[1]
    parser = argparse.ArgumentParser(description="Track the game-version freshness of recorded Real evidence.")
    parser.add_argument("command", choices=("check", "import-current"))
    parser.add_argument("snapshot", nargs="?", help="JSON with placeId, placeVersion and optional observedAt")
    parser.add_argument("--root", type=Path, default=root)
    args = parser.parse_args()
    project = args.root.resolve()
    manifest_path = project / "docs" / "real-evidence" / "blox-fruits-prehistoric.json"
    manifest = read_json(manifest_path)
    local_snapshot = project / ".polar-workbench" / "current-game.json"

    if args.command == "import-current":
        if not args.snapshot:
            parser.error("import-current requires a snapshot JSON path")
        snapshot = read_json(Path(args.snapshot).resolve())
        for key in ("placeId", "placeVersion"):
            if key not in snapshot:
                raise SystemExit(f"Current game snapshot is missing {key}")
        snapshot.setdefault("observedAt", datetime.now(timezone.utc).isoformat())
        local_snapshot.parent.mkdir(parents=True, exist_ok=True)
        local_snapshot.write_text(json.dumps(snapshot, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
        print(f"Saved current game snapshot to {local_snapshot}")
        return 0

    current = read_json(local_snapshot) if local_snapshot.exists() else None
    recorded_place = manifest.get("placeId")
    recorded_version = manifest.get("placeVersion")
    if current is None:
        state = "unknown"
        reason = "No current Real game snapshot has been imported; recorded evidence is historical."
    elif current.get("placeId") != recorded_place:
        state = "different-place"
        reason = f"Current place {current.get('placeId')} differs from evidence place {recorded_place}."
    elif current.get("placeVersion") != recorded_version:
        state = "stale"
        reason = f"Current version {current.get('placeVersion')} differs from evidence version {recorded_version}."
    else:
        state = "same-version"
        reason = f"Current snapshot matches place version {recorded_version}; live behavior still requires rechecking."

    report = {"state": state, "reason": reason, "recorded": {"placeId": recorded_place, "placeVersion": recorded_version},
              "current": current, "claims": manifest.get("claims", [])}
    output = project / ".polar-workbench" / "real-evidence-report.json"
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(report, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"Real evidence: {state}")
    print(reason)
    print(f"Recorded claims: {len(report['claims'])}")
    print(f"Report: {output}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
