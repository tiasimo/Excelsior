#!/usr/bin/env python3
"""Importatore Excelsior: personaggi.

Fonti:
- Marvel Database (marvel.fandom.com, testi CC BY-SA): biografia, poteri, dati.
- Comic Vine (solo uso non commerciale, con link alla fonte): immagine.
- TMDB: crediti di film e serie, per sapere dove compare ogni personaggio.
- Gemini: traduzione e riassunto in italiano (facoltativo).

Va lanciato dopo import_screen.py, sulla stessa cartella di uscita:
    python importer/import_characters.py --out site
Le risposte di Comic Vine e Gemini sono salvate in cache/ per non ripeterle.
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
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from import_screen import Tmdb, write_json  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
CACHE = ROOT / "cache"
USER_AGENT = "ExcelsiorImporter/0.2 (app personale non commerciale; github.com/tiasimo/Excelsior)"
FANDOM_API = "https://marvel.fandom.com/api.php"
FANDOM_PAGE = "https://marvel.fandom.com/wiki/"
COMICVINE_API = "https://comicvine.gamespot.com/api"
GEMINI_API = "https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent"
GEMINI_MODELS = [m for m in [os.environ.get("GEMINI_MODEL"), "gemini-2.5-flash-lite", "gemini-flash-lite-latest"] if m]
REALITY_LABELS = {"616": "Terra-616", "mcu": "MCU · Terra-199999"}

# ---------------------------------------------------------------- rete


def http_json(url: str, headers: dict | None = None, body: dict | None = None, retries: int = 3) -> dict:
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(url, data=data, headers={"User-Agent": USER_AGENT, "Accept": "application/json", **(headers or {})})
    if data is not None:
        req.add_header("Content-Type", "application/json")
    last: Exception | None = None
    for attempt in range(retries):
        try:
            with urllib.request.urlopen(req, timeout=60) as resp:
                return json.load(resp)
        except urllib.error.HTTPError as err:
            last = err
            if err.code in (429, 500, 502, 503, 504):
                time.sleep(5 * (attempt + 1))
                continue
            raise
        except urllib.error.URLError as err:
            last = err
            time.sleep(3 * (attempt + 1))
    raise RuntimeError(f"Richiesta fallita: {url.split('?')[0]} ({last})")


class JsonCache:
    def __init__(self, name: str) -> None:
        self.path = CACHE / f"{name}.json"
        self.data: dict = json.loads(self.path.read_text(encoding="utf-8")) if self.path.exists() else {}

    def save(self) -> None:
        self.path.parent.mkdir(parents=True, exist_ok=True)
        self.path.write_text(json.dumps(self.data, ensure_ascii=False, indent=0), encoding="utf-8")


# ---------------------------------------------------------------- wikitext


def find_template(text: str, prefix: str) -> str | None:
    """Restituisce il contenuto del primo template che inizia con `prefix`."""
    start = text.find("{{" + prefix)
    if start < 0:
        return None
    depth, i = 0, start
    while i < len(text) - 1:
        pair = text[i : i + 2]
        if pair == "{{":
            depth += 1
            i += 2
            continue
        if pair == "}}":
            depth -= 1
            i += 2
            if depth == 0:
                return text[start + 2 : i - 2]
            continue
        i += 1
    return None


def split_top(text: str, sep: str = "|") -> list[str]:
    """Divide sui separatori che non stanno dentro {{ }} o [[ ]]."""
    parts, buf, depth, i = [], [], 0, 0
    while i < len(text):
        pair = text[i : i + 2]
        if pair in ("{{", "[["):
            depth += 1
            buf.append(pair)
            i += 2
            continue
        if pair in ("}}", "]]"):
            depth = max(0, depth - 1)
            buf.append(pair)
            i += 2
            continue
        if text[i] == sep and depth == 0:
            parts.append("".join(buf))
            buf = []
        else:
            buf.append(text[i])
        i += 1
    parts.append("".join(buf))
    return parts


def template_params(body: str) -> dict[str, str]:
    params = {}
    for part in split_top(body)[1:]:
        if "=" in part:
            key, value = part.split("=", 1)
            params[key.strip()] = value.strip()
    return params


KEEP_TEMPLATES = {"cid", "m", "mn", "g", "a", "apn", "c", "cl", "sic", "w", "wp", "tooltip", "marvel database:character link"}
EARTH_SUFFIX = re.compile(r"\s*\((?:Earth|Terra)-[^)]*\)")


def _template_text(inner: str) -> str:
    parts = [p.strip() for p in split_top(inner)]
    name = parts[0].lower().strip()
    positional = [p for p in parts[1:] if "=" not in p]
    if name not in KEEP_TEMPLATES or not positional:
        return ""
    value = positional[0] if name == "cid" else positional[-1]
    value = re.sub(r"^(.*) Vol (\d+) (\d+)$", r"\1 Vol \2 #\3", value)
    return EARTH_SUFFIX.sub("", value)


def clean(text: str) -> str:
    if not text:
        return ""
    t = re.sub(r"<!--.*?-->", "", text, flags=re.S)
    t = re.sub(r"<ref[^>]*/>", "", t)
    t = re.sub(r"<ref[^>]*>.*?</ref>", "", t, flags=re.S)
    t = re.sub(r"<br\s*/?>", "\n", t)
    t = re.sub(r"<gallery.*?</gallery>", "", t, flags=re.S | re.I)
    t = re.sub(r"<[^>]+>", "", t)
    for _ in range(6):
        new = re.sub(r"\{\{([^{}]*)\}\}", lambda m: _template_text(m.group(1)), t)
        if new == t:
            break
        t = new
    t = re.sub(r"\[\[(?:File|Image|Category|Immagine|Categoria):[^\[\]]*(?:\[\[[^\]]*\]\][^\[\]]*)*\]\]", "", t, flags=re.I)
    t = re.sub(r"\[\[[^\]|]*\|([^\]]*)\]\]", r"\1", t)
    t = re.sub(r"\[\[([^\]]*)\]\]", lambda m: EARTH_SUFFIX.sub("", m.group(1)), t)
    t = re.sub(r"\[https?://\S+\s+([^\]]+)\]", r"\1", t)
    t = re.sub(r"\[https?://\S+\]", "", t)
    t = t.replace("'''", "").replace("''", "")
    t = re.sub(r"^=+\s*(.*?)\s*=+\s*$", r"\n\1\n", t, flags=re.M)
    t = re.sub(r"^[*#:;]+\s*", "• ", t, flags=re.M)
    t = re.sub(r"[ \t]+", " ", t)
    t = re.sub(r"\n{3,}", "\n\n", t)
    return t.strip()


def first_paragraphs(text: str, limit: int) -> str:
    out, total = [], 0
    for para in [p.strip() for p in text.split("\n\n") if p.strip()]:
        if len(para) < 40 and not out:
            continue  # titoletti iniziali
        out.append(para)
        total += len(para)
        if total >= limit:
            break
    joined = "\n\n".join(out)
    return joined if len(joined) <= limit * 1.4 else joined[: int(limit * 1.4)].rsplit(" ", 1)[0] + "…"


def short(value: str, limit: int = 180) -> str:
    value = " ".join(clean(value).split())
    return value if len(value) <= limit else value[:limit].rsplit(" ", 1)[0] + "…"


def split_list(value: str, limit: int = 8) -> list[str]:
    items = [i.strip(" •.") for i in re.split(r"[;,\n]| formerly | formerly,", clean(value)) if i.strip(" •.")]
    seen, out = set(), []
    for item in items:
        key = item.lower()
        if key in seen or len(item) > 60:
            continue
        seen.add(key)
        out.append(item)
    return out[:limit]


def parse_character(wikitext: str) -> dict | None:
    body = find_template(wikitext, "Marvel Database:Character Template")
    if body is None:
        return None
    p = template_params(body)
    history = ""
    for key in ("HistoryText", "History", "Overview"):
        if p.get(key):
            history = clean(p[key])
            break
    powers = clean(p.get("Powers", "")) or clean(p.get("Abilities", ""))
    return {
        "real_name": short(p.get("RealName", ""), 80),
        "current_alias": short(p.get("CurrentAlias", ""), 80),
        "aliases": split_list(p.get("Aliases", ""), 8),
        "affiliation": split_list(p.get("Affiliation", ""), 8),
        "base": short(p.get("BaseOfOperations", ""), 120),
        "creators": short(p.get("Creators", ""), 120),
        "first": short(p.get("First", ""), 120),
        "occupation": short(p.get("Occupation", ""), 120),
        "bio_en": first_paragraphs(history, 1100),
        "powers_en": first_paragraphs(powers, 600),
    }


# ---------------------------------------------------------------- fonti


def fetch_fandom(titles: list[str]) -> dict[str, dict]:
    """Titolo richiesto -> {title, wikitext}. Segue redirect e normalizzazioni."""
    found: dict[str, dict] = {}
    for start in range(0, len(titles), 40):
        chunk = titles[start : start + 40]
        params = {
            "action": "query",
            "prop": "revisions",
            "rvprop": "content",
            "rvslots": "main",
            "redirects": "1",
            "format": "json",
            "formatversion": "2",
            "titles": "|".join(chunk),
        }
        data = http_json(f"{FANDOM_API}?{urllib.parse.urlencode(params)}")
        query = data.get("query", {})
        mapping = {t: t for t in chunk}
        for step in ("normalized", "redirects"):
            for item in query.get(step, []):
                for req, cur in list(mapping.items()):
                    if cur == item["from"]:
                        mapping[req] = item["to"]
        pages = {pg["title"]: pg for pg in query.get("pages", [])}
        for req, final in mapping.items():
            page = pages.get(final)
            if not page or page.get("missing") or not page.get("revisions"):
                continue
            content = page["revisions"][0].get("slots", {}).get("main", {}).get("content", "")
            found[req] = {"title": final, "wikitext": content}
        time.sleep(1)
    return found


def comicvine_lookup(cache: JsonCache, key: str, character: dict) -> dict | None:
    cid = character["id"]
    if cid in cache.data:
        return cache.data[cid]
    if not key:
        return None
    english_alias = character.get("cv") or character["alias"] or character["name"]
    params = {
        "api_key": key,
        "format": "json",
        "resources": "character",
        "query": english_alias,
        "field_list": "id,name,real_name,image,publisher,site_detail_url,count_of_issue_appearances",
        "limit": 10,
    }
    try:
        data = http_json(f"{COMICVINE_API}/search/?{urllib.parse.urlencode(params)}")
    except Exception as err:  # noqa: BLE001
        print(f"Comic Vine: {cid} non riuscito ({err})")
        return None
    time.sleep(1.1)
    best = None
    real = character["name"].lower()
    for item in data.get("results", []):
        publisher = (item.get("publisher") or {}).get("name", "")
        if publisher != "Marvel":
            continue
        score = (item.get("count_of_issue_appearances") or 0)
        if (item.get("real_name") or "").lower() == real:
            score += 100000
        if best is None or score > best[0]:
            best = (score, item)
    result = None
    if best:
        item = best[1]
        image = item.get("image") or {}
        result = {
            "image": image.get("medium_url") or image.get("small_url"),
            "url": item.get("site_detail_url"),
            "name": item.get("name"),
        }
    cache.data[cid] = result
    return result


class Translator:
    def __init__(self, key: str, cache: JsonCache, budget: int = 160) -> None:
        self.key = key
        self.cache = cache
        self.budget = budget
        self.models = list(GEMINI_MODELS)

    def translate(self, name: str, bio: str, powers: str) -> dict | None:
        if not bio and not powers:
            return None
        digest = hashlib.sha1(f"{bio}\n{powers}".encode()).hexdigest()
        if digest in self.cache.data:
            return self.cache.data[digest]
        if not self.key or self.budget <= 0:
            return None
        prompt = (
            "Sei il redattore di un'enciclopedia italiana dei fumetti Marvel. "
            f"Personaggio: {name}.\n"
            "Riscrivi in italiano naturale, senza inventare nulla:\n"
            "1) 'bio': un riassunto della biografia in massimo 130 parole;\n"
            "2) 'poteri': un elenco di massimo 6 poteri o abilità, ognuno di poche parole.\n"
            "Lascia i nomi propri e i nomi in codice come nell'originale. "
            'Rispondi solo con JSON: {"bio": "...", "poteri": ["..."]}.\n\n'
            f"BIOGRAFIA:\n{bio}\n\nPOTERI:\n{powers}"
        )
        body = {
            "contents": [{"parts": [{"text": prompt}]}],
            "generationConfig": {"responseMimeType": "application/json", "temperature": 0.3},
        }
        while self.models:
            model = self.models[0]
            try:
                data = http_json(GEMINI_API.format(model=model), headers={"x-goog-api-key": self.key}, body=body)
                text = data["candidates"][0]["content"]["parts"][0]["text"]
                parsed = json.loads(text)
                result = {"bio": str(parsed.get("bio", "")).strip(), "powers": [str(x).strip() for x in parsed.get("poteri", [])][:6]}
                self.cache.data[digest] = result
                self.budget -= 1
                time.sleep(4.5)  # piano gratuito: poche richieste al minuto
                return result
            except urllib.error.HTTPError as err:
                if err.code == 404:
                    print(f"Gemini: modello {model} non disponibile, provo il successivo")
                    self.models.pop(0)
                    continue
                print(f"Gemini: errore {err.code} per {name}")
                return None
            except Exception as err:  # noqa: BLE001
                print(f"Gemini: risposta non valida per {name} ({err})")
                return None
        return None


def screen_credits(tmdb: Tmdb | None, works: list[dict]) -> dict[str, list[dict]]:
    """work_id -> [{actor, character}]"""
    result: dict[str, list[dict]] = {}
    if tmdb is None:
        return result
    for w in works:
        try:
            if w["type"] == "movie":
                cast = tmdb.get(f"/movie/{w['tmdb_id']}/credits", language="en-US").get("cast", [])
                entries = [{"actor": c.get("name", ""), "character": c.get("character") or ""} for c in cast[:40]]
            else:
                cast = tmdb.get(f"/tv/{w['tmdb_id']}/aggregate_credits", language="en-US").get("cast", [])
                entries = []
                for c in cast[:40]:
                    for role in c.get("roles") or []:
                        entries.append({"actor": c.get("name", ""), "character": role.get("character") or ""})
            result[w["id"]] = entries
        except Exception as err:  # noqa: BLE001
            print(f"Crediti TMDB non letti per {w['title']}: {err}")
    return result


def match_screen(character: dict, works: list[dict], credits: dict[str, list[dict]]) -> list[dict]:
    patterns = [re.compile(rf"(?<![\w']){re.escape(p)}(?![\w'])", re.I) for p in character.get("screen", [])]
    out = []
    for w in works:
        for entry in credits.get(w["id"], []):
            if any(p.search(entry["character"]) for p in patterns):
                out.append({
                    "work_id": w["id"],
                    "title": w["title"],
                    "date": w.get("date"),
                    "actor": entry["actor"],
                    "as": entry["character"],
                    "mcu": bool(w.get("mcu")),
                })
                break
    return sorted(out, key=lambda x: x.get("date") or "9999")


# ---------------------------------------------------------------- main


def write_meta(out: Path) -> None:
    files = {}
    for path in sorted(out.rglob("*.json")):
        rel = path.relative_to(out).as_posix()
        if rel == "meta.json":
            continue
        files[rel] = hashlib.sha256(path.read_bytes()).hexdigest()[:16]
    generated = dt.datetime.now(dt.timezone.utc).isoformat(timespec="seconds")
    write_json(out / "meta.json", {"generated": generated, "schema": 1, "files": files})


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", default="site")
    args = parser.parse_args()
    out = ROOT / args.out

    seeds = json.loads((ROOT / "importer" / "characters.json").read_text(encoding="utf-8"))
    works_path = out / "screen" / "works.json"
    works = json.loads(works_path.read_text(encoding="utf-8"))["works"] if works_path.exists() else []

    token = os.environ.get("TMDB_TOKEN", "").strip()
    tmdb = Tmdb(token) if token else None
    cv_cache = JsonCache("comicvine")
    tr_cache = JsonCache("translations")
    translator = Translator(os.environ.get("GEMINI_API_KEY", "").strip(), tr_cache)
    cv_key = os.environ.get("COMICVINE_API_KEY", "").strip()

    titles = []
    for s in seeds:
        titles += [t for t in (s.get("616"), s.get("mcu")) if t]
    pages = fetch_fandom(titles)
    print(f"Marvel Database: {len(pages)} pagine su {len(titles)}")

    credits = screen_credits(tmdb, works)
    index = []
    for s in seeds:
        versions = {}
        for key in ("616", "mcu"):
            title = s.get(key)
            page = pages.get(title) if title else None
            if not page:
                continue
            parsed = parse_character(page["wikitext"])
            if not parsed:
                continue
            it = translator.translate(s["name"], parsed["bio_en"], parsed["powers_en"])
            parsed["bio_it"] = (it or {}).get("bio", "")
            parsed["powers_it"] = (it or {}).get("powers", [])
            parsed["reality"] = REALITY_LABELS[key] if not (key == "616" and "Earth-1610" in page["title"]) else "Terra-1610 (Ultimate)"
            parsed["page"] = FANDOM_PAGE + urllib.parse.quote(page["title"].replace(" ", "_"))
            versions[key] = parsed
        cv = comicvine_lookup(cv_cache, cv_key, s)
        screen = match_screen(s, works, credits)
        detail = {
            "id": s["id"],
            "name": s["name"],
            "alias": s["alias"],
            "image": (cv or {}).get("image"),
            "comicvine_url": (cv or {}).get("url"),
            "versions": versions,
            "screen": screen,
        }
        write_json(out / "characters" / f"{s['id']}.json", detail)
        index.append({
            "id": s["id"],
            "name": s["name"],
            "alias": s["alias"],
            "image": detail["image"],
            "realities": list(versions.keys()),
            "screen": [x["work_id"] for x in screen],
        })
        if not versions:
            print(f"Nessuna pagina trovata per {s['name']}")

    generated = dt.datetime.now(dt.timezone.utc).isoformat(timespec="seconds")
    write_json(out / "characters" / "index.json", {"generated": generated, "characters": index})
    cv_cache.save()
    tr_cache.save()
    write_meta(out)
    print(f"Personaggi: {len(index)}, tradotti in cache: {len(tr_cache.data)}")


if __name__ == "__main__":
    main()
