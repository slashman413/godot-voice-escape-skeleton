#!/usr/bin/env python3
"""Optimize scenario pack images for fast HTML5 web loading (shrinks itch.io .pck/.zip size).

Usage:
  python3 scripts/optimize_web_assets.py              # Resize >1280px & compress JPGs (quality=78)
  python3 scripts/optimize_web_assets.py --dry-run    # Preview savings without modifying files
  python3 scripts/optimize_web_assets.py --quality 75 --max-width 1280
"""

import argparse
from pathlib import Path

try:
    from PIL import Image
except ImportError:
    raise SystemExit("請先安裝 Pillow：pip install Pillow")


def optimize_images(root: Path, max_width: int, quality: int, dry_run: bool) -> None:
    packs_dir = root / "packs"
    if not packs_dir.exists():
        print(f"找不到 {packs_dir}，請在專案根目錄執行此腳本。")
        return

    jpg_files = sorted(packs_dir.glob("*/images/*.jpg")) + sorted(packs_dir.glob("*/images/*.jpeg"))
    if not jpg_files:
        print("在 packs/*/images/ 找不到任何 .jpg 圖片。")
        return

    total_before = 0
    total_after = 0
    changed = 0

    for img_path in jpg_files:
        before = img_path.stat().st_size
        total_before += before

        with Image.open(img_path) as im:
            im = im.convert("RGB")
            w, h = im.size
            resized = False
            if w > max_width:
                new_h = int(round(h * (max_width / float(w))))
                im = im.resize((max_width, new_h), Image.Resampling.LANCZOS)
                resized = True

            tmp_path = img_path.with_suffix(".opt.tmp.jpg")
            im.save(tmp_path, format="JPEG", quality=quality, optimize=True, progressive=True)
            after = tmp_path.stat().st_size

            # Keep optimized version only if it is actually smaller (or was resized down)
            if after < before or resized:
                total_after += after
                changed += 1
                saving_kb = (before - after) / 1024.0
                status = "[DRY-RUN]" if dry_run else "[已壓縮]"
                print(
                    f"  {status} {img_path.relative_to(root)}: "
                    f"{before/1024:.0f} KB -> {after/1024:.0f} KB "
                    f"(-{saving_kb:.0f} KB){' [已縮圖]' if resized else ''}"
                )
                if not dry_run:
                    tmp_path.replace(img_path)
                else:
                    tmp_path.unlink(missing_ok=True)
            else:
                total_after += before
                tmp_path.unlink(missing_ok=True)
                print(f"  [略過 - 已夠小] {img_path.relative_to(root)} ({before/1024:.0f} KB)")

    saved_mb = (total_before - total_after) / (1024.0 * 1024.0)
    print("")
    print(
        f"統計：共檢查 {len(jpg_files)} 張圖片，優化 {changed} 張｜"
        f"{total_before/1048576:.2f} MB -> {total_after/1048576:.2f} MB（省下 {saved_mb:.2f} MB）"
    )


def main() -> None:
    parser = argparse.ArgumentParser(description="Optimize Voice Escape web images.")
    parser.add_argument("--max-width", type=int, default=1280, help="Max image width in pixels (default: 1280)")
    parser.add_argument("--quality", type=int, default=78, help="JPEG quality 1-95 (default: 78)")
    parser.add_argument("--dry-run", action="store_true", help="Preview savings without overwriting files")
    args = parser.parse_args()

    optimize_images(Path.cwd(), args.max_width, args.quality, args.dry_run)


if __name__ == "__main__":
    main()
