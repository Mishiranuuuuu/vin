# GDScript Scripting Guide

Vin Studio supports two ways to write GDScript logic alongside (or instead of) the timeline editor:

1. **Timeline Script Hooks (`call_script`)**: Invoke custom GDScript functions from any beat on a `.vntl.json` timeline.
2. **Code-First Stories (`VNScript`)**: Subclass `VNScript` in GDScript for full procedural control, optionally embedding `.vntl.json` timelines with `await play_timeline(...)`.

---

## 1. Timeline Script Hooks (`call_script`)

Drop a **Call GDScript Hook** clip onto any beat (default track: `Script Hooks`) and set:

- **Script Path**: e.g. `res://stories/custom_hooks.gd`
- **Method Name**: e.g. `example_hook`
- **Argument**: arbitrary `String` passed as the third parameter

> **Tip**: Keep hook scripts inside `res://stories/` so the standalone game exporter automatically packs them into `game.pck` when **Pack custom GDScript hooks** is checked.

### Hook Signature

Your script should extend `RefCounted` (the default if omitted) and define methods with this signature:

```gdscript
extends RefCounted

func check_affection(vn: TimelineRunner, state: Dictionary, arg: String) -> String:
	var affection := int(state.get("affection", 0))
	if arg == "gift":
		affection += 1
		state["affection"] = affection

	if affection >= 3:
		vn.show_char("Sakura", "demo_girl_happy")
		await vn.say("Sakura", "You remembered!")
		return "good_ending" # Dynamically jumps to the "good_ending" sequence

	return "" # Empty string continues the current sequence normally
```

- `vn` (`TimelineRunner`): Subclasses `VNScript`, giving full access to every engine command (`vn.say`, `vn.menu`, `vn.show_char`, `vn.window_shake`, `vn.sleep`, etc.).
- `state` (`Dictionary`): The shared `story_state` dictionary populated by `set_var` clips and previous hooks during the current run.
- `arg` (`String`): The argument string configured on the clip in the Inspector.
- **Return value**: Return a `String` matching a sequence name in the project to branch immediately, or `""` to keep executing the current beat/sequence.
- **Async support**: `TimelineRunner` calls hooks with `await inst.call(...)`, so hooks can freely `await vn.say(...)`, `await vn.menu(...)`, or `await vn.sleep(...)`.

See [stories/custom_hooks.gd](../stories/custom_hooks.gd) for working examples (`example_hook` and `expression_montage`).

### Using `set_var` Clips with Hooks

Place a **Set Story Variable** (`set_var`) clip on any beat to set `story_state[key] = value`. Because `set_var` has execution priority `0` (before all other clips on the same beat), a `call_script` clip on the same beat can read the updated value immediately. Note that `set_var` values entered in the Inspector are stored as `String`, so convert numeric values with `int(...)` or `float(...)` in your hook.

---

## 2. Code-First Stories (`VNScript`)

You can write an entire story in GDScript by extending `VNScript` (`core/vn_script.gd`) and overriding `func run() -> void:`. See [stories/demo_story.gd](../stories/demo_story.gd) for a complete showcase.

```gdscript
class_name MyStory
extends VNScript

func run() -> void:
	window_title("My Visual Novel")
	play_music("Beautiful Day")
	scene("council")

	show_char("Sakura", "demo_girl_neutral", -350, 50, 0.8)
	move_char("Sakura", 100, 50, 800, "EASE_OUT_CUBIC")

	if not await say("Sakura", "Welcome! Where should we go?"):
		return

	var choice := await menu(["Play timeline chapter", "Quit"])
	if choice < 0 or is_aborted():
		return

	if choice == 0:
		await play_timeline("res://timelines/sakura_demo.vntl.json", "intro")
```

### Registering a Code-First Story

`ui/main.gd` registers the active story factory with `VNEngine.register_story(factory: Callable)`:

```gdscript
VNEngine.register_story(func(): return MyStory.new())
```

Each time a new game starts or a save slot is loaded, `VNEngine` calls the factory to construct a fresh `VNScript` instance and binds it to the new run ID.

### Embedding Timelines Inside GDScript

Any `VNScript` (including `TimelineRunner`) can execute a `.vntl.json` file or project dictionary inline:

```gdscript
await play_timeline("res://timelines/chapter_1.vntl.json")
# Or start at a specific sequence:
await play_timeline("res://timelines/chapter_1.vntl.json", "boss_choice")
```

---

## 3. Replay-Safe Scripting Rules

Vin uses a **deterministic replay save/load system** (`VNEngine`):

- Every `say()` / `narrator()`, blocking `popup()`, and blocking `play_video()` increments `_current_step`.
- Every `menu()` records the chosen option index in `_choice_history`.
- When loading a save slot (or resuming after `force_close_window()`), `VNEngine` restores the saved visual/window/shader/image/video state, creates a fresh story instance, and races through the script in **skip mode** (`is_skipping() == true`)—instantly returning from `say()`, `sleep()`, blocking `popup()`, blocking `play_video()`, and replaying recorded `menu()` choices—until it reaches the saved step index.

To keep custom GDScript stories and hooks safe across save/load and returning to the main menu:

1. **Check cancellation after every `await`**: `say()`, `narrator()`, `sleep()`, `popup()`, and `play_video()` return `false` if the run was aborted (for example, the player loaded another save or returned to the title screen). `menu()` returns `-1` when aborted. Return early when aborted:
   ```gdscript
   if not await say("Sakura", "Hello!"):
       return
   ```
2. **Avoid non-deterministic branching**: Branching on `randf()` or wall-clock time without storing or fixing the seed can cause replay to take a different branch than the saved run.
3. **Avoid external side effects while skipping**: All built-in `VNScript` commands (`window_shake`, `fake_error`, `change_wallpaper`, `force_close_window`, etc.) automatically no-op when `is_skipping()` is `true`. If your custom hook performs its own side effects (such as writing a file or spawning custom nodes), guard them with `if not vn.is_skipping():`.

---

## 4. `VNScript` API Reference

### Flow & State

| Method | Returns | Description |
| --- | --- | --- |
| `is_aborted()` | `bool` | `true` if this story run has been cancelled or superseded. |
| `is_skipping()` | `bool` | `true` while `VNEngine` is fast-forwarding to a loaded save step. |
| `await say(speaker, text)` | `bool` | Shows dialogue with a speaker name and waits for advance. |
| `await narrator(text)` | `bool` | Shows narration without a speaker name and waits for advance. |
| `await menu(options: Array[String])` | `int` | Displays choice buttons and returns the 0-based selected index (`-1` if aborted). |
| `await sleep(duration_ms: int)` | `bool` | Pauses for `duration_ms` ms (skips instantly during save replay). |
| `await popup(title, message, button_text = "OK", style = "info", image_name = "", blocking = true, duration_ms = 0)` | `bool` | Displays an in-game modal alert (`blocking = true`) or auto-closing toast (`blocking = false`). |
| `await play_timeline(path_or_dict, start_sequence = "")` | `void` | Runs a `.vntl.json` timeline path or project dictionary inline. |
| `report_error(summary, detail = "")` | `void` | Reports a handled error to `CrashHandler` (logs traceback and opens the in-game Crash Screen when enabled). |

### Stage: Backgrounds, Characters & Dialogue Box

| Method | Description |
| --- | --- |
| `scene(background_name)` | Sets the active stage background. |
| `show_char(char_name, image_name, x = -1.0, y = -1.0, scale_factor = -1.0)` | Shows or updates a character sprite. Negative `x`/`y` or `scale_factor` preserves current values. |
| `move_char(char_name, x, y, duration_ms = 0, easing = "EASE_IN_OUT_CUBIC")` | Moves or tweens a visible character to `(x, y)`. |
| `scale_char(char_name, factor, duration_ms = 0, easing = "EASE_IN_OUT_CUBIC")` | Scales or tweens a visible character. |
| `hide_char(char_name)` | Removes a character from the stage. |
| `show_image(id, image_name, fit = "center", x = 640.0, y = 320.0, scale_factor = 0.75, layer = "below_dialogue", duration_ms = 300)` | Displays an overlay CG/image on slot `id` (`fit`: `"center"`, `"fullscreen"`, `"custom"`). |
| `hide_image(id = "all", duration_ms = 300)` | Fades out and hides overlay image `id` (or `"all"`). |
| `await play_video(video_name, loop = false, wait_until_finished = true, allow_skip = true, layer = "above_dialogue", volume = 1.0, fit = "contain")` | Plays an `.ogv` video cutscene or looping background video. |
| `stop_video()` | Stops and hides the active video player. |
| `dialog_pos(x, y)` | Instantly moves the dialogue box to `(x, y)`. |
| `dialog_slide(x, y, duration_ms, easing = "EASE_IN_OUT_CUBIC")` | Tweens the dialogue box to `(x, y)`. |
| `dialog_reset()` | Resets the dialogue box to `(30, 515)` / `1220×185`. |

### Shaders & Post-FX

See the [Shaders & Post-FX Guide](shaders.md) for built-in preset IDs and custom `.gdshader` uniforms.

| Method | Description |
| --- | --- |
| `set_shader(shader_name, target = "screen", character = "", intensity = 0.65, uniforms = {}, duration_ms = 0, easing = "EASE_OUT_CUBIC")` | Applies a built-in preset or custom `.gdshader` to `"screen"`, `"background"`, or `"character"`. |
| `clear_shader(target = "screen", character = "", duration_ms = 0)` | Fades out and removes the shader on `"screen"`, `"background"`, `"character"`, or `"all"`. |

### Audio

| Method | Description |
| --- | --- |
| `play_music(track_name, loop = true)` | Plays looping or one-shot BGM by short name or path. |
| `stop_music()` | Stops active BGM. |
| `play_sound(sfx_name)` | Plays a one-shot SFX. |

### Main Window & Sub-Windows

| Method | Description |
| --- | --- |
| `window_title(title)` | Sets the OS window title. |
| `window_move(x, y)` | Moves the OS window immediately. |
| `window_slide(x, y, duration_ms, easing = "EASE_IN_OUT_CUBIC")` | Tweens the OS window position. |
| `window_center(duration_ms = 0, easing = "EASE_IN_OUT_CUBIC")` | Centers the window on the active monitor. |
| `window_size(width, height)` | Resizes the OS window immediately. |
| `resize_window(width, height, duration_ms, easing = "EASE_IN_OUT_CUBIC")` | Tweens the window size from its top-left corner. |
| `resize_window_centered(width, height, duration_ms, easing = "EASE_IN_OUT_CUBIC")` | Tweens the window size while keeping it centered. |
| `window_shake(intensity, duration_ms)` | Shakes the OS window randomly by `±intensity` px. |
| `window_fullscreen(enabled)` | Enables or disables fullscreen mode. |
| `create_sub_window(id, title, width, height)` | Spawns a floating OS `SubWindow` tracked by `id`. |
| `close_sub_window(id)` | Closes and frees sub-window `id`. |
| `sub_window_pos(id, x, y)` | Positions sub-window `id` on the desktop. |
| `sub_window_bg(id, image_name)` | Sets the background texture inside sub-window `id`. |
| `show_in_sub_window(id, char_name, image_name, x, y, scale_factor = 1.0)` | Displays a character sprite inside sub-window `id`. |
| `move_in_sub_window(id, char_name, x, y)` | Smoothly moves a character inside sub-window `id` (0.35s cubic ease-out). |
| `sub_window_say(id, speaker, text)` | Displays dialogue text inside sub-window `id`. |

### OS Fourth-Wall Meta Commands

| Method | Returns | Description |
| --- | --- | --- |
| `fake_error(title, message)` | `void` | Shows a native OS alert dialog. |
| `notify(title, message)` | `void` | Sends an OS desktop notification. |
| `open_web(url)` | `void` | Opens `url` in the system default browser. |
| `get_wallpaper()` | `String` | *(Windows)* Reads the current desktop wallpaper path from the registry. |
| `change_wallpaper(image_path)` | `bool` | *(Windows)* Saves original wallpaper and sets a new one. |
| `restore_wallpaper()` | `bool` | *(Windows)* Restores the saved wallpaper. |
| `force_close_window()` | `void` | Writes `shutdown_resume.json` at `current_step + 1` and closes the game. |
