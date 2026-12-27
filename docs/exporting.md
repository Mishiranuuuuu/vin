# Exporting Standalone Games

Vin Studio can export any timeline project into a standalone playable Windows build (`<GameName>.exe` + `game.pck`) without shipping the editor UI or requiring end users to install Godot.

---

## How the Export Pipeline Works

Exporting uses a two-stage design implemented in `core/game_exporter.gd`, `core/game_bootstrap.gd`, and `export_presets.cfg`:

1. **Pre-built Player Runtime (`runtime/VinPlayer.exe`)**: Compiled once from Godot using the `VinPlayer` export preset in [export_presets.cfg](../export_presets.cfg). It embeds only the core engine, player UI (`ui/main.tscn`, `ui/sub_window.tscn`), and theme—excluding `studio/`, `timelines/`, `stories/`, and demo media—and sets the custom feature tag `vin_player`.
2. **Fast `PCKPacker` Game Packaging**: When you export a game from Vin Studio, `GameExporter.export_game()` copies `runtime/VinPlayer.exe` to `<output_dir>/<exe_name>.exe` and packs your timeline, manifest, assets, and custom scripts into `<output_dir>/game.pck`.

When the player launches `<exe_name>.exe`:

1. `GameBootstrap` (the first autoload) looks for `game.pck` (or `<exe_name>.pck`) next to the executable and mounts it with `ProjectSettings.load_resource_pack(pck, true)`.
2. `GameBootstrap` reads `res://game_manifest.json` from the mounted pack.
3. `core/boot_router.tscn` detects `OS.has_feature("vin_player")` / `GameBootstrap.is_packaged_game` and routes directly to `res://ui/main.tscn`.
4. `ui/main.gd` sets the Title Screen title, subtitle, and OS window title from `game_manifest.json`, loads `res://timelines/story.vntl.json`, and registers a `TimelineRunner` story.

---

## Step 1: Build the Player Runtime (`runtime/VinPlayer.exe`)

You only need to rebuild `runtime/VinPlayer.exe` once—or whenever you modify engine code under `core/`, `ui/`, or `assets/themes/`.

**Prerequisites**: Install the matching Godot 4 **Export Templates** in the Godot Editor (*Editor → Manage Export Templates*).

**Option A — Inside Vin Studio (Recommended)**:

1. Launch Vin Studio from the Godot Editor (`F5`).
2. Open **File → Export Game (`.exe` + `.pck`)...**.
3. Click **Build Runtime** (or **Rebuild Runtime**) in the **PRE-BUILT PLAYER RUNTIME** card. This runs:
   ```powershell
   <godot_exe> --headless --path <project_root> --export-release VinPlayer <project_root>/runtime/VinPlayer.exe
   ```

**Option B — From Godot Editor**:

Open **Project → Export...**, select the `VinPlayer` preset (Windows Desktop), and export to `runtime/VinPlayer.exe`.

> `runtime/` and `builds/` are listed in `.gitignore` so compiled binaries stay out of version control.

---

## Step 2: Export Your Game from Vin Studio

1. Open **File → Export Game (`.exe` + `.pck`)...**.
2. Fill in the export form:
   - **Game Title**: Shown on the Title Screen and window title bar.
   - **Subtitle (Optional)**: Shown beneath the title on the Title Screen.
   - **Error Report URL (Opt.)**: Optional GitHub `issues/new` URL, `mailto:` address, or HTTP(S) JSON webhook for the in-game Crash Screen's **Send Error Report** button (see [Crash Handler & Error Reporting Guide](crash-handler.md)).
   - **Executable Name**: Filename without `.exe` (sanitized to letters, digits, `_`, `-`).
   - **Output Folder**: Defaults to `<project_root>/builds/<ExecutableName>/`.
3. Choose packaging options:
   - **Pack project assets into `game.pck`**: Packs all supported files from `assets/backgrounds/`, `assets/characters/`, `assets/audio/`, `assets/images/`, `assets/videos/`, and `assets/shaders/`.
   - **Pack custom GDScript hooks (`stories/*.gd`)**: Packs `.gd` files from `res://stories/` so `call_script` hooks work in the exported build.
4. Click **Export Game (`.exe` + `game.pck`)**.
5. Once complete, use **Open Folder** to inspect the output or **Launch .exe** to test immediately.

### Exported Output Layout

Distribute both files together in the same folder (or ZIP archive):

```text
MyVisualNovel/
├── MyVisualNovel.exe
└── game.pck
```

### `game_manifest.json` Structure

Packed inside `game.pck` at `res://game_manifest.json`:

```json
{
	"title": "My Visual Novel",
	"subtitle": "Chapter 1",
	"report_url": "",
	"timeline": "res://timelines/story.vntl.json",
	"exported_at": "2026-12-15T18:46:04",
	"format_version": 1
}
```

---

## Raw Asset Loading in Exported Games

Because `GameExporter` packs raw media files directly into `game.pck` without running the Godot Editor's resource importer, `AssetLoader` (`core/asset_loader.gd`) and `AudioManager` (`core/audio_manager.gd`) include raw runtime decoders:

- **Images** (`AssetLoader`): Falls back to `Image.load_png_from_buffer`, `load_jpg_from_buffer`, or `load_webp_from_buffer` + mipmap generation, cached in memory as `ImageTexture`.
- **Audio** (`AudioManager`): Falls back to `AudioStreamWAV.load_from_file`, `AudioStreamOggVorbis.load_from_file`, or `AudioStreamMP3` byte loading.

- **Videos** (`AssetLoader`): Falls back to `VideoStreamTheora` for raw `.ogv` files packed into `game.pck`.
- **Shaders** (`ShaderLibrary`): Reads raw `.gdshader` text directly from `game.pck` via `FileAccess` if not pre-imported as a Godot resource, and compiles it into a `Shader` at runtime.

Supported packed extensions (`GameExporter.ALLOWED_ASSET_EXTS`):
`png`, `jpg`, `jpeg`, `webp`, `wav`, `ogg`, `mp3`, `ogv`, `ttf`, `otf`, `woff2`, `txt`, `json`, `tres`, `gdshader`.

---

## Platform & OS Fourth-Wall Notes

- **Windows**: All features work, including window slide/resize/shake, floating sub-windows, native error alerts, PowerShell balloon notifications, and desktop wallpaper get/change/restore. Note that `MetaOS` saves the user's original wallpaper path and listens for `NOTIFICATION_WM_CLOSE_REQUEST` to restore it automatically if the player closes the game early.
- **Linux / macOS**: The default `export_presets.cfg` ships with a Windows Desktop `VinPlayer` preset. To export for Linux or macOS, add a matching preset with the `vin_player` custom feature tag. On Linux and macOS, `notify` uses `notify-send` and `osascript` respectively, while `change_wallpaper` / `restore_wallpaper` are Windows-only no-ops.
- **User data locations**: Exported games store settings in `user://settings.cfg`, saves/thumbnails in `user://saves/` (`slot_1.json`..`slot_9.json`, `slot_1.png`..`slot_9.png`, and `shutdown_resume.json`), and crash tracebacks in `user://logs/`.
