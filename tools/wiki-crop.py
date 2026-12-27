#!/usr/bin/env python3
"""Turn the raw wiki pictures (tools/screenshots.sh) into the JPGs of the wiki.

Usage: wiki-crop.py RAW_DIR OUT_DIR
  RAW_DIR: script-output/wiki/ with <name>__<kind>.png (kind: window, world, scene)
  OUT_DIR: <name>.jpg are written here
window: cropped to the window at the top left (the background is transparent; toolbar, minimap and other
        panels stand apart and are left out), original size.
world/scene: scaled down to 1000 pixels width (smaller pictures stay as they are).
"""
import sys
from pathlib import Path

from PIL import Image, ImageDraw

WIDTH = 1000


def crop_window(image: Image.Image) -> Image.Image:
    """Bounding box of the window at the top left (the helper puts it there, at 8/60 × display scale)."""
    mask = image.getchannel("A").point(lambda v: 255 if v > 128 else 0)
    start = next(((x, x + 52) for x in range(4, 200) if mask.getpixel((x, x + 52)) == 255), None)
    if start is None:
        return image
    ImageDraw.floodfill(mask, start, 128)
    box = mask.point(lambda v: 255 if v == 128 else 0).getbbox()
    return image.crop(box) if box else image


def scale(image: Image.Image) -> Image.Image:
    if image.width <= WIDTH:
        return image
    height = round(image.height * WIDTH / image.width)
    return image.resize((WIDTH, height), Image.LANCZOS)


def main() -> int:
    raw, out = Path(sys.argv[1]), Path(sys.argv[2])
    out.mkdir(parents=True, exist_ok=True)
    count = 0
    for path in sorted(raw.glob("*__*.png")):
        name, kind = path.stem.rsplit("__", 1)
        image = Image.open(path).convert("RGBA")
        image = (crop_window(image) if kind == "window" else scale(image)).convert("RGB")
        image.save(out / f"{name}.jpg", quality=90)
        print(f"{name}.jpg {image.width}x{image.height}")
        count += 1
    print(f"{count} Bilder nach {out}")
    return 0 if count else 1


if __name__ == "__main__":
    sys.exit(main())
