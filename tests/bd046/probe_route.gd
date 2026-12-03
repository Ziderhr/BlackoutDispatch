extends "res://tests/bd043/probe_route.gd"

const GRID := "res://scenes/bd046/grid.tscn"

func _run() -> void:
	Engine.max_fps = 90
	var args := OS.get_cmdline_user_args()
	mode = args[0]
	if args.size() > 1:
		capture_directory = args[1]
	for action in ["move_forward", "move_back", "move_left", "move_right", "interact", "field_map", "crouch"]:
		InputMap.action_erase_events(action)
	var service := root.get_node(_campaign_target())
	change_scene_to_file(_scene_path())
	await scene_changed
	await _begin_round(service)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	began = Time.get_ticks_msec()
	level = current_scene.get_node("LevelGreybox")
	mission = current_scene.get_node("GameManager")
	player = current_scene.get_node("Players/1")
	# Verify spatial controls deterministically. The spatial probe separately
	# checks routes, sight and collision for the live enemy capsule.
	if mode != "live":
		current_scene.get_node("PacingDirector").set_physics_process(false)
	await _route()
	var elapsed := (Time.get_ticks_msec() - began) / 1000.0
	_check(mission.victory, "misión completada")
	print("%s_ROUTE_RESULT mode=%s elapsed=%.3f meters=%.2f failures=%d" % [_result_prefix(), mode, elapsed, travel, failures])
	current_scene.prepare_campaign_unload()
	await AudioDirector.wait_for_playback_release(self)
	unload_current_scene()
	await process_frame
	quit(1 if failures else 0)

func _begin_round(service: Node) -> void:
	current_scene.get_node("UI/MainMenu").single_player_btn.pressed.emit()
	await service.chapter_started

func _campaign_target() -> String:
	return "GridCampaign"

func _scene_path() -> String:
	return GRID

func _result_prefix() -> String:
	return "BD046"

func _plan(points: Array[Vector2]) -> bool:
	var world_points: Array[Vector2] = []
	for point in points:
		world_points.append(Vector2(point.x - 32, 25 - point.y))
	return await _walk(world_points)

func _wait_power(total: int) -> void:
	for frame in 8:
		if mission.breakers_activated == total:
			return
		await process_frame

func _route() -> void:
	await _capture("01-recepcion")
	if mode == "tunnel":
		if not await _plan([Vector2(36.4, 48.4)]) or not await _interact("FieldMap"):
			return
		var close_map := InputEventAction.new()
		close_map.action = "field_map"
		close_map.pressed = true
		Input.parse_input_event(close_map)
	if not await _plan([Vector2(32, 46), Vector2(32, 32), Vector2(17.9, 32),
		Vector2(17.9, 38.15), Vector2(4.7, 38.15), Vector2(4.7, 33.25), Vector2(6, 33.25)]):
		return
	if not await _interact("BreakerHallway"):
		return
	await _wait_power(1)
	_check(mission.breakers_activated == 1 and current_scene.get_node("AudioDirector").route_pending, "B-01 habilita retorno parcial")
	await _capture("02-transformadores")
	if not await _plan([Vector2(7, 29), Vector2(12, 29), Vector2(12, 28.1)]):
		return
	if mode == "tunnel":
		if not await _plan([Vector2(14.7, 28.3)]) or not await _interact("IncidentRecord"):
			return
	if not await _plan([Vector2(18.4, 28.3), Vector2(18.4, 27), Vector2(26, 27), Vector2(30, 28.3)]):
		return
	if _via_tunnel():
		if not await _plan([Vector2(32, 34), Vector2(32, 45), Vector2(36.8, 45)]) or not await _interact("TunnelReceptionDoor"):
			return
		if not await _plan([Vector2(39.35, 45)]) or not await _interact("TunnelReceptionDoor/NearControl"):
			return
		await create_timer(1.10).timeout
		_check(not level.get_node("TunnelReceptionDoor").is_passable(), "se puede cerrar desde el interior de Z5-NE con E")
		if not await _interact("TunnelReceptionDoor/NearControl"):
			return
		await create_timer(0.7).timeout
		_check(level.get_node("TunnelReceptionDoor").is_passable(), "se puede reabrir desde el mismo mando")
		if not await _plan([Vector2(52, 45), Vector2(52, 37.25)]) or not await _interact("TunnelControlDoor"):
			return
		if not await _plan([Vector2(52, 35.20)]):
			return
		if mode == "tunnel":
			if not await _interact("TunnelControlDoor/NearControl"):
				return
			await create_timer(1.10).timeout
			_check(not level.get_node("TunnelControlDoor").is_passable(), "se puede cerrar desde Z3 con E")
		if not await _plan([Vector2(51.45, 34.75), Vector2(52.5, 34.75),
			Vector2(53.5, 34.75), Vector2(53.5, 32.52), Vector2(52.5, 32.52)]):
			return
	else:
		if not await _plan([Vector2(32, 30), Vector2(48.8, 30), Vector2(52.5, 30.3), Vector2(52.5, 32.52)]):
			return
	if not await _interact("B02Auxiliary") or not await _interact("B02Auxiliary"):
		return
	_check(mission.aux_channel == 2, "el panel de Z3 confirma el canal II")
	if not await _plan([Vector2(53.6, 32.15), Vector2(56.5, 32.0), Vector2(56.5, 31.4)]):
		return
	if not await _interact("Breaker") or not await _interact("Breaker"):
		return
	await _wait_power(2)
	_check(mission.extraction_enabled and mission.breakers_activated == 2, "B-02 deja la extracción en Z1 disponible")
	await _capture("03-control")
	if not await _return_from_control():
		return
	if mode == "tunnel":
		if not await _plan([Vector2(48.3, 27.5)]) or not await _interact("GeneratorRecord"):
			return
		if not await _plan([Vector2(48, 30)]):
			return
	if not await _plan([Vector2(32, 30), Vector2(32, 25.65)]) or not await _interact("ExitSeal"):
		return
	_check(mission.exit_sealed and not current_scene._exit_link.enabled, "mando interior sella y desactiva el enlace")
	if not await _plan([Vector2(32, 24.5)]):
		return
	var deadline := Time.get_ticks_msec() + 11000
	while not mission.victory and not mission.defeat and Time.get_ticks_msec() < deadline:
		await physics_frame
	_check(mission.victory, "se conserva la extracción de ocho segundos de BD-044")
	await _capture("04-extraccion")

func _return_from_control() -> bool:
	return await _plan([Vector2(55.5, 32.55), Vector2(53.25, 32.55), Vector2(53.1, 30), Vector2(49, 30)])

func _via_tunnel() -> bool:
	return mode == "tunnel"
