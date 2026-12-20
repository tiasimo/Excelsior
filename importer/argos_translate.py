#!/usr/bin/env python3
"""Traduzione automatica offline con Argos Translate (gratis, senza limiti di quota).

Traduce in italiano le schede che nessun modello ha ancora tradotto, dalle piu' importanti,
per al massimo ARGOS_MINUTES minuti a giro. Le traduzioni sono segnate "machine": quando
arrivano quelle di Gemini o dei lotti a mano, le sostituiscono.
Poteri: nome originale seguito dalla traduzione tra parentesi, come nelle regole del progetto.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from common import CACHE, JsonCache, load_manual  # noqa: E402

MAX_MINUTES = float(os.environ.get("ARGOS_MINUTES", "150"))
MAX_BIO_CHARS = int(os.environ.get("ARGOS_MAX_CHARS", "1100"))


def allow_trusted_checkpoints() -> None:
    """PyTorch 2.6 carica i modelli con weights_only=True: i modelli di Stanza (usati da Argos per
    dividere le frasi) sono in un formato vecchio. Sono file ufficiali, quindi li carichiamo come prima."""
    os.environ.setdefault("TORCH_FORCE_NO_WEIGHTS_ONLY_LOAD", "1")
    try:
        import torch
    except ImportError:
        return
    original = torch.load

    def load(*args, **kwargs):
        kwargs["weights_only"] = False
        return original(*args, **kwargs)

    torch.load = load


def ensure_model():
    allow_trusted_checkpoints()
    import argostranslate.package
    import argostranslate.translate

    installed = {(p.from_code, p.to_code) for p in argostranslate.package.get_installed_packages()}
    if ("en", "it") not in installed:
        print("Scarico il modello inglese → italiano di Argos…")
        argostranslate.package.update_package_index()
        pkg = next(p for p in argostranslate.package.get_available_packages() if p.from_code == "en" and p.to_code == "it")
        argostranslate.package.install_from_path(pkg.download())
    return argostranslate.translate.get_translation_from_codes("en", "it")


def short_text(text: str) -> str:
    text = text.strip()
    if len(text) <= MAX_BIO_CHARS:
        return text
    cut = text[:MAX_BIO_CHARS]
    end = max(cut.rfind(". "), cut.rfind(".\n"))
    return cut[: end + 1] if end > 200 else cut


def power_items(powers: str) -> list[tuple[str, str]]:
    """[(nome originale, descrizione)] dalle righe dei poteri, al massimo 6."""
    items = []
    for line in re.split(r"\n+|•", powers):
        line = line.strip(" •-*")
        if not line:
            continue
        name, _, desc = line.partition(":")
        name = name.strip()
        if 2 <= len(name) <= 60:
            items.append((name, desc.strip()))
        if len(items) >= 6:
            break
    return items


def save(tr: JsonCache, new: dict, part: str) -> None:
    if part:
        Path(part).parent.mkdir(parents=True, exist_ok=True)
        Path(part).write_text(json.dumps(new, ensure_ascii=False), encoding="utf-8")
    else:
        tr.save()


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--shard", type=int, default=0)
    parser.add_argument("--shards", type=int, default=1)
    parser.add_argument("--part", default="", help="scrive solo le traduzioni nuove in questo file")
    args = parser.parse_args()
    tr = JsonCache("translations")
    load_manual(tr)
    new: dict[str, dict] = {}
    items: dict[str, dict] = {}
    for path in sorted(CACHE.glob("needs-*.json")):
        for item in json.loads(path.read_text(encoding="utf-8")):
            key = item.get("k")
            if args.shards > 1 and key and int(key[:8], 16) % args.shards != args.shard:
                continue
            if key and key not in tr.data and (key not in items or item.get("score", 0) > items[key].get("score", 0)):
                items[key] = item
    todo = sorted(items.values(), key=lambda i: -i.get("score", 0))
    print(f"Schede senza traduzione: {len(todo)}")
    if not todo:
        return
    translation = ensure_model()
    start = time.time()
    done = 0
    for item in todo:
        if time.time() - start > MAX_MINUTES * 60:
            break
        try:
            bio = translation.translate(short_text(item.get("testo", ""))) if item.get("testo") else ""
            powers = []
            for name, desc in power_items(item.get("poteri", "")):
                italian = translation.translate(name).strip()
                powers.append(f"{name} ({italian.lower()})" if italian and italian.lower() != name.lower() else name)
        except Exception as err:  # noqa: BLE001
            errors = locals().get("errors", 0) + 1
            print(f"Argos: errore su {item.get('nome')}: {str(err)[:200]}")
            if errors >= 20 and done == 0:
                print("Argos: troppi errori, mi fermo")
                break
            continue
        if not bio and not powers:
            continue
        entry = {"bio": bio.strip(), "powers": powers, "v": 1, "machine": True}
        tr.data[item["k"]] = entry
        new[item["k"]] = entry
        done += 1
        if done == 3:
            print(f"Esempio: {item.get('nome')} → {bio[:200]!r} {powers[:3]}")
        if done % 500 == 0:
            save(tr, new, args.part)
            rate = done / max(1, time.time() - start) * 60
            print(f"  …{done} schede ({rate:.0f} al minuto)")
    save(tr, new, args.part)
    minutes = (time.time() - start) / 60
    print(f"Argos: tradotte {done} schede in {minutes:.0f} minuti; ne restano {len(todo) - done}")


if __name__ == "__main__":
    main()
