extends Node
## Controls main OS window effects (shake, slide, center, resize, title, fullscreen)
## and manages floating multi-window SubWindow instances.

const SUB_WINDOW_SCENE := preload("res://ui/sub_window.tscn")

var _pos_tween: Tween
var _size_tween: Tween
var _shake_tween: Tween
var _sub_windows: Dictionary = {} # id: String -> SubWindow
var _target_window: Window = null


func set_target_window(win: Window) -> void:
	_kill_pos_tween()
	_kill_size_tween()
	if _shake_tween != null and _shake_tween.is_valid():
		_shake_tween.kill()
	_target_window = win


func get_target_window() -> Window:
	return _get_main_window()


func _get_main_window() -> Window:
	if is_instance_valid(_target_window):
		return _target_window
	return get_tree().root


func _get_usable_screen_rect() -> Rect2i:
	var win := _get_main_window()
	var screen := win.current_screen
	return DisplayServer.screen_get_usable_rect(screen)


func is_os_effects_enabled() -> bool:
	var sm := get_node_or_null("/root/SettingsManager")
	if sm != null:
		return bool(sm.get("allow_os_effects"))
	return true


func _allow_window_effect(action_name: String, force: bool) -> bool:
	if force or is_os_effects_enabled():
		return true
	push_warning("[WindowController] %s suppressed (OS 4th-Wall Effects disabled in Settings)." % action_name)
	return false


func set_title(title: String, force: bool = false) -> bool:
	if not _allow_window_effect("set_title", force):
		return false
	_get_main_window().title = title
	return true


func get_title() -> String:
	return _get_main_window().title


func set_fullscreen(enabled: bool, force: bool = false) -> bool:
	if not _allow_window_effect("set_fullscreen", force):
		return false
	var win := _get_main_window()
	if enabled:
		win.mode = Window.MODE_FULLSCREEN
	else:
		win.mode = Window.MODE_WINDOWED
	return true


func is_fullscreen() -> bool:
	var m := _get_main_window().mode
	return m == Window.MODE_FULLSCREEN or m == Window.MODE_EXCLUSIVE_FULLSCREEN


func set_window_position(x: int, y: int, force: bool = false) -> bool:
	if not _allow_window_effect("set_window_position", force):
		return false
	_kill_pos_tween()
	if is_fullscreen():
		set_fullscreen(false, force)
	_get_main_window().position = Vector2i(x, y)
	return true


func get_window_position() -> Vector2i:
	return _get_main_window().position


func set_window_size(width: int, height: int, force: bool = false) -> bool:
	if not _allow_window_effect("set_window_size", force):
		return false
	_kill_size_tween()
	if is_fullscreen():
		set_fullscreen(false, force)
	_get_main_window().size = Vector2i(width, height)
	return true


func get_window_size() -> Vector2i:
	return _get_main_window().size


func center_window(duration_ms: int = 0, easing: String = "EASE_IN_OUT_CUBIC", force: bool = false) -> bool:
	if not _allow_window_effect("center_window", force):
		return false
	if is_fullscreen():
		return false
	var win := _get_main_window()
	var rect := _get_usable_screen_rect()
	var target := rect.position + (rect.size - win.size) / 2
	if duration_ms <= 0:
		return set_window_position(target.x, target.y, force)
	else:
		return slide_window(target.x, target.y, duration_ms, easing, force)


func slide_window(target_x: int, target_y: int, duration_ms: int, easing: String = "EASE_IN_OUT_CUBIC", force: bool = false) -> bool:
	if not _allow_window_effect("slide_window", force):
		return false
	if is_fullscreen():
		set_fullscreen(false, force)
	_kill_pos_tween()
	var win := _get_main_window()
	var start := Vector2(win.position)
	var target := Vector2(target_x, target_y)
	if duration_ms <= 0:
		win.position = Vector2i(target_x, target_y)
		return true
	_pos_tween = create_tween()
	var method_tw := _pos_tween.tween_method(
		func(p: Vector2): win.position = Vector2i(roundi(p.x), roundi(p.y)),
		start,
		target,
		float(duration_ms) / 1000.0
	)
	EasingHelper.apply_tween_easing(method_tw, easing)
	return true


func resize_window(target_w: int, target_h: int, duration_ms: int, easing: String = "EASE_IN_OUT_CUBIC", keep_centered: bool = false, force: bool = false) -> bool:
	if not _allow_window_effect("resize_window", force):
		return false
	if is_fullscreen():
		set_fullscreen(false, force)
	_kill_size_tween()
	var win := _get_main_window()
	var start := Vector2(win.size)
	var target := Vector2(target_w, target_h)
	var rect := _get_usable_screen_rect()
	if duration_ms <= 0:
		win.size = Vector2i(target_w, target_h)
		if keep_centered:
			win.position = rect.position + (rect.size - win.size) / 2
		return true
	_size_tween = create_tween()
	var method_tw := _size_tween.tween_method(
		func(s: Vector2):
			var sz := Vector2i(maxi(320, roundi(s.x)), maxi(240, roundi(s.y)))
			win.size = sz
			if keep_centered:
				win.position = rect.position + (rect.size - sz) / 2,
		start,
		target,
		float(duration_ms) / 1000.0
	)
	EasingHelper.apply_tween_easing(method_tw, easing)
	return true


func shake_window(intensity: int, duration_ms: int, force: bool = false) -> bool:
	if not _allow_window_effect("shake_window", force):
		return false
	if is_fullscreen():
		return false
	if _shake_tween != null and _shake_tween.is_valid():
		_shake_tween.kill()
	var win := _get_main_window()
	var origin := win.position
	var steps := maxi(4, int(duration_ms / 25.0))
	var step_sec := (float(duration_ms) / 1000.0) / float(steps)
	_shake_tween = create_tween()
	for i in range(steps):
		var ox := randi_range(-intensity, intensity)
		var oy := randi_range(-intensity, intensity)
		_shake_tween.tween_callback(func(): win.position = origin + Vector2i(ox, oy))
		_shake_tween.tween_interval(step_sec)
	_shake_tween.tween_callback(func(): win.position = origin)
	return true


func _kill_pos_tween() -> void:
	if _pos_tween != null and _pos_tween.is_valid():
		_pos_tween.kill()


func _kill_size_tween() -> void:
	if _size_tween != null and _size_tween.is_valid():
		_size_tween.kill()


# --- Multi-Window (SubWindow) API ---

func create_sub_window(id: String, title: String, width: int, height: int, force: bool = false) -> bool:
	if not _allow_window_effect("create_sub_window", force):
		return false
	close_sub_window(id)
	var sw: Window = SUB_WINDOW_SCENE.instantiate()
	sw.title = title
	sw.size = Vector2i(width, height)
	sw.visible = true
	sw.close_requested.connect(func(): close_sub_window(id))
	get_tree().root.add_child(sw)
	_sub_windows[id] = sw
	return true


func close_sub_window(id: String) -> void:
	if _sub_windows.has(id):
		var sw = _sub_windows[id]
		_sub_windows.erase(id)
		if is_instance_valid(sw):
			sw.queue_free()


func close_all_sub_windows() -> void:
	for id in _sub_windows.keys():
		close_sub_window(id)


func set_sub_window_position(id: String, x: int, y: int) -> void:
	var sw = _sub_windows.get(id)
	if is_instance_valid(sw):
		sw.position = Vector2i(x, y)


func set_sub_window_background(id: String, image_name: String) -> void:
	var sw = _sub_windows.get(id)
	if is_instance_valid(sw):
		sw.set_background(image_name)


func show_character_in_sub_window(id: String, char_name: String, image_name: String, x: float, y: float, scale_factor: float = 1.0) -> void:
	var sw = _sub_windows.get(id)
	if is_instance_valid(sw):
		sw.show_character(char_name, image_name, x, y, scale_factor)


func move_character_in_sub_window(id: String, char_name: String, x: float, y: float) -> void:
	var sw = _sub_windows.get(id)
	if is_instance_valid(sw):
		sw.move_character(char_name, x, y)


func sub_window_say(id: String, speaker: String, text: String) -> void:
	var sw = _sub_windows.get(id)
	if is_instance_valid(sw):
		sw.set_dialogue(speaker, text)
