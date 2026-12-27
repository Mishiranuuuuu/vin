# Vin Studio Documentation

Welcome to the documentation for **Vin Studio**, a multi-track visual novel editor and runtime built in Godot 4.

## Guides

| Guide | Description |
| --- | --- |
| [Vin Studio User Guide](studio-guide.md) | Learn the editor workspace, asset importing, timeline editing, direct stage manipulation, Auto-Preview, Play Mode, and shortcuts. |
| [Scene Flow Guide](scene-flow.md) | Visualize and connect branching scenes in the interactive node graph, run reachability checks, and fix broken targets. |
| [In-Game Popups, Images & Video Guide](media-and-popups.md) | Display styled modal alerts and toasts (`popup`), multi-slot overlay images/CGs (`show_image`), and `.ogv` cutscenes or looping videos (`play_video`). |
| [Shaders & Post-FX Guide](shaders.md) | Use the 9 built-in shader presets or author custom `.gdshader` effects for the screen, background, or individual characters. |
| [Crash Handler & Error Reporting Guide](crash-handler.md) | Automatic Godot error logging, Ren'Py-style in-game crash screen, `user://logs/` tracebacks, and opt-in bug reporting. |
| [Timeline Format & Clip Reference](timeline-reference.md) | Complete specification for `.vntl.json` files, all 39 clip kinds, execution order, span/cutaway rules, BBCode kinetic text, and easing curves. |
| [GDScript Scripting Guide](scripting-guide.md) | Add custom GDScript hooks to timelines, read/write story state, or author full code-first stories extending `VNScript`. |
| [Exporting Standalone Games](exporting.md) | Build the `VinPlayer.exe` runtime template and package projects into standalone `.exe` + `game.pck` distributions. |
| [Architecture Overview](architecture.md) | Understand the autoload singletons, boot router, shared `TimelineEvaluator` engine, replay-based save/load, and multi-window system. |

## Bundled Examples

- **Timeline Showcase**: `res://timelines/sakura_demo.vntl.json` — Multi-scene project covering character tweens, shaders, window manipulation, multi-window clones, OS notifications/wallpaper, force-close resume, kinetic text, and GDScript hooks.
- **Custom Shader**: `res://assets/shaders/pixelate.gdshader` — Example screen post-processing shader with auto-exposed Inspector uniforms (`pixel_size`, `grayscale`).
- **Custom Timeline Hooks**: `res://stories/custom_hooks.gd` — Example `call_script` hook functions (`example_hook`, `expression_montage`).
- **Code-First Story**: `res://stories/demo_story.gd` — Full `VNScript` subclass porting the original VisualBean showcase in pure GDScript.
- **Headless Tests**: `res://tests/run_tests.gd` — Automated regression suite (`godot --headless --path . --script res://tests/run_tests.gd`).
