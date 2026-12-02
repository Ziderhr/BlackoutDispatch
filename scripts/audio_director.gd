extends Node
class_name AudioDirector
## Controlador centralizado de mezcla dinámica BD-024:
## - Ambiente subterráneo y radio de proximidad contextual.
## - Ducking suave durante transmisiones de Dispatch (y preparado para voces futuras) y cacería.
## - Limpieza determinista al reiniciar o cerrar sesión (sin fugas de buses ni tweens).

const AMB_STREAM: AudioStream = preload("res://assets/audio/bd024/ambience/AMB_Grid_Base_Dark.ogg")
const RADIO_STREAM: AudioStream = preload("res://assets/audio/bd024/radio/SFX_Radio_Static_Prox.ogg")

const AMB_BASE_DB := -4.0
const RADIO_CALM_DB := -12.5
const RADIO_NEAR_DB := -8.5
const RADIO_SILENT_DB := -80.0
const RADIO_RANGE := 18.0
const MIN_MIX_SETTLE_TIME := 0.08

const DOOR_AREA_MASK := 1 << 7
const RELAY_AREA_MASK := 1 << 8
const PROP_AREA_MASK := 1 << 9
const DRY_BUSES := {
	DOOR_AREA_MASK: &"DoorSFX",
	RELAY_AREA_MASK: &"Entity_Relay",
	PROP_AREA_MASK: &"Props_World",
}
const REVERB_ZONES := [
	[&"ReverbYard", Vector3(0.0, 2.0, 11.5), Vector3(20.0, 4.5, 13.0), 0.06, 0.2],
	[&"ReverbInterior", Vector3(2.5, 2.0, -4.1), Vector3(19.0, 4.5, 18.2), 0.24, 0.35],
	[&"ReverbGenerator", Vector3(5.25, 2.0, -15.85), Vector3(7.5, 4.5, 5.3), 0.36, 0.45],
]
const DISPATCH_DUCK_RADIO_DB := -8.5
const DISPATCH_DUCK_AMB_DB := -4.5
const CHASE_DUCK_AMB_DB := -3.0

var _amb_player: AudioStreamPlayer
var _radio_player: AudioStreamPlayer
var _dispatch_player: AudioStreamPlayer
var _session_active: bool = false
var _dispatch_duck_weight: float = 0.0
var _chase_duck_weight: float = 0.0
var _dispatch_timer: Timer
var _dispatch_tween: Tween
var _radio_gain := 0.0
var _loop_start_usec := 0
var reverb_zones := REVERB_ZONES
var _listener_zone := -2
var _reverb_areas: Array[Array] = []

@onready var _entity := get_node_or_null("../Entity") as Entity

func _ready() -> void:
	_build_reverb_zones()
	set_process(false)
	_amb_player = AudioStreamPlayer.new()
	_amb_player.name = "GridAmbiencePlayer"
	_amb_player.bus = &"Ambient_Layer"
	_amb_player.stream = AMB_STREAM
	_amb_player.volume_db = AMB_BASE_DB
	add_child(_amb_player)

	_radio_player = AudioStreamPlayer.new()
	_radio_player.name = "RadioStaticPlayer"
	_radio_player.bus = &"Radio_Static"
	_radio_player.stream = RADIO_STREAM
	_radio_player.volume_db = RADIO_SILENT_DB
	add_child(_radio_player)

	_dispatch_player = AudioStreamPlayer.new()
	_dispatch_player.name = "DispatchVoicePlayer"
	_dispatch_player.bus = &"Dispatch"
	add_child(_dispatch_player)

	_dispatch_timer = Timer.new()
	_dispatch_timer.name = "DispatchDuckTimer"
	_dispatch_timer.one_shot = true
	_dispatch_timer.timeout.connect(_release_dispatch_duck)
	add_child(_dispatch_timer)

func _build_reverb_zones() -> void:
	for zone: Array in reverb_zones:
		var box := BoxShape3D.new()
		box.size = zone[2]
		var areas: Array[Area3D] = []
		for layer: int in DRY_BUSES:
			# Godot only retains the dry feed inside a reverb area when
			# that area also provides a dry bus override.
			var area := Area3D.new()
			area.name = "%s_%s" % [zone[0], DRY_BUSES[layer]]
			area.position = zone[1]
			area.collision_layer = layer
			area.collision_mask = 0
			area.monitoring = false
			area.audio_bus_override = true
			area.audio_bus_name = DRY_BUSES[layer]
			area.reverb_bus_enabled = true
			area.reverb_bus_name = &"RoomReverb"
			var shape := CollisionShape3D.new()
			shape.shape = box
			area.add_child(shape)
			add_child(area)
			areas.append(area)
		_reverb_areas.append(areas)
	_update_listener_reverb(null)

func _update_listener_reverb(camera: Camera3D) -> void:
	var listener_zone := -1
	if camera:
		var listener_pos := (get_parent() as Node3D).to_local(camera.global_position)
		for i in reverb_zones.size():
			var zone: Array = reverb_zones[i]
			var size: Vector3 = zone[2]
			if AABB(zone[1] - size * 0.5, size).has_point(listener_pos):
				listener_zone = i
				break
	if listener_zone == _listener_zone:
		return
	_listener_zone = listener_zone
	var listener: Array = reverb_zones[maxi(listener_zone, 0)]
	for i in _reverb_areas.size():
		var source: Array = reverb_zones[i]
		for area: Area3D in _reverb_areas[i]:
			area.reverb_bus_amount = minf(source[3], listener[3])
			area.reverb_bus_uniformity = listener[4]

func _exit_tree() -> void:
	stop_session_audio()

func start_session_audio() -> void:
	if _session_active:
		return
	_session_active = true
	set_process(true)
	_dispatch_duck_weight = 0.0
	_chase_duck_weight = 0.0
	_radio_gain = 0.0
	_apply_bus_ducks()
	# A retry or a new session can be cancelled before the next audio
	# update. Let the previous Ogg playback retire before allocating more.
	_loop_start_usec = Time.get_ticks_usec() + roundi(_mix_settle_time() * 1000000.0)
	_radio_player.volume_db = RADIO_SILENT_DB

func stop_session_audio() -> void:
	_session_active = false
	set_process(false)
	_loop_start_usec = 0
	_radio_gain = 0.0
	if _dispatch_timer and not _dispatch_timer.is_queued_for_deletion():
		_dispatch_timer.stop()
	if _dispatch_tween and _dispatch_tween.is_valid():
		_dispatch_tween.kill()
		_dispatch_tween = null
	_dispatch_duck_weight = 0.0
	_chase_duck_weight = 0.0
	_apply_bus_ducks()
	if _amb_player:
		_amb_player.stop()
	if _radio_player:
		_radio_player.stop()
	if _dispatch_player:
		_dispatch_player.stop()
		_dispatch_player.stream = null

static func wait_for_playback_release(tree: SceneTree) -> void:
	# stop() hands the playback back to the mixer asynchronously.
	await tree.create_timer(_mix_settle_time(), true, false, true).timeout

static func _mix_settle_time() -> float:
	return maxf(MIN_MIX_SETTLE_TIME, 2.0 * AudioServer.get_output_latency())

func is_session_audio_active() -> bool:
	return _session_active

func trigger_dispatch_duck(duration: float = 3.2) -> void:
	if not _session_active or not is_inside_tree():
		return
	if _dispatch_tween and _dispatch_tween.is_valid():
		_dispatch_tween.kill()
	_dispatch_tween = create_tween()
	_dispatch_tween.tween_method(_set_dispatch_weight, _dispatch_duck_weight, 1.0, 0.22)
	_dispatch_timer.start(maxf(duration, 0.5))

func play_dispatch_voice(voice_stream: AudioStream, vol_db: float = 0.0) -> void:
	if not _session_active or voice_stream == null or _dispatch_player == null:
		return
	_dispatch_player.stream = voice_stream
	_dispatch_player.volume_db = vol_db
	_dispatch_player.play()
	var dur := maxf(voice_stream.get_length(), 1.5)
	trigger_dispatch_duck(dur + 0.35)

func _release_dispatch_duck() -> void:
	if not is_inside_tree():
		return
	if _dispatch_tween and _dispatch_tween.is_valid():
		_dispatch_tween.kill()
	_dispatch_tween = create_tween()
	_dispatch_tween.tween_method(_set_dispatch_weight, _dispatch_duck_weight, 0.0, 0.55)

func _set_dispatch_weight(w: float) -> void:
	_dispatch_duck_weight = clampf(w, 0.0, 1.0)
	_apply_bus_ducks()

func _process(delta: float) -> void:
	if _loop_start_usec != 0 and Time.get_ticks_usec() >= _loop_start_usec:
		_loop_start_usec = 0
		_amb_player.play()
		# Keep radio phase when going in and out of proximity.
		_radio_player.play()
	var cam := get_viewport().get_camera_3d()
	_update_listener_reverb(cam)
	var radio_gain := 0.0
	var near_factor := 0.0
	var hunting_factor := 0.0
	if is_instance_valid(_entity) and _entity.visible:
		if cam:
			var dist := cam.global_position.distance_to(_entity.global_position + Vector3(0.0, 1.2, 0.0))
			near_factor = clampf(1.0 - (dist - 4.0) / (RADIO_RANGE - 4.0), 0.0, 1.0)
			radio_gain = db_to_linear(lerpf(RADIO_CALM_DB, RADIO_NEAR_DB, near_factor)) * smoothstep(0.0, 0.3, near_factor)
		if _entity._state == Entity.STATE_CHASE or _entity._state == Entity.STATE_ATTACK:
			hunting_factor = clampf(0.45 + 0.55 * near_factor, 0.0, 1.0)

	_chase_duck_weight = lerpf(_chase_duck_weight, hunting_factor, clampf(delta * 2.5, 0.0, 1.0))
	_radio_gain = lerpf(_radio_gain, radio_gain, 1.0 - exp(-delta * 8.0))
	_radio_player.volume_db = linear_to_db(maxf(_radio_gain, db_to_linear(RADIO_SILENT_DB)))
	_apply_bus_ducks()

func _apply_bus_ducks() -> void:
	var amb_idx := AudioServer.get_bus_index("Ambient_Layer")
	if amb_idx >= 0:
		var amb_drop := DISPATCH_DUCK_AMB_DB * _dispatch_duck_weight + CHASE_DUCK_AMB_DB * _chase_duck_weight
		AudioServer.set_bus_volume_db(amb_idx, amb_drop)
	var rad_idx := AudioServer.get_bus_index("Radio_Static")
	if rad_idx >= 0:
		AudioServer.set_bus_volume_db(rad_idx, DISPATCH_DUCK_RADIO_DB * _dispatch_duck_weight)

func get_debug_state() -> Dictionary:
	return {
		"session_active": _session_active,
		"amb_playing": _amb_player != null and _amb_player.playing,
		"radio_gain": _radio_gain,
		"listener_zone": _listener_zone,
		"radio_playing": _radio_player != null and _radio_player.playing,
		"dispatch_duck_weight": _dispatch_duck_weight,
		"chase_duck_weight": _chase_duck_weight,
	}
