#!/usr/bin/env python3
"""Traduzione automatica delle schede con l'API di Gemini, a gruppi.

Il piano gratuito limita le richieste, non le schede: ogni richiesta contiene
BATCH_SIZE schede (15 di default), cosi' con la stessa quota se ne traducono molte di piu'.
Quando un modello finisce la quota si passa al successivo; quando finiscono tutti, ci si ferma
e si riprende al giro dopo. Lavora sulle schede raccolte dagli importatori al giro precedente
(cache/needs-*.json), dalle piu' importanti.
"""

from __future__ import annotations

import json
import os
import sys
import time
import urllib.error
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from common import (  # noqa: E402
    CACHE, GEMINI_API, GEMINI_MODELS, PROMPT_VERSION, TRANSLATION_RULES, JsonCache, http_json, load_manual,
)

BATCH = int(os.environ.get("TRANSLATE_BATCH", "15"))
MAX_REQUESTS = int(os.environ.get("TRANSLATE_REQUESTS", "1500"))
MAX_MINUTES = float(os.environ.get("TRANSLATE_MINUTES", "100"))
PAUSE = float(os.environ.get("TRANSLATE_PAUSE", "4.2"))

PROMPT = (
    "Sei il redattore di un'enciclopedia italiana dei fumetti Marvel. Ti passo un elenco JSON di schede in inglese.\n"
    "Per ogni scheda scrivi in 'bio' un riassunto in italiano naturale del campo 'testo' (massimo 130 parole, "
    "senza inventare nulla) e, se 'poteri' non è vuoto, in 'poteri' un elenco di massimo 6 voci.\n"
    + TRANSLATION_RULES
    + "Copia 'k' esattamente. Rispondi solo con un array JSON: "
    '[{"k": "...", "bio": "...", "poteri": ["..."]}], una voce per ogni scheda ricevuta.\n\nSCHEDE:\n'
)


def pending(tr: JsonCache) -> list[dict]:
    items: dict[str, dict] = {}
    for path in sorted(CACHE.glob("needs-*.json")):
        for item in json.loads(path.read_text(encoding="utf-8")):
            key = item.get("k")
            if not key:
                continue
            hit = tr.data.get(key)
            if hit and (hit.get("manual") or hit.get("v", 1) >= PROMPT_VERSION):
                continue
            if key not in items or item.get("score", 0) > items[key].get("score", 0):
                items[key] = item
    # prima le schede mai tradotte, poi quelle tradotte con le regole vecchie
    return sorted(items.values(), key=lambda i: (1 if tr.data.get(i["k"]) else 0, -i.get("score", 0)))


def loose_json(text: str):
    """Legge JSON anche se il modello lo racchiude in ```json ... ``` o aggiunge testo intorno."""
    t = (text or "").strip()
    if t.startswith("```"):
        t = t.split("\n", 1)[1] if "\n" in t else ""
        t = t.rsplit("```", 1)[0]
    try:
        return json.loads(t)
    except json.JSONDecodeError:
        starts = [i for i in (t.find("{"), t.find("[")) if i >= 0]
        if not starts:
            raise ValueError(f"nessun JSON nella risposta: {t[:150]!r}")
        start = min(starts)
        end = max(t.rfind("}"), t.rfind("]"))
        try:
            return json.loads(t[start : end + 1])
        except json.JSONDecodeError:
            raise ValueError(f"JSON non valido: {t[:150]!r}") from None


GITHUB_API = "https://models.github.ai/inference/chat/completions"
GITHUB_MODELS = [m.strip() for m in os.environ.get(
    "GITHUB_MODELS",
    "openai/gpt-4.1-mini,openai/gpt-4o-mini,meta/llama-3.3-70b-instruct,mistral-ai/mistral-small-2503,openai/gpt-4.1-nano",
).split(",") if m.strip()]
GITHUB_BATCH = int(os.environ.get("GITHUB_BATCH", "6"))  # limite gratuito: pochi token per richiesta


def ask_github(model: str, token: str, payload: list[dict]) -> list[dict]:
    body = {
        "model": model,
        "temperature": 0.3,
        "response_format": {"type": "json_object"},
        "messages": [
            {"role": "system", "content": "Rispondi solo con JSON valido."},
            {"role": "user", "content": PROMPT.replace(
                "Rispondi solo con un array JSON: ",
                'Rispondi solo con un oggetto JSON {"schede": [...]} dove ogni voce è ',
            ) + json.dumps(payload, ensure_ascii=False)},
        ],
    }
    data = http_json(GITHUB_API, headers={"Authorization": f"Bearer {token}"}, body=body, retries=2)
    result = loose_json(data["choices"][0]["message"].get("content") or "")
    return (result.get("schede") or result.get("items") or []) if isinstance(result, dict) else result


def ask_gemini(model: str, key: str, payload: list[dict]) -> list[dict]:
    body = {
        "contents": [{"parts": [{"text": PROMPT + json.dumps(payload, ensure_ascii=False)}]}],
        "generationConfig": {"responseMimeType": "application/json", "temperature": 0.3},
    }
    data = http_json(GEMINI_API.format(model=model), headers={"x-goog-api-key": key}, body=body, retries=2)
    result = loose_json(data["candidates"][0]["content"]["parts"][0]["text"])
    return (result.get("schede") or result.get("items") or []) if isinstance(result, dict) else result


def main() -> None:
    github_token = (os.environ.get("MODELS_TOKEN", "").strip() or os.environ.get("GITHUB_TOKEN", "").strip())
    gemini_key = os.environ.get("GEMINI_API_KEY", "").strip()
    providers = []  # (nome, funzione, credenziale, schede per richiesta)
    if github_token:
        providers += [(f"GitHub {m}", lambda p, m=m: ask_github(m, github_token, p), GITHUB_BATCH) for m in GITHUB_MODELS]
    if gemini_key:
        providers += [(f"Gemini {m}", lambda p, m=m: ask_gemini(m, gemini_key, p), BATCH) for m in GEMINI_MODELS]
    if not providers:
        print("Nessuna chiave: salto la traduzione automatica")
        return
    tr = JsonCache("translations")
    load_manual(tr)
    todo = pending(tr)
    print(f"Schede da tradurre: {len(todo)}")
    start = time.time()
    requests = done = failures = 0
    stats: dict[str, int] = {}
    i = 0
    while i < len(todo) and providers and requests < MAX_REQUESTS and (time.time() - start) < MAX_MINUTES * 60:
        name, ask, size = providers[0]
        chunk = todo[i : i + size]
        payload = [{"k": c["k"], "nome": c["nome"], "testo": c["testo"], "poteri": c["poteri"]} for c in chunk]
        try:
            result = ask(payload)
            requests += 1
            failures = 0
            wanted = {c["k"] for c in chunk}
            for r in result if isinstance(result, list) else []:
                k = r.get("k") if isinstance(r, dict) else None
                bio = str(r.get("bio", "")).strip() if k else ""
                if k in wanted and bio:
                    powers = [str(x).strip() for x in (r.get("poteri") or []) if str(x).strip()][:8]
                    tr.data[k] = {"bio": bio, "powers": powers, "v": PROMPT_VERSION}
                    done += 1
                    stats[name] = stats.get(name, 0) + 1
            i += size
        except urllib.error.HTTPError as err:
            if err.code in (400, 401, 403, 404, 413, 429):
                why = {429: "quota finita", 404: "modello non trovato", 413: "richiesta troppo grande"}.get(err.code, f"errore {err.code}")
                print(f"{name}: {why}, passo al successivo")
                providers.pop(0)
                continue
            failures += 1
            print(f"{name}: errore {err.code}")
        except Exception as err:  # noqa: BLE001
            failures += 1
            print(f"{name}: risposta non valida ({str(err)[:200]})")
            if "non JSON: b'OK" in str(err) and name.startswith("GitHub"):
                print("GitHub Models risponde solo «OK»: con il token del workflow non funziona. "
                      "Serve un token personale nel secret MODELS_TOKEN. Salto GitHub Models.")
                providers = [p for p in providers if not p[0].startswith("GitHub")]
                failures = 0
                continue
        if failures >= 3:
            print(f"{name}: troppi errori di fila, passo al successivo")
            providers.pop(0)
            failures = 0
        if requests and requests % 20 == 0:
            tr.save()
            print(f"  …{done} schede tradotte con {requests} richieste")
        time.sleep(PAUSE)
    tr.save()
    print(f"Tradotte {done} schede con {requests} richieste; per fornitore: {stats}; in cache: {len(tr.data)}")


if __name__ == "__main__":
    main()
