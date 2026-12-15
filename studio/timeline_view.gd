class_name TimelineView
extends Control
## Interactive Premiere/CapCut-style multi-track beat timeline widget.
## Supports playhead scrubbing, clip selection, horizontal dragging, span resizing,
## drag-and-drop from the Asset/Cue Bin, hover affordances, and a safe right-click context menu.

signal playhead_changed(beat: int)
signal clip_selected(clip_id: String)
signal clip_drag_started(clip_id: String)
signal clip_modified(clip_id: String)
signal clip_dropped(payload: Dictionary, track_id: String, beat: int)
signal clip_duplicate_requested(clip_id: String)
signal clip_delete_requested(clip_id: String)
signal empty_cell_double_clicked(track_id: String, beat: int)
signal insert_beat_requested(beat: int)
signal remove_beat_requested(beat: int)

const HEADER_WIDTH := 162.0
const RULER_HEIGHT := 34.0
const TRACK_HEIGHT := 56.0
const CLIP_PAD := 4.0
const RESIZE_HANDLE_W := 11.0

const SNAP_GRID_SEC := 0.25
const MAGNETIC_PX := 10.0

var beat_width: float = 152.0
var sequence_data: Dictionary = {}
var current_beat: int = 0
var playhead_pos: float = 0.0
var selected_clip_id: String = ""

var _clip_rects: Dictionary = {} # clip_id -> Rect2
var _clip_lane_index: Dictionary = {} # clip_id -> int
var _track_lane_counts: Array[int] = []
var _track_y_starts: Array[float] = []
var _track_heights: Array[float] = []
var _dragging_playhead: bool = false
var _dragging_clip_id: String = ""
var _drag_mode: String = "" # "move" or "resize"
var _drag_start_sec: float = 0.0
var _drag_start_len: float = 1.0
var _drag_origin_mouse_x: float = 0.0
var _drag_has_moved: bool = false
var _snap_guide_sec: float = -1.0
var _drop_preview_track: int = -1
var _drop_preview_beat: int = -1

var _hover_clip_id: String = ""
var _hover_track: int = -1
var _hover_beat: int = -1

var _ctx_menu: PopupMenu
var _ctx_clip_id: String = ""
var _ctx_track_id: String = ""
var _ctx_beat: int = 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_CLICK
	mouse_exited.connect(_on_mouse_exited)

	_ctx_menu = PopupMenu.new()
	_ctx_menu.id_pressed.connect(_on_context_menu_selected)
	add_child(_ctx_menu)


func set_sequence(seq: Dictionary, beat: int = 0, sel_id: String = "") -> void:
	sequence_data = seq
	current_beat = maxi(0, beat)
	playhead_pos = float(current_beat)
	selected_clip_id = sel_id
	_update_min_size()
	queue_redraw()


func set_playhead(beat: int) -> void:
	current_beat = maxi(0, beat)
	playhead_pos = float(current_beat)
	queue_redraw()


func set_playhead_float(pos: float) -> void:
	playhead_pos = maxf(0.0, pos)
	current_beat = int(floor(playhead_pos))
	queue_redraw()


func get_playhead_pixel_x() -> float:
	return HEADER_WIDTH + playhead_pos * beat_width + 2.0


func set_selected_clip(clip_id: String) -> void:
	selected_clip_id = clip_id
	queue_redraw()


func set_zoom(width_per_beat: float) -> void:
	beat_width = clampf(width_per_beat, 92.0, 260.0)
	_update_min_size()
	queue_redraw()


func _recompute_track_lanes() -> void:
	_clip_lane_index.clear()
	_track_lane_counts.clear()
	_track_y_starts.clear()
	_track_heights.clear()

	var tracks: Array = sequence_data.get("tracks", [])
	var clips: Array = sequence_data.get("clips", [])
	var by_track: Dictionary = {}
	for c in clips:
		var tid := String(c.get("track", ""))
		if not by_track.has(tid):
			by_track[tid] = []
		by_track[tid].append(c)

	var cur_y := RULER_HEIGHT
	for i in range(tracks.size()):
		var tid := String(tracks[i].get("id", ""))
		var tclips: Array = by_track.get(tid, []).duplicate()
		tclips.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var sa := TimelineData.get_clip_start_sec(a)
			var sb := TimelineData.get_clip_start_sec(b)
			if not is_equal_approx(sa, sb):
				return sa < sb
			return TimelineData.get_clip_visual_len_sec(a) > TimelineData.get_clip_visual_len_sec(b)
		)
		var lane_ends: Array[float] = []
		for c in tclips:
			var start_s := TimelineData.get_clip_start_sec(c)
			var end_s := TimelineData.get_clip_end_sec(c)
			var placed := -1
			for l in range(lane_ends.size()):
				if lane_ends[l] <= start_s + 0.001:
					placed = l
					lane_ends[l] = end_s
					break
			if placed < 0:
				placed = lane_ends.size()
				lane_ends.append(end_s)
			_clip_lane_index[String(c.get("id", ""))] = placed

		var lanes := maxi(1, lane_ends.size())
		var th := maxf(TRACK_HEIGHT, float(lanes) * 24.0 + 12.0)
		_track_lane_counts.append(lanes)
		_track_y_starts.append(cur_y)
		_track_heights.append(th)
		cur_y += th


func _update_min_size() -> void:
	_recompute_track_lanes()
	var beats := maxi(12, TimelineData.get_sequence_beat_count(sequence_data) + 2)
	var content_h := RULER_HEIGHT + TRACK_HEIGHT
	if not _track_y_starts.is_empty():
		var last := _track_y_starts.size() - 1
		content_h = _track_y_starts[last] + _track_heights[last]
	custom_minimum_size = Vector2(
		HEADER_WIDTH + float(beats) * beat_width + 40.0,
		content_h + 12.0
	)


func _on_mouse_exited() -> void:
	if _hover_clip_id != "" or _hover_track != -1 or _hover_beat != -1:
		_hover_clip_id = ""
		_hover_track = -1
		_hover_beat = -1
		mouse_default_cursor_shape = Control.CURSOR_ARROW
		queue_redraw()


func _draw() -> void:
	var tracks: Array = sequence_data.get("tracks", [])
	var clips: Array = sequence_data.get("clips", [])
	if _track_y_starts.size() != tracks.size():
		_recompute_track_lanes()
	var beats := maxi(12, TimelineData.get_sequence_beat_count(sequence_data) + 2)
	var font := ThemeDB.fallback_font
	var total_w := maxf(size.x, HEADER_WIDTH + float(beats) * beat_width)
	var tracks_bottom := RULER_HEIGHT
	if not _track_y_starts.is_empty():
		tracks_bottom = _track_y_starts[_track_y_starts.size() - 1] + _track_heights[_track_heights.size() - 1]
	var total_h := maxf(size.y, tracks_bottom)

	# 1. Deep Godot AnimationPlayer background
	draw_rect(Rect2(0, 0, total_w, total_h), StudioTheme.COL_DARK_3)

	# 2. Ruler bar (Godot AnimationPlayer header strip)
	draw_rect(Rect2(0, 0, total_w, RULER_HEIGHT), StudioTheme.COL_DARK_1)
	draw_rect(Rect2(0, 0, HEADER_WIDTH, RULER_HEIGHT), Color(0.153, 0.173, 0.212, 1.0))
	draw_string(font, Vector2(12, 21), "Tracks", HORIZONTAL_ALIGNMENT_LEFT, HEADER_WIDTH - 20, 12, StudioTheme.COL_TEXT_MUTED)

	# 3. Track lanes & headers (dynamic height per track so spanning clips never collide)
	var track_index_by_id: Dictionary = {}
	for i in range(tracks.size()):
		var t: Dictionary = tracks[i]
		var tid := String(t.get("id", ""))
		track_index_by_id[tid] = i
		var ry: float = _track_y_starts[i]
		var th: float = _track_heights[i]
		var lane_bg := Color(0.137, 0.153, 0.188, 1.0) if i % 2 == 0 else Color(0.122, 0.137, 0.169, 1.0)
		draw_rect(Rect2(HEADER_WIDTH, ry, total_w - HEADER_WIDTH, th), lane_bg)

		# Subtle hover hint on empty cell
		if _hover_clip_id.is_empty() and _hover_track == i and _hover_beat >= 0 and _drop_preview_track == -1:
			var hx := HEADER_WIDTH + float(_hover_beat) * beat_width
			draw_rect(Rect2(hx + 3, ry + 4, beat_width - 6, th - 8), Color(0.439, 0.729, 0.980, 0.08))
			draw_rect(Rect2(hx + 3, ry + 4, beat_width - 6, th - 8), Color(0.439, 0.729, 0.980, 0.28), false, 1.0)
			draw_string(font, Vector2(hx + beat_width * 0.5 - 4, ry + th * 0.5 + 5), "+", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.439, 0.729, 0.980, 0.45))

		# Drop target cell highlight
		if _drop_preview_track == i and _drop_preview_beat >= 0:
			var dx := HEADER_WIDTH + float(_drop_preview_beat) * beat_width
			draw_rect(Rect2(dx + 2, ry + 3, beat_width - 4, th - 6), Color(0.439, 0.729, 0.980, 0.22))
			draw_rect(Rect2(dx + 2, ry + 3, beat_width - 4, th - 6), StudioTheme.COL_ACCENT, false, 1.5)

		# Track header (Godot dark1/surface alternating column)
		var accent := Color.from_string(String(t.get("color", "#4f86f7")), StudioTheme.COL_ACCENT)
		var hdr_bg := Color(0.176, 0.200, 0.245, 1.0) if i % 2 == 0 else Color(0.161, 0.184, 0.225, 1.0)
		draw_rect(Rect2(0, ry, HEADER_WIDTH, th), hdr_bg)
		var pill_sb := StyleBoxFlat.new()
		pill_sb.bg_color = accent
		pill_sb.set_corner_radius_all(2)
		draw_style_box(pill_sb, Rect2(6, ry + 7, 3, th - 14))

		draw_string(font, Vector2(16, ry + 24), String(t.get("name", tid)), HORIZONTAL_ALIGNMENT_LEFT, HEADER_WIDTH - 24, 12, StudioTheme.COL_TEXT)
		draw_string(font, Vector2(16, ry + 40), String(t.get("type", "")).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, HEADER_WIDTH - 24, 10, Color(accent.r, accent.g, accent.b, 0.85))

		# Horizontal lane divider
		draw_line(Vector2(0, ry + th), Vector2(total_w, ry + th), Color(0.09, 0.10, 0.125, 0.85), 1.0)

	# Active sequence column subtle Godot-blue highlight + live sweep fill behind moving playhead
	var active_x := HEADER_WIDTH + float(current_beat) * beat_width
	draw_rect(Rect2(active_x, RULER_HEIGHT, beat_width, total_h - RULER_HEIGHT), Color(0.439, 0.729, 0.980, 0.07))
	var sweep_frac := clampf(playhead_pos - float(current_beat), 0.0, 1.0)
	if sweep_frac > 0.001:
		draw_rect(Rect2(active_x, RULER_HEIGHT, beat_width * sweep_frac, total_h - RULER_HEIGHT), Color(0.28, 0.85, 0.56, 0.11))

	# Seconds vertical grid lines, 0.25s sub-ticks & ruler labels
	for b in range(beats):
		var bx := HEADER_WIDTH + float(b) * beat_width
		draw_line(Vector2(bx, 0), Vector2(bx, total_h), Color(1, 1, 1, 0.07), 1.0)
		# Quarter-second & half-second ruler sub-ticks
		for q in [1, 2, 3]:
			var qx := bx + beat_width * (float(q) * 0.25)
			var tick_top := RULER_HEIGHT - (9.0 if q == 2 else 5.0)
			draw_line(Vector2(qx, tick_top), Vector2(qx, RULER_HEIGHT), Color(1, 1, 1, 0.22 if q == 2 else 0.13), 1.0)
			if q == 2:
				draw_line(Vector2(qx, RULER_HEIGHT), Vector2(qx, total_h), Color(1, 1, 1, 0.025), 1.0)

		var is_cur := (b == current_beat)
		if is_cur:
			var pill := StyleBoxFlat.new()
			pill.bg_color = Color(0.439, 0.729, 0.980, 0.18)
			pill.border_width_bottom = 2
			pill.border_color = StudioTheme.COL_PLAYHEAD
			pill.set_corner_radius_all(3)
			draw_style_box(pill, Rect2(bx + 6, 4, minf(56.0, beat_width - 10), RULER_HEIGHT - 11))
		var lbl_col := StudioTheme.COL_ACCENT if is_cur else StudioTheme.COL_TEXT_MUTED
		draw_string(font, Vector2(bx + 12, 19), "%ds" % b, HORIZONTAL_ALIGNMENT_LEFT, beat_width - 16, 11, lbl_col)

	# Header / Ruler separator lines
	draw_line(Vector2(HEADER_WIDTH, 0), Vector2(HEADER_WIDTH, total_h), StudioTheme.COL_BORDER, 1.5)
	draw_line(Vector2(0, RULER_HEIGHT), Vector2(total_w, RULER_HEIGHT), StudioTheme.COL_BORDER, 1.5)

	# 4. Clips (interval-packed, snapped & sized directly to the seconds timeline!)
	_clip_rects.clear()
	for clip in clips:
		var tid := String(clip.get("track", ""))
		if not track_index_by_id.has(tid):
			continue
		var ti: int = track_index_by_id[tid]
		var start_sec := TimelineData.get_clip_start_sec(clip)
		var len_sec := TimelineData.get_clip_visual_len_sec(clip)
		var cid := String(clip.get("id", ""))

		var ry: float = _track_y_starts[ti]
		var th: float = _track_heights[ti]
		var stack_count: int = _track_lane_counts[ti]
		var stack_idx: int = int(_clip_lane_index.get(cid, 0))

		var lane_h := th - CLIP_PAD * 2.0
		var sub_h := (lane_h - float(stack_count - 1) * 3.0) / float(stack_count)
		var cx := HEADER_WIDTH + start_sec * beat_width + 1.0
		var cy := ry + CLIP_PAD + float(stack_idx) * (sub_h + 3.0)
		var cw := len_sec * beat_width - 2.0
		var rect := Rect2(cx, cy, maxf(24.0, cw), maxf(18.0, sub_h))
		_clip_rects[cid] = rect

		var track_dict: Dictionary = tracks[ti]
		var base_col := Color.from_string(String(track_dict.get("color", "#4f86f7")), Color(0.31, 0.53, 0.97))
		if String(clip.get("kind", "")) == "force_close_window":
			base_col = Color(0.92, 0.28, 0.32)

		var is_sel := (cid == selected_clip_id)
		var is_hov := (cid == _hover_clip_id)
		var tint_strength := 0.44 if is_sel else (0.34 if is_hov else 0.24)
		var fill_col := Color(0.15, 0.17, 0.21, 0.98).lerp(base_col, tint_strength)

		var sb := StyleBoxFlat.new()
		sb.bg_color = fill_col
		sb.border_width_left = 3
		sb.border_width_top = 1
		sb.border_width_right = 1
		sb.border_width_bottom = 1
		sb.border_color = StudioTheme.COL_ACCENT if is_sel else (base_col.lightened(0.20) if is_hov else Color(base_col.r, base_col.g, base_col.b, 0.65))
		sb.set_corner_radius_all(3)
		draw_style_box(sb, rect)

		# Exact-scale Duration bar (for animations held across a longer span) & Exit ramp!
		var dur_ms := TimelineData.get_duration_ms(clip)
		var exit_ms := TimelineData.get_exit_ms(clip)
		if dur_ms > 0:
			var dur_px := minf(rect.size.x - 4.0, float(dur_ms) / 1000.0 * beat_width)
			if dur_px > 4.0 and dur_px < rect.size.x - 6.0:
				draw_rect(Rect2(rect.position.x + 3, rect.end.y - 4, dur_px, 3), Color(base_col.r, base_col.g, base_col.b, 0.85))
		if exit_ms > 0:
			var xw := clampf(float(exit_ms) / 1000.0 * beat_width, 6.0, rect.size.x * 0.45)
			var exit_poly := PackedVector2Array([
				Vector2(rect.end.x - 1, rect.position.y + 1),
				Vector2(rect.end.x - 1, rect.end.y - 1),
				Vector2(rect.end.x - 1 - xw, rect.end.y - 1),
			])
			draw_colored_polygon(exit_poly, Color(0.0, 0.0, 0.0, 0.30))

		# Subtle resize grip lines on right edge
		var grip_alpha := 0.7 if (is_sel or is_hov) else 0.28
		draw_line(
			Vector2(rect.end.x - 6, rect.position.y + 6),
			Vector2(rect.end.x - 6, rect.end.y - 6),
			Color(1, 1, 1, grip_alpha),
			1.5
		)

		var summary := TimelineData.get_clip_summary(clip)
		var font_sz := 11 if stack_count > 1 else 12
		var text_y := rect.position.y + rect.size.y * 0.5 + float(font_sz) * 0.36
		draw_string(font, Vector2(rect.position.x + 10, text_y), summary, HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 22, font_sz, Color(0.96, 0.98, 1.0, 1.0))

	# 5. Magnetic Snap Guide Line (when snapping clip edges during drag/resize)
	if _snap_guide_sec >= 0.0:
		var sx := HEADER_WIDTH + _snap_guide_sec * beat_width
		draw_line(Vector2(sx, RULER_HEIGHT), Vector2(sx, total_h), Color(0.35, 0.88, 1.0, 0.85), 1.5)

	# 6. Moving Playhead Line & Cap (smooth fractional position during live preview!)
	var ph_x := HEADER_WIDTH + playhead_pos * beat_width + 2.0
	draw_line(Vector2(ph_x, 0), Vector2(ph_x, total_h), StudioTheme.COL_PLAYHEAD, 2.0)
	var tri := PackedVector2Array([
		Vector2(ph_x - 7, 1),
		Vector2(ph_x + 7, 1),
		Vector2(ph_x + 7, 8),
		Vector2(ph_x, 16),
		Vector2(ph_x - 7, 8),
	])
	draw_colored_polygon(tri, StudioTheme.COL_PLAYHEAD)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		var pos := mb.position
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				grab_focus()
				# Clicked ruler -> scrub playhead
				if pos.y <= RULER_HEIGHT and pos.x >= HEADER_WIDTH:
					_dragging_playhead = true
					_scrub_to_x(pos.x)
					return

				# Hit-test clips (reverse order so top-most wins)
				var hit_id := _hit_test_clip(pos)
				if not hit_id.is_empty():
					var clip := _find_clip(hit_id)
					selected_clip_id = hit_id
					clip_selected.emit(hit_id)
					var r: Rect2 = _clip_rects[hit_id]
					_dragging_clip_id = hit_id
					_drag_origin_mouse_x = pos.x
					_drag_start_sec = TimelineData.get_clip_start_sec(clip)
					_drag_start_len = TimelineData.get_clip_visual_len_sec(clip)
					_drag_has_moved = false
					_drag_mode = "resize" if pos.x >= r.end.x - RESIZE_HANDLE_W else "move"
					var clip_beat := int(clip.get("beat", 0))
					if clip_beat != current_beat:
						current_beat = clip_beat
						playhead_pos = _drag_start_sec
						playhead_changed.emit(current_beat)
					queue_redraw()
					return

				# Clicked empty lane -> move playhead (double click adds clip)
				if pos.x >= HEADER_WIDTH and pos.y > RULER_HEIGHT:
					_scrub_to_x(pos.x)
					if mb.double_click:
						var tid := _track_id_at_y(pos.y)
						if not tid.is_empty():
							empty_cell_double_clicked.emit(tid, _beat_at_x(pos.x))
			else:
				_dragging_playhead = false
				_dragging_clip_id = ""
				_drag_mode = ""
				_drag_has_moved = false
				if _snap_guide_sec >= 0.0:
					_snap_guide_sec = -1.0
					queue_redraw()

		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			_open_context_menu(pos)

	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _dragging_playhead:
			_scrub_to_x(mm.position.x)
		elif not _dragging_clip_id.is_empty():
			var clip := _find_clip(_dragging_clip_id)
			if clip.is_empty():
				return
			var delta_sec := (mm.position.x - _drag_origin_mouse_x) / beat_width
			if _drag_mode == "move":
				var raw_start := maxf(0.0, _drag_start_sec + delta_sec)
				var snapped_start := _snap_time_sec(raw_start, _dragging_clip_id)
				if not is_equal_approx(TimelineData.get_clip_start_sec(clip), snapped_start):
					if not _drag_has_moved:
						_drag_has_moved = true
						clip_drag_started.emit(_dragging_clip_id)
					TimelineData.set_clip_start_sec(clip, snapped_start)
					playhead_pos = snapped_start
					current_beat = int(clip.get("beat", 0))
					_update_min_size()
					playhead_changed.emit(current_beat)
					clip_modified.emit(_dragging_clip_id)
					queue_redraw()
			elif _drag_mode == "resize":
				var cur_start := TimelineData.get_clip_start_sec(clip)
				var raw_end := maxf(cur_start + SNAP_GRID_SEC, cur_start + _drag_start_len + delta_sec)
				var snapped_end := _snap_time_sec(raw_end, _dragging_clip_id)
				var new_len := maxf(SNAP_GRID_SEC, snapped_end - cur_start)
				if not is_equal_approx(TimelineData.get_clip_visual_len_sec(clip), new_len):
					if not _drag_has_moved:
						_drag_has_moved = true
						clip_drag_started.emit(_dragging_clip_id)
					TimelineData.set_clip_visual_len_sec(clip, new_len)
					_update_min_size()
					clip_modified.emit(_dragging_clip_id)
					queue_redraw()
		else:
			_update_hover(mm.position)


func _snap_time_sec(raw_sec: float, ignore_clip_id: String) -> float:
	var best_sec := roundf(raw_sec / SNAP_GRID_SEC) * SNAP_GRID_SEC
	var mag_threshold_sec := MAGNETIC_PX / maxf(beat_width, 40.0)
	var snapped_mag := false
	var closest_dist := mag_threshold_sec

	# 1. Magnetic snap to playhead
	var ph_dist := absf(raw_sec - playhead_pos)
	if ph_dist <= closest_dist:
		closest_dist = ph_dist
		best_sec = playhead_pos
		snapped_mag = true

	# 2. Magnetic snap to other clips' start & end edges
	for c in sequence_data.get("clips", []):
		if String(c.get("id", "")) == ignore_clip_id:
			continue
		for edge in [TimelineData.get_clip_start_sec(c), TimelineData.get_clip_end_sec(c)]:
			var d := absf(raw_sec - float(edge))
			if d <= closest_dist:
				closest_dist = d
				best_sec = float(edge)
				snapped_mag = true

	_snap_guide_sec = best_sec if snapped_mag else -1.0
	return maxf(0.0, best_sec)


func _update_hover(pos: Vector2) -> void:
	var prev_clip := _hover_clip_id
	var prev_tr := _hover_track
	var prev_b := _hover_beat

	if pos.y <= RULER_HEIGHT and pos.x >= HEADER_WIDTH:
		_hover_clip_id = ""
		_hover_track = -1
		_hover_beat = -1
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	elif pos.x >= HEADER_WIDTH and pos.y > RULER_HEIGHT:
		var hit_id := _hit_test_clip(pos)
		_hover_clip_id = hit_id
		if not hit_id.is_empty():
			_hover_track = -1
			_hover_beat = -1
			var r: Rect2 = _clip_rects[hit_id]
			mouse_default_cursor_shape = Control.CURSOR_HSIZE if pos.x >= r.end.x - RESIZE_HANDLE_W else Control.CURSOR_POINTING_HAND
		else:
			_hover_track = _track_index_at_y(pos.y)
			_hover_beat = _beat_at_x(pos.x) if _hover_track >= 0 else -1
			mouse_default_cursor_shape = Control.CURSOR_ARROW
	else:
		_hover_clip_id = ""
		_hover_track = -1
		_hover_beat = -1
		mouse_default_cursor_shape = Control.CURSOR_ARROW

	if prev_clip != _hover_clip_id or prev_tr != _hover_track or prev_b != _hover_beat:
		queue_redraw()


func _open_context_menu(local_pos: Vector2) -> void:
	if local_pos.x < HEADER_WIDTH or local_pos.y < RULER_HEIGHT:
		return
	_ctx_menu.clear()
	var hit_id := _hit_test_clip(local_pos)
	_ctx_clip_id = hit_id
	_ctx_track_id = _track_id_at_y(local_pos.y)
	_ctx_beat = _beat_at_x(local_pos.x)

	if not hit_id.is_empty():
		selected_clip_id = hit_id
		clip_selected.emit(hit_id)
		queue_redraw()
		_ctx_menu.add_item("Duplicate Clip (Ctrl+D)", 1)
		_ctx_menu.add_item("Move Earlier (-1s)", 2)
		_ctx_menu.add_item("Move Later (+1s)", 3)
		_ctx_menu.add_separator()
		_ctx_menu.add_item("Delete Clip (Del)", 4)
	elif not _ctx_track_id.is_empty():
		_scrub_to_x(local_pos.x)
		_ctx_menu.add_item("+ Add Clip on This Track", 10)
		_ctx_menu.add_separator()
		_ctx_menu.add_item("+ Add Dialogue", 11)
		_ctx_menu.add_item("+ Show Character", 12)
		_ctx_menu.add_item("+ Set Background", 13)
		_ctx_menu.add_item("+ Add Choice Menu", 14)
		_ctx_menu.add_separator()
		_ctx_menu.add_item("Insert Blank 1s at %ds" % _ctx_beat, 20)
		_ctx_menu.add_item("Remove 1s at %ds" % _ctx_beat, 21)
	else:
		return

	var screen_pos := get_screen_transform() * local_pos
	_ctx_menu.position = Vector2i(screen_pos)
	_ctx_menu.reset_size()
	_ctx_menu.popup()


func _on_context_menu_selected(id: int) -> void:
	match id:
		1:
			clip_duplicate_requested.emit(_ctx_clip_id)
		2:
			var c := _find_clip(_ctx_clip_id)
			if not c.is_empty():
				var nb := maxi(0, int(c.get("beat", 0)) - 1)
				if nb != int(c.get("beat", 0)):
					clip_drag_started.emit(_ctx_clip_id)
					c["beat"] = nb
					current_beat = nb
					playhead_changed.emit(nb)
					clip_modified.emit(_ctx_clip_id)
					queue_redraw()
		3:
			var c := _find_clip(_ctx_clip_id)
			if not c.is_empty():
				clip_drag_started.emit(_ctx_clip_id)
				var nb := int(c.get("beat", 0)) + 1
				c["beat"] = nb
				current_beat = nb
				_update_min_size()
				playhead_changed.emit(nb)
				clip_modified.emit(_ctx_clip_id)
				queue_redraw()
		4:
			clip_delete_requested.emit(_ctx_clip_id)
		10:
			empty_cell_double_clicked.emit(_ctx_track_id, _ctx_beat)
		11:
			clip_dropped.emit({"kind": "say"}, TimelineData.find_default_track_for_kind(sequence_data, "say"), _ctx_beat)
		12:
			clip_dropped.emit({"kind": "show_char"}, TimelineData.find_default_track_for_kind(sequence_data, "show_char"), _ctx_beat)
		13:
			clip_dropped.emit({"kind": "scene"}, TimelineData.find_default_track_for_kind(sequence_data, "scene"), _ctx_beat)
		14:
			clip_dropped.emit({"kind": "choice"}, TimelineData.find_default_track_for_kind(sequence_data, "choice"), _ctx_beat)
		20:
			insert_beat_requested.emit(_ctx_beat)
		21:
			remove_beat_requested.emit(_ctx_beat)


func _can_drop_data(at_position: Vector2, data: Variant) -> bool:
	if not (data is Dictionary) or not data.has("kind"):
		_clear_drop_preview()
		return false
	if at_position.x < HEADER_WIDTH or at_position.y < RULER_HEIGHT:
		_clear_drop_preview()
		return false
	var ti := _track_index_at_y(at_position.y)
	var b := _beat_at_x(at_position.x)
	if ti < 0:
		_clear_drop_preview()
		return false
	_drop_preview_track = ti
	_drop_preview_beat = b
	queue_redraw()
	return true


func _drop_data(at_position: Vector2, data: Variant) -> void:
	var tid := _track_id_at_y(at_position.y)
	var b := _beat_at_x(at_position.x)
	_clear_drop_preview()
	if not tid.is_empty() and data is Dictionary:
		clip_dropped.emit(data, tid, b)


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END:
		_clear_drop_preview()


func _clear_drop_preview() -> void:
	if _drop_preview_track != -1 or _drop_preview_beat != -1:
		_drop_preview_track = -1
		_drop_preview_beat = -1
		queue_redraw()


func _scrub_to_x(mx: float) -> void:
	var b := _beat_at_x(mx)
	playhead_pos = float(b)
	if b != current_beat:
		current_beat = b
		playhead_changed.emit(current_beat)
	queue_redraw()


func _beat_at_x(mx: float) -> int:
	return maxi(0, int((mx - HEADER_WIDTH) / beat_width))


func _track_index_at_y(my: float) -> int:
	for i in range(_track_y_starts.size()):
		if my >= _track_y_starts[i] and my < _track_y_starts[i] + _track_heights[i]:
			return i
	return -1


func _track_id_at_y(my: float) -> String:
	var idx := _track_index_at_y(my)
	if idx < 0:
		return ""
	var tracks: Array = sequence_data.get("tracks", [])
	return String(tracks[idx].get("id", ""))


func _hit_test_clip(pos: Vector2) -> String:
	var ids := _clip_rects.keys()
	for i in range(ids.size() - 1, -1, -1):
		var cid: String = ids[i]
		var r: Rect2 = _clip_rects[cid]
		if r.has_point(pos):
			return cid
	return ""


func _find_clip(cid: String) -> Dictionary:
	for c in sequence_data.get("clips", []):
		if String(c.get("id", "")) == cid:
			return c
	return {}
