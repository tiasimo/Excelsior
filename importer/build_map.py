"""Mappa dei collegamenti dell'MCU: nodi (film e serie), frecce spiegate e domande chiave anti-spoiler.

Le spiegazioni arrivano dai lotti per Gemini Pro (traduzioni/mappa/da_fare -> traduzioni/mappa/fatte).
Senza spiegazioni il nodo mostra comunque la premessa di TMDB.
"""

from __future__ import annotations

import argparse
import datetime as dt
import json
import re
import shutil
from pathlib import Path

from common import ROOT
from import_screen import write_json

BATCH = 10
INFINITY_END = "2019-07-03"  # Spider-Man: Far From Home chiude la Saga dell'Infinito

PROMPT = """Sei un esperto del Marvel Cinematic Universe. Ti do un elenco di film e serie (JSON). Per OGNUNO scrivi in
italiano le informazioni per una mappa di studio dei collegamenti, rispettando gli spoiler.

Rispondi SOLO con un array JSON, un oggetto per titolo, con questa forma esatta:
[
  {
    "id": "<lo stesso id che ti ho dato>",
    "premessa": "2-3 frasi SENZA spoiler: la situazione all'inizio",
    "riassunto": "8-12 frasi: cosa succede davvero, finale compreso",
    "collegamenti": [
      {"da": "<id di un titolo PRECEDENTE preso da titoli_precedenti>", "parola": "1-3 parole (es. Steve Rogers, multiverso, Gemme)", "perche": "2-4 frasi: cosa porta da quel titolo a questo"}
    ],
    "domande": [
      {"d": "una domanda che si farebbe chi studia la storia (es. Perché Doom vede Cap come il cattivo?)",
       "r": "risposta completa in 3-6 frasi",
       "serve": ["<id dei titoli da aver visto per leggere la risposta senza spoiler, compreso questo>"]}
    ]
  }
]

Regole:
- 2-5 collegamenti per titolo, solo verso titoli in titoli_precedenti; 3-5 domande per titolo.
- "serve" deve elencare TUTTI i titoli la cui trama viene svelata nella risposta.
- Nomi di personaggi, luoghi e team restano in originale; titoli di film e serie come sono usciti in Italia.
- Se di un titolo recente non conosci bene la trama, scrivi solo la premessa e lascia riassunto e domande vuoti:
  non inventare.
- Niente testo fuori dal JSON, niente ``` .
"""


def load(path: Path):
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return None


def loose_array(text: str):
    text = text.strip()
    text = re.sub(r"^```(?:json)?|```$", "", text, flags=re.M).strip()
    start, end = text.find("["), text.rfind("]")
    if start < 0 or end < 0:
        return []
    try:
        return json.loads(text[start:end + 1])
    except ValueError:
        # virgolette interne non escapate: stesso rimedio dei lotti di traduzione
        from common import repair_quotes
        try:
            return json.loads(repair_quotes(text[start:end + 1]))
        except Exception:  # noqa: BLE001
            return []


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", default="site")
    out = ROOT / parser.parse_args().out
    works = (load(out / "screen" / "works.json") or {}).get("works", [])
    today = dt.date.today().isoformat()
    mcu = sorted([w for w in works if w.get("mcu") and w.get("date")], key=lambda w: w["date"])
    ids = {w["id"] for w in mcu}

    # spiegazioni gia' fatte
    done: dict[str, dict] = {}
    for f in sorted((ROOT / "traduzioni" / "mappa" / "fatte").glob("*.json")) + \
            sorted((ROOT / "traduzioni" / "mappa" / "fatte").glob("*.txt")):
        for item in loose_array(f.read_text(encoding="utf-8")):
            if isinstance(item, dict) and item.get("id") in ids:
                done[item["id"]] = item

    nodes = []
    for w in mcu:
        c = done.get(w["id"], {})
        nodes.append({
            "id": w["id"],
            "title": w["title"],
            "date": w["date"],
            "type": w["type"],
            "poster": w.get("poster"),
            "saga": "infinito" if w["date"] < INFINITY_END else "multiverso",
            "uscito": w["date"] <= today,
            "premessa": c.get("premessa") or w.get("overview", ""),
            "riassunto": c.get("riassunto", ""),
            "collegamenti": [
                {"da": l["da"], "parola": l.get("parola", ""), "perche": l.get("perche", "")}
                for l in c.get("collegamenti", []) if isinstance(l, dict) and l.get("da") in ids
            ],
            "domande": [
                {"d": q.get("d", ""), "r": q.get("r", ""),
                 "serve": [s for s in q.get("serve", []) if s in ids] or [w["id"]]}
                for q in c.get("domande", []) if isinstance(q, dict) and q.get("d") and q.get("r")
            ],
            "spiegato": bool(c),
        })
    write_json(out / "mappa" / "mcu.json", {"generated": today, "nodes": nodes})

    # lotti per Gemini Pro: titoli usciti e non ancora spiegati, in ordine
    todo = [w for w in mcu if w["date"] <= today and w["id"] not in done]
    folder = out / "mappa" / "lotti"
    shutil.rmtree(folder, ignore_errors=True)
    for i in range(0, len(todo), BATCH):
        chunk = todo[i:i + BATCH]
        items = []
        for w in chunk:
            before = [{"id": p["id"], "titolo": p["title"]} for p in mcu if p["date"] < w["date"]]
            items.append({
                "id": w["id"],
                "titolo": w["title"],
                "titolo_originale": w.get("original_title", ""),
                "tipo": "film" if w["type"] == "movie" else "serie",
                "anno": w["date"][:4],
                "trama_tmdb": w.get("overview", ""),
                "titoli_precedenti": before,
            })
        write_json(folder / f"mappa-lotto-{i // BATCH + 1:03d}.json", {"istruzioni": "Vedi ISTRUZIONI.txt", "titoli": items})
    folder.mkdir(parents=True, exist_ok=True)
    (folder / "ISTRUZIONI.txt").write_text(PROMPT, encoding="utf-8")
    print(f"Mappa MCU: {len(nodes)} titoli, {len(done)} spiegati, {len(todo)} da spiegare "
          f"({(len(todo) + BATCH - 1) // BATCH} lotti)")


if __name__ == "__main__":
    main()
