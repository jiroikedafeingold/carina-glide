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
