class_name TimelineRunner
extends VNScript
## Executes a Vin Studio Timeline project dictionary inside the standard VNEngine runtime.
## Supports sequences, choices, all VisualBean commands, variables, and custom GDScript hooks!

var project: Dictionary = {}
var start_sequence_override: String = ""
var story_state: Dictionary = {}
var _seq_exec_id: int = 0


func _init(project_data: Dictionary = {}, start_seq: String = "") -> void:
	project = project_data.duplicate(true)
	start_sequence_override = start_seq


func run() -> void:
	if project.is_empty():
		await narrator("Timeline project is empty.")
		return

	var sequences: Dictionary = project.get("sequences", {})
	var current_seq_name: String = start_sequence_override if not start_sequence_override.is_empty() else String(project.get("start_sequence", "intro"))
	if not sequences.has(current_seq_name) and not sequences.is_empty():
		current_seq_name = String(sequences.keys()[0])

	while not current_seq_name.is_empty() and sequences.has(current_seq_name) and not is_aborted():
		if _engine != null:
			_engine.current_sequence_name = current_seq_name
			_engine.current_beat_index = 0
		var next_seq := await _run_sequence(sequences[current_seq_name])
		current_seq_name = next_seq


func _run_sequence(seq: Dictionary) -> String:
	var clips: Array = seq.get("clips", [])
	if clips.is_empty():
		return ""

	# Unique execution token for this scene invocation: invalidates any pending delayed clips on exit/jump!
	_seq_exec_id += 1
	var my_seq_id := _seq_exec_id

	# Group starting clips by sequence index and compute full executable range (including spans + cleanups)
	var starts_at: Dictionary = {}
	var clip_indices: Dictionary = {} # clip Dictionary -> unique index in `clips`
	for clip_idx in range(clips.size()):
		var clip: Dictionary = clips[clip_idx]
		clip_indices[clip] = clip_idx
		var b := int(clip.get("beat", 0))
		if not starts_at.has(b):
			starts_at[b] = []
		starts_at[b].append(clip)

	var max_beat := TimelineEvaluator.get_max_executable_seq(clips)
	var open_sub_windows: Dictionary = {} # id -> true
	var stretched_shaders: Dictionary = {} # slot -> true
	var stretched_images: Dictionary = {} # id -> true
	var stretched_video_active := false
	var stretched_fullscreen_active := false
	var stretched_wallpaper_active := false
	var current_fullscreen := false
	var current_wallpaper := ""
	var executed_blocking_indices: Dictionary = {} # prevents stretched say/narrator/choice/popup/video from re-executing (immune to duplicate clip IDs)

	for beat in range(max_beat + 1):
		if is_aborted():
			_seq_exec_id += 1
			return ""
		if _engine != null:
			_engine.current_beat_index = beat

		# 1. Auto-cleanup for stretched (span > 1) stateful meta clips that just ended at `beat`
		var did_cleanup := false
		for c in clips:
			var span := TimelineEvaluator.get_clip_span(c)
			if span <= 1:
				continue
			if int(c.get("beat", 0)) + span != beat:
				continue
			var k := String(c.get("kind", ""))
			var p: Dictionary = c.get("params", {})
			match k:
				"create_sub_window":
					var sid := String(p.get("id", "sub_1"))
					if open_sub_windows.has(sid) and not _has_active_subwin_at(clips, sid, beat):
						close_sub_window(sid)
						open_sub_windows.erase(sid)
						did_cleanup = true
				"window_fullscreen":
					if bool(p.get("enabled", false)) and stretched_fullscreen_active and not TimelineEvaluator._has_active_fullscreen_at(clips, beat):
						window_fullscreen(false)
						stretched_fullscreen_active = false
						current_fullscreen = false
						did_cleanup = true
				"change_wallpaper":
					if stretched_wallpaper_active and not TimelineEvaluator._has_active_wallpaper_at(clips, beat):
						restore_wallpaper()
						stretched_wallpaper_active = false
						current_wallpaper = ""
						did_cleanup = true
				"set_shader":
					var stgt := String(p.get("target", "screen"))
					var schar := String(p.get("character", ""))
					var slot := ShaderLibrary.target_slot_key(stgt, schar)
					if stretched_shaders.has(slot) and not TimelineEvaluator._has_later_shader_clip(clips, slot, beat):
						clear_shader(stgt, schar, TimelineData.get_exit_ms(c))
						stretched_shaders.erase(slot)
						did_cleanup = true
				"show_image":
					var img_id := String(p.get("id", "cg_1"))
					if stretched_images.has(img_id) and not TimelineEvaluator._has_later_clip(clips, "show_image", img_id, beat):
						hide_image(img_id, TimelineData.get_exit_ms(c))
						stretched_images.erase(img_id)
						did_cleanup = true
				"play_video":
					if stretched_video_active and not TimelineEvaluator._has_later_kind(clips, "play_video", beat):
						stop_video()
						stretched_video_active = false
						did_cleanup = true

		# 2. Sort clips starting on `beat` in canonical priority order
		var starting_here: Array = TimelineEvaluator.sort_clips_by_priority(starts_at.get(beat, []))
		var starting_kinds: Dictionary = {}
		var setup_clips: Array = []
		var transform_clips: Array = []
		var blocking_clips: Array = []

		for c in starting_here:
			var k := String(c.get("kind", ""))
			starting_kinds[k] = true
			if TimelineEvaluator.is_clip_blocking(c):
				blocking_clips.append(c)
			elif k in ["move_char", "scale_char"]:
				transform_clips.append(c)
			else:
				setup_clips.append(c)

		# Track stateful stretched meta/shader/media clips
		for c in setup_clips:
			var k := String(c.get("kind", ""))
			var p: Dictionary = c.get("params", {})
			var sp := TimelineEvaluator.get_clip_span(c)
			if k == "create_sub_window":
				open_sub_windows[String(p.get("id", "sub_1"))] = true
			elif k == "close_sub_window":
				open_sub_windows.erase(String(p.get("id", "clone_win")))
			elif k == "window_fullscreen":
				var fs_on := bool(p.get("enabled", false))
				current_fullscreen = fs_on
				stretched_fullscreen_active = fs_on and sp > 1
			elif k == "change_wallpaper":
				current_wallpaper = String(p.get("image", ""))
				stretched_wallpaper_active = sp > 1
			elif k == "restore_wallpaper":
				current_wallpaper = ""
				stretched_wallpaper_active = false
			elif k == "set_shader":
				var slot := ShaderLibrary.target_slot_key(String(p.get("target", "screen")), String(p.get("character", "")))
				if sp > 1:
					stretched_shaders[slot] = true
				else:
					stretched_shaders.erase(slot)
			elif k == "clear_shader":
				var ctgt := String(p.get("target", "screen"))
				if ctgt == "all":
					stretched_shaders.clear()
				else:
					stretched_shaders.erase(ShaderLibrary.target_slot_key(ctgt, String(p.get("character", ""))))
			elif k == "show_image":
				var img_id := String(p.get("id", "cg_1"))
				if sp > 1:
					stretched_images[img_id] = true
				else:
					stretched_images.erase(img_id)
			elif k == "hide_image":
				var hid := String(p.get("id", "cg_1"))
				if hid == "all" or hid.is_empty():
					stretched_images.clear()
				else:
					stretched_images.erase(hid)
			elif k == "play_video":
				stretched_video_active = sp > 1
			elif k == "stop_video":
				stretched_video_active = false

		# 3. Execute non-transform setup clips starting on `beat`
		for c in setup_clips:
			if is_aborted():
				_seq_exec_id += 1
				return ""
			var hook_jump := await _execute_clip(c, my_seq_id)
			if not hook_jump.is_empty():
				_seq_exec_id += 1
				return hook_jump

		# 4. Enforce CONTINUING spanning clips (start < beat < start + span) across ALL tracks!
		var continuing: Array = []
		for c in clips:
			if TimelineEvaluator.is_clip_continuing_at(c, beat):
				continuing.append(c)
		continuing = TimelineEvaluator.sort_clips_by_start(continuing)

		# 4a. Background cutaway-restore
		if not starting_kinds.has("scene"):
			var top_bg := TimelineEvaluator._latest_of_kind(continuing, "scene")
			if not top_bg.is_empty():
				var want_bg := String(top_bg.get("params", {}).get("background", ""))
				if want_bg != _engine.current_background:
					scene(want_bg)

		# 4b. Dialog box position span hold
		if not starting_kinds.has("dialog_slide") and not starting_kinds.has("dialog_reset"):
			var top_dlg := TimelineEvaluator._latest_of_kinds(continuing, ["dialog_slide", "dialog_reset"])
			if not top_dlg.is_empty():
				if String(top_dlg.get("kind", "")) == "dialog_reset":
					if _engine.custom_dialog_pos != null:
						dialog_reset()
				else:
					var dp: Dictionary = top_dlg.get("params", {})
					dialog_pos(float(dp.get("x", 100.0)), float(dp.get("y", 100.0)))

		# 4c. Character spanning hide / move / scale holds (instant hold, no re-tween)
		for c in continuing:
			var k := String(c.get("kind", ""))
			var p: Dictionary = c.get("params", {})
			match k:
				"hide_char":
					var cn := String(p.get("character", ""))
					if not TimelineEvaluator._has_clip_for_char_at(starting_here, "show_char", cn):
						hide_char(cn)
				"move_char":
					var cn := String(p.get("character", "Sakura"))
					if not TimelineEvaluator._has_clip_for_char_at(starting_here, "move_char", cn):
						move_char(cn, float(p.get("x", 100.0)), float(p.get("y", 50.0)), 0, "LINEAR")
				"scale_char":
					var cn := String(p.get("character", "Sakura"))
					if not TimelineEvaluator._has_clip_for_char_at(starting_here, "scale_char", cn):
						scale_char(cn, float(p.get("scale", 1.0)), 0, "LINEAR")
				"set_shader":
					var stgt := String(p.get("target", "screen"))
					var schar := String(p.get("character", ""))
					var slot := ShaderLibrary.target_slot_key(stgt, schar)
					if not TimelineEvaluator._has_shader_clip_for_slot_at(starting_here, slot):
						var cur_sh: Dictionary = _engine.active_shaders.get(slot, {})
						var want_sh := String(p.get("shader", "glitch"))
						if String(cur_sh.get("shader", "")) != want_sh:
							set_shader(want_sh, stgt, schar, float(p.get("intensity", 0.65)), p.get("uniforms", {}), 0, "LINEAR")
				"show_image":
					var img_id := String(p.get("id", "cg_1"))
					if not TimelineEvaluator._has_image_clip_for_id_at(starting_here, img_id):
						var cur_im: Dictionary = _engine.visible_images.get(img_id, {})
						var want_im := String(p.get("image", ""))
						if String(cur_im.get("image", "")) != want_im:
							show_image(
								img_id,
								want_im,
								String(p.get("fit", "center")),
								float(p.get("x", 640.0)),
								float(p.get("y", 320.0)),
								float(p.get("scale", 0.75)),
								String(p.get("layer", "below_dialogue")),
								0
							)

		# 4d. Audio cutaway-restore (AudioManager ignores if same track is already playing)
		if not starting_kinds.has("play_music") and not starting_kinds.has("stop_music"):
			var top_audio := TimelineEvaluator._latest_of_kinds(continuing, ["play_music", "stop_music"])
			if not top_audio.is_empty():
				if String(top_audio.get("kind", "")) == "stop_music":
					stop_music()
				else:
					var ap: Dictionary = top_audio.get("params", {})
					play_music(String(ap.get("track", "")), bool(ap.get("loop", true)))

		# 4e. Window title cutaway-restore, window position/size holds, then shake continuation
		var win_ctrl := _get_window_controller()
		if not starting_kinds.has("window_title"):
			var top_title := TimelineEvaluator._latest_of_kind(continuing, "window_title")
			if not top_title.is_empty():
				var want_title := String(top_title.get("params", {}).get("title", ""))
				if win_ctrl == null or want_title != String(win_ctrl.call("get_title")):
					window_title(want_title)
		if not starting_kinds.has("window_slide") and not starting_kinds.has("window_center"):
			var top_wpos := TimelineEvaluator._latest_of_kind(continuing, "window_slide")
			if not top_wpos.is_empty():
				var wp: Dictionary = top_wpos.get("params", {})
				var want_pos := Vector2i(int(wp.get("x", 100)), int(wp.get("y", 100)))
				if win_ctrl == null or win_ctrl.call("get_window_position") != want_pos:
					window_move(want_pos.x, want_pos.y)
		if not starting_kinds.has("resize_window"):
			var top_wsz := TimelineEvaluator._latest_of_kind(continuing, "resize_window")
			if not top_wsz.is_empty():
				var wz: Dictionary = top_wsz.get("params", {})
				var want_sz := Vector2i(int(wz.get("width", 1280)), int(wz.get("height", 720)))
				if win_ctrl == null or win_ctrl.call("get_window_size") != want_sz:
					resize_window(want_sz.x, want_sz.y, 0, "LINEAR")
		if not starting_kinds.has("window_shake"):
			var top_shake := TimelineEvaluator._latest_of_kind(continuing, "window_shake")
			if not top_shake.is_empty():
				var sp: Dictionary = top_shake.get("params", {})
				window_shake(int(sp.get("intensity", 14)), TimelineData.get_duration_ms(top_shake))
		if not starting_kinds.has("window_fullscreen"):
			var top_fs := TimelineEvaluator._latest_of_kind(continuing, "window_fullscreen")
			if not top_fs.is_empty():
				var want_fs := bool(top_fs.get("params", {}).get("enabled", false))
				stretched_fullscreen_active = want_fs
				if want_fs != current_fullscreen:
					window_fullscreen(want_fs)
					current_fullscreen = want_fs
		if not starting_kinds.has("change_wallpaper") and not starting_kinds.has("restore_wallpaper"):
			var top_wp := TimelineEvaluator._latest_of_kinds(continuing, ["change_wallpaper", "restore_wallpaper"])
			if not top_wp.is_empty():
				if String(top_wp.get("kind", "")) == "restore_wallpaper":
					stretched_wallpaper_active = false
					if not current_wallpaper.is_empty():
						restore_wallpaper()
						current_wallpaper = ""
				else:
					var want_wp := String(top_wp.get("params", {}).get("image", ""))
					stretched_wallpaper_active = true
					if want_wp != current_wallpaper:
						change_wallpaper(want_wp)
						current_wallpaper = want_wp

		# 4f. Spanning variable holds
		for c in continuing:
			if String(c.get("kind", "")) == "set_var":
				var key := String(c.get("params", {}).get("key", ""))
				if not TimelineEvaluator._has_var_at(starting_here, key):
					story_state[key] = c.get("params", {}).get("value", "")

		# 5. Execute newly starting move_char / scale_char clips (with smooth tween animation!)
		for c in transform_clips:
			if is_aborted():
				_seq_exec_id += 1
				return ""
			await _execute_clip(c, my_seq_id)

		# 6. Execute blocking Dialogue / Choice / Jump / Wait clips STARTING at this second.
		# Stretched dialogue/choice clips NEVER re-execute on continuing beats — their active dialogue
		# stays visible on screen naturally while non-blocking timeline beats advance on the 1s clock!
		if not blocking_clips.is_empty():
			for c in blocking_clips:
				if is_aborted():
					_seq_exec_id += 1
					return ""
				var cidx := int(clip_indices.get(c, -1))
				var ck := String(c.get("kind", ""))
				if ck in ["say", "narrator", "choice", "popup", "play_video"]:
					if executed_blocking_indices.has(cidx):
						continue
					executed_blocking_indices[cidx] = true
				var jump_target := await _execute_clip(c, my_seq_id)
				if not jump_target.is_empty():
					_seq_exec_id += 1
					return jump_target
		else:
			# Time-aligned non-blocking second: use the canonical beat-duration policy shared with StagePreview
			# whenever more timeline beats remain after `beat` (skipped immediately during save replay!).
			if beat < max_beat and not (did_cleanup and starting_here.is_empty() and continuing.is_empty()):
				var beat_wait_ms := TimelineEvaluator.compute_non_blocking_beat_ms(starting_here)
				if not await sleep(beat_wait_ms):
					_seq_exec_id += 1
					return ""

	_seq_exec_id += 1
	return ""


func _get_window_controller() -> Node:
	if _engine == null or not is_instance_valid(_engine):
		return null
	return _engine.get_node_or_null("/root/WindowController")


func _has_active_subwin_at(clips: Array, sid: String, beat: int) -> bool:
	return TimelineEvaluator._has_later_clip(clips, "create_sub_window", sid, beat)


func _execute_clip(clip: Dictionary, owner_seq_id: int) -> String:
	var kind := String(clip.get("kind", ""))
	var p: Dictionary = clip.get("params", {})
	var enter_ms := TimelineData.get_enter_ms(clip)
	var dur_ms := TimelineData.get_duration_ms(clip)
	var exit_ms := TimelineData.get_exit_ms(clip)

	# Non-blocking clips with Enter delay schedule asynchronously, scoped to `owner_seq_id`!
	if enter_ms > 0 and not TimelineEvaluator.is_blocking(kind) and kind != "call_script":
		_run_delayed_clip(clip, enter_ms, owner_seq_id)
		return ""

	if enter_ms > 0:
		if not await sleep(enter_ms):
			return ""
		if owner_seq_id != _seq_exec_id:
			return ""

	var jump_res := await _execute_clip_now(kind, p, dur_ms)

	if exit_ms > 0 and not is_aborted() and not is_skipping() and owner_seq_id == _seq_exec_id:
		await sleep(exit_ms)

	return jump_res


func _run_delayed_clip(clip: Dictionary, delay_ms: int, owner_seq_id: int) -> void:
	if is_skipping():
		if owner_seq_id == _seq_exec_id:
			await _execute_clip_now(String(clip.get("kind", "")), clip.get("params", {}), TimelineData.get_duration_ms(clip))
		return
	if not await sleep(delay_ms):
		return
	if is_aborted() or owner_seq_id != _seq_exec_id:
		return
	await _execute_clip_now(String(clip.get("kind", "")), clip.get("params", {}), TimelineData.get_duration_ms(clip))


func _execute_clip_now(kind: String, p: Dictionary, dur_ms: int) -> String:
	match kind:
		"say":
			await say(String(p.get("speaker", "")), String(p.get("text", "")))
		"narrator":
			await narrator(String(p.get("text", "")))
		"choice":
			var opts: Array = p.get("options", [])
			var labels: Array[String] = []
			for o in opts:
				labels.append(String(o.get("label", "Option")))
			if not labels.is_empty():
				var picked := await menu(labels)
				if picked >= 0 and picked < opts.size():
					var target := String(opts[picked].get("target", ""))
					if not target.is_empty():
						return target
		"popup":
			await popup(
				String(p.get("title", "Notice")),
				String(p.get("message", "")),
				String(p.get("button_text", "OK")),
				String(p.get("style", "info")),
				String(p.get("image", "")),
				bool(p.get("blocking", true)),
				dur_ms
			)
		"jump":
			return String(p.get("target", ""))
		"wait":
			await sleep(dur_ms if dur_ms > 0 else int(p.get("duration_ms", 500)))

		"show_char":
			var x := float(p.get("x", -1.0))
			var y := float(p.get("y", -1.0))
			var sc := float(p.get("scale", -1.0))
			show_char(String(p.get("character", "Sakura")), String(p.get("image", "")), x, y, sc)
		"move_char":
			move_char(
				String(p.get("character", "Sakura")),
				float(p.get("x", 100.0)),
				float(p.get("y", 50.0)),
				dur_ms,
				String(p.get("easing", "EASE_IN_OUT_CUBIC"))
			)
		"scale_char":
			scale_char(
				String(p.get("character", "Sakura")),
				float(p.get("scale", 1.0)),
				dur_ms,
				String(p.get("easing", "EASE_IN_OUT_CUBIC"))
			)
		"hide_char":
			hide_char(String(p.get("character", "Sakura")))

		"scene":
			scene(String(p.get("background", "")))
		"show_image":
			show_image(
				String(p.get("id", "cg_1")),
				String(p.get("image", "")),
				String(p.get("fit", "center")),
				float(p.get("x", 640.0)),
				float(p.get("y", 320.0)),
				float(p.get("scale", 0.75)),
				String(p.get("layer", "below_dialogue")),
				dur_ms
			)
		"hide_image":
			hide_image(String(p.get("id", "cg_1")), dur_ms)
		"play_video":
			await play_video(
				String(p.get("video", "")),
				bool(p.get("loop", false)),
				bool(p.get("wait_until_finished", true)),
				bool(p.get("allow_skip", true)),
				String(p.get("layer", "above_dialogue")),
				float(p.get("volume", 1.0)),
				String(p.get("fit", "contain"))
			)
		"stop_video":
			stop_video()
		"dialog_slide":
			dialog_slide(
				float(p.get("x", 100.0)),
				float(p.get("y", 100.0)),
				dur_ms,
				String(p.get("easing", "EASE_OUT_CUBIC"))
			)
		"dialog_reset":
			dialog_reset()
		"set_shader":
			set_shader(
				String(p.get("shader", "glitch")),
				String(p.get("target", "screen")),
				String(p.get("character", "Sakura")),
				float(p.get("intensity", 0.65)),
				p.get("uniforms", {}),
				dur_ms,
				String(p.get("easing", "EASE_OUT_CUBIC"))
			)
		"clear_shader":
			clear_shader(
				String(p.get("target", "screen")),
				String(p.get("character", "Sakura")),
				dur_ms
			)

		"window_title":
			window_title(String(p.get("title", "Vin")))
		"window_shake":
			window_shake(int(p.get("intensity", 14)), dur_ms if dur_ms > 0 else 500)
		"window_slide":
			window_slide(
				int(p.get("x", 100)),
				int(p.get("y", 100)),
				dur_ms,
				String(p.get("easing", "EASE_IN_OUT_CUBIC"))
			)
		"window_center":
			window_center(dur_ms, String(p.get("easing", "EASE_OUT_BOUNCE")))
		"resize_window":
			var w := int(p.get("width", 1280))
			var h := int(p.get("height", 720))
			var ease_name := String(p.get("easing", "EASE_IN_OUT_CUBIC"))
			if bool(p.get("centered", true)):
				resize_window_centered(w, h, dur_ms, ease_name)
			else:
				resize_window(w, h, dur_ms, ease_name)
		"window_fullscreen":
			window_fullscreen(bool(p.get("enabled", false)))

		"create_sub_window":
			var sub_id := String(p.get("id", "sub_1"))
			create_sub_window(sub_id, String(p.get("title", "SubWindow")), int(p.get("width", 640)), int(p.get("height", 360)))
			sub_window_pos(sub_id, int(p.get("x", 40)), int(p.get("y", 60)))
			var bg := String(p.get("bg", ""))
			if not bg.is_empty():
				sub_window_bg(sub_id, bg)
			var cname := String(p.get("char_name", ""))
			var cimg := String(p.get("char_image", ""))
			if not cname.is_empty() and not cimg.is_empty():
				show_in_sub_window(sub_id, cname, cimg, float(p.get("char_x", 80.0)), float(p.get("char_y", 10.0)), float(p.get("char_scale", 0.85)))
		"sub_window_say":
			sub_window_say(String(p.get("id", "clone_win")), String(p.get("speaker", "")), String(p.get("text", "")))
		"sub_window_move_char":
			var sid := String(p.get("id", "clone_win"))
			var cn := String(p.get("char_name", "Clone"))
			move_in_sub_window(sid, cn, float(p.get("x", 300.0)), float(p.get("y", 10.0)))
			var ci := String(p.get("char_image", ""))
			if not ci.is_empty():
				show_in_sub_window(sid, cn, ci, float(p.get("x", 300.0)), float(p.get("y", 10.0)), 0.85)
		"close_sub_window":
			close_sub_window(String(p.get("id", "clone_win")))

		"fake_error":
			fake_error(String(p.get("title", "Warning")), String(p.get("message", "")))
		"notify":
			notify(String(p.get("title", "Vin")), String(p.get("message", "")))
		"open_web":
			open_web(String(p.get("url", "")))
		"change_wallpaper":
			change_wallpaper(String(p.get("image", "")))
		"restore_wallpaper":
			restore_wallpaper()
		"force_close_window":
			force_close_window()

		"play_music":
			play_music(String(p.get("track", "")), bool(p.get("loop", true)))
		"stop_music":
			stop_music()
		"play_sound":
			play_sound(String(p.get("sound", "")))

		"set_var":
			story_state[String(p.get("key", ""))] = p.get("value", "")
		"call_script":
			var next_jump := await _invoke_script_hook(
				String(p.get("script_path", "")),
				String(p.get("method", "")),
				String(p.get("arg", ""))
			)
			if not next_jump.is_empty():
				return next_jump

	return ""


func _invoke_script_hook(script_path: String, method_name: String, arg: String) -> String:
	if script_path.is_empty() or method_name.is_empty():
		return ""
	if not ResourceLoader.exists(script_path):
		report_error("Script hook file not found: %s" % script_path, "call_script -> %s.%s()" % [script_path, method_name])
		return ""
	var scr := load(script_path) as Script
	if scr == null:
		report_error("Failed to load script hook: %s" % script_path, "call_script -> %s.%s()" % [script_path, method_name])
		return ""
	var inst = scr.new()
	if not inst.has_method(method_name):
		report_error("Method '%s()' not found in %s" % [method_name, script_path], "call_script -> %s.%s()" % [script_path, method_name])
		return ""
	var result = await inst.call(method_name, self, story_state, arg)
	return String(result) if result is String else ""
