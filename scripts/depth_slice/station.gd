extends Interactable

enum Kind { MAP, AUXILIARY, SEAL }

var kind := Kind.MAP
var lamps: Array[MeshInstance3D] = []

@onready var world := get_tree().get_first_node_in_group("campaign_chapters")
@onready var sound_player := $Sound as AudioStreamPlayer3D

func get_interaction_text() -> String:
	if kind == Kind.MAP:
		return TranslationServer.translate("depth.map_prompt")
	if kind == Kind.SEAL:
		return TranslationServer.translate("depth.unseal" if world.exit_is_sealed() else "depth.seal")
	if world.route_powered():
		var keys := ["depth.aux_idle", "depth.aux_echo", "depth.aux_return"]
		return TranslationServer.translate(keys[world.aux_channel()])
	return TranslationServer.translate("depth.aux_locked")

func request_interact(peer_id: int) -> void:
	if not _request_matches_sender(peer_id) or not _is_valid_interactor(peer_id, 2.5):
		return
	if kind == Kind.MAP:
		world.read_map()
	elif kind == Kind.SEAL:
		world.toggle_exit_seal()
	elif world.route_powered():
		world.select_aux_channel()
		if not sound_player.playing:
			sound_player.play()

func show_channel(channel: int) -> void:
	for i in lamps.size():
		lamps[i].visible = channel == i + 1
