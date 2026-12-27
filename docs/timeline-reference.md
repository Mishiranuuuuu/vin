# Timeline Format & Clip Reference

Vin Studio stores projects as human-readable JSON files with the `.vntl.json` extension (for example, `res://timelines/sakura_demo.vntl.json`). Both the live `StagePreview` and the runtime `TimelineRunner` evaluate this format through the shared rules in `core/timeline_evaluator.gd`.

---

## `.vntl.json` Schema

```json
{
	"title": "My Visual Novel",
	"version": 1,
	"start_sequence": "intro",
	"sequences": {
		"intro": {
			"tracks": [
				{ "id": "dialogue", "name": "Dialogue", "type": "dialogue", "color": "#4f86f7" },
				{ "id": "char_sakura", "name": "Sakura", "type": "character", "color": "#f472b6" },
				{ "id": "bg", "name": "Background & UI", "type": "background", "color": "#34d399" },
				{ "id": "fx", "name": "Shaders & FX", "type": "fx", "color": "#e879f9" },
				{ "id": "meta", "name": "Window / 4th Wall", "type": "meta", "color": "#f59e0b" },
				{ "id": "audio", "name": "Audio", "type": "audio", "color": "#a78bfa" },
				{ "id": "script", "name": "Script Hooks", "type": "script", "color": "#38bdf8" }
			],
			"clips": [
				{
					"id": "clip_1002_2",
					"track": "dialogue",
					"beat": 0,
					"span": 1,
					"enter_ms": 0,
					"duration_ms": 0,
					"exit_ms": 0,
					"kind": "say",
					"params": {
						"speaker": "Sakura",
						"text": "Hello!"
					}
				}
			]
		}
	}
}
```

### Top-Level Fields

| Field | Type | Description |
| --- | --- | --- |
| `title` | `String` | Display title used on the Title Screen, play window bar, and export dialog default. |
| `version` | `int` | Schema version (currently `1`). |
| `start_sequence` | `String` | Sequence key executed first when starting a new game. Falls back to the first key in `sequences` if missing. |
| `sequences` | `Dictionary` | Map of `sequence_name -> { tracks: Array, clips: Array }`. |
| `graph_layout` | `Dictionary` *(optional)* | Saved Scene Flow node coordinates (`scene_name -> [x, y]`). Omitted when using Auto Layout. |

### Track Fields

| Field | Type | Description |
| --- | --- | --- |
| `id` | `String` | Unique track ID referenced by each clip's `track` field. |
| `name` | `String` | Track label shown in the left column of the timeline. |
| `type` | `String` | One of `dialogue`, `character`, `background`, `fx`, `meta`, `audio`, `script`. |
| `color` | `String` | Hex accent color (e.g. `#4f86f7`). |

### Clip Fields

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `id` | `String` | generated | Unique clip identifier within the sequence. |
| `track` | `String` | required | ID of the track the clip sits on. |
| `beat` | `int` | `0` | Integer sequence step (shown as seconds on the timeline ruler) when the clip starts. |
| `span` | `int` | `1` | Number of beats the clip remains active (`beat` through `beat + span - 1`). |
| `enter_ms` | `int` | `0` | Delay in milliseconds before the clip executes. Non-blocking clips with `enter_ms > 0` schedule asynchronously without stalling parallel cues. |
| `duration_ms` | `int` | `0` | Animation, wait, or preview fade-in duration in milliseconds. Synced with `params.duration_ms` for timed actions. |
| `exit_ms` | `int` | `0` | Post-clip hold / preview fade-out delay in milliseconds before advancing. |
| `kind` | `String` | required | One of the 39 clip kinds listed below. |
| `params` | `Dictionary` | `{}` | Clip-specific parameters. |

---

## Clip Reference (All 39 Kinds)

### Dialogue & Flow (`dialogue` track)

| Kind | Parameters | Behavior |
| --- | --- | --- |
| `say` | `speaker: String`, `text: String` | Displays character dialogue (BBCode supported) and waits for player advance. |
| `narrator` | `text: String` | Displays narration without a speaker name tag and waits for advance. |
| `choice` | `options: Array[{ label: String, target: String }]` | Shows choice buttons. Selecting an option jumps to its `target` sequence (or continues if `target` is empty). |
| `popup` | `title`, `message` (BBCode), `button_text`, `style` (`"info"`, `"success"`, `"warning"`, `"error"`), `image`, `blocking: bool`, `duration_ms: int` | Displays a styled in-game modal popup (waits for button/Space/Enter when `blocking` is `true`) or auto-dismissing top toast when `blocking` is `false`. |
| `jump` | `target: String` | Immediately transfers execution to the named sequence. |
| `wait` | `duration_ms: int` (default `500`) | Pauses story execution for `duration_ms` milliseconds (skipped during save replay). |

### Characters (`character` track)

Coordinates use the 1280×720 virtual stage space. Base character height is `500px` at `scale = 1.0`.

| Kind | Parameters | Behavior |
| --- | --- | --- |
| `show_char` | `character: String`, `image: String`, `x: float`, `y: float`, `scale: float` | Shows or updates a character sprite. Pass `x = -1, y = -1` to keep current position; pass `scale <= 0` to keep current scale. |
| `move_char` | `character: String`, `x: float`, `y: float`, `duration_ms: int`, `easing: String` | Tweens an active character to `(x, y)`. |
| `scale_char` | `character: String`, `scale: float`, `duration_ms: int`, `easing: String` | Tweens an active character's scale factor. |
| `hide_char` | `character: String` | Removes the character sprite from the stage. |

### Background, Media & Stage UI (`background` track)

| Kind | Parameters | Behavior |
| --- | --- | --- |
| `scene` | `background: String` | Sets the stage background by short asset name (or `res://` path). |
| `show_image` | `id`, `image`, `fit` (`"center"`, `"fullscreen"`, `"custom"`), `x`, `y`, `scale`, `layer` (`"below_dialogue"`, `"above_dialogue"`), `duration_ms` | Displays an in-game CG or overlay image with fade-in. Stretch `span > 1` to auto-hide when the span ends. |
| `hide_image` | `id` (slot ID or `"all"`), `duration_ms` | Fades out and removes the named overlay image (or all overlay images). |
| `play_video` | `video` (`.ogv` name or path), `loop: bool`, `wait_until_finished: bool`, `allow_skip: bool`, `layer` (`"above_dialogue"`, `"below_dialogue"`), `volume` (`0.0`–`1.0`), `fit` (`"contain"`, `"cover"`) | Plays an Ogg Theora (`.ogv`) video cutscene or looping background video. Stretch `span > 1` to auto-stop at span end. |
| `stop_video` | *(none)* | Stops and hides any currently playing video. |
| `dialog_slide` | `x: float`, `y: float`, `duration_ms: int`, `easing: String` | Tweens the dialogue box to `(x, y)` on the 1280×720 stage. |
| `dialog_reset` | *(none)* | Resets the dialogue box back to its default bottom position `(30, 515)` and size `(1220, 185)`. |

### Shaders & Visual FX (`fx` track)

See the [Shaders & Post-FX Guide](shaders.md) for all 9 built-in presets and custom `.gdshader` uniforms.

| Kind | Parameters | Behavior |
| --- | --- | --- |
| `set_shader` | `shader: String`, `target: String` (`"screen"`, `"background"`, `"character"`), `character: String`, `intensity: float` (`0.0`–`1.0`), `duration_ms: int`, `easing: String`, `uniforms: Dictionary` | Applies a built-in preset or custom `.gdshader` to the chosen target slot, tweening `intensity` over `duration_ms`. |
| `clear_shader` | `target: String` (`"screen"`, `"background"`, `"character"`, `"all"`), `character: String`, `duration_ms: int` | Fades `intensity` to `0.0` over `duration_ms` and removes the active shader from the targeted slot (or all slots). |

### Window Effects (`meta` track)

| Kind | Parameters | Behavior |
| --- | --- | --- |
| `window_title` | `title: String` | Changes the OS game window title bar. |
| `window_shake` | `intensity: int`, `duration_ms: int` | Randomly jitters the OS window position by `±intensity` pixels (ignored in fullscreen). |
| `window_slide` | `x: int`, `y: int`, `duration_ms: int`, `easing: String` | Tweens the OS window position on the desktop (exits fullscreen if active). |
| `window_center` | `duration_ms: int`, `easing: String` | Tweens the OS window to the center of the current screen's usable area. |
| `resize_window` | `width: int`, `height: int`, `duration_ms: int`, `easing: String`, `centered: bool` | Tweens OS window dimensions (minimum `320×240`). When `centered` is `true`, keeps the window centered during resize. |
| `window_fullscreen` | `enabled: bool` | Switches between fullscreen and windowed mode. |

### Multi-Window (`meta` track)

Requires `display/window/subwindows/embed_subwindows=false` (already configured in `project.godot`).

| Kind | Parameters | Behavior |
| --- | --- | --- |
| `create_sub_window` | `id`, `title`, `width`, `height`, `x`, `y`, `bg`, `char_name`, `char_image`, `char_x`, `char_y`, `char_scale` | Spawns an independent floating OS `Window` (`ui/sub_window.tscn`), optionally pre-populated with a background and character sprite. |
| `sub_window_say` | `id`, `speaker`, `text` | Displays dialogue inside the targeted sub-window (non-blocking). |
| `sub_window_move_char` | `id`, `char_name`, `char_image`, `x`, `y` | Tweens the character inside the sub-window and optionally swaps its expression sprite. |
| `close_sub_window` | `id` | Closes and frees the named sub-window. |

### OS Interactions (`meta` track)

| Kind | Parameters | Behavior |
| --- | --- | --- |
| `fake_error` | `title: String`, `message: String` | Displays a native blocking OS alert box (`OS.alert`). |
| `notify` | `title: String`, `message: String` | Sends a desktop notification (Windows PowerShell `NotifyIcon`, Linux `notify-send`, macOS `osascript`). |
| `open_web` | `url: String` | Opens a URL in the user's default browser (`OS.shell_open`). |
| `change_wallpaper` | `image: String` | **Windows only.** Saves the current wallpaper path and sets a new desktop wallpaper. Automatically restored if the window closes early. |
| `restore_wallpaper` | *(none)* | **Windows only.** Restores the player's original desktop wallpaper. |
| `force_close_window` | *(none)* | Saves progress to `user://saves/shutdown_resume.json` at `current_step + 1`, closes sub-windows, and quits the game (or closes the Play Mode window in Studio). Reopening shows **Resume Interrupted Session** on the Title Screen. |

### Audio (`audio` track)

Audio names resolve automatically across `res://assets/audio/music`, `res://assets/audio/sfx`, and `res://assets/audio` (`.wav`, `.ogg`, `.mp3`), or by full `res://` / `user://` path.

| Kind | Parameters | Behavior |
| --- | --- | --- |
| `play_music` | `track: String`, `loop: bool` (default `true`) | Starts background music. Ignored if the same track is already playing. |
| `stop_music` | *(none)* | Stops active background music. |
| `play_sound` | `sound: String` | Plays a one-shot sound effect. |

### Scripting & State (`script` track)

| Kind | Parameters | Behavior |
| --- | --- | --- |
| `call_script` | `script_path: String`, `method: String`, `arg: String` | Instantiates `script_path` and awaits `method(vn, state, arg)`. Returning a non-empty sequence name jumps to that sequence. |
| `set_var` | `key: String`, `value: String` | Stores `story_state[key] = value`, accessible from GDScript hooks. |

---

## Deterministic Beat Execution Order

When multiple clips start on the same beat, `TimelineEvaluator` executes them in a fixed priority order rather than JSON array order:

1. **Auto-cleanup** of stretched stateful clips whose span just ended on this beat (`create_sub_window`, `window_fullscreen`, `change_wallpaper`, `set_shader`, `show_image`, `play_video`).
2. **Setup clips** starting on this beat, sorted by priority:
   `set_var` → `scene` → `dialog_reset` → `dialog_slide` → `show_char` → `hide_char` → `hide_image` / `show_image` / `stop_video` → `clear_shader` → `set_shader` → `stop_music` → `play_music` → `play_sound` → `window_title` → `window_fullscreen` → `resize_window` → `window_slide` → `window_center` → `window_shake` → `create_sub_window` → `sub_window_move_char` → `sub_window_say` → `close_sub_window` → `fake_error` → `notify` → `open_web` → `change_wallpaper` → `restore_wallpaper` → `force_close_window` → `call_script` (plus non-blocking `popup` and non-blocking `play_video`).
3. **Continuing spanning clips** (`start < beat < start + span`) enforce cutaway restores and holds.
4. **Transform clips** starting on this beat (`move_char`, `scale_char`) trigger smooth tweens.
5. **Blocking clips** starting on this beat: `wait` → blocking `play_video` → blocking `popup` → `say` → `narrator` → `choice` → `jump`. If no blocking clip starts here, a continuing stretched `choice`, `say`, or `narrator` clip holds the beat.

---

## Spanning Clips, Cutaways & Auto-Cleanup

Stretching a clip to `span > 1` unlocks NLE-style layering behavior shared between Stage Preview and Runtime:

- **Cutaway restore**: If a long `scene` (background), `set_shader`, `play_music` (BGM), `window_title`, or `dialog_slide` clip spans beats `0..5` and a 1-beat override starts at beat `2`, beat `3` automatically restores the underlying spanning clip.
- **Persistent holds**: Spanning `say`, `narrator`, `choice`, and `window_shake` clips extend playback through the end of their span. Spanning `hide_char`, `move_char`, `scale_char`, `dialog_slide`, `window_slide`, `resize_window`, and `set_var` clips maintain their values across their span unless a newer clip overrides them.
- **Auto-cleanup on span end**: When a stretched (`span > 1`) clip finishes at `beat + span`:
  - `create_sub_window` automatically closes its sub-window (unless another active `create_sub_window` with the same `id` covers that beat).
  - `window_fullscreen` (`enabled: true`) automatically exits fullscreen.
  - `change_wallpaper` automatically restores the original desktop wallpaper.
  - `set_shader` automatically clears its target slot (using `exit_ms` as the fade-out duration), unless another active `set_shader` on the same slot covers that beat.
  - `show_image` automatically fades out and hides its `id` slot (using `exit_ms`), unless another active `show_image` with the same `id` covers that beat.
  - `play_video` automatically stops playback, unless another active `play_video` covers that beat.

---

## BBCode Kinetic Text

Dialogue (`say`), narration (`narrator`), sub-window dialogue (`sub_window_say`), and backlog entries render through Godot's `RichTextLabel` with BBCode enabled. Common tags available in the Inspector toolbar include:

```bbcode
[b]Bold[/b]
[i]Italic[/i]
[color=#ffd166]Gold highlight[/color]
[shake rate=20.0 level=7]Shaking text[/shake]
[wave amp=30.0 freq=6.0]Waving text[/wave]
[rainbow]Rainbow animated text[/rainbow]
```

Tags can be nested, for example `[wave amp=25.0 freq=5.0][color=#ffd166]floating gold[/color][/wave]`.

---

## Easing Curves

All animated clips (`move_char`, `scale_char`, `dialog_slide`, `window_slide`, `window_center`, `resize_window`) accept any easing name supported by `EasingHelper` (`core/easing_helper.gd`):

- `LINEAR`
- `EASE_IN_QUAD`
- `EASE_OUT_QUAD`
- `EASE_IN_OUT_QUAD`
- `EASE_IN_CUBIC`
- `EASE_OUT_CUBIC`
- `EASE_IN_OUT_CUBIC` *(fallback default)*
- `EASE_OUT_BOUNCE`
- `EASE_OUT_ELASTIC`
- `EASE_IN_OUT_SINE`
