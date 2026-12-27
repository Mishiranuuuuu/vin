class_name AssetLoader
extends RefCounted
## Resolves short asset names (e.g. "council", "demo_girl_happy") to Texture2D resources.
## Supports BOTH Godot-imported resources AND raw PNG/JPG/WEBP images packed via PCKPacker!

const IMAGE_EXTS := [".png", ".jpg", ".jpeg", ".webp"]
const VIDEO_EXTS := [".ogv", ".webm", ".mp4"]

static var _raw_cache: Dictionary = {} # path -> ImageTexture


static func clear_cache() -> void:
	_raw_cache.clear()


static func load_background(image_name: String) -> Texture2D:
	return _load_texture(image_name, ["res://assets/backgrounds", "res://assets/images"])


static func load_character(image_name: String) -> Texture2D:
	return _load_texture(image_name, ["res://assets/characters", "res://assets/images"])


static func load_image(image_name: String) -> Texture2D:
	return _load_texture(image_name, ["res://assets/images", "res://assets/backgrounds", "res://assets/characters"])


static func resolve_video_path(video_name: String) -> String:
	if video_name.is_empty():
		return ""
	if video_name.begins_with("res://") or video_name.begins_with("user://"):
		return video_name if (ResourceLoader.exists(video_name) or FileAccess.file_exists(video_name)) else ""
	for dir_path: String in ["res://assets/videos", "res://assets"]:
		var exact := "%s/%s" % [dir_path, video_name]
		if ResourceLoader.exists(exact) or FileAccess.file_exists(exact):
			return exact
		for ext: String in VIDEO_EXTS:
			var candidate := "%s/%s%s" % [dir_path, video_name, ext]
			if ResourceLoader.exists(candidate) or FileAccess.file_exists(candidate):
				return candidate
	return ""


static func load_video(video_name: String) -> VideoStream:
	var path := resolve_video_path(video_name)
	if path.is_empty():
		push_warning("[AssetLoader] Video not found: %s" % video_name)
		return null
	if ResourceLoader.exists(path):
		var res := load(path) as VideoStream
		if res != null:
			return res
	# Native Ogg Theora fallback (works for raw .ogv packed via PCKPacker without Editor import)
	if FileAccess.file_exists(path) and path.to_lower().ends_with(".ogv"):
		var stream := VideoStreamTheora.new()
		stream.file = path
		return stream
	push_warning("[AssetLoader] Unsupported video format (Godot natively supports .ogv Ogg Theora): %s" % path)
	return null


static func _load_texture(short_name: String, dirs: Array[String]) -> Texture2D:
	if short_name.is_empty():
		return null
	if short_name.begins_with("res://") or short_name.begins_with("user://"):
		var direct := _try_load_path(short_name)
		if direct != null:
			return direct

	for dir_path in dirs:
		var exact := "%s/%s" % [dir_path, short_name]
		var tex := _try_load_path(exact)
		if tex != null:
			return tex
		for ext in IMAGE_EXTS:
			var candidate := "%s/%s%s" % [dir_path, short_name, ext]
			tex = _try_load_path(candidate)
			if tex != null:
				return tex

	push_warning("[AssetLoader] Texture not found: %s" % short_name)
	return null


static func _try_load_path(path: String) -> Texture2D:
	if _raw_cache.has(path):
		return _raw_cache[path] as Texture2D

	# 1. Fast path: Godot-imported Texture2D resource
	if ResourceLoader.exists(path):
		var res := load(path) as Texture2D
		if res != null:
			return res

	# 2. PCK / Runtime raw image fallback (works for raw PNG/JPG/WEBP packed by PCKPacker without Editor import!)
	if FileAccess.file_exists(path):
		var bytes := FileAccess.get_file_as_bytes(path)
		if bytes.is_empty():
			return null
		var img := Image.new()
		var lower := path.to_lower()
		var err := ERR_FILE_UNRECOGNIZED
		if lower.ends_with(".png"):
			err = img.load_png_from_buffer(bytes)
		elif lower.ends_with(".jpg") or lower.ends_with(".jpeg"):
			err = img.load_jpg_from_buffer(bytes)
		elif lower.ends_with(".webp"):
			err = img.load_webp_from_buffer(bytes)
		else:
			err = img.load_png_from_buffer(bytes)
			if err != OK:
				err = img.load_jpg_from_buffer(bytes)
		if err == OK and not img.is_empty():
			img.generate_mipmaps()
			var tex := ImageTexture.create_from_image(img)
			_raw_cache[path] = tex
			return tex

	return null
