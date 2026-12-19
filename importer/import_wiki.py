#!/usr/bin/env python3
"""Importatore Excelsior: tutte le altre sezioni del Marvel Database.

Sezioni: team, luoghi, oggetti, veicoli, specie, eventi, realta', autori e
il catalogo degli albi (serie e singoli numeri, con i personaggi principali).

Va lanciato dopo import_characters.py (usa la mappa titolo -> personaggio).
    python importer/import_wiki.py --out site
"""

from __future__ import annotations

import argparse
import datetime as dt
import json
import os
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from common import (  # noqa: E402
    CACHE, IMAGE_PREFIX, JsonCache, Translator, digest, load_manual, page_url, refresh, shard, slugify,
)
from import_screen import write_json  # noqa: E402
from wikitext import clean, find_template, first_paragraphs, short, split_top, template_params  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
TITLE_RE = re.compile(r"^(.*) \((Earth-[^)]+)\)$")
REALITY_LABELS = {"Earth-616": "Terra-616", "Earth-199999": "MCU · Terra-199999", "Earth-1610": "Ultimate · Terra-1610"}

# chiave, cartella, nome in app, modelli della wiki, filtrare per realta'
SECTIONS = [
    ("team", "team", "Team", ["Marvel Database:Team Template"], True),
    ("luogo", "luoghi", "Luoghi", ["Marvel Database:Location Template"], True),
    ("oggetto", "oggetti", "Oggetti", ["Marvel Database:Item Template"], True),
    ("veicolo", "veicoli", "Veicoli", ["Marvel Database:Vehicle Template"], True),
    ("specie", "specie", "Specie", ["Marvel Database:Race Template", "Marvel Database:Species Template"], False),
    ("evento", "eventi", "Eventi", ["Marvel Database:Event Template"], False),
    ("realta", "realta", "Realtà", ["Marvel Database:Reality Template"], False),
    ("autore", "autori", "Autori", ["Marvel Database:Staff Template", "Marvel Database:Creator Template",
                                    "Marvel Database:Real People Template", "Marvel Database:Real Person Template",
                                    "Marvel Database:Person Template"], False),
]
COMIC_TEMPLATES = ["Marvel Database:Comic Template"]

FACT_LABELS = [
    ("RealName", "Nome reale"), ("OfficialName", "Nome ufficiale"), ("CurrentAlias", "Alias"), ("Aliases", "Altri nomi"),
    ("Status", "Stato"), ("Identity", "Identità"), ("Leaders", "Capi"), ("Founders", "Fondatori"), ("Founder", "Fondatore"),
    ("CurrentMembers", "Membri attuali"), ("FormerMembers", "Ex membri"), ("Allies", "Alleati"), ("Enemies", "Nemici"),
    ("BaseOfOperations", "Base"), ("Base", "Base"), ("CurrentOwner", "Proprietario"), ("PreviousOwners", "Ex proprietari"),
    ("Creators", "Creato da"), ("Designer", "Progettista"), ("Origin", "Origine"), ("Homeworld", "Pianeta d'origine"),
    ("Galaxy", "Galassia"), ("StarSystem", "Sistema stellare"), ("Planet", "Pianeta"), ("Dimension", "Dimensione"),
    ("Country", "Paese"), ("City", "Città"), ("Locale", "Zona"), ("Population", "Popolazione"), ("Residents", "Abitanti"),
    ("Material", "Materiale"), ("Model", "Modello"), ("Dimensions", "Dimensioni"), ("Weight", "Peso"),
    ("BodyType", "Corporatura"), ("AvgHeight", "Altezza media"), ("Habitat", "Habitat"), ("Gravity", "Gravità"),
    ("Atmosphere", "Atmosfera"), ("Universe", "Universo"), ("Reality", "Realtà"), ("Occupation", "Ruolo"),
    ("PlaceOfBirth", "Luogo di nascita"), ("Citizenship", "Cittadinanza"), ("Death", "Morte"),
    ("First", "Prima apparizione"), ("Last", "Ultima apparizione"),
]
TEXT_KEYS = ["HistoryText", "History", "Overview", "Description", "Biography", "Notes"]
POWER_KEYS = ["Powers", "Abilities", "Capabilities"]
MONTHS = {m: i for i, m in enumerate(
    ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"], 1)}


def find_any_template(text: str) -> str | None:
    match = re.search(r"\{\{Marvel Database:[A-Za-z ]+ Template", text)
    return find_template(text, match.group(0)[2:]) if match else None


def parse_entry(title: str, text: str) -> dict | None:
    body = find_any_template(text)
    if body is None:
        return None
    p = template_params(body)
    facts = []
    seen_labels = set()
    for key, label in FACT_LABELS:
        value = short(p.get(key, ""), 220)
        if value and label not in seen_labels:
            facts.append([label, value])
            seen_labels.add(label)
    body_text = next((clean(p[k]) for k in TEXT_KEYS if p.get(k, "").strip()), "")
    powers = next((clean(p[k]) for k in POWER_KEYS if p.get(k, "").strip()), "")
    name = short(p.get("Name", "") or p.get("OfficialName", ""), 100)
    return {
        "name": name,
        "facts": facts[:14],
        "text_en": first_paragraphs(body_text, 1100),
        "powers_en": first_paragraphs(powers, 600),
    }


def featured_characters(appearing: str) -> list[str]:
    """Titoli delle pagine dei personaggi principali di una storia."""
    block = appearing
    m = re.search(r"Featured Characters?:?'*\s*(.*?)(?:'''[A-Z][^']*:'''|\Z)", appearing, re.S)
    if m:
        block = m.group(1)
    titles = []
    for t in re.findall(r"\{\{(?:a|apn|g|ch|cl)\|([^}|]+)", block) + re.findall(r"\[\[([^\]|#]+)", block):
        t = t.strip()
        if t and t not in titles and "(" in t:
            titles.append(t)
    return titles[:25]


def parse_comic(title: str, text: str) -> dict | None:
    body = find_template(text, "Marvel Database:Comic Template")
    if body is None:
        return None
    p = template_params(body)
    year = re.sub(r"\D", "", p.get("Year", ""))[:4]
    month = MONTHS.get(clean(p.get("Month", "")).strip(), 0)
    release = re.sub(r"[^0-9-]", "", clean(p.get("ReleaseDate", "")))[:10]
    credits = []
    for key, label in (("Editor-in-Chief", "Direttore"), ("Writer1_1", "Testi"), ("Penciler1_1", "Disegni"),
                       ("Inker1_1", "Chine"), ("Colorist1_1", "Colori"), ("CoverArtist1", "Copertina")):
        value = short(p.get(key, ""), 80)
        if value:
            credits.append([label, value])
    return {
        "year": year,
        "month": month,
        "release": release,
        "story": short(p.get("StoryTitle1", ""), 140),
        "synopsis_en": first_paragraphs(clean(p.get("Synopsis1", "")), 900),
        "credits": credits,
        "featured": featured_characters(p.get("Appearing1", "")),
    }


def natural_key(number: str) -> tuple:
    m = re.match(r"(\d+(?:\.\d+)?)", number)
    return (0, float(m.group(1)), number) if m else (1, 0.0, number)


def wanted_realities() -> set[str]:
    extra = {r.strip() for r in os.environ.get("REALITIES", "").split(",") if r.strip()}
    return set(REALITY_LABELS) | extra


def import_sections(out: Path, translator: Translator, max_fetch: int) -> tuple[list[dict], list[dict]]:
    realities = wanted_realities()
    sections_meta, needs = [], []
    for key, folder, label, templates, by_reality in SECTIONS:
        def keep(title: str, by_reality: bool = by_reality) -> bool:
            m = TITLE_RE.match(title)
            return (m.group(2) in realities) if (by_reality and m) else True

        pages, cache = refresh(folder, templates, keep, parse_entry, max_fetch)
        rows = []
        used: set[str] = set()
        for title in sorted(pages, key=lambda t: -pages[t].get("length", 0)):
            entry = cache.data.get(title)
            if not entry or not entry.get("data"):
                continue
            data = entry["data"]
            m = TITLE_RE.match(title)
            base, code = (m.group(1), m.group(2)) if m else (title, "")
            reality = REALITY_LABELS.get(code, code.replace("Earth-", "Terra-")) if code else ""
            eid = slugify(title)
            while eid in used:
                eid += "-x"
            used.add(eid)
            score = entry.get("length", 0)
            it = translator.translate(base, data.get("text_en", ""), data.get("powers_en", ""))
            if not it and (data.get("text_en") or data.get("powers_en")):
                needs.append({
                    "k": digest(data.get("text_en", ""), data.get("powers_en", "")),
                    "nome": f"{base} ({label})",
                    "tipo": key,
                    "testo": data.get("text_en", ""),
                    "poteri": data.get("powers_en", ""),
                    "score": score,
                })
            detail = {
                "id": eid,
                "type": key,
                "section": label,
                "title": base,
                "reality": reality,
                "image": entry.get("image", ""),
                "image_base": IMAGE_PREFIX,
                "facts": data.get("facts", []),
                "text_en": data.get("text_en", ""),
                "text_it": (it or {}).get("bio", ""),
                "powers_en": data.get("powers_en", ""),
                "powers_it": (it or {}).get("powers", []),
                "page": page_url(title),
                "score": score,
            }
            write_json(out / "wiki" / folder / shard(eid) / f"{eid}.json", detail)
            rows.append([eid, base, reality, entry.get("image", ""), score])
        write_json(out / "wiki" / folder / "index.json", {
            "section": label, "image_base": IMAGE_PREFIX, "fields": ["id", "title", "reality", "image", "score"], "rows": rows,
        })
        sections_meta.append({"key": key, "folder": folder, "label": label, "count": len(rows)})
        print(f"{label}: {len(rows)} schede")
    return sections_meta, needs


def import_comics(out: Path, translator: Translator, max_fetch: int) -> tuple[int, list[dict]]:
    comic_re = re.compile(r"^(.+) Vol (\d+) (.+)$")
    pages, cache = refresh("albi", COMIC_TEMPLATES, lambda t: bool(comic_re.match(t)), parse_comic, max_fetch)
    char_titles = {}
    map_path = CACHE / "character-titles.json"
    if map_path.exists():
        char_titles = json.loads(map_path.read_text(encoding="utf-8"))
    series: dict[str, dict] = {}
    appearances: dict[str, list[list]] = {}
    needs = []
    for title in pages:
        entry = cache.data.get(title)
        if not entry or not entry.get("data"):
            continue
        m = comic_re.match(title)
        if not m:
            continue
        name, volume, number = m.group(1), m.group(2), m.group(3)
        sid = slugify(f"{name} vol {volume}")
        iid = slugify(title)
        data = entry["data"]
        date = data.get("release") or (f"{data['year']}-{data['month']:02d}" if data.get("year") and data.get("month") else data.get("year", ""))
        featured = [char_titles[t] for t in data.get("featured", []) if t in char_titles]
        it = translator.cache.data.get(digest(data.get("synopsis_en", ""), "")) if data.get("synopsis_en") else None
        if not it and data.get("synopsis_en"):
            needs.append({
                "k": digest(data["synopsis_en"], ""),
                "nome": f"{name} Vol {volume} #{number}",
                "tipo": "albo",
                "testo": data["synopsis_en"],
                "poteri": "",
                "score": entry.get("length", 0) // 4,
            })
        detail = {
            "id": iid,
            "series_id": sid,
            "series": name,
            "volume": volume,
            "number": number,
            "date": date,
            "story": data.get("story", ""),
            "synopsis_en": data.get("synopsis_en", ""),
            "synopsis_it": (it or {}).get("bio", ""),
            "credits": data.get("credits", []),
            "featured": featured,
            "image": entry.get("image", ""),
            "image_base": IMAGE_PREFIX,
            "page": page_url(title),
        }
        write_json(out / "albi" / "numeri" / shard(iid) / f"{iid}.json", detail)
        s = series.setdefault(sid, {"id": sid, "title": name, "volume": volume, "issues": [], "length": 0})
        s["issues"].append([iid, number, date, entry.get("image", "")])
        s["length"] += entry.get("length", 0)
        for cid in featured:
            appearances.setdefault(cid, []).append([iid, f"{name} Vol {volume} #{number}", date])
    rows = []
    for s in series.values():
        s["issues"].sort(key=lambda i: (natural_key(i[1]), i[2]))
        years = sorted(i[2][:4] for i in s["issues"] if i[2][:4].isdigit())
        cover = next((i[3] for i in s["issues"] if i[3]), "")
        write_json(out / "albi" / "serie" / shard(s["id"]) / f"{s['id']}.json", {
            "id": s["id"], "title": s["title"], "volume": s["volume"], "image_base": IMAGE_PREFIX, "issues": s["issues"],
        })
        rows.append([s["id"], s["title"], s["volume"], years[0] if years else "", years[-1] if years else "",
                     len(s["issues"]), cover, s["length"]])
    rows.sort(key=lambda r: -r[7])
    write_json(out / "albi" / "serie.json", {
        "image_base": IMAGE_PREFIX,
        "fields": ["id", "title", "volume", "from", "to", "count", "image", "score"],
        "rows": rows,
    })
    for cid, items in appearances.items():
        items.sort(key=lambda x: x[2] or "9999")
        write_json(out / "characters" / "albi" / shard(cid) / f"{cid}.json", items)
    print(f"Albi: {sum(len(s['issues']) for s in series.values())} numeri in {len(series)} serie")
    return len(series), needs


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", default="site")
    parser.add_argument("--solo", default="", help="sezioni,albi (vuoto = tutto)")
    args = parser.parse_args()
    out = ROOT / args.out
    max_fetch = int(os.environ.get("MAX_FETCH", "200000"))
    tr_cache = JsonCache("translations")
    load_manual(tr_cache)
    translator = Translator(os.environ.get("GEMINI_API_KEY", "").strip(), tr_cache, int(os.environ.get("TRANSLATE_BUDGET_WIKI", "0")))
    only = set(filter(None, args.solo.split(",")))
    sections, needs = [], []
    if not only or "sezioni" in only:
        sections, needs = import_sections(out, translator, max_fetch)
    series_count = 0
    if not only or "albi" in only:
        series_count, comic_needs = import_comics(out, translator, max_fetch)
        needs += comic_needs
    tr_cache.save()
    write_json(CACHE / "needs-wiki.json", needs)
    write_json(out / "wiki" / "sezioni.json", {
        "generated": dt.datetime.now(dt.timezone.utc).isoformat(timespec="seconds"),
        "sections": sections,
        "series": series_count,
    })


if __name__ == "__main__":
    main()
