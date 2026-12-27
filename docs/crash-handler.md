# Crash Handler & In-Game Report Screen Guide

Vin includes a global **Crash Handler** (`core/crash_handler.gd`) and a **Ren'Py-style in-game error report screen** (`ui/crash_screen.gd`). Together they capture Godot engine/script/shader errors automatically, save full tracebacks to disk, let players recover cleanly inside the game window, and support optional user-initiated error reporting.

---

## How Automatic Error Capture Works

`CrashHandler` is registered as an autoload early in startup (right after `SettingsManager`) and attaches a native Godot 4 `Logger` via `OS.add_logger()`:

- Captures script errors, engine errors, shader compilation errors, `push_error()` / `push_warning()` calls, and full `ScriptBacktrace` call stacks.
- Also captures broken `call_script` timeline hooks (missing file or missing method) with the active scene name and beat index.
- Every error is automatically written to disk under `user://logs/`:
  - `user://logs/latest_error.txt` — always holds the most recent formatted crash report.
  - `user://logs/crash_<timestamp>_<id>.txt` — timestamped archive (automatically pruned to keep the latest 20 logs).
- Every formatted report includes:
  - Ren'Py-style header (`I'm sorry, but an uncaught error occurred.`)
  - Timestamp, severity, error summary, and source `file:line`
  - Full GDScript stack traceback
  - VN runtime snapshot (game title, Godot version, OS, active scene & beat, step index, background, BGM, visible characters, active shaders, active overlay images)
  - Optional player note and the last 10 session log entries

---

## In-Game Error Report Screen (`ui/crash_screen.gd`)

When a runtime or script error occurs during gameplay (and **Show In-Game Error Screen** is enabled in Settings), Vin overlays a Ren'Py-style report screen (`"An error has occurred."`) directly inside the game viewport so the game never fails silently:

| Action | Behavior |
| --- | --- |
| **Ignore** | Dismisses the error screen and attempts to continue playing. |
| **Ignore Similar** | Suppresses future popups for that exact error signature for the remainder of the session. |
| **Return to Title** | Cancels the active scene cleanly and returns to the Main Menu. |
| **Copy Traceback** | Copies the full formatted traceback (plus any optional note) to the clipboard. |
| **Open Logs Folder** | Saves the report and opens `user://logs/` in the OS file explorer. |
| **Send Error Report** *(optional)* | Shown when an Error Report URL is configured; submits the traceback + optional player note. |
| **Quit** | Closes the game (or closes the Play Mode window inside Vin Studio). |

Players can toggle **Show In-Game Error Screen** and **Allow Optional Error Reporting** at any time from **Settings** (`Esc`).

---

## Optional Error Reporting

Error reporting is strictly **opt-in** and only runs when the user explicitly clicks **Send Error Report** (nothing is transmitted automatically in the background).

### Configuring a Report URL

When exporting a standalone game from **File → Export Game (`.exe` + `.pck`)...**, enter an optional **Error Report URL** (saved in `game_manifest.json` as `report_url`). Three target formats are supported:

1. **GitHub Issues (`https://github.com/<owner>/<repo>/issues/new`)**: Copies the full traceback to the clipboard and opens the pre-filled GitHub New Issue page in the user's browser.
2. **Email (`mailto:bugs@example.com`)**: Copies the full traceback to the clipboard and opens the user's default email client with a pre-filled subject and body.
3. **HTTP(S) Webhook / API (`https://example.com/api/crash-report`)**: Sends a `POST` request (`Content-Type: application/json`) with the following JSON payload:
   ```json
   {
   	"timestamp": "2026-12-27T16:40:10",
   	"type": "SCRIPT ERROR",
   	"summary": "Method 'missing_fn()' not found in res://stories/custom_hooks.gd",
   	"location": "call_script -> res://stories/custom_hooks.gd.missing_fn()",
   	"traceback": "...",
   	"context": { "game_title": "...", "scene": "intro", "beat": 2, "step": 4 },
   	"user_note": "Clicked the second choice",
   	"full_report": "..."
   }
   ```

If no `report_url` is configured, clicking **Send Report** safely falls back to copying the report to the clipboard and saving `user://logs/latest_error.txt`.

---

## Reporting Handled Errors from GDScript

Inside any `VNScript` story or `call_script` hook:

```gdscript
# Trigger the Crash Handler & in-game error screen from a VNScript / TimelineRunner
report_error("Missing inventory item", "stories/custom_hooks.gd:42")

# Or call the CrashHandler autoload directly
CrashHandler.report_error("Unexpected state", "detail text", {"custom_key": "value"})
CrashHandler.report_warning("Fallback sprite used", "assets/characters/missing.png")
```
