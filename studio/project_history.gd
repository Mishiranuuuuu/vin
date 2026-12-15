class_name ProjectHistory
extends RefCounted
## Self-contained Undo / Redo snapshot stack for Vin Studio projects.

var max_steps: int = 40
var _undo_stack: Array[Dictionary] = []
var _redo_stack: Array[Dictionary] = []


func _init(limit: int = 40) -> void:
	max_steps = maxi(1, limit)


func clear() -> void:
	_undo_stack.clear()
	_redo_stack.clear()


func can_undo() -> bool:
	return not _undo_stack.is_empty()


func can_redo() -> bool:
	return not _redo_stack.is_empty()


func push_snapshot(project: Dictionary, seq_name: String, beat: int, sel_id: String) -> void:
	_undo_stack.append(_make_snapshot(project, seq_name, beat, sel_id))
	if _undo_stack.size() > max_steps:
		_undo_stack.pop_front()
	_redo_stack.clear()


func undo(current_project: Dictionary, seq_name: String, beat: int, sel_id: String) -> Dictionary:
	if _undo_stack.is_empty():
		return {}
	_redo_stack.append(_make_snapshot(current_project, seq_name, beat, sel_id))
	return _undo_stack.pop_back()


func redo(current_project: Dictionary, seq_name: String, beat: int, sel_id: String) -> Dictionary:
	if _redo_stack.is_empty():
		return {}
	_undo_stack.append(_make_snapshot(current_project, seq_name, beat, sel_id))
	return _redo_stack.pop_back()


static func _make_snapshot(project: Dictionary, seq_name: String, beat: int, sel_id: String) -> Dictionary:
	return {
		"project": project.duplicate(true),
		"seq": seq_name,
		"beat": beat,
		"sel": sel_id,
	}
