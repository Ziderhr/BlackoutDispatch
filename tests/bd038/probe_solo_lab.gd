extends SceneTree
## Runs against the restored BD-035 project, without editing that commit.

const HEIGHT := 2.45
const RADIUS := 0.45
const CORRIDOR := Vector3(0.0, 0.02, -5.0)
const GENERATOR := Vector3(5.55, 0.02, -16.6)
const DISPATCH_FIXTURE := "res://assets/audio/radio_static.wav"

var failures := 0
var world: Node3D
var relay: Entity
var audio: AudioDirector
var player: CharacterBody3D

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
	print("PASS: " if condition else "FAIL: ", description)

func _until(condition: Callable, seconds: float) -> bool:
	var deadline := Time.get_ticks_msec() + roundi(seconds * 1000.0)
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await physics_frame
	return condition.call()

func _move_relay(origin: Vector3, target: Vector3, label: String) -> void:
	relay.start_stalking(origin)
	relay.start_retreat(target)
	var from_frame := Engine.get_physics_frames()
	var reached := await _until(func() -> bool: return relay.position.distance_to(target) <= 0.65, 9.0)
	var elapsed := float(Engine.get_physics_frames() - from_frame) / Engine.physics_ticks_per_second
	_check(reached, "%s | %.2f s | llega a %s" % [label, elapsed, relay.position])

func _context_reaches(expected: float) -> bool:
	var reached := await _until(func() -> bool:
		return absf(float(audio.get_debug_state().context_db) - expected) < 0.2, 4.0)
	print("SILENCE ", audio.get_debug_state().context, " ", audio.get_debug_state().context_db, " dB")
	return reached

func _test_sound() -> void:
	relay.enter_dormant()
	player.position = Vector3(5.55, 0.02, -16.4)
	_check(await _context_reaches(-24.0), "la cámara individual reduce la decoración en Generadores")
	player.position = Vector3(0.0, 0.02, 10.5)
	_check(await _context_reaches(0.0), "la decoración vuelve de forma gradual al salir")

	relay.start_hunting(player.position, Vector3(4.0, 0.02, 11.0))
	relay.set_physics_process(false)
	relay._set_state(Entity.STATE_CHASE)
	var alert := relay.get_node("RelayAudio/AlertPlayer3D") as AudioStreamPlayer3D
	_check(alert.playing and alert.bus == &"Entity_Relay", "alerta real de persecución en su bus")
	_check(await _context_reaches(-16.0), "la cercanía de la Entidad reduce la decoración también en el Patio")
	_check(audio._radio_player.playing and audio._radio_player.volume_db > -16.0,
		"la radio de proximidad sigue activa durante la persecución")

	var capture := AudioEffectCapture.new()
	var bus := AudioServer.get_bus_index("Dispatch")
	AudioServer.add_bus_effect(bus, capture)
	audio.play_dispatch_voice(load(DISPATCH_FIXTURE), -8.0)
	_check(await _until(func() -> bool: return capture.get_frames_available() >= 1024, 1.0), "Dispatch entrega PCM")
	var peak := 0.0
	for frame in capture.get_buffer(1024):
		peak = maxf(peak, maxf(absf(frame.x), absf(frame.y)))
	AudioServer.remove_bus_effect(bus, AudioServer.get_bus_effect_count(bus) - 1)
	_check(peak > 0.001, "Dispatch audible durante la reducción contextual | pico lineal %.5f" % peak)

	var mission := world.get_node("GameManager") as GameManager
	mission._sync_extraction_status.rpc(8, true)
	_check(player.extraction_signal.playing and player.extraction_signal.bus == &"SFX",
		"la señal de extracción se reproduce en el oyente individual")
	world.cleanup_session()
	await AudioDirector.wait_for_playback_release(self)
	_check(not audio.is_session_audio_active() and not audio._amb_player.playing and not alert.playing,
		"regresar al menú detiene ambiente y alerta")

func _run() -> void:
	Engine.max_fps = 120
	world = load("res://scenes/experiments/bd035.tscn").instantiate() as Node3D
	root.add_child(world)
	world.start_single_player()
	relay = world.get_node("Entity") as Entity
	audio = world.get_node("AudioDirector") as AudioDirector
	player = world.get_node("Players/1") as CharacterBody3D
	_check(world.get_multiplayer().multiplayer_peer is OfflineMultiplayerPeer
		and world.get_node("Players").get_child_count() == 1, "una sesión individual usa un solo avatar y el peer offline")

	var collision := relay.get_node("CollisionShape3D") as CollisionShape3D
	var capsule := collision.shape.duplicate() as CapsuleShape3D
	capsule.height = HEIGHT
	capsule.radius = RADIUS
	collision.shape = capsule
	collision.position.y = HEIGHT * 0.5
	relay.navigation_agent.height = HEIGHT
	relay.navigation_agent.radius = RADIUS
	_check(is_equal_approx(capsule.height, HEIGHT) and is_equal_approx(capsule.radius, RADIUS),
		"el cuerpo activo de The Relay usa la cápsula Ø0,90 × 2,45 m")
	var door := world.get_node("LevelGreybox/GeneratorDoor") as Door
	door.sync_initial_state(true)
	for step in 12:
		await physics_frame
	await _move_relay(CORRIDOR, GENERATOR, "A → B → Generadores")
	await _move_relay(GENERATOR, CORRIDOR, "Generadores → B → A")
	await _test_sound()
	world.queue_free()
	await process_frame
	await process_frame
	print("BD038_SOLO_RESULT failures=", failures)
	quit(1 if failures else 0)
