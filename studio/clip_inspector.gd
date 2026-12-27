class_name ClipInspector
extends ScrollContainer
## Context-sensitive right-hand Inspector for Vin Studio.
## Displays a helpful Scene & Beat Overview with 1-click quick-add buttons when idle,
## and carded property editors with visual previews & beginner-friendly presets when a clip is selected.

signal clip_changed(clip_id: String)
signal clip_duplicate_requested(clip_id: String)
signal clip_delete_requested(clip_id: String)
signal quick_add_requested(payload: Dictionary)
signal project_title_changed(new_title: String)

const KIND_META := {
	"say": {"title": "Dialogue Line", "cat": "DIALOGUE", "color": "#4f86f7"},
	"narrator": {"title": "Narrator Line", "cat": "DIALOGUE", "color": "#4f86f7"},
	"choice": {"title": "Choice Menu", "cat": "DIALOGUE", "color": "#4f86f7"},
	"popup": {"title": "In-Game Popup", "cat": "DIALOGUE", "color": "#4f86f7"},
	"jump": {"title": "Jump to Scene", "cat": "FLOW", "color": "#4f86f7"},
	"wait": {"title": "Wait / Pause", "cat": "FLOW", "color": "#4f86f7"},
	"show_char": {"title": "Show Character", "cat": "CHARACTER", "color": "#f472b6"},
	"move_char": {"title": "Move Character", "cat": "CHARACTER", "color": "#f472b6"},
	"scale_char": {"title": "Scale Character", "cat": "CHARACTER", "color": "#f472b6"},
	"hide_char": {"title": "Hide Character", "cat": "CHARACTER", "color": "#f472b6"},
	"scene": {"title": "Set Background", "cat": "BACKGROUND", "color": "#34d399"},
	"show_image": {"title": "Show Image / CG", "cat": "MEDIA", "color": "#34d399"},
	"hide_image": {"title": "Hide Image / CG", "cat": "MEDIA", "color": "#34d399"},
	"play_video": {"title": "Play Video (.ogv)", "cat": "MEDIA", "color": "#34d399"},
	"stop_video": {"title": "Stop Video", "cat": "MEDIA", "color": "#34d399"},
	"dialog_slide": {"title": "Slide Dialogue Box", "cat": "STAGE UI", "color": "#34d399"},
	"dialog_reset": {"title": "Reset Dialogue Box", "cat": "STAGE UI", "color": "#34d399"},
	"set_shader": {"title": "Shader FX", "cat": "SHADER FX", "color": "#e879f9"},
	"clear_shader": {"title": "Clear Shader FX", "cat": "SHADER FX", "color": "#e879f9"},
	"window_title": {"title": "Set Window Title", "cat": "4TH WALL", "color": "#f59e0b"},
	"window_shake": {"title": "Window Shake", "cat": "4TH WALL", "color": "#f59e0b"},
	"window_slide": {"title": "Slide Game Window", "cat": "4TH WALL", "color": "#f59e0b"},
	"window_center": {"title": "Center Game Window", "cat": "4TH WALL", "color": "#f59e0b"},
	"resize_window": {"title": "Resize Game Window", "cat": "4TH WALL", "color": "#f59e0b"},
	"window_fullscreen": {"title": "Toggle Fullscreen", "cat": "4TH WALL", "color": "#f59e0b"},
	"create_sub_window": {"title": "Create Sub-Window", "cat": "MULTI-WINDOW", "color": "#fb923c"},
	"sub_window_say": {"title": "Sub-Window Dialogue", "cat": "MULTI-WINDOW", "color": "#fb923c"},
	"sub_window_move_char": {"title": "Sub-Window Character", "cat": "MULTI-WINDOW", "color": "#fb923c"},
	"close_sub_window": {"title": "Close Sub-Window", "cat": "MULTI-WINDOW", "color": "#fb923c"},
	"fake_error": {"title": "OS Error Popup", "cat": "OS FX", "color": "#ef4444"},
	"notify": {"title": "System Notification", "cat": "OS FX", "color": "#ef4444"},
	"open_web": {"title": "Open Website URL", "cat": "OS FX", "color": "#ef4444"},
	"change_wallpaper": {"title": "Change Wallpaper", "cat": "OS FX", "color": "#ef4444"},
	"restore_wallpaper": {"title": "Restore Wallpaper", "cat": "OS FX", "color": "#ef4444"},
	"force_close_window": {"title": "Force Close + Save", "cat": "OS FX", "color": "#dc2626"},
	"play_music": {"title": "Play Music (BGM)", "cat": "AUDIO", "color": "#a78bfa"},
	"stop_music": {"title": "Stop Music", "cat": "AUDIO", "color": "#a78bfa"},
	"play_sound": {"title": "Play Sound (SFX)", "cat": "AUDIO", "color": "#a78bfa"},
	"call_script": {"title": "GDScript Hook", "cat": "SCRIPT", "color": "#38bdf8"},
	"set_var": {"title": "Set Story Variable", "cat": "SCRIPT", "color": "#38bdf8"},
}

var _vbox: VBoxContainer
var _clip: Dictionary = {}
var _assets: Dictionary = {} # { backgrounds, characters, audio, sequences }
var _ctx_title: String = "Untitled Visual Novel"
var _ctx_scene: String = "intro"
var _ctx_beat: int = 0
var _ctx_beat_clip_count: int = 0
var _ctx_total_clips: int = 0


func _ready() -> void:
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_vbox = VBoxContainer.new()
	_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_vbox.add_theme_constant_override("separation", 10)
	add_child(_vbox)
	show_empty()


func set_asset_catalog(catalog: Dictionary) -> void:
	_assets = catalog


func set_overview_context(proj_title: String, scene_name: String, beat: int, beat_clips: int, total_clips: int) -> void:
	_ctx_title = proj_title
	_ctx_scene = scene_name
	_ctx_beat = beat
	_ctx_beat_clip_count = beat_clips
	_ctx_total_clips = total_clips
	if _clip.is_empty():
		show_empty()


func show_empty() -> void:
	_clip = {}
	_clear()

	# 1. Scene & Project Card
	var proj_card := _add_card("STORY & SCENE")
	_add_text_row(proj_card, "Story Title", _ctx_title, func(v: String):
		_ctx_title = v
		project_title_changed.emit(v)
	)

	var stats := Label.new()
	stats.text = "Scene: %s  •  %ds (%d clip%s here, %d total)" % [
		_ctx_scene,
		_ctx_beat,
		_ctx_beat_clip_count,
		"" if _ctx_beat_clip_count == 1 else "s",
		_ctx_total_clips,
	]
	stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stats.add_theme_font_size_override("font_size", 11)
	stats.add_theme_color_override("font_color", StudioTheme.COL_TEXT_MUTED)
	proj_card.add_child(stats)

	# 2. Quick Add at Current Time
	var qa_card := _add_card("QUICK ADD AT %ds" % _ctx_beat)
	var qa_grid := GridContainer.new()
	qa_grid.columns = 2
	qa_grid.add_theme_constant_override("h_separation", 6)
	qa_grid.add_theme_constant_override("v_separation", 6)
	qa_card.add_child(qa_grid)

	var quick_defs := [
		["Dialogue", {"kind": "say"}, "#4f86f7", "message"],
		["Character", {"kind": "show_char"}, "#f472b6", "user"],
		["Background", {"kind": "scene"}, "#34d399", "image"],
		["Choice", {"kind": "choice"}, "#a78bfa", "branch"],
	]
	for qd in quick_defs:
		var b := Button.new()
		b.text = String(qd[0])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var acc := Color.from_string(String(qd[2]), StudioTheme.COL_ACCENT)
		b.icon = StudioIcons.get_icon(String(qd[3]), 14, acc)
		var sb := StudioTheme.make_box(StudioTheme.COL_DARK_1, 3, Color(acc.r, acc.g, acc.b, 0.55), 1, Vector4(8, 5, 8, 5))
		var sb_h := StudioTheme.make_box(StudioTheme.COL_SURFACE_HOVER, 3, acc, 1, Vector4(8, 5, 8, 5))
		b.add_theme_stylebox_override("normal", sb)
		b.add_theme_stylebox_override("hover", sb_h)
		b.add_theme_stylebox_override("pressed", sb_h)
		var pl: Dictionary = qd[1]
		b.pressed.connect(func(): quick_add_requested.emit(pl))
		qa_grid.add_child(b)

	# 3. Friendly Tips Card
	var tips_card := _add_card("HOW TO EDIT")
	var tips := [
		"• Click any clip on the timeline to edit it here.",
		"• Double-click an empty timeline cell to add a clip.",
		"• Right-click any clip or cell for quick actions.",
		"• Drag characters on the preview canvas; scroll to resize.",
		"• Space = Preview  •  Ctrl+Z = Undo  •  Ctrl+S = Save",
	]
	for t in tips:
		var l := Label.new()
		l.text = t
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.add_theme_font_size_override("font_size", 11)
		l.add_theme_color_override("font_color", StudioTheme.COL_TEXT_MUTED)
		tips_card.add_child(l)


func inspect_clip(clip: Dictionary) -> void:
	_clip = clip
	_clear()
	if clip.is_empty():
		show_empty()
		return

	var kind := String(clip.get("kind", ""))
	var p: Dictionary = clip.get("params", {})
	var meta: Dictionary = KIND_META.get(kind, {"title": kind.replace("_", " ").capitalize(), "cat": "CLIP", "color": "#4f86f7"})
	var accent := Color.from_string(String(meta["color"]), StudioTheme.COL_ACCENT)

	# 1. Godot Inspector Class Header Bar
	var hdr_panel := PanelContainer.new()
	var hdr_sb := StudioTheme.make_box(StudioTheme.COL_SURFACE, 3, StudioTheme.COL_BORDER, 1, Vector4(9, 6, 9, 6))
	hdr_sb.border_width_left = 3
	hdr_sb.border_color = accent
	hdr_panel.add_theme_stylebox_override("panel", hdr_sb)
	_vbox.add_child(hdr_panel)

	var hdr_vb := VBoxContainer.new()
	hdr_vb.add_theme_constant_override("separation", 2)
	hdr_panel.add_child(hdr_vb)

	var cat_lbl := Label.new()
	cat_lbl.text = String(meta["cat"])
	cat_lbl.add_theme_font_size_override("font_size", 10)
	cat_lbl.add_theme_color_override("font_color", accent)
	hdr_vb.add_child(cat_lbl)

	var title_lbl := Label.new()
	title_lbl.text = String(meta["title"])
	title_lbl.add_theme_font_size_override("font_size", 15)
	title_lbl.add_theme_color_override("font_color", Color.WHITE)
	hdr_vb.add_child(title_lbl)

	# 2. Compact Timing Card (Sequence placement + Enter / Duration / Exit ms for EVERY block!)
	var time_card := _add_card("TIMING")
	var time_grid := GridContainer.new()
	time_grid.columns = 2
	time_grid.add_theme_constant_override("h_separation", 8)
	time_grid.add_theme_constant_override("v_separation", 4)
	time_card.add_child(time_grid)

	_add_compact_int_field(time_grid, "Start (s)", int(clip.get("beat", 0)), 0, 999, func(v: int):
		_clip["beat"] = v
		clip_changed.emit(String(_clip.get("id", "")))
	)
	_add_compact_int_field(time_grid, "Length (s)", int(clip.get("span", 1)), 1, 64, func(v: int):
		_clip["span"] = v
		clip_changed.emit(String(_clip.get("id", "")))
	)

	var ms_grid := GridContainer.new()
	ms_grid.columns = 3
	ms_grid.add_theme_constant_override("h_separation", 6)
	ms_grid.add_theme_constant_override("v_separation", 4)
	time_card.add_child(ms_grid)

	_add_compact_int_field(ms_grid, "Enter (ms)", TimelineData.get_enter_ms(clip), 0, 30000, func(v: int):
		_clip["enter_ms"] = v
		clip_changed.emit(String(_clip.get("id", "")))
	)
	_add_compact_int_field(ms_grid, "Duration (ms)", TimelineData.get_duration_ms(clip), 0, 30000, func(v: int):
		TimelineData.set_duration_ms(_clip, v)
		clip_changed.emit(String(_clip.get("id", "")))
	)
	_add_compact_int_field(ms_grid, "Exit (ms)", TimelineData.get_exit_ms(clip), 0, 30000, func(v: int):
		_clip["exit_ms"] = v
		clip_changed.emit(String(_clip.get("id", "")))
	)

	var ms_hint := Label.new()
	ms_hint.text = "Enter: delay before start  •  Duration: anim/fade-in  •  Exit: fade-out"
	ms_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ms_hint.add_theme_font_size_override("font_size", 10)
	ms_hint.add_theme_color_override("font_color", StudioTheme.COL_TEXT_DIM)
	time_card.add_child(ms_hint)

	# 3. Context-Specific Properties Card
	var prop_card := _add_card("PROPERTIES")

	match kind:
		"say":
			_add_text_row(prop_card, "Speaker Name", String(p.get("speaker", "")), func(v: String): _set_param("speaker", v), "e.g. Sakura")
			_add_bbcode_editor(prop_card, "Dialogue Text", String(p.get("text", "")), func(v: String): _set_param("text", v))
		"narrator":
			_add_bbcode_editor(prop_card, "Narration Text", String(p.get("text", "")), func(v: String): _set_param("text", v))
		"choice":
			_add_choice_editor(prop_card, p)
		"popup":
			_add_text_row(prop_card, "Popup Title", String(p.get("title", "Notice")), func(v: String): _set_param("title", v), "e.g. Item Obtained!")
			_add_bbcode_editor(prop_card, "Message Text", String(p.get("message", "")), func(v: String): _set_param("message", v))
			_add_dropdown_or_text(prop_card, "Accent Style", String(p.get("style", "info")), ["info", "success", "warning", "error"], func(v: String): _set_param("style", v))
			_add_bool_row(prop_card, "Wait for Player Click (Blocking)", bool(p.get("blocking", true)), func(v: bool):
				_set_param("blocking", v)
				inspect_clip(_clip)
			)
			if bool(p.get("blocking", true)):
				_add_text_row(prop_card, "Button Label", String(p.get("button_text", "OK")), func(v: String): _set_param("button_text", v), "OK")
			else:
				_add_info(prop_card, "Non-blocking toast: auto-hides after Timing → Duration (ms), or 3200ms if 0.")
			var img_opts: Array = [""]
			for im in _assets.get("images", []):
				img_opts.append(im)
			for bg in _assets.get("backgrounds", []):
				if not img_opts.has(bg):
					img_opts.append(bg)
			var pop_img := String(p.get("image", ""))
			if not pop_img.is_empty():
				_add_texture_preview(prop_card, AssetLoader.load_image(pop_img), 84)
			_add_dropdown_or_text(prop_card, "Optional Image (blank = none)", pop_img, img_opts, func(v: String):
				_set_param("image", v)
				inspect_clip(_clip)
			)
		"jump":
			_add_dropdown_or_text(prop_card, "Target Scene", String(p.get("target", "")), _assets.get("sequences", []), func(v: String): _set_param("target", v))
		"wait":
			_add_info(prop_card, "Pauses for Timing → Duration (ms) before advancing.")

		"show_char":
			var preview := _add_texture_preview(prop_card, AssetLoader.load_character(String(p.get("image", ""))), 108)
			_add_text_row(prop_card, "Character Name", String(p.get("character", "Sakura")), func(v: String): _set_param("character", v))
			_add_dropdown_or_text(prop_card, "Sprite / Expression", String(p.get("image", "")), _assets.get("characters", []), func(v: String):
				_set_param("image", v)
				if is_instance_valid(preview):
					preview.texture = AssetLoader.load_character(v)
			)
			var keep_pos := (float(p.get("x", -1.0)) == -1.0 and float(p.get("y", -1.0)) == -1.0)
			_add_bool_row(prop_card, "Keep Current Position", keep_pos, func(keep: bool):
				if keep:
					_set_param("x", -1.0)
					_set_param("y", -1.0)
				else:
					_set_param("x", 100.0)
					_set_param("y", 50.0)
				inspect_clip(_clip)
			)
			if not keep_pos:
				var pos_controls := _add_xy_and_presets(prop_card, float(p.get("x", 100.0)), float(p.get("y", 50.0)), func(nx: float, ny: float):
					_set_param("x", nx)
					_set_param("y", ny)
				)
				var _unused := pos_controls
			var keep_scale := (float(p.get("scale", -1.0)) <= 0.0)
			_add_bool_row(prop_card, "Keep Current Scale", keep_scale, func(keep: bool):
				if keep:
					_set_param("scale", -1.0)
				else:
					_set_param("scale", 0.8)
				inspect_clip(_clip)
			)
			if not keep_scale:
				var sc_sb := _add_float_row(prop_card, "Scale", float(p.get("scale", 0.8)), 0.1, 3.0, 0.05, func(v: float): _set_param("scale", v))
				_add_scale_presets(prop_card, sc_sb, func(sc: float): _set_param("scale", sc))

		"move_char":
			_add_text_row(prop_card, "Character Name", String(p.get("character", "Sakura")), func(v: String): _set_param("character", v))
			_add_xy_and_presets(prop_card, float(p.get("x", 400.0)), float(p.get("y", 50.0)), func(nx: float, ny: float):
				_set_param("x", nx)
				_set_param("y", ny)
			)
			_add_dropdown_or_text(prop_card, "Motion Curve", String(p.get("easing", "EASE_IN_OUT_CUBIC")), TimelineData.EASING_LIST, func(v: String): _set_param("easing", v))

		"scale_char":
			_add_text_row(prop_card, "Character Name", String(p.get("character", "Sakura")), func(v: String): _set_param("character", v))
			var sc_sb2 := _add_float_row(prop_card, "Target Scale", float(p.get("scale", 1.1)), 0.1, 3.0, 0.05, func(v: float): _set_param("scale", v))
			_add_scale_presets(prop_card, sc_sb2, func(sc: float): _set_param("scale", sc))
			_add_dropdown_or_text(prop_card, "Motion Curve", String(p.get("easing", "EASE_OUT_ELASTIC")), TimelineData.EASING_LIST, func(v: String): _set_param("easing", v))

		"hide_char":
			_add_text_row(prop_card, "Character Name", String(p.get("character", "Sakura")), func(v: String): _set_param("character", v))

		"scene":
			var bg_prev := _add_texture_preview(prop_card, AssetLoader.load_background(String(p.get("background", "council"))), 96)
			_add_dropdown_or_text(prop_card, "Background Image", String(p.get("background", "council")), _assets.get("backgrounds", []), func(v: String):
				_set_param("background", v)
				if is_instance_valid(bg_prev):
					bg_prev.texture = AssetLoader.load_background(v)
			)

		"show_image":
			var all_imgs: Array = []
			for im in _assets.get("images", []):
				all_imgs.append(im)
			for bg in _assets.get("backgrounds", []):
				if not all_imgs.has(bg):
					all_imgs.append(bg)
			for ch in _assets.get("characters", []):
				if not all_imgs.has(ch):
					all_imgs.append(ch)
			var im_prev := _add_texture_preview(prop_card, AssetLoader.load_image(String(p.get("image", ""))), 104)
			_add_text_row(prop_card, "Image Slot ID", String(p.get("id", "cg_1")), func(v: String): _set_param("id", v), "e.g. cg_1")
			_add_dropdown_or_text(prop_card, "Image / CG Asset", String(p.get("image", "")), all_imgs, func(v: String):
				_set_param("image", v)
				if is_instance_valid(im_prev):
					im_prev.texture = AssetLoader.load_image(v)
			)
			var cur_fit := String(p.get("fit", "center"))
			_add_dropdown_or_text(prop_card, "Layout / Fit Mode", cur_fit, ["center", "fullscreen", "custom"], func(v: String):
				_set_param("fit", v)
				inspect_clip(_clip)
			)
			_add_dropdown_or_text(prop_card, "Stage Layer", String(p.get("layer", "below_dialogue")), ["below_dialogue", "above_dialogue"], func(v: String): _set_param("layer", v))
			if cur_fit != "fullscreen":
				var im_sc := _add_float_row(prop_card, "Scale", float(p.get("scale", 0.75)), 0.1, 3.0, 0.05, func(v: float): _set_param("scale", v))
				_add_scale_presets(prop_card, im_sc, func(sc: float): _set_param("scale", sc))
			if cur_fit == "custom":
				_add_float_row(prop_card, "Center X", float(p.get("x", 640.0)), -400.0, 1680.0, 5.0, func(v: float): _set_param("x", v))
				_add_float_row(prop_card, "Center Y", float(p.get("y", 320.0)), -400.0, 1120.0, 5.0, func(v: float): _set_param("y", v))
			_add_info(prop_card, "Tip: Stretch Length (s) > 1 on the timeline to auto-hide this image when its span ends.")

		"hide_image":
			_add_text_row(prop_card, "Image Slot ID (or 'all')", String(p.get("id", "cg_1")), func(v: String): _set_param("id", v), "cg_1 or all")
			_add_info(prop_card, "Fades out over Timing → Duration (ms) and removes the overlay image.")

		"play_video":
			_add_dropdown_or_text(prop_card, "Video File (.ogv)", String(p.get("video", "")), _assets.get("videos", []), func(v: String): _set_param("video", v))
			_add_dropdown_or_text(prop_card, "Stage Layer", String(p.get("layer", "above_dialogue")), ["above_dialogue", "below_dialogue"], func(v: String): _set_param("layer", v))
			_add_dropdown_or_text(prop_card, "Fit Mode", String(p.get("fit", "contain")), ["contain", "cover"], func(v: String): _set_param("fit", v))
			_add_float_row(prop_card, "Volume (0..1)", float(p.get("volume", 1.0)), 0.0, 1.0, 0.05, func(v: float): _set_param("volume", v))
			_add_bool_row(prop_card, "Loop Video", bool(p.get("loop", false)), func(v: bool): _set_param("loop", v))
			_add_bool_row(prop_card, "Wait Until Finished", bool(p.get("wait_until_finished", true)), func(v: bool): _set_param("wait_until_finished", v))
			_add_bool_row(prop_card, "Allow Click/Space Skip", bool(p.get("allow_skip", true)), func(v: bool): _set_param("allow_skip", v))
			_add_info(prop_card, "Import .ogv (Ogg Theora) videos into assets/videos/. Uncheck 'Wait Until Finished' + enable 'Loop' for background videos.")

		"stop_video":
			_add_info(prop_card, "Stops and hides any currently playing video.")

		"dialog_slide":
			_add_float_row(prop_card, "Target X", float(p.get("x", 100.0)), -400.0, 1400.0, 5.0, func(v: float): _set_param("x", v))
			_add_float_row(prop_card, "Target Y", float(p.get("y", 100.0)), -400.0, 900.0, 5.0, func(v: float): _set_param("y", v))
			_add_dropdown_or_text(prop_card, "Motion Curve", String(p.get("easing", "EASE_OUT_CUBIC")), TimelineData.EASING_LIST, func(v: String): _set_param("easing", v))
		"dialog_reset":
			_add_info(prop_card, "Resets the dialogue box back to its default bottom position.")

		"set_shader":
			_build_set_shader_inspector(prop_card, p)

		"clear_shader":
			_build_clear_shader_inspector(prop_card, p)

		"window_title":
			_add_text_row(prop_card, "Window Title", String(p.get("title", "")), func(v: String): _set_param("title", v))
		"window_shake":
			_add_int_row(prop_card, "Intensity (px)", int(p.get("intensity", 14)), 1, 100, func(v: int): _set_param("intensity", v))
		"window_slide":
			_add_int_row(prop_card, "Screen X", int(p.get("x", 120)), -2000, 4000, func(v: int): _set_param("x", v))
			_add_int_row(prop_card, "Screen Y", int(p.get("y", 100)), -2000, 4000, func(v: int): _set_param("y", v))
			_add_dropdown_or_text(prop_card, "Motion Curve", String(p.get("easing", "EASE_IN_OUT_CUBIC")), TimelineData.EASING_LIST, func(v: String): _set_param("easing", v))
		"window_center":
			_add_dropdown_or_text(prop_card, "Motion Curve", String(p.get("easing", "EASE_OUT_BOUNCE")), TimelineData.EASING_LIST, func(v: String): _set_param("easing", v))
		"resize_window":
			var w_sb := _add_int_row(prop_card, "Width", int(p.get("width", 1280)), 320, 3840, func(v: int): _set_param("width", v))
			var h_sb := _add_int_row(prop_card, "Height", int(p.get("height", 720)), 240, 2160, func(v: int): _set_param("height", v))
			var res_row := HFlowContainer.new()
			res_row.add_theme_constant_override("h_separation", 4)
			res_row.add_theme_constant_override("v_separation", 4)
			for rp in [["1280×720", 1280, 720], ["960×540", 960, 540], ["640×360", 640, 360]]:
				var rb := Button.new()
				rb.text = String(rp[0])
				rb.add_theme_font_size_override("font_size", 11)
				var rw: int = rp[1]
				var rh: int = rp[2]
				rb.pressed.connect(func():
					w_sb.value = rw
					h_sb.value = rh
				)
				res_row.add_child(rb)
			prop_card.add_child(res_row)
			_add_bool_row(prop_card, "Keep Centered", bool(p.get("centered", true)), func(v: bool): _set_param("centered", v))
			_add_dropdown_or_text(prop_card, "Motion Curve", String(p.get("easing", "EASE_IN_OUT_CUBIC")), TimelineData.EASING_LIST, func(v: String): _set_param("easing", v))
		"window_fullscreen":
			_add_bool_row(prop_card, "Fullscreen Mode", bool(p.get("enabled", true)), func(v: bool): _set_param("enabled", v))

		"create_sub_window":
			_add_text_row(prop_card, "Sub-Window ID", String(p.get("id", "clone_win")), func(v: String): _set_param("id", v))
			_add_text_row(prop_card, "Window Title", String(p.get("title", "Clone")), func(v: String): _set_param("title", v))
			_add_int_row(prop_card, "Width", int(p.get("width", 640)), 240, 2000, func(v: int): _set_param("width", v))
			_add_int_row(prop_card, "Height", int(p.get("height", 360)), 180, 1500, func(v: int): _set_param("height", v))
			_add_int_row(prop_card, "Screen X", int(p.get("x", 40)), -2000, 4000, func(v: int): _set_param("x", v))
			_add_int_row(prop_card, "Screen Y", int(p.get("y", 60)), -2000, 4000, func(v: int): _set_param("y", v))
			_add_dropdown_or_text(prop_card, "Background", String(p.get("bg", "council")), _assets.get("backgrounds", []), func(v: String): _set_param("bg", v))
			_add_text_row(prop_card, "Character Name", String(p.get("char_name", "Clone")), func(v: String): _set_param("char_name", v))
			_add_dropdown_or_text(prop_card, "Character Sprite", String(p.get("char_image", "demo_girl_happy")), _assets.get("characters", []), func(v: String): _set_param("char_image", v))
		"sub_window_say":
			_add_text_row(prop_card, "Sub-Window ID", String(p.get("id", "clone_win")), func(v: String): _set_param("id", v))
			_add_text_row(prop_card, "Speaker", String(p.get("speaker", "Clone")), func(v: String): _set_param("speaker", v))
			_add_bbcode_editor(prop_card, "Dialogue Text", String(p.get("text", "")), func(v: String): _set_param("text", v))
		"sub_window_move_char":
			_add_text_row(prop_card, "Sub-Window ID", String(p.get("id", "clone_win")), func(v: String): _set_param("id", v))
			_add_text_row(prop_card, "Character Name", String(p.get("char_name", "Clone")), func(v: String): _set_param("char_name", v))
			_add_dropdown_or_text(prop_card, "Character Sprite", String(p.get("char_image", "demo_girl_smug")), _assets.get("characters", []), func(v: String): _set_param("char_image", v))
			_add_float_row(prop_card, "Pos X", float(p.get("x", 300.0)), -400.0, 1200.0, 5.0, func(v: float): _set_param("x", v))
			_add_float_row(prop_card, "Pos Y", float(p.get("y", 10.0)), -400.0, 800.0, 5.0, func(v: float): _set_param("y", v))
		"close_sub_window":
			_add_text_row(prop_card, "Sub-Window ID", String(p.get("id", "clone_win")), func(v: String): _set_param("id", v))

		"fake_error", "notify":
			_add_text_row(prop_card, "Title", String(p.get("title", "")), func(v: String): _set_param("title", v))
			_add_multiline_row(prop_card, "Message", String(p.get("message", "")), func(v: String): _set_param("message", v))
		"open_web":
			_add_text_row(prop_card, "Website URL", String(p.get("url", "")), func(v: String): _set_param("url", v))
		"change_wallpaper":
			_add_text_row(prop_card, "Image Path", String(p.get("image", "res://assets/images/Windows10.png")), func(v: String): _set_param("image", v))
		"restore_wallpaper":
			_add_info(prop_card, "Restores the player's original desktop wallpaper.")
		"force_close_window":
			_add_info(prop_card, "Auto-saves progress to the secret shutdown slot and closes the game. Reopening resumes on the next sequence!")

		"play_music":
			_add_dropdown_or_text(prop_card, "Music Track", String(p.get("track", "Beautiful Day")), _assets.get("audio", []), func(v: String): _set_param("track", v))
			_add_bool_row(prop_card, "Loop Continuously", bool(p.get("loop", true)), func(v: bool): _set_param("loop", v))
			_add_audio_preview_bar(prop_card, func() -> String: return String(_clip.get("params", {}).get("track", "")))
		"stop_music":
			_add_info(prop_card, "Stops the currently playing background music.")
		"play_sound":
			_add_dropdown_or_text(prop_card, "Sound Effect", String(p.get("sound", "")), _assets.get("audio", []), func(v: String): _set_param("sound", v))
			_add_audio_preview_bar(prop_card, func() -> String: return String(_clip.get("params", {}).get("sound", "")))

		"call_script":
			_add_text_row(prop_card, "Script Path", String(p.get("script_path", "res://stories/custom_hooks.gd")), func(v: String): _set_param("script_path", v))
			_add_text_row(prop_card, "Method Name", String(p.get("method", "example_hook")), func(v: String): _set_param("method", v))
			_add_text_row(prop_card, "Argument", String(p.get("arg", "")), func(v: String): _set_param("arg", v))
			_add_info(prop_card, "Signature: func method(vn: TimelineRunner, state: Dictionary, arg: String) -> String")
		"set_var":
			_add_text_row(prop_card, "Variable Key", String(p.get("key", "")), func(v: String): _set_param("key", v))
			_add_text_row(prop_card, "Value", String(p.get("value", "")), func(v: String): _set_param("value", v))

	# 4. Clip Actions Footer
	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 8)
	_vbox.add_child(btn_row)

	var dup_btn := Button.new()
	dup_btn.text = "Duplicate"
	dup_btn.icon = StudioIcons.get_icon("copy", 13, StudioTheme.COL_TEXT)
	dup_btn.tooltip_text = "Duplicate this clip +1s later (Ctrl+D)"
	dup_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dup_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	dup_btn.pressed.connect(func(): clip_duplicate_requested.emit(String(_clip.get("id", ""))))
	btn_row.add_child(dup_btn)

	var del_btn := Button.new()
	del_btn.text = "Delete"
	del_btn.icon = StudioIcons.get_icon("trash", 13, Color(1.0, 0.72, 0.74, 1.0))
	del_btn.tooltip_text = "Delete this clip (Delete)"
	del_btn.theme_type_variation = &"DangerButton"
	del_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	del_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	del_btn.pressed.connect(func(): clip_delete_requested.emit(String(_clip.get("id", ""))))
	btn_row.add_child(del_btn)


func _set_param(key: String, value: Variant) -> void:
	if not _clip.has("params"):
		_clip["params"] = {}
	_clip["params"][key] = value
	clip_changed.emit(String(_clip.get("id", "")))


func _clear() -> void:
	for c in _vbox.get_children():
		c.queue_free()


func _build_set_shader_inspector(parent: VBoxContainer, p: Dictionary) -> void:
	var cur_shader := String(p.get("shader", "glitch"))
	var all_sh := ShaderLibrary.list_all_shaders()

	# 1. Shader selector dropdown
	var sh_lbl := Label.new()
	sh_lbl.text = "Shader Effect"
	sh_lbl.add_theme_font_size_override("font_size", 11)
	sh_lbl.add_theme_color_override("font_color", StudioTheme.COL_TEXT_MUTED)
	parent.add_child(sh_lbl)

	var sh_opt := OptionButton.new()
	sh_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sh_opt.clip_text = true
	var sel_idx := 0
	var ids: Array[String] = []
	for i in range(all_sh.size()):
		var item: Dictionary = all_sh[i]
		var sid := String(item["id"])
		ids.append(sid)
		sh_opt.add_item(String(item["label"]))
		if sid == cur_shader:
			sel_idx = i
	if not ids.has(cur_shader) and not cur_shader.is_empty():
		ids.append(cur_shader)
		sh_opt.add_item(cur_shader)
		sel_idx = ids.size() - 1
	if sh_opt.item_count > 0:
		sh_opt.select(sel_idx)
	sh_opt.item_selected.connect(func(idx: int):
		var picked := ids[idx]
		_clip["params"]["shader"] = picked
		_clip["params"]["uniforms"] = {}
		clip_changed.emit(String(_clip.get("id", "")))
		inspect_clip(_clip)
	)
	parent.add_child(sh_opt)

	# 2. Target picker (Screen / Background / Character)
	var cur_target := String(p.get("target", "screen"))
	var tgt_lbl := Label.new()
	tgt_lbl.text = "Apply Target"
	tgt_lbl.add_theme_font_size_override("font_size", 11)
	tgt_lbl.add_theme_color_override("font_color", StudioTheme.COL_TEXT_MUTED)
	parent.add_child(tgt_lbl)

	var tgt_opt := OptionButton.new()
	tgt_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var tgt_keys := ["screen", "background", "character"]
	var tgt_labels := ["Screen (Full Stage)", "Background Only", "Character Sprite"]
	for i in range(tgt_keys.size()):
		tgt_opt.add_item(tgt_labels[i])
		if tgt_keys[i] == cur_target:
			tgt_opt.select(i)
	tgt_opt.item_selected.connect(func(idx: int):
		_set_param("target", tgt_keys[idx])
		inspect_clip(_clip)
	)
	parent.add_child(tgt_opt)

	if cur_target == "character":
		_add_text_row(parent, "Character Name", String(p.get("character", "Sakura")), func(v: String): _set_param("character", v))

	# 3. Intensity slider with live % readout
	var cur_int := clampf(float(p.get("intensity", 0.65)), 0.0, 1.0)
	_add_slider_row(parent, "Intensity", cur_int, 0.0, 1.0, 0.01, func(v: float): _set_param("intensity", v), true)

	_add_dropdown_or_text(parent, "Fade-In Curve", String(p.get("easing", "EASE_OUT_CUBIC")), TimelineData.EASING_LIST, func(v: String): _set_param("easing", v))

	# 4. Dynamic Shader Uniforms card (works for ALL presets + custom .gdshader files!)
	var schema := ShaderLibrary.get_shader_params_schema(cur_shader)
	if not schema.is_empty():
		var u_card := _add_card("SHADER PARAMETERS")
		if not p.has("uniforms") or not (p["uniforms"] is Dictionary):
			p["uniforms"] = {}
		var udict: Dictionary = p["uniforms"]
		for spec in schema:
			var uname := String(spec["name"])
			var ulabel := String(spec["label"])
			var utype := String(spec.get("type", "float"))
			match utype:
				"float":
					var mn := float(spec.get("min", 0.0))
					var mx := float(spec.get("max", 1.0))
					var st := float(spec.get("step", 0.05))
					var cur_v := float(udict.get(uname, spec.get("default", 0.5)))
					var cap_name := uname
					_add_slider_row(u_card, ulabel, cur_v, mn, mx, st, func(v: float): _set_shader_uniform(cap_name, v), false)
				"int":
					var mn_i := int(spec.get("min", 0))
					var mx_i := int(spec.get("max", 100))
					var cur_vi := int(udict.get(uname, spec.get("default", 0)))
					var cap_name_i := uname
					_add_int_row(u_card, ulabel, cur_vi, mn_i, mx_i, func(v: int): _set_shader_uniform(cap_name_i, v))
				"bool":
					var cur_vb := bool(udict.get(uname, spec.get("default", false)))
					var cap_name_b := uname
					_add_bool_row(u_card, ulabel, cur_vb, func(v: bool): _set_shader_uniform(cap_name_b, v))
				"color":
					var cur_hex := String(udict.get(uname, spec.get("default", "#ffffff")))
					var cap_name_c := uname
					_add_color_row(u_card, ulabel, Color.from_string(cur_hex, Color.WHITE), func(col: Color): _set_shader_uniform(cap_name_c, "#" + col.to_html(false)))

	_add_info(parent, "Tip: Stretch this clip's Length (s) on the timeline to auto-clear the shader when the clip ends.")


func _build_clear_shader_inspector(parent: VBoxContainer, p: Dictionary) -> void:
	var cur_target := String(p.get("target", "screen"))
	var tgt_lbl := Label.new()
	tgt_lbl.text = "Clear Target"
	tgt_lbl.add_theme_font_size_override("font_size", 11)
	tgt_lbl.add_theme_color_override("font_color", StudioTheme.COL_TEXT_MUTED)
	parent.add_child(tgt_lbl)

	var tgt_opt := OptionButton.new()
	tgt_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var tgt_keys := ["screen", "background", "character", "all"]
	var tgt_labels := ["Screen Post-FX", "Background Shader", "Character Shader", "All Active Shaders"]
	for i in range(tgt_keys.size()):
		tgt_opt.add_item(tgt_labels[i])
		if tgt_keys[i] == cur_target:
			tgt_opt.select(i)
	tgt_opt.item_selected.connect(func(idx: int):
		_set_param("target", tgt_keys[idx])
		inspect_clip(_clip)
	)
	parent.add_child(tgt_opt)

	if cur_target == "character":
		_add_text_row(parent, "Character Name", String(p.get("character", "Sakura")), func(v: String): _set_param("character", v))
	_add_info(parent, "Fades out and removes the active shader on the selected target (uses Duration ms for fade-out).")


func _set_shader_uniform(uname: String, val: Variant) -> void:
	if _clip.is_empty():
		return
	if not _clip["params"].has("uniforms") or not (_clip["params"]["uniforms"] is Dictionary):
		_clip["params"]["uniforms"] = {}
	_clip["params"]["uniforms"][uname] = val
	clip_changed.emit(String(_clip.get("id", "")))


func _add_slider_row(parent: VBoxContainer, label_text: String, val: float, mn: float, mx: float, step: float, cb: Callable, as_percent: bool = false) -> void:
	var top := HBoxContainer.new()
	var lbl := Label.new()
	lbl.text = label_text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", StudioTheme.COL_TEXT_MUTED)
	top.add_child(lbl)

	var val_lbl := Label.new()
	val_lbl.text = ("%d%%" % int(round(val * 100.0))) if as_percent else ("%.2f" % val)
	val_lbl.add_theme_font_size_override("font_size", 11)
	val_lbl.add_theme_color_override("font_color", StudioTheme.COL_ACCENT)
	top.add_child(val_lbl)
	parent.add_child(top)

	var sl := HSlider.new()
	sl.min_value = mn
	sl.max_value = mx
	sl.step = step
	sl.value = clampf(val, mn, mx)
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.value_changed.connect(func(v: float):
		val_lbl.text = ("%d%%" % int(round(v * 100.0))) if as_percent else ("%.2f" % v)
		cb.call(v)
	)
	parent.add_child(sl)


func _add_color_row(parent: VBoxContainer, label_text: String, col: Color, cb: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var lbl := Label.new()
	lbl.text = label_text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", StudioTheme.COL_TEXT_MUTED)
	row.add_child(lbl)

	var cp := ColorPickerButton.new()
	cp.color = col
	cp.edit_alpha = false
	cp.custom_minimum_size = Vector2(56, 24)
	cp.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	cp.color_changed.connect(cb)
	row.add_child(cp)
	parent.add_child(row)


func _add_card(section_title: String) -> VBoxContainer:
	var wrap := VBoxContainer.new()
	wrap.add_theme_constant_override("separation", 0)
	_vbox.add_child(wrap)

	# Classic Godot Inspector Category Header Strip
	var hdr_bar := PanelContainer.new()
	var hsb := StyleBoxFlat.new()
	hsb.bg_color = StudioTheme.COL_SURFACE
	hsb.corner_radius_top_left = 3
	hsb.corner_radius_top_right = 3
	hsb.content_margin_left = 8
	hsb.content_margin_right = 8
	hsb.content_margin_top = 4
	hsb.content_margin_bottom = 4
	hdr_bar.add_theme_stylebox_override("panel", hsb)
	wrap.add_child(hdr_bar)

	var hdr := Label.new()
	hdr.text = section_title
	hdr.add_theme_font_size_override("font_size", 11)
	hdr.add_theme_color_override("font_color", StudioTheme.COL_TEXT)
	hdr_bar.add_child(hdr)

	var body := PanelContainer.new()
	var bsb := StyleBoxFlat.new()
	bsb.bg_color = StudioTheme.COL_DARK_2
	bsb.border_width_left = 1
	bsb.border_width_right = 1
	bsb.border_width_bottom = 1
	bsb.border_color = StudioTheme.COL_BORDER
	bsb.corner_radius_bottom_left = 3
	bsb.corner_radius_bottom_right = 3
	bsb.content_margin_left = 8
	bsb.content_margin_right = 8
	bsb.content_margin_top = 7
	bsb.content_margin_bottom = 8
	body.add_theme_stylebox_override("panel", bsb)
	wrap.add_child(body)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	body.add_child(vb)
	return vb


func _add_info(parent: VBoxContainer, txt: String) -> void:
	var lbl := Label.new()
	lbl.text = txt
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", StudioTheme.COL_TEXT_MUTED)
	parent.add_child(lbl)


func _add_texture_preview(parent: VBoxContainer, tex: Texture2D, height_px: int) -> TextureRect:
	var frame := PanelContainer.new()
	frame.custom_minimum_size = Vector2(0, height_px)
	frame.add_theme_stylebox_override("panel", StudioTheme.make_box(StudioTheme.COL_DARK_3, 3, StudioTheme.COL_BORDER, 1, Vector4(4, 4, 4, 4)))
	parent.add_child(frame)

	var tr := TextureRect.new()
	tr.texture = tex
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	tr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tr.size_flags_vertical = Control.SIZE_EXPAND_FILL
	frame.add_child(tr)
	return tr


func _add_xy_and_presets(parent: VBoxContainer, x_val: float, y_val: float, on_both: Callable) -> Array:
	var x_sb := _add_float_row(parent, "Position X", x_val, -1000.0, 2200.0, 5.0, func(v: float): _set_param("x", v))
	var y_sb := _add_float_row(parent, "Position Y", y_val, -1000.0, 1500.0, 5.0, func(v: float): _set_param("y", v))

	var plbl := Label.new()
	plbl.text = "Quick Placement"
	plbl.add_theme_font_size_override("font_size", 11)
	plbl.add_theme_color_override("font_color", StudioTheme.COL_TEXT_MUTED)
	parent.add_child(plbl)

	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 4)
	row.add_theme_constant_override("v_separation", 4)
	for preset in [
		["Off-L", -350.0, 50.0],
		["Left", 100.0, 50.0],
		["Center", 440.0, 50.0],
		["Right", 760.0, 50.0],
		["Off-R", 1320.0, 50.0],
	]:
		var b := Button.new()
		b.text = String(preset[0])
		b.add_theme_font_size_override("font_size", 11)
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var px: float = preset[1]
		var py: float = preset[2]
		b.pressed.connect(func():
			x_sb.set_value_no_signal(px)
			y_sb.set_value_no_signal(py)
			on_both.call(px, py)
		)
		row.add_child(b)
	parent.add_child(row)
	return [x_sb, y_sb]


func _add_scale_presets(parent: VBoxContainer, sc_sb: SpinBox, on_set: Callable) -> void:
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 4)
	row.add_theme_constant_override("v_separation", 4)
	for pair in [["Small 0.6x", 0.6], ["Normal 0.8x", 0.8], ["Large 1.0x", 1.0], ["Close 1.2x", 1.2]]:
		var b := Button.new()
		b.text = String(pair[0])
		b.add_theme_font_size_override("font_size", 11)
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var sv: float = pair[1]
		b.pressed.connect(func():
			sc_sb.set_value_no_signal(sv)
			on_set.call(sv)
		)
		row.add_child(b)
	parent.add_child(row)


func _add_audio_preview_bar(parent: VBoxContainer, track_getter: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)

	var play_b := Button.new()
	play_b.text = "Listen"
	play_b.icon = StudioIcons.get_icon("play", 13, Color.WHITE)
	play_b.theme_type_variation = &"AccentButton"
	play_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	play_b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	play_b.pressed.connect(func():
		var tname := String(track_getter.call())
		if not tname.is_empty():
			AudioManager.play_music(tname, false)
	)
	row.add_child(play_b)

	var stop_b := Button.new()
	stop_b.text = "Stop"
	stop_b.icon = StudioIcons.get_icon("stop", 12, StudioTheme.COL_TEXT)
	stop_b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	stop_b.pressed.connect(func(): AudioManager.stop_music())
	row.add_child(stop_b)


func _add_text_row(parent: VBoxContainer, label_text: String, val: String, on_change: Callable, placeholder: String = "") -> void:
	var lbl := Label.new()
	lbl.text = label_text
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", StudioTheme.COL_TEXT_MUTED)
	parent.add_child(lbl)
	var le := LineEdit.new()
	le.text = val
	le.placeholder_text = placeholder
	le.text_changed.connect(on_change)
	parent.add_child(le)


func _add_multiline_row(parent: VBoxContainer, label_text: String, val: String, on_change: Callable) -> void:
	var lbl := Label.new()
	lbl.text = label_text
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", StudioTheme.COL_TEXT_MUTED)
	parent.add_child(lbl)
	var te := TextEdit.new()
	te.text = val
	te.custom_minimum_size = Vector2(0, 84)
	te.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	te.text_changed.connect(func(): on_change.call(te.text))
	parent.add_child(te)


func _add_bbcode_editor(parent: VBoxContainer, label_text: String, val: String, on_change: Callable) -> void:
	var lbl := Label.new()
	lbl.text = label_text + "  (supports BBCode effects)"
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", StudioTheme.COL_TEXT_MUTED)
	parent.add_child(lbl)

	var te := TextEdit.new()
	te.text = val
	te.custom_minimum_size = Vector2(0, 102)
	te.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	te.text_changed.connect(func(): on_change.call(te.text))

	# Wrapping quick-format toolbar
	var tag_flow := HFlowContainer.new()
	tag_flow.add_theme_constant_override("h_separation", 4)
	tag_flow.add_theme_constant_override("v_separation", 4)
	for pair in [
		["B", "[b]", "[/b]", "Bold text"],
		["I", "[i]", "[/i]", "Italic text"],
		["Shake", "[shake rate=20.0 level=7]", "[/shake]", "Shaking text effect"],
		["Wave", "[wave amp=30.0 freq=6.0]", "[/wave]", "Wavy text effect"],
		["Gold", "[color=#ffd166]", "[/color]", "Gold highlight color"],
		["Rainbow", "[rainbow]", "[/rainbow]", "Rainbow animated text"],
	]:
		var b := Button.new()
		b.text = String(pair[0])
		b.tooltip_text = String(pair[3])
		b.add_theme_font_size_override("font_size", 11)
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var open_tag: String = pair[1]
		var close_tag: String = pair[2]
		b.pressed.connect(func():
			var sel := te.get_selected_text()
			if sel.is_empty():
				te.insert_text_at_caret(open_tag + "text" + close_tag)
			else:
				te.insert_text_at_caret(open_tag + sel + close_tag)
			on_change.call(te.text)
		)
		tag_flow.add_child(b)
	parent.add_child(tag_flow)
	parent.add_child(te)


func _add_compact_int_field(grid: GridContainer, label_text: String, val: int, min_v: int, max_v: int, on_change: Callable) -> SpinBox:
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 3)
	var lbl := Label.new()
	lbl.text = label_text
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", StudioTheme.COL_TEXT_MUTED)
	vb.add_child(lbl)
	var sb := SpinBox.new()
	sb.min_value = min_v
	sb.max_value = max_v
	sb.step = 1
	sb.value = val
	sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sb.value_changed.connect(func(v: float): on_change.call(int(v)))
	vb.add_child(sb)
	grid.add_child(vb)
	return sb


func _add_int_row(parent: VBoxContainer, label_text: String, val: int, min_v: int, max_v: int, on_change: Callable) -> SpinBox:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var lbl := Label.new()
	lbl.text = label_text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", StudioTheme.COL_TEXT_MUTED)
	row.add_child(lbl)
	var sb := SpinBox.new()
	sb.min_value = min_v
	sb.max_value = max_v
	sb.step = 1
	sb.value = val
	sb.custom_minimum_size = Vector2(104, 0)
	sb.value_changed.connect(func(v: float): on_change.call(int(v)))
	row.add_child(sb)
	parent.add_child(row)
	return sb


func _add_float_row(parent: VBoxContainer, label_text: String, val: float, min_v: float, max_v: float, step_v: float, on_change: Callable) -> SpinBox:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var lbl := Label.new()
	lbl.text = label_text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", StudioTheme.COL_TEXT_MUTED)
	row.add_child(lbl)
	var sb := SpinBox.new()
	sb.min_value = min_v
	sb.max_value = max_v
	sb.step = step_v
	sb.value = val
	sb.custom_minimum_size = Vector2(104, 0)
	sb.value_changed.connect(func(v: float): on_change.call(v))
	row.add_child(sb)
	parent.add_child(row)
	return sb


func _add_bool_row(parent: VBoxContainer, label_text: String, val: bool, on_change: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var lbl := Label.new()
	lbl.text = label_text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", StudioTheme.COL_TEXT_MUTED)
	row.add_child(lbl)
	var cb := CheckButton.new()
	cb.button_pressed = val
	cb.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	cb.toggled.connect(on_change)
	row.add_child(cb)
	parent.add_child(row)


func _add_dropdown_or_text(parent: VBoxContainer, label_text: String, current_val: String, options: Array, on_change: Callable) -> void:
	var lbl := Label.new()
	lbl.text = label_text
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", StudioTheme.COL_TEXT_MUTED)
	parent.add_child(lbl)
	if options.is_empty():
		var le := LineEdit.new()
		le.text = current_val
		le.text_changed.connect(on_change)
		parent.add_child(le)
		return
	var ob := OptionButton.new()
	ob.clip_text = true
	ob.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var sel_idx := -1
	for i in range(options.size()):
		var item := String(options[i])
		ob.add_item(item)
		if item == current_val:
			sel_idx = i
	if sel_idx < 0 and not current_val.is_empty():
		ob.add_item(current_val)
		sel_idx = ob.item_count - 1
	if sel_idx >= 0:
		ob.select(sel_idx)
	ob.item_selected.connect(func(idx: int): on_change.call(ob.get_item_text(idx)))
	parent.add_child(ob)


func _add_choice_editor(parent: VBoxContainer, p: Dictionary) -> void:
	var opts: Array = p.get("options", [])
	var seqs: Array = _assets.get("sequences", [])

	for i in range(opts.size()):
		var opt: Dictionary = opts[i]
		var opt_card := StudioTheme.make_card_panel(StudioTheme.COL_DARK_1, 3, Vector4(7, 6, 7, 6))
		parent.add_child(opt_card)

		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 5)
		opt_card.add_child(box)

		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 5)
		var num := Label.new()
		num.text = "#%d" % (i + 1)
		num.add_theme_font_size_override("font_size", 11)
		num.add_theme_color_override("font_color", StudioTheme.COL_ACCENT)
		top.add_child(num)

		var le := LineEdit.new()
		le.text = String(opt.get("label", ""))
		le.placeholder_text = "Choice button text..."
		le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var idx := i
		le.text_changed.connect(func(v: String):
			opts[idx]["label"] = v
			clip_changed.emit(String(_clip.get("id", "")))
		)
		top.add_child(le)

		var rm := Button.new()
		rm.text = ""
		rm.icon = StudioIcons.get_icon("close", 13, Color(1.0, 0.72, 0.74, 1.0))
		rm.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		rm.custom_minimum_size = Vector2(28, 0)
		rm.tooltip_text = "Remove option"
		rm.theme_type_variation = &"DangerButton"
		rm.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		rm.pressed.connect(func():
			opts.remove_at(idx)
			clip_changed.emit(String(_clip.get("id", "")))
			inspect_clip(_clip)
		)
		top.add_child(rm)
		box.add_child(top)

		var target_row := HBoxContainer.new()
		target_row.add_theme_constant_override("separation", 6)
		var arrow := Label.new()
		arrow.text = "Go to:"
		arrow.add_theme_font_size_override("font_size", 11)
		arrow.add_theme_color_override("font_color", StudioTheme.COL_TEXT_DIM)
		target_row.add_child(arrow)

		var target_ob := OptionButton.new()
		target_ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		target_ob.clip_text = true
		target_ob.add_item("(stay in current scene)")
		var cur_target := String(opt.get("target", ""))
		var found := 0
		for s_i in range(seqs.size()):
			var sname := String(seqs[s_i])
			target_ob.add_item(sname)
			if sname == cur_target:
				found = s_i + 1
		target_ob.select(found)
		target_ob.item_selected.connect(func(sel: int):
			opts[idx]["target"] = "" if sel == 0 else target_ob.get_item_text(sel)
			clip_changed.emit(String(_clip.get("id", "")))
		)
		target_row.add_child(target_ob)
		box.add_child(target_row)

	var add_btn := Button.new()
	add_btn.text = "Add Choice Option"
	add_btn.icon = StudioIcons.get_icon("plus", 13, Color.WHITE)
	add_btn.theme_type_variation = &"AccentButton"
	add_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	add_btn.pressed.connect(func():
		opts.append({"label": "New Choice", "target": ""})
		p["options"] = opts
		clip_changed.emit(String(_clip.get("id", "")))
		inspect_clip(_clip)
	)
	parent.add_child(add_btn)
