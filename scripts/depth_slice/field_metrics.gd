extends Node

var destination := ""
var _stream: FileAccess
var _player: CharacterBody3D
var _started := 0
var _walked := 0.0
var _exploring := 0.0
var _encounter := 0.0
var _pursuit_s := 0.0
var _map_time := 0.0
var _inspection_s := 0.0
var _distance := 0.0
var _previous := Vector3.ZERO
var _last_phase := -1
var _sample_delay := 0.0

func _ready() -> void:
	set_physics_process(false)
	var mission := $"../GameManager"
	mission.played_action.connect(record_action)
	mission.round_ended.connect(func() -> void: finish("victory" if mission.victory else "defeat"))

func begin(player: CharacterBody3D, checkpoint: String) -> void:
	_stream = FileAccess.open(destination, FileAccess.WRITE_READ if not FileAccess.file_exists(destination) else FileAccess.READ_WRITE)
	if _stream == null:
		return
	_stream.seek_end()
	_player = player
	_started = Time.get_ticks_msec()
	_walked = 0.0
	_exploring = 0.0
	_encounter = 0.0
	_pursuit_s = 0.0
	_map_time = 0.0
	_inspection_s = 0.0
	_distance = 0.0
	_previous = player.position
	_last_phase = -1
	_sample_delay = 0.0
	_event({"type": "begin", "checkpoint": checkpoint})
	set_physics_process(true)

func record_action(action: String) -> void:
	_event({"type": "interaction", "action": action})

func _physics_process(delta: float) -> void:
	var world := get_parent()
	var phase: int = world.get_node("PacingDirector").phase
	var step := Vector2(_player.position.x - _previous.x, _player.position.z - _previous.z).length()
	_previous = _player.position
	if step < 2.0:
		_distance += step
		if step > 0.02:
			_walked += delta
	if phase != _last_phase:
		_event({"type": "phase", "name": PacingDirector.Phase.keys()[phase]})
		_last_phase = phase
	if phase == PacingDirector.Phase.HUNTING or phase == PacingDirector.Phase.STALKING:
		_encounter += delta
	var relay := world.get_node("Entity") as Entity
	if relay.visible and relay._state in [Entity.STATE_CHASE, Entity.STATE_ATTACK]:
		_pursuit_s += delta
	if world._map.visible:
		_map_time += delta
	if not _player._is_ui_blocking_gameplay():
		if world.get_node("GameManager").breakers_activated < 2:
			_exploring += delta
		if step < 0.015 and _player._current_interactable:
			_inspection_s += delta
	_sample_delay -= delta
	if _sample_delay <= 0.0:
		_sample_delay = 0.25
		_event({"type": "position", "x": _player.position.x, "z": _player.position.z, "yaw": _player.rotation.y,
			"pitch": _player.head.rotation.x, "crouch": _player.crouched, "light": _player.flashlight.visible})

func finish(outcome: String) -> void:
	if _stream == null:
		return
	_event({"type": "end", "outcome": outcome, "meters": snappedf(_distance, 0.01),
		"movement_s": snappedf(_walked, 0.01), "pre_extraction_s": snappedf(_exploring, 0.01),
		"phase_exposure_s": snappedf(_encounter, 0.01), "pursuit_s": snappedf(_pursuit_s, 0.01), "inspection_s": snappedf(_inspection_s, 0.01), "map_s": snappedf(_map_time, 0.01)})
	_stream.close()
	_stream = null
	set_physics_process(false)

func _exit_tree() -> void:
	finish("tree_exit")

func _event(data: Dictionary) -> void:
	if _stream:
		data["s"] = (Time.get_ticks_msec() - _started) / 1000.0
		_stream.store_line(JSON.stringify(data))
		_stream.flush()
