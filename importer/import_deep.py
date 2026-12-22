"""Approfondimenti: la storia completa delle schede piu' importanti, divisa in capitoli, con i collegamenti reali.

Eventi (tutti), luoghi, team, realta', oggetti, specie e personaggi principali. Le pagine vengono riscaricate
solo se sono cambiate sulla wiki. Ogni pezzo di testo (<= 1000 caratteri) finisce in cache/needs-deep.json,
cosi' Argos lo traduce come tutte le altre schede.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import urllib.parse
from collections import Counter
from pathlib import Path

from common import CACHE, ROOT, JsonCache, digest, fandom, load_manual, shard
from import_screen import write_json
from wikitext import clean, find_template

LIMITS = {"eventi": 100000, "luoghi": 600, "team": 400, "realta": 200, "oggetti": 150, "specie": 150, "veicoli": 60}
CHARACTERS = int(os.environ.get("DEEP_CHARACTERS", "1200"))
MAX_PAGE_CHARS = 30000
PIECE = 950
SKIP_SECTIONS = re.compile(r"^(see also|notes?|trivia|links and references|references|appearances?|gallery|"
                           r"recommended readings?|footnotes|external links|minor appearances|in other media|"
                           r"related articles|first appearances?|mentions)\b", re.I)
TEXT_KEYS = ["HistoryText", "History", "Overview", "Description", "Biography"]


def load(path: Path):
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return None


def title_of(page: str) -> str:
    return urllib.parse.unquote(page.split("/wiki/", 1)[-1]).replace("_", " ") if page else ""


def select(out: Path) -> list[tuple[str, str, str, int]]:
    """[(cartella, id, titolo della pagina, importanza)]"""
    chosen = []
    for folder, limit in LIMITS.items():
        idx = load(out / "wiki" / folder / "index.json") or {}
        rows = sorted(idx.get("rows", []), key=lambda r: -(r[4] or 0))[:limit]
        for r in rows:
            d = load(out / "wiki" / folder / shard(r[0]) / f"{r[0]}.json") or {}
            t = title_of(d.get("page", ""))
            if t:
                chosen.append((folder, r[0], t, r[4] or 0))
    # zone delle Guide illustrate: sempre con la storia completa
    have = {(f, i) for f, i, _, _ in chosen}
    for folder, eid in load(CACHE / "guide-ids.json") or []:
        if (folder, eid) in have:
            continue
        d = load(out / "wiki" / folder / shard(eid) / f"{eid}.json") or {}
        t = title_of(d.get("page", ""))
        if t:
            chosen.append((folder, eid, t, 10**6))
            have.add((folder, eid))
    idx = load(out / "characters" / "index.json") or {}
    for r in sorted(idx.get("rows", []), key=lambda r: -(r[5] or 0))[:CHARACTERS]:
        d = load(out / "characters" / shard(r[0]) / f"{r[0]}.json") or {}
        versions = list((d.get("versions") or {}).values())
        t = title_of(versions[0].get("page", "")) if versions else ""
        if t:
            chosen.append(("personaggi", r[0], t, r[5] or 0))
    return chosen


def title_map(out: Path) -> dict[str, tuple[str, str]]:
    """Titolo di pagina della wiki -> (cartella, id) per tutte le schede dell'app."""
    m: dict[str, tuple[str, str]] = {}
    chars = load(CACHE / "character-titles.json") or {}
    for t, cid in chars.items():
        m[t] = ("personaggi", cid)
    wiki = out / "wiki"
    for folder in LIMITS:
        for f in (wiki / folder).glob("*/*.json"):
            d = load(f) or {}
            t = title_of(d.get("page", ""))
            if t:
                m.setdefault(t, (folder, f.stem))
    return m


def body_text(wikitext: str) -> str:
    """Testo lungo: i campi storia del modello + il resto della pagina fuori dal modello."""
    parts = []
    match = re.search(r"\{\{Marvel Database:[A-Za-z ]+ Template", wikitext)
    rest = wikitext
    if match:
        body = find_template(wikitext, match.group(0)[2:])
        if body:
            from wikitext import template_params
            p = template_params(body)
            for k in TEXT_KEYS:
                if p.get(k, "").strip():
                    parts.append(p[k])
                    break
            rest = wikitext.replace(body, "")
    rest = re.sub(r"\{\{Marvel Database:[A-Za-z ]+ Template\s*\}\}", "", rest)
    parts.append(rest)
    return "\n\n".join(parts)


def chapters(raw: str) -> list[dict]:
    """[{"t": titolo, "p": [paragrafi]}] tagliando le sezioni inutili per lo studio."""
    out: list[dict] = [{"t": "", "p": []}]
    skipping = False
    for line in raw.split("\n"):
        h = re.match(r"^(=+)\s*(.*?)\s*=+\s*$", line)
        if h:
            title = clean(h.group(2))
            skipping = bool(SKIP_SECTIONS.match(title))
            if not skipping:
                out.append({"t": title, "p": [], "_raw": []})
            continue
        if not skipping:
            out[-1].setdefault("_raw", []).append(line)
    total = 0
    result = []
    for ch in out:
        text = clean("\n".join(ch.get("_raw", [])))
        paras = [p.strip() for p in text.split("\n\n") if len(p.strip()) > 25]
        kept = []
        for p in paras:
            for piece in split_piece(p):
                if total + len(piece) > MAX_PAGE_CHARS:
                    break
                kept.append(piece)
                total += len(piece)
        if kept:
            result.append({"t": ch["t"], "p": kept})
    return result


def split_piece(text: str) -> list[str]:
    if len(text) <= PIECE:
        return [text]
    pieces, cur = [], ""
    for sentence in re.split(r"(?<=[.!?])\s+", text):
        if cur and len(cur) + len(sentence) > PIECE:
            pieces.append(cur.strip())
            cur = ""
        cur += sentence + " "
    if cur.strip():
        pieces.append(cur.strip())
    return pieces


def links(raw: str, titles: dict[str, tuple[str, str]], self_key: tuple[str, str]) -> list[list[str]]:
    counter: Counter = Counter()
    label: dict[tuple[str, str], str] = {}
    pattern = r"\[\[([^\]|#]+)(?:#[^\]|]*)?(?:\|([^\]]*))?\]\]|\{\{(?:a|apn|g|ch|cl|cid|m|mn)\|([^}|]+)(?:\|([^}]*))?\}\}"
    for m in re.finditer(pattern, raw):
        target = (m.group(1) or m.group(3) or "").strip()
        target = target[0].upper() + target[1:] if target else target
        hit = titles.get(target)
        if not hit or hit == self_key:
            continue
        counter[hit] += 1
        text = clean(m.group(2) or m.group(4) or "") or re.sub(r"\s*\((?:Earth|Terra)-[^)]*\)", "", target)
        label.setdefault(hit, text)
    return [[f, i, label[(f, i)]] for (f, i), _ in counter.most_common(80)]


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", default="site")
    out = ROOT / parser.parse_args().out
    max_fetch = int(os.environ.get("DEEP_MAX_FETCH", "5000"))
    chosen = select(out)
    print(f"Approfondimenti: {len(chosen)} schede scelte")
    cache = JsonCache("pages-deep")

    # 1. quali pagine sono cambiate?
    revids: dict[str, int] = {}
    titles = [c[2] for c in chosen]
    for i in range(0, len(titles), 50):
        try:
            data = fandom({"action": "query", "prop": "info", "titles": "|".join(titles[i:i + 50])})
        except Exception as err:  # noqa: BLE001
            print(f"  info saltata ({err})")
            continue
        for pg in data.get("query", {}).get("pages", []):
            if pg.get("title") and pg.get("lastrevid"):
                revids[pg["title"]] = pg["lastrevid"]
    todo = [t for t in titles if revids.get(t) and cache.data.get(t, {}).get("revid") != revids[t]][:max_fetch]
    print(f"  da scaricare: {len(todo)}")
    for i in range(0, len(todo), 25):
        try:
            data = fandom({"action": "query", "prop": "revisions", "rvprop": "content|ids", "rvslots": "main",
                           "titles": "|".join(todo[i:i + 25])})
        except Exception as err:  # noqa: BLE001
            print(f"  blocco saltato ({err})")
            continue
        for pg in data.get("query", {}).get("pages", []):
            revs = pg.get("revisions") or []
            if pg.get("title") and revs:
                content = revs[0].get("slots", {}).get("main", {}).get("content", "")
                cache.data[pg["title"]] = {"revid": revs[0].get("revid"), "raw": body_text(content)}
        if (i // 25) % 20 == 19:
            cache.save()
    cache.save()

    # 2. capitoli, collegamenti, pezzi da tradurre
    tmap = title_map(out)
    tr = JsonCache("translations")
    load_manual(tr)
    needs = []
    available: dict[str, list[str]] = {}
    for folder, eid, title, importance in chosen:
        entry = cache.data.get(title)
        if not entry:
            continue
        chs = chapters(entry["raw"])
        if sum(len(p) for c in chs for p in c["p"]) < (1 if importance >= 10**6 else 600):
            continue  # niente di piu' di quello che c'e' gia' nella scheda
        result = []
        for c in chs:
            heading = {"en": c["t"], "it": ""}
            if c["t"]:
                k = digest(c["t"], "titolo")
                heading["it"] = (tr.data.get(k) or {}).get("bio", "")
                if not heading["it"]:
                    needs.append({"k": k, "nome": f"{title} · titolo", "tipo": "approfondimento", "testo": c["t"],
                                  "poteri": "", "score": importance})
            paras = []
            for p in c["p"]:
                k = digest(p, "")
                it = (tr.data.get(k) or {}).get("bio", "")
                paras.append({"en": p, "it": it})
                needs.append({"k": k, "nome": title, "tipo": "approfondimento", "testo": p, "poteri": "",
                              "score": importance})
            result.append({"t": heading, "p": paras})
        write_json(out / "approfondimenti" / folder / shard(eid) / f"{eid}.json", {
            "title": re.sub(r"\s*\((?:Earth|Terra)-[^)]*\)", "", title),
            "chapters": result,
            "links": links(entry["raw"], tmap, (folder, eid)),
        })
        available.setdefault(folder, []).append(eid)
    write_json(out / "approfondimenti" / "index.json", available)
    write_json(CACHE / "needs-deep.json", needs)
    print(f"Approfondimenti scritti: {sum(len(v) for v in available.values())}, pezzi di testo: {len(needs)}")


if __name__ == "__main__":
    main()
