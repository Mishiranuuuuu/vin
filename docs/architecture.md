# Architecture Overview

Vin is organized into three layers—**Core** (`core/`), **Studio** (`studio/`), and **Player UI** (`ui/`)—sharing a single deterministic timeline evaluator so what you see while scrubbing in the editor matches what plays in the game runtime.

```mermaid
flowchart TD
    Boot["core/boot_router.tscn"]
    Boot -->|"Editor / Studio"| Studio["studio/studio.tscn (Vin Studio)"]
    Boot -->|"vin_player / game.pck"| Player["ui/main.tscn (VN Player)"]

    Studio --> Stage["StagePreview"]
    Studio --> Flow["SceneFlowView -> SceneGraph"]
    Studio --> TLView["TimelineView"]
    Studio --> Insp["ClipInspector"]
    Studio --> Exp["ExportGameDialog -> GameExporter"]
    Studio -->|"Play Mode Window"| Player

    Stage --> Eval["TimelineEvaluator"]
    Stage --> ShLib["ShaderLibrary"]
    Runner["TimelineRunner (VNScript)"] --> Eval
    Player --> Engine["VNEngine Autoload"]
    Player --> ShLib
    Engine --> Runner
    Engine --> Win["WindowController + SubWindow"]
    Engine --> Meta["MetaOS"]
    Engine --> Audio["AudioManager"]
    Engine --> Save["SaveManager"]
```

---

## Startup & Boot Routing

1. **Autoloads** initialize in the exact order declared in `project.godot`:
   1. `GameBootstrap` (`core/game_bootstrap.gd`) — In `_enter_tree()`, checks for `game.pck` / `<exe_name>.pck` next to the executable (skipped in Editor unless `vin_player` feature is set), mounts it via `ProjectSettings.load_resource_pack`, and parses `res://game_manifest.json`.
   2. `SettingsManager` (`core/settings_manager.gd`) — Loads/saves `user://settings.cfg` and emits `settings_changed`.
   3. `CrashHandler` (`core/crash_handler.gd`) — Hooks Godot 4's `OS.add_logger()` to capture engine/script/shader errors and backtraces, writes `user://logs/latest_error.txt`, drives the Ren'Py-style in-game `CrashScreen`, and handles opt-in reporting.
   4. `AudioManager` (`core/audio_manager.gd`) — Manages `BGMPlayer` and `SFXPlayer` `AudioStreamPlayer` nodes, listens to `SettingsManager.settings_changed`, and resolves assets by short name with raw WAV/OGG/MP3 fallback.
   5. `SaveManager` (`core/save_manager.gd`) — Reads/writes 9 JSON save slots + 256×144 PNG thumbnails and the one-time `shutdown_resume.json` file under `user://saves/`.
   6. `MetaOS` (`core/meta_os.gd`) — Native OS alerts, notifications, browser links, and Windows wallpaper manipulation with automatic close-time restoration.
   7. `WindowController` (`core/window_controller.gd`) — Controls the active target OS window (either `get_tree().root` or Studio's Play Mode `Window`) and tracks spawned `SubWindow` instances by string ID.
   8. `VNEngine` (`core/vn_engine.gd`) — Central runtime state machine, signal hub, story runner, and replay-based save/load coordinator.
2. **Main Scene**: `res://core/boot_router.tscn` (`core/boot_router.gd`) checks `OS.has_feature("vin_player")`, `GameBootstrap.is_packaged_game`, and whether `res://studio/studio.tscn` exists:
   - Exported player builds → `res://ui/main.tscn`
   - Editor / Studio builds → `res://studio/studio.tscn`

---

## Core Modules (`core/`)

| File | Class / Autoload | Responsibility |
| --- | --- | --- |
| `boot_router.gd` | *(scene script)* | Routes startup between Studio and Player. |
| `game_bootstrap.gd` | `GameBootstrap` | Mounts external `game.pck` and loads `game_manifest.json`. |
| `game_exporter.gd` | `GameExporter` | Copies `VinPlayer.exe`, packs `game.pck` via `PCKPacker`, and triggers headless runtime builds. |
| `asset_loader.gd` | `AssetLoader` | Resolves background, character, overlay image, and `.ogv` video short names to `Texture2D` / `VideoStream`, with raw PNG/JPG/WEBP buffer and `VideoStreamTheora` fallbacks. |
| `audio_manager.gd` | `AudioManager` | Looping BGM and one-shot SFX playback with raw WAV/OGG/MP3 fallback. |
| `easing_helper.gd` | `EasingHelper` | Maps easing string names to Godot `Tween.TransitionType` + `Tween.EaseType`. |
| `timeline_data.gd` | `TimelineData` | `.vntl.json` schema defaults, validation/normalization, clip factory (`CLIP_DEFAULTS`), timing math, summaries, and JSON file I/O. |
| `timeline_evaluator.gd` | `TimelineEvaluator` | Pure deterministic evaluator for clip priority, spans, cutaways, auto-cleanup, and cross-scene entry state (`compute_scene_entry_state`) shared by editor and runtime. |
| `timeline_runner.gd` | `TimelineRunner` | `VNScript` subclass that steps through `.vntl.json` sequences inside `VNEngine`, running clips and GDScript hooks. |
| `scene_graph.gd` | `SceneGraph` | Analyzes jump/choice edges, BFS reachability, endings, broken links, layered auto-layout, and reference-safe scene renames. |
| `shader_library.gd` | `ShaderLibrary` | 9 built-in GL Compatibility shader generators (Screen & Sprite modes), custom `.gdshader` loader, and uniform parser. |
| `vn_engine.gd` | `VNEngine` | Manages active story runs (`_run_id`), visual/media/popup state, backlog, auto-mode, and replay-based save/load. |
| `vn_script.gd` | `VNScript` | High-level story scripting base class wrapping `VNEngine`, `WindowController`, `MetaOS`, and `play_timeline()`. |
| `window_controller.gd` | `WindowController` | Tweens OS window geometry/shake and manages floating `SubWindow` nodes. |
| `meta_os.gd` | `MetaOS` | Cross-platform notifications/alerts/URLs and Windows wallpaper control. |
| `save_manager.gd` | `SaveManager` | Disk persistence for 9 save slots + thumbnails and `shutdown_resume.json`. |
| `settings_manager.gd` | `SettingsManager` | `ConfigFile` persistence for audio, text speed, auto-read delay, fullscreen, OS effects, and crash reporting toggles. |
| `crash_handler.gd` | `CrashHandler` | Global `Logger` hook, traceback formatter, `user://logs/` writer, and optional GitHub/mailto/HTTP error reporter. |

---

## Unified Timeline Evaluation

A common pitfall in timeline editors is preview/runtime drift. Vin avoids this by centralizing timeline semantics in `TimelineEvaluator` (`core/timeline_evaluator.gd`):

- **`StagePreview.evaluate_sequence_at_beat()`** calls `TimelineEvaluator.evaluate_state_at()` with an optional `initial_state` computed by `TimelineEvaluator.compute_scene_entry_state()` (walking the shortest reachable path from `start_sequence`) so scrubbing any downstream scene carries over its background, characters, BGM, shaders, overlay images, and dialog position just like the runtime.
- **`StagePreview.play_live_beat()`** combines `evaluate_state_at()` with pre-step snapshots, live cross-scene `_preview_carry_state` across `jump`/`choice` transitions, and clip `enter_ms` / `duration_ms` / `exit_ms` fields to animate tweens, fade-ins/fade-outs, typewriter text, in-stage shake, popups, overlay images, video, and live audio.
- **`TimelineRunner._run_sequence()`** uses the same `KIND_PRIORITY`, `get_max_executable_seq()`, `is_clip_continuing_at()`, cutaway-restore, and stretched-clip auto-cleanup rules during live gameplay.

---

## Replay-Based Save & Load

Instead of trying to serialize arbitrary GDScript coroutine call stacks, `VNEngine` uses deterministic replay:

1. **Tracking**: Every `say()`, blocking `popup()`, and blocking `play_video()` increments `_current_step`. Every `menu()` appends the chosen index to `_choice_history`.
2. **Saving**: `_build_save_dict()` records `step_index`, `choice_history`, timestamp, description snippet, current background, intended music, visible characters (`image`, `x`, `y`, `scale`), active shaders (`active_shaders`), visible overlay images (`visible_images`), active looping/non-blocking video (`active_video`), window size/position/title, and custom dialogue box position. `ui/main.gd` briefly hides the save overlay to capture a clean viewport screenshot, resized to `256×144` PNG.
3. **Loading**: `_restore_from_save_dict()` cancels the current run (incrementing `_run_id`), immediately restores visual/window/audio state, sets `_target_step = step_index` and `_choice_replay = choice_history`, and spawns a fresh `VNScript` instance.
4. **Skip Mode**: While `_current_step < _target_step`, `is_skipping()` returns `true`. `say()` advances without waiting, `menu()` returns recorded choices from `_choice_replay`, and side-effecting commands (`sleep`, `window_shake`, `fake_error`, `force_close_window`, etc.) are skipped until the run lands on `_target_step`.
5. **Force-Close Resume**: `force_close_window()` writes `shutdown_resume.json` with `step_index = _current_step + 1` so resuming lands on the line immediately after the shutdown rather than re-triggering it.

---

## Multi-Window & Studio Play Mode

`project.godot` sets `display/window/subwindows/embed_subwindows=false`, allowing Godot `Window` nodes to render as real OS desktop windows:

- **Story Sub-Windows**: `WindowController.create_sub_window()` instantiates `res://ui/sub_window.tscn` (`ui/sub_window.gd`), a self-contained OS window with its own background, character layer, and dialogue panel.
- **Studio Play Mode Isolation**: When you click **Play Game** or **Test Scene** in Vin Studio, `studio.gd` spawns a separate 1280×720 `Window` hosting `res://ui/main.tscn` and calls `WindowController.set_target_window(_play_window)`. All window effects target that play window, and closing it calls `VNEngine.stop_active_session()` and resets `WindowController.set_target_window(null)`.

---

## Studio UI Modules (`studio/`)

| File | Role |
| --- | --- |
| `studio.gd` / `studio.tscn` | Root workspace controller: top bar, dock splitters, asset scanning & OS drag-and-drop import, Auto-Preview + cross-scene carryover orchestration, and Play Mode window lifecycle. |
| `project_history.gd` | `ProjectHistory` — self-contained 40-step deep-copy Undo/Redo snapshot stack for Vin Studio projects. |
| `scene_flow_view.gd` | `SceneFlowView` — interactive 2D node-graph canvas for viewing scenes, dragging connections, inspecting edges, and fixing broken targets. |
| `timeline_view.gd` | Custom-drawn (`_draw()`) multi-track timeline widget with interval-packed sub-lanes, 0.25s grid snapping, magnetic edge/playhead snapping, resize handles, duration bars, exit ramps, and context menus. |
| `stage_preview.gd` | Scaled 1280×720 `AspectRatioContainer` viewport with hover/drag overlays, center snap guides, direct character/dialogue manipulation, live shader/image/video/popup rendering, transport bar, and Auto-Preview runner. |
| `clip_inspector.gd` | Context-sensitive right-hand property editor with Timing card, BBCode toolbar, placement/scale/resolution presets, popup/image/video editors, dynamic shader parameter controls, audio auditioning, and choice editor. |
| `bin_item.gd` | Click-to-add and drag-and-drop card/tile/thumbnail widgets for the left dock. |
| `export_dialog.gd` | Modal UI wrapping `GameExporter` for building `VinPlayer.exe` and exporting standalone games. |
| `studio_theme.gd` / `studio_icons.gd` | Programmatic Godot-inspired dark editor theme and vector/icon helper. |

---

## Automated Tests (`tests/run_tests.gd`)

Run the headless regression suite against `TimelineEvaluator`, `TimelineData`, `ProjectHistory`, `MetaOS`, `SceneGraph`, `ShaderLibrary`, `TimelineRunner`, and replay-based save/load:

```powershell
godot --headless --path . --script res://tests/run_tests.gd
```
