extends Node
## Global Crash Handler, Engine Error Logger, and Optional Error Reporter.
## Hooks Godot 4's native OS.add_logger() to capture script/engine/shader errors
## with GDScript backtraces, writes Ren'Py-style traceback logs to user://logs/,
## drives the Ren'Py-style in-game Crash Screen, and supports opt-in error
## reporting (browser issue link or HTTP POST webhook).

signal entry_logged(entry: Dictionary)
signal entries_cleared
signal crash_screen_requested(entry: Dictionary)
signal report_upload_finished(ok: bool, status_code: int, message: String)

const LOG_DIR := "user://logs"
const LATEST_LOG_PATH := "user://logs/latest_error.txt"
const MAX_ENTRIES := 300
const MAX_SAVED_LOGS := 20

class _VinLogger extends Logger:
	var owner_ref: WeakRef

	func _init(owner_node: Node) -> void:
		owner_ref = weakref(owner_node)

	func _log_error(
		function: String,
		file: String,
		line: int,
		code: String,
		rationale: String,
		_editor_notify: bool,
		error_type: int,
		script_backtraces: Array[ScriptBacktrace]
	) -> void:
		var owner = owner_ref.get_ref()
		if owner == null:
			return
		var severity := "warning" if error_type == Logger.ERROR_TYPE_WARNING else "error"
		var type_label := "ERROR"
		match error_type:
			Logger.ERROR_TYPE_WARNING: type_label = "WARNING"
			Logger.ERROR_TYPE_SCRIPT: type_label = "SCRIPT ERROR"
			Logger.ERROR_TYPE_SHADER: type_label = "SHADER ERROR"

		var bt_lines: Array[String] = []
		for bt in script_backtraces:
			if bt != null and not bt.is_empty():
				bt_lines.append(bt.format(2, 0))
		var msg := rationale if not rationale.is_empty() else code
		if not rationale.is_empty() and not code.is_empty() and rationale != code:
			msg = "%s (%s)" % [rationale, code]
		var loc := "%s:%d in %s()" % [file, line, function] if not file.is_empty() else function

		owner.call_deferred("_ingest_logger_event", severity, type_label, msg, loc, "\n".join(bt_lines))

	func _log_message(message: String, error: bool) -> void:
		if not error:
			return
		var owner = owner_ref.get_ref()
		if owner == null:
			return
		var clean := message.strip_edges()
		if clean.is_empty():
			return
		owner.call_deferred("_ingest_logger_event", "error", "STDERR", clean, "", "")


var _logger: _VinLogger = null
var _entries: Array[Dictionary] = []
var _ignored_keys: Dictionary = {} # dedup key -> true
var _ingesting: bool = false
var _error_count: int = 0
var _warning_count: int = 0
var _next_id: int = 1
var _http_request: HTTPRequest = null

## Optional reporting endpoint (GitHub issues URL, mailto:, or HTTP POST webhook URL).
## Loaded automatically from game_manifest.json if provided at export time.
var report_url: String = ""

## Automatically suppressed in headless test runs unless explicitly disabled by a test.
var suppress_in_game_screen: bool = false


func _enter_tree() -> void:
	suppress_in_game_screen = DisplayServer.get_name() == "headless"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(LOG_DIR))
	_logger = _VinLogger.new(self)
	OS.add_logger(_logger)


func _ready() -> void:
	# Pick up optional report_url from packaged game_manifest.json if present
	var bs := get_node_or_null("/root/GameBootstrap")
	if bs != null and bs.manifest is Dictionary:
		var m_url := String(bs.manifest.get("report_url", "")).strip_edges()
		if not m_url.is_empty():
			report_url = m_url


func _exit_tree() -> void:
	if _logger != null:
		OS.remove_logger(_logger)
		_logger = null


func get_entries() -> Array[Dictionary]:
	return _entries


func get_error_count() -> int:
	return _error_count


func get_warning_count() -> int:
	return _warning_count


func clear_entries() -> void:
	_entries.clear()
	_ignored_keys.clear()
	_error_count = 0
	_warning_count = 0
	entries_cleared.emit()


func ignore_signature(sig_key: String) -> void:
	if not sig_key.is_empty():
		_ignored_keys[sig_key] = true


func get_effective_report_url() -> String:
	var u := report_url.strip_edges()
	if not u.is_empty():
		return u
	var bs := get_node_or_null("/root/GameBootstrap")
	if bs != null and bs.manifest is Dictionary:
		u = String(bs.manifest.get("report_url", "")).strip_edges()
	return u


## Explicitly reports a handled runtime/story error and (when allowed) opens the in-game Crash Screen.
func report_error(summary: String, detail: String = "", context: Dictionary = {}, show_screen: bool = true) -> Dictionary:
	return _record_entry("error", "SCRIPT ERROR", summary, detail, _capture_current_backtrace(), context, show_screen)


## Explicitly logs a warning to the Error Log Window without interrupting gameplay.
func report_warning(summary: String, detail: String = "", context: Dictionary = {}) -> Dictionary:
	return _record_entry("warning", "WARNING", summary, detail, "", context, false)


func _ingest_logger_event(severity: String, type_label: String, message: String, location: String, backtrace: String) -> void:
	if _ingesting:
		return
	_ingesting = true
	# Avoid re-logging our own CrashHandler internal diagnostics
	if location.contains("crash_handler.gd"):
		_ingesting = false
		return
	var show_screen := (severity == "error")
	_record_entry(severity, type_label, message, location, backtrace, {}, show_screen)
	_ingesting = false


func _record_entry(
	severity: String,
	type_label: String,
	summary: String,
	location: String,
	backtrace: String,
	extra_ctx: Dictionary,
	trigger_screen: bool
) -> Dictionary:
	var ctx := _collect_vn_context()
	for k in extra_ctx.keys():
		ctx[k] = extra_ctx[k]

	var sig_key := "%s|%s|%s" % [type_label, summary, location]
	var entry := {
		"id": _next_id,
		"timestamp": Time.get_datetime_string_from_system(false, true),
		"severity": severity,
		"type_label": type_label,
		"summary": summary,
		"location": location,
		"backtrace": backtrace,
		"context": ctx,
		"sig_key": sig_key,
	}
	_next_id += 1
	_entries.append(entry)
	if _entries.size() > MAX_ENTRIES:
		_entries.pop_front()

	if severity == "error":
		_error_count += 1
		save_report_to_disk(entry)
	else:
		_warning_count += 1

	entry_logged.emit(entry)

	var allow_screen := trigger_screen and not suppress_in_game_screen and not _ignored_keys.has(sig_key)
	var sm := get_node_or_null("/root/SettingsManager")
	if sm != null and sm.get("show_in_game_crash_screen") == false:
		allow_screen = false
	if allow_screen:
		crash_screen_requested.emit(entry)

	return entry


func _collect_vn_context() -> Dictionary:
	var ctx := {
		"os": OS.get_name(),
		"godot_version": Engine.get_version_info().get("string", "4.x"),
	}
	var bs := get_node_or_null("/root/GameBootstrap")
	if bs != null:
		ctx["packaged_game"] = bool(bs.get("is_packaged_game"))
		if bs.has_method("get_game_title"):
			ctx["game_title"] = String(bs.call("get_game_title", "Vin Studio"))
	var vn := get_node_or_null("/root/VNEngine")
	if vn != null:
		ctx["in_main_menu"] = bool(vn.get("is_main_menu"))
		ctx["scene"] = String(vn.get("current_sequence_name"))
		ctx["beat"] = int(vn.get("current_beat_index"))
		ctx["step"] = int(vn.get("_current_step"))
		ctx["background"] = String(vn.get("current_background"))
		ctx["speaker"] = String(vn.get("current_speaker"))
		ctx["characters"] = (vn.get("visible_characters") as Dictionary).keys()
		ctx["shaders"] = (vn.get("active_shaders") as Dictionary).keys()
		ctx["images"] = (vn.get("visible_images") as Dictionary).keys()
	var am := get_node_or_null("/root/AudioManager")
	if am != null and am.has_method("get_current_music"):
		ctx["bgm"] = String(am.call("get_current_music"))
	return ctx


func _capture_current_backtrace() -> String:
	var stack := get_stack()
	if stack.is_empty():
		return ""
	var lines: Array[String] = []
	for i in range(stack.size()):
		var frame: Dictionary = stack[i]
		var src := String(frame.get("source", ""))
		if src.ends_with("crash_handler.gd"):
			continue
		lines.append("  [%d] %s (%s:%d)" % [lines.size(), String(frame.get("function", "")), src, int(frame.get("line", 0))])
	return "\n".join(lines)


## Formats a Ren'Py-style plain-text traceback report for clipboard, disk, or optional reporting.
func format_full_report(entry: Dictionary = {}, user_note: String = "") -> String:
	var target := entry
	if target.is_empty() and not _entries.is_empty():
		target = _entries[_entries.size() - 1]

	var lines: Array[String] = []
	lines.append("I'm sorry, but an uncaught error occurred.")
	lines.append("")
	if not target.is_empty():
		lines.append("[%s] %s: %s" % [
			String(target.get("timestamp", "")),
			String(target.get("type_label", "ERROR")),
			String(target.get("summary", "")),
		])
		var loc := String(target.get("location", ""))
		if not loc.is_empty():
			lines.append("  at: %s" % loc)
		var bt := String(target.get("backtrace", "")).strip_edges()
		if not bt.is_empty():
			lines.append("")
			lines.append("-- Full Traceback ----------------------------------------------------------")
			lines.append(bt)
	else:
		lines.append("(No errors recorded in this session.)")

	var ctx: Dictionary = target.get("context", _collect_vn_context())
	lines.append("")
	lines.append("-- Runtime Context ---------------------------------------------------------")
	lines.append("Game:       %s" % String(ctx.get("game_title", "Vin Studio")))
	lines.append("Engine:     Godot %s (%s)" % [String(ctx.get("godot_version", "")), String(ctx.get("os", OS.get_name()))])
	if not String(ctx.get("scene", "")).is_empty():
		lines.append("Scene/Beat: %s @ beat %d (step %d)" % [String(ctx.get("scene", "")), int(ctx.get("beat", 0)), int(ctx.get("step", 0))])
	lines.append("Background: %s" % (String(ctx.get("background", "")) if not String(ctx.get("background", "")).is_empty() else "(none)"))
	lines.append("BGM:        %s" % (String(ctx.get("bgm", "")) if not String(ctx.get("bgm", "")).is_empty() else "(none)"))
	lines.append("Characters: %s" % str(ctx.get("characters", [])))
	lines.append("Shaders:    %s" % str(ctx.get("shaders", [])))
	lines.append("Images:     %s" % str(ctx.get("images", [])))

	if not user_note.strip_edges().is_empty():
		lines.append("")
		lines.append("-- Player Note -------------------------------------------------------------")
		lines.append(user_note.strip_edges())

	# Append tail of recent session log entries for extra debugging context
	var tail_start := maxi(0, _entries.size() - 10)
	if _entries.size() > 1:
		lines.append("")
		lines.append("-- Recent Session Log (%d total) -------------------------------------------" % _entries.size())
		for i in range(tail_start, _entries.size()):
			var e: Dictionary = _entries[i]
			lines.append("[%s] [%s] %s" % [String(e.get("timestamp", "")), String(e.get("type_label", "")), String(e.get("summary", ""))])

	return "\n".join(lines)


## Writes `latest_error.txt` and a timestamped crash log file under `user://logs/`.
func save_report_to_disk(entry: Dictionary = {}, user_note: String = "") -> String:
	var abs_dir := ProjectSettings.globalize_path(LOG_DIR)
	DirAccess.make_dir_recursive_absolute(abs_dir)
	var text := format_full_report(entry, user_note)

	var f_latest := FileAccess.open(LATEST_LOG_PATH, FileAccess.WRITE)
	if f_latest != null:
		f_latest.store_string(text)
		f_latest.close()

	var stamp := Time.get_datetime_string_from_system(false, false).replace(":", "-").replace("T", "_")
	var stamped_path := "%s/crash_%s_%d.txt" % [LOG_DIR, stamp, _next_id]
	var f_stamp := FileAccess.open(stamped_path, FileAccess.WRITE)
	if f_stamp != null:
		f_stamp.store_string(text)
		f_stamp.close()
	_prune_old_logs()
	return ProjectSettings.globalize_path(LATEST_LOG_PATH)


func _prune_old_logs() -> void:
	var da := DirAccess.open(LOG_DIR)
	if da == null:
		return
	var files: Array[String] = []
	da.list_dir_begin()
	var fn := da.get_next()
	while not fn.is_empty():
		if not da.current_is_dir() and fn.begins_with("crash_") and fn.ends_with(".txt"):
			files.append(fn)
		fn = da.get_next()
	da.list_dir_end()
	files.sort()
	while files.size() > MAX_SAVED_LOGS:
		var oldest: String = files.pop_front()
		DirAccess.remove_absolute(ProjectSettings.globalize_path(LOG_DIR + "/" + oldest))


func open_logs_folder() -> void:
	var abs_dir := ProjectSettings.globalize_path(LOG_DIR)
	DirAccess.make_dir_recursive_absolute(abs_dir)
	OS.shell_open(abs_dir)


## Optional user-initiated error reporting:
## - If `target_url` is a GitHub Issues or mailto: URL, copies report & opens browser/mail client.
## - If `target_url` is an HTTP(S) webhook/API endpoint, POSTs JSON via HTTPRequest.
func send_optional_report(entry: Dictionary = {}, user_note: String = "", override_url: String = "") -> Dictionary:
	var url := override_url.strip_edges() if not override_url.strip_edges().is_empty() else get_effective_report_url()
	var report_text := format_full_report(entry, user_note)
	save_report_to_disk(entry, user_note)

	if url.is_empty():
		DisplayServer.clipboard_set(report_text)
		return {"ok": false, "mode": "clipboard", "message": "No report URL configured. Report copied to clipboard and saved to user://logs/latest_error.txt."}

	var lower := url.to_lower()
	if lower.begins_with("mailto:"):
		DisplayServer.clipboard_set(report_text)
		var subj := ("Bug Report: " + String(entry.get("summary", "Crash"))).uri_encode()
		var sep := "&" if url.contains("?") else "?"
		OS.shell_open("%s%ssubject=%s&body=%s" % [url, sep, subj, report_text.substr(0, 1500).uri_encode()])
		return {"ok": true, "mode": "mailto", "message": "Opened email client (full traceback also copied to clipboard)."}

	if lower.contains("github.com/") and lower.contains("/issues/new"):
		DisplayServer.clipboard_set(report_text)
		var title := ("[Crash] " + String(entry.get("summary", "Runtime Error"))).substr(0, 90).uri_encode()
		var body := ("```\n" + report_text.substr(0, 1800) + "\n```").uri_encode()
		var sep := "&" if url.contains("?") else "?"
		OS.shell_open("%s%stitle=%s&body=%s" % [url, sep, title, body])
		return {"ok": true, "mode": "github", "message": "Opened GitHub Issue form (full traceback also copied to clipboard)."}

	if not (lower.begins_with("https://") or lower.begins_with("http://")):
		return {"ok": false, "mode": "invalid", "message": "Report URL must start with https://, http://, or mailto:."}

	# HTTP POST JSON payload
	if _http_request == null or not is_instance_valid(_http_request):
		_http_request = HTTPRequest.new()
		_http_request.timeout = 10.0
		_http_request.request_completed.connect(_on_report_http_completed)
		add_child(_http_request)

	var payload := {
		"timestamp": String(entry.get("timestamp", Time.get_datetime_string_from_system(false, true))),
		"type": String(entry.get("type_label", "ERROR")),
		"summary": String(entry.get("summary", "")),
		"location": String(entry.get("location", "")),
		"traceback": String(entry.get("backtrace", "")),
		"context": entry.get("context", _collect_vn_context()),
		"user_note": user_note.strip_edges(),
		"full_report": report_text,
	}
	var err := _http_request.request(url, ["Content-Type: application/json"], HTTPClient.METHOD_POST, JSON.stringify(payload))
	if err != OK:
		return {"ok": false, "mode": "http", "message": "Failed to send HTTP request (err %d). Report saved locally." % err}
	return {"ok": true, "mode": "http", "message": "Sending error report..."}


func _on_report_http_completed(result: int, response_code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	if result == HTTPRequest.RESULT_SUCCESS and response_code >= 200 and response_code < 300:
		report_upload_finished.emit(true, response_code, "Error report sent (HTTP %d). Thank you!" % response_code)
	else:
		report_upload_finished.emit(false, response_code, "Report upload failed (result=%d, HTTP %d). Log saved in user://logs/." % [result, response_code])
