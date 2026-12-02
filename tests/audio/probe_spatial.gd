extends SceneTree

var failures := 0
var world: Node3D
var camera: Camera3D
var director: AudioDirector
var dry: AudioEffectCapture
var send: AudioEffectCapture
var wet: AudioEffectCapture

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, description: String) -> void:
	if condition:
		print("PASS: ", description)
	else:
		failures += 1
		push_error("FAIL: " + description)

func _tap(bus: String, at := -1) -> AudioEffectCapture:
	var capture := AudioEffectCapture.new()
	capture.buffer_length = 2.0
	AudioServer.add_bus_effect(AudioServer.get_bus_index(bus), capture, at)
	return capture

func _rms(capture: AudioEffectCapture) -> float:
	var frames := capture.get_buffer(capture.get_frames_available())
	var power := 0.0
	for frame in frames:
		power += frame.length_squared()
	return linear_to_db(sqrt(power / maxf(1, frames.size() * 2)))

func _measure(label: String) -> Vector3:
	await create_timer(0.25).timeout
	for capture in [dry, send, wet]:
		capture.clear_buffer()
	await create_timer(0.36).timeout
	var levels := Vector3(_rms(dry), _rms(send), _rms(wet))
	print("SPATIAL ", label, " direct/send/reverb dBFS: ", levels)
	return levels

func _listen_at(position: Vector3, target: Vector3) -> void:
	camera.position = position
	camera.look_at(target)
	await physics_frame
	await process_frame

func _run() -> void:
	world = load("res://scenes/main.tscn").instantiate() as Node3D
	root.add_child(world)
	world.start_single_player()
	director = world.get_node("AudioDirector") as AudioDirector
	camera = Camera3D.new()
	world.add_child(camera)
	camera.make_current()
	dry = _tap("Props_World", 0)
	send = _tap("RoomReverb", 0)
	wet = _tap("RoomReverb")
	var emitter := AudioStreamPlayer3D.new()
	emitter.stream = load("res://assets/audio/bd024/relay/SFX_Relay_Hum_Loop.ogg")
	emitter.bus = &"Props_World"
	emitter.area_mask = AudioDirector.PROP_AREA_MASK
	emitter.unit_size = 3.0
	emitter.max_distance = 20.0
	world.add_child(emitter)
	var probes := [
		[Vector3(0, 1.6, 8.5), Vector3(0, 1.6, 11.5), 0.06],
		[Vector3(0, 1.6, 2.5), Vector3(0, 1.6, -0.5), 0.24],
		[Vector3(5.25, 1.6, -17.5), Vector3(5.25, 1.6, -14.5), 0.36],
	]
	for zone in probes.size():
		var probe: Array = probes[zone]
		emitter.position = probe[1]
		await _listen_at(probe[0], emitter.position)
		emitter.play()
		var levels := await _measure("zone_%d" % zone)
		_check(levels.x > -55 and levels.y > -75 and levels.z > -75, "zona %d emite señal directa y reverberada simultáneamente" % zone)
		var area := director.get_node("%s_Props_World" % AudioDirector.REVERB_ZONES[zone][0]) as Area3D
		_check(director._listener_zone == zone and is_equal_approx(area.reverb_bus_amount, probe[2]), "envío de la zona %d" % zone)
		emitter.stop()
		await create_timer(0.45).timeout

	emitter.position = Vector3(0, 1.6, 4.5)
	await _listen_at(Vector3(0, 1.6, 6.5), emitter.position)
	emitter.play()
	var yard := await _measure("same_source_yard")
	await _listen_at(Vector3(0, 1.6, 2.5), emitter.position)
	var inside := await _measure("same_source_interior")
	_check(yard.x > -55 and inside.x > -55 and inside.y > yard.y + 6.0, "dos perspectivas a igual distancia reciben reverberación distinta")
	emitter.stop()

	var door := world.get_node("LevelGreybox/MainEntranceDoor") as Door
	var door_sound := door.get_node("DoorSound") as OccludedAudioPlayer3D
	door.global_position = Vector3(0, 8, 0)
	var point := door_sound.global_position
	var wall := StaticBody3D.new()
	var shape_node := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4, 4, 0.2)
	shape_node.shape = box
	wall.add_child(shape_node)
	world.add_child(wall)
	wall.global_position = point + Vector3(0, 0, 2)
	await _listen_at(point + Vector3(0, 0, 4), point)
	door._apply_state(true, 1)
	await create_timer(0.18).timeout
	_check(door_sound.playing and door_sound.attenuation_filter_cutoff_hz == 1100.0 and door_sound.volume_db == -10.0,
		"el muro atenúa y filtra la puerta")
	var age := door_sound.get_playback_position()
	await _listen_at(point + Vector3(0, 0, -4), point)
	await create_timer(0.2).timeout
	_check(door_sound.playing and door_sound.get_playback_position() > age
		and door_sound.attenuation_filter_cutoff_hz == 3800.0 and door_sound.volume_db == -6.0,
		"el sonido en curso se abre al quitar el muro de la trayectoria")

	emitter.position = Vector3(0, 8, 0)
	await _listen_at(emitter.position + Vector3(0, 0, -4), emitter.position)
	emitter.play()
	var near := await _measure("range_4m")
	await _listen_at(emitter.position + Vector3(0, 0, -12), emitter.position)
	var far := await _measure("range_12m")
	await _listen_at(emitter.position + Vector3(0, 0, -22), emitter.position)
	var beyond := await _measure("range_22m")
	_check(near.x > far.x + 5.0 and beyond.x < -90.0, "atenuación a 4/12 m y silencio más allá de 20 m")
	emitter.stop()
	world.cleanup_session()
	await AudioDirector.wait_for_playback_release(self)
	print("SPATIAL_RESULT failures=", failures)
	quit(0 if failures == 0 else 1)
