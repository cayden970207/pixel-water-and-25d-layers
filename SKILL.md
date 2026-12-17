---
name: pixel-water-and-25d-layers
description: >-
  Turn static 640x360 2:1 isometric pixel-art scenes into living, playable
  Godot 4 and Web 2.5D game scenes with Witchbrook-grade stepped pixel water
  (coastal surf & wet-sand swash, multi-chute cliff waterfalls, plunge pools &
  calm lakes, flowing creeks & frothy rapids), pixel-accurate 2.5D depth
  occlusion, and walk/elevation physics. Use when animating pixel water,
  layering static pixel-art maps for Godot 4 or Canvas2D, building SDF water
  maps, or debugging pixel-water shaders.
---

# Pixel Water & 2.5D Playable Scene Layers (Witchbrook / Godot 4 SOP)

Convert static `640×360` 2:1 isometric pixel-art maps (e.g., crafted with `nb3-pixel-scene-craft`) into living, 4-layer playable game scenes (`base_clean`, `water`, `walk`, `depth`) for Godot 4 and Web Canvas2D.

## Non-Negotiable Visual & Engineering Rules
- **Stepped Low-FPS Cadence + Integer Grid Lock**: Quantize time (`7 FPS` for ocean, creeks, and pools; `9 FPS` for waterfalls and rapids), snap UVs to exact `640×360` integer pixels (`floor(UV * scene_size)` + `filter_nearest`), and use `2×2 Bayer` dithering—never smooth 60 FPS blur, soft AA edges, or floating translucent fog.
- **Clean Surf/Chute Underbed (`*_base_clean_640.png`)**: Before animating, strip ONLY the narrow frozen static white surf ribbon or waterfall chute into Bayer-dithered turquoise base water so animated foam never double-ghosts over painted foam, while preserving 95%+ of the V3.0 artwork bit-for-bit.
- **Zero-PIL Image Tooling**: Use [pixel_layer_utils.py](./scripts/pixel_layer_utils.py) (ImageMagick `magick` raw RGB piping + crash-proof Felzenszwalb `edt_2d` + perimeter `flood_bg_extract`—never assume PIL/FreeType).
- **Universal 2.5D Depth Formula**: `D = y_foot + z_elev`. Keep floors, ramps, stairs, and bridge decks at `depth.a = 0` (zero foot clipping); encode vertical occluders at `depth.a = 255` with `R = G = B = round(D / 2)` (`255` = `510` Always-In-Front foreground).
- **Mandatory 4-Frame Visual QA**: Always render a `2×2` animated filmstrip (`qa_*_4frames.png`) via [pixel_layer_utils.py](./scripts/pixel_layer_utils.py) and inspect it with `read_file` BEFORE wiring live.

---

## 4-Layer PNG Asset Contract (Native `640×360`, Lossless, `filter_nearest`)

| Layer PNG | Channels | Exact Data Contract |
| :--- | :--- | :--- |
| `*_base_clean_640.png` | RGB | Static artwork with ONLY frozen white surf/waterfall foam cleaned to natural turquoise underbed. |
| `*_water_640.png` | RGB | `R` = water zone (`0` dry/props/boats/exposed rocks/lily pads, `32` wet-sand swash, `96` plunge pool/lake, `128` flowing creek, `192` coastal ocean, `224` frothy rapid, `255` cliff waterfall).<br>`G` = shoreline SDF (`64 + sdf*2`, `0.5px` precision; `<64` onto beach swash) OR waterfall height above plunge base (`h_above = g * 0.4`).<br>`B` = distance to exposed obstacles (dry rocks/boat hulls/piers) or plunge impact line (`*4`). |
| `*_walk_640.png` | RGB | **V2.0 SDF Contract** (`encode_walk_sdf`): `R` = continuous Signed Distance Field (`>=128` walkable, `dist_in = (R-128)*0.5px`; `<128` blocked, `dist_out = (128-R)*0.5px`) for gradient-normal wall sliding, doorway corner assist & A* center-of-path bias.<br>`G` = `elev_z * 4` (`0..63.75px` stairs/bridges/decks).<br>`B` = surface material ID (`40` wood, `80` sand footprints, `120` carpet/stairs, `160` trail, `200` stone/marble, `240` wet tidal swash splash droplets). |
| `*_depth_640.png` | RGBA | **V2.0 Depth Contract** (`encode_depth_v2`): `A` = occluder mask (`255` solid / `0` floor), `R` = `floor(D / 2)`, `G` = occluder tag (`0` hard solid wall/railing/prop, `128` overhead tree canopy / roof eave -> `2×2 Bayer` spirit-jade player X-ray silhouette, `255` soft ankle foliage), `B` = `(floor(D) & 1) * 255` (`1px` exact parity -> `D = R*2 + (B>127 ? 1 : 0)`). |

---

## 5-Step Scene Engineering Pipeline

### Step 1 — Audit Scene Geography & Sample Real RGBs
1. Generate a `64×36` coordinate reference overlay using:
   ```bash
   python3 <SKILL_DIR>/scripts/pixel_layer_utils.py grid <src_640.png> <grid_out.png>
   ```
2. Inspect via `read_file` to map shoreline tangents, waterfall chutes, exposed vs. submerged rocks, stairs/bridges, and overhanging occluders.
3. Sample actual scene RGBs of floors, water beds, foam, rocks, and foliage before writing any color predicate.

### Step 2 — Segment Water Archetypes & Build Clean Underbed
1. Assign `wtype` (`R` channel) per pixel and explicitly protect dry props, bridges, boats, **exposed** boulders, lily pads, and lotus flowers as `0`.
2. Compute exact distance fields using crash-proof `edt_2d()` from [pixel_layer_utils.py](./scripts/pixel_layer_utils.py):
   - Coastal ocean (`192` + `32`): signed distance to mean waterline (`G = 64 + sdf*2`) + distance to **exposed** rocks/boats ONLY (`B = obs_d * 4`).
   - Cliff waterfall (`255`): carve out protruding cliff boulders (`wtype = 0`), store vertical height above plunge line in `G`, edge/rock proximity in `B`.
   - Plunge pool (`96`) & flowing creek (`128`): bank/islet/lily-pad distance in `G`, waterfall plunge-impact distance in `B`.
3. Clean only frozen white foam ribbons/chutes in `*_base_clean_640.png` using Bayer-dithered turquoise underbed ramps. Consult [water-archetypes-cheatsheet.md](./references/water-archetypes-cheatsheet.md) for exact formulas, shoreline tangent derivation, and palettes.

### Step 3 — Carve Walkability, Elevation & 2.5D Depth Occluders

**Route A — Direct 3D Blender Raycast (PREFERRED whenever a `.blend` greybox exists, e.g. from `nb3-pixel-scene-craft` Mode A)**:
Never manually hand-trace 2D polygons or color-threshold `flood_bg_extract` when you already have the exact `.blend` orthographic camera that generated the `(+0, +0)` locked pixel art! Run headless Blender (`BVHTree` raycast) in ~3 seconds to extract 100% mathematically exact 3D physics:
1. Partition visible View-Layer meshes into `floor_bvh` (floors, rugs, stair treads, sidewalks) vs `obs_bvh` (walls, pillars, furniture, doors, planters; tag overhead arch rings / pendant lamps / tree canopies as `128` for 2×2 Bayer X-Ray; skip ONLY transparent glass panes, never solid mullions).
2. **16-Bit 3D Orthographic Z-Buffer (`*_depth_3d_zbuf_640.png`)**: Cast orthographic camera rays for all `640×360` pixels and encode exact camera-axis hit distance `t_cam` into `R,G` (`0..65535`, sub-millimeter precision), `B` = occluder tag (`0` solid / `128` overhead X-Ray), `A = 255` on obstacles (`0` on floors). At runtime, test each upright sprite row's exact 3D camera distance `t_sprite(row) = t_foot + dz * cam_fwd.z` against `t_scene` — zero floor leaks, zero color-threshold mistakes (e.g. cream limestone pillars vs Yorkstone paving), and automatic multi-story depth sorting!
3. **3D Capsule Collision & True Z-Height Nav Grid (`*_nav3d_grid.png` + `*_3d_meta.json`)**: On a `10cm` world `(X, Y)` grid, take a 5-point `±6cm` shoe-sole max-`Z` floor sample (bridges tiny 10cm 3D threshold seams), check vertical + waist/chest horizontal capsule rays (`r ≈ 0.22m`, `[z+0.10m..z+1.60m]`) against `obs_bvh`, and BFS-connect walkable components with `|ΔZ| ≤ 0.28m` (climbs real stairs automatically across sunken salons, sidewalks, and raised platforms!).

**Route B — 2D Image-Only Fallback (when NO 3D `.blend` source exists)**:
1. Paint walkable polygons (`R=255`), smooth linear/parabolic elevation ramps for staircases and arched bridges (`G = round(elev_z * 4)`), and surface IDs (`B`).
2. Extract crisp 1-pixel occluder silhouettes (lanterns, tassels, pine needles, railings, arches, furniture) using perimeter `flood_bg_extract()` + `close_mask()` over sampled floor colors—never rough rectangular bounding boxes.
3. Encode each occluder's base ground contact depth `round((ground_y + elev_z) / 2)` into `RGB` with `A = 255`.

### Step 4 — Mandatory Offline 4-Frame & Overlay QA
1. Render three diagnostic artifacts and inspect ALL of them via `read_file`:
   - `qa_*_4frames.png` (`2×2` filmstrip at `t = 0.0, 0.5, 1.0, 1.5s`, via `pixel_layer_utils.py qa-water`)
   - `qa_*_water_mask.png` (false-color zone + SDF contour audit)
   - `qa_*_walk_depth.png` (walkable tint + depth-coded occluder audit)
2. Verify zero frozen foam double-ghosts, zero polka-dot wave grids, zero submerged-reef white blobs, zero waterfall herringbone stripes, and zero harsh cartoon white outlines along shaded creek banks.

### Step 5 — Godot 4 & Live Engine Integration
1. Drop [pixel_water_25d.gdshader](./shaders/pixel_water_25d.gdshader) onto the scene background `Sprite2D` (`TEXTURE = *_base_clean_640.png`, `water_map = *_water_640.png`, set `coast_tangent` / `creek_flow_dir` to match scene geometry).
2. Drop [actor_depth_occlude.gdshader](./shaders/actor_depth_occlude.gdshader) onto every character/NPC `Sprite2D` (`depth_map = *_depth_640.png`, update `actor_depth = position.y + elevation_z` each frame).
3. Wire [scene_layers.gd](./templates/scene_layers.gd) (5-point foot ellipse collision + `L`-key 4-state debug inspector) and [player_25d.gd](./templates/player_25d.gd) (2:1 isometric multi-tangent wall sliding + slope speed scaling).
4. If also running in a Web Canvas2D explorer, mirror the stepped water renderer (`updateSteppedPixelWater`) and suppress any legacy geometric sparkle/line water FX. Verify HTTP 200, 0 console errors, 60 FPS, and inspect live screenshots via `read_file`.

---

## Distilled Anti-Patterns (Never Repeat)
- **Submerged Reef White Blob**: Putting underwater reef stones into `obs_d` turns the entire reef solid white (`obs_d < 1.8`). Put ONLY dry exposed boulders, boat hulls, and bridge piers in `obs_d`.
- **Polka-Dot Ocean & Flipped Wavelet Slope**: Symmetric `sin(x)*cos(y)` creates grid dots, and flipping the sign of `y` slopes wavelets perpendicular to the beach. Always project onto the scene's actual shoreline tangent `(u, v_perp)`.
- **Herringbone Waterfall & Cartoon Creek Outline**: Diagonal `sin(y + x)` turns waterfalls into knit fabric, and solid `sdf < 1.35` outlines tree shadows in chalky white. Use high-X / low-Y vertical falling ribbons for waterfalls and break bank ripples with `edge_mod > 0.18`.
- **Empty-Row Felzenszwalb EDT Crash**: Rows with no finite seeds trigger `INF - INF` and decrement envelope index `k < 0`. Always use the guarded `edt_2d()` (`k = -1` lazy init) in [pixel_layer_utils.py](./scripts/pixel_layer_utils.py).
- **Sunlit Floor Threshold Miss**: Sunlit marble/stone floors can exceed `R-B > 120` in bright patches; always sample actual scene RGBs first and flood-fill inward from the bounding box perimeter.
- **Calm-Lake Diagonal Zebra Stripes & Over-Busy Mirror Pond (`wtype === 96`)**: In waterfall plunge pools, `sin(plungeD * 0.55 - t * 3.2) * cos(x * 0.14 + y * 0.12) > 0.84` creates concentric impact rings only because `plungeD` varies radially. On waterfall-free tranquil lakes (`B = 255`, constant `plungeD = 63.75`), `sin(const - t * 3.2)` becomes uniform `+1.0`, collapsing into giant parallel diagonal zebra stripes across the entire lake — and applying 7-FPS whole-pond distortion + surging shore rings makes a serene garden pond look choppy/boiling! Always branch `is_calm_lake = (wtype == 96 && plungeD >= 52.0)` to **Archetype 5: Mirror Pond** (`3 FPS`, 92% motionless glass bed, relative-tint sparse silk glints, gentle reflection breathing, plus event-driven koi-kiss / dragonfly-skim / leaf-drop ripples).
- **True-Terrain Shoreline Walkability + Full Vertical Foliage/Bamboo Depth (No Narrow Corridor Invisible Walls!)**: Never carve narrow straight corridor polygons 20–40px away from a lake/creek bank. Make ALL flat grassy/dirt shore walkable right up to the natural water edge (`dist_to_water >= 2.5px`), and carve out ONLY tight physical footprints of individual boulders, lanterns, tree trunks, and bamboo root clumps. Extract EVERY walk-behind vertical element—including **individual bamboo stalks** (leaving dirt gaps open between culms, `G=0` hard occlusion!), **every shoreline boulder**, **pavilion front rails/pillars**, and **all foreground trees/shrubs (`G=128` Bayer X-Ray)**—into `depthMap` so players weave naturally around rocks and walk cleanly behind bamboo groves.
- **Mandatory Automated V2.0 QA Validator**: Always run `python3 scripts/qa_walk_depth.py <base> <walk> <depth> [scene_meta.json] <out_qa.png>` after authoring layers to catch disconnected pavilion/bridge components, floor-leak leg clips, elevation cliffs, and unwalkable NPC/portal anchors before live integration.
- **Daytime Bayer Sunbeam Grain**: Stamping `4×4` Bayer checkerboard diagonal sunbeams over already hand-lit V3.0 daytime water looks grainy and muddy. Keep `day` lighting clean and pure (`1.0` pass-through); reserve `4×4` Bayer-stepped 2D pixel lighting for `dusk`, `night`, and dimly lit interiors.
- **Glass-Fence & Handrail Dual Water-Mask Subtraction (`WaterMask` + `ocean_sdf`)**: When transparent glass railings sit in front of animated ocean, cleaning only the static `WaterMask` PNG is NOT enough if the live shader clips via `ocean_sdf.png` / `water_map`. Export an exact binary dry-subtraction mask covering solid wooden handrails, teal mullions, balcony counters, and umbrella rims, zero `ocean_sdf[dry_sub > 127] = 0`, rebuild water maps, and assert `0` animated water pixels bleed onto dry rails across frames `t0` vs `t0+650ms`.
- **True 2.5D Solid Seated Depth-Split (`0` Bayer X-Ray on Visible Seats)**: Never let `2×2` Bayer X-ray stipple render over seated characters in visible chairs, stools, or banquettes. Split foreground chair backrests and tabletop front lips as `100%` solid opaque foreground occluders, hide the cyan floor selection ring while seated, and align cushion centers per animation row (`hipAnchorsByRow`) — verify `visibleSeatNonZeroOcc == []` across 100% of visible seats.
- **Full-Bleed Edge-to-Edge Gameplay Camera Zoom (`100vw × 100vh`)**: Never shrink the canvas inside black borders when zooming in; keep `#viewport-canvas` full-window edge-to-edge across continuous `camZoom` presets (e.g., `2.25× Hub`, `3.20× Close`, `1.50× Wide`, `Fit Full`) with `oob: 0, clipped: 0` HUD checks at both `1440×900` and `1200×760`.
