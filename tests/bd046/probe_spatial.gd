extends SceneTree

const SCENE := "res://scenes/bd046/grid.tscn"
const PLAN := preload("res://scripts/depth_slice/plan_space.gd")
const DATUM := Vector3(-32, 0, 25)
const ROOMS := {
	"Z0": [12, 9, 3.6, 32, 45.5], "Z1": [16, 14, 5.5, 32, 30],
	"Z2": [18, 14, 4.5, 11, 32], "Z3": [16, 12, 3.6, 52, 30],
}
const PORTALS := ["MainEntranceDoor", "HubReceptionDoor", "TransformersDoor", "HubWestDoor", "HubEastDoor",
	"GeneratorDoor", "TunnelReceptionDoor", "TunnelControlDoor", "TransformerShortcut", "SliceGate"]
var failures := 0
var world: Node3D
var level: Node3D
var nav: RID
var relay: Entity

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
	print("PASS: " if ok else "FAIL: ", label)

func _settle(frames := 5) -> void:
	for frame in frames:
		await physics_frame
		await process_frame

func _p(u: float, v: float, y := 0.0) -> Vector3:
	return PLAN.to_world(Vector2(u, v), DATUM) + Vector3.UP * y

func _route(from: Vector3, to: Vector3) -> PackedVector3Array:
	var path := NavigationServer3D.map_get_path(nav, from, to, true)
	return path if not path.is_empty() and path[-1].distance_to(to) < 0.12 else PackedVector3Array()

func _sweep(from: Vector3, to: Vector3, height := 2.45) -> bool:
	var capsule := CapsuleShape3D.new()
	capsule.height = height
	capsule.radius = 0.45
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule
	query.transform.origin = from + Vector3.UP * (height * 0.5 + 0.025)
	query.motion = to - from
	query.collision_mask = 1
	query.exclude = [relay.get_rid()]
	var space := world.get_world_3d().direct_space_state
	return space.intersect_shape(query, 1).is_empty() and space.cast_motion(query)[0] >= 0.999

func _walkable_route(from: Vector3, to: Vector3) -> bool:
	var path := _route(from, to)
	if path.is_empty():
		return false
	for i in range(1, path.size()):
		if not _sweep(path[i - 1], path[i]):
			print("Segmento bloqueado ", path[i - 1], " → ", path[i])
			return false
	return true

func _door(name: String) -> Door:
	return level.get_node(name) as Door

func _measure_shells() -> void:
	var grid := world.get_node("SpatialModules")
	_check(PLAN.EXTENT == Vector2(64, 50) and _p(0, 0) == DATUM and _p(64, 50) == Vector3(32, 0, -25),
		"marco BD-040 64 × 50, metros y norte −Z")
	for room: String in ROOMS:
		var slab := grid.get_node(room + "/Collision/Floor") as CollisionShape3D
		var ceiling := grid.get_node(room + "/Collision/Ceiling") as CollisionShape3D
		var bounds: Array = ROOMS[room]
		var size: Vector3 = slab.shape.size
		_check(is_equal_approx(size.x, bounds[0]) and is_equal_approx(size.z, bounds[1])
			and is_equal_approx(ceiling.global_position.y - ceiling.shape.size.y * 0.5, bounds[2])
			and slab.global_position.is_equal_approx(_p(bounds[3], bounds[4], -0.12)), room + " origen, suelo y altura BD-040")
	var pins := {
		"BreakerHallway": _p(6, 34.5, 1.4), "Breaker": _p(56.5, 32.5, 1.4),
		"IncidentRecord": _p(15.5, 27.5), "GeneratorRecord": _p(48, 26.5),
		"ExtractionZone": _p(32, 24.5, 1.1),
	}
	for pin: String in pins:
		_check(level.get_node(pin).global_position.is_equal_approx(pins[pin]), "anclaje BD-040 " + pin)
	for bounds in [["EastWest", Vector3(15.4, 0.24, 2.8)], ["NorthSouth", Vector3(2.8, 0.24, 7.6)]]:
		var floor_shape := grid.get_node("Z5NE/Collision/Floor" + bounds[0]) as CollisionShape3D
		_check(floor_shape.shape.size.is_equal_approx(bounds[1]), "ala de servicio 2,80 m " + bounds[0])
	for door_name: String in PORTALS:
		var shape := _door(door_name).get_node("Collision") as CollisionShape3D
		_check(shape.shape.size.is_equal_approx(Vector3(1.6, 2.8, 0.08)), "apertura 1,60 × 2,80 m " + door_name)

func _request_at(player: CharacterBody3D, node_name: String, at: Vector3) -> void:
	player.position = at + Vector3.UP * 0.04
	(level.get_node(node_name) as Interactable).request_interact(1)
	await _settle()

func _verify_endgame(campaign: Node, player: CharacterBody3D) -> void:
	var mission := world.get_node("GameManager")
	var b02 := level.get_node("Breaker")
	var audio := world.get_node("AudioDirector")
	await _request_at(player, "Breaker", _p(56.5, 31.4))
	_check(not b02.staged and not b02._is_on, "B-02 requiere panel de Z3 calibrado")
	await _request_at(player, "B02Auxiliary", _p(52.5, 32.52))
	_check(mission.aux_channel == 1, "el eco del canal I no activa el auxiliar")
	await _request_at(player, "B02Auxiliary", _p(52.5, 32.52))
	_check(mission.aux_channel == 2 and campaign.saves.inspect().data.checkpoint == "calibrated", "canal II guarda en Z3")
	await _request_at(player, "Breaker", _p(56.5, 31.4))
	_check(b02.staged and not b02._is_on, "primer paso de B-02 prepara sin energizar")
	var previous: WeakRef = weakref(world)
	player.set_alive(false)
	await _settle()
	world.get_node("UI/GameOverOverlay/RestartButton").pressed.emit()
	await campaign.chapter_started
	world = current_scene
	level = world.get_node("LevelGreybox")
	mission = world.get_node("GameManager")
	player = world.get_node("Players/1")
	relay = world.get_node("Entity")
	nav = relay.navigation_agent.get_navigation_map()
	audio = world.get_node("AudioDirector")
	_check(previous.get_ref() == null and mission.aux_channel == 2 and mission.breakers_activated == 1
		and not level.get_node("Breaker").staged, "Reintentar restaura el canal y descarta la preparación temporal de B-02")
	_check(world._shortcut.is_passable() and audio.route_pending and not world._purge_audio.playing,
		"Reintentar restaura el atajo y el audio continuo sin repetir la purga")
	await _request_at(player, "Breaker", _p(56.5, 31.4))
	await _request_at(player, "Breaker", _p(56.5, 31.4))
	await create_timer(0.8).timeout
	var hub := _p(32, 30)
	var airlock := _p(32, 24.5)
	_check(mission.extraction_enabled and _walkable_route(hub, airlock), "segundo paso conecta Hub y esclusa abierta")
	player.position = _p(32, 27.25, 0.04)
	world.toggle_exit_seal()
	_check(not world.exit_is_sealed(), "el mando no sella desde el lado del Hub")
	player.position = _p(32, 26.33, 0.04)
	world.toggle_exit_seal()
	_check(not world.exit_is_sealed(), "el mando exige despejar el umbral antes de cerrar")
	player.position = _p(32, 25.6, 0.04)
	world.toggle_exit_seal()
	world.toggle_exit_seal()
	await _settle()
	_check(not world.exit_is_sealed() and world._exit_link.enabled and _walkable_route(hub, airlock),
		"reversión rápida mantiene coherencia entre puerta y navegación")
	world.toggle_exit_seal()
	await create_timer(1.15).timeout
	_check(_route(hub, airlock).is_empty() and not _sweep(_p(32, 27.5), _p(32, 25.5)),
		"esclusa sellada bloquea Jolt y navegación")
	_check(campaign.saves.inspect().data.exit_sealed, "el estado sellado se guarda aunque ya exista el punto seguro")
	world.get_node("UI/PauseMenu").main_menu_btn.pressed.emit()
	world.get_node("UI/MainMenu").continue_btn.pressed.emit()
	await campaign.chapter_started
	world = current_scene
	level = world.get_node("LevelGreybox")
	player = world.get_node("Players/1")
	_check(world.exit_is_sealed() and not world._exit_link.enabled and world.get_node("GameManager").extraction_enabled
		and Vector2(player.position.x, player.position.z).distance_to(Vector2(0, 0.15)) < 0.1,
		"Continuar reaparece dentro de la esclusa sellada en Z1")

func _run() -> void:
	change_scene_to_file(SCENE)
	await scene_changed
	var campaign := root.get_node("GridCampaign")
	campaign.new_campaign()
	await campaign.chapter_started
	world = current_scene
	level = world.get_node("LevelGreybox")
	relay = world.get_node("Entity")
	nav = relay.navigation_agent.get_navigation_map()
	await _settle()
	_measure_shells()
	var player := world.get_node("Players/1") as CharacterBody3D
	_check(Vector2(player.position.x, player.position.z).is_equal_approx(Vector2(0, -24)), "Nueva partida aparece en (32,49)")
	for door_name: String in PORTALS.slice(0, 6):
		var door := _door(door_name)
		var normal := door.global_basis.z
		var center := door.global_position
		_check(door.is_passable() and _sweep(center - normal, center + normal)
			and _sweep(center + normal, center - normal), "gálibo en ambos sentidos " + door_name)
	var reception := _p(32, 45)
	var hub := _p(32, 32)
	var control := _p(49, 33.5)
	var inside_tunnel := _p(45, 45)
	var extraction := _p(32, 24.5)
	_check(_walkable_route(reception, control) and _walkable_route(control, reception), "ruta inicial Z0 ↔ Z1 ↔ Z3")
	_check(_walkable_route(hub, _p(6, 33.2)) and _walkable_route(_p(17.8, 33), _p(16.5, 27.8)),
		"cápsula navega hacia B-01 y alrededor de maquinaria en Z2")
	_check(_route(reception, inside_tunnel).is_empty() and _route(hub, extraction).is_empty(), "túnel cerrado y extracción bloqueada")
	_check(not _sweep(_p(37, 45), _p(39, 45)) and not _sweep(_p(52, 35), _p(52, 37)), "ambas hojas del túnel bloquean Jolt al cerrar")
	_door("TunnelReceptionDoor").sync_initial_state(true)
	await _settle()
	_check(_walkable_route(reception, inside_tunnel) and not _sweep(_p(52, 35), _p(52, 37)), "Z0 abre acceso independiente al túnel")
	_door("MainEntranceDoor").sync_initial_state(false)
	await _settle()
	_check(_route(reception, control).is_empty(), "sin puerta Z3 no hay falso cruce entre salas")
	_door("TunnelControlDoor").sync_initial_state(true)
	await _settle()
	_check(_walkable_route(reception, control) and _walkable_route(control, reception), "alternativa completa Z0 ↔ Z5-NE ↔ Z3 con enlace al Hub cerrado")
	_check(_sweep(_p(37, 44.83), _p(39, 45.17)) and _sweep(_p(39, 45.17), _p(37, 44.83))
		and _sweep(_p(51.83, 35), _p(52.17, 37)) and _sweep(_p(52.17, 37), _p(51.83, 35)),
		"A+B atraviesa ambos accesos en diagonal y en ambos sentidos")
	_check(not _sweep(_p(37, 45), _p(39, 45), 2.9) and not _sweep(_p(52, 37), _p(52, 35), 2.9),
		"ambos dinteles bloquean una cápsula de 2,90 m")
	_door("TunnelReceptionDoor").sync_initial_state(false)
	await _settle()
	_check(_route(reception, control).is_empty() and _walkable_route(control, inside_tunnel), "Z3 abre acceso independiente al túnel")
	_door("MainEntranceDoor").sync_initial_state(true)
	var main_west := _door("HubWestDoor")
	main_west.sync_initial_state(false)
	await _settle()
	_check(_route(hub, _p(17.8, 33)).is_empty() and not _sweep(_p(21, 27), _p(23, 27)), "atajo B-01 bloquea antes de purga")
	var b01 := level.get_node("BreakerHallway") as LightSwitch
	player.position = b01.position + Vector3(0, -1.35, 1.0)
	b01.request_interact(1)
	await create_timer(0.8).timeout
	_check(_walkable_route(hub, _p(17.8, 33)) and _sweep(_p(21, 27), _p(23, 27)), "purga abre el atajo físico y su ruta alternativa")
	var cover_a := _p(9.3, 28)
	var cover_b := _p(11.8, 28)
	_check(relay.has_clear_view(cover_a + Vector3.UP * 1.65, cover_b + Vector3.UP * 1.65)
		and not relay.has_clear_view(cover_a + Vector3.UP * 0.94, cover_b + Vector3.UP * 0.94)
		and _walkable_route(cover_a, cover_b), "cobertura baja oculta al agacharse y A+B tiene un rodeo")
	for point in [Vector2(28, 23), Vector2(36, 23), Vector2(9, 25), Vector2(52, 24)]:
		_check(not _sweep(_p(point.x, point.y + 1), _p(point.x, point.y - 0.5)), "mantenimiento sellado en %s" % str(point))
	await _verify_endgame(campaign, player)
	world.prepare_campaign_unload()
	await AudioDirector.wait_for_playback_release(self)
	unload_current_scene()
	await process_frame
	print("BD046_SPATIAL_RESULT failures=", failures)
	quit(1 if failures else 0)
