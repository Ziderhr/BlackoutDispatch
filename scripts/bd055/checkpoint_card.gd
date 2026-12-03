extends RefCounted

static func title(chapter: String) -> String:
	return TranslationServer.translate("bd055.chapter." + chapter)

static func describe(data: Dictionary) -> String:
	var chapter: String = data.get("chapter", "")
	var checkpoint: String = data.get("checkpoint", "")
	if chapter not in ["bd051_intro", "grid_bd046"]:
		return TranslationServer.translate("bd055.last_checkpoint")
	if data.get("finished", false):
		return "%s  /  %s" % [title(chapter), TranslationServer.translate("bd055.finished")]
	return "%s  /  %s" % [title(chapter), TranslationServer.translate("bd055.checkpoint." + chapter + "." + checkpoint)]
