class_name StudioTheme
extends RefCounted
## Authentic Godot 4.x Default Dark Editor Theme & StyleBox helpers for Vin Studio.
## Mirrors Godot's editor_theme_manager.cpp palette (#363d4a base, #2b313c dark1,
## #232730 dark2, #1c1f26 dark3, #70bafa accent, crisp 3px corners, top-accented tabs).

const COL_BASE := Color(0.212, 0.239, 0.290, 1.0)         # #363d4a (Godot base dock & toolbar)
const COL_DARK_1 := Color(0.169, 0.192, 0.235, 1.0)       # #2b313c (headers, recessed strips)
const COL_DARK_2 := Color(0.137, 0.153, 0.188, 1.0)       # #232730 (inputs, tree/list wells)
const COL_DARK_3 := Color(0.110, 0.122, 0.149, 1.0)       # #1c1f26 (deepest seams & canvas)

# Semantic aliases kept compatible across all studio widgets
const COL_BG_DEEP := COL_DARK_3
const COL_PANEL := COL_BASE
const COL_SURFACE := Color(0.184, 0.208, 0.255, 1.0)      # #2f3541 (buttons & cards)
const COL_SURFACE_HOVER := Color(0.255, 0.286, 0.349, 1.0)# #414959
const COL_SURFACE_ACTIVE := Color(0.286, 0.325, 0.396, 1.0)
const COL_INPUT := Color(0.125, 0.141, 0.176, 1.0)        # #20242d (Godot LineEdit/SpinBox)
const COL_BORDER := Color(0.09, 0.10, 0.125, 0.85)        # crisp dark Godot border
const COL_BORDER_SUBTLE := Color(1.0, 1.0, 1.0, 0.08)
const COL_BORDER_STRONG := Color(1.0, 1.0, 1.0, 0.18)

const COL_ACCENT := Color(0.439, 0.729, 0.980, 1.0)       # #70bafa (Godot Editor sky blue)
const COL_ACCENT_DARK := Color(0.278, 0.549, 0.749, 1.0)  # #478cbf (Godot logo blue)
const COL_ACCENT_SOFT := Color(0.439, 0.729, 0.980, 0.18)
const COL_SUCCESS := Color(0.220, 0.545, 0.388, 1.0)      # subtle Godot green
const COL_SUCCESS_HOVER := Color(0.265, 0.630, 0.450, 1.0)
const COL_DANGER := Color(0.86, 0.33, 0.35, 1.0)
const COL_WARNING := Color(1.0, 0.867, 0.396, 1.0)        # #ffdd65 (Godot warning yellow)
const COL_PLAYHEAD := Color(0.439, 0.729, 0.980, 1.0)     # #70bafa (Godot AnimationPlayer cursor)

const COL_TEXT := Color(0.878, 0.894, 0.925, 1.0)         # #e0e4ec
const COL_TEXT_MUTED := Color(0.663, 0.694, 0.749, 1.0)   # #a9b1bf
const COL_TEXT_DIM := Color(0.490, 0.525, 0.588, 1.0)     # #7d8696


static func build_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 13

	# --- Label ---
	t.set_color("font_color", "Label", COL_TEXT)
	t.set_font_size("font_size", "Label", 13)

	# --- Standard Godot Button (crisp 3px corners, recessed dark surface) ---
	var btn_normal := make_box(COL_SURFACE, 3, COL_BORDER, 1, Vector4(9, 4, 9, 4))
	var btn_hover := make_box(COL_SURFACE_HOVER, 3, Color(1, 1, 1, 0.16), 1, Vector4(9, 4, 9, 4))
	var btn_pressed := make_box(COL_DARK_2, 3, COL_ACCENT, 1, Vector4(9, 4, 9, 4))
	var btn_focus := make_box(Color(0, 0, 0, 0), 3, COL_ACCENT, 1, Vector4(9, 4, 9, 4))
	btn_focus.draw_center = false
	var btn_disabled := make_box(Color(0.165, 0.184, 0.224, 0.7), 3, Color(0.10, 0.11, 0.14, 0.5), 1, Vector4(9, 4, 9, 4))

	for cls in ["Button", "MenuButton", "OptionButton"]:
		t.set_stylebox("normal", cls, btn_normal)
		t.set_stylebox("hover", cls, btn_hover)
		t.set_stylebox("pressed", cls, btn_pressed)
		t.set_stylebox("hover_pressed", cls, btn_pressed)
		t.set_stylebox("focus", cls, btn_focus)
		t.set_stylebox("disabled", cls, btn_disabled)
		t.set_color("font_color", cls, COL_TEXT)
		t.set_color("font_hover_color", cls, Color.WHITE)
		t.set_color("font_pressed_color", cls, COL_ACCENT)
		t.set_color("font_focus_color", cls, Color.WHITE)
		t.set_color("font_disabled_color", cls, Color(0.62, 0.66, 0.73, 0.45))
		t.set_color("icon_disabled_color", cls, Color(0.62, 0.66, 0.73, 0.38))
		t.set_font_size("font_size", cls, 12)
		t.set_constant("h_separation", cls, 6)

	# --- Flat Toolbar Button (Godot's signature top bar & dock toolbar buttons) ---
	t.set_type_variation("FlatToolbarButton", "Button")
	var flat_n := make_box(Color(0, 0, 0, 0), 3, Color(0, 0, 0, 0), 0, Vector4(7, 4, 7, 4))
	var flat_h := make_box(Color(1, 1, 1, 0.09), 3, Color(0, 0, 0, 0), 0, Vector4(7, 4, 7, 4))
	var flat_p := make_box(Color(0.439, 0.729, 0.980, 0.18), 3, COL_ACCENT, 1, Vector4(7, 4, 7, 4))
	t.set_stylebox("normal", "FlatToolbarButton", flat_n)
	t.set_stylebox("hover", "FlatToolbarButton", flat_h)
	t.set_stylebox("pressed", "FlatToolbarButton", flat_p)
	t.set_stylebox("disabled", "FlatToolbarButton", flat_n)

	# --- Flat MenuButton (File, Scene...) ---
	t.set_type_variation("FlatMenuButton", "MenuButton")
	t.set_stylebox("normal", "FlatMenuButton", flat_n)
	t.set_stylebox("hover", "FlatMenuButton", flat_h)
	t.set_stylebox("pressed", "FlatMenuButton", flat_p)

	# --- Primary Run Button (Godot Editor Play accent button) ---
	t.set_type_variation("PrimaryButton", "Button")
	t.set_stylebox("normal", "PrimaryButton", make_box(Color(0.18, 0.34, 0.48, 1.0), 3, COL_ACCENT, 1, Vector4(10, 4, 10, 4)))
	t.set_stylebox("hover", "PrimaryButton", make_box(Color(0.23, 0.43, 0.60, 1.0), 3, Color(0.60, 0.83, 1.0, 1.0), 1, Vector4(10, 4, 10, 4)))
	t.set_stylebox("pressed", "PrimaryButton", make_box(Color(0.15, 0.29, 0.41, 1.0), 3, COL_ACCENT, 1, Vector4(10, 4, 10, 4)))
	t.set_font_size("font_size", "PrimaryButton", 12)

	# --- Accent Button variation (Godot blue active button) ---
	t.set_type_variation("AccentButton", "Button")
	t.set_stylebox("normal", "AccentButton", make_box(Color(0.21, 0.35, 0.49, 1.0), 3, Color(0.44, 0.73, 0.98, 0.55), 1, Vector4(9, 4, 9, 4)))
	t.set_stylebox("hover", "AccentButton", make_box(Color(0.26, 0.43, 0.60, 1.0), 3, COL_ACCENT, 1, Vector4(9, 4, 9, 4)))
	t.set_stylebox("pressed", "AccentButton", make_box(Color(0.18, 0.30, 0.42, 1.0), 3, COL_ACCENT, 1, Vector4(9, 4, 9, 4)))

	# --- Ghost Button variation ---
	t.set_type_variation("GhostButton", "Button")
	t.set_stylebox("normal", "GhostButton", flat_n)
	t.set_stylebox("hover", "GhostButton", flat_h)
	t.set_stylebox("pressed", "GhostButton", flat_p)

	# --- Danger Button variation ---
	t.set_type_variation("DangerButton", "Button")
	t.set_stylebox("normal", "DangerButton", make_box(Color(0.32, 0.16, 0.18, 0.95), 3, Color(0.88, 0.36, 0.38, 0.50), 1, Vector4(9, 4, 9, 4)))
	t.set_stylebox("hover", "DangerButton", make_box(Color(0.44, 0.20, 0.22, 1.0), 3, Color(0.98, 0.45, 0.47, 0.85), 1, Vector4(9, 4, 9, 4)))
	t.set_stylebox("pressed", "DangerButton", make_box(Color(0.27, 0.13, 0.15, 1.0), 3, COL_DANGER, 1, Vector4(9, 4, 9, 4)))
	t.set_color("font_color", "DangerButton", Color(1.0, 0.75, 0.76, 1.0))

	# --- CheckButton (flat Godot toolbar style) ---
	t.set_stylebox("normal", "CheckButton", make_box(Color(0, 0, 0, 0), 3, Color(0, 0, 0, 0), 0, Vector4(6, 3, 6, 3)))
	t.set_stylebox("hover", "CheckButton", make_box(Color(1, 1, 1, 0.08), 3, Color(0, 0, 0, 0), 0, Vector4(6, 3, 6, 3)))
	t.set_stylebox("pressed", "CheckButton", make_box(Color(0, 0, 0, 0), 3, Color(0, 0, 0, 0), 0, Vector4(6, 3, 6, 3)))
	t.set_stylebox("hover_pressed", "CheckButton", make_box(Color(1, 1, 1, 0.08), 3, Color(0, 0, 0, 0), 0, Vector4(6, 3, 6, 3)))
	t.set_stylebox("focus", "CheckButton", btn_focus)
	t.set_color("font_color", "CheckButton", COL_TEXT)
	t.set_font_size("font_size", "CheckButton", 12)

	# --- LineEdit & TextEdit (Godot recessed dark inputs with 3px corners & blue focus) ---
	var input_normal := make_box(COL_INPUT, 3, Color(0.08, 0.09, 0.11, 0.9), 1, Vector4(8, 5, 8, 5))
	var input_focus := make_box(Color(0.11, 0.125, 0.16, 1.0), 3, COL_ACCENT, 1, Vector4(8, 5, 8, 5))
	for cls in ["LineEdit", "TextEdit"]:
		t.set_stylebox("normal", cls, input_normal)
		t.set_stylebox("focus", cls, input_focus)
		t.set_stylebox("read_only", cls, make_box(Color(0.14, 0.16, 0.19, 0.8), 3, COL_BORDER, 1, Vector4(8, 5, 8, 5)))
		t.set_color("font_color", cls, COL_TEXT)
		t.set_color("font_placeholder_color", cls, COL_TEXT_DIM)
		t.set_color("caret_color", cls, COL_ACCENT)
		t.set_color("selection_color", cls, Color(0.439, 0.729, 0.980, 0.35))
		t.set_font_size("font_size", cls, 12)

	# --- TabContainer & TabBar (SIGNATURE GODOT 4 DOCK TABS with 2px top blue accent!) ---
	var tab_panel := StyleBoxFlat.new()
	tab_panel.bg_color = COL_DARK_2
	tab_panel.border_width_left = 1
	tab_panel.border_width_top = 1
	tab_panel.border_width_right = 1
	tab_panel.border_width_bottom = 1
	tab_panel.border_color = COL_BORDER
	tab_panel.corner_radius_bottom_left = 3
	tab_panel.corner_radius_bottom_right = 3
	tab_panel.corner_radius_top_right = 3
	tab_panel.content_margin_left = 6
	tab_panel.content_margin_right = 6
	tab_panel.content_margin_top = 6
	tab_panel.content_margin_bottom = 6
	t.set_stylebox("panel", "TabContainer", tab_panel)

	var tab_unselected := StyleBoxFlat.new()
	tab_unselected.bg_color = COL_DARK_1
	tab_unselected.corner_radius_top_left = 3
	tab_unselected.corner_radius_top_right = 3
	tab_unselected.content_margin_left = 10
	tab_unselected.content_margin_right = 10
	tab_unselected.content_margin_top = 5
	tab_unselected.content_margin_bottom = 5

	var tab_hovered := tab_unselected.duplicate() as StyleBoxFlat
	tab_hovered.bg_color = Color(0.20, 0.23, 0.28, 1.0)

	var tab_selected := StyleBoxFlat.new()
	tab_selected.bg_color = COL_DARK_2
	tab_selected.border_width_top = 2
	tab_selected.border_width_left = 1
	tab_selected.border_width_right = 1
	tab_selected.border_color = COL_ACCENT
	tab_selected.corner_radius_top_left = 3
	tab_selected.corner_radius_top_right = 3
	tab_selected.content_margin_left = 10
	tab_selected.content_margin_right = 10
	tab_selected.content_margin_top = 5
	tab_selected.content_margin_bottom = 5

	for cls in ["TabContainer", "TabBar"]:
		t.set_stylebox("tab_unselected", cls, tab_unselected)
		t.set_stylebox("tab_hovered", cls, tab_hovered)
		t.set_stylebox("tab_selected", cls, tab_selected)
		t.set_stylebox("tab_focus", cls, tab_selected)
		t.set_color("font_unselected_color", cls, COL_TEXT_MUTED)
		t.set_color("font_hovered_color", cls, COL_TEXT)
		t.set_color("font_selected_color", cls, Color.WHITE)
		t.set_font_size("font_size", cls, 12)
		t.set_constant("h_separation", cls, 2)

	# --- PopupMenu (Godot Editor dropdown) ---
	var popup_bg := make_box(COL_DARK_1, 3, COL_BORDER, 1, Vector4(4, 5, 4, 5))
	popup_bg.shadow_color = Color(0, 0, 0, 0.45)
	popup_bg.shadow_size = 8
	t.set_stylebox("panel", "PopupMenu", popup_bg)
	t.set_stylebox("hover", "PopupMenu", make_box(Color(0.28, 0.45, 0.65, 0.65), 3, Color(0, 0, 0, 0), 0, Vector4(8, 3, 8, 3)))
	t.set_color("font_color", "PopupMenu", COL_TEXT)
	t.set_color("font_hover_color", "PopupMenu", Color.WHITE)
	t.set_color("font_separator_color", "PopupMenu", COL_TEXT_DIM)
	t.set_font_size("font_size", "PopupMenu", 12)
	t.set_constant("v_separation", "PopupMenu", 5)

	# --- TooltipPanel ---
	var tip_sb := make_box(COL_DARK_2, 3, Color(1, 1, 1, 0.14), 1, Vector4(8, 5, 8, 5))
	tip_sb.shadow_color = Color(0, 0, 0, 0.4)
	tip_sb.shadow_size = 6
	t.set_stylebox("panel", "TooltipPanel", tip_sb)
	t.set_color("font_color", "TooltipLabel", COL_TEXT)
	t.set_font_size("font_size", "TooltipLabel", 12)

	# --- Separators ---
	var hsep := StyleBoxLine.new()
	hsep.color = Color(1, 1, 1, 0.08)
	hsep.thickness = 1
	t.set_stylebox("separator", "HSeparator", hsep)

	var vsep := StyleBoxLine.new()
	vsep.color = Color(1, 1, 1, 0.10)
	vsep.thickness = 1
	vsep.vertical = true
	t.set_stylebox("separator", "VSeparator", vsep)

	# --- SplitContainer (tight 4px Godot dock gutters) ---
	t.set_constant("separation", "HSplitContainer", 4)
	t.set_constant("separation", "VSplitContainer", 4)

	# --- Sliders ---
	var slider_track := make_box(COL_DARK_3, 2, Color(0, 0, 0, 0), 0, Vector4(0, 2, 0, 2))
	var slider_fill := make_box(COL_ACCENT, 2, Color(0, 0, 0, 0), 0, Vector4(0, 2, 0, 2))
	t.set_stylebox("slider", "HSlider", slider_track)
	t.set_stylebox("grabber_area", "HSlider", slider_fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", slider_fill)

	# --- ScrollBars (Godot thin subtle scrollbars) ---
	var sb_track := make_box(Color(0.09, 0.10, 0.125, 0.45), 3, Color(0, 0, 0, 0), 0, Vector4(3, 3, 3, 3))
	var sb_grab := make_box(Color(0.45, 0.50, 0.58, 0.45), 3, Color(0, 0, 0, 0), 0, Vector4(3, 3, 3, 3))
	var sb_grab_h := make_box(Color(0.58, 0.65, 0.75, 0.72), 3, Color(0, 0, 0, 0), 0, Vector4(3, 3, 3, 3))
	for cls in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", cls, sb_track)
		t.set_stylebox("grabber", cls, sb_grab)
		t.set_stylebox("grabber_highlight", cls, sb_grab_h)
		t.set_stylebox("grabber_pressed", cls, make_box(COL_ACCENT, 3, Color(0, 0, 0, 0), 0, Vector4(3, 3, 3, 3)))

	# --- Dialogs ---
	var dlg_panel := make_box(COL_BASE, 4, COL_BORDER, 1, Vector4(14, 12, 14, 12))
	t.set_stylebox("panel", "AcceptDialog", dlg_panel)
	t.set_stylebox("panel", "ConfirmationDialog", dlg_panel)

	return t


static func make_box(
	bg: Color,
	radius: int = 3,
	border_col: Color = Color(0, 0, 0, 0),
	border_w: int = 0,
	margins: Vector4 = Vector4(8, 5, 8, 5)
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	if border_w > 0:
		sb.border_width_left = border_w
		sb.border_width_top = border_w
		sb.border_width_right = border_w
		sb.border_width_bottom = border_w
		sb.border_color = border_col
	sb.content_margin_left = margins.x
	sb.content_margin_top = margins.y
	sb.content_margin_right = margins.z
	sb.content_margin_bottom = margins.w
	return sb


static func make_dock_tab_badge(title_text: String) -> PanelContainer:
	## Creates a Godot-4-style single active dock tab header with a 2px blue top indicator.
	var tab := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = COL_DARK_2
	sb.border_width_top = 2
	sb.border_width_left = 1
	sb.border_width_right = 1
	sb.border_color = COL_ACCENT
	sb.corner_radius_top_left = 3
	sb.corner_radius_top_right = 3
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	tab.add_theme_stylebox_override("panel", sb)

	var lbl := Label.new()
	lbl.text = title_text
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", Color.WHITE)
	tab.add_child(lbl)
	return tab


static func make_card_panel(bg: Color = COL_DARK_1, radius: int = 3, pad: Vector4 = Vector4(8, 7, 8, 8)) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", make_box(bg, radius, COL_BORDER, 1, pad))
	return pc


static func make_pill_container(bg: Color = COL_DARK_1) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", make_box(bg, 3, COL_BORDER, 1, Vector4(4, 2, 4, 2)))
	return pc
