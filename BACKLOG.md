# Backlog

## Done: Tilt neutral "Held" vs "Tabletop" setting

Shipped 2026-12-10 as Settings > Tilt > Holding Style (In Hand / Tabletop), with a
Sensitivity slider alongside. Original notes below.

Today the tilt neutral is captured from however the phone is being held when the view appears
(after the phone is briefly still) and is nudged toward the current angle whenever the user sits
pinned at a zoom limit or an image edge. Add a user setting with explicit modes instead:

- **Held** (default): neutral assumes a typical in-hand grip, roughly 30 to 45 degrees back
  from vertical, so the app behaves the same at every launch regardless of what the phone was
  doing when it opened. Keep the self-healing so individual grips still converge.
- **Tabletop**: neutral assumes the phone is lying flat or nearly flat, for use propped on a
  desk or table, where "forward" and "back" are small lifts of the far or near edge.

Also worth exposing alongside it: the full-tilt angle (currently 12 degrees forward/back and
10 degrees side to side) as a sensitivity slider.

Where the numbers live: `Carina Explorer/TiltNavigator.swift`, constants at the top.

## Orion Nebula and Milky Way core

Two more of Roman's first images, skipped for now (2026-12-10):

- **Orion Nebula:** NASA's largest JPEG is 55,320 × 57,844 but heavily compressed (197 MB, 4:2:0
  color). It might be worth tiling from the 4.8 GB TIFF instead.
- **Milky Way core:** the 10-gigapixel original isn't offered. The largest download is half
  scale (48,751 × 53,910 JPEG, or a 6.1 GB TIFF).

Both are 2.6 to 3.2 gigapixels, so `make_tiles.py` would need 8 to 10 GB of memory, or slicing
in strips, and probably a 7th pyramid level. Adding either one means a new entry in
`RomanImage.swift`, a thumbnail, a line in `Scripts/make_asset_packs.sh`, and translations.

## Zoomed-out "Here be dragons" for the downloadable images

The zoomed-out ornaments are hand-placed in Carina's margins, so they only appear on Carina. The
zoomed-in inscription works on every image. Hand-placing ornaments in the black margins of the
other images (Fornax A and Abell 3128 have large ones) would bring the old-map touch back at
the zoomed-out view.
