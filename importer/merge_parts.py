#!/usr/bin/env python3
"""Unisce nella cache le traduzioni Argos fatte in parallelo (file part-*.json)."""

from __future__ import annotations

import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from common import JsonCache  # noqa: E402


def main() -> None:
    folder = Path(sys.argv[1] if len(sys.argv) > 1 else "parts")
    tr = JsonCache("translations")
    added = 0
    for path in sorted(folder.rglob("*.json")):
        for key, entry in json.loads(path.read_text(encoding="utf-8")).items():
            old = tr.data.get(key)
            if old and (old.get("manual") or not old.get("machine")):
                continue  # c'e' gia' una traduzione migliore
            tr.data[key] = entry
            added += 1
    tr.save()
    print(f"Traduzioni Argos unite: {added}; in cache: {len(tr.data)}")


if __name__ == "__main__":
    main()
