extends "res://tests/bd048/probe_integration.gd"

func _scene_path() -> String:
	return "res://scenes/bd051/grid.tscn"

func _campaign_target() -> String:
	return "PrologueCampaign"

func _result_prefix() -> String:
	return "BD051"

func _begin_round() -> void:
	await super._begin_round()
	Input.action_press("intro_skip")
	await campaign.chapter_started
	Input.action_release("intro_skip")

func _check_room_model() -> void:
	_check(room.room.find_child("Elena_MetalDesk_CC0", true, false) != null
		and room.room.find_child("Elena_CassettePlayer_CC0", true, false) != null
		and room.room.find_child("AuxB02_PowerBox_CC0", true, false) != null
		and room.room.find_child("Console_CRT_Hero", true, false) != null, "mobiliario, cinta, panel y monitor BD-049 montados")

func _after_reload() -> void:
	var concrete := world.get_node("SpatialModules/Z3/Visuals/North1") as MeshInstance3D
	_check(concrete != null and concrete.material_override.resource_path.ends_with("mat_concrete_034.tres"), "Concrete034 aplicado al módulo")
	_check(room._fixture_glass.emission_energy_multiplier > 1.0 and room._lights.visible, "luminarias BD-049 reanudan energizadas")
	await _radio_check()
	world.get_node("UI/PauseMenu").main_menu_btn.pressed.emit()
	world.get_node("UI/MainMenu").continue_btn.pressed.emit()
	await campaign.chapter_started
	_bind_world()
	await _radio_check()
