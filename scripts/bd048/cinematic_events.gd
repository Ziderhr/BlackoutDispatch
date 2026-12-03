extends Node
## Presentation-only events. A listener may render a sequence, but the level
## remains the owner of power, gates, checkpoints and campaign flow.

signal triggered(event_id: StringName, context: Dictionary)
signal cancelled

var _seen: Dictionary[StringName, bool] = {}
var _running := false

func begin(snapshot: Dictionary, fresh_start: bool) -> void:
	_seen.clear()
	_running = true
	_seen[&"arrival"] = not fresh_start
	_seen[&"b01.purge"] = snapshot.breakers.has("b01")
	_seen[&"b02.resonance"] = snapshot.breakers.has("b02")
	_seen[&"extraction.sealed"] = snapshot.get("exit_sealed", false)

func publish(event_id: StringName, context: Dictionary = {}) -> void:
	if not _running or _seen.get(event_id, false):
		return
	_seen[event_id] = true
	triggered.emit(event_id, context.duplicate(true))

func cancel() -> void:
	if _running:
		_running = false
		cancelled.emit()
