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
	_test_json_validation()
	_test_project_history()
	_test_meta_os_safeguards()
	_test_bundled_assets_and_demo()
	_test_scene_graph_analysis()
	_test_shader_system()
	await _test_wait_ms_immediate_cancel()
	await _test_stretched_dialogue_executes_once()
	await _test_delayed_clip_cancelled_on_scene_jump()
	await _test_non_blocking_timeline_clock()
	await _test_replay_save_and_load()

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
