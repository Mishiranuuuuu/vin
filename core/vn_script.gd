class_name VNScript
extends RefCounted
## Base class for all VisualBean-style stories in Godot.
## Subclass this and override `func run() -> void:` using `await say(...)`,
## `await menu(...)`, `show_char(...)`, `window_shake(...)`, etc.

var _engine: Node
var _run_id: int = -1


func _bind(engine: Node, run_id: int) -> void:
	_engine = engine
	_run_id = run_id


func is_aborted() -> bool:
	return _engine == null or _engine.get_run_id() != _run_id


func is_skipping() -> bool:
	return _engine != null and _engine.is_skipping()


func run() -> void:
	pass


# --- Dialogue & Flow ---

func say(speaker: String, text: String) -> bool:
	return await _engine.say(_run_id, speaker, text)


func narrator(text: String) -> bool:
	return await _engine.say(_run_id, "", text)


func menu(options: Array[String]) -> int:
	return await _engine.prompt_choice(_run_id, options)


func sleep(duration_ms: int) -> bool:
	return await _engine.wait_ms(_run_id, duration_ms)


func popup(title: String, message: String, button_text: String = "OK", style: String = "info", image_name: String = "", blocking: bool = true, duration_ms: int = 0) -> bool:
	return await _engine.show_popup(_run_id, title, message, button_text, style, image_name, blocking, duration_ms)


# --- Stage: Backgrounds & Characters ---

func scene(background_name: String) -> void:
	_engine.set_background(_run_id, background_name)


func show_char(char_name: String, image_name: String, x: float = -1.0, y: float = -1.0, scale_factor: float = -1.0) -> void:
	_engine.show_character(_run_id, char_name, image_name, x, y, scale_factor)


func move_char(char_name: String, x: float, y: float, duration_ms: int = 0, easing: String = "EASE_IN_OUT_CUBIC") -> void:
	_engine.move_character(_run_id, char_name, x, y, duration_ms, easing)


func scale_char(char_name: String, factor: float, duration_ms: int = 0, easing: String = "EASE_IN_OUT_CUBIC") -> void:
	_engine.scale_character(_run_id, char_name, factor, duration_ms, easing)


func hide_char(char_name: String) -> void:
	_engine.hide_character(_run_id, char_name)


# --- Overlay Images & Video ---

func show_image(id: String, image_name: String, fit: String = "center", x: float = 640.0, y: float = 320.0, scale_factor: float = 0.75, layer: String = "below_dialogue", duration_ms: int = 300) -> void:
	_engine.show_image(_run_id, id, image_name, fit, x, y, scale_factor, layer, duration_ms)


func hide_image(id: String = "all", duration_ms: int = 300) -> void:
	_engine.hide_image(_run_id, id, duration_ms)


func play_video(video_name: String, loop: bool = false, wait_until_finished: bool = true, allow_skip: bool = true, layer: String = "above_dialogue", volume: float = 1.0, fit: String = "contain") -> bool:
	return await _engine.play_video(_run_id, video_name, loop, wait_until_finished, allow_skip, layer, volume, fit)


func stop_video() -> void:
	_engine.stop_video(_run_id)


# --- Shaders & Post-FX ---

func set_shader(shader_name: String, target: String = "screen", character: String = "", intensity: float = 0.65, uniforms: Dictionary = {}, duration_ms: int = 0, easing: String = "EASE_OUT_CUBIC") -> void:
	_engine.apply_shader(_run_id, shader_name, target, character, intensity, uniforms, duration_ms, easing)


func clear_shader(target: String = "screen", character: String = "", duration_ms: int = 0) -> void:
	_engine.clear_shader(_run_id, target, character, duration_ms)


# --- Audio ---

func play_music(track_name: String, loop: bool = true) -> void:
	_engine.play_music(_run_id, track_name, loop)


func stop_music() -> void:
	_engine.stop_music(_run_id)


func play_sound(sfx_name: String) -> void:
	_engine.play_sound(_run_id, sfx_name)


# --- Dialog Box Manipulation ---

func dialog_pos(x: float, y: float) -> void:
	_engine.set_dialog_position(_run_id, x, y, 0, "LINEAR")


func dialog_slide(x: float, y: float, duration_ms: int, easing: String = "EASE_IN_OUT_CUBIC") -> void:
	_engine.set_dialog_position(_run_id, x, y, duration_ms, easing)


func dialog_reset() -> void:
	_engine.reset_dialog_position(_run_id)


# --- Window Manipulation (Meta) ---

func window_title(title: String) -> void:
	if is_aborted() or is_skipping():
		return
	WindowController.set_title(title)


func window_move(x: int, y: int) -> void:
	if is_aborted() or is_skipping():
		return
	WindowController.set_window_position(x, y)


func window_slide(x: int, y: int, duration_ms: int, easing: String = "EASE_IN_OUT_CUBIC") -> void:
	if is_aborted() or is_skipping():
		return
	WindowController.slide_window(x, y, duration_ms, easing)


func window_center(duration_ms: int = 0, easing: String = "EASE_IN_OUT_CUBIC") -> void:
	if is_aborted() or is_skipping():
		return
	WindowController.center_window(duration_ms, easing)


func window_size(width: int, height: int) -> void:
	if is_aborted() or is_skipping():
		return
	WindowController.set_window_size(width, height)


func resize_window(width: int, height: int, duration_ms: int, easing: String = "EASE_IN_OUT_CUBIC") -> void:
	if is_aborted() or is_skipping():
		return
	WindowController.resize_window(width, height, duration_ms, easing, false)


func resize_window_centered(width: int, height: int, duration_ms: int, easing: String = "EASE_IN_OUT_CUBIC") -> void:
	if is_aborted() or is_skipping():
		return
	WindowController.resize_window(width, height, duration_ms, easing, true)


func window_shake(intensity: int, duration_ms: int) -> void:
	if is_aborted() or is_skipping():
		return
	WindowController.shake_window(intensity, duration_ms)


func window_fullscreen(enabled: bool) -> void:
	if is_aborted() or is_skipping():
		return
	WindowController.set_fullscreen(enabled)


# --- Sub-Windows (Multi-Window Support) ---

func create_sub_window(id: String, title: String, width: int, height: int) -> void:
	if is_aborted() or is_skipping():
		return
	WindowController.create_sub_window(id, title, width, height)


func close_sub_window(id: String) -> void:
	if is_aborted() or is_skipping():
		return
	WindowController.close_sub_window(id)


func sub_window_pos(id: String, x: int, y: int) -> void:
	if is_aborted() or is_skipping():
		return
	WindowController.set_sub_window_position(id, x, y)


func sub_window_bg(id: String, image_name: String) -> void:
	if is_aborted() or is_skipping():
		return
	WindowController.set_sub_window_background(id, image_name)


func show_in_sub_window(id: String, char_name: String, image_name: String, x: float, y: float, scale_factor: float = 1.0) -> void:
	if is_aborted() or is_skipping():
		return
	WindowController.show_character_in_sub_window(id, char_name, image_name, x, y, scale_factor)


func move_in_sub_window(id: String, char_name: String, x: float, y: float) -> void:
	if is_aborted() or is_skipping():
		return
	WindowController.move_character_in_sub_window(id, char_name, x, y)


func sub_window_say(id: String, speaker: String, text: String) -> void:
	if is_aborted() or is_skipping():
		return
	WindowController.sub_window_say(id, speaker, text)


# --- OS Fourth-Wall Meta Features ---

func fake_error(title: String, message: String) -> void:
	if is_aborted() or is_skipping():
		return
	MetaOS.fake_error(title, message)


func open_web(url: String) -> void:
	if is_aborted() or is_skipping():
		return
	MetaOS.open_website(url)


func notify(title: String, message: String) -> void:
	if is_aborted() or is_skipping():
		return
	MetaOS.show_notification(title, message)


func get_wallpaper() -> String:
	if is_aborted() or is_skipping():
		return ""
	return MetaOS.get_wallpaper()


func change_wallpaper(image_path: String) -> bool:
	if is_aborted() or is_skipping():
		return false
	return MetaOS.change_wallpaper(image_path)


func restore_wallpaper() -> bool:
	if is_aborted() or is_skipping():
		return false
	return MetaOS.restore_wallpaper()


func force_close_window() -> void:
	_engine.force_close_window(_run_id)


func play_timeline(path_or_project: Variant, start_sequence: String = "") -> void:
	var data: Dictionary = {}
	if path_or_project is String:
		data = TimelineData.load_from_file(path_or_project)
	elif path_or_project is Dictionary:
		data = path_or_project
	if data.is_empty():
		return
	var runner := TimelineRunner.new(data, start_sequence)
	runner._bind(_engine, _run_id)
	await runner.run()


func report_error(summary: String, detail: String = "") -> void:
	var ch := _engine.get_node_or_null("/root/CrashHandler") if (_engine != null and is_instance_valid(_engine)) else null
	if ch != null:
		ch.call("report_error", summary, detail)
	else:
		push_error("[VNScript] %s (%s)" % [summary, detail])
