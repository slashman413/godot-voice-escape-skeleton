#!/usr/bin/env python3
"""Safely merge v3.1 story blocks into existing v3.0 packs/*/pack.json without overwriting puzzles."""

import json
from pathlib import Path

PACKS = ["taiwan_old_house", "abandoned_hospital", "occult_manor"]


def main() -> None:
    repo_root = Path.cwd()
    for pack_id in PACKS:
        pack_path = repo_root / "packs" / pack_id / "pack.json"
        story_path = repo_root / "story_expansion" / f"{pack_id}_story.json"

        if not pack_path.exists():
            print(f"[略過] 找不到 {pack_path}")
            continue
        if not story_path.exists():
            print(f"[略過] 找不到 {story_path}")
            continue

        with pack_path.open("r", encoding="utf-8") as f:
            pack_data = json.load(f)
        with story_path.open("r", encoding="utf-8") as f:
            story_data = json.load(f)

        pack_data["story"] = story_data["story"]

        with pack_path.open("w", encoding="utf-8") as f:
            json.dump(pack_data, f, ensure_ascii=False, indent=2)
            f.write("\n")

        print(f"[完成] 已將故事情節無痛合併至 {pack_path}（原有房間、謎題與結局設定完全保留）")


if __name__ == "__main__":
    main()
