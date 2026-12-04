extends VBoxContainer

const SAMPLES := [
	["bd056.audio.open", &"DoorSFX",
		preload("res://assets/audio/bd024/props/SFX_Door_Metal_Open.wav"),
		preload("res://assets/audio/bd056/SFX_Door_Metal_Open_V3_SyncPreview.wav")],
	["bd056.audio.close", &"DoorSFX",
		preload("res://assets/audio/bd024/props/SFX_Door_Metal_Close.wav"),
		preload("res://assets/audio/bd056/SFX_Door_Metal_Close_V3_SyncPreview.wav")],
	["bd056.audio.purge", &"Props_World",
		GameManager.BREAKER_POWERUP_STREAM,
		preload("res://assets/audio/bd056/SFX_Breaker_Purge_B01_V3.wav")],
	["bd056.audio.ambience", &"Ambient_Layer",
		preload("res://assets/audio/bd024/ambience/AMB_Grid_Base_Dark.ogg"),
		preload("res://assets/audio/bd056/AMB_Z3_Industrial_V3.ogg")],
]

var _source: OptionButton
var _cue: OptionButton
var _play: Button
var _player: AudioStreamPlayer
var _timer: Timer

func _ready() -> void:
	add_child(HSeparator.new())
	var heading := Label.new()
	heading.text = "bd056.audio.heading"
	heading.theme_type_variation = &"ErebusSection"
	add_child(heading)
	var description := Label.new()
	description.text = "bd056.audio.description"
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(description)
	var row := HBoxContainer.new()
	add_child(row)
	_cue = _options(row, "bd056.audio.cue")
	for sample: Array in SAMPLES:
		_cue.add_item(sample[0])
	_source = _options(row, "bd056.audio.edition")
	_source.add_item("bd056.audio.original")
	_source.add_item("BD-050.8")
	_play = Button.new()
	_play.text = "bd056.audio.play"
	row.add_child(_play)
	_player = AudioStreamPlayer.new()
	_player.volume_db = -8.0
	add_child(_player)
	_timer = Timer.new()
	_timer.one_shot = true
	add_child(_timer)
	_timer.timeout.connect(_stop)
	_player.finished.connect(_stop)
	_source.item_selected.connect(func(_index: int) -> void: _stop())
	_cue.item_selected.connect(func(_index: int) -> void: _stop())
	_play.pressed.connect(_toggle)
	visibility_changed.connect(_on_visibility_changed)

func _options(row: HBoxContainer, label: String) -> OptionButton:
	var options := OptionButton.new()
	options.size_flags_horizontal = SIZE_EXPAND_FILL
	options.tooltip_text = label
	row.add_child(options)
	return options

func _toggle() -> void:
	if _player.playing:
		_stop()
		return
	var cue: Array = SAMPLES[_cue.selected]
	_player.bus = cue[1]
	_player.stream = cue[2 + _source.selected]
	_player.play()
	_timer.start(8.0)
	_play.text = "bd056.audio.stop"

func _stop() -> void:
	_player.stop()
	_player.stream = null
	_timer.stop()
	_play.text = "bd056.audio.play"

func _on_visibility_changed() -> void:
	if not is_visible_in_tree():
		_stop()
		_source.select(0)
