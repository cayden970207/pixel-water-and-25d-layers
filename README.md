# 🌊 Pixel Water & 2.5D Playable Scene Layers (`pixel-water-and-25d-layers`)

> **Part of the [☕ Pixel Barista](https://github.com/cayden970207/pixel-barista) curated pixel-art game craft collection.**  
> **Turn Static `640×360` `2:1` Isometric Pixel-Art Maps into Living, Playable Godot 4 & Web Canvas2D Scenes — Stepped `7/9 FPS` Pixel Water Shaders, SDF Walkability + Elevation, and Pixel-Accurate `2.5D` Depth Occlusion.**  
> **把静态等距像素地图变成可玩 2.5D 游戏场景：`7/9 FPS` 像素动态水面（瀑布/海浪/溪流/镜湖）+ 连续 SDF 步行/坡度碰撞 + 像素级 2.5D 遮挡深度与树冠 X-Ray（附 Godot 4 Shader 与脚本模板）。**

---

## ✨ Live Stepped Pixel Water Showcase (Integer-Locked `7 / 9 FPS`, `2×2` Bayer Dither)

| Multi-Chute Cliff Waterfall, Plunge Pool & Creek (`9 / 7 FPS`) | Coastal Ocean Surf & Wet-Sand Swash (`7 FPS`) |
| :---: | :---: |
| ![Stepped Pixel Waterfall and Creek Animation](./samples/demo_water_waterfall.gif) | ![Stepped Coastal Ocean Surf Animation](./samples/demo_water_ocean.gif) |

## 🧱 The 4-Layer Lossless `2.5D` Asset Contract (`640×360`, `filter_nearest`)

![4-Layer 2.5D Scene Breakdown](./samples/scene_25d_layers_breakdown.png)

| Layer PNG | Channels | Purpose |
| :--- | :---: | :--- |
| **`*_base_clean_640.png`** | RGB | Original artwork with ONLY frozen static white surf/waterfall ribbons cleaned to Bayer-dithered turquoise underbed (`95%+` bit-for-bit untouched). |
| **`*_water_640.png`** | RGB | `R` = water archetype (`0` dry, `32` wet-sand swash, `96` plunge pool/mirror pond, `128` flowing creek, `192` ocean surf, `224` rapid, `255` waterfall); `G` = shoreline SDF or chute height; `B` = exposed rock/boat distance or plunge impact. |
| **`*_walk_640.png`** | RGB | `R` = continuous walkability SDF (`>=128` walkable, `<128` blocked) for smooth isometric wall sliding & doorway corner assist; `G` = elevation `elev_z * 4` (bridges/stairs); `B` = footstep material ID. |
| **`*_depth_640.png`** | RGBA | `A` = occluder mask (`255` solid / `0` floor); `R + B` = exact `1px` depth `D = y_foot + z_elev`; `G` = occluder tag (`0` hard solid wall/railing, `128` overhead tree canopy / roof eave `2×2` Bayer X-ray silhouette, `255` ankle foliage). |

Supports BOTH **Route A (Direct 3D Blender `BVHTree` Raycast)** for mathematically exact 16-bit Z-buffer & 3D stair nav grids AND **Route B (2D Image-Only Fallback)** via crash-proof Felzenszwalb `edt_2d()` + perimeter flood extraction.

---

## 🚀 Installation / 安装为 Agent Skill

Works with **Antigravity**, **Claude Code**, **Cursor**, **Codex**, or standalone Godot 4 / Python CLI!

```bash
# Universal one-line install (Antigravity / Claude Code / Cursor / Codex)
npx skills add cayden970207/pixel-water-and-25d-layers

# Or Antigravity global skill
git clone https://github.com/cayden970207/pixel-water-and-25d-layers.git ~/.gemini/config/skills/pixel-water-and-25d-layers

# Or project-local (.agents/skills/)
git clone https://github.com/cayden970207/pixel-water-and-25d-layers.git ./.agents/skills/pixel-water-and-25d-layers
```

---

## 💬 Copy-Paste Agent Prompts

- **Full 4-Layer Build + Godot 4 Export**:  
  *“用 `pixel-water-and-25d-layers` 把这张 640×360 等距像素地图拆成 `base_clean / water / walk / depth` 四层，输出 4 帧水面 QA 校验图、自动碰撞校验报告和 Godot 4 场景脚本。”*
- **Debug Water Shader Artifacts**:  
  *"Use `pixel-water-and-25d-layers` to fix polka-dot ocean ripples and frozen foam double-ghosting on my coastal pixel map."*

---

## 🛠️ Offline QA & Godot 4 Quickstart

Requires [ImageMagick (`magick`)](https://imagemagick.org/) + Python 3 (zero PIL/FreeType dependency):

```bash
# 1. Generate a 64x36 coordinate grid overlay to audit scene geography
python3 scripts/pixel_layer_utils.py grid my_map_640.png qa_grid.png

# 2. Render offline 2x2 animated 4-frame water QA filmstrip (exact CPU mirror of Godot shader)
python3 scripts/pixel_layer_utils.py qa-water my_base_clean_640.png my_water_640.png qa_4frames.png

# 3. Validate walkability connectivity, elevation cliffs, and floor-leak leg clips
python3 scripts/qa_walk_depth.py my_base_clean_640.png my_walk_640.png my_depth_640.png qa_walk_depth.png
```

In **Godot 4**:
1. Attach [`shaders/pixel_water_25d.gdshader`](./shaders/pixel_water_25d.gdshader) to your scene background `Sprite2D` (`TEXTURE = *_base_clean_640.png`, `water_map = *_water_640.png`).
2. Attach [`shaders/actor_depth_occlude.gdshader`](./shaders/actor_depth_occlude.gdshader) to every character/NPC `Sprite2D` (`depth_map = *_depth_640.png`).
3. Drop in [`templates/scene_layers.gd`](./templates/scene_layers.gd) (5-point foot ellipse collision + `L`-key debug overlay) and [`templates/player_25d.gd`](./templates/player_25d.gd) (2:1 isometric multi-tangent wall sliding + slope speed scaling).

---

## 📁 Repository Structure

```text
pixel-water-and-25d-layers/
├── SKILL.md                                 # 5-step engineering SOP, 4-layer contract & anti-patterns
├── README.md                                # Bilingual showcase & quickstart
├── LICENSE                                  # CC0-1.0 (samples) + MIT (shaders/scripts/templates)
├── references/
│   └── water-archetypes-cheatsheet.md       # Exact formulas for ocean, waterfall, creek, rapid & mirror pond
├── scripts/
│   ├── pixel_layer_utils.py                 # Zero-PIL ImageMagick RGB pipe, guarded EDT & 4-frame water QA
│   └── qa_walk_depth.py                     # Automated connectivity, elevation cliff & occlusion validator
├── shaders/
│   ├── pixel_water_25d.gdshader             # Godot 4 stepped pixel-water shader (7/9/3 FPS + 2x2 Bayer)
│   └── actor_depth_occlude.gdshader         # Godot 4 1px depth occlusion + overhead canopy Bayer X-ray
├── templates/
│   ├── scene_layers.gd                      # Godot 4 layer loader, 5-point foot collision & L-key inspector
│   └── player_25d.gd                        # Godot 4 2:1 isometric movement, wall sliding & elevation Z
└── samples/
    ├── demo_water_waterfall.gif             # Live 9/7 FPS waterfall + plunge pool + creek GIF
    ├── demo_water_ocean.gif                 # Live 7 FPS coastal surf + wet-sand swash GIF
    └── scene_25d_layers_breakdown.png       # 4-panel 2.5D layer breakdown card
```

---

## ☕ Complete the Pipeline with Pixel Barista

- 🎭 **Characters & Animations**: [`nb3-pixel-character-craft`](https://github.com/cayden970207/nb3-pixel-character-craft) (`iso8` / `topdown4` / `side2` + 14 NPC actions)
- 🏛️ **Isometric Scenes**: [`nb3-pixel-scene-craft`](https://github.com/cayden970207/nb3-pixel-scene-craft) (3D Greybox & Pure-2D → `5.25×` Hand-Pixeled Scenes)
- ☕ **Full Collection Index**: [`pixel-barista`](https://github.com/cayden970207/pixel-barista)

## 📜 License
- **`samples/`**: **CC0 1.0 Universal (Public Domain)**
- **`shaders/`, `templates/`, `scripts/`, `references/`, `*.md`**: **MIT License**
