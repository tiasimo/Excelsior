"""Funzioni comuni agli importatori del Marvel Database."""

from __future__ import annotations

import hashlib
import json
import os
import re
import time
import unicodedata
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path
from typing import Callable

ROOT = Path(__file__).resolve().parent.parent
CACHE = ROOT / "cache"
MANUAL_DIR = ROOT / "traduzioni" / "fatte"
USER_AGENT = "ExcelsiorImporter/0.4 (app personale non commerciale; github.com/tiasimo/Excelsior)"
FANDOM_API = "https://marvel.fandom.com/api.php"
FANDOM_PAGE = "https://marvel.fandom.com/wiki/"
IMAGE_PREFIX = "https://static.wikia.nocookie.net/marveldatabase/images/"
GEMINI_API = "https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent"
GEMINI_MODELS = [m for m in [os.environ.get("GEMINI_MODEL"), "gemini-flash-lite-latest", "gemini-flash-latest"] if m]


def http_json(url: str, headers: dict | None = None, body: dict | None = None, retries: int = 4) -> dict:
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(url, data=data, headers={"User-Agent": USER_AGENT, "Accept": "application/json", **(headers or {})})
    if data is not None:
        req.add_header("Content-Type", "application/json")
    last: Exception | None = None
    for attempt in range(retries):
        try:
            with urllib.request.urlopen(req, timeout=90) as resp:
                raw = resp.read()
                try:
                    return json.loads(raw)
                except json.JSONDecodeError:
                    raise ValueError(f"risposta HTTP {resp.status} non JSON: {raw[:150]!r}") from None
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



def page_url(title: str) -> str:
    return FANDOM_PAGE + urllib.parse.quote(title.replace(" ", "_"))


def list_embedding(templates: list[str], keep: Callable[[str], bool], minimum: int = 20) -> dict[str, dict]:
    """Titolo -> {revid, length} di tutte le pagine che usano uno dei modelli indicati."""
    for template in templates:
        pages: dict[str, dict] = {}
        params = {"action": "query", "generator": "embeddedin", "geititle": template,
                  "geinamespace": "0", "geilimit": "500", "prop": "info"}
        cont: dict = {}
        calls = 0
        while True:
            data = fandom({**params, **cont})
            calls += 1
            for pg in data.get("query", {}).get("pages", []):
                title = pg.get("title", "")
                if title and keep(title):
                    pages[title] = {"revid": pg.get("lastrevid"), "length": pg.get("length", 0)}
            if "continue" not in data:
                break
            cont = data["continue"]
            if calls % 40 == 0:
                print(f"  …{calls * 500} pagine lette, {len(pages)} tenute")
        if len(pages) >= int(os.environ.get("MIN_PAGES", str(minimum))):
            print(f"Modello «{template}»: {len(pages)} pagine")
            return pages
        print(f"Modello «{template}»: {len(pages)} pagine, provo il nome successivo")
    return {}


def fetch_parsed(titles: list[str], cache: "JsonCache", info: dict[str, dict], parse: Callable[[str, str], dict | None]) -> int:
    """Scarica le pagine 50 alla volta e salva in cache il risultato di parse(titolo, wikitext)."""
    done = 0
    for start in range(0, len(titles), 50):
        chunk = titles[start : start + 50]
        try:
            data = fandom({
                "action": "query", "prop": "revisions|pageimages", "rvprop": "content|ids", "rvslots": "main",
                "piprop": "thumbnail", "pithumbsize": "400", "pilimit": "50", "titles": "|".join(chunk),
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
            thumb = (pg.get("thumbnail") or {}).get("source", "")
            image = thumb[len(IMAGE_PREFIX):].split("/revision/")[0] if thumb.startswith(IMAGE_PREFIX) else ""
            cache.data[title] = {
                "revid": revs[0].get("revid"),
                "length": info.get(title, {}).get("length", len(content)),
                "data": parse(title, content),
                "image": image,
            }
            done += 1
        if (start // 50) % 40 == 39:
            cache.save()
            print(f"  …scaricate {start + len(chunk)} di {len(titles)}")
    cache.save()
    return done


def refresh(name: str, templates: list[str], keep: Callable[[str], bool], parse: Callable[[str, str], dict | None], max_fetch: int) -> tuple[dict[str, dict], "JsonCache"]:
    """Elenca, scarica solo le pagine cambiate e restituisce (elenco, cache)."""
    cache = JsonCache(f"pages-{name}")
    pages = list_embedding(templates, keep)
    if not pages:
        print(f"{name}: nessuna pagina trovata, uso solo la cache")
        pages = {t: {"revid": v.get("revid"), "length": v.get("length", 0)} for t, v in cache.data.items()}
        return pages, cache
    stale = [t for t, i in pages.items() if cache.data.get(t, {}).get("revid") != i["revid"]]
    stale.sort(key=lambda t: -pages[t].get("length", 0))
    print(f"{name}: {len(pages)} pagine, da aggiornare {len(stale)} (massimo {max_fetch})")
    fetch_parsed(stale[:max_fetch], cache, pages, parse)
    for title in list(cache.data):
        if title not in pages:
            del cache.data[title]
    cache.save()
    progress = JsonCache("progress")
    progress.data[name] = {"totale": len(pages), "importate": sum(1 for t in pages if t in cache.data)}
    progress.save()
    return pages, cache


def digest(text: str, powers: str = "") -> str:
    return hashlib.sha1(f"{text}\n{powers}".encode()).hexdigest()


def repair_quotes(raw: str) -> str:
    """Sostituisce con « » le virgolette dentro i testi (errore frequente delle risposte di Gemini)."""
    lines = []
    for line in raw.split("\n"):
        m = re.match(r'^(\s*"(?:bio|testo)":\s*")(.*)(",?\s*)$', line)
        if m and '"' in m.group(2):
            inner, out, opening = m.group(2), [], True
            for ch in inner:
                if ch == '"':
                    out.append("«" if opening else "»")
                    opening = not opening
                else:
                    out.append(ch)
            line = m.group(1) + "".join(out) + m.group(3)
        lines.append(line)
    return "\n".join(lines)


def load_manual(cache: "JsonCache") -> int:
    """Carica le traduzioni fatte a mano (traduzioni/fatte/*.json) nella cache."""
    count = 0
    for path in sorted(MANUAL_DIR.glob("*.json")):
        raw = path.read_text(encoding="utf-8")
        try:
            items = json.loads(raw)
        except json.JSONDecodeError:
            try:
                items = json.loads(repair_quotes(raw))
            except json.JSONDecodeError as err:
                print(f"Traduzioni: {path.name} non è un JSON valido ({err})")
                continue
        if isinstance(items, dict):
            items = items.get("schede") or items.get("items") or []
        for item in items:
            key = item.get("k")
            bio = str(item.get("bio") or item.get("testo") or "").strip()
            if not key or not bio:
                continue
            powers = item.get("poteri") or []
            cache.data[key] = {"bio": bio, "powers": [str(p).strip() for p in powers if str(p).strip()][:8], "manual": True}
            count += 1
    return count


TRANSLATION_RULES = (
    "Regole di traduzione:\n"
    "- I nomi propri restano in originale: personaggi, alias e nomi in codice, team e organizzazioni, "
    "luoghi, città, pianeti, dimensioni, oggetti, veicoli e specie (es. Peter Parker, Spider-Man, Avengers, "
    "Latveria, New York, Mjolnir, Skrull).\n"
    "- Poteri e abilità: scrivi il nome originale seguito dalla traduzione italiana tra parentesi, "
    "es. \"Superhuman Strength (forza sovrumana)\".\n"
    "- Titoli di fumetti, film e serie TV: usa il titolo con cui sono usciti in Italia; "
    "se non sei sicuro del titolo italiano, lascia quello originale.\n"
)
PROMPT_VERSION = 2


class Translator:
    def __init__(self, key: str, cache: JsonCache, budget: int) -> None:
        self.key = key
        self.cache = cache
        self.budget = budget
        self.models = list(GEMINI_MODELS)
        self.done = 0

    def translate(self, name: str, bio: str, powers: str) -> dict | None:
        if not bio and not powers:
            return None
        hit = self.cache.data.get(digest(bio, powers))
        fresh = hit is not None and (hit.get("manual") or hit.get("v", 1) >= PROMPT_VERSION)
        if fresh:
            return hit
        if hit is not None and (not self.key or self.budget <= 0 or not self.models):
            return hit  # traduzione con le regole vecchie: la rifaccio quando c'e' quota
        if not self.key or self.budget <= 0 or not self.models:
            return None
        prompt = (
            "Sei il redattore di un'enciclopedia italiana dei fumetti Marvel. "
            f"Personaggio: {name}.\n"
            "Riscrivi in italiano naturale, senza inventare nulla:\n"
            "1) 'bio': un riassunto della biografia in massimo 130 parole;\n"
            "2) 'poteri': un elenco di massimo 6 poteri o abilità.\n"
            + TRANSLATION_RULES +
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
                result["v"] = PROMPT_VERSION
                self.cache.data[digest(bio, powers)] = result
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


