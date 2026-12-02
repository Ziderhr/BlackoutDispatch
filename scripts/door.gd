extends Interactable
class_name Door
## Network-synchronized hinged door.
## Clients request an interaction; the server validates and broadcasts the new
## state so every peer animates and spatializes the door identically.

# The legacy collision closes the doorway instead of tracking the whole leaf.
# Switch it when the 1 m aperture clears an approximately 0.8 m capsule.
signal passage_changed(passable: bool)

const PASSABLE_ANGLE := PI * 0.43

@export var persistent_id := ""
@export var open_angle: float = 95.0
@export var tween_time: float = 0.45
@export var open_tween_time: float = 0.65
@export var close_tween_time: float = 1.05

var _is_open: bool = false
var _hinge: Node3D
var _tween: Tween
var _collision_cleared := false
var _last_sound_state: int = -1
var _last_sound_msec: int = -1000
var _last_server_toggle_msec: int = -1000
@onready var _door_sound: OccludedAudioPlayer3D = get_node_or_null("DoorSound") as OccludedAudioPlayer3D
@onready var _close_sound: OccludedAudioPlayer3D = get_node_or_null("DoorCloseSound") as OccludedAudioPlayer3D
@onready var _collision_shape: CollisionShape3D = get_node_or_null("Collision") as CollisionShape3D

func _ready() -> void:
	add_to_group("doors")
	_hinge = get_node_or_null("Hinge") as Node3D

func get_interaction_text() -> String:
	return TranslationServer.translate("hud.prompt_door_close" if _is_open else "hud.prompt_door_open")

func allows_opening() -> bool:
	return true

func is_open() -> bool:
	return _is_open

func is_passable() -> bool:
	return _collision_cleared

## Called by the local player. Any peer may request; only the server acts.
@rpc("any_peer", "call_local", "reliable")
func request_interact(peer_id: int) -> void:
	if not multiplayer.is_server():
		return
	if not _request_matches_sender(peer_id):
		return
	if not _is_valid_interactor(peer_id):
		return
	var now_msec := Time.get_ticks_msec()
	if (now_msec - _last_server_toggle_msec) < 150:
		return
	_last_server_toggle_msec = now_msec
	_apply_state.rpc(not _is_open, peer_id)
	var noise_system := get_node_or_null("/root/NoiseSystem")
	if noise_system:
		noise_system.emit_noise(peer_id, global_position, 8.0, 0.8)

## Server-authoritative broadcast: runs locally on the server and on every client.
@rpc("authority", "call_local", "reliable")
func _apply_state(open: bool, peer_id: int) -> void:
	if _is_open == open:
		return
	_is_open = open
	interact(peer_id)

@rpc("authority", "call_local", "reliable")
func sync_initial_state(open: bool) -> void:
	_is_open = open
	_stop_door_sounds()
	_last_sound_state = -1
	if _hinge == null:
		_hinge = get_node_or_null("Hinge") as Node3D
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_set_hinge_angle(deg_to_rad(open_angle) if _is_open else 0.0)

## Interface: animate to the current state and play synchronized open/close 3D sound.
func interact(_peer_id: int) -> void:
	if _hinge == null:
		_hinge = get_node_or_null("Hinge") as Node3D
	if _hinge == null:
		return
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_play_door_transition_sound(_is_open)
	_tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	var duration: float = open_tween_time if _is_open else close_tween_time
	if duration <= 0.0:
		duration = tween_time
	if _is_open:
		_tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	else:
		# Aceleración progresiva al cerrar para empatar visualmente con el golpe de cierre real
		_tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	var target_angle := deg_to_rad(open_angle) if _is_open else 0.0
	_tween.tween_method(_set_hinge_angle, _hinge.rotation.y, target_angle, duration)

func _set_hinge_angle(angle: float) -> void:
	if _hinge:
		_hinge.rotation.y = angle
	var clearance_angle := minf(PASSABLE_ANGLE, absf(deg_to_rad(open_angle)))
	var cleared := clearance_angle > 0.0 and absf(angle) >= clearance_angle - 0.0001
	if _collision_shape and cleared != _collision_cleared:
		_collision_cleared = cleared
		_collision_shape.set_deferred("disabled", cleared)
		passage_changed.emit(cleared)

func _stop_door_sounds() -> void:
	if _door_sound and _door_sound.playing:
		_door_sound.stop_occluded()
	if _close_sound and _close_sound.playing:
		_close_sound.stop_occluded()

func _play_door_transition_sound(opening: bool) -> void:
	var target_state := 1 if opening else 0
	var now_msec := Time.get_ticks_msec()
	if _last_sound_state == target_state and (now_msec - _last_sound_msec) < 80:
		return
	_last_sound_state = target_state
	_last_sound_msec = now_msec
	if opening:
		if _close_sound and _close_sound.playing:
			_close_sound.stop_occluded()
		if _door_sound:
			_door_sound.play_occluded()
	else:
		if _door_sound and _door_sound.playing:
			_door_sound.stop_occluded()
		if _close_sound:
			_close_sound.play_occluded()
		elif _door_sound:
			_door_sound.play_occluded()
