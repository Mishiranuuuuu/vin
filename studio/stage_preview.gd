class_name StagePreview
extends Control
## Interactive 1280x720 Live Stage Preview for Vin Studio.
## Evaluates a timeline sequence up to `beat`, renders BG/Characters/Dialogue/Choices/Meta badges,
## provides hover/drag visual overlays with center snap guides, and includes an integrated
## playback transport bar directly beneath the 16:9 viewport.

signal character_moved_on_canvas(char_name: String, new_pos: Vector2)
signal character_scaled_on_canvas(char_name: String, new_scale: float)
signal dialog_moved_on_canvas(new_pos: Vector2)
signal step_first_requested
signal step_prev_requested
signal step_next_requested
signal toggle_preview_requested
signal preview_choice_selected(target_scene: String)
signal preview_step_finished(seq_index: int)
signal preview_progress_changed(seq_index: int, progress: float)

const BASE_W := 1280.0
const BASE_H := 720.0
const BASE_CHAR_HEIGHT := 500.0
const BASE_IMAGE_HEIGHT := 540.0
const DEFAULT_DIALOG_POS := Vector2(30.0, 515.0)
const DEFAULT_DIALOG_SIZE := Vector2(1220.0, 185.0)
const THEME_RES := preload("res://assets/themes/visualbean_theme.tres")

var _aspect: AspectRatioContainer
var _frame: Control
var _stage_root: Control
var _bg_rect: TextureRect
var _char_layer: Control
var _image_layer_below: Control
var _image_layer_above: Control
var _video_layer: Control
var _video_bg: ColorRect
var _video_aspect: AspectRatioContainer
var _video_player: VideoStreamPlayer
var _video_badge_panel: PanelContainer
var _video_badge_label: Label
var _popup_layer: Control
var _popup_dimmer: ColorRect
var _popup_center: CenterContainer
var _popup_toast_anchor: MarginContainer
var _dialog_panel: PanelContainer
var _screen_shader_copy: BackBufferCopy
var _screen_shader_rect: ColorRect
var _name_label: Label
var _dialogue_text: RichTextLabel
var _continue_hint: Label
var _choice_box: VBoxContainer
var _meta_badge_box: VBoxContainer
var _empty_hint: Label
var _overlay: Control

var _hud_label: Label
var _beat_pill_label: Label
var _preview_btn: Button

var _char_nodes: Dictionary = {} # char_name -> TextureRect
var _char_state: Dictionary = {} # char_name -> {image, pos, scale}
var _image_nodes: Dictionary = {} # id -> TextureRect
var _hover_char: String = ""
var _hover_dialog: bool = false
var _dragging_char: String = ""
var _dragging_dialog: bool = false
var _drag_offset: Vector2 = Vector2.ZERO
var _snap_center_x: bool = false
var _active_beat_events: Array[String] = []
var _is_live_preview: bool = false
var _preview_typing: bool = false
var _preview_typing_progress: float = 0.0
var _preview_auto_timer: float = 0.0
var _preview_waiting_auto: bool = false
var _preview_use_auto_delay: bool = false
var _preview_waiting_choice: bool = false
var _preview_active_seq_idx: int = 0
var _preview_min_hold_sec: float = 0.0
var _preview_total_est_sec: float = 1.0
var _preview_elapsed_sec: float = 0.0
var _preview_dlg_enter_sec: float = 0.0
var _preview_dlg_pending_start: bool = false
var _preview_dlg_fade_sec: float = 0.0
var _preview_exit_sec: float = 0.0
var _preview_exiting: bool = false
var _preview_exit_timer: float = 0.0
var _preview_exit_fade_dialog: bool = false
var _preview_exit_fade_chars: Array[String] = []
var _preview_exit_fade_bg: bool = false
var _preview_exit_fade_shaders: Array[Dictionary] = []
var _preview_exit_fade_images: Array[String] = []
var _preview_tweens: Array[Tween] = []
var _preview_shake_tween: Tween = null


func _ready() -> void:
	clip_contents = true
	_build_preview_tree()


func _process(delta: float) -> void:
	if not _is_live_preview:
		return
	_preview_elapsed_sec += delta

	# Emit smooth fractional playhead progress (0.0 .. 1.0) so the timeline bar glides along!
	if not _preview_waiting_choice and _preview_total_est_sec > 0.001:
		var prog := clampf(_preview_elapsed_sec / _preview_total_est_sec, 0.0, 0.995)
		preview_progress_changed.emit(_preview_active_seq_idx, prog)

	if is_instance_valid(_video_player) and _video_player.is_playing() and is_instance_valid(_video_aspect):
		var vtex := _video_player.get_video_texture()
		if vtex != null:
			var vsz := vtex.get_size()
			if vsz.x > 0.0 and vsz.y > 0.0:
				_video_aspect.ratio = vsz.x / vsz.y

	# 1. Dialogue Enter delay phase
	if _preview_dlg_pending_start:
		if _preview_elapsed_sec >= _preview_dlg_enter_sec:
			_preview_dlg_pending_start = false
			_begin_preview_dialogue_display()
		return

	# 2. Dialogue Typewriter phase
	if _preview_typing:
		var total := _dialogue_text.get_total_character_count()
		var speed := SettingsManager.text_speed
		if speed <= 0.0 or total <= 0:
			_finish_preview_typing()
		else:
			_preview_typing_progress += speed * delta
			var shown := mini(total, int(_preview_typing_progress))
			_dialogue_text.visible_characters = shown
			if shown >= total:
				_finish_preview_typing()
	# 3. Auto-read hold phase
	elif _preview_waiting_auto and not _preview_waiting_choice:
		_preview_auto_timer += delta
		var delay := SettingsManager.auto_delay if _preview_use_auto_delay else 0.0
		if _preview_auto_timer >= delay and _preview_elapsed_sec >= _preview_min_hold_sec:
			_preview_waiting_auto = false
			if _preview_exit_sec > 0.001:
				_start_preview_exit_phase()
			else:
				preview_progress_changed.emit(_preview_active_seq_idx, 1.0)
				preview_step_finished.emit(_preview_active_seq_idx)
	# 4. Exit fade-out phase
	elif _preview_exiting:
		_preview_exit_timer += delta
		if _preview_exit_timer >= _preview_exit_sec:
			_preview_exiting = false
			preview_progress_changed.emit(_preview_active_seq_idx, 1.0)
			preview_step_finished.emit(_preview_active_seq_idx)


func _begin_preview_dialogue_display() -> void:
	_dialog_panel.visible = true
	if _preview_dlg_fade_sec > 0.001:
		_dialog_panel.modulate.a = 0.0
		var tw := create_tween()
		tw.tween_property(_dialog_panel, "modulate:a", 1.0, _preview_dlg_fade_sec)
		_preview_tweens.append(tw)
	else:
		_dialog_panel.modulate.a = 1.0

	if SettingsManager.text_speed > 0.0 and not _dialogue_text.text.is_empty():
		_dialogue_text.visible_characters = 0
		_preview_typing_progress = 0.0
		_preview_typing = true
		_continue_hint.visible = false
	else:
		_finish_preview_typing()


func _start_preview_exit_phase() -> void:
	_preview_exiting = true
	_preview_exit_timer = 0.0
	if _preview_exit_fade_dialog and _dialog_panel.visible:
		var tw := create_tween()
		tw.tween_property(_dialog_panel, "modulate:a", 0.0, _preview_exit_sec)
		_preview_tweens.append(tw)
	if _preview_exit_fade_bg and _bg_rect.texture != null:
		var tw_bg := create_tween()
		tw_bg.tween_property(_bg_rect, "modulate:a", 0.0, _preview_exit_sec)
		_preview_tweens.append(tw_bg)
	for cn in _preview_exit_fade_chars:
		if _char_nodes.has(cn):
			var node: TextureRect = _char_nodes[cn]
			var tw_c := create_tween()
			tw_c.tween_property(node, "modulate:a", 0.0, _preview_exit_sec)
			_preview_tweens.append(tw_c)
	for sh_info in _preview_exit_fade_shaders:
		var mat := _get_shader_material_for_target(String(sh_info["target"]), String(sh_info["character"]))
		if mat != null:
			var tw_sh := create_tween()
			tw_sh.tween_property(mat, "shader_parameter/intensity", 0.0, _preview_exit_sec)
			_preview_tweens.append(tw_sh)
	for img_id in _preview_exit_fade_images:
		if _image_nodes.has(img_id):
			var inode: TextureRect = _image_nodes[img_id]
			var tw_im := create_tween()
			tw_im.tween_property(inode, "modulate:a", 0.0, _preview_exit_sec)
			_preview_tweens.append(tw_im)


func _finish_preview_typing() -> void:
	_preview_typing = false
	_dialogue_text.visible_characters = -1
	if is_instance_valid(_continue_hint):
		_continue_hint.visible = _dialog_panel.visible and not _preview_waiting_choice
	_preview_auto_timer = 0.0
	_preview_waiting_auto = not _preview_waiting_choice


func stop_live_preview() -> void:
	_is_live_preview = false
	_preview_typing = false
	_preview_waiting_auto = false
	_preview_use_auto_delay = false
	_preview_waiting_choice = false
	_preview_dlg_pending_start = false
	_preview_exiting = false
	_kill_preview_tweens()
	if is_instance_valid(_stage_root):
		_stage_root.position = Vector2.ZERO
	if is_instance_valid(_bg_rect):
		_bg_rect.modulate.a = 1.0
	if is_instance_valid(_dialog_panel):
		_dialog_panel.modulate.a = 1.0
	for cn in _char_nodes.keys():
		var n: TextureRect = _char_nodes[cn]
		if is_instance_valid(n):
			n.modulate.a = 1.0
	for iid in _image_nodes.keys():
		var im_n: TextureRect = _image_nodes[iid]
		if is_instance_valid(im_n):
			im_n.modulate.a = 1.0
	if is_instance_valid(_video_player):
		_video_player.stop()
		_video_player.stream = null
	if is_instance_valid(_dialogue_text):
		_dialogue_text.visible_characters = -1
	if is_instance_valid(_continue_hint):
		_continue_hint.visible = false


func _kill_preview_tweens() -> void:
	for tw in _preview_tweens:
		if is_instance_valid(tw) and tw.is_valid():
			tw.kill()
	_preview_tweens.clear()
	if _preview_shake_tween != null and _preview_shake_tween.is_valid():
		_preview_shake_tween.kill()
		_preview_shake_tween = null


func set_transport_state(beat: int, max_beat: int, is_playing: bool) -> void:
	set_transport_time(float(beat), float(maxi(beat, max_beat) + 1), is_playing)


func set_transport_time(cur_sec: float, total_sec: float, is_playing: bool) -> void:
	if is_instance_valid(_beat_pill_label):
		_beat_pill_label.text = "%.2fs / %.1fs" % [cur_sec, maxf(cur_sec, total_sec)]
	if is_instance_valid(_preview_btn):
		_preview_btn.text = "Stop" if is_playing else "Preview"
		_preview_btn.icon = StudioIcons.get_icon("stop" if is_playing else "play", 13, StudioTheme.COL_DANGER if is_playing else StudioTheme.COL_ACCENT)
		_preview_btn.theme_type_variation = &"DangerButton" if is_playing else &"FlatToolbarButton"


func _build_preview_tree() -> void:
	var bg_pad := ColorRect.new()
	bg_pad.color = StudioTheme.COL_BG_DEEP
	bg_pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg_pad)

	var outer_vbox := VBoxContainer.new()
	outer_vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	outer_vbox.add_theme_constant_override("separation", 0)
	add_child(outer_vbox)

	# Viewport wrapper with breathing room
	var stage_margin := MarginContainer.new()
	stage_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stage_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage_margin.add_theme_constant_override("margin_left", 12)
	stage_margin.add_theme_constant_override("margin_right", 12)
	stage_margin.add_theme_constant_override("margin_top", 10)
	stage_margin.add_theme_constant_override("margin_bottom", 8)
	outer_vbox.add_child(stage_margin)

	_aspect = AspectRatioContainer.new()
	_aspect.ratio = BASE_W / BASE_H
	_aspect.stretch_mode = AspectRatioContainer.STRETCH_FIT
	_aspect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_aspect.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage_margin.add_child(_aspect)

	_frame = Control.new()
	_frame.clip_contents = true
	_frame.mouse_filter = Control.MOUSE_FILTER_STOP
	_frame.gui_input.connect(_on_canvas_gui_input)
	_frame.mouse_exited.connect(_on_canvas_mouse_exited)
	_frame.resized.connect(_update_stage_scale)
	_aspect.add_child(_frame)

	_stage_root = Control.new()
	_stage_root.theme = THEME_RES
	_stage_root.position = Vector2.ZERO
	_stage_root.size = Vector2(BASE_W, BASE_H)
	_stage_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.add_child(_stage_root)

	var backdrop := ColorRect.new()
	backdrop.color = Color(0.065, 0.072, 0.105, 1.0)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage_root.add_child(backdrop)

	_bg_rect = TextureRect.new()
	_bg_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_bg_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage_root.add_child(_bg_rect)

	_char_layer = Control.new()
	_char_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_char_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage_root.add_child(_char_layer)

	_image_layer_below = Control.new()
	_image_layer_below.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_image_layer_below.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage_root.add_child(_image_layer_below)

	_dialog_panel = PanelContainer.new()
	_dialog_panel.theme_type_variation = &"DialogPanel"
	_dialog_panel.position = DEFAULT_DIALOG_POS
	_dialog_panel.size = DEFAULT_DIALOG_SIZE
	_dialog_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage_root.add_child(_dialog_panel)

	var d_vbox := VBoxContainer.new()
	d_vbox.add_theme_constant_override("separation", 6)
	d_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dialog_panel.add_child(d_vbox)

	_name_label = Label.new()
	_name_label.theme_type_variation = &"NameLabel"
	_name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	d_vbox.add_child(_name_label)

	_dialogue_text = RichTextLabel.new()
	_dialogue_text.bbcode_enabled = true
	_dialogue_text.scroll_active = false
	_dialogue_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_dialogue_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	d_vbox.add_child(_dialogue_text)

	_continue_hint = Label.new()
	_continue_hint.text = "▼"
	_continue_hint.visible = false
	_continue_hint.size_flags_horizontal = Control.SIZE_SHRINK_END
	_continue_hint.size_flags_vertical = Control.SIZE_SHRINK_END
	_continue_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_continue_hint.add_theme_font_size_override("font_size", 16)
	_continue_hint.add_theme_color_override("font_color", Color(1.0, 0.82, 0.45, 0.92))
	_dialog_panel.add_child(_continue_hint)

	# Full-stage screen post-processing shader overlay (captures BG + Characters + Dialogue)
	_screen_shader_copy = BackBufferCopy.new()
	_screen_shader_copy.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	_stage_root.add_child(_screen_shader_copy)

	_screen_shader_rect = ColorRect.new()
	_screen_shader_rect.color = Color(1.0, 1.0, 1.0, 1.0)
	_screen_shader_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_screen_shader_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen_shader_rect.visible = false
	_stage_root.add_child(_screen_shader_rect)

	_image_layer_above = Control.new()
	_image_layer_above.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_image_layer_above.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage_root.add_child(_image_layer_above)

	_video_layer = Control.new()
	_video_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_video_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_video_layer.visible = false
	_stage_root.add_child(_video_layer)

	_video_bg = ColorRect.new()
	_video_bg.color = Color(0.03, 0.04, 0.07, 0.92)
	_video_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_video_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_video_layer.add_child(_video_bg)

	_video_aspect = AspectRatioContainer.new()
	_video_aspect.ratio = 16.0 / 9.0
	_video_aspect.stretch_mode = AspectRatioContainer.STRETCH_FIT
	_video_aspect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_video_aspect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_video_layer.add_child(_video_aspect)

	_video_player = VideoStreamPlayer.new()
	_video_player.expand = true
	_video_player.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_video_player.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_video_aspect.add_child(_video_player)

	var v_center := CenterContainer.new()
	v_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_video_layer.add_child(v_center)

	_video_badge_panel = PanelContainer.new()
	_video_badge_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vbsb := StyleBoxFlat.new()
	vbsb.bg_color = Color(0.07, 0.09, 0.14, 0.88)
	vbsb.border_width_left = 2
	vbsb.border_width_top = 2
	vbsb.border_width_right = 2
	vbsb.border_width_bottom = 2
	vbsb.border_color = Color(0.32, 0.82, 0.68, 0.9)
	vbsb.set_corner_radius_all(10)
	vbsb.content_margin_left = 24
	vbsb.content_margin_right = 24
	vbsb.content_margin_top = 16
	vbsb.content_margin_bottom = 16
	_video_badge_panel.add_theme_stylebox_override("panel", vbsb)
	v_center.add_child(_video_badge_panel)

	_video_badge_label = Label.new()
	_video_badge_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_video_badge_label.add_theme_font_size_override("font_size", 22)
	_video_badge_label.add_theme_color_override("font_color", Color(0.92, 0.96, 1.0, 1.0))
	_video_badge_panel.add_child(_video_badge_label)

	var choice_center := CenterContainer.new()
	choice_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	choice_center.offset_bottom = -200
	choice_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage_root.add_child(choice_center)

	_choice_box = VBoxContainer.new()
	_choice_box.add_theme_constant_override("separation", 10)
	_choice_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	choice_center.add_child(_choice_box)

	_popup_layer = Control.new()
	_popup_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_popup_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_popup_layer.visible = false
	_stage_root.add_child(_popup_layer)

	_popup_dimmer = ColorRect.new()
	_popup_dimmer.color = Color(0.02, 0.03, 0.06, 0.58)
	_popup_dimmer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_popup_dimmer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_popup_layer.add_child(_popup_dimmer)

	_popup_center = CenterContainer.new()
	_popup_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_popup_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_popup_layer.add_child(_popup_center)

	_popup_toast_anchor = MarginContainer.new()
	_popup_toast_anchor.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_popup_toast_anchor.add_theme_constant_override("margin_top", 44)
	_popup_toast_anchor.add_theme_constant_override("margin_left", 260)
	_popup_toast_anchor.add_theme_constant_override("margin_right", 260)
	_popup_toast_anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_popup_layer.add_child(_popup_toast_anchor)

	_meta_badge_box = VBoxContainer.new()
	_meta_badge_box.position = Vector2(18, 18)
	_meta_badge_box.add_theme_constant_override("separation", 6)
	_meta_badge_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage_root.add_child(_meta_badge_box)

	_empty_hint = Label.new()
	_empty_hint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_empty_hint.offset_left = 80.0
	_empty_hint.offset_right = -80.0
	_empty_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_empty_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_empty_hint.text = "Empty Stage\nPick a Background, Character, or Dialogue from the left panel to begin."
	_empty_hint.add_theme_font_size_override("font_size", 24)
	_empty_hint.add_theme_color_override("font_color", Color(0.68, 0.75, 0.88, 0.65))
	_empty_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_empty_hint.visible = false
	_stage_root.add_child(_empty_hint)

	# Local-space crisp frame border + direct-manipulation selection overlay
	_overlay = Control.new()
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.draw.connect(_draw_overlay)
	_frame.add_child(_overlay)

	call_deferred("_update_stage_scale")

	# Integrated Stage Transport & Hint Bar
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", StudioTheme.make_box(StudioTheme.COL_DARK_1, 0, Color(0, 0, 0, 0), 0, Vector4(8, 4, 10, 4)))
	var bar_sb := bar.get_theme_stylebox("panel") as StyleBoxFlat
	bar_sb.border_width_top = 1
	bar_sb.border_color = StudioTheme.COL_BORDER
	outer_vbox.add_child(bar)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	bar.add_child(row)

	var first_btn := _make_transport_btn("skip_back", "Jump to 0.0s (Home)", func(): step_first_requested.emit())
	var prev_btn := _make_transport_btn("chevron_left", "Step Back 1s (Left Arrow)", func(): step_prev_requested.emit())
	_preview_btn = Button.new()
	_preview_btn.text = "Preview"
	_preview_btn.icon = StudioIcons.get_icon("play", 13, StudioTheme.COL_ACCENT)
	_preview_btn.tooltip_text = "Auto-play scene preview along the timeline (Space)"
	_preview_btn.theme_type_variation = &"FlatToolbarButton"
	_preview_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_preview_btn.pressed.connect(func(): toggle_preview_requested.emit())
	var next_btn := _make_transport_btn("chevron_right", "Step Forward 1s (Right Arrow)", func(): step_next_requested.emit())

	row.add_child(first_btn)
	row.add_child(prev_btn)
	row.add_child(_preview_btn)
	row.add_child(next_btn)

	row.add_child(VSeparator.new())

	var beat_pill := PanelContainer.new()
	beat_pill.add_theme_stylebox_override("panel", StudioTheme.make_box(StudioTheme.COL_INPUT, 3, StudioTheme.COL_BORDER, 1, Vector4(8, 3, 8, 3)))
	row.add_child(beat_pill)

	_beat_pill_label = Label.new()
	_beat_pill_label.text = "0.00s / 1.0s"
	_beat_pill_label.add_theme_font_size_override("font_size", 11)
	_beat_pill_label.add_theme_color_override("font_color", StudioTheme.COL_ACCENT)
	beat_pill.add_child(_beat_pill_label)

	_hud_label = Label.new()
	_hud_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hud_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hud_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_hud_label.add_theme_font_size_override("font_size", 11)
	_hud_label.add_theme_color_override("font_color", StudioTheme.COL_TEXT_MUTED)
	_hud_label.text = "Drag characters to move • Scroll wheel to scale • Drag dialogue box"
	row.add_child(_hud_label)


func _make_transport_btn(icon_name: String, tip: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = ""
	b.icon = StudioIcons.get_icon(icon_name, 14, StudioTheme.COL_TEXT)
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.theme_type_variation = &"FlatToolbarButton"
	b.tooltip_text = tip
	b.custom_minimum_size = Vector2(28, 0)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.pressed.connect(cb)
	return b


func evaluate_sequence_at_beat(seq: Dictionary, target_beat: int, safe_meta: bool = true, initial_state: Dictionary = {}) -> void:
	stop_live_preview()
	var evaluated := TimelineEvaluator.evaluate_state_at(seq, target_beat, DEFAULT_DIALOG_POS, safe_meta, initial_state)
	_char_state = evaluated["characters"]
	_active_beat_events = evaluated["events"]
	_render_evaluated_state(
		String(evaluated["background"]),
		evaluated["dialog_pos"] as Vector2,
		String(evaluated["speaker"]),
		String(evaluated["dialogue"]),
		evaluated["choices"] as Array,
		false,
		evaluated.get("shaders", {}) as Dictionary,
		evaluated.get("images", {}) as Dictionary,
		evaluated.get("video", {}) as Dictionary,
		evaluated.get("popup", {}) as Dictionary
	)


## Plays a single sequence index inside the StagePreview just like real-game Auto-Read mode:
## smooth character/dialog tweens with easing, in-stage shake, live audio, typewriter text,
## wait delays, clickable choices, and auto-advance timing via `SettingsManager`.
func play_live_beat(seq: Dictionary, target_beat: int, safe_meta: bool = true, is_first_step: bool = false, initial_state: Dictionary = {}) -> void:
	_kill_preview_tweens()
	_stage_root.position = Vector2.ZERO
	_bg_rect.modulate.a = 1.0
	_dialog_panel.modulate.a = 1.0
	for cn in _char_nodes.keys():
		(_char_nodes[cn] as TextureRect).modulate.a = 1.0

	_is_live_preview = true
	_preview_active_seq_idx = target_beat
	_preview_elapsed_sec = 0.0
	_preview_min_hold_sec = 0.0
	_preview_total_est_sec = 1.0
	_preview_dlg_enter_sec = 0.0
	_preview_dlg_pending_start = false
	_preview_dlg_fade_sec = 0.0
	_preview_exit_sec = 0.0
	_preview_exiting = false
	_preview_exit_timer = 0.0
	_preview_exit_fade_dialog = false
	_preview_exit_fade_chars.clear()
	_preview_exit_fade_bg = false
	_preview_exit_fade_shaders.clear()
	_preview_exit_fade_images.clear()
	_preview_typing = false
	_preview_waiting_auto = false
	_preview_use_auto_delay = false
	_preview_waiting_choice = false

	# Snapshot pre-step character positions/scales and dialog position so tweens animate smoothly!
	var prev_char_pos: Dictionary = {}
	var prev_char_size: Dictionary = {}
	for cn in _char_nodes.keys():
		var n: TextureRect = _char_nodes[cn]
		prev_char_pos[cn] = n.position
		prev_char_size[cn] = n.size
	var prev_dlg_pos := _dialog_panel.position
	var prev_dialogue := _dialogue_text.text

	# Collect clips starting at target_beat for enter_ms / duration_ms / exit_ms timing & tweens
	var clips: Array = seq.get("clips", [])
	var starting_here: Array = []
	for c in clips:
		if int(c.get("beat", 0)) == target_beat:
			starting_here.append(c)
	starting_here = TimelineEvaluator.sort_clips_by_priority(starting_here)

	# Collect exit_ms for any clips whose span ends on `target_beat`
	for c in clips:
		var end_inclusive := int(c.get("beat", 0)) + TimelineEvaluator.get_clip_span(c) - 1
		if end_inclusive == target_beat:
			var ex_ms := TimelineData.get_exit_ms(c)
			if ex_ms > 0:
				var ex_sec := float(ex_ms) / 1000.0
				_preview_exit_sec = maxf(_preview_exit_sec, ex_sec)
				var ck := String(c.get("kind", ""))
				if ck in ["say", "narrator"]:
					_preview_exit_fade_dialog = true
				elif ck == "scene":
					_preview_exit_fade_bg = true
				elif ck == "show_char":
					var cn := String(c.get("params", {}).get("character", "Sakura"))
					if not _preview_exit_fade_chars.has(cn):
						_preview_exit_fade_chars.append(cn)
				elif ck == "set_shader":
					var sp: Dictionary = c.get("params", {})
					_preview_exit_fade_shaders.append({
						"target": String(sp.get("target", "screen")),
						"character": String(sp.get("character", "")),
					})
				elif ck == "show_image":
					var img_id := String(c.get("params", {}).get("id", "cg_1"))
					if not _preview_exit_fade_images.has(img_id):
						_preview_exit_fade_images.append(img_id)

	# If a show_char and move_char both start on this seq, start the tween from show_char's initial x/y!
	var show_init_pos: Dictionary = {}
	var show_init_scale: Dictionary = {}
	for c in starting_here:
		if String(c.get("kind", "")) == "show_char":
			var p: Dictionary = c.get("params", {})
			var cn := String(p.get("character", "Sakura"))
			var sx := float(p.get("x", -1.0))
			var sy := float(p.get("y", -1.0))
			if sx != -1.0 or sy != -1.0:
				show_init_pos[cn] = Vector2(sx, sy)
			var sc := float(p.get("scale", -1.0))
			if sc > 0.0:
				show_init_scale[cn] = sc

	# Evaluate canonical state at target_beat (including cross-scene carryover!)
	var evaluated := TimelineEvaluator.evaluate_state_at(seq, target_beat, DEFAULT_DIALOG_POS, safe_meta, initial_state)
	_char_state = evaluated["characters"]
	_active_beat_events = evaluated["events"]

	var bg_name := String(evaluated["background"])
	var target_dlg_pos := evaluated["dialog_pos"] as Vector2
	var speaker := String(evaluated["speaker"])
	var dialogue := String(evaluated["dialogue"])
	var choice_options := evaluated["choices"] as Array

	# Render base state first (instantiates any new character TextureRects, background, badges, shaders, images, video, popup)
	_render_evaluated_state(
		bg_name,
		target_dlg_pos,
		speaker,
		dialogue,
		choice_options,
		true,
		evaluated.get("shaders", {}) as Dictionary,
		evaluated.get("images", {}) as Dictionary,
		evaluated.get("video", {}) as Dictionary,
		evaluated.get("popup", {}) as Dictionary
	)

	# Audio playback (BGM + cutaway restore + SFX)
	var active_bgm := String(evaluated.get("bgm", ""))
	if active_bgm.is_empty():
		AudioManager.stop_music()
	else:
		AudioManager.play_music(active_bgm, true)

	var max_anim_sec := 0.0
	var has_shake := false
	var shake_enter_ms := 0
	var shake_intensity := 12
	var shake_duration_ms := 500
	var dlg_enter_ms := 0
	var dlg_dur_ms := 0

	for c in starting_here:
		var k := String(c.get("kind", ""))
		var p: Dictionary = c.get("params", {})
		var enter_ms := TimelineData.get_enter_ms(c)
		var dur_ms := TimelineData.get_duration_ms(c)
		var enter_sec := float(enter_ms) / 1000.0
		var dur_sec := float(dur_ms) / 1000.0

		match k:
			"say", "narrator":
				dlg_enter_ms = enter_ms
				dlg_dur_ms = dur_ms
			"scene":
				if enter_ms > 0 or dur_ms > 0:
					_bg_rect.modulate.a = 0.0
					var tw_bg := create_tween()
					if enter_sec > 0.0:
						tw_bg.tween_interval(enter_sec)
					if dur_sec > 0.0:
						tw_bg.tween_property(_bg_rect, "modulate:a", 1.0, dur_sec)
					else:
						tw_bg.tween_callback(func(): _bg_rect.modulate.a = 1.0)
					_preview_tweens.append(tw_bg)
					max_anim_sec = maxf(max_anim_sec, enter_sec + dur_sec)
			"show_char":
				var cn := String(p.get("character", "Sakura"))
				if _char_nodes.has(cn) and (enter_ms > 0 or dur_ms > 0):
					var node: TextureRect = _char_nodes[cn]
					node.modulate.a = 0.0
					var tw_c := create_tween()
					if enter_sec > 0.0:
						tw_c.tween_interval(enter_sec)
					if dur_sec > 0.0:
						tw_c.tween_property(node, "modulate:a", 1.0, dur_sec)
					else:
						tw_c.tween_callback(func(): node.modulate.a = 1.0)
					_preview_tweens.append(tw_c)
					max_anim_sec = maxf(max_anim_sec, enter_sec + dur_sec)
			"play_sound":
				var sfx := String(p.get("sound", ""))
				if not sfx.is_empty():
					if enter_sec > 0.0:
						var tw_s := create_tween()
						tw_s.tween_interval(enter_sec)
						tw_s.tween_callback(func(): AudioManager.play_sound(sfx))
						_preview_tweens.append(tw_s)
						max_anim_sec = maxf(max_anim_sec, enter_sec)
					else:
						AudioManager.play_sound(sfx)
			"wait":
				max_anim_sec = maxf(max_anim_sec, enter_sec + maxf(dur_sec, 0.1))
			"show_image":
				var img_id := String(p.get("id", "cg_1"))
				if _image_nodes.has(img_id) and (enter_ms > 0 or dur_ms > 0):
					var inode: TextureRect = _image_nodes[img_id]
					inode.modulate.a = 0.0
					var tw_im := create_tween()
					if enter_sec > 0.0:
						tw_im.tween_interval(enter_sec)
					if dur_sec > 0.0:
						tw_im.tween_property(inode, "modulate:a", 1.0, dur_sec)
					else:
						tw_im.tween_callback(func(): inode.modulate.a = 1.0)
					_preview_tweens.append(tw_im)
					max_anim_sec = maxf(max_anim_sec, enter_sec + dur_sec)
			"popup":
				var pop_hold := maxf(SettingsManager.auto_delay, dur_sec if dur_sec > 0.0 else 1.5)
				max_anim_sec = maxf(max_anim_sec, enter_sec + pop_hold)
			"set_shader":
				var stgt := String(p.get("target", "screen"))
				var schar := String(p.get("character", ""))
				var target_int := clampf(float(p.get("intensity", 0.65)), 0.0, 1.0)
				var ease_name := String(p.get("easing", "EASE_OUT_CUBIC"))
				var mat := _get_shader_material_for_target(stgt, schar)
				if mat != null and (enter_ms > 0 or dur_ms > 0):
					mat.set_shader_parameter("intensity", 0.0)
					var tw_sh := create_tween()
					if enter_sec > 0.0:
						tw_sh.tween_interval(enter_sec)
					if dur_sec > 0.0:
						var prop_sh := tw_sh.tween_property(mat, "shader_parameter/intensity", target_int, dur_sec)
						EasingHelper.apply_tween_easing(prop_sh, ease_name)
					else:
						tw_sh.tween_callback(func(): mat.set_shader_parameter("intensity", target_int))
					_preview_tweens.append(tw_sh)
					max_anim_sec = maxf(max_anim_sec, enter_sec + dur_sec)
			"move_char":
				var cn := String(p.get("character", "Sakura"))
				if _char_nodes.has(cn):
					var node: TextureRect = _char_nodes[cn]
					var target_pos := Vector2(float(p.get("x", 100.0)), float(p.get("y", 50.0)))
					var ease_name := String(p.get("easing", "EASE_IN_OUT_CUBIC"))
					var start_pos: Vector2 = show_init_pos.get(cn, prev_char_pos.get(cn, target_pos))
					if (dur_ms > 0 or enter_ms > 0) and start_pos != target_pos:
						node.position = start_pos
						var tw := create_tween()
						if enter_sec > 0.0:
							tw.tween_interval(enter_sec)
						if dur_sec > 0.0:
							var prop := tw.tween_property(node, "position", target_pos, dur_sec)
							EasingHelper.apply_tween_easing(prop, ease_name)
						else:
							tw.tween_callback(func(): node.position = target_pos)
						_preview_tweens.append(tw)
						max_anim_sec = maxf(max_anim_sec, enter_sec + dur_sec)
			"scale_char":
				var cn := String(p.get("character", "Sakura"))
				if _char_nodes.has(cn):
					var node: TextureRect = _char_nodes[cn]
					if node.texture != null:
						var ts := node.texture.get_size()
						var target_h := BASE_CHAR_HEIGHT * float(p.get("scale", 1.0))
						var target_sz := Vector2((ts.x / maxf(ts.y, 1.0)) * target_h, target_h)
						var ease_name := String(p.get("easing", "EASE_OUT_ELASTIC"))
						var start_sz: Vector2 = prev_char_size.get(cn, target_sz)
						if show_init_scale.has(cn):
							var sh := BASE_CHAR_HEIGHT * float(show_init_scale[cn])
							start_sz = Vector2((ts.x / maxf(ts.y, 1.0)) * sh, sh)
						if (dur_ms > 0 or enter_ms > 0) and start_sz != target_sz:
							node.size = start_sz
							var tw := create_tween()
							if enter_sec > 0.0:
								tw.tween_interval(enter_sec)
							if dur_sec > 0.0:
								var prop := tw.tween_property(node, "size", target_sz, dur_sec)
								EasingHelper.apply_tween_easing(prop, ease_name)
							else:
								tw.tween_callback(func(): node.size = target_sz)
							_preview_tweens.append(tw)
							max_anim_sec = maxf(max_anim_sec, enter_sec + dur_sec)
			"dialog_slide":
				var ease_name := String(p.get("easing", "EASE_OUT_CUBIC"))
				if (dur_ms > 0 or enter_ms > 0) and not is_first_step and prev_dlg_pos != target_dlg_pos:
					_dialog_panel.position = prev_dlg_pos
					var tw := create_tween()
					if enter_sec > 0.0:
						tw.tween_interval(enter_sec)
					if dur_sec > 0.0:
						var prop := tw.tween_property(_dialog_panel, "position", target_dlg_pos, dur_sec)
						EasingHelper.apply_tween_easing(prop, ease_name)
					else:
						tw.tween_callback(func(): _dialog_panel.position = target_dlg_pos)
					_preview_tweens.append(tw)
					max_anim_sec = maxf(max_anim_sec, enter_sec + dur_sec)
			"window_shake":
				has_shake = true
				shake_enter_ms = enter_ms
				shake_intensity = int(p.get("intensity", 14))
				shake_duration_ms = maxi(50, dur_ms if dur_ms > 0 else 500)

	# Also honor continuing spanning window_shake clips!
	if not has_shake:
		for c in clips:
			if String(c.get("kind", "")) == "window_shake" and TimelineEvaluator.is_clip_continuing_at(c, target_beat):
				var sp: Dictionary = c.get("params", {})
				has_shake = true
				shake_enter_ms = 0
				shake_intensity = int(sp.get("intensity", 14))
				shake_duration_ms = maxi(50, TimelineData.get_duration_ms(c))
				break

	if has_shake:
		_play_stage_shake(shake_intensity, shake_duration_ms, shake_enter_ms)
		max_anim_sec = maxf(max_anim_sec, float(shake_enter_ms + shake_duration_ms) / 1000.0)

	# Choices pause Auto-Read preview so the user can click a choice right inside the stage!
	if not choice_options.is_empty():
		_preview_waiting_choice = true
		_dialogue_text.visible_characters = -1
		_continue_hint.visible = false
		preview_progress_changed.emit(target_beat, 0.5)
		_hud_label.text = "Auto Preview paused at Choice — click an option to jump to its scene, or press Stop"
		return

	# Canonical beat pacing shared with TimelineRunner (single source of truth for beat advancement!)
	var pacing := TimelineEvaluator.compute_beat_pacing(clips, target_beat)
	var pacing_mode := String(pacing.get("mode", "clock"))
	var canonical_beat_sec := float(int(pacing.get("duration_ms", TimelineEvaluator.DEFAULT_BEAT_DURATION_MS))) / 1000.0

	# Dialogue Enter / Typewriter / Auto-Read timing + smooth playhead estimate
	var has_new_dialogue := (not dialogue.is_empty()) and (pacing_mode == "dialogue" or is_first_step or dialogue != prev_dialogue)
	var total_chars := _dialogue_text.get_total_character_count()
	var typing_sec := (float(total_chars) / SettingsManager.text_speed) if (has_new_dialogue and SettingsManager.text_speed > 0.0 and total_chars > 0) else 0.0
	var dlg_enter_sec := float(dlg_enter_ms) / 1000.0
	_preview_dlg_enter_sec = dlg_enter_sec
	_preview_dlg_fade_sec = float(dlg_dur_ms) / 1000.0

	if has_new_dialogue:
		_preview_use_auto_delay = true
		_preview_min_hold_sec = max_anim_sec
		_preview_total_est_sec = maxf(dlg_enter_sec + typing_sec + SettingsManager.auto_delay, max_anim_sec) + _preview_exit_sec
		if dlg_enter_sec > 0.001:
			_dialog_panel.visible = false
			_preview_dlg_pending_start = true
		else:
			_begin_preview_dialogue_display()
	else:
		_preview_use_auto_delay = false
		if not dialogue.is_empty():
			_dialogue_text.visible_characters = -1
			_continue_hint.visible = true
		else:
			_continue_hint.visible = false
		_preview_auto_timer = 0.0
		_preview_waiting_auto = true
		var target_total_sec := canonical_beat_sec
		if pacing_mode == "popup":
			target_total_sec = maxf(max_anim_sec, SettingsManager.auto_delay)
		else:
			target_total_sec = maxf(canonical_beat_sec, max_anim_sec)
		_preview_min_hold_sec = maxf(0.0, target_total_sec - _preview_exit_sec)
		_preview_total_est_sec = maxf(0.001, _preview_min_hold_sec + _preview_exit_sec)

	preview_progress_changed.emit(target_beat, 0.0)


func _apply_evaluated_shaders(active_shaders: Dictionary) -> void:
	# 1. Screen Post-FX
	var scr_sh: Dictionary = active_shaders.get("screen", {})
	if not scr_sh.is_empty():
		var smat := ShaderLibrary.create_material(
			String(scr_sh.get("shader", "")),
			true,
			float(scr_sh.get("intensity", 0.65)),
			scr_sh.get("uniforms", {})
		)
		_screen_shader_rect.material = smat
		_screen_shader_rect.visible = (smat != null)
	else:
		_screen_shader_rect.material = null
		_screen_shader_rect.visible = false

	# 2. Background shader
	var bg_sh: Dictionary = active_shaders.get("background", {})
	if not bg_sh.is_empty():
		_bg_rect.material = ShaderLibrary.create_material(
			String(bg_sh.get("shader", "")),
			false,
			float(bg_sh.get("intensity", 0.65)),
			bg_sh.get("uniforms", {})
		)
	else:
		_bg_rect.material = null

	# 3. Per-character shaders
	for cn in _char_nodes.keys():
		var node: TextureRect = _char_nodes[cn]
		var cslot := ShaderLibrary.target_slot_key("character", String(cn))
		var csh: Dictionary = active_shaders.get(cslot, {})
		if not csh.is_empty():
			node.material = ShaderLibrary.create_material(
				String(csh.get("shader", "")),
				false,
				float(csh.get("intensity", 0.65)),
				csh.get("uniforms", {})
			)
		else:
			node.material = null


func _get_shader_material_for_target(target: String, char_name: String) -> ShaderMaterial:
	match target:
		"background":
			return _bg_rect.material as ShaderMaterial
		"character":
			if _char_nodes.has(char_name):
				return (_char_nodes[char_name] as TextureRect).material as ShaderMaterial
			return null
		_:
			return _screen_shader_rect.material as ShaderMaterial


func _play_stage_shake(intensity: int, duration_ms: int, enter_ms: int = 0) -> void:
	if _preview_shake_tween != null and _preview_shake_tween.is_valid():
		_preview_shake_tween.kill()
	var steps := maxi(4, int(duration_ms / 28.0))
	var step_sec := (float(duration_ms) / 1000.0) / float(steps)
	_preview_shake_tween = create_tween()
	if enter_ms > 0:
		_preview_shake_tween.tween_interval(float(enter_ms) / 1000.0)
	for _i in range(steps):
		var ox := float(randi_range(-intensity, intensity))
		var oy := float(randi_range(-intensity, intensity))
		_preview_shake_tween.tween_callback(func(): _stage_root.position = Vector2(ox, oy))
		_preview_shake_tween.tween_interval(step_sec)
	_preview_shake_tween.tween_callback(func(): _stage_root.position = Vector2.ZERO)


func _render_evaluated_state(bg_name: String, dlg_pos: Vector2, speaker: String, dialogue: String, choice_options: Array, live_interactive_choices: bool = false, active_shaders: Dictionary = {}, active_images: Dictionary = {}, active_video: Dictionary = {}, active_popup: Dictionary = {}) -> void:
	_bg_rect.texture = AssetLoader.load_background(bg_name) if not bg_name.is_empty() else null

	# Sync characters
	for existing_name in _char_nodes.keys():
		if not _char_state.has(existing_name):
			_char_nodes[existing_name].queue_free()
			_char_nodes.erase(existing_name)

	for cn in _char_state.keys():
		var data: Dictionary = _char_state[cn]
		var node: TextureRect = _char_nodes.get(cn)
		if node == null:
			node = TextureRect.new()
			node.name = cn
			node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			node.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			node.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			node.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_char_layer.add_child(node)
			_char_nodes[cn] = node
		var tex := AssetLoader.load_character(String(data["image"]))
		node.texture = tex
		if tex != null:
			var ts := tex.get_size()
			var h := BASE_CHAR_HEIGHT * float(data["scale"])
			node.size = Vector2((ts.x / maxf(ts.y, 1.0)) * h, h)
		node.position = data["pos"]

	# Sync dialogue box
	_dialog_panel.position = dlg_pos
	_dialog_panel.size = DEFAULT_DIALOG_SIZE
	_dialog_panel.visible = not dialogue.is_empty() or not speaker.is_empty()
	_name_label.text = speaker
	_name_label.visible = not speaker.is_empty()
	_dialogue_text.text = dialogue

	# Sync overlay images
	_sync_preview_images(active_images)

	# Sync video preview
	_sync_preview_video(active_video, live_interactive_choices)

	# Sync in-game popup preview
	_sync_preview_popup(active_popup, live_interactive_choices)

	# Empty stage guidance
	_empty_hint.visible = (_bg_rect.texture == null and _char_state.is_empty() and active_images.is_empty() and active_video.is_empty() and active_popup.is_empty() and not _dialog_panel.visible and choice_options.is_empty())

	# Sync screen, background, and per-character shaders
	_apply_evaluated_shaders(active_shaders)

	# Sync choices
	for ch in _choice_box.get_children():
		ch.queue_free()
	for opt in choice_options:
		var btn := Button.new()
		var target_scene := String(opt.get("target", ""))
		if live_interactive_choices:
			btn.text = String(opt.get("label", "Option"))
			btn.disabled = false
			btn.mouse_filter = Control.MOUSE_FILTER_STOP
			btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			var cap_target := target_scene
			btn.pressed.connect(func(): preview_choice_selected.emit(cap_target))
		else:
			btn.text = "%s   -> [%s]" % [String(opt.get("label", "Option")), target_scene if not target_scene.is_empty() else "next"]
			btn.disabled = true
			btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.custom_minimum_size = Vector2(640, 48)
		_choice_box.add_child(btn)

	# Sync Meta / FX preview badges
	for child in _meta_badge_box.get_children():
		child.queue_free()
	for msg in _active_beat_events:
		var badge := PanelContainer.new()
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var is_safe := msg.begins_with("[SAFE")
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.08, 0.10, 0.16, 0.88)
		sb.border_width_left = 4
		sb.border_width_top = 1
		sb.border_width_right = 1
		sb.border_width_bottom = 1
		sb.border_color = Color(0.96, 0.62, 0.14, 0.95) if is_safe else Color(0.32, 0.72, 1.0, 0.85)
		sb.set_corner_radius_all(7)
		sb.content_margin_left = 12
		sb.content_margin_right = 14
		sb.content_margin_top = 5
		sb.content_margin_bottom = 5
		badge.add_theme_stylebox_override("panel", sb)
		var lbl := Label.new()
		lbl.text = msg
		lbl.add_theme_font_size_override("font_size", 16)
		badge.add_child(lbl)
		_meta_badge_box.add_child(badge)

	if is_instance_valid(_overlay):
		_overlay.queue_redraw()


func _sync_preview_images(active_images: Dictionary) -> void:
	for existing_id in _image_nodes.keys():
		if not active_images.has(existing_id):
			var old_n: TextureRect = _image_nodes[existing_id]
			if is_instance_valid(old_n):
				old_n.queue_free()
			_image_nodes.erase(existing_id)

	for img_id in active_images.keys():
		var data: Dictionary = active_images[img_id]
		var parent_layer := _image_layer_above if String(data.get("layer", "below_dialogue")) == "above_dialogue" else _image_layer_below
		var node: TextureRect = _image_nodes.get(img_id)
		if node == null:
			node = TextureRect.new()
			node.name = "Img_" + String(img_id)
			node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			node.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			node.mouse_filter = Control.MOUSE_FILTER_IGNORE
			parent_layer.add_child(node)
			_image_nodes[img_id] = node
		elif node.get_parent() != parent_layer:
			node.get_parent().remove_child(node)
			parent_layer.add_child(node)

		var tex := AssetLoader.load_image(String(data.get("image", "")))
		node.texture = tex
		var fit := String(data.get("fit", "center"))
		var sc := clampf(float(data.get("scale", 0.75)), 0.1, 3.0)
		if fit == "fullscreen":
			node.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			node.position = Vector2.ZERO
			node.size = Vector2(BASE_W, BASE_H)
		else:
			node.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			var aspect := 16.0 / 9.0
			if tex != null and tex.get_size().y > 0.0:
				aspect = tex.get_size().x / tex.get_size().y
			var h := BASE_IMAGE_HEIGHT * sc
			var w := h * aspect
			if fit == "center":
				if w > BASE_W * 0.92:
					w = BASE_W * 0.92
					h = w / maxf(aspect, 0.01)
				node.size = Vector2(w, h)
				node.position = Vector2((BASE_W - w) * 0.5, (BASE_H - 160.0 - h) * 0.5 + 20.0)
			else:
				node.size = Vector2(w, h)
				node.position = Vector2(float(data.get("x", 640.0)) - w * 0.5, float(data.get("y", 320.0)) - h * 0.5)


func _sync_preview_video(active_video: Dictionary, is_live: bool) -> void:
	if active_video.is_empty() or String(active_video.get("video", "")).is_empty():
		_video_layer.visible = false
		if _video_player.is_playing():
			_video_player.stop()
		_video_player.stream = null
		return

	var vname := String(active_video.get("video", ""))
	var layer := String(active_video.get("layer", "above_dialogue"))
	var fit := String(active_video.get("fit", "contain"))
	var vloop := bool(active_video.get("loop", false))
	var vwait := bool(active_video.get("wait_until_finished", true))

	if layer == "below_dialogue":
		_stage_root.move_child(_video_layer, _char_layer.get_index() + 1)
		_video_bg.visible = false
	else:
		_stage_root.move_child(_video_layer, _image_layer_above.get_index() + 1)
		_video_bg.visible = true

	_video_aspect.stretch_mode = AspectRatioContainer.STRETCH_COVER if fit == "cover" else AspectRatioContainer.STRETCH_FIT
	_video_layer.visible = true

	var stream := AssetLoader.load_video(vname)
	if is_live and stream != null:
		_video_badge_panel.visible = false
		if _video_player.stream != stream or not _video_player.is_playing():
			_video_player.stop()
			_video_player.stream = stream
			var vol := clampf(float(active_video.get("volume", 1.0)) * SettingsManager.music_volume, 0.0, 1.0)
			_video_player.volume_db = linear_to_db(maxf(vol, 0.0001))
			_video_player.play()
	else:
		if _video_player.is_playing():
			_video_player.stop()
		_video_player.stream = null
		_video_badge_panel.visible = true
		var mode_tag := ("Loop" if vloop else "Once") + ("  •  Blocking" if vwait else "  •  Background")
		var status_tag := "" if stream != null else "\n(Video file not found — import .ogv into assets/videos/)"
		_video_badge_label.text = "▶ VIDEO: %s\n%s%s" % [vname, mode_tag, status_tag]


func _sync_preview_popup(active_popup: Dictionary, is_live: bool) -> void:
	for c in _popup_center.get_children():
		c.queue_free()
	for c in _popup_toast_anchor.get_children():
		c.queue_free()

	if active_popup.is_empty():
		_popup_layer.visible = false
		return

	var is_blocking := bool(active_popup.get("blocking", true))
	var style_name := String(active_popup.get("style", "info"))
	var accent := Color(0.35, 0.60, 0.98, 1.0)
	match style_name:
		"warning": accent = Color(0.96, 0.62, 0.08, 1.0)
		"error": accent = Color(0.94, 0.30, 0.30, 1.0)
		"success": accent = Color(0.22, 0.82, 0.56, 1.0)

	_popup_layer.visible = true
	_popup_dimmer.visible = is_blocking
	_popup_center.visible = is_blocking
	_popup_toast_anchor.visible = not is_blocking

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(540, 0) if is_blocking else Vector2(460, 0)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.11, 0.16, 0.96)
	sb.border_width_top = 4
	sb.border_width_left = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.border_color = accent
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 24
	sb.content_margin_right = 24
	sb.content_margin_top = 18
	sb.content_margin_bottom = 20
	card.add_theme_stylebox_override("panel", sb)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(vb)

	var hdr := Label.new()
	hdr.text = String(active_popup.get("title", "Notice"))
	hdr.add_theme_font_size_override("font_size", 22 if is_blocking else 18)
	hdr.add_theme_color_override("font_color", accent.lightened(0.28))
	hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(hdr)

	var img_name := String(active_popup.get("image", ""))
	if not img_name.is_empty():
		var tex := AssetLoader.load_image(img_name)
		if tex != null:
			var tr := TextureRect.new()
			tr.texture = tex
			tr.custom_minimum_size = Vector2(0, 180 if is_blocking else 96)
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			vb.add_child(tr)

	var msg_txt := String(active_popup.get("message", ""))
	if not msg_txt.is_empty():
		var body := RichTextLabel.new()
		body.bbcode_enabled = true
		body.fit_content = true
		body.scroll_active = false
		body.text = msg_txt
		body.add_theme_font_size_override("normal_font_size", 17 if is_blocking else 15)
		body.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(body)

	if is_blocking:
		var btn_row := HBoxContainer.new()
		btn_row.alignment = BoxContainer.ALIGNMENT_END
		btn_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(btn_row)
		var ok_btn := Button.new()
		ok_btn.text = String(active_popup.get("button_text", "OK"))
		ok_btn.custom_minimum_size = Vector2(128, 42)
		if is_live:
			ok_btn.mouse_filter = Control.MOUSE_FILTER_STOP
			ok_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			ok_btn.pressed.connect(func():
				if _is_live_preview:
					_preview_waiting_auto = false
					preview_step_finished.emit(_preview_active_seq_idx)
			)
		else:
			ok_btn.disabled = true
			ok_btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn_row.add_child(ok_btn)
		_popup_center.add_child(card)
	else:
		_popup_toast_anchor.add_child(card)


func _draw_overlay() -> void:
	if not is_instance_valid(_frame):
		return
	var fsize := _frame.size
	if fsize.x <= 1.0 or fsize.y <= 1.0:
		return

	var sx := fsize.x / BASE_W
	var sy := fsize.y / BASE_H
	var font := ThemeDB.fallback_font

	# Crisp Godot 2D Editor viewport boundary outline (subtle green while live Auto Preview plays)
	var border_col := Color(0.28, 0.85, 0.56, 0.72) if _is_live_preview else Color(0.439, 0.729, 0.980, 0.36)
	_overlay.draw_rect(Rect2(Vector2.ZERO, fsize), border_col, false, 1.5)
	if _is_live_preview:
		return

	# Center snap guide while dragging character
	if _snap_center_x and not _dragging_char.is_empty():
		var cx := fsize.x * 0.5
		_overlay.draw_line(Vector2(cx, 0), Vector2(cx, fsize.y), Color(0.439, 0.729, 0.980, 0.78), 1.5)

	# Highlight active/hovered character
	var active_char := _dragging_char if not _dragging_char.is_empty() else _hover_char
	if not active_char.is_empty() and _char_nodes.has(active_char):
		var node: TextureRect = _char_nodes[active_char]
		var r := Rect2(node.position.x * sx, node.position.y * sy, node.size.x * sx, node.size.y * sy)
		var col := Color(0.96, 0.45, 0.72, 0.95) if not _dragging_char.is_empty() else Color(0.96, 0.45, 0.72, 0.68)
		_overlay.draw_rect(r, Color(col.r, col.g, col.b, 0.08), true)
		_overlay.draw_rect(r, col, false, 2.0)

		var sc: float = float(_char_state.get(active_char, {}).get("scale", 1.0))
		var tag := "%s  (%d, %d)  x%.2f" % [active_char, roundi(node.position.x), roundi(node.position.y), sc]
		var tw := font.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 14.0
		var tx := clampf(r.position.x, 4.0, maxf(4.0, fsize.x - tw - 4.0))
		var ty := clampf(r.position.y - 22.0, 4.0, maxf(4.0, fsize.y - 24.0))
		_overlay.draw_rect(Rect2(tx, ty, tw, 19.0), Color(0.08, 0.10, 0.16, 0.92), true)
		_overlay.draw_rect(Rect2(tx, ty, tw, 19.0), col, false, 1.0)
		_overlay.draw_string(font, Vector2(tx + 7, ty + 14), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color.WHITE)

	# Highlight active/hovered dialogue box
	if (_dragging_dialog or _hover_dialog) and _dialog_panel.visible:
		var dr := Rect2(_dialog_panel.position.x * sx, _dialog_panel.position.y * sy, _dialog_panel.size.x * sx, _dialog_panel.size.y * sy)
		var dcol := StudioTheme.COL_ACCENT if _dragging_dialog else Color(0.45, 0.72, 1.0, 0.72)
		_overlay.draw_rect(dr, dcol, false, 2.0)
		var dtag := "Dialogue Box  (%d, %d)" % [roundi(_dialog_panel.position.x), roundi(_dialog_panel.position.y)]
		var dtw := font.get_string_size(dtag, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 14.0
		var dtx := clampf(dr.position.x, 4.0, maxf(4.0, fsize.x - dtw - 4.0))
		var dty := clampf(dr.position.y - 22.0, 4.0, maxf(4.0, fsize.y - 24.0))
		_overlay.draw_rect(Rect2(dtx, dty, dtw, 19.0), Color(0.08, 0.10, 0.16, 0.92), true)
		_overlay.draw_rect(Rect2(dtx, dty, dtw, 19.0), dcol, false, 1.0)
		_overlay.draw_string(font, Vector2(dtx + 7, dty + 14), dtag, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color.WHITE)


func _update_stage_scale() -> void:
	if not is_instance_valid(_frame) or not is_instance_valid(_stage_root):
		return
	var s := _frame.size.x / BASE_W
	if s > 0.0:
		_stage_root.scale = Vector2(s, s)
	if is_instance_valid(_overlay):
		_overlay.queue_redraw()


func _local_to_stage(local_pos: Vector2) -> Vector2:
	var c_size := _frame.size
	if c_size.x <= 1.0 or c_size.y <= 1.0:
		return Vector2.ZERO
	return Vector2(local_pos.x / c_size.x * BASE_W, local_pos.y / c_size.y * BASE_H)


func _hit_character_at(stage_pos: Vector2) -> String:
	var names := _char_nodes.keys()
	for i in range(names.size() - 1, -1, -1):
		var cn: String = names[i]
		var node: TextureRect = _char_nodes[cn]
		if Rect2(node.position, node.size).has_point(stage_pos):
			return cn
	return ""


func _on_canvas_mouse_exited() -> void:
	if _dragging_char.is_empty() and not _dragging_dialog:
		_hover_char = ""
		_hover_dialog = false
		_frame.mouse_default_cursor_shape = Control.CURSOR_ARROW
		_overlay.queue_redraw()


func _on_canvas_gui_input(event: InputEvent) -> void:
	if _is_live_preview:
		if event is InputEventMouseButton:
			var lmb := event as InputEventMouseButton
			if lmb.button_index == MOUSE_BUTTON_LEFT and lmb.pressed and not _preview_waiting_choice:
				if _preview_typing:
					_finish_preview_typing()
				elif _preview_waiting_auto:
					_preview_waiting_auto = false
					preview_step_finished.emit(_preview_active_seq_idx)
		return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		var stage_pos := _local_to_stage(mb.position)

		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				if _dialog_panel.visible and Rect2(_dialog_panel.position, _dialog_panel.size).has_point(stage_pos):
					_dragging_dialog = true
					_drag_offset = stage_pos - _dialog_panel.position
					_frame.mouse_default_cursor_shape = Control.CURSOR_MOVE
					_overlay.queue_redraw()
					return
				var hit_char := _hit_character_at(stage_pos)
				if not hit_char.is_empty():
					_dragging_char = hit_char
					_drag_offset = stage_pos - _char_nodes[hit_char].position
					_frame.mouse_default_cursor_shape = Control.CURSOR_MOVE
					_hud_label.text = "Moving %s: (%d, %d)" % [hit_char, roundi(_char_nodes[hit_char].position.x), roundi(_char_nodes[hit_char].position.y)]
					_overlay.queue_redraw()
			else:
				_snap_center_x = false
				if not _dragging_char.is_empty():
					var char_node: TextureRect = _char_nodes[_dragging_char]
					var final_pos: Vector2 = char_node.position
					character_moved_on_canvas.emit(_dragging_char, Vector2(roundf(final_pos.x), roundf(final_pos.y)))
					_dragging_char = ""
					_frame.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
					_overlay.queue_redraw()
				if _dragging_dialog:
					var final_dlg := _dialog_panel.position
					dialog_moved_on_canvas.emit(Vector2(roundf(final_dlg.x), roundf(final_dlg.y)))
					_dragging_dialog = false
					_frame.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
					_overlay.queue_redraw()

		elif mb.pressed and (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			var hit_char := _hit_character_at(stage_pos)
			if not hit_char.is_empty() and _char_state.has(hit_char):
				var delta := 0.05 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else -0.05
				var new_scale := clampf(float(_char_state[hit_char]["scale"]) + delta, 0.2, 2.5)
				_char_state[hit_char]["scale"] = new_scale
				var node: TextureRect = _char_nodes[hit_char]
				if node.texture != null:
					var ts := node.texture.get_size()
					var h := BASE_CHAR_HEIGHT * new_scale
					node.size = Vector2((ts.x / maxf(ts.y, 1.0)) * h, h)
				_hud_label.text = "Scaled %s: x%.2f" % [hit_char, new_scale]
				_overlay.queue_redraw()
				character_scaled_on_canvas.emit(hit_char, snappedf(new_scale, 0.01))

	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		var stage_pos := _local_to_stage(mm.position)
		if not _dragging_char.is_empty() and _char_nodes.has(_dragging_char):
			var node: TextureRect = _char_nodes[_dragging_char]
			var np := stage_pos - _drag_offset
			# Gentle horizontal center snap (hold Shift to bypass)
			var center_x := (BASE_W - node.size.x) * 0.5
			if not mm.shift_pressed and absf(np.x - center_x) < 14.0:
				np.x = center_x
				_snap_center_x = true
			else:
				_snap_center_x = false
			node.position = np
			if _char_state.has(_dragging_char):
				_char_state[_dragging_char]["pos"] = np
			_hud_label.text = "Moving %s: (%d, %d)%s" % [_dragging_char, roundi(np.x), roundi(np.y), " [Centered]" if _snap_center_x else ""]
			_overlay.queue_redraw()
		elif _dragging_dialog:
			var np := stage_pos - _drag_offset
			_dialog_panel.position = np
			_hud_label.text = "Moving Dialogue Box: (%d, %d)" % [roundi(np.x), roundi(np.y)]
			_overlay.queue_redraw()
		else:
			var prev_c := _hover_char
			var prev_d := _hover_dialog
			_hover_dialog = _dialog_panel.visible and Rect2(_dialog_panel.position, _dialog_panel.size).has_point(stage_pos)
			_hover_char = "" if _hover_dialog else _hit_character_at(stage_pos)
			if _hover_dialog or not _hover_char.is_empty():
				_frame.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			else:
				_frame.mouse_default_cursor_shape = Control.CURSOR_ARROW
			if prev_c != _hover_char or prev_d != _hover_dialog:
				_overlay.queue_redraw()
