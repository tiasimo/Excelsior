#!/usr/bin/env python3
"""Importatore Excelsior: film e serie Marvel da TMDB -> file JSON per GitHub Pages.

Uso:
    TMDB_TOKEN=... python importer/import_screen.py --out site

Usa solo la libreria standard di Python. Il token e' l'"API Read Access Token"
di TMDB (quello lungo), salvato nei secrets del repository come TMDB_TOKEN.
"""

from __future__ import annotations

import argparse
import datetime as dt
import hashlib
import json
import os
import shutil
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

API = "https://api.themoviedb.org/3"
LANG = "it-IT"
FALLBACK_LANG = "en-US"
MARVEL_STUDIOS = 420  # compagnia "Marvel Studios" su TMDB
ANIMATION_GENRE = 16
ROOT = Path(__file__).resolve().parent.parent


class Tmdb:
    def __init__(self, token: str) -> None:
        token = token.strip().strip('"').strip()
        if token.lower().startswith("bearer "):
            token = token[7:].strip()
        self.token = token
        # La "API Key" corta (32 caratteri) va nella query; il "Read Access Token" lungo nell'intestazione.
        self.short_key = len(token) == 32 and "." not in token
        self.calls = 0

    def get(self, path: str, **params) -> dict:
        if self.short_key:
            params["api_key"] = self.token
        query = urllib.parse.urlencode({k: v for k, v in params.items() if v is not None})
        url = f"{API}{path}?{query}" if query else f"{API}{path}"
        headers = {"Accept": "application/json"}
        if not self.short_key:
            headers["Authorization"] = f"Bearer {self.token}"
        req = urllib.request.Request(url, headers=headers)
        for attempt in range(4):
            try:
                with urllib.request.urlopen(req, timeout=30) as resp:
                    self.calls += 1
                    time.sleep(0.03)
                    return json.load(resp)
            except urllib.error.HTTPError as err:
                if err.code == 429 or err.code >= 500:
                    time.sleep(2 * (attempt + 1))
                    continue
                if err.code == 401:
                    sys.exit(f"TMDB ha rifiutato la chiave (lunghezza {len(self.token)} caratteri): controlla il secret TMDB_TOKEN.")
                raise
            except urllib.error.URLError:
                time.sleep(2 * (attempt + 1))
        raise RuntimeError(f"TMDB non risponde: {path}")

    def pages(self, path: str, **params) -> list[dict]:
        results: list[dict] = []
        page = 1
        while True:
            data = self.get(path, page=page, **params)
            results.extend(data.get("results", []))
            if page >= min(data.get("total_pages", 1), 50):
                return results
            page += 1


def work_id(kind: str, tmdb_id: int) -> str:
    return f"{kind}-{tmdb_id}"


def base_work(kind: str, item: dict, source: str) -> dict:
    is_movie = kind == "movie"
    return {
        "id": work_id(kind, item["id"]),
        "tmdb_id": item["id"],
        "type": kind,
        "title": item.get("title" if is_movie else "name") or "",
        "original_title": item.get("original_title" if is_movie else "original_name") or "",
        "date": (item.get("release_date" if is_movie else "first_air_date") or None),
        "overview": item.get("overview") or "",
        "poster": item.get("poster_path"),
        "backdrop": item.get("backdrop_path"),
        "animated": ANIMATION_GENRE in (item.get("genre_ids") or []),
        "mcu": source == "marvel_studios",
        "source": source,
    }


def enrich(tmdb: Tmdb, work: dict) -> dict:
    """Dettagli: per le serie stagioni e prossimo episodio; testo inglese se manca l'italiano."""
    kind = work["type"]
    details = tmdb.get(f"/{kind}/{work['tmdb_id']}", language=LANG)
    work["status"] = details.get("status")
    genres = [g.get("id") for g in details.get("genres") or []]
    work["animated"] = work["animated"] or ANIMATION_GENRE in genres
    if kind == "movie":
        work["runtime"] = details.get("runtime")
    else:
        work["seasons"] = details.get("number_of_seasons")
        work["episodes"] = details.get("number_of_episodes")
        nxt = details.get("next_episode_to_air")
        work["next_episode"] = (
            {
                "date": nxt.get("air_date"),
                "season": nxt.get("season_number"),
                "episode": nxt.get("episode_number"),
                "name": nxt.get("name") or "",
            }
            if nxt
            else None
        )
        last = details.get("last_air_date")
        work["last_date"] = last
    if not work["overview"] or not work["title"]:
        en = tmdb.get(f"/{kind}/{work['tmdb_id']}", language=FALLBACK_LANG)
        work["overview"] = work["overview"] or en.get("overview") or ""
        work["title"] = work["title"] or en.get("title" if kind == "movie" else "name") or ""
    return work


def resolve_extra(tmdb: Tmdb, extra: dict) -> dict | None:
    kind = extra["type"]
    if extra.get("tmdb_id"):
        item = tmdb.get(f"/{kind}/{extra['tmdb_id']}", language=LANG)
        item["genre_ids"] = [g.get("id") for g in item.get("genres") or []]
        return item
    params = {"query": extra["title"], "language": LANG}
    if kind == "movie":
        params["primary_release_year"] = extra.get("year")
    else:
        params["first_air_date_year"] = extra.get("year")
    results = tmdb.get(f"/search/{kind}", **params).get("results", [])
    return results[0] if results else None


def write_json(path: Path, data) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")


def upcoming_items(works: list[dict], today: str) -> list[dict]:
    items = []
    for w in works:
        if w["type"] == "movie":
            if w.get("date") and w["date"] >= today:
                items.append({"work_id": w["id"], "title": w["title"], "date": w["date"], "label": "Film", "type": "movie"})
        else:
            nxt = w.get("next_episode")
            if nxt and nxt.get("date") and nxt["date"] >= today:
                label = f"Stagione {nxt.get('season')} · episodio {nxt.get('episode')}"
                items.append({"work_id": w["id"], "title": w["title"], "date": nxt["date"], "label": label, "type": "tv"})
            elif w.get("date") and w["date"] >= today:
                items.append({"work_id": w["id"], "title": w["title"], "date": w["date"], "label": "Nuova serie", "type": "tv"})
    return sorted(items, key=lambda i: i["date"])


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", default="site")
    args = parser.parse_args()

    token = os.environ.get("TMDB_TOKEN", "").strip()
    if not token:
        sys.exit("Manca TMDB_TOKEN: aggiungilo nei secrets del repository.")
    tmdb = Tmdb(token)
    out = ROOT / args.out
    if out.exists():
        shutil.rmtree(out)
    out.mkdir(parents=True)

    works: dict[str, dict] = {}
    for kind in ("movie", "tv"):
        for item in tmdb.pages(f"/discover/{kind}", with_companies=MARVEL_STUDIOS, language=LANG, sort_by="popularity.desc"):
            w = base_work(kind, item, "marvel_studios")
            works[w["id"]] = w
    print(f"Marvel Studios: {len(works)} opere")

    extras = json.loads((ROOT / "importer" / "extras.json").read_text(encoding="utf-8"))
    missing = []
    for extra in extras:
        item = resolve_extra(tmdb, extra)
        if not item:
            missing.append(f"{extra['title']} ({extra.get('year')})")
            continue
        w = base_work(extra["type"], item, extra.get("group", "altro"))
        if w["id"] in works:
            continue
        works[w["id"]] = w
    if missing:
        print("Non trovati su TMDB:", "; ".join(missing))

    for w in works.values():
        enrich(tmdb, w)

    ordered = sorted(works.values(), key=lambda w: (w.get("date") or "9999", w["title"]))
    today = dt.date.today().isoformat()
    generated = dt.datetime.now(dt.timezone.utc).isoformat(timespec="seconds")

    write_json(out / "screen" / "works.json", {"generated": generated, "works": ordered})
    write_json(out / "screen" / "upcoming.json", {"generated": generated, "items": upcoming_items(ordered, today)})
    shutil.copy(ROOT / "app" / "assets" / "themes.json", out / "themes.json")

    files = {}
    for path in sorted(out.rglob("*.json")):
        rel = path.relative_to(out).as_posix()
        files[rel] = hashlib.sha256(path.read_bytes()).hexdigest()[:16]
    write_json(out / "meta.json", {"generated": generated, "schema": 1, "files": files})
    (out / "index.html").write_text(
        "<!doctype html><meta charset='utf-8'><title>Excelsior dati</title>"
        f"<p>Dati Excelsior aggiornati il {generated}. {len(ordered)} opere.</p>"
        "<p>Dati film e serie: TMDB. Questo prodotto usa l'API di TMDB ma non e' approvato o certificato da TMDB.</p>",
        encoding="utf-8",
    )
    print(f"Scritte {len(ordered)} opere, {tmdb.calls} chiamate a TMDB")


if __name__ == "__main__":
    main()
