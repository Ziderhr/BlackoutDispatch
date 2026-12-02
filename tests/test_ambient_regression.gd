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
	var director := main.get_node("AmbientEventDirector") as Node3D
	var interval := director.get_node("EventInterval") as Timer
	var knock := director.get_node("KnockDelay") as Timer
	var shadow := director.get_node("SilhouetteMesh") as MeshInstance3D
	var audio := director.get_node("EventAudio") as AudioStreamPlayer3D
	var echo := director.get_node("EventAudio2") as AudioStreamPlayer3D
	var light := main.get_node("LevelGreybox/Lights/EmergencyLightCorridor") as Light3D
	await process_frame
	await process_frame
	_check(interval.is_stopped(), "INC-03: la programación permanece detenida en el menú inicial")
	var menu := main.get_node("UI/MainMenu") as Control
	menu.single_player_btn.pressed.emit()
	_check(not interval.is_stopped(), "INC-03: los eventos se programan al entrar a partida")
	director._play_event(0, NodePath("../LevelGreybox/Lights/EmergencyLightCorridor"), Vector3.ZERO)
	director._play_event(3, NodePath(), Vector3(0, 1, 9))
	director._play_event(4, NodePath(), Vector3(0, 0, 12.5))
	_check(not knock.is_stopped() and shadow.visible and light.get("_event_flicker_remaining") > 0.0,
		"INC-03: hay un golpe pendiente, una silueta y un parpadeo activos antes de salir")
	main.get_node("UI/PauseMenu")._on_main_menu()
	_check(interval.is_stopped() and knock.is_stopped() and not shadow.visible
		and not audio.playing and not echo.playing and light.get("_event_flicker_remaining") == 0.0,
		"INC-03: volver al menú cancela temporizadores, audio, silueta y parpadeo")
	director._play_event(4, NodePath(), Vector3(0, 0, 12.5))
	_check(not shadow.visible, "INC-03: un evento tardío en el menú se ignora")
	await create_timer(0.75).timeout
	_check(not echo.playing and interval.is_stopped(), "INC-03: el golpe pendiente no reaparece")
	menu.single_player_btn.pressed.emit()
	_check(not interval.is_stopped() and knock.is_stopped(), "INC-03: la próxima partida empieza un calendario nuevo")
	main.get_node("UI/PauseMenu")._on_main_menu()
	await create_timer(0.2).timeout
	main.cleanup_session()
	await AudioDirector.wait_for_playback_release(self)
	main.free()
	await physics_frame
	print("AMBIENT_REGRESSION_RESULT failures=", _failures)
	quit(0 if _failures == 0 else 1)
