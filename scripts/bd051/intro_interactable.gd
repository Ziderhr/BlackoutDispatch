extends Interactable

var controller: Node
var action: StringName
var title_key: String

func get_interaction_text() -> String:
	return tr(title_key)

func request_interact(peer_id: int) -> void:
	if _request_matches_sender(peer_id) and _is_valid_interactor(peer_id, 2.5):
		controller.activate(action)
