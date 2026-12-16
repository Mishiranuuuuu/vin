# Shaders & Post-FX Guide

Vin Studio includes a shader system (`core/shader_library.gd`) with 9 built-in presets and automatic support for custom Godot `.gdshader` files. Shaders work identically in the Studio Stage Preview, Auto-Preview, and the standalone VN Player runtime—and active shaders are saved and restored automatically in save slots.

---

## Shader Targets

Every `set_shader` clip (and `VNScript.set_shader()` call) targets one of three independent slots:

| Target | Slot Key | Where It Renders |
| --- | --- | --- |
| `screen` | `"screen"` | Full-viewport post-processing pass (`BackBufferCopy` + overlay `ColorRect` positioned above the stage and dialogue panel). |
| `background` | `"background"` | Directly on the stage background `TextureRect`. |
| `character` | `"character:<name>"` | Directly on a specific character's `TextureRect` (preserving sprite alpha transparency). |

Because each target has its own slot, you can stack a `screen` shader (such as `vignette`), a `background` shader (such as `blur`), and per-character shaders (such as `hologram` or `silhouette`) at the same time.

`clear_shader` accepts `"screen"`, `"background"`, `"character"`, or `"all"` (to clear every active shader slot at once).

---

## Using Shaders in Vin Studio

1. **Add a shader clip**:
   - Click or drag a shader card from the left dock (**Assets** or **Story**), or double-click an empty cell on the **Shaders & FX** (`fx`) track.
   - To remove an active shader later, add a **Clear Shader FX** (`clear_shader`) clip—or stretch the `set_shader` clip's length on the timeline so it clears automatically.
2. **Edit in the Inspector**:
   - **Shader Effect**: Pick any of the 9 built-in presets or any custom `.gdshader` discovered in `res://assets/shaders/`.
   - **Target**: Choose `Screen Post-FX`, `Background Shader`, or `Character Shader` (with character name).
   - **Intensity (`0.0` – `1.0`)**: Master blend strength animated during fade-in (`duration_ms`) and fade-out (`clear_shader` `duration_ms` or stretched clip `exit_ms`).
   - **Motion Curve**: Easing curve used when tweening `intensity` from `0.0` to the target value.
   - **Shader Parameters**: Dynamic sliders, integer spinboxes, checkboxes, and color pickers generated automatically for the selected shader.
3. **Spanning & Auto-Cleanup**:
   - **1-beat `set_shader` (`span = 1`)**: Stays active on its target slot until replaced by another `set_shader` on the same slot or cleared by `clear_shader`.
   - **Stretched `set_shader` (`span > 1`)**: Holds the shader across its span (restoring it after a shorter cutaway shader ends) and automatically fades it out at `beat + span` using the clip's `exit_ms` duration, unless another `set_shader` covers that beat on the same slot.

---

## Built-In Shader Presets

All built-in presets are generated in `core/shader_library.gd` for Godot 4 **GL Compatibility** and compile in both **Screen** (`hint_screen_texture`) and **Sprite** (`TEXTURE`) modes.

Every preset exposes `intensity` (`0.0`–`1.0`), plus the shader-specific uniforms below:

| ID | Label | Default Target | Uniform Parameters (`default`, range) |
| --- | --- | --- | --- |
| `glitch` | Glitch / Digital Tear | `screen` | `speed` (`6.0`, `0.5`–`20.0`), `block_size` (`28.0`, `6.0`–`80.0`) |
| `crt_vhs` | CRT / VHS Retro | `screen` | `scanlines` (`220.0`, `60.0`–`480.0`), `jitter` (`0.35`, `0.0`–`1.0`) |
| `vignette` | Vignette / Darkness | `screen` | `softness` (`0.45`, `0.05`–`0.95`), `tint` (`#05030a`, color) |
| `blur` | Blur / Depth of Field | `background` | `radius` (`6.0`, `1.0`–`20.0`) |
| `flashback` | Flashback / Sepia | `screen` | `warmth` (`0.85`, `0.0`–`1.0`), `grain` (`0.25`, `0.0`–`1.0`) |
| `chromatic` | Chromatic Aberration | `screen` | `spread` (`8.0`, `1.0`–`28.0`) |
| `wave_distort` | Dream / Wave Distort | `screen` | `frequency` (`18.0`, `4.0`–`60.0`), `speed` (`3.0`, `0.2`–`12.0`) |
| `hologram` | Hologram / Ghost | `character` | `scan_speed` (`4.0`, `0.5`–`16.0`), `tint` (`#4dd6ff`, color) |
| `silhouette` | Silhouette / Outline | `character` | `outline_size` (`3.0`, `0.0`–`12.0`), `fill_tint` (`#0c0f18`, color), `rim_tint` (`#70bafa`, color) |

---

## Custom `.gdshader` Shaders

Drop any Godot `canvas_item` shader file into `res://assets/shaders/`, or import one via **File → Import Shader (`.gdshader`)...**, the **+ Shader (`.gdshader`)** button in the **Assets** tab, or by dragging a `.gdshader` file onto the Vin Studio window.

### Automatic Inspector Controls

`ShaderLibrary.parse_uniforms_from_code()` scans your `.gdshader` source and automatically generates live Inspector controls for these uniform declarations:

| GLSL Declaration | Inspector Control |
| --- | --- |
| `uniform float intensity : hint_range(0.0, 1.0) = 0.65;` | Driven by the built-in **Intensity** slider and fade-in / fade-out tweens. |
| `uniform float my_val : hint_range(min, max[, step]) = 0.5;` | Float slider (defaults to `0.0`–`1.0` if `hint_range` is omitted). |
| `uniform int count : hint_range(min, max) = 4;` | Integer spinbox (defaults to `0`–`100` if `hint_range` is omitted). |
| `uniform bool flag = false;` | Toggle switch. |
| `uniform vec4 tint : source_color = vec4(1.0, 0.5, 0.2, 1.0);` | Color picker (stored as a `#rrggbb` hex string in `.vntl.json`). |

### Example: Screen Post-Processing Shader

See the bundled [assets/shaders/pixelate.gdshader](../assets/shaders/pixelate.gdshader):

```glsl
shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform float intensity : hint_range(0.0, 1.0) = 0.65;
uniform float pixel_size : hint_range(2.0, 24.0) = 8.0;
uniform bool grayscale = false;

void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE * max(1.0, pixel_size * intensity);
	vec2 snapped_uv = floor(SCREEN_UV / px) * px + px * 0.5;
	vec4 orig = texture(screen_tex, SCREEN_UV);
	vec4 pix = texture(screen_tex, snapped_uv);
	vec3 col = mix(orig.rgb, pix.rgb, step(0.01, intensity));
	if (grayscale) {
		float l = dot(col, vec3(0.299, 0.587, 0.114));
		col = mix(col, vec3(l), intensity);
	}
	COLOR = vec4(col, 1.0);
}
```

### Example: Character / Background Sprite Shader

For custom shaders intended for `background` or `character` targets, sample `TEXTURE` with `UV` (and preserve `orig.a` for transparent character sprites):

```glsl
shader_type canvas_item;

uniform float intensity : hint_range(0.0, 1.0) = 0.8;
uniform vec4 flash_color : source_color = vec4(1.0, 0.2, 0.3, 1.0);

void fragment() {
	vec4 orig = texture(TEXTURE, UV);
	vec3 col = mix(orig.rgb, flash_color.rgb, intensity);
	COLOR = vec4(col, orig.a);
}
```

> **Note**: Custom `.gdshader` files in `res://assets/shaders/` are packed into `game.pck` automatically when exporting a standalone game, and `ShaderLibrary.load_shader()` reads raw `.gdshader` text directly from the pack at runtime without requiring Editor resource pre-import.

---

## Using Shaders from GDScript (`VNScript` & Hooks)

Inside any `VNScript` story or `call_script` hook:

```gdscript
# Apply a built-in screen shader with a 500ms fade-in
set_shader("glitch", "screen", "", 0.75, {"speed": 10.0, "block_size": 36.0}, 500, "EASE_OUT_CUBIC")

# Apply a character silhouette shader to Sakura
set_shader("silhouette", "character", "Sakura", 0.9, {"outline_size": 4.0, "rim_tint": "#ffd166"}, 300)

# Apply a custom shader from res://assets/shaders/pixelate.gdshader
set_shader("pixelate", "screen", "", 0.8, {"pixel_size": 12.0, "grayscale": true}, 400)

# Fade out a single slot or clear everything
clear_shader("character", "Sakura", 300)
clear_shader("all", "", 400)
```

For full clip fields and execution priority, see the [Timeline Format & Clip Reference](timeline-reference.md).
