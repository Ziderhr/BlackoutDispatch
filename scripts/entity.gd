extends CharacterBody3D
class_name Entity

enum State { PATROL, INVESTIGATE, CHASE, SEARCH, ATTACK, RETURN }
enum PacingMode { DORMANT, STALKING, HUNTING, RETREAT }

const DORMANT_POSITION := Vector3(0.0, -10.0, 0.0)
const ROUTE_RETRY_LIMIT := 2
const NAV_VERTICAL_TOLERANCE := 1.8
const SEARCH_PROJECTION_TOLERANCE := 2.0

const RELAY_STEPS_SLOW: Array[AudioStream] = [
	preload("res://assets/audio/bd024/relay/SFX_Relay_Footstep_01.wav"),
	preload("res://assets/audio/bd024/relay/SFX_Relay_Footstep_02.wav"),
	preload("res://assets/audio/bd024/relay/SFX_Relay_Footstep_03.wav"),
	preload("res://assets/audio/bd024/relay/SFX_Relay_Footstep_04.wav"),
]
const RELAY_STEPS_FAST: Array[AudioStream] = [
	preload("res://assets/audio/bd024/relay/SFX_Relay_Footstep_Fast_01.wav"),
	preload("res://assets/audio/bd024/relay/SFX_Relay_Footstep_Fast_02.wav"),
	preload("res://assets/audio/bd024/relay/SFX_Relay_Footstep_Fast_03.wav"),
	preload("res://assets/audio/bd024/relay/SFX_Relay_Footstep_Fast_04.wav"),
]

@export_group("Movement")
@export var patrol_speed := 2.4
@export var investigate_speed := 3.0
@export var chase_speed := 5.2
@export var acceleration := 7.5
@export var turn_speed := 3.2
@export var start_position := Vector3(0.0, 0.0, -6.0)
@export var attack_range := 1.55
@export var attack_cooldown := 1.25

@export_group("Perception")
@export var vision_range := 13.0
@export_range(30.0, 180.0, 1.0) var vision_angle_degrees := 112.0
@export var lose_sight_time := 3.5
@export var search_duration := 7.0
@export var noise_hearing_multiplier := 1.0

@export_group("Recovery")
@export var route_refresh_interval := 0.22
@export var stuck_check_interval := 0.8
@export var stuck_timeout := 1.6
@export var stuck_distance := 0.12

const STATE_PATROL := State.PATROL
const STATE_INVESTIGATE := State.INVESTIGATE
const STATE_CHASE := State.CHASE
const STATE_SEARCH := State.SEARCH
const STATE_ATTACK := State.ATTACK
const STATE_RETURN := State.RETURN

var _state: int = STATE_PATROL
var _target: CharacterBody3D
var _last_known_position := Vector3.ZERO
var _patrol_points: Array[Node3D] = []
var _patrol_index := 0
var _search_points: Array[Vector3] = []
var _search_index := 0
var _search_elapsed := 0.0
var _state_elapsed := 0.0
var _lost_sight_elapsed := 0.0
var _attack_elapsed := 0.0
var _patrol_pause := 0.0
var _route_refresh_elapsed := 0.0
var _stuck_check_elapsed := 0.0
var _stuck_elapsed := 0.0
var _last_stuck_position := Vector3.ZERO
var _route_retries := 0
var _current_destination := Vector3.ZERO
var _has_destination := false
var _door_approach_elapsed := 0.0
var _rng := RandomNumberGenerator.new()
var _brain_ready := false
var _pacing_mode := PacingMode.DORMANT
var _retreat_fade: Tween
var _retreat_fade_duration := 0.0
var _retreat_opacity := 1.0

@onready var navigation_agent: NavigationAgent3D = get_node_or_null("NavigationAgent3D") as NavigationAgent3D
@onready var synchronizer: MultiplayerSynchronizer = get_node_or_null("MultiplayerSynchronizer") as MultiplayerSynchronizer
@onready var _collision: CollisionShape3D = $CollisionShape3D
@onready var _aura_light: OmniLight3D = get_node_or_null("Light") as OmniLight3D
@onready var _left_eye: MeshInstance3D = get_node_or_null("Body/HeadMesh/Eyes/LeftEye") as MeshInstance3D
@onready var _head_mesh: Node3D = get_node_or_null("Body/HeadMesh") as Node3D
@onready var _body_meshes := find_children("*", "MeshInstance3D", true, false)

@onready var _hum_audio: AudioStreamPlayer3D = get_node_or_null("RelayAudio/HumPlayer3D") as AudioStreamPlayer3D
@onready var _drag_audio: AudioStreamPlayer3D = get_node_or_null("RelayAudio/CableDragPlayer3D") as AudioStreamPlayer3D
@onready var _overload_audio: AudioStreamPlayer3D = get_node_or_null("RelayAudio/OverloadPlayer3D") as AudioStreamPlayer3D
@onready var _alert_audio: AudioStreamPlayer3D = get_node_or_null("RelayAudio/AlertPlayer3D") as AudioStreamPlayer3D
@onready var _step_audio: AudioStreamPlayer3D = get_node_or_null("RelayAudio/FootstepPlayer3D") as AudioStreamPlayer3D
@onready var _standard_eye_material: StandardMaterial3D = _left_eye.mesh.surface_get_material(0) as StandardMaterial3D
@onready var _pulsate_material: ShaderMaterial = preload("res://assets/shaders/shader_material_relay_pulsate.tres")

var _audio_rng := RandomNumberGenerator.new()
var _audio_prev_pos: Vector3 = Vector3.ZERO
var _step_dist_accum: float = 0.0
var _last_step_idx: int = -1
var _step_cooldown := 0.0
var _last_step_volume_db := -5.5
var _audio_speed := 0.0
var _audio_occlusion: float = 0.0
var _occlusion_timer: float = 0.0
var _hum_level_db: float = -60.0
var _drag_level_db: float = -60.0
var _overload_level_db: float = -60.0

func _enter_tree() -> void:
	set_multiplayer_authority(1)

func _is_authoritative_server() -> bool:
	var peer := multiplayer.multiplayer_peer
	if peer == null or peer is OfflineMultiplayerPeer:
		return true
	if peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return false
	return multiplayer.is_server()

func _ready() -> void:
	if synchronizer:
		synchronizer.set_multiplayer_authority(1)
	_sync_pacing(PacingMode.DORMANT, DORMANT_POSITION, 0.0, STATE_PATROL)
	_rng.randomize()
	_audio_rng.randomize()
	_last_stuck_position = global_position
	_collect_patrol_points()
	if navigation_agent:
		navigation_agent.path_desired_distance = 0.3
		navigation_agent.target_desired_distance = 0.55
	if _is_authoritative_server():
		var noise_system := get_node_or_null("/root/NoiseSystem")
		if noise_system and noise_system.has_signal("noise_emitted"):
			noise_system.noise_emitted.connect(_on_noise_emitted)
		_enable_brain.call_deferred()

func _enable_brain() -> void:
	# Navigation regions register with the map after scene ready. Wait for the
	# first physics tick before issuing path queries.
	for _attempt in range(8):
		if not is_inside_tree():
			return
		if navigation_agent:
			var map := navigation_agent.get_navigation_map()
			if map.is_valid() and NavigationServer3D.map_get_iteration_id(map) > 0 and NavigationServer3D.map_get_regions(map).size() > 1:
				break
		await get_tree().physics_frame
	if not is_inside_tree() or not _is_authoritative_server():
		return
	# Sibling level nodes may have registered their groups after this body was
	# readied; collect once more after the navigation map's first physics sync.
	_collect_patrol_points()
	_brain_ready = true

func _exit_tree() -> void:
	if is_retreat_fading():
		_retreat_fade.kill()
		_retreat_fade = null
	_stop_relay_audio()

func _process(delta: float) -> void:
	if visible:
		_update_visual_feedback(delta)
		_update_relay_audio(delta)

func _physics_process(delta: float) -> void:
	if not _is_authoritative_server() or not _brain_ready:
		return
	if _pacing_mode == PacingMode.RETREAT:
		_update_door_approach(delta)
		_update_stuck_recovery(delta)
		_move_along_path(delta)
		return
	if _pacing_mode != PacingMode.HUNTING:
		return
	_state_elapsed += delta
	_attack_elapsed += delta
	_route_refresh_elapsed += delta
	_update_perception(delta)
	_update_state(delta)
	_update_destination()
	_update_door_approach(delta)
	_update_stuck_recovery(delta)
	_move_along_path(delta)
	_try_attack()

func _collect_patrol_points() -> void:
	_patrol_points.clear()
	for node in get_tree().get_nodes_in_group("entity_waypoints"):
		if node is Node3D and not _patrol_points.has(node):
			_patrol_points.append(node)
	# Fall back to the level's named markers if scene instancing has not
	# registered editor groups yet (notably in freshly loaded headless sessions).
	var waypoint_root := get_node_or_null("../LevelGreybox/Geometry") as Node3D
	if waypoint_root:
		for node in waypoint_root.find_children("Waypoint*", "Marker3D", true, false):
			if node is Node3D and not _patrol_points.has(node):
				_patrol_points.append(node)
	_patrol_points.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.name < b.name)

func _horizontal_distance_to(pos: Vector3) -> float:
	return Vector2(global_position.x - pos.x, global_position.z - pos.z).length()

func _in_attack_range(target_node: Node3D) -> bool:
	return absf(global_position.y - target_node.global_position.y) <= 1.8 and _horizontal_distance_to(target_node.global_position) <= attack_range

func _update_perception(delta: float) -> void:
	var seen := _find_visible_target()
	if seen != null:
		_target = seen
		_last_known_position = seen.global_position
		_lost_sight_elapsed = 0.0
		if _in_attack_range(seen):
			_set_state(STATE_ATTACK)
		else:
			_set_state(STATE_CHASE)
		return
	if _state == STATE_CHASE or _state == STATE_ATTACK:
		if _target != null and is_instance_valid(_target) and _target.is_alive:
			if _lost_sight_elapsed == 0.0:
				_route_refresh_elapsed = route_refresh_interval
			_lost_sight_elapsed += delta
			if _lost_sight_elapsed >= lose_sight_time:
				_begin_search()
		else:
			_begin_search()

func _find_visible_target() -> CharacterBody3D:
	var best: CharacterBody3D
	var best_distance := INF
	for node in get_tree().get_nodes_in_group("players"):
		if not node is CharacterBody3D:
			continue
		var player := node as CharacterBody3D
		if not player.is_alive:
			continue
		var distance := global_position.distance_to(player.global_position)
		if distance > vision_range or distance >= best_distance:
			continue
		if _has_line_of_sight_to(player):
			best = player
			best_distance = distance
	return best

func _has_line_of_sight_to(player: Node3D) -> bool:
	var eye := global_position + Vector3.UP * 1.65
	var target_point: Vector3 = player.sight_target() if player.has_method("sight_target") else player.global_position + Vector3.UP * 1.1
	var to_target := target_point - eye
	var visibility: float = player.concealment_factor() if player.has_method("concealment_factor") else 1.0
	if visibility < 1.0 and to_target.length_squared() > pow(vision_range * visibility, 2.0):
		return false
	var flat_forward := -global_transform.basis.z
	flat_forward.y = 0.0
	var flat_target := to_target
	flat_target.y = 0.0
	if flat_target.length_squared() > 0.001 and flat_forward.length_squared() > 0.001:
		var half_angle := deg_to_rad(vision_angle_degrees * 0.5)
		if flat_forward.normalized().dot(flat_target.normalized()) < cos(half_angle):
			return false
	return has_clear_view(eye, target_point)

func has_clear_view(from: Vector3, to: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from, to, 1, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit.is_empty()

func _on_noise_emitted(noise_position: Vector3, radius: float, loudness: float, source_peer_id: int) -> void:
	if not _is_authoritative_server() or not _brain_ready or _pacing_mode != PacingMode.HUNTING or loudness <= 0.0:
		return
	var source: Node
	for node in get_tree().get_nodes_in_group("players"):
		if node is Node3D and str(node.name).to_int() == source_peer_id:
			source = node
			break
	if source == null or not source is CharacterBody3D or not source.is_alive:
		return
	if global_position.distance_to(noise_position) > radius * noise_hearing_multiplier:
		return
	if _state == STATE_CHASE and _target != null and is_instance_valid(_target) and _has_line_of_sight_to(_target):
		return
	_target = source
	_last_known_position = noise_position
	_lost_sight_elapsed = 0.0
	_set_state(STATE_INVESTIGATE)
	_set_destination(_last_known_position)

func _update_state(delta: float) -> void:
	match _state:
		STATE_PATROL:
			if _patrol_pause > 0.0:
				_patrol_pause = maxf(0.0, _patrol_pause - delta)
			elif not _has_destination or _at_destination():
				_advance_patrol()
		STATE_INVESTIGATE:
			if _at_destination():
				_begin_search()
		STATE_SEARCH:
			_search_elapsed += delta
			if _search_elapsed >= search_duration:
				_begin_return()
			elif _at_destination():
				_advance_search()
		STATE_RETURN:
			if not _has_destination or _at_destination():
				_set_state(STATE_PATROL)
				_select_nearest_patrol_point()
				_set_patrol_destination()
		STATE_CHASE:
			pass
		STATE_ATTACK:
			if _target == null or not is_instance_valid(_target) or not _target.is_alive:
				_begin_search()
			elif _lost_sight_elapsed > 0.0:
				_set_state(STATE_CHASE)

func _update_destination() -> void:
	if not navigation_agent:
		return
	if _state == STATE_CHASE and _route_refresh_elapsed >= route_refresh_interval:
		if not _has_destination or not _current_destination.is_equal_approx(_last_known_position):
			_set_destination(_last_known_position)
	elif _state == STATE_ATTACK:
		var to_target := _last_known_position - global_position
		to_target.y = 0.0
		if to_target.length_squared() > 0.001:
			var look_yaw := atan2(-to_target.x, -to_target.z)
			rotation.y = lerp_angle(rotation.y, look_yaw, 0.12)

func _set_destination(destination: Vector3) -> void:
	if not navigation_agent:
		return
	if not _has_destination or not _is_near_navigation_point(_current_destination, destination, navigation_agent.target_desired_distance):
		_route_retries = 0
		_stuck_elapsed = 0.0
	_current_destination = destination
	_has_destination = true
	_route_refresh_elapsed = 0.0
	navigation_agent.target_position = destination

func _at_destination() -> bool:
	if not _has_destination:
		return false
	var tolerance := navigation_agent.target_desired_distance
	if not _is_near_navigation_point(global_position, _current_destination, tolerance):
		return false
	# An exhausted route can end far from the requested destination.
	if not navigation_agent.is_navigation_finished():
		return false
	var path := navigation_agent.get_current_navigation_path()
	return not path.is_empty() and _is_near_navigation_point(path[-1], _current_destination, tolerance)

func _is_near_navigation_point(from: Vector3, to: Vector3, tolerance: float) -> bool:
	var offset := from - to
	return absf(offset.y) <= NAV_VERTICAL_TOLERANCE and Vector2(offset.x, offset.z).length() <= tolerance

func _move_along_path(delta: float) -> void:
	var speed := patrol_speed
	match _state:
		STATE_INVESTIGATE, STATE_RETURN, STATE_SEARCH:
			speed = investigate_speed
		STATE_CHASE:
			speed = chase_speed
		STATE_ATTACK:
			speed = chase_speed * 0.75
		STATE_PATROL:
			if _patrol_pause > 0.0:
				speed = 0.0
	var desired := Vector3.ZERO
	if speed > 0.0 and _has_destination and not navigation_agent.is_navigation_finished():
		var next_position := navigation_agent.get_next_path_position()
		var direction := next_position - global_position
		direction.y = 0.0
		if direction.length_squared() > 0.01:
			desired = direction.normalized() * speed
	var desired_velocity := Vector3(desired.x, velocity.y, desired.z)
	if navigation_agent and navigation_agent.avoidance_enabled and desired.length_squared() > 0.0:
		navigation_agent.velocity = desired_velocity
	else:
		_on_navigation_velocity_computed(desired_velocity)
	if not is_on_floor():
		velocity.y += get_gravity().y * delta
	else:
		velocity.y = 0.0
	move_and_slide()
	var horizontal := Vector2(velocity.x, velocity.z)
	if horizontal.length_squared() > 0.06:
		var target_yaw := atan2(-velocity.x, -velocity.z)
		rotation.y = lerp_angle(rotation.y, target_yaw, clampf(turn_speed * delta, 0.0, 1.0))

func _on_navigation_velocity_computed(safe_velocity: Vector3) -> void:
	var delta := get_physics_process_delta_time()
	velocity.x = move_toward(velocity.x, safe_velocity.x, acceleration * delta)
	velocity.z = move_toward(velocity.z, safe_velocity.z, acceleration * delta)

func _try_attack() -> void:
	if _pacing_mode != PacingMode.HUNTING or _state != STATE_ATTACK or _target == null or not is_instance_valid(_target):
		return
	if not _target.is_alive or not _in_attack_range(_target):
		return
	# Attack only after a fresh obstruction check; proximity alone must not let
	# the entity damage a player through a closed door or wall.
	if not _has_line_of_sight_to(_target):
		return
	if _attack_elapsed < attack_cooldown:
		return
	_attack_elapsed = 0.0
	_target.set_alive.rpc(false)

func _begin_search() -> void:
	if _state == STATE_SEARCH or _state == STATE_RETURN:
		return
	_set_state(STATE_SEARCH)
	_search_elapsed = 0.0
	_search_points.clear()
	_search_index = 0
	var map := navigation_agent.get_navigation_map()
	var offsets := [Vector3(2.2, 0, 0), Vector3(0, 0, 2.2), Vector3(-2.2, 0, 0), Vector3(0, 0, -2.2)]
	for offset in offsets:
		var sample: Vector3 = _last_known_position + offset
		var path := NavigationServer3D.map_get_path(map, global_position, sample, true, navigation_agent.navigation_layers)
		if not path.is_empty() and _is_near_navigation_point(path[-1], sample, SEARCH_PROJECTION_TOLERANCE):
			_search_points.append(path[-1])
	if _search_points.is_empty():
		_begin_return()
	else:
		_set_destination(_search_points[0])

func _advance_search() -> void:
	_search_index += 1
	if _search_index >= _search_points.size():
		if _search_elapsed < search_duration * 0.7:
			_search_points.reverse()
			_search_index = 0
		else:
			_begin_return()
			return
	_set_destination(_search_points[_search_index])

func _begin_return() -> void:
	_target = null
	_set_state(STATE_RETURN)
	_select_nearest_patrol_point()
	var home := start_position
	if _patrol_points.size() > 0:
		home = _patrol_points[_patrol_index].global_position
	_set_destination(home)

func _advance_patrol() -> void:
	if _patrol_points.is_empty():
		_set_destination(start_position)
		return
	_patrol_index = (_patrol_index + 1) % _patrol_points.size()
	_patrol_pause = _rng.randf_range(0.35, 1.15)
	_set_patrol_destination()

func _set_patrol_destination() -> void:
	if _patrol_points.is_empty():
		_set_destination(start_position)
		return
	var point := _patrol_points[_patrol_index]
	if is_instance_valid(point):
		_set_destination(point.global_position)

func _select_nearest_patrol_point() -> void:
	if _patrol_points.is_empty():
		return
	var nearest_index := 0
	var nearest_distance := INF
	for i in range(_patrol_points.size()):
		var point := _patrol_points[i]
		var distance := global_position.distance_squared_to(point.global_position)
		if distance < nearest_distance:
			nearest_distance = distance
			nearest_index = i
	_patrol_index = nearest_index

func _update_door_approach(delta: float) -> void:
	if not _has_destination or _at_destination() or _state == STATE_ATTACK:
		_door_approach_elapsed = 0.0
		return
	var to_dest := Vector2(_current_destination.x - global_position.x, _current_destination.z - global_position.z)
	if to_dest.length_squared() < 0.04:
		_door_approach_elapsed = 0.0
		return
	var dest_dir := to_dest.normalized()
	var blocking_door: Door = null
	for c_i in range(get_slide_collision_count()):
		var collider := get_slide_collision(c_i).get_collider()
		if collider is Door and not collider.is_open() and collider.allows_opening():
			blocking_door = collider
			break
	if blocking_door == null:
		for node in get_tree().get_nodes_in_group("doors"):
			if not (node is Door) or node.is_open() or not node.allows_opening():
				continue
			var to_door := Vector2(node.global_position.x - global_position.x, node.global_position.z - global_position.z)
			var door_dist := to_door.length()
			if door_dist <= 1.65 and door_dist > 0.01 and to_dest.length() > door_dist and dest_dir.dot(to_door / door_dist) > 0.55:
				blocking_door = node
				break
	if blocking_door != null:
		_door_approach_elapsed += delta
		if _door_approach_elapsed >= 0.35:
			blocking_door._apply_state.rpc(true, 0)
			_door_approach_elapsed = 0.0
			_stuck_elapsed = 0.0
			_set_destination(_current_destination)
	else:
		_door_approach_elapsed = 0.0

func _update_visual_feedback(delta: float) -> void:
	var target_energy := 0.55
	var target_emission := 4.0
	var target_color := Color(1.0, 0.12, 0.06, 1.0)
	match _state:
		STATE_INVESTIGATE, STATE_SEARCH:
			target_energy = 0.9
			target_emission = 6.5
			target_color = Color(1.0, 0.28, 0.05, 1.0)
		STATE_CHASE, STATE_ATTACK:
			target_energy = 1.45
			target_emission = 10.0
			target_color = Color(1.0, 0.05, 0.02, 1.0)
	if _aura_light:
		if is_retreat_fading():
			_aura_light.light_energy = target_energy * _retreat_opacity
		else:
			_aura_light.light_energy = lerpf(_aura_light.light_energy, target_energy, clampf(delta * 6.0, 0.0, 1.0))
		_aura_light.light_color = _aura_light.light_color.lerp(target_color, clampf(delta * 6.0, 0.0, 1.0))

	# Switch between StandardMaterial3D (normal) and ShaderMaterial (pulsating chase/attack)
	if _left_eye and _left_eye.mesh:
		var is_chase_attack := _state == STATE_CHASE or _state == STATE_ATTACK
		var current_mat := _left_eye.mesh.surface_get_material(0)

		if is_chase_attack and current_mat is StandardMaterial3D:
			# Switch to pulsating shader material
			var pulsate_mat = _pulsate_material.duplicate() as ShaderMaterial
			pulsate_mat.set_shader_parameter("pulsation_speed", 3.0)
			pulsate_mat.set_shader_parameter("pulsation_amplitude", 2.0)
			pulsate_mat.set_shader_parameter("base_emission_color", Color(1.0, 0.02, 0.0))
			pulsate_mat.set_shader_parameter("base_emission_energy", 6.0)
			_left_eye.mesh.surface_set_material(0, pulsate_mat)
		elif not is_chase_attack and current_mat is ShaderMaterial:
			# Switch back to standard material
			var std_mat = _standard_eye_material.duplicate() as StandardMaterial3D
			std_mat.emission_energy_multiplier = target_emission
			_left_eye.mesh.surface_set_material(0, std_mat)

		# Update current material properties
		current_mat = _left_eye.mesh.surface_get_material(0)
		if current_mat is StandardMaterial3D:
			var mat := current_mat as StandardMaterial3D
			mat.emission_energy_multiplier = lerpf(mat.emission_energy_multiplier, target_emission, clampf(delta * 8.0, 0.0, 1.0))
		elif current_mat is ShaderMaterial:
			var mat := current_mat as ShaderMaterial
			mat.set_shader_parameter("pulsation_speed", 3.0)
			mat.set_shader_parameter("pulsation_amplitude", 2.0)
			mat.set_shader_parameter("base_emission_color", Color(1.0, 0.02, 0.0))
			mat.set_shader_parameter("base_emission_energy", 6.0)

	var tilt := 0.0
	if _state == STATE_INVESTIGATE or _state == STATE_SEARCH:
		tilt = sin(_state_elapsed * 2.2) * 0.18
	elif _state == STATE_CHASE or _state == STATE_ATTACK:
		tilt = sin(_state_elapsed * 7.5) * 0.08
	if _head_mesh:
		_head_mesh.rotation.z = lerpf(_head_mesh.rotation.z, tilt, clampf(delta * 5.0, 0.0, 1.0))

func _update_stuck_recovery(delta: float) -> void:
	_stuck_check_elapsed += delta
	if _stuck_check_elapsed < stuck_check_interval:
		return
	_stuck_check_elapsed = 0.0
	var moved := global_position.distance_to(_last_stuck_position)
	_last_stuck_position = global_position
	if not _has_destination or _at_destination():
		_stuck_elapsed = 0.0
		return
	var route_ended := navigation_agent.is_navigation_finished()
	var no_route := navigation_agent.get_current_navigation_path().is_empty()
	if not route_ended and not no_route and moved >= stuck_distance:
		_stuck_elapsed = 0.0
		return
	_stuck_elapsed += stuck_check_interval
	if _stuck_elapsed < stuck_timeout:
		return
	_stuck_elapsed = 0.0
	if _route_retries < ROUTE_RETRY_LIMIT:
		_route_retries += 1
		if not route_ended and not no_route:
			_try_open_nearby_door()
		_set_destination(_current_destination)
		return
	_has_destination = false
	if _pacing_mode == PacingMode.RETREAT:
		return
	match _state:
		STATE_PATROL:
			_advance_patrol()
		STATE_INVESTIGATE:
			_begin_search()
		STATE_SEARCH:
			_advance_search()
		STATE_CHASE:
			_begin_return()

func _try_open_nearby_door() -> bool:
	for node in get_tree().get_nodes_in_group("doors"):
		if node is Door and node.allows_opening() and not node.is_open() and global_position.distance_to(node.global_position) <= 3.5:
			node._apply_state.rpc(true, 0)
			return true
	return false

func _set_state(new_state: int) -> void:
	if _state == new_state:
		return
	var was_pursuing := _state == STATE_CHASE or _state == STATE_ATTACK
	_state = new_state
	_state_elapsed = 0.0
	if new_state == STATE_CHASE or new_state == STATE_ATTACK:
		_patrol_pause = 0.0
		if not was_pursuing and _pacing_mode == PacingMode.HUNTING:
			_play_pursuit_alert.rpc()

@rpc("authority", "call_local", "reliable")
func _play_pursuit_alert() -> void:
	if not _alert_audio or _pacing_mode != PacingMode.HUNTING:
		return
	_audio_occlusion = _sample_relay_occlusion()
	AudioOcclusion.apply_occlusion_to_player(_alert_audio, -3.0, _audio_occlusion, 4800.0, 1300.0, 4.5)
	_alert_audio.play()

func enter_dormant() -> void:
	if not _is_authoritative_server():
		return
	_publish_pacing(PacingMode.DORMANT, DORMANT_POSITION, 0.0, STATE_PATROL)

func start_stalking(spawn_pos: Vector3, focus_pos := Vector3.INF) -> void:
	if not _is_authoritative_server():
		return
	var yaw := rotation.y
	if focus_pos != Vector3.INF:
		var toward := focus_pos - spawn_pos
		yaw = atan2(-toward.x, -toward.z)
	_publish_pacing(PacingMode.STALKING, spawn_pos, yaw, STATE_PATROL)

func start_hunting(target_pos: Vector3, spawn_pos := Vector3.INF) -> void:
	if not _is_authoritative_server():
		return
	var origin := spawn_pos
	if origin == Vector3.INF:
		origin = start_position if _pacing_mode == PacingMode.DORMANT else global_position
	var toward := target_pos - origin
	_publish_pacing(PacingMode.HUNTING, origin, atan2(-toward.x, -toward.z), STATE_INVESTIGATE)
	_last_known_position = target_pos
	_set_destination(target_pos)

func start_retreat(exit_pos := Vector3.INF) -> void:
	if not _is_authoritative_server():
		return
	_publish_pacing(PacingMode.RETREAT, global_position, rotation.y, STATE_RETURN)
	_set_destination(start_position if exit_pos == Vector3.INF else exit_pos)

func has_visible_target() -> bool:
	return _find_visible_target() != null

func finished_search() -> bool:
	return _state == STATE_RETURN

func reached_retreat_exit() -> bool:
	return _pacing_mode == PacingMode.RETREAT and _at_destination()

func retreat_route_failed() -> bool:
	return _pacing_mode == PacingMode.RETREAT and not _has_destination

func is_retreat_fading() -> bool:
	return _retreat_fade != null

func retreat_fade_finished() -> bool:
	return _retreat_opacity <= 0.0

func start_retreat_fade(duration: float) -> void:
	if not _is_authoritative_server() or _pacing_mode != PacingMode.RETREAT or is_retreat_fading():
		return
	_retreat_fade_duration = duration
	_sync_retreat_fade.rpc(1.0, duration)

func sync_pacing_to_peer(peer_id: int) -> void:
	if _is_authoritative_server():
		_sync_pacing.rpc_id(peer_id, _pacing_mode, global_position, rotation.y, _state)
		if is_retreat_fading():
			_sync_retreat_fade.rpc_id(peer_id, _retreat_opacity, _retreat_fade_duration * _retreat_opacity)

@rpc("authority", "call_local", "reliable")
func _sync_retreat_fade(opacity: float, duration: float) -> void:
	if _pacing_mode != PacingMode.RETREAT:
		return
	_set_retreat_opacity(opacity)
	_retreat_fade = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_retreat_fade.tween_method(_set_retreat_opacity, opacity, 0.0, duration)

func _set_retreat_opacity(opacity: float) -> void:
	_retreat_opacity = opacity
	for mesh: MeshInstance3D in _body_meshes:
		mesh.transparency = 1.0 - opacity

func _publish_pacing(mode: PacingMode, world_pos: Vector3, yaw: float, state: State) -> void:
	if multiplayer.has_multiplayer_peer():
		_sync_pacing.rpc(mode, world_pos, yaw, state)
	else:
		_sync_pacing(mode, world_pos, yaw, state)
	_target = null
	_search_points.clear()
	_search_index = 0
	_search_elapsed = 0.0
	_state_elapsed = 0.0
	_lost_sight_elapsed = 0.0
	_attack_elapsed = 0.0
	_patrol_pause = 0.0
	_stuck_check_elapsed = 0.0
	_stuck_elapsed = 0.0
	_route_retries = 0
	_last_stuck_position = world_pos
	_door_approach_elapsed = 0.0
	_has_destination = false

@rpc("authority", "call_local", "reliable")
func _sync_pacing(mode: PacingMode, world_pos: Vector3, yaw: float, state: State) -> void:
	_pacing_mode = mode
	_state = state
	global_position = world_pos
	rotation.y = yaw
	velocity = Vector3.ZERO
	_audio_prev_pos = world_pos
	_step_dist_accum = 0.0
	_audio_speed = 0.0
	_step_cooldown = 0.0
	visible = mode != PacingMode.DORMANT
	if not visible:
		_stop_relay_audio()
	if is_retreat_fading():
		_retreat_fade.kill()
		_retreat_fade = null
		_set_retreat_opacity(1.0)
	_collision.set_deferred("disabled", not visible)
	set_physics_process(_is_authoritative_server() and (mode == PacingMode.HUNTING or mode == PacingMode.RETREAT))
	if _aura_light:
		_aura_light.visible = visible
	_update_visual_feedback(1.0)

func _stop_relay_audio() -> void:
	_hum_level_db = -60.0
	_drag_level_db = -60.0
	_overload_level_db = -60.0
	_step_dist_accum = 0.0
	_audio_occlusion = 0.0
	for p in [_hum_audio, _drag_audio, _overload_audio, _alert_audio, _step_audio]:
		if p and is_instance_valid(p) and p.playing:
			p.stop()

func _sample_relay_occlusion() -> float:
	return AudioOcclusion.compute_occlusion(
		get_world_3d().direct_space_state,
		global_position + Vector3(0.0, 1.5, 0.0),
		get_viewport().get_camera_3d(), [get_rid()]
	)

func _update_relay_audio(delta: float) -> void:
	if not is_inside_tree():
		return
	var opacity_db := linear_to_db(maxf(_retreat_opacity, 0.001)) if is_retreat_fading() else 0.0

	# Oclusión acústica ligera hacia la cámara activa (~8 Hz)
	_occlusion_timer += delta
	if _occlusion_timer >= 0.12:
		_occlusion_timer = 0.0
		_audio_occlusion = lerpf(_audio_occlusion, _sample_relay_occlusion(), 0.55)

	var is_chase := _state == STATE_CHASE or _state == STATE_ATTACK
	if _alert_audio and _alert_audio.playing:
		AudioOcclusion.apply_occlusion_to_player(_alert_audio, -3.0 + opacity_db, _audio_occlusion, 4800.0, 1300.0, 4.5)
	if _step_audio and _step_audio.playing:
		AudioOcclusion.apply_occlusion_to_player(_step_audio, _last_step_volume_db + opacity_db, _audio_occlusion, 4000.0, 1100.0, 4.5)

	# 2) Zumbido continuo de transformador
	var target_hum_db := (-5.5 if is_chase else (-7.5 if _pacing_mode == PacingMode.HUNTING else -9.5)) + opacity_db
	_hum_level_db = lerpf(_hum_level_db, target_hum_db, clampf(delta * 4.5, 0.0, 1.0))
	if _hum_audio:
		if not _hum_audio.playing and _retreat_opacity > 0.05:
			_hum_audio.play()
		AudioOcclusion.apply_occlusion_to_player(_hum_audio, _hum_level_db, _audio_occlusion, 3400.0, 950.0, 4.5)

	# 3) Movimiento real frame a frame (funciona tanto en servidor como en clientes vía MultiplayerSynchronizer)
	var delta_xz := Vector2(global_position.x - _audio_prev_pos.x, global_position.z - _audio_prev_pos.z).length()
	_audio_prev_pos = global_position
	# Replicas may advance in batches with several unchanged render frames.
	# Ignore discontinuities as distance, without discarding small steps.
	if delta_xz > 2.0:
		delta_xz = 0.0
		_step_dist_accum = 0.0
	var speed_sample := delta_xz / maxf(delta, 0.0001)
	_audio_speed = lerpf(_audio_speed, speed_sample, 1.0 - exp(-delta / 0.12))

	# Arrastre de cables modulado suavemente por movimiento
	var move_ratio := clampf(_audio_speed / maxf(chase_speed, 1.0), 0.0, 1.0)
	var target_drag_db := (lerpf(-32.0, -9.0, move_ratio) if _audio_speed > 0.25 else -42.0) + opacity_db
	_drag_level_db = lerpf(_drag_level_db, target_drag_db, clampf(delta * 5.0, 0.0, 1.0))
	if _drag_audio:
		if _drag_level_db > -38.0:
			if not _drag_audio.playing:
				_drag_audio.play()
			AudioOcclusion.apply_occlusion_to_player(_drag_audio, _drag_level_db, _audio_occlusion, 3200.0, 950.0, 4.5)
		elif _drag_audio.playing:
			_drag_audio.stop()

	# 4) Sobrecarga eléctrica durante cacería
	var target_over_db := (-9.0 if (is_chase and _pacing_mode == PacingMode.HUNTING) else -52.0) + opacity_db
	_overload_level_db = lerpf(_overload_level_db, target_over_db, clampf(delta * 3.5, 0.0, 1.0))
	if _overload_audio:
		if _overload_level_db > -46.0:
			if not _overload_audio.playing:
				_overload_audio.play()
			AudioOcclusion.apply_occlusion_to_player(_overload_audio, _overload_level_db, _audio_occlusion, 4200.0, 1100.0, 4.5)
		elif _overload_audio.playing:
			_overload_audio.stop()

	_update_relay_footsteps(delta, delta_xz, is_chase, opacity_db)

func _update_relay_footsteps(delta: float, distance: float, pursuing: bool, opacity_db: float) -> void:
	_step_cooldown = maxf(0.0, _step_cooldown - delta)
	if not _step_audio or _retreat_opacity <= 0.15 or distance <= 0.0001:
		return
	_step_dist_accum += distance
	var fast_mode := pursuing or _audio_speed >= 3.9
	var stride := 1.12 if fast_mode else 1.45
	if _step_dist_accum < stride - 0.0001 or _step_cooldown > 0.0:
		return
	_step_dist_accum = maxf(0.0, _step_dist_accum - stride)
	_step_cooldown = 0.14
	var pool := RELAY_STEPS_FAST if fast_mode else RELAY_STEPS_SLOW
	var idx := _audio_rng.randi_range(0, pool.size() - 1)
	if idx == _last_step_idx:
		idx = (idx + 1) % pool.size()
	_last_step_idx = idx
	_step_audio.stream = pool[idx]
	_step_audio.pitch_scale = _audio_rng.randf_range(0.96, 1.04)
	_last_step_volume_db = -4.0 if fast_mode else -5.5
	AudioOcclusion.apply_occlusion_to_player(_step_audio, _last_step_volume_db + opacity_db, _audio_occlusion, 4000.0, 1100.0, 4.5)
	_step_audio.play()
