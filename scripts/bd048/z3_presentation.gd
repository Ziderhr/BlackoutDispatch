extends Node3D
## The room reads the authoritative mission. The GLB supplies only visuals.

const MODEL := preload("res://assets/models/bd048/z3_visuals.glb")
const FLUORESCENT := preload("res://assets/materials/bd036/emit_fluorescent.tres")
const CRT_ON := preload("res://assets/materials/bd036/emit_console_screen.tres")
const WALL := preload("res://assets/materials/bd036/mat_concrete_wall.tres")
const FLOOR := preload("res://assets/materials/bd036/mat_wet_floor.tres")
const EREBUS_THEME := preload("res://ui/erebus_theme.tres")
const LOG_ES := preload("res://assets/audio/bd048/elena_es-419.wav")
const LOG_EN := preload("res://assets/audio/bd048/elena_en-US.wav")
const CUE_ENDS := [0.22, 0.47, 0.70, 1.0]

var room: Node3D
var mission: Node
var breaker: LightSwitch
var audio: AudioDirector
var _crt: Label
var _aux: Label
var _lights: Node3D
var _powered := false
var resonance_phase := "isolated"
var _flicker: Tween
var _tube_material := StandardMaterial3D.new()
var _screen_material := StandardMaterial3D.new()
var _tape: AudioStream
var _last_caption := -1
var _tape_started := false

func mount(shell: Node3D, level: Node3D) -> void:
	position = Vector3(20, 0, -5)
	room = _room_model().instantiate() as Node3D
	add_child(room)
	breaker = level.get_node("Breaker")
	_finish_shell(shell)
	_install_door("Door_West_Leaf", level.get_node("GeneratorDoor"), -PI / 2.0)
	_install_door("Door_North_Leaf", level.get_node("TunnelControlDoor"), 0.0)
	_hide_proxy(breaker)
	_hide_proxy(level.get_node("B02Auxiliary"))
	_hide_proxy(level.get_node("GeneratorRecord"))
	var record_shape := level.get_node("GeneratorRecord/Collision") as CollisionShape3D
	record_shape.position = Vector3(0, 0.91, -0.10)
	var tape_hitbox := BoxShape3D.new()
	tape_hitbox.size = Vector3(0.34, 0.30, 0.32)
	record_shape.shape = tape_hitbox

func _room_model() -> PackedScene:
	return MODEL

func _finish_shell(shell: Node3D) -> void:
	var visuals := shell.get_node("Visuals")
	var collision := shell.get_node("Collision") as StaticBody3D
	visuals.get_node("ControlDesk").free()
	collision.get_node("ControlDesk").free()
	visuals.get_node("ControlDividerSouth").free()
	for mesh: MeshInstance3D in visuals.get_children():
		mesh.material_override = FLOOR if mesh.name == "Floor" else WALL
	# Preserve the full collision partition. Expose the observation glass in its render mesh.
	for part in [
		[Vector3(2.15, 0.51, 1.95), Vector3(0.30, 1.02, 5.5)],
		[Vector3(2.15, 3.11, 1.95), Vector3(0.30, 0.98, 5.5)],
		[Vector3(2.15, 1.8, -0.95), Vector3(0.30, 3.6, 0.30)],
		[Vector3(2.15, 1.8, 5.35), Vector3(0.30, 3.6, 1.30)],
	]:
		var visual := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = part[1]
		mesh.material = WALL
		visual.mesh = mesh
		visual.position = part[0] + Vector3(8, 0, -6)
		visuals.add_child(visual)
	# These measured footprints feed the existing BD-046 nav builder.
	for prop in [
		["ConsoleEast", Vector3(-2.61, 0.50, -3.05), Vector3(0.91, 1.0, 4.72)],
		["ConsoleNorth", Vector3(-4.20, 0.50, -5.27), Vector3(2.24, 1.0, 0.92)],
		["ElenaDesk", Vector3(-4.0, 0.40, 3.92), Vector3(1.85, 0.80, 0.86)],
		["ElenaChair", Vector3(-2.35, 0.52, 3.47), Vector3(0.66, 1.04, 0.66)],
		["Archive", Vector3(-7.40, 0.93, 4.40), Vector3(0.86, 1.86, 1.32)],
		["Filing", Vector3(-5.47, 0.65, 5.62), Vector3(1.26, 1.30, 0.65)],
		["TransformerCage", Vector3(6.70, 1.12, -4.34), Vector3(2.50, 2.24, 3.0)],
		["ToolCart", Vector3(6.70, 0.47, 4.55), Vector3(1.22, 0.94, 0.80)],
		["EastPipeRun", Vector3(7.87, 1.35, 0), Vector3(0.27, 2.70, 11.2)],
		["Valve", Vector3(7.68, 1.45, 1.5), Vector3(0.30, 0.37, 0.31)],
	]:
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		shape.name = prop[0]
		box.size = prop[2]
		shape.shape = box
		shape.position = prop[1] + Vector3(8, 0, -6)
		collision.add_child(shape)

func _hide_proxy(interactable: Node3D) -> void:
	for item in interactable.get_children():
		if item is MeshInstance3D or item is Light3D or item.name == "LeverPivot":
			item.hide()

func _install_door(mesh_name: String, door: Door, yaw: float) -> void:
	var leaf := _mesh(mesh_name)
	var hinge := door.get_node("Hinge") as Node3D
	hinge.get_node("Panel").hide()
	var skin := MeshInstance3D.new()
	skin.name = "BD047Leaf"
	skin.mesh = leaf.mesh
	skin.rotation.y = yaw
	hinge.add_child(skin)
	leaf.hide()

func _ready() -> void:
	_tube_material.albedo_color = Color("#343c3f")
	_screen_material.albedo_color = Color("#101818")
	_crt = _make_screen("Console_CRT_Hero_Screen", Vector2i(512, 384))
	_aux = _make_screen("AuxPanel_Screen", Vector2i(256, 160))
	_lights = Node3D.new()
	_lights.name = "PoweredFixtures"
	add_child(_lights)
	for i in range(1, 5):
		var tube := _mesh("Fluo_Tube_%d" % i)
		# Most GLB primitives carry baked vertex coordinates instead of a node origin.
		var point := to_local(tube.to_global(tube.get_aabb().get_center()))
		_lamp(_lights, point - Vector3.UP * 0.32, Color("#c1e1ec"), 2.2, 7.0)
	_lamp(self, Vector3(-4.25, 1.18, 3.84), Color("#f0a854"), 1.20, 3.6)
	_lamp(self, Vector3(-6.9, 2.7, -0.15), Color("#c38542"), 0.65, 4.4)
	_lamp(self, Vector3(4.05, 2.96, -1.5), Color("#c98a53"), 0.46, 4.6)
	_lights.hide()
	set_process(false)

func _make_screen(mesh_name: String, dimensions: Vector2i) -> Label:
	var viewport := SubViewport.new()
	viewport.size = dimensions
	viewport.disable_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(viewport)
	var background := ColorRect.new()
	background.color = Color("#0b1414")
	viewport.add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var label := Label.new()
	label.theme = EREBUS_THEME
	label.add_theme_font_size_override("font_size", 28 if dimensions.x > 300 else 34)
	viewport.add_child(label)
	label.position = Vector2(12, 6)
	var material := StandardMaterial3D.new()
	material.albedo_texture = viewport.get_texture()
	material.emission_enabled = true
	material.emission_texture = viewport.get_texture()
	material.emission_energy_multiplier = 0.95
	_mesh(mesh_name).material_override = material
	return label

func _lamp(parent: Node3D, at: Vector3, tint: Color, intensity: float, radius: float) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.position = at
	light.light_color = tint
	light.light_energy = intensity
	light.omni_range = radius
	parent.add_child(light)
	return light

func refresh(live := false) -> void:
	var channel: int = mission.aux_channel
	var powered: bool = mission.extraction_enabled
	var staged: bool = breaker.staged
	resonance_phase = "signal_restored" if powered else ("route_armed" if mission.breakers_activated == 1 else "isolated")
	var color := Color("#7bd2a4") if powered or channel == 2 else Color("#dca05e")
	_crt.add_theme_color_override("font_color", color)
	_crt.text = "EREBUS / Z3\n%s\n%s" % [tr("bd048." + resonance_phase), tr("bd048.staged") if staged else "B-02"]
	_aux.add_theme_color_override("font_color", Color("#7bd2a4") if channel == 2 else Color("#dca05e"))
	_aux.text = "AUX B-02\n%s" % tr(["bd048.channel_0", "bd048.channel_1", "bd048.channel_2"][channel])
	for label in [_crt, _aux]:
		(label.get_parent() as SubViewport).render_target_update_mode = SubViewport.UPDATE_ONCE
	_mesh("AuxPanel_LED_Amber").visible = channel == 1
	_mesh("AuxPanel_LED_Green").visible = channel == 2
	_mesh("B02_Status_LED_Red").visible = not powered
	_mesh("B02_Status_LED_Green").visible = powered
	(room.find_child("B02_Lever_Pivot", true, false) as Node3D).rotation_degrees.x = -115.0 if powered else (-35.0 if staged else 0.0)
	if _flicker and (_powered != powered or not live):
		_flicker.kill()
	_lights.visible = powered
	for i in range(1, 5):
		_mesh("Fluo_Tube_%d" % i).material_override = FLUORESCENT if powered else _tube_material
	for i in range(1, 3):
		_mesh("Console_CRT_Screen_%d" % i).material_override = CRT_ON if powered else _screen_material
	if powered and not _powered and live:
		_lights.hide()
		_flicker = create_tween()
		_flicker.tween_callback(_lights.show).set_delay(0.08)
		_flicker.tween_callback(_lights.hide).set_delay(0.06)
		_flicker.tween_callback(_lights.show).set_delay(0.09)
	_powered = powered

func play_tape(track: AudioStream) -> void:
	_tape = track
	_last_caption = -1
	_tape_started = false
	set_process(track != null)

func _process(delta: float) -> void:
	var playback: float = audio.chapter_voice_position(_tape)
	if playback < 0:
		if _tape_started or not audio.is_session_audio_active():
			set_process(false)
		return
	_tape_started = true
	_animate_recorder(delta)
	# The source SRT is a single cue. These proportional splits preserve its complete text.
	var fraction := playback / _tape.get_length()
	var cue := 0
	while cue < CUE_ENDS.size() - 1 and fraction >= CUE_ENDS[cue]:
		cue += 1
	if cue != _last_caption:
		_last_caption = cue
		get_parent().present_tape_caption(cue, maxf(0.3, (CUE_ENDS[cue] - fraction) * _tape.get_length() + 0.15))

func _animate_recorder(delta: float) -> void:
	for part in ["Recorder_Reel_L", "Recorder_Reel_R"]:
		_mesh(part).rotate_y(delta * 4.0)

func _mesh(mesh_name: String) -> MeshInstance3D:
	return room.find_child(mesh_name, true, false) as MeshInstance3D
