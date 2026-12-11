#!/usr/bin/env python3
"""Builds the app's tile pyramid from a Deep Zoom (DZI) image, for images whose full resolution
is only published through a zoomable viewer (the Milky Way core: NASA's largest download is half
scale, but STScI's viewer serves the full 97,501 x 107,819 mosaic).

Usage:
    python3 -I Scripts/make_tiles_from_deepzoom.py MANIFEST_URL CACHE_DIR DESTINATION PREFIX

1. Downloads the full-resolution level's tiles into CACHE_DIR (resumable; already-downloaded tiles
   are skipped, so rerun it after an interruption).
2. Writes (resumably) the same output as make_tiles.py: 512 px JPEG tiles {prefix}_L{level}_{col}_{row}.jpg
   for 6 levels, plus {prefix}_overview.jpg. It works one tile at a time, so the whole image never
   has to fit in memory.
"""
import math
import os
import re
import sys
import time
import urllib.error
import urllib.request
from concurrent.futures import ThreadPoolExecutor, ProcessPoolExecutor

from PIL import Image, ImageFile

# Optimized encoding needs a whole compressed tile in one buffer; dense star fields overflow
# Pillow's default ("broken data stream").
ImageFile.MAXBLOCK = 8 << 20

TILE = 512
LEVELS = 6
QUALITY = 92        # same as make_tiles.py
SUBSAMPLING = 0     # 4:4:4
OVERVIEW_WIDTH = 2048
DOWNLOAD_WORKERS = 16
USER_AGENT = "CarinaGlideTileBuilder/1.0"


def fetch(url, attempts=6):
    for attempt in range(attempts):
        try:
            request = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
            with urllib.request.urlopen(request, timeout=60) as response:
                return response.read()
        except (urllib.error.URLError, TimeoutError, ConnectionError):
            if attempt == attempts - 1:
                raise
            time.sleep(2 ** attempt)


def read_manifest(url):
    text = fetch(url).decode()
    value = lambda name: re.search(rf'{name}="([^"]+)"', text).group(1)
    return int(value("Width")), int(value("Height")), int(value("TileSize")), int(value("Overlap")), value("Format")


def download_level(base, level, columns, rows, cache, extension):
    os.makedirs(cache, exist_ok=True)
    wanted = [(c, r) for r in range(rows) for c in range(columns)
              if not os.path.exists(os.path.join(cache, f"{c}_{r}.{extension}"))]
    print(f"{columns * rows} source tiles, {len(wanted)} to download", flush=True)
    done = 0
    start = time.time()

    def one(cr):
        c, r = cr
        data = fetch(f"{base}/{level}/{c}_{r}.{extension}")
        path = os.path.join(cache, f"{c}_{r}.{extension}")
        with open(path + ".part", "wb") as file:
            file.write(data)
        os.replace(path + ".part", path)  # never leave a truncated tile behind

    with ThreadPoolExecutor(max_workers=DOWNLOAD_WORKERS) as pool:
        for _ in pool.map(one, wanted):
            done += 1
            if done % 2000 == 0:
                rate = done / (time.time() - start)
                print(f"  {done}/{len(wanted)} ({rate:.0f}/s, about {(len(wanted) - done) / rate / 60:.0f} min left)",
                      flush=True)


# --- Pyramid building (module-level so worker processes can use it) ---

def save(image, path):
    # Write then rename, so an interrupted run never leaves a truncated tile that looks finished.
    image.save(path + ".part", "JPEG", quality=QUALITY, subsampling=SUBSAMPLING, optimize=True)
    os.replace(path + ".part", path)


def build_base_tile(job):
    """Level 0 tile from the 2x2 source tiles it covers, trimming the Deep Zoom overlap."""
    column, row, width, height, source_tile, overlap, cache, extension, destination, prefix = job
    if os.path.exists(os.path.join(destination, f"{prefix}_L0_{column}_{row}.jpg")):
        return  # already built by an earlier, interrupted run
    x0, y0 = column * TILE, row * TILE
    w, h = min(TILE, width - x0), min(TILE, height - y0)
    canvas = Image.new("RGB", (w, h))
    per = TILE // source_tile
    for dr in range(per):
        for dc in range(per):
            c, r = column * per + dc, row * per + dr
            if c * source_tile >= width or r * source_tile >= height:
                continue
            with Image.open(os.path.join(cache, f"{c}_{r}.{extension}")) as piece:
                piece = piece.convert("RGB")
                left = overlap if c > 0 else 0
                top = overlap if r > 0 else 0
                cw = min(source_tile, width - c * source_tile)
                ch = min(source_tile, height - r * source_tile)
                canvas.paste(piece.crop((left, top, left + cw, top + ch)), (dc * source_tile, dr * source_tile))
    save(canvas, os.path.join(destination, f"{prefix}_L0_{column}_{row}.jpg"))


def build_reduced_tile(job):
    """Level k tile: the four level k-1 tiles it covers, halved."""
    level, column, row, below_columns, below_rows, destination, prefix = job
    if os.path.exists(os.path.join(destination, f"{prefix}_L{level}_{column}_{row}.jpg")):
        return
    pieces = {}
    for dr in range(2):
        for dc in range(2):
            c, r = 2 * column + dc, 2 * row + dr
            if c < below_columns and r < below_rows:
                pieces[(dc, dr)] = Image.open(os.path.join(destination, f"{prefix}_L{level - 1}_{c}_{r}.jpg")).convert("RGB")
    w = sum(pieces[(dc, 0)].width for dc in range(2) if (dc, 0) in pieces)
    h = sum(pieces[(0, dr)].height for dr in range(2) if (0, dr) in pieces)
    canvas = Image.new("RGB", (w, h))
    for (dc, dr), piece in pieces.items():
        canvas.paste(piece, (dc * TILE, dr * TILE))
    save(canvas.reduce(2), os.path.join(destination, f"{prefix}_L{level}_{column}_{row}.jpg"))


def main():
    manifest_url, cache, destination, prefix = sys.argv[1:5]
    width, height, source_tile, overlap, extension = read_manifest(manifest_url)
    if TILE % source_tile:
        raise SystemExit(f"Source tile size {source_tile} must divide {TILE}")
    top_level = math.ceil(math.log2(max(width, height)))
    base = manifest_url.rsplit(".", 1)[0] + "_files"
    print(f"{width} x {height}, Deep Zoom level {top_level}, {source_tile} px tiles", flush=True)

    download_level(base, top_level, math.ceil(width / source_tile), math.ceil(height / source_tile),
                   cache, extension)

    os.makedirs(destination, exist_ok=True)
    start = time.time()
    level_width, level_height = width, height
    with ProcessPoolExecutor() as pool:
        for level in range(LEVELS):
            columns, rows = math.ceil(level_width / TILE), math.ceil(level_height / TILE)
            if level == 0:
                jobs = [(c, r, width, height, source_tile, overlap, cache, extension, destination, prefix)
                        for r in range(rows) for c in range(columns)]
                list(pool.map(build_base_tile, jobs, chunksize=64))
            else:
                jobs = [(level, c, r, below_columns, below_rows, destination, prefix)
                        for r in range(rows) for c in range(columns)]
                list(pool.map(build_reduced_tile, jobs, chunksize=64))
            print(f"level {level}: {level_width}x{level_height}, {columns * rows} tiles, "
                  f"{time.time() - start:.0f}s elapsed", flush=True)
            below_columns, below_rows = columns, rows
            if level < LEVELS - 1:
                level_width, level_height = math.ceil(level_width / 2), math.ceil(level_height / 2)

    # Overview: stitch the smallest level and scale it to the standard width.
    columns, rows = math.ceil(level_width / TILE), math.ceil(level_height / TILE)
    canvas = Image.new("RGB", (level_width, level_height))
    for r in range(rows):
        for c in range(columns):
            with Image.open(os.path.join(destination, f"{prefix}_L{LEVELS - 1}_{c}_{r}.jpg")) as piece:
                canvas.paste(piece.convert("RGB"), (c * TILE, r * TILE))
    overview_height = round(level_height * OVERVIEW_WIDTH / level_width)
    canvas.resize((OVERVIEW_WIDTH, overview_height), Image.LANCZOS).save(
        os.path.join(destination, f"{prefix}_overview.jpg"), "JPEG", quality=90, subsampling=SUBSAMPLING, optimize=True)
    print(f"done in {time.time() - start:.0f}s", flush=True)


if __name__ == "__main__":
    main()
