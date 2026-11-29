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
	if not multiplayer.is_server():
		return false
	if peer_id <= 0:
		return false
	# get_peers() contains remote peers only. The host is the local peer 1.
	if peer_id != multiplayer.get_unique_id() and not multiplayer.get_peers().has(peer_id):
		return false
	for node in get_tree().get_nodes_in_group("players"):
		if node is CharacterBody3D and str(node.name) == str(peer_id):
			var player := node as CharacterBody3D
			if not player.is_alive:
				return false
			return player.global_position.distance_to(global_position) <= max_distance
	return false

## The peer ID supplied by the caller is never trusted by itself. A remote
## client must identify itself; only the server may issue a local host request.
func _request_matches_sender(peer_id: int) -> bool:
	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id == 0:
		return multiplayer.is_server() and peer_id == multiplayer.get_unique_id()
	return multiplayer.is_server() and sender_id == peer_id
