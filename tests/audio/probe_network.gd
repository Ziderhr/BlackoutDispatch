extends SceneTree

var main: Node3D
var net: MultiplayerAPI
var players: Node
var audio: AudioDirector
var entity: Entity
var role := ""
var fails := 0
var cam: Camera3D
var relay_bus: Area3D

func _initialize() -> void:
	role = OS.get_cmdline_user_args()[0]
	call_deferred("_run")

func _verify(ok: bool, what: String) -> void:
	print(role, " ", "PASS" if ok else "FAIL", " ", what)
	if not ok:
		fails += 1

func _wait_for(condition: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + 6000
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await process_frame
	return condition.call()

func _set_camera() -> void:
	cam = Camera3D.new()
	main.add_child(cam)
	cam.global_position = Vector3(0, 1.7, 2 if role == "host" else 8)
	cam.look_at(Vector3(0, 1.7, 5))
	cam.make_current()
	relay_bus = audio.get_node("ReverbInterior_Entity_Relay") as Area3D

func _all_stopped() -> bool:
	if audio.is_session_audio_active() or audio._amb_player.playing or audio._radio_player.playing:
		return false
	for audio_player in entity.get_node("RelayAudio").get_children():
		if audio_player is AudioStreamPlayer3D and audio_player.playing:
			return false
	return true

func _run() -> void:
	Engine.max_fps = 60
	main = load("res://scenes/main.tscn").instantiate() as Node3D
	root.add_child(main)
	net = main.get_multiplayer()
	players = main.get_node("Players")
	entity = main.get_node("Entity") as Entity
	audio = main.get_node("AudioDirector") as AudioDirector
	var door := main.get_node("LevelGreybox/MainEntranceDoor") as Door
	var p := door.get_node("DoorSound") as AudioStreamPlayer3D
	var gm := main.get_node("GameManager") as GameManager
	var breaker := main.get_node("LevelGreybox/Breaker") as LightSwitch
	var hum := entity.get_node("RelayAudio/HumPlayer3D") as AudioStreamPlayer3D
	var alert := entity.get_node("RelayAudio/AlertPlayer3D") as AudioStreamPlayer3D
	var wall := StaticBody3D.new()
	var bounds := BoxShape3D.new()
	bounds.size = Vector3(4, 3, 0.2)
	var shape := CollisionShape3D.new()
	shape.shape = bounds
	wall.add_child(shape)
	main.add_child(wall)
	wall.global_position = Vector3(0, 1.5, 7)
	if role == "host":
		main.start_host(4)
		_verify(await _wait_for(func() -> bool: return players.get_child_count() == 2), "first client")
		_set_camera()
		await create_timer(0.55).timeout
		door._apply_state.rpc(true, 1)
		for candidate in get_nodes_in_group("breakers"):
			(candidate as LightSwitch)._apply_state.rpc(true, 1)
		entity.start_hunting(Vector3(0, 0, 9), Vector3(0, 0, 6))
		entity.set_physics_process(false)
		entity._set_state(Entity.STATE_CHASE)
		entity._set_state(Entity.STATE_ATTACK)
		entity._set_state(Entity.STATE_CHASE)
		await create_timer(0.30).timeout
		var t := p.get_playback_position()
		var pull_time := breaker._switch_sound.get_playback_position()
		door._apply_state.rpc(true, 1)
		breaker._apply_state.rpc(true, 1)
		await create_timer(0.15).timeout
		_verify(t > 0.1 and p.get_playback_position() > t, "duplicate RPC does not restart door on host")
		_verify(pull_time > 0.1 and breaker._switch_sound.get_playback_position() > pull_time, "duplicate RPC does not restart breaker on host")
		print(role, " DOOR gain=", p.volume_db, " cutoff=", p.attenuation_filter_cutoff_hz, " wet=", relay_bus.reverb_bus_amount)
		_verify(is_equal_approx(relay_bus.reverb_bus_amount, 0.24), "interior host has local wet send")
		_verify(await _wait_for(func() -> bool: return players.get_child_count() == 3), "late join present")
		await create_timer(0.55).timeout
		gm.reset_game()
		_verify(not p.playing and not alert.playing and not audio._amb_player.playing,
			"host stops the previous round before restarting audio")
		_verify(await _wait_for(func() -> bool: return players.get_child_count() == 2), "client left after the restart")
		main.cleanup_session()
		await create_timer(0.65).timeout
		_verify(_all_stopped(), "host cleanup stops audio")
	else:
		if role == "late":
			await create_timer(1.8).timeout
		main.start_client("127.0.0.1", 7777)
		_verify(not audio.is_session_audio_active() and not main.get_node("AmbientEventDirector")._schedule_active,
			"pending connection has no ambient or radio playback")
		_verify(await _wait_for(func() -> bool:
			return net.multiplayer_peer is ENetMultiplayerPeer and players.has_node(str(net.get_unique_id()))), "connected")
		await create_timer(0.07).timeout
		_set_camera()
		if role == "late":
			await create_timer(0.22).timeout
			_verify(door.is_open() and breaker._is_on and gm.extraction_enabled and entity._state == Entity.STATE_CHASE, "late snapshot includes door, power and chase")
			_verify(not p.playing and not breaker._switch_sound.playing and not gm._powerup_player.playing and not alert.playing,
				"late join silent for historical one-shots")
			_verify(audio._amb_player.playing and audio._radio_player.playing and hum.playing, "late join restarts ambience, radio and hum")
			_verify(await _wait_for(func() -> bool: return not door.is_open() and not hum.playing), "retry synchronizes with a late client")
			_verify(await _wait_for(func() -> bool: return net.multiplayer_peer is OfflineMultiplayerPeer), "server disconnect returns to menu")
		else:
			_verify(await _wait_for(func() -> bool: return door.is_open() and p.playing), "live door RPC played")
			_verify(await _wait_for(func() -> bool: return alert.playing), "live alert survives rapid state transitions")
			await create_timer(0.20).timeout
			var before := p.get_playback_position()
			var pull_before := breaker._switch_sound.get_playback_position()
			await create_timer(0.25).timeout
			var after := p.get_playback_position()
			var pull_after := breaker._switch_sound.get_playback_position()
			print(role, " audio playback door=", [before, after], " breaker=", [pull_before, pull_after])
			_verify(before > 0.06 and after > before + 0.13, "duplicate RPC does not restart door on client")
			_verify(pull_before > 0.06 and pull_after > pull_before + 0.13, "duplicate RPC does not restart breaker on client")
			print(role, " DOOR gain=", p.volume_db, " cutoff=", p.attenuation_filter_cutoff_hz, " wet=", relay_bus.reverb_bus_amount)
			_verify(p.volume_db <= -9.9 and p.attenuation_filter_cutoff_hz < 1200, "door uses local occluded camera")
			_verify(is_equal_approx(relay_bus.reverb_bus_amount, 0.06), "yard client has a different local wet send for the same source zone")
			_verify(hum.playing, "live hunt starts hum")
			_verify(await _wait_for(func() -> bool: return players.get_child_count() == 3), "both clients present")
			_verify(await _wait_for(func() -> bool: return not door.is_open() and not hum.playing), "retry silences Relay and resets props on the first client")
			_verify(await _wait_for(func() -> bool: return audio._amb_player.playing and audio._radio_player.volume_db <= -79.0),
				"retry restores quiet ambience on an already-connected client")
			main.get_node("UI/PauseMenu").main_menu_btn.pressed.emit()
		await create_timer(0.5).timeout
		_verify(_all_stopped() and players.get_child_count() == 0, "normal return clears session layers and Relay")
	print("AUDIO_NETWORK_RESULT role=", role, " failures=", fails)
	quit(0 if fails == 0 else 1)
