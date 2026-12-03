extends "res://scripts/bd048/grid_integrated.gd"

const UPDATED_Z3 := preload("res://scripts/bd051/z3.gd")
const NARRATIVE := preload("res://scripts/bd052/narrative.gd")
const PROLOGUE_SOUND := preload("res://scenes/bd052/sound_bank.tres")

var _defer_dispatch := false

@onready var _arrival_timer: Timer = $ArrivalTimer
@onready var _arrival_voice: AudioStreamPlayer = $ArrivalVoice

func _ready() -> void:
	super._ready()
	_map.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	_map.offset_left = -595
	_map.offset_right = -48
	_map.offset_top = -198
	_map.offset_bottom = 198

func _on_pause_toggled() -> bool:
	var handled := super._on_pause_toggled()
	if pause_menu.visible:
		_map.hide()
	return handled

func show_document(key: String) -> void:
	_map.hide()
	super.show_document(key)

func set_pause_map(open: bool) -> bool:
	if open and not $GameManager.map_found:
		return false
	_map.paused_view = open
	_map.visible = open
	return true

func _make_z3() -> Node3D:
	return UPDATED_Z3.new()

func _on_checkpoint_entered(body: Node3D, checkpoint_id: String) -> void:
	if checkpoint_id == "powered" and not $GameManager.extraction_enabled:
		return
	super._on_checkpoint_entered(body, checkpoint_id)

func start_campaign_round(snapshot: Dictionary, spawn: Vector3, show_intro: bool) -> void:
	var play_arrival: bool = campaign_service().consume_arrival_line() and show_intro
	_defer_dispatch = play_arrival
	super.start_campaign_round(snapshot, spawn, show_intro)
	_defer_dispatch = false
	if not play_arrival:
		return
	var player := players_container.get_node("1")
	player._show_transmission(NARRATIVE.ARRIVAL_LINE, NARRATIVE.ARRIVAL_SECONDS, false)
	_arrival_voice.stream = PROLOGUE_SOUND.voice(&"daniel.arrival")
	if _arrival_voice.stream:
		_arrival_voice.play()
	_arrival_timer.start(NARRATIVE.ARRIVAL_SECONDS)

func speak(key: String, voice: AudioStream = null) -> void:
	if not _defer_dispatch or key != "slice.intro":
		super.speak(key, voice)

func _on_arrival_timeout() -> void:
	_arrival_voice.stop()
	var player := players_container.get_node_or_null("1")
	if player and player.is_alive and player._transmission_key == NARRATIVE.ARRIVAL_LINE:
		speak("slice.intro", voice_for("intro"))

func cleanup_session() -> void:
	if is_instance_valid(_arrival_timer):
		_arrival_timer.stop()
		_arrival_voice.stop()
	super.cleanup_session()
