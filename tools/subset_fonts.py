#!/usr/bin/env python3
"""Subset bundled Fusion Pixel TTF fonts to keep all repo text, symbols, and
full GB2312 (6,763 Simplified Chinese characters) while dropping unused CJK,
Kana, and Hangul blocks for faster Web/desktop loading.

Usage:
  python3 tools/subset_fonts.py           # subset fonts in place
  python3 tools/subset_fonts.py --check   # verify all locale glyphs exist
"""

from __future__ import annotations

import argparse
import glob
import json
import os
import sys
import tempfile

FONT_PATHS = [
    "assets/fonts/fusion-pixel-12px-proportional-zh_hans.ttf",
    "assets/fonts/fusion-pixel-10px-proportional-zh_hans.ttf",
]

UNICODE_RANGES = [
    (0x0020, 0x007E),  # Printable ASCII
    (0x00A0, 0x00FF),  # Latin-1 Supplement
    (0x2000, 0x206F),  # General Punctuation
    (0x20A0, 0x20CF),  # Currency Symbols
    (0x2190, 0x21FF),  # Arrows
    (0x2200, 0x22FF),  # Mathematical Operators
    (0x2500, 0x26FF),  # Box Drawing, Block, Geometric & Misc Symbols
    (0x3000, 0x303F),  # CJK Symbols and Punctuation
    (0xFF00, 0xFFEF),  # Halfwidth and Fullwidth Forms
]


def collect_locale_chars(root: str) -> set[str]:
    chars: set[str] = set()
    for name in ("locales/zh_CN.json", "locales/en.json"):
        path = os.path.join(root, name)
        with open(path, encoding="utf-8") as fh:
            data = json.load(fh)
        for value in data.values():
            if isinstance(value, str):
                for ch in value:
                    if ord(ch) >= 0x20:
                        chars.add(ch)
    return chars


def collect_gb2312_chars() -> set[str]:
    chars: set[str] = set()
    for row in range(16, 88):
        for col in range(1, 95):
            try:
                chars.add(bytes([0xA0 + row, 0xA0 + col]).decode("gb2312"))
            except UnicodeDecodeError:
                pass
    return chars


def collect_keep_chars(root: str) -> set[str]:
    chars = collect_locale_chars(root) | collect_gb2312_chars()
    for lo, hi in UNICODE_RANGES:
        for cp in range(lo, hi + 1):
            chars.add(chr(cp))
    patterns = [
        os.path.join(root, "data", "**", "*.json"),
        os.path.join(root, "**", "*.gd"),
    ]
    for pattern in patterns:
        for path in glob.glob(pattern, recursive=True):
            rel = os.path.relpath(path, root)
            if rel.startswith(".godot"):
                continue
            try:
                with open(path, encoding="utf-8") as fh:
                    for ch in fh.read():
                        if ord(ch) >= 0x20:
                            chars.add(ch)
            except OSError:
                pass
    return chars


def _requires_pixel_glyph(ch: str) -> bool:
    cp = ord(ch)
    return (0x0020 <= cp <= 0x007E) or (0x4E00 <= cp <= 0x9FFF) or (0x3000 <= cp <= 0x303F)


def check_fonts(root: str) -> int:
    from fontTools.ttLib import TTFont

    locale_chars = collect_locale_chars(root)
    ok = True
    for rel_path in FONT_PATHS:
        path = os.path.join(root, rel_path)
        font = TTFont(path)
        cmap = font.getBestCmap() or {}
        missing_required = sorted(
            ch for ch in locale_chars if _requires_pixel_glyph(ch) and ord(ch) not in cmap
        )
        fallback_syms = sorted(
            ch for ch in locale_chars if not _requires_pixel_glyph(ch) and ord(ch) not in cmap
        )
        size_kb = os.path.getsize(path) / 1024.0
        print(
            f"{rel_path}: {size_kb:.1f} KB, {len(font.getGlyphOrder())} glyphs, "
            f"missing ASCII/CJK={len(missing_required)}, system-fallback symbols={len(fallback_syms)}"
        )
        if missing_required:
            print("  Missing required:", "".join(missing_required[:40]))
            ok = False
    return 0 if ok else 1


def subset_fonts(root: str) -> int:
    from fontTools.subset import Options, Subsetter
    from fontTools.ttLib import TTFont

    keep = collect_keep_chars(root)
    locale_chars = collect_locale_chars(root)
    total_before = 0
    total_after = 0

    for rel_path in FONT_PATHS:
        path = os.path.join(root, rel_path)
        before = os.path.getsize(path)
        total_before += before
        font = TTFont(path)
        orig_cmap = set((font.getBestCmap() or {}).keys())
        orig_glyphs = len(font.getGlyphOrder())

        opts = Options()
        opts.notdef_outline = True
        opts.recommended_glyphs = True
        opts.layout_features = ["*"]
        opts.name_IDs = ["*"]
        opts.name_legacy = True
        opts.name_languages = ["*"]

        subsetter = Subsetter(options=opts)
        subsetter.populate(text="".join(keep))
        subsetter.subset(font)

        new_cmap = set((font.getBestCmap() or {}).keys())
        dropped_locale = sorted(
            ch for ch in locale_chars if ord(ch) in orig_cmap and ord(ch) not in new_cmap
        )
        if dropped_locale:
            print(f"ERROR: subsetting dropped locale chars in {rel_path}: {''.join(dropped_locale)}", file=sys.stderr)
            return 1

        fd, tmp_path = tempfile.mkstemp(dir=os.path.dirname(path), suffix=".ttf")
        os.close(fd)
        try:
            font.save(tmp_path)
            os.replace(tmp_path, path)
        except Exception:
            if os.path.exists(tmp_path):
                os.unlink(tmp_path)
            raise

        after = os.path.getsize(path)
        total_after += after
        print(
            f"{rel_path}: {before/1024:.1f} KB ({orig_glyphs} glyphs) -> "
            f"{after/1024:.1f} KB ({len(font.getGlyphOrder())} glyphs)"
        )

    saved_kb = (total_before - total_after) / 1024.0
    pct = (1.0 - total_after / total_before) * 100.0 if total_before else 0.0
    print(f"Total: {total_before/1024:.1f} KB -> {total_after/1024:.1f} KB (saved {saved_kb:.1f} KB / {pct:.1f}%)")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description="Subset bundled Fusion Pixel fonts.")
    parser.add_argument("--check", action="store_true", help="Verify bundled fonts cover all locale glyphs.")
    args = parser.parse_args()
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    return check_fonts(root) if args.check else subset_fonts(root)


if __name__ == "__main__":
    raise SystemExit(main())
