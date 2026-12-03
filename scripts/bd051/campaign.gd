extends "res://scripts/campaign/campaign.gd"

const PROLOGUE := "bd051_intro"
const GRID := "grid_bd046"

var _arrival_line_pending := false

func _capture_checkpoint(world: Node) -> Dictionary:
	if _snapshot.chapter == PROLOGUE:
		return world.capture_checkpoint()
	return super._capture_checkpoint(world)

func finish_prologue(world: Node, skipped: bool) -> bool:
	if world != _world or _transitioning or _snapshot.get("chapter") != PROLOGUE:
		return false
	var completed: Array = _snapshot.completed.duplicate()
	completed.append(PROLOGUE)
	var arrival := _catalog[GRID].entry_state(_snapshot.records, completed)
	arrival["equipment"] = {"flashlight": true, "diagnostics": true}
	if not _save(arrival):
		return false
	_arrival_line_pending = not skipped
	# The Z0 checkpoint is committed before unloading the introduction.
	_load_chapter(arrival, true)
	return true

func return_from_intro(world: Node) -> void:
	if world == _world and not _transitioning:
		_return_to_title()

func _return_to_title() -> void:
	_load_chapter(_catalog[GRID].entry_state(), false, false)

func consume_arrival_line() -> bool:
	var pending := _arrival_line_pending
	_arrival_line_pending = false
	return pending
