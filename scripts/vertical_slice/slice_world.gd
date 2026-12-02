extends "res://scripts/main.gd"
## Measured greybox variant of the BD-041 campaign scene.

const SLICE_MISSION := preload("res://scripts/vertical_slice/slice_mission.gd")
const SLICE_AUDIO := preload("res://scripts/vertical_slice/slice_audio.gd")
const TERMINAL := preload("res://scripts/vertical_slice/terminal.gd")
const EXIT_GATE := preload("res://scripts/vertical_slice/exit_gate.gd")
const DOOR_SCENE := preload("res://scenes/interactables/door.tscn")
const RECORD_SCRIPT := preload("res://scripts/vertical_slice/voice_record.gd")

const VOICES := {
	"intro": preload("res://assets/audio/vertical_slice/intro.wav"),
	"route_live": preload("res://assets/audio/vertical_slice/route_live.wav"),
	"return_voice": preload("res://assets/audio/vertical_slice/return_voice.wav"),
	"reception": preload("res://assets/audio/vertical_slice/reception.wav"),
	"corridor": preload("res://assets/audio/vertical_slice/corridor.wav"),
	"substation": preload("res://assets/audio/vertical_slice/substation.wav"),
	"monitor": preload("res://assets/audio/vertical_slice/monitor.wav"),
}

const RELAY_HEIGHT := 2.45
const RELAY_RADIUS := 0.45
const WALKABLE := [
	Rect2(-5.30, -2.65, 10.60, 7.30),
	Rect2(-0.50, 4.65, 1.00, 0.70),
	Rect2(-14.30, 5.35, 28.60, 13.95),
	Rect2(-0.90, -3.35, 1.80, 0.70),
	Rect2(-0.90, -10.85, 1.80, 7.50),
	Rect2(-0.90, -12.60, 5.65, 1.75),
	Rect2(4.75, -12.60, 0.50, 1.75),
	Rect2(5.25, -12.60, 3.60, 1.75),
	Rect2(9.30, -12.60, 5.90, 1.75),
	Rect2(4.75, -13.85, 0.50, 1.25),
	Rect2(4.65, -17.30, 2.10, 3.45),
	Rect2(5.30, 0.75, 1.20, 0.50),
	Rect2(6.50, -1.30, 3.65, 2.60),
]

var _gate: Door
var _exit_link: NavigationLink3D
var _consumed_revision := 0
var _epoch := 0

func _enter_tree() -> void:
	super._enter_tree()
	var level := $LevelGreybox
	var geometry := level.get_node("Geometry")
	_prepare_geometry(level, geometry)
	_configure_relay($Entity)
	_build_slice(level, geometry)

func _prepare_geometry(level: Node3D, geometry: Node3D) -> void:
	# Keep existing anchors, mission endpoints and the adjacent office/patio.
	# Dimensions are to collider faces, in meters.
	_wall_x(geometry, "ReceptionSouthWest", -6.30, -1.00)
	_wall_x(geometry, "ReceptionSouthEast", 1.00, 6.30)
	_opening_lintel(geometry, "MainDoorLintel", 2.00)
	_wall_x(geometry, "ReceptionNorthWest", -6.00, -1.40)
	_wall_x(geometry, "ReceptionNorthEast", 1.40, 6.00)
	for name_and_x in [["CorridorAWest", -1.55], ["CorridorAEast", 1.55]]:
		var wall := geometry.get_node(name_and_x[0]) as CSGBox3D
		wall.position.x = name_and_x[1]
		wall.position.z = -6.625
		wall.size.z = 7.25
	var roof_a := geometry.get_node("CorridorACeiling") as CSGBox3D
	roof_a.position.z = -6.70
	roof_a.size = Vector3(3.40, 0.20, 7.80)

	_wall_x(geometry, "CorridorBNorthWest", -1.70, 4.25)
	_wall_x(geometry, "CorridorBNorthEast", 5.75, 9.00)
	_opening_lintel(geometry, "GeneratorDoorLintel", 1.50)
	var wall_b := geometry.get_node("CorridorBSouth") as CSGBox3D
	wall_b.position.z = -10.15
	_wall_x(geometry, "CorridorBSouth", 1.40, 9.15)
	for name in ["CorridorBWest", "CorridorBEast"]:
		var wall := geometry.get_node(name) as CSGBox3D
		wall.position.z = -11.70
		wall.size.z = 3.40
	(geometry.get_node("CorridorBWest") as CSGBox3D).position.x = -1.55
	var roof_b := geometry.get_node("CorridorBCeiling") as CSGBox3D
	roof_b.position.z = -11.70
	roof_b.size = Vector3(10.85, 0.20, 3.40)

	_wall_z(geometry, "ReceptionEastSouth", -3.0, 0.25)
	_wall_z(geometry, "ReceptionEastNorth", 1.75, 5.0)
	var office_lintel := geometry.get_node("OfficeDoorLintel") as CSGBox3D
	office_lintel.position.y = 3.20
	office_lintel.size = Vector3(0.30, 0.80, 1.50)

	# The old decorative jambs and beam widths describe the old geometry.
	var details := level.get_node("Details")
	for detail in details.get_children():
		if "Frame" in detail.name or detail.name.begins_with("CorridorEntry"):
			detail.hide()
	(geometry.get_node("Waypoint3") as Marker3D).position.z = -11.75
	_resize_leaf(level.get_node("MainEntranceDoor"), 2.0)
	_resize_leaf(level.get_node("GeneratorDoor"), 1.5)
	level.get_node("NavigationRegion3D").layout_rects.assign(WALKABLE)

func _ready() -> void:
	super._ready()
	_campaign_message.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_campaign_message.offset_left = -360.0
	_campaign_message.offset_right = -22.0
	_campaign_message.offset_top = 22.0
	_campaign_message.offset_bottom = 48.0
	_campaign_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	$GameManager.power_updated.connect(_on_power_updated)

func start_campaign_round(snapshot: Dictionary, spawn: Vector3, show_intro: bool) -> void:
	super.start_campaign_round(snapshot, spawn, false)
	var player := players_container.get_node("1")
	player.objective_total = 2
	player.slice_objectives = true
	player.set_objective_state($GameManager.breakers_activated, $GameManager.extraction_enabled)
	if snapshot.get("checkpoint", "entry") != "entry":
		$PacingDirector.resume_after_entry()
	if show_intro:
		speak("slice.intro", voice_for("intro"))

func voice_for(id: String) -> AudioStream:
	if not TranslationServer.get_locale().begins_with("es"):
		return null
	return VOICES.get(id) as AudioStream

func speak(key: String, voice: AudioStream = null) -> void:
	var player := players_container.get_node_or_null("1")
	if player:
		player._show_transmission(key)
		if voice:
			_audio_director.play_chapter_voice(voice)

func _on_power_updated(update: Dictionary) -> void:
	if not update.live:
		_epoch = update.session_epoch
		_consumed_revision = update.power_revision
		_gate.unlocked = update.extraction_enabled
		_exit_link.enabled = update.extraction_enabled
		_gate.sync_initial_state(update.extraction_enabled)
		return
	if update.session_epoch != _epoch or update.power_revision <= _consumed_revision:
		return
	_consumed_revision = update.power_revision
	if not update.power_restored:
		speak("slice.route_live", voice_for("route_live"))
		return
	_gate.unlocked = update.extraction_enabled
	_gate._apply_state(true, 0)
	$PacingDirector.request_restoration_tension(update.circuits.size(), update.position)
	_audio_director.on_resonance()
	speak("slice.return_voice", voice_for("return_voice"))

func _configure_slice_runtime(level: Node3D) -> void:
	$GameManager.set_script(SLICE_MISSION)
	$GameManager.max_breakers = 2
	$PacingDirector.use_power_updates = true
	$PacingDirector.intro_duration = 15.0
	$AudioDirector.set_script(SLICE_AUDIO)

	var b01 := level.get_node("BreakerHallway") as LightSwitch
	var b02 := level.get_node("Breaker") as LightSwitch
	b01.set_script(TERMINAL)
	b01.persistent_id = "b01"
	b02.set_script(TERMINAL)
	b02.persistent_id = "b02"
	b02.needs_route = true
	b02.route_path = NodePath("../BreakerHallway")
	level.get_node("BreakerOffice").free()

	for name in ["ArchiveRecord", "IncidentRecord", "GeneratorRecord", "RadioRecord"]:
		level.get_node(name).set_script(RECORD_SCRIPT)
	level.get_node("ArchiveRecord").voice_id = "reception"
	level.get_node("ArchiveRecord").message_key = "slice.reception_voice"
	level.get_node("IncidentRecord").voice_id = "corridor"
	level.get_node("IncidentRecord").message_key = "slice.corridor_voice"
	level.get_node("IncidentRecord").persistent_id = "corridor"
	level.get_node("GeneratorRecord").voice_id = "substation"
	level.get_node("GeneratorRecord").message_key = "slice.substation_voice"
	level.get_node("GeneratorRecord").persistent_id = "substation"
	level.get_node("RadioRecord").voice_id = "monitor"
	level.get_node("RadioRecord").message_key = "slice.monitor_voice"
	level.get_node("RadioRecord").persistent_id = "monitor"

func _build_slice(level: Node3D, geometry: Node3D) -> void:
	_configure_slice_runtime(level)
	level.get_node("IncidentRecord").position = Vector3(7.5, 0, -12.75)
	# The eastern end of the B corridor becomes an independent extraction branch.
	var east := geometry.get_node("CorridorBEast") as CSGBox3D
	var material := east.material
	east.free()
	_box(geometry, "GateFrameNorth", Vector3(9, 1.8, -12.96), Vector3(0.30, 3.60, 0.52), material)
	_box(geometry, "GateFrameSouth", Vector3(9, 1.8, -10.44), Vector3(0.30, 3.60, 0.52), material)
	_box(geometry, "GateLintel", Vector3(9, 3.20, -11.70), Vector3(0.30, 0.80, 2.00), material)
	_box(geometry, "ExitNorth", Vector3(12.40, 1.8, -13.25), Vector3(7.10, 3.60, 0.30), material)
	_box(geometry, "ExitSouth", Vector3(12.40, 1.8, -10.15), Vector3(7.10, 3.60, 0.30), material)
	_box(geometry, "ExitEnd", Vector3(15.9, 1.8, -11.7), Vector3(0.30, 3.60, 3.40), material)
	_box(geometry, "ExitCeiling", Vector3(12.4, 3.7, -11.7), Vector3(7.10, 0.20, 3.40), material)
	_gate = DOOR_SCENE.instantiate() as Door
	_gate.set_script(EXIT_GATE)
	_gate.name = "SliceGate"
	_gate.persistent_id = "slice_gate"
	_gate.rotation.y = -PI * 0.5
	_gate.position = Vector3(9, 0, -11.7)
	_resize_leaf(_gate, 2.0)
	level.add_child(_gate)
	_exit_link = NavigationLink3D.new()
	_exit_link.name = "ExitNavigationLink"
	_exit_link.start_position = Vector3(8.70, 0, -11.70)
	_exit_link.end_position = Vector3(9.45, 0, -11.70)
	_exit_link.enabled = false
	level.add_child(_exit_link)
	_gate.passage_changed.connect(_on_passage_changed)

	var extraction := level.get_node("ExtractionZone") as Area3D
	extraction.position = Vector3(14.15, 1.1, -11.7)
	var bounds := BoxShape3D.new()
	bounds.size = Vector3(2.2, 2.2, 2.50)
	extraction.get_node("ExtractionShape").shape = bounds
	var checkpoint := CampaignCheckpoint.new()
	checkpoint.checkpoint_id = "powered"
	checkpoint.position = Vector3(11.8, 1, -11.7)
	checkpoint.collision_layer = 0
	checkpoint.collision_mask = 2
	checkpoint.monitorable = false
	var trigger := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.2, 2.0, 2.75)
	trigger.shape = shape
	checkpoint.add_child(trigger)
	level.add_child(checkpoint)

	_sign(level, "Z0  /  ACCESO", Vector3(-2.5, 2.2, 5.18), 0)
	_sign(level, "Z1  /  RECEPCIÓN", Vector3(3.0, 2.4, -2.82), 0)
	_sign(level, "B-01", Vector3(-4.0, 2.25, -2.81), 0)
	_sign(level, "Z2  /  DISTRIBUCIÓN", Vector3(0, 2.40, -12.88), 0)
	_sign(level, "Z3  /  B-02", Vector3(5, 2.30, -17.82), 0)
	_sign(level, "Z5  /  EXTRACCIÓN", Vector3(15.68, 2.20, -11.7), -PI * 0.5)
	_light(level, Vector3(12.5, 2.8, -11.7), Color(0.35, 0.75, 0.62))
	_light(level, Vector3(-4.0, 2.8, -2.3), Color(0.86, 0.58, 0.32))

func _on_passage_changed(passable: bool) -> void:
	_exit_link.enabled = passable and _gate.unlocked

func _box(parent: Node, node_name: String, location: Vector3, size: Vector3, material: Material) -> void:
	var box := CSGBox3D.new()
	box.name = node_name
	box.position = location
	box.size = size
	box.material = material
	box.use_collision = true
	parent.add_child(box)

func _sign(parent: Node, caption: String, location: Vector3, yaw: float) -> void:
	var label := Label3D.new()
	label.text = caption
	label.position = location
	label.rotation.y = yaw
	label.font_size = 58
	label.pixel_size = 0.0032
	label.outline_size = 10
	label.modulate = Color(0.8, 0.91, 0.78)
	label.no_depth_test = false
	parent.add_child(label)

func _light(parent: Node, point: Vector3, color: Color) -> void:
	var light := OmniLight3D.new()
	light.position = point
	light.light_color = color
	light.light_energy = 1.3
	light.omni_range = 7.0
	parent.add_child(light)

func _wall_x(parent: Node, name: String, left: float, right: float) -> void:
	var wall := parent.get_node(name) as CSGBox3D
	wall.position.x = (left + right) * 0.5
	wall.size.x = right - left

func _wall_z(parent: Node, name: String, near: float, far: float) -> void:
	var wall := parent.get_node(name) as CSGBox3D
	wall.position.z = (near + far) * 0.5
	wall.size.z = far - near

func _opening_lintel(parent: Node, name: String, width: float) -> void:
	var lintel := parent.get_node(name) as CSGBox3D
	lintel.position.y = 3.20
	lintel.size = Vector3(width, 0.8, 0.3)

func _resize_leaf(door: Door, width: float) -> void:
	var hinge := door.get_node("Hinge") as Node3D
	hinge.position.x = -width * 0.5
	var panel := hinge.get_node("Panel") as Node3D
	panel.position = Vector3(width * 0.5, 1.40, 0.0)
	panel.scale = Vector3(width, 2.8 / 2.2, 1.0)
	var shape := BoxShape3D.new()
	shape.size = Vector3(width, 2.8, 0.08)
	var collision := door.get_node("Collision") as CollisionShape3D
	collision.shape = shape
	collision.position.y = 1.40

func _configure_relay(entity: Entity) -> void:
	var shape := CapsuleShape3D.new()
	shape.height = RELAY_HEIGHT
	shape.radius = RELAY_RADIUS
	var collision := entity.get_node("CollisionShape3D") as CollisionShape3D
	collision.shape = shape
	collision.position.y = RELAY_HEIGHT * 0.5
	# Increase only the primitive presentation and keep the actor root unit scale.
	var visual_scale := RELAY_HEIGHT / 1.885
	for node_path in ["Body", "LeftLeg", "RightLeg", "Light"]:
		var node := entity.get_node(node_path) as Node3D
		node.position *= visual_scale
		node.scale *= visual_scale
	var agent := entity.get_node("NavigationAgent3D") as NavigationAgent3D
	agent.height = RELAY_HEIGHT
	agent.radius = RELAY_RADIUS
