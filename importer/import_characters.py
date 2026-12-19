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

ROOT = Path(__file__).resolve().parent.parent
CACHE = ROOT / "cache"
USER_AGENT = "ExcelsiorImporter/0.3 (app personale non commerciale; github.com/tiasimo/Excelsior)"
FANDOM_API = "https://marvel.fandom.com/api.php"
FANDOM_PAGE = "https://marvel.fandom.com/wiki/"
IMAGE_PREFIX = "https://static.wikia.nocookie.net/marveldatabase/images/"
TEMPLATES = ["Marvel Database:Character Template", "Template:Marvel Database:Character Template"]
GEMINI_API = "https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent"
GEMINI_MODELS = [m for m in [os.environ.get("GEMINI_MODEL"), "gemini-2.5-flash-lite", "gemini-flash-lite-latest"] if m]

# Realta' importate: codice della wiki -> (chiave, etichetta)
KNOWN_REALITIES = {
    "Earth-616": ("616", "Terra-616"),
    "Earth-199999": ("mcu", "MCU · Terra-199999"),
    "Earth-1610": ("1610", "Ultimate · Terra-1610"),
}
REALITY_ORDER = ["616", "mcu", "1610"]
TITLE_RE = re.compile(r"^(.*) \((Earth-[^)]+)\)$")


def realities() -> dict[str, tuple[str, str]]:
    extra = [r.strip() for r in os.environ.get("REALITIES", "").split(",") if r.strip()]
    result = dict(KNOWN_REALITIES)
    for code in extra:
        if code not in result:
            result[code] = (code.replace("Earth-", "").lower(), code.replace("Earth-", "Terra-"))
    return result


# ---------------------------------------------------------------- rete


def http_json(url: str, headers: dict | None = None, body: dict | None = None, retries: int = 4) -> dict:
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(url, data=data, headers={"User-Agent": USER_AGENT, "Accept": "application/json", **(headers or {})})
    if data is not None:
        req.add_header("Content-Type", "application/json")
    last: Exception | None = None
    for attempt in range(retries):
        try:
            with urllib.request.urlopen(req, timeout=90) as resp:
                return json.load(resp)
        except urllib.error.HTTPError as err:
            last = err
            if err.code in (500, 502, 503, 504) or (err.code == 429 and "generativelanguage" not in url):
                time.sleep(5 * (attempt + 1))
                continue
            raise
        except (urllib.error.URLError, TimeoutError) as err:
            last = err
            time.sleep(5 * (attempt + 1))
    raise RuntimeError(f"Richiesta fallita: {url.split('?')[0]} ({last})")


def fandom(params: dict) -> dict:
    base = {"format": "json", "formatversion": "2"}
    data = http_json(f"{FANDOM_API}?{urllib.parse.urlencode({**base, **params})}")
    time.sleep(0.7)
    return data


class JsonCache:
    def __init__(self, name: str) -> None:
        self.path = CACHE / f"{name}.json"
        self.data: dict = json.loads(self.path.read_text(encoding="utf-8")) if self.path.exists() else {}

    def save(self) -> None:
        self.path.parent.mkdir(parents=True, exist_ok=True)
        tmp = self.path.with_suffix(".tmp")
        tmp.write_text(json.dumps(self.data, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
        tmp.replace(self.path)


# ---------------------------------------------------------------- elenco pagine


def list_pages(wanted: dict[str, tuple[str, str]]) -> dict[str, dict]:
    """Titolo -> {revid, length} per tutte le pagine personaggio delle realta' scelte."""
    for template in TEMPLATES:
        pages: dict[str, dict] = {}
        params = {
            "action": "query",
            "generator": "embeddedin",
            "geititle": template,
            "geinamespace": "0",
            "geilimit": "500",
            "prop": "info",
        }
        cont: dict = {}
        calls = 0
        while True:
            data = fandom({**params, **cont})
            calls += 1
            for pg in data.get("query", {}).get("pages", []):
                m = TITLE_RE.match(pg.get("title", ""))
                if m and m.group(2) in wanted:
                    pages[pg["title"]] = {"revid": pg.get("lastrevid"), "length": pg.get("length", 0)}
            if "continue" not in data:
                break
            cont = data["continue"]
            if calls % 20 == 0:
                print(f"  …{calls * 500} pagine lette, {len(pages)} nelle realta' scelte")
        if len(pages) > int(os.environ.get('MIN_PAGES', '100')):
            print(f"Modello «{template}»: {len(pages)} pagine personaggio")
            return pages
        print(f"Modello «{template}»: troppo poche pagine ({len(pages)}), provo il successivo")
    sys.exit("Non riesco a elencare i personaggi del Marvel Database.")


def fetch_pages(titles: list[str], cache: JsonCache, info: dict[str, dict]) -> int:
    """Scarica e analizza le pagine indicate, 50 alla volta."""
    done = 0
    for start in range(0, len(titles), 50):
        chunk = titles[start : start + 50]
        try:
            data = fandom({
                "action": "query",
                "prop": "revisions|pageimages",
                "rvprop": "content|ids",
                "rvslots": "main",
                "piprop": "thumbnail",
                "pithumbsize": "400",
                "pilimit": "50",
                "titles": "|".join(chunk),
            })
        except Exception as err:  # noqa: BLE001
            print(f"  blocco saltato ({err}); riprovo alla prossima esecuzione")
            continue
        for pg in data.get("query", {}).get("pages", []):
            title = pg.get("title")
            revs = pg.get("revisions") or []
            if not title or not revs:
                continue
            content = revs[0].get("slots", {}).get("main", {}).get("content", "")
            parsed = parse_character(content)
            thumb = (pg.get("thumbnail") or {}).get("source", "")
            image = ""
            if thumb.startswith(IMAGE_PREFIX):
                image = thumb[len(IMAGE_PREFIX):].split("/revision/")[0]
            cache.data[title] = {
                "revid": revs[0].get("revid"),
                "length": info.get(title, {}).get("length", len(content)),
                "data": parsed,
                "image": image,
            }
            done += 1
        if (start // 50) % 40 == 39:
            cache.save()
            print(f"  …scaricate {start + len(chunk)} di {len(titles)}")
    cache.save()
    return done


# ---------------------------------------------------------------- traduzione


class Translator:
    def __init__(self, key: str, cache: JsonCache, budget: int) -> None:
        self.key = key
        self.cache = cache
        self.budget = budget
        self.models = list(GEMINI_MODELS)
        self.done = 0

    @staticmethod
    def digest(bio: str, powers: str) -> str:
        return hashlib.sha1(f"{bio}\n{powers}".encode()).hexdigest()

    def translate(self, name: str, bio: str, powers: str) -> dict | None:
        if not bio and not powers:
            return None
        hit = self.cache.data.get(self.digest(bio, powers))
        if hit is not None:
            return hit
        if not self.key or self.budget <= 0 or not self.models:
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
                data = http_json(GEMINI_API.format(model=model), headers={"x-goog-api-key": self.key}, body=body, retries=2)
                parsed = json.loads(data["candidates"][0]["content"]["parts"][0]["text"])
                result = {
                    "bio": str(parsed.get("bio", "")).strip(),
                    "powers": [str(x).strip() for x in parsed.get("poteri", []) if str(x).strip()][:6],
                }
                self.cache.data[self.digest(bio, powers)] = result
                self.budget -= 1
                self.done += 1
                if self.done % 25 == 0:
                    self.cache.save()
                time.sleep(4.2)  # piano gratuito: poche richieste al minuto
                return result
            except urllib.error.HTTPError as err:
                if err.code == 404:
                    print(f"Gemini: modello {model} non disponibile, provo il successivo")
                    self.models.pop(0)
                    continue
                if err.code == 429:
                    print("Gemini: quota finita per oggi, riprendo alla prossima esecuzione")
                    self.budget = 0
                    return None
                print(f"Gemini: errore {err.code} per {name}")
                return None
            except Exception as err:  # noqa: BLE001
                print(f"Gemini: risposta non valida per {name} ({err})")
                return None
        return None


# ---------------------------------------------------------------- identita'


def slugify(text: str) -> str:
    text = unicodedata.normalize("NFKD", text).encode("ascii", "ignore").decode()
    text = re.sub(r"[^a-zA-Z0-9]+", "-", text).strip("-").lower()
    return text or "senza-nome"


def norm(text: str) -> str:
    text = unicodedata.normalize("NFKD", text).encode("ascii", "ignore").decode().lower()
    return re.sub(r"\s+", " ", re.sub(r"[^a-z0-9' ]+", " ", text)).strip()


def shard(char_id: str) -> str:
    first = char_id[:1]
    return first if first.isalnum() else "_"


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
        if key in ident["versions"]:
            continue
        version = dict(entry["data"])
        version["reality"] = label
        version["page"] = FANDOM_PAGE + urllib.parse.quote(title.replace(" ", "_"))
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

    page_cache = JsonCache("pages")
    tr_cache = JsonCache("translations")

    # 1-2. elenco e scaricamento incrementale
    pages = list_pages(wanted)
    stale = [t for t, info in pages.items() if page_cache.data.get(t, {}).get("revid") != info["revid"]]
    stale.sort(key=lambda t: -pages[t].get("length", 0))
    print(f"Da aggiornare: {len(stale)} pagine (massimo {max_fetch} per esecuzione)")
    fetched = fetch_pages(stale[:max_fetch], page_cache, pages)
    print(f"Scaricate: {fetched}")
    for title in list(page_cache.data):
        if title not in pages:
            del page_cache.data[title]  # pagina cancellata o spostata sulla wiki
    page_cache.save()

    # 3. identita'
    identities = build_identities(pages, page_cache, seeds, wanted)
    ranked = sorted(identities.values(), key=lambda i: (0 if i["seed"] else 1, -i["score"]))
    print(f"Personaggi: {len(identities)} (versioni: {sum(len(i['versions']) for i in identities.values())})")

    # 4. traduzioni, dai piu' importanti
    translator = Translator(os.environ.get("GEMINI_API_KEY", "").strip(), tr_cache, budget)
    for ident in ranked:
        for key in ident["order"]:
            v = ident["versions"][key]
            it = translator.translate(ident["alias"] or ident["name"], v.get("bio_en", ""), v.get("powers_en", ""))
            v["bio_it"] = (it or {}).get("bio", "")
            v["powers_it"] = (it or {}).get("powers", [])
    tr_cache.save()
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
    write_meta(out)
    print(f"Scritti {len(rows)} personaggi")


if __name__ == "__main__":
    main()
