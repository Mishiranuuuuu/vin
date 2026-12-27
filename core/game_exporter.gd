class_name GameExporter
extends RefCounted
## Packages a Vin Studio timeline project into a standalone playable game
## by copying the pre-built VinPlayer.exe runtime and packing all story data,
## assets, and custom GDScript hooks into `game.pck` via Godot's PCKPacker.

const RUNTIME_REL_PATH := "runtime/VinPlayer.exe"
const EXPORT_PRESET_NAME := "VinPlayer"

const ASSET_SUBDIRS := [
	"res://assets/backgrounds",
	"res://assets/characters",
	"res://assets/audio",
	"res://assets/images",
	"res://assets/videos",
	"res://assets/shaders",
]
const ALLOWED_ASSET_EXTS := [
	"png", "jpg", "jpeg", "webp",
	"wav", "ogg", "mp3",
	"ogv",
	"ttf", "otf", "woff2",
	"gdshader",
	"txt", "json", "tres",
]


static func find_player_runtime_path() -> String:
	var candidates: Array[String] = [
		OS.get_executable_path().get_base_dir().path_join(RUNTIME_REL_PATH),
		ProjectSettings.globalize_path("res://" + RUNTIME_REL_PATH),
	]
	for p in candidates:
		if FileAccess.file_exists(p):
			return p
	return ""


static func has_player_runtime() -> bool:
	return not find_player_runtime_path().is_empty()


static func sanitize_exe_name(raw_name: String) -> String:
	var clean := ""
	for i in range(raw_name.length()):
		var ch := raw_name[i]
		if (ch >= "a" and ch <= "z") or (ch >= "A" and ch <= "Z") or (ch >= "0" and ch <= "9") or ch in ["_", "-", " "]:
			clean += ch
	clean = clean.strip_edges().replace(" ", "_")
	return clean if not clean.is_empty() else "VinGame"


## Exports the given timeline project dictionary into `output_dir`:
##   <output_dir>/<exe_name>.exe
##   <output_dir>/game.pck
static func export_game(project: Dictionary, options: Dictionary) -> Dictionary:
	var runtime_path := find_player_runtime_path()
	if runtime_path.is_empty():
		return {
			"ok": false,
			"error": "Pre-built runtime/VinPlayer.exe not found. Click 'Build Player Runtime' first.",
		}

	var game_title := String(options.get("title", project.get("title", "Vin Game"))).strip_edges()
	if game_title.is_empty():
		game_title = "Vin Game"
	var subtitle := String(options.get("subtitle", "")).strip_edges()
	var report_url := String(options.get("report_url", "")).strip_edges()
	var exe_base := sanitize_exe_name(String(options.get("exe_name", game_title)))
	var out_dir := String(options.get("output_dir", ProjectSettings.globalize_path("res://builds").path_join(exe_base))).strip_edges()
	var include_assets := bool(options.get("include_assets", true))
	var include_scripts := bool(options.get("include_scripts", true))

	var mk_err := DirAccess.make_dir_recursive_absolute(out_dir)
	if mk_err != OK:
		return {"ok": false, "error": "Could not create output folder: %s (err %d)" % [out_dir, mk_err]}

	# 1. Copy pre-built VinPlayer.exe -> <out_dir>/<exe_base>.exe
	var exe_dest := out_dir.path_join(exe_base + ".exe")
	var copy_err := DirAccess.copy_absolute(runtime_path, exe_dest)
	if copy_err != OK:
		return {"ok": false, "error": "Failed to copy VinPlayer.exe to %s (err %d)" % [exe_dest, copy_err]}

	# 2. Write temporary manifest & timeline JSON into user://_vin_export_tmp/
	var tmp_dir_user := "user://_vin_export_tmp"
	var tmp_dir_abs := ProjectSettings.globalize_path(tmp_dir_user)
	DirAccess.make_dir_recursive_absolute(tmp_dir_abs)

	var manifest := {
		"title": game_title,
		"subtitle": subtitle,
		"report_url": report_url,
		"timeline": "res://timelines/story.vntl.json",
		"exported_at": Time.get_datetime_string_from_system(false, true),
		"format_version": 1,
	}
	var manifest_abs := tmp_dir_abs.path_join("game_manifest.json")
	var f_man := FileAccess.open(manifest_abs, FileAccess.WRITE)
	if f_man == null:
		return {"ok": false, "error": "Failed to write temporary manifest."}
	f_man.store_string(JSON.stringify(manifest, "\t"))
	f_man.close()

	var story_copy := project.duplicate(true)
	story_copy["title"] = game_title
	var story_abs := tmp_dir_abs.path_join("story.vntl.json")
	var f_story := FileAccess.open(story_abs, FileAccess.WRITE)
	if f_story == null:
		return {"ok": false, "error": "Failed to write temporary timeline JSON."}
	f_story.store_string(JSON.stringify(story_copy, "\t"))
	f_story.close()

	# 3. Pack game.pck via Godot's native PCKPacker
	var pck_dest := out_dir.path_join("game.pck")
	var packer := PCKPacker.new()
	var start_err := packer.pck_start(pck_dest)
	if start_err != OK:
		return {"ok": false, "error": "PCKPacker.pck_start failed (err %d)" % start_err}

	var file_count := 0
	var failed_files: Array[String] = []

	var add_man_err := packer.add_file("res://game_manifest.json", manifest_abs)
	if add_man_err != OK:
		DirAccess.remove_absolute(manifest_abs)
		DirAccess.remove_absolute(story_abs)
		return {"ok": false, "error": "Failed to pack game_manifest.json (err %d)" % add_man_err}
	file_count += 1

	var add_story_err := packer.add_file("res://timelines/story.vntl.json", story_abs)
	if add_story_err != OK:
		DirAccess.remove_absolute(manifest_abs)
		DirAccess.remove_absolute(story_abs)
		return {"ok": false, "error": "Failed to pack story.vntl.json (err %d)" % add_story_err}
	file_count += 1

	if include_assets:
		for res_dir in ASSET_SUBDIRS:
			file_count += _pack_directory_recursive(packer, res_dir, ALLOWED_ASSET_EXTS, failed_files)

	if include_scripts:
		file_count += _pack_directory_recursive(packer, "res://stories", ["gd"], failed_files)

	if not failed_files.is_empty():
		DirAccess.remove_absolute(manifest_abs)
		DirAccess.remove_absolute(story_abs)
		return {
			"ok": false,
			"error": "Failed to pack %d file(s) into game.pck: %s" % [failed_files.size(), ", ".join(failed_files.slice(0, 5))],
			"failed_files": failed_files,
		}

	var flush_err := packer.flush(false)
	DirAccess.remove_absolute(manifest_abs)
	DirAccess.remove_absolute(story_abs)
	if flush_err != OK:
		return {"ok": false, "error": "PCKPacker.flush failed (err %d)" % flush_err}

	var pck_size := 0
	var f_check := FileAccess.open(pck_dest, FileAccess.READ)
	if f_check != null:
		pck_size = f_check.get_length()
		f_check.close()

	return {
		"ok": true,
		"exe_path": exe_dest,
		"pck_path": pck_dest,
		"output_dir": out_dir,
		"file_count": file_count,
		"pck_bytes": pck_size,
	}


static func _pack_directory_recursive(packer: PCKPacker, res_dir: String, allowed_exts: Array, failed_files: Array[String]) -> int:
	var count := 0
	var da := DirAccess.open(res_dir)
	if da == null:
		return 0
	da.list_dir_begin()
	var name := da.get_next()
	while not name.is_empty():
		if name.begins_with("."):
			name = da.get_next()
			continue
		var full_res := res_dir.path_join(name)
		if da.current_is_dir():
			count += _pack_directory_recursive(packer, full_res, allowed_exts, failed_files)
		else:
			var ext := name.get_extension().to_lower()
			if ext in allowed_exts and not name.ends_with(".import") and not name.ends_with(".uid"):
				var abs_src := ProjectSettings.globalize_path(full_res)
				if FileAccess.file_exists(abs_src):
					var err := packer.add_file(full_res, abs_src)
					if err == OK:
						count += 1
					else:
						failed_files.append("%s (err %d)" % [full_res, err])
				else:
					failed_files.append("%s (missing on disk)" % full_res)
		name = da.get_next()
	da.list_dir_end()
	return count


## Rebuilds `runtime/VinPlayer.exe` using the current Godot Editor binary + `export_presets.cfg`.
static func build_player_runtime() -> Dictionary:
	if not OS.has_feature("editor"):
		return {"ok": false, "error": "Rebuilding VinPlayer.exe requires running from the Godot Editor."}
	var project_root := ProjectSettings.globalize_path("res://").rstrip("/\\")
	var runtime_dir := project_root.path_join("runtime")
	DirAccess.make_dir_recursive_absolute(runtime_dir)
	var out_exe := runtime_dir.path_join("VinPlayer.exe")
	var godot_exe := OS.get_executable_path()

	var output: Array = []
	var code := OS.execute(
		godot_exe,
		["--headless", "--path", project_root, "--export-release", EXPORT_PRESET_NAME, out_exe],
		output,
		true
	)
	if code == 0 and FileAccess.file_exists(out_exe):
		return {"ok": true, "runtime_path": out_exe}
	return {
		"ok": false,
		"error": "Godot export exited with code %d.\n%s" % [code, "\n".join(output)],
	}
