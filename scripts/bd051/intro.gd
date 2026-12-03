extends Node3D
## The prologue uses the production avatar. Animation owns the vehicle and shaft only.

enum Phase { APPROACH, GEAR, EXTERIOR, DESCENT, LANDING }
const AVATAR := preload("res://scenes/player.tscn")
const CONTROL := preload("res://scripts/bd051/intro_interactable.gd")
const UI_STYLE := preload("res://scripts/bd048/erebus_ui.gd")
const THEME := preload("res://ui/erebus_theme.tres")
const INTERACTION_LAYER := 16
const SKIP_HOLD := 1.15
const DOOR_OPEN := preload("res://assets/audio/bd024/props/SFX_Door_Metal_Open.wav")
const DOOR_CLOSE := preload("res://assets/audio/bd024/props/SFX_Door_Metal_Close.wav")
const CLICK := preload("res://assets/audio/switch_click.wav")
const AMBIENCE := preload("res://assets/audio/bd024/ambience/AMB_Grid_Base_Dark.ogg")

var phase := Phase.APPROACH
var equipment := {"flashlight": false, "diagnostics": false}
var access_granted := false
var _skip_elapsed := 0.0
var _completing := false
var _active := false
var _player: CharacterBody3D
var _controls: Dictionary[StringName, Interactable] = {}
var _instructions: Label
var _skip_label: Label
var _title: Label
var _ambience: AudioStreamPlayer
var _sound: AudioStreamPlayer3D

@onready var _timeline: AnimationPlayer = $Timeline
@onready var _path: Path3D = $Layout/Approach
@onready var _follow: PathFollow3D = $Layout/Approach/Follow
@onready var _cabin: Node3D = $Layout/Approach/Follow/Cabin
@onready var _layout: Node3D = $Layout

func _ready() -> void:
	get_tree().auto_accept_quit = false
	var curve := Curve3D.new()
	curve.add_point(Vector3(0, 0, 34))
	curve.add_point(Vector3(0, 0, 0))
	_path.curve = curve
	_follow.loop = false
	_follow.rotation_mode = PathFollow3D.ROTATION_NONE
	_build_timeline()
	_build_interface()
	_build_controls()
	_build_audio()
	_update_presentation()

func start_campaign_round(snapshot: Dictionary, spawn: Vector3, _fresh: bool) -> void:
	var saved_gear: Variant = snapshot.get("equipment", {})
	if saved_gear is Dictionary:
		for item in equipment:
			equipment[item] = saved_gear.get(item, false) == true
	access_granted = snapshot.get("access_granted", false) == true
	var checkpoint: String = snapshot.checkpoint
	var in_cabin := checkpoint in ["entry", "gear"]
	_follow.progress_ratio = 0.0 if checkpoint == "entry" else 1.0
	_spawn_avatar(in_cabin, spawn)
	_active = true
	_ambience.play()
	match checkpoint:
		"entry":
			phase = Phase.APPROACH
			_timeline.play(&"approach")
		"gear": phase = Phase.GEAR
		"exterior": phase = Phase.EXTERIOR
		"lift": _play_descent()
	_update_presentation()

func _spawn_avatar(in_cabin: bool, spawn: Vector3) -> void:
	_player = AVATAR.instantiate() as CharacterBody3D
	_player.get_node("MultiplayerSynchronizer").free()
	_player.name = "1"
	_player.show_intro = false
	_player.campaign_spawn = Vector3.ZERO if in_cabin else spawn
	_player.locomotion_locked = in_cabin
	var holder: Node3D = _cabin.get_node("Seat") if in_cabin else $Players
	holder.add_child(_player)
	_player.enable_crouch()
	_player.interact_ray.set_collision_mask_value(INTERACTION_LAYER, true)
	_player.objective_label.get_parent().hide()
	UI_STYLE.style_hud(_player)
	_player.flashlight.hide()

func _build_timeline() -> void:
	var library := AnimationLibrary.new()
	var approach := _motion(40.0, NodePath("Layout/Approach/Follow:progress_ratio"), 0.0, 1.0)
	_cues(approach, [
		[2.0, &"_say", ["bd051.dispatch_1", 7.5]],
		[10.0, &"_say", ["bd051.daniel_1", 12.5]],
		[23.0, &"_say", ["bd051.dispatch_2", 8.0]],
		[32.0, &"_say", ["bd051.daniel_2", 5.0]],
	])
	library.add_animation(&"approach", approach)
	var descent := _motion(50.0, NodePath("Layout/ShaftMotion:position"), Vector3.ZERO, Vector3(0, 25, 0))
	_cues(descent, [[24.0, &"_show_title", []], [30.0, &"_hide_title", []]])
	library.add_animation(&"descent", descent)
	_timeline.add_animation_library(&"", library)
	_timeline.animation_finished.connect(_animation_finished)

func _motion(duration: float, path: NodePath, from: Variant, to: Variant) -> Animation:
	var result := Animation.new()
	result.length = duration
	var track := result.add_track(Animation.TYPE_VALUE)
	result.track_set_path(track, path)
	result.track_insert_key(track, 0.0, from)
	result.track_insert_key(track, duration, to)
	return result

func _cues(animation: Animation, entries: Array) -> void:
	var track := animation.add_track(Animation.TYPE_METHOD)
	animation.track_set_path(track, NodePath("."))
	for entry in entries:
		animation.track_insert_key(track, entry[0], {"method": entry[1], "args": entry[2]})

func _build_interface() -> void:
	var root := Control.new()
	root.theme = THEME
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	$UI.add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_instructions = _label(root, Vector2(22, 23), 18)
	_skip_label = _label(root, Vector2(22, 52), 15)
	_title = _label(root, Vector2.ZERO, 43)
	_title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title.text = "BLACKOUT DISPATCH"
	_title.hide()
	get_node("/root/Translations").language_changed.connect(func(_lang: String) -> void: _update_instructions())

func _label(parent: Control, at: Vector2, size_px: int) -> Label:
	var label := Label.new()
	label.position = at
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", size_px)
	label.add_theme_color_override("font_outline_color", Color("#0a1116"))
	label.add_theme_constant_override("outline_size", 6)
	parent.add_child(label)
	return label

func _build_controls() -> void:
	_add_control(_cabin.get_node("Flashlight"), &"flashlight", "bd051.take_light", Vector3(0.30, 0.16, 0.26), Color("#baa26f"))
	_add_control(_cabin.get_node("Diagnostics"), &"diagnostics", "bd051.take_module", Vector3(0.36, 0.18, 0.26), Color("#547d7d"))
	_add_control(_cabin.get_node("ExitHandle"), &"exit", "bd051.exit_vehicle", Vector3(0.16, 0.16, 0.21), Color("#aa7d55"))
	_add_control($Layout/Exterior/Reader, &"reader", "bd051.reader", Vector3(0.27, 0.30, 0.18), Color("#a77539"))
	_add_control($Layout/Lift/Panel, &"lift", "bd051.lift", Vector3(0.25, 0.33, 0.28), Color("#639292"))
	var exit := Area3D.new()
	exit.collision_layer = 0
	exit.collision_mask = 2
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.35, 2.0, 0.8)
	collider.shape = shape
	exit.add_child(collider)
	exit.position.y = 1.0
	$Layout/Landing/GridHandoff.add_child(exit)
	exit.body_entered.connect(_on_handoff)

func _add_control(socket: Node3D, action: StringName, title_key: String, dimensions: Vector3, tint: Color) -> void:
	var control := CONTROL.new()
	control.controller = self
	control.action = action
	control.title_key = title_key
	control.collision_layer = 0
	control.collision_mask = 0
	var collision := CollisionShape3D.new()
	collision.name = "Collision"
	var box := BoxShape3D.new()
	box.size = dimensions
	collision.shape = box
	control.add_child(collision)
	var prop := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = dimensions * 0.91
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	material.emission_enabled = true
	material.emission = tint * 0.4
	mesh.material = material
	prop.mesh = mesh
	control.add_child(prop)
	socket.add_child(control)
	_controls[action] = control

func _build_audio() -> void:
	_ambience = AudioStreamPlayer.new()
	_ambience.stream = AMBIENCE
	_ambience.volume_db = -12.0
	_ambience.bus = &"Ambient_Layer"
	add_child(_ambience)
	_sound = AudioStreamPlayer3D.new()
	_sound.bus = &"Props_World"
	_sound.max_distance = 15.0
	add_child(_sound)

func activate(action: StringName) -> void:
	if not _active or _completing or not _controls.has(action) or not _controls[action].get_collision_layer_value(INTERACTION_LAYER):
		return
	match action:
		&"flashlight", &"diagnostics":
			equipment[str(action)] = true
			_foley(CLICK, _controls[action].global_position)
			_campaign().reach_checkpoint(self, "gear", true)
		&"exit": _leave_cabin()
		&"reader":
			access_granted = true
			_foley(DOOR_OPEN, _controls[action].global_position)
			_campaign().reach_checkpoint(self, "exterior", true)
		&"lift":
			var point := _player.global_position
			if absf(point.x) > 0.83 or point.z > -17.48 or point.z < -19.02:
				return
			_campaign().reach_checkpoint(self, "lift")
			_play_descent()
	_update_presentation()

func _leave_cabin() -> void:
	phase = Phase.EXTERIOR
	_player.reparent($Players, true)
	_player.position = Vector3(-1.9, 0.04, -2.5)
	_player.campaign_spawn = _player.position
	_player.rotation.y = 0.0
	_player.head.rotation.x = 0.0
	_player.locomotion_locked = false
	_foley(DOOR_CLOSE, _player.position)
	_campaign().reach_checkpoint(self, "exterior")

func _play_descent() -> void:
	phase = Phase.DESCENT
	_layout.get_node("ShaftMotion").position = Vector3.ZERO
	_foley(DOOR_CLOSE, Vector3(0, 1.1, -17.0))
	_timeline.play(&"descent")

func _animation_finished(animation: StringName) -> void:
	if not _active or _completing:
		return
	if animation == &"approach":
		phase = Phase.GEAR
		_campaign().reach_checkpoint(self, "gear")
	elif animation == &"descent":
		phase = Phase.LANDING
		_title.hide()
		_foley(DOOR_OPEN, Vector3(0, 1.1, -19.4))
		_say("bd051.landing_line", 5.0)
	_update_presentation()

func _update_presentation() -> void:
	var geared: bool = equipment.flashlight and equipment.diagnostics
	_enable(&"flashlight", phase == Phase.GEAR and not equipment.flashlight)
	_enable(&"diagnostics", phase == Phase.GEAR and not equipment.diagnostics)
	_enable(&"exit", phase == Phase.GEAR and geared)
	_enable(&"reader", phase == Phase.EXTERIOR and not access_granted)
	_enable(&"lift", phase == Phase.EXTERIOR and access_granted)
	for item in [&"flashlight", &"diagnostics"]:
		_controls[item].visible = not equipment[str(item)]
	_set_gate($Layout/Exterior/Gate, access_granted)
	_set_gate($Layout/Lift/RearGate, access_granted and phase == Phase.EXTERIOR)
	_set_gate($Layout/Lift/FrontGate, phase == Phase.LANDING)
	_update_instructions()

func _enable(action: StringName, available: bool) -> void:
	_controls[action].set_collision_layer_value(INTERACTION_LAYER, available)

func _set_gate(gate: StaticBody3D, open: bool) -> void:
	gate.get_node("Collision").set_deferred("disabled", open)
	gate.get_node("Visual").position.y = 2.85 if open else 0.0

func _update_instructions() -> void:
	var key: String = ["bd051.approach", "bd051.gear", "bd051.exterior", "bd051.descent", "bd051.landing"][phase]
	if phase == Phase.GEAR and equipment.flashlight and equipment.diagnostics:
		key = "bd051.ready_exit"
	elif phase == Phase.EXTERIOR and access_granted:
		key = "bd051.to_lift"
	_instructions.text = tr(key)

func _process(delta: float) -> void:
	if not _active or _completing:
		return
	var skipping := Input.is_action_pressed("intro_skip") or Input.is_physical_key_pressed(KEY_SPACE) or Input.is_key_pressed(KEY_ESCAPE)
	_skip_elapsed = _skip_elapsed + delta if skipping else 0.0
	_skip_label.text = tr("bd051.skip") if _skip_elapsed == 0.0 else "%s  %d%%" % [tr("bd051.skip"), mini(100, int(_skip_elapsed / SKIP_HOLD * 100))]
	if _skip_elapsed >= SKIP_HOLD:
		_complete()
	# The flashlight remains unavailable before its pickup, including after reload.
	if not equipment.flashlight:
		_player.flashlight.hide()

func _input(event: InputEvent) -> void:
	if not _active or _completing or not event is InputEventKey:
		return
	if event.pressed and not event.echo and event.keycode == KEY_F10:
		get_viewport().set_input_as_handled()
		_campaign().return_from_intro(self)
	elif event.is_action("intro_skip"):
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("toggle_flashlight") and not equipment.flashlight:
		get_viewport().set_input_as_handled()

func _on_handoff(body: Node3D) -> void:
	if body == _player and phase == Phase.LANDING:
		_complete.call_deferred()

func _complete() -> void:
	if _completing or not _active:
		return
	_completing = true
	if not _campaign().arrive_at_grid(self):
		_completing = false
		_skip_elapsed = 0.0
		_instructions.text = tr(_campaign().message_key)

func capture_checkpoint() -> Dictionary:
	return {"equipment": equipment.duplicate(), "access_granted": access_granted}

func prepare_campaign_unload() -> void:
	_active = false
	_timeline.stop()
	_ambience.stop()
	_sound.stop()
	_player.stop_round_audio()
	process_mode = Node.PROCESS_MODE_DISABLED

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and _active and not _completing:
		_close_window.call_deferred()

func _close_window() -> void:
	prepare_campaign_unload()
	await AudioDirector.wait_for_playback_release(get_tree())
	get_tree().quit()

func _campaign() -> Node:
	return get_node("/root/PrologueCampaign")

func _foley(stream: AudioStream, at: Vector3) -> void:
	_sound.stop()
	_sound.stream = stream
	_sound.global_position = at
	_sound.play()

func _say(key: String, seconds: float) -> void:
	if _active and not _completing:
		_player._show_transmission(key, seconds, false)

func _show_title() -> void:
	_title.show()

func _hide_title() -> void:
	_title.hide()
