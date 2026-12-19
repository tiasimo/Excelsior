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


def main() -> None:
    key = os.environ.get("GEMINI_API_KEY", "").strip()
    if not key:
        print("Nessuna GEMINI_API_KEY: salto la traduzione automatica")
        return
    tr = JsonCache("translations")
    load_manual(tr)
    todo = pending(tr)
    print(f"Schede da tradurre: {len(todo)}")
    models = list(GEMINI_MODELS)
    start = time.time()
    requests = done = 0
    i = 0
    while i < len(todo) and models and requests < MAX_REQUESTS and (time.time() - start) < MAX_MINUTES * 60:
        chunk = todo[i : i + BATCH]
        payload = [{"k": c["k"], "nome": c["nome"], "testo": c["testo"], "poteri": c["poteri"]} for c in chunk]
        body = {
            "contents": [{"parts": [{"text": PROMPT + json.dumps(payload, ensure_ascii=False)}]}],
            "generationConfig": {"responseMimeType": "application/json", "temperature": 0.3},
        }
        model = models[0]
        try:
            data = http_json(GEMINI_API.format(model=model), headers={"x-goog-api-key": key}, body=body, retries=2)
            requests += 1
            text = data["candidates"][0]["content"]["parts"][0]["text"]
            result = json.loads(text)
            if isinstance(result, dict):
                result = result.get("schede") or result.get("items") or []
            wanted = {c["k"] for c in chunk}
            for r in result:
                k = r.get("k")
                bio = str(r.get("bio", "")).strip()
                if k in wanted and bio:
                    powers = [str(p).strip() for p in (r.get("poteri") or []) if str(p).strip()][:8]
                    tr.data[k] = {"bio": bio, "powers": powers, "v": PROMPT_VERSION}
                    done += 1
            i += BATCH
        except urllib.error.HTTPError as err:
            if err.code in (404, 429):
                reason = "non disponibile" if err.code == 404 else "quota finita"
                print(f"Gemini {model}: {reason}, passo al modello successivo")
                models.pop(0)
                continue
            print(f"Gemini {model}: errore {err.code}, salto un gruppo")
            i += BATCH
        except Exception as err:  # noqa: BLE001
            print(f"Gemini {model}: risposta non valida ({err}), salto un gruppo")
            requests += 1
            i += BATCH
        if requests % 20 == 0:
            tr.save()
            print(f"  …{done} schede tradotte con {requests} richieste")
        time.sleep(PAUSE)
    tr.save()
    print(f"Tradotte {done} schede con {requests} richieste; in cache: {len(tr.data)}")


if __name__ == "__main__":
    main()
