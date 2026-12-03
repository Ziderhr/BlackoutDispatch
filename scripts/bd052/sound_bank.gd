extends Resource
## Empty slots accept the approved BD-050 clips without altering stage logic.

@export var ambience: Dictionary[StringName, AudioStream] = {}
@export var effects: Dictionary[StringName, AudioStream] = {}
@export var motion: Dictionary[StringName, AudioStream] = {}
@export var voices_es: Dictionary[StringName, AudioStream] = {}
@export var voices_en: Dictionary[StringName, AudioStream] = {}

func voice(cue_id: StringName) -> AudioStream:
	var locale := TranslationServer.get_locale()
	if locale.begins_with("es"):
		return voices_es.get(cue_id)
	if locale.begins_with("en"):
		return voices_en.get(cue_id)
	return null
