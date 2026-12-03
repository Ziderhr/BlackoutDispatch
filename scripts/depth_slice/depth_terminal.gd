extends "res://scripts/vertical_slice/terminal.gd"

signal preparation_changed

var calibration_key := "depth.b02_calibrate"

@onready var mission := get_tree().get_first_node_in_group("campaign_chapters").get_node("GameManager")

func get_interaction_text() -> String:
	if _route_is_live() and not _is_on and mission.aux_channel != 2:
		return TranslationServer.translate(calibration_key)
	return super.get_interaction_text()

func request_interact(peer_id: int) -> void:
	if not _is_on and _route_is_live() and mission.aux_channel != 2:
		if _request_matches_sender(peer_id) and _is_valid_interactor(peer_id):
			get_tree().get_first_node_in_group("campaign_chapters").report_aux_required()
			mission.played_action.emit("b02_aux_required")
		return
	var was_on := _is_on
	var was_staged := staged
	super.request_interact(peer_id)
	if staged and not was_staged:
		preparation_changed.emit()
		mission.played_action.emit("b02_prepare")
	if _is_on and not was_on:
		mission.played_action.emit("b02_confirm")
