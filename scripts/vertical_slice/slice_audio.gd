extends AudioDirector
## Context attenuation layers on top of BD-026 without touching essential emitters.

const ZONE_GAIN := -5.0
const PURSUIT_GAIN := -12.0
const VISIBLE_THREAT_GAIN := -8.0
const RESONANCE_SECONDS := 2.6

var quiet_zone := Rect2(3.15, -17.85, 4.7, 4.5)
var resonance_remaining := 0.0
var context_db := 0.0
var threat_memory := 0.0
var _pending_voice: AudioStream
var _voice_ready_usec := 0
@onready var _events := $"../AmbientEventDirector"

func on_resonance() -> void:
	resonance_remaining = RESONANCE_SECONDS

func play_chapter_voice(voice: AudioStream) -> void:
	_pending_voice = voice
	# Retire the current playback before assigning a new stream to the emitter.
	if _dispatch_player.playing:
		_dispatch_player.stop()
		_voice_ready_usec = Time.get_ticks_usec() + roundi(_mix_settle_time() * 1000000.0)

func chapter_voice_position(track: AudioStream) -> float:
	if track and _dispatch_player.playing and _dispatch_player.stream == track:
		return _dispatch_player.get_playback_position()
	return -1.0

func _process(delta: float) -> void:
	resonance_remaining = maxf(0.0, resonance_remaining - delta)
	threat_memory = maxf(0.0, threat_memory - delta)
	var target := -7.0 if resonance_remaining > 0.0 else 0.0
	var camera := get_viewport().get_camera_3d()
	if camera:
		var listener := (get_parent() as Node3D).to_local(camera.global_position)
		if quiet_zone.has_point(Vector2(listener.x, listener.z)):
			target = minf(target, ZONE_GAIN)
		if _entity.visible:
			var relay_point := _entity.global_position + Vector3.UP * 1.65
			if camera.global_position.distance_to(relay_point) <= 12.0:
				var visible_threat := camera.is_position_in_frustum(relay_point) and _entity.has_clear_view(camera.global_position, relay_point)
				if visible_threat:
					threat_memory = 1.2
				if threat_memory > 0.0 and _entity._state in [Entity.STATE_CHASE, Entity.STATE_ATTACK]:
					target = minf(target, PURSUIT_GAIN)
				elif visible_threat:
					target = minf(target, VISIBLE_THREAT_GAIN)
	context_db = lerpf(context_db, target, 1.0 - exp(-delta * (6.0 if target < context_db else 1.8)))
	_events.set_decorative_mix_db(context_db)
	super._process(delta)
	if _pending_voice and _loop_start_usec == 0 and Time.get_ticks_usec() >= _voice_ready_usec:
		play_dispatch_voice(_pending_voice, -6.0)
		_pending_voice = null

func _apply_bus_ducks() -> void:
	super._apply_bus_ducks()
	var ambient := AudioServer.get_bus_index("Ambient_Layer")
	if ambient >= 0:
		var offset := AudioServer.get_bus_volume_db(ambient)
		AudioServer.set_bus_volume_db(ambient, maxf(-18.0, offset + context_db))

func stop_session_audio() -> void:
	_pending_voice = null
	_voice_ready_usec = 0
	context_db = 0.0
	threat_memory = 0.0
	resonance_remaining = 0.0
	if is_instance_valid(_events):
		_events.set_decorative_mix_db(0.0)
	super.stop_session_audio()
