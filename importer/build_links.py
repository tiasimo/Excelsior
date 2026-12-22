"""Collegamenti tra le schede: team, luoghi, personaggi che compaiono insieme, grafo per "Come sono collegati?".

Lavora solo sui file gia' scritti in site/ dagli altri importatori: non scarica nulla.
"""

from __future__ import annotations

import argparse
import json
import re
from collections import Counter, defaultdict
from itertools import combinations
from pathlib import Path

from common import ROOT, norm, shard
from import_screen import write_json

NOISE = re.compile(r"\b(formerly|former|currently|leader of|leader|founder of|member of|reserve member|honorary|"
                   r"partner of|agent of|ex|temporarily|briefly|unofficially)\b", re.I)


def key(text: str) -> str:
    text = re.sub(r"\(.*?\)", " ", text)
    text = NOISE.sub(" ", text)
    text = re.sub(r"^the\s+", "", text.strip(), flags=re.I)
    return norm(text)


def load(path: Path):
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return None


def section_map(out: Path, folder: str) -> tuple[dict[str, list], dict[str, list]]:
    """nome normalizzato -> riga migliore (preferendo Terra-616); id -> riga."""
    idx = load(out / "wiki" / folder / "index.json") or {}
    best: dict[str, list] = {}
    by_id: dict[str, list] = {}
    for row in idx.get("rows", []):
        eid, title, reality = row[0], row[1], row[2]
        by_id[eid] = row
        k = key(title)
        if not k:
            continue
        rank = (1 if "616" in (reality or "") or not reality else 0, row[4] or 0)
        old = best.get(k)
        if old is None or rank > (1 if "616" in (old[2] or "") or not old[2] else 0, old[4] or 0):
            best[k] = row
    return best, by_id


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", default="site")
    out = ROOT / parser.parse_args().out

    index = load(out / "characters" / "index.json")
    if not index:
        print("Indice personaggi assente: niente collegamenti")
        return
    image_base = index.get("image_base", "")
    chars = {r[0]: r for r in index["rows"]}  # id, display, name, realities, image, score
    teams, team_rows = section_map(out, "team")
    places, place_rows = section_map(out, "luoghi")

    # 1. team e luoghi dalle schede dei personaggi
    char_teams: dict[str, list[str]] = {}
    char_places: dict[str, list[str]] = {}
    members: dict[str, list[str]] = defaultdict(list)
    for cid in chars:
        d = load(out / "characters" / shard(cid) / f"{cid}.json")
        if not d:
            continue
        found_t, found_p = [], []
        for v in (d.get("versions") or {}).values():
            for a in v.get("affiliation", []):
                row = teams.get(key(a))
                if row and row[0] not in found_t:
                    found_t.append(row[0])
            for b in re.split(r"[;,]| formerly ", v.get("base", "")):
                row = places.get(key(b))
                if row and row[0] not in found_p:
                    found_p.append(row[0])
        if found_t:
            char_teams[cid] = found_t[:12]
            for t in found_t:
                members[t].append(cid)
        if found_p:
            char_places[cid] = found_p[:6]

    # 2. chi compare con chi negli albi
    issues: dict[str, list[str]] = defaultdict(list)
    albi = out / "characters" / "albi"
    if albi.exists():
        for f in albi.glob("*/*.json"):
            for item in load(f) or []:
                issues[item[0]].append(f.stem)
    together: dict[str, Counter] = defaultdict(Counter)
    for cast in issues.values():
        cast = [c for c in cast if c in chars][:15]
        for a, b in combinations(cast, 2):
            together[a][b] += 1
            together[b][a] += 1

    def score(cid: str) -> int:
        return chars[cid][5] or 0

    # 3. file dei collegamenti per ogni personaggio
    written = 0
    for cid in chars:
        often = [(o, n) for o, n in together.get(cid, Counter()).most_common(16) if n >= 2]
        mates: list[str] = []
        for t in char_teams.get(cid, [])[:4]:
            for m in sorted(members[t], key=score, reverse=True)[:8]:
                if m != cid and m not in mates and all(m != o for o, _ in often):
                    mates.append(m)
        if not (often or mates or cid in char_teams or cid in char_places):
            continue
        write_json(out / "characters" / "rel" / shard(cid) / f"{cid}.json", {
            "image_base": image_base,
            "team": [[t, team_rows[t][1], team_rows[t][3]] for t in char_teams.get(cid, [])],
            "luoghi": [[p, place_rows[p][1]] for p in char_places.get(cid, [])],
            "spesso": [[o, chars[o][1], chars[o][4], n] for o, n in often],
            "squadra": [[m, chars[m][1], chars[m][4]] for m in mates[:16]],
        })
        written += 1

    # 4. membri dei team
    for t, ids in members.items():
        ids = sorted(set(ids), key=score, reverse=True)[:300]
        write_json(out / "wiki" / "team-membri" / shard(t) / f"{t}.json", {
            "image_base": image_base,
            "membri": [[c, chars[c][1], chars[c][4]] for c in ids],
        })

    # 4b. abitanti dei luoghi (chi ha quel luogo come base)
    residents: dict[str, list[str]] = defaultdict(list)
    for cid, ps in char_places.items():
        for pl in ps:
            residents[pl].append(cid)
    for pl, ids in residents.items():
        ids = sorted(set(ids), key=score, reverse=True)[:300]
        write_json(out / "wiki" / "luoghi-abitanti" / shard(pl) / f"{pl}.json", {
            "image_base": image_base,
            "membri": [[c, chars[c][1], chars[c][4]] for c in ids],
        })

    # 5. grafo compatto: personaggi + team
    nodes: list[list] = []
    pos: dict[str, int] = {}

    def node(nid: str, label: str, kind: int) -> int:
        if nid not in pos:
            pos[nid] = len(nodes)
            nodes.append([nid, label, kind])
        return pos[nid]

    edges: set[tuple[int, int]] = set()
    for cid, ts in char_teams.items():
        a = node(cid, chars[cid][1], 0)
        for t in ts:
            edges.add((a, node("t:" + t, team_rows[t][1], 1)))
    for cid, cnt in together.items():
        for o, n in cnt.most_common(8):
            if n >= 2:
                a, b = node(cid, chars[cid][1], 0), node(o, chars[o][1], 0)
                edges.add((min(a, b), max(a, b)))
    adj: list[list[int]] = [[] for _ in nodes]
    for a, b in edges:
        adj[a].append(b)
        adj[b].append(a)
    write_json(out / "characters" / "grafo.json", {"nodes": nodes, "adj": adj})
    print(f"Collegamenti: {written} personaggi, {len(members)} team con membri, grafo {len(nodes)} nodi / {len(edges)} archi")


if __name__ == "__main__":
    main()
