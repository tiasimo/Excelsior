#!/usr/bin/env python3
"""Importatore Excelsior: tutti i personaggi del Marvel Database.

1. Elenca tutte le pagine che usano il modello "Character Template" della wiki
   (Terra-616, MCU, Ultimate; altre realta' con la variabile REALITIES).
2. Scarica solo le pagine nuove o modificate dall'ultima volta (cache/pages.json).
3. Raggruppa le versioni dello stesso personaggio (stesso nome in realta' diverse).
4. Traduce in italiano con Gemini un numero limitato di schede al giorno,
   partendo dai personaggi con le pagine piu' lunghe (i piu' importanti).
5. Collega i personaggi a film e serie con i crediti di TMDB.

Uso (dopo import_screen.py):
    python importer/import_characters.py --out site
"""

from __future__ import annotations

import argparse
import datetime as dt
import hashlib
import json
import os
import re
import sys
import time
import unicodedata
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from import_screen import Tmdb, write_json  # noqa: E402
from wikitext import parse_character  # noqa: E402
from common import (  # noqa: E402
    CACHE, IMAGE_PREFIX, JsonCache, Translator, digest, load_manual, norm, page_url, refresh, shard, slugify,
)

TEMPLATES = ["Marvel Database:Character Template", "Template:Marvel Database:Character Template"]

# Realta' importate: codice della wiki -> (chiave, etichetta)
KNOWN_REALITIES = {
    "Earth-616": ("616", "Terra-616"),
    "Earth-199999": ("mcu", "MCU · Terra-199999"),
    "Earth-1610": ("1610", "Ultimate · Terra-1610"),
}
REALITY_ORDER = ["616", "mcu", "1610"]
TITLE_RE = re.compile(r"^(.*) \((Earth-[^)]+)\)$")
ROOT = Path(__file__).resolve().parent.parent


def realities() -> dict[str, tuple[str, str]]:
    extra = [r.strip() for r in os.environ.get("REALITIES", "").split(",") if r.strip()]
    result = dict(KNOWN_REALITIES)
    for code in extra:
        if code not in result:
            result[code] = (code.replace("Earth-", "").lower(), code.replace("Earth-", "Terra-"))
    return result


def build_identities(pages: dict[str, dict], cache: JsonCache, seeds: list[dict], wanted: dict) -> dict[str, dict]:
    seed_by_title = {}
    for s in seeds:
        for key in ("616", "mcu"):
            if s.get(key):
                seed_by_title[s[key]] = s
    identities: dict[str, dict] = {}
    base_to_id: dict[str, str] = {}
    for title in sorted(pages, key=lambda t: -pages[t].get("length", 0)):
        entry = cache.data.get(title)
        if not entry or not entry.get("data"):
            continue
        m = TITLE_RE.match(title)
        if not m:
            continue
        base, code = m.group(1), m.group(2)
        key, label = wanted[code]
        seed = seed_by_title.get(title)
        if seed:
            cid = seed["id"]
            base_to_id.setdefault(base, cid)
        else:
            cid = base_to_id.get(base)
            if cid is None:
                root = slugify(base)
                cid, n = root, 2
                while cid in identities:
                    cid = f"{root}-{n}"
                    n += 1
                base_to_id[base] = cid
        ident = identities.setdefault(cid, {"id": cid, "base": base, "seed": seed, "versions": {}, "score": 0})
        if seed and not ident["seed"]:
            ident["seed"] = seed
        ident.setdefault("titles", []).append(title)
        if key in ident["versions"]:
            continue
        version = dict(entry["data"])
        version["reality"] = label
        version["page"] = page_url(title)
        version["image"] = entry.get("image", "")
        ident["versions"][key] = version
        ident["score"] = max(ident["score"], entry.get("length", 0))
    for ident in identities.values():
        versions = ident["versions"]
        ordered = [k for k in REALITY_ORDER if k in versions] + sorted(k for k in versions if k not in REALITY_ORDER)
        ident["order"] = ordered
        main = versions[ordered[0]]
        ident["image"] = next((versions[k]["image"] for k in ordered if versions[k].get("image")), "")
        seed = ident["seed"]
        if seed:
            ident["name"], ident["alias"] = seed["name"], seed["alias"]
        else:
            ident["name"] = main.get("real_name") or ident["base"]
            alias = main.get("current_alias", "")
            ident["alias"] = alias if alias and norm(alias) != norm(ident["name"]) else ""
    return identities


# ---------------------------------------------------------------- schermo


def screen_credits(tmdb: Tmdb | None, works: list[dict]) -> dict[str, list[dict]]:
    result: dict[str, list[dict]] = {}
    if tmdb is None:
        return result
    for w in works:
        try:
            if w["type"] == "movie":
                cast = tmdb.get(f"/movie/{w['tmdb_id']}/credits", language="en-US").get("cast", [])
                entries = [{"actor": c.get("name", ""), "character": c.get("character") or ""} for c in cast[:60]]
            else:
                cast = tmdb.get(f"/tv/{w['tmdb_id']}/aggregate_credits", language="en-US").get("cast", [])
                entries = [
                    {"actor": c.get("name", ""), "character": role.get("character") or ""}
                    for c in cast[:60]
                    for role in c.get("roles") or []
                ]
            result[w["id"]] = entries
        except Exception as err:  # noqa: BLE001
            print(f"Crediti TMDB non letti per {w['title']}: {err}")
    return result


def link_screen(identities: dict[str, dict], works: list[dict], credits: dict[str, list[dict]]) -> dict[str, list[dict]]:
    """id personaggio -> apparizioni sullo schermo."""
    patterns = []
    names: dict[str, set[str]] = {}
    for ident in identities.values():
        seed = ident["seed"]
        if seed:
            for p in seed.get("screen", []):
                patterns.append((re.compile(rf"(?<![\w']){re.escape(p)}(?![\w'])", re.I), ident["id"]))
            continue
        for c in {ident["base"], ident["name"], ident.get("alias", "")}:
            n = norm(c)
            if len(n) >= 5 and " " in n:  # solo nomi completi, per evitare falsi collegamenti
                names.setdefault(n, set()).add(ident["id"])
    result: dict[str, list[dict]] = {}
    for w in works:
        found: dict[str, dict] = {}
        for entry in credits.get(w["id"], []):
            text = entry["character"]
            ids = {cid for rx, cid in patterns if rx.search(text)}
            if not ids:
                for part in re.split(r"\s*/\s*|\s*\|\s*", re.sub(r"\(.*?\)", "", text)):
                    match = names.get(norm(part))
                    if match and len(match) == 1:
                        ids |= match
            for cid in ids:
                found.setdefault(cid, {
                    "work_id": w["id"],
                    "title": w["title"],
                    "date": w.get("date"),
                    "actor": entry["actor"],
                    "as": text,
                    "mcu": bool(w.get("mcu")),
                })
        for cid, item in found.items():
            result.setdefault(cid, []).append(item)
    for items in result.values():
        items.sort(key=lambda x: x.get("date") or "9999")
    return result


# ---------------------------------------------------------------- main


def write_meta(out: Path) -> None:
    candidates = sorted(out.glob("*.json")) + sorted((out / "screen").glob("*.json"))
    candidates += [out / "characters" / "index.json", out / "characters" / "screen.json"]
    files = {}
    for path in candidates:
        if path.exists() and path.name != "meta.json":
            files[path.relative_to(out).as_posix()] = hashlib.sha256(path.read_bytes()).hexdigest()[:16]
    generated = dt.datetime.now(dt.timezone.utc).isoformat(timespec="seconds")
    write_json(out / "meta.json", {"generated": generated, "schema": 2, "files": files})


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", default="site")
    args = parser.parse_args()
    out = ROOT / args.out
    wanted = realities()
    max_fetch = int(os.environ.get("MAX_FETCH", "200000"))
    budget = int(os.environ.get("TRANSLATE_BUDGET", "300"))

    seeds = json.loads((ROOT / "importer" / "characters.json").read_text(encoding="utf-8"))
    works_path = out / "screen" / "works.json"
    works = json.loads(works_path.read_text(encoding="utf-8"))["works"] if works_path.exists() else []

    tr_cache = JsonCache("translations")
    print(f"Traduzioni manuali caricate: {load_manual(tr_cache)}")

    # 1-2. elenco e scaricamento incrementale
    pages, page_cache = refresh(
        "personaggi",
        TEMPLATES,
        lambda t: bool(TITLE_RE.match(t)) and TITLE_RE.match(t).group(2) in wanted,
        lambda title, text: parse_character(text),
        max_fetch,
    )

    # 3. identita'
    identities = build_identities(pages, page_cache, seeds, wanted)
    ranked = sorted(identities.values(), key=lambda i: (0 if i["seed"] else 1, -i["score"]))
    print(f"Personaggi: {len(identities)} (versioni: {sum(len(i['versions']) for i in identities.values())})")

    # 4. traduzioni, dai piu' importanti
    translator = Translator(os.environ.get("GEMINI_API_KEY", "").strip(), tr_cache, budget)
    needs = []
    for ident in ranked:
        for key in ident["order"]:
            v = ident["versions"][key]
            label = ident["alias"] or ident["name"]
            it = translator.translate(label, v.get("bio_en", ""), v.get("powers_en", ""))
            v["bio_it"] = (it or {}).get("bio", "")
            v["powers_it"] = (it or {}).get("powers", [])
            if not it and (v.get("bio_en") or v.get("powers_en")):
                needs.append({
                    "k": digest(v.get("bio_en", ""), v.get("powers_en", "")),
                    "nome": f"{label} ({v['reality']})",
                    "tipo": "personaggio",
                    "testo": v.get("bio_en", ""),
                    "poteri": v.get("powers_en", ""),
                    "score": ident["score"] + (10**7 if ident["seed"] else 0),
                })
    tr_cache.save()
    write_json(CACHE / "needs-personaggi.json", needs)
    print(f"Traduzioni nuove: {translator.done}, totale in cache: {len(tr_cache.data)}")

    # 5. schermo
    token = os.environ.get("TMDB_TOKEN", "").strip()
    credits = screen_credits(Tmdb(token) if token else None, works)
    screen = link_screen(identities, works, credits)

    # scrittura
    rows = []
    screen_by_work: dict[str, list[str]] = {}
    for ident in ranked:
        cid = ident["id"]
        appearances = screen.get(cid, [])
        detail = {
            "id": cid,
            "name": ident["name"],
            "alias": ident["alias"],
            "image": ident["image"],
            "image_base": IMAGE_PREFIX,
            "score": ident["score"],
            "versions": {k: ident["versions"][k] for k in ident["order"]},
            "screen": appearances,
        }
        write_json(out / "characters" / shard(cid) / f"{cid}.json", detail)
        rows.append([cid, ident["alias"] or ident["name"], ident["name"], ",".join(ident["order"]), ident["image"], ident["score"]])
        for a in appearances:
            screen_by_work.setdefault(a["work_id"], []).append(cid)
    generated = dt.datetime.now(dt.timezone.utc).isoformat(timespec="seconds")
    write_json(out / "characters" / "index.json", {
        "generated": generated,
        "image_base": IMAGE_PREFIX,
        "fields": ["id", "display", "name", "realities", "image", "score"],
        "rows": rows,
    })
    write_json(out / "characters" / "screen.json", screen_by_work)
    write_json(CACHE / "character-titles.json", {t: i["id"] for i in identities.values() for t in i.get("titles", [])})
    write_meta(out)
    print(f"Scritti {len(rows)} personaggi")


if __name__ == "__main__":
    main()
