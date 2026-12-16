class_name SceneGraph
extends RefCounted
## Analyzes a Vin Studio timeline project to build a directed scene flow graph:
## jump edges, choice branches, script hook indicators, BFS reachability from start_sequence,
## ending detection, broken/missing target detection, and layered auto-layout coordinates.


static func analyze(project: Dictionary) -> Dictionary:
	var seqs: Dictionary = project.get("sequences", {})
	var start_seq := String(project.get("start_sequence", ""))
	if not seqs.has(start_seq) and not seqs.is_empty():
		start_seq = String(seqs.keys()[0])

	var nodes: Dictionary = {}
	var edges: Array[Dictionary] = []
	var missing_set: Dictionary = {} # target_name -> true
	var missing_incoming: Dictionary = {} # target_name -> Array[Dictionary]

	# 1. Inspect every scene node & extract outgoing edges
	for raw_name in seqs.keys():
		var sname := String(raw_name)
		var seq: Dictionary = seqs[raw_name]
		var clips: Array = seq.get("clips", [])

		var dlg_count := 0
		var choice_count := 0
		var max_end_sec := 0.0
		var first_bg := ""
		var script_hooks: Array[String] = []
		var outgoing: Array[Dictionary] = []

		# Sort clips by beat so outgoing edges appear in story order
		var sorted_clips := clips.duplicate()
		sorted_clips.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return int(a.get("beat", 0)) < int(b.get("beat", 0))
		)

		for c in sorted_clips:
			var kind := String(c.get("kind", ""))
			var beat := int(c.get("beat", 0))
			var cid := String(c.get("id", ""))
			var p: Dictionary = c.get("params", {})
			var end_sec := TimelineData.get_clip_end_sec(c)
			if end_sec > max_end_sec:
				max_end_sec = end_sec

			match kind:
				"say", "narrator":
					dlg_count += 1
				"scene":
					if first_bg.is_empty():
						first_bg = String(p.get("background", ""))
				"jump":
					var target := String(p.get("target", "")).strip_edges()
					if not target.is_empty():
						var is_broken := not seqs.has(target)
						var edge := {
							"from": sname,
							"to": target,
							"kind": "jump",
							"label": "Jump",
							"clip_id": cid,
							"beat": beat,
							"option_index": -1,
							"broken": is_broken,
							"is_back_edge": false,
						}
						outgoing.append(edge)
						edges.append(edge)
						if is_broken:
							missing_set[target] = true
				"choice":
					choice_count += 1
					var opts: Array = p.get("options", [])
					for oi in range(opts.size()):
						var opt = opts[oi]
						if not (opt is Dictionary):
							continue
						var target := String(opt.get("target", "")).strip_edges()
						if target.is_empty():
							continue
						var lbl := String(opt.get("label", "Option %d" % (oi + 1))).strip_edges()
						var is_broken := not seqs.has(target)
						var edge := {
							"from": sname,
							"to": target,
							"kind": "choice",
							"label": lbl,
							"clip_id": cid,
							"beat": beat,
							"option_index": oi,
							"broken": is_broken,
							"is_back_edge": false,
						}
						outgoing.append(edge)
						edges.append(edge)
						if is_broken:
							missing_set[target] = true
				"call_script":
					var m := String(p.get("method", "")).strip_edges()
					if not m.is_empty() and not script_hooks.has(m):
						script_hooks.append(m)

		nodes[sname] = {
			"name": sname,
			"is_start": sname == start_seq,
			"clip_count": clips.size(),
			"dialogue_count": dlg_count,
			"choice_count": choice_count,
			"duration_sec": max_end_sec,
			"background": first_bg,
			"has_script_hooks": not script_hooks.is_empty(),
			"script_hooks": script_hooks,
			"outgoing": outgoing,
			"incoming": [],
			"reachable": false,
			"depth": -1,
			"is_ending": false,
			"has_broken_link": false,
		}

	# 2. Populate incoming edges & broken-link flags
	var broken_count := 0
	for e in edges:
		var from_name := String(e["from"])
		var to_name := String(e["to"])
		if bool(e["broken"]):
			broken_count += 1
			nodes[from_name]["has_broken_link"] = true
			if not missing_incoming.has(to_name):
				missing_incoming[to_name] = []
			(missing_incoming[to_name] as Array).append(e)
		elif nodes.has(to_name):
			(nodes[to_name]["incoming"] as Array).append(e)

	# 3. BFS reachability & depth layers from start_sequence
	if not start_seq.is_empty() and nodes.has(start_seq):
		var queue: Array[String] = [start_seq]
		nodes[start_seq]["reachable"] = true
		nodes[start_seq]["depth"] = 0
		var head := 0
		while head < queue.size():
			var cur := queue[head]
			head += 1
			var cur_depth: int = int(nodes[cur]["depth"])
			for e in nodes[cur]["outgoing"]:
				if bool(e["broken"]):
					continue
				var nxt := String(e["to"])
				if nodes.has(nxt) and not bool(nodes[nxt]["reachable"]):
					nodes[nxt]["reachable"] = true
					nodes[nxt]["depth"] = cur_depth + 1
					queue.append(nxt)

	# 4. Mark back-edges (loops / jumps to same or earlier column) and parallel edge offsets
	var pair_groups: Dictionary = {} # "from->to" -> Array[Dictionary]
	for e in edges:
		var fn := String(e["from"])
		var tn := String(e["to"])
		if not bool(e["broken"]) and nodes.has(fn) and nodes.has(tn):
			var fd := int(nodes[fn]["depth"])
			var td := int(nodes[tn]["depth"])
			if fn == tn or (fd >= 0 and td >= 0 and td <= fd):
				e["is_back_edge"] = true
		var key := "%s->%s" % [fn, tn]
		if not pair_groups.has(key):
			pair_groups[key] = []
		(pair_groups[key] as Array).append(e)

	for group in pair_groups.values():
		var arr: Array = group
		var cnt := arr.size()
		for i in range(cnt):
			arr[i]["parallel_index"] = i
			arr[i]["parallel_count"] = cnt

	# 5. Summary counts & endings
	var reachable_count := 0
	var unreachable_count := 0
	var ending_count := 0
	for sname in nodes.keys():
		var nd: Dictionary = nodes[sname]
		if bool(nd["reachable"]):
			reachable_count += 1
		else:
			unreachable_count += 1
		var valid_out := 0
		for e in nd["outgoing"]:
			if not bool(e["broken"]):
				valid_out += 1
		var is_end := (valid_out == 0 and not bool(nd["has_script_hooks"]))
		nd["is_ending"] = is_end
		if is_end:
			ending_count += 1

	var missing_targets: Array[String] = []
	for mt in missing_set.keys():
		missing_targets.append(String(mt))
	missing_targets.sort()

	return {
		"start_sequence": start_seq,
		"nodes": nodes,
		"edges": edges,
		"missing_targets": missing_targets,
		"missing_incoming": missing_incoming,
		"total_scenes": nodes.size(),
		"reachable_count": reachable_count,
		"unreachable_count": unreachable_count,
		"ending_count": ending_count,
		"broken_link_count": broken_count,
	}


static func compute_auto_layout(graph: Dictionary, node_size: Vector2 = Vector2(216.0, 92.0)) -> Dictionary:
	var positions: Dictionary = {} # scene_name (or "missing:<name>") -> Vector2
	var nodes: Dictionary = graph.get("nodes", {})
	var col_gap := node_size.x + 128.0
	var row_gap := node_size.y + 44.0

	var columns: Dictionary = {} # depth -> Array[String]
	var unreachable: Array[String] = []
	var max_depth := 0

	for sname in nodes.keys():
		var nd: Dictionary = nodes[sname]
		var d := int(nd.get("depth", -1))
		if d < 0:
			unreachable.append(String(sname))
		else:
			if not columns.has(d):
				columns[d] = []
			(columns[d] as Array).append(String(sname))
			if d > max_depth:
				max_depth = d

	# Place reachable columns left-to-right, using parent barycenter Y to minimize edge crossings
	var max_bottom_y := 80.0
	for d in range(max_depth + 1):
		if not columns.has(d):
			continue
		var col: Array = columns[d]
		if d > 0:
			col.sort_custom(func(a: String, b: String) -> bool:
				var ya := _parent_barycenter_y(nodes[a], positions)
				var yb := _parent_barycenter_y(nodes[b], positions)
				if is_equal_approx(ya, yb):
					return a < b
				return ya < yb
			)
		var total_h := float(col.size()) * node_size.y + float(maxi(0, col.size() - 1)) * (row_gap - node_size.y)
		var start_y := 80.0 - total_h * 0.5 + 160.0
		if start_y < 48.0:
			start_y = 48.0
		for idx in range(col.size()):
			var name_str := String(col[idx])
			var pos := Vector2(64.0 + float(d) * col_gap, start_y + float(idx) * row_gap)
			positions[name_str] = pos
			max_bottom_y = maxf(max_bottom_y, pos.y + node_size.y)

	# Place missing ghost target nodes one column to the right of their referencing scenes
	var missing_targets: Array = graph.get("missing_targets", [])
	var missing_incoming: Dictionary = graph.get("missing_incoming", {})
	var ghost_col_counts: Dictionary = {}
	for raw_mt in missing_targets:
		var mt := String(raw_mt)
		var best_col := max_depth + 1
		var avg_y := 120.0
		var inc: Array = missing_incoming.get(mt, [])
		if not inc.is_empty():
			var sum_y := 0.0
			var cnt := 0
			var src_depth := 0
			for e in inc:
				var fn := String(e.get("from", ""))
				if nodes.has(fn):
					var fd := int(nodes[fn].get("depth", 0))
					if fd >= 0:
						src_depth = maxi(src_depth, fd)
				if positions.has(fn):
					sum_y += (positions[fn] as Vector2).y
					cnt += 1
			best_col = src_depth + 1
			if cnt > 0:
				avg_y = sum_y / float(cnt)
		var slot := int(ghost_col_counts.get(best_col, 0))
		ghost_col_counts[best_col] = slot + 1
		var gpos := Vector2(64.0 + float(best_col) * col_gap, avg_y + float(slot) * row_gap)
		positions["missing:" + mt] = gpos
		max_bottom_y = maxf(max_bottom_y, gpos.y + node_size.y)

	# Place unreachable scenes neatly in a bottom band
	unreachable.sort()
	if not unreachable.is_empty():
		var band_y := max_bottom_y + 96.0
		for i in range(unreachable.size()):
			positions[unreachable[i]] = Vector2(64.0 + float(i) * (node_size.x + 56.0), band_y)

	return positions


static func _parent_barycenter_y(node_info: Dictionary, positions: Dictionary) -> float:
	var inc: Array = node_info.get("incoming", [])
	var sum := 0.0
	var cnt := 0
	for e in inc:
		var fn := String(e.get("from", ""))
		if positions.has(fn):
			sum += (positions[fn] as Vector2).y
			cnt += 1
	return (sum / float(cnt)) if cnt > 0 else 99999.0


static func rename_scene_references(project: Dictionary, old_name: String, new_name: String) -> int:
	var updated := 0
	if String(project.get("start_sequence", "")) == old_name:
		project["start_sequence"] = new_name
		updated += 1
	var seqs: Dictionary = project.get("sequences", {})
	for seq in seqs.values():
		if not (seq is Dictionary):
			continue
		for c in seq.get("clips", []):
			var kind := String(c.get("kind", ""))
			var p: Dictionary = c.get("params", {})
			if kind == "jump" and String(p.get("target", "")) == old_name:
				p["target"] = new_name
				updated += 1
			elif kind == "choice":
				for opt in p.get("options", []):
					if opt is Dictionary and String(opt.get("target", "")) == old_name:
						opt["target"] = new_name
						updated += 1
	var layout = project.get("graph_layout", null)
	if layout is Dictionary and (layout as Dictionary).has(old_name):
		layout[new_name] = layout[old_name]
		layout.erase(old_name)
	return updated
