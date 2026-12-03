extends SceneTree
## Real key events from a standard keyboard device. No Input.action_press bypass.

var failures := 0
var player: CharacterBody3D

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
	print("PASS: " if ok else "FAIL: ", label)

func _settle(frames: int) -> void:
	for frame in frames:
		await physics_frame
		await process_frame

func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.device = 0
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)

func _move(codes: Array[Key]) -> Vector3:
	var start := player.position
	for code in codes:
		_key(code, true)
	await _settle(24)
	for code in codes:
		_key(code, false)
	var displacement := player.position - start
	await _settle(5)
	return displacement

func _run() -> void:
	var baseline := OS.get_cmdline_user_args().has("base")
	var scenario := "res://scenes/bd046/grid.tscn" if baseline else "res://scenes/bd048/grid_integrated.tscn"
	change_scene_to_file(scenario)
	await scene_changed
	var service := root.get_node("GridCampaign" if baseline else "IntegratedCampaign")
	service.new_campaign()
	await service.chapter_started
	current_scene.get_node("PacingDirector").set_physics_process(false)
	player = current_scene.get_node("Players/1")
	for point in [Vector3(0, 0.07, -20), Vector3(16, 0.07, -3.5)]:
		for yaw in [0.0, PI * 0.5]:
			player.position = point
			player.rotation.y = yaw
			await _settle(5)
			var lateral: Vector3 = player.global_basis.x
			var forward: Vector3 = -player.global_basis.z
			var left := await _move([KEY_A])
			var right := await _move([KEY_D])
			var front := await _move([KEY_W])
			var back := await _move([KEY_S])
			var diagonal := await _move([KEY_W, KEY_D])
			_check(left.dot(lateral) < -0.95 and absf(left.dot(forward)) < 0.08
				and right.dot(lateral) > 0.95 and absf(right.dot(forward)) < 0.08,
				"A/D opuestos con cámara a %d° y desplazamiento %.2f / %.2f en %s" % [rad_to_deg(yaw), left.dot(lateral), right.dot(lateral), point])
			_check(front.dot(forward) > 0.95 and back.dot(forward) < -0.95, "W/S válidos")
			_check(diagonal.dot(lateral) > 0.66 and diagonal.dot(forward) > 0.66
				and absf(diagonal.length() - right.length()) <= 0.24, "diagonal normalizada")
	print("BD048_MOVEMENT_RESULT baseline=%s failures=%d" % [baseline, failures])
	current_scene.prepare_campaign_unload()
	await AudioDirector.wait_for_playback_release(self)
	unload_current_scene()
	await process_frame
	quit(1 if failures else 0)
