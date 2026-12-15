# Vin Studio Documentation

Welcome to the documentation for **Vin Studio**, a multi-track visual novel editor and runtime built in Godot 4.

## Guides

| Guide | Description |
| --- | --- |
| [Vin Studio User Guide](studio-guide.md) | Learn the editor workspace, asset importing, timeline editing, direct stage manipulation, Auto-Preview, Play Mode, and shortcuts. |
| [Timeline Format & Clip Reference](timeline-reference.md) | Complete specification for `.vntl.json` files, all 32 clip kinds, execution order, span/cutaway rules, BBCode kinetic text, and easing curves. |
| [GDScript Scripting Guide](scripting-guide.md) | Add custom GDScript hooks to timelines, read/write story state, or author full code-first stories extending `VNScript`. |
| [Exporting Standalone Games](exporting.md) | Build the `VinPlayer.exe` runtime template and package projects into standalone `.exe` + `game.pck` distributions. |
| [Architecture Overview](architecture.md) | Understand the autoload singletons, boot router, shared `TimelineEvaluator` engine, replay-based save/load, and multi-window system. |

## Bundled Examples

- **Timeline Showcase**: `res://timelines/sakura_demo.vntl.json` — Multi-scene project covering character tweens, window manipulation, multi-window clones, OS notifications/wallpaper, force-close resume, kinetic text, and GDScript hooks.
- **Custom Timeline Hooks**: `res://stories/custom_hooks.gd` — Example `call_script` hook functions (`example_hook`, `expression_montage`).
- **Code-First Story**: `res://stories/demo_story.gd` — Full `VNScript` subclass porting the original VisualBean showcase in pure GDScript.
