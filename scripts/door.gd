extends Interactable
class_name Door
## Network-synchronized hinged door.
## Clients request an interaction; the server validates and broadcasts the new
## state so every peer animates the door identically.

@export var open_angle: float = 95.0
@export var tween_time: float = 0.45

var _is_open: bool = false
var _hinge: Node3D
var _tween: Tween
@onready var _door_sound: AudioStreamPlayer3D = get_node_or_null("DoorSound") as AudioStreamPlayer3D
@onready var _collision_shape: CollisionShape3D = get_node_or_null("Collision") as CollisionShape3D

func _ready() -> void:
	add_to_group("doors")
	_hinge = get_node_or_null("Hinge") as Node3D

func get_interaction_text() -> String:
	return TranslationServer.translate("hud.prompt_door_close" if _is_open else "hud.prompt_door_open")

func is_open() -> bool:
	return _is_open

## Called by the local player. Any peer may request; only the server acts.
@rpc("any_peer", "call_local", "reliable")
func request_interact(peer_id: int) -> void:
	if not multiplayer.is_server():
		return
	if not _request_matches_sender(peer_id):
		return
	if not _is_valid_interactor(peer_id):
		return
	_apply_state.rpc(not _is_open, peer_id)
	var noise_system := get_node_or_null("/root/NoiseSystem")
	if noise_system:
		noise_system.emit_noise(peer_id, global_position, 8.0, 0.8)

## Server-authoritative broadcast: runs locally on the server and on every client.
@rpc("authority", "call_local", "reliable")
func _apply_state(open: bool, peer_id: int) -> void:
	_is_open = open
	interact(peer_id)

@rpc("authority", "call_local", "reliable")
func sync_initial_state(open: bool) -> void:
	_is_open = open
	if _hinge == null:
		_hinge = get_node_or_null("Hinge") as Node3D
	if _tween != null and _tween.is_valid():
		_tween.kill()
	if _collision_shape:
		_collision_shape.set_deferred("disabled", _is_open)
	if _hinge:
		_hinge.rotation.y = deg_to_rad(open_angle) if _is_open else 0.0

## Interface: animate to the current state.
func interact(_peer_id: int) -> void:
	if _hinge == null:
		_hinge = get_node_or_null("Hinge") as Node3D
	if _hinge == null:
		return
	if _tween != null and _tween.is_valid():
		_tween.kill()
	if _door_sound:
		_door_sound.play()
	if _collision_shape:
		_collision_shape.set_deferred("disabled", _is_open)
	_tween = create_tween()
	_tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	var target_angle := deg_to_rad(open_angle) if _is_open else 0.0
	_tween.tween_property(_hinge, "rotation:y", target_angle, tween_time)
