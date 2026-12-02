extends LightSwitch
## Fictional objectives. A secured route is latched for the current checkpoint.

@export var needs_route := false
@export var route_path: NodePath
var action_key := "slice.b01_action"
var staged := false
var _stage_indicator: MeshInstance3D
var _confirm_indicator: MeshInstance3D

func _ready() -> void:
	if needs_route:
		_stage_indicator = _make_indicator(Vector3(-0.18, 0.23, 0.10), Color(0.95, 0.64, 0.24))
		_confirm_indicator = _make_indicator(Vector3(0.18, 0.23, 0.10), Color(0.23, 1, 0.61))
	super._ready()

func _make_indicator(point: Vector3, color: Color) -> MeshInstance3D:
	var indicator := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.075, 0.035, 0.027)
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color
	mesh.material = material
	indicator.mesh = mesh
	indicator.position = point
	add_child(indicator)
	return indicator

func _update_feedback(play_sound: bool) -> void:
	super._update_feedback(play_sound)
	if _stage_indicator:
		_stage_indicator.visible = staged and not _is_on
		_confirm_indicator.visible = _is_on

func get_interaction_text() -> String:
	var key := action_key
	if _is_on:
		key = "slice.b02_done" if needs_route else "slice.b01_done"
	elif needs_route:
		if not _route_is_live():
			key = "slice.b02_locked"
		else:
			key = "slice.b02_confirm" if staged else "slice.b02_stage"
	return TranslationServer.translate(key)

func request_interact(peer_id: int) -> void:
	if not _request_matches_sender(peer_id) or not _is_valid_interactor(peer_id) or _is_on:
		return
	if needs_route:
		if not _route_is_live():
			return
		if not staged:
			staged = true
			_update_feedback(true)
			return
	_apply_state(true, peer_id)

func sync_initial_state(on: bool) -> void:
	staged = false
	super.sync_initial_state(on)

func _route_is_live() -> bool:
	return get_node(route_path)._is_on
