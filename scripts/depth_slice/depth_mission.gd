extends "res://scripts/vertical_slice/slice_mission.gd"

signal field_state_changed
signal played_action(action: String)

var aux_channel := 0
var map_found := false
var exit_sealed := false

func read_map() -> void:
	map_found = true
	field_state_changed.emit()
	played_action.emit("map")

func cycle_channel() -> void:
	aux_channel = 2 if aux_channel == 1 else 1
	field_state_changed.emit()
	played_action.emit("aux_%d" % aux_channel)

func toggle_seal() -> void:
	exit_sealed = not exit_sealed
	played_action.emit("seal" if exit_sealed else "unseal")

func capture_checkpoint() -> Dictionary:
	var snapshot := super.capture_checkpoint()
	snapshot["field_map"] = map_found
	snapshot["exit_sealed"] = exit_sealed
	snapshot["aux_channel"] = aux_channel
	return snapshot

func restore_checkpoint(snapshot: Dictionary) -> void:
	map_found = snapshot.get("field_map", false) == true
	exit_sealed = snapshot.get("exit_sealed", false) == true and snapshot.breakers.has("b02")
	var saved: Variant = snapshot.get("aux_channel", 0)
	aux_channel = clampi(int(saved), 0, 2) if saved is float or saved is int else 0
	super.restore_checkpoint(snapshot)
	field_state_changed.emit()

func reset_local_state() -> void:
	aux_channel = 0
	map_found = false
	exit_sealed = false
	super.reset_local_state()
	field_state_changed.emit()
