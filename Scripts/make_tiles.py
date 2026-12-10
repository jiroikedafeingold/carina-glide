#!/usr/bin/env python3
"""Slice the full-resolution Carina Nebula JPEG into the tile pyramid the app renders.

Usage:
    python3 -I Scripts/make_tiles.py "Source Image/carina_nebula_45680x28406.jpg" \
        "Carina Explorer/Tiles"

Output (all flat in one folder, names are unique so Xcode can flatten them):
    carina_L{level}_{column}_{row}.jpg   512 px tiles; level k is the image downscaled by 2**k
    carina_overview.jpg                  2048 px wide whole-image placeholder
The Swift side (TilePyramid.swift) hard-codes the image size, tile size and level count.
"""
import os
import sys
import time

from PIL import Image

Image.MAX_IMAGE_PIXELS = None  # the source is 1.3 gigapixels; that is expected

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
            path = os.path.join(destination, f"carina_L{level}_{column}_{row}.jpg")
            image.crop(box).save(path, "JPEG", quality=QUALITY, subsampling=SUBSAMPLING, optimize=True)
    print(f"level {level}: {width}x{height}, {columns * rows} tiles, "
          f"{time.time() - start:.0f}s elapsed", flush=True)

    if width <= 4096 and not os.path.exists(os.path.join(destination, "carina_overview.jpg")):
        overview_height = round(height * OVERVIEW_WIDTH / width)
        image.resize((OVERVIEW_WIDTH, overview_height), Image.LANCZOS).save(
            os.path.join(destination, "carina_overview.jpg"), "JPEG", quality=90, subsampling=SUBSAMPLING, optimize=True)
        print("wrote overview", flush=True)

    if level < LEVELS - 1:
        image = image.reduce(2)

print(f"done in {time.time() - start:.0f}s", flush=True)
