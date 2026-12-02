extends SceneTree

const SCENE := "res://scenes/depth_slice/depth.tscn"
const PLAN := preload("res://scripts/depth_slice/plan_space.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
	print("PASS: " if ok else "FAIL: ", message)

func _physics(steps: int = 4) -> void:
	for step in steps:
		await physics_frame
		await process_frame

func _press(action: String) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = true
	Input.parse_input_event(e)
	e = InputEventAction.new()
	e.action = action
	Input.parse_input_event(e)

func _route_exact(nav: RID, origin: Vector3, target: Vector3) -> bool:
	var path := NavigationServer3D.map_get_path(nav, origin, target, true, 1)
	return not path.is_empty() and path[-1].distance_to(target) < 0.2

func _free(world: Node3D, origin: Vector3, target: Vector3, height: float) -> bool:
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.45
	capsule.height = height
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule
	query.transform.origin = origin + Vector3.UP * (height * 0.5 + 0.025)
	query.motion = target - origin
	query.collision_mask = 1
	query.exclude = [world.get_node("Entity").get_rid()]
	var space := world.get_world_3d().direct_space_state
	return space.intersect_shape(query, 1).is_empty() and space.cast_motion(query)[0] >= 0.999

func _use(player: CharacterBody3D, target: Interactable) -> void:
	player.position = target.position + Vector3(0, -target.position.y + 0.04, 0.82)
	target.request_interact(1)
	await _physics()

func _run() -> void:
	Engine.max_fps = 90
	var start := Vector3(-32, 0, 25)
	var opposite := PLAN.to_world(Vector2(64, 50), start)
	_check(opposite == Vector3(32, 0, -25) and is_equal_approx(start.distance_to(opposite), Vector2(64, 50).length()),
		"cuadrícula 1 m/unidad y norte −Z en el datum provisional")
	var angle := deg_to_rad(37)
	var point := Vector2(16.5, 18.4)
	_check(point.distance_to(PLAN.to_plan(PLAN.to_world(point, start, angle), start, angle)) < 0.0001,
		"la transformación e inversa conservan coordenadas con orientación calibrada")

	var service := root.get_node("DepthCampaign")
	change_scene_to_file(SCENE)
	await scene_changed
	service.new_campaign()
	await service.chapter_started
	var world := current_scene as Node3D
	var level := world.get_node("LevelGreybox")
	var manager := world.get_node("GameManager") as GameManager
	var audio := world.get_node("AudioDirector") as AudioDirector
	var pacing := world.get_node("PacingDirector") as PacingDirector
	var player := world.get_node("Players/1") as CharacterBody3D
	var relay := world.get_node("Entity") as Entity
	var aux := level.get_node("B02Auxiliary") as Interactable
	var map := level.get_node("FieldMap") as Interactable
	var b1 := level.get_node("BreakerHallway") as LightSwitch
	var b2 := level.get_node("Breaker") as LightSwitch
	await _physics(12)
	_check(_route_exact(relay.navigation_agent.get_navigation_map(), Vector3(0, 0, -5), Vector3(-8.5, 0, -7.3)),
		"la navegación conecta pasillo A y sala auxiliar")
	var lintel := level.get_node("Geometry/AuxLintel") as CSGBox3D
	_check(is_equal_approx(lintel.size.z, 1.50) and is_equal_approx(lintel.position.y - lintel.size.y / 2.0, 2.80),
		"vano físico de servicio 1,50 × 2,80 m")
	_check(_free(world, Vector3(0, 0, -7.40), Vector3(-2.7, 0, -7.63), 2.45)
		and _free(world, Vector3(-2.7, 0, -7.63), Vector3(0, 0, -7.40), 2.45)
		and not _free(world, Vector3(0, 0, -7.55), Vector3(-2.7, 0, -7.55), 2.90),
		"Jolt valida cápsula A+B en ambos sentidos y bloquea sobrealtura")

	await _use(player, aux)
	_check(manager.aux_channel == 0, "el auxiliar requiere B-01")
	await _use(player, map)
	_check(world._map.visible and manager.map_found, "consultar el plano de campo lo incorpora")
	_press("field_map")
	await _physics()
	_check(not world._map.visible, "M cierra el plano sin pausar la partida")
	await _use(player, b1)
	_check(manager.breakers_activated == 1 and audio.route_pending and pacing.calm_limit_override == 24.0,
		"B-01 enciende la capa progresiva de Resonancia y modifica el ritmo local")
	player.position = Vector3(-4.1, 0.04, -7.55)
	await _physics(6)
	_check(audio._conduit_heard and audio._conduit.playing and audio._conduit.bus == &"Props_World",
		"la Resonancia parcial se oye en el conducto por el bus espacial")
	await _use(player, b2)
	_check(not b2.staged and not b2._is_on, "B-02 guía al auxiliar y no permite saltarse la calibración")
	await _use(player, aux)
	_check(manager.aux_channel == 1 and aux.lamps[0].visible, "canal I da retroalimentación ámbar")
	await _use(player, b2)
	_check(not b2.staged and not b2._is_on, "el eco equivocado no prepara el retorno")
	await _use(player, aux)
	var saved := service.saves.inspect() as Dictionary
	_check(manager.aux_channel == 2 and aux.lamps[1].visible and saved.data.checkpoint == "calibrated"
		and saved.data.aux_channel == 2 and saved.data.field_map, "canal II y mapa persistidos en el punto seguro")

	player.position = Vector3(-9.9, 0.03, -7.6)
	Input.action_press("crouch")
	await _physics()
	_check(player.crouched and is_equal_approx(player.get_node("CollisionShape3D").shape.height, 1.12), "C encoge la cápsula del jugador")
	var old_light: bool = player.flashlight.visible
	_press("toggle_flashlight")
	await _physics()
	_check(player.flashlight.visible != old_light and is_equal_approx(player.concealment_factor(), 0.72),
		"F conserva la linterna y agacharse a oscuras reduce el alcance de percepción")
	player.position = Vector3(-9.7, 0.01, -6.15)
	Input.action_release("crouch")
	await _physics()
	_check(player.crouched, "evita levantarse bajo la repisa")
	player.position = Vector3(-7.25, 0.02, -7)
	await _physics()
	_check(not player.crouched, "vuelve a altura normal con espacio libre")

	pacing.set_physics_process(false)
	relay.start_stalking(Vector3(-8.2, 0.02, -7.8), Vector3(-10.6, 0.02, -7.8))
	player.position = Vector3(-10.65, 0.01, -7.8)
	await _physics()
	var sees_standing := relay._has_line_of_sight_to(player)
	Input.action_press("crouch")
	await _physics()
	var sees_crouched := relay._has_line_of_sight_to(player)
	Input.action_release("crouch")
	_check(sees_standing and not sees_crouched, "el baffle oculta a un jugador agachado por oclusión física")
	relay.enter_dormant()

	var previous: WeakRef = weakref(world)
	player.set_alive(false)
	await _physics()
	world.get_node("UI/GameOverOverlay/RestartButton").pressed.emit()
	await service.chapter_started
	world = current_scene as Node3D
	player = world.get_node("Players/1")
	manager = world.get_node("GameManager")
	audio = world.get_node("AudioDirector")
	b2 = world.get_node("LevelGreybox/Breaker") as LightSwitch
	_check(previous.get_ref() == null and manager.aux_channel == 2 and manager.map_found
		and audio.route_pending and not audio._dispatch_player.playing and audio.resonance_remaining == 0,
		"reintentar reconstruye el mundo y el estado continuo sin repetir la locución o el pulso de B-01")
	await _use(player, b2)
	await _use(player, b2)
	_check(manager.extraction_enabled and not audio.route_pending and audio.resonance_remaining > 0,
		"B-02 confirma el retorno y permite salir")
	var seal := world.get_node("LevelGreybox/ExitSeal") as Interactable
	await _use(player, seal)
	_check(manager.exit_sealed and not world._gate.allows_opening() and not world._exit_link.enabled,
		"el panel interior cierra el paso de la entidad durante la evasión")
	player.position = Vector3(11.8, 0.1, -11.7)
	await _physics(6)
	saved = service.saves.inspect()
	_check(saved.data.checkpoint == "powered" and saved.data.exit_sealed, "Z5 guarda el estado del cierre")
	var old_world: WeakRef = weakref(world)
	world.get_node("UI/PauseMenu").main_menu_btn.pressed.emit()
	world.get_node("UI/MainMenu").continue_btn.pressed.emit()
	await service.chapter_started
	world = current_scene as Node3D
	_check(old_world.get_ref() == null and world.exit_is_sealed() and not world._exit_link.enabled
		and world.get_node("GameManager").extraction_enabled, "Continuar conserva la salida sellada y la extracción disponible")
	world.prepare_campaign_unload()
	await AudioDirector.wait_for_playback_release(self)
	unload_current_scene()
	await process_frame
	await AudioDirector.wait_for_playback_release(self)
	print("BD044_DEPTH_RESULT failures=", failures)
	quit(1 if failures else 0)
