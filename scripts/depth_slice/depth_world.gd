extends "res://scripts/vertical_slice/slice_world.gd"
## BD-044 preview anchored in BD-043 while the definitive survey is unavailable.

const MISSION := preload("res://scripts/depth_slice/depth_mission.gd")
const AUDIO := preload("res://scripts/depth_slice/depth_audio.gd")
const TERMINAL_B02 := preload("res://scripts/depth_slice/depth_terminal.gd")
const STATION := preload("res://scripts/depth_slice/station.gd")
const MAP := preload("res://scripts/depth_slice/field_map.gd")
const METRICS := preload("res://scripts/depth_slice/field_metrics.gd")
const SERVICE_RECT := Rect2(-10.85, -9.36, 8.95, 3.50)
const SWITCH_SOUND := preload("res://assets/audio/bd024/props/SFX_Breaker_Pull.wav")

var _auxiliary: Interactable
var _seal_station: Interactable
var _map: Control
var _route_lamp: OmniLight3D
var _metrics: Node

func _build_slice(level: Node3D, geometry: Node3D) -> void:
	super._build_slice(level, geometry)
	_configure_depth_runtime(level)
	_build_prototype_interactions(level, geometry)

func _configure_depth_runtime(level: Node3D) -> void:
	$GameManager.set_script(MISSION)
	$GameManager.max_breakers = 2
	$AudioDirector.set_script(AUDIO)
	level.get_node("Breaker").set_script(TERMINAL_B02)
	# The terminal script replacement retains its exported scene properties,
	# with these set explicitly for stable checkpoint identity.
	level.get_node("Breaker").persistent_id = "b02"
	level.get_node("Breaker").needs_route = true
	level.get_node("Breaker").route_path = NodePath("../BreakerHallway")

func _build_prototype_interactions(level: Node3D, geometry: Node3D) -> void:
	_build_service_room(level, geometry)
	_seal_station = _make_station(level, "ExitSeal", Vector3(10.15, 1.15, -12.90), 2)
	_sign(level, "CIERRE  /  SEAL", Vector3(10.15, 2.00, -12.97), 0)
	_make_station(level, "FieldMap", Vector3(-1.85, 1.18, -2.75), 0)
	_sign(level, "PLANO  /  MAP", Vector3(-1.85, 2.0, -2.79), 0)
	_sign(level, "AUX  ←", Vector3(1.18, 2.62, -7.55), -PI * 0.5)
	_sign(level, "CANAL  II  ·  RETORNO", Vector3(-8.75, 1.90, -9.81), 0)
	_route_lamp = OmniLight3D.new()
	_route_lamp.position = Vector3(-2.6, 2.85, -7.55)
	_route_lamp.omni_range = 6.0
	_route_lamp.light_color = Color(0.85, 0.35, 0.16)
	_route_lamp.light_energy = 0.25
	level.add_child(_route_lamp)

func _ready() -> void:
	super._ready()
	$GameManager.field_state_changed.connect(_sync_field_state)
	_map = MAP.new()
	_map.size = Vector2(390, 338)
	_map.position = Vector2(18, 146)
	_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_configure_field_map()
	_map.hide()
	$UI.add_child(_map)
	$GameManager.round_ended.connect(_map.hide)
	var destination := OS.get_environment("BD044_METRICS_PATH")
	if not destination.is_empty():
		_metrics = METRICS.new()
		_metrics.destination = destination
		add_child(_metrics)

func _configure_field_map() -> void:
	_map.regions.assign($LevelGreybox/NavigationRegion3D.layout_rects)

func _input(event: InputEvent) -> void:
	super._input(event)
	if _map == null or not event.is_action_pressed("field_map") or event.is_echo():
		return
	var player := players_container.get_node_or_null("1") as CharacterBody3D
	if player and player.is_alive and not player._is_ui_blocking_gameplay():
		if $GameManager.map_found:
			_map.visible = not _map.visible
		else:
			speak("depth.map_find")
		get_viewport().set_input_as_handled()

func start_campaign_round(snapshot: Dictionary, spawn: Vector3, show_intro: bool) -> void:
	super.start_campaign_round(snapshot, spawn, show_intro)
	var player := players_container.get_node("1")
	player.enable_crouch()
	_map.player = player
	_audio_director.set_route_pending(route_powered() and not $GameManager.extraction_enabled)
	_sync_field_state()
	if _metrics:
		_metrics.begin(player, snapshot.get("checkpoint", "entry"))

func cleanup_session() -> void:
	if is_instance_valid(_map):
		_map.hide()
		_map.player = null
	if is_instance_valid(_metrics):
		_metrics.finish("unload")
	super.cleanup_session()

func _on_power_updated(update: Dictionary) -> void:
	if update.live and (update.session_epoch != _epoch or update.power_revision <= _consumed_revision):
		return
	super._on_power_updated(update)
	_audio_director.set_route_pending(update.ambient_state == "route_armed")
	$PacingDirector.calm_limit_override = 24.0 if update.ambient_state == "route_armed" else 0.0
	_route_lamp.light_energy = 1.7 if update.ambient_state == "route_armed" else 0.35
	if not update.live or update.extraction_enabled:
		_apply_exit_seal(not update.live)
	if update.live and update.anchor_id == "b01":
		$GameManager.played_action.emit("b01")
		_show_depth_notice(_route_hint_key())

func _route_hint_key() -> String:
	return "depth.route_hint"

func route_powered() -> bool:
	return $LevelGreybox/BreakerHallway._is_on

func aux_channel() -> int:
	return $GameManager.aux_channel

func exit_is_sealed() -> bool:
	return $GameManager.exit_sealed

func toggle_exit_seal() -> void:
	if not $GameManager.extraction_enabled:
		return
	$GameManager.toggle_seal()
	_apply_exit_seal(false)
	_show_depth_notice("depth.sealed" if exit_is_sealed() else "depth.unsealed")

func _apply_exit_seal(silent: bool) -> void:
	var open: bool = $GameManager.extraction_enabled and not exit_is_sealed()
	_gate.unlocked = open
	if silent:
		_gate.sync_initial_state(open)
	elif _gate.is_open() != open:
		_gate._apply_state(open, 0)
	_exit_link.enabled = open and _gate.is_passable()
	_seal_station.show_channel(1 if exit_is_sealed() else (2 if open else 0))

func _show_depth_notice(key: String) -> void:
	_campaign_message.text = TranslationServer.translate(key)
	_campaign_message.show()
	_campaign_message_timer.start(5.0)

func read_map() -> void:
	$GameManager.read_map()
	speak("depth.map_taken")
	_map.show()

func select_aux_channel() -> void:
	$GameManager.cycle_channel()
	if aux_channel() == 2:
		campaign_service().reach_checkpoint(self, "calibrated")

func speak(key: String, voice: AudioStream = null) -> void:
	super.speak(key, voice)
	if _metrics and key in ["slice.reception_voice", "slice.corridor_voice", "slice.substation_voice", "slice.monitor_voice"]:
		_metrics.record_action(key)

func report_aux_required() -> void:
	speak("depth.b02_calibrate")

func _sync_field_state() -> void:
	_auxiliary.show_channel(aux_channel())
	if is_instance_valid(_map) and not $GameManager.map_found:
		_map.hide()

func _build_service_room(level: Node3D, geometry: Node3D) -> void:
	var wall := geometry.get_node("CorridorAWest") as CSGBox3D
	var material := wall.material
	_wall_z(geometry, "CorridorAWest", -6.80, -3.00)
	_box(geometry, "AuxEastNorth", Vector3(-1.55, 1.8, -9.275), Vector3(0.30, 3.60, 1.95), material)
	_box(geometry, "AuxLintel", Vector3(-1.55, 3.20, -7.55), Vector3(0.30, 0.80, 1.50), material)
	_box(geometry, "AuxNorth", Vector3(-6.5, 1.8, -10.00), Vector3(10.30, 3.60, 0.30), material)
	_box(geometry, "AuxSouth", Vector3(-6.5, 1.8, -5.20), Vector3(10.30, 3.60, 0.30), material)
	_box(geometry, "AuxWest", Vector3(-11.5, 1.8, -7.60), Vector3(0.30, 3.60, 5.10), material)
	_box(geometry, "AuxCeiling", Vector3(-6.5, 3.70, -7.60), Vector3(10.30, 0.20, 5.10), material)
	_box(geometry, "OcclusionScreen", Vector3(-9.9, 0.605, -7.80), Vector3(0.24, 1.21, 1.35), material)
	_box(geometry, "LowServiceShelf", Vector3(-9.9, 1.35, -6.14), Vector3(2.20, 0.24, 1.42), material)
	_auxiliary = _make_station(level, "B02Auxiliary", Vector3(-8.75, 1.15, -9.78), 1)
	_light(level, Vector3(-7.55, 3.0, -8.95), Color(0.65, 0.76, 0.77))
	var navigation := level.get_node("NavigationRegion3D")
	navigation.layout_rects.append(SERVICE_RECT)
	var link := NavigationLink3D.new()
	link.name = "ServiceNavigationLink"
	link.start_position = Vector3(-0.70, 0, -7.55)
	link.end_position = Vector3(-2.12, 0, -7.55)
	level.add_child(link)

func _make_station(level: Node3D, station_name: String, location: Vector3, kind: int) -> Interactable:
	var station := STATION.new()
	station.kind = kind
	station.name = station_name
	station.position = location
	var box := BoxShape3D.new()
	box.size = Vector3(0.75, 0.56, 0.13)
	var shape := CollisionShape3D.new()
	shape.name = "Collision"
	shape.shape = box
	station.add_child(shape)
	_station_box(station, Vector3.ZERO, box.size, Color("#435755"))
	var sound_player := AudioStreamPlayer3D.new()
	sound_player.name = "Sound"
	sound_player.stream = SWITCH_SOUND
	sound_player.volume_db = -9.0
	sound_player.bus = &"Props_World"
	sound_player.max_distance = 8.0
	station.add_child(sound_player)
	if kind != 0:
		var stage := Vector3(-0.21, 0.02, 0.079)
		var lit_size := Vector3(0.16, 0.065, 0.04)
		station.lamps.append(_station_box(station, stage, lit_size, Color("#f8a24b"), true))
		stage.x *= -1
		station.lamps.append(_station_box(station, stage, lit_size, Color("#67eac0"), true))
	else:
		for index in range(4):
			var bar := Vector3(-0.19 + 0.11 * index, cos(index * 1.8) * 0.09, 0.078)
			_station_box(station, bar, Vector3(0.105, 0.045, 0.04), Color("#7cb1a3"))
	level.add_child(station)
	return station

func _station_box(parent: Node, location: Vector3, dimensions: Vector3, color: Color, emissive := false) -> MeshInstance3D:
	var visual := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.emission_enabled = emissive
	material.emission = color
	mesh.material = material
	visual.mesh = mesh
	visual.position = location
	parent.add_child(visual)
	return visual
