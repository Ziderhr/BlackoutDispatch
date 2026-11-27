extends Interactable
class_name LightSwitch
## Network-synchronized light switch / breaker.
## Toggles a target Light3D for every peer at the same time.

@export var light_path: NodePath
@export var on_energy: float = 2.0
@export var off_energy: float = 0.0

var _is_on: bool = false
var _light: Light3D

func _ready() -> void:
	_resolve_light()

func _resolve_light() -> void:
	if _light != null:
		return
	if not light_path.is_empty():
		_light = get_node_or_null(light_path) as Light3D

func get_interaction_text() -> String:
	return "[E] Apagar luz" if _is_on else "[E] Encender luz"

## Called by the local player. Any peer may request; only the server acts.
@rpc("any_peer", "call_local", "reliable")
func request_interact(peer_id: int) -> void:
	if not multiplayer.is_server():
		return
	if not _is_valid_interactor(peer_id):
		return
	_apply_state.rpc(not _is_on, peer_id)

## Server-authoritative broadcast: runs locally on the server and on every client.
@rpc("authority", "call_local", "reliable")
func _apply_state(on: bool, peer_id: int) -> void:
	_is_on = on
	interact(peer_id)

## Interface: apply the current on/off state to the light.
func interact(_peer_id: int) -> void:
	_resolve_light()
	if _light == null:
		return
	_light.visible = _is_on
	_light.light_energy = on_energy if _is_on else off_energy