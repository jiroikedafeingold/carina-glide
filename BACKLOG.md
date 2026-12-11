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

## Done: Orion Nebula and Milky Way core

Added 2026-12-10 as downloadable images, tiled from NASA's lossless TIFFs. The Milky Way core is
NASA's half-scale release, because the 10-gigapixel original isn't offered for download.

## Zoomed-out "Here be dragons" for the downloadable images

The zoomed-out ornaments are hand-placed in Carina's margins, so they only appear on Carina. The
zoomed-in inscription works on every image. Hand-placing ornaments in the black margins of the
other images (Fornax A and Abell 3128 have large ones) would bring the old-map touch back at
the zoomed-out view.

## Apple TV version

Requested 2026-12-11. Bring Carina Glide to tvOS so the images fill a living-room screen.

**Controls (Siri Remote)**
- **Touch surface:** swipe up or down on the clickpad to zoom in or out, and swipe left or right
  to scroll sideways. This needs the remote's touch mode on: Settings > Remotes and Devices >
  Clickpad set to "Clickpad and Touch". An app can't change that setting. On first launch, and
  whenever swipes aren't arriving, show a short, friendly prompt explaining where to turn it
  on, with a "Don't show again" option.
- **Outer ring clicks:** up, down, left and right move across the image, with press-and-hold
  to keep gliding. Ease in and out, like the iPhone glide, rather than jumping.
- **Clickpad-only fallback:** if touch is off, clicks alone should still be enough, for example
  center click to zoom in a step and Play/Pause to zoom out a step.

**Keeping the menu**
- Apple requires the Back (Menu) button at the top level to return to the Home Screen, so it
  can't be the only way into settings.
- Option A: Play/Pause opens the menu overlay, and Back closes it.
- Option B: long-press the center of the clickpad to open the menu, which mirrors "rest a
  finger" on iPhone.
- Either way, show the hint once ("Press ▶︎❙❙ for Settings") and list it in How to Use.
- The menu reuses Settings: Image picker, Bookmarks, Stroll, About the Image, plus
  remote-specific speed sliders. Tilt settings are hidden on tvOS.

**Notes**
- Tilt doesn't apply. Stroll mode is a natural screen-saver-like default on TV.
- CATiledLayer, the tile pyramid and Background Assets all work on tvOS. Asset packs need
  "tvOS" in their manifests' platforms, and the app record needs the tvOS platform added.
  Carina (604 MB) can stay built in.
- Layout at 1080p and 4K, with focus-engine-friendly menus, safe-area margins for TV overscan,
  and larger type.
- tvOS storage is tight on some models. Show download sizes clearly and make Remove easy.
