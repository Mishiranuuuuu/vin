class_name TimelineData
extends RefCounted
## Data model and JSON serializer for Vin Studio Beat-Based Hybrid Timelines (.vntl.json).

const TRACK_COLORS := {
	"dialogue": "#4f86f7",
	"character": "#f472b6",
	"background": "#34d399",
	"fx": "#e879f9",
	"meta": "#f59e0b",
	"audio": "#a78bfa",
	"script": "#38bdf8",
}

const CLIP_DEFAULTS := {
	# Dialogue track
	"say": {"track_type": "dialogue", "label": "Dialogue", "params": {"speaker": "Sakura", "text": "Hello!"}},
	"narrator": {"track_type": "dialogue", "label": "Narrator", "params": {"text": "Narration text..."}},
	"choice": {"track_type": "dialogue", "label": "Choice Menu", "params": {"options": [{"label": "Option A", "target": ""}, {"label": "Option B", "target": ""}]}},
	"popup": {"track_type": "dialogue", "label": "In-Game Popup", "params": {"title": "Notice", "message": "This is an in-game popup!", "button_text": "OK", "style": "info", "image": "", "blocking": true, "duration_ms": 0}},
	"jump": {"track_type": "dialogue", "label": "Jump Scene", "params": {"target": "intro"}},
	"wait": {"track_type": "dialogue", "label": "Wait (ms)", "params": {"duration_ms": 500}},

	# Character track
	"show_char": {"track_type": "character", "label": "Show Char", "params": {"character": "Sakura", "image": "demo_girl_smile", "x": 100.0, "y": 50.0, "scale": 0.8}},
	"move_char": {"track_type": "character", "label": "Move Char", "params": {"character": "Sakura", "x": 400.0, "y": 50.0, "duration_ms": 800, "easing": "EASE_IN_OUT_CUBIC"}},
	"scale_char": {"track_type": "character", "label": "Scale Char", "params": {"character": "Sakura", "scale": 1.1, "duration_ms": 500, "easing": "EASE_OUT_ELASTIC"}},
	"hide_char": {"track_type": "character", "label": "Hide Char", "params": {"character": "Sakura"}},

	# Background & UI track
	"scene": {"track_type": "background", "label": "Background", "params": {"background": "council"}},
	"show_image": {"track_type": "background", "label": "Show Image", "params": {"id": "cg_1", "image": "Windows10", "fit": "center", "x": 640.0, "y": 320.0, "scale": 0.75, "layer": "below_dialogue", "duration_ms": 300}},
	"hide_image": {"track_type": "background", "label": "Hide Image", "params": {"id": "cg_1", "duration_ms": 300}},
	"play_video": {"track_type": "background", "label": "Play Video", "params": {"video": "", "loop": false, "wait_until_finished": true, "allow_skip": true, "layer": "above_dialogue", "volume": 1.0, "fit": "contain"}},
	"stop_video": {"track_type": "background", "label": "Stop Video", "params": {}},
	"dialog_slide": {"track_type": "background", "label": "Dialog Slide", "params": {"x": 100.0, "y": 100.0, "duration_ms": 800, "easing": "EASE_OUT_CUBIC"}},
	"dialog_reset": {"track_type": "background", "label": "Dialog Reset", "params": {}},

	# Shader & Visual FX track
	"set_shader": {"track_type": "fx", "label": "Shader FX", "params": {"shader": "glitch", "target": "screen", "character": "Sakura", "intensity": 0.65, "duration_ms": 400, "easing": "EASE_OUT_CUBIC", "uniforms": {}}},
	"clear_shader": {"track_type": "fx", "label": "Clear Shader", "params": {"target": "screen", "character": "Sakura", "duration_ms": 400}},

	# Window & Fourth-Wall Meta track
	"window_title": {"track_type": "meta", "label": "Window Title", "params": {"title": "Vin Studio Game"}},
	"window_shake": {"track_type": "meta", "label": "Window Shake", "params": {"intensity": 14, "duration_ms": 500}},
	"window_slide": {"track_type": "meta", "label": "Window Slide", "params": {"x": 120, "y": 100, "duration_ms": 800, "easing": "EASE_IN_OUT_CUBIC"}},
	"window_center": {"track_type": "meta", "label": "Window Center", "params": {"duration_ms": 800, "easing": "EASE_OUT_BOUNCE"}},
	"resize_window": {"track_type": "meta", "label": "Resize Window", "params": {"width": 1280, "height": 720, "duration_ms": 800, "easing": "EASE_IN_OUT_CUBIC", "centered": true}},
	"window_fullscreen": {"track_type": "meta", "label": "Fullscreen", "params": {"enabled": true}},
	"create_sub_window": {"track_type": "meta", "label": "Create SubWin", "params": {"id": "clone_win", "title": "Sakura's Clone", "width": 640, "height": 360, "x": 40, "y": 60, "bg": "council", "char_name": "Clone", "char_image": "demo_girl_happy", "char_x": 80.0, "char_y": 10.0, "char_scale": 0.85}},
	"sub_window_say": {"track_type": "meta", "label": "SubWin Say", "params": {"id": "clone_win", "speaker": "Clone", "text": "Hi from another window!"}},
	"sub_window_move_char": {"track_type": "meta", "label": "SubWin Move", "params": {"id": "clone_win", "char_name": "Clone", "char_image": "demo_girl_smug", "x": 300.0, "y": 10.0}},
	"close_sub_window": {"track_type": "meta", "label": "Close SubWin", "params": {"id": "clone_win"}},
	"fake_error": {"track_type": "meta", "label": "Fake Error", "params": {"title": "System Warning", "message": "This is a native OS popup!"}},
	"notify": {"track_type": "meta", "label": "Notification", "params": {"title": "Vin Studio", "message": "Hello from the timeline!"}},
	"open_web": {"track_type": "meta", "label": "Open Website", "params": {"url": "https://github.com/Mishiranuuuuu/VisualBean"}},
	"change_wallpaper": {"track_type": "meta", "label": "Set Wallpaper", "params": {"image": "res://assets/images/Windows10.png"}},
	"restore_wallpaper": {"track_type": "meta", "label": "Restore Wallp.", "params": {}},
	"force_close_window": {"track_type": "meta", "label": "Force Close", "params": {}},

	# Audio track
	"play_music": {"track_type": "audio", "label": "Play BGM", "params": {"track": "Beautiful Day", "loop": true}},
	"stop_music": {"track_type": "audio", "label": "Stop BGM", "params": {}},
	"play_sound": {"track_type": "audio", "label": "Play SFX", "params": {"sound": ""}},

	# Advanced Scripting track
	"call_script": {"track_type": "script", "label": "Script Hook", "params": {"script_path": "res://stories/custom_hooks.gd", "method": "example_hook", "arg": ""}},
	"set_var": {"track_type": "script", "label": "Set Variable", "params": {"key": "flag", "value": "true"}},
}

const EASING_LIST := [
	"LINEAR",
	"EASE_IN_QUAD",
	"EASE_OUT_QUAD",
	"EASE_IN_OUT_QUAD",
	"EASE_IN_CUBIC",
	"EASE_OUT_CUBIC",
	"EASE_IN_OUT_CUBIC",
	"EASE_OUT_BOUNCE",
	"EASE_OUT_ELASTIC",
	"EASE_IN_OUT_SINE",
]

static var _id_counter: int = 1


static func generate_clip_id() -> String:
	_id_counter += 1
	return "clip_%d_%d" % [Time.get_ticks_msec(), _id_counter]


static func create_default_tracks() -> Array:
	return [
		{"id": "dialogue", "name": "Dialogue", "type": "dialogue", "color": TRACK_COLORS["dialogue"]},
		{"id": "char_sakura", "name": "Sakura", "type": "character", "color": TRACK_COLORS["character"]},
		{"id": "bg", "name": "Background & UI", "type": "background", "color": TRACK_COLORS["background"]},
		{"id": "fx", "name": "Shaders & FX", "type": "fx", "color": TRACK_COLORS["fx"]},
		{"id": "meta", "name": "Window / 4th Wall", "type": "meta", "color": TRACK_COLORS["meta"]},
		{"id": "audio", "name": "Audio", "type": "audio", "color": TRACK_COLORS["audio"]},
		{"id": "script", "name": "Script Hooks", "type": "script", "color": TRACK_COLORS["script"]},
	]


static func create_empty_sequence() -> Dictionary:
	return {
		"tracks": create_default_tracks(),
		"clips": [],
	}


static func create_empty_project(title: String = "Untitled Visual Novel") -> Dictionary:
	return {
		"title": title,
		"version": 1,
		"start_sequence": "intro",
		"sequences": {
			"intro": create_empty_sequence(),
		},
	}


static func make_clip(kind: String, track_id: String, beat: int, override_params: Dictionary = {}, span: int = 1, enter_ms: int = 0, duration_ms: int = -1, exit_ms: int = 0) -> Dictionary:
	var tmpl: Dictionary = CLIP_DEFAULTS.get(kind, {"params": {}})
	var params: Dictionary = tmpl.get("params", {}).duplicate(true)
	for k in override_params.keys():
		params[k] = override_params[k]
	var resolved_dur := duration_ms if duration_ms >= 0 else int(params.get("duration_ms", 0))
	if params.has("duration_ms"):
		params["duration_ms"] = resolved_dur
	return {
		"id": generate_clip_id(),
		"track": track_id,
		"beat": maxi(0, beat),
		"span": maxi(1, span),
		"enter_ms": maxi(0, enter_ms),
		"duration_ms": maxi(0, resolved_dur),
		"exit_ms": maxi(0, exit_ms),
		"kind": kind,
		"params": params,
	}


static func get_enter_ms(clip: Dictionary) -> int:
	return maxi(0, int(clip.get("enter_ms", 0)))


static func get_duration_ms(clip: Dictionary) -> int:
	if clip.has("duration_ms"):
		return maxi(0, int(clip.get("duration_ms", 0)))
	var p: Dictionary = clip.get("params", {})
	if p.has("duration_ms"):
		return maxi(0, int(p.get("duration_ms", 0)))
	return 0


static func get_exit_ms(clip: Dictionary) -> int:
	return maxi(0, int(clip.get("exit_ms", 0)))


const TIMED_ACTION_KINDS := [
	"wait", "popup", "move_char", "scale_char", "dialog_slide",
	"show_image", "hide_image",
	"set_shader", "clear_shader",
	"window_shake", "window_slide", "window_center", "resize_window",
]


static func get_clip_start_sec(clip: Dictionary) -> float:
	return float(int(clip.get("beat", 0))) + float(get_enter_ms(clip)) / 1000.0


static func get_clip_visual_len_sec(clip: Dictionary) -> float:
	var span_i := maxi(1, int(clip.get("span", 1)))
	var enter_sec := float(get_enter_ms(clip)) / 1000.0
	var dur_sec := float(get_duration_ms(clip)) / 1000.0
	var exit_sec := float(get_exit_ms(clip)) / 1000.0
	var kind := String(clip.get("kind", ""))
	if span_i > 1:
		var span_rem := maxf(0.25, float(span_i) - enter_sec)
		return maxf(span_rem, dur_sec + exit_sec)
	if kind in TIMED_ACTION_KINDS and (dur_sec + exit_sec) > 0.0:
		return maxf(0.25, dur_sec + exit_sec)
	return maxf(maxf(0.25, 1.0 - enter_sec), dur_sec + exit_sec)


static func get_clip_end_sec(clip: Dictionary) -> float:
	return get_clip_start_sec(clip) + get_clip_visual_len_sec(clip)


static func set_clip_start_sec(clip: Dictionary, start_sec: float) -> void:
	var clamped := maxf(0.0, start_sec)
	var whole := int(floor(clamped + 0.0005))
	var frac_ms := roundi((clamped - float(whole)) * 1000.0)
	if frac_ms >= 1000:
		whole += 1
		frac_ms = 0
	clip["beat"] = whole
	clip["enter_ms"] = maxi(0, frac_ms)


static func set_clip_visual_len_sec(clip: Dictionary, new_len_sec: float) -> void:
	var clamped := maxf(0.25, new_len_sec)
	var kind := String(clip.get("kind", ""))
	var enter_sec := float(get_enter_ms(clip)) / 1000.0
	var exit_sec := float(get_exit_ms(clip)) / 1000.0
	if kind in TIMED_ACTION_KINDS and clamped <= 1.001:
		clip["span"] = 1
		set_duration_ms(clip, maxi(50, roundi((clamped - exit_sec) * 1000.0)))
	else:
		var total_span := maxi(1, int(ceil(enter_sec + clamped - 0.001)))
		clip["span"] = total_span
		if kind in TIMED_ACTION_KINDS:
			set_duration_ms(clip, maxi(50, roundi((clamped - exit_sec) * 1000.0)))


static func set_duration_ms(clip: Dictionary, ms: int) -> void:
	var clamped := maxi(0, ms)
	clip["duration_ms"] = clamped
	var p: Dictionary = clip.get("params", {})
	if p.has("duration_ms") or String(clip.get("kind", "")) in [
		"wait", "popup", "move_char", "scale_char", "dialog_slide",
		"show_image", "hide_image",
		"set_shader", "clear_shader",
		"window_shake", "window_slide", "window_center", "resize_window",
	]:
		p["duration_ms"] = clamped
		clip["params"] = p


static func get_clip_summary(clip: Dictionary) -> String:
	var kind: String = String(clip.get("kind", ""))
	var p: Dictionary = clip.get("params", {})
	match kind:
		"say":
			var sp := String(p.get("speaker", ""))
			var txt := _strip_bbcode(String(p.get("text", "")))
			return "%s: %s" % [sp, txt] if not sp.is_empty() else txt
		"narrator":
			return "Narrator: %s" % _strip_bbcode(String(p.get("text", "")))
		"choice":
			var opts: Array = p.get("options", [])
			return "Choice (%d options)" % opts.size()
		"popup":
			return "Popup: %s" % String(p.get("title", "Notice"))
		"jump":
			return "Jump -> %s" % String(p.get("target", ""))
		"wait":
			return "Wait %dms" % int(p.get("duration_ms", 0))
		"show_char":
			return "%s (%s)" % [String(p.get("character", "")), String(p.get("image", ""))]
		"move_char":
			return "Move %s -> (%d,%d)" % [String(p.get("character", "")), int(p.get("x", 0)), int(p.get("y", 0))]
		"scale_char":
			return "Scale %s x%.2f" % [String(p.get("character", "")), float(p.get("scale", 1.0))]
		"hide_char":
			return "Hide %s" % String(p.get("character", ""))
		"scene":
			return "BG: %s" % String(p.get("background", ""))
		"show_image":
			return "Img [%s]: %s" % [String(p.get("id", "cg_1")), String(p.get("image", ""))]
		"hide_image":
			return "Hide Img: %s" % String(p.get("id", "cg_1"))
		"play_video":
			var vname := String(p.get("video", ""))
			return "Video: %s" % (vname if not vname.is_empty() else "(none)")
		"stop_video":
			return "Stop Video"
		"dialog_slide":
			return "Dialog -> (%d,%d)" % [int(p.get("x", 0)), int(p.get("y", 0))]
		"dialog_reset":
			return "Dialog Reset"
		"set_shader":
			var sh_lbl := ShaderLibrary.get_display_label(String(p.get("shader", "glitch")))
			var tgt := String(p.get("target", "screen"))
			var tgt_lbl := String(p.get("character", "Char")) if tgt == "character" else ("BG" if tgt == "background" else "Screen")
			return "FX: %s (%s %d%%)" % [sh_lbl, tgt_lbl, int(round(float(p.get("intensity", 0.65)) * 100.0))]
		"clear_shader":
			var ctgt := String(p.get("target", "screen"))
			var ctgt_lbl := String(p.get("character", "Char")) if ctgt == "character" else ctgt.capitalize()
			return "Clear FX (%s)" % ctgt_lbl
		"window_title":
			return "Title: %s" % String(p.get("title", ""))
		"window_shake":
			return "Shake %dpx / %dms" % [int(p.get("intensity", 10)), int(p.get("duration_ms", 500))]
		"window_slide":
			return "Win Slide (%d,%d)" % [int(p.get("x", 0)), int(p.get("y", 0))]
		"window_center":
			return "Win Center (%dms)" % int(p.get("duration_ms", 0))
		"resize_window":
			return "Resize %dx%d" % [int(p.get("width", 1280)), int(p.get("height", 720))]
		"window_fullscreen":
			return "Fullscreen: %s" % ("ON" if bool(p.get("enabled", false)) else "OFF")
		"create_sub_window":
			return "SubWin: %s" % String(p.get("title", p.get("id", "")))
		"sub_window_say":
			return "SubWin Say: %s" % String(p.get("text", ""))
		"sub_window_move_char":
			return "SubWin Move (%d,%d)" % [int(p.get("x", 0)), int(p.get("y", 0))]
		"close_sub_window":
			return "Close SubWin: %s" % String(p.get("id", ""))
		"fake_error":
			return "Error: %s" % String(p.get("title", ""))
		"notify":
			return "Notify: %s" % String(p.get("title", ""))
		"open_web":
			return "URL: %s" % String(p.get("url", ""))
		"change_wallpaper":
			return "Wallpaper: %s" % String(p.get("image", "")).get_file()
		"restore_wallpaper":
			return "Restore Wallpaper"
		"force_close_window":
			return "FORCE CLOSE + SAVE"
		"play_music":
			return "BGM: %s" % String(p.get("track", ""))
		"stop_music":
			return "Stop BGM"
		"play_sound":
			return "SFX: %s" % String(p.get("sound", ""))
		"call_script":
			return "</> %s()" % String(p.get("method", ""))
		"set_var":
			return "%s = %s" % [String(p.get("key", "")), String(p.get("value", ""))]
		_:
			return kind


static func get_sequence_beat_count(seq: Dictionary) -> int:
	var max_beat := 7
	for clip in seq.get("clips", []):
		var end_beat := int(clip.get("beat", 0)) + maxi(1, int(clip.get("span", 1)))
		if end_beat > max_beat:
			max_beat = end_beat
	return max_beat + 2


static func find_default_track_for_kind(seq: Dictionary, kind: String) -> String:
	var wanted_type := String(CLIP_DEFAULTS.get(kind, {}).get("track_type", "dialogue"))
	for t in seq.get("tracks", []):
		if String(t.get("type", "")) == wanted_type:
			return String(t.get("id", ""))
	if wanted_type == "fx":
		for t in seq.get("tracks", []):
			if String(t.get("type", "")) in ["background", "meta"]:
				return String(t.get("id", ""))
	var tracks: Array = seq.get("tracks", [])
	return String(tracks[0].get("id", "dialogue")) if not tracks.is_empty() else "dialogue"


static func save_to_file(project: Dictionary, path: String) -> bool:
	var dir_path := path.get_base_dir()
	if not dir_path.is_empty():
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir_path))
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_error("[TimelineData] Cannot write timeline to %s" % path)
		return false
	f.store_string(JSON.stringify(project, "\t"))
	f.close()
	return true


const CURRENT_SCHEMA_VERSION := 1


static func validate_and_normalize(data: Variant) -> Dictionary:
	var errors: Array[String] = []
	var warnings: Array[String] = []
	if not (data is Dictionary):
		errors.append("Project root must be a JSON object.")
		return {"ok": false, "project": {}, "errors": errors, "warnings": warnings}

	var proj: Dictionary = (data as Dictionary).duplicate(true)
	if not proj.has("sequences") or not (proj["sequences"] is Dictionary) or (proj["sequences"] as Dictionary).is_empty():
		errors.append("Project must contain a non-empty 'sequences' object.")
		return {"ok": false, "project": {}, "errors": errors, "warnings": warnings}

	var ver := int(proj.get("version", CURRENT_SCHEMA_VERSION))
	if ver > CURRENT_SCHEMA_VERSION:
		errors.append("Unsupported project schema version %d (maximum supported version is %d)." % [ver, CURRENT_SCHEMA_VERSION])
		return {"ok": false, "project": {}, "errors": errors, "warnings": warnings}
	if ver < 1:
		warnings.append("Invalid project schema version %d; normalized to %d." % [ver, CURRENT_SCHEMA_VERSION])
		ver = CURRENT_SCHEMA_VERSION
	proj["version"] = ver
	if not proj.has("title") or String(proj["title"]).strip_edges().is_empty():
		proj["title"] = "Untitled Visual Novel"

	var seqs: Dictionary = proj["sequences"]
	for seq_name in seqs.keys():
		var seq_val = seqs[seq_name]
		if not (seq_val is Dictionary):
			errors.append("Sequence '%s' must be an object." % String(seq_name))
			return {"ok": false, "project": {}, "errors": errors, "warnings": warnings}
		var seq: Dictionary = seq_val
		if not seq.has("tracks") or not (seq["tracks"] is Array) or (seq["tracks"] as Array).is_empty():
			warnings.append("Sequence '%s' had missing/empty tracks; restored default tracks." % String(seq_name))
			seq["tracks"] = create_default_tracks()
		if not seq.has("clips") or not (seq["clips"] is Array):
			warnings.append("Sequence '%s' had missing clips array; initialized empty." % String(seq_name))
			seq["clips"] = []

		var valid_clips: Array = []
		var seen_clip_ids: Dictionary = {}
		for idx in range((seq["clips"] as Array).size()):
			var raw_c = seq["clips"][idx]
			if not (raw_c is Dictionary):
				warnings.append("Skipped malformed clip #%d in sequence '%s'." % [idx, String(seq_name)])
				continue
			var c: Dictionary = raw_c
			var kind := String(c.get("kind", "")).strip_edges()
			if kind.is_empty():
				warnings.append("Skipped clip #%d without 'kind' in sequence '%s'." % [idx, String(seq_name)])
				continue
			var cid := String(c.get("id", "")).strip_edges()
			if cid.is_empty():
				cid = generate_clip_id()
				while seen_clip_ids.has(cid):
					cid = generate_clip_id()
				c["id"] = cid
			elif seen_clip_ids.has(cid):
				var repaired_id := generate_clip_id()
				while seen_clip_ids.has(repaired_id):
					repaired_id = generate_clip_id()
				warnings.append("Duplicate clip ID '%s' in sequence '%s'; reassigned to '%s'." % [cid, String(seq_name), repaired_id])
				c["id"] = repaired_id
				cid = repaired_id
			else:
				c["id"] = cid
			seen_clip_ids[cid] = true
			c["beat"] = maxi(0, int(c.get("beat", 0)))
			c["span"] = maxi(1, int(c.get("span", 1)))
			c["enter_ms"] = maxi(0, int(c.get("enter_ms", 0)))
			c["duration_ms"] = get_duration_ms(c)
			c["exit_ms"] = maxi(0, int(c.get("exit_ms", 0)))
			if not c.has("params") or not (c["params"] is Dictionary):
				c["params"] = {}
			if String(c.get("track", "")).is_empty():
				c["track"] = find_default_track_for_kind(seq, kind)
			valid_clips.append(c)
		seq["clips"] = valid_clips

	var start_seq := String(proj.get("start_sequence", ""))
	if start_seq.is_empty() or not seqs.has(start_seq):
		var first_seq := String(seqs.keys()[0])
		warnings.append("Invalid start_sequence '%s'; defaulted to '%s'." % [start_seq, first_seq])
		proj["start_sequence"] = first_seq

	return {"ok": true, "project": proj, "errors": errors, "warnings": warnings}


static func load_from_file_validated(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": false, "project": {}, "errors": ["Timeline file not found: %s" % path], "warnings": []}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {"ok": false, "project": {}, "errors": ["Cannot open timeline file: %s" % path], "warnings": []}
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if parsed == null:
		return {"ok": false, "project": {}, "errors": ["Invalid JSON syntax in %s" % path], "warnings": []}
	return validate_and_normalize(parsed)


static func load_from_file(path: String) -> Dictionary:
	var res := load_from_file_validated(path)
	for w in res.get("warnings", []):
		push_warning("[TimelineData] " + String(w))
	if not bool(res.get("ok", false)):
		for e in res.get("errors", []):
			push_warning("[TimelineData] " + String(e))
		return {}
	return res["project"] as Dictionary


static func _strip_bbcode(s: String) -> String:
	var regex := RegEx.new()
	regex.compile("\\[[^\\]]+\\]")
	return regex.sub(s, "", true)
