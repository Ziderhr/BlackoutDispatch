extends Interactable
class_name LightSwitch
## Network-synchronized light switch / breaker.
## Toggles a target Light3D and spatializes SFX_Breaker_Pull.wav for every peer cleanly.

@export var persistent_id := ""
@export var light_path: NodePath
@export var on_energy: float = 2.0
@export var off_energy: float = 0.0

var _is_on: bool = false
var _light: Light3D
var _last_server_toggle_msec: int = -1000
@onready var _indicator: MeshInstance3D = get_node_or_null("Indicator") as MeshInstance3D
@onready var _indicator_light: OmniLight3D = get_node_or_null("IndicatorLight") as OmniLight3D
@onready var _switch_sound: OccludedAudioPlayer3D = get_node_or_null("SwitchSound") as OccludedAudioPlayer3D
@onready var _lever: Node3D = get_node_or_null("LeverPivot") as Node3D

func _ready() -> void:
	add_to_group("breakers")
	_resolve_light()
	_update_feedback(false)

func _resolve_light() -> void:
	if _light != null:
		return
	if not light_path.is_empty():
		_light = get_node_or_null(light_path) as Light3D

func get_interaction_text() -> String:
	return TranslationServer.translate("hud.prompt_switch_off" if _is_on else "hud.prompt_switch_on")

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
	_apply_state.rpc(not _is_on, peer_id)

## Server-authoritative broadcast: runs locally on the server and on every client.
@rpc("authority", "call_local", "reliable")
func _apply_state(on: bool, peer_id: int) -> void:
	if peer_id > 0 and _is_on == on:
		return
	_is_on = on
	interact(peer_id)

@rpc("authority", "call_local", "reliable")
func sync_initial_state(on: bool) -> void:
	_is_on = on
	if _switch_sound and _switch_sound.playing:
		_switch_sound.stop_occluded()
	_update_feedback(false)
	_resolve_light()
	if _light != null:
		_light.visible = _is_on
		_light.light_energy = on_energy if _is_on else off_energy

## Interface: apply the current on/off state to the light.
func interact(peer_id: int) -> void:
	_update_feedback(peer_id > 0)
	_resolve_light()
	if _light == null:
		return
	_light.visible = _is_on
	_light.light_energy = on_energy if _is_on else off_energy

func _update_feedback(play_sound: bool) -> void:
	if _indicator:
		_indicator.visible = _is_on
	if _indicator_light:
		_indicator_light.visible = _is_on
	if _lever:
		_lever.rotation.x = deg_to_rad(-38.0 if _is_on else 38.0)
	if play_sound and _switch_sound:
		_switch_sound.play_occluded()
