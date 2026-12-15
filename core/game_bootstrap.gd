extends Node
## First autoload: when running inside an exported standalone VinPlayer executable,
## automatically mounts `game.pck` (or `<exe_name>.pck`) placed next to the .exe
## and reads `res://game_manifest.json` so the player boots straight into the packed game!

const MANIFEST_PATH := "res://game_manifest.json"

var is_packaged_game: bool = false
var loaded_pck_path: String = ""
var manifest: Dictionary = {}


func _enter_tree() -> void:
	# Only mount external game.pck in standalone player builds (not when editing in Vin Studio / Godot Editor).
	if not OS.has_feature("vin_player") and OS.has_feature("editor"):
		return

	var exe_path := OS.get_executable_path()
	var exe_dir := exe_path.get_base_dir()
	var exe_base := exe_path.get_file().get_basename()

	var candidates := [
		exe_dir.path_join("game.pck"),
		exe_dir.path_join(exe_base + ".pck"),
	]
	for pck in candidates:
		if FileAccess.file_exists(pck):
			var ok := ProjectSettings.load_resource_pack(pck, true)
			if ok:
				loaded_pck_path = pck
				is_packaged_game = true
				break

	if FileAccess.file_exists(MANIFEST_PATH):
		var f := FileAccess.open(MANIFEST_PATH, FileAccess.READ)
		if f != null:
			var parsed = JSON.parse_string(f.get_as_text())
			f.close()
			if parsed is Dictionary:
				manifest = parsed
				is_packaged_game = true


func get_game_title(fallback: String = "Vin Game") -> String:
	var t := String(manifest.get("title", "")).strip_edges()
	return t if not t.is_empty() else fallback


func get_timeline_path() -> String:
	return String(manifest.get("timeline", "res://timelines/story.vntl.json"))
