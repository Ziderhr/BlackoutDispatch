extends "res://scripts/vertical_slice/slice_audio.gd"

const CONDUIT_TONE := preload("res://assets/audio/depth_slice/conduit_return.wav")

var conduit_position := Vector3(-4.1, 1.7, -7.55)
var route_pending := false
var _conduit_heard := false
var _conduit: OccludedAudioPlayer3D
var echo_clock := 0.0
var _relay_decor := 0.0

func _ready() -> void:
	super._ready()
	_conduit = OccludedAudioPlayer3D.new()
	_conduit.name = "ConduitReturn"
	_conduit.position = conduit_position
	_conduit.stream = CONDUIT_TONE
	_conduit.volume_db = -10.0
	_conduit.max_distance = 10.0
	_conduit.bus = &"Props_World"
	_conduit.area_mask = PROP_AREA_MASK
	add_child(_conduit)

func set_route_pending(active: bool) -> void:
	route_pending = active
	if not active:
		echo_clock = 0.0

func _process(delta: float) -> void:
	if route_pending:
		echo_clock = fmod(echo_clock + delta, 5.5)
		_relay_decor = -2.0 - 1.25 * cos(echo_clock * TAU / 5.5)
		if not _conduit_heard:
			var camera := get_viewport().get_camera_3d()
			if camera and camera.global_position.distance_to(_conduit.global_position) < 2.2:
				_conduit_heard = true
				_conduit.play_occluded()
	else:
		_relay_decor = move_toward(_relay_decor, 0.0, delta * 5.0)
	super._process(delta)

func _apply_bus_ducks() -> void:
	super._apply_bus_ducks()
	var index := AudioServer.get_bus_index("Ambient_Layer")
	if index >= 0:
		AudioServer.set_bus_volume_db(index, maxf(-18.0, AudioServer.get_bus_volume_db(index) + _relay_decor))

func stop_session_audio() -> void:
	route_pending = false
	_conduit_heard = false
	if is_instance_valid(_conduit):
		_conduit.stop_occluded()
	echo_clock = 0.0
	_relay_decor = 0.0
	super.stop_session_audio()
