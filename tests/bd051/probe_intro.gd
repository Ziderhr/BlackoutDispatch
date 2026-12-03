extends SceneTree

const GRID := "res://scenes/bd051/grid.tscn"
const INTRO := preload("res://scripts/bd051/intro.gd")
var service: Node
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
	print("PASS: " if ok else "FAIL: ", label)

func _steps(count := 4) -> void:
	for step in count:
		await physics_frame
		await process_frame

func _key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.device = 0
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)

func _tap(code: Key) -> void:
	_key(code, true)
	_key(code, false)
	await _steps()

func _use(world: Node, id: StringName) -> void:
	var player: CharacterBody3D = world._player
	var target: Interactable = world._controls[id]
	var point := target.global_position - (player.head as Node3D).global_position
	player.rotation.y = atan2(-point.x, -point.z)
	player.head.rotation.x = atan2(point.y, Vector2(point.x, point.z).length())
	await _steps()
	player.interact_ray.force_raycast_update()
	_check(player.interact_ray.get_collider() == target, "apuntar con el rayo de campaña a " + str(id))
	await _tap(KEY_E)

func _walk(world: Node, target: Vector2) -> void:
	var player: CharacterBody3D = world._player
	player.head.rotation.x = 0.0
	var deadline := Time.get_ticks_msec() + 6000
	_key(KEY_W, true)
	var arrived := false
	while is_instance_valid(world) and world == current_scene and Time.get_ticks_msec() < deadline:
		var delta := target - Vector2(player.position.x, player.position.z)
		if delta.length() < 0.12:
			arrived = true
			break
		player.rotation.y = atan2(-delta.x, -delta.y)
		await physics_frame
	_key(KEY_W, false)
	_check(arrived or current_scene != world, "marcha de campaña hasta %s" % target)
	await _steps()

func _menu() -> void:
	_key(KEY_F10, true)
	_key(KEY_F10, false)
	await scene_changed
	await _steps()

func _resume() -> void:
	current_scene.get_node("UI/MainMenu").continue_btn.pressed.emit()
	await service.chapter_started
	await _steps()

func _scene_path() -> String:
	return GRID

func _result_prefix() -> String:
	return "BD051"

func _prepare_intro(_world: Node) -> void:
	pass

func _before_skip(_mode: String) -> void:
	pass

func _run() -> void:
	var mode := OS.get_cmdline_user_args()[0]
	change_scene_to_file(_scene_path())
	await scene_changed
	service = root.get_node("PrologueCampaign")
	if mode == "legacy":
		await _legacy()
	else:
		current_scene.get_node("UI/MainMenu").single_player_btn.pressed.emit()
		await service.chapter_started
		if mode in ["route", "swap"]:
			await _full_intro()
		else:
			await _before_skip(mode)
			await _skip(KEY_ESCAPE if mode == "escape" else KEY_SPACE)
	if is_instance_valid(current_scene):
		current_scene.prepare_campaign_unload()
	await AudioDirector.wait_for_playback_release(self)
	unload_current_scene()
	await process_frame
	print("%s_INTRO_RESULT mode=%s failures=%d" % [_result_prefix(), mode, failures])
	quit(1 if failures else 0)

func _full_intro() -> void:
	var world := current_scene
	_prepare_intro(world)
	var player: CharacterBody3D = world._player
	_check(world.phase == INTRO.Phase.APPROACH and player.locomotion_locked
		and player.get_script().resource_path == "res://scripts/player.gd", "vehículo en marcha con avatar de campaña")
	var seat := player.position
	var starting_z: float = player.global_position.z
	var yaw: float = player.rotation.y
	var event := InputEventMouseMotion.new()
	event.relative = Vector2(50.0, -32.0)
	if DisplayServer.get_name() == "headless":
		player.apply_mouse_look(event.relative)
	else:
		Input.parse_input_event(event)
	await _steps()
	_key(KEY_W, true)
	world._timeline.advance(2.8)
	await _steps()
	_key(KEY_W, false)
	_check(player.position.distance_to(seat) < 0.001 and player.global_position.z < starting_z - 1.0, "el asiento acompaña al vehículo sin caminar")
	_check(absf(player.rotation.y - yaw) > 0.02, "ratón libre en cabina, yaw %.3f → %.3f" % [yaw, player.rotation.y])
	_check(player.transmission_label.text.contains("Dispatch"), "Dispatch tiene subtítulos")
	world._timeline.advance(12.0)
	await _steps()
	_check(player.transmission_label.text.contains("Daniel Reyes"), "la conversación alterna a Daniel")
	await _tap(KEY_F)
	_check(not player.flashlight.visible, "F está bloqueada hasta recoger la linterna")
	world._timeline.advance(50.0)
	await _steps()
	_check(world.phase == INTRO.Phase.GEAR and service.saves.inspect().data.checkpoint == "gear", "estacionar abre recogida y guarda")
	await _use(world, &"flashlight")
	await _tap(KEY_F)
	_check(world.equipment.flashlight and player.flashlight.visible and not world.equipment.diagnostics,
		"linterna recogida, F habilitada y módulo todavía pendiente")
	await _menu()
	await _resume()
	world = current_scene
	_prepare_intro(world)
	_check(world.phase == INTRO.Phase.GEAR and world.equipment.flashlight and not world.equipment.diagnostics
		and not world._timeline.is_playing(), "Continuar conserva recogida parcial sin repetir el viaje")
	await _use(world, &"diagnostics")
	await _use(world, &"exit")
	_check(world.phase == INTRO.Phase.EXTERIOR and not world._player.locomotion_locked
		and service.saves.inspect().data.equipment.diagnostics, "equipamiento completo y paso a movimiento exterior")
	await _walk(world, Vector2(0.0, -14.6))
	await _use(world, &"reader")
	await _check_access(world)
	await _menu()
	await _resume()
	world = current_scene
	_prepare_intro(world)
	_check(world.phase == INTRO.Phase.EXTERIOR and world.access_granted, "Continuar reconstruye la compuerta abierta")
	await _walk(world, Vector2(0, -15))
	await _walk(world, Vector2(0, -18.04))
	_check_reception(world)
	await _use(world, &"lift")
	_check(world.phase == INTRO.Phase.DESCENT and service.saves.inspect().data.checkpoint == "lift"
		and world.get_node("Layout/Lift/FrontGate/Collision").disabled == false, "descenso guardado con la jaula cerrada")
	await _menu()
	await _resume()
	world = current_scene
	_prepare_intro(world)
	_check(world.phase == INTRO.Phase.DESCENT and world._timeline.is_playing(), "Continuar reanuda desde el inicio del descenso")
	_check_lift_resume(world)
	await _walk(world, Vector2(-0.50, -18.44))
	world._timeline.advance(26.0)
	await _steps()
	_check(world._title.visible and world.get_node("Layout/ShaftMotion").position.y > 11.0, "título y movimiento del pozo durante el descenso")
	world._timeline.advance(50.0)
	await _steps()
	await _check_landing(world)
	await _walk(world, Vector2(0, -22.7))
	if current_scene == null or current_scene.scene_file_path != _scene_path():
		await service.chapter_started
	await _check_grid(false)

func _skip(code: Key) -> void:
	var checkpoint: String = service.saves.inspect().data.checkpoint
	var world := current_scene
	_key(code, true)
	await create_timer(0.28).timeout
	_key(code, false)
	await _steps()
	_check(current_scene == world and service.saves.inspect().data.checkpoint == checkpoint, "una pulsación corta no omite la introducción")
	_key(code, true)
	var deadline := Time.get_ticks_msec() + 5500
	while is_instance_valid(world) and Time.get_ticks_msec() < deadline:
		await process_frame
	if is_instance_valid(world):
		print("skip active=", Input.is_action_pressed("intro_skip"), " elapsed=", world._skip_elapsed, " process=", world.is_processing(), " errors=", service.message_key)
	_key(code, false)
	await _steps(8)
	if current_scene.scene_file_path == _scene_path():
		await _check_grid(true)
	else:
		_check(false, "omisión sostenida cambia a The Grid")

func _check_access(world: Node) -> void:
	_check(world.access_granted and world.get_node("Layout/Exterior/Gate/Collision").disabled, "lector abre físicamente la compuerta")

func _check_reception(_world: Node) -> void:
	pass

func _check_lift_resume(_world: Node) -> void:
	pass

func _check_landing(world: Node) -> void:
	_check(world.phase == INTRO.Phase.LANDING and not world._title.visible
		and world._player.transmission_label.text.contains("Daniel Reyes"), "apertura al desembarcar con la última línea")

func _check_arrival_story(_player: CharacterBody3D, _skipped: bool) -> void:
	pass

func _check_grid(skipped: bool) -> void:
	var state: Dictionary = service.saves.inspect().data
	_check(current_scene.scene_file_path == _scene_path() and state.chapter == "grid_bd046" and state.checkpoint == "entry"
		and state.completed.has("bd051_intro") and state.equipment.flashlight and state.equipment.diagnostics,
		"guardado de Z0 confirmado con equipamiento completo")
	var player: CharacterBody3D = current_scene.get_node("Players/1")
	_check(Vector2(player.position.x, player.position.z).distance_to(Vector2(0, -24)) < 0.20 and not player.locomotion_locked,
		"llegada en (32,49) con control completo")
	await _check_arrival_story(player, skipped)
	current_scene.get_node("UI/PauseMenu").main_menu_btn.pressed.emit()
	await _resume()
	_check(current_scene.scene_file_path == _scene_path() and not current_scene.get_node("Players/1").locomotion_locked,
		"Continuar en Z0 no vuelve a la introducción")

func _legacy() -> void:
	var definition := load("res://scenes/bd048/grid.tres") as CampaignChapterDefinition
	var old := definition.entry_state()
	old.checkpoint = "calibrated"
	old.aux_channel = 2
	old.breakers = ["b01"]
	_check(service.saves.write_snapshot(old) == OK, "fixture de guardado BD-048")
	service.refresh_save()
	await _resume()
	_check(current_scene.scene_file_path == _scene_path() and current_scene.get_node("GameManager").aux_channel == 2
		and current_scene.get_node("GameManager").breakers_activated == 1, "recupera guardado BD-048 directamente en Z3")
