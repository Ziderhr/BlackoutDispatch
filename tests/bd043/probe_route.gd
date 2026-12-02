extends SceneTree

const SCENE := "res://scenes/vertical_slice/slice_01.tscn"
var player: CharacterBody3D
var level: Node3D
var mission: GameManager
var travel := 0.0
var failures := 0
var began := 0
var mode := ""
var capture_directory := ""

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> bool:
	if not ok:
		failures += 1
	print("PASS: " if ok else "FAIL: ", message)
	return ok

func _walk(points: Array[Vector2]) -> bool:
	player.head.rotation.x = 0.0
	Input.action_press("move_forward")
	var previous := Vector2(player.position.x, player.position.z)
	for point in points:
		var deadline := Time.get_ticks_msec() + 6500
		while player.is_alive:
			var location := Vector2(player.position.x, player.position.z)
			travel += location.distance_to(previous)
			previous = location
			var offset := point - location
			if offset.length() < 0.12:
				break
			if Time.get_ticks_msec() > deadline:
				Input.action_release("move_forward")
				return _check(false, "ruta bloqueada %s → %s" % [player.position, point])
			player.rotation.y = atan2(-offset.x, -offset.y)
			await physics_frame
	Input.action_release("move_forward")
	return _check(player.is_alive, "ruta recorrida hasta %s" % points.back())

func _interact(name: String) -> bool:
	var target := level.get_node(name) as Interactable
	var center := (target.get_node("Collision") as CollisionShape3D).global_position
	var offset: Vector3 = center - player.head.global_position
	player.rotation.y = atan2(-offset.x, -offset.z)
	player.head.rotation.x = atan2(offset.y, Vector2(offset.x, offset.z).length())
	await physics_frame
	await process_frame
	player.interact_ray.force_raycast_update()
	if not _check(player.interact_ray.get_collider() == target, "interacción física " + name):
		return false
	var event := InputEventAction.new()
	event.action = "interact"
	event.pressed = true
	Input.parse_input_event(event)
	event = InputEventAction.new()
	event.action = "interact"
	Input.parse_input_event(event)
	await physics_frame
	await process_frame
	return true

func _capture(name: String) -> void:
	if capture_directory.is_empty():
		return
	await RenderingServer.frame_post_draw
	var result := root.get_texture().get_image().save_png(capture_directory.path_join(name + ".png"))
	_check(result == OK, "captura " + name)

func _route() -> void:
	await _capture("01-Z0-acceso")
	if not await _walk([Vector2(0, 7), Vector2(0, 6.35)]) or not await _interact("MainEntranceDoor"):
		return
	if not await _walk([Vector2(0, 2.15)]):
		return
	if mode == "explore":
		if not await _walk([Vector2(-3.1, 1.2)]) or not await _interact("ArchiveRecord"):
			return
	else:
		if not await _walk([Vector2(-2.2, 1.7)]):
			return
	if not await _walk([Vector2(-4.0, -1.2)]) or not await _interact("BreakerHallway"):
		return
	await _capture("02-Z1-B01")
	if not await _walk([Vector2(0, 0.5), Vector2(0, -11.75), Vector2(5, -11.73)]):
		return
	if mode == "explore":
		if not await _walk([Vector2(7.35, -11.65)]) or not await _interact("IncidentRecord") or not await _walk([Vector2(5, -11.70)]):
			return
	if not await _interact("GeneratorDoor") or not await _walk([Vector2(5.13, -16.36)]):
		return
	if mode == "explore":
		if not await _walk([Vector2(6.30, -16.1)]) or not await _interact("GeneratorRecord") or not await _walk([Vector2(5.13, -16.36)]):
			return
	if not await _interact("Breaker") or not await _interact("Breaker"):
		return
	for frame in 4:
		if mission.extraction_enabled:
			break
		await process_frame
	_check(mission.extraction_enabled and mission.breakers_activated == 2, "B-02 desbloquea extracción con 2/2")
	await _capture("03-Z3-resonancia")
	if not await _walk([Vector2(5.14, -11.72), Vector2(13.95, -11.72)]):
		return
	var deadline := Time.get_ticks_msec() + 11000
	while not mission.victory and not mission.defeat and Time.get_ticks_msec() < deadline:
		await physics_frame
	_check(mission.victory, "extracción tras su contador de ocho segundos")
	await _capture("04-Z5-extraccion")

func _run() -> void:
	Engine.max_fps = 120
	var args := OS.get_cmdline_user_args()
	mode = args[0]
	if args.size() > 1:
		capture_directory = args[1]
		print("VISUAL ", RenderingServer.get_current_rendering_method(), " ", RenderingServer.get_video_adapter_name())
	for action in ["move_forward", "move_back", "move_left", "move_right", "interact", "ui_cancel"]:
		InputMap.action_erase_events(action)
	var service := root.get_node("SliceCampaign")
	change_scene_to_file(SCENE)
	await scene_changed
	current_scene.get_node("UI/MainMenu").single_player_btn.pressed.emit()
	await service.chapter_started
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	began = Time.get_ticks_msec()
	level = current_scene.get_node("LevelGreybox")
	mission = current_scene.get_node("GameManager")
	player = current_scene.get_node("Players/1")
	await _route()
	var elapsed := (Time.get_ticks_msec() - began) / 1000.0
	_check(mission.victory, "misión completada")
	print("BD043_ROUTE_RESULT mode=%s elapsed=%.3f meters=%.2f failures=%d" % [mode, elapsed, travel, failures])
	current_scene.prepare_campaign_unload()
	await AudioDirector.wait_for_playback_release(self)
	unload_current_scene()
	await process_frame
	await AudioDirector.wait_for_playback_release(self)
	quit(1 if failures else 0)
