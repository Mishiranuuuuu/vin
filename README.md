# Vin Studio

A Godot 4 visual novel engine and timeline editor built in GDScript. Vin reworks [VisualBean](https://github.com/Mishiranuuuuu/VisualBean) around a multi-track NLE workspace—similar to Premiere or CapCut—while keeping full GDScript scripting hooks and standalone `.exe` + `.pck` game exports.

## Highlights

- **Multi-track timeline editor (`studio/studio.tscn`)**: Arrange dialogue, characters, backgrounds, shaders/FX, audio, window/OS fourth-wall effects, and GDScript hooks across color-coded tracks with 0.25s snapping, magnetic edge alignment, span resizing, and 40-step Undo/Redo.
- **Interactive Scene Flow node graph**: Switch the center panel from **Stage** (`Alt+1`) to **Scene Flow** (`Alt+2`) to view all scenes as connected cards, wire `jump` and `choice` branches visually, auto-layout routes, and spot unreachable scenes or broken targets (with one-click missing scene creation).
- **Shaders & Post-FX (`core/shader_library.gd`)**: Apply 9 built-in GL Compatibility presets (`glitch`, `crt_vhs`, `vignette`, `blur`, `flashback`, `chromatic`, `wave_distort`, `hologram`, `silhouette`) or custom `.gdshader` files to the full screen, background, or individual characters—with automatic Inspector uniform controls and save-slot persistence.
- **In-game popups & media (CGs + `.ogv` video)**: Show styled modal alerts or non-blocking toasts (`popup`), fade in/out overlay images/CGs (`show_image` / `hide_image`), and play blocking cutscenes or looping background videos (`play_video` / `stop_video`).
- **Live 16:9 stage preview**: Scrub any point on the timeline to inspect the exact state (automatically carrying backgrounds, characters, music, shaders, and images from earlier scenes), drag characters directly on the stage (scroll wheel to scale), drag the dialogue box, or press **Space** for live Auto-Preview with typewriter text, eased tweens, shaders, audio, video, and clickable choices.
- **Fourth-wall & multi-window effects**: Shake, slide, resize, or retitle the game window, spawn independent floating OS sub-windows with their own characters and dialogue, show native OS alerts and desktop notifications, change/restore Windows wallpaper, or auto-save and force-close the game.
- **Safe FX preview mode**: Keep `Safe FX` enabled while editing so OS-level clips render as stage badges instead of disrupting your desktop.
- **GDScript escape hatches**: Trigger custom sync or `await` GDScript functions from any timeline beat via `call_script`, or write code-first stories extending `VNScript` and call `await play_timeline(...)`.
- **Full VN player runtime (`ui/main.tscn`)**: 9 save slots with live screenshots, a 200-line dialogue backlog, auto-read mode, kinetic BBCode text (`[shake]`, `[wave]`, `[rainbow]`, `[color]`), audio/text settings, one-time resume after `force_close_window()`, and a Ren'Py-style in-game crash screen with opt-in reporting.
- **Standalone game exporter**: Package any timeline project, imported assets, and custom scripts into `<GameName>.exe` + `game.pck` directly from **File → Export Game** without requiring players to install Godot.

## Requirements

- **Godot 4** (configured with `4.8` / `GL Compatibility` in [project.godot](project.godot)).
- **Godot Export Templates** (only needed when building `runtime/VinPlayer.exe` for standalone exports).
- **Windows** for full fourth-wall OS features (desktop wallpaper manipulation is Windows-only; notifications also support Linux via `notify-send` and macOS via `osascript`).

## Quick Start

1. Open [project.godot](project.godot) in the Godot 4 editor.
2. Run the project (`F5`). [core/boot_router.tscn](core/boot_router.tscn) automatically opens **Vin Studio** when running from the editor, loaded with the bundled [timelines/sakura_demo.vntl.json](timelines/sakura_demo.vntl.json) showcase.
3. Try the studio workflow:
   - Click any card in the left **Story / Assets / 4th Wall** dock (or double-click an empty timeline cell) to add a clip.
   - Drag characters directly on the center stage to position them, and scroll over a character to scale it.
   - Select any clip to edit its text, sprites, easing curve, choices, or `Enter / Duration / Exit` timing in the right **Inspector**.
   - Press **Space** to preview inline, or click **Play Game** / **Test Scene** in the top bar to launch the full VN runtime in a separate window.
4. Drag PNG/JPG/WEBP images, WAV/OGG/MP3 audio, `.ogv` videos, or custom `.gdshader` files straight onto the Vin Studio window to import them into `assets/`.

## Project Structure

```text
vin/
├── core/          # Autoload singletons, timeline data/evaluator/runner, SceneGraph, ShaderLibrary, exporter, VNScript API
├── studio/        # Vin Studio NLE editor UI (timeline, stage preview, Scene Flow graph, inspector, asset bin, export dialog)
├── ui/            # VN game player UI (stage, title screen, save/load, backlog, settings, sub-window)
├── stories/       # Custom GDScript hooks (custom_hooks.gd) and code-first story example (demo_story.gd)
├── timelines/     # Timeline project files (.vntl.json), including sakura_demo.vntl.json
├── assets/        # Backgrounds, character sprites, music/audio, images/CGs, videos (.ogv), shaders (.gdshader), and UI theme
├── runtime/       # Pre-built VinPlayer.exe runtime template (gitignored, built via export preset)
├── builds/        # Exported standalone games (gitignored)
├── tests/         # Automated headless regression test suite (run_tests.gd)
└── docs/          # Project documentation
```

## Documentation

Full guides and references live in [docs/](docs/README.md):

- [Vin Studio User Guide](docs/studio-guide.md) — Workspace layout, asset importing, timeline editing, live preview, Play Mode, and keyboard shortcuts.
- [Scene Flow Guide](docs/scene-flow.md) — Interactive node graph, drag-to-connect branching, reachability & broken-link diagnostics, and auto-layout.
- [In-Game Popups, Images & Video Guide](docs/media-and-popups.md) — Modal/toast popups, overlay CGs/images, `.ogv` cutscenes & looping background videos, and FFmpeg conversion tips.
- [Shaders & Post-FX Guide](docs/shaders.md) — Built-in shader presets, screen/background/character targets, custom `.gdshader` uniforms, and GDScript usage.
- [Crash Handler & Error Reporting Guide](docs/crash-handler.md) — Automatic error logging, Ren'Py-style in-game crash screen, `user://logs/` tracebacks, and optional report URLs.
- [Timeline Format & Clip Reference](docs/timeline-reference.md) — `.vntl.json` schema, all 39 clip types, timing and span rules, BBCode tags, and easing curves.
- [GDScript Scripting Guide](docs/scripting-guide.md) — Timeline script hooks, story variables, writing `VNScript` stories, and replay-safe scripting.
- [Exporting Standalone Games](docs/exporting.md) — Building `VinPlayer.exe`, packing `game.pck`, manifest structure, and OS feature notes.
- [Architecture Overview](docs/architecture.md) — Autoloads, boot routing, unified timeline evaluation, replay-based save/load, and multi-window design.

## Testing

Run the headless regression suite from the command line:

```bash
godot --headless --path . --script res://tests/run_tests.gd
```

The suite covers timeline auto-cleanup boundaries, spanning/cutaway evaluation, cross-scene editor preview carryover, in-game popups, overlay images and videos, crash handler logging and report screens, JSON schema validation, Undo/Redo history, `MetaOS` safeguards and wallpaper backup recovery, Scene Flow graph analysis, built-in and custom shader uniform parsing, immediate `wait_ms` cancellation, stretched dialogue single-execution, delayed-clip scene scoping, 1s timeline clock pacing, and replay-based save/load determinism.

## License

Source code is licensed under the [MIT License](LICENSE). Bundled demo art and music remain under their respective creators' licenses—see [assets/Credit.txt](assets/Credit.txt).

## Credits

Bundled demo assets are listed in [assets/Credit.txt](assets/Credit.txt):

- **Music**: *Enjoy* (Pufino), *Drifting Away* (shandr), *Beautiful Day* (Zambolino) via [freetouse.com/music](https://freetouse.com/music)
- **Character sprites**: [sutemo](https://sutemo.itch.io/halfbodyfemalesutemo)
- **Background**: [Devi Sharp](https://seriouslysenpai.itch.io/student-council)
- **Original concept**: [VisualBean](https://github.com/Mishiranuuuuu/VisualBean)
