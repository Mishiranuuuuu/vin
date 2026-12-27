class_name StudioIcons
extends RefCounted
## Clean Lucide-style vector SVG icon library for Vin Studio.
## Rasterizes 24x24 SVG paths at exact target pixel sizes via Godot's built-in SVG loader
## and caches them so every UI icon is crisp, consistent, and completely free of OS emojis.

static var _cache: Dictionary = {}

const ICON_PATHS := {
	# Transport & Navigation
	"play": '<polygon points="6 4 20 12 6 20 6 4" fill="COLOR" stroke="COLOR" stroke-linejoin="round"/>',
	"stop": '<rect x="5" y="5" width="14" height="14" rx="2" fill="COLOR" stroke="COLOR"/>',
	"skip_back": '<line x1="6" y1="5" x2="6" y2="19"/><polygon points="18 5 9 12 18 19 18 5" fill="COLOR" stroke="COLOR" stroke-linejoin="round"/>',
	"chevron_left": '<polyline points="15 18 9 12 15 6"/>',
	"chevron_right": '<polyline points="9 18 15 12 9 6"/>',
	"chevron_down": '<polyline points="6 9 12 15 18 9"/>',
	"plus": '<line x1="12" y1="5" x2="12" y2="19"/><line x1="5" y1="12" x2="19" y2="12"/>',
	"minus": '<line x1="5" y1="12" x2="19" y2="12"/>',
	"more": '<circle cx="5" cy="12" r="1.5" fill="COLOR"/><circle cx="12" cy="12" r="1.5" fill="COLOR"/><circle cx="19" cy="12" r="1.5" fill="COLOR"/>',
	"undo": '<polyline points="9 14 4 9 9 4"/><path d="M20 20v-7a4 4 0 0 0-4-4H4"/>',
	"redo": '<polyline points="15 14 20 9 15 4"/><path d="M4 20v-7a4 4 0 0 1 4-4h12"/>',
	"save": '<path d="M19 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h11l5 5v11a2 2 0 0 1-2 2z"/><polyline points="17 21 17 13 7 13 7 21"/><polyline points="7 3 7 8 15 8"/>',
	"folder": '<path d="M22 19a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h5l2 3h9a2 2 0 0 1 2 2z"/>',
	"help": '<circle cx="12" cy="12" r="9"/><path d="M9.5 9a2.5 2.5 0 0 1 5 .8c0 1.7-2.5 2.2-2.5 3.7"/><circle cx="12" cy="17.2" r="0.9" fill="COLOR" stroke="none"/>',
	"search": '<circle cx="11" cy="11" r="7"/><line x1="20" y1="20" x2="16.2" y2="16.2"/>',
	"shield": '<path d="M12 3l7 3v5c0 4.5-3 8.2-7 10-4-1.8-7-5.5-7-10V6l7-3z"/><polyline points="9 12 11 14 15 10"/>',
	"copy": '<rect x="9" y="9" width="11" height="11" rx="2"/><path d="M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1"/>',
	"trash": '<polyline points="3 6 5 6 21 6"/><path d="M19 6l-1 14a2 2 0 0 1-2 2H8a2 2 0 0 1-2-2L5 6"/><path d="M10 11v6"/><path d="M14 11v6"/><path d="M9 6V4a1 1 0 0 1 1-1h4a1 1 0 0 1 1 1v2"/>',
	"close": '<line x1="18" y1="6" x2="6" y2="18"/><line x1="6" y1="6" x2="18" y2="18"/>',

	# Story & Dialogue Cues
	"message": '<path d="M21 14a2 2 0 0 1-2 2H8l-5 4V5a2 2 0 0 1 2-2h14a2 2 0 0 1 2 2z"/>',
	"edit": '<path d="M12 20h9"/><path d="M16.5 3.5a2.1 2.1 0 0 1 3 3L7 19l-4 1 1-4L16.5 3.5z"/>',
	"branch": '<circle cx="6" cy="6" r="2.5"/><circle cx="18" cy="6" r="2.5"/><circle cx="6" cy="18" r="2.5"/><line x1="6" y1="8.5" x2="6" y2="15.5"/><path d="M18 8.5v1a4 4 0 0 1-4 4H6"/>',
	"jump": '<polyline points="15 10 20 15 15 20"/><path d="M4 4v7a4 4 0 0 0 4 4h12"/>',
	"clock": '<circle cx="12" cy="12" r="9"/><polyline points="12 7 12 12 15.5 14"/>',

	# Character Cues
	"user": '<circle cx="12" cy="8" r="4"/><path d="M4 20c0-3.8 3.6-6.5 8-6.5s8 2.7 8 6.5"/>',
	"move": '<polyline points="7 8 3 12 7 16"/><polyline points="17 8 21 12 17 16"/><line x1="3" y1="12" x2="21" y2="12"/>',
	"scale": '<polyline points="15 3 21 3 21 9"/><polyline points="9 21 3 21 3 15"/><line x1="21" y1="3" x2="14" y2="10"/><line x1="3" y1="21" x2="10" y2="14"/>',
	"user_hide": '<circle cx="10" cy="8" r="3.8"/><path d="M3 20c0-3.5 3.1-6 7-6 1.5 0 2.9.4 4 1.1"/><line x1="16" y1="12" x2="22" y2="12"/>',

	# Stage & Audio Cues
	"image": '<rect x="3" y="4" width="18" height="16" rx="2"/><circle cx="8.5" cy="9.5" r="1.5" fill="COLOR" stroke="none"/><polyline points="21 16 15.5 10.5 6 20"/>',
	"video": '<rect x="2" y="5" width="15" height="14" rx="2"/><polygon points="22 7 17 12 22 17 22 7"/>',
	"popup": '<rect x="3" y="4" width="18" height="16" rx="2"/><line x1="3" y1="9" x2="21" y2="9"/><line x1="12" y1="12" x2="12" y2="15"/><circle cx="12" cy="17.5" r="0.8" fill="COLOR" stroke="none"/>',
	"dialog_box": '<rect x="3" y="4" width="18" height="16" rx="2"/><rect x="6" y="13" width="12" height="4" rx="1"/>',
	"reset": '<polyline points="3 4 3 10 9 10"/><path d="M3.5 15a8.5 8.5 0 1 0 2.1-8.5L3 10"/>',
	"music": '<path d="M9 18V5l12-2v13"/><circle cx="6.5" cy="18" r="2.5"/><circle cx="18.5" cy="16" r="2.5"/>',
	"music_off": '<polygon points="11 5 6 9 2 9 2 15 6 15 11 19 11 5"/><line x1="22" y1="9" x2="16" y2="15"/><line x1="16" y1="9" x2="22" y2="15"/>',
	"sound": '<polygon points="11 5 6 9 2 9 2 15 6 15 11 19 11 5"/><path d="M15.5 8.5a5 5 0 0 1 0 7"/><path d="M18.8 5.8a9 9 0 0 1 0 12.4"/>',

	# Scripting Cues
	"code": '<polyline points="16 18 22 12 16 6"/><polyline points="8 6 2 12 8 18"/><line x1="14" y1="4" x2="10" y2="20"/>',
	"variable": '<path d="M7 4c-2 0-2 2-2 4v2c0 1.5-1.5 2-2 2 .5 0 2 .5 2 2v2c0 2 0 4 2 4"/><path d="M17 4c2 0 2 2 2 4v2c0 1.5 1.5 2 2 2-.5 0-2 .5-2 2v2c0 2 0 4-2 4"/><circle cx="12" cy="12" r="1.5" fill="COLOR" stroke="none"/>',

	# 4th Wall / Window / OS Cues
	"shake": '<polyline points="2 12 6 12 9 5 13 19 16 9 19 12 22 12"/>',
	"window_move": '<rect x="3" y="4" width="18" height="16" rx="2"/><polyline points="10 9 15 9 15 14"/><line x1="9" y1="15" x2="15" y2="9"/>',
	"center": '<circle cx="12" cy="12" r="7"/><circle cx="12" cy="12" r="2" fill="COLOR" stroke="none"/><line x1="12" y1="2" x2="12" y2="5"/><line x1="12" y1="19" x2="12" y2="22"/><line x1="2" y1="12" x2="5" y2="12"/><line x1="19" y1="12" x2="22" y2="12"/>',
	"type": '<polyline points="5 6 5 4 19 4 19 6"/><line x1="12" y1="4" x2="12" y2="20"/><line x1="9" y1="20" x2="15" y2="20"/>',
	"fullscreen": '<polyline points="8 3 3 3 3 8"/><polyline points="16 3 21 3 21 8"/><polyline points="21 16 21 21 16 21"/><polyline points="3 16 3 21 8 21"/>',
	"subwindow": '<rect x="3" y="4" width="13" height="11" rx="2"/><rect x="8" y="9" width="13" height="11" rx="2"/>',
	"alert": '<path d="M10.3 3.9L2.2 18a2 2 0 0 0 1.7 3h16.2a2 2 0 0 0 1.7-3L13.7 3.9a2 2 0 0 0-3.4 0z"/><line x1="12" y1="9" x2="12" y2="13.5"/><circle cx="12" cy="17" r="1" fill="COLOR" stroke="none"/>',
	"bell": '<path d="M18 8A6 6 0 0 0 6 8c0 7-3 9-3 9h18s-3-2-3-9"/><path d="M13.7 21a2 2 0 0 1-3.4 0"/>',
	"external_link": '<path d="M18 13v6a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2h6"/><polyline points="15 3 21 3 21 9"/><line x1="10" y1="14" x2="21" y2="3"/>',
	"monitor": '<rect x="2" y="3" width="20" height="14" rx="2"/><line x1="8" y1="21" x2="16" y2="21"/><line x1="12" y1="17" x2="12" y2="21"/>',
	"power": '<path d="M18.36 6.64a9 9 0 1 1-12.73 0"/><line x1="12" y1="2" x2="12" y2="12"/>',
	"sparkles": '<path d="M12 3l1.9 5.1L19 10l-5.1 1.9L12 17l-1.9-5.1L5 10l5.1-1.9L12 3z"/><path d="M19 3v4"/><path d="M17 5h4"/><path d="M5 17v4"/><path d="M3 19h4"/>',
}


static func get_icon(icon_name: String, size_px: int = 16, color: Color = Color.WHITE) -> ImageTexture:
	var hex := "#" + color.to_html(false)
	var key := "%s:%d:%s" % [icon_name, size_px, hex]
	if _cache.has(key):
		return _cache[key] as ImageTexture

	var body: String = ICON_PATHS.get(icon_name, ICON_PATHS["plus"])
	body = body.replace("COLOR", hex)
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="%s" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">%s</svg>' % [hex, body]

	var img := Image.new()
	var scale := maxf(0.5, float(size_px) / 24.0)
	var err := img.load_svg_from_string(svg, scale)
	if err != OK:
		push_warning("[StudioIcons] Failed to render SVG icon '%s' (err=%d)" % [icon_name, err])
		return null

	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex
