# Vin Studio User Guide

Vin Studio (`res://studio/studio.tscn`) is a non-linear visual novel editor modeled after video editors like Premiere and CapCut. Instead of writing dialogue scripts line by line, you place clips on parallel tracks along a beat/second timeline and preview the result live on a 16:9 stage.

## Workspace Layout

The studio is split into five resizable areas:

1. **Top Menu & Run Bar**: Project file actions, Save indicator (`Save*` when unsaved), scene selector, Undo/Redo, `Safe FX` toggle, Quick Start help (`?`), **Test Scene**, and **Play Game**.
2. **Left Dock — Asset & FX Bin**: Searchable catalog split into three tabs (`Story`, `Assets`, `4th Wall`).
3. **Center Dock — Stage & Scene Flow Tabs**: Switch between the interactive 1280×720 **Stage** preview (`Alt+1`) and the visual **Scene Flow** node graph (`Alt+2`, see [Scene Flow Guide](scene-flow.md)).
4. **Right Dock — Context Inspector**: Shows project/scene overview and quick-add buttons when no clip is selected, or full property and timing controls for the selected clip.
5. **Bottom Dock — Multi-Track Timeline**: Beat/second ruler, color-coded tracks, clip blocks with duration bars and exit ramps, drag-and-drop placement, and zoom controls.

---

## Managing Projects & Scenes

### Projects (`.vntl.json`)

Use the **File** menu in the top-left bar:

- **New Project**: Starts an empty project (`intro` scene) at `user://new_story.vntl.json`.
- **Open Project...**: Loads any `.vntl.json` or `.json` timeline file. You can also drop a `.json` timeline file directly onto the Vin Studio window to open it.
- **Save (`Ctrl+S`) / Save As...**: Writes the current project to disk as formatted JSON.
- **Import Background(s) / Character Sprite(s) / Audio / Shader (`.gdshader`) / Video (`.ogv`)**: Copies media or shader files into `res://assets/`.
- **Export Game (`.exe` + `.pck`)...**: Opens the standalone game exporter (see [Exporting Standalone Games](exporting.md)).

### Scenes (Sequences)

A Vin Studio project is organized into named **scenes** (stored as `sequences` in `.vntl.json`). Scenes are how you structure chapters and branching routes (`choice` options and `jump` clips target scene names).

From the **Scene** dropdown in the top bar:

- Select a scene from the dropdown to switch timelines.
- Click **+** to create a new scene.
- Click the **⋯** menu to **Rename Scene** (automatically rewires all incoming `jump` and `choice` references), **Duplicate Scene**, **Set as Start Scene**, or **Delete Scene** (at least one scene must remain).

### Scene Flow Graph (`Alt+2`)

Switch the center workspace to **Scene Flow** to view and edit how every scene in your project connects:

- **Visual node cards**: Displays every scene with dialogue/choice counts, duration, active background, and status badges (`START`, `END`, `UNREACHABLE`, `SCRIPT`).
- **Curved connection arrows**: Indigo arrows for `choice` branches (with option labels), cyan arrows for `jump` clips, dashed loop-back curves, and red dashed arrows to **Missing Scene** ghost cards (click any ghost card to create that scene immediately).
- **Direct graph editing**:
  - **Click** a scene card to inspect its timeline below; **double-click** to open it in **Stage**.
  - **Click an arrow's label pill** to jump straight to that `jump` or `choice` clip in the timeline and Inspector.
  - **Drag from a card's right `+` port onto another scene** to wire a new `jump` clip or `choice` option between them.
  - **Drag cards** to arrange your layout (saved in the `.vntl.json` under `graph_layout`), or click **Auto Layout** / **Fit View** in the Scene Flow toolbar.
  - **Right-click** any scene card to open, test, set as start, rename, duplicate, or delete it.

---

## Importing & Browsing Assets

The **Assets** tab in the left dock automatically scans:

| Category | Project Directory | Supported Formats | Default Clip Created |
| --- | --- | --- | --- |
| Backgrounds | `res://assets/backgrounds/` | `.png`, `.jpg`, `.jpeg`, `.webp` | `scene` |
| Character Sprites | `res://assets/characters/` | `.png`, `.jpg`, `.jpeg`, `.webp` | `show_char` |
| Music / Audio | `res://assets/audio/music/` | `.wav`, `.ogg`, `.mp3` | `play_music` |
| Images / CGs | `res://assets/images/` | `.png`, `.jpg`, `.jpeg`, `.webp` | `show_image` |
| Videos | `res://assets/videos/` | `.ogv` (Ogg Theora) | `play_video` |
| Shaders | `res://assets/shaders/` | `.gdshader` (plus 9 built-in presets) | `set_shader` |

You can add new assets in three ways:

1. Click **+ BG**, **+ Char**, **+ Audio**, **+ Image**, **+ Video**, or **+ Shader** at the top of the **Assets** tab.
2. Choose **File → Import ...** from the top menu.
3. **Drag files from your OS file explorer** straight onto the Vin Studio window:
   - Audio files (`.wav`, `.ogg`, `.mp3`) are copied into `assets/audio/music/` immediately.
   - Video files (`.ogv`) are copied into `assets/videos/` immediately.
   - Shader files (`.gdshader`) are copied into `assets/shaders/` immediately.
   - Image files (`.png`, `.jpg`, `.jpeg`, `.webp`) open a prompt asking whether to import them into Backgrounds, Character Sprites, or Images / CGs.

> **Video format note**: Godot 4 natively plays `.ogv` (Ogg Theora) video files. To convert an `.mp4` or `.webm` video with FFmpeg: `ffmpeg -i input.mp4 -c:v libtheora -q:v 7 -c:a libvorbis -q:a 5 output.ogv`.

Use the **Open Folder** button to view `assets/` in your file explorer, **Refresh** to rescan manually added files, or the play/stop button beside any audio track to audition it in place.

The search bar at the bottom of the left dock filters items across all three tabs (`Story`, `Assets`, `4th Wall`).

---

## Editing the Multi-Track Timeline

### Tracks

Every new scene starts with seven color-coded tracks:

- **Dialogue** (`dialogue`) — `say`, `narrator`, `choice`, `popup`, `jump`, `wait`
- **Sakura** (`character`) — `show_char`, `move_char`, `scale_char`, `hide_char`
- **Background & UI** (`background`) — `scene`, `show_image`, `hide_image`, `play_video`, `stop_video`, `dialog_slide`, `dialog_reset`
- **Shaders & FX** (`fx`) — `set_shader`, `clear_shader` (see [Shaders & Post-FX Guide](shaders.md))
- **Window / 4th Wall** (`meta`) — window animations, floating sub-windows, OS interactions
- **Audio** (`audio`) — `play_music`, `stop_music`, `play_sound`
- **Script Hooks** (`script`) — `call_script`, `set_var`

Click **Character Track** in the timeline toolbar to add extra character lanes (for example, `Alice`) to the current scene. If multiple clips overlap on the same track, the timeline automatically packs them into sub-lanes so nothing is hidden.

### Adding, Moving & Resizing Clips

- **Click a card** in the left dock (or Quick Add in the idle Inspector) to insert it at the current playhead position on its default track.
- **Drag and drop** any card from the left dock onto a specific track and second.
- **Double-click an empty timeline cell** to insert the default clip for that track type (`say`, `show_char`, `scene`, `set_shader`, `window_shake`, `play_music`, or `call_script`).
- **Right-click a clip** to duplicate it, nudge it `-1s` or `+1s`, or delete it.
- **Right-click an empty cell** to add common clips, insert a blank `1s` gap (shifting later clips right), or remove `1s` (deleting clips at that second and shifting later clips left).
- **Drag a clip horizontally** to reposition its start time. Movement snaps to a `0.25s` grid and magnetically snaps to the playhead and other clip start/end edges (highlighted with a cyan guide line).
- **Drag a clip's right edge** to stretch its span or duration.
- Use **Insert 1s** and **Remove 1s** in the timeline toolbar to ripple-edit time across all tracks, and the **zoom slider** (`-` / `+`) to adjust horizontal scale.

---

## Direct Stage Manipulation

The center **Stage Preview** renders a 1280×720 view of the active scene at the playhead beat:

- **Move a character**: Click and drag any visible character sprite on the canvas. A vertical center guide snaps when the character approaches horizontal center. Releasing updates an existing `move_char`/`show_char` clip on the current beat, or creates a new `move_char` clip automatically.
- **Scale a character**: Hover over a character sprite and scroll the **mouse wheel** up or down. This updates an existing `scale_char`/`show_char` clip on the current beat, or creates a new `scale_char` clip.
- **Move the dialogue box**: Click and drag the dialogue panel anywhere on the stage to create or update a `dialog_slide` clip at the current beat.

---

## Context Inspector

When **no clip is selected** (press `Esc` or click **Overview**), the right dock displays:

- Editable **Story Title**
- Current scene name, playhead time, and clip counts
- One-click **Quick Add** buttons (`Dialogue`, `Character`, `Background`, `Choice`)

When a **clip is selected**, the Inspector shows:

- **Timing card**:
  - `Start (s)` (`beat`) and `Length (s)` (`span`)
  - `Enter (ms)` — delay before the clip starts
  - `Duration (ms)` — animation, wait, or fade-in length
  - `Exit (ms)` — hold/fade-out time before advancing
- **Properties card** tailored to the clip kind:
  - **BBCode toolbar** on dialogue and narration clips (`B`, `I`, `Shake`, `Wave`, `Gold`, `Rainbow`) that wraps selected text or inserts tags at the caret.
  - **Quick Placement** (`Off-L`, `Left`, `Center`, `Right`, `Off-R`) and **Scale presets** (`0.6x`, `0.8x`, `1.0x`, `1.2x`) for characters, plus toggles to keep the character's current position or scale when only changing expressions.
  - **Resolution presets** (`1280×720`, `960×540`, `640×360`) for `resize_window`.
  - **Choice editor** to add/remove options and pick target scenes from a dropdown.
  - **Popup, Image & Video editors** for styling in-game modal/toast popups, overlay CG layout/layers, and `.ogv` video playback options (see [In-Game Popups, Images & Video Guide](media-and-popups.md)).
  - **Shader parameter editors** with live sliders, toggles, and color pickers for all 9 built-in presets and custom `.gdshader` uniforms.
  - **Listen / Stop** preview buttons on audio clips.
- **Duplicate** and **Delete** action buttons at the bottom.

---

## Live Auto-Preview, Cross-Scene Carryover & Safe FX

### Cross-Scene State Carryover

Just like the built game runtime, Vin Studio carries persistent visual and audio state (background, character sprites, BGM, dialogue box position, active shaders, overlay images, and looping videos) across scenes:

- When you select or scrub any reachable scene (for example, `character_demo` reached from `intro`), the Stage Preview automatically computes its entry state along the shortest path from `start_sequence`.
- During inline **Auto-Preview**, clicking a Choice option or hitting a Jump clip carries the live state from the exact path you previewed into the next scene.

### Inline Auto-Preview

Press **Space** or click **Preview** beneath the stage to play the scene directly inside the editor:

- Plays typewriter text, eased character moves/scales, dialogue slides, in-stage shake, fade-in/fade-out timing, shaders, overlay images, `.ogv` videos, in-game popups, and BGM/SFX audio.
- Moves the playhead smoothly across the timeline and auto-scrolls the timeline horizontally to keep the playhead in view.
- Pauses on **Choice Menu** clips so you can click an option right inside the stage preview to jump to its target scene, and makes blocking **In-Game Popup** buttons clickable right on the stage.
- Follows **Jump to Scene** clips automatically.

### Safe FX Mode

The **Safe FX** toggle in the top bar defaults to **ON**. While enabled, potentially disruptive fourth-wall clips (`force_close_window`, `fake_error`, `notify`, `open_web`, `change_wallpaper`, `restore_wallpaper`, `window_fullscreen`) display `[SAFE]` preview badges in the top-left corner of the stage instead of executing OS actions while you scrub or preview.

---

## Play Mode & Player Controls

Click **Play Game** (starts from the Title Screen) or **Test Scene** (jumps straight into the currently selected scene) in the top-right bar to run your project in the full VN runtime (`res://ui/main.tscn`).

Play Mode opens in a separate 1280×720 OS window and redirects `WindowController` to that window, so `window_shake`, `window_slide`, `resize_window`, and `create_sub_window` act on the game window without disturbing Vin Studio. Click **Close Play** in the game toolbar or close the game window to return to editing.

### Player Runtime Controls

| Input | Action |
| --- | --- |
| `Space` / `Enter` / `Left Click` | Finish typing current line, or advance to next line |
| `A` | Toggle Auto-Read mode |
| `H` | Open Dialogue History (last 200 lines) |
| `Esc` | Open Settings overlay, or close the active overlay |

The top-right player toolbar also gives mouse access to **Auto**, **History**, **Save** (9 slots with live viewport thumbnails), **Load**, **Settings** (Music Volume, SFX Volume, Text Speed, Auto-Read Delay, Fullscreen), and **Menu**.

---

## Studio Keyboard Shortcuts

| Shortcut | Action |
| --- | --- |
| `Alt + 1` / `Alt + 2` | Switch center viewport between **Stage** and **Scene Flow** |
| `Space` | Toggle inline Auto-Preview playback |
| `Left` / `Right` | Step playhead backward / forward 1 second |
| `Home` | Jump playhead to `0.0s` |
| `Ctrl + S` | Save project |
| `Ctrl + Z` | Undo (up to 40 steps) |
| `Ctrl + Y` or `Ctrl + Shift + Z` | Redo |
| `Ctrl + D` | Duplicate selected clip (`+1s` later) |
| `Delete` / `Backspace` | Delete selected clip |
| `Esc` | Deselect clip and return Inspector to Overview |
| `Mouse Wheel` (over character on stage) | Scale character sprite |
