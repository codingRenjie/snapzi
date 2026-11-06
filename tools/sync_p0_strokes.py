#!/usr/bin/env python3
"""Merge P0 stroke data from hanzi-writer-data into hanzi-strokes.json."""
from __future__ import annotations

import json
import subprocess
import sys
import urllib.parse
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
P0 = ROOT / "docs/keywords-p0.json"
STROKES = ROOT / "snapzi/snapzi/Resources/hanzi-strokes.json"
P0_STROKES = ROOT / "snapzi/snapzi/Resources/hanzi-strokes-p0.json"
CACHE = ROOT / "tools/stroke-cache"
BASE = "https://raw.githubusercontent.com/chanind/hanzi-writer-data/master/data/"


def load_cached(char: str) -> dict | None:
    path = CACHE / f"{char}.json"
    if not path.is_file():
        return None
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except (json.JSONDecodeError, OSError):
        return None


def fetch(char: str) -> dict:
    cached = load_cached(char)
    if cached and cached.get("strokes"):
        return cached
    url = BASE + urllib.parse.quote(char) + ".json"
    for attempt in range(3):
        try:
            raw = subprocess.check_output(
                ["curl", "-fsSL", "--max-time", "120", url],
                text=True,
            )
            data = json.loads(raw)
            CACHE.mkdir(parents=True, exist_ok=True)
            path = CACHE / f"{char}.json"
            path.write_text(json.dumps(data, ensure_ascii=False), encoding="utf-8")
            return data
        except subprocess.CalledProcessError:
            if attempt == 2:
                raise
    raise RuntimeError("unreachable")


def main() -> int:
    p0 = json.loads(P0.read_text(encoding="utf-8"))
    catalog = json.loads(STROKES.read_text(encoding="utf-8"))
    chars = [e["char"] for e in p0["keywords"]]
    failed: list[str] = []
    for c in chars:
        if c in catalog and catalog[c].get("strokes"):
            continue
        try:
            raw = fetch(c)
        except subprocess.CalledProcessError:
            failed.append(c)
            print(f"FAIL {c}", file=sys.stderr)
            continue
        strokes = raw.get("strokes") or []
        medians = raw.get("medians") or []
        if len(strokes) != len(medians) or not strokes:
            failed.append(c)
            print(f"BAD {c}", file=sys.stderr)
            continue
        catalog[c] = {"strokes": strokes, "medians": medians}
        print(f"OK {c} ({len(strokes)} strokes)")
    p0_only = {c: catalog[c] for c in chars if c in catalog and catalog[c].get("strokes")}
    P0_STROKES.parent.mkdir(parents=True, exist_ok=True)
    CACHE.mkdir(parents=True, exist_ok=True)
    P0_STROKES.write_text(json.dumps(p0_only, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    STROKES.write_text(json.dumps(catalog, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    missing = [c for c in chars if c not in catalog or not catalog[c].get("strokes")]
    print(f"catalog={len(catalog)} p0={len(p0_only)} missing={missing}")
    return 1 if missing else 0


if __name__ == "__main__":
    raise SystemExit(main())
