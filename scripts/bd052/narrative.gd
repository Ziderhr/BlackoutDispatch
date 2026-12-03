extends Node
## Editing timing or replacing a voice does not change progression or saves.

const ARRIVAL_LINE := "bd051.landing_line"
const ARRIVAL_SECONDS := 5.0
const LINES := {
	&"dispatch.check_in": ["bd051.dispatch_1", 7.5, &"Dispatch"],
	&"daniel.audit": ["bd051.daniel_1", 12.5, &"Voice"],
	&"dispatch.assignment": ["bd051.dispatch_2", 8.0, &"Dispatch"],
	&"daniel.aside": ["bd051.daniel_2", 5.0, &"Voice"],
	&"daniel.arrival": [ARRIVAL_LINE, ARRIVAL_SECONDS, &"Voice"],
}
var avatar: CharacterBody3D
var title: Label
var audio: Node

func cue(cue_id: StringName) -> void:
	if not is_instance_valid(avatar):
		return
	match cue_id:
		&"title.in": title.show()
		&"title.out": title.hide()
		_:
			if not LINES.has(cue_id):
				return
			var line: Array = LINES[cue_id]
			avatar._show_transmission(line[0], line[1], false)
			audio.dialogue(cue_id, line[2])

func stop() -> void:
	if is_instance_valid(avatar):
		avatar.stop_round_audio()
	avatar = null
