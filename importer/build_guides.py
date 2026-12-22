"""Guide illustrate: luoghi ed eventi divisi in zone (Battleworld, Nove Regni, Krakoa, Civil War).

Ogni zona viene collegata alla sua scheda dell'enciclopedia (immagine, dati, storia completa, abitanti).
Le zone trovate finiscono anche in cache/guide-ids.json, cosi' import_deep scarica la loro storia completa.
"""

from __future__ import annotations

import argparse
import json
import re
from pathlib import Path

from common import CACHE, ROOT, norm
from import_screen import write_json

HERE = Path(__file__).parent


def load(path: Path):
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return None


def key(text: str) -> str:
    text = re.sub(r"\(.*?\)", " ", text)
    text = re.sub(r"^\s*the\s+", "", text, flags=re.I)
    return norm(text)


def index_of(out: Path, folder: str) -> list[list]:
    return (load(out / "wiki" / folder / "index.json") or {}).get("rows", [])


def find(name: str, rows: list[list], reality: str):
    """La riga che corrisponde al nome, preferendo la realta' della guida e le schede piu' importanti."""
    k = key(name)
    best, best_rank = None, None
    for r in rows:
        t = key(r[1])
        if t != k:
            continue
        rank = (1 if reality and reality in (r[2] or "") else 0, r[4] or 0)
        if best is None or rank > best_rank:
            best, best_rank = r, rank
    return best


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", default="site")
    out = ROOT / parser.parse_args().out
    guides = load(HERE / "guides.json") or []
    rows = {f: index_of(out, f) for f in ("luoghi", "team", "eventi", "realta")}
    deep_ids: list[list[str]] = []
    summary = []
    for g in guides:
        zones, missing = [], []
        for z in g["zones"]:
            folders = [z["folder"]] if z.get("folder") else ["luoghi", "realta", "team"]
            hit, folder = None, None
            for f in folders:
                hit = find(z["name"], rows[f], g.get("reality", ""))
                if hit:
                    folder = f
                    break
            item = {"n": z["n"], "name": z["name"]}
            if "lon" in z:
                item["lon"], item["lat"] = z["lon"], z["lat"]
            if hit:
                item.update({"folder": folder, "id": hit[0], "reality": hit[2] or "", "image": hit[3] or ""})
                deep_ids.append([folder, hit[0]])
            else:
                missing.append(z["name"])
            zones.append(item)
        main_hit, main_folder = None, None
        for f in ("eventi", "luoghi", "realta"):
            main_hit = find(g["main"], rows[f], g.get("reality", ""))
            if main_hit:
                main_folder = f
                break
        if main_hit:
            deep_ids.append([main_folder, main_hit[0]])
        image_base = (load(out / "wiki" / "luoghi" / "index.json") or {}).get("image_base", "")
        write_json(out / "guide" / f"{g['id']}.json", {
            "id": g["id"],
            "title": g["title"],
            "subtitle": g["subtitle"],
            "globe": g.get("globe", False),
            "image_base": image_base,
            "main": [main_folder, main_hit[0]] if main_hit else None,
            "zones": zones,
        })
        found = sum(1 for z in zones if "id" in z)
        summary.append({"id": g["id"], "title": g["title"], "subtitle": g["subtitle"], "zones": len(zones),
                        "found": found, "globe": g.get("globe", False),
                        "image": next((z.get("image") for z in zones if z.get("image")), ""),
                        "image_base": image_base})
        print(f"Guida {g['title']}: {found}/{len(zones)} zone collegate"
              + (f" · non trovate: {', '.join(missing)}" if missing else ""))
    write_json(out / "guide" / "index.json", {"guides": summary})
    write_json(CACHE / "guide-ids.json", deep_ids)


if __name__ == "__main__":
    main()
