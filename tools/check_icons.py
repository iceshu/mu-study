#!/usr/bin/env python3
"""Check every items.yaml tplId and skills.yaml skill id has an icon asset.

Exits 0 when the missing list is empty; otherwise prints gaps and exits 1.
No whitelist — any missing icon is reported.
"""
from __future__ import annotations

import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parents[1]
ITEMS_YAML = ROOT / "server/configs/items.yaml"
SKILLS_YAML = ROOT / "server/configs/skills.yaml"
ICON_DIR = ROOT / "client/godot/assets/ui/icons"
SKILL_DIR = ROOT / "client/godot/assets/ui/skills"


def parse_ids(path: pathlib.Path, key: str) -> list[int]:
    text = path.read_text(encoding="utf-8")
    # Match list entries like "- tplId: N" / "- id: N" (skip comments).
    pat = re.compile(rf"^\s*-\s*{re.escape(key)}:\s*(\d+)\s*$", re.M)
    ids = [int(m.group(1)) for m in pat.finditer(text)]
    # Deduplicate while preserving order.
    seen: set[int] = set()
    out: list[int] = []
    for i in ids:
        if i not in seen:
            seen.add(i)
            out.append(i)
    return out


def main() -> int:
    item_ids = parse_ids(ITEMS_YAML, "tplId")
    skill_ids = parse_ids(SKILLS_YAML, "id")

    missing_items: list[int] = []
    for tid in item_ids:
        p = ICON_DIR / f"item_{tid}.png"
        if not p.is_file() or p.stat().st_size < 50:
            missing_items.append(tid)

    missing_skills: list[int] = []
    for sid in skill_ids:
        p = SKILL_DIR / f"skill_{sid}.webp"
        if not p.is_file() or p.stat().st_size < 50:
            missing_skills.append(sid)

    print(f"items.yaml tplIds: {len(item_ids)}")
    print(f"skills.yaml ids:   {len(skill_ids)}")
    print(f"missing item icons ({len(missing_items)}): {missing_items}")
    print(f"missing skill icons ({len(missing_skills)}): {missing_skills}")

    if missing_items or missing_skills:
        return 1
    print("OK: no missing icons")
    return 0


if __name__ == "__main__":
    sys.exit(main())
