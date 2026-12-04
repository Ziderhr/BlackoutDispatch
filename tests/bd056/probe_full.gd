extends "res://tests/bd048/probe_route.gd"

const INTRO := preload("res://scripts/bd051/intro.gd")

var _report_path := ""
var _segment := "menu"
var _frames := {}
var _memory := {}
var _transitions := {}
var _last_sample := 0
var _last_memory := 0
var _forward_plus := false
var _sample_signal: Signal

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	mode = args[0] if not args.is_empty() else "live"
	_report_path = args[1] if args.size() > 1 else ""
	_forward_plus = DisplayServer.get_name() != "headless" and RenderingServer.get_current_rendering_method() == "forward_plus"
	if DisplayServer.get_name() != "headless" and not _check(_forward_plus, "renderer Forward+"):
		quit(1)
		return
	var service := root.get_node(_campaign_target())
	var menu_started := Time.get_ticks_usec()
	_sample_signal = RenderingServer.frame_post_draw if _forward_plus else process_frame
	_sample_signal.connect(_sample)
	change_scene_to_file(_scene_path())
	await scene_changed
	await _phase_ready()
	_transitions["abrir_menu_ms"] = _elapsed(menu_started)
	await create_timer(2.0).timeout
	if await _play_intro(service):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		level = current_scene.get_node("LevelGreybox")
		mission = current_scene.get_node("GameManager")
		player = current_scene.get_node("Players/1")
		if mode != "live":
			current_scene.get_node("PacingDirector").set_physics_process(false)
		began = Time.get_ticks_msec()
		await _route()
		_check(mission.victory and service.save_summary().finished, "extracción y guardado de victoria")
	var elapsed := _elapsed(menu_started)
	_segment = "cierre"
	current_scene.prepare_campaign_unload()
	await AudioDirector.wait_for_playback_release(self)
	unload_current_scene()
	await process_frame
	await AudioDirector.wait_for_playback_release(self)
	_sample_signal.disconnect(_sample)
	_write_report(elapsed)
	print("BD056_FULL_RESULT mode=%s elapsed_ms=%.1f failures=%d" % [mode, elapsed, failures])
	quit(1 if failures else 0)

func _campaign_target() -> String:
	return "PrologueCampaign"

func _scene_path() -> String:
	return "res://scenes/bd051/grid.tscn"

func _phase_ready() -> void:
	await physics_frame
	await process_frame

func _play_intro(service: Node) -> bool:
	var start := Time.get_ticks_usec()
	_segment = "carga_intro"
	current_scene.get_node("UI/MainMenu").single_player_btn.pressed.emit()
	await service.chapter_started
	_transitions["menu_a_intro_ms"] = _elapsed(start)
	var intro := current_scene
	player = intro.get_node("Layout/Approach/Follow/Cabin/Seat/1")
	_segment = "intro_camioneta"
	for moment in range(4):
		await create_timer(8.0).timeout
		player.apply_mouse_look(Vector2(30.0 if moment % 2 == 0 else -30.0, 0.0))
	while intro.phase == INTRO.Phase.APPROACH:
		await process_frame
	if not _check(service.save_summary().checkpoint == "gear", "camioneta recorrida en tiempo real y aparcamiento guardado"):
		return false
	_segment = "intro_equipo"
	if not await _intro_use(intro._controls[&"flashlight"]) or not await _intro_use(intro._controls[&"diagnostics"]):
		return false
	if not _check(intro.equipment.flashlight and intro.equipment.diagnostics, "equipo completo en el mismo viaje"):
		return false
	start = Time.get_ticks_usec()
	if not await _intro_use(intro._controls[&"exit"]):
		return false
	_transitions["salida_camioneta_ms"] = _elapsed(start)
	_segment = "intro_exterior"
	if not await _walk([Vector2(0, -14.6)]):
		return false
	start = Time.get_ticks_usec()
	if not await _intro_use(intro._controls[&"reader"]):
		return false
	var gate := intro.get_node("Layout/Exterior/Gate/Collision") as CollisionShape3D
	await create_timer(0.48).timeout
	_transitions["apertura_recepcion_ms"] = _elapsed(start)
	if not _check(gate.disabled, "compuerta libera la colisión tras abrir"):
		return false
	_segment = "intro_recepcion"
	if not await _walk([Vector2(0, -18.04)]):
		return false
	if not _check(not intro.get_node("Layout/Atmosphere/ExteriorFX/RainParticles").emitting, "lluvia se detiene en recepción"):
		return false
	if not await _intro_use(intro._controls[&"lift"]):
		return false
	if not _check(service.save_summary().checkpoint == "lift", "se guarda el montacargas"):
		return false
	_segment = "intro_descenso"
	# Advance no animations here. The benchmark includes the whole 50-second descent.
	for moment in range(5):
		await create_timer(8.0).timeout
		player.apply_mouse_look(Vector2(40.0 if moment % 2 == 0 else -40.0, 4.0))
	while intro.phase == INTRO.Phase.DESCENT:
		await process_frame
	await create_timer(0.48).timeout
	_segment = "carga_grid"
	start = Time.get_ticks_usec()
	# Crossing the handoff changes the scene while the old avatar is moving.
	Input.action_press("move_forward")
	player.rotation.y = 0.0
	while is_instance_valid(intro) and _elapsed(start) < 5000:
		await physics_frame
	Input.action_release("move_forward")
	while service.is_transitioning():
		await process_frame
	_transitions["desembarco_a_grid_ms"] = _elapsed(start)
	_segment = "grid_recepcion"
	var grid := current_scene
	return _check(grid.scene_file_path == _scene_path() and service.save_summary().checkpoint == "entry"
		and grid.get_node("Players/1")._transmission_key == "bd051.landing_line",
		"Z0 recibe el checkpoint y la línea final del prólogo")

func _intro_use(target: Interactable) -> bool:
	var offset: Vector3 = target.global_position - player.head.global_position
	player.rotation.y = atan2(-offset.x, -offset.z)
	player.head.rotation.x = atan2(offset.y, Vector2(offset.x, offset.z).length())
	for frame in 4:
		await _phase_ready()
	player.interact_ray.force_raycast_update()
	if not _check(player.interact_ray.get_collider() == target, "rayo de campaña llega a " + str(target.get_parent().name)):
		return false
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.device = 0
		event.keycode = KEY_E
		event.physical_keycode = KEY_E
		event.pressed = pressed
		Input.parse_input_event(event)
	for frame in 4:
		await _phase_ready()
	return true

func _capture(name: String) -> void:
	match name:
		"02-transformadores": _segment = "grid_b01_a_b02"
		"03-control": _segment = "grid_b02_a_extraccion"
		"04-extraccion": _segment = "victoria"

func _elapsed(start: int) -> float:
	return (Time.get_ticks_usec() - start) / 1000.0

func _sample() -> void:
	var now := Time.get_ticks_usec()
	if _last_sample:
		if not _frames.has(_segment):
			_frames[_segment] = PackedFloat64Array()
		_frames[_segment].append((now - _last_sample) / 1000.0)
	_last_sample = now
	if _forward_plus and now - _last_memory >= 250000:
		_last_memory = now
		var bytes := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)
		_memory[_segment] = maxi(_memory.get(_segment, 0), bytes)

func _statistics(frames: PackedFloat64Array) -> Dictionary:
	var sorted := frames.duplicate()
	sorted.sort()
	var sum := 0.0
	var stalls := 0
	for frame in sorted:
		sum += frame
		if frame > 50.0:
			stalls += 1
	var count := sorted.size()
	var slow_count := maxi(1, ceili(count * 0.01))
	var slow_ms := 0.0
	for index in range(count - slow_count, count):
		slow_ms += sorted[index]
	return {
		"frames": count, "fps_promedio": 1000.0 * count / sum,
		"fps_1pct_low": 1000.0 * slow_count / slow_ms,
		"ms_promedio": sum / count, "ms_p95": sorted[ceili(count * 0.95) - 1],
		"ms_p99": sorted[ceili(count * 0.99) - 1], "ms_max": sorted[-1],
		"frames_mayores_50ms": stalls,
	}

func _write_report(elapsed: float) -> void:
	var segments := {}
	var all := PackedFloat64Array()
	for key in _frames:
		var frames: PackedFloat64Array = _frames[key]
		segments[key] = _statistics(frames)
		segments[key]["vram_pico_estimado_bytes"] = _memory.get(key) if _forward_plus else null
		all.append_array(frames)
	var summary := _statistics(all)
	summary["vram_pico_estimado_bytes"] = _memory.values().max() if _forward_plus else null
	var report := {
		"tipo": "forward_plus" if _forward_plus else "headless_frecuencia_del_bucle",
		"display": DisplayServer.get_name(), "renderer": RenderingServer.get_current_rendering_method() if _forward_plus else null,
		"gpu": RenderingServer.get_video_adapter_name() if _forward_plus else null,
		"resolucion": str(root.size), "fps_limit": Engine.max_fps,
		"vsync": DisplayServer.window_get_vsync_mode() if _forward_plus else null,
		"duracion_ms": elapsed, "recorrido_mision_m": travel, "modo": mode,
		"fallos": failures, "transiciones_ms": _transitions,
		"total": summary, "segmentos": segments,
	}
	var json := JSON.stringify(report, "\t")
	if _report_path.is_empty():
		print(json)
	else:
		var handle := FileAccess.open(_report_path, FileAccess.WRITE)
		if _check(handle != null, "escribe el informe de rendimiento"):
			handle.store_string(json + "\n")
