# 2D Pixel Sprite to 60 FPS Pixel-Art 3D Pipeline

Turn **any** 2D pixel-art sprite (characters, props, vehicles) into a crisp, zero-blur, 60 FPS rotating 3D pixel-art game asset using one universal pipeline:

1. **2D Pixel Sprite -> Real 3D GLB** (via Tripo Studio / AI 3D generation + Meshopt decode)
2. **Automated Asset Prep** (Blender UV-seam vertex welding, UV-delimited decimation, bottom-hull auto-leveling + 6px UV gutter dilation & 64-color `FASTOCTREE` zero-dither quantization)
3. **Universal 3-Switch 60 FPS Pixelizer** (Godot 4.7.2 + self-contained WebGL2 Browser Lab):
   - **Switch 1**: Exact `480x270` (`4x` integer scale to 1080p) orthographic grid + subpixel camera snap
   - **Switch 2**: Pure `NEAREST` quantized texture + 3-band arcade cel lighting + emissive accent protection
   - **Switch 3**: Strictly opaque Z-sorted normal/depth pass -> binary `1px` dark-indigo outer contour + clean depth-discontinuity crease

![2D Pixel to 3D Pipeline Preview](preview.jpg)

## Live Browser WebGL2 Lab (Drop Your Own `.GLB`!)

Open **[Live Interactive WebGL2 Lab](https://dominonotesexpert.github.io/2d-pixel-to-3d-pipeline/)** (or open `demo/pixel2d_to_3d_lab.html` locally — zero build, zero CDN):

- Built-in 3 real Tripo 3D models: **Mecha**, **RPG Rune Chest**, and **Retro Rally Car** + **All 3 Trio Stage**
- Live **Laser Wipe** slider to sweep between Raw AI 3D and Pixel-Art 3D in real time
- Independent live toggles for **Raw 3D** and all **3 Universal Switches**
- **Drag-and-drop or upload any `.glb` file** directly onto the canvas to auto-normalize, quantize, and pixelize your own 3D model at 60 FPS

## Godot 4 Project Controls (`godot_project/`)

Open `godot_project/project.godot` in Godot 4.3+ (tested on Godot 4.7.2 Compatibility / OpenGL3) and run `main.tscn`:

- `1` / `2` / `3`: Switch single asset (**Mecha** / **RPG Chest** / **Rally Car**)
- `4`: **All 3 Trio Stage**
- `R`: Toggle **Raw Smooth AI 3D** vs **Pixel-Art 3D**
- `Q`: Toggle Switch 1 (**480x270 Integer Grid + Subpixel Snap**)
- `W`: Toggle Switch 2 (**Pure NEAREST Quantized Tex + 3-Band Cel**)
- `E`: Toggle Switch 3 (**Binary 1px Outer Contour + Depth Crease**)
- `Space`: Pause / Resume 60 FPS turntable rotation

## Repository Layout

- `index.html` / `demo/pixel2d_to_3d_lab.html` — Self-contained interactive WebGL2 lab (embeds all 3 normalized GLBs + textures + custom `.glb` drop loader)
- `godot_project/` — Clean Godot 4 project (`main.tscn`, `main.gd`, universal shaders, normalized GLBs & textures)
- `scripts/normalize_tripo_glbs.py` — Blender 4.5 headless normalizer (auto-level bottom, `bmesh.ops.remove_doubles`, UV-delimited decimate)
- `scripts/quantize_tripo_textures.py` — Python UV gutter dilation + 64-color `FASTOCTREE` zero-dither texture quantizer
- `preview.jpg` — 3-column transformation showcase preview
