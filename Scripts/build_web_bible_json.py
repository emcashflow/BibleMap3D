#!/usr/bin/env python3
"""Convert seven1m/open-bibles eng-web.usfx.xml to app JSON format."""

from __future__ import annotations

import json
import re
import sys
import html
from pathlib import Path

USFX_PATH = Path("/tmp/eng-web.usfx.xml")
OUTPUT_PATH = Path(__file__).resolve().parents[1] / "BibleMap3D" / "web_bible.json"

# Protestant canon only — matches ScripturePassageStore book names.
BOOK_ID_TO_NAME: dict[str, str] = {
    "GEN": "Genesis", "EXO": "Exodus", "LEV": "Leviticus", "NUM": "Numbers", "DEU": "Deuteronomy",
    "JOS": "Joshua", "JDG": "Judges", "RUT": "Ruth", "1SA": "1 Samuel", "2SA": "2 Samuel",
    "1KI": "1 Kings", "2KI": "2 Kings", "1CH": "1 Chronicles", "2CH": "2 Chronicles",
    "EZR": "Ezra", "NEH": "Nehemiah", "EST": "Esther", "JOB": "Job", "PSA": "Psalm",
    "PRO": "Proverbs", "ECC": "Ecclesiastes", "SNG": "Song of Solomon", "ISA": "Isaiah",
    "JER": "Jeremiah", "LAM": "Lamentations", "EZK": "Ezekiel", "DAN": "Daniel",
    "HOS": "Hosea", "JOL": "Joel", "AMO": "Amos", "OBA": "Obadiah", "JON": "Jonah",
    "MIC": "Micah", "NAM": "Nahum", "HAB": "Habakkuk", "ZEP": "Zephaniah", "HAG": "Haggai",
    "ZEC": "Zechariah", "MAL": "Malachi", "MAT": "Matthew", "MRK": "Mark", "LUK": "Luke",
    "JHN": "John", "ACT": "Acts", "ROM": "Romans", "1CO": "1 Corinthians", "2CO": "2 Corinthians",
    "GAL": "Galatians", "EPH": "Ephesians", "PHP": "Philippians", "COL": "Colossians",
    "1TH": "1 Thessalonians", "2TH": "2 Thessalonians", "1TI": "1 Timothy", "2TI": "2 Timothy",
    "TIT": "Titus", "PHM": "Philemon", "HEB": "Hebrews", "JAS": "James", "1PE": "1 Peter",
    "2PE": "2 Peter", "1JN": "1 John", "2JN": "2 John", "3JN": "3 John", "JUD": "Jude",
    "REV": "Revelation",
}

FOOTNOTE_RE = re.compile(r"<f[^>]*>.*?</f>", re.DOTALL)
TAG_RE = re.compile(r"<[^>]+>")
BOOK_RE = re.compile(r'<book id="([A-Z0-9]+)">(.*?)</book>', re.DOTALL)
CHAPTER_SPLIT_RE = re.compile(r'<c id="(\d+)"/>')
VERSE_RE = re.compile(r'<v id="(\d+)"/>(.*?)(?=<ve/>|<v id=|</p>|$)', re.DOTALL)


def clean_verse_text(raw: str) -> str:
    text = FOOTNOTE_RE.sub("", raw)
    text = TAG_RE.sub("", text)
    text = html.unescape(text)
    text = re.sub(r"\s+", " ", text).strip()
    return text


def parse_book(book_id: str, body: str) -> list[dict]:
    book_name = BOOK_ID_TO_NAME[book_id]
    verses: list[dict] = []
    segments = CHAPTER_SPLIT_RE.split(body)
    # segments: [preamble, ch1, body1, ch2, body2, ...]
    if len(segments) < 2:
        return verses

    for index in range(1, len(segments), 2):
        chapter = int(segments[index])
        chapter_body = segments[index + 1]
        for match in VERSE_RE.finditer(chapter_body):
            verse_number = int(match.group(1))
            text = clean_verse_text(match.group(2))
            if not text:
                continue
            verses.append(
                {
                    "book": book_name,
                    "chapter": chapter,
                    "verse": verse_number,
                    "text": text,
                }
            )
    return verses


def main() -> int:
    if not USFX_PATH.exists():
        print(f"Missing {USFX_PATH}. Download eng-web.usfx.xml first.", file=sys.stderr)
        return 1

    xml = USFX_PATH.read_text(encoding="utf-8")
    all_verses: list[dict] = []

    for match in BOOK_RE.finditer(xml):
        book_id = match.group(1)
        if book_id not in BOOK_ID_TO_NAME:
            continue
        all_verses.extend(parse_book(book_id, match.group(2)))

    bundle = {
        "version": 2,
        "translation": "WEB",
        "verses": all_verses,
    }

    OUTPUT_PATH.write_text(json.dumps(bundle, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    print(f"Wrote {len(all_verses)} verses to {OUTPUT_PATH}")
    print(f"Size: {OUTPUT_PATH.stat().st_size / 1_000_000:.2f} MB")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
