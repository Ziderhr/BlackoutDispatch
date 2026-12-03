extends "res://tests/bd046/probe_route.gd"

func _campaign_target() -> String:
	return "IntegratedCampaign"

func _scene_path() -> String:
	return "res://scenes/bd048/grid_integrated.tscn"

func _result_prefix() -> String:
	return "BD048"

func _return_from_control() -> bool:
	if mode != "live":
		return await super._return_from_control()
	var sprint := InputEventKey.new()
	sprint.keycode = KEY_SHIFT
	sprint.physical_keycode = KEY_SHIFT
	sprint.pressed = true
	Input.parse_input_event(sprint)
	var relay := current_scene.get_node("Entity") as Entity
	print("LIVE antes de la salida jugador=", player.global_position, " The Relay=", relay.global_position)
	var reached := await _plan([Vector2(55.5, 32.8), Vector2(53.3, 33.15),
		Vector2(53.5, 34.85), Vector2(52.0, 35.0), Vector2(52, 45), Vector2(32, 45), Vector2(32, 30)])
	sprint.pressed = false
	Input.parse_input_event(sprint)
	return reached

func _via_tunnel() -> bool:
	return mode == "live" or super._via_tunnel()
