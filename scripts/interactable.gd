extends StaticBody3D
class_name Interactable
## Base class / interface for network-synchronized interactable objects.
##
## Subclasses must override:
##   - get_interaction_text() -> String   (HUD prompt, e.g. "[E] Abrir puerta")
##   - interact(peer_id)                  (apply the state change on every peer)
##
## and expose a `request_interact(peer_id)` RPC that validates on the server
## before broadcasting the new state to all peers.

## Text shown in the local player's HUD prompt.
func get_interaction_text() -> String:
	return "[E] Interactuar"

## Applies this interactable's current state. Called on every peer.
## peer_id is the network id of the player who initiated the interaction.
func interact(_peer_id: int) -> void:
	pass

## Server-side validation: the peer must be a connected player whose body is
## within `max_distance` of this object. Prevents remote / long-range activation.
func _is_valid_interactor(peer_id: int, max_distance: float = 3.0) -> bool:
	if peer_id <= 0:
		return false
	if not multiplayer.get_peers().has(peer_id):
		return false
	for node in get_tree().get_nodes_in_group("players"):
		if node is Node3D and str(node.name) == str(peer_id):
			var player := node as Node3D
			return player.global_position.distance_to(global_position) <= max_distance
	return false
