"""Copia di sicurezza delle traduzioni sul ramo git "dati-traduzioni", fuori dalla cache di GitHub Actions.

  python importer/persist.py restore   -> unisce la copia del ramo a cache/translations.json
  python importer/persist.py save      -> salva cache/translations.json (compressa) sul ramo
"""

from __future__ import annotations

import json
import lzma
import subprocess
import sys

from common import CACHE, JsonCache

BRANCH = "dati-traduzioni"
FILE = "traduzioni.json.xz"


def git(*args: str, data: bytes | None = None) -> bytes:
    return subprocess.run(["git", *args], input=data, check=True, capture_output=True).stdout


def restore() -> None:
    tr = JsonCache("translations")
    try:
        git("fetch", "--depth", "1", "origin", BRANCH)
        saved = json.loads(lzma.decompress(git("show", f"FETCH_HEAD:{FILE}")))
    except Exception as err:  # noqa: BLE001
        print(f"Nessuna copia delle traduzioni sul ramo {BRANCH} ({type(err).__name__})")
        return
    added = 0
    for k, v in saved.items():
        if k not in tr.data:
            tr.data[k] = v
            added += 1
    tr.save()
    print(f"Copia di sicurezza: {len(saved)} traduzioni, {added} aggiunte; in cache ora {len(tr.data)}")


def save() -> None:
    path = CACHE / "translations.json"
    if not path.exists():
        print("Niente da salvare")
        return
    data = json.loads(path.read_text(encoding="utf-8"))
    if len(data) < 1000:
        print(f"Solo {len(data)} traduzioni: non sovrascrivo la copia di sicurezza")
        return
    packed = lzma.compress(json.dumps(data, ensure_ascii=False, separators=(",", ":")).encode(), preset=6)
    blob = git("hash-object", "-w", "--stdin", data=packed).decode().strip()
    tree = git("mktree", data=f"100644 blob {blob}\t{FILE}\n".encode()).decode().strip()
    commit = git("-c", "user.name=excelsior-bot", "-c", "user.email=excelsior-bot@users.noreply.github.com",
                 "commit-tree", tree, "-m", f"Traduzioni: {len(data)}").decode().strip()
    git("push", "-f", "origin", f"{commit}:refs/heads/{BRANCH}")
    print(f"Copia di sicurezza salvata: {len(data)} traduzioni, {len(packed) // 1048576} MB")


if __name__ == "__main__":
    {"restore": restore, "save": save}[sys.argv[1]]()
