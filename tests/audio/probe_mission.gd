extends SceneTree

var world: Node3D
var player: CharacterBody3D
var pacing: PacingDirector
var rules: GameManager
var ambient: Node3D
var level: Node3D
var audio: AudioDirector
var started := 0
var prev_phase := -1
var prev_breakers := -1
var prev_waiting := true
var prev_extraction := false
var last_tick := 0
var events := 0
var radio_events := 0
var cumulative_radio_wraps := 0
var previous_radio_position := -1.0
var mode := ""
var frame_ms: Array[float] = []
var process_ms: Array[float] = []
var previous_frame_usec := 0

func _initialize() -> void:
	call_deferred("_run")

func _time() -> float:
	return (Time.get_ticks_msec() - started) / 1000.0

func _log(label: String, details: Variant = "") -> void:
	print("%.3f %s " % [_time(), label], details)

func _observe() -> void:
	var now := Time.get_ticks_usec()
	if previous_frame_usec > 0 and _time() > 2.0:
		frame_ms.append((now - previous_frame_usec) / 1000.0)
		process_ms.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
	previous_frame_usec = now
	if pacing.phase != prev_phase:
		prev_phase = pacing.phase
		_log("PHASE", PacingDirector.Phase.keys()[pacing.phase])
	if prev_waiting and not pacing._waiting_for_entry and not rules.victory and not rules.defeat:
		prev_waiting = false
		_log("BUILDING_ENTRY")
	if rules.breakers_activated != prev_breakers:
		prev_breakers = rules.breakers_activated
		_log("BREAKERS", prev_breakers)
	if not prev_extraction and rules._extraction_elapsed > 0.0:
		prev_extraction = true
		_log("EXTRACTION_START")
	elif prev_extraction and rules._extraction_elapsed <= 0.0 and not rules.victory:
		prev_extraction = false
		_log("EXTRACTION_INTERRUPTED")
	var radio_position := audio._radio_player.get_playback_position()
	if audio._radio_player.playing and radio_position + 2.0 < previous_radio_position:
		cumulative_radio_wraps += 1
		_log("RADIO_WRAP", [previous_radio_position, radio_position])
	previous_radio_position = radio_position

func _ambient_tick() -> void:
	var now := Time.get_ticks_msec()
	var p := ambient._audio as AudioStreamPlayer3D
	var path := p.stream.resource_path if p.playing and p.stream else ""
	if path.ends_with("/radio_static.wav"):
		radio_events += 1
	events += 1
	_log("AMBIENT_CYCLE", [float(now - last_tick) / 1000.0, path])
	last_tick = now

func _walk(target: Vector2) -> bool:
	var deadline := Time.get_ticks_msec() + 4500
	player.head.rotation.x = 0.0
	Input.action_press("move_forward")
	while player.is_alive:
		var location := Vector2(player.position.x, player.position.z)
		var toward := target - location
		if toward.length() <= 0.095:
			Input.action_release("move_forward")
			return true
		if Time.get_ticks_msec() >= deadline:
			break
		player.rotation.y = atan2(-toward.x, -toward.y)
		await physics_frame
	Input.action_release("move_forward")
	_log("FAILED_WALK", [target, player.position, player.is_alive])
	return false

func _route(points: Array[Vector2]) -> bool:
	for target in points:
		if not await _walk(target):
			return false
	return true

func _interact(name: String) -> bool:
	var target := level.get_node(name) as Interactable
	var col := target.get_node("Collision") as CollisionShape3D
	var vector: Vector3 = col.global_position - player.head.global_position
	player.rotation.y = atan2(-vector.x, -vector.z)
	player.head.rotation.x = atan2(vector.y, Vector2(vector.x, vector.z).length())
	await physics_frame
	await physics_frame
	player.interact_ray.force_raycast_update()
	if player.interact_ray.get_collider() != target:
		_log("FAILED_INTERACT", [name, player.position, player.interact_ray.get_collider()])
		return false
	var event := InputEventAction.new()
	event.action = "interact"
	event.pressed = true
	Input.parse_input_event(event)
	event = InputEventAction.new()
	event.action = "interact"
	Input.parse_input_event(event)
	_log("INTERACT", name)
	await create_timer(0.10).timeout
	return true

func _play_mission() -> bool:
	if not await _route([Vector2(0, 8), Vector2(0, 6.35)]):
		return false
	if not await _interact("MainEntranceDoor") or not await _route([Vector2(0, 2.2), Vector2(-3.3, 0.9)]):
		return false
	if not await _interact("ArchiveRecord") or not await _route([Vector2(-4, -1.3)]):
		return false
	if not await _interact("BreakerHallway"):
		return false
	if mode == "explore":
		if not await _route([Vector2(0, 2.2), Vector2(0, 11.3), Vector2(-2.0, 12.5)]):
			return false
		player.rotation.y = 0.0
		var deadline := Time.get_ticks_msec() + 72000
		while player.is_alive and Time.get_ticks_msec() < deadline and pacing.phase != PacingDirector.Phase.STALKING:
			await physics_frame
		if pacing.phase != PacingDirector.Phase.STALKING:
			_log("FAILED_STALK")
			return false
		await create_timer(0.5).timeout
		if not await _route([Vector2(0, 11.3), Vector2(0, 2.2)]):
			return false
		while pacing.phase == PacingDirector.Phase.STALKING or pacing.phase == PacingDirector.Phase.COOLDOWN:
			await physics_frame
		_log("RESPIRO_POST_ACECHO", pacing._dormant_lock)
	if not await _route([Vector2(0, 1), Vector2(5.0, 1), Vector2(8.5, 1), Vector2(8.5, -0.3)]):
		return false
	if not await _interact("BreakerOffice"):
		return false
	if not await _route([Vector2(8.5, 1), Vector2(5, 1), Vector2(0, 1), Vector2(0, -11.9), Vector2(5, -11.9)]):
		return false
	if not await _interact("GeneratorDoor") or not await _route([Vector2(5, -16.2)]):
		return false
	if not await _interact("Breaker"):
		return false
	if not await _route([Vector2(5, -11.9), Vector2(0, -11.9), Vector2(0, 2.0), Vector2(0, 6.40)]):
		return false
	if mode == "explore":
		var ready_by := Time.get_ticks_msec() + 50000
		while player.is_alive and not rules.victory and Time.get_ticks_msec() < ready_by and pacing.phase == PacingDirector.Phase.DORMANT:
			await physics_frame
	if not await _walk(Vector2(0, 11.0)):
		return false
	var final_deadline := Time.get_ticks_msec() + 12000
	while not rules.victory and not rules.defeat and Time.get_ticks_msec() < final_deadline:
		await physics_frame
	return rules.victory

func _run() -> void:
	mode = OS.get_cmdline_user_args()[0]
	if DisplayServer.get_name() == "headless":
		Engine.max_fps = 120
	# Keep physical input on the desktop from changing a measured route.
	for action in ["move_forward", "move_back", "move_left", "move_right", "interact", "ui_cancel"]:
		InputMap.action_erase_events(action)
	world = load("res://scenes/main.tscn").instantiate() as Node3D
	root.add_child(world)
	pacing = world.get_node("PacingDirector")
	rules = world.get_node("GameManager")
	level = world.get_node("LevelGreybox")
	ambient = world.get_node("AmbientEventDirector")
	audio = world.get_node("AudioDirector")
	started = Time.get_ticks_msec()
	last_tick = started
	world.get_node("UI/MainMenu").single_player_btn.pressed.emit()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	player = world.get_node("Players/1")
	ambient._event_timer.timeout.connect(_ambient_tick)
	process_frame.connect(_observe)
	rules.round_ended.connect(func() -> void: _log("ROUND_END", ["victory", rules.victory, "defeat", rules.defeat]))
	await create_timer(0.3).timeout
	var ok := await _play_mission()
	_log("MISSION_RESULT", [mode, ok, rules.breakers_activated, cumulative_radio_wraps, events, radio_events])
	process_frame.disconnect(_observe)
	frame_ms.sort()
	process_ms.sort()
	print("PERF frames=", frame_ms.size(),
		" frame_p50_ms=", frame_ms[frame_ms.size() / 2],
		" frame_p95_ms=", frame_ms[int(frame_ms.size() * 0.95)],
		" process_p50_ms=", process_ms[process_ms.size() / 2],
		" process_p95_ms=", process_ms[int(process_ms.size() * 0.95)])
	world.cleanup_session()
	await create_timer(0.4).timeout
	quit(0 if ok else 1)
