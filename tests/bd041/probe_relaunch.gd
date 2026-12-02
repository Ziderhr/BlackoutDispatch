extends SceneTree

var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
	print("PASS: " if ok else "FAIL: ", message)

func _run() -> void:
	var role := OS.get_cmdline_user_args()[0]
	var campaign := root.get_node("Campaign")
	if role == "prepare":
		var definition := load("res://scenes/campaign/annex.tres") as CampaignChapterDefinition
		var state := definition.entry_state(["blackout/facility"], ["blackout"])
		state.checkpoint = "reception"
		state.breakers = ["generator"]
		_check(campaign.saves.write_snapshot(state) == OK, "checkpoint de Anexo persistido antes de cerrar el proceso")
	else:
		change_scene_to_file("res://scenes/campaign/chapter_one.tscn")
		await scene_changed
		var menu := current_scene.get_node("UI/MainMenu")
		_check(not menu.continue_btn.disabled, "un proceso nuevo ofrece Continuar")
		menu.continue_btn.pressed.emit()
		await campaign.chapter_started
		_check(current_scene.campaign_id == "annex" and current_scene.get_node("GameManager").breakers_activated == 1
			and current_scene.get_node("Players/1").position.distance_to(Vector3(2.2, 0, 1.7)) < 0.3,
			"el nuevo proceso reconstruye el capítulo, el checkpoint y el circuito")
		current_scene.prepare_campaign_unload()
		await AudioDirector.wait_for_playback_release(self)
	print("BD041_RELAUNCH_RESULT role=", role, " failures=", failures)
	quit(1 if failures else 0)
