extends Interactable
class_name NarrativeRecord
## Small, replayable environmental records revealed through the player's radio HUD.

@export var persistent_id := ""
@export var message_key := "lore.facility"
@onready var _static_sound: AudioStreamPlayer3D = get_node_or_null("StaticSound") as AudioStreamPlayer3D

func _ready() -> void:
	add_to_group("narrative_records")

func stop_audio() -> void:
	if _static_sound:
		_static_sound.stop()

func get_interaction_text() -> String:
	return TranslationServer.translate("hud.prompt_read_record")

@rpc("any_peer", "call_local", "reliable")
func request_interact(peer_id: int) -> void:
	if not multiplayer.is_server() or not _request_matches_sender(peer_id):
		return
	if not _is_valid_interactor(peer_id, 2.8):
		return
	var world := get_tree().get_first_node_in_group("campaign_chapters")
	if world != null:
		get_node("/root/Campaign").remember_record(world, persistent_id)
		_show_record(peer_id, message_key)
	else:
		_show_record.rpc(peer_id, message_key)

@rpc("authority", "call_local", "reliable")
func _show_record(peer_id: int, key: String) -> void:
	var audio := get_node_or_null("/root/Main/AudioDirector") as AudioDirector
	if not multiplayer.is_server() and audio and not audio.is_session_audio_active():
		return
	if _static_sound:
		_static_sound.play()
	for node in get_tree().get_nodes_in_group("players"):
		if str(node.name) == str(peer_id) and node.is_multiplayer_authority() and node.has_method("_show_transmission"):
			node._show_transmission(key)
