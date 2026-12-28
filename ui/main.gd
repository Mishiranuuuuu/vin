extends Control
## Main VisualBean UI controller: Stage (BG, Characters, Dialogue, Choices, Toolbar),
## Main Menu, and Modal Overlays (History, 9-Slot Save/Load, Settings).

signal close_player_requested

const BASE_CHAR_HEIGHT := 500.0
const BASE_IMAGE_HEIGHT := 540.0
const DEFAULT_DIALOG_POS := Vector2(30.0, 515.0)
const DEFAULT_DIALOG_SIZE := Vector2(1220.0, 185.0)

@onready var _stage_root: Control = $StageRoot
@onready var _bg_rect: TextureRect = $StageRoot/Background
@onready var _char_layer: Control = $StageRoot/CharacterLayer
@onready var _click_catcher: Control = $StageRoot/ClickCatcher
@onready var _dialog_panel: PanelContainer = $StageRoot/DialogPanel
@onready var _name_label: Label = $StageRoot/DialogPanel/VBox/NameLabel
@onready var _dialogue_text: RichTextLabel = $StageRoot/DialogPanel/VBox/DialogueText
@onready var _continue_hint: Label = $StageRoot/DialogPanel/ContinueHint
@onready var _choice_container: CenterContainer = $StageRoot/ChoiceOverlay
@onready var _choice_vbox: VBoxContainer = $StageRoot/ChoiceOverlay/ChoiceVBox
@onready var _btn_auto: Button = $StageRoot/Toolbar/BtnAuto
@onready var _btn_history: Button = $StageRoot/Toolbar/BtnHistory
@onready var _btn_save: Button = $StageRoot/Toolbar/BtnSave
@onready var _btn_load: Button = $StageRoot/Toolbar/BtnLoad
@onready var _btn_settings: Button = $StageRoot/Toolbar/BtnSettings
@onready var _btn_menu: Button = $StageRoot/Toolbar/BtnMenu

@onready var _main_menu: Control = $MainMenu
@onready var _btn_start: Button = $MainMenu/Center/VBox/BtnStart
@onready var _btn_menu_load: Button = $MainMenu/Center/VBox/BtnMenuLoad
@onready var _btn_menu_settings: Button = $MainMenu/Center/VBox/BtnMenuSettings
@onready var _btn_quit: Button = $MainMenu/Center/VBox/BtnQuit
@onready var _shutdown_banner: Label = $MainMenu/Center/VBox/ShutdownBanner

@onready var _overlay_dimmer: ColorRect = $OverlayDimmer
@onready var _overlay_panel: PanelContainer = $OverlayDimmer/Center/OverlayPanel
@onready var _overlay_title: Label = $OverlayDimmer/Center/OverlayPanel/VBox/Header/OverlayTitle
@onready var _overlay_close: Button = $OverlayDimmer/Center/OverlayPanel/VBox/Header/BtnClose
@onready var _overlay_body: Control = $OverlayDimmer/Center/OverlayPanel/VBox/Body
@onready var _overlay_hint: Label = $OverlayDimmer/Center/OverlayPanel/VBox/HintLabel

var _character_nodes: Dictionary = {} # char_name -> TextureRect
var _char_move_tweens: Dictionary = {} # char_name -> Tween
var _char_scale_tweens: Dictionary = {} # char_name -> Tween
var _shader_tweens: Dictionary = {} # slot -> Tween
var _image_nodes: Dictionary = {} # id -> TextureRect
var _image_tweens: Dictionary = {} # id -> Tween
var _image_layer_below: Control
var _image_layer_above: Control
var _video_container: Control
var _video_bg: ColorRect
var _video_aspect: AspectRatioContainer
var _video_player: VideoStreamPlayer
var _video_skip_hint: Label
var _video_loop: bool = false
var _video_allow_skip: bool = true
var _video_blocking: bool = false
var _video_volume: float = 1.0
var _popup_layer: Control
var _popup_dimmer: ColorRect
var _popup_center: CenterContainer
var _popup_toast_anchor: MarginContainer
var _popup_blocking: bool = false
var _popup_auto_timer: Tween = null
var _crash_screen: CrashScreen
var _screen_shader_copy: BackBufferCopy
var _screen_shader_rect: ColorRect
var _dialog_tween: Tween

var _typing_active: bool = false
var _typing_progress: float = 0.0
var _auto_timer: float = 0.0
var _overlay_mode: String = "" # "", "history", "save", "load", "settings"


func _ready() -> void:
	_setup_screen_shader_layer()
	_setup_media_and_popup_layers()
	_setup_crash_handler_ui()
	_connect_ui_signals()
	_connect_engine_signals()

	# 1. Packaged standalone game (loaded via GameBootstrap from game.pck)
	if GameBootstrap.is_packaged_game:
		var title := GameBootstrap.get_game_title("VisualBean")
		$MainMenu/Center/VBox/TitleLabel.text = title
		var subtitle := String(GameBootstrap.manifest.get("subtitle", "")).strip_edges()
		$MainMenu/Center/VBox/SubtitleLabel.text = subtitle
		$MainMenu/Center/VBox/SubtitleLabel.visible = not subtitle.is_empty()
		WindowController.set_title(title, true)
		var packed_proj := TimelineData.load_from_file(GameBootstrap.get_timeline_path())
		if not packed_proj.is_empty():
			VNEngine.register_story(func(): return TimelineRunner.new(packed_proj, ""))
		else:
			VNEngine.register_story(_make_fallback_story)
	# 2. Launched from Vin Studio Play Mode
	elif not VNEngine.studio_project_data.is_empty():
		var proj_copy := VNEngine.studio_project_data.duplicate(true)
		var start_seq := VNEngine.studio_start_sequence
		var p_title := String(proj_copy.get("title", "VisualBean")).strip_edges()
		if not p_title.is_empty():
			$MainMenu/Center/VBox/TitleLabel.text = p_title
		VNEngine.register_story(func(): return TimelineRunner.new(proj_copy, start_seq))
	# 3. Direct dev run with default demo timeline
	elif FileAccess.file_exists("res://timelines/sakura_demo.vntl.json"):
		var default_proj := TimelineData.load_from_file("res://timelines/sakura_demo.vntl.json")
		VNEngine.register_story(func(): return TimelineRunner.new(default_proj, ""))
	else:
		VNEngine.register_story(_make_fallback_story)

	if VNEngine.launched_from_studio:
		_add_back_to_studio_buttons()

	_reset_dialog_box_layout()
	_dialog_panel.visible = false
	_choice_container.visible = false
	_overlay_dimmer.visible = false

	if VNEngine.studio_auto_start_game:
		VNEngine.studio_auto_start_game = false
		VNEngine.start_new_game()
	else:
		VNEngine.show_main_menu()


func _make_fallback_story() -> VNScript:
	if ResourceLoader.exists("res://stories/demo_story.gd"):
		var scr := load("res://stories/demo_story.gd") as Script
		if scr != null:
			return scr.new() as VNScript
	return TimelineRunner.new({}, "")


func _add_back_to_studio_buttons() -> void:
	var tb_btn := Button.new()
	tb_btn.text = "Close Play" if VNEngine.playing_in_subwindow else "← Studio"
	tb_btn.theme_type_variation = &"ToolbarButton"
	tb_btn.pressed.connect(_return_to_studio)
	$StageRoot/Toolbar.add_child(tb_btn)
	$StageRoot/Toolbar.move_child(tb_btn, 0)

	if not VNEngine.playing_in_subwindow:
		var mm_btn := Button.new()
		mm_btn.text = "← Back to Vin Studio"
		mm_btn.custom_minimum_size = Vector2(340, 56)
		mm_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		mm_btn.theme_type_variation = &"MainMenuButton"
		mm_btn.pressed.connect(_return_to_studio)
		$MainMenu/Center/VBox.add_child(mm_btn)


func _return_to_studio() -> void:
	if VNEngine.playing_in_subwindow:
		close_player_requested.emit()
		return
	VNEngine.show_main_menu()
	AudioManager.stop_music()
	WindowController.close_all_sub_windows()
	WindowController.set_fullscreen(false, true)
	WindowController.resize_window(1280, 720, 0, "LINEAR", true, true)
	get_tree().change_scene_to_file("res://studio/studio.tscn")


func _exit_tree() -> void:
	_disconnect_engine_signals()


func _connect_ui_signals() -> void:
	_click_catcher.gui_input.connect(_on_stage_gui_input)
	_dialog_panel.gui_input.connect(_on_stage_gui_input)

	_btn_auto.pressed.connect(func(): VNEngine.toggle_auto_mode())
	_btn_history.pressed.connect(func(): _open_overlay("history"))
	_btn_save.pressed.connect(func(): _open_overlay("save"))
	_btn_load.pressed.connect(func(): _open_overlay("load"))
	_btn_settings.pressed.connect(func(): _open_overlay("settings"))
	_btn_menu.pressed.connect(func(): VNEngine.show_main_menu())

	_btn_start.pressed.connect(func(): VNEngine.start_new_game())
	_btn_menu_load.pressed.connect(_on_main_menu_load_pressed)
	_btn_menu_settings.pressed.connect(func(): _open_overlay("settings"))
	_btn_quit.pressed.connect(_on_quit_pressed)

	_overlay_close.pressed.connect(_close_overlay)


func _on_quit_pressed() -> void:
	if VNEngine.playing_in_subwindow:
		close_player_requested.emit()
	else:
		get_tree().quit()


func _connect_engine_signals() -> void:
	VNEngine.background_changed.connect(_on_background_changed)
	VNEngine.character_updated.connect(_on_character_updated)
	VNEngine.character_moved.connect(_on_character_moved)
	VNEngine.character_scaled.connect(_on_character_scaled)
	VNEngine.character_hidden.connect(_on_character_hidden)
	VNEngine.characters_cleared.connect(_on_characters_cleared)
	VNEngine.shader_applied.connect(_on_shader_applied)
	VNEngine.shader_cleared.connect(_on_shader_cleared)
	VNEngine.shaders_cleared.connect(_on_shaders_cleared)
	VNEngine.image_shown.connect(_on_image_shown)
	VNEngine.image_hidden.connect(_on_image_hidden)
	VNEngine.images_cleared.connect(_on_images_cleared)
	VNEngine.video_started.connect(_on_video_started)
	VNEngine.video_stopped.connect(_on_video_stopped)
	VNEngine.popup_shown.connect(_on_popup_shown)
	VNEngine.popup_closed.connect(_on_popup_closed)
	CrashHandler.crash_screen_requested.connect(_on_crash_screen_requested)
	SettingsManager.settings_changed.connect(_apply_video_volume)
	VNEngine.dialogue_shown.connect(_on_dialogue_shown)
	VNEngine.dialogue_position_changed.connect(_on_dialogue_position_changed)
	VNEngine.dialogue_position_reset.connect(_reset_dialog_box_layout)
	VNEngine.choices_presented.connect(_on_choices_presented)
	VNEngine.choices_cleared.connect(_on_choices_cleared)
	VNEngine.main_menu_toggled.connect(_on_main_menu_toggled)
	VNEngine.auto_mode_changed.connect(_on_auto_mode_changed)


func _disconnect_engine_signals() -> void:
	if VNEngine.background_changed.is_connected(_on_background_changed):
		VNEngine.background_changed.disconnect(_on_background_changed)
	if VNEngine.character_updated.is_connected(_on_character_updated):
		VNEngine.character_updated.disconnect(_on_character_updated)
	if VNEngine.character_moved.is_connected(_on_character_moved):
		VNEngine.character_moved.disconnect(_on_character_moved)
	if VNEngine.character_scaled.is_connected(_on_character_scaled):
		VNEngine.character_scaled.disconnect(_on_character_scaled)
	if VNEngine.character_hidden.is_connected(_on_character_hidden):
		VNEngine.character_hidden.disconnect(_on_character_hidden)
	if VNEngine.characters_cleared.is_connected(_on_characters_cleared):
		VNEngine.characters_cleared.disconnect(_on_characters_cleared)
	if VNEngine.shader_applied.is_connected(_on_shader_applied):
		VNEngine.shader_applied.disconnect(_on_shader_applied)
	if VNEngine.shader_cleared.is_connected(_on_shader_cleared):
		VNEngine.shader_cleared.disconnect(_on_shader_cleared)
	if VNEngine.shaders_cleared.is_connected(_on_shaders_cleared):
		VNEngine.shaders_cleared.disconnect(_on_shaders_cleared)
	if VNEngine.image_shown.is_connected(_on_image_shown):
		VNEngine.image_shown.disconnect(_on_image_shown)
	if VNEngine.image_hidden.is_connected(_on_image_hidden):
		VNEngine.image_hidden.disconnect(_on_image_hidden)
	if VNEngine.images_cleared.is_connected(_on_images_cleared):
		VNEngine.images_cleared.disconnect(_on_images_cleared)
	if VNEngine.video_started.is_connected(_on_video_started):
		VNEngine.video_started.disconnect(_on_video_started)
	if VNEngine.video_stopped.is_connected(_on_video_stopped):
		VNEngine.video_stopped.disconnect(_on_video_stopped)
	if VNEngine.popup_shown.is_connected(_on_popup_shown):
		VNEngine.popup_shown.disconnect(_on_popup_shown)
	if VNEngine.popup_closed.is_connected(_on_popup_closed):
		VNEngine.popup_closed.disconnect(_on_popup_closed)
	if CrashHandler.crash_screen_requested.is_connected(_on_crash_screen_requested):
		CrashHandler.crash_screen_requested.disconnect(_on_crash_screen_requested)
	if SettingsManager.settings_changed.is_connected(_apply_video_volume):
		SettingsManager.settings_changed.disconnect(_apply_video_volume)
	if VNEngine.dialogue_shown.is_connected(_on_dialogue_shown):
		VNEngine.dialogue_shown.disconnect(_on_dialogue_shown)
	if VNEngine.dialogue_position_changed.is_connected(_on_dialogue_position_changed):
		VNEngine.dialogue_position_changed.disconnect(_on_dialogue_position_changed)
	if VNEngine.dialogue_position_reset.is_connected(_reset_dialog_box_layout):
		VNEngine.dialogue_position_reset.disconnect(_reset_dialog_box_layout)
	if VNEngine.choices_presented.is_connected(_on_choices_presented):
		VNEngine.choices_presented.disconnect(_on_choices_presented)
	if VNEngine.choices_cleared.is_connected(_on_choices_cleared):
		VNEngine.choices_cleared.disconnect(_on_choices_cleared)
	if VNEngine.main_menu_toggled.is_connected(_on_main_menu_toggled):
		VNEngine.main_menu_toggled.disconnect(_on_main_menu_toggled)
	if VNEngine.auto_mode_changed.is_connected(_on_auto_mode_changed):
		VNEngine.auto_mode_changed.disconnect(_on_auto_mode_changed)


func _process(delta: float) -> void:
	if _typing_active:
		var total := _dialogue_text.get_total_character_count()
		var speed := SettingsManager.text_speed
		if speed <= 0.0 or total <= 0:
			_finish_typing()
		else:
			_typing_progress += speed * delta
			var shown := mini(total, int(_typing_progress))
			_dialogue_text.visible_characters = shown
			if shown >= total:
				_finish_typing()
	elif VNEngine.auto_mode and not VNEngine.is_main_menu and _overlay_mode.is_empty() and not _choice_container.visible and not _popup_blocking and not _video_blocking and _dialog_panel.visible:
		_auto_timer += delta
		if _auto_timer >= SettingsManager.auto_delay:
			_auto_timer = 0.0
			VNEngine.advance_dialogue()
	if is_instance_valid(_video_player) and _video_player.is_playing() and is_instance_valid(_video_aspect) and _video_aspect.visible:
		var vtex := _video_player.get_video_texture()
		if vtex != null:
			var vsz := vtex.get_size()
			if vsz.x > 0.0 and vsz.y > 0.0:
				_video_aspect.ratio = vsz.x / vsz.y


func _unhandled_input(event: InputEvent) -> void:
	if is_instance_valid(_crash_screen) and _crash_screen.visible:
		return

	if event.is_action_pressed("ui_cancel"):
		if not _overlay_mode.is_empty():
			_close_overlay()
			get_viewport().set_input_as_handled()
		elif not VNEngine.is_main_menu:
			_open_overlay("settings")
			get_viewport().set_input_as_handled()
		return

	if not _overlay_mode.is_empty() or VNEngine.is_main_menu:
		return

	if event.is_action_pressed("vn_advance"):
		_handle_advance_input()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("vn_auto"):
		VNEngine.toggle_auto_mode()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("vn_history"):
		_open_overlay("history")
		get_viewport().set_input_as_handled()


func _on_stage_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if _overlay_mode.is_empty() and not _choice_container.visible:
			_handle_advance_input()


func _handle_advance_input() -> void:
	if _popup_blocking:
		VNEngine.dismiss_popup()
		return
	if _video_blocking:
		if _video_allow_skip:
			VNEngine.finish_video()
		return
	if _choice_container.visible:
		return
	if _typing_active:
		_finish_typing()
	else:
		_auto_timer = 0.0
		VNEngine.advance_dialogue()


func _finish_typing() -> void:
	_typing_active = false
	_dialogue_text.visible_characters = -1
	_continue_hint.visible = true
	_auto_timer = 0.0


# --- Engine Signal Handlers ---

func _on_main_menu_toggled(show_menu: bool) -> void:
	_close_overlay()
	_main_menu.visible = show_menu
	_stage_root.visible = not show_menu
	if show_menu:
		var has_shutdown := SaveManager.has_shutdown_save()
		_shutdown_banner.visible = has_shutdown
		_btn_menu_load.text = "Resume Interrupted Session" if has_shutdown else "Load Game"


func _on_main_menu_load_pressed() -> void:
	if SaveManager.has_shutdown_save():
		VNEngine.load_shutdown_save()
	else:
		_open_overlay("load")


func _on_auto_mode_changed(enabled: bool) -> void:
	_btn_auto.text = "Auto: ON" if enabled else "Auto"
	_auto_timer = 0.0


func _on_background_changed(image_name: String) -> void:
	_bg_rect.texture = AssetLoader.load_background(image_name)


func _on_character_updated(char_name: String, data: Dictionary) -> void:
	var node: TextureRect = _character_nodes.get(char_name)
	if node == null:
		node = TextureRect.new()
		node.name = char_name
		node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		node.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		node.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_char_layer.add_child(node)
		_character_nodes[char_name] = node

	var tex := AssetLoader.load_character(String(data["image"]))
	if tex != null:
		node.texture = tex
		_apply_character_size(node, float(data["scale"]))
	node.position = data["pos"] as Vector2
	var cslot := ShaderLibrary.target_slot_key("character", char_name)
	if VNEngine.active_shaders.has(cslot) and node.material == null:
		var sh: Dictionary = VNEngine.active_shaders[cslot]
		node.material = ShaderLibrary.create_material(
			String(sh.get("shader", "")),
			false,
			float(sh.get("intensity", 0.65)),
			sh.get("uniforms", {})
		)


func _apply_character_size(node: TextureRect, scale_factor: float) -> void:
	if node.texture == null:
		return
	var tex_size := node.texture.get_size()
	var h := BASE_CHAR_HEIGHT * scale_factor
	var w := (tex_size.x / maxf(tex_size.y, 1.0)) * h
	node.size = Vector2(w, h)


func _on_character_moved(char_name: String, target: Vector2, duration_ms: int, easing: String) -> void:
	var node: TextureRect = _character_nodes.get(char_name)
	if node == null:
		return
	var old_tw: Tween = _char_move_tweens.get(char_name)
	if old_tw != null and old_tw.is_valid():
		old_tw.kill()
	if duration_ms <= 0:
		node.position = target
		return
	var tw := create_tween()
	var prop := tw.tween_property(node, "position", target, float(duration_ms) / 1000.0)
	EasingHelper.apply_tween_easing(prop, easing)
	_char_move_tweens[char_name] = tw


func _on_character_scaled(char_name: String, target_scale: float, duration_ms: int, easing: String) -> void:
	var node: TextureRect = _character_nodes.get(char_name)
	if node == null or node.texture == null:
		return
	var old_tw: Tween = _char_scale_tweens.get(char_name)
	if old_tw != null and old_tw.is_valid():
		old_tw.kill()
	var tex_size := node.texture.get_size()
	var target_h := BASE_CHAR_HEIGHT * target_scale
	var target_size := Vector2((tex_size.x / maxf(tex_size.y, 1.0)) * target_h, target_h)
	if duration_ms <= 0:
		node.size = target_size
		return
	var tw := create_tween()
	var prop := tw.tween_property(node, "size", target_size, float(duration_ms) / 1000.0)
	EasingHelper.apply_tween_easing(prop, easing)
	_char_scale_tweens[char_name] = tw


func _on_character_hidden(char_name: String) -> void:
	var node: TextureRect = _character_nodes.get(char_name)
	if node != null:
		_character_nodes.erase(char_name)
		node.queue_free()


func _on_characters_cleared() -> void:
	for k in _character_nodes.keys():
		var node: TextureRect = _character_nodes[k]
		if is_instance_valid(node):
			node.queue_free()
	_character_nodes.clear()


func _setup_screen_shader_layer() -> void:
	_screen_shader_copy = BackBufferCopy.new()
	_screen_shader_copy.name = "ScreenShaderCopy"
	_screen_shader_copy.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	_stage_root.add_child(_screen_shader_copy)

	_screen_shader_rect = ColorRect.new()
	_screen_shader_rect.name = "ScreenShaderRect"
	_screen_shader_rect.color = Color(1.0, 1.0, 1.0, 1.0)
	_screen_shader_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_screen_shader_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen_shader_rect.visible = false
	_stage_root.add_child(_screen_shader_rect)

	# Place directly after DialogPanel so post-FX affects BG, Characters & Dialog while keeping Choices & Toolbar crisp
	var dlg_idx := _dialog_panel.get_index()
	_stage_root.move_child(_screen_shader_copy, dlg_idx + 1)
	_stage_root.move_child(_screen_shader_rect, dlg_idx + 2)


func _kill_shader_tween(slot: String) -> void:
	var old_tw: Tween = _shader_tweens.get(slot)
	if old_tw != null and old_tw.is_valid():
		old_tw.kill()
	_shader_tweens.erase(slot)


func _get_shader_target_node(target: String, character: String) -> CanvasItem:
	match target:
		"background":
			return _bg_rect
		"character":
			return _character_nodes.get(character) as CanvasItem
		_:
			return _screen_shader_rect


func _on_shader_applied(target: String, character: String, shader_name: String, intensity: float, uniforms: Dictionary, duration_ms: int, easing: String) -> void:
	var slot := ShaderLibrary.target_slot_key(target, character)
	_kill_shader_tween(slot)
	var is_screen := (target == "screen")
	var mat := ShaderLibrary.create_material(shader_name, is_screen, 0.0 if duration_ms > 0 else intensity, uniforms)
	if mat == null:
		return
	var node := _get_shader_target_node(target, character)
	if node == null:
		return
	node.material = mat
	if is_screen:
		_screen_shader_rect.visible = true
	if duration_ms > 0:
		var tw := create_tween()
		var prop := tw.tween_property(mat, "shader_parameter/intensity", intensity, float(duration_ms) / 1000.0)
		EasingHelper.apply_tween_easing(prop, easing)
		_shader_tweens[slot] = tw


func _on_shader_cleared(target: String, character: String, duration_ms: int) -> void:
	var slot := ShaderLibrary.target_slot_key(target, character)
	_kill_shader_tween(slot)
	var node := _get_shader_target_node(target, character)
	if node == null:
		return
	var is_screen := (target == "screen")
	var mat := node.material as ShaderMaterial
	if duration_ms > 0 and mat != null:
		var tw := create_tween()
		tw.tween_property(mat, "shader_parameter/intensity", 0.0, float(duration_ms) / 1000.0)
		tw.tween_callback(func():
			if is_instance_valid(node):
				node.material = null
			if is_screen and is_instance_valid(_screen_shader_rect):
				_screen_shader_rect.visible = false
		)
		_shader_tweens[slot] = tw
	else:
		node.material = null
		if is_screen:
			_screen_shader_rect.visible = false


func _on_shaders_cleared() -> void:
	for slot in _shader_tweens.keys():
		var tw: Tween = _shader_tweens[slot]
		if tw != null and tw.is_valid():
			tw.kill()
	_shader_tweens.clear()
	if is_instance_valid(_screen_shader_rect):
		_screen_shader_rect.material = null
		_screen_shader_rect.visible = false
	if is_instance_valid(_bg_rect):
		_bg_rect.material = null
	for cn in _character_nodes.keys():
		var n: TextureRect = _character_nodes[cn]
		if is_instance_valid(n):
			n.material = null


# --- Overlay Images, Video Player, and In-Game Popup ---

func _setup_media_and_popup_layers() -> void:
	# 1. Image layers (below & above dialogue)
	_image_layer_below = Control.new()
	_image_layer_below.name = "ImageLayerBelow"
	_image_layer_below.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_image_layer_below.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage_root.add_child(_image_layer_below)
	_stage_root.move_child(_image_layer_below, _char_layer.get_index() + 1)

	_image_layer_above = Control.new()
	_image_layer_above.name = "ImageLayerAbove"
	_image_layer_above.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_image_layer_above.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage_root.add_child(_image_layer_above)
	_stage_root.move_child(_image_layer_above, _screen_shader_rect.get_index() + 1)

	# 2. Video layer (reparented between below/above dialogue based on clip layer)
	_video_container = Control.new()
	_video_container.name = "VideoLayer"
	_video_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_video_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_video_container.visible = false
	_video_container.gui_input.connect(_on_video_gui_input)
	_stage_root.add_child(_video_container)
	_stage_root.move_child(_video_container, _image_layer_above.get_index() + 1)

	_video_bg = ColorRect.new()
	_video_bg.color = Color(0.0, 0.0, 0.0, 1.0)
	_video_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_video_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_video_container.add_child(_video_bg)

	_video_aspect = AspectRatioContainer.new()
	_video_aspect.ratio = 16.0 / 9.0
	_video_aspect.stretch_mode = AspectRatioContainer.STRETCH_FIT
	_video_aspect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_video_aspect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_video_container.add_child(_video_aspect)

	_video_player = VideoStreamPlayer.new()
	_video_player.expand = true
	_video_player.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_video_player.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_video_player.finished.connect(_on_video_player_finished)
	_video_aspect.add_child(_video_player)

	_video_skip_hint = Label.new()
	_video_skip_hint.text = "Click or press Space to skip"
	_video_skip_hint.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_video_skip_hint.offset_left = -280.0
	_video_skip_hint.offset_top = -42.0
	_video_skip_hint.offset_right = -20.0
	_video_skip_hint.offset_bottom = -14.0
	_video_skip_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_video_skip_hint.add_theme_font_size_override("font_size", 14)
	_video_skip_hint.add_theme_color_override("font_color", Color(0.92, 0.94, 1.0, 0.72))
	_video_skip_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_video_skip_hint.visible = false
	_video_container.add_child(_video_skip_hint)

	# 3. In-game Popup layer (above choices, right below Toolbar)
	_popup_layer = Control.new()
	_popup_layer.name = "PopupLayer"
	_popup_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_popup_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_popup_layer.visible = false
	_stage_root.add_child(_popup_layer)
	_stage_root.move_child(_popup_layer, $StageRoot/Toolbar.get_index())

	_popup_dimmer = ColorRect.new()
	_popup_dimmer.color = Color(0.02, 0.03, 0.06, 0.62)
	_popup_dimmer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_popup_dimmer.mouse_filter = Control.MOUSE_FILTER_STOP
	_popup_layer.add_child(_popup_dimmer)

	_popup_center = CenterContainer.new()
	_popup_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_popup_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_popup_layer.add_child(_popup_center)

	_popup_toast_anchor = MarginContainer.new()
	_popup_toast_anchor.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_popup_toast_anchor.add_theme_constant_override("margin_top", 56)
	_popup_toast_anchor.add_theme_constant_override("margin_left", 260)
	_popup_toast_anchor.add_theme_constant_override("margin_right", 260)
	_popup_toast_anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_popup_layer.add_child(_popup_toast_anchor)


func _on_image_shown(img_id: String, data: Dictionary, duration_ms: int) -> void:
	var old_tw: Tween = _image_tweens.get(img_id)
	if old_tw != null and old_tw.is_valid():
		old_tw.kill()
	_image_tweens.erase(img_id)

	var node: TextureRect = _image_nodes.get(img_id)
	var parent_layer := _image_layer_above if String(data.get("layer", "below_dialogue")) == "above_dialogue" else _image_layer_below
	if node == null:
		node = TextureRect.new()
		node.name = "Img_" + img_id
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
	_layout_overlay_image(node, data)

	if duration_ms > 0:
		node.modulate.a = 0.0
		var tw := create_tween()
		tw.tween_property(node, "modulate:a", 1.0, float(duration_ms) / 1000.0)
		_image_tweens[img_id] = tw
	else:
		node.modulate.a = 1.0


func _layout_overlay_image(node: TextureRect, data: Dictionary) -> void:
	var fit := String(data.get("fit", "center"))
	var sc := clampf(float(data.get("scale", 0.75)), 0.1, 3.0)
	var stage_sz := Vector2(1280.0, 720.0)
	if fit == "fullscreen":
		node.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		node.position = Vector2.ZERO
		node.size = stage_sz
		return

	node.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var aspect := 16.0 / 9.0
	if node.texture != null:
		var ts := node.texture.get_size()
		if ts.y > 0.0:
			aspect = ts.x / ts.y
	var h := BASE_IMAGE_HEIGHT * sc
	var w := h * aspect
	if fit == "center":
		if w > stage_sz.x * 0.92:
			w = stage_sz.x * 0.92
			h = w / maxf(aspect, 0.01)
		node.size = Vector2(w, h)
		node.position = Vector2((stage_sz.x - w) * 0.5, (stage_sz.y - 160.0 - h) * 0.5 + 20.0)
	else:
		# custom (x, y) represents center of the overlay image
		node.size = Vector2(w, h)
		var cx := float(data.get("x", 640.0))
		var cy := float(data.get("y", 320.0))
		node.position = Vector2(cx - w * 0.5, cy - h * 0.5)


func _on_image_hidden(img_id: String, duration_ms: int) -> void:
	var old_tw: Tween = _image_tweens.get(img_id)
	if old_tw != null and old_tw.is_valid():
		old_tw.kill()
	_image_tweens.erase(img_id)

	var node: TextureRect = _image_nodes.get(img_id)
	if node == null:
		return
	if duration_ms > 0:
		var tw := create_tween()
		tw.tween_property(node, "modulate:a", 0.0, float(duration_ms) / 1000.0)
		tw.tween_callback(func():
			if _image_nodes.get(img_id) == node:
				_image_nodes.erase(img_id)
			if is_instance_valid(node):
				node.queue_free()
		)
		_image_tweens[img_id] = tw
	else:
		_image_nodes.erase(img_id)
		node.queue_free()


func _on_images_cleared() -> void:
	for k in _image_tweens.keys():
		var tw: Tween = _image_tweens[k]
		if tw != null and tw.is_valid():
			tw.kill()
	_image_tweens.clear()
	for k in _image_nodes.keys():
		var n: TextureRect = _image_nodes[k]
		if is_instance_valid(n):
			n.queue_free()
	_image_nodes.clear()


func _apply_video_volume() -> void:
	if is_instance_valid(_video_player):
		var eff := clampf(_video_volume * SettingsManager.music_volume, 0.0, 1.0)
		_video_player.volume_db = linear_to_db(maxf(eff, 0.0001))


func _on_video_started(data: Dictionary) -> void:
	var vname := String(data.get("video", ""))
	var stream := AssetLoader.load_video(vname)
	_video_loop = bool(data.get("loop", false))
	_video_blocking = bool(data.get("wait_until_finished", true))
	_video_allow_skip = bool(data.get("allow_skip", true))
	_video_volume = clampf(float(data.get("volume", 1.0)), 0.0, 1.0)
	var layer := String(data.get("layer", "above_dialogue"))
	var fit := String(data.get("fit", "contain"))

	if stream == null:
		if _video_blocking:
			call_deferred("_finish_missing_video")
		return

	# Position video layer below or above dialogue
	if layer == "below_dialogue":
		_stage_root.move_child(_video_container, _char_layer.get_index() + 1)
		_video_bg.visible = false
	else:
		_stage_root.move_child(_video_container, _image_layer_above.get_index() + 1)
		_video_bg.visible = true

	_video_aspect.stretch_mode = AspectRatioContainer.STRETCH_COVER if fit == "cover" else AspectRatioContainer.STRETCH_FIT
	_video_container.mouse_filter = Control.MOUSE_FILTER_STOP if _video_blocking else Control.MOUSE_FILTER_IGNORE
	_video_skip_hint.visible = _video_blocking and _video_allow_skip
	_video_container.visible = true

	_video_player.stop()
	_video_player.stream = stream
	_apply_video_volume()
	_video_player.play()


func _finish_missing_video() -> void:
	VNEngine.finish_video()


func _on_video_stopped() -> void:
	_video_blocking = false
	_video_loop = false
	if is_instance_valid(_video_player):
		_video_player.stop()
		_video_player.stream = null
	if is_instance_valid(_video_container):
		_video_container.visible = false
		_video_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if is_instance_valid(_video_skip_hint):
		_video_skip_hint.visible = false


func _on_video_player_finished() -> void:
	if _video_loop and is_instance_valid(_video_player) and _video_player.stream != null:
		_video_player.play()
	else:
		VNEngine.finish_video()


func _on_video_gui_input(event: InputEvent) -> void:
	if _video_blocking and _video_allow_skip and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		VNEngine.finish_video()


func _popup_accent_color(style_name: String) -> Color:
	match style_name:
		"warning": return Color(0.96, 0.62, 0.08, 1.0)
		"error": return Color(0.94, 0.30, 0.30, 1.0)
		"success": return Color(0.22, 0.82, 0.56, 1.0)
		_: return Color(0.35, 0.60, 0.98, 1.0)


func _on_popup_shown(data: Dictionary) -> void:
	_on_popup_closed()
	var is_blocking := bool(data.get("blocking", true))
	var title_txt := String(data.get("title", "Notice"))
	var msg_txt := String(data.get("message", ""))
	var btn_txt := String(data.get("button_text", "OK"))
	var style_name := String(data.get("style", "info"))
	var img_name := String(data.get("image", ""))
	var dur_ms := int(data.get("duration_ms", 0))
	var accent := _popup_accent_color(style_name)

	_popup_blocking = is_blocking
	_popup_layer.visible = true
	_popup_dimmer.visible = is_blocking
	_popup_center.visible = is_blocking
	_popup_toast_anchor.visible = not is_blocking

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(540, 0) if is_blocking else Vector2(460, 0)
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
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
	sb.shadow_size = 16
	card.add_theme_stylebox_override("panel", sb)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	card.add_child(vb)

	var hdr := Label.new()
	hdr.text = title_txt
	hdr.add_theme_font_size_override("font_size", 22 if is_blocking else 18)
	hdr.add_theme_color_override("font_color", accent.lightened(0.28))
	vb.add_child(hdr)

	if not img_name.is_empty():
		var tex := AssetLoader.load_image(img_name)
		if tex != null:
			var tr := TextureRect.new()
			tr.texture = tex
			tr.custom_minimum_size = Vector2(0, 180 if is_blocking else 96)
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			vb.add_child(tr)

	if not msg_txt.is_empty():
		var body := RichTextLabel.new()
		body.bbcode_enabled = true
		body.fit_content = true
		body.scroll_active = false
		body.text = msg_txt
		body.add_theme_font_size_override("normal_font_size", 17 if is_blocking else 15)
		vb.add_child(body)

	if is_blocking:
		var btn_row := HBoxContainer.new()
		btn_row.alignment = BoxContainer.ALIGNMENT_END
		vb.add_child(btn_row)
		var ok_btn := Button.new()
		ok_btn.text = btn_txt if not btn_txt.is_empty() else "OK"
		ok_btn.custom_minimum_size = Vector2(128, 42)
		ok_btn.pressed.connect(func(): VNEngine.dismiss_popup())
		btn_row.add_child(ok_btn)
		_popup_center.add_child(card)
		ok_btn.call_deferred("grab_focus")
	else:
		card.mouse_filter = Control.MOUSE_FILTER_STOP
		card.gui_input.connect(func(ev: InputEvent):
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				_on_popup_closed()
		)
		_popup_toast_anchor.add_child(card)
		var auto_ms := dur_ms if dur_ms > 0 else 3200
		_popup_auto_timer = create_tween()
		_popup_auto_timer.tween_interval(float(auto_ms) / 1000.0)
		_popup_auto_timer.tween_callback(_on_popup_closed)


func _on_popup_closed() -> void:
	_popup_blocking = false
	if _popup_auto_timer != null and _popup_auto_timer.is_valid():
		_popup_auto_timer.kill()
	_popup_auto_timer = null
	if is_instance_valid(_popup_layer):
		_popup_layer.visible = false
	if is_instance_valid(_popup_center):
		for c in _popup_center.get_children():
			c.queue_free()
	if is_instance_valid(_popup_toast_anchor):
		for c in _popup_toast_anchor.get_children():
			c.queue_free()


func _setup_crash_handler_ui() -> void:
	_crash_screen = CrashScreen.new()
	_crash_screen.return_to_menu_requested.connect(func(): VNEngine.show_main_menu())
	_crash_screen.quit_requested.connect(_on_quit_pressed)
	add_child(_crash_screen)


func _on_crash_screen_requested(entry: Dictionary) -> void:
	if is_instance_valid(_crash_screen):
		_crash_screen.show_error(entry)


func _on_dialogue_shown(speaker: String, text: String) -> void:
	_dialog_panel.visible = true
	_name_label.text = speaker
	_name_label.visible = not speaker.is_empty()
	_dialogue_text.text = text
	_continue_hint.visible = false
	_auto_timer = 0.0

	if SettingsManager.text_speed <= 0.0 or text.is_empty():
		_finish_typing()
	else:
		_dialogue_text.visible_characters = 0
		_typing_progress = 0.0
		_typing_active = true


func _on_dialogue_position_changed(pos: Vector2, duration_ms: int, easing: String) -> void:
	if _dialog_tween != null and _dialog_tween.is_valid():
		_dialog_tween.kill()
	if duration_ms <= 0:
		_dialog_panel.position = pos
		return
	_dialog_tween = create_tween()
	var prop := _dialog_tween.tween_property(_dialog_panel, "position", pos, float(duration_ms) / 1000.0)
	EasingHelper.apply_tween_easing(prop, easing)


func _reset_dialog_box_layout() -> void:
	if _dialog_tween != null and _dialog_tween.is_valid():
		_dialog_tween.kill()
	_dialog_panel.position = DEFAULT_DIALOG_POS
	_dialog_panel.size = DEFAULT_DIALOG_SIZE


func _on_choices_presented(options: Array[String]) -> void:
	_on_choices_cleared()
	_choice_container.visible = true
	for i in range(options.size()):
		var btn := Button.new()
		btn.text = options[i]
		btn.custom_minimum_size = Vector2(640, 56)
		var idx := i
		btn.pressed.connect(func(): VNEngine.select_choice(idx))
		_choice_vbox.add_child(btn)


func _on_choices_cleared() -> void:
	_choice_container.visible = false
	for child in _choice_vbox.get_children():
		child.queue_free()


# --- Overlays: History, Save/Load, Settings ---

func _open_overlay(mode: String) -> void:
	_overlay_mode = mode
	_overlay_dimmer.visible = true
	for child in _overlay_body.get_children():
		child.queue_free()

	match mode:
		"history":
			_overlay_title.text = "Dialogue History"
			_overlay_hint.text = "Scroll to review previous dialogue. Press Esc to close."
			_build_history_ui()
		"save":
			_overlay_title.text = "Save Game"
			_overlay_hint.text = "Click a slot to save your progress. Click ✕ to delete a slot."
			_build_slots_ui(true)
		"load":
			_overlay_title.text = "Load Game"
			_overlay_hint.text = "Click a saved slot to resume. Click ✕ to delete a slot."
			_build_slots_ui(false)
		"settings":
			_overlay_title.text = "Settings & Controls"
			_overlay_hint.text = "Space / Enter / Click: Advance  |  A: Auto  |  H: History  |  Esc: Close"
			_build_settings_ui()


func _close_overlay() -> void:
	_overlay_mode = ""
	_overlay_dimmer.visible = false


func _build_history_ui() -> void:
	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_overlay_body.add_child(scroll)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 10)
	scroll.add_child(vbox)

	if VNEngine.backlog.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "No dialogue history yet."
		empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vbox.add_child(empty_lbl)
		return

	for entry in VNEngine.backlog:
		var card := PanelContainer.new()
		card.theme_type_variation = &"HistoryEntry"
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var inner := VBoxContainer.new()
		inner.add_theme_constant_override("separation", 4)
		card.add_child(inner)

		var sp: String = entry.get("speaker", "")
		if not sp.is_empty():
			var sp_lbl := Label.new()
			sp_lbl.text = sp
			sp_lbl.theme_type_variation = &"NameLabel"
			sp_lbl.add_theme_font_size_override("font_size", 17)
			inner.add_child(sp_lbl)

		var txt := RichTextLabel.new()
		txt.bbcode_enabled = true
		txt.fit_content = true
		txt.scroll_active = false
		txt.text = String(entry.get("text", ""))
		txt.add_theme_font_size_override("normal_font_size", 16)
		inner.add_child(txt)
		vbox.add_child(card)

	await get_tree().process_frame
	if is_instance_valid(scroll):
		scroll.scroll_vertical = int(scroll.get_v_scroll_bar().max_value)


func _build_slots_ui(is_save_mode: bool) -> void:
	var grid := GridContainer.new()
	grid.columns = 3
	grid.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	_overlay_body.add_child(grid)

	for slot in range(1, SaveManager.MAX_SLOTS + 1):
		var data := SaveManager.load_slot(slot)
		var filled := not data.is_empty()

		var holder := Control.new()
		holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
		holder.custom_minimum_size = Vector2(210, 125)
		grid.add_child(holder)

		var btn := Button.new()
		btn.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.clip_text = true
		holder.add_child(btn)

		var slot_vbox := VBoxContainer.new()
		slot_vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		slot_vbox.offset_left = 10
		slot_vbox.offset_top = 8
		slot_vbox.offset_right = -10
		slot_vbox.offset_bottom = -8
		slot_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(slot_vbox)

		var top_row := HBoxContainer.new()
		top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot_vbox.add_child(top_row)

		var title_lbl := Label.new()
		title_lbl.text = "Slot %d" % slot
		title_lbl.add_theme_font_size_override("font_size", 16)
		title_lbl.add_theme_color_override("font_color", Color(1.0, 0.82, 0.45) if filled else Color(0.65, 0.65, 0.72))
		title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top_row.add_child(title_lbl)

		if filled:
			var thumb := SaveManager.load_thumbnail(slot)
			if thumb != null:
				var tex_rect := TextureRect.new()
				tex_rect.texture = thumb
				tex_rect.custom_minimum_size = Vector2(0, 48)
				tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
				tex_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
				slot_vbox.add_child(tex_rect)

			var desc_lbl := Label.new()
			desc_lbl.text = String(data.get("description", "..."))
			desc_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			desc_lbl.add_theme_font_size_override("font_size", 12)
			desc_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			slot_vbox.add_child(desc_lbl)

			var time_lbl := Label.new()
			time_lbl.text = "%s  (Step %d)" % [String(data.get("timestamp", "")), int(data.get("step_index", 0))]
			time_lbl.add_theme_font_size_override("font_size", 11)
			time_lbl.add_theme_color_override("font_color", Color(0.65, 0.85, 0.7))
			time_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			slot_vbox.add_child(time_lbl)

			var del_btn := Button.new()
			del_btn.text = "✕"
			del_btn.theme_type_variation = &"CloseButton"
			del_btn.custom_minimum_size = Vector2(26, 26)
			del_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
			del_btn.offset_left = -32
			del_btn.offset_top = 6
			del_btn.offset_right = -6
			del_btn.offset_bottom = 32
			var del_slot := slot
			del_btn.pressed.connect(func():
				SaveManager.delete_slot(del_slot)
				_open_overlay("save" if is_save_mode else "load")
			)
			holder.add_child(del_btn)
		else:
			var empty_lbl := Label.new()
			empty_lbl.text = "Empty Slot"
			empty_lbl.add_theme_font_size_override("font_size", 14)
			empty_lbl.add_theme_color_override("font_color", Color(0.6, 0.6, 0.68))
			empty_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			slot_vbox.add_child(empty_lbl)
			btn.disabled = not is_save_mode

		var captured_slot := slot
		btn.pressed.connect(func():
			if is_save_mode:
				_save_with_thumbnail(captured_slot)
			else:
				_close_overlay()
				VNEngine.load_from_slot(captured_slot)
		)


func _save_with_thumbnail(slot: int) -> void:
	# Briefly hide overlay to capture a clean stage screenshot for the save slot!
	_overlay_dimmer.visible = false
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	VNEngine.save_to_slot(slot, img)
	_open_overlay("save")


func _build_settings_ui() -> void:
	var vbox := VBoxContainer.new()
	vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vbox.add_theme_constant_override("separation", 18)
	_overlay_body.add_child(vbox)

	_add_slider_row(vbox, "Music Volume", 0.0, 1.0, 0.05, SettingsManager.music_volume, func(v: float):
		SettingsManager.music_volume = v
		SettingsManager.save_settings()
	)
	_add_slider_row(vbox, "SFX Volume", 0.0, 1.0, 0.05, SettingsManager.sfx_volume, func(v: float):
		SettingsManager.sfx_volume = v
		SettingsManager.save_settings()
	)
	_add_slider_row(vbox, "Text Speed (chars/s, 0 = instant)", 0.0, 120.0, 5.0, SettingsManager.text_speed, func(v: float):
		SettingsManager.text_speed = v
		SettingsManager.save_settings()
	)
	_add_slider_row(vbox, "Auto-Read Delay (sec)", 0.5, 5.0, 0.1, SettingsManager.auto_delay, func(v: float):
		SettingsManager.auto_delay = v
		SettingsManager.save_settings()
	)

	var fs_row := HBoxContainer.new()
	fs_row.add_theme_constant_override("separation", 16)
	var fs_lbl := Label.new()
	fs_lbl.text = "Fullscreen"
	fs_lbl.custom_minimum_size = Vector2(280, 0)
	fs_row.add_child(fs_lbl)
	var fs_check := CheckButton.new()
	fs_check.button_pressed = WindowController.is_fullscreen()
	fs_check.toggled.connect(func(on: bool):
		SettingsManager.fullscreen = on
		SettingsManager.save_settings()
		WindowController.set_fullscreen(on, true)
	)
	fs_row.add_child(fs_check)
	vbox.add_child(fs_row)

	var os_row := HBoxContainer.new()
	os_row.add_theme_constant_override("separation", 16)
	var os_lbl := Label.new()
	os_lbl.text = "Allow OS 4th-Wall Effects"
	os_lbl.tooltip_text = "Enable/disable desktop wallpaper changes, OS popups, notifications, browser links, window manipulation, sub-windows, and force-close"
	os_lbl.custom_minimum_size = Vector2(280, 0)
	os_row.add_child(os_lbl)
	var os_check := CheckButton.new()
	os_check.button_pressed = SettingsManager.allow_os_effects
	os_check.toggled.connect(func(on: bool):
		SettingsManager.allow_os_effects = on
		SettingsManager.save_settings()
	)
	os_row.add_child(os_check)
	vbox.add_child(os_row)

	var crash_row := HBoxContainer.new()
	crash_row.add_theme_constant_override("separation", 16)
	var crash_lbl := Label.new()
	crash_lbl.text = "Show In-Game Error Screen"
	crash_lbl.tooltip_text = "Show the Ren'Py-style report screen when a runtime or script error occurs"
	crash_lbl.custom_minimum_size = Vector2(280, 0)
	crash_row.add_child(crash_lbl)
	var crash_check := CheckButton.new()
	crash_check.button_pressed = SettingsManager.show_in_game_crash_screen
	crash_check.toggled.connect(func(on: bool):
		SettingsManager.show_in_game_crash_screen = on
		SettingsManager.save_settings()
	)
	crash_row.add_child(crash_check)
	vbox.add_child(crash_row)

	var rep_row := HBoxContainer.new()
	rep_row.add_theme_constant_override("separation", 16)
	var rep_lbl := Label.new()
	rep_lbl.text = "Allow Optional Error Reporting"
	rep_lbl.tooltip_text = "Opt in to sending crash tracebacks when clicking 'Send Error Report'"
	rep_lbl.custom_minimum_size = Vector2(280, 0)
	rep_row.add_child(rep_lbl)
	var rep_check := CheckButton.new()
	rep_check.button_pressed = SettingsManager.enable_error_reporting
	rep_check.toggled.connect(func(on: bool):
		SettingsManager.enable_error_reporting = on
		SettingsManager.save_settings()
	)
	rep_row.add_child(rep_check)
	vbox.add_child(rep_row)

	if MetaOS.has_wallpaper_backup():
		var wp_btn := Button.new()
		wp_btn.text = "Restore Original Desktop Wallpaper"
		wp_btn.pressed.connect(func():
			MetaOS.restore_wallpaper()
			wp_btn.disabled = true
			wp_btn.text = "Desktop Wallpaper Restored"
		)
		vbox.add_child(wp_btn)


func _add_slider_row(parent: VBoxContainer, label_text: String, min_v: float, max_v: float, step_v: float, current_v: float, on_change: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	parent.add_child(row)

	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(280, 0)
	row.add_child(lbl)

	var slider := HSlider.new()
	slider.min_value = min_v
	slider.max_value = max_v
	slider.step = step_v
	slider.value = current_v
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(slider)

	var val_lbl := Label.new()
	val_lbl.custom_minimum_size = Vector2(64, 0)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val_lbl.text = "%.2f" % current_v if step_v < 1.0 else str(int(current_v))
	row.add_child(val_lbl)

	slider.value_changed.connect(func(v: float):
		val_lbl.text = "%.2f" % v if step_v < 1.0 else str(int(v))
		on_change.call(v)
	)
