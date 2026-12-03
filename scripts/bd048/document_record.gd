extends NarrativeRecord

func get_interaction_text() -> String:
	return TranslationServer.translate("bd048.document_open")

func _show_record(_peer_id: int, key: String) -> void:
	get_tree().get_first_node_in_group("campaign_chapters").show_document(key)
