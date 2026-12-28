extends Control
## Vin Studio — Friendly, video-editor-style (NLE) Visual Novel authoring studio.
## Coordinates searchable Asset/Cue Bin, Live 16:9 Stage Preview with Transport,
## Multi-Track Beat Timeline, Guided Context Inspector, Undo/Redo, and 1-click Play Mode.

const DEFAULT_PROJECT_PATH := "res://timelines/sakura_demo.vntl.json"
const GAME_SCENE := preload("res://ui/main.tscn")

var project: Dictionary = {}
var project_path: String = DEFAULT_PROJECT_PATH
var current_seq_name: String = "intro"
var current_beat: int = 0
var selected_clip_id: String = ""
var safe_meta_preview: bool = true
var dirty: bool = false

var _history := ProjectHistory.new(40)
var _play_window: Window = null
var _auto_preview_playing: bool = false
var _auto_preview_timer: float = 0.0
var _preview_carry_state: Dictionary = {}
var _asset_catalog: Dictionary = {"backgrounds": [], "characters": [], "images": [], "audio": [], "videos": [], "shaders": [], "sequences": []}
var _bin_sections: Array[Dictionary] = [] # [{header: Label, container: Control, items: Array[Control]}]

var _title_label: Label
var _save_btn: Button
var _undo_btn: Button
var _redo_btn: Button
var _seq_dropdown: OptionButton
var _status_label: Label
var _safe_meta_check: CheckButton
var _insp_overview_btn: Button
var _bin_search: LineEdit
var _bin_tabs: TabContainer
var _timeline: TimelineView
var _tl_scroll: ScrollContainer
var _zoom_slider: HSlider
var _center_tabs: TabContainer
var _stage: StagePreview
var _scene_flow: SceneFlowView
var _inspector: ClipInspector
var _play_btn: Button

var _file_dialog: FileDialog
var _new_seq_dialog: AcceptDialog
var _new_seq_input: LineEdit
var _rename_seq_dialog: AcceptDialog
var _rename_seq_input: LineEdit
var _del_seq_dialog: ConfirmationDialog
var _new_track_dialog: AcceptDialog
var _new_track_input: LineEdit
var _help_dialog: AcceptDialog
var _export_dialog: ExportGameDialog
var _asset_import_dialog: FileDialog
var _asset_import_category: String = "backgrounds"
var _drop_import_dialog: AcceptDialog
var _pending_dropped_images: PackedStringArray = PackedStringArray()
var _file_dialog_mode: String = "" # "open" or "save"


func _ready() -> void:
	WindowController.set_target_window(null)
	WindowController.close_all_sub_windows()
	AudioManager.stop_music()
	WindowController.set_title("Vin Studio — Visual Novel Editor", true)
	VNEngine.game_window_close_requested.connect(_close_play_window)
	if get_window() != null and not get_window().files_dropped.is_connected(_on_os_files_dropped):
		get_window().files_dropped.connect(_on_os_files_dropped)

	theme = StudioTheme.build_theme()
	_build_studio_ui()
	_scan_assets()

	# Restore project if returning from Play Mode, otherwise load Sakura demo timeline
	if not VNEngine.studio_project_data.is_empty():
		project = VNEngine.studio_project_data.duplicate(true)
		project_path = VNEngine.studio_project_path
		_load_project_into_ui(VNEngine.studio_start_sequence)
	else:
		var loaded := TimelineData.load_from_file(DEFAULT_PROJECT_PATH)
		if loaded.is_empty():
			project = TimelineData.create_empty_project("My Visual Novel")
			project_path = "user://my_story.vntl.json"
		else:
			project = loaded
			project_path = DEFAULT_PROJECT_PATH
		_load_project_into_ui("")

	if is_instance_valid(_play_btn):
		_play_btn.grab_focus()


func _process(_delta: float) -> void:
	pass


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var ke := event as InputEventKey
		if ke.ctrl_pressed and ke.keycode == KEY_S:
			_save_project(false)
			get_viewport().set_input_as_handled()
			return

		var focus_owner := get_viewport().gui_get_focus_owner()
		var typing := (focus_owner is LineEdit or focus_owner is TextEdit)

		if ke.ctrl_pressed and ke.keycode == KEY_Z and not typing:
			if ke.shift_pressed:
				_redo()
			else:
				_undo()
			get_viewport().set_input_as_handled()
			return
		if ke.ctrl_pressed and ke.keycode == KEY_Y and not typing:
			_redo()
			get_viewport().set_input_as_handled()
			return
		if ke.ctrl_pressed and ke.keycode == KEY_D and not typing and not selected_clip_id.is_empty():
			_duplicate_clip(selected_clip_id)
			get_viewport().set_input_as_handled()
			return

		if ke.alt_pressed and ke.keycode == KEY_1:
			if is_instance_valid(_center_tabs):
				_center_tabs.current_tab = 0
			get_viewport().set_input_as_handled()
			return
		if ke.alt_pressed and ke.keycode == KEY_2:
			if is_instance_valid(_center_tabs):
				_center_tabs.current_tab = 1
			get_viewport().set_input_as_handled()
			return

		if typing:
			return

		match ke.keycode:
			KEY_LEFT:
				_set_beat(maxi(0, current_beat - 1))
				get_viewport().set_input_as_handled()
			KEY_RIGHT:
				_set_beat(current_beat + 1)
				get_viewport().set_input_as_handled()
			KEY_HOME:
				_set_beat(0)
				get_viewport().set_input_as_handled()
			KEY_SPACE:
				_toggle_auto_preview(not _auto_preview_playing)
				get_viewport().set_input_as_handled()
			KEY_DELETE, KEY_BACKSPACE:
				if not selected_clip_id.is_empty():
					_delete_clip(selected_clip_id)
					get_viewport().set_input_as_handled()
			KEY_ESCAPE:
				if not selected_clip_id.is_empty():
					_select_clip("")
					get_viewport().set_input_as_handled()


# --- UI Construction ---

func _build_studio_ui() -> void:
	var bg := ColorRect.new()
	bg.color = StudioTheme.COL_BASE
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	var root_vbox := VBoxContainer.new()
	root_vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_vbox.clip_contents = true
	root_vbox.add_theme_constant_override("separation", 0)
	add_child(root_vbox)

	# 1. GODOT-STYLE FLAT TOP MENU & RUN BAR
	_build_top_bar(root_vbox)

	# 2. MAIN WORKSPACE FRAME (with Godot 4px outer dock gutter)
	var ws_margin := MarginContainer.new()
	ws_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ws_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ws_margin.add_theme_constant_override("margin_left", 4)
	ws_margin.add_theme_constant_override("margin_right", 4)
	ws_margin.add_theme_constant_override("margin_top", 4)
	ws_margin.add_theme_constant_override("margin_bottom", 4)
	root_vbox.add_child(ws_margin)

	var vsplit := VSplitContainer.new()
	vsplit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vsplit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ws_margin.add_child(vsplit)

	# 2A. TOP 3-COLUMN WORKSPACE (Add & Assets Bin | Live 16:9 Stage | Guided Inspector)
	var hsplit_left := HSplitContainer.new()
	hsplit_left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hsplit_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hsplit_left.size_flags_stretch_ratio = 1.28
	hsplit_left.custom_minimum_size = Vector2(0, 270)
	vsplit.add_child(hsplit_left)

	_build_left_bin(hsplit_left)

	var hsplit_right := HSplitContainer.new()
	hsplit_right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hsplit_right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hsplit_right.size_flags_stretch_ratio = 1.0
	hsplit_left.add_child(hsplit_right)

	# Center: Switchable Stage Preview | Scene Flow Node Graph
	_build_center_workspace(hsplit_right)

	_build_right_inspector(hsplit_right)

	# 2B. BOTTOM TIMELINE DOCK
	_build_timeline_dock(vsplit)

	# 3. DIALOGS
	_build_dialogs()


func _build_top_bar(parent: VBoxContainer) -> void:
	var top_bar := PanelContainer.new()
	top_bar.clip_contents = true
	var tb_sb := StudioTheme.make_box(StudioTheme.COL_BASE, 0, Color(0, 0, 0, 0), 0, Vector4(8, 4, 8, 4))
	tb_sb.border_width_bottom = 1
	tb_sb.border_color = StudioTheme.COL_BORDER
	top_bar.add_theme_stylebox_override("panel", tb_sb)
	parent.add_child(top_bar)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	top_bar.add_child(row)

	# Subtle Godot-style Editor Label
	var brand := Label.new()
	brand.text = "Vin Studio"
	brand.add_theme_font_size_override("font_size", 13)
	brand.add_theme_color_override("font_color", StudioTheme.COL_ACCENT)
	row.add_child(brand)

	row.add_child(VSeparator.new())

	# Flat Godot Menu Bar (File, Save)
	var file_menu := MenuButton.new()
	file_menu.text = "File"
	file_menu.icon = StudioIcons.get_icon("folder", 14, StudioTheme.COL_TEXT_MUTED)
	file_menu.theme_type_variation = &"FlatMenuButton"
	file_menu.flat = false
	file_menu.tooltip_text = "Create, open, or save Visual Novel projects"
	file_menu.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var fp := file_menu.get_popup()
	fp.add_item("New Project", 0)
	fp.add_item("Open Project...", 1)
	fp.add_separator()
	fp.add_item("Save  (Ctrl+S)", 2)
	fp.add_item("Save As...", 3)
	fp.add_separator()
	fp.add_item("Import Background(s)...", 5)
	fp.add_item("Import Character Sprite(s)...", 6)
	fp.add_item("Import Audio (BGM / SFX)...", 7)
	fp.add_item("Import Shader (.gdshader)...", 8)
	fp.add_item("Import Video (.ogv)...", 9)
	fp.add_separator()
	fp.add_item("Export Game (.exe + .pck)...", 4)
	fp.id_pressed.connect(_on_file_menu_id)
	row.add_child(file_menu)

	_save_btn = Button.new()
	_save_btn.text = "Save"
	_save_btn.icon = StudioIcons.get_icon("save", 14, StudioTheme.COL_TEXT)
	_save_btn.theme_type_variation = &"FlatToolbarButton"
	_save_btn.tooltip_text = "Save current project (Ctrl+S)"
	_save_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_save_btn.pressed.connect(func(): _save_project(false))
	row.add_child(_save_btn)

	_title_label = Label.new()
	_title_label.text = "sakura_demo.vntl.json"
	_title_label.custom_minimum_size = Vector2(96, 0)
	_title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_title_label.add_theme_font_size_override("font_size", 11)
	_title_label.add_theme_color_override("font_color", StudioTheme.COL_TEXT_MUTED)
	row.add_child(_title_label)

	row.add_child(VSeparator.new())

	# Flat Scene Selector
	var seq_lbl := Label.new()
	seq_lbl.text = "Scene:"
	seq_lbl.add_theme_font_size_override("font_size", 12)
	seq_lbl.add_theme_color_override("font_color", StudioTheme.COL_TEXT_MUTED)
	row.add_child(seq_lbl)

	_seq_dropdown = OptionButton.new()
	_seq_dropdown.custom_minimum_size = Vector2(138, 0)
	_seq_dropdown.clip_text = true
	_seq_dropdown.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_seq_dropdown.tooltip_text = "Switch between story scenes / branches"
	_seq_dropdown.item_selected.connect(_on_sequence_selected)
	row.add_child(_seq_dropdown)

	var add_scene_btn := Button.new()
	add_scene_btn.text = ""
	add_scene_btn.icon = StudioIcons.get_icon("plus", 14, StudioTheme.COL_TEXT)
	add_scene_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_scene_btn.theme_type_variation = &"FlatToolbarButton"
	add_scene_btn.tooltip_text = "Create a new scene"
	add_scene_btn.custom_minimum_size = Vector2(26, 0)
	add_scene_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	add_scene_btn.pressed.connect(_prompt_new_sequence)
	row.add_child(add_scene_btn)

	var scene_more := MenuButton.new()
	scene_more.text = ""
	scene_more.icon = StudioIcons.get_icon("more", 14, StudioTheme.COL_TEXT)
	scene_more.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	scene_more.theme_type_variation = &"FlatMenuButton"
	scene_more.flat = false
	scene_more.custom_minimum_size = Vector2(26, 0)
	scene_more.tooltip_text = "Rename, duplicate, or delete the current scene"
	scene_more.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var sp := scene_more.get_popup()
	sp.add_item("Rename Scene...", 0)
	sp.add_item("Duplicate Scene", 1)
	sp.add_item("Set as Start Scene", 3)
	sp.add_separator()
	sp.add_item("Delete Scene", 2)
	sp.id_pressed.connect(_on_scene_menu_id)
	row.add_child(scene_more)

	row.add_child(VSeparator.new())

	# Flat Undo / Redo
	_undo_btn = Button.new()
	_undo_btn.text = ""
	_undo_btn.icon = StudioIcons.get_icon("undo", 14, StudioTheme.COL_TEXT)
	_undo_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_undo_btn.theme_type_variation = &"FlatToolbarButton"
	_undo_btn.custom_minimum_size = Vector2(26, 0)
	_undo_btn.tooltip_text = "Undo last change (Ctrl+Z)"
	_undo_btn.disabled = true
	_undo_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_undo_btn.pressed.connect(_undo)
	row.add_child(_undo_btn)

	_redo_btn = Button.new()
	_redo_btn.text = ""
	_redo_btn.icon = StudioIcons.get_icon("redo", 14, StudioTheme.COL_TEXT)
	_redo_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_redo_btn.theme_type_variation = &"FlatToolbarButton"
	_redo_btn.custom_minimum_size = Vector2(26, 0)
	_redo_btn.tooltip_text = "Redo change (Ctrl+Y)"
	_redo_btn.disabled = true
	_redo_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_redo_btn.pressed.connect(_redo)
	row.add_child(_redo_btn)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)

	# Safe Meta Preview toggle
	_safe_meta_check = CheckButton.new()
	_safe_meta_check.text = "Safe FX"
	_safe_meta_check.tooltip_text = "Safe Meta Preview: shows safe badges instead of triggering OS popups or wallpaper changes while editing"
	_safe_meta_check.button_pressed = true
	_safe_meta_check.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_safe_meta_check.toggled.connect(func(on: bool):
		safe_meta_preview = on
		_refresh_stage()
	)
	row.add_child(_safe_meta_check)

	var help_btn := Button.new()
	help_btn.text = ""
	help_btn.icon = StudioIcons.get_icon("help", 15, StudioTheme.COL_TEXT)
	help_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	help_btn.theme_type_variation = &"FlatToolbarButton"
	help_btn.tooltip_text = "Quick Start & Keyboard Shortcuts"
	help_btn.custom_minimum_size = Vector2(28, 0)
	help_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	help_btn.pressed.connect(func(): _help_dialog.popup_centered(Vector2i(460, 340)))
	row.add_child(help_btn)

	row.add_child(VSeparator.new())

	# Godot Run Bar (Test Scene / Play Game)
	var play_seq_btn := Button.new()
	play_seq_btn.text = "Test Scene"
	play_seq_btn.icon = StudioIcons.get_icon("play", 12, StudioTheme.COL_ACCENT)
	play_seq_btn.theme_type_variation = &"FlatToolbarButton"
	play_seq_btn.tooltip_text = "Play just the current scene in a separate game window"
	play_seq_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	play_seq_btn.pressed.connect(func(): _launch_play_mode(current_seq_name))
	row.add_child(play_seq_btn)

	_play_btn = Button.new()
	_play_btn.text = "Play Game"
	_play_btn.icon = StudioIcons.get_icon("play", 13, StudioTheme.COL_ACCENT)
	_play_btn.tooltip_text = "Launch the full Visual Novel from the Title Screen"
	_play_btn.theme_type_variation = &"PrimaryButton"
	_play_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_play_btn.pressed.connect(func(): _launch_play_mode(""))
	row.add_child(_play_btn)


func _build_left_bin(parent: HSplitContainer) -> void:
	var bin_vbox := VBoxContainer.new()
	bin_vbox.custom_minimum_size = Vector2(236, 0)
	bin_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bin_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bin_vbox.size_flags_stretch_ratio = 0.24
	bin_vbox.add_theme_constant_override("separation", 4)
	parent.add_child(bin_vbox)

	_bin_tabs = TabContainer.new()
	_bin_tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bin_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bin_vbox.add_child(_bin_tabs)

	_bin_search = LineEdit.new()
	_bin_search.placeholder_text = "Filter cues, sprites, music..."
	_bin_search.right_icon = StudioIcons.get_icon("search", 13, StudioTheme.COL_TEXT_DIM)
	_bin_search.clear_button_enabled = true
	_bin_search.text_changed.connect(_filter_bin_items)
	bin_vbox.add_child(_bin_search)


func _build_center_workspace(parent: HSplitContainer) -> void:
	_center_tabs = TabContainer.new()
	_center_tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_center_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_center_tabs.size_flags_stretch_ratio = 1.0
	_center_tabs.custom_minimum_size = Vector2(430, 0)
	_center_tabs.tab_changed.connect(_on_center_tab_changed)
	parent.add_child(_center_tabs)

	# Tab 0: Live 16:9 Stage Preview + Integrated Transport Bar
	_stage = StagePreview.new()
	_stage.name = "Stage"
	_stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stage.character_moved_on_canvas.connect(_on_canvas_character_moved)
	_stage.character_scaled_on_canvas.connect(_on_canvas_character_scaled)
	_stage.dialog_moved_on_canvas.connect(_on_canvas_dialog_moved)
	_stage.step_first_requested.connect(func(): _set_beat(0))
	_stage.step_prev_requested.connect(func(): _set_beat(maxi(0, current_beat - 1)))
	_stage.step_next_requested.connect(func(): _set_beat(current_beat + 1))
	_stage.toggle_preview_requested.connect(func(): _toggle_auto_preview(not _auto_preview_playing))
	_stage.preview_step_finished.connect(_on_preview_step_finished)
	_stage.preview_choice_selected.connect(_on_preview_choice_selected)
	_stage.preview_progress_changed.connect(_on_preview_progress_changed)
	_center_tabs.add_child(_stage)
	_center_tabs.set_tab_title(0, "Stage")
	_center_tabs.set_tab_icon(0, StudioIcons.get_icon("monitor", 13, StudioTheme.COL_TEXT_MUTED))

	# Tab 1: Interactive Scene Flow Node Graph
	_scene_flow = SceneFlowView.new()
	_scene_flow.name = "Scene Flow"
	_scene_flow.scene_selected.connect(func(sn: String): _switch_to_scene(sn))
	_scene_flow.scene_open_in_stage_requested.connect(func(sn: String):
		_switch_to_scene(sn)
		_center_tabs.current_tab = 0
	)
	_scene_flow.scene_test_requested.connect(func(sn: String): _launch_play_mode(sn))
	_scene_flow.scene_set_start_requested.connect(_set_start_sequence)
	_scene_flow.scene_rename_requested.connect(func(sn: String):
		_switch_to_scene(sn)
		_prompt_rename_sequence()
	)
	_scene_flow.scene_duplicate_requested.connect(func(sn: String):
		_switch_to_scene(sn)
		_duplicate_current_sequence()
	)
	_scene_flow.scene_delete_requested.connect(func(sn: String):
		_switch_to_scene(sn)
		_prompt_delete_sequence()
	)
	_scene_flow.create_scene_requested.connect(_prompt_new_sequence)
	_scene_flow.create_missing_scene_requested.connect(_create_named_sequence)
	_scene_flow.connect_scenes_requested.connect(_on_scene_flow_connect_scenes)
	_scene_flow.edge_clip_selected.connect(_on_scene_flow_edge_selected)
	_scene_flow.node_position_changed.connect(_on_scene_flow_node_moved)
	_scene_flow.auto_layout_requested.connect(_on_scene_flow_auto_layout)
	_center_tabs.add_child(_scene_flow)
	_center_tabs.set_tab_title(1, "Scene Flow")
	_center_tabs.set_tab_icon(1, StudioIcons.get_icon("branch", 13, StudioTheme.COL_TEXT_MUTED))


func _build_right_inspector(parent: HSplitContainer) -> void:
	var insp_outer := VBoxContainer.new()
	insp_outer.custom_minimum_size = Vector2(262, 0)
	insp_outer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	insp_outer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	insp_outer.size_flags_stretch_ratio = 0.34
	insp_outer.add_theme_constant_override("separation", 0)
	parent.add_child(insp_outer)

	# Godot Dock Tab Header Row
	var hdr_row := HBoxContainer.new()
	hdr_row.add_theme_constant_override("separation", 4)
	insp_outer.add_child(hdr_row)

	hdr_row.add_child(StudioTheme.make_dock_tab_badge("Inspector"))

	var hdr_sp := Control.new()
	hdr_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr_row.add_child(hdr_sp)

	_insp_overview_btn = Button.new()
	_insp_overview_btn.text = "Overview"
	_insp_overview_btn.theme_type_variation = &"FlatToolbarButton"
	_insp_overview_btn.add_theme_font_size_override("font_size", 11)
	_insp_overview_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_insp_overview_btn.visible = false
	_insp_overview_btn.pressed.connect(func(): _select_clip(""))
	hdr_row.add_child(_insp_overview_btn)

	# Recessed Godot Dock Panel Body
	var insp_panel := _make_dock_panel()
	insp_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	insp_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	insp_outer.add_child(insp_panel)

	_inspector = ClipInspector.new()
	_inspector.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_inspector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_inspector.clip_changed.connect(_on_inspector_clip_changed)
	_inspector.clip_duplicate_requested.connect(_duplicate_clip)
	_inspector.clip_delete_requested.connect(_delete_clip)
	_inspector.quick_add_requested.connect(_on_bin_quick_add)
	_inspector.project_title_changed.connect(_on_project_title_changed)
	insp_panel.add_child(_inspector)


func _build_timeline_dock(parent: VSplitContainer) -> void:
	var tl_dock := VBoxContainer.new()
	tl_dock.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tl_dock.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tl_dock.size_flags_stretch_ratio = 1.0
	tl_dock.custom_minimum_size = Vector2(0, 225)
	tl_dock.add_theme_constant_override("separation", 0)
	parent.add_child(tl_dock)

	# Godot AnimationPlayer-style Bottom Dock Header + Toolbar
	var tl_bar := PanelContainer.new()
	var tl_sb := StudioTheme.make_box(StudioTheme.COL_DARK_1, 0, Color(0, 0, 0, 0), 0, Vector4(6, 3, 8, 3))
	tl_sb.border_width_top = 1
	tl_sb.border_width_bottom = 1
	tl_sb.border_width_left = 1
	tl_sb.border_width_right = 1
	tl_sb.border_color = StudioTheme.COL_BORDER
	tl_sb.corner_radius_top_left = 3
	tl_sb.corner_radius_top_right = 3
	tl_bar.add_theme_stylebox_override("panel", tl_sb)
	tl_dock.add_child(tl_bar)

	var tl_row := HBoxContainer.new()
	tl_row.add_theme_constant_override("separation", 4)
	tl_bar.add_child(tl_row)

	tl_row.add_child(StudioTheme.make_dock_tab_badge("Timeline"))
	tl_row.add_child(VSeparator.new())

	var quick_say_btn := Button.new()
	quick_say_btn.text = "Dialogue"
	quick_say_btn.icon = StudioIcons.get_icon("plus", 13, StudioTheme.COL_ACCENT)
	quick_say_btn.tooltip_text = "Add a new Dialogue Line at the current time"
	quick_say_btn.theme_type_variation = &"FlatToolbarButton"
	quick_say_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	quick_say_btn.pressed.connect(func(): _on_bin_quick_add({"kind": "say"}))
	tl_row.add_child(quick_say_btn)

	tl_row.add_child(VSeparator.new())

	_add_bar_btn(tl_row, "Insert 1s", "plus", "Insert a blank 1s gap at the playhead and shift later clips right", func(): _insert_beat_at(current_beat))
	_add_bar_btn(tl_row, "Remove 1s", "minus", "Remove clips at the current second and shift later clips left", func(): _remove_beat_at(current_beat))
	_add_bar_btn(tl_row, "Character Track", "user", "Add another character lane to this scene", func(): _prompt_new_track())

	_status_label = Label.new()
	_status_label.text = "Ready - Click or drag items from the left dock, or double-click a lane"
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_label.custom_minimum_size = Vector2(60, 0)
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_status_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_status_label.add_theme_font_size_override("font_size", 11)
	_status_label.add_theme_color_override("font_color", StudioTheme.COL_TEXT_MUTED)
	tl_row.add_child(_status_label)

	tl_row.add_child(VSeparator.new())

	var zoom_out := Button.new()
	zoom_out.text = ""
	zoom_out.icon = StudioIcons.get_icon("minus", 13, StudioTheme.COL_TEXT)
	zoom_out.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	zoom_out.theme_type_variation = &"FlatToolbarButton"
	zoom_out.custom_minimum_size = Vector2(24, 0)
	zoom_out.tooltip_text = "Zoom Out Timeline"
	zoom_out.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	zoom_out.pressed.connect(func(): _zoom_slider.value = maxf(_zoom_slider.min_value, _zoom_slider.value - 20.0))
	tl_row.add_child(zoom_out)

	_zoom_slider = HSlider.new()
	_zoom_slider.min_value = 96.0
	_zoom_slider.max_value = 240.0
	_zoom_slider.value = 152.0
	_zoom_slider.custom_minimum_size = Vector2(96, 0)
	_zoom_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_zoom_slider.tooltip_text = "Timeline Horizontal Zoom"
	_zoom_slider.value_changed.connect(func(v: float): _timeline.set_zoom(v))
	tl_row.add_child(_zoom_slider)

	var zoom_in := Button.new()
	zoom_in.text = ""
	zoom_in.icon = StudioIcons.get_icon("plus", 13, StudioTheme.COL_TEXT)
	zoom_in.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	zoom_in.theme_type_variation = &"FlatToolbarButton"
	zoom_in.custom_minimum_size = Vector2(24, 0)
	zoom_in.tooltip_text = "Zoom In Timeline"
	zoom_in.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	zoom_in.pressed.connect(func(): _zoom_slider.value = minf(_zoom_slider.max_value, _zoom_slider.value + 20.0))
	tl_row.add_child(zoom_in)

	var tl_frame := PanelContainer.new()
	tl_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tl_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var tfsb := StyleBoxFlat.new()
	tfsb.bg_color = StudioTheme.COL_DARK_3
	tfsb.border_width_left = 1
	tfsb.border_width_right = 1
	tfsb.border_width_bottom = 1
	tfsb.border_color = StudioTheme.COL_BORDER
	tfsb.corner_radius_bottom_left = 3
	tfsb.corner_radius_bottom_right = 3
	tl_frame.add_theme_stylebox_override("panel", tfsb)
	tl_dock.add_child(tl_frame)

	_tl_scroll = ScrollContainer.new()
	_tl_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tl_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tl_frame.add_child(_tl_scroll)

	_timeline = TimelineView.new()
	_timeline.playhead_changed.connect(_set_beat)
	_timeline.clip_selected.connect(_select_clip)
	_timeline.clip_drag_started.connect(func(_id: String): _push_undo_snapshot())
	_timeline.clip_modified.connect(_on_timeline_clip_modified)
	_timeline.clip_dropped.connect(_on_bin_item_dropped)
	_timeline.clip_duplicate_requested.connect(_duplicate_clip)
	_timeline.clip_delete_requested.connect(_delete_clip)
	_timeline.empty_cell_double_clicked.connect(_on_empty_cell_double_clicked)
	_timeline.insert_beat_requested.connect(_insert_beat_at)
	_timeline.remove_beat_requested.connect(_remove_beat_at)
	_tl_scroll.add_child(_timeline)


func _build_dialogs() -> void:
	_file_dialog = FileDialog.new()
	_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_file_dialog.filters = PackedStringArray(["*.vntl.json ; Vin Studio Timeline", "*.json ; JSON Files"])
	_file_dialog.file_selected.connect(_on_file_dialog_selected)
	add_child(_file_dialog)

	_new_seq_dialog = AcceptDialog.new()
	_new_seq_dialog.title = "Create New Scene"
	_new_seq_input = LineEdit.new()
	_new_seq_input.placeholder_text = "e.g. chapter_2"
	_new_seq_dialog.add_child(_new_seq_input)
	_new_seq_dialog.confirmed.connect(_create_new_sequence)
	add_child(_new_seq_dialog)

	_rename_seq_dialog = AcceptDialog.new()
	_rename_seq_dialog.title = "Rename Scene"
	_rename_seq_input = LineEdit.new()
	_rename_seq_input.placeholder_text = "New scene name"
	_rename_seq_dialog.add_child(_rename_seq_input)
	_rename_seq_dialog.confirmed.connect(_rename_current_sequence)
	add_child(_rename_seq_dialog)

	_del_seq_dialog = ConfirmationDialog.new()
	_del_seq_dialog.title = "Delete Scene"
	_del_seq_dialog.confirmed.connect(_delete_current_sequence)
	add_child(_del_seq_dialog)

	_new_track_dialog = AcceptDialog.new()
	_new_track_dialog.title = "Add Character Track"
	_new_track_input = LineEdit.new()
	_new_track_input.placeholder_text = "Character name (e.g. Alice)"
	_new_track_dialog.add_child(_new_track_input)
	_new_track_dialog.confirmed.connect(_create_new_char_track)
	add_child(_new_track_dialog)

	_help_dialog = AcceptDialog.new()
	_help_dialog.title = "Vin Studio - Quick Start & Shortcuts"
	_help_dialog.dialog_text = """How to build a Visual Novel in 3 easy steps:
1. Click any card in the left panel (or double-click a timeline cell) to add dialogue, characters, backgrounds, or choices.
2. Drag characters directly on the center stage to position them (scroll wheel to resize), or use presets in the right Inspector.
3. Press Play Game (or Test Scene) to play your story live!

Keyboard Shortcuts:
- Space               Toggle Auto-Preview playback
- Left / Right        Step back / forward 1s
- Home                Jump to 0.0s
- Ctrl + Z / Ctrl + Y Undo / Redo changes
- Ctrl + D            Duplicate selected clip
- Delete / Backspace  Delete selected clip
- Escape              Deselect clip (show Scene Overview)
- Alt + 1 / Alt + 2   Switch between Stage and Scene Flow
- Ctrl + S            Save project"""
	add_child(_help_dialog)

	_export_dialog = ExportGameDialog.new()
	_export_dialog.export_completed.connect(func(res: Dictionary):
		_status_label.text = "Exported game -> %s" % String(res.get("exe_path", ""))
	)
	add_child(_export_dialog)

	_asset_import_dialog = FileDialog.new()
	_asset_import_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_asset_import_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILES
	_asset_import_dialog.files_selected.connect(_on_asset_files_selected)
	add_child(_asset_import_dialog)

	_drop_import_dialog = AcceptDialog.new()
	_drop_import_dialog.title = "Import Dropped Image(s)"
	_drop_import_dialog.ok_button_text = "Cancel"
	var drop_vb := VBoxContainer.new()
	drop_vb.add_theme_constant_override("separation", 8)
	var drop_lbl := Label.new()
	drop_lbl.text = "Where would you like to import the dropped image(s)?"
	drop_vb.add_child(drop_lbl)
	for pair in [
		["Backgrounds  (assets/backgrounds/)", "backgrounds"],
		["Character Sprites  (assets/characters/)", "characters"],
		["Wallpapers / Misc Images  (assets/images/)", "images"],
	]:
		var btn := Button.new()
		btn.text = String(pair[0])
		var cat: String = String(pair[1])
		btn.pressed.connect(func():
			_drop_import_dialog.hide()
			_import_asset_files(_pending_dropped_images, cat)
			_pending_dropped_images = PackedStringArray()
		)
		drop_vb.add_child(btn)
	_drop_import_dialog.add_child(drop_vb)
	add_child(_drop_import_dialog)


func _make_dock_panel() -> PanelContainer:
	var pc := PanelContainer.new()
	pc.clip_contents = true
	var sb := StudioTheme.make_box(StudioTheme.COL_DARK_2, 3, StudioTheme.COL_BORDER, 1, Vector4(6, 6, 6, 6))
	sb.corner_radius_top_left = 0
	pc.add_theme_stylebox_override("panel", sb)
	return pc


func _add_bar_btn(parent: HBoxContainer, label_text: String, icon_name: String, tip: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = label_text
	if not icon_name.is_empty():
		b.icon = StudioIcons.get_icon(icon_name, 13, StudioTheme.COL_TEXT_MUTED)
	b.theme_type_variation = &"FlatToolbarButton"
	b.tooltip_text = tip
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


# --- Asset Scanning & Visual Bin Population ---

func _scan_assets(preserve_tab: bool = false, switch_to_assets: bool = false) -> void:
	AssetLoader.clear_cache()
	ShaderLibrary.clear_cache()
	_asset_catalog["backgrounds"] = _list_names_in_dir("res://assets/backgrounds", [".png", ".jpg", ".jpeg", ".webp"])
	_asset_catalog["characters"] = _list_names_in_dir("res://assets/characters", [".png", ".jpg", ".jpeg", ".webp"])
	_asset_catalog["images"] = _list_names_in_dir("res://assets/images", [".png", ".jpg", ".jpeg", ".webp"])
	_asset_catalog["audio"] = _list_names_in_dir("res://assets/audio/music", [".wav", ".ogg", ".mp3"])
	_asset_catalog["videos"] = _list_names_in_dir("res://assets/videos", [".ogv", ".webm", ".mp4"])
	_asset_catalog["shaders"] = ShaderLibrary.list_custom_shaders()
	var prev_tab := _bin_tabs.current_tab if is_instance_valid(_bin_tabs) and _bin_tabs.get_tab_count() > 0 else 0
	_rebuild_bin_tabs()
	if is_instance_valid(_bin_tabs) and _bin_tabs.get_tab_count() > 1:
		if switch_to_assets:
			_bin_tabs.current_tab = 1
		elif preserve_tab and prev_tab >= 0 and prev_tab < _bin_tabs.get_tab_count():
			_bin_tabs.current_tab = prev_tab
	if is_instance_valid(_bin_search) and not _bin_search.text.is_empty():
		_filter_bin_items(_bin_search.text)
	if is_instance_valid(_inspector):
		_inspector.set_asset_catalog(_asset_catalog)
		if not selected_clip_id.is_empty():
			_inspector.inspect_clip(_find_clip_by_id(selected_clip_id))


func _list_names_in_dir(dir_path: String, exts: Array[String]) -> Array[String]:
	var results: Array[String] = []
	var da := DirAccess.open(dir_path)
	if da == null:
		return results
	da.list_dir_begin()
	var f := da.get_next()
	while not f.is_empty():
		if not da.current_is_dir() and not f.ends_with(".import"):
			for ext in exts:
				if f.to_lower().ends_with(ext):
					results.append(f.get_basename())
					break
		f = da.get_next()
	da.list_dir_end()
	results.sort()
	return results


func _rebuild_bin_tabs() -> void:
	for c in _bin_tabs.get_children():
		_bin_tabs.remove_child(c)
		c.queue_free()
	_bin_sections.clear()

	# Tab 1: Story (Essentials 2x2 Grid + Categorized Cue Cards)
	var story_scroll := _make_bin_tab("Story")
	var story_box := story_scroll.get_child(0) as VBoxContainer

	_add_bin_tile_grid(story_box, "QUICK START", [
		["Dialogue", {"kind": "say"}, "#4f86f7", "message"],
		["Character", {"kind": "show_char"}, "#f472b6", "user"],
		["Background", {"kind": "scene"}, "#34d399", "image"],
		["Choice", {"kind": "choice"}, "#a78bfa", "branch"],
	])

	_add_bin_section(story_box, "DIALOGUE & FLOW", [
		["Dialogue Line", {"kind": "say"}, "#4f86f7", "Character speaks with name tag", "message"],
		["Narrator Line", {"kind": "narrator"}, "#4f86f7", "Story narration without speaker", "edit"],
		["Choice Menu", {"kind": "choice"}, "#4f86f7", "Branch story on player choice", "branch"],
		["In-Game Popup", {"kind": "popup"}, "#4f86f7", "Styled modal alert or toast card inside game", "popup"],
		["Jump to Scene", {"kind": "jump"}, "#4f86f7", "Go directly to another scene", "jump"],
		["Wait / Pause", {"kind": "wait"}, "#4f86f7", "Brief timed delay in ms", "clock"],
	])
	_add_bin_section(story_box, "CHARACTERS", [
		["Show / Pose", {"kind": "show_char"}, "#f472b6", "Display sprite or expression", "user"],
		["Move Character", {"kind": "move_char"}, "#f472b6", "Smoothly slide across stage", "move"],
		["Scale Character", {"kind": "scale_char"}, "#f472b6", "Zoom character in or out", "scale"],
		["Hide Character", {"kind": "hide_char"}, "#f472b6", "Remove character from stage", "user_hide"],
	])
	_add_bin_section(story_box, "STAGE, MEDIA & AUDIO", [
		["Set Background", {"kind": "scene"}, "#34d399", "Change the scene backdrop", "image"],
		["Show Image / CG", {"kind": "show_image"}, "#34d399", "Display an overlay CG or picture", "image"],
		["Hide Image / CG", {"kind": "hide_image"}, "#34d399", "Fade out an overlay image", "close"],
		["Play Video (.ogv)", {"kind": "play_video"}, "#34d399", "Play cutscene or looping video", "video"],
		["Stop Video", {"kind": "stop_video"}, "#34d399", "Stop currently playing video", "stop"],
		["Slide Dialogue Box", {"kind": "dialog_slide"}, "#34d399", "Animate dialogue box position", "dialog_box"],
		["Reset Dialogue Box", {"kind": "dialog_reset"}, "#34d399", "Return box to default bottom", "reset"],
		["Play Music (BGM)", {"kind": "play_music"}, "#a78bfa", "Start background music track", "music"],
		["Stop Music", {"kind": "stop_music"}, "#a78bfa", "Silence active background music", "music_off"],
		["Play Sound (SFX)", {"kind": "play_sound"}, "#a78bfa", "Trigger a one-shot sound", "sound"],
	])
	_add_bin_section(story_box, "SHADERS & VISUAL FX", [
		["Apply Shader FX", {"kind": "set_shader"}, "#e879f9", "Glitch, CRT, Blur, Vignette, or custom .gdshader", "sparkles"],
		["Clear Shader FX", {"kind": "clear_shader"}, "#e879f9", "Fade out & remove active shader", "close"],
	])
	_add_bin_section(story_box, "SCRIPTING", [
		["Call GDScript Hook", {"kind": "call_script"}, "#38bdf8", "Run custom GDScript function", "code"],
		["Set Story Variable", {"kind": "set_var"}, "#38bdf8", "Store flag or value in state", "variable"],
	])

	# Tab 2: Visual Assets (Import Bar + Thumbnails for Backgrounds, Characters, Wallpapers & Audio!)
	var assets_scroll := _make_bin_tab("Assets")
	var assets_box := assets_scroll.get_child(0) as VBoxContainer
	_build_asset_import_bar(assets_box)

	var bg_entries: Array = []
	for bg_name in _asset_catalog["backgrounds"]:
		bg_entries.append([
			_pretty_asset_name(bg_name),
			{"kind": "scene", "params": {"background": bg_name}},
			"#34d399",
			AssetLoader.load_background(bg_name),
			bg_name,
		])
	_add_bin_thumb_grid(assets_box, "BACKGROUNDS", bg_entries)

	var char_entries: Array = []
	for cname in _asset_catalog["characters"]:
		char_entries.append([
			_pretty_asset_name(cname),
			{"kind": "show_char", "params": {"character": "Sakura", "image": cname}},
			"#f472b6",
			AssetLoader.load_character(cname),
			cname,
		])
	_add_bin_thumb_grid(assets_box, "CHARACTER SPRITES", char_entries)

	_add_bin_audio_section(assets_box, "MUSIC / AUDIO", _asset_catalog["audio"])

	var img_entries: Array = []
	for iname in _asset_catalog.get("images", []):
		img_entries.append([
			_pretty_asset_name(iname),
			{"kind": "show_image", "params": {"id": "cg_1", "image": iname, "fit": "center"}},
			"#34d399",
			AssetLoader.load_image(iname),
			iname,
		])
	if not img_entries.is_empty():
		_add_bin_thumb_grid(assets_box, "IMAGES / CGs", img_entries)

	var video_entries: Array = []
	for vname in _asset_catalog.get("videos", []):
		video_entries.append([
			_pretty_asset_name(vname),
			{"kind": "play_video", "params": {"video": vname, "loop": false, "wait_until_finished": true}},
			"#34d399",
			"assets/videos/%s" % vname,
			"video",
		])
	if not video_entries.is_empty():
		_add_bin_section(assets_box, "VIDEOS (.ogv)", video_entries)

	var shader_entries: Array = []
	for sh_item in ShaderLibrary.list_all_shaders():
		var sid := String(sh_item["id"])
		shader_entries.append([
			String(sh_item["label"]),
			{"kind": "set_shader", "params": {"shader": sid, "target": String(sh_item["default_target"]), "intensity": 0.65}},
			"#e879f9",
			String(sh_item["description"]),
			"sparkles",
		])
	_add_bin_section(assets_box, "SHADERS & POST-FX", shader_entries)

	# Tab 3: Fourth-Wall & Window FX
	var meta_scroll := _make_bin_tab("4th Wall")
	var meta_box := meta_scroll.get_child(0) as VBoxContainer
	_add_bin_section(meta_box, "WINDOW EFFECTS", [
		["Window Shake", {"kind": "window_shake"}, "#f59e0b", "Shake the OS game window", "shake"],
		["Window Slide", {"kind": "window_slide"}, "#f59e0b", "Move game window on desktop", "window_move"],
		["Window Center", {"kind": "window_center"}, "#f59e0b", "Bounce window back to center", "center"],
		["Resize Window", {"kind": "resize_window"}, "#f59e0b", "Animate window dimensions", "scale"],
		["Set Window Title", {"kind": "window_title"}, "#f59e0b", "Change window title bar text", "type"],
		["Toggle Fullscreen", {"kind": "window_fullscreen"}, "#f59e0b", "Enter or exit fullscreen", "fullscreen"],
	])
	_add_bin_section(meta_box, "MULTI-WINDOW", [
		["Create Sub-Window", {"kind": "create_sub_window"}, "#fb923c", "Spawn a second OS window", "subwindow"],
		["Sub-Window Say", {"kind": "sub_window_say"}, "#fb923c", "Speak inside a sub-window", "message"],
		["Sub-Window Move", {"kind": "sub_window_move_char"}, "#fb923c", "Move character in sub-window", "move"],
		["Close Sub-Window", {"kind": "close_sub_window"}, "#fb923c", "Close spawned sub-window", "close"],
	])
	_add_bin_section(meta_box, "OS INTERACTIONS", [
		["Native Error Popup", {"kind": "fake_error"}, "#ef4444", "Show a fake OS error dialog", "alert"],
		["System Notification", {"kind": "notify"}, "#ef4444", "Push a desktop notification", "bell"],
		["Open Website URL", {"kind": "open_web"}, "#ef4444", "Launch URL in browser", "external_link"],
		["Change Wallpaper", {"kind": "change_wallpaper"}, "#ef4444", "Swap desktop wallpaper", "monitor"],
		["Restore Wallpaper", {"kind": "restore_wallpaper"}, "#ef4444", "Restore original wallpaper", "reset"],
		["Force Close + Save", {"kind": "force_close_window"}, "#dc2626", "Auto-save & close the game", "power"],
	])


func _pretty_asset_name(raw: String) -> String:
	var s := raw
	if s.begins_with("demo_girl_"):
		s = s.substr("demo_girl_".length())
	return s.replace("_", " ").capitalize()


func _make_bin_tab(tab_title: String) -> ScrollContainer:
	var sc := ScrollContainer.new()
	sc.name = tab_title
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 6)
	sc.add_child(vb)
	_bin_tabs.add_child(sc)
	_bin_tabs.set_tab_title(_bin_tabs.get_tab_count() - 1, tab_title)
	return sc


func _make_section_header(parent: VBoxContainer, title_text: String) -> Label:
	var hdr := Label.new()
	hdr.text = title_text
	hdr.add_theme_font_size_override("font_size", 10)
	hdr.add_theme_color_override("font_color", StudioTheme.COL_TEXT_DIM)
	parent.add_child(hdr)
	return hdr


func _add_bin_tile_grid(parent: VBoxContainer, title_text: String, entries: Array) -> void:
	var hdr := _make_section_header(parent, title_text)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	parent.add_child(grid)

	var items: Array[Control] = []
	for e in entries:
		var tile := StudioBinItem.new(
			String(e[0]),
			e[1],
			Color.from_string(String(e[2]), Color.WHITE),
			"",
			"tile",
			null,
			String(e[3])
		)
		tile.quick_add_requested.connect(_on_bin_quick_add)
		grid.add_child(tile)
		items.append(tile)
	_bin_sections.append({"header": hdr, "container": grid, "items": items})


func _add_bin_section(parent: VBoxContainer, title_text: String, entries: Array) -> void:
	var hdr := _make_section_header(parent, title_text)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 5)
	parent.add_child(list)

	var items: Array[Control] = []
	for e in entries:
		var item := StudioBinItem.new(
			String(e[0]),
			e[1],
			Color.from_string(String(e[2]), Color.WHITE),
			String(e[3]),
			"row",
			null,
			String(e[4])
		)
		item.quick_add_requested.connect(_on_bin_quick_add)
		list.add_child(item)
		items.append(item)
	_bin_sections.append({"header": hdr, "container": list, "items": items})


func _add_bin_thumb_grid(parent: VBoxContainer, title_text: String, entries: Array) -> void:
	var hdr := _make_section_header(parent, title_text)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	parent.add_child(grid)

	var items: Array[Control] = []
	for e in entries:
		var card := StudioBinItem.new(
			String(e[0]),
			e[1],
			Color.from_string(String(e[2]), Color.WHITE),
			String(e[4]),
			"thumb",
			e[3] as Texture2D
		)
		card.search_text += " " + String(e[4]).to_lower()
		card.quick_add_requested.connect(_on_bin_quick_add)
		grid.add_child(card)
		items.append(card)
	_bin_sections.append({"header": hdr, "container": grid, "items": items})


func _add_bin_audio_section(parent: VBoxContainer, title_text: String, track_names: Array) -> void:
	var hdr := _make_section_header(parent, title_text)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 5)
	parent.add_child(list)

	var items: Array[Control] = []
	for aname in track_names:
		var row := HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override("separation", 4)
		row.set_meta("search_text", (String(aname) + " music audio bgm").to_lower())

		var item := StudioBinItem.new(
			String(aname),
			{"kind": "play_music", "params": {"track": String(aname), "loop": true}},
			Color.from_string("#a78bfa", Color.WHITE),
			"Click to add BGM",
			"row",
			null,
			"music"
		)
		item.quick_add_requested.connect(_on_bin_quick_add)
		row.add_child(item)

		var preview_b := Button.new()
		preview_b.text = ""
		preview_b.icon = StudioIcons.get_icon("play", 12, StudioTheme.COL_TEXT)
		preview_b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		preview_b.set_meta("playing", false)
		preview_b.tooltip_text = "Listen to '%s' (click again to stop)" % String(aname)
		preview_b.custom_minimum_size = Vector2(30, 0)
		preview_b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var tname := String(aname)
		preview_b.pressed.connect(func():
			var is_on := bool(preview_b.get_meta("playing", false))
			if not is_on:
				AudioManager.play_music(tname, false)
				preview_b.set_meta("playing", true)
				preview_b.icon = StudioIcons.get_icon("stop", 11, StudioTheme.COL_PLAYHEAD)
			else:
				AudioManager.stop_music()
				preview_b.set_meta("playing", false)
				preview_b.icon = StudioIcons.get_icon("play", 12, StudioTheme.COL_TEXT)
		)
		row.add_child(preview_b)

		list.add_child(row)
		items.append(row)
	_bin_sections.append({"header": hdr, "container": list, "items": items})


func _filter_bin_items(query: String) -> void:
	var q := query.strip_edges().to_lower()
	for sec in _bin_sections:
		var any_visible := false
		for node in sec["items"]:
			var haystack := ""
			if node is StudioBinItem:
				haystack = (node as StudioBinItem).search_text
			elif node.has_meta("search_text"):
				haystack = String(node.get_meta("search_text"))
			var show := q.is_empty() or haystack.find(q) >= 0
			node.visible = show
			if show:
				any_visible = true
		(sec["header"] as Control).visible = any_visible
		(sec["container"] as Control).visible = any_visible


# --- Undo / Redo ---

func _push_undo_snapshot() -> void:
	_history.push_snapshot(project, current_seq_name, current_beat, selected_clip_id)
	_update_undo_buttons()


func _undo() -> void:
	var snap := _history.undo(project, current_seq_name, current_beat, selected_clip_id)
	if not snap.is_empty():
		_restore_snapshot(snap, "Undid last change")


func _redo() -> void:
	var snap := _history.redo(project, current_seq_name, current_beat, selected_clip_id)
	if not snap.is_empty():
		_restore_snapshot(snap, "Redid change")


func _restore_snapshot(snap: Dictionary, msg: String) -> void:
	project = (snap["project"] as Dictionary).duplicate(true)
	current_seq_name = String(snap["seq"])
	current_beat = int(snap["beat"])
	selected_clip_id = String(snap["sel"])
	_refresh_sequence_dropdown()
	_mark_dirty(msg)
	_refresh_all()
	_update_undo_buttons()


func _update_undo_buttons() -> void:
	if is_instance_valid(_undo_btn):
		_undo_btn.disabled = not _history.can_undo()
	if is_instance_valid(_redo_btn):
		_redo_btn.disabled = not _history.can_redo()


# --- Project & Sequence State ---

func _load_project_into_ui(preferred_seq: String = "") -> void:
	dirty = false
	_history.clear()
	_update_undo_buttons()

	var seqs: Dictionary = project.get("sequences", {})
	if seqs.is_empty():
		project = TimelineData.create_empty_project()
		seqs = project["sequences"]

	if not preferred_seq.is_empty() and seqs.has(preferred_seq):
		current_seq_name = preferred_seq
	else:
		var start_s := String(project.get("start_sequence", ""))
		current_seq_name = start_s if seqs.has(start_s) else String(seqs.keys()[0])

	current_beat = 0
	selected_clip_id = ""
	_refresh_sequence_dropdown()
	_refresh_all()
	_refresh_scene_flow(true)


func _refresh_sequence_dropdown() -> void:
	_seq_dropdown.clear()
	var seq_names: Array = project.get("sequences", {}).keys()
	_asset_catalog["sequences"] = seq_names
	_inspector.set_asset_catalog(_asset_catalog)
	var sel_idx := 0
	for i in range(seq_names.size()):
		var sn := String(seq_names[i])
		_seq_dropdown.add_item(sn)
		if sn == current_seq_name:
			sel_idx = i
	if _seq_dropdown.item_count > 0:
		_seq_dropdown.select(sel_idx)


func _get_current_sequence() -> Dictionary:
	var seqs: Dictionary = project.get("sequences", {})
	return seqs.get(current_seq_name, {})


func _get_last_populated_beat(seq: Dictionary) -> int:
	var last_b := 0
	for c in seq.get("clips", []):
		var b := int(c.get("beat", 0))
		if b > last_b:
			last_b = b
	return last_b


func _count_clips_on_beat(seq: Dictionary, beat: int) -> int:
	var n := 0
	for c in seq.get("clips", []):
		if int(c.get("beat", -1)) == beat:
			n += 1
	return n


func _refresh_all() -> void:
	var seq := _get_current_sequence()
	_update_save_indicator()
	_timeline.set_sequence(seq, current_beat, selected_clip_id)
	_refresh_stage()
	_sync_inspector()
	_refresh_scene_flow(false)


func _refresh_scene_flow(refit: bool = false) -> void:
	if not is_instance_valid(_scene_flow):
		return
	var g := _scene_flow.update_graph(project, current_seq_name, refit)
	if is_instance_valid(_center_tabs) and _center_tabs.get_tab_count() >= 2:
		var broken := int(g.get("broken_link_count", 0))
		var unreach := int(g.get("unreachable_count", 0))
		var title := "Scene Flow"
		if broken > 0:
			title += " (%d!)" % broken
		elif unreach > 0:
			title += " (%d)" % unreach
		_center_tabs.set_tab_title(1, title)


func _on_center_tab_changed(tab_idx: int) -> void:
	if tab_idx == 1:
		if _auto_preview_playing:
			_toggle_auto_preview(false)
		_refresh_scene_flow(false)
		if is_instance_valid(_scene_flow):
			_scene_flow.call_deferred("fit_view")


func _sync_inspector() -> void:
	var seq := _get_current_sequence()
	_inspector.set_overview_context(
		String(project.get("title", "Untitled Visual Novel")),
		current_seq_name,
		current_beat,
		_count_clips_on_beat(seq, current_beat),
		seq.get("clips", []).size()
	)
	var has_sel := not selected_clip_id.is_empty()
	_insp_overview_btn.visible = has_sel
	if not has_sel:
		_inspector.show_empty()
	else:
		var clip := _find_clip_by_id(selected_clip_id)
		if clip.is_empty():
			selected_clip_id = ""
			_insp_overview_btn.visible = false
			_inspector.show_empty()
		else:
			_inspector.inspect_clip(clip)


func _refresh_stage() -> void:
	var seq := _get_current_sequence()
	var entry_state := TimelineEvaluator.compute_scene_entry_state(project, current_seq_name, StagePreview.DEFAULT_DIALOG_POS, safe_meta_preview)
	_stage.evaluate_sequence_at_beat(seq, current_beat, safe_meta_preview, entry_state)
	_stage.set_transport_state(current_beat, _get_last_populated_beat(seq), _auto_preview_playing)


func _set_beat(beat: int) -> void:
	if _auto_preview_playing:
		_toggle_auto_preview(false)
	current_beat = maxi(0, beat)
	_timeline.set_playhead(current_beat)
	_refresh_stage()
	if selected_clip_id.is_empty():
		_sync_inspector()


func _select_clip(clip_id: String) -> void:
	selected_clip_id = clip_id
	_timeline.set_selected_clip(clip_id)
	_sync_inspector()


func _find_clip_by_id(cid: String) -> Dictionary:
	for c in _get_current_sequence().get("clips", []):
		if String(c.get("id", "")) == cid:
			return c
	return {}


func _update_save_indicator() -> void:
	var fname := project_path.get_file()
	_title_label.text = ("● " + fname) if dirty else fname
	_title_label.add_theme_color_override("font_color", StudioTheme.COL_WARNING if dirty else StudioTheme.COL_TEXT_MUTED)
	if is_instance_valid(_save_btn):
		_save_btn.theme_type_variation = &"AccentButton" if dirty else &"FlatToolbarButton"
		_save_btn.text = "Save*" if dirty else "Save"


func _mark_dirty(status_msg: String = "") -> void:
	dirty = true
	_update_save_indicator()
	if not status_msg.is_empty():
		_status_label.text = status_msg


# --- Clip Creation, Editing & Direct Canvas Manipulation ---

func _on_project_title_changed(new_title: String) -> void:
	project["title"] = new_title
	_mark_dirty("Updated story title")


func _on_bin_quick_add(payload: Dictionary) -> void:
	var seq := _get_current_sequence()
	var kind := String(payload.get("kind", "say"))
	var tid := TimelineData.find_default_track_for_kind(seq, kind)
	_add_clip_to_sequence(payload, tid, current_beat)


func _on_bin_item_dropped(payload: Dictionary, track_id: String, beat: int) -> void:
	_add_clip_to_sequence(payload, track_id, beat)


func _on_empty_cell_double_clicked(track_id: String, beat: int) -> void:
	var seq := _get_current_sequence()
	var kind := "say"
	for t in seq.get("tracks", []):
		if String(t.get("id", "")) == track_id:
			match String(t.get("type", "")):
				"character": kind = "show_char"
				"background": kind = "scene"
				"fx": kind = "set_shader"
				"meta": kind = "window_shake"
				"audio": kind = "play_music"
				"script": kind = "call_script"
				_: kind = "say"
			break
	_add_clip_to_sequence({"kind": kind}, track_id, beat)


func _add_clip_to_sequence(payload: Dictionary, track_id: String, beat: int) -> void:
	_push_undo_snapshot()
	var seq := _get_current_sequence()
	var kind := String(payload.get("kind", "say"))
	var overrides: Dictionary = payload.get("params", {})
	var clip := TimelineData.make_clip(kind, track_id, beat, overrides)
	seq["clips"].append(clip)
	current_beat = beat
	selected_clip_id = String(clip["id"])
	_mark_dirty("Added %s at %ds" % [kind.replace("_", " "), beat])
	_refresh_all()


func _on_inspector_clip_changed(_clip_id: String) -> void:
	_mark_dirty()
	_timeline.set_sequence(_get_current_sequence(), current_beat, selected_clip_id)
	_refresh_stage()
	_refresh_scene_flow(false)


func _on_timeline_clip_modified(_clip_id: String) -> void:
	_mark_dirty()
	var clip := _find_clip_by_id(selected_clip_id)
	if not clip.is_empty():
		_inspector.inspect_clip(clip)
	_refresh_stage()
	_refresh_scene_flow(false)


func _duplicate_clip(clip_id: String) -> void:
	var orig := _find_clip_by_id(clip_id)
	if orig.is_empty():
		return
	_push_undo_snapshot()
	var copy := orig.duplicate(true)
	copy["id"] = TimelineData.generate_clip_id()
	copy["beat"] = int(orig.get("beat", 0)) + 1
	_get_current_sequence()["clips"].append(copy)
	selected_clip_id = String(copy["id"])
	current_beat = int(copy["beat"])
	_mark_dirty("Duplicated clip to %ds" % current_beat)
	_refresh_all()


func _delete_clip(clip_id: String) -> void:
	var clips: Array = _get_current_sequence().get("clips", [])
	var found := false
	for i in range(clips.size()):
		if String(clips[i].get("id", "")) == clip_id:
			_push_undo_snapshot()
			clips.remove_at(i)
			found = true
			break
	if not found:
		return
	if selected_clip_id == clip_id:
		selected_clip_id = ""
	_mark_dirty("Deleted clip")
	_refresh_all()


func _on_canvas_character_moved(char_name: String, new_pos: Vector2) -> void:
	_push_undo_snapshot()
	var seq := _get_current_sequence()
	var target_clip := _find_char_clip_at_beat(seq, char_name, current_beat, ["move_char", "show_char"])
	if target_clip.is_empty():
		var tid := TimelineData.find_default_track_for_kind(seq, "move_char")
		target_clip = TimelineData.make_clip("move_char", tid, current_beat, {
			"character": char_name,
			"x": new_pos.x,
			"y": new_pos.y,
			"duration_ms": 600,
			"easing": "EASE_IN_OUT_CUBIC",
		})
		seq["clips"].append(target_clip)
	else:
		target_clip["params"]["x"] = new_pos.x
		target_clip["params"]["y"] = new_pos.y

	selected_clip_id = String(target_clip["id"])
	_mark_dirty("Moved %s -> (%d, %d) at %ds" % [char_name, int(new_pos.x), int(new_pos.y), current_beat])
	_refresh_all()


func _on_canvas_character_scaled(char_name: String, new_scale: float) -> void:
	_push_undo_snapshot()
	var seq := _get_current_sequence()
	var target_clip := _find_char_clip_at_beat(seq, char_name, current_beat, ["scale_char", "show_char"])
	if target_clip.is_empty():
		var tid := TimelineData.find_default_track_for_kind(seq, "scale_char")
		target_clip = TimelineData.make_clip("scale_char", tid, current_beat, {
			"character": char_name,
			"scale": new_scale,
			"duration_ms": 400,
			"easing": "EASE_OUT_CUBIC",
		})
		seq["clips"].append(target_clip)
	else:
		target_clip["params"]["scale"] = new_scale

	selected_clip_id = String(target_clip["id"])
	_mark_dirty("Scaled %s -> x%.2f at %ds" % [char_name, new_scale, current_beat])
	_refresh_all()


func _on_canvas_dialog_moved(new_pos: Vector2) -> void:
	_push_undo_snapshot()
	var seq := _get_current_sequence()
	var target_clip: Dictionary = {}
	for c in seq.get("clips", []):
		if int(c.get("beat", -1)) == current_beat and String(c.get("kind", "")) == "dialog_slide":
			target_clip = c
			break
	if target_clip.is_empty():
		var tid := TimelineData.find_default_track_for_kind(seq, "dialog_slide")
		target_clip = TimelineData.make_clip("dialog_slide", tid, current_beat, {"x": new_pos.x, "y": new_pos.y, "duration_ms": 600, "easing": "EASE_OUT_CUBIC"})
		seq["clips"].append(target_clip)
	else:
		target_clip["params"]["x"] = new_pos.x
		target_clip["params"]["y"] = new_pos.y

	selected_clip_id = String(target_clip["id"])
	_mark_dirty("Dialogue Box -> (%d, %d) at %ds" % [int(new_pos.x), int(new_pos.y), current_beat])
	_refresh_all()


func _find_char_clip_at_beat(seq: Dictionary, char_name: String, beat: int, kinds: Array[String]) -> Dictionary:
	for k in kinds:
		for c in seq.get("clips", []):
			if int(c.get("beat", -1)) == beat and String(c.get("kind", "")) == k:
				if String(c.get("params", {}).get("character", "")) == char_name:
					return c
	return {}


# --- Beat & Sequence Management ---

func _insert_beat_at(target_beat: int) -> void:
	_push_undo_snapshot()
	for c in _get_current_sequence().get("clips", []):
		if int(c.get("beat", 0)) >= target_beat:
			c["beat"] = int(c["beat"]) + 1
	current_beat = target_beat
	_mark_dirty("Inserted blank 1s at %ds" % target_beat)
	_refresh_all()


func _remove_beat_at(target_beat: int) -> void:
	_push_undo_snapshot()
	var clips: Array = _get_current_sequence().get("clips", [])
	for i in range(clips.size() - 1, -1, -1):
		var b := int(clips[i].get("beat", 0))
		if b == target_beat:
			clips.remove_at(i)
		elif b > target_beat:
			clips[i]["beat"] = b - 1
	selected_clip_id = ""
	_mark_dirty("Removed 1s at %ds" % target_beat)
	_refresh_all()


func _on_file_menu_id(id: int) -> void:
	match id:
		0: _new_project()
		1: _open_file_dialog("open")
		2: _save_project(false)
		3: _open_file_dialog("save")
		4: _export_dialog.open_for_project(project)
		5: _open_asset_import_dialog("backgrounds")
		6: _open_asset_import_dialog("characters")
		7: _open_asset_import_dialog("audio")
		8: _open_asset_import_dialog("shaders")
		9: _open_asset_import_dialog("videos")


func _build_asset_import_bar(parent: VBoxContainer) -> void:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", StudioTheme.make_box(StudioTheme.COL_DARK_1, 4, StudioTheme.COL_BORDER, 1, Vector4(6, 6, 6, 6)))
	parent.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 5)
	card.add_child(vb)

	var hdr := Label.new()
	hdr.text = "ADD ASSETS (OR DRAG FILES HERE)"
	hdr.add_theme_font_size_override("font_size", 10)
	hdr.add_theme_color_override("font_color", StudioTheme.COL_TEXT_DIM)
	vb.add_child(hdr)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	vb.add_child(grid)

	for spec in [
		["+ BG", "Import background image(s) (PNG/JPG/WEBP)", "backgrounds"],
		["+ Char", "Import character sprite(s) (PNG/JPG/WEBP)", "characters"],
		["+ Audio", "Import music or SFX (WAV/OGG/MP3)", "audio"],
		["+ Image", "Import CG / overlay image (PNG/JPG/WEBP)", "images"],
		["+ Video", "Import video clip (.ogv Ogg Theora)", "videos"],
		["+ Shader", "Import custom Godot .gdshader file", "shaders"],
	]:
		var b := Button.new()
		b.text = String(spec[0])
		b.tooltip_text = String(spec[1])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 11)
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var cat: String = String(spec[2])
		b.pressed.connect(func(): _open_asset_import_dialog(cat))
		grid.add_child(b)

	var util_row := HBoxContainer.new()
	util_row.add_theme_constant_override("separation", 4)
	vb.add_child(util_row)

	var open_btn := Button.new()
	open_btn.text = "Open Folder"
	open_btn.tooltip_text = "Open assets/ folder in file explorer"
	open_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	open_btn.add_theme_font_size_override("font_size", 11)
	open_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	open_btn.pressed.connect(func(): OS.shell_open(ProjectSettings.globalize_path("res://assets")))
	util_row.add_child(open_btn)

	var ref_btn := Button.new()
	ref_btn.text = "Refresh"
	ref_btn.tooltip_text = "Rescan assets/ folder for newly added files"
	ref_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ref_btn.add_theme_font_size_override("font_size", 11)
	ref_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	ref_btn.pressed.connect(func():
		_scan_assets(true, false)
		_status_label.text = "Rescanned assets/ folder"
	)
	util_row.add_child(ref_btn)


func _open_asset_import_dialog(category: String) -> void:
	_asset_import_category = category
	match category:
		"audio":
			_asset_import_dialog.title = "Import Audio (BGM / SFX)"
			_asset_import_dialog.filters = PackedStringArray(["*.wav, *.ogg, *.mp3 ; Audio Files"])
		"shaders":
			_asset_import_dialog.title = "Import Custom Shader (.gdshader)"
			_asset_import_dialog.filters = PackedStringArray(["*.gdshader ; Godot CanvasItem Shaders"])
		"videos":
			_asset_import_dialog.title = "Import Video (.ogv Ogg Theora)"
			_asset_import_dialog.filters = PackedStringArray(["*.ogv ; Ogg Theora Video (Godot Native)"])
		"characters":
			_asset_import_dialog.title = "Import Character Sprite(s)"
			_asset_import_dialog.filters = PackedStringArray(["*.png, *.jpg, *.jpeg, *.webp ; Image Files"])
		"images":
			_asset_import_dialog.title = "Import Wallpaper / Image(s)"
			_asset_import_dialog.filters = PackedStringArray(["*.png, *.jpg, *.jpeg, *.webp ; Image Files"])
		_:
			_asset_import_dialog.title = "Import Background Image(s)"
			_asset_import_dialog.filters = PackedStringArray(["*.png, *.jpg, *.jpeg, *.webp ; Image Files"])
	_asset_import_dialog.popup_centered(Vector2i(760, 480))


func _on_asset_files_selected(paths: PackedStringArray) -> void:
	_import_asset_files(paths, _asset_import_category)


func _on_os_files_dropped(files: PackedStringArray) -> void:
	var audio_files := PackedStringArray()
	var img_files := PackedStringArray()
	var shader_files := PackedStringArray()
	var video_files := PackedStringArray()
	for p in files:
		var ext := p.get_extension().to_lower()
		if ext in ["wav", "ogg", "mp3"]:
			audio_files.append(p)
		elif ext in ["png", "jpg", "jpeg", "webp"]:
			img_files.append(p)
		elif ext == "gdshader":
			shader_files.append(p)
		elif ext == "ogv":
			video_files.append(p)
		elif ext == "json":
			var loaded := TimelineData.load_from_file(p)
			if not loaded.is_empty():
				project = loaded
				project_path = p
				_load_project_into_ui("")
				_status_label.text = "Opened %s" % p.get_file()
	if not audio_files.is_empty():
		_import_asset_files(audio_files, "audio")
	if not shader_files.is_empty():
		_import_asset_files(shader_files, "shaders")
	if not video_files.is_empty():
		_import_asset_files(video_files, "videos")
	if not img_files.is_empty():
		_pending_dropped_images = img_files
		_drop_import_dialog.popup_centered(Vector2i(360, 190))


func _import_asset_files(paths: PackedStringArray, category: String) -> int:
	if paths.is_empty():
		return 0
	var target_res_dir := "res://assets/backgrounds"
	match category:
		"characters": target_res_dir = "res://assets/characters"
		"audio": target_res_dir = "res://assets/audio/music"
		"images": target_res_dir = "res://assets/images"
		"videos": target_res_dir = "res://assets/videos"
		"shaders": target_res_dir = "res://assets/shaders"
	var target_abs_dir := ProjectSettings.globalize_path(target_res_dir)
	DirAccess.make_dir_recursive_absolute(target_abs_dir)

	var imported := 0
	for src in paths:
		if not FileAccess.file_exists(src):
			continue
		var fname := src.get_file()
		var dest := target_abs_dir.path_join(fname)
		if src.replace("\\", "/") != dest.replace("\\", "/"):
			if DirAccess.copy_absolute(src, dest) == OK:
				imported += 1
		else:
			imported += 1

	_scan_assets(false, true)
	if is_instance_valid(_status_label):
		_status_label.text = "Imported %d file(s) into %s" % [imported, target_res_dir]
	return imported


func _on_scene_menu_id(id: int) -> void:
	match id:
		0: _prompt_rename_sequence()
		1: _duplicate_current_sequence()
		2: _prompt_delete_sequence()
		3: _set_start_sequence(current_seq_name)


func _switch_to_scene(scene_name: String) -> void:
	var seqs: Dictionary = project.get("sequences", {})
	if scene_name.is_empty() or not seqs.has(scene_name):
		return
	if _auto_preview_playing:
		_toggle_auto_preview(false)
	current_seq_name = scene_name
	current_beat = 0
	selected_clip_id = ""
	_refresh_sequence_dropdown()
	_refresh_all()


func _set_start_sequence(scene_name: String) -> void:
	var seqs: Dictionary = project.get("sequences", {})
	if not seqs.has(scene_name) or String(project.get("start_sequence", "")) == scene_name:
		return
	_push_undo_snapshot()
	project["start_sequence"] = scene_name
	_mark_dirty("Set '%s' as Start Scene" % scene_name)
	_refresh_all()


func _create_named_sequence(scene_name: String) -> void:
	var sname := scene_name.strip_edges().replace(" ", "_")
	if sname.is_empty():
		return
	var seqs: Dictionary = project.get("sequences", {})
	if seqs.has(sname):
		_switch_to_scene(sname)
		return
	_push_undo_snapshot()
	seqs[sname] = TimelineData.create_empty_sequence()
	current_seq_name = sname
	current_beat = 0
	selected_clip_id = ""
	_refresh_sequence_dropdown()
	_mark_dirty("Created missing scene '%s'" % sname)
	_refresh_all()


func _on_scene_flow_connect_scenes(from_scene: String, to_scene: String, mode: String) -> void:
	var seqs: Dictionary = project.get("sequences", {})
	if not seqs.has(from_scene) or not seqs.has(to_scene):
		return
	_push_undo_snapshot()
	var seq: Dictionary = seqs[from_scene]
	var clips: Array = seq.get("clips", [])
	var created_id := ""
	var target_beat := 0

	if mode == "choice":
		# Append option to existing choice clip in from_scene if one exists; otherwise create a new choice clip
		var existing_choice: Dictionary = {}
		for i in range(clips.size() - 1, -1, -1):
			if String(clips[i].get("kind", "")) == "choice":
				existing_choice = clips[i]
				break
		if not existing_choice.is_empty():
			var opts: Array = existing_choice["params"].get("options", [])
			opts.append({"label": "Go to " + to_scene, "target": to_scene})
			existing_choice["params"]["options"] = opts
			created_id = String(existing_choice["id"])
			target_beat = int(existing_choice.get("beat", 0))
		else:
			target_beat = 0 if clips.is_empty() else (_get_last_populated_beat(seq) + 1)
			var tid := TimelineData.find_default_track_for_kind(seq, "choice")
			var clip := TimelineData.make_clip("choice", tid, target_beat, {
				"options": [{"label": "Go to " + to_scene, "target": to_scene}],
			})
			clips.append(clip)
			created_id = String(clip["id"])
	else:
		target_beat = 0 if clips.is_empty() else (_get_last_populated_beat(seq) + 1)
		var tid := TimelineData.find_default_track_for_kind(seq, "jump")
		var clip := TimelineData.make_clip("jump", tid, target_beat, {"target": to_scene})
		clips.append(clip)
		created_id = String(clip["id"])

	current_seq_name = from_scene
	current_beat = target_beat
	selected_clip_id = created_id
	_refresh_sequence_dropdown()
	_mark_dirty("Connected '%s' -> '%s' (%s)" % [from_scene, to_scene, mode])
	_refresh_all()


func _on_scene_flow_edge_selected(scene_name: String, clip_id: String, beat: int) -> void:
	var seqs: Dictionary = project.get("sequences", {})
	if not seqs.has(scene_name):
		return
	if _auto_preview_playing:
		_toggle_auto_preview(false)
	current_seq_name = scene_name
	current_beat = maxi(0, beat)
	selected_clip_id = clip_id
	_refresh_sequence_dropdown()
	_refresh_all()
	_status_label.text = "Inspecting link clip in '%s' at %ds" % [scene_name, current_beat]


func _on_scene_flow_node_moved(scene_name: String, pos: Vector2) -> void:
	_push_undo_snapshot()
	if not project.has("graph_layout") or not (project["graph_layout"] is Dictionary):
		project["graph_layout"] = {}
	project["graph_layout"][scene_name] = [pos.x, pos.y]
	_mark_dirty("Moved '%s' on Scene Flow" % scene_name)


func _on_scene_flow_auto_layout() -> void:
	if project.has("graph_layout"):
		_push_undo_snapshot()
		project.erase("graph_layout")
		_mark_dirty("Reset Scene Flow to Auto Layout")
	_refresh_scene_flow(true)


func _on_sequence_selected(idx: int) -> void:
	_switch_to_scene(_seq_dropdown.get_item_text(idx))


func _prompt_new_sequence() -> void:
	_new_seq_input.text = "scene_%d" % (project.get("sequences", {}).size() + 1)
	_new_seq_dialog.popup_centered(Vector2i(340, 120))
	_new_seq_input.grab_focus()
	_new_seq_input.select_all()


func _create_new_sequence() -> void:
	var sname := _new_seq_input.text.strip_edges().replace(" ", "_")
	if sname.is_empty():
		return
	_push_undo_snapshot()
	var seqs: Dictionary = project["sequences"]
	if not seqs.has(sname):
		seqs[sname] = TimelineData.create_empty_sequence()
	current_seq_name = sname
	current_beat = 0
	selected_clip_id = ""
	_refresh_sequence_dropdown()
	_mark_dirty("Created scene '%s'" % sname)
	_refresh_all()


func _prompt_rename_sequence() -> void:
	_rename_seq_input.text = current_seq_name
	_rename_seq_dialog.popup_centered(Vector2i(340, 120))
	_rename_seq_input.grab_focus()
	_rename_seq_input.select_all()


func _rename_current_sequence() -> void:
	var new_name := _rename_seq_input.text.strip_edges().replace(" ", "_")
	var seqs: Dictionary = project.get("sequences", {})
	if new_name.is_empty() or new_name == current_seq_name or seqs.has(new_name):
		return
	_push_undo_snapshot()
	var old_name := current_seq_name
	seqs[new_name] = seqs[old_name]
	seqs.erase(old_name)
	var updated_refs := SceneGraph.rename_scene_references(project, old_name, new_name)
	current_seq_name = new_name
	_refresh_sequence_dropdown()
	_mark_dirty("Renamed scene '%s' -> '%s'%s" % [old_name, new_name, " (updated %d link(s))" % updated_refs if updated_refs > 0 else ""])
	_refresh_all()


func _duplicate_current_sequence() -> void:
	var seqs: Dictionary = project.get("sequences", {})
	if not seqs.has(current_seq_name):
		return
	_push_undo_snapshot()
	var copy_name := current_seq_name + "_copy"
	var idx := 2
	while seqs.has(copy_name):
		copy_name = "%s_copy%d" % [current_seq_name, idx]
		idx += 1
	seqs[copy_name] = (seqs[current_seq_name] as Dictionary).duplicate(true)
	current_seq_name = copy_name
	current_beat = 0
	selected_clip_id = ""
	_refresh_sequence_dropdown()
	_mark_dirty("Duplicated scene as '%s'" % copy_name)
	_refresh_all()


func _prompt_delete_sequence() -> void:
	var seqs: Dictionary = project.get("sequences", {})
	if seqs.size() <= 1:
		_status_label.text = "Cannot delete the only remaining scene."
		return
	_del_seq_dialog.dialog_text = "Delete scene '%s' and all of its clips?" % current_seq_name
	_del_seq_dialog.popup_centered(Vector2i(360, 125))


func _delete_current_sequence() -> void:
	var seqs: Dictionary = project.get("sequences", {})
	if seqs.size() <= 1 or not seqs.has(current_seq_name):
		return
	_push_undo_snapshot()
	var deleted_name := current_seq_name
	seqs.erase(deleted_name)
	if project.has("graph_layout") and project["graph_layout"] is Dictionary:
		(project["graph_layout"] as Dictionary).erase(deleted_name)
	var next_name := String(seqs.keys()[0])
	if String(project.get("start_sequence", "")) == deleted_name:
		project["start_sequence"] = next_name
	current_seq_name = next_name
	current_beat = 0
	selected_clip_id = ""
	_refresh_sequence_dropdown()
	_mark_dirty("Deleted scene '%s'" % deleted_name)
	_refresh_all()


func _prompt_new_track() -> void:
	_new_track_input.text = ""
	_new_track_dialog.popup_centered(Vector2i(340, 120))
	_new_track_input.grab_focus()


func _create_new_char_track() -> void:
	var cname := _new_track_input.text.strip_edges()
	if cname.is_empty():
		return
	_push_undo_snapshot()
	var seq := _get_current_sequence()
	var tid := "char_" + cname.to_lower().replace(" ", "_")
	seq["tracks"].insert(1, {
		"id": tid,
		"name": cname,
		"type": "character",
		"color": "#f472b6",
	})
	_mark_dirty("Added character track '%s'" % cname)
	_refresh_all()


# --- File I/O & Play Mode ---

func _new_project() -> void:
	project = TimelineData.create_empty_project("New Visual Novel")
	project_path = "user://new_story.vntl.json"
	_load_project_into_ui("intro")
	_status_label.text = "Created new empty Visual Novel project"


func _open_file_dialog(mode: String) -> void:
	_file_dialog_mode = mode
	_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE if mode == "open" else FileDialog.FILE_MODE_SAVE_FILE
	_file_dialog.current_dir = ProjectSettings.globalize_path("res://timelines")
	_file_dialog.popup_centered(Vector2i(760, 480))


func _on_file_dialog_selected(path: String) -> void:
	if _file_dialog_mode == "open":
		var res := TimelineData.load_from_file_validated(path)
		if bool(res.get("ok", false)):
			project = res["project"]
			project_path = path
			_load_project_into_ui("")
			var warns: Array = res.get("warnings", [])
			_status_label.text = "Loaded %s%s" % [path.get_file(), " (%d warning(s))" % warns.size() if not warns.is_empty() else ""]
		else:
			var errs: Array = res.get("errors", ["Unknown error"])
			_status_label.text = "Failed to open %s: %s" % [path.get_file(), String(errs[0])]
	elif _file_dialog_mode == "save":
		project_path = path if path.ends_with(".json") else path + ".vntl.json"
		_save_project(false)


func _save_project(silent: bool) -> void:
	if TimelineData.save_to_file(project, project_path):
		dirty = false
		_update_save_indicator()
		if not silent:
			_status_label.text = "Saved -> %s" % project_path.get_file()
	else:
		_status_label.text = "Failed to save %s" % project_path


func _toggle_auto_preview(enabled: bool) -> void:
	if _auto_preview_playing == enabled:
		return
	_auto_preview_playing = enabled
	_auto_preview_timer = 0.0
	var seq := _get_current_sequence()
	var max_b := TimelineEvaluator.get_max_executable_seq(seq.get("clips", []))
	if enabled:
		if seq.get("clips", []).is_empty():
			_auto_preview_playing = false
			_status_label.text = "Nothing to preview in this scene yet."
			_stage.set_transport_state(current_beat, max_b, false)
			return
		if current_beat > max_b:
			current_beat = 0
		_preview_carry_state = TimelineEvaluator.compute_scene_entry_state(project, current_seq_name, StagePreview.DEFAULT_DIALOG_POS, safe_meta_preview)
		_timeline.set_playhead(current_beat)
		_stage.set_transport_state(current_beat, max_b, true)
		_stage.play_live_beat(seq, current_beat, safe_meta_preview, true, _preview_carry_state)
		_status_label.text = "Auto Preview playing — click stage to skip/advance, Space to stop"
	else:
		_preview_carry_state = {}
		_stage.stop_live_preview()
		AudioManager.stop_music()
		_stage.set_transport_state(current_beat, _get_last_populated_beat(seq), false)
		_refresh_stage()
		_status_label.text = "Preview stopped at %.2fs" % _timeline.playhead_pos


func _on_preview_progress_changed(seq_idx: int, progress: float) -> void:
	if not _auto_preview_playing:
		return
	var pos_sec := float(seq_idx) + progress
	_timeline.set_playhead_float(pos_sec)
	var max_b := TimelineEvaluator.get_max_executable_seq(_get_current_sequence().get("clips", []))
	_stage.set_transport_time(pos_sec, float(max_b + 1), true)
	# Auto-scroll the timeline smoothly so the moving playhead bar always stays in view!
	if is_instance_valid(_tl_scroll):
		var ph_x := _timeline.get_playhead_pixel_x()
		var view_w := _tl_scroll.size.x
		var cur_scroll := float(_tl_scroll.scroll_horizontal)
		if ph_x > cur_scroll + view_w - 140.0:
			_tl_scroll.scroll_horizontal = int(ph_x - view_w + 140.0)
		elif ph_x < cur_scroll + TimelineView.HEADER_WIDTH + 20.0 and cur_scroll > 0.0:
			_tl_scroll.scroll_horizontal = maxi(0, int(ph_x - TimelineView.HEADER_WIDTH - 20.0))


func _on_preview_step_finished(finished_seq_idx: int) -> void:
	if not _auto_preview_playing or finished_seq_idx != current_beat:
		return
	var seq := _get_current_sequence()
	# Check if a Jump clip on this sequence directs us to another scene
	for c in seq.get("clips", []):
		if int(c.get("beat", 0)) == current_beat and String(c.get("kind", "")) == "jump":
			var target_scene := String(c.get("params", {}).get("target", ""))
			if not target_scene.is_empty() and project.get("sequences", {}).has(target_scene):
				_preview_jump_to_scene(target_scene)
				return

	var max_b := TimelineEvaluator.get_max_executable_seq(seq.get("clips", []))
	if current_beat < max_b:
		current_beat += 1
		_timeline.set_playhead(current_beat)
		_stage.set_transport_state(current_beat, max_b, true)
		_stage.play_live_beat(seq, current_beat, safe_meta_preview, false, _preview_carry_state)
	else:
		_toggle_auto_preview(false)


func _on_preview_choice_selected(target_scene: String) -> void:
	if not _auto_preview_playing:
		return
	if not target_scene.is_empty() and project.get("sequences", {}).has(target_scene):
		_preview_jump_to_scene(target_scene)
	else:
		_on_preview_step_finished(current_beat)


func _preview_jump_to_scene(scene_name: String) -> void:
	# Snapshot live persistent state (BG, characters, BGM, shaders, images, video, dialog pos, vars)
	# from the departing scene so editor preview carries state seamlessly just like the built game!
	var prev_seq := _get_current_sequence()
	var prev_eval := TimelineEvaluator.evaluate_state_at(prev_seq, current_beat, StagePreview.DEFAULT_DIALOG_POS, safe_meta_preview, _preview_carry_state)
	_preview_carry_state = TimelineEvaluator.extract_carryover_state(prev_eval)

	current_seq_name = scene_name
	current_beat = 0
	selected_clip_id = ""
	_refresh_sequence_dropdown()
	var seq := _get_current_sequence()
	var max_b := TimelineEvaluator.get_max_executable_seq(seq.get("clips", []))
	_timeline.set_sequence(seq, current_beat, "")
	_stage.set_transport_state(current_beat, max_b, true)
	_stage.play_live_beat(seq, current_beat, safe_meta_preview, true, _preview_carry_state)
	_status_label.text = "Auto Preview -> Scene '%s'" % scene_name


func _launch_play_mode(seq_override: String) -> void:
	_toggle_auto_preview(false)
	AudioManager.stop_music()
	_close_play_window()

	VNEngine.launched_from_studio = true
	VNEngine.playing_in_subwindow = true
	VNEngine.studio_project_data = project.duplicate(true)
	VNEngine.studio_project_path = project_path
	VNEngine.studio_start_sequence = seq_override
	VNEngine.studio_auto_start_game = not seq_override.is_empty()

	_play_window = Window.new()
	_play_window.title = String(project.get("title", "Vin Player"))
	_play_window.size = Vector2i(1280, 720)
	_play_window.content_scale_size = Vector2i(1280, 720)
	_play_window.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	_play_window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	_play_window.unresizable = false
	_play_window.transient = false
	_play_window.close_requested.connect(_close_play_window)

	var screen := get_tree().root.current_screen
	var usable := DisplayServer.screen_get_usable_rect(screen)
	_play_window.position = usable.position + (usable.size - _play_window.size) / 2

	WindowController.set_target_window(_play_window)
	get_tree().root.add_child(_play_window)

	var game_inst: Control = GAME_SCENE.instantiate()
	game_inst.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	game_inst.close_player_requested.connect(_close_play_window)
	_play_window.add_child(game_inst)
	_play_window.grab_focus()
	_status_label.text = "Launched Play Window (%s)" % (seq_override if not seq_override.is_empty() else "Title Screen")


func _close_play_window() -> void:
	if is_instance_valid(_play_window):
		VNEngine.stop_active_session()
		VNEngine.playing_in_subwindow = false
		WindowController.set_target_window(null)
		_play_window.queue_free()
		_play_window = null
		_status_label.text = "Closed Play Window — back in Vin Studio"
	else:
		VNEngine.playing_in_subwindow = false
		WindowController.set_target_window(null)
