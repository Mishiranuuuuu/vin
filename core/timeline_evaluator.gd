class_name TimelineEvaluator
extends RefCounted
## Unified deterministic timeline evaluator & scheduler shared by StagePreview and TimelineRunner.
## Ensures every track (Dialogue, Character, Background/UI, Audio, Window/4th Wall, Script)
## obeys identical ordering, spanning, overlap, cutaway-restore, and auto-cleanup rules.

const KIND_PRIORITY := {
	"set_var": 0,
	"scene": 10,
	"dialog_reset": 12,
	"dialog_slide": 14,
	"show_char": 20,
	"hide_char": 25,
	"move_char": 30,
	"scale_char": 32,
	"hide_image": 33,
	"show_image": 33,
	"stop_video": 33,
	"clear_shader": 34,
	"set_shader": 36,
	"stop_music": 40,
	"play_music": 42,
	"play_sound": 44,
	"window_title": 50,
	"window_fullscreen": 52,
	"resize_window": 54,
	"window_slide": 56,
	"window_center": 58,
	"window_shake": 60,
	"create_sub_window": 70,
	"sub_window_move_char": 72,
	"sub_window_say": 74,
	"close_sub_window": 76,
	"fake_error": 80,
	"notify": 82,
	"open_web": 84,
	"change_wallpaper": 86,
	"restore_wallpaper": 88,
	"force_close_window": 90,
	"call_script": 95,
	"wait": 100,
	"play_video": 102,
	"popup": 105,
	"say": 110,
	"narrator": 112,
	"choice": 120,
	"jump": 130,
}

const BLOCKING_KINDS := ["say", "narrator", "choice", "jump", "wait", "popup", "play_video"]
const DEFAULT_BEAT_DURATION_MS := 1000


static func get_priority(kind: String) -> int:
	return int(KIND_PRIORITY.get(kind, 50))


static func is_blocking(kind: String) -> bool:
	return kind in BLOCKING_KINDS


static func is_clip_blocking(clip: Dictionary) -> bool:
	var k := String(clip.get("kind", ""))
	if k == "popup" and not bool(clip.get("params", {}).get("blocking", true)):
		return false
	if k == "play_video" and not bool(clip.get("params", {}).get("wait_until_finished", true)):
		return false
	return is_blocking(k)


## Canonical beat wait duration (in ms) for a non-blocking beat, shared by
## TimelineRunner and StagePreview so editor preview and runtime stay in sync.
static func compute_non_blocking_beat_ms(starting_here: Array) -> int:
	var beat_wait_ms := DEFAULT_BEAT_DURATION_MS
	for c in starting_here:
		var end_ms := TimelineData.get_enter_ms(c) + TimelineData.get_duration_ms(c) + TimelineData.get_exit_ms(c)
		if end_ms > beat_wait_ms:
			beat_wait_ms = end_ms
	return beat_wait_ms


## Canonical beat pacing policy shared by TimelineRunner and StagePreview.
## Classifies how `beat` should advance ("clock", "wait", "jump", "dialogue", "choice", "popup", "video")
## and returns the exact canonical `duration_ms` for clock/wait/jump beats.
static func compute_beat_pacing(clips: Array, beat: int) -> Dictionary:
	var raw_starting: Array = []
	for c in clips:
		if int(c.get("beat", 0)) == beat:
			raw_starting.append(c)
	var starting_here := sort_clips_by_priority(raw_starting)
	var blocking_clips: Array = []
	for c in starting_here:
		if is_clip_blocking(c):
			blocking_clips.append(c)

	if blocking_clips.is_empty():
		return {
			"has_blocking": false,
			"mode": "clock",
			"duration_ms": compute_non_blocking_beat_ms(starting_here),
			"blocking_clips": blocking_clips,
			"starting_here": starting_here,
		}

	var has_choice := false
	var has_dialogue := false
	var has_popup := false
	var has_video := false
	var has_wait := false
	var has_jump := false
	var total_wait_ms := 0
	for c in blocking_clips:
		var k := String(c.get("kind", ""))
		var p: Dictionary = c.get("params", {})
		match k:
			"choice":
				has_choice = true
			"say", "narrator":
				has_dialogue = true
			"popup":
				has_popup = true
			"play_video":
				has_video = true
			"wait":
				has_wait = true
				var d := TimelineData.get_duration_ms(c)
				if d <= 0:
					d = int(p.get("duration_ms", 500))
				total_wait_ms += TimelineData.get_enter_ms(c) + d + TimelineData.get_exit_ms(c)
			"jump":
				has_jump = true
				total_wait_ms += TimelineData.get_enter_ms(c)

	var mode := "wait"
	if has_choice:
		mode = "choice"
	elif has_dialogue:
		mode = "dialogue"
	elif has_popup:
		mode = "popup"
	elif has_video:
		mode = "video"
	elif has_wait:
		mode = "wait"
	elif has_jump:
		mode = "jump"

	return {
		"has_blocking": true,
		"mode": mode,
		"duration_ms": total_wait_ms,
		"blocking_clips": blocking_clips,
		"starting_here": starting_here,
	}


static func get_clip_span(clip: Dictionary) -> int:
	return maxi(1, int(clip.get("span", 1)))


static func is_clip_active_at(clip: Dictionary, seq_idx: int) -> bool:
	var start := int(clip.get("beat", 0))
	return start <= seq_idx and seq_idx < start + get_clip_span(clip)


static func is_clip_continuing_at(clip: Dictionary, seq_idx: int) -> bool:
	var start := int(clip.get("beat", 0))
	return start < seq_idx and seq_idx < start + get_clip_span(clip)


static func sort_clips_by_priority(clips: Array) -> Array:
	var indexed: Array = []
	for i in range(clips.size()):
		indexed.append({"idx": i, "clip": clips[i]})
	indexed.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var pa := get_priority(String(a["clip"].get("kind", "")))
		var pb := get_priority(String(b["clip"].get("kind", "")))
		if pa != pb:
			return pa < pb
		var sa := int(a["clip"].get("beat", 0))
		var sb := int(b["clip"].get("beat", 0))
		if sa != sb:
			return sa < sb
		return int(a["idx"]) < int(b["idx"])
	)
	var out: Array = []
	for item in indexed:
		out.append(item["clip"])
	return out


static func sort_clips_by_start(clips: Array) -> Array:
	var indexed: Array = []
	for i in range(clips.size()):
		indexed.append({"idx": i, "clip": clips[i]})
	indexed.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var sa := int(a["clip"].get("beat", 0))
		var sb := int(b["clip"].get("beat", 0))
		if sa != sb:
			return sa < sb
		return int(a["idx"]) < int(b["idx"])
	)
	var out: Array = []
	for item in indexed:
		out.append(item["clip"])
	return out


## Returns the highest sequence index that the runtime should step through for a scene.
## Accounts for clip spans AND stretched (span > 1) auto-cleanup boundaries
## (create_sub_window, window_fullscreen, change_wallpaper) so cleanup always executes.
static func get_max_executable_seq(clips: Array) -> int:
	var max_seq := 0
	for c in clips:
		var start := int(c.get("beat", 0))
		var span := get_clip_span(c)
		var kind := String(c.get("kind", ""))
		if start > max_seq:
			max_seq = start
		if kind in [
			"say", "narrator", "choice", "popup", "window_shake",
			"move_char", "scale_char", "dialog_slide",
			"window_slide", "resize_window", "hide_char",
		]:
			var end_inclusive := start + span - 1
			if end_inclusive > max_seq:
				max_seq = end_inclusive
		# Stretched stateful OS/window/shader/media clips perform auto-cleanup at `start + span`
		if span > 1 and kind in ["create_sub_window", "change_wallpaper", "set_shader", "show_image", "play_video"]:
			if start + span > max_seq:
				max_seq = start + span
		elif span > 1 and kind == "window_fullscreen" and bool(c.get("params", {}).get("enabled", false)):
			if start + span > max_seq:
				max_seq = start + span
	return max_seq


## Computes the persistent state (background, characters, BGM, dialog pos, shaders, images, video,
## window title, vars) carried into `target_scene` by walking the shortest reachable path from
## `project["start_sequence"]` to `target_scene`. Matches live runtime scene-to-scene carryover!
static func compute_scene_entry_state(project: Dictionary, target_scene: String, default_dialog_pos: Vector2, safe_meta: bool = true) -> Dictionary:
	var seqs: Dictionary = project.get("sequences", {})
	if seqs.is_empty() or target_scene.is_empty() or not seqs.has(target_scene):
		return {}

	var start_seq := String(project.get("start_sequence", ""))
	if start_seq.is_empty() or not seqs.has(start_seq):
		start_seq = String(seqs.keys()[0])
	if start_seq == target_scene:
		return {}

	# BFS across jump/choice transitions (in beat order) to find shortest path start_seq -> target_scene
	var visited: Dictionary = {start_seq: true}
	var parent_edge: Dictionary = {} # scene_name -> { "from": String, "beat": int }
	var queue: Array[String] = [start_seq]
	var head := 0
	var found := false

	while head < queue.size() and not found:
		var cur := queue[head]
		head += 1
		var cur_seq: Dictionary = seqs.get(cur, {})
		var clips: Array = cur_seq.get("clips", []).duplicate()
		clips.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return int(a.get("beat", 0)) < int(b.get("beat", 0))
		)
		for c in clips:
			var kind := String(c.get("kind", ""))
			var beat := int(c.get("beat", 0))
			var p: Dictionary = c.get("params", {})
			var targets: Array[String] = []
			if kind == "jump":
				var t := String(p.get("target", "")).strip_edges()
				if not t.is_empty():
					targets.append(t)
			elif kind == "choice":
				for opt in p.get("options", []):
					if opt is Dictionary:
						var t := String(opt.get("target", "")).strip_edges()
						if not t.is_empty():
							targets.append(t)
			for nxt in targets:
				if seqs.has(nxt) and not visited.has(nxt):
					visited[nxt] = true
					parent_edge[nxt] = {"from": cur, "beat": beat}
					if nxt == target_scene:
						found = true
						break
					queue.append(nxt)
			if found:
				break

	if not found:
		return {}

	# Reconstruct hops: [{ "scene": from_scene, "exit_beat": beat }, ...]
	var hops: Array[Dictionary] = []
	var cursor := target_scene
	while cursor != start_seq and parent_edge.has(cursor):
		var edge_info: Dictionary = parent_edge[cursor]
		hops.push_front({"scene": String(edge_info["from"]), "exit_beat": int(edge_info["beat"])})
		cursor = String(edge_info["from"])

	var carried: Dictionary = {}
	for hop in hops:
		var sname := String(hop["scene"])
		var exit_b := int(hop["exit_beat"])
		var evaluated := evaluate_state_at(seqs[sname], exit_b, default_dialog_pos, safe_meta, carried)
		carried = extract_carryover_state(evaluated)
	return carried


## Extracts only persistent cross-scene state (drops per-beat dialogue/choices/popup/events).
static func extract_carryover_state(evaluated: Dictionary) -> Dictionary:
	if evaluated.is_empty():
		return {}
	var chars_copy: Dictionary = {}
	var raw_chars: Dictionary = evaluated.get("characters", {})
	for k in raw_chars.keys():
		var cd: Dictionary = raw_chars[k]
		chars_copy[k] = {
			"image": String(cd.get("image", "")),
			"pos": cd.get("pos", Vector2(440, 50)),
			"scale": float(cd.get("scale", 1.0)),
		}
	return {
		"background": String(evaluated.get("background", "")),
		"characters": chars_copy,
		"dialog_pos": evaluated.get("dialog_pos", null),
		"bgm": String(evaluated.get("bgm", "")),
		"window_title": String(evaluated.get("window_title", "")),
		"fullscreen": bool(evaluated.get("fullscreen", false)),
		"wallpaper": String(evaluated.get("wallpaper", "")),
		"sub_windows": (evaluated.get("sub_windows", {}) as Dictionary).duplicate(true),
		"shaders": (evaluated.get("shaders", {}) as Dictionary).duplicate(true),
		"images": (evaluated.get("images", {}) as Dictionary).duplicate(true),
		"video": (evaluated.get("video", {}) as Dictionary).duplicate(true),
		"vars": (evaluated.get("vars", {}) as Dictionary).duplicate(true),
	}


## Resolves the exact state of ALL tracks at `target_seq` by stepping deterministically from 0..target_seq.
## Optional `initial_state` carries persistent state from predecessor scenes (background, characters, BGM, etc.).
## Used directly by StagePreview and as the reference rule set for TimelineRunner.
static func evaluate_state_at(seq: Dictionary, target_seq: int, default_dialog_pos: Vector2, safe_meta: bool = true, initial_state: Dictionary = {}) -> Dictionary:
	var clips: Array = seq.get("clips", [])

	var bg_name := String(initial_state.get("background", ""))
	var char_state: Dictionary = {} # char_name -> { image, pos, scale }
	if initial_state.has("characters") and initial_state["characters"] is Dictionary:
		for k in (initial_state["characters"] as Dictionary).keys():
			var cd: Dictionary = initial_state["characters"][k]
			char_state[k] = {
				"image": String(cd.get("image", "")),
				"pos": cd.get("pos", Vector2(440, 50)),
				"scale": float(cd.get("scale", 1.0)),
			}
	var dlg_pos: Vector2 = initial_state["dialog_pos"] if (initial_state.get("dialog_pos", null) is Vector2) else default_dialog_pos
	var speaker := ""
	var dialogue := ""
	var choice_options: Array = []
	var active_popup: Dictionary = {}
	var active_bgm := String(initial_state.get("bgm", ""))
	var active_title := String(initial_state.get("window_title", ""))
	var active_fullscreen := bool(initial_state.get("fullscreen", false))
	var active_wallpaper := String(initial_state.get("wallpaper", ""))
	var active_sub_windows: Dictionary = (initial_state.get("sub_windows", {}) as Dictionary).duplicate(true)
	var active_shaders: Dictionary = (initial_state.get("shaders", {}) as Dictionary).duplicate(true)
	var active_images: Dictionary = (initial_state.get("images", {}) as Dictionary).duplicate(true)
	var active_video: Dictionary = (initial_state.get("video", {}) as Dictionary).duplicate(true)
	var vars: Dictionary = (initial_state.get("vars", {}) as Dictionary).duplicate(true)
	var events: Array[String] = []

	# Bucket starting clips by sequence index
	var starts_at: Dictionary = {}
	for c in clips:
		var b := int(c.get("beat", 0))
		if b <= target_seq:
			if not starts_at.has(b):
				starts_at[b] = []
			starts_at[b].append(c)

	for b in range(target_seq + 1):
		var is_current := (b == target_seq)
		if is_current:
			choice_options.clear()
			active_popup = {}
			speaker = ""
			dialogue = ""
			events.clear()

		# 1. Auto-cleanup for stretched (span > 1) stateful meta clips that just ended at `b`
		for c in clips:
			var span := get_clip_span(c)
			if span <= 1:
				continue
			var end_b := int(c.get("beat", 0)) + span
			if end_b != b:
				continue
			var kind := String(c.get("kind", ""))
			var p: Dictionary = c.get("params", {})
			match kind:
				"create_sub_window":
					var sid := String(p.get("id", "sub_1"))
					if active_sub_windows.has(sid) and not _has_later_clip(clips, "create_sub_window", sid, b):
						active_sub_windows.erase(sid)
						if is_current:
							events.append("[FX] Auto-Close SubWin: %s" % sid)
				"window_fullscreen":
					if bool(p.get("enabled", false)) and active_fullscreen and not _has_active_fullscreen_at(clips, b):
						active_fullscreen = false
						if is_current:
							events.append("[SAFE] Auto-Exit Fullscreen" if safe_meta else "[FX] Auto-Exit Fullscreen")
				"change_wallpaper":
					if not active_wallpaper.is_empty() and not _has_active_wallpaper_at(clips, b):
						active_wallpaper = ""
						if is_current:
							events.append("[SAFE] Auto-Restore Wallpaper" if safe_meta else "[FX] Auto-Restore Wallpaper")
				"set_shader":
					var stgt := String(p.get("target", "screen"))
					var schar := String(p.get("character", ""))
					var slot := ShaderLibrary.target_slot_key(stgt, schar)
					if active_shaders.has(slot) and not _has_later_shader_clip(clips, slot, b):
						active_shaders.erase(slot)
						if is_current:
							events.append("[FX] Auto-Clear Shader (%s)" % (schar if stgt == "character" else stgt.capitalize()))
				"show_image":
					var img_id := String(p.get("id", "cg_1"))
					if active_images.has(img_id) and not _has_later_clip(clips, "show_image", img_id, b):
						active_images.erase(img_id)
						if is_current:
							events.append("[IMG] Auto-Hide Image: %s" % img_id)
				"play_video":
					if not active_video.is_empty() and not _has_later_kind(clips, "play_video", b):
						active_video = {}
						if is_current:
							events.append("[VIDEO] Auto-Stop Video")

		# 2. Execute all clips STARTING at `b` in deterministic priority order
		var starting_here: Array = sort_clips_by_priority(starts_at.get(b, []))
		var starting_kinds: Dictionary = {}
		var started_chars_hidden: Dictionary = {}

		for clip in starting_here:
			var kind := String(clip.get("kind", ""))
			starting_kinds[kind] = true
			var p: Dictionary = clip.get("params", {})
			match kind:
				"set_var":
					vars[String(p.get("key", ""))] = p.get("value", "")
					if is_current:
						events.append("[VAR] %s = %s" % [String(p.get("key", "")), String(p.get("value", ""))])
				"scene":
					bg_name = String(p.get("background", ""))
				"dialog_reset":
					dlg_pos = default_dialog_pos
				"dialog_slide":
					dlg_pos = Vector2(float(p.get("x", 100.0)), float(p.get("y", 100.0)))
				"show_char":
					var cn := String(p.get("character", "Sakura"))
					var prev: Dictionary = char_state.get(cn, {"image": "", "pos": Vector2(440, 50), "scale": 1.0})
					var x := float(p.get("x", -1.0))
					var y := float(p.get("y", -1.0))
					var pos: Vector2 = prev["pos"]
					if x != -1.0 or y != -1.0:
						pos = Vector2(x, y)
					var sc := float(p.get("scale", -1.0))
					if sc <= 0.0:
						sc = float(prev["scale"])
					char_state[cn] = {"image": String(p.get("image", prev["image"])), "pos": pos, "scale": sc}
				"hide_char":
					var cn := String(p.get("character", ""))
					char_state.erase(cn)
					started_chars_hidden[cn] = true
				"move_char":
					var cn := String(p.get("character", "Sakura"))
					if char_state.has(cn):
						char_state[cn]["pos"] = Vector2(float(p.get("x", 100.0)), float(p.get("y", 50.0)))
				"scale_char":
					var cn := String(p.get("character", "Sakura"))
					if char_state.has(cn):
						char_state[cn]["scale"] = float(p.get("scale", 1.0))
				"show_image":
					var img_id := String(p.get("id", "cg_1"))
					active_images[img_id] = {
						"id": img_id,
						"image": String(p.get("image", "")),
						"fit": String(p.get("fit", "center")),
						"x": float(p.get("x", 640.0)),
						"y": float(p.get("y", 320.0)),
						"scale": float(p.get("scale", 0.75)),
						"layer": String(p.get("layer", "below_dialogue")),
					}
					if is_current:
						events.append("[IMG] " + TimelineData.get_clip_summary(clip))
				"hide_image":
					var img_id := String(p.get("id", "cg_1"))
					if img_id == "all" or img_id.is_empty():
						active_images.clear()
					else:
						active_images.erase(img_id)
					if is_current:
						events.append("[IMG] " + TimelineData.get_clip_summary(clip))
				"play_video":
					var vname := String(p.get("video", ""))
					var vloop := bool(p.get("loop", false))
					var vwait := bool(p.get("wait_until_finished", true))
					var vdata := {
						"video": vname,
						"loop": vloop,
						"wait_until_finished": vwait,
						"allow_skip": bool(p.get("allow_skip", true)),
						"layer": String(p.get("layer", "above_dialogue")),
						"volume": clampf(float(p.get("volume", 1.0)), 0.0, 1.0),
						"fit": String(p.get("fit", "contain")),
					}
					# Non-looping blocking cutscenes finish on the beat they run; looping/background videos persist
					if is_current or vloop or not vwait:
						active_video = vdata
					else:
						active_video = {}
					if is_current:
						events.append("[VIDEO] " + TimelineData.get_clip_summary(clip))
				"stop_video":
					active_video = {}
					if is_current:
						events.append("[VIDEO] Stop Video")
				"set_shader":
					var stgt := String(p.get("target", "screen"))
					var schar := String(p.get("character", ""))
					var slot := ShaderLibrary.target_slot_key(stgt, schar)
					active_shaders[slot] = {
						"shader": String(p.get("shader", "glitch")),
						"target": stgt,
						"character": schar,
						"intensity": clampf(float(p.get("intensity", 0.65)), 0.0, 1.0),
						"uniforms": (p.get("uniforms", {}) as Dictionary).duplicate(true),
					}
					if is_current:
						events.append("[SHADER] " + TimelineData.get_clip_summary(clip))
				"clear_shader":
					var ctgt := String(p.get("target", "screen"))
					var cchar := String(p.get("character", ""))
					if ctgt == "all":
						active_shaders.clear()
					else:
						active_shaders.erase(ShaderLibrary.target_slot_key(ctgt, cchar))
					if is_current:
						events.append("[SHADER] " + TimelineData.get_clip_summary(clip))
				"stop_music":
					active_bgm = ""
					if is_current:
						events.append("[AUDIO] Stop BGM")
				"play_music":
					active_bgm = String(p.get("track", ""))
					if is_current:
						events.append("[AUDIO] BGM: %s" % active_bgm)
				"play_sound":
					if is_current:
						events.append("[AUDIO] SFX: %s" % String(p.get("sound", "")))
				"window_title":
					active_title = String(p.get("title", ""))
					if is_current:
						events.append("[FX] Title: %s" % active_title)
				"window_fullscreen":
					active_fullscreen = bool(p.get("enabled", false))
					if is_current:
						events.append(("[SAFE] " if safe_meta else "[FX] ") + TimelineData.get_clip_summary(clip))
				"create_sub_window":
					var sid := String(p.get("id", "sub_1"))
					active_sub_windows[sid] = String(p.get("title", sid))
					if is_current:
						events.append("[FX] " + TimelineData.get_clip_summary(clip))
				"close_sub_window":
					var sid := String(p.get("id", "clone_win"))
					active_sub_windows.erase(sid)
					if is_current:
						events.append("[FX] " + TimelineData.get_clip_summary(clip))
				"change_wallpaper":
					active_wallpaper = String(p.get("image", ""))
					if is_current:
						events.append(("[SAFE] " if safe_meta else "[FX] ") + TimelineData.get_clip_summary(clip))
				"restore_wallpaper":
					active_wallpaper = ""
					if is_current:
						events.append(("[SAFE] " if safe_meta else "[FX] ") + TimelineData.get_clip_summary(clip))
				"say":
					if is_current:
						speaker = String(p.get("speaker", ""))
						dialogue = String(p.get("text", ""))
				"narrator":
					if is_current:
						speaker = ""
						dialogue = String(p.get("text", ""))
				"choice":
					if is_current:
						choice_options = p.get("options", [])
				"popup":
					if is_current:
						active_popup = {
							"title": String(p.get("title", "Notice")),
							"message": String(p.get("message", "")),
							"button_text": String(p.get("button_text", "OK")),
							"style": String(p.get("style", "info")),
							"image": String(p.get("image", "")),
							"blocking": bool(p.get("blocking", true)),
							"duration_ms": TimelineData.get_duration_ms(clip),
						}
						events.append("[POPUP] " + String(active_popup["title"]))
				"jump":
					if is_current:
						events.append("Jump -> Scene '%s'" % String(p.get("target", "")))
				"wait":
					if is_current:
						events.append("Wait %dms" % int(p.get("duration_ms", 500)))
				"window_shake", "window_slide", "window_center", "resize_window", \
				"sub_window_say", "sub_window_move_char", "call_script", \
				"fake_error", "notify", "open_web", "force_close_window":
					if is_current:
						var is_safe_kind := kind in ["force_close_window", "fake_error", "notify", "open_web"]
						var prefix := "[SAFE] " if (safe_meta and is_safe_kind) else "[FX] "
						events.append(prefix + TimelineData.get_clip_summary(clip))

		# 3. Apply CONTINUING spanning clips (start < b < start + span) across ALL tracks!
		# Ordered oldest -> newest so newer clips win, and a clip starting at `b` wins over older spans.
		var continuing: Array = []
		for c in clips:
			if is_clip_continuing_at(c, b):
				continuing.append(c)
		continuing = sort_clips_by_start(continuing)

		# 3a. Spanning Background (restores underlying spanning BG after a 1-seq cutaway!)
		if not starting_kinds.has("scene"):
			var top_bg := _latest_of_kind(continuing, "scene")
			if not top_bg.is_empty():
				bg_name = String(top_bg.get("params", {}).get("background", bg_name))

		# 3b. Spanning Dialog position (holds dialog_slide over earlier resets/moves)
		if not starting_kinds.has("dialog_slide") and not starting_kinds.has("dialog_reset"):
			var top_dlg := _latest_of_kinds(continuing, ["dialog_slide", "dialog_reset"])
			if not top_dlg.is_empty():
				if String(top_dlg.get("kind", "")) == "dialog_reset":
					dlg_pos = default_dialog_pos
				else:
					var dp: Dictionary = top_dlg.get("params", {})
					dlg_pos = Vector2(float(dp.get("x", 100.0)), float(dp.get("y", 100.0)))

		# 3c. Spanning Character transforms & hide holds
		for c in continuing:
			var kind := String(c.get("kind", ""))
			var p: Dictionary = c.get("params", {})
			match kind:
				"hide_char":
					var cn := String(p.get("character", ""))
					if not _has_clip_for_char_at(starting_here, "show_char", cn):
						char_state.erase(cn)
				"move_char":
					var cn := String(p.get("character", "Sakura"))
					if char_state.has(cn) and not _has_clip_for_char_at(starting_here, "move_char", cn):
						char_state[cn]["pos"] = Vector2(float(p.get("x", 100.0)), float(p.get("y", 50.0)))
				"scale_char":
					var cn := String(p.get("character", "Sakura"))
					if char_state.has(cn) and not _has_clip_for_char_at(starting_here, "scale_char", cn):
						char_state[cn]["scale"] = float(p.get("scale", 1.0))

		# 3c-2. Spanning Shaders & Media (restores underlying spanning shader/image/video after a shorter cutaway ends!)
		for c in continuing:
			var ck := String(c.get("kind", ""))
			if ck == "set_shader":
				var sp: Dictionary = c.get("params", {})
				var stgt := String(sp.get("target", "screen"))
				var schar := String(sp.get("character", ""))
				var slot := ShaderLibrary.target_slot_key(stgt, schar)
				if not _has_shader_clip_for_slot_at(starting_here, slot):
					active_shaders[slot] = {
						"shader": String(sp.get("shader", "glitch")),
						"target": stgt,
						"character": schar,
						"intensity": clampf(float(sp.get("intensity", 0.65)), 0.0, 1.0),
						"uniforms": (sp.get("uniforms", {}) as Dictionary).duplicate(true),
					}
			elif ck == "show_image":
				var ip: Dictionary = c.get("params", {})
				var iid := String(ip.get("id", "cg_1"))
				if not _has_image_clip_for_id_at(starting_here, iid):
					active_images[iid] = {
						"id": iid,
						"image": String(ip.get("image", "")),
						"fit": String(ip.get("fit", "center")),
						"x": float(ip.get("x", 640.0)),
						"y": float(ip.get("y", 320.0)),
						"scale": float(ip.get("scale", 0.75)),
						"layer": String(ip.get("layer", "below_dialogue")),
					}
			elif ck == "play_video":
				if not starting_kinds.has("play_video") and not starting_kinds.has("stop_video"):
					var vp: Dictionary = c.get("params", {})
					active_video = {
						"video": String(vp.get("video", "")),
						"loop": bool(vp.get("loop", false)),
						"wait_until_finished": bool(vp.get("wait_until_finished", true)),
						"allow_skip": bool(vp.get("allow_skip", true)),
						"layer": String(vp.get("layer", "above_dialogue")),
						"volume": clampf(float(vp.get("volume", 1.0)), 0.0, 1.0),
						"fit": String(vp.get("fit", "contain")),
					}

		# 3d. Spanning Audio (restores underlying BGM after a shorter cutaway BGM ends)
		if not starting_kinds.has("play_music") and not starting_kinds.has("stop_music"):
			var top_audio := _latest_of_kinds(continuing, ["play_music", "stop_music"])
			if not top_audio.is_empty():
				if String(top_audio.get("kind", "")) == "stop_music":
					active_bgm = ""
				else:
					active_bgm = String(top_audio.get("params", {}).get("track", active_bgm))

		# 3e. Spanning Window Title, Fullscreen & Wallpaper (restores underlying span after shorter override ends)
		if not starting_kinds.has("window_title"):
			var top_title := _latest_of_kind(continuing, "window_title")
			if not top_title.is_empty():
				active_title = String(top_title.get("params", {}).get("title", active_title))
		if not starting_kinds.has("window_fullscreen"):
			var top_fs := _latest_of_kind(continuing, "window_fullscreen")
			if not top_fs.is_empty():
				active_fullscreen = bool(top_fs.get("params", {}).get("enabled", false))
		if not starting_kinds.has("change_wallpaper") and not starting_kinds.has("restore_wallpaper"):
			var top_wp := _latest_of_kinds(continuing, ["change_wallpaper", "restore_wallpaper"])
			if not top_wp.is_empty():
				if String(top_wp.get("kind", "")) == "restore_wallpaper":
					active_wallpaper = ""
				else:
					active_wallpaper = String(top_wp.get("params", {}).get("image", active_wallpaper))

		# 3f. Spanning Variable overrides
		for c in continuing:
			if String(c.get("kind", "")) == "set_var":
				var key := String(c.get("params", {}).get("key", ""))
				if not _has_var_at(starting_here, key):
					vars[key] = c.get("params", {}).get("value", "")

		# 3g. Spanning Dialogue & Choice (keeps dialogue/choices visible across their stretched length!)
		if is_current:
			if not starting_kinds.has("say") and not starting_kinds.has("narrator"):
				var top_dlg_line := _latest_of_kinds(continuing, ["say", "narrator"])
				if not top_dlg_line.is_empty():
					var lp: Dictionary = top_dlg_line.get("params", {})
					if String(top_dlg_line.get("kind", "")) == "say":
						speaker = String(lp.get("speaker", ""))
						dialogue = String(lp.get("text", ""))
					else:
						speaker = ""
						dialogue = String(lp.get("text", ""))

			if not starting_kinds.has("choice"):
				var top_choice := _latest_of_kind(continuing, "choice")
				if not top_choice.is_empty():
					choice_options = top_choice.get("params", {}).get("options", [])

			if not starting_kinds.has("popup"):
				var top_pop := _latest_of_kind(continuing, "popup")
				if not top_pop.is_empty():
					var pp: Dictionary = top_pop.get("params", {})
					active_popup = {
						"title": String(pp.get("title", "Notice")),
						"message": String(pp.get("message", "")),
						"button_text": String(pp.get("button_text", "OK")),
						"style": String(pp.get("style", "info")),
						"image": String(pp.get("image", "")),
						"blocking": bool(pp.get("blocking", true)),
						"duration_ms": TimelineData.get_duration_ms(top_pop),
					}

			# 3h. Continuing preview badges for active Audio / Window / SubWin / Meta / Script spans
			if not active_bgm.is_empty() and not starting_kinds.has("play_music"):
				events.append("[AUDIO] ♪ %s" % active_bgm)
			for sid in active_sub_windows.keys():
				if not _has_subwin_clip_at(starting_here, "create_sub_window", sid):
					events.append("[SUBWIN] Active: %s" % String(active_sub_windows[sid]))
			for c in continuing:
				var ck := String(c.get("kind", ""))
				if ck in ["window_shake", "window_slide", "resize_window", "call_script"]:
					if not starting_kinds.has(ck):
						events.append("[HOLD] " + TimelineData.get_clip_summary(c))

	return {
		"background": bg_name,
		"characters": char_state,
		"dialog_pos": dlg_pos,
		"speaker": speaker,
		"dialogue": dialogue,
		"choices": choice_options,
		"popup": active_popup,
		"bgm": active_bgm,
		"window_title": active_title,
		"fullscreen": active_fullscreen,
		"wallpaper": active_wallpaper,
		"sub_windows": active_sub_windows,
		"shaders": active_shaders,
		"images": active_images,
		"video": active_video,
		"vars": vars,
		"events": events,
	}


static func _latest_of_kind(sorted_clips: Array, kind: String) -> Dictionary:
	var result: Dictionary = {}
	for c in sorted_clips:
		if String(c.get("kind", "")) == kind:
			result = c
	return result


static func _latest_of_kinds(sorted_clips: Array, kinds: Array[String]) -> Dictionary:
	var result: Dictionary = {}
	for c in sorted_clips:
		if String(c.get("kind", "")) in kinds:
			result = c
	return result


static func _has_clip_for_char_at(clips_here: Array, kind: String, char_name: String) -> bool:
	for c in clips_here:
		if String(c.get("kind", "")) == kind and String(c.get("params", {}).get("character", "")) == char_name:
			return true
	return false


static func _has_var_at(clips_here: Array, key: String) -> bool:
	for c in clips_here:
		if String(c.get("kind", "")) == "set_var" and String(c.get("params", {}).get("key", "")) == key:
			return true
	return false


static func _has_subwin_clip_at(clips_here: Array, kind: String, sub_id: String) -> bool:
	for c in clips_here:
		if String(c.get("kind", "")) == kind and String(c.get("params", {}).get("id", "")) == sub_id:
			return true
	return false


static func _has_later_clip(all_clips: Array, kind: String, sub_id: String, at_seq: int) -> bool:
	for c in all_clips:
		if String(c.get("kind", "")) == kind and String(c.get("params", {}).get("id", "")) == sub_id:
			var sb := int(c.get("beat", 0))
			if sb <= at_seq and at_seq < sb + get_clip_span(c):
				return true
	return false


static func _has_shader_clip_for_slot_at(clips_here: Array, slot: String) -> bool:
	for c in clips_here:
		var k := String(c.get("kind", ""))
		if k == "set_shader":
			var p: Dictionary = c.get("params", {})
			if ShaderLibrary.target_slot_key(String(p.get("target", "screen")), String(p.get("character", ""))) == slot:
				return true
		elif k == "clear_shader":
			var p: Dictionary = c.get("params", {})
			var ctgt := String(p.get("target", "screen"))
			if ctgt == "all" or ShaderLibrary.target_slot_key(ctgt, String(p.get("character", ""))) == slot:
				return true
	return false


static func _has_later_shader_clip(all_clips: Array, slot: String, at_seq: int) -> bool:
	for c in all_clips:
		if String(c.get("kind", "")) == "set_shader":
			var p: Dictionary = c.get("params", {})
			if ShaderLibrary.target_slot_key(String(p.get("target", "screen")), String(p.get("character", ""))) == slot:
				var sb := int(c.get("beat", 0))
				if sb <= at_seq and at_seq < sb + get_clip_span(c):
					return true
	return false


static func _has_image_clip_for_id_at(clips_here: Array, img_id: String) -> bool:
	for c in clips_here:
		var k := String(c.get("kind", ""))
		if k == "show_image" and String(c.get("params", {}).get("id", "cg_1")) == img_id:
			return true
		elif k == "hide_image":
			var hid := String(c.get("params", {}).get("id", "cg_1"))
			if hid == "all" or hid.is_empty() or hid == img_id:
				return true
	return false


static func _has_later_kind(all_clips: Array, kind: String, at_seq: int) -> bool:
	for c in all_clips:
		if String(c.get("kind", "")) == kind:
			var sb := int(c.get("beat", 0))
			if sb <= at_seq and at_seq < sb + get_clip_span(c):
				return true
	return false


static func _has_active_fullscreen_at(all_clips: Array, at_seq: int) -> bool:
	var latest_start := -1
	var latest_enabled := false
	for c in all_clips:
		if String(c.get("kind", "")) == "window_fullscreen":
			var sb := int(c.get("beat", 0))
			if sb <= at_seq and at_seq < sb + get_clip_span(c):
				if sb >= latest_start:
					latest_start = sb
					latest_enabled = bool(c.get("params", {}).get("enabled", false))
	return latest_start >= 0 and latest_enabled


static func _has_active_wallpaper_at(all_clips: Array, at_seq: int) -> bool:
	var latest_start := -1
	var latest_is_change := false
	for c in all_clips:
		var k := String(c.get("kind", ""))
		if k == "change_wallpaper" or k == "restore_wallpaper":
			var sb := int(c.get("beat", 0))
			if sb <= at_seq and at_seq < sb + get_clip_span(c):
				if sb >= latest_start:
					latest_start = sb
					latest_is_change = (k == "change_wallpaper")
	return latest_start >= 0 and latest_is_change
