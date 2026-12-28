extends Node
## Central Visual Novel engine autoload.
## Manages story execution, replay-based save/load, characters, backgrounds,
## backlog, auto-read mode, and coordinates with the active UI stage.

signal state_changed
signal background_changed(image_name: String)
signal character_updated(char_name: String, data: Dictionary)
signal character_moved(char_name: String, target: Vector2, duration_ms: int, easing: String)
signal character_scaled(char_name: String, target_scale: float, duration_ms: int, easing: String)
signal character_hidden(char_name: String)
signal characters_cleared
signal shader_applied(target: String, character: String, shader_name: String, intensity: float, uniforms: Dictionary, duration_ms: int, easing: String)
signal shader_cleared(target: String, character: String, duration_ms: int)
signal shaders_cleared
signal image_shown(id: String, data: Dictionary, duration_ms: int)
signal image_hidden(id: String, duration_ms: int)
signal images_cleared
signal video_started(data: Dictionary)
signal video_stopped
signal popup_shown(data: Dictionary)
signal popup_closed
signal dialogue_shown(speaker: String, text: String)
signal dialogue_position_changed(pos: Vector2, duration_ms: int, easing: String)
signal dialogue_position_reset
signal choices_presented(options: Array[String])
signal choices_cleared
signal main_menu_toggled(visible: bool)
signal auto_mode_changed(enabled: bool)
signal game_window_close_requested
signal _advance_triggered
signal _choice_picked(index: int)
signal _popup_dismissed
signal _video_finished
signal _run_cancelled

const DEFAULT_TITLE := "VisualBean Godot"

var current_background: String = ""
var current_speaker: String = ""
var current_dialogue: String = ""
var current_sequence_name: String = ""
var current_beat_index: int = 0
var visible_characters: Dictionary = {} # name -> { "image": String, "pos": Vector2, "scale": float }
var active_shaders: Dictionary = {} # slot_key -> { "shader", "target", "character", "intensity", "uniforms" }
var visible_images: Dictionary = {} # id -> { "id", "image", "fit", "x", "y", "scale", "layer" }
var active_video: Dictionary = {} # { "video", "loop", "wait_until_finished", "allow_skip", "layer", "volume", "fit" }
var custom_dialog_pos: Variant = null # Vector2 or null
var backlog: Array[Dictionary] = [] # [{ "speaker": String, "text": String }]

var auto_mode: bool = false
var is_main_menu: bool = true
var launched_from_studio: bool = false
var playing_in_subwindow: bool = false
var studio_project_data: Dictionary = {}
var studio_project_path: String = "res://timelines/sakura_demo.vntl.json"
var studio_start_sequence: String = ""
var studio_auto_start_game: bool = false

var _run_id: int = 0
var _story_factory: Callable
var _current_step: int = 0
var _target_step: int = -1
var _choice_history: Array[int] = []
var _choice_replay: Array[int] = []
var _choice_replay_index: int = 0
var _waiting_for_advance: bool = false
var _waiting_for_choice: bool = false
var _waiting_for_popup: bool = false
var _waiting_for_video: bool = false
var _intended_music: String = ""


func register_story(factory: Callable) -> void:
	_story_factory = factory


func get_run_id() -> int:
	return _run_id


func is_skipping() -> bool:
	return _target_step >= 0 and _current_step < _target_step


func show_main_menu() -> void:
	_cancel_active_run()
	WindowController.close_all_sub_windows()
	_reset_visual_state()
	is_main_menu = true
	WindowController.set_title(DEFAULT_TITLE, true)
	AudioManager.play_music("Enjoy", true)
	main_menu_toggled.emit(true)


func start_new_game() -> void:
	if not _story_factory.is_valid():
		push_error("[VNEngine] No story registered!")
		return
	_cancel_active_run()
	WindowController.close_all_sub_windows()
	_reset_visual_state()
	is_main_menu = false
	_current_step = 0
	_target_step = -1
	_choice_history.clear()
	_choice_replay.clear()
	_choice_replay_index = 0
	AudioManager.stop_music()
	main_menu_toggled.emit(false)
	_launch_story(_run_id)


func toggle_auto_mode() -> void:
	set_auto_mode(not auto_mode)


func set_auto_mode(enabled: bool) -> void:
	if auto_mode == enabled:
		return
	auto_mode = enabled
	auto_mode_changed.emit(auto_mode)


func advance_dialogue() -> void:
	if _waiting_for_advance:
		_waiting_for_advance = false
		_advance_triggered.emit()


func select_choice(index: int) -> void:
	if _waiting_for_choice:
		_waiting_for_choice = false
		choices_cleared.emit()
		_choice_picked.emit(index)


func dismiss_popup() -> void:
	if _waiting_for_popup:
		_waiting_for_popup = false
		popup_closed.emit()
		_popup_dismissed.emit()
	else:
		popup_closed.emit()


func finish_video() -> void:
	var was_blocking := _waiting_for_video
	_waiting_for_video = false
	if was_blocking or not bool(active_video.get("loop", false)):
		active_video = {}
	video_stopped.emit()
	if was_blocking:
		_video_finished.emit()


func _cancel_active_run() -> void:
	_run_id += 1
	_waiting_for_advance = false
	_waiting_for_choice = false
	_waiting_for_popup = false
	_waiting_for_video = false
	choices_cleared.emit()
	popup_closed.emit()
	video_stopped.emit()
	_run_cancelled.emit()
	_advance_triggered.emit()
	_choice_picked.emit(-1)
	_popup_dismissed.emit()
	_video_finished.emit()


func _reset_visual_state() -> void:
	current_background = ""
	current_speaker = ""
	current_dialogue = ""
	current_sequence_name = ""
	current_beat_index = 0
	visible_characters.clear()
	active_shaders.clear()
	visible_images.clear()
	active_video = {}
	custom_dialog_pos = null
	backlog.clear()
	_intended_music = ""
	set_auto_mode(false)
	background_changed.emit("")
	characters_cleared.emit()
	shaders_cleared.emit()
	images_cleared.emit()
	video_stopped.emit()
	popup_closed.emit()
	dialogue_position_reset.emit()
	dialogue_shown.emit("", "")


func _launch_story(my_run_id: int) -> void:
	var story: VNScript = _story_factory.call()
	story._bind(self, my_run_id)
	# Defer one frame so UI finishes transitioning cleanly.
	await get_tree().process_frame
	if my_run_id != _run_id:
		return
	await story.run()
	if my_run_id == _run_id and not is_main_menu:
		# Story completed normally; return to main menu after a beat.
		await wait_ms(my_run_id, 600)
		if my_run_id == _run_id:
			show_main_menu()


# --- Story Commands ---

func set_background(run_id: int, image_name: String) -> void:
	if run_id != _run_id or is_skipping():
		return
	current_background = image_name
	background_changed.emit(image_name)


func show_character(run_id: int, char_name: String, image_name: String, x: float = -1.0, y: float = -1.0, scale_factor: float = -1.0) -> void:
	if run_id != _run_id or is_skipping():
		return
	var existing: Dictionary = visible_characters.get(char_name, {})
	var pos: Vector2 = existing.get("pos", Vector2(440.0, 50.0))
	if x >= -2000.0 and y >= -2000.0 and (x != -1.0 or y != -1.0):
		pos = Vector2(x, y)
	var sc: float = existing.get("scale", 1.0)
	if scale_factor > 0.0:
		sc = scale_factor
	var data := {"image": image_name, "pos": pos, "scale": sc}
	visible_characters[char_name] = data
	character_updated.emit(char_name, data)


func move_character(run_id: int, char_name: String, x: float, y: float, duration_ms: int = 0, easing: String = "EASE_IN_OUT_CUBIC") -> void:
	if run_id != _run_id or not visible_characters.has(char_name):
		return
	var target := Vector2(x, y)
	visible_characters[char_name]["pos"] = target
	if is_skipping():
		return
	character_moved.emit(char_name, target, duration_ms, easing)


func scale_character(run_id: int, char_name: String, factor: float, duration_ms: int = 0, easing: String = "EASE_IN_OUT_CUBIC") -> void:
	if run_id != _run_id or not visible_characters.has(char_name):
		return
	visible_characters[char_name]["scale"] = factor
	if is_skipping():
		return
	character_scaled.emit(char_name, factor, duration_ms, easing)


func hide_character(run_id: int, char_name: String) -> void:
	if run_id != _run_id:
		return
	visible_characters.erase(char_name)
	if is_skipping():
		return
	character_hidden.emit(char_name)


func apply_shader(run_id: int, shader_name: String, target: String = "screen", character: String = "", intensity: float = 0.65, uniforms: Dictionary = {}, duration_ms: int = 0, easing: String = "EASE_OUT_CUBIC") -> void:
	if run_id != _run_id:
		return
	var slot := ShaderLibrary.target_slot_key(target, character)
	var entry := {
		"shader": shader_name,
		"target": target,
		"character": character,
		"intensity": clampf(intensity, 0.0, 1.0),
		"uniforms": uniforms.duplicate(true),
	}
	active_shaders[slot] = entry
	if is_skipping():
		return
	shader_applied.emit(target, character, shader_name, float(entry["intensity"]), entry["uniforms"], duration_ms, easing)


func clear_shader(run_id: int, target: String = "screen", character: String = "", duration_ms: int = 0) -> void:
	if run_id != _run_id:
		return
	if target == "all":
		active_shaders.clear()
		if not is_skipping():
			shaders_cleared.emit()
		return
	active_shaders.erase(ShaderLibrary.target_slot_key(target, character))
	if is_skipping():
		return
	shader_cleared.emit(target, character, duration_ms)


func show_image(run_id: int, id: String, image_name: String, fit: String = "center", x: float = 640.0, y: float = 320.0, scale_factor: float = 0.75, layer: String = "below_dialogue", duration_ms: int = 300) -> void:
	if run_id != _run_id:
		return
	var img_id := id if not id.is_empty() else "cg_1"
	var data := {
		"id": img_id,
		"image": image_name,
		"fit": fit,
		"x": x,
		"y": y,
		"scale": scale_factor,
		"layer": layer,
	}
	visible_images[img_id] = data
	if is_skipping():
		return
	image_shown.emit(img_id, data, duration_ms)


func hide_image(run_id: int, id: String = "all", duration_ms: int = 300) -> void:
	if run_id != _run_id:
		return
	if id == "all" or id.is_empty():
		visible_images.clear()
		if not is_skipping():
			images_cleared.emit()
		return
	visible_images.erase(id)
	if is_skipping():
		return
	image_hidden.emit(id, duration_ms)


func play_video(run_id: int, video_name: String, loop: bool = false, wait_until_finished: bool = true, allow_skip: bool = true, layer: String = "above_dialogue", volume: float = 1.0, fit: String = "contain") -> bool:
	if run_id != _run_id:
		return false
	var data := {
		"video": video_name,
		"loop": loop,
		"wait_until_finished": wait_until_finished,
		"allow_skip": allow_skip,
		"layer": layer,
		"volume": clampf(volume, 0.0, 1.0),
		"fit": fit,
	}
	if wait_until_finished:
		_current_step += 1
		if _target_step >= 0 and _current_step < _target_step:
			return true
		if _target_step >= 0 and _current_step >= _target_step:
			_target_step = -1
		if video_name.is_empty():
			return true
		active_video = data
		_waiting_for_video = true
		video_started.emit(data)
		await _video_finished
		return run_id == _run_id
	else:
		if video_name.is_empty():
			stop_video(run_id)
			return true
		active_video = data
		if is_skipping():
			return true
		video_started.emit(data)
		return true


func stop_video(run_id: int) -> void:
	if run_id != _run_id:
		return
	active_video = {}
	if _waiting_for_video:
		_waiting_for_video = false
		video_stopped.emit()
		_video_finished.emit()
	elif not is_skipping():
		video_stopped.emit()


func show_popup(run_id: int, title: String, message: String, button_text: String = "OK", style: String = "info", image_name: String = "", blocking: bool = true, duration_ms: int = 0) -> bool:
	if run_id != _run_id:
		return false
	var data := {
		"title": title,
		"message": message,
		"button_text": button_text if not button_text.is_empty() else "OK",
		"style": style,
		"image": image_name,
		"blocking": blocking,
		"duration_ms": duration_ms,
	}
	if blocking:
		_current_step += 1
		if _target_step >= 0 and _current_step < _target_step:
			return true
		if _target_step >= 0 and _current_step >= _target_step:
			_target_step = -1
		_waiting_for_popup = true
		popup_shown.emit(data)
		await _popup_dismissed
		return run_id == _run_id
	else:
		if is_skipping():
			return true
		popup_shown.emit(data)
		return true


func set_dialog_position(run_id: int, x: float, y: float, duration_ms: int = 0, easing: String = "EASE_IN_OUT_CUBIC") -> void:
	if run_id != _run_id:
		return
	custom_dialog_pos = Vector2(x, y)
	if is_skipping():
		return
	dialogue_position_changed.emit(custom_dialog_pos, duration_ms, easing)


func reset_dialog_position(run_id: int) -> void:
	if run_id != _run_id:
		return
	custom_dialog_pos = null
	if is_skipping():
		return
	dialogue_position_reset.emit()


func play_music(run_id: int, track_name: String, loop: bool = true) -> void:
	if run_id != _run_id:
		return
	_intended_music = track_name
	if is_skipping():
		return
	AudioManager.play_music(track_name, loop)


func stop_music(run_id: int) -> void:
	if run_id != _run_id:
		return
	_intended_music = ""
	if is_skipping():
		return
	AudioManager.stop_music()


func play_sound(run_id: int, sfx_name: String) -> void:
	if run_id != _run_id or is_skipping():
		return
	AudioManager.play_sound(sfx_name)


func say(run_id: int, speaker: String, text: String) -> bool:
	if run_id != _run_id:
		return false
	_current_step += 1

	# During replay skip-mode, race past already-seen steps without pausing.
	if _target_step >= 0 and _current_step < _target_step:
		return true

	# If we just landed on the target step, exit skip-mode now!
	if _target_step >= 0 and _current_step >= _target_step:
		_target_step = -1

	current_speaker = speaker
	current_dialogue = text
	if not text.is_empty():
		backlog.append({"speaker": speaker, "text": text})
		if backlog.size() > 200:
			backlog.pop_front()

	dialogue_shown.emit(speaker, text)
	_waiting_for_advance = true
	await _advance_triggered
	return run_id == _run_id


func prompt_choice(run_id: int, options: Array[String]) -> int:
	if run_id != _run_id:
		return -1

	if is_skipping() and _choice_replay_index < _choice_replay.size():
		var replayed := _choice_replay[_choice_replay_index]
		_choice_replay_index += 1
		_choice_history.append(replayed)
		return replayed

	_waiting_for_choice = true
	choices_presented.emit(options)
	var picked: int = await _choice_picked
	if run_id != _run_id or picked < 0:
		return -1
	_choice_history.append(picked)
	return picked


class _WaitHandle:
	extends RefCounted
	signal finished(completed: bool)
	var _done := false

	func complete(ok: bool) -> void:
		if _done:
			return
		_done = true
		finished.emit(ok)


func wait_ms(run_id: int, duration_ms: int) -> bool:
	if run_id != _run_id:
		return false
	if is_skipping() or duration_ms <= 0:
		return true
	var handle := _WaitHandle.new()
	var timer := get_tree().create_timer(float(duration_ms) / 1000.0)
	var on_timeout := func(): handle.complete(true)
	var on_cancel := func(): handle.complete(false)
	timer.timeout.connect(on_timeout, CONNECT_ONE_SHOT)
	_run_cancelled.connect(on_cancel, CONNECT_ONE_SHOT)
	var completed: bool = await handle.finished
	if timer.timeout.is_connected(on_timeout):
		timer.timeout.disconnect(on_timeout)
	if _run_cancelled.is_connected(on_cancel):
		_run_cancelled.disconnect(on_cancel)
	return completed and run_id == _run_id


# --- Save / Load / Force-Close ---

func _build_save_dict(step_override: int = -1) -> Dictionary:
	var desc := ("%s: " % current_speaker if not current_speaker.is_empty() else "") + current_dialogue
	if desc.length() > 60:
		desc = desc.substr(0, 57) + "..."
	var chars_serialized := {}
	for k in visible_characters.keys():
		var c: Dictionary = visible_characters[k]
		var p: Vector2 = c["pos"]
		chars_serialized[k] = {
			"image": c["image"],
			"x": p.x,
			"y": p.y,
			"scale": c["scale"],
		}
	var win_size := WindowController.get_window_size()
	var win_pos := WindowController.get_window_position()
	var dlg_pos := {}
	if custom_dialog_pos is Vector2:
		dlg_pos = {"x": custom_dialog_pos.x, "y": custom_dialog_pos.y}

	return {
		"step_index": step_override if step_override >= 0 else _current_step,
		"timestamp": Time.get_datetime_string_from_system(false, true),
		"description": desc,
		"current_background": current_background,
		"current_music": _intended_music,
		"visible_characters": chars_serialized,
		"active_shaders": active_shaders.duplicate(true),
		"visible_images": visible_images.duplicate(true),
		"active_video": active_video.duplicate(true) if bool(active_video.get("loop", false)) or not bool(active_video.get("wait_until_finished", true)) else {},
		"window_size": {"w": win_size.x, "h": win_size.y},
		"window_position": {"x": win_pos.x, "y": win_pos.y},
		"window_title": WindowController.get_title(),
		"dialog_position": dlg_pos,
		"choice_history": _choice_history.duplicate(),
	}


func save_to_slot(slot: int, thumbnail: Image = null) -> bool:
	if is_main_menu:
		return false
	return SaveManager.save_slot(slot, _build_save_dict(), thumbnail)


func load_from_slot(slot: int) -> bool:
	var data := SaveManager.load_slot(slot)
	if data.is_empty():
		return false
	_restore_from_save_dict(data)
	return true


func load_shutdown_save() -> bool:
	var data := SaveManager.load_shutdown()
	if data.is_empty():
		return false
	SaveManager.delete_shutdown_save()
	_restore_from_save_dict(data)
	return true


func stop_active_session() -> void:
	_cancel_active_run()
	WindowController.close_all_sub_windows()
	AudioManager.stop_music()
	_reset_visual_state()


func force_close_window(run_id: int) -> void:
	if run_id != _run_id or is_skipping():
		return
	if not SettingsManager.allow_os_effects:
		push_warning("[VNEngine] force_close_window skipped (OS 4th-Wall Effects disabled in Settings).")
		return
	# Save at current_step + 1 so resuming jumps right past the force_close line!
	SaveManager.save_shutdown(_build_save_dict(_current_step + 1))
	WindowController.close_all_sub_windows()
	# Restore desktop wallpaper safely if it was modified before forced exit
	if MetaOS.has_wallpaper_backup():
		MetaOS.restore_wallpaper()
	if playing_in_subwindow:
		_cancel_active_run()
		AudioManager.stop_music()
		game_window_close_requested.emit()
	else:
		get_tree().quit()


func _restore_from_save_dict(data: Dictionary) -> void:
	if not _story_factory.is_valid():
		return
	_cancel_active_run()
	WindowController.close_all_sub_windows()
	_reset_visual_state()

	is_main_menu = false
	main_menu_toggled.emit(false)

	_current_step = 0
	_target_step = int(data.get("step_index", 1))
	_choice_history.clear()
	_choice_replay.clear()
	for v in data.get("choice_history", []):
		_choice_replay.append(int(v))
	_choice_replay_index = 0

	# Restore window geometry & title
	var ws: Dictionary = data.get("window_size", {})
	if ws.has("w") and ws.has("h"):
		WindowController.set_window_size(int(ws["w"]), int(ws["h"]))
	var wp: Dictionary = data.get("window_position", {})
	if wp.has("x") and wp.has("y"):
		WindowController.set_window_position(int(wp["x"]), int(wp["y"]))
	WindowController.set_title(String(data.get("window_title", DEFAULT_TITLE)))

	# Restore visuals
	current_background = String(data.get("current_background", ""))
	background_changed.emit(current_background)

	var chars: Dictionary = data.get("visible_characters", {})
	for char_name in chars.keys():
		var c: Dictionary = chars[char_name]
		var entry := {
			"image": String(c.get("image", "")),
			"pos": Vector2(float(c.get("x", 440.0)), float(c.get("y", 50.0))),
			"scale": float(c.get("scale", 1.0)),
		}
		visible_characters[char_name] = entry
		character_updated.emit(char_name, entry)

	var saved_shaders: Dictionary = data.get("active_shaders", {})
	for slot in saved_shaders.keys():
		var sh_d = saved_shaders[slot]
		if sh_d is Dictionary:
			active_shaders[slot] = (sh_d as Dictionary).duplicate(true)
			shader_applied.emit(
				String(sh_d.get("target", "screen")),
				String(sh_d.get("character", "")),
				String(sh_d.get("shader", "")),
				float(sh_d.get("intensity", 0.65)),
				sh_d.get("uniforms", {}),
				0,
				"LINEAR"
			)

	var saved_images: Dictionary = data.get("visible_images", {})
	for img_id in saved_images.keys():
		var im_d = saved_images[img_id]
		if im_d is Dictionary:
			var copy_d: Dictionary = (im_d as Dictionary).duplicate(true)
			visible_images[String(img_id)] = copy_d
			image_shown.emit(String(img_id), copy_d, 0)

	var saved_video = data.get("active_video", {})
	if saved_video is Dictionary and not (saved_video as Dictionary).is_empty() and not String((saved_video as Dictionary).get("video", "")).is_empty():
		active_video = (saved_video as Dictionary).duplicate(true)
		video_started.emit(active_video)

	var dlg: Dictionary = data.get("dialog_position", {})
	if dlg.has("x") and dlg.has("y"):
		custom_dialog_pos = Vector2(float(dlg["x"]), float(dlg["y"]))
		dialogue_position_changed.emit(custom_dialog_pos, 0, "LINEAR")

	_intended_music = String(data.get("current_music", ""))
	if not _intended_music.is_empty():
		AudioManager.play_music(_intended_music, true)
	else:
		AudioManager.stop_music()

	state_changed.emit()
	_launch_story(_run_id)
