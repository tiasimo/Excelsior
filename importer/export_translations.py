#!/usr/bin/env python3
"""Prepara i lotti da tradurre con Gemini (app) e aggiorna meta.json.

Legge le schede ancora in inglese raccolte dagli importatori (cache/needs-*.json),
toglie quelle gia' tradotte e scrive in site/traduzioni/ dei lotti da 50 schede,
dalle piu' importanti. Le traduzioni tornano nel repository in traduzioni/fatte/.
"""

from __future__ import annotations

import argparse
import datetime as dt
import hashlib
import json
import os
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from common import CACHE, JsonCache, load_manual  # noqa: E402
from import_screen import write_json  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
BATCH = int(os.environ.get("BATCH_SIZE", "50"))
BATCHES = int(os.environ.get("BATCHES", "40"))

PROMPT = """Ti allego un file JSON con delle schede dell'enciclopedia Marvel in inglese.
Per ogni scheda in "schede":
- scrivi in "bio" un riassunto in italiano naturale del campo "testo", al massimo 130 parole, senza inventare nulla;
- se il campo "poteri" non è vuoto, scrivi in "poteri" un elenco di massimo 6 voci;
- copia "k" esattamente com'è.

Regole di traduzione:
- I nomi propri restano in originale: personaggi, alias e nomi in codice, team e organizzazioni, luoghi, città,
  pianeti, dimensioni, oggetti, veicoli e specie (es. Peter Parker, Spider-Man, Avengers, Latveria, New York, Mjolnir, Skrull).
- Poteri e abilità: nome originale seguito dalla traduzione italiana tra parentesi,
  es. "Superhuman Strength (forza sovrumana)".
- Titoli di fumetti, film e serie TV: usa il titolo con cui sono usciti in Italia;
  se non sei sicuro del titolo italiano, lascia quello originale.

Rispondi SOLO con un JSON valido, senza commenti, in questo formato:
[{"k": "...", "bio": "...", "poteri": ["...", "..."]}]
Se la risposta è troppo lunga, fermati a una scheda completa e scrivi "CONTINUA": ti dirò di proseguire.
"""


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", default="site")
    args = parser.parse_args()
    out = ROOT / args.out

    tr = JsonCache("translations")
    load_manual(tr)
    items: dict[str, dict] = {}
    for path in sorted(CACHE.glob("needs-*.json")):
        for item in json.loads(path.read_text(encoding="utf-8")):
            key = item.get("k")
            if key and (key not in items or item.get("score", 0) > items[key].get("score", 0)):
                items[key] = item
    per_type: dict[str, list[int]] = {}
    for item in items.values():
        counts = per_type.setdefault(item.get("tipo", "altro"), [0, 0])
        counts[1] += 1
        if item["k"] in tr.data:
            counts[0] += 1
    ordered = sorted((i for i in items.values() if i["k"] not in tr.data), key=lambda i: -i.get("score", 0))
    translated = len(items) - len(ordered)
    folder = out / "traduzioni"
    folder.mkdir(parents=True, exist_ok=True)
    lots = []
    for n in range(min(BATCHES, (len(ordered) + BATCH - 1) // BATCH)):
        chunk = ordered[n * BATCH : (n + 1) * BATCH]
        name = f"lotto-{n + 1:03d}.json"
        write_json(folder / name, {
            "istruzioni": "Vedi ISTRUZIONI.txt",
            "schede": [{"k": i["k"], "nome": i["nome"], "tipo": i["tipo"], "testo": i["testo"], "poteri": i["poteri"]} for i in chunk],
        })
        lots.append({"file": name, "schede": len(chunk), "primo": chunk[0]["nome"] if chunk else ""})
    (folder / "ISTRUZIONI.txt").write_text(PROMPT, encoding="utf-8")
    generated = dt.datetime.now(dt.timezone.utc).isoformat(timespec="seconds")
    progress = JsonCache("progress").data
    write_json(folder / "index.json", {
        "generated": generated,
        "da_tradurre": len(ordered),
        "tradotte": translated,
        "totale": len(items),
        "percentuale": round(100 * translated / len(items), 1) if items else 0,
        "per_tipo": per_type,
        "importazione": progress,
        "lotti": lots,
    })
    print(f"Tradotte {translated} su {len(items)}; pubblicati {len(lots)} lotti")

    # meta.json con tutti gli indici
    files = {}
    patterns = ["*.json", "screen/*.json", "characters/index.json", "characters/screen.json",
                "wiki/sezioni.json", "wiki/*/index.json", "albi/serie.json", "traduzioni/index.json"]
    for pattern in patterns:
        for path in sorted(out.glob(pattern)):
            if path.name != "meta.json":
                files[path.relative_to(out).as_posix()] = hashlib.sha256(path.read_bytes()).hexdigest()[:16]
    write_json(out / "meta.json", {"generated": generated, "schema": 3, "files": files})


if __name__ == "__main__":
    main()
