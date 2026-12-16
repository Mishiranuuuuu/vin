class_name SceneFlowView
extends VBoxContainer
## Interactive visual Scene Flow (node graph) canvas for Vin Studio.
## Displays every scene as a card connected by Jump and Choice Bezier arrows,
## highlighting Start, Endings, Unreachable scenes, Script Hooks, and Broken links.

signal scene_selected(scene_name: String)
signal scene_open_in_stage_requested(scene_name: String)
signal scene_test_requested(scene_name: String)
signal scene_set_start_requested(scene_name: String)
signal scene_rename_requested(scene_name: String)
signal scene_duplicate_requested(scene_name: String)
signal scene_delete_requested(scene_name: String)
signal create_scene_requested()
signal create_missing_scene_requested(scene_name: String)
signal connect_scenes_requested(from_scene: String, to_scene: String, mode: String)
signal edge_clip_selected(scene_name: String, clip_id: String, beat: int)
signal node_position_changed(scene_name: String, pos: Vector2)
signal auto_layout_requested()

var _canvas: _SceneFlowCanvas
var _summary_label: Label
var _warn_label: Label
var _zoom_label: Label
var _connect_menu: PopupMenu
var _node_menu: PopupMenu
var _canvas_menu: PopupMenu

var _pending_connect_from: String = ""
var _pending_connect_to: String = ""
var _context_scene: String = ""
var _has_fitted_once: bool = false


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 0)
	_build_ui()


func _build_ui() -> void:
	# 1. Compact Toolbar
	var bar := PanelContainer.new()
	var sb := StudioTheme.make_box(StudioTheme.COL_DARK_1, 0, Color(0, 0, 0, 0), 0, Vector4(8, 3, 8, 3))
	sb.border_width_bottom = 1
	sb.border_color = StudioTheme.COL_BORDER
	bar.add_theme_stylebox_override("panel", sb)
	add_child(bar)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	bar.add_child(row)

	var new_btn := Button.new()
	new_btn.text = "New Scene"
	new_btn.icon = StudioIcons.get_icon("plus", 13, StudioTheme.COL_ACCENT)
	new_btn.theme_type_variation = &"FlatToolbarButton"
	new_btn.tooltip_text = "Create a new scene"
	new_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	new_btn.pressed.connect(func(): create_scene_requested.emit())
	row.add_child(new_btn)

	row.add_child(VSeparator.new())

	var auto_btn := Button.new()
	auto_btn.text = "Auto Layout"
	auto_btn.icon = StudioIcons.get_icon("branch", 13, StudioTheme.COL_TEXT_MUTED)
	auto_btn.theme_type_variation = &"FlatToolbarButton"
	auto_btn.tooltip_text = "Arrange all scenes into a clean left-to-right story flow"
	auto_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	auto_btn.pressed.connect(_on_auto_layout_pressed)
	row.add_child(auto_btn)

	var fit_btn := Button.new()
	fit_btn.text = "Fit View"
	fit_btn.icon = StudioIcons.get_icon("fullscreen", 13, StudioTheme.COL_TEXT_MUTED)
	fit_btn.theme_type_variation = &"FlatToolbarButton"
	fit_btn.tooltip_text = "Center and fit all scenes in view"
	fit_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	fit_btn.pressed.connect(fit_view)
	row.add_child(fit_btn)

	row.add_child(VSeparator.new())

	var z_out := Button.new()
	z_out.text = ""
	z_out.icon = StudioIcons.get_icon("minus", 12, StudioTheme.COL_TEXT_MUTED)
	z_out.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	z_out.custom_minimum_size = Vector2(24, 0)
	z_out.theme_type_variation = &"FlatToolbarButton"
	z_out.tooltip_text = "Zoom Out"
	z_out.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	z_out.pressed.connect(func(): _canvas.adjust_zoom(0.85))
	row.add_child(z_out)

	_zoom_label = Label.new()
	_zoom_label.text = "100%"
	_zoom_label.custom_minimum_size = Vector2(40, 0)
	_zoom_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_zoom_label.add_theme_font_size_override("font_size", 11)
	_zoom_label.add_theme_color_override("font_color", StudioTheme.COL_TEXT_MUTED)
	row.add_child(_zoom_label)

	var z_in := Button.new()
	z_in.text = ""
	z_in.icon = StudioIcons.get_icon("plus", 12, StudioTheme.COL_TEXT_MUTED)
	z_in.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	z_in.custom_minimum_size = Vector2(24, 0)
	z_in.theme_type_variation = &"FlatToolbarButton"
	z_in.tooltip_text = "Zoom In"
	z_in.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	z_in.pressed.connect(func(): _canvas.adjust_zoom(1.18))
	row.add_child(z_in)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(sp)

	_warn_label = Label.new()
	_warn_label.visible = false
	_warn_label.add_theme_font_size_override("font_size", 11)
	_warn_label.add_theme_color_override("font_color", StudioTheme.COL_WARNING)
	row.add_child(_warn_label)

	_summary_label = Label.new()
	_summary_label.text = "0 Scenes"
	_summary_label.add_theme_font_size_override("font_size", 11)
	_summary_label.add_theme_color_override("font_color", StudioTheme.COL_TEXT_MUTED)
	row.add_child(_summary_label)

	# 2. Main Interactive Node Graph Canvas
	_canvas = _SceneFlowCanvas.new()
	_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_canvas.clip_contents = true
	_canvas.node_clicked.connect(func(sn: String): scene_selected.emit(sn))
	_canvas.node_double_clicked.connect(func(sn: String): scene_open_in_stage_requested.emit(sn))
	_canvas.ghost_clicked.connect(func(sn: String): create_missing_scene_requested.emit(sn))
	_canvas.edge_clicked.connect(func(sn: String, cid: String, beat: int): edge_clip_selected.emit(sn, cid, beat))
	_canvas.node_moved.connect(func(sn: String, pos: Vector2): node_position_changed.emit(sn, pos))
	_canvas.port_dropped_on_node.connect(_on_port_dropped_on_node)
	_canvas.node_right_clicked.connect(_on_node_right_clicked)
	_canvas.canvas_right_clicked.connect(_on_canvas_right_clicked)
	_canvas.zoom_changed.connect(func(z: float): _zoom_label.text = "%d%%" % int(round(z * 100.0)))
	add_child(_canvas)

	# 3. Bottom Hint Strip
	var foot := PanelContainer.new()
	var fsb := StudioTheme.make_box(StudioTheme.COL_DARK_1, 0, Color(0, 0, 0, 0), 0, Vector4(10, 3, 10, 3))
	fsb.border_width_top = 1
	fsb.border_color = StudioTheme.COL_BORDER
	foot.add_theme_stylebox_override("panel", fsb)
	add_child(foot)

	var hint := Label.new()
	hint.text = "Click scene to inspect timeline  •  Double-click to open in Stage  •  Drag right port to connect  •  Drag canvas to pan  •  Scroll to zoom"
	hint.add_theme_font_size_override("font_size", 11)
	hint.add_theme_color_override("font_color", StudioTheme.COL_TEXT_DIM)
	hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	foot.add_child(hint)

	# 4. Context Menus
	_connect_menu = PopupMenu.new()
	_connect_menu.add_item("Connect with Jump Clip (at end of scene)", 0)
	_connect_menu.add_item("Connect with Choice Option", 1)
	_connect_menu.id_pressed.connect(_on_connect_menu_id)
	add_child(_connect_menu)

	_node_menu = PopupMenu.new()
	_node_menu.add_item("Open in Stage", 0)
	_node_menu.add_item("Test This Scene", 1)
	_node_menu.add_separator()
	_node_menu.add_item("Set as Start Scene", 2)
	_node_menu.add_item("Rename Scene...", 3)
	_node_menu.add_item("Duplicate Scene", 4)
	_node_menu.add_separator()
	_node_menu.add_item("Delete Scene", 5)
	_node_menu.id_pressed.connect(_on_node_menu_id)
	add_child(_node_menu)

	_canvas_menu = PopupMenu.new()
	_canvas_menu.add_item("Create New Scene...", 0)
	_canvas_menu.add_separator()
	_canvas_menu.add_item("Auto Layout", 1)
	_canvas_menu.add_item("Fit View", 2)
	_canvas_menu.id_pressed.connect(_on_canvas_menu_id)
	add_child(_canvas_menu)


func update_graph(project: Dictionary, active_scene: String, refit: bool = false) -> Dictionary:
	var graph := SceneGraph.analyze(project)
	var auto_pos := SceneGraph.compute_auto_layout(graph, _SceneFlowCanvas.NODE_SIZE)

	# Merge user-saved custom positions from project["graph_layout"]
	var saved_layout = project.get("graph_layout", {})
	var merged_pos: Dictionary = auto_pos.duplicate()
	if saved_layout is Dictionary:
		for sname in graph["nodes"].keys():
			if saved_layout.has(sname):
				var v = saved_layout[sname]
				if v is Array and (v as Array).size() >= 2:
					merged_pos[sname] = Vector2(float(v[0]), float(v[1]))
				elif v is Dictionary and v.has("x") and v.has("y"):
					merged_pos[sname] = Vector2(float(v["x"]), float(v["y"]))

	_canvas.set_graph_data(graph, merged_pos, active_scene)

	# Update summary labels
	var total := int(graph.get("total_scenes", 0))
	var endings := int(graph.get("ending_count", 0))
	var unreach := int(graph.get("unreachable_count", 0))
	var broken := int(graph.get("broken_link_count", 0))
	_summary_label.text = "%d Scene%s  •  %d Ending%s" % [
		total, "" if total == 1 else "s",
		endings, "" if endings == 1 else "s",
	]

	var warn_parts: Array[String] = []
	if broken > 0:
		warn_parts.append("%d Broken" % broken)
	if unreach > 0:
		warn_parts.append("%d Unreachable" % unreach)
	if warn_parts.is_empty():
		_warn_label.visible = false
	else:
		_warn_label.visible = true
		_warn_label.text = "⚠ " + "  •  ".join(warn_parts) + "   "
		_warn_label.add_theme_color_override("font_color", StudioTheme.COL_DANGER if broken > 0 else StudioTheme.COL_WARNING)

	if refit or not _has_fitted_once:
		_has_fitted_once = true
		call_deferred("fit_view")

	return graph


func fit_view() -> void:
	if is_instance_valid(_canvas):
		_canvas.fit_all()


func _on_auto_layout_pressed() -> void:
	auto_layout_requested.emit()
	call_deferred("fit_view")


func _on_port_dropped_on_node(from_scene: String, to_scene: String, screen_pos: Vector2) -> void:
	if from_scene.is_empty() or to_scene.is_empty():
		return
	_pending_connect_from = from_scene
	_pending_connect_to = to_scene
	_connect_menu.set_item_text(0, "Jump '%s' → '%s'" % [from_scene, to_scene])
	_connect_menu.set_item_text(1, "Add Choice in '%s' → '%s'" % [from_scene, to_scene])
	_connect_menu.position = Vector2i(screen_pos)
	_connect_menu.popup()


func _on_connect_menu_id(id: int) -> void:
	if _pending_connect_from.is_empty() or _pending_connect_to.is_empty():
		return
	connect_scenes_requested.emit(_pending_connect_from, _pending_connect_to, "jump" if id == 0 else "choice")
	_pending_connect_from = ""
	_pending_connect_to = ""


func _on_node_right_clicked(scene_name: String, screen_pos: Vector2) -> void:
	_context_scene = scene_name
	var is_start := (scene_name == String(_canvas.graph.get("start_sequence", "")))
	_node_menu.set_item_disabled(2, is_start)
	_node_menu.set_item_disabled(5, int(_canvas.graph.get("total_scenes", 0)) <= 1)
	_node_menu.position = Vector2i(screen_pos)
	_node_menu.popup()


func _on_node_menu_id(id: int) -> void:
	if _context_scene.is_empty():
		return
	match id:
		0: scene_open_in_stage_requested.emit(_context_scene)
		1: scene_test_requested.emit(_context_scene)
		2: scene_set_start_requested.emit(_context_scene)
		3: scene_rename_requested.emit(_context_scene)
		4: scene_duplicate_requested.emit(_context_scene)
		5: scene_delete_requested.emit(_context_scene)


func _on_canvas_right_clicked(screen_pos: Vector2) -> void:
	_canvas_menu.position = Vector2i(screen_pos)
	_canvas_menu.popup()


func _on_canvas_menu_id(id: int) -> void:
	match id:
		0: create_scene_requested.emit()
		1: _on_auto_layout_pressed()
		2: fit_view()


# ==============================================================================
# Inner 2D Interactive Graph Canvas
# ==============================================================================

class _SceneFlowCanvas extends Control:
	signal node_clicked(scene_name: String)
	signal node_double_clicked(scene_name: String)
	signal ghost_clicked(scene_name: String)
	signal edge_clicked(scene_name: String, clip_id: String, beat: int)
	signal node_moved(scene_name: String, new_pos: Vector2)
	signal port_dropped_on_node(from_scene: String, to_scene: String, screen_pos: Vector2)
	signal node_right_clicked(scene_name: String, screen_pos: Vector2)
	signal canvas_right_clicked(screen_pos: Vector2)
	signal zoom_changed(new_zoom: float)

	const NODE_SIZE := Vector2(216.0, 92.0)
	const GHOST_SIZE := Vector2(188.0, 68.0)
	const PORT_RADIUS := 7.0
	const MIN_ZOOM := 0.35
	const MAX_ZOOM := 1.85

	const COL_EDGE_CHOICE := Color(0.478, 0.635, 1.0, 1.0)
	const COL_EDGE_JUMP := Color(0.310, 0.820, 0.773, 1.0)
	const COL_EDGE_BROKEN := Color(0.949, 0.373, 0.361, 1.0)
	const COL_START := Color(0.204, 0.827, 0.600, 1.0)
	const COL_END := Color(0.220, 0.741, 0.973, 1.0)
	const COL_UNREACH := Color(0.961, 0.620, 0.043, 1.0)

	var graph: Dictionary = {}
	var positions: Dictionary = {}
	var active_scene: String = ""

	var pan: Vector2 = Vector2(32.0, 32.0)
	var zoom: float = 1.0

	var _hovered_node: String = ""
	var _hovered_ghost: String = ""
	var _hovered_out_port: String = ""
	var _hovered_edge_idx: int = -1
	var _edge_hit_rects: Array[Dictionary] = [] # [{rect: Rect2, edge: Dictionary}]

	var _panning: bool = false
	var _dragging_node: String = ""
	var _drag_node_offset: Vector2 = Vector2.ZERO
	var _drag_moved: bool = false
	var _connecting_from: String = ""
	var _connect_mouse_screen: Vector2 = Vector2.ZERO


	func _init() -> void:
		focus_mode = Control.FOCUS_CLICK
		mouse_filter = Control.MOUSE_FILTER_STOP


	func set_graph_data(g: Dictionary, pos_map: Dictionary, active: String) -> void:
		graph = g
		positions = pos_map
		active_scene = active
		queue_redraw()


	func world_to_screen(p: Vector2) -> Vector2:
		return p * zoom + pan


	func screen_to_world(p: Vector2) -> Vector2:
		return (p - pan) / maxf(zoom, 0.001)


	func adjust_zoom(factor: float, pivot_screen: Vector2 = Vector2(-1, -1)) -> void:
		var pivot := pivot_screen if pivot_screen.x >= 0.0 else size * 0.5
		var world_before := screen_to_world(pivot)
		zoom = clampf(zoom * factor, MIN_ZOOM, MAX_ZOOM)
		pan = pivot - world_before * zoom
		zoom_changed.emit(zoom)
		queue_redraw()


	func fit_all() -> void:
		if positions.is_empty() or size.x < 40.0 or size.y < 40.0:
			return
		var min_p := Vector2(INF, INF)
		var max_p := Vector2(-INF, -INF)
		for key in positions.keys():
			var p: Vector2 = positions[key]
			var sz := GHOST_SIZE if String(key).begins_with("missing:") else NODE_SIZE
			min_p.x = minf(min_p.x, p.x)
			min_p.y = minf(min_p.y, p.y)
			max_p.x = maxf(max_p.x, p.x + sz.x)
			max_p.y = maxf(max_p.y, p.y + sz.y)
		if is_inf(min_p.x):
			return
		var pad := 48.0
		var content_sz := (max_p - min_p).max(Vector2(220.0, 120.0))
		var avail := (size - Vector2(pad * 2.0, pad * 2.0)).max(Vector2(100.0, 80.0))
		zoom = clampf(minf(avail.x / content_sz.x, avail.y / content_sz.y), MIN_ZOOM, 1.12)
		var center_world := (min_p + max_p) * 0.5
		pan = size * 0.5 - center_world * zoom
		zoom_changed.emit(zoom)
		queue_redraw()


	func _get_node_rect_world(sname: String) -> Rect2:
		var p: Vector2 = positions.get(sname, Vector2.ZERO)
		return Rect2(p, NODE_SIZE)


	func _get_ghost_rect_world(mt: String) -> Rect2:
		var p: Vector2 = positions.get("missing:" + mt, Vector2.ZERO)
		return Rect2(p, GHOST_SIZE)


	func _get_out_port_world(sname: String) -> Vector2:
		var r := _get_node_rect_world(sname)
		return Vector2(r.end.x, r.position.y + r.size.y * 0.5)


	func _get_in_port_world(key_or_name: String, is_ghost: bool = false) -> Vector2:
		var r := _get_ghost_rect_world(key_or_name) if is_ghost else _get_node_rect_world(key_or_name)
		return Vector2(r.position.x, r.position.y + r.size.y * 0.5)


	func _hit_out_port(screen_pos: Vector2) -> String:
		var nodes: Dictionary = graph.get("nodes", {})
		var hit_r := maxf(11.0, PORT_RADIUS * zoom + 5.0)
		for sname in nodes.keys():
			var p_scr := world_to_screen(_get_out_port_world(String(sname)))
			if p_scr.distance_to(screen_pos) <= hit_r:
				return String(sname)
		return ""


	func _hit_node(screen_pos: Vector2) -> String:
		var w := screen_to_world(screen_pos)
		var nodes: Dictionary = graph.get("nodes", {})
		var keys: Array = nodes.keys()
		# Check active scene first so overlapping cards prefer active
		if not active_scene.is_empty() and nodes.has(active_scene):
			if _get_node_rect_world(active_scene).has_point(w):
				return active_scene
		for i in range(keys.size() - 1, -1, -1):
			var sn := String(keys[i])
			if _get_node_rect_world(sn).has_point(w):
				return sn
		return ""


	func _hit_ghost(screen_pos: Vector2) -> String:
		var w := screen_to_world(screen_pos)
		for raw_mt in graph.get("missing_targets", []):
			var mt := String(raw_mt)
			if _get_ghost_rect_world(mt).has_point(w):
				return mt
		return ""


	func _hit_edge_pill(screen_pos: Vector2) -> int:
		for i in range(_edge_hit_rects.size() - 1, -1, -1):
			var r: Rect2 = _edge_hit_rects[i]["rect"]
			if r.has_point(screen_pos):
				return i
		return -1


	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
				adjust_zoom(1.12, mb.position)
				accept_event()
				return
			if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
				adjust_zoom(0.89, mb.position)
				accept_event()
				return

			if mb.button_index == MOUSE_BUTTON_MIDDLE:
				_panning = mb.pressed
				accept_event()
				return

			if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
				var hit_n := _hit_node(mb.position)
				var gpos := get_screen_position() + mb.position
				if not hit_n.is_empty():
					node_clicked.emit(hit_n)
					node_right_clicked.emit(hit_n, gpos)
				else:
					canvas_right_clicked.emit(gpos)
				accept_event()
				return

			if mb.button_index == MOUSE_BUTTON_LEFT:
				if mb.pressed:
					# 1. Check output port drag first
					var port_node := _hit_out_port(mb.position)
					if not port_node.is_empty():
						_connecting_from = port_node
						_connect_mouse_screen = mb.position
						queue_redraw()
						accept_event()
						return

					# 2. Check edge pill click
					var eidx := _hit_edge_pill(mb.position)
					if eidx >= 0:
						var ed: Dictionary = _edge_hit_rects[eidx]["edge"]
						edge_clicked.emit(String(ed["from"]), String(ed["clip_id"]), int(ed["beat"]))
						accept_event()
						return

					# 3. Check scene card click / double-click / drag
					var hit_n := _hit_node(mb.position)
					if not hit_n.is_empty():
						if mb.double_click:
							node_double_clicked.emit(hit_n)
						else:
							node_clicked.emit(hit_n)
							_dragging_node = hit_n
							_drag_moved = false
							_drag_node_offset = screen_to_world(mb.position) - (positions.get(hit_n, Vector2.ZERO) as Vector2)
						accept_event()
						return

					# 4. Check missing ghost node click
					var hit_g := _hit_ghost(mb.position)
					if not hit_g.is_empty():
						ghost_clicked.emit(hit_g)
						accept_event()
						return

					# 5. Empty canvas drag -> pan
					_panning = true
					accept_event()
				else:
					# Mouse release
					if not _connecting_from.is_empty():
						var target_n := _hit_node(mb.position)
						if not target_n.is_empty():
							port_dropped_on_node.emit(_connecting_from, target_n, get_screen_position() + mb.position)
						_connecting_from = ""
						queue_redraw()
					if not _dragging_node.is_empty():
						if _drag_moved:
							node_moved.emit(_dragging_node, positions.get(_dragging_node, Vector2.ZERO))
						_dragging_node = ""
						_drag_moved = false
					_panning = false
					accept_event()

		elif event is InputEventMouseMotion:
			var mm := event as InputEventMouseMotion
			if _panning:
				pan += mm.relative
				queue_redraw()
				accept_event()
				return
			if not _connecting_from.is_empty():
				_connect_mouse_screen = mm.position
				_hovered_node = _hit_node(mm.position)
				queue_redraw()
				accept_event()
				return
			if not _dragging_node.is_empty():
				var new_w := screen_to_world(mm.position) - _drag_node_offset
				# Subtle 8px grid snap for tidy graphs
				new_w = Vector2(round(new_w.x / 8.0) * 8.0, round(new_w.y / 8.0) * 8.0)
				positions[_dragging_node] = new_w
				_drag_moved = true
				queue_redraw()
				accept_event()
				return

			var prev_n := _hovered_node
			var prev_g := _hovered_ghost
			var prev_p := _hovered_out_port
			var prev_e := _hovered_edge_idx
			_hovered_out_port = _hit_out_port(mm.position)
			_hovered_node = "" if not _hovered_out_port.is_empty() else _hit_node(mm.position)
			_hovered_ghost = "" if not _hovered_node.is_empty() else _hit_ghost(mm.position)
			_hovered_edge_idx = _hit_edge_pill(mm.position) if (_hovered_node.is_empty() and _hovered_out_port.is_empty()) else -1

			if not _hovered_out_port.is_empty() or not _hovered_node.is_empty() or not _hovered_ghost.is_empty() or _hovered_edge_idx >= 0:
				mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			else:
				mouse_default_cursor_shape = Control.CURSOR_DRAG if _panning else Control.CURSOR_ARROW

			if prev_n != _hovered_node or prev_g != _hovered_ghost or prev_p != _hovered_out_port or prev_e != _hovered_edge_idx:
				queue_redraw()


	func _draw() -> void:
		# 1. Deep canvas background + subtle dotted grid
		draw_rect(Rect2(Vector2.ZERO, size), StudioTheme.COL_DARK_3, true)
		_draw_grid()

		var nodes: Dictionary = graph.get("nodes", {})
		if nodes.is_empty():
			var f := ThemeDB.fallback_font
			draw_string(f, Vector2(size.x * 0.5 - 90.0, size.y * 0.5), "No scenes in project.", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, StudioTheme.COL_TEXT_DIM)
			return

		# Subtle "UNREACHABLE SCENES" band header if any exist
		_draw_unreachable_band(nodes)

		# 2. Edges (with smart highlight for hovered/active scene)
		_edge_hit_rects.clear()
		var edges: Array = graph.get("edges", [])
		var focus_scene := _hovered_node if not _hovered_node.is_empty() else (_connecting_from if not _connecting_from.is_empty() else active_scene)
		for i in range(edges.size()):
			var e: Dictionary = edges[i]
			var is_focus := (String(e["from"]) == focus_scene or String(e["to"]) == focus_scene or i == _hovered_edge_idx)
			_draw_edge(e, is_focus, i == _hovered_edge_idx)

		# 3. Missing Target Ghost Nodes
		for raw_mt in graph.get("missing_targets", []):
			_draw_ghost_node(String(raw_mt))

		# 4. Scene Cards
		for raw_name in nodes.keys():
			var sn := String(raw_name)
			if sn != active_scene:
				_draw_scene_node(nodes[raw_name])
		if nodes.has(active_scene):
			_draw_scene_node(nodes[active_scene])

		# 5. Live Drag-to-Connect Wire
		if not _connecting_from.is_empty() and nodes.has(_connecting_from):
			var p0 := world_to_screen(_get_out_port_world(_connecting_from))
			var p3 := _connect_mouse_screen
			if not _hovered_node.is_empty() and nodes.has(_hovered_node):
				p3 = world_to_screen(_get_in_port_world(_hovered_node))
			var dx := maxf(48.0, absf(p3.x - p0.x) * 0.45)
			_draw_bezier(p0, p0 + Vector2(dx, 0), p3 - Vector2(dx, 0), p3, StudioTheme.COL_ACCENT, 2.5, false)
			_draw_arrowhead(p3, (p3 - (p3 - Vector2(dx, 0))).normalized(), StudioTheme.COL_ACCENT, 8.0)


	func _draw_grid() -> void:
		var step := 28.0 * zoom
		if step < 10.0:
			step *= 2.0
		var ox := fposmod(pan.x, step)
		var oy := fposmod(pan.y, step)
		var dot_col := Color(1.0, 1.0, 1.0, 0.055)
		var x := ox
		while x < size.x:
			var y := oy
			while y < size.y:
				draw_rect(Rect2(Vector2(x, y), Vector2(1.5, 1.5)), dot_col, true)
				y += step
			x += step


	func _draw_unreachable_band(nodes: Dictionary) -> void:
		var min_x := INF
		var min_y := INF
		var max_x := -INF
		var max_y := -INF
		var count := 0
		for nd in nodes.values():
			if not bool(nd["reachable"]):
				var p: Vector2 = positions.get(String(nd["name"]), Vector2.ZERO)
				min_x = minf(min_x, p.x)
				min_y = minf(min_y, p.y)
				max_x = maxf(max_x, p.x + NODE_SIZE.x)
				max_y = maxf(max_y, p.y + NODE_SIZE.y)
				count += 1
		if count == 0:
			return
		var tl := world_to_screen(Vector2(min_x - 18.0, min_y - 30.0))
		var br := world_to_screen(Vector2(max_x + 18.0, max_y + 16.0))
		var r := Rect2(tl, br - tl)
		draw_rect(r, Color(0.96, 0.62, 0.04, 0.045), true)
		draw_rect(r, Color(0.96, 0.62, 0.04, 0.25), false, 1.0)
		var f := ThemeDB.fallback_font
		var fs := clampi(int(round(10.0 * zoom)), 8, 12)
		draw_string(f, Vector2(tl.x + 8.0, tl.y + 15.0 * zoom), "UNREACHABLE FROM START", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.96, 0.72, 0.25, 0.85))


	func _draw_edge(e: Dictionary, is_focus: bool, is_hovered: bool) -> void:
		var fn := String(e["from"])
		var tn := String(e["to"])
		var broken := bool(e["broken"])
		var kind := String(e["kind"])
		var is_back := bool(e.get("is_back_edge", false))
		var p_idx := int(e.get("parallel_index", 0))
		var p_cnt := int(e.get("parallel_count", 1))
		var spread := (float(p_idx) - float(p_cnt - 1) * 0.5) * 22.0

		var base_col := COL_EDGE_BROKEN if broken else (COL_EDGE_CHOICE if kind == "choice" else COL_EDGE_JUMP)
		var alpha := 1.0 if (is_focus or is_hovered or broken) else 0.38
		var col := Color(base_col.r, base_col.g, base_col.b, alpha)
		var width := (2.6 if is_hovered else (2.1 if is_focus else 1.5)) * clampf(zoom, 0.75, 1.25)

		var p0_w := _get_out_port_world(fn) + Vector2(0.0, spread * 0.35)
		var p3_w := _get_in_port_world(tn, broken) + Vector2(0.0, spread * 0.35)

		var p0 := world_to_screen(p0_w)
		var p3 := world_to_screen(p3_w)
		var c1: Vector2
		var c2: Vector2
		var label_pt: Vector2

		if fn == tn and not broken:
			# Self-loop arcing cleanly above the card
			var nr := _get_node_rect_world(fn)
			p0 = world_to_screen(Vector2(nr.end.x - 24.0, nr.position.y))
			p3 = world_to_screen(Vector2(nr.position.x + 24.0, nr.position.y))
			var lift := (56.0 + absf(spread)) * zoom
			c1 = p0 + Vector2(36.0 * zoom, -lift)
			c2 = p3 + Vector2(-36.0 * zoom, -lift)
			label_pt = _eval_bezier(p0, c1, c2, p3, 0.5)
		elif is_back:
			# Loop-back edge routes neatly underneath so it doesn't slice through cards
			var r_from := _get_node_rect_world(fn)
			var r_to := _get_node_rect_world(tn)
			p0 = world_to_screen(Vector2(r_from.position.x + r_from.size.x * 0.5, r_from.end.y))
			p3 = world_to_screen(Vector2(r_to.position.x + r_to.size.x * 0.5, r_to.end.y))
			var drop := (58.0 + absf(spread) * 1.4 + minf(70.0, absf(r_from.position.x - r_to.position.x) * 0.12)) * zoom
			c1 = p0 + Vector2(0.0, drop)
			c2 = p3 + Vector2(0.0, drop)
			label_pt = _eval_bezier(p0, c1, c2, p3, 0.5)
		else:
			var dx := maxf(46.0 * zoom, absf(p3.x - p0.x) * 0.44)
			c1 = p0 + Vector2(dx, spread * zoom)
			c2 = p3 - Vector2(dx, -spread * zoom * 0.35)
			label_pt = _eval_bezier(p0, c1, c2, p3, 0.48)

		_draw_bezier(p0, c1, c2, p3, col, width, broken or is_back)

		# Arrowhead at p3 pointing along curve tangent
		var tangent := (p3 - _eval_bezier(p0, c1, c2, p3, 0.94)).normalized()
		if tangent.length_squared() < 0.001:
			tangent = Vector2.RIGHT
		_draw_arrowhead(p3, tangent, col, 7.5 * clampf(zoom, 0.75, 1.25))

		# Label pill (show when zoomed enough or hovered/focused)
		if zoom >= 0.48 or is_hovered:
			var raw_lbl := String(e.get("label", ""))
			if raw_lbl.is_empty():
				raw_lbl = "Jump" if kind == "jump" else "Choice"
			if raw_lbl.length() > 22:
				raw_lbl = raw_lbl.substr(0, 21) + "…"
			var f := ThemeDB.fallback_font
			var fs := clampi(int(round(10.0 * zoom)), 9, 12)
			var tw := f.get_string_size(raw_lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var pad_x := 6.0 * clampf(zoom, 0.8, 1.1)
			var pill_h := float(fs) + 7.0
			var pill_rect := Rect2(label_pt - Vector2((tw + pad_x * 2.0) * 0.5, pill_h * 0.5), Vector2(tw + pad_x * 2.0, pill_h))
			var bg_col := StudioTheme.COL_DARK_2 if not is_hovered else StudioTheme.COL_SURFACE_ACTIVE
			bg_col.a = 0.94 if (is_focus or is_hovered or broken) else 0.72
			var bd_col := col
			bd_col.a = 0.85 if (is_focus or is_hovered) else 0.35
			draw_rect(pill_rect, bg_col, true)
			draw_rect(pill_rect, bd_col, false, 1.0)
			var txt_col := Color(0.95, 0.97, 1.0, alpha) if not broken else Color(1.0, 0.78, 0.78, 1.0)
			draw_string(f, Vector2(pill_rect.position.x + pad_x, pill_rect.position.y + pill_h - 5.0), raw_lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, txt_col)
			_edge_hit_rects.append({"rect": pill_rect, "edge": e})


	func _draw_scene_node(nd: Dictionary) -> void:
		var sname := String(nd["name"])
		var rw := _get_node_rect_world(sname)
		var r := Rect2(world_to_screen(rw.position), rw.size * zoom)
		var is_active := (sname == active_scene)
		var is_hover := (sname == _hovered_node)
		var is_start := bool(nd["is_start"])
		var is_end := bool(nd["is_ending"])
		var reachable := bool(nd["reachable"])
		var has_broken := bool(nd["has_broken_link"])
		var has_scripts := bool(nd["has_script_hooks"])

		# Accent strip color
		var strip_col := COL_EDGE_CHOICE
		if has_broken:
			strip_col = COL_EDGE_BROKEN
		elif is_start:
			strip_col = COL_START
		elif not reachable:
			strip_col = COL_UNREACH
		elif is_end:
			strip_col = COL_END

		# Drop shadow
		draw_rect(Rect2(r.position + Vector2(3.0, 4.0) * zoom, r.size), Color(0.0, 0.0, 0.0, 0.32), true)

		# Card body
		var body_col := StudioTheme.COL_SURFACE_HOVER if is_hover else (StudioTheme.COL_SURFACE if not is_active else Color(0.205, 0.245, 0.315, 1.0))
		draw_rect(r, body_col, true)

		# Top accent strip
		var strip_h := maxf(3.0, 4.0 * zoom)
		draw_rect(Rect2(r.position, Vector2(r.size.x, strip_h)), strip_col, true)

		# Border
		var bd_col := StudioTheme.COL_ACCENT if is_active else (Color(1.0, 1.0, 1.0, 0.35) if is_hover else (COL_UNREACH if not reachable else StudioTheme.COL_BORDER_STRONG))
		var bd_w := 2.2 if is_active else (1.5 if is_hover else 1.0)
		draw_rect(r, bd_col, false, bd_w)

		# Text inside card
		var f := ThemeDB.fallback_font
		var pad := 10.0 * zoom
		var title_fs := clampi(int(round(13.0 * zoom)), 8, 16)
		var sub_fs := clampi(int(round(10.5 * zoom)), 7, 13)
		var badge_fs := clampi(int(round(9.0 * zoom)), 7, 11)

		# Badge pill in top-right corner
		var badge_txt := ""
		var badge_col := strip_col
		if is_start:
			badge_txt = "START"
			badge_col = COL_START
		elif not reachable:
			badge_txt = "UNREACHABLE"
			badge_col = COL_UNREACH
		elif is_end:
			badge_txt = "END"
			badge_col = COL_END
		elif has_scripts:
			badge_txt = "SCRIPT"
			badge_col = Color(0.22, 0.74, 0.97, 1.0)

		var badge_w := 0.0
		if not badge_txt.is_empty() and zoom >= 0.45:
			var btw := f.get_string_size(badge_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, badge_fs).x
			badge_w = btw + 10.0 * zoom
			var bh := float(badge_fs) + 5.0 * zoom
			var br := Rect2(r.end.x - pad - badge_w, r.position.y + strip_h + 6.0 * zoom, badge_w, bh)
			draw_rect(br, Color(badge_col.r, badge_col.g, badge_col.b, 0.22), true)
			draw_rect(br, Color(badge_col.r, badge_col.g, badge_col.b, 0.75), false, 1.0)
			draw_string(f, Vector2(br.position.x + 5.0 * zoom, br.end.y - 3.0 * zoom), badge_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, badge_fs, badge_col.lightened(0.25))

		# Scene title
		var max_title_w := r.size.x - pad * 2.0 - (badge_w + 6.0 * zoom if badge_w > 0.0 else 0.0)
		draw_string(f, Vector2(r.position.x + pad, r.position.y + strip_h + 18.0 * zoom), sname, HORIZONTAL_ALIGNMENT_LEFT, maxf(24.0, max_title_w), title_fs, Color.WHITE if is_active else StudioTheme.COL_TEXT)

		# Stats line
		if zoom >= 0.42:
			var dlg := int(nd["dialogue_count"])
			var ch := int(nd["choice_count"])
			var dur := float(nd["duration_sec"])
			var stats := "%d line%s" % [dlg, "" if dlg == 1 else "s"]
			if ch > 0:
				stats += "  •  %d choice%s" % [ch, "" if ch == 1 else "s"]
			stats += "  •  %.0fs" % dur
			draw_string(f, Vector2(r.position.x + pad, r.position.y + strip_h + 38.0 * zoom), stats, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - pad * 2.0, sub_fs, StudioTheme.COL_TEXT_MUTED)

			# Background / footer connection summary
			var bg_name := String(nd.get("background", ""))
			var inc_n := (nd["incoming"] as Array).size()
			var out_n := (nd["outgoing"] as Array).size()
			var foot_txt := "← %d   •   %d out →" % [inc_n, out_n]
			if not bg_name.is_empty():
				foot_txt = "BG: %s   •   %s" % [bg_name, foot_txt]
			draw_string(f, Vector2(r.position.x + pad, r.end.y - 10.0 * zoom), foot_txt, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - pad * 2.0, sub_fs, StudioTheme.COL_TEXT_DIM)

		# Left input port dot
		var in_p := world_to_screen(_get_in_port_world(sname))
		var in_col := StudioTheme.COL_ACCENT if (not _connecting_from.is_empty() and is_hover) else StudioTheme.COL_TEXT_DIM
		draw_circle(in_p, 4.2 * zoom, StudioTheme.COL_DARK_2)
		draw_arc(in_p, 4.2 * zoom, 0.0, TAU, 16, in_col, 1.5)

		# Right interactive output port handle (+)
		var out_p := world_to_screen(_get_out_port_world(sname))
		var port_hot := (_hovered_out_port == sname or _connecting_from == sname)
		var pr := (PORT_RADIUS + (1.5 if port_hot else 0.0)) * zoom
		draw_circle(out_p, pr, StudioTheme.COL_ACCENT if port_hot else StudioTheme.COL_DARK_1)
		draw_arc(out_p, pr, 0.0, TAU, 18, Color.WHITE if port_hot else StudioTheme.COL_ACCENT, 1.6)
		var plus_r := 3.0 * zoom
		var plus_col := StudioTheme.COL_DARK_3 if port_hot else StudioTheme.COL_ACCENT
		draw_line(out_p + Vector2(-plus_r, 0), out_p + Vector2(plus_r, 0), plus_col, 1.4)
		draw_line(out_p + Vector2(0, -plus_r), out_p + Vector2(0, plus_r), plus_col, 1.4)


	func _draw_ghost_node(mt: String) -> void:
		var rw := _get_ghost_rect_world(mt)
		var r := Rect2(world_to_screen(rw.position), rw.size * zoom)
		var is_hover := (_hovered_ghost == mt)
		draw_rect(r, Color(0.45, 0.14, 0.15, 0.45 if is_hover else 0.28), true)
		_draw_dashed_rect(r, COL_EDGE_BROKEN, 1.6)
		var f := ThemeDB.fallback_font
		var pad := 10.0 * zoom
		var fs1 := clampi(int(round(12.0 * zoom)), 8, 14)
		var fs2 := clampi(int(round(10.0 * zoom)), 7, 12)
		draw_string(f, Vector2(r.position.x + pad, r.position.y + 24.0 * zoom), "Missing: " + mt, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - pad * 2.0, fs1, Color(1.0, 0.72, 0.72, 1.0))
		draw_string(f, Vector2(r.position.x + pad, r.end.y - 12.0 * zoom), "Click to create scene", HORIZONTAL_ALIGNMENT_LEFT, r.size.x - pad * 2.0, fs2, Color(1.0, 0.85, 0.85, 0.85))


	func _eval_bezier(p0: Vector2, c1: Vector2, c2: Vector2, p3: Vector2, t: float) -> Vector2:
		var u := 1.0 - t
		return u * u * u * p0 + 3.0 * u * u * t * c1 + 3.0 * u * t * t * c2 + t * t * t * p3


	func _draw_bezier(p0: Vector2, c1: Vector2, c2: Vector2, p3: Vector2, col: Color, width: float, dashed: bool) -> void:
		const STEPS := 26
		var prev := p0
		for i in range(1, STEPS + 1):
			var cur := _eval_bezier(p0, c1, c2, p3, float(i) / float(STEPS))
			if not dashed or (i % 2 == 1):
				draw_line(prev, cur, col, width, true)
			prev = cur


	func _draw_arrowhead(tip: Vector2, dir: Vector2, col: Color, sz: float) -> void:
		var n := dir.normalized()
		var perp := Vector2(-n.y, n.x)
		var pts := PackedVector2Array([
			tip,
			tip - n * sz + perp * (sz * 0.52),
			tip - n * sz - perp * (sz * 0.52),
		])
		draw_colored_polygon(pts, col)


	func _draw_dashed_rect(r: Rect2, col: Color, width: float) -> void:
		_draw_dashed_line(r.position, Vector2(r.end.x, r.position.y), col, width)
		_draw_dashed_line(Vector2(r.end.x, r.position.y), r.end, col, width)
		_draw_dashed_line(r.end, Vector2(r.position.x, r.end.y), col, width)
		_draw_dashed_line(Vector2(r.position.x, r.end.y), r.position, col, width)


	func _draw_dashed_line(a: Vector2, b: Vector2, col: Color, width: float) -> void:
		var dist := a.distance_to(b)
		if dist < 1.0:
			return
		var dir := (b - a) / dist
		var pos := 0.0
		while pos < dist:
			var seg_end := minf(pos + 6.0, dist)
			draw_line(a + dir * pos, a + dir * seg_end, col, width, true)
			pos += 11.0
