# Carina Glide

Tilt-to-fly explorer for NASA's Roman Space Telescope image of the Carina Nebula Complex.

## Image source

The app is built from the full-resolution image NASA released on December 7, 2026:

- Image page: https://science.nasa.gov/asset/roman/carina-nebula-complex/
- News release: https://science.nasa.gov/missions/roman-space-telescope/nasas-roman-sees-stellar-melting-pot-in-carina-nebula-complex/
- Credit: NASA, STScI, Caltech/IPAC. Image Processing: Joseph DePasquale (STScI), Alyssa Pagan (STScI), Robert Hurt (Caltech/IPAC), Dario Fadda (STScI), Maxime Rizzo (NASA-GSFC)

Neither the 1.3 GB original nor the tiles generated from it are stored in git. After cloning,
download the original and generate the tiles (both steps below) before building. Without the
tiles the app builds but shows a black screen.

## Downloading the original

From the repository root:

```sh
mkdir -p "Source Image"
curl -L --fail -o "Source Image/carina_nebula_45680x28406.jpg" \
  "https://assets.science.nasa.gov/content/dam/science/missions/rst/releases/2026/12/STScI-01M9127D0NP9VQR3GVYXKY7AYM.jpg/jcr:content/renditions/100.jpg"
```

This is the "100%, JPG, 45680 × 28406" download on the image page. Check the download:

```sh
shasum -a 256 "Source Image/carina_nebula_45680x28406.jpg"
# expect 4a86bb0bff7898fb310994ccad8ba9297a4e641906339496a9ac9b701069ebf3
# size   1,297,639,773 bytes
```

If NASA ever changes the file, the checksum will differ; it was recorded on 2026-12-09.

## Generating the tiles

Requires Python 3 with Pillow (`pip3 install Pillow`) and about 4 GB of free memory. Takes about
30 seconds on an Apple silicon Mac.

```sh
python3 -I Scripts/make_tiles.py "Source Image/carina_nebula_45680x28406.jpg" "Carina Explorer/Tiles"
```

This writes 6,737 JPEG files (about 604 MB, quality 92 with full 4:4:4 color): a 6-level pyramid of 512-pixel tiles plus
`carina_overview.jpg`. If you change the tile size or level count in the script, update the
matching constants in `Carina Explorer/TilePyramid.swift`.
