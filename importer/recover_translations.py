"""Ricostruisce la cache delle traduzioni da un sito gia' pubblicato (testo inglese + italiano nelle schede).

Serve quando la cache di GitHub Actions viene cancellata: le traduzioni non vanno rifatte da capo.
Uso: python importer/recover_translations.py <cartella del sito pubblicato>
"""

from __future__ import annotations

import json
import sys
from pathlib import Path

from common import JsonCache, digest


def load(path: Path):
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return None


def main() -> None:
    site = Path(sys.argv[1])
    tr = JsonCache("translations")
    before = len(tr.data)
    added = 0

    def put(key: str, bio: str, powers=None) -> None:
        nonlocal added
        if not bio and not powers:
            return
        if key in tr.data:
            return
        tr.data[key] = {"bio": bio, "powers": powers or [], "v": 1, "machine": True, "recuperata": True}
        added += 1

    for f in (site / "characters").glob("*/*.json"):
        d = load(f) or {}
        for v in (d.get("versions") or {}).values():
            if v.get("bio_it") or v.get("powers_it"):
                put(digest(v.get("bio_en", ""), v.get("powers_en", "")), v.get("bio_it", ""), v.get("powers_it"))
    for f in (site / "wiki").glob("*/*/*.json"):
        d = load(f) or {}
        if isinstance(d, dict) and (d.get("text_it") or d.get("powers_it")):
            put(digest(d.get("text_en", ""), d.get("powers_en", "")), d.get("text_it", ""), d.get("powers_it"))
    for f in (site / "albi" / "numeri").glob("*/*.json"):
        d = load(f) or {}
        if d.get("synopsis_it") and d.get("synopsis_en"):
            put(digest(d["synopsis_en"], ""), d["synopsis_it"])
    for f in (site / "approfondimenti").glob("*/*/*.json"):
        d = load(f) or {}
        for c in d.get("chapters", []):
            t = c.get("t") or {}
            if t.get("en") and t.get("it"):
                put(digest(t["en"], "titolo"), t["it"])
            for p in c.get("p", []):
                if p.get("en") and p.get("it"):
                    put(digest(p["en"], ""), p["it"])
    tr.save()
    print(f"Traduzioni recuperate: {added} (prima {before}, ora {len(tr.data)})")


if __name__ == "__main__":
    main()
