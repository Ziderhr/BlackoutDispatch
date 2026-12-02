extends Node3D
## Low-frequency, host-selected environmental tension events.

enum EventKind { LIGHT_DIP, METAL_IMPACT, RADIO_STATIC, DOOR_KNOCK, SHADOW_PASS }

const LIGHT_PATHS := [
	"../LevelGreybox/Lights/EmergencyLightCorridor",
	"../LevelGreybox/Lights/EmergencyLightCorner",
	"../LevelGreybox/Lights/EmergencyLightOffice",
]
const METAL_POSITIONS := [Vector3(-4.8, 0.4, 3.6), Vector3(8.5, 0.5, -11.8), Vector3(-10.0, 0.3, 11.5)]
# Posiciones donde aparecen siluetas fugaces (dentro de pasillos/salas visibles)
const SHADOW_POSITIONS := [
	Vector3(-5.0, 0.0, -2.0),   # Fondo oeste de Recepción
	Vector3( 9.5, 0.0,  0.0),   # Oficina
	Vector3( 0.0, 0.0, 12.5),   # Patio exterior frente a la salida
	Vector3( 0.0, 0.0, -12.0),  # Codo corredor A/B (visible bajando por corredor A)
	Vector3( 6.0, 0.0,  1.5),   # Umbral de oficina hacia recepción
]
# Dirección de movimiento de la silueta (vector unitario XZ) por posición
const SHADOW_DIRS := [
	Vector3( 1.0, 0.0, 0.0),
	Vector3(-1.0, 0.0, 0.0),
	Vector3( 0.0, 0.0,-1.0),
	Vector3( 0.0, 0.0, 1.0),
	Vector3(-1.0, 0.0, 0.0),
]
# Pesos de selección de evento (suma 100)
const EVENT_WEIGHTS := [35, 25, 25, 15]  # LIGHT_DIP, METAL_IMPACT, RADIO_STATIC, DOOR_KNOCK
# SHADOW_PASS se activa aparte con probabilidad 0.20 cada ciclo

const METAL_SOUND: AudioStream  = preload("res://assets/audio/metal_impact.wav")
const RADIO_SOUND: AudioStream  = preload("res://assets/audio/radio_static.wav")
const KNOCK_SOUND: AudioStream  = preload("res://assets/audio/door_knock.wav")

@export var minimum_interval := 24.0
@export var maximum_interval := 42.0

var _rng := RandomNumberGenerator.new()
var _audio: AudioStreamPlayer3D
var _audio2: AudioStreamPlayer3D   # segundo golpe de puerta
var _event_timer: Timer
var _knock_timer: Timer            # delay entre golpes
var _silhouette: MeshInstance3D    # nodo silueta reutilizable
var _silhouette_tween: Tween
var _schedule_active := false
var _decorative_gain := 0.0
var _event_gain := -12.0

func set_decorative_mix_db(gain: float) -> void:
	_decorative_gain = gain
	if is_instance_valid(_audio):
		_audio.volume_db = _event_gain + gain
	if is_instance_valid(_audio2):
		_audio2.volume_db = -13.0 + gain

func _ready() -> void:
	_rng.randomize()
	# Audio principal
	_audio = AudioStreamPlayer3D.new()
	_audio.name = "EventAudio"
	_audio.max_distance = 22.0
	_audio.unit_size = 5.0
	add_child(_audio)
	# Audio secundario para segundo golpe
	_audio2 = AudioStreamPlayer3D.new()
	_audio2.name = "EventAudio2"
	_audio2.max_distance = 22.0
	_audio2.unit_size = 5.0
	add_child(_audio2)
	# Timer de delay para segundo golpe
	_knock_timer = Timer.new()
	_knock_timer.name = "KnockDelay"
	_knock_timer.one_shot = true
	_knock_timer.timeout.connect(_play_second_knock)
	add_child(_knock_timer)
	# Nodo silueta (cápsula oscura semitransparente)
	_silhouette = MeshInstance3D.new()
	_silhouette.name = "SilhouetteMesh"
	var cap := CapsuleMesh.new()
	cap.radius = 0.32
	cap.height = 1.75
	_silhouette.mesh = cap
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.0, 0.0, 0.0, 0.85)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = false
	mat.roughness = 1.0
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_silhouette.material_override = mat
	_silhouette.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_silhouette.visible = false
	add_child(_silhouette)
	# Timer de eventos
	_event_timer = Timer.new()
	_event_timer.name = "EventInterval"
	_event_timer.one_shot = true
	_event_timer.timeout.connect(_on_event_timer_timeout)
	add_child(_event_timer)

func _is_authoritative_server() -> bool:
	var peer := multiplayer.multiplayer_peer
	if peer == null or peer is OfflineMultiplayerPeer:
		return true
	if peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return false
	return multiplayer.is_server()

func _schedule_next_event() -> void:
	if _schedule_active and _is_authoritative_server():
		_event_timer.start(_rng.randf_range(minimum_interval, maximum_interval))

func start_schedule() -> void:
	if _schedule_active:
		return
	_schedule_active = true
	_schedule_next_event()

func _exit_tree() -> void:
	_stop_owned_events()

func _stop_owned_events() -> void:
	_schedule_active = false
	for timer in [_event_timer, _knock_timer]:
		if is_instance_valid(timer):
			timer.stop()
	for emitter in [_audio, _audio2]:
		if is_instance_valid(emitter):
			emitter.stop()
			emitter.stream = null
	if _silhouette_tween and _silhouette_tween.is_valid():
		_silhouette_tween.kill()
	_silhouette_tween = null
	_hide_silhouette()

func stop_schedule() -> void:
	_stop_owned_events()
	for path in LIGHT_PATHS:
		var light := get_node_or_null(path) as Light3D
		if light and light.has_method("cancel_event_flicker"):
			light.cancel_event_flicker()

## Selecciona un evento según pesos (LIGHT_DIP/METAL_IMPACT/RADIO_STATIC/DOOR_KNOCK).
## Con 20 % de probabilidad adicional independiente, lanza también SHADOW_PASS.
func _on_event_timer_timeout() -> void:
	if not _schedule_active or not _is_authoritative_server():
		return
	# Elegir evento principal por peso
	var roll := _rng.randi_range(0, 99)
	var cumul := 0
	var kind := EventKind.DOOR_KNOCK  # fallback
	for i in EVENT_WEIGHTS.size():
		cumul += EVENT_WEIGHTS[i]
		if roll < cumul:
			kind = i
			break
	var path := NodePath()
	var event_position := Vector3.ZERO
	match kind:
		EventKind.LIGHT_DIP:
			path = NodePath(LIGHT_PATHS[_rng.randi_range(0, LIGHT_PATHS.size() - 1)])
			var light := get_node_or_null(path) as Light3D
			if light:
				event_position = light.global_position
		EventKind.METAL_IMPACT:
			event_position = METAL_POSITIONS[_rng.randi_range(0, METAL_POSITIONS.size() - 1)]
		EventKind.RADIO_STATIC:
			var players := get_tree().get_nodes_in_group("players")
			if not players.is_empty() and players[0] is Node3D:
				event_position = (players[0] as Node3D).global_position + Vector3(_rng.randf_range(-4.0, 4.0), 0.0, _rng.randf_range(-4.0, 4.0))
		EventKind.DOOR_KNOCK:
			# Elegir una puerta del grupo doors
			var doors := get_tree().get_nodes_in_group("doors")
			if doors.is_empty():
				# Fallback a posición de puerta principal conocida
				event_position = Vector3(0.0, 1.0, 5.0)
			else:
				var door := doors[_rng.randi_range(0, doors.size() - 1)] as Node3D
				if door:
					event_position = door.global_position + Vector3(0.0, 1.0, 0.0)
	_play_event.rpc(kind, path, event_position)
	# 20 % de probabilidad de lanzar también SHADOW_PASS
	if _rng.randf() < 0.20:
		var idx := _rng.randi_range(0, SHADOW_POSITIONS.size() - 1)
		_play_event.rpc(EventKind.SHADOW_PASS, NodePath(), SHADOW_POSITIONS[idx])
	_schedule_next_event()

@rpc("authority", "call_local", "reliable")
func _play_event(kind: int, light_path: NodePath, event_position: Vector3) -> void:
	if not _schedule_active:
		return
	match kind:
		EventKind.LIGHT_DIP:
			var light := get_node_or_null(light_path) as Light3D
			if light:
				if light.has_method("trigger_event_flicker"):
					light.trigger_event_flicker(1.4)
		EventKind.METAL_IMPACT:
			_audio.bus = &"Ambient"
			_audio.stream = METAL_SOUND
			_audio.position = event_position
			_event_gain = -12.0
			_audio.volume_db = _event_gain + _decorative_gain
			_audio.play()
		EventKind.RADIO_STATIC:
			_audio.bus = &"Voice"
			_audio.stream = RADIO_SOUND
			_audio.position = event_position
			_event_gain = -17.0
			_audio.volume_db = _event_gain + _decorative_gain
			_audio.play()
		EventKind.DOOR_KNOCK:
			# Primer golpe
			_audio.bus = &"Ambient"
			_audio.stream = KNOCK_SOUND
			_audio.position = event_position
			_event_gain = -10.0
			_audio.volume_db = _event_gain + _decorative_gain
			_audio.play()
			_audio2.position = event_position
			_knock_timer.start(_rng.randf_range(0.45, 0.65))
		EventKind.SHADOW_PASS:
			_play_shadow_pass(event_position)

func _play_second_knock() -> void:
	if _schedule_active:
		_audio2.bus = &"Ambient"
		_audio2.stream = KNOCK_SOUND
		_audio2.volume_db = -13.0 + _decorative_gain
		_audio2.play()

## Anima la silueta: aparece en event_position, se mueve ~1.6 m en 0.55 s y desaparece.
func _play_shadow_pass(event_position: Vector3) -> void:
	# Buscar índice más cercano para saber la dirección
	var best_idx := 0
	var best_dist := 9999.0
	for i in SHADOW_POSITIONS.size():
		var sp: Vector3 = SHADOW_POSITIONS[i]
		var d: float = event_position.distance_to(sp)
		if d < best_dist:
			best_dist = d
			best_idx = i
	var direction: Vector3 = SHADOW_DIRS[best_idx]
	# Colocar silueta
	_silhouette.global_position = event_position + Vector3(0.0, 0.875, 0.0)
	_silhouette.visible = true
	# Cancelar tween anterior si existe
	if _silhouette_tween and _silhouette_tween.is_valid():
		_silhouette_tween.kill()
	_silhouette_tween = create_tween()
	var dest: Vector3 = event_position + direction * 1.6 + Vector3(0.0, 0.875, 0.0)
	_silhouette_tween.tween_property(_silhouette, "global_position", dest, 0.55)
	_silhouette_tween.tween_callback(_hide_silhouette)

func _hide_silhouette() -> void:
	if is_inside_tree() and _silhouette:
		_silhouette.visible = false
