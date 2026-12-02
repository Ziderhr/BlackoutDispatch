extends Door

var unlocked := false
var locked_key := "slice.gate_locked"

func allows_opening() -> bool:
	return unlocked

func get_interaction_text() -> String:
	if not unlocked:
		return TranslationServer.translate(locked_key)
	return super.get_interaction_text()

func request_interact(peer_id: int) -> void:
	if unlocked:
		super.request_interact(peer_id)

func _apply_state(open: bool, peer_id: int) -> void:
	if unlocked or not open:
		super._apply_state(open, peer_id)
