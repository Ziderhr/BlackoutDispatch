extends SceneTree

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, description: String) -> void:
	if condition:
		print("PASS: ", description)
	else:
		failures.append(description)
		push_error("FAIL: " + description)

func _run() -> void:
	var main := load("res://scenes/main.tscn").instantiate() as Node3D
	root.add_child(main)
	for audio in main.find_children("*", "AudioStreamPlayer3D", true, false):
		audio.stream = null
	var entity := main.get_node("Entity") as Entity
	var generator_door := main.get_node("LevelGreybox/GeneratorDoor") as Door
	await physics_frame
	await physics_frame
	entity.start_hunting(Vector3(0.0, 0.0, 0.0))
	entity._set_state(Entity.STATE_PATROL)
	entity._select_nearest_patrol_point()
	entity._set_patrol_destination()
	var start := entity.global_position
	for _frame in range(240):
		await physics_frame
	_check(entity._state == Entity.STATE_PATROL, "la IA permanece en patrulla antes de detectar un jugador")
	_check(entity.global_position.distance_to(start) > 2.0, "la entidad avanza físicamente entre sus puntos de patrulla")
	_check(not generator_door.is_open(), "la puerta del generador inicia cerrada")
	_check(not (generator_door.get_node("Collision") as CollisionShape3D).disabled, "la puerta cerrada bloquea físicamente el paso")

	entity._target = null
	entity._set_state(Entity.STATE_RETURN)
	entity._set_destination(Vector3(5.5, 0.0, -15.5))
	var door_opened := false
	var reached_generator := false
	for _second in range(12):
		for _frame in range(60):
			await physics_frame
		door_opened = door_opened or generator_door.is_open()
		if entity.global_position.distance_to(Vector3(5.5, 0.0, -15.5)) < 1.0:
			reached_generator = true
			break
	_check(door_opened, "la IA desbloquea la puerta cuando se atasca en el umbral")
	_check(reached_generator, "la entidad cruza el umbral y llega al generador")
	_check((generator_door.get_node("Collision") as CollisionShape3D).disabled, "la colisión de la puerta se desactiva al abrir")

	generator_door._apply_state.rpc(false, 1)
	await physics_frame
	_check(not generator_door.is_open() and (generator_door.get_node("Collision") as CollisionShape3D).disabled, "la puerta sigue transitable al iniciar el giro de cierre")
	await create_timer(generator_door.close_tween_time + 0.1).timeout
	_check(not (generator_door.get_node("Collision") as CollisionShape3D).disabled, "al cerrar, la puerta restaura su colisión")

	print("ENTITY_MOTION_RESULT failures=", failures.size())
	main.cleanup_session()
	await AudioDirector.wait_for_playback_release(self)
	main.free()
	await physics_frame
	quit(0 if failures.is_empty() else 1)
