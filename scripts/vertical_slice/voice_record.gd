extends NarrativeRecord

var voice_id := ""

func _show_record(_peer_id: int, key: String) -> void:
	var world := get_tree().get_first_node_in_group("campaign_chapters")
	world.speak(key, world.voice_for(voice_id))
