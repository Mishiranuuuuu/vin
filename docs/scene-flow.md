# Scene Flow Guide

The **Scene Flow** tab sits next to **Stage** in Vin Studio's center viewport (`studio/scene_flow_view.gd`, backed by `core/scene_graph.gd`). It renders your entire visual novel as an interactive directed node graph so you can inspect branching routes, wire scenes together, and spot broken or unreachable branches at a glance.

---

## Opening & Navigating the Graph

Switch to the **Scene Flow** tab at the top of the center panel (or press `Alt+2`; press `Alt+1` to return to **Stage**). The toolbar gives quick access to **New Scene**, **Auto Layout**, **Fit View**, **Zoom (`-` / `%` / `+`)**, and a live summary of total scenes, endings, and warnings.

### Canvas Controls

| Action | Input |
| --- | --- |
| Select a scene (loads it in the bottom timeline) | **Left-click** a scene card |
| Open a scene in the Stage Preview | **Double-click** a scene card |
| Reposition a scene card (8px grid snap) | **Left-drag** a scene card |
| Connect two scenes | **Left-drag** from a card's right `+` output port onto another card |
| Inspect a Jump or Choice clip | **Left-click** an edge's label pill |
| Create a missing target scene | **Left-click** a red dashed `Missing: <name>` ghost card |
| Pan the canvas | **Left-drag** empty canvas or **Middle-drag** anywhere |
| Zoom in / out around cursor | **Mouse Wheel** (`35%` – `185%`) |
| Scene actions menu | **Right-click** a scene card (*Open in Stage*, *Test This Scene*, *Set as Start Scene*, *Rename Scene*, *Duplicate Scene*, *Delete Scene*) |
| Canvas actions menu | **Right-click** empty canvas (*Create New Scene*, *Auto Layout*, *Fit View*) |

---

## Reading Scene Cards & Edges

### Scene Card Anatomy

Each scene card displays:

- **Top accent strip & status badge**:
  - `START` (green): The project's `start_sequence`.
  - `UNREACHABLE` (amber): Cannot be reached from `start_sequence` via any valid `jump` or `choice` edge. Unreachable scenes are also grouped inside an **UNREACHABLE FROM START** band at the bottom of auto-layout.
  - `END` (blue): Reachable scene with no valid outgoing `jump`/`choice` edges and no `call_script` hooks.
  - `SCRIPT` (cyan): Contains one or more `call_script` hooks (which may branch dynamically at runtime).
  - Red top accent strip: The scene contains at least one broken link to a nonexistent target scene.
- **Stats line**: Dialogue/narration line count, choice count (if any), and scene duration in seconds.
- **Footer**: First background asset name (if set) plus incoming (`← N`) and outgoing (`N out →`) edge counts.

### Connection Edges

Edges are extracted automatically from `jump` and `choice` clips in beat order:

- **Choice edges** (blue): Solid Bezier curves labeled with the choice option text.
- **Jump edges** (teal): Solid Bezier curves labeled `Jump`.
- **Loop / back-edges** (dashed): Jumps or choices targeting the same scene (arcing above the card) or an earlier depth column (routing cleanly underneath cards to avoid clutter).
- **Broken links** (red dashed): Point to a red dashed `Missing: <scene_name>` ghost card. Clicking the ghost card immediately creates that empty scene and clears the warning.

Multiple edges between the same pair of scenes spread vertically so every label pill stays clickable. Clicking any edge pill selects the originating scene, moves the playhead to that clip's beat, and opens the `jump` or `choice` clip in the Inspector.

---

## Connecting Scenes Visually

To wire one scene to another without manually typing scene names:

1. Drag from the **`+` output port** on the right edge of the source scene card.
2. Drop onto the target scene card.
3. Choose how to connect them from the popup menu:
   - **Jump `'from'` → `'to'`**: Appends a `jump` clip after the source scene's last populated beat.
   - **Add Choice in `'from'` → `'to'`**: Appends a new option (`"Go to <target>"`) to the last existing `choice` clip in the source scene, or creates a new `choice` clip at the end of the scene if none exists yet.

The newly created or updated clip is immediately selected in the Inspector so you can customize its choice text or timing.

---

## Layout Persistence & Safe Scene Renaming

- **Custom Positions (`graph_layout`)**: Dragging any scene card records its coordinates in the `.vntl.json` project's optional `graph_layout` dictionary (`{ "<scene_name>": [x, y] }`). Changes participate in Studio's 40-step Undo/Redo history.
- **Auto Layout**: Clicking **Auto Layout** clears `graph_layout` and runs `SceneGraph.compute_auto_layout()`, placing reachable scenes left-to-right by BFS depth from `start_sequence`, sorting rows by parent barycenter to reduce edge crossings, placing missing ghost nodes to the right of their callers, and grouping unreachable scenes in a bottom band.
- **Reference-Safe Renaming**: Renaming a scene (via the top bar or Scene Flow context menu) calls `SceneGraph.rename_scene_references()`, automatically updating `start_sequence`, every `jump` target, every `choice` option target, and the scene's `graph_layout` entry across the entire project.

---

## Programmatic Analysis (`SceneGraph`)

`SceneGraph.analyze(project: Dictionary)` (`core/scene_graph.gd`) is a pure `RefCounted` helper you can also call from tools or headless tests (see `tests/run_tests.gd`). It returns:

- `start_sequence`: Resolved starting scene name.
- `nodes`: Per-scene metadata (`is_start`, `clip_count`, `dialogue_count`, `choice_count`, `duration_sec`, `background`, `has_script_hooks`, `script_hooks`, `outgoing`, `incoming`, `reachable`, `depth`, `is_ending`, `has_broken_link`).
- `edges`: Directed edge dictionaries (`from`, `to`, `kind`, `label`, `clip_id`, `beat`, `option_index`, `broken`, `is_back_edge`, `parallel_index`, `parallel_count`).
- `missing_targets` / `missing_incoming`: Missing scene names and the edges referencing them.
- Summary counts: `total_scenes`, `reachable_count`, `unreachable_count`, `ending_count`, `broken_link_count`.
