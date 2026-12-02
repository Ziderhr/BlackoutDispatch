extends Door

var unlocked := false

func allows_opening() -> bool:
	return unlocked

func get_interaction_text() -> String:
	if not unlocked:
		return TranslationServer.translate("slice.gate_locked")
	return super.get_interaction_text()

func request_interact(peer_id: int) -> void:
	if unlocked:
		super.request_interact(peer_id)

func _apply_state(open: bool, peer_id: int) -> void:
	if unlocked or not open:
		super._apply_state(open, peer_id)
