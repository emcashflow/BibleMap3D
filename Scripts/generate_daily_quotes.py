#!/usr/bin/env python3
"""Build 360 inspirational daily Bible quotes from web_bible.json."""

from __future__ import annotations

import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
WEB_BIBLE = ROOT / "BibleMap3D" / "web_bible.json"
OUTPUT = ROOT / "BibleMap3D" / "daily_bible_quotes.json"
TARGET_COUNT = 360

# Well-known inspirational anchors — expanded programmatically below.
CURATED_REFERENCES: list[tuple[str, int, int]] = [
    ("John", 3, 16), ("Jeremiah", 29, 11), ("Philippians", 4, 13), ("Romans", 8, 28),
    ("Proverbs", 3, 5), ("Proverbs", 3, 6), ("Isaiah", 41, 10), ("Psalm", 23, 1),
    ("Psalm", 23, 4), ("Matthew", 11, 28), ("Matthew", 6, 33), ("Joshua", 1, 9),
    ("2 Timothy", 1, 7), ("1 Corinthians", 13, 4), ("1 Corinthians", 13, 13),
    ("Galatians", 5, 22), ("Ephesians", 2, 8), ("Ephesians", 2, 9), ("Romans", 12, 2),
    ("Hebrews", 11, 1), ("James", 1, 5), ("1 Peter", 5, 7), ("Isaiah", 40, 31),
    ("Micah", 6, 8), ("John", 14, 6), ("John", 8, 12), ("Romans", 5, 8),
    ("2 Corinthians", 5, 17), ("Psalm", 46, 10), ("Psalm", 119, 105), ("Psalm", 27, 1),
    ("Psalm", 37, 4), ("Proverbs", 16, 3), ("Proverbs", 18, 10), ("Matthew", 5, 9),
    ("Matthew", 5, 14), ("Matthew", 22, 37), ("Luke", 6, 31), ("Acts", 1, 8),
    ("Romans", 15, 13), ("Philippians", 4, 6), ("Philippians", 4, 7), ("Colossians", 3, 23),
    ("1 John", 4, 19), ("Revelation", 21, 4),
]


def load_verse_index() -> dict[tuple[str, int, int], str]:
    payload = json.loads(WEB_BIBLE.read_text(encoding="utf-8"))
    index: dict[tuple[str, int, int], str] = {}
    for item in payload["verses"]:
        key = (item["book"], item["chapter"], item["verse"])
        index[key] = item["text"]
    return index


def inspirational_candidates(index: dict[tuple[str, int, int], str]) -> list[tuple[str, int, int]]:
    refs: list[tuple[str, int, int]] = []
    refs.extend(CURATED_REFERENCES)

    inspirational_books = [
        "Psalm", "Proverbs", "Isaiah", "Matthew", "Mark", "Luke", "John",
        "Romans", "1 Corinthians", "Galatians", "Ephesians", "Philippians",
        "Colossians", "James", "1 Peter", "1 John", "Micah", "Deuteronomy",
        "Joshua", "Nehemiah", "Lamentations", "Hosea", "Joel", "Nahum",
        "Habakkuk", "Zephaniah", "Haggai", "Zechariah", "Malachi", "Acts",
        "Hebrews", "2 Corinthians", "1 Thessalonians", "2 Timothy", "Titus",
        "Philemon", "2 Peter", "Jude", "Revelation", "Ruth", "Daniel",
    ]

    for book in inspirational_books:
        chapters = sorted({chapter for (b, chapter, _) in index if b == book})
        for chapter in chapters:
            verses = sorted(verse for (b, c, verse) in index if b == book and c == chapter)
            if not verses:
                continue
            # One representative verse per chapter — middle verse tends to be substantive.
            pick = verses[len(verses) // 2]
            refs.append((book, chapter, pick))

    # Fill with additional Psalms and Proverbs lines.
    for (book, chapter, verse), _ in sorted(index.items()):
        if book == "Psalm" and verse == 1:
            refs.append((book, chapter, verse))
        if book == "Proverbs" and chapter <= 31 and verse in (1, 7, 17):
            refs.append((book, chapter, verse))

    return refs


def main() -> None:
    index = load_verse_index()
    seen: set[tuple[str, int, int]] = set()
    quotes: list[dict] = []

    for reference in inspirational_candidates(index):
        if reference in seen:
            continue
        text = index.get(reference)
        if not text:
            continue
        book, chapter, verse = reference
        seen.add(reference)
        quotes.append(
            {
                "id": len(quotes) + 1,
                "book": book,
                "chapter": chapter,
                "verse": verse,
                "citation": f"{book} {chapter}:{verse}",
                "text": text,
            }
        )
        if len(quotes) >= TARGET_COUNT:
            break

    if len(quotes) < TARGET_COUNT:
        for reference in sorted(index.keys()):
            if reference in seen:
                continue
            book, chapter, verse = reference
            if book in {"Genesis", "Exodus", "Leviticus", "Numbers"} and chapter > 10:
                continue
            text = index[reference]
            if len(text) < 40 or len(text) > 220:
                continue
            seen.add(reference)
            quotes.append(
                {
                    "id": len(quotes) + 1,
                    "book": book,
                    "chapter": chapter,
                    "verse": verse,
                    "citation": f"{book} {chapter}:{verse}",
                    "text": text,
                }
            )
            if len(quotes) >= TARGET_COUNT:
                break

    payload = {"version": 1, "count": len(quotes), "quotes": quotes}
    OUTPUT.write_text(json.dumps(payload, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"Wrote {len(quotes)} quotes → {OUTPUT}")


if __name__ == "__main__":
    main()
