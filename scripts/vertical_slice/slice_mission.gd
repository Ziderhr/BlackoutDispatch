extends GameManager
## Provides one monotonically increasing revision for each actual restoration step.

signal power_updated(update: Dictionary)
var revision := 0
var session_epoch: int

func _ready() -> void:
	session_epoch = get_instance_id()
	super._ready()

func _handle_breaker_count(latest_breaker: LightSwitch) -> void:
	super._handle_breaker_count(latest_breaker)
	revision += 1
	_publish_power(true, latest_breaker)

func capture_checkpoint() -> Dictionary:
	var state := super.capture_checkpoint()
	state.power_revision = revision
	return state

func restore_checkpoint(snapshot: Dictionary) -> void:
	var saved_revision: Variant = snapshot.get("power_revision", 0)
	revision = clampi(int(saved_revision), 0, 1000000) if saved_revision is float or saved_revision is int else 0
	super.restore_checkpoint(snapshot)
	_publish_power(false, null)

func reset_local_state() -> void:
	revision = 0
	super.reset_local_state()
	_publish_power(false, null)

func _publish_power(live: bool, anchor: LightSwitch) -> void:
	var circuits: Array[String] = []
	for breaker in _powered_breakers:
		circuits.append(breaker.persistent_id)
	power_updated.emit({
		"chapter_id": get_parent().campaign_id,
		"session_epoch": session_epoch,
		"power_revision": revision,
		"circuits": circuits,
		"power_restored": extraction_enabled,
		"extraction_enabled": extraction_enabled,
		"anchor_id": anchor.persistent_id if anchor else "",
		"position": anchor.global_position if anchor else Vector3.ZERO,
		"ambient_state": "signal_restored" if extraction_enabled else ("route_armed" if circuits.size() == 1 else "isolated"),
		"live": live,
	})
