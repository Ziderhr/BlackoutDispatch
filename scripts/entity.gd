extends CharacterBody3D
class_name Entity

@export var patrol_speed := 2.8
@export var chase_speed := 5.8
@export var attack_range := 1.35
@export var lose_sight_time := 4.0
@export var detect_range := 11.0
@export var noise_range := 7.5
@export var start_position := Vector3(0, 0, -6.0)

const STATE_PATROL := 0
const STATE_CHASE := 1

var _state := STATE_PATROL
var _target: Node3D
var _lost_time := 0.0
var _patrol_index := 0

@onready var synchronizer: MultiplayerSynchronizer = $MultiplayerSynchronizer

func _enter_tree() -> void:
	set_multiplayer_authority(1)

func _ready() -> void:
	if synchronizer:
		synchronizer.set_multiplayer_authority(1)
	position = start_position

func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		return
	_update_state(delta)
	_move(delta)
	_try_attack()

func _update_state(delta: float) -> void:
	var target := _find_target()
	if target != null:
		_state = STATE_CHASE
		_target = target
		_lost_time = 0.0
	elif _state == STATE_CHASE:
		_lost_time += delta
		if _lost_time >= lose_sight_time:
			_state = STATE_PATROL
			_target = null
			_lost_time = 0.0

func _find_target() -> Node3D:
	var best: Node3D = null
	var best_dist := 1e20
	for pl in get_tree().get_nodes_in_group("players"):
		if not (pl is CharacterBody3D):
			continue
		var body := pl as CharacterBody3D
		if not body.is_alive:
			continue
		if body.global_position.z >= 4.5:
			continue
		var dist := global_position.distance_to(body.global_position)
		if dist >= detect_range:
			continue
		var has_los := _has_line_of_sight(global_position + Vector3.UP * 1.5, body.global_position + Vector3.UP * 1.5)
		var sprinting: bool = body._is_sprinting
		if (has_los and dist < detect_range) or (sprinting and dist < noise_range):
			if dist < best_dist:
				best_dist = dist
				best = body
	return best

func _has_line_of_sight(from: Vector3, to: Vector3) -> bool:
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.new()
	query.from = from
	query.to = to
	query.collision_mask = 1
	var result := space.intersect_ray(query)
	return result.is_empty()

func _move(delta: float) -> void:
	var desired := Vector3.ZERO
	if _state == STATE_CHASE and _target is CharacterBody3D:
		var dir := _target.global_position - global_position
		dir.y = 0
		if dir.length() > 0.01:
			desired = dir.normalized() * chase_speed
	elif _state == STATE_PATROL:
		var wps := get_tree().get_nodes_in_group("entity_waypoints")
		if wps.size() >= 2:
			var wp: Node3D = wps[_patrol_index % wps.size()]
			var dir: Vector3 = wp.global_position - global_position
			dir.y = 0
			if dir.length() < 0.6:
				_patrol_index = (_patrol_index + 1) % wps.size()
			elif dir.length() > 0.01:
				desired = dir.normalized() * patrol_speed
	velocity.x = desired.x
	velocity.z = desired.z
	if not is_on_floor():
		velocity.y += get_gravity().y * delta
	else:
		velocity.y = 0
	move_and_slide()

func _try_attack() -> void:
	if _state != STATE_CHASE:
		return
	if not (_target is CharacterBody3D):
		return
	var body := _target as CharacterBody3D
	if not body.is_alive:
		return
	if global_position.distance_to(body.global_position) <= attack_range:
		body.set_alive.rpc(false)

func reset_to_start() -> void:
	position = start_position
	velocity = Vector3.ZERO
	_state = STATE_PATROL
	_target = null
	_patrol_index = 0
	_lost_time = 0.0
