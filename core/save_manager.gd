extends Node
## Manages 9 save slots with JSON state + PNG thumbnails, plus the one-time
## secret shutdown save used by `force_close_window()`.

const SAVE_DIR := "user://saves"
const MAX_SLOTS := 9
const SHUTDOWN_SAVE_PATH := "user://saves/shutdown_resume.json"


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SAVE_DIR))


func get_slot_path(slot: int) -> String:
	return "%s/slot_%d.json" % [SAVE_DIR, slot]


func get_thumb_path(slot: int) -> String:
	return "%s/slot_%d.png" % [SAVE_DIR, slot]


func save_slot(slot: int, data: Dictionary, thumbnail: Image = null) -> bool:
	if slot < 1 or slot > MAX_SLOTS:
		return false
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SAVE_DIR))
	var f := FileAccess.open(get_slot_path(slot), FileAccess.WRITE)
	if f == null:
		push_error("[SaveManager] Failed to open slot %d for writing." % slot)
		return false
	f.store_string(JSON.stringify(data, "\t"))
	f.close()

	if thumbnail != null:
		var resized := thumbnail.duplicate() as Image
		resized.resize(256, 144, Image.INTERPOLATE_BILINEAR)
		resized.save_png(get_thumb_path(slot))
	return true


func load_slot(slot: int) -> Dictionary:
	var path := get_slot_path(slot)
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	return parsed if parsed is Dictionary else {}


func load_thumbnail(slot: int) -> ImageTexture:
	var path := get_thumb_path(slot)
	if not FileAccess.file_exists(path):
		return null
	var img := Image.load_from_file(path)
	if img == null or img.is_empty():
		return null
	return ImageTexture.create_from_image(img)


func delete_slot(slot: int) -> void:
	for path in [get_slot_path(slot), get_thumb_path(slot)]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func has_slot(slot: int) -> bool:
	return FileAccess.file_exists(get_slot_path(slot))


func save_shutdown(data: Dictionary) -> bool:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SAVE_DIR))
	var f := FileAccess.open(SHUTDOWN_SAVE_PATH, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
	return true


func has_shutdown_save() -> bool:
	return FileAccess.file_exists(SHUTDOWN_SAVE_PATH)


func load_shutdown() -> Dictionary:
	if not FileAccess.file_exists(SHUTDOWN_SAVE_PATH):
		return {}
	var f := FileAccess.open(SHUTDOWN_SAVE_PATH, FileAccess.READ)
	if f == null:
		return {}
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	return parsed if parsed is Dictionary else {}


func delete_shutdown_save() -> void:
	if FileAccess.file_exists(SHUTDOWN_SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SHUTDOWN_SAVE_PATH))
