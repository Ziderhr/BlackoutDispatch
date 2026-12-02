extends SceneTree

var failures := 0
var campaign: Node

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
	print("PASS: " if ok else "FAIL: ", message)

func _wait_for_world(chapter: String, old: WeakRef) -> Node:
	var deadline := Time.get_ticks_msec() + 4000
	while Time.get_ticks_msec() < deadline:
		if current_scene and current_scene.campaign_id == chapter and old.get_ref() == null 			and not campaign.is_transitioning():
			return current_scene
		await process_frame
	_check(false, "transición a " + chapter)
	return null

func _checkpoint_fixture(scene: Node) -> void:
	var level := scene.get_node("LevelGreybox")
	var player := scene.get_node("Players/1") as CharacterBody3D
	var record := level.get_node("ArchiveRecord") as NarrativeRecord
	var door := level.get_node("MainEntranceDoor") as Door
	var breaker := level.get_node("BreakerHallway") as LightSwitch
	player.position = door.position + Vector3(0, 0.1, 1)
	door.request_interact(1)
	player.position = record.position + Vector3(0, 0.1, 0.6)
	record.request_interact(1)
	record.request_interact(1)
	player.position = breaker.position + Vector3(0, 0.1, 0.6)
	breaker.request_interact(1)
	await physics_frame
	await process_frame
	player.position = Vector3(-2.2, 0.1, 1.7)
	await create_timer(0.25).timeout
	var state := campaign.saves.inspect() as Dictionary
	_check(state.error == OK and state.data.checkpoint == "reception", "entrar al ancla real guarda un checkpoint")
	_check(state.data.records == ["blackout/facility"] and state.data.doors == ["entrance"] and state.data.breakers == ["hallway"],
		"registra hallazgo una vez y conserva circuito y puerta")

func _check_recovered_checkpoint(scene: Node) -> void:
	var level := scene.get_node("LevelGreybox")
	var player := scene.get_node("Players/1") as CharacterBody3D
	_check(player.position.distance_to(Vector3(-2.2, 0, 1.7)) < 0.3, "sitúa el avatar en el ancla del checkpoint")
	_check(level.get_node("MainEntranceDoor").is_open() and scene.get_node("GameManager").breakers_activated == 1,
		"restaura puerta, colisión, circuito y HUD")
	_check(not (level.get_node("MainEntranceDoor/DoorSound") as AudioStreamPlayer3D).playing
		and not level.get_node("ArchiveRecord/StaticSound").playing
		and str(player._transmission_key).is_empty(), "la carga aplica estado en silencio")

func _finish(scene: Node) -> void:
	var level := scene.get_node("LevelGreybox")
	var player := scene.get_node("Players/1") as CharacterBody3D
	for name in ["Breaker", "BreakerHallway", "BreakerOffice"]:
		var breaker := level.get_node(name) as LightSwitch
		if not breaker._is_on:
			player.position = breaker.position + Vector3(0, 0.1, 0.6)
			breaker.request_interact(1)
		await physics_frame
		await process_frame
	var exit := level.get_node("ExtractionZone") as Area3D
	player.position = Vector3(exit.position.x, 0.1, exit.position.z)
	var gm := scene.get_node("GameManager") as GameManager
	var deadline := Time.get_ticks_msec() + 11000
	while not gm.victory and Time.get_ticks_msec() < deadline:
		await physics_frame
	_check(gm.victory and gm.breakers_activated == 3, scene.campaign_id + " conserva tres interruptores y extracción real")

func _run() -> void:
	Engine.max_fps = 60
	campaign = root.get_node("Campaign")
	var socket := PacketPeerUDP.new()
	_check(socket.bind(7777) == OK, "puerto 7777 ocupado durante la campaña")
	change_scene_to_file("res://scenes/campaign/chapter_one.tscn")
	await scene_changed
	var scene := current_scene
	var menu := scene.get_node("UI/MainMenu")
	_check(not menu.host_btn.visible and not menu.join_btn.visible and menu.continue_btn.disabled, "el menú principal queda en modo individual")
	scene.start_host(4)
	scene.start_client("127.0.0.1", 7777)
	_check(scene.multiplayer.multiplayer_peer is OfflineMultiplayerPeer, "la variante de producción mantiene el peer offline")
	var previous: WeakRef = weakref(scene)
	menu.single_player_btn.pressed.emit()
	scene = await _wait_for_world("blackout", previous)
	if not scene:
		quit(1)
		return
	var player := scene.get_node("Players/1")
	_check(scene.get_node("Players").get_child_count() == 1 and not player.has_node("MultiplayerSynchronizer")
		and not scene.has_node("MultiplayerSpawner") and not scene.has_node("Entity/MultiplayerSynchronizer"), "el capítulo carga un avatar sin nodos de réplica")
	await _checkpoint_fixture(scene)
	player.set_alive(false)
	await process_frame
	await process_frame
	previous = weakref(scene)
	scene.get_node("UI/GameOverOverlay/RestartButton").pressed.emit()
	scene = await _wait_for_world("blackout", previous)
	if not scene:
		quit(1)
		return
	_check_recovered_checkpoint(scene)

	# Exercise the menu resume path after releasing the live scene.
	scene.get_node("UI/PauseMenu").main_menu_btn.pressed.emit()
	menu = scene.get_node("UI/MainMenu")
	_check(menu.visible and not menu.continue_btn.disabled and not scene.get_node("AudioDirector").is_session_audio_active(),
		"menú tras detener audio con opción Continuar")
	previous = weakref(scene)
	menu.continue_btn.pressed.emit()
	scene = await _wait_for_world("blackout", previous)
	if not scene:
		quit(1)
		return
	_check_recovered_checkpoint(scene)
	await _finish(scene)
	var state := campaign.saves.inspect() as Dictionary
	_check(state.data.chapter == "annex" and state.data.completed == ["blackout"] and state.data.records == ["blackout/facility"],
		"la primera victoria persiste capítulo siguiente y progreso narrativo juntos")

	previous = weakref(scene)
	scene.get_node("UI/GameOverOverlay/RestartButton").pressed.emit()
	scene = await _wait_for_world("annex", previous)
	if not scene:
		quit(1)
		return
	_check(scene.has_node("AnnexLandmark") and scene.get_node("Players/1").position.distance_to(Vector3(5.5, 0, 12)) < 0.3
		and scene.get_node("LevelGreybox/ExtractionZone").position.x == 7.0
		and scene.get_node("GameManager").breakers_activated == 0, "el anexo carga bloque propio, nuevo spawn y extracción desplazada")
	await _finish(scene)
	state = campaign.saves.inspect()
	_check(state.data.finished and state.data.completed == ["blackout", "annex"], "el final del prototipo persiste ambos capítulos")
	previous = weakref(scene)
	scene.get_node("UI/GameOverOverlay/RestartButton").pressed.emit()
	scene = await _wait_for_world("blackout", previous)
	if not scene:
		quit(1)
		return
	menu = scene.get_node("UI/MainMenu")
	_check(menu.visible and menu.continue_btn.disabled and scene.get_node("Players").get_child_count() == 0, "la campaña completada vuelve a portada")
	menu.single_player_btn.pressed.emit()
	_check(menu._campaign_confirm.visible and campaign.saves.inspect().data.finished, "Nueva partida solicita confirmación antes de reemplazar")
	menu._campaign_confirm.hide()
	socket.close()
	scene.cleanup_session()
	await AudioDirector.wait_for_playback_release(self)
	print("BD041_CAMPAIGN_RESULT failures=", failures)
	quit(1 if failures else 0)
