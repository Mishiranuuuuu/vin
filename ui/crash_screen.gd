class_name CrashScreen
extends Control
## Ren'Py-style in-game error & crash report screen ("An error has occurred.").
## Displays the full formatted traceback, runtime context, optional player note,
## and recovery/reporting actions (Ignore, Ignore Similar, Return to Title, Copy,
## Open Logs, Optional Report, Quit).

signal ignored
signal return_to_menu_requested
signal quit_requested

var _entry: Dictionary = {}
var _subtitle_lbl: Label
var _traceback_edit: TextEdit
var _note_edit: LineEdit
var _report_row: HBoxContainer
var _send_btn: Button
var _status_lbl: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_ui()
	if CrashHandler != null:
		CrashHandler.report_upload_finished.connect(_on_report_upload_finished)


func _exit_tree() -> void:
	if CrashHandler != null and CrashHandler.report_upload_finished.is_connected(_on_report_upload_finished):
		CrashHandler.report_upload_finished.disconnect(_on_report_upload_finished)


func show_error(entry: Dictionary) -> void:
	_entry = entry
	var ctx: Dictionary = entry.get("context", {})
	var scene_name := String(ctx.get("scene", ""))
	var beat_idx := int(ctx.get("beat", 0))
	if not scene_name.is_empty():
		_subtitle_lbl.text = "While running game code in scene '%s' (beat %d):" % [scene_name, beat_idx]
	else:
		_subtitle_lbl.text = "While running game code:"

	_traceback_edit.text = CrashHandler.format_full_report(entry)
	_note_edit.text = ""
	_status_lbl.text = "Full log saved to user://logs/latest_error.txt"
	_status_lbl.add_theme_color_override("font_color", Color(0.68, 0.74, 0.85, 1.0))

	var rep_url := CrashHandler.get_effective_report_url()
	var can_report := not rep_url.is_empty() and SettingsManager.enable_error_reporting
	_report_row.visible = not rep_url.is_empty()
	if not rep_url.is_empty():
		if can_report:
			_send_btn.disabled = false
			_send_btn.text = "Send Error Report"
			_send_btn.tooltip_text = "Submit this traceback to: %s" % rep_url
		else:
			_send_btn.disabled = false
			_send_btn.text = "Send Report (Opt-In)"
			_send_btn.tooltip_text = "Click to opt in and submit this traceback to: %s" % rep_url

	visible = true


func hide_screen() -> void:
	visible = false


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.055, 0.062, 0.088, 0.96)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 48)
	margin.add_theme_constant_override("margin_right", 48)
	margin.add_theme_constant_override("margin_top", 32)
	margin.add_theme_constant_override("margin_bottom", 28)
	add_child(margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 12)
	margin.add_child(root)

	# 1. Ren'Py-style Header Banner
	var hdr_card := PanelContainer.new()
	var hsb := StyleBoxFlat.new()
	hsb.bg_color = Color(0.11, 0.075, 0.095, 1.0)
	hsb.border_width_left = 5
	hsb.border_width_top = 1
	hsb.border_width_right = 1
	hsb.border_width_bottom = 1
	hsb.border_color = Color(0.92, 0.30, 0.32, 1.0)
	hsb.set_corner_radius_all(6)
	hsb.content_margin_left = 18
	hsb.content_margin_right = 18
	hsb.content_margin_top = 12
	hsb.content_margin_bottom = 12
	hdr_card.add_theme_stylebox_override("panel", hsb)
	root.add_child(hdr_card)

	var hdr_vb := VBoxContainer.new()
	hdr_vb.add_theme_constant_override("separation", 4)
	hdr_card.add_child(hdr_vb)

	var title_lbl := Label.new()
	title_lbl.text = "An error has occurred."
	title_lbl.add_theme_font_size_override("font_size", 28)
	title_lbl.add_theme_color_override("font_color", Color(1.0, 0.56, 0.56, 1.0))
	hdr_vb.add_child(title_lbl)

	_subtitle_lbl = Label.new()
	_subtitle_lbl.text = "While running game code:"
	_subtitle_lbl.add_theme_font_size_override("font_size", 14)
	_subtitle_lbl.add_theme_color_override("font_color", Color(0.84, 0.86, 0.92, 0.9))
	hdr_vb.add_child(_subtitle_lbl)

	# 2. Scrollable Traceback Panel
	_traceback_edit = TextEdit.new()
	_traceback_edit.editable = false
	_traceback_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_traceback_edit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_traceback_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_traceback_edit.add_theme_font_size_override("font_size", 13)
	var tsb := StyleBoxFlat.new()
	tsb.bg_color = Color(0.035, 0.042, 0.062, 1.0)
	tsb.border_width_left = 1
	tsb.border_width_top = 1
	tsb.border_width_right = 1
	tsb.border_width_bottom = 1
	tsb.border_color = Color(0.22, 0.26, 0.36, 1.0)
	tsb.set_corner_radius_all(6)
	tsb.content_margin_left = 14
	tsb.content_margin_right = 14
	tsb.content_margin_top = 12
	tsb.content_margin_bottom = 12
	_traceback_edit.add_theme_stylebox_override("normal", tsb)
	_traceback_edit.add_theme_stylebox_override("read_only", tsb)
	_traceback_edit.add_theme_color_override("font_readonly_color", Color(0.90, 0.93, 0.98, 1.0))
	root.add_child(_traceback_edit)

	# 3. Optional Error Reporting Row (shown when report_url is configured)
	_report_row = HBoxContainer.new()
	_report_row.add_theme_constant_override("separation", 8)
	_report_row.visible = false
	root.add_child(_report_row)

	var note_lbl := Label.new()
	note_lbl.text = "Optional Note:"
	note_lbl.add_theme_font_size_override("font_size", 13)
	note_lbl.add_theme_color_override("font_color", Color(0.75, 0.80, 0.90, 1.0))
	_report_row.add_child(note_lbl)

	_note_edit = LineEdit.new()
	_note_edit.placeholder_text = "Describe what happened before the error (optional)..."
	_note_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_report_row.add_child(_note_edit)

	_send_btn = _make_btn("Send Error Report", Color(0.24, 0.48, 0.88, 1.0))
	_send_btn.pressed.connect(_on_send_report_pressed)
	_report_row.add_child(_send_btn)

	# 4. Status line
	_status_lbl = Label.new()
	_status_lbl.text = ""
	_status_lbl.add_theme_font_size_override("font_size", 12)
	_status_lbl.add_theme_color_override("font_color", Color(0.68, 0.74, 0.85, 1.0))
	root.add_child(_status_lbl)

	# 5. Ren'Py-style Action Bar
	var btn_bar := HFlowContainer.new()
	btn_bar.add_theme_constant_override("h_separation", 10)
	btn_bar.add_theme_constant_override("v_separation", 8)
	root.add_child(btn_bar)

	var ignore_btn := _make_btn("Ignore", Color(0.20, 0.62, 0.44, 1.0))
	ignore_btn.tooltip_text = "Dismiss this error screen and attempt to continue"
	ignore_btn.pressed.connect(func():
		hide_screen()
		ignored.emit()
	)
	btn_bar.add_child(ignore_btn)

	var ignore_all_btn := _make_btn("Ignore Similar", Color(0.24, 0.30, 0.42, 1.0))
	ignore_all_btn.tooltip_text = "Ignore this exact error for the rest of the session"
	ignore_all_btn.pressed.connect(func():
		CrashHandler.ignore_signature(String(_entry.get("sig_key", "")))
		hide_screen()
		ignored.emit()
	)
	btn_bar.add_child(ignore_all_btn)

	var menu_btn := _make_btn("Return to Title", Color(0.32, 0.46, 0.78, 1.0))
	menu_btn.tooltip_text = "Abort the current scene and return safely to the Main Menu"
	menu_btn.pressed.connect(func():
		hide_screen()
		return_to_menu_requested.emit()
	)
	btn_bar.add_child(menu_btn)

	var copy_btn := _make_btn("Copy Traceback", Color(0.24, 0.30, 0.42, 1.0))
	copy_btn.tooltip_text = "Copy full traceback and runtime context to clipboard"
	copy_btn.pressed.connect(func():
		var full := CrashHandler.format_full_report(_entry, _note_edit.text)
		DisplayServer.clipboard_set(full)
		_status_lbl.text = "Copied full traceback to clipboard!"
		_status_lbl.add_theme_color_override("font_color", Color(0.36, 0.86, 0.60, 1.0))
	)
	btn_bar.add_child(copy_btn)

	var open_log_btn := _make_btn("Open Logs Folder", Color(0.24, 0.30, 0.42, 1.0))
	open_log_btn.tooltip_text = "Save report and open user://logs/ in file explorer"
	open_log_btn.pressed.connect(func():
		var saved := CrashHandler.save_report_to_disk(_entry, _note_edit.text)
		CrashHandler.open_logs_folder()
		_status_lbl.text = "Saved & opened: %s" % saved
		_status_lbl.add_theme_color_override("font_color", Color(0.68, 0.80, 0.96, 1.0))
	)
	btn_bar.add_child(open_log_btn)

	var quit_btn := _make_btn("Quit", Color(0.68, 0.22, 0.26, 1.0))
	quit_btn.tooltip_text = "Close the game"
	quit_btn.pressed.connect(func():
		hide_screen()
		quit_requested.emit()
	)
	btn_bar.add_child(quit_btn)


func _make_btn(label_text: String, bg_col: Color) -> Button:
	var b := Button.new()
	b.text = label_text
	b.custom_minimum_size = Vector2(128, 38)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_col
	sb.set_corner_radius_all(5)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	var sb_h := sb.duplicate() as StyleBoxFlat
	sb_h.bg_color = bg_col.lightened(0.14)
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb_h)
	b.add_theme_stylebox_override("pressed", sb)
	b.add_theme_color_override("font_color", Color.WHITE)
	return b


func _on_send_report_pressed() -> void:
	if not SettingsManager.enable_error_reporting:
		SettingsManager.enable_error_reporting = true
		SettingsManager.save_settings()
	var res := CrashHandler.send_optional_report(_entry, _note_edit.text)
	_status_lbl.text = String(res.get("message", ""))
	if bool(res.get("ok", false)):
		_status_lbl.add_theme_color_override("font_color", Color(0.42, 0.82, 1.0, 1.0))
		if String(res.get("mode", "")) == "http":
			_send_btn.disabled = true
	else:
		_status_lbl.add_theme_color_override("font_color", Color(1.0, 0.65, 0.35, 1.0))


func _on_report_upload_finished(ok: bool, _status_code: int, message: String) -> void:
	if not visible:
		return
	_send_btn.disabled = false
	_status_lbl.text = message
	_status_lbl.add_theme_color_override("font_color", Color(0.36, 0.86, 0.60, 1.0) if ok else Color(1.0, 0.48, 0.48, 1.0))
