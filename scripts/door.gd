extends Interactable
## Network-synchronized hinged door.
## Clients request an interaction; the server validates and broadcasts the new
## state so every peer animates the door identically.

@export var open_angle: float = 95.0
@export var tween_time: float = 0.45

var _is_open: bool = false
var _hinge: Node3D
var _tween: Tween

func _ready() -> void:
	_hinge = get_node_or_null("Hinge") as Node3D

func get_interaction_text() -> String:
	return "[E] Cerrar puerta" if _is_open else "[E] Abrir puerta"

## Called by the local player. Any peer may request; only the server acts.
@rpc("any_peer", "call_local", "reliable")
func request_interact(peer_id: int) -> void:
	if not multiplayer.is_server():
		return
	if not _is_valid_interactor(peer_id):
		return
	_apply_state.rpc(not _is_open, peer_id)

## Server-authoritative broadcast: runs locally on the server and on every client.
@rpc("authority", "call_local", "reliable")
func _apply_state(open: bool, peer_id: int) -> void:
	_is_open = open
	interact(peer_id)

## Interface: animate to the current state.
func interact(_peer_id: int) -> void:
	if _hinge == null:
		_hinge = get_node_or_null("Hinge") as Node3D
	if _hinge == null:
		return
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	_tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	var target_angle := deg_to_rad(open_angle) if _is_open else 0.0
	_tween.tween_property(_hinge, "rotation:y", target_angle, tween_time)
