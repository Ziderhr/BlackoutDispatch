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
	var entity := main.get_node("Entity") as Entity
	var agent := entity.navigation_agent
	var island := NavigationRegion3D.new()
	var mesh := NavigationMesh.new()
	mesh.vertices = PackedVector3Array([
		Vector3(-1, 0, 1), Vector3(1, 0, 1), Vector3(1, 0, -1), Vector3(-1, 0, -1),
	])
	mesh.add_polygon(PackedInt32Array([0, 1, 2, 3]))
	island.navigation_mesh = mesh
	island.position = Vector3(19, 0, 12)
	main.add_child(island)
	await create_timer(0.2).timeout
	var map := agent.get_navigation_map()

	var origin := Vector3(10.0, 0.0, 12.0)
	var outside := Vector3(19.0, 0.0, 12.0)
	entity.start_retreat(outside)
	entity.set_physics_process(false)
	entity.global_position = origin
	var partial := NavigationServer3D.map_get_path(map, origin, outside, true, agent.navigation_layers)
	_check(not partial.is_empty() and partial[-1].distance_to(outside) > 2.0,
		"NAV-01: una región aislada produce una ruta parcial desde el patio")
	if not partial.is_empty():
		agent.get_next_path_position()
		entity.global_position = partial[-1]
		await physics_frame
		agent.get_next_path_position()
		_check(not entity.reached_retreat_exit(),
			"NAV-01: el límite de la malla no cuenta como llegada a una salida inalcanzable")

	agent.navigation_layers = 2
	entity.start_retreat(Vector3(0.0, 0.0, -6.0))
	entity.set_physics_process(false)
	await physics_frame
	var missing := NavigationServer3D.map_get_path(map, entity.global_position, Vector3(0.0, 0.0, -6.0), true, 2)
	_check(missing.is_empty(), "NAV-01: una capa sin regiones devuelve una ruta vacía")
	agent.get_next_path_position()
	_check(not entity.reached_retreat_exit(), "NAV-01: una ruta vacía no cuenta como llegada")
	for _step in range(8):
		entity._update_stuck_recovery(entity.stuck_check_interval)
	_check(entity._route_retries == 2 and not entity._has_destination and not entity.reached_retreat_exit(),
		"NAV-01: la retirada sin ruta agota los reintentos sin simular llegada")

	main.cleanup_session()
	await AudioDirector.wait_for_playback_release(self)
	main.free()
	await physics_frame
	print("NAVIGATION_REGRESSION_RESULT failures=", _failures)
	quit(0 if _failures == 0 else 1)
