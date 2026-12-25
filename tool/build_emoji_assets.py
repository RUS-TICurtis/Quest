"""
Reproducible emoji asset builder for Quest:
1. Fetches MIT-licensed Microsoft Fluent 3D base emojis (excluding 5x skin-tone
   duplicates) and packs them into a single 16-column 72x72 WebP sprite sheet
   at `assets/emojis/fluent_3d_sheet.webp` (~1.5-2.2 MB).
2. Fetches top ~64 Google Noto Animated Emoji Lottie JSONs (CC BY 4.0) and
   gzip-compresses them into `assets/emojis/lottie/<hex>.tgs` (~0.7-1.2 MB).
3. Generates `lib/core/emoji/fluent_3d_atlas_map.dart` with lookup tables.
"""

from __future__ import annotations

import concurrent.futures
import gzip
import io
import json
import math
import os
import tarfile
import urllib.request
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = ROOT / "assets" / "emojis"
LOTTIE_DIR = OUT_DIR / "lottie"
DART_MAP_PATH = ROOT / "lib" / "core" / "emoji" / "fluent_3d_atlas_map.dart"

CELL_SIZE = 72
COLUMNS = 16
WEBP_QUALITY = 80
SKIN_TONES = {"1f3fb", "1f3fc", "1f3fd", "1f3fe", "1f3ff"}

# Top expressive emojis bundled as gzip-compressed Google Noto Animated .tgs
NOTO_LOTTIE_EMOJIS = [
    "😀", "😃", "😄", "😁", "😆", "😅", "🤣", "😂",
    "🙂", "😉", "😊", "😇", "🥰", "😍", "🤩", "😘",
    "😋", "😛", "😜", "🤪", "🤨", "🧐", "🤓", "😎",
    "🥳", "😏", "😒", "😞", "😔", "😟", "😕", "🙁",
    "🥺", "😢", "😭", "😤", "😠", "😡", "🤬", "🤯",
    "😳", "🥵", "🥶", "😱", "😨", "😰", "🤗", "🤔",
    "🤭", "🤫", "🤥", "🫠", "🫡", "😴", "🤤", "😵",
    "🤮", "🤧", "😷", "🤒", "🤕", "🤠", "👻", "💀",
    "👽", "🤖", "💩", "👀", "❤️", "🧡", "💛", "💚",
    "💙", "💜", "🖤", "🤍", "💔", "🔥", "✨", "💯",
    "🎉", "🎊", "🚀", "⚡", "🏆", "👑", "💎", "🎯",
    "👍", "👎", "👏", "🙌", "🙏", "🤝", "✌️", "💪",
]


def fetch_bytes(url: str, timeout: int = 12) -> bytes | None:
    req = urllib.request.Request(url, headers={"User-Agent": "QuestEmojiBuilder/1.0"})
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            if resp.status == 200:
                return resp.read()
    except Exception:
        return None
    return None


def hex_no_fe0f(emoji: str, sep: str = "-") -> str:
    return sep.join(f"{ord(c):x}" for c in emoji if ord(c) != 0xFE0F)


def hex_to_emoji(hex_str: str) -> str | None:
    try:
        parts = [int(p, 16) for p in hex_str.split("-")]
        return "".join(chr(p) for p in parts)
    except Exception:
        return None


def build_fluent_sprite_sheet() -> dict[str, int]:
    """Download the single @lobehub/fluent-emoji-3d npm tarball once (~3s) and
    pack all base (non-skin-tone, non-flag) 72x72 WebPs into one sprite sheet."""
    meta_raw = fetch_bytes(
        "https://registry.npmmirror.com/@lobehub/fluent-emoji-3d/latest", timeout=20
    ) or fetch_bytes(
        "https://registry.npmjs.org/@lobehub/fluent-emoji-3d/latest", timeout=20
    )
    if not meta_raw:
        raise RuntimeError("Failed to fetch @lobehub/fluent-emoji-3d package metadata.")
    tarball_url = json.loads(meta_raw.decode("utf-8"))["dist"]["tarball"]
    print(f"Downloading Fluent 3D tarball: {tarball_url}", flush=True)
    tgz_bytes = fetch_bytes(tarball_url, timeout=90)
    if not tgz_bytes:
        raise RuntimeError("Failed to download @lobehub/fluent-emoji-3d tarball.")

    entries: list[tuple[str, bytes]] = []
    with tarfile.open(fileobj=io.BytesIO(tgz_bytes), mode="r:gz") as tf:
        for member in tf.getmembers():
            if not member.isfile() or not member.name.endswith(".webp"):
                continue
            if "/assets/" not in member.name:
                continue
            code = os.path.basename(member.name)[:-5].lower()
            parts = set(code.split("-"))
            if parts & SKIN_TONES:
                continue
            codepoints = [
                int(p, 16)
                for p in code.split("-")
                if all(ch in "0123456789abcdef" for ch in p)
            ]
            if len(codepoints) == 2 and all(0x1F1E6 <= cp <= 0x1F1FF for cp in codepoints):
                continue
            f = tf.extractfile(member)
            if f:
                entries.append((code, f.read()))

    entries.sort(key=lambda x: x[0])
    print(f"Extracted {len(entries)} base Fluent 3D emojis from tarball.", flush=True)

    images: list[tuple[str, Image.Image]] = []
    for code, raw in entries:
        try:
            im = Image.open(io.BytesIO(raw)).convert("RGBA")
            im = im.resize((CELL_SIZE, CELL_SIZE), Image.Resampling.LANCZOS)
            images.append((code, im))
        except Exception:
            continue

    count = len(images)
    rows = math.ceil(count / COLUMNS)
    sheet = Image.new("RGBA", (COLUMNS * CELL_SIZE, rows * CELL_SIZE), (0, 0, 0, 0))
    unicode_to_index: dict[str, int] = {}

    for idx, (code, im) in enumerate(images):
        col = idx % COLUMNS
        row = idx // COLUMNS
        sheet.paste(im, (col * CELL_SIZE, row * CELL_SIZE), im)
        emoji_char = hex_to_emoji(code)
        if emoji_char:
            unicode_to_index[emoji_char] = idx

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    sheet_path = OUT_DIR / "fluent_3d_sheet.webp"
    sheet.save(sheet_path, "WEBP", quality=WEBP_QUALITY, method=6)
    size_kb = sheet_path.stat().st_size / 1024
    print(f"Saved {sheet_path} ({count} glyphs, {sheet.width}x{sheet.height}px, {size_kb:.1f} KB)", flush=True)
    return unicode_to_index


def build_noto_tgs_pack() -> list[str]:
    LOTTIE_DIR.mkdir(parents=True, exist_ok=True)
    # Remove stale .tgs files
    for old in LOTTIE_DIR.glob("*.tgs"):
        old.unlink()

    unique_hexes = sorted({hex_no_fe0f(e, sep="_") for e in NOTO_LOTTIE_EMOJIS})

    def download_tgs(code: str) -> str | None:
        url = f"https://fonts.gstatic.com/s/e/notoemoji/latest/{code}/lottie.json"
        raw = fetch_bytes(url, timeout=12)
        if not raw:
            return None
        # Validate JSON before gzipping
        try:
            json.loads(raw.decode("utf-8"))
        except Exception:
            return None
        out_path = LOTTIE_DIR / f"{code}.tgs"
        with gzip.open(out_path, "wb", compresslevel=9) as gz:
            gz.write(raw)
        return code

    bundled: list[str] = []
    with concurrent.futures.ThreadPoolExecutor(max_workers=16) as pool:
        for code in pool.map(download_tgs, unique_hexes):
            if code:
                bundled.append(code)

    total_kb = sum(p.stat().st_size for p in LOTTIE_DIR.glob("*.tgs")) / 1024
    print(f"Saved {len(bundled)} .tgs Noto Animated emojis ({total_kb:.1f} KB total)")
    return sorted(bundled)


def write_dart_map(unicode_to_index: dict[str, int], lottie_hexes: list[str]) -> None:
    atlas_json = OUT_DIR / "fluent_3d_atlas.json"
    payload = {
        "columns": COLUMNS,
        "cellSize": float(CELL_SIZE),
        "sprites": unicode_to_index,
        "lottieHex": lottie_hexes,
    }
    atlas_json.write_text(
        json.dumps(payload, ensure_ascii=False, separators=(",", ":")),
        encoding="utf-8",
    )
    print(
        f"Wrote {atlas_json} ({len(unicode_to_index)} sprites, "
        f"{len(lottie_hexes)} .tgs, {atlas_json.stat().st_size / 1024:.1f} KB)",
        flush=True,
    )


def main() -> None:
    unicode_to_index = build_fluent_sprite_sheet()
    lottie_hexes = build_noto_tgs_pack()
    write_dart_map(unicode_to_index, lottie_hexes)


if __name__ == "__main__":
    main()
