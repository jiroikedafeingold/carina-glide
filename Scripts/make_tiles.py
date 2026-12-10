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
import io
import os
import struct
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



def load_tiff_by_strips(path):
    """Decodes a striped, chunky 8-bit RGB TIFF or BigTIFF one strip at a time.

    NASA's large TIFFs carry metadata that makes libtiff reject the whole file, which leaves
    Pillow with a blank image. Each strip's compressed bytes are wrapped in a minimal standard
    TIFF that Pillow decodes normally (deflate or LZW, with or without a predictor).
    """
    with open(path, "rb") as file:
        header = file.read(16)
        order = "<" if header[:2] == b"II" else ">"
        big = struct.unpack(order + "H", header[2:4])[0] == 43
        file.seek(struct.unpack(order + ("Q" if big else "I"), header[8:16] if big else header[4:8])[0])
        count = struct.unpack(order + ("Q" if big else "H"), file.read(8 if big else 2))[0]
        entry_size, count_format = (20, "HHQ") if big else (12, "HHI")
        sizes = {3: 2, 4: 4, 16: 8}
        formats = {3: "H", 4: "I", 16: "Q"}
        tags = {}
        for _ in range(count):
            raw = file.read(entry_size)
            tag, kind, n = struct.unpack(order + count_format, raw[:struct.calcsize(order + count_format)])
            inline = raw[struct.calcsize(order + count_format):]
            if kind not in formats:
                continue
            length = sizes[kind] * n
            if length <= len(inline):
                data = inline[:length]
            else:
                pointer = struct.unpack(order + ("Q" if big else "I"), inline)[0]
                position = file.tell()
                file.seek(pointer)
                data = file.read(length)
                file.seek(position)
            tags[tag] = list(struct.unpack(order + formats[kind] * n, data))

        width, height = tags[256][0], tags[257][0]
        rows_per_strip = tags.get(278, [height])[0]
        compression, predictor = tags.get(259, [1])[0], tags.get(317, [1])[0]
        if tags[258] != [8, 8, 8] or tags.get(277, [3])[0] != 3 or tags.get(284, [1])[0] != 1:
            raise SystemExit("Only chunky 8-bit RGB TIFFs are supported")

        image = Image.new("RGB", (width, height))
        for index, (offset, length) in enumerate(zip(tags[273], tags[279])):
            rows = min(rows_per_strip, height - index * rows_per_strip)
            file.seek(offset)
            image.paste(decode_strip(file.read(length), width, rows, compression, predictor),
                        (0, index * rows_per_strip))
    return image


def decode_strip(strip, width, rows, compression, predictor):
    """Wraps one compressed RGB strip in a minimal little-endian TIFF and decodes it."""
    data_start = 8 + 2 + 10 * 12 + 4 + 6  # header, entry count, 10 entries, next-IFD, bit depths
    entries = [(256, 4, 1, width), (257, 4, 1, rows), (258, 3, 3, data_start - 6),
               (259, 3, 1, compression), (262, 3, 1, 2), (273, 4, 1, data_start),
               (277, 3, 1, 3), (278, 4, 1, rows), (279, 4, 1, len(strip)), (317, 3, 1, predictor)]
    mini = bytearray(b"II*\x00" + struct.pack("<I", 8) + struct.pack("<H", len(entries)))
    for tag, kind, n, value in entries:
        mini += struct.pack("<HHI", tag, kind, n)
        mini += struct.pack("<HH", value, 0) if kind == 3 and n == 1 else struct.pack("<I", value)
    mini += struct.pack("<I", 0) + struct.pack("<HHH", 8, 8, 8) + strip
    piece = Image.open(io.BytesIO(bytes(mini)))
    piece.load()
    return piece


source, destination = sys.argv[1], sys.argv[2]
prefix = sys.argv[3] if len(sys.argv) > 3 else "carina"
os.makedirs(destination, exist_ok=True)

start = time.time()
if source.lower().endswith((".tif", ".tiff")):
    image = load_tiff_by_strips(source)
else:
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
