extends SceneTree
## Automated headless regression test suite for Vin Studio & Runtime.
## Run via:
##   godot --headless --path d:\vin --script res://tests/run_tests.gd

var _passed := 0
var _failed := 0
var _started := false
var _runner_cls: GDScript


func _expect(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  [PASS] ", label)
	else:
		_failed += 1
		printerr("  [FAIL] ", label)


func _process(_delta: float) -> bool:
	if not _started:
		_started = true
		_run_all_async()
	return false


func _run_all_async() -> void:
	print("=== Vin Automated Test Suite ===")
	# Load TimelineRunner at runtime after SceneTree autoloads are initialized
	_runner_cls = load("res://core/timeline_runner.gd") as GDScript

	_test_max_executable_seq_cleanup()
	_test_evaluator_all_tracks()
	_test_overlapping_wallpaper_and_fullscreen_evaluator()
	_test_json_validation()
	_test_project_history()
	_test_meta_os_safeguards()
	_test_window_controller_os_effects_guard()
	_test_preview_runtime_pacing_parity()
	_test_bundled_assets_and_demo()
	_test_scene_graph_analysis()
	_test_shader_system()
	_test_editor_scene_carryover()
	_test_popup_image_and_video_evaluator()
	await _test_overlapping_wallpaper_and_fullscreen_runner()
	await _test_duplicate_clip_ids_runner()
	await _test_wait_ms_immediate_cancel()
	await _test_stretched_dialogue_executes_once()
	await _test_delayed_clip_cancelled_on_scene_jump()
	await _test_non_blocking_timeline_clock()
	await _test_replay_save_and_load()
	await _test_popup_and_media_runtime()
	await _test_crash_handler()

	print("=== Result: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _test_max_executable_seq_cleanup() -> void:
	print("\n[1] TimelineEvaluator.get_max_executable_seq (auto-cleanup boundaries)")
	var wp_only := [{"id": "w1", "beat": 0, "span": 5, "kind": "change_wallpaper", "params": {"image": "Windows10.png"}}]
	_expect(TimelineEvaluator.get_max_executable_seq(wp_only) == 5, "Stretched change_wallpaper (0, span 5) reaches cleanup seq 5")

	var fs_only := [{"id": "f1", "beat": 1, "span": 3, "kind": "window_fullscreen", "params": {"enabled": true}}]
	_expect(TimelineEvaluator.get_max_executable_seq(fs_only) == 4, "Stretched window_fullscreen (1, span 3) reaches cleanup seq 4")

	var sw_only := [{"id": "s1", "beat": 2, "span": 2, "kind": "create_sub_window", "params": {"id": "clone"}}]
	_expect(TimelineEvaluator.get_max_executable_seq(sw_only) == 4, "Stretched create_sub_window (2, span 2) reaches cleanup seq 4")


func _test_evaluator_all_tracks() -> void:
	print("\n[2] TimelineEvaluator spanning, cutaways, and priority order")
	var def_dlg := Vector2(30, 515)
	var seq := {
		"tracks": TimelineData.create_default_tracks(),
		"clips": [
			{"id": "bg0", "track": "bg", "beat": 0, "span": 5, "kind": "scene", "params": {"background": "council"}},
			{"id": "bg2", "track": "bg", "beat": 2, "span": 1, "kind": "scene", "params": {"background": "cutaway"}},
			{"id": "c1", "track": "char_sakura", "beat": 1, "span": 1, "kind": "show_char", "params": {"character": "Sakura", "image": "demo_girl_neutral", "x": 100.0, "y": 50.0, "scale": 0.8}},
			{"id": "s1", "track": "char_sakura", "beat": 1, "span": 3, "kind": "scale_char", "params": {"character": "Sakura", "scale": 1.2}},
			{"id": "c2", "track": "char_sakura", "beat": 2, "span": 1, "kind": "show_char", "params": {"character": "Sakura", "image": "demo_girl_happy", "x": 100.0, "y": 50.0, "scale": 0.8}},
			{"id": "wp1", "track": "meta", "beat": 1, "span": 2, "kind": "change_wallpaper", "params": {"image": "Windows10.png"}},
		],
	}
	var st2 := TimelineEvaluator.evaluate_state_at(seq, 2, def_dlg, true)
	var st3 := TimelineEvaluator.evaluate_state_at(seq, 3, def_dlg, true)
	_expect(st2["background"] == "cutaway" and st3["background"] == "council", "BG cutaway restores spanning BG at seq 3")
	_expect(is_equal_approx(float(st2["characters"]["Sakura"]["scale"]), 1.2), "Spanning scale_char holds 1.2 over show_char expression swap")
	_expect(st2["wallpaper"] == "Windows10.png" and st3["wallpaper"] == "", "Stretched wallpaper active seq 1..2 and auto-restores at seq 3")


func _test_json_validation() -> void:
	print("\n[3] TimelineData JSON schema validation & normalization")
	var bad_root := TimelineData.validate_and_normalize("not an object")
	_expect(not bool(bad_root["ok"]), "Rejects non-object JSON root")

	var empty_seqs := TimelineData.validate_and_normalize({"title": "X", "sequences": {}})
	_expect(not bool(empty_seqs["ok"]), "Rejects project with empty sequences")

	var repairable := TimelineData.validate_and_normalize({
		"start_sequence": "missing_scene",
		"sequences": {
			"chapter_1": {
				"clips": [
					{"kind": "say", "beat": -5, "span": 0, "params": {"speaker": "A", "text": "Hi"}},
					{"beat": 1}, # missing kind -> skipped with warning
				],
			},
		},
	})
	_expect(bool(repairable["ok"]), "Accepts and repairs recoverable project")
	var rp: Dictionary = repairable["project"]
	_expect(String(rp["start_sequence"]) == "chapter_1", "Repairs invalid start_sequence to first valid scene")
	var fixed_clips: Array = rp["sequences"]["chapter_1"]["clips"]
	_expect(fixed_clips.size() == 1 and int(fixed_clips[0]["beat"]) == 0 and int(fixed_clips[0]["span"]) == 1, "Clamps negative beat/zero span and strips malformed clips")

	# Newer/unknown schema versions must be rejected rather than silently accepted
	var future_ver := TimelineData.validate_and_normalize({
		"title": "Future",
		"version": TimelineData.CURRENT_SCHEMA_VERSION + 1,
		"start_sequence": "intro",
		"sequences": {"intro": TimelineData.create_empty_sequence()},
	})
	_expect(not bool(future_ver["ok"]), "Rejects project with unsupported newer schema version")

	# Duplicate clip IDs within a sequence must be detected, repaired, and warned
	var dup_res := TimelineData.validate_and_normalize({
		"title": "DupIDs",
		"version": 1,
		"start_sequence": "intro",
		"sequences": {
			"intro": {
				"tracks": TimelineData.create_default_tracks(),
				"clips": [
					{"id": "shared_id", "beat": 0, "span": 1, "kind": "say", "params": {"speaker": "A", "text": "One"}},
					{"id": "shared_id", "beat": 1, "span": 1, "kind": "say", "params": {"speaker": "A", "text": "Two"}},
				],
			},
		},
	})
	_expect(bool(dup_res["ok"]), "Repairs project with duplicate clip IDs")
	var dclips: Array = dup_res["project"]["sequences"]["intro"]["clips"]
	_expect(String(dclips[0]["id"]) == "shared_id" and String(dclips[1]["id"]) != "shared_id" and not String(dclips[1]["id"]).is_empty(), "Assigns unique ID to duplicate clip")
	var has_dup_warn := false
	for w in dup_res.get("warnings", []):
		if String(w).contains("Duplicate clip ID"):
			has_dup_warn = true
	_expect(has_dup_warn, "Emits clear warning when repairing duplicate clip ID")


func _test_project_history() -> void:
	print("\n[4] ProjectHistory Undo/Redo")
	var hist := ProjectHistory.new(10)
	var p1 := {"title": "V1"}
	var p2 := {"title": "V2"}
	hist.push_snapshot(p1, "intro", 0, "")
	_expect(hist.can_undo() and not hist.can_redo(), "Can undo after push")
	var u := hist.undo(p2, "intro", 1, "c1")
	_expect(String(u["project"]["title"]) == "V1" and hist.can_redo(), "Undo restores V1 and enables redo")
	var r := hist.redo(p1, "intro", 0, "")
	_expect(String(r["project"]["title"]) == "V2" and not hist.can_redo(), "Redo restores V2")


func _test_meta_os_safeguards() -> void:
	print("\n[5] MetaOS desktop safeguards & persistent backup")
	var settings = root.get_node("SettingsManager")
	var meta = root.get_node("MetaOS")
	var prev_allow: bool = settings.allow_os_effects

	settings.allow_os_effects = false
	_expect(not meta.change_wallpaper("res://assets/images/Windows10.png"), "change_wallpaper blocked when allow_os_effects = false")

	# Verify persistent wallpaper backup file write/load/clear lifecycle
	meta.call("_save_wallpaper_backup", "C:/Fake/OriginalWallpaper.jpg")
	_expect(meta.has_wallpaper_backup(), "Persistent wallpaper backup detected on disk")
	meta.set("_saved_wallpaper_path", "")
	meta.call("_load_wallpaper_backup")
	_expect(String(meta.get("_saved_wallpaper_path")) == "C:/Fake/OriginalWallpaper.jpg", "Backup reloads cleanly after simulated restart")
	meta.call("_clear_wallpaper_backup")
	_expect(not meta.has_wallpaper_backup(), "Backup cleared cleanly after restore")

	# Verify change_wallpaper aborts safely when original wallpaper cannot be retrieved
	settings.allow_os_effects = true
	var mock_src := """extends "res://core/meta_os.gd"
var applied := false
func is_windows() -> bool:
	return true
func get_wallpaper() -> String:
	return ""
func _load_wallpaper_backup() -> void:
	pass
func _apply_windows_wallpaper(_abs_path: String) -> bool:
	applied = true
	return true
"""
	var mock_scr := GDScript.new()
	mock_scr.source_code = mock_src
	mock_scr.reload()
	var mock_meta = mock_scr.new()
	var changed_without_backup: bool = mock_meta.change_wallpaper("res://assets/images/Windows10.png")
	_expect(not changed_without_backup and not bool(mock_meta.get("applied")), "change_wallpaper aborts when original wallpaper backup cannot be retrieved")
	mock_meta.free()

	settings.allow_os_effects = prev_allow


func _test_bundled_assets_and_demo() -> void:
	print("\n[5b] Bundled OGG music tracks & sakura_demo.vntl.json validation")
	var audio_mgr = root.get_node("AudioManager")
	for track in ["Enjoy", "Drifting Away", "Beautiful Day"]:
		var stream = audio_mgr.call("_load_audio", track)
		_expect(stream is AudioStreamOggVorbis, "AudioManager loads '%s' as AudioStreamOggVorbis" % track)
	var demo_res := TimelineData.load_from_file_validated("res://timelines/sakura_demo.vntl.json")
	_expect(bool(demo_res["ok"]), "Bundled sakura_demo.vntl.json validates cleanly")


func _test_scene_graph_analysis() -> void:
	print("\n[5c] SceneGraph reachability, endings, broken links, layout & rename")
	var proj := {
		"title": "FlowTest",
		"version": 1,
		"start_sequence": "intro",
		"graph_layout": {"intro": [10.0, 20.0], "branch_a": [300.0, 40.0]},
		"sequences": {
			"intro": {
				"tracks": TimelineData.create_default_tracks(),
				"clips": [
					{"id": "c1", "beat": 0, "span": 1, "kind": "say", "params": {"speaker": "A", "text": "Start"}},
					{"id": "c2", "beat": 1, "span": 1, "kind": "choice", "params": {"options": [
						{"label": "Go A", "target": "branch_a"},
						{"label": "Go Missing", "target": "ghost_scene"},
					]}},
				],
			},
			"branch_a": {
				"tracks": TimelineData.create_default_tracks(),
				"clips": [
					{"id": "a1", "beat": 0, "span": 1, "kind": "say", "params": {"speaker": "A", "text": "Loop"}},
					{"id": "a2", "beat": 1, "span": 1, "kind": "jump", "params": {"target": "ending_good"}},
				],
			},
			"ending_good": {
				"tracks": TimelineData.create_default_tracks(),
				"clips": [
					{"id": "e1", "beat": 0, "span": 1, "kind": "say", "params": {"speaker": "A", "text": "Fin"}},
				],
			},
			"orphan_scene": {
				"tracks": TimelineData.create_default_tracks(),
				"clips": [
					{"id": "o1", "beat": 0, "span": 1, "kind": "say", "params": {"speaker": "A", "text": "Secret"}},
				],
			},
		},
	}

	var g := SceneGraph.analyze(proj)
	_expect(int(g["total_scenes"]) == 4, "Counts all 4 scenes")
	_expect(int(g["reachable_count"]) == 3 and int(g["unreachable_count"]) == 1, "BFS detects 3 reachable and 1 unreachable scene")
	_expect(bool(g["nodes"]["intro"]["is_start"]) and int(g["nodes"]["intro"]["depth"]) == 0, "Start scene is depth 0")
	_expect(bool(g["nodes"]["ending_good"]["is_ending"]), "Terminal scene flagged as ending")
	_expect(not bool(g["nodes"]["orphan_scene"]["reachable"]), "Orphan scene flagged unreachable")
	_expect(int(g["broken_link_count"]) == 1 and (g["missing_targets"] as Array).has("ghost_scene"), "Detects missing target 'ghost_scene'")

	var layout := SceneGraph.compute_auto_layout(g)
	_expect(layout.has("intro") and layout.has("orphan_scene") and layout.has("missing:ghost_scene"), "Auto-layout places reachable, unreachable, and ghost nodes")
	_expect((layout["branch_a"] as Vector2).x > (layout["intro"] as Vector2).x, "Child column positioned to the right of parent")

	var updated := SceneGraph.rename_scene_references(proj, "branch_a", "route_alpha")
	_expect(updated == 1, "rename_scene_references updated choice target")
	_expect(String(proj["sequences"]["intro"]["clips"][1]["params"]["options"][0]["target"]) == "route_alpha", "Choice target rewritten to 'route_alpha'")
	_expect(proj["graph_layout"].has("route_alpha") and not proj["graph_layout"].has("branch_a"), "graph_layout key migrated on rename")

	# Also verify bundled sakura_demo graph has 0 broken links
	var demo := TimelineData.load_from_file("res://timelines/sakura_demo.vntl.json")
	var dg := SceneGraph.analyze(demo)
	_expect(int(dg["broken_link_count"]) == 0 and int(dg["total_scenes"]) >= 2, "sakura_demo.vntl.json SceneGraph has 0 broken links (%d scenes)" % int(dg["total_scenes"]))


func _test_shader_system() -> void:
	print("\n[5d] ShaderLibrary presets, custom .gdshader parser & TimelineEvaluator shader spans")
	# 1. All 9 built-in presets create valid materials in both screen and sprite modes
	var all_ok := true
	for pid in ShaderLibrary.PRESET_ORDER:
		var m_scr := ShaderLibrary.create_material(pid, true, 0.7)
		var m_spr := ShaderLibrary.create_material(pid, false, 0.7)
		if m_scr == null or m_spr == null:
			all_ok = false
			printerr("    Failed preset: ", pid)
	_expect(all_ok, "All %d built-in shader presets build screen & sprite ShaderMaterials" % ShaderLibrary.PRESET_ORDER.size())

	# 2. Custom shader discovery + uniform parsing on bundled pixelate.gdshader
	var customs := ShaderLibrary.list_custom_shaders()
	_expect(customs.has("pixelate"), "Discovers bundled custom shader 'pixelate.gdshader'")
	var schema := ShaderLibrary.get_shader_params_schema("pixelate")
	var found_px := false
	var found_gs := false
	for sp in schema:
		if String(sp["name"]) == "pixel_size" and String(sp["type"]) == "float" and is_equal_approx(float(sp["max"]), 24.0):
			found_px = true
		elif String(sp["name"]) == "grayscale" and String(sp["type"]) == "bool":
			found_gs = true
	_expect(found_px and found_gs, "Auto-parses custom .gdshader float hint_range & bool uniforms")
	var custom_mat := ShaderLibrary.create_material("pixelate", true, 0.5, {"pixel_size": 12.0, "grayscale": true})
	_expect(custom_mat != null and is_equal_approx(float(custom_mat.get_shader_parameter("pixel_size")), 12.0), "Applies custom uniform overrides to ShaderMaterial")

	# 3. TimelineEvaluator shader spanning, cutaway-restore & auto-clear
	var sh_clips := [
		{"id": "sh_base", "track": "fx", "beat": 0, "span": 4, "kind": "set_shader", "params": {"shader": "flashback", "target": "screen", "intensity": 0.8, "uniforms": {}}},
		{"id": "sh_cut", "track": "fx", "beat": 1, "span": 1, "kind": "set_shader", "params": {"shader": "glitch", "target": "screen", "intensity": 0.9, "uniforms": {}}},
		{"id": "sh_char", "track": "fx", "beat": 0, "span": 2, "kind": "set_shader", "params": {"shader": "hologram", "target": "character", "character": "Sakura", "intensity": 0.75, "uniforms": {}}},
	]
	_expect(TimelineEvaluator.get_max_executable_seq(sh_clips) == 4, "Stretched set_shader (0, span 4) reaches auto-clear boundary at seq 4")
	var seq := {"tracks": TimelineData.create_default_tracks(), "clips": sh_clips}
	var st1 := TimelineEvaluator.evaluate_state_at(seq, 1, Vector2(30, 515), true)
	var st2 := TimelineEvaluator.evaluate_state_at(seq, 2, Vector2(30, 515), true)
	var st4 := TimelineEvaluator.evaluate_state_at(seq, 4, Vector2(30, 515), true)
	_expect(String(st1["shaders"]["screen"]["shader"]) == "glitch", "Cutaway glitch overrides flashback at seq 1")
	_expect(String(st2["shaders"]["screen"]["shader"]) == "flashback", "Spanning flashback restores at seq 2 after cutaway")
	_expect(not st2["shaders"].has("character:Sakura"), "Character hologram (0, span 2) auto-clears at seq 2")
	_expect(not st4["shaders"].has("screen"), "Screen flashback (0, span 4) auto-clears at seq 4")

	# 4. VNEngine active_shaders tracking & reset
	var vn = root.get_node("VNEngine")
	vn.call("_reset_visual_state")
	vn.apply_shader(vn.get_run_id(), "crt_vhs", "screen", "", 0.6)
	_expect(vn.active_shaders.has("screen"), "VNEngine tracks active screen shader")
	vn.clear_shader(vn.get_run_id(), "all")
	_expect(vn.active_shaders.is_empty(), "VNEngine clear_shader('all') empties active_shaders")


func _test_wait_ms_immediate_cancel() -> void:
	print("\n[6] VNEngine.wait_ms immediate cancellation")
	var vn = root.get_node("VNEngine")
	var rid: int = vn.get_run_id()
	var t0 := Time.get_ticks_msec()

	# Cancel after 40ms while awaiting a 10,000ms wait!
	create_timer(0.04).timeout.connect(func(): vn.call("_cancel_active_run"), CONNECT_ONE_SHOT)
	var ok: bool = await vn.wait_ms(rid, 10000)
	var elapsed := Time.get_ticks_msec() - t0
	_expect(not ok and elapsed < 1000, "10,000ms wait_ms interrupted immediately on cancel (%dms)" % elapsed)


func _test_stretched_dialogue_executes_once() -> void:
	print("\n[7] TimelineRunner stretched dialogue executes ONCE (never repeats)")
	var vn = root.get_node("VNEngine")
	var say_count := {"n": 0}
	var on_dlg := func(_sp: String, txt: String):
		if txt.is_empty():
			return
		say_count["n"] += 1
		# Immediately advance dialogue on next frame
		process_frame.connect(func(): vn.advance_dialogue(), CONNECT_ONE_SHOT)
	vn.dialogue_shown.connect(on_dlg)

	var proj := {
		"title": "StretchTest",
		"version": 1,
		"start_sequence": "intro",
		"sequences": {
			"intro": {
				"tracks": TimelineData.create_default_tracks(),
				"clips": [
					{"id": "d1", "track": "dialogue", "beat": 0, "span": 3, "kind": "say", "params": {"speaker": "Sakura", "text": "Only once!"}},
				],
			},
		},
	}
	vn.call("_cancel_active_run")
	vn.call("_reset_visual_state")
	vn.is_main_menu = false
	vn.set("_current_step", 0)
	vn.set("_target_step", -1)
	var runner = _runner_cls.new(proj, "intro")
	runner._bind(vn, vn.get_run_id())
	# Force skipping off for step 0, then verify after beat 0 completes that beats 1 & 2 don't re-say!
	var run_done := {"flag": false}
	var start_fn := func():
		await runner.run()
		run_done["flag"] = true
	start_fn.call()

	# Wait up to 3.5s (beats 1 & 2 run on 1s clock; cancel after 2.6s or when finished)
	var guard := 0
	while not run_done["flag"] and guard < 200:
		await create_timer(0.02).timeout
		guard += 1

	vn.dialogue_shown.disconnect(on_dlg)
	_expect(run_done["flag"], "Stretched dialogue scene completed cleanly")
	_expect(say_count["n"] == 1, "Stretched say(span=3) executed exactly ONCE (got %d)" % say_count["n"])
	_expect(vn.backlog.size() == 1, "Backlog recorded exactly 1 entry (got %d)" % vn.backlog.size())


func _test_delayed_clip_cancelled_on_scene_jump() -> void:
	print("\n[8] TimelineRunner delayed clips invalidated on scene jump")
	var vn = root.get_node("VNEngine")
	var proj := {
		"title": "DelayScopeTest",
		"version": 1,
		"start_sequence": "scene_a",
		"sequences": {
			"scene_a": {
				"tracks": TimelineData.create_default_tracks(),
				"clips": [
					{"id": "a_bg", "track": "bg", "beat": 0, "span": 1, "enter_ms": 180, "kind": "scene", "params": {"background": "leaked_from_a"}},
					{"id": "a_jmp", "track": "dialogue", "beat": 0, "span": 1, "kind": "jump", "params": {"target": "scene_b"}},
				],
			},
			"scene_b": {
				"tracks": TimelineData.create_default_tracks(),
				"clips": [
					{"id": "b_bg", "track": "bg", "beat": 0, "span": 1, "kind": "scene", "params": {"background": "council"}},
					{"id": "b_w", "track": "dialogue", "beat": 0, "span": 1, "duration_ms": 300, "kind": "wait", "params": {"duration_ms": 300}},
				],
			},
		},
	}
	vn.call("_cancel_active_run")
	vn.call("_reset_visual_state")
	vn.is_main_menu = false
	vn.set("_current_step", 0)
	vn.set("_target_step", -1)
	var runner = _runner_cls.new(proj, "scene_a")
	runner._bind(vn, vn.get_run_id())
	await runner.run()
	_expect(vn.current_background == "council", "Delayed clip from scene_a did NOT leak into scene_b (bg='%s')" % vn.current_background)


func _test_non_blocking_timeline_clock() -> void:
	print("\n[9] TimelineRunner respects 1s clock between non-blocking beats")
	var vn = root.get_node("VNEngine")
	var proj := {
		"title": "ClockTest",
		"version": 1,
		"start_sequence": "intro",
		"sequences": {
			"intro": {
				"tracks": TimelineData.create_default_tracks(),
				"clips": [
					{"id": "n0", "track": "bg", "beat": 0, "span": 1, "kind": "scene", "params": {"background": "council"}},
					{"id": "n1", "track": "char_sakura", "beat": 1, "span": 1, "kind": "show_char", "params": {"character": "Sakura", "image": "demo_girl_smile", "x": 100.0, "y": 50.0, "scale": 0.8}},
				],
			},
		},
	}
	vn.call("_cancel_active_run")
	vn.call("_reset_visual_state")
	vn.is_main_menu = false
	vn.set("_current_step", 0)
	vn.set("_target_step", -1)
	var t0 := Time.get_ticks_msec()
	var runner = _runner_cls.new(proj, "intro")
	runner._bind(vn, vn.get_run_id())
	await runner.run()
	var elapsed := Time.get_ticks_msec() - t0
	_expect(elapsed >= 850, "Non-blocking beat 0 -> beat 1 respected ~1s timeline clock (%dms)" % elapsed)


func _test_replay_save_and_load() -> void:
	print("\n[10] Replay-based Save/Load determinism across choices")
	var vn = root.get_node("VNEngine")
	var save_mgr = root.get_node("SaveManager")
	var proj := {
		"title": "ReplayTest",
		"version": 1,
		"start_sequence": "intro",
		"sequences": {
			"intro": {
				"tracks": TimelineData.create_default_tracks(),
				"clips": [
					{"id": "r0", "track": "dialogue", "beat": 0, "span": 1, "kind": "say", "params": {"speaker": "Sakura", "text": "Line 1"}},
					{"id": "r1", "track": "dialogue", "beat": 1, "span": 1, "kind": "choice", "params": {"options": [
						{"label": "Branch A", "target": "branch_a"},
						{"label": "Branch B", "target": "branch_b"},
					]}},
				],
			},
			"branch_a": {
				"tracks": TimelineData.create_default_tracks(),
				"clips": [
					{"id": "ba0", "track": "dialogue", "beat": 0, "span": 1, "kind": "say", "params": {"speaker": "Sakura", "text": "Inside A"}},
				],
			},
			"branch_b": {
				"tracks": TimelineData.create_default_tracks(),
				"clips": [
					{"id": "bb0", "track": "dialogue", "beat": 0, "span": 1, "kind": "say", "params": {"speaker": "Sakura", "text": "Inside B1"}},
					{"id": "bb1", "track": "dialogue", "beat": 1, "span": 1, "kind": "say", "params": {"speaker": "Sakura", "text": "Inside B2"}},
				],
			},
		},
	}

	var last_seen := {"text": ""}
	var on_dlg := func(_sp: String, txt: String): last_seen["text"] = txt
	var on_ch := func(_opts: Array[String]):
		process_frame.connect(func(): vn.select_choice(1), CONNECT_ONE_SHOT)
	vn.dialogue_shown.connect(on_dlg)
	vn.choices_presented.connect(on_ch)

	vn.register_story(func(): return _runner_cls.new(proj, "intro"))
	vn.start_new_game()

	# Wait until Line 1 shows, advance -> Choice auto-picks Branch B -> wait until "Inside B1" shows
	for _i in range(40):
		await process_frame
		if last_seen["text"] == "Line 1":
			vn.advance_dialogue()
		elif last_seen["text"] == "Inside B1":
			break
	_expect(last_seen["text"] == "Inside B1", "Reached Branch B ('Inside B1') before saving")

	# Save to slot 9 and reload slot 9 — should skip Line 1 & Choice and land directly on "Inside B1"!
	var saved: bool = vn.save_to_slot(9)
	_expect(saved, "Saved state to slot 9")
	last_seen["text"] = ""
	var loaded: bool = vn.load_from_slot(9)
	_expect(loaded, "Loaded slot 9")
	for _i in range(40):
		await process_frame
		if last_seen["text"] == "Inside B1":
			break
	_expect(last_seen["text"] == "Inside B1", "Replay load landed deterministically on Branch B ('Inside B1')")

	vn.dialogue_shown.disconnect(on_dlg)
	vn.choices_presented.disconnect(on_ch)
	vn.stop_active_session()
	save_mgr.delete_slot(9)


func _test_editor_scene_carryover() -> void:
	print("\n[11] Editor Preview Cross-Scene State Carryover (BG, Characters, BGM, Shaders, Images)")
	var def_dlg := Vector2(30, 515)
	var demo := TimelineData.load_from_file("res://timelines/sakura_demo.vntl.json")
	var entry := TimelineEvaluator.compute_scene_entry_state(demo, "character_demo", def_dlg, true)
	_expect(String(entry.get("background", "")) == "council", "Bundled demo carries BG 'council' from intro into character_demo")
	_expect(String(entry.get("bgm", "")) == "Beautiful Day", "Bundled demo carries BGM 'Beautiful Day' from intro into character_demo")
	_expect((entry.get("characters", {}) as Dictionary).has("Sakura"), "Bundled demo carries Sakura sprite from intro into character_demo")

	var eval_ch0 := TimelineEvaluator.evaluate_state_at(demo["sequences"]["character_demo"], 0, def_dlg, true, entry)
	_expect(String(eval_ch0.get("background", "")) == "council", "character_demo beat 0 renders carried BG 'council'")
	_expect(String(eval_ch0.get("bgm", "")) == "Beautiful Day", "character_demo beat 0 keeps carried BGM 'Beautiful Day'")

	# Multi-hop synthetic project: scene_a -> scene_b -> scene_c
	var proj := {
		"title": "CarryTest",
		"version": 1,
		"start_sequence": "scene_a",
		"sequences": {
			"scene_a": {
				"tracks": TimelineData.create_default_tracks(),
				"clips": [
					{"id": "a0", "track": "bg", "beat": 0, "span": 1, "kind": "scene", "params": {"background": "council"}},
					{"id": "a1", "track": "audio", "beat": 0, "span": 1, "kind": "play_music", "params": {"track": "Enjoy", "loop": true}},
					{"id": "a2", "track": "char_sakura", "beat": 0, "span": 1, "kind": "show_char", "params": {"character": "Sakura", "image": "demo_girl_happy", "x": 120.0, "y": 50.0, "scale": 0.85}},
					{"id": "a3", "track": "bg", "beat": 0, "span": 1, "kind": "show_image", "params": {"id": "cg_1", "image": "Windows10", "fit": "center"}},
					{"id": "a4", "track": "dialogue", "beat": 1, "span": 1, "kind": "jump", "params": {"target": "scene_b"}},
				],
			},
			"scene_b": {
				"tracks": TimelineData.create_default_tracks(),
				"clips": [
					{"id": "b0", "track": "dialogue", "beat": 0, "span": 1, "kind": "choice", "params": {"options": [{"label": "Next", "target": "scene_c"}]}},
				],
			},
			"scene_c": {
				"tracks": TimelineData.create_default_tracks(),
				"clips": [
					{"id": "c0", "track": "dialogue", "beat": 0, "span": 1, "kind": "say", "params": {"speaker": "Sakura", "text": "Still here!"}},
				],
			},
		},
	}
	var entry_c := TimelineEvaluator.compute_scene_entry_state(proj, "scene_c", def_dlg, true)
	var eval_c := TimelineEvaluator.evaluate_state_at(proj["sequences"]["scene_c"], 0, def_dlg, true, entry_c)
	_expect(String(eval_c["background"]) == "council", "Multi-hop carryover preserves BG into scene_c")
	_expect(String(eval_c["bgm"]) == "Enjoy", "Multi-hop carryover preserves BGM into scene_c")
	_expect((eval_c["characters"] as Dictionary).has("Sakura") and String(eval_c["characters"]["Sakura"]["image"]) == "demo_girl_happy", "Multi-hop carryover preserves character sprite into scene_c")
	_expect((eval_c["images"] as Dictionary).has("cg_1"), "Multi-hop carryover preserves overlay image into scene_c")


func _test_popup_image_and_video_evaluator() -> void:
	print("\n[12] Popup, Show/Hide Image, and Play/Stop Video Evaluator Rules")
	var def_dlg := Vector2(30, 515)
	var seq := {
		"tracks": TimelineData.create_default_tracks(),
		"clips": [
			{"id": "im0", "track": "bg", "beat": 0, "span": 3, "kind": "show_image", "params": {"id": "cg_1", "image": "Windows10", "fit": "center"}},
			{"id": "pop1", "track": "dialogue", "beat": 1, "span": 1, "kind": "popup", "params": {"title": "Alert", "message": "Hello!", "button_text": "Got it", "style": "warning", "blocking": true}},
			{"id": "vid1", "track": "bg", "beat": 1, "span": 2, "kind": "play_video", "params": {"video": "intro_cutscene", "loop": true, "wait_until_finished": false}},
		],
	}
	_expect(TimelineEvaluator.get_max_executable_seq(seq["clips"]) == 3, "Stretched show_image (0, span 3) reaches auto-cleanup seq 3")

	var st1 := TimelineEvaluator.evaluate_state_at(seq, 1, def_dlg, true)
	_expect((st1["images"] as Dictionary).has("cg_1"), "Overlay image active at beat 1")
	_expect(String((st1["popup"] as Dictionary).get("title", "")) == "Alert", "Popup active at beat 1")
	_expect(String((st1["video"] as Dictionary).get("video", "")) == "intro_cutscene", "Looping video active at beat 1")

	var st3 := TimelineEvaluator.evaluate_state_at(seq, 3, def_dlg, true)
	_expect(not (st3["images"] as Dictionary).has("cg_1"), "Stretched show_image auto-hides at beat 3")
	_expect((st3["video"] as Dictionary).is_empty(), "Stretched play_video auto-stops at beat 3")
	_expect((st3["popup"] as Dictionary).is_empty(), "Popup clears on subsequent beats")


func _test_popup_and_media_runtime() -> void:
	print("\n[13] Runtime Popup, Overlay Image & Video Flow + Save Persistence")
	var vn = root.get_node("VNEngine")
	var save_mgr = root.get_node("SaveManager")
	var proj := {
		"title": "MediaPopupTest",
		"version": 1,
		"start_sequence": "intro",
		"sequences": {
			"intro": {
				"tracks": TimelineData.create_default_tracks(),
				"clips": [
					{"id": "m0", "track": "bg", "beat": 0, "span": 1, "kind": "show_image", "params": {"id": "cg_1", "image": "Windows10", "fit": "fullscreen"}},
					{"id": "m1", "track": "dialogue", "beat": 0, "span": 1, "kind": "popup", "params": {"title": "Item Found", "message": "Key", "button_text": "OK", "style": "success", "blocking": true}},
					{"id": "m2", "track": "dialogue", "beat": 1, "span": 1, "kind": "say", "params": {"speaker": "Sakura", "text": "After popup!"}},
				],
			},
		},
	}

	var seen := {"popup_title": "", "after_text": ""}
	var on_pop := func(d: Dictionary):
		seen["popup_title"] = String(d.get("title", ""))
		process_frame.connect(func(): vn.dismiss_popup(), CONNECT_ONE_SHOT)
	var on_dlg := func(_sp: String, txt: String):
		seen["after_text"] = txt
	vn.popup_shown.connect(on_pop)
	vn.dialogue_shown.connect(on_dlg)

	vn.register_story(func(): return _runner_cls.new(proj, "intro"))
	vn.start_new_game()

	for _i in range(40):
		await process_frame
		if seen["after_text"] == "After popup!":
			break

	_expect(seen["popup_title"] == "Item Found", "Blocking in-game popup displayed and resumed on dismiss")
	_expect(seen["after_text"] == "After popup!", "Dialogue after popup ran cleanly")
	_expect((vn.visible_images as Dictionary).has("cg_1"), "Overlay image 'cg_1' tracked in VNEngine.visible_images")

	# Save and reload: overlay image should persist and replay should skip the already-seen popup!
	seen["popup_title"] = ""
	seen["after_text"] = ""
	_expect(vn.save_to_slot(8), "Saved state with active overlay image to slot 8")
	_expect(vn.load_from_slot(8), "Loaded slot 8")
	for _i in range(40):
		await process_frame
		if seen["after_text"] == "After popup!":
			break
	_expect(seen["popup_title"] == "", "Replay load skipped already-dismissed blocking popup")
	_expect((vn.visible_images as Dictionary).has("cg_1"), "Overlay image 'cg_1' restored from save slot")
	_expect(seen["after_text"] == "After popup!", "Replay load landed directly on dialogue after popup")

	vn.popup_shown.disconnect(on_pop)
	vn.dialogue_shown.disconnect(on_dlg)
	vn.stop_active_session()
	save_mgr.delete_slot(8)


func _test_crash_handler() -> void:
	print("\n[14] CrashHandler, Traceback Logs & In-Game Report Screen")
	var ch = root.get_node("CrashHandler")
	var prev_suppress: bool = bool(ch.suppress_in_game_screen)
	ch.clear_entries()
	ch.suppress_in_game_screen = false

	var screen_hits := {"count": 0, "last_summary": ""}
	var on_scr := func(e: Dictionary):
		screen_hits["count"] = int(screen_hits["count"]) + 1
		screen_hits["last_summary"] = String(e.get("summary", ""))
	ch.crash_screen_requested.connect(on_scr)

	var entry: Dictionary = ch.report_error("Missing dialogue hook", "stories/missing.gd:1", {"scene": "intro", "beat": 3})
	_expect(ch.get_error_count() == 1, "CrashHandler recorded 1 error")
	_expect(int(screen_hits["count"]) == 1 and screen_hits["last_summary"] == "Missing dialogue hook", "In-game crash screen signal emitted for error")

	var formatted: String = ch.format_full_report(entry, "Happened after choice")
	_expect(formatted.contains("I'm sorry, but an uncaught error occurred."), "Report uses Ren'Py-style header")
	_expect(formatted.contains("Missing dialogue hook") and formatted.contains("intro @ beat 3"), "Report includes error summary and scene/beat context")
	_expect(formatted.contains("Happened after choice"), "Report includes optional player note")
	_expect(FileAccess.file_exists("user://logs/latest_error.txt"), "CrashHandler wrote user://logs/latest_error.txt")

	# Ignoring identical signature suppresses repeat crash screen popups
	ch.ignore_signature(String(entry["sig_key"]))
	ch.report_error("Missing dialogue hook", "stories/missing.gd:1")
	_expect(int(screen_hits["count"]) == 1, "Ignored error signature does not re-trigger in-game crash screen")

	# Warnings log without triggering crash screen
	ch.report_warning("Minor asset warning", "assets/test.png")
	_expect(ch.get_warning_count() == 1 and int(screen_hits["count"]) == 1, "Warnings log without opening crash screen")

	# Optional reporting without configured URL falls back gracefully to local log + message
	var prev_url: String = String(ch.report_url)
	ch.report_url = ""
	var rep_res: Dictionary = ch.send_optional_report(entry, "Note", "")
	_expect(not bool(rep_res["ok"]) and String(rep_res["mode"]) == "clipboard", "Unconfigured report_url falls back gracefully without crashing")
	ch.report_url = prev_url

	# Instantiate CrashScreen cleanly (loaded dynamically after autoload init)
	var scr_cls := load("res://ui/crash_screen.gd") as GDScript
	var scr_ui = scr_cls.new()
	root.add_child(scr_ui)
	scr_ui.show_error(entry)
	_expect(scr_ui.visible, "CrashScreen instantiates and displays error cleanly")
	scr_ui.queue_free()

	# Verify broken call_script hook routes through CrashHandler automatically
	var vn = root.get_node("VNEngine")
	var broken_proj := {
		"title": "HookErrTest",
		"version": 1,
		"start_sequence": "intro",
		"sequences": {
			"intro": {
				"tracks": TimelineData.create_default_tracks(),
				"clips": [
					{"id": "h0", "track": "script", "beat": 0, "span": 1, "kind": "call_script", "params": {"script_path": "res://stories/does_not_exist.gd", "method": "boom", "arg": ""}},
				],
			},
		},
	}
	var before_errs: int = ch.get_error_count()
	vn.call("_cancel_active_run")
	vn.call("_reset_visual_state")
	vn.is_main_menu = false
	var runner = _runner_cls.new(broken_proj, "intro")
	runner._bind(vn, vn.get_run_id())
	await runner.run()
	_expect(ch.get_error_count() > before_errs, "Broken call_script hook reported automatically to CrashHandler")

	ch.crash_screen_requested.disconnect(on_scr)
	ch.suppress_in_game_screen = prev_suppress
	ch.clear_entries()


func _test_overlapping_wallpaper_and_fullscreen_evaluator() -> void:
	print("\n[2b] Overlapping wallpaper & fullscreen interval cleanup (TimelineEvaluator)")
	var def_dlg := Vector2(30, 515)

	# Overlapping extension: A (0..5) and B (2..7) -> A's cleanup at 5 must NOT clear B!
	var ext_seq := {
		"tracks": TimelineData.create_default_tracks(),
		"clips": [
			{"id": "wp_a", "track": "meta", "beat": 0, "span": 5, "kind": "change_wallpaper", "params": {"image": "wall_a.png"}},
			{"id": "wp_b", "track": "meta", "beat": 2, "span": 5, "kind": "change_wallpaper", "params": {"image": "wall_b.png"}},
			{"id": "fs_a", "track": "meta", "beat": 0, "span": 5, "kind": "window_fullscreen", "params": {"enabled": true}},
			{"id": "fs_b", "track": "meta", "beat": 2, "span": 5, "kind": "window_fullscreen", "params": {"enabled": true}},
		],
	}
	var st1 := TimelineEvaluator.evaluate_state_at(ext_seq, 1, def_dlg, true)
	var st2 := TimelineEvaluator.evaluate_state_at(ext_seq, 2, def_dlg, true)
	var st5 := TimelineEvaluator.evaluate_state_at(ext_seq, 5, def_dlg, true)
	var st7 := TimelineEvaluator.evaluate_state_at(ext_seq, 7, def_dlg, true)
	_expect(st1["wallpaper"] == "wall_a.png" and st2["wallpaper"] == "wall_b.png", "Wallpaper transitions A -> B on overlap start")
	_expect(st5["wallpaper"] == "wall_b.png", "Wallpaper B stays active at beat 5 after Wallpaper A expires")
	_expect(st7["wallpaper"] == "", "Wallpaper restores at beat 7 after Wallpaper B expires")
	_expect(bool(st5["fullscreen"]) and not bool(st7["fullscreen"]), "Fullscreen stays ON at beat 5 and exits at beat 7")

	# Cutaway override inside longer span: A (0..6) and shorter B (2..4) -> restores A at beat 4, clears at beat 6!
	var cut_seq := {
		"tracks": TimelineData.create_default_tracks(),
		"clips": [
			{"id": "wp_outer", "track": "meta", "beat": 0, "span": 6, "kind": "change_wallpaper", "params": {"image": "wall_outer.png"}},
			{"id": "wp_inner", "track": "meta", "beat": 2, "span": 2, "kind": "change_wallpaper", "params": {"image": "wall_inner.png"}},
			{"id": "fs_outer", "track": "meta", "beat": 0, "span": 6, "kind": "window_fullscreen", "params": {"enabled": true}},
			{"id": "fs_inner", "track": "meta", "beat": 2, "span": 2, "kind": "window_fullscreen", "params": {"enabled": false}},
		],
	}
	var c3 := TimelineEvaluator.evaluate_state_at(cut_seq, 3, def_dlg, true)
	var c4 := TimelineEvaluator.evaluate_state_at(cut_seq, 4, def_dlg, true)
	var c6 := TimelineEvaluator.evaluate_state_at(cut_seq, 6, def_dlg, true)
	_expect(c3["wallpaper"] == "wall_inner.png" and c4["wallpaper"] == "wall_outer.png" and c6["wallpaper"] == "", "Shorter overlapping wallpaper restores outer wallpaper at beat 4 and clears at beat 6")
	_expect(not bool(c3["fullscreen"]) and bool(c4["fullscreen"]) and not bool(c6["fullscreen"]), "Shorter fullscreen=false cutaway restores outer fullscreen at beat 4 and exits at beat 6")


func _test_overlapping_wallpaper_and_fullscreen_runner() -> void:
	print("\n[2c] Overlapping wallpaper & fullscreen cleanup (TimelineRunner live execution)")
	var vn = root.get_node("VNEngine")
	var spy_src := """extends "res://core/timeline_runner.gd"
var log_events: Array[String] = []
func sleep(_duration_ms: int) -> bool:
	return not is_aborted()
func change_wallpaper(image_path: String) -> bool:
	log_events.append("wp:" + image_path)
	return true
func restore_wallpaper() -> bool:
	log_events.append("wp:restore")
	return true
func window_fullscreen(enabled: bool) -> void:
	log_events.append("fs:" + ("on" if enabled else "off"))
"""
	var spy_scr := GDScript.new()
	spy_scr.source_code = spy_src
	spy_scr.reload()

	# 1. Overlapping extension: A (0, span 5) + B (2, span 5)
	var ext_proj := {
		"title": "OverlapExt",
		"version": 1,
		"start_sequence": "intro",
		"sequences": {
			"intro": {
				"tracks": TimelineData.create_default_tracks(),
				"clips": [
					{"id": "wp_a", "track": "meta", "beat": 0, "span": 5, "kind": "change_wallpaper", "params": {"image": "A"}},
					{"id": "wp_b", "track": "meta", "beat": 2, "span": 5, "kind": "change_wallpaper", "params": {"image": "B"}},
					{"id": "fs_a", "track": "meta", "beat": 0, "span": 5, "kind": "window_fullscreen", "params": {"enabled": true}},
					{"id": "fs_b", "track": "meta", "beat": 2, "span": 5, "kind": "window_fullscreen", "params": {"enabled": true}},
				],
			},
		},
	}
	vn.call("_cancel_active_run")
	vn.call("_reset_visual_state")
	vn.is_main_menu = false
	var spy1 = spy_scr.new(ext_proj, "intro")
	spy1._bind(vn, vn.get_run_id())
	await spy1.run()
	var ev1: Array = spy1.get("log_events")
	var wp_restores_1 := ev1.count("wp:restore")
	var fs_offs_1 := ev1.count("fs:off")
	_expect(wp_restores_1 == 1 and ev1.find("wp:B") < ev1.find("wp:restore"), "Runner restores overlapping wallpaper once after clip B ends (events=%s)" % [ev1])
	_expect(fs_offs_1 == 1, "Runner exits overlapping fullscreen once after clip B ends (events=%s)" % [ev1])

	# 2. Cutaway inside longer span: A (0, span 6) + B (2, span 2)
	var cut_proj := {
		"title": "OverlapCut",
		"version": 1,
		"start_sequence": "intro",
		"sequences": {
			"intro": {
				"tracks": TimelineData.create_default_tracks(),
				"clips": [
					{"id": "wp_a", "track": "meta", "beat": 0, "span": 6, "kind": "change_wallpaper", "params": {"image": "A"}},
					{"id": "wp_b", "track": "meta", "beat": 2, "span": 2, "kind": "change_wallpaper", "params": {"image": "B"}},
				],
			},
		},
	}
	vn.call("_cancel_active_run")
	var spy2 = spy_scr.new(cut_proj, "intro")
	spy2._bind(vn, vn.get_run_id())
	await spy2.run()
	var ev2: Array = spy2.get("log_events")
	_expect(ev2 == ["wp:A", "wp:B", "wp:A", "wp:restore"], "Runner restores outer wallpaper A at beat 4 and restores original at beat 6 (events=%s)" % [ev2])


func _test_window_controller_os_effects_guard() -> void:
	print("\n[5e] WindowController OS-effects kill switch enforcement")
	var settings = root.get_node("SettingsManager")
	var wc = root.get_node("WindowController")
	var prev_allow: bool = settings.allow_os_effects
	var prev_title: String = wc.get_title()

	settings.allow_os_effects = false
	_expect(not wc.set_title("Blocked Title"), "WindowController.set_title blocked when allow_os_effects = false")
	_expect(wc.get_title() == prev_title, "Window title unchanged when blocked")
	_expect(not wc.set_fullscreen(true), "WindowController.set_fullscreen blocked when allow_os_effects = false")
	_expect(not wc.set_window_position(50, 50), "WindowController.set_window_position blocked when allow_os_effects = false")
	_expect(not wc.set_window_size(800, 600), "WindowController.set_window_size blocked when allow_os_effects = false")
	_expect(not wc.center_window(0), "WindowController.center_window blocked when allow_os_effects = false")
	_expect(not wc.slide_window(50, 50, 100), "WindowController.slide_window blocked when allow_os_effects = false")
	_expect(not wc.resize_window(800, 600, 100), "WindowController.resize_window blocked when allow_os_effects = false")
	_expect(not wc.shake_window(10, 100), "WindowController.shake_window blocked when allow_os_effects = false")
	_expect(not wc.create_sub_window("blocked_sub", "Blocked", 320, 200), "WindowController.create_sub_window blocked when allow_os_effects = false")
	_expect(wc.set_title("Forced Engine Title", true), "WindowController.set_title(force=true) still allowed for engine/UI")

	wc.set_title(prev_title, true)
	settings.allow_os_effects = prev_allow


func _test_preview_runtime_pacing_parity() -> void:
	print("\n[5f] StagePreview and TimelineRunner canonical beat pacing parity")
	var clips := [
		{"id": "bg0", "track": "bg", "beat": 0, "span": 1, "kind": "scene", "params": {"background": "council"}},
		{"id": "mv1", "track": "char_sakura", "beat": 1, "span": 1, "enter_ms": 200, "duration_ms": 1400, "exit_ms": 0, "kind": "move_char", "params": {"character": "Sakura", "x": 300.0, "y": 50.0, "duration_ms": 1400}},
		{"id": "w2", "track": "dialogue", "beat": 2, "span": 1, "duration_ms": 300, "kind": "wait", "params": {"duration_ms": 300}},
		{"id": "s3", "track": "dialogue", "beat": 3, "span": 3, "kind": "say", "params": {"speaker": "Sakura", "text": "Stretched line"}},
	]
	var p0 := TimelineEvaluator.compute_beat_pacing(clips, 0)
	var p1 := TimelineEvaluator.compute_beat_pacing(clips, 1)
	var p2 := TimelineEvaluator.compute_beat_pacing(clips, 2)
	var p4 := TimelineEvaluator.compute_beat_pacing(clips, 4)
	_expect(String(p0["mode"]) == "clock" and int(p0["duration_ms"]) == 1000, "Non-blocking beat defaults to canonical 1000ms clock")
	_expect(String(p1["mode"]) == "clock" and int(p1["duration_ms"]) == 1600, "Long animation extends canonical beat clock to 1600ms")
	_expect(String(p2["mode"]) == "wait" and int(p2["duration_ms"]) == 300, "Wait clip resolves to exact 300ms duration")
	_expect(String(p4["mode"]) == "clock" and int(p4["duration_ms"]) == 1000, "Continuing stretched dialogue beat advances on 1000ms clock")

	# Verify StagePreview.play_live_beat matches the exact canonical timings!
	var sp_cls := load("res://studio/stage_preview.gd") as GDScript
	var sp = sp_cls.new()
	root.add_child(sp)
	var seq := {"tracks": TimelineData.create_default_tracks(), "clips": clips}
	sp.play_live_beat(seq, 0, true, true)
	_expect(is_equal_approx(float(sp.get("_preview_total_est_sec")), 1.0) and not bool(sp.get("_preview_use_auto_delay")), "StagePreview holds non-blocking beat for 1.0s (matches runtime)")
	sp.play_live_beat(seq, 2, true, false)
	_expect(is_equal_approx(float(sp.get("_preview_total_est_sec")), 0.3), "StagePreview holds wait(300ms) beat for 0.3s (matches runtime)")
	sp.play_live_beat(seq, 3, true, false)
	_expect(bool(sp.get("_preview_use_auto_delay")), "StagePreview enables auto_delay on starting dialogue beat")
	sp.play_live_beat(seq, 4, true, false)
	_expect(not bool(sp.get("_preview_use_auto_delay")) and is_equal_approx(float(sp.get("_preview_total_est_sec")), 1.0), "StagePreview advances continuing stretched dialogue beat on 1.0s clock (no double auto_delay)")
	sp.stop_live_preview()
	sp.queue_free()


func _test_duplicate_clip_ids_runner() -> void:
	print("\n[7b] TimelineRunner does not skip distinct clips sharing a duplicate ID")
	var vn = root.get_node("VNEngine")
	var seen_lines: Array[String] = []
	var on_dlg := func(_sp: String, txt: String):
		if txt.is_empty():
			return
		seen_lines.append(txt)
		process_frame.connect(func(): vn.advance_dialogue(), CONNECT_ONE_SHOT)
	vn.dialogue_shown.connect(on_dlg)

	var raw_dup_proj := {
		"title": "RawDupTest",
		"version": 1,
		"start_sequence": "intro",
		"sequences": {
			"intro": {
				"tracks": TimelineData.create_default_tracks(),
				"clips": [
					{"id": "same_id", "track": "dialogue", "beat": 0, "span": 1, "kind": "say", "params": {"speaker": "Sakura", "text": "First"}},
					{"id": "same_id", "track": "dialogue", "beat": 1, "span": 1, "kind": "say", "params": {"speaker": "Sakura", "text": "Second"}},
				],
			},
		},
	}
	vn.call("_cancel_active_run")
	vn.call("_reset_visual_state")
	vn.is_main_menu = false
	vn.set("_current_step", 0)
	vn.set("_target_step", -1)
	var runner = _runner_cls.new(raw_dup_proj, "intro")
	runner._bind(vn, vn.get_run_id())
	await runner.run()
	vn.dialogue_shown.disconnect(on_dlg)
	_expect(seen_lines == ["First", "Second"], "Both dialogue clips execute even with duplicate clip IDs (got %s)" % [seen_lines])
