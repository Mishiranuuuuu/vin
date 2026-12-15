class_name StudioBinItem
extends Button
## Draggable & 1-click add card inside the Vin Studio Asset & Cue Bin.
## Supports three visual modes:
##   - "row": color-accented card with SVG icon + title + helpful subtitle + "+" indicator
##   - "tile": compact quick-action tile with SVG icon for 2-column grids
##   - "thumb": visual TextureRect thumbnail card for backgrounds & character sprites

signal quick_add_requested(payload: Dictionary)

var payload: Dictionary = {}
var display_title: String = ""
var search_text: String = ""
var _accent: Color = Color(0.35, 0.55, 0.95)
var _plus_icon: TextureRect = null


func _init(
	label_text: String = "",
	item_payload: Dictionary = {},
	accent: Color = Color(0.35, 0.55, 0.95),
	subtitle: String = "",
	mode: String = "row",
	preview_tex: Texture2D = null,
	icon_name: String = ""
) -> void:
	display_title = label_text
	payload = item_payload
	_accent = accent
	search_text = (label_text + " " + subtitle + " " + String(item_payload.get("kind", ""))).to_lower()
	text = ""
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	tooltip_text = "%s%s\nClick to add at current time, or drag onto any timeline track." % [
		label_text,
		(" - " + subtitle) if not subtitle.is_empty() else "",
	]

	_apply_card_styles(accent, mode)

	match mode:
		"tile":
			_build_tile_content(label_text, icon_name, accent)
		"thumb":
			_build_thumb_content(label_text, preview_tex, accent)
		_:
			_build_row_content(label_text, subtitle, icon_name, accent)

	mouse_entered.connect(func():
		if is_instance_valid(_plus_icon):
			_plus_icon.modulate.a = 1.0
	)
	mouse_exited.connect(func():
		if is_instance_valid(_plus_icon):
			_plus_icon.modulate.a = 0.42
	)
	pressed.connect(func(): quick_add_requested.emit(payload))


func _apply_card_styles(accent: Color, mode: String) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = StudioTheme.COL_DARK_1
	normal.border_width_left = 3 if mode == "row" else 1
	normal.border_width_top = 2 if mode == "tile" else 1
	normal.border_width_right = 1
	normal.border_width_bottom = 1
	normal.border_color = Color(accent.r, accent.g, accent.b, 0.65) if (mode == "row" or mode == "tile") else StudioTheme.COL_BORDER
	normal.set_corner_radius_all(3)

	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = StudioTheme.COL_SURFACE_HOVER
	hover.border_color = accent

	var pressed_sb := normal.duplicate() as StyleBoxFlat
	pressed_sb.bg_color = StudioTheme.COL_DARK_2
	pressed_sb.border_color = StudioTheme.COL_ACCENT

	var focus_sb := StudioTheme.make_box(Color(0, 0, 0, 0), 3, StudioTheme.COL_ACCENT, 1, Vector4.ZERO)
	focus_sb.draw_center = false

	add_theme_stylebox_override("normal", normal)
	add_theme_stylebox_override("hover", hover)
	add_theme_stylebox_override("pressed", pressed_sb)
	add_theme_stylebox_override("focus", focus_sb)


func _make_icon_rect(icon_name: String, size_px: int, tint: Color) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = StudioIcons.get_icon(icon_name, size_px, tint)
	tr.custom_minimum_size = Vector2(size_px, size_px)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	tr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


func _build_row_content(label_text: String, subtitle: String, icon_name: String, accent: Color) -> void:
	custom_minimum_size = Vector2(0, 44 if not subtitle.is_empty() else 34)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 9)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_top", 4)
	margin.add_theme_constant_override("margin_bottom", 4)
	add_child(margin)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	margin.add_child(row)

	if not icon_name.is_empty():
		var icon_pill := PanelContainer.new()
		icon_pill.custom_minimum_size = Vector2(24, 24)
		icon_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon_pill.add_theme_stylebox_override("panel", StudioTheme.make_box(Color(accent.r, accent.g, accent.b, 0.12), 3, Color(0, 0, 0, 0), 0, Vector4(4, 4, 4, 4)))
		icon_pill.add_child(_make_icon_rect(icon_name, 14, accent))
		row.add_child(icon_pill)

	var text_col := VBoxContainer.new()
	text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_col.alignment = BoxContainer.ALIGNMENT_CENTER
	text_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_col.add_theme_constant_override("separation", 1)
	row.add_child(text_col)

	var title_lbl := Label.new()
	title_lbl.text = label_text
	title_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_lbl.add_theme_font_size_override("font_size", 12)
	title_lbl.add_theme_color_override("font_color", StudioTheme.COL_TEXT)
	text_col.add_child(title_lbl)

	if not subtitle.is_empty():
		var sub_lbl := Label.new()
		sub_lbl.text = subtitle
		sub_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sub_lbl.add_theme_font_size_override("font_size", 10)
		sub_lbl.add_theme_color_override("font_color", StudioTheme.COL_TEXT_MUTED)
		text_col.add_child(sub_lbl)

	_plus_icon = _make_icon_rect("plus", 13, accent)
	_plus_icon.modulate.a = 0.42
	row.add_child(_plus_icon)


func _build_tile_content(label_text: String, icon_name: String, accent: Color) -> void:
	custom_minimum_size = Vector2(0, 56)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_bottom", 6)
	add_child(margin)

	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_theme_constant_override("separation", 5)
	margin.add_child(vb)

	var icon_key := icon_name if not icon_name.is_empty() else "plus"
	vb.add_child(_make_icon_rect(icon_key, 18, accent))

	var title_lbl := Label.new()
	title_lbl.text = label_text
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_lbl.add_theme_font_size_override("font_size", 11)
	title_lbl.add_theme_color_override("font_color", StudioTheme.COL_TEXT)
	vb.add_child(title_lbl)


func _build_thumb_content(label_text: String, preview_tex: Texture2D, accent: Color) -> void:
	custom_minimum_size = Vector2(0, 92)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 5)
	margin.add_theme_constant_override("margin_right", 5)
	margin.add_theme_constant_override("margin_top", 5)
	margin.add_theme_constant_override("margin_bottom", 5)
	add_child(margin)

	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_theme_constant_override("separation", 4)
	margin.add_child(vb)

	var img_bg := PanelContainer.new()
	img_bg.size_flags_vertical = Control.SIZE_EXPAND_FILL
	img_bg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	img_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	img_bg.add_theme_stylebox_override("panel", StudioTheme.make_box(StudioTheme.COL_DARK_3, 3, StudioTheme.COL_BORDER, 1, Vector4(2, 2, 2, 2)))
	vb.add_child(img_bg)

	var tr := TextureRect.new()
	tr.texture = preview_tex
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	tr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tr.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	img_bg.add_child(tr)

	var title_lbl := Label.new()
	title_lbl.text = label_text
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_lbl.add_theme_font_size_override("font_size", 11)
	title_lbl.add_theme_color_override("font_color", StudioTheme.COL_TEXT)
	vb.add_child(title_lbl)

	var bar := ColorRect.new()
	bar.custom_minimum_size = Vector2(0, 2)
	bar.color = Color(accent.r, accent.g, accent.b, 0.7)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(bar)


func _get_drag_data(_at_position: Vector2) -> Variant:
	var preview := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = StudioTheme.COL_DARK_1
	sb.border_width_left = 3
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.border_color = _accent
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 8
	sb.content_margin_right = 10
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	preview.add_theme_stylebox_override("panel", sb)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	preview.add_child(row)

	row.add_child(_make_icon_rect("plus", 13, _accent))

	var lbl := Label.new()
	lbl.text = display_title
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", Color.WHITE)
	row.add_child(lbl)

	set_drag_preview(preview)
	return payload
