# In-Game Popups, Images & Video Guide

Vin Studio supports three built-in visual presentation features directly inside the game viewport (separate from OS-level fourth-wall popups and wallpapers):

1. **In-Game Popups (`popup`)** — Stylized modal alerts and non-blocking top toasts rendered on the stage.
2. **Overlay Images & CGs (`show_image`, `hide_image`)** — Multi-slot illustrations, photos, evidence cards, or fullscreen CGs layered above backgrounds and characters.
3. **In-Game Video (`play_video`, `stop_video`)** — Fullscreen cutscenes or looping background videos using Godot 4's native Ogg Theora (`.ogv`) player.

All three work in the Vin Studio Stage Preview, inline Auto-Preview, Play Mode, GDScript (`VNScript` / hooks), and exported standalone `.exe` + `game.pck` builds.

---

## 1. In-Game Popups (`popup`)

Unlike `fake_error` (which triggers a native OS alert box), `popup` renders a styled card inside the 1280×720 game viewport.

### Adding a Popup in Vin Studio

1. Click or drag **In-Game Popup** from **Story → DIALOGUE & FLOW** onto the `Dialogue` track.
2. Configure the popup in the right **Inspector**:
   - **Popup Title**: Header text tinted with the accent style.
   - **Message Text**: Supports full BBCode formatting (`[b]`, `[i]`, `[color]`, `[shake]`, `[wave]`, `[rainbow]`).
   - **Accent Style**: `info` (blue), `success` (emerald), `warning` (amber), or `error` (red).
   - **Wait for Player Click (Blocking)**:
     - **ON (`blocking: true`)**: Dims the stage and pauses story flow until the player clicks the button (or presses `Space` / `Enter` / clicks the stage). Counts as a deterministic story step for save/load replay.
     - **OFF (`blocking: false`)**: Displays a non-blocking notification card near the top of the screen without pausing dialogue. Clicking it closes it early; otherwise it auto-hides after **Timing → Duration (ms)** (defaults to `3200ms` if `0`).
   - **Button Label** *(blocking mode)*: Custom button text (default `"OK"`).
   - **Optional Image**: Optional thumbnail loaded from `assets/images/`, `assets/backgrounds/`, or `assets/characters/`.

In inline **Auto-Preview**, blocking popups show a clickable button right on the stage so you can dismiss them immediately or let Auto-Read advance past them.

---

## 2. Overlay Images & CGs (`show_image`, `hide_image`)

Use `show_image` to display CG illustrations, letters, clue photos, or foreground art without replacing the scene background (`scene`) or treating the art as a character sprite (`show_char`).

### Importing Images

- Click **+ Image** in the **Assets** tab, use **File → Import ...**, or drag `.png` / `.jpg` / `.jpeg` / `.webp` files onto Vin Studio and choose **Images (`assets/images/`)**.
- Clicking any thumbnail under **Assets → IMAGES / CGs** inserts a `show_image` clip at the playhead.

### Layout, Layers & Multiple Slots

Each overlay image is addressed by an **Image Slot ID** (default `"cg_1"`), so you can display multiple images at once using distinct IDs (`"photo_left"`, `"photo_right"`) or replace an image in place by reusing its ID.

| Option | Values | Behavior |
| --- | --- | --- |
| **Layout / Fit Mode** (`fit`) | `center` | Centers the image above the dialogue area, preserving aspect ratio (`540px × scale` base height, clamped to 92% stage width). |
| | `fullscreen` | Fills the entire 1280×720 stage (`STRETCH_KEEP_ASPECT_COVERED`), ideal for full-screen event CGs. |
| | `custom` | Places the image centered at `(x, y)` on the 1280×720 stage at `540px × scale` base height. |
| **Stage Layer** (`layer`) | `below_dialogue` | Renders above characters and below the dialogue box so characters or narration can continue talking over the CG. |
| | `above_dialogue` | Renders above the dialogue box and screen shaders (ideal for title cards or full-screen splashes). |
| **Timing → Duration (ms)** | `0` – `30000` | Smooth alpha fade-in (`show_image`) or fade-out (`hide_image`). |

### Hiding & Auto-Cleanup

- **Explicit hide**: Add a **Hide Image / CG** (`hide_image`) clip targeting a specific slot ID, or `"all"` to clear every active overlay image.
- **Stretched clip auto-hide**: Stretch a `show_image` clip to `Length (s) > 1` on the timeline and it will hold across its span (restoring after shorter overrides on the same ID) and fade out automatically at `beat + span` using its `Exit (ms)` duration.
- **Save persistence**: Active overlay images are stored in save slots (`visible_images`) and restored automatically on load.

---

## 3. In-Game Video (`play_video`, `stop_video`)

Vin plays videos inside the stage using Godot 4's `VideoStreamPlayer` and native `VideoStreamTheora` decoder.

### Supported Video Format (`.ogv`)

Godot 4 supports **Ogg Theora (`.ogv`)** natively out of the box—both in the editor and inside exported `game.pck` builds without requiring external plugins.

To convert an `.mp4`, `.mov`, or `.webm` clip to `.ogv` with [FFmpeg](https://ffmpeg.org/):

```bash
ffmpeg -i cutscene.mp4 -c:v libtheora -q:v 7 -c:a libvorbis -q:a 5 cutscene.ogv
```

Import `.ogv` files via **+ Video** in the **Assets** tab, **File → Import Video (`.ogv`)...**, or by dragging `.ogv` files directly onto Vin Studio (copied into `res://assets/videos/`).

### Cutscenes vs. Looping Background Videos

| Option | Cutscene Preset (Default) | Looping Background Preset |
| --- | --- | --- |
| **Stage Layer** (`layer`) | `above_dialogue` (black backdrop) | `below_dialogue` (transparent backdrop, plays behind dialogue) |
| **Wait Until Finished** (`wait_until_finished`) | `true` (pauses story until video ends or skips) | `false` (story continues immediately while video plays) |
| **Loop Video** (`loop`) | `false` | `true` |
| **Allow Skip** (`allow_skip`) | `true` (Space / Enter / Click skips with bottom-right hint) | `false` |
| **Fit Mode** (`fit`) | `contain` (preserves video aspect ratio) | `cover` (fills 1280×720 stage) |
| **Volume** (`volume`) | `0.0` – `1.0` (multiplied by the player's Music Volume setting) | `0.0` – `1.0` |

### Stopping & Auto-Cleanup

- Add a **Stop Video** (`stop_video`) clip to halt playback immediately, or stretch a non-blocking `play_video` clip to `Length (s) > 1` so it auto-stops when its span ends.
- In Vin Studio, static scrubbing displays a stage video preview card (preventing audio from blasting while scrubbing), while inline **Auto-Preview** plays the `.ogv` video directly inside the 16:9 stage.
- Blocking cutscenes count as a replay-safe step (skipped automatically when loading a save made after the cutscene). Non-blocking/looping videos persist in save slots (`active_video`) and resume on load.

---

## 4. GDScript Usage (`VNScript` & Hooks)

```gdscript
# Show a centered CG below the dialogue box with a 400ms fade-in
show_image("clue_note", "Windows10", "center", 640.0, 320.0, 0.75, "below_dialogue", 400)

# Display a blocking in-game popup with BBCode and accent styling
if not await popup(
	"Clue Discovered",
	"You found a [color=#ffd166]handwritten note[/color] on the desk.",
	"Keep It",
	"success",
	"Windows10",
	true
):
	return

# Non-blocking top toast (auto-closes after 2500ms)
await popup("Objective Updated", "Return to the Student Council room.", "OK", "info", "", false, 2500)

# Fade out the CG
hide_image("clue_note", 300)

# Play a skippable cutscene from res://assets/videos/intro_cutscene.ogv
if not await play_video("intro_cutscene", false, true, true, "above_dialogue", 1.0, "contain"):
	return

# Or start a looping background video behind dialogue, then stop it later
await play_video("rain_loop", true, false, false, "below_dialogue", 0.4, "cover")
if not await say("Sakura", "Listen to the rain outside..."):
	return
stop_video()
```

For full clip schemas and execution priorities, see the [Timeline Format & Clip Reference](timeline-reference.md).
