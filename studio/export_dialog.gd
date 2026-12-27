class_name ExportGameDialog
extends Window
## Clean Vin Studio modal dialog for packaging the current project into
## `<GameName>.exe` + `game.pck` via Pre-built Player Runtime + PCKPacker.

signal export_completed(result: Dictionary)

var _project_ref: Dictionary = {}
var _last_exe_path: String = ""
var _last_out_dir: String = ""

var _runtime_status_lbl: Label
var _rebuild_btn: Button
var _title_edit: LineEdit
var _subtitle_edit: LineEdit
var _report_url_edit: LineEdit
var _exe_edit: LineEdit
var _dir_edit: LineEdit
var _inc_assets_cb: CheckBox
var _inc_scripts_cb: CheckBox
var _result_lbl: Label
var _open_dir_btn: Button
var _launch_exe_btn: Button
var _export_btn: Button
var _dir_picker: FileDialog


func _ready() -> void:
	title = "Export Playable Game (Player Runtime + PCKPacker)"
	size = Vector2i(560, 490)
	unresizable = false
	transient = true
	exclusive = false
	visible = false
	close_requested.connect(func(): hide())
	_build_ui()


func open_for_project(project: Dictionary) -> void:
	_project_ref = project
	var t := String(project.get("title", "My Visual Novel")).strip_edges()
	if t.is_empty():
		t = "My Visual Novel"
	var exe_name := GameExporter.sanitize_exe_name(t)
	_title_edit.text = t
	_exe_edit.text = exe_name
	_dir_edit.text = ProjectSettings.globalize_path("res://builds").path_join(exe_name)
	_result_lbl.text = ""
	_open_dir_btn.visible = false
	_launch_exe_btn.visible = false
	_refresh_runtime_status()
	popup_centered(Vector2i(560, 490))


func _build_ui() -> void:
	var root := PanelContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_theme_stylebox_override("panel", StudioTheme.make_box(StudioTheme.COL_DARK_1, 0, Color(0, 0, 0, 0), 0, Vector4(16, 14, 16, 14)))
	add_child(root)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	root.add_child(vbox)

	# 1. Pre-built Player Runtime Status Card
	var rt_card := PanelContainer.new()
	rt_card.add_theme_stylebox_override("panel", StudioTheme.make_box(StudioTheme.COL_DARK_2, 6, StudioTheme.COL_BORDER, 1, Vector4(12, 10, 12, 10)))
	vbox.add_child(rt_card)

	var rt_row := HBoxContainer.new()
	rt_row.add_theme_constant_override("separation", 10)
	rt_card.add_child(rt_row)

	var rt_col := VBoxContainer.new()
	rt_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rt_col.add_theme_constant_override("separation", 2)
	rt_row.add_child(rt_col)

	var rt_hdr := Label.new()
	rt_hdr.text = "PRE-BUILT PLAYER RUNTIME"
	rt_hdr.add_theme_font_size_override("font_size", 10)
	rt_hdr.add_theme_color_override("font_color", StudioTheme.COL_TEXT_DIM)
	rt_col.add_child(rt_hdr)

	_runtime_status_lbl = Label.new()
	_runtime_status_lbl.add_theme_font_size_override("font_size", 12)
	rt_col.add_child(_runtime_status_lbl)

	_rebuild_btn = Button.new()
	_rebuild_btn.text = "Build Runtime"
	_rebuild_btn.tooltip_text = "Compile runtime/VinPlayer.exe using Godot Export Templates"
	_rebuild_btn.pressed.connect(_on_rebuild_runtime)
	rt_row.add_child(_rebuild_btn)

	# 2. Form Fields
	var form := GridContainer.new()
	form.columns = 2
	form.add_theme_constant_override("h_separation", 12)
	form.add_theme_constant_override("v_separation", 8)
	vbox.add_child(form)

	_title_edit = _add_form_line(form, "Game Title", "Title shown on the Title Screen and window bar")
	_subtitle_edit = _add_form_line(form, "Subtitle (Optional)", "Optional subtitle on the Title Screen")
	_report_url_edit = _add_form_line(form, "Error Report URL (Opt.)", "GitHub issues/new URL, mailto:, or HTTP webhook")
	_exe_edit = _add_form_line(form, "Executable Name", "Filename without .exe (e.g. MyVisualNovel)")

	var dir_lbl := Label.new()
	dir_lbl.text = "Output Folder"
	dir_lbl.add_theme_font_size_override("font_size", 12)
	form.add_child(dir_lbl)

	var dir_row := HBoxContainer.new()
	dir_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dir_row.add_theme_constant_override("separation", 6)
	form.add_child(dir_row)

	_dir_edit = LineEdit.new()
	_dir_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dir_row.add_child(_dir_edit)

	var browse_btn := Button.new()
	browse_btn.text = "Browse..."
	browse_btn.pressed.connect(func():
		_dir_picker.current_dir = _dir_edit.text.get_base_dir()
		_dir_picker.popup_centered(Vector2i(680, 440))
	)
	dir_row.add_child(browse_btn)

	# 3. Package Options
	var opt_card := PanelContainer.new()
	opt_card.add_theme_stylebox_override("panel", StudioTheme.make_box(StudioTheme.COL_DARK_2, 6, StudioTheme.COL_BORDER, 1, Vector4(12, 8, 12, 8)))
	vbox.add_child(opt_card)

	var opt_vb := VBoxContainer.new()
	opt_vb.add_theme_constant_override("separation", 4)
	opt_card.add_child(opt_vb)

	_inc_assets_cb = CheckBox.new()
	_inc_assets_cb.text = "Pack project assets into game.pck (backgrounds, characters, audio, images, videos, shaders)"
	_inc_assets_cb.button_pressed = true
	opt_vb.add_child(_inc_assets_cb)

	_inc_scripts_cb = CheckBox.new()
	_inc_scripts_cb.text = "Pack custom GDScript hooks (stories/*.gd)"
	_inc_scripts_cb.button_pressed = true
	opt_vb.add_child(_inc_scripts_cb)

	# 4. Result feedback area
	_result_lbl = Label.new()
	_result_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_result_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_result_lbl.add_theme_font_size_override("font_size", 12)
	_result_lbl.add_theme_color_override("font_color", StudioTheme.COL_TEXT_MUTED)
	vbox.add_child(_result_lbl)

	# 5. Action Buttons
	var act_row := HBoxContainer.new()
	act_row.add_theme_constant_override("separation", 8)
	vbox.add_child(act_row)

	_open_dir_btn = Button.new()
	_open_dir_btn.text = "Open Folder"
	_open_dir_btn.visible = false
	_open_dir_btn.pressed.connect(func(): OS.shell_open(_last_out_dir))
	act_row.add_child(_open_dir_btn)

	_launch_exe_btn = Button.new()
	_launch_exe_btn.text = "Launch .exe"
	_launch_exe_btn.visible = false
	_launch_exe_btn.pressed.connect(func():
		if FileAccess.file_exists(_last_exe_path):
			OS.create_process(_last_exe_path, [])
	)
	act_row.add_child(_launch_exe_btn)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	act_row.add_child(sp)

	var cancel_btn := Button.new()
	cancel_btn.text = "Close"
	cancel_btn.pressed.connect(func(): hide())
	act_row.add_child(cancel_btn)

	_export_btn = Button.new()
	_export_btn.text = "Export Game (.exe + game.pck)"
	_export_btn.theme_type_variation = &"SuccessButton"
	_export_btn.pressed.connect(_on_export_pressed)
	act_row.add_child(_export_btn)

	_dir_picker = FileDialog.new()
	_dir_picker.access = FileDialog.ACCESS_FILESYSTEM
	_dir_picker.file_mode = FileDialog.FILE_MODE_OPEN_DIR
	_dir_picker.dir_selected.connect(func(d: String): _dir_edit.text = d)
	add_child(_dir_picker)


func _add_form_line(grid: GridContainer, label_text: String, placeholder: String) -> LineEdit:
	var lbl := Label.new()
	lbl.text = label_text
	lbl.add_theme_font_size_override("font_size", 12)
	grid.add_child(lbl)

	var le := LineEdit.new()
	le.placeholder_text = placeholder
	le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(le)
	return le


func _refresh_runtime_status() -> void:
	var rt_path := GameExporter.find_player_runtime_path()
	if not rt_path.is_empty():
		_runtime_status_lbl.text = "Ready: %s" % rt_path.get_file()
		_runtime_status_lbl.add_theme_color_override("font_color", Color(0.35, 0.88, 0.56))
		_rebuild_btn.text = "Rebuild Runtime"
		_export_btn.disabled = false
	else:
		_runtime_status_lbl.text = "Not built yet (runtime/VinPlayer.exe missing)"
		_runtime_status_lbl.add_theme_color_override("font_color", Color(1.0, 0.72, 0.32))
		_rebuild_btn.text = "Build Runtime"
		_export_btn.disabled = true
	_rebuild_btn.visible = OS.has_feature("editor")


func _on_rebuild_runtime() -> void:
	_result_lbl.text = "Compiling runtime/VinPlayer.exe with Godot Export Templates... please wait."
	_result_lbl.add_theme_color_override("font_color", StudioTheme.COL_ACCENT)
	await get_tree().process_frame
	var res := GameExporter.build_player_runtime()
	_refresh_runtime_status()
	if bool(res.get("ok", false)):
		_result_lbl.text = "Built Player Runtime: %s" % String(res.get("runtime_path", ""))
		_result_lbl.add_theme_color_override("font_color", Color(0.35, 0.88, 0.56))
	else:
		_result_lbl.text = "Build failed: %s" % String(res.get("error", "Unknown error"))
		_result_lbl.add_theme_color_override("font_color", Color(1.0, 0.48, 0.48))


func _on_export_pressed() -> void:
	var res := GameExporter.export_game(_project_ref, {
		"title": _title_edit.text,
		"subtitle": _subtitle_edit.text,
		"report_url": _report_url_edit.text,
		"exe_name": _exe_edit.text,
		"output_dir": _dir_edit.text,
		"include_assets": _inc_assets_cb.button_pressed,
		"include_scripts": _inc_scripts_cb.button_pressed,
	})
	if bool(res.get("ok", false)):
		_last_exe_path = String(res.get("exe_path", ""))
		_last_out_dir = String(res.get("output_dir", ""))
		var mb := float(res.get("pck_bytes", 0)) / (1024.0 * 1024.0)
		_result_lbl.text = "Export complete! Packed %d files into game.pck (%.2f MB).\nOutput: %s" % [
			int(res.get("file_count", 0)),
			mb,
			_last_exe_path,
		]
		_result_lbl.add_theme_color_override("font_color", Color(0.35, 0.88, 0.56))
		_open_dir_btn.visible = true
		_launch_exe_btn.visible = true
		export_completed.emit(res)
	else:
		_result_lbl.text = "Export failed: %s" % String(res.get("error", "Unknown error"))
		_result_lbl.add_theme_color_override("font_color", Color(1.0, 0.48, 0.48))
