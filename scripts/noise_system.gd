extends Node
## Server-authoritative bus for short-lived player noise events.

signal noise_emitted(world_position: Vector3, radius: float, loudness: float, source_peer_id: int)

const SERVER_PEER_ID := 1
const POSITION_TOLERANCE := 3.5
const MIN_EVENT_INTERVAL := 0.16

var _last_event_by_peer: Dictionary = {}

func _is_authoritative_server() -> bool:
	var peer := multiplayer.multiplayer_peer
	if peer == null or peer is OfflineMultiplayerPeer:
		return true
	if peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return false
	return multiplayer.is_server()

func emit_noise(source_peer_id: int, world_position: Vector3, radius: float, loudness: float) -> void:
	if _is_authoritative_server():
		_register_noise(source_peer_id, world_position, radius, loudness, false)
	elif multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		_submit_noise.rpc_id(SERVER_PEER_ID, source_peer_id, world_position, radius, loudness)

@rpc("any_peer", "call_remote", "unreliable")
func _submit_noise(source_peer_id: int, world_position: Vector3, radius: float, loudness: float) -> void:
	if not _is_authoritative_server():
		return
	if multiplayer.get_remote_sender_id() != source_peer_id:
		return
	_register_noise(source_peer_id, world_position, radius, loudness, true)

func _register_noise(source_peer_id: int, world_position: Vector3, radius: float, loudness: float, validate_position: bool) -> void:
	if source_peer_id <= 0 or radius <= 0.0 or loudness <= 0.0:
		return
	var player: Node3D
	for candidate in get_tree().get_nodes_in_group("players"):
		if candidate is Node3D and str(candidate.name).to_int() == source_peer_id:
			player = candidate
			break
	if player == null or not player.get("is_alive"):
		return
	if validate_position and player.global_position.distance_to(world_position) > POSITION_TOLERANCE:
		return
	var now := Time.get_ticks_msec() / 1000.0
	var previous := float(_last_event_by_peer.get(source_peer_id, -INF))
	if now - previous < MIN_EVENT_INTERVAL:
		return
	_last_event_by_peer[source_peer_id] = now
	noise_emitted.emit(world_position, clampf(radius, 1.0, 16.0), clampf(loudness, 0.05, 1.0), source_peer_id)
