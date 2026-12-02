extends SceneTree

var failures := 0
var evidence: String

func _initialize() -> void:
	evidence = OS.get_cmdline_user_args()[0]
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
	print("PASS: " if ok else "FAIL: ", message)

func _capture(title: String) -> void:
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	_check(image.save_png(evidence.path_join(title + ".png")) == OK, "captura " + title)

func _run() -> void:
	_check(RenderingServer.get_current_rendering_method() == "forward_plus", "Vulkan Forward+")
	print("GPU ", RenderingServer.get_video_adapter_name())
	var main := (load("res://scenes/campaign/chapter_one.tscn") as PackedScene).instantiate()
	root.add_child(main)
	main.start_single_player()
	var player := main.get_node("Players/1") as CharacterBody3D
	var relay := main.get_node("Entity") as Entity
	var pacing := main.get_node("PacingDirector") as PacingDirector
	var body := relay.get_node("Body") as MeshInstance3D
	var light := relay.get_node("Light") as OmniLight3D
	var hum := relay.get_node("RelayAudio/HumPlayer3D") as AudioStreamPlayer3D
	player.set_physics_process(false)
	player.position = Vector3(8, 0.02, 12)
	await create_timer(0.35).timeout
	relay.start_stalking(Vector3(13, 0, 15), player.position)
	player.head.look_at(relay.position + Vector3.UP * 1.20)
	pacing._start_cooldown()
	relay.set_physics_process(false)
	await create_timer(0.12).timeout
	await _capture("01-retirada-visible")
	_check(pacing._can_see_position(player, relay.position + Vector3.UP * 1.65) and hum.playing, "vista y zumbido durante la retirada")
	pacing._phase_elapsed = PacingDirector.RETREAT_LIMIT
	pacing._tick_cooldown(1.0 / 60.0, [player])
	await create_timer(0.40).timeout
	_check(relay.visible and body.transparency > 0.10 and body.transparency < 0.85
		and light.light_energy > 0.0 and light.light_energy < 0.55, "el cuerpo y la luz se atenúan durante el fade")
	await _capture("02-desvanecimiento")
	await create_timer(0.70).timeout
	_check(not relay.visible and not hum.playing and pacing.phase == PacingDirector.Phase.DORMANT
		and is_zero_approx(body.transparency), "ausencia, zumbido detenido y material restablecido")
	await _capture("03-respiro")
	relay.start_stalking(Vector3(13, 0, 15), player.position)
	player.head.look_at(Vector3(2, 1.65, 8))
	pacing._start_cooldown()
	await create_timer(0.35).timeout
	_check(not relay.visible and not relay.is_retreat_fading(), "sin contacto visual, se retira fuera de vista")
	player.head.look_at(Vector3(13, 1.2, 15))
	await _capture("04-regreso-de-la-mirada")
	main.prepare_campaign_unload()
	await AudioDirector.wait_for_playback_release(self)
	main.queue_free()
	await process_frame
	await AudioDirector.wait_for_playback_release(self)
	print("BD041_T14_RESULT failures=", failures)
	quit(1 if failures else 0)
