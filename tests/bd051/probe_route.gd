extends "res://tests/bd048/probe_route.gd"

func _campaign_target() -> String:
	return "PrologueCampaign"

func _scene_path() -> String:
	return "res://scenes/bd051/grid.tscn"

func _result_prefix() -> String:
	return "BD051"

func _begin_round(service: Node) -> void:
	await super._begin_round(service)
	Input.action_press("intro_skip")
	await service.chapter_started
	Input.action_release("intro_skip")
