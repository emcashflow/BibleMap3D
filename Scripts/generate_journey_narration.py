#!/usr/bin/env python3
"""Generate bundled journey narration MP3s via OpenAI TTS.

Usage:
  export OPENAI_API_KEY="sk-..."
  python3 Scripts/generate_journey_narration.py

Options:
  --voice onyx       OpenAI voice (default: onyx)
  --dry-run          Print lines without calling the API
  --journey exodus   Only generate one journey id
"""

from __future__ import annotations

import argparse
import json
import os
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
JOURNEYS_PATH = ROOT / "BibleMap3D" / "biblical_journeys.json"
OUTPUT_ROOT = ROOT / "BibleMap3D" / "JourneyNarration"
MANIFEST_PATH = OUTPUT_ROOT / "manifest.json"

OPENAI_URL = "https://api.openai.com/v1/audio/speech"
DEFAULT_VOICE = "onyx"
DEFAULT_MODEL = "tts-1-hd"


def load_journeys() -> list[dict]:
    with JOURNEYS_PATH.open(encoding="utf-8") as handle:
        payload = json.load(handle)
    journeys = payload.get("journeys", [])
    journeys.sort(key=lambda item: item.get("sortOrder", 0))
    return journeys


def synthesize(api_key: str, text: str, voice: str) -> bytes:
    body = json.dumps(
        {
            "model": DEFAULT_MODEL,
            "input": text,
            "voice": voice,
            "response_format": "mp3",
        }
    ).encode("utf-8")

    request = urllib.request.Request(
        OPENAI_URL,
        data=body,
        headers={
            "Authorization": f"Bearer {api_key}",
            "Content-Type": "application/json",
        },
        method="POST",
    )

    with urllib.request.urlopen(request, timeout=120) as response:
        return response.read()


def main() -> int:
    parser = argparse.ArgumentParser(description="Generate bundled journey narration audio.")
    parser.add_argument("--voice", default=DEFAULT_VOICE, help="OpenAI voice name")
    parser.add_argument("--dry-run", action="store_true", help="Skip API calls")
    parser.add_argument("--journey", help="Only generate a single journey id")
    parser.add_argument("--force", action="store_true", help="Overwrite existing files")
    args = parser.parse_args()

    api_key = os.environ.get("OPENAI_API_KEY", "").strip()
    if not args.dry_run and not api_key:
        print("Set OPENAI_API_KEY in your environment before running.", file=sys.stderr)
        return 1

    journeys = load_journeys()
    if args.journey:
        journeys = [journey for journey in journeys if journey.get("id") == args.journey]
        if not journeys:
            print(f"Journey not found: {args.journey}", file=sys.stderr)
            return 1

    OUTPUT_ROOT.mkdir(parents=True, exist_ok=True)

    manifest: dict = {
        "version": 1,
        "voice": args.voice,
        "model": DEFAULT_MODEL,
        "clips": [],
    }

    created = 0
    skipped = 0
    total = sum(len(journey.get("checkpoints", [])) for journey in journeys)

    print(f"Generating {total} narration clips → {OUTPUT_ROOT}")

    for journey in journeys:
        journey_id = journey["id"]
        journey_dir = OUTPUT_ROOT / journey_id
        journey_dir.mkdir(parents=True, exist_ok=True)

        for index, checkpoint in enumerate(journey.get("checkpoints", [])):
            text = (checkpoint.get("narrativeNote") or "").strip()
            if not text:
                continue

            output_path = journey_dir / f"{index}.mp3"
            if output_path.exists() and not args.force:
                skipped += 1
                manifest["clips"].append(
                    {
                        "journeyID": journey_id,
                        "checkpointIndex": index,
                        "file": str(output_path.relative_to(ROOT)),
                        "text": text,
                        "status": "skipped-existing",
                    }
                )
                continue

            print(f"[{created + skipped + 1}/{total}] {journey_id}/{index}.mp3 — {text}")

            if args.dry_run:
                manifest["clips"].append(
                    {
                        "journeyID": journey_id,
                        "checkpointIndex": index,
                        "file": str(output_path.relative_to(ROOT)),
                        "text": text,
                        "status": "dry-run",
                    }
                )
                continue

            try:
                audio = synthesize(api_key, text, args.voice)
            except urllib.error.HTTPError as error:
                detail = error.read().decode("utf-8", errors="replace")
                print(f"OpenAI error ({error.code}): {detail}", file=sys.stderr)
                return 1

            output_path.write_bytes(audio)
            created += 1
            manifest["clips"].append(
                {
                    "journeyID": journey_id,
                    "checkpointIndex": index,
                    "file": str(output_path.relative_to(ROOT)),
                    "text": text,
                    "status": "created",
                }
            )
            time.sleep(0.15)

    MANIFEST_PATH.write_text(json.dumps(manifest, indent=2), encoding="utf-8")
    print(f"Done. created={created} skipped={skipped} manifest={MANIFEST_PATH}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
