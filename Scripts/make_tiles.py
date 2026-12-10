#!/usr/bin/env python3
"""Slice a full-resolution NASA JPEG into the tile pyramid the app renders.

Usage:
    python3 -I Scripts/make_tiles.py SOURCE DESTINATION [PREFIX]

    # Carina, bundled in the app:
    python3 -I Scripts/make_tiles.py "Source Image/carina_nebula_45680x28406.jpg" \
        "Carina Explorer/Tiles"
    # A downloadable image (see Scripts/make_asset_packs.sh):
    python3 -I Scripts/make_tiles.py lmc.jpg AssetPacks/Images/lmc lmc

Output (all flat in one folder, names are unique so Xcode can flatten them):
    {prefix}_L{level}_{column}_{row}.jpg   512 px tiles; level k is the image downscaled by 2**k
    {prefix}_overview.jpg                  2048 px wide whole-image placeholder
PREFIX defaults to "carina". The Swift side (RomanImage.swift) lists each image's pixel size;
the tile size and level count are shared.
"""
import os
import sys
import time

from PIL import Image, ImageFile

Image.MAX_IMAGE_PIXELS = None  # the sources are over a gigapixel; that is expected
# Optimized encoding needs the whole compressed tile in one buffer; very dense star-field tiles
# overflow Pillow's default and fail with "Suspension not allowed here".
ImageFile.MAXBLOCK = 8 << 20

TILE = 512
LEVELS = 6
# NASA's original is near-lossless (quality ~99, full 4:4:4 color). Quality 92 with full color
# resolution keeps the background grain and colored diffraction spikes visually identical to it at
# full zoom; going higher costs much more size for no visible gain. 4:2:0 color subsampling was
# measurably smearing small colored stars, so it is turned off.
QUALITY = 92
SUBSAMPLING = 0  # 4:4:4
OVERVIEW_WIDTH = 2048

source, destination = sys.argv[1], sys.argv[2]
prefix = sys.argv[3] if len(sys.argv) > 3 else "carina"
os.makedirs(destination, exist_ok=True)

start = time.time()
image = Image.open(source)
image.load()
if image.mode != "RGB":
    image = image.convert("RGB")
print(f"decoded {image.size} in {time.time() - start:.0f}s", flush=True)

for level in range(LEVELS):
    width, height = image.size
    columns = (width + TILE - 1) // TILE
    rows = (height + TILE - 1) // TILE
    for row in range(rows):
        for column in range(columns):
            box = (column * TILE, row * TILE,
                   min((column + 1) * TILE, width), min((row + 1) * TILE, height))
            path = os.path.join(destination, f"{prefix}_L{level}_{column}_{row}.jpg")
            image.crop(box).save(path, "JPEG", quality=QUALITY, subsampling=SUBSAMPLING, optimize=True)
    print(f"level {level}: {width}x{height}, {columns * rows} tiles, "
          f"{time.time() - start:.0f}s elapsed", flush=True)

    if width <= 4096 and not os.path.exists(os.path.join(destination, f"{prefix}_overview.jpg")):
        overview_height = round(height * OVERVIEW_WIDTH / width)
        image.resize((OVERVIEW_WIDTH, overview_height), Image.LANCZOS).save(
            os.path.join(destination, f"{prefix}_overview.jpg"), "JPEG", quality=90, subsampling=SUBSAMPLING, optimize=True)
        print("wrote overview", flush=True)

    if level < LEVELS - 1:
        image = image.reduce(2)

print(f"done in {time.time() - start:.0f}s", flush=True)
