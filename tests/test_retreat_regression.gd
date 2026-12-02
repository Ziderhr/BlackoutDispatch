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
	main._spawn_player(1)
	(main.get_node("GameManager") as GameManager).start_round()
	var player := main.get_node("Players/1") as CharacterBody3D
	player.set_physics_process(false)
	player.global_position = Vector3(8, 0, 12)
	var entity := main.get_node("Entity") as Entity
	var director := main.get_node("PacingDirector") as PacingDirector
	await create_timer(0.2).timeout

	entity.start_stalking(Vector3(13, 0, 15), player.global_position)
	player.head.look_at(entity.global_position + Vector3.UP * 1.65)
	director._start_cooldown()
	var observers: Array[CharacterBody3D] = [player]
	_check(director._can_see_position(player, entity.global_position + Vector3.UP * 1.65),
		"INC-04: la Entidad en retirada está en la vista de un jugador")
	director._phase_elapsed = PacingDirector.RETREAT_LIMIT
	director._tick_cooldown(1.0 / 60.0, observers)
	_check(entity.visible and director.phase == PacingDirector.Phase.COOLDOWN,
		"INC-04: el límite de retirada no oculta la Entidad de golpe frente al jugador")
	await create_timer(0.35).timeout
	var body := entity.get_node("Body") as MeshInstance3D
	var light := entity.get_node("Light") as OmniLight3D
	_check(entity.visible and body.transparency > 0.0 and body.transparency < 1.0
		and light.light_energy > 0.0 and light.light_energy < 0.55, "INC-04: cuerpo y luz se desvanecen gradualmente")
	await create_timer(0.7).timeout
	_check(not entity.visible and director.phase == PacingDirector.Phase.DORMANT and body.transparency == 0.0,
		"INC-04: el respiro empieza tras el desvanecimiento y se restablece la opacidad")

	var other := load("res://scenes/player.tscn").instantiate() as CharacterBody3D
	other.name = "2"
	main.get_node("Players").add_child(other)
	other.set_physics_process(false)
	other.global_position = Vector3(8.0, 0.0, 14.0)
	entity.start_stalking(Vector3(13, 0, 15), other.global_position)
	other.head.look_at(entity.global_position + Vector3.UP * 1.65)
	player.head.look_at(Vector3(1, 1.65, 9))
	director._start_cooldown()
	await create_timer(0.3).timeout
	_check(entity.visible and not entity.is_retreat_fading(),
		"INC-04: la retirada sigue visible si un segundo jugador mantiene contacto")
	other.head.look_at(Vector3(1, 1.65, 10))
	await create_timer(0.3).timeout
	_check(not entity.visible and director.phase == PacingDirector.Phase.DORMANT,
		"INC-04: al quedar fuera de la vista de ambos, la retirada termina")

	var exit := main.get_node("LevelGreybox/Geometry/YardExitEast") as Marker3D
	entity.start_stalking(Vector3(13, 0, 15), player.global_position)
	player.head.look_at(exit.global_position + Vector3.UP * 1.65)
	director._start_cooldown()
	entity.set_physics_process(false)
	entity.navigation_agent.get_next_path_position()
	entity.global_position = exit.global_position
	await physics_frame
	entity.navigation_agent.get_next_path_position()
	await physics_frame
	await physics_frame
	_check(entity.reached_retreat_exit() and entity.is_retreat_fading() and entity.visible,
		"INC-04: alcanzar una salida a la vista también inicia el desvanecimiento")
	(main.get_node("GameManager") as GameManager).reset_game()
	_check(not entity.visible and not entity.is_retreat_fading() and body.transparency == 0.0,
		"INC-04: Reintentar cancela el desvanecimiento y restaura los materiales")

	main.cleanup_session()
	await AudioDirector.wait_for_playback_release(self)
	main.free()
	await physics_frame
	print("RETREAT_REGRESSION_RESULT failures=", _failures)
	quit(0 if _failures == 0 else 1)
