extends Node3D

const BANK := preload("res://scenes/bd052/sound_bank.tres")
@export var bank: Resource = BANK
@onready var _bed: AudioStreamPlayer = $Ambience
@onready var _vehicle: AudioStreamPlayer = $Vehicle
@onready var _motor: AudioStreamPlayer3D = $Motor
@onready var _door: AudioStreamPlayer3D = $Door
@onready var _foley: AudioStreamPlayer3D = $Foley
@onready var _voice: AudioStreamPlayer = $Dialogue

func set_context(location: StringName, motion_id: StringName = &"", motor_origin := Vector3.ZERO) -> void:
	var ambience: AudioStream = bank.ambience.get(location, bank.ambience.get(&"base"))
	_bed.volume_db = -19.0 if location == &"lift" else -12.0
	_loop(_bed, ambience)
	_loop(_vehicle, bank.motion.get(&"truck.engine") if motion_id == &"truck.engine" else null)
	_motor.global_position = motor_origin
	_loop(_motor, bank.motion.get(&"lift.motor") if motion_id == &"lift.motor" else null)

func effect(cue_id: StringName, at: Vector3, door: bool = false) -> void:
	var track: AudioStream = bank.effects.get(cue_id)
	if not track:
		return
	var emitter := _door if door else _foley
	emitter.stop()
	emitter.global_position = at
	emitter.stream = track
	emitter.play()

func dialogue(cue_id: StringName, bus: StringName) -> void:
	_voice.stop()
	_voice.stream = bank.voice(cue_id)
	_voice.bus = bus
	if _voice.stream:
		_voice.play()

func stop_all() -> void:
	for channel in [_bed, _vehicle, _motor, _door, _foley, _voice]:
		channel.stop()

func _loop(channel: Node, track: AudioStream) -> void:
	if channel.playing and channel.stream == track:
		return
	channel.stop()
	channel.stream = track
	if track:
		channel.play()
