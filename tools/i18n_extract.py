#!/usr/bin/env python3
"""Arayüzde görünen Türkçe metinleri bulur (İngilizce çeviri listesi için).

Kullanım:
    python tools/i18n_extract.py            eksik çevirileri listeler
    python tools/i18n_extract.py --all      tüm metinleri listeler
    python tools/i18n_extract.py --check    CI: çevirisi eksik metin varsa hata verir

Çeviriler scripts/i18n/en_strings.gd içindeki EN sözlüğündedir (anahtar = Türkçe metin).
Düzenli ifadeler, modele giden komut cümleleri, iç eşleştirme listeleri ve dosya yolları atlanır:
  - SKIP_FILES: tamamı iç kullanım olan dosyalar
  - SKIP_LINE: desen, log, test satırları ve iç listelerin (const STEMS = [...] gibi) ilk satırı
  - SKIP_CONST: bu adlı sabitler birden çok satıra yayılsa da sonuna kadar atlanır
  - "content": / "description": değerleri modele gider, atlanır
  - Satırda "# i18n-skip" yorumu: o satır atlanır (modele giden cümle vb.)
  - "# i18n-skip-begin" ... "# i18n-skip-end": aradaki satırlar atlanır
"""
from __future__ import annotations

import glob
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TURKISH = re.compile(r"[çğıöşüÇĞİÖŞÜâ]")
# İç eşleştirme listeleri, desenler ve modele giden sabitler (çok satırlı olabilir).
SKIP_CONST = (
    r"STEMS|NEGATIONS\w*|SELF_PATTERN|RECALL_PATTERN|EMAIL_\w+|TASK_WORDS|WEATHER_WORDS|CALENDAR_WORDS|"
    r"INTENT_PATTERN|EXPLICIT_PATTERN|HINT_PATTERN|LOOK_PATTERN|DAY_WORDS|PART_OF_DAY|STOPWORDS|MUSIC_WORDS|"
    r"VIDEO_WORDS|READ_WORDS|TIME_WORDS|CALC_WORDS|REMINDER_WORDS|HINTS|DESCRIBE_SCREEN|UB|\w*DEFINITIONS?|"
    r"\w*_PATTERNS?|\w*_WORDS|\w*_RE"
)
CONST_START = re.compile(r"^\s*(static\s+)?const\s+(" + SKIP_CONST + r")\b")
# Bu satırlardaki metinler arayüzde görünmez (desen, log, test, modele giden komut...).
SKIP_LINE = re.compile(
    r"RegEx|create_from_string|_re\(|push_warning|push_error|print\(|printerr\(|^\s*##|^\s*#|assert_|"
    r"#\s*i18n-skip(?![-\w])"
)
# Modele giden anahtarların değerleri ("content": "...", "description": "...")
MODEL_VALUE = re.compile(r'"(content|description)"\s*:\s*$')
# Modele giden komutlar ve yalnız iç kullanım dosyaları
SKIP_FILES = (
    "scripts/brain/personality.gd",        # sistem istemi (modele gider)
    "scripts/brain/response_parser.gd",    # model cevabını ayrıştırma desenleri
    "scripts/brain/tools/task_parser.gd",  # Türkçe görev cümlelerini anlama desenleri
    "scripts/packs/pack_loader.gd",        # yalnızca push_warning'e giden paket doğrulama iletileri
    "scripts/i18n/",
)
LITERAL = re.compile(r'"((?:[^"\\]|\\.)*)"')
# Düzenli ifadeye benzeyen metinler: (?i), \\s, \\b, [ıi] gibi karakter sınıfları
REGEXISH = re.compile(r"\(\?i\)|\\\\[sbdwpSDW]|\[[a-zçğıöşü]{2}\]")


def _code_part(line: str) -> str:
    """Satırın yorum (#) öncesi kısmı; metinlerin içindeki # sayılmaz."""
    in_str = False
    i = 0
    while i < len(line):
        c = line[i]
        if in_str:
            if c == "\\":
                i += 2
                continue
            if c == '"':
                in_str = False
        elif c == '"':
            in_str = True
        elif c == "#":
            return line[:i]
        i += 1
    return line


def _depth(line: str) -> int:
    """Satırdaki (metinler dışındaki) açık parantez farkı."""
    code = LITERAL.sub('""', _code_part(line))
    return sum(code.count(c) for c in "([{") - sum(code.count(c) for c in ")]}")


def _decode(s: str) -> str:
    if "\\" not in s:
        return s
    return s.encode().decode("unicode_escape").encode("latin-1").decode("utf-8")


def extract() -> dict[str, str]:
    found: dict[str, str] = {}
    for path in sorted(glob.glob(os.path.join(ROOT, "scripts", "**", "*.gd"), recursive=True)):
        rel = os.path.relpath(path, ROOT).replace("\\", "/")
        if rel.startswith(SKIP_FILES):
            continue
        depth = 0          # > 0: atlanan çok satırlı bir sabitin içindeyiz
        block = False      # i18n-skip-begin ... end arası
        with open(path, encoding="utf-8") as f:
            for n, line in enumerate(f, 1):
                stripped = line.strip()
                if "i18n-skip-begin" in stripped:
                    block = True
                    continue
                if "i18n-skip-end" in stripped:
                    block = False
                    continue
                if block:
                    continue
                if depth > 0:
                    depth += _depth(line)
                    continue
                if CONST_START.search(line):
                    depth = max(0, _depth(line))
                    continue
                if SKIP_LINE.search(line):
                    continue
                code = _code_part(line)
                for m in LITERAL.finditer(code):
                    s = m.group(1)
                    # Lang.t("...") ile sarılan her metnin (Türkçe harfi olmasa da) çevirisi olmalı.
                    wrapped = code[:m.start()].endswith("Lang.t(")
                    if not wrapped and (len(s) < 2 or not TURKISH.search(s) or "://" in s or REGEXISH.search(s)):
                        continue
                    if MODEL_VALUE.search(code[:m.start()]):
                        continue
                    found.setdefault(_decode(s), f"{rel}:{n}")
    return found


def translated() -> dict[str, str]:
    path = os.path.join(ROOT, "scripts", "i18n", "en_strings.gd")
    if not os.path.exists(path):
        return {}
    pairs = {}
    with open(path, encoding="utf-8") as f:
        for line in f:
            m = re.match(r'\s*"((?:[^"\\]|\\.)*)"\s*:\s*"((?:[^"\\]|\\.)*)"\s*,?\s*$', line)
            if m:
                pairs[json.loads('"' + m.group(1) + '"')] = json.loads('"' + m.group(2) + '"')
    return pairs


PLACEHOLDER = re.compile(r"%(?:[-+ 0#]*\d*(?:\.\d+)?[sdfxXc%])|\{b\}")


def placeholder_errors(pairs: dict[str, str]) -> list[str]:
    """Çevirisi, anahtarındaki %s/%d/%%/{b} yer tutucularını aynı sırayla taşımayanlar."""
    bad = []
    for k, v in pairs.items():
        if PLACEHOLDER.findall(k) != PLACEHOLDER.findall(v):
            bad.append(k)
    return bad


def main() -> None:
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    if hasattr(sys.stderr, "reconfigure"):
        sys.stderr.reconfigure(encoding="utf-8")
    found = extract()
    pairs = translated()
    rows = found if "--all" in sys.argv else {k: v for k, v in found.items() if k not in pairs}
    for s, where in rows.items():
        print(json.dumps(s, ensure_ascii=False), "\t", where)
    bad = placeholder_errors(pairs)
    for k in bad:
        print("Yer tutucular uyuşmuyor:", json.dumps(k, ensure_ascii=False), file=sys.stderr)
    print(f"{len(rows)} metin ({len(found)} toplam, {len(pairs)} çeviri)", file=sys.stderr)
    if "--check" in sys.argv and (rows or bad):
        sys.exit(1)


if __name__ == "__main__":
    main()
