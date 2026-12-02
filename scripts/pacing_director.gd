extends Node
class_name PacingDirector

enum Phase { DORMANT, STALKING, HUNTING, COOLDOWN }

const INTRO_DURATION := 20.0
const SOLO_CALM_LIMIT := 55.0
const COOP_CALM_LIMIT := 45.0
const STALK_MIN_DISTANCE := 12.0
const HUNT_MIN_SPAWN_DISTANCE := 8.0
const GAZE_DURATION := 2.0
const GAZE_DOT := 0.92
const SPRINT_APPROACH_DOT := 0.8
const RETREAT_LIMIT := 8.0
const RETREAT_FADE_DURATION := 0.9
const RETREAT_OCCLUSION_DURATION := 0.2
const RETREAT_VISIBILITY_HEIGHTS := [0.35, 1.0, 1.65]
const HEAT_DECAY := 0.55
const SOLO_NOISE_THRESHOLD := 8.0
const COOP_NOISE_THRESHOLD := 5.0
const MIN_HEAT_LOUDNESS := 0.65
const ENTITY_EYE_HEIGHT := Vector3(0.0, 1.65, 0.0)

@onready var _entity: Entity = $"../Entity"
@onready var _game_manager: GameManager = $"../GameManager"
@onready var _entrance: Area3D = $BuildingEntrance

var use_power_updates := false
var intro_duration := INTRO_DURATION
var calm_limit_override := 0.0
var phase := Phase.DORMANT
var player_count := 0
var noise_heat := 0.0
var _active := false
var _waiting_for_entry := false
var _phase_elapsed := 0.0
var _phase_duration := 0.0
var _retreat_unseen_elapsed := 0.0
var _dormant_lock := 0.0
var _calm_elapsed := 0.0
var _pending_milestone := 0
var _milestone_position := Vector3.ZERO
var _hunt_milestone := 0
var _noise_pending := false
var _noise_position := Vector3.ZERO
var _gaze_seconds: Dictionary[int, float] = {}
var _previous_positions: Dictionary[int, Vector3] = {}
var _waypoints: Array[Node] = []
var _exits: Array[Node] = []

func _ready() -> void:
	# The multiplayer peer is chosen from the menu after this scene has loaded.
	set_multiplayer_authority(1)
	_game_manager.round_started.connect(_on_round_started)
	_game_manager.round_ended.connect(_on_round_ended)
	_game_manager.session_reset.connect(_on_session_reset)
	if not use_power_updates:
		_game_manager.breaker_milestone_reached.connect(_on_breaker_milestone)
	var noise_system := get_node_or_null("/root/NoiseSystem")
	if noise_system:
		noise_system.noise_emitted.connect(_on_noise_emitted)
	_waypoints = $"../LevelGreybox/Geometry".find_children("Waypoint*", "Marker3D", false, false)
	_waypoints.append_array(get_tree().get_nodes_in_group("entity_pacing_waypoints"))
	_exits = get_tree().get_nodes_in_group("entity_exits")
	set_physics_process(false)

func _on_round_started() -> void:
	if not multiplayer.is_server():
		return
	_on_session_reset()
	_active = true
	player_count = get_tree().get_node_count_in_group("players")
	_waiting_for_entry = true
	_dormant_lock = intro_duration
	_set_phase(Phase.DORMANT)
	set_physics_process(true)

func resume_after_entry() -> void:
	_waiting_for_entry = false

func _on_round_ended() -> void:
	if not multiplayer.is_server():
		return
	var was_active := phase != Phase.DORMANT
	_on_session_reset()
	if was_active:
		_set_phase(Phase.DORMANT)

func _on_session_reset() -> void:
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return
	_active = false
	set_physics_process(false)
	phase = Phase.DORMANT
	_phase_elapsed = 0.0
	player_count = 0
	_waiting_for_entry = false
	_dormant_lock = 0.0
	_calm_elapsed = 0.0
	_pending_milestone = 0
	_hunt_milestone = 0
	_clear_noise()
	_gaze_seconds.clear()
	_previous_positions.clear()
	_entity.enter_dormant()

func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		return
	var players: Array[CharacterBody3D] = []
	var participants := get_tree().get_nodes_in_group("players")
	player_count = participants.size()
	for player in participants:
		if player is CharacterBody3D and player.is_alive:
			players.append(player)
	if players.is_empty():
		return
	_phase_elapsed += delta
	noise_heat = maxf(0.0, noise_heat - HEAT_DECAY * delta)
	match phase:
		Phase.DORMANT:
			_tick_dormant(delta, players)
		Phase.STALKING:
			_tick_stalking(delta, players)
		Phase.HUNTING:
			_tick_hunting()
		Phase.COOLDOWN:
			_tick_cooldown(delta, players)

func _tick_dormant(delta: float, players: Array[CharacterBody3D]) -> void:
	if _waiting_for_entry:
		for player in players:
			if _entrance.overlaps_body(player):
				_waiting_for_entry = false
				break
		return
	_calm_elapsed += delta
	_dormant_lock = maxf(0.0, _dormant_lock - delta)
	if _dormant_lock > 0.0:
		return
	if _pending_milestone > 0 or _noise_pending:
		_start_requested_hunt(players)
		return
	var calm_limit := COOP_CALM_LIMIT if player_count > 1 else SOLO_CALM_LIMIT
	if calm_limit_override > 0.0:
		calm_limit = calm_limit_override
	if _calm_elapsed >= calm_limit:
		var spawn := _choose_spawn(players, STALK_MIN_DISTANCE)
		if spawn != Vector3.INF:
			var nearest := players[0]
			_previous_positions.clear()
			_gaze_seconds.clear()
			for player in players:
				_previous_positions[player.get_instance_id()] = player.global_position
				if spawn.distance_squared_to(player.global_position) < spawn.distance_squared_to(nearest.global_position):
					nearest = player
			_entity.start_stalking(spawn, nearest.global_position)
			_set_phase(Phase.STALKING, randf_range(8.0, 12.0))

func _tick_stalking(delta: float, players: Array[CharacterBody3D]) -> void:
	if _pending_milestone > 0 or _noise_pending:
		_start_requested_hunt(players)
		return
	if _phase_elapsed >= _phase_duration:
		_start_cooldown()
		return
	var eye := _entity.global_position + ENTITY_EYE_HEIGHT
	var gazed_long_enough := false
	for player in players:
		var id := player.get_instance_id()
		var position := player.global_position
		var movement: Vector3 = position - _previous_positions.get(id, position)
		_previous_positions[id] = position
		var camera: Camera3D = player.camera
		var clear_view := _entity.has_clear_view(camera.global_position, eye)
		var toward := eye - camera.global_position
		if clear_view and (-camera.global_transform.basis.z).dot(toward.normalized()) >= GAZE_DOT:
			_gaze_seconds[id] = _gaze_seconds.get(id, 0.0) + delta
			gazed_long_enough = gazed_long_enough or _gaze_seconds[id] >= GAZE_DURATION
		else:
			_gaze_seconds.erase(id)
		var approach := _entity.global_position - position
		approach.y = 0.0
		movement.y = 0.0
		if clear_view and player._is_sprinting and movement.length_squared() > 0.0004:
			if movement.normalized().dot(approach.normalized()) >= SPRINT_APPROACH_DOT:
				_begin_hunt(position, 0)
				return
	if gazed_long_enough:
		_start_cooldown()

func _tick_hunting() -> void:
	var sees_player := _entity.has_visible_target()
	if _pending_milestone > _hunt_milestone:
		_hunt_milestone = _pending_milestone
		_pending_milestone = 0
		_phase_duration = maxf(_phase_duration, _hunt_duration(_hunt_milestone))
		if not sees_player:
			_entity.start_hunting(_milestone_position)
	if _entity.finished_search() or (_phase_elapsed >= _phase_duration and not sees_player):
		_start_cooldown()

func _tick_cooldown(delta: float, players: Array[CharacterBody3D]) -> void:
	if _entity.is_retreat_fading():
		if _entity.retreat_fade_finished():
			_finish_cooldown()
		return
	if _is_retreat_visible(players):
		_retreat_unseen_elapsed = 0.0
		if _phase_elapsed >= RETREAT_LIMIT or _entity.reached_retreat_exit() or _entity.retreat_route_failed():
			_entity.start_retreat_fade(RETREAT_FADE_DURATION)
		return
	_retreat_unseen_elapsed += delta
	if _retreat_unseen_elapsed >= RETREAT_OCCLUSION_DURATION:
		_finish_cooldown()

func _is_retreat_visible(players: Array[CharacterBody3D]) -> bool:
	for player in players:
		for height: float in RETREAT_VISIBILITY_HEIGHTS:
			if _can_see_position(player, _entity.global_position + Vector3.UP * height):
				return true
	return false

func _finish_cooldown() -> void:
	_entity.enter_dormant()
	_dormant_lock = randf_range(20.0, 30.0) if player_count > 1 else randf_range(35.0, 45.0)
	_calm_elapsed = 0.0
	_set_phase(Phase.DORMANT)

func _start_cooldown() -> void:
	var exit_position := _entity.start_position
	var distance := INF
	for marker: Marker3D in _exits:
		var candidate_distance := _entity.global_position.distance_squared_to(marker.global_position)
		if candidate_distance < distance:
			distance = candidate_distance
			exit_position = marker.global_position
	_clear_noise()
	_retreat_unseen_elapsed = 0.0
	_entity.start_retreat(exit_position)
	_set_phase(Phase.COOLDOWN)

func request_restoration_tension(count: int, position: Vector3) -> void:
	_on_breaker_milestone(count, position)

func _on_breaker_milestone(count: int, position: Vector3) -> void:
	if not multiplayer.is_server():
		return
	if _active and count >= 2:
		_pending_milestone = count
		_milestone_position = position

func _on_noise_emitted(position: Vector3, _radius: float, loudness: float, _source: int) -> void:
	if not multiplayer.is_server():
		return
	if not _active or _waiting_for_entry or _dormant_lock > 0.0 or loudness < MIN_HEAT_LOUDNESS:
		return
	if phase != Phase.DORMANT and phase != Phase.STALKING:
		return
	_noise_position = position
	noise_heat += loudness
	var threshold := COOP_NOISE_THRESHOLD if player_count > 1 else SOLO_NOISE_THRESHOLD
	if noise_heat >= threshold:
		_noise_pending = true
		noise_heat = 0.0

func _start_requested_hunt(players: Array[CharacterBody3D]) -> void:
	var target := _milestone_position if _pending_milestone > 0 else _noise_position
	var spawn := Vector3.INF
	if phase == Phase.DORMANT:
		spawn = _choose_spawn(players, HUNT_MIN_SPAWN_DISTANCE, target)
		if spawn == Vector3.INF:
			return
	_begin_hunt(target, _pending_milestone, spawn)

func _begin_hunt(target: Vector3, milestone: int, spawn := Vector3.INF) -> void:
	_hunt_milestone = milestone
	_pending_milestone = 0
	_clear_noise()
	_entity.start_hunting(target, spawn)
	_set_phase(Phase.HUNTING, _hunt_duration(milestone))

func _hunt_duration(milestone: int) -> float:
	var base := 30.0 if player_count > 1 else 20.0
	return base + (5.0 if milestone >= 3 else 2.0)

func _choose_spawn(players: Array[CharacterBody3D], min_distance: float, hunt_target := Vector3.INF) -> Vector3:
	var best := Vector3.INF
	var best_score := INF
	for waypoint: Marker3D in _waypoints:
		var position := waypoint.global_position
		var nearest := INF
		for player in players:
			var offset := position - player.global_position
			nearest = minf(nearest, Vector2(offset.x, offset.z).length())
		if nearest < min_distance:
			continue
		var eye := position + ENTITY_EYE_HEIGHT
		var score := absf(nearest - 14.0)
		if hunt_target == Vector3.INF:
			for player in players:
				if _entity.has_clear_view(player.camera.global_position, eye):
					score -= 50.0
					break
		else:
			score = position.distance_to(hunt_target)
			for player in players:
				if _can_see_position(player, eye):
					score += 50.0
					break
		if score < best_score:
			best_score = score
			best = position
	return best

func _can_see_position(player: CharacterBody3D, position: Vector3) -> bool:
	var camera: Camera3D = player.camera
	return camera.is_position_in_frustum(position) and _entity.has_clear_view(camera.global_position, position)

func _clear_noise() -> void:
	noise_heat = 0.0
	_noise_pending = false

func _set_phase(next_phase: Phase, duration := 0.0) -> void:
	phase = next_phase
	_phase_duration = duration
	_phase_elapsed = 0.0
	print("[PacingDirector] Phase -> ", Phase.keys()[phase])
