extends "res://tests/bd043/probe_route.gd"

func _run() -> void:
	Engine.max_fps = 90
	var args := OS.get_cmdline_user_args()
	mode = args[0]
	if args.size() > 1:
		capture_directory = args[1]
		print("VISUAL ", RenderingServer.get_current_rendering_method(), " ", RenderingServer.get_video_adapter_name())
	for action in ["move_forward", "move_back", "move_left", "move_right", "interact", "field_map", "crouch", "toggle_flashlight"]:
		InputMap.action_erase_events(action)
	var service := root.get_node("DepthCampaign")
	change_scene_to_file("res://scenes/depth_slice/depth.tscn")
	await scene_changed
	current_scene.get_node("UI/MainMenu").single_player_btn.pressed.emit()
	await service.chapter_started
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	began = Time.get_ticks_msec()
	level = current_scene.get_node("LevelGreybox")
	mission = current_scene.get_node("GameManager")
	player = current_scene.get_node("Players/1")
	await _depth_route()
	var elapsed := (Time.get_ticks_msec() - began) / 1000.0
	_check(mission.victory, "misión completada")
	print("BD044_ROUTE_RESULT mode=%s elapsed=%.3f meters=%.2f failures=%d" % [mode, elapsed, travel, failures])
	current_scene.prepare_campaign_unload()
	await AudioDirector.wait_for_playback_release(self)
	unload_current_scene()
	await process_frame
	await AudioDirector.wait_for_playback_release(self)
	quit(1 if failures else 0)

func _depth_route() -> void:
	if not await _walk([Vector2(0, 7), Vector2(0, 6.35)]) or not await _interact("MainEntranceDoor"):
		return
	if not await _walk([Vector2(0, 2.15), Vector2(-2.2, 1.7)]):
		return
	if mode == "explore":
		if not await _walk([Vector2(-3.1, 1.2)]) or not await _interact("ArchiveRecord"):
			return
		if not await _walk([Vector2(-1.85, -1.15)]) or not await _interact("FieldMap"):
			return
		await _capture("01-plano-campo")
		_press_action("field_map")
	if not await _walk([Vector2(-4.0, -1.2)]) or not await _interact("BreakerHallway"):
		return
	if not await _walk([Vector2(0, 0.5), Vector2(0, -7.55), Vector2(-7.65, -7.55), Vector2(-8.75, -8.55)]):
		return
	if not await _interact("B02Auxiliary") or not await _interact("B02Auxiliary"):
		return
	await _capture("02-auxiliar-II")
	if mode == "explore":
		_press_action("toggle_flashlight")
		if not await _walk([Vector2(-8.75, -9.11), Vector2(-10.65, -9.11)]):
			return
		Input.action_press("crouch")
		if not await _walk([Vector2(-10.65, -7.80), Vector2(-10.65, -9.11)]):
			Input.action_release("crouch")
			return
		Input.action_release("crouch")
		_press_action("toggle_flashlight")
		if not await _walk([Vector2(-8.75, -9.11), Vector2(-7.65, -7.55)]):
			return
	if not await _walk([Vector2(0, -7.55), Vector2(0, -11.75), Vector2(5, -11.73)]):
		return
	if mode == "explore":
		if not await _walk([Vector2(7.35, -11.65)]) or not await _interact("IncidentRecord") or not await _walk([Vector2(5, -11.70)]):
			return
	if not await _interact("GeneratorDoor") or not await _walk([Vector2(5.13, -16.36)]):
		return
	if not await _interact("Breaker") or not await _interact("Breaker"):
		return
	for frame in 4:
		if mission.extraction_enabled:
			break
		await process_frame
	_check(mission.extraction_enabled, "B-02 acepta el canal II y desbloquea Z5")
	_sprint(mode == "explore")
	var reached := await _walk([Vector2(5.14, -11.72), Vector2(10.15, -11.72)])
	_sprint(false)
	if not reached or not await _interact("ExitSeal"):
		return
	if not await _walk([Vector2(13.95, -11.72)]):
		return
	var deadline := Time.get_ticks_msec() + 11000
	while not mission.victory and not mission.defeat and Time.get_ticks_msec() < deadline:
		await physics_frame
	_check(mission.victory, "extracción con ocho segundos continuos")
	await _capture("03-extraccion")

func _press_action(action: String) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	Input.parse_input_event(event)
	event = InputEventAction.new()
	event.action = action
	Input.parse_input_event(event)

func _sprint(pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_SHIFT
	event.physical_keycode = KEY_SHIFT
	event.pressed = pressed
	Input.parse_input_event(event)
