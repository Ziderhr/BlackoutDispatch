extends "res://scripts/depth_slice/depth_world.gd"
## BD-040 work at grade Y=0. Canonical locations are (east, north) in meters.

const PLAN := preload("res://scripts/depth_slice/plan_space.gd")
const NAV := preload("res://scripts/bd046/grid_navigation.gd")
const CONTROL := preload("res://scripts/bd046/portal_control.gd")
const DATUM := Vector3(-32, 0, 25)
const DOOR_WIDTH := 1.60
const PORTAL_DEPTH := 1.20
const LINK_REACH := 0.94

var _shortcut: Door
var _shortcut_link: NavigationLink3D
var _extraction_lamp: OmniLight3D
var _purge_audio: OccludedAudioPlayer3D
var _portal_cuts: Array[Rect2] = []

func _prepare_geometry(level: Node3D, geometry: Node3D) -> void:
	$Floor.free()
	level.show()
	for name_to_remove in ["Props", "Details"]:
		level.get_node(name_to_remove).free()
	for previous in geometry.get_children():
		previous.free()

	var patrol := [Vector2(30, 46), Vector2(28.7, 34), Vector2(17.8, 33), Vector2(5, 37),
		Vector2(46.5, 33), Vector2(58, 28), Vector2(37.8, 26.5), Vector2(8, 28)]
	for i in patrol.size():
		_add_marker(geometry, "Waypoint%d" % (i + 1), patrol[i])
	_add_marker(geometry, "RelayExitWest", Vector2(4, 36)).add_to_group("entity_exits")
	_add_marker(geometry, "RelayExitEast", Vector2(58, 34.5)).add_to_group("entity_exits")
	$Entity.position = _world(17.8, 33)
	$MenuCamera.position = _world(32, 35, 2.65)
	$MenuCamera.rotation.y = PI
	$ReceptionCheckpoint.position = _world(32, 43, 1.0)
	_set_box($ReceptionCheckpoint/CollisionShape3D, Vector3(11.5, 2.0, 3.0))
	$PacingDirector/BuildingEntrance.position = _world(32, 46, 1.5)
	_set_box($PacingDirector/BuildingEntrance/CollisionShape3D, Vector3(9, 3, 6.5))

func _build_slice(level: Node3D, _geometry: Node3D) -> void:
	_configure_slice_runtime(level)
	_configure_depth_runtime(level)
	_build_doors(level)
	_build_objectives(level)
	_build_signage(level)
	_place_audio_and_lights(level)

	var navigation := level.get_node("NavigationRegion3D") as NavigationRegion3D
	var obstacles: Array[Rect2] = []
	for item in level.get_children():
		if item is Interactable and not item is Door and item.get_collision_layer_value(1):
			var collision := item.get_node("Collision") as CollisionShape3D
			var box := collision.shape as BoxShape3D
			var bounds: AABB = item.transform * (collision.transform * AABB(-box.size * 0.5, box.size))
			obstacles.append(Rect2(bounds.position.x, bounds.position.z, bounds.size.x, bounds.size.z).grow(NAV.RELAY_MARGIN))
	navigation.use_edge_connections = false
	navigation.navigation_mesh = NAV.build($SpatialModules, _portal_cuts, obstacles)

func _build_doors(level: Node3D) -> void:
	_install_portal(level, level.get_node("MainEntranceDoor"), _world(32, 41), 0.0)
	_install_portal(level, _new_door("HubReceptionDoor", "hub_reception"), _world(32, 37), PI)
	_install_portal(level, _new_door("TransformersDoor", "transformers_west"), _world(20, 32), PI * 0.5)
	_install_portal(level, _new_door("HubWestDoor", "transformers_east"), _world(24, 32), -PI * 0.5)
	_install_portal(level, _new_door("HubEastDoor", "hub_control"), _world(40, 30), PI * 0.5)
	_install_portal(level, level.get_node("GeneratorDoor"), _world(44, 30), -PI * 0.5)
	_install_portal(level, _new_door("TunnelReceptionDoor", "tunnel_reception"), _anchor("Z5NE", "Z0Threshold"), PI * 0.5)
	_install_portal(level, _new_door("TunnelControlDoor", "tunnel_control"), _anchor("Z5NE", "Z3Threshold"), 0.0)
	_shortcut = _new_door("TransformerShortcut", "transformer_shortcut", EXIT_GATE)
	_shortcut.locked_key = "bd046.shortcut_locked"
	_shortcut_link = _install_portal(level, _shortcut, _world(22, 27), PI * 0.5)
	_gate = _new_door("SliceGate", "slice_gate", EXIT_GATE)
	_gate.locked_key = "bd046.extraction_locked"
	_exit_link = _install_portal(level, _gate, _anchor("Z1", "Gate"), PI)
	_exit_link.name = "ExitNavigationLink"
	_gate.passage_changed.connect(_on_passage_changed)

func _new_door(node_name: String, id: String, behavior: Script = null) -> Door:
	var door := DOOR_SCENE.instantiate() as Door
	if behavior:
		door.set_script(behavior)
	door.name = node_name
	door.persistent_id = id
	return door

func _install_portal(level: Node3D, door: Door, point: Vector3, yaw: float) -> NavigationLink3D:
	door.position = point
	door.rotation.y = yaw
	_resize_leaf(door, DOOR_WIDTH)
	if door.get_parent() == null:
		level.add_child(door)
	var normal := Vector3.BACK.rotated(Vector3.UP, yaw)
	var link := NavigationLink3D.new()
	link.name = str(door.name) + "Link"
	link.enabled = false
	link.start_position = point - normal * LINK_REACH
	link.end_position = point + normal * LINK_REACH
	level.add_child(link)
	if door != _gate:
		_add_portal_control(door, "NearControl", 0.39)
		_add_portal_control(door, "FarControl", -0.39)
		door.passage_changed.connect(func(passable: bool) -> void: link.enabled = passable and door.allows_opening())
	# Physical jambs bound the sides. Leave a nav-only gap for door state.
	var cut_size := Vector2(PORTAL_DEPTH, DOOR_WIDTH) if absf(normal.x) > 0.5 else Vector2(DOOR_WIDTH, PORTAL_DEPTH)
	_portal_cuts.append(Rect2(Vector2(point.x, point.z) - cut_size * 0.5, cut_size))
	return link

func _add_portal_control(door: Door, control_name: String, side: float) -> void:
	var panel := CONTROL.new()
	panel.name = control_name
	panel.position = Vector3(0.93, 1.14, side)
	panel.collision_layer = 0
	panel.collision_mask = 0
	panel.set_collision_layer_value(CONTROL.INTERACTION_LAYER, true)
	var hitbox := CollisionShape3D.new()
	hitbox.name = "Collision"
	var size := Vector3(0.20, 0.24, 0.10)
	_set_box(hitbox, size)
	panel.add_child(hitbox)
	_station_box(panel, Vector3.ZERO, size, Color("#435755"))
	_station_box(panel, Vector3(0, 0.025, signf(side) * 0.052), Vector3(0.09, 0.03, 0.01), Color("#d98a2b"), true)
	door.add_child(panel)

func _build_objectives(level: Node3D) -> void:
	var b01 := level.get_node("BreakerHallway") as LightSwitch
	b01.position = _anchor("Z2", "BreakerHallway")
	b01.action_key = "bd046.b01_purge"
	_purge_audio = OccludedAudioPlayer3D.new()
	_purge_audio.name = "Purge"
	_purge_audio.stream = GameManager.BREAKER_POWERUP_STREAM
	_purge_audio.bus = &"Props_World"
	_purge_audio.area_mask = AudioDirector.PROP_AREA_MASK
	_purge_audio.volume_db = -6.0
	_purge_audio.max_distance = 18.0
	b01.add_child(_purge_audio)
	level.get_node("Breaker").position = _anchor("Z3", "Breaker")
	level.get_node("Breaker").calibration_key = "bd046.calibrate"
	level.get_node("ArchiveRecord").position = _world(28.5, 44.7, 0.91)
	level.get_node("RadioRecord").position = _world(35.8, 31.4)
	level.get_node("IncidentRecord").position = _anchor("Z2", "KowalskiTape")
	level.get_node("GeneratorRecord").position = _anchor("Z3", "ElenaTape")
	_auxiliary = _make_station(level, "B02Auxiliary", _anchor("Z3", "B02Auxiliary"), STATION.Kind.AUXILIARY)
	_make_station(level, "FieldMap", _anchor("Z0", "FieldMap"), STATION.Kind.MAP)
	_seal_station = _make_station(level, "ExitSeal", _anchor("Z1", "ExitSeal"), STATION.Kind.SEAL)
	_seal_station.rotation.y = -PI * 0.5

	var extraction := level.get_node("ExtractionZone") as Area3D
	extraction.position = _anchor("Z1", "Extraction") + Vector3.UP * 1.1
	_set_box(extraction.get_node("ExtractionShape"), Vector3(2.30, 2.20, 1.75))
	var checkpoint := CampaignCheckpoint.new()
	checkpoint.name = "PoweredCheckpoint"
	checkpoint.checkpoint_id = "powered"
	checkpoint.position = _world(32, 24.85, 1.0)
	checkpoint.collision_layer = 0
	checkpoint.collision_mask = 2
	checkpoint.monitorable = false
	var trigger := CollisionShape3D.new()
	_set_box(trigger, Vector3(2.0, 2.0, 0.65))
	checkpoint.add_child(trigger)
	level.add_child(checkpoint)

func _build_signage(level: Node3D) -> void:
	_sign(level, "Z0  /  RECEPCIÓN", _world(32, 49.98, 2.55), 0)
	_sign(level, "Z1  /  NODO CENTRAL", _world(32, 41, 3.08), PI)
	_sign(level, "Z5-NE  /  SERVICIO", _world(37.98, 45, 3.08), -PI * 0.5)
	_sign(level, "Z2  /  B-01", _world(24.02, 32, 3.08), PI * 0.5)
	_sign(level, "Z3  /  B-02", _world(39.98, 30, 3.08), -PI * 0.5)
	_sign(level, "Z5-NE  /  SERVICIO", _world(52, 35.98, 3.08), 0)
	_sign(level, "ATAJO  /  B-01", _world(24.02, 27, 3.08), PI * 0.5)
	_sign(level, "B-01  /  PURGA", _world(6, 34.68, 1.85), 0)
	_sign(level, "AUX  /  CANAL II · RETORNO", _world(52.5, 33.53, 1.62), 0)
	_sign(level, "B-02  /  GALERÍA", _world(56.5, 32.68, 1.85), 0)
	_sign(level, "Z1  /  EXTRACCIÓN", _world(32, 26.82, 3.10), PI)
	_sign(level, "CIERRE  /  SEAL", _world(33.38, 25.6, 1.84), -PI * 0.5)
	for point in [Vector2(28, 23), Vector2(36, 23), Vector2(9, 25), Vector2(52, 24)]:
		_sign(level, "SELLADA", _world(point.x, point.y + 0.02, 1.80), PI)

func _place_audio_and_lights(level: Node3D) -> void:
	var placements := {
		"EmergencyLightCorridor": _world(32, 32, 4.0), "EmergencyLightCorner": _world(12, 34, 3.8),
		"EmergencyLightOffice": _world(49, 29, 3.0), "GeneratorLight": _world(56.5, 32.5, 3.25),
		"PorchLight": _world(32, 47, 3.05), "HallwayBreakerLight": _world(6, 34.5, 3.3),
		"OfficeBreakerLight": _world(52.5, 34, 3.0),
	}
	for light_name: String in placements:
		level.get_node("Lights/" + light_name).position = placements[light_name]
	_light(level, _world(43, 45, 3.1), Color("#687c89"))
	_light(level, _world(52, 39.5, 3.1), Color("#69777d"))
	_light(level, _world(15.5, 27.5, 3.6), Color("#b17b52"))
	_light(level, _world(32, 39, 3.2), Color("#657f87"))
	_route_lamp = OmniLight3D.new()
	_route_lamp.name = "AuxiliaryRouteLamp"
	_route_lamp.position = _world(52.5, 33.4, 3.05)
	_route_lamp.omni_range = 6.0
	_route_lamp.light_color = Color("#da6229")
	_route_lamp.light_energy = 0.25
	level.add_child(_route_lamp)
	_extraction_lamp = OmniLight3D.new()
	_extraction_lamp.name = "ExtractionStatusLamp"
	_extraction_lamp.position = _world(32, 27.55, 2.65)
	_extraction_lamp.omni_range = 3.0
	_extraction_lamp.light_color = Color("#b83b2a")
	level.add_child(_extraction_lamp)

	var audio := $AudioDirector
	audio.conduit_position = _world(51.9, 33.0, 1.7)
	audio.quiet_zone = Rect2(12, -11, 16, 12)
	audio.reverb_zones = [
		[&"Reception", _world(32, 45.5, 1.8), Vector3(12, 3.6, 9), 0.20, 0.35],
		[&"Hub", _world(32, 30, 2.75), Vector3(16, 5.5, 14), 0.35, 0.75],
		[&"Transformers", _world(11, 32, 2.25), Vector3(18, 4.5, 14), 0.25, 0.55],
		[&"Control", _world(52, 30, 1.8), Vector3(16, 3.6, 12), 0.15, 0.25],
		[&"TunnelEW", _world(45.7, 45, 1.8), Vector3(15.4, 3.6, 2.8), 0.30, 0.45],
		[&"TunnelNS", _world(52, 39.8, 1.8), Vector3(2.8, 3.6, 7.6), 0.30, 0.45],
	]

func _configure_field_map() -> void:
	_map.regions.assign(NAV.floor_rects($SpatialModules))
	_map.marks = [
		["Z0", _world(29, 46)], ["Z1", _world(29, 33)], ["Z2 · B-01", _world(4, 34.5)],
		["Z3 · B-02", _world(47, 29)], ["AUX", _world(50, 33.5)], ["Z5-NE", _world(43, 45)],
		["EXT", _world(30.6, 24.5)],
	]

func start_campaign_round(snapshot: Dictionary, spawn: Vector3, show_intro: bool) -> void:
	super.start_campaign_round(snapshot, spawn, show_intro)
	var player := players_container.get_node("1")
	player.interact_ray.set_collision_mask_value(CONTROL.INTERACTION_LAYER, true)
	player.slice_extraction_key = "bd046.extract"
	player.set_objective_state($GameManager.breakers_activated, $GameManager.extraction_enabled)
	if snapshot.get("checkpoint", "entry") in ["entry", "reception"]:
		player.rotation.y = PI

func _on_power_updated(update: Dictionary) -> void:
	if update.live and (update.session_epoch != _epoch or update.power_revision <= _consumed_revision):
		return
	super._on_power_updated(update)
	var shortcut_open: bool = update.circuits.has("b01")
	_shortcut.unlocked = shortcut_open
	if not update.live:
		_shortcut.sync_initial_state(shortcut_open and _shortcut.is_open())
		if _purge_audio.playing:
			_purge_audio.stop_occluded()
	elif update.anchor_id == "b01":
		_shortcut._apply_state(true, 0)
		_purge_audio.play_occluded()
		NoiseSystem.emit_noise(1, update.position, 13.0, 1.0)
	_shortcut_link.enabled = shortcut_open and _shortcut.is_passable()
	_extraction_lamp.light_color = Color("#42b883") if update.extraction_enabled else Color("#b83b2a")

func toggle_exit_seal() -> void:
	var player := players_container.get_node_or_null("1") as Node3D
	if player == null or not $GameManager.extraction_enabled:
		return
	var point := PLAN.to_plan(player.position, DATUM)
	if not Rect2(30.6, 23, 2.8, 3.0).has_point(point):
		return
	super.toggle_exit_seal()
	campaign_service().reach_checkpoint(self, "powered", true)

func _route_hint_key() -> String:
	return "bd046.route_hint"

func report_aux_required() -> void:
	speak("bd046.calibrate")

func speak(key: String, voice: AudioStream = null) -> void:
	match key:
		"slice.intro": super.speak("bd046.intro")
		"slice.route_live": super.speak("bd046.route_hint")
		"slice.return_voice": super.speak("bd046.extract")
		_: super.speak(key, voice)

func _anchor(module_name: String, marker_name: String) -> Vector3:
	var module := $SpatialModules.get_node(module_name) as Node3D
	return module.position + (module.get_node("Anchors/" + marker_name) as Marker3D).position

func _add_marker(parent: Node3D, node_name: String, plan_point: Vector2) -> Marker3D:
	var marker := Marker3D.new()
	marker.name = node_name
	marker.position = PLAN.to_world(plan_point, DATUM)
	parent.add_child(marker)
	return marker

func _set_box(collision: CollisionShape3D, dimensions: Vector3) -> void:
	var box := BoxShape3D.new()
	box.size = dimensions
	collision.shape = box

func _world(east: float, north: float, height := 0.0) -> Vector3:
	return PLAN.to_world(Vector2(east, north), DATUM) + Vector3.UP * height
