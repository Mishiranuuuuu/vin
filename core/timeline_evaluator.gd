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
	"say": 110,
	"narrator": 112,
	"choice": 120,
	"jump": 130,
}

const BLOCKING_KINDS := ["say", "narrator", "choice", "jump", "wait"]


static func get_priority(kind: String) -> int:
	return int(KIND_PRIORITY.get(kind, 50))


static func is_blocking(kind: String) -> bool:
	return kind in BLOCKING_KINDS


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
			"say", "narrator", "choice", "window_shake",
			"move_char", "scale_char", "dialog_slide",
			"window_slide", "resize_window", "hide_char",
		]:
			var end_inclusive := start + span - 1
			if end_inclusive > max_seq:
				max_seq = end_inclusive
		# Stretched stateful OS/window/shader clips perform auto-cleanup at `start + span`
		if span > 1 and kind in ["create_sub_window", "change_wallpaper", "set_shader"]:
			if start + span > max_seq:
				max_seq = start + span
		elif span > 1 and kind == "window_fullscreen" and bool(c.get("params", {}).get("enabled", false)):
			if start + span > max_seq:
				max_seq = start + span
	return max_seq


## Resolves the exact state of ALL tracks at `target_seq` by stepping deterministically from 0..target_seq.
## Used directly by StagePreview and as the reference rule set for TimelineRunner.
static func evaluate_state_at(seq: Dictionary, target_seq: int, default_dialog_pos: Vector2, safe_meta: bool = true) -> Dictionary:
	var clips: Array = seq.get("clips", [])

	var bg_name := ""
	var char_state: Dictionary = {} # char_name -> { image, pos, scale }
	var dlg_pos := default_dialog_pos
	var speaker := ""
	var dialogue := ""
	var choice_options: Array = []
	var active_bgm := ""
	var active_title := ""
	var active_fullscreen := false
	var active_wallpaper := ""
	var active_sub_windows: Dictionary = {} # id -> title
	var active_shaders: Dictionary = {} # slot_key -> { shader, target, character, intensity, uniforms }
	var vars: Dictionary = {}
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
					if bool(p.get("enabled", false)) and active_fullscreen:
						active_fullscreen = false
						if is_current:
							events.append("[SAFE] Auto-Exit Fullscreen" if safe_meta else "[FX] Auto-Exit Fullscreen")
				"change_wallpaper":
					if not active_wallpaper.is_empty():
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

		# 3c-2. Spanning Shaders (restores underlying spanning shader after a shorter cutaway ends!)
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

		# 3d. Spanning Audio (restores underlying BGM after a shorter cutaway BGM ends)
		if not starting_kinds.has("play_music") and not starting_kinds.has("stop_music"):
			var top_audio := _latest_of_kinds(continuing, ["play_music", "stop_music"])
			if not top_audio.is_empty():
				if String(top_audio.get("kind", "")) == "stop_music":
					active_bgm = ""
				else:
					active_bgm = String(top_audio.get("params", {}).get("track", active_bgm))

		# 3e. Spanning Window Title (restores underlying title after shorter override ends)
		if not starting_kinds.has("window_title"):
			var top_title := _latest_of_kind(continuing, "window_title")
			if not top_title.is_empty():
				active_title = String(top_title.get("params", {}).get("title", active_title))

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
		"bgm": active_bgm,
		"window_title": active_title,
		"fullscreen": active_fullscreen,
		"wallpaper": active_wallpaper,
		"sub_windows": active_sub_windows,
		"shaders": active_shaders,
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
