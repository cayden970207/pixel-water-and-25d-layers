# Pixel Water Archetypes & 2.5D Layer Cheatsheet

Battle-tested formulas, tangent vectors, underbed de-foaming rules, and debugging recipes proven on **I10**, **E08 (Coastal Pavilion)**, and **E03 (Maple Cliff Waterfall)**.

---

## 1. Unified `*_water_640.png` RGB Channel Contract

| `R` (`wtype`) | Archetype | FPS | `G` Channel | `B` Channel |
| :---: | :--- | :---: | :--- | :--- |
| `0` | Dry land / Bridge / Exposed boulders / Boat / Lily pads / Lotuses / Foliage | — | Unused (`0`) | Unused (`0`) |
| `32` | Beach Wet-Sand Swash Zone | `7` | `clamp(64 + sdf * 2, 0, 255)` (`sdf < 0`, inland distance from mean waterline) | `clamp(obs_d * 4, 0, 255)` |
| `96` | Plunge Pool / Calm Pond / Lake | `7` | `clamp(64 + sdf * 2, 0, 255)` (distance to banks, islets, lily pads) | `clamp(plunge_d * 4, 0, 255)` (distance to waterfall plunge impact or splash seed) |
| `128` | Flowing Creek / Mountain Stream | `7` | `clamp(64 + sdf * 2, 0, 255)` (distance to banks, piers, lily pads) | `clamp(obs_d * 4, 0, 255)` |
| `192` | Coastal Ocean Surf | `7` | `clamp(64 + sdf * 2, 0, 255)` (`sdf >= 0`, seaward distance from waterline) | `clamp(obs_d * 4, 0, 255)` (**EXPOSED** dry rocks & boat hulls only!) |
| `224` | Frothy Rapid Drop / Step Cascade | `9` | Unused (`0`) | Unused (`0`) |
| `255` | Multi-Chute Cliff Waterfall | `9` | `clamp(h_above / 0.4, 0, 255)` (vertical pixels above plunge pool impact) | `clamp(edge_d * 4, 0, 255)` (distance to cliff edge or protruding rocks) |

---

## 2. Four Water Archetype Recipes

### A. Coastal Ocean (`192`) + Wet-Sand Swash (`32`)
- **Shoreline Tangent Derivation**: Measure two points `(x1, y1)` and `(x2, y2)` along the mean waterline, normalize `(x2-x1, y2-y1)` to `coast_tangent = (tx, ty)`. Set `u = dot(px, coast_tangent)` and `v_perp = dot(px, (-ty, tx))`.
  - Example (standard 2:1 SW→NE beach): `coast_tangent = (0.8944, -0.4472)`.
- **Asymmetric Wave Surge**: Fast ease-out run-up (`phase < 0.38`), brief crest hang (`0.38..0.50`), slower smoothstep ebb (`0.50..1.00`). As foam recedes across `wtype == 32`, reveal 2-step Bayer-dithered `wet_sand` → `wet_sand2` darkening.
- **Multi-Train Breaking Surf**: Primary swash edge (`edge_sdf`), secondary mid-surf breaking line (`crest2_sdf`), offshore specular crest (`crest3_sdf`), all warped by low-frequency shoreline `wiggle(u, t7)`.
- **Anisotropic 2:1 Parallel Wavelets**: High frequency along `v_perp` (`0.48`), low frequency along `u` (`0.085`), producing elongated dashes strictly parallel to the coast (never polka-dots).
- **Exposed Obstacles ONLY**: Build `obs_d` exclusively from dry exposed boulders, piers, and boat hulls (`wtype = 0`). Submerged underwater reefs stay inside `wtype = 192` so they shimmer beneath translucent turquoise water instead of turning into solid white foam blobs.

### B. Multi-Chute Cliff Waterfall (`255`)
- **Rock Carve-Out**: Mask every protruding brown/grey cliff rock inside the waterfall footprint as `wtype = 0` so water splits naturally into multiple silky chutes around them.
- **Vertical Falling Ribbons (`9 FPS`)**: Scroll strictly along `y` (`y_fast = y - floor(t9 * 48.0)`), with **high X frequency (`0.72`, `0.44`)** and **low Y frequency (`0.11`, `0.085`)**—never equal diagonal `sin(y + x)` which reads as knit herringbone.
- **Billowing Plunge Base**: Where `h_above < 6.5 + splash_wob`, erupt into stepped `foam_hi` / `foam_mid` boil clouds; add subtle edge mist where `edge_d < 1.7`.

### C. Plunge Pool / Calm Lake (`96`)
- **Waterfall Plunge Halo**: Within `plunge_d < 4.5 + wob`, draw churning boil foam; within `plunge_d < 22.0`, emit two staggered expanding broken splash rings (`ring1`, `ring2`).
- **Gentle Contact Ripples**: Modulate bank/islet/lily-pad contact rings (`sdf < 1.15`) by `edge_mod > 0.18` so shaded edges stay organically broken instead of outlining shadows in solid white.
- **Submerged Bed Refraction**: Shift `clean_base` lookup by `±1px` horizontally (`dx`) driven by radial `sin(plunge_d * 0.45 - t7 * 3.8)`, clamped strictly inside matching `wtype` pixels.

### D. Flowing Creek (`128`) & Frothy Rapid Drop (`224`)
- **Directional Flow Coordinates**: Set `creek_flow_dir` to the unit downstream vector (e.g. `(-0.8944, 0.4472)` for NE→SW 2:1 stream).
- **Downstream Pebble Refraction**: Shift base pixels by `dx ∈ {-1, 0, +1}` along the stream so underwater pebbles and sunken stones visibly shimmer beneath moving water.
- **2:1 Elongated Stream Dashes**: Only inside `sdf > 2.2`, draw delicate sparse highlight dashes (`sv > 0.87`) aligned with `u_flow`—never flood the whole creek with solid white.
- **Rapid Drop (`224`)**: Run at `9 FPS` tumbling down `rapid_flow_dir` with 4-level stepped Bayer transition (`foam_hi → foam_mid → aqua_strm → aqua_deep`).

---

## 3. Clean Surf / Chute Underbed De-Foaming (`*_base_clean_640.png`)
To eliminate frozen double-ghosting while preserving 95%+ of the V3.0 artwork bit-for-bit:
1. Identify pixels inside active water zones (`192`, `255`, `224`, or plunge impact zone) whose static RGB is bright/desaturated white foam (e.g., `min(r, g, b) > 165` and `r > 180`, or `g > 185` inside waterfall chutes).
2. Replace ONLY those pixels using a smooth depth-graded turquoise waterbed ramp modulated by `bayer2(x, y)` (sampled from clean adjacent open water in the same scene).
3. Leave deep turquoise water, underwater shadows, pebbles, lotus reflections, and 100% of dry land untouched.

---

## 4. 2.5D Depth & Walkability Quick Reference

- **Depth Formula**: `actor_depth = foot_y + elev_z`.
  - Encode `depth_map.r = clamp(round(D / 2.0), 0, 255)` with `depth_map.a = 255`.
  - Use `depth_map.r = 255, a = 255` (`D = 510`) for always-in-front foreground canopies, arches, or hanging ceiling lanterns.
  - Keep ALL floors, stairs, and bridge walking surfaces at `depth_map.a = 0` so sprites never get their feet clipped.
- **Walkability Footprint**: Check a 5-point 2:1 foot ellipse `(0, 0), (±4, 0), (0, ±2)` against `walk_map.r > 128` for crisp diagonal collision without corner snagging.
- **Arched Bridge Elevation**: Compute smooth parabolic height `elev_z = peak_z * 4 * t * (1 - t)` along bridge span `t ∈ [0..1]`, encoded as `walk_map.g = round(elev_z * 4)`.
- **Web Canvas2D Parity**: When deploying to a browser explorer alongside Godot 4, render `updateSteppedPixelWater()` into an offscreen `640×360` `ImageData` buffer only when the `7/9 FPS` tick changes (~7–9 updates/sec → virtually zero CPU overhead at 60 FPS), and automatically disable legacy geometric `fx.glints` / `fx.waterfalls` overlays whenever `scene.waterMap` is loaded.
