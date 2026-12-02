extends SceneTree

var world: Node3D
const ALERT_PATH := "res://assets/audio/bd024/relay/SFX_Relay_Alert_Click_V3_A.wav"

var cam: Camera3D
var pre: AudioEffectCapture
var post: AudioEffectCapture
var wet: AudioEffectCapture
var output := ""

func _initialize() -> void:
	call_deferred("_run")

func _tap(bus: String, position := -1) -> AudioEffectCapture:
	var capture := AudioEffectCapture.new()
	capture.buffer_length = 9.0
	AudioServer.add_bus_effect(AudioServer.get_bus_index(bus), capture, position)
	return capture

func _dump(capture: AudioEffectCapture, name: String) -> void:
	var samples := capture.get_buffer(capture.get_frames_available())
	var file := FileAccess.open(output.path_join(name + ".f32"), FileAccess.WRITE)
	assert(file != null and not samples.is_empty())
	var peak := 0.0
	var sum_squared := 0.0
	for sample in samples:
		file.store_float(sample.x)
		file.store_float(sample.y)
		peak = maxf(peak, maxf(absf(sample.x), absf(sample.y)))
		sum_squared += sample.length_squared()
	var rms := sqrt(sum_squared / maxf(1, samples.size() * 2))
	print("PCM ", name, " frames=", samples.size(), " dBFS=", linear_to_db(peak), " RMS=", linear_to_db(rms),
		" discarded=", capture.get_discarded_frames())

func _clear() -> void:
	for capture in [pre, post, wet]:
		capture.clear_buffer()

func _one_shot(path: String, bus: String, volume: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = load(path) as AudioStream
	p.bus = bus
	p.volume_db = volume
	world.add_child(p)
	return p

func _run() -> void:
	output = OS.get_cmdline_user_args()[0]
	world = load("res://scenes/main.tscn").instantiate() as Node3D
	root.add_child(world)
	var settings := root.get_node("SettingsManager")
	var director := world.get_node("AudioDirector") as AudioDirector
	var relay := world.get_node("Entity") as Entity
	var door := world.get_node("LevelGreybox/MainEntranceDoor") as Door
	var generator := world.get_node("GameManager") as GameManager
	var breaker := world.get_node("LevelGreybox/Breaker") as LightSwitch
	print("AUDIO rate=", AudioServer.get_mix_rate(), " driver=", AudioServer.get_driver_name())
	for idx in AudioServer.bus_count:
		print("BUS ", AudioServer.get_bus_name(idx), " -> ", AudioServer.get_bus_send(idx), " db=", AudioServer.get_bus_volume_db(idx))
	var limiter := AudioServer.get_bus_effect(0, 0)
	print("LIMITER ", limiter.get_class(), " ceiling=", limiter.get("ceiling_db"))
	pre = _tap("Master", 0)
	post = _tap("Master")
	wet = _tap("RoomReverb")
	world.start_single_player()
	director.stop_session_audio()
	cam = Camera3D.new()
	world.add_child(cam)
	cam.make_current()
	cam.position = Vector3(0, 1.6, 8)
	await create_timer(0.25).timeout
	var source := _one_shot(ALERT_PATH, "Entity_Relay", -3.0)
	for config in [[0.8, 0.8, 0.7, 1.0, "single_sfx"], [0.8, 0.0, 0.7, 1.0, "sfx_zero"]]:
		settings.set_audio_setting("master_volume", config[0])
		settings.set_audio_setting("sfx_volume", config[1])
		_clear()
		source.play()
		await create_timer(0.8).timeout
		_dump(post, config[4])
	settings.set_audio_setting("sfx_volume", 0.8)
	for layer in [["Ambient_Layer", "ambient_volume", "res://assets/audio/bd024/ambience/AMB_Grid_Base_Dark.ogg"],
		["Radio_Static", "voice_volume", "res://assets/audio/bd024/radio/SFX_Radio_Static_Prox.ogg"]]:
		var loop := _one_shot(layer[2], layer[0], -4.0)
		loop.play()
		await create_timer(0.15).timeout
		_clear()
		await create_timer(0.7).timeout
		_dump(post, layer[0])
		var old: float = settings.get_audio_setting(layer[1])
		settings.set_audio_setting(layer[1], 0.0)
		await create_timer(0.18).timeout
		_clear()
		await create_timer(0.7).timeout
		_dump(post, layer[0] + "_zero")
		loop.stop()
		settings.set_audio_setting(layer[1], old)
	# Verify extraction observes the independent SFX setting.
	var extraction := (world.get_node("Players/1") as CharacterBody3D).extraction_signal as AudioStreamPlayer
	for config in [[0.0, "extraction_sfx_zero"], [0.8, "extraction_sfx_on"]]:
		settings.set_audio_setting("sfx_volume", config[0])
		await create_timer(0.15).timeout
		_clear()
		extraction.play()
		await create_timer(0.65).timeout
		_dump(post, config[1])
		extraction.stop()
	for pass_num in range(2):
		if pass_num == 1:
			for key in ["master_volume", "sfx_volume", "ambient_volume", "voice_volume"]:
				settings.set_audio_setting(key, 1.0)
		director.start_session_audio()
		cam.position = Vector3(0, 1.6, 7)
		relay.start_hunting(Vector3(0, 0, 11), Vector3(0, 0, 8))
		relay.set_physics_process(false)
		await create_timer(0.23).timeout
		_clear()
		director.trigger_dispatch_duck(2.0)
		relay._set_state(Entity.STATE_CHASE)
		door._apply_state(true, 1)
		breaker._apply_state(true, 1)
		generator._sync_level_power(true, true)
		for frame in range(120):
			await physics_frame
			relay.global_position.x = 0.08 * (frame % 35)
		var name := "integrated_default" if pass_num == 0 else "integrated_max"
		_dump(pre, name + "_pre")
		_dump(post, name + "_post")
		_dump(wet, name + "_wet")
		door.sync_initial_state(false)
		breaker.sync_initial_state(false)
		generator._sync_level_power(false)
		relay.enter_dormant()
		director.stop_session_audio()
		await create_timer(0.45).timeout
	var overlapping: Array[AudioStreamPlayer] = []
	for i in range(8):
		overlapping.append(_one_shot(ALERT_PATH, "Entity_Relay", -3.0))
	_clear()
	for p in overlapping:
		p.play()
	await create_timer(0.85).timeout
	_dump(pre, "stress_pre")
	_dump(post, "stress_post")
	_clear()
	AudioServer.set_bus_effect_enabled(0, 1, false)
	for p in overlapping:
		p.play()
	await create_timer(0.85).timeout
	_dump(post, "stress_bypass")
	world.cleanup_session()
	await create_timer(0.5).timeout
	quit()
