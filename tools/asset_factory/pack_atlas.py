import json
from pathlib import Path

from PIL import Image

BASE_DIR = Path(__file__).resolve().parent
PROJECT_ROOT = BASE_DIR.parents[1]
RENDER_DIR = BASE_DIR / "renders"
OUT_ATLAS = PROJECT_ROOT / "assets" / "sprites" / "icons_3d_atlas.webp"
OUT_JSON = PROJECT_ROOT / "assets" / "sprites" / "icons_3d_atlas.json"

CELL_SIZE = 72
COLUMNS = 16


def passes_visual_qa(img: Image.Image, name: str) -> bool:
    alpha = img.getchannel("A")
    bbox = alpha.getbbox()
    if bbox is None:
        print(f"[QA FAIL] {name}: Image is completely transparent.")
        return False

    left, top, right, bottom = bbox
    w, h = img.size
    if left <= 0 or top <= 0 or right >= w or bottom >= h:
        print(f"[QA FAIL] {name}: Pixels touch outer 1px border ({bbox}); increase margin.")
        return False
    return True


def pack():
    OUT_ATLAS.parent.mkdir(parents=True, exist_ok=True)

    valid_tiles = []
    for png_path in sorted(RENDER_DIR.glob("*.png")):
        img = Image.open(png_path).convert("RGBA")
        if passes_visual_qa(img, png_path.stem):
            resized = img.resize((CELL_SIZE, CELL_SIZE), Image.Resampling.LANCZOS)
            valid_tiles.append((png_path.stem, resized))

    if not valid_tiles:
        print("No valid PNGs found to pack.")
        return

    rows = (len(valid_tiles) + COLUMNS - 1) // COLUMNS
    atlas = Image.new("RGBA", (COLUMNS * CELL_SIZE, rows * CELL_SIZE), (0, 0, 0, 0))
    index_by_name = {}

    for idx, (name, tile) in enumerate(valid_tiles):
        col, row = idx % COLUMNS, idx // COLUMNS
        atlas.paste(tile, (col * CELL_SIZE, row * CELL_SIZE))
        index_by_name[name] = idx

    atlas.save(OUT_ATLAS, format="WEBP", quality=82, method=6)

    manifest = {
        "assetPath": f"assets/sprites/{OUT_ATLAS.name}",
        "columns": COLUMNS,
        "cellSize": CELL_SIZE,
        "totalCount": len(valid_tiles),
        "indexByName": index_by_name,
    }
    OUT_JSON.write_text(json.dumps(manifest, indent=2), encoding="utf-8")

    size_kb = OUT_ATLAS.stat().st_size / 1024.0
    print(f"[SUCCESS] Packed {len(valid_tiles)} 3D assets -> {OUT_ATLAS} ({size_kb:.1f} KB)")
    print(f"[SUCCESS] Wrote atlas manifest -> {OUT_JSON}")


if __name__ == "__main__":
    pack()
