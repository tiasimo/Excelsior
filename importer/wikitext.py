"""Pulizia del wikitext del Marvel Database (marvel.fandom.com)."""

from __future__ import annotations

import re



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


