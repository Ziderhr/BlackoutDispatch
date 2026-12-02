extends Interactable
## A jamb control stays aimable after the door's physical leaf is clear.

const INTERACTION_LAYER := 16

@onready var _door := get_parent() as Door

func get_interaction_text() -> String:
	return _door.get_interaction_text()

func request_interact(peer_id: int) -> void:
	_door.request_interact(peer_id)
