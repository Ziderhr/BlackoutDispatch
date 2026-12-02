extends SceneTree

var _failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, description: String) -> void:
	if condition:
		print("PASS: ", description)
	else:
		_failures += 1
		push_error("FAIL: " + description)

func _run() -> void:
	var main := load("res://scenes/main.tscn").instantiate() as Node3D
	root.add_child(main)
	main._spawn_player(1)
	var player := main.get_node("Players/1") as CharacterBody3D
	player.set_physics_process(false)
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.0, 3.0, 0.3)
	shape.shape = box
	wall.position = Vector3(0.0, 1.5, -8.0)
	wall.add_child(shape)
	main.add_child(wall)
	await create_timer(0.2).timeout

	var entity := main.get_node("Entity") as Entity
	var last_seen := Vector3(0.0, 0.0, -7.4)
	player.global_position = last_seen
	entity.start_hunting(last_seen, Vector3(0.0, 0.0, -5.0))
	entity.set_physics_process(false)
	entity._update_perception(0.1)
	_check(entity._state == Entity.STATE_CHASE and entity._last_known_position == last_seen,
		"AI-01: The Relay adquiere un objetivo visible delante de la pared")
	player.global_position = Vector3(0.0, 0.0, -10.0)
	_check(not entity.has_visible_target(), "AI-01: la pared corta la visión aunque el jugador sigue cerca")
	entity._update_perception(0.1)
	entity._route_refresh_elapsed = entity.route_refresh_interval
	entity._update_destination()
	_check(entity._last_known_position == last_seen and entity._current_destination.distance_to(last_seen) < 0.15,
		"AI-01: la persecución conserva el último punto visible durante el plazo de búsqueda")

	entity._update_perception(entity.lose_sight_time)
	_check(entity._state == Entity.STATE_SEARCH and entity._last_known_position == last_seen,
		"AI-01: la búsqueda parte de la última posición vista")
	player.global_position = Vector3(0.0, 0.0, -7.0)
	entity._update_perception(0.1)
	_check(entity._state == Entity.STATE_CHASE and entity._last_known_position == player.global_position,
		"AI-01: recuperar visión permite actualizar el objetivo")

	main.cleanup_session()
	await AudioDirector.wait_for_playback_release(self)
	main.free()
	await physics_frame
	print("PERCEPTION_REGRESSION_RESULT failures=", _failures)
	quit(0 if _failures == 0 else 1)
