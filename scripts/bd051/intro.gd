extends Node3D
## Owns progression and checkpoints. Scene resources own physical and visual presentation.

enum Phase { APPROACH, GEAR, EXTERIOR, DESCENT, LANDING }
const AVATAR := preload("res://scenes/player.tscn")
const UI_STYLE := preload("res://scripts/bd048/erebus_ui.gd")
const THEME := preload("res://ui/erebus_theme.tres")
const INTERACTION_LAYER := 16
const SKIP_HOLD := 1.15
var phase := Phase.APPROACH
var equipment := {"flashlight": false, "diagnostics": false}
var access_granted := false
var _skip_elapsed := 0.0
var _skip_until_released := false
var _completing := false
var _active := false
var _player: CharacterBody3D
var _controls: Dictionary[StringName, Interactable] = {}
var _instructions: Label
var _skip_label: Label
var _title: Label
var _under_cover := false

@onready var _timeline: AnimationPlayer = $Timeline
@onready var _follow: PathFollow3D = $Layout/Approach/Follow
@onready var _cabin: Node3D = $Layout/Approach/Follow/Cabin
@onready var _layout: Node3D = $Layout

@onready var _audio = $Sound
@onready var _narrative = $Narrative
@onready var _motor: Marker3D = $Layout/Lift/Motor

func _ready() -> void:
	get_tree().auto_accept_quit = false
	get_node("/root/SettingsManager").apply_world_brightness(self)
	_build_interface()
	_bind_controls()
	_narrative.audio = _audio
	_narrative.title = _title
	_timeline.animation_finished.connect(_animation_finished)
	$Layout/Landing/GridHandoff/Trigger.body_entered.connect(_on_handoff)
	var reception: Area3D = $Layout/Exterior/Reception/Threshold
	reception.body_entered.connect(_on_reception_changed.bind(true))
	reception.body_exited.connect(_on_reception_changed.bind(false))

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
	_narrative.avatar = _player
	match checkpoint:
		"entry":
			phase = Phase.APPROACH
			_timeline.play(&"approach")
		"gear": phase = Phase.GEAR
		"exterior": phase = Phase.EXTERIOR
		"lift": _play_descent(false)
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

func _bind_controls() -> void:
	_bind_control($Layout/Approach/Follow/Cabin/Flashlight/HitTarget, &"flashlight", "bd051.take_light")
	_bind_control($Layout/Approach/Follow/Cabin/Diagnostics/HitTarget, &"diagnostics", "bd051.take_module")
	_bind_control($Layout/Approach/Follow/Cabin/ExitHandle/HitTarget, &"exit", "bd051.exit_vehicle")
	_bind_control($Layout/Exterior/Reader/HitTarget, &"reader", "bd051.reader")
	_bind_control($Layout/Lift/Panel/HitTarget, &"lift", "bd051.lift")

func _bind_control(control: Interactable, action: StringName, title_key: String) -> void:
	control.controller = self
	control.action = action
	control.title_key = title_key
	_controls[action] = control

func activate(action: StringName) -> void:
	if not _active or _completing or not _controls.has(action) or not _controls[action].get_collision_layer_value(INTERACTION_LAYER):
		return
	match action:
		&"flashlight", &"diagnostics":
			equipment[str(action)] = true
			_audio.effect(StringName("gear." + str(action)), _controls[action].global_position)
			campaign_service().reach_checkpoint(self, "gear", true)
		&"exit": _leave_cabin()
		&"reader":
			access_granted = true
			_door_cue(&"reception.gate", $Layout/Exterior/Gate.global_position)
			campaign_service().reach_checkpoint(self, "exterior", true)
		&"lift":
			var point := _player.global_position
			if absf(point.x) > 0.83 or point.z > -17.48 or point.z < -19.02:
				return
			campaign_service().reach_checkpoint(self, "lift")
			_play_descent(true)
	_update_presentation(true)

func _leave_cabin() -> void:
	phase = Phase.EXTERIOR
	_player.reparent($Players, true)
	_player.global_position = $Layout/Exterior/Disembark.global_position
	_player.campaign_spawn = _player.position
	_player.rotation.y = 0.0
	_player.head.rotation.x = 0.0
	_player.locomotion_locked = false
	_door_cue(&"truck.door", $Layout/Exterior/Disembark.global_position + Vector3.RIGHT)
	campaign_service().reach_checkpoint(self, "exterior")

func _play_descent(emit_foley: bool) -> void:
	phase = Phase.DESCENT
	_layout.get_node("ShaftMotion").position = Vector3.ZERO
	if emit_foley:
		_door_cue(&"lift.depart", $Layout/Lift/RearGate.global_position)
	_timeline.play(&"descent")

func _door_cue(cue: StringName, position: Vector3) -> void:
	_audio.effect(cue, position, true)
	_player.caption_sound("bd055.caption." + str(cue), position)

func _animation_finished(animation: StringName) -> void:
	if not _active or _completing:
		return
	if animation == &"approach":
		phase = Phase.GEAR
		campaign_service().reach_checkpoint(self, "gear")
	elif animation == &"descent":
		phase = Phase.LANDING
		_title.hide()
		_door_cue(&"lift.arrive", $Layout/Lift/FrontGate.global_position)
	_update_presentation(true)

func _update_presentation(animate := false) -> void:
	var geared: bool = equipment.flashlight and equipment.diagnostics
	_enable(&"flashlight", phase == Phase.GEAR and not equipment.flashlight)
	_enable(&"diagnostics", phase == Phase.GEAR and not equipment.diagnostics)
	_enable(&"exit", phase == Phase.GEAR and geared)
	_enable(&"reader", phase == Phase.EXTERIOR and not access_granted)
	_enable(&"lift", phase == Phase.EXTERIOR and access_granted)
	for item in [&"flashlight", &"diagnostics"]:
		_controls[item].get_parent().get_node("Visuals").visible = not equipment[str(item)]
	$Layout/Exterior/Gate.present(access_granted, animate)
	$Layout/Lift/RearGate.present(access_granted and phase == Phase.EXTERIOR, animate)
	$Layout/Lift/FrontGate.present(phase == Phase.LANDING, animate)
	_update_environment()
	_update_instructions()

func _enable(action: StringName, available: bool) -> void:
	_controls[action].set_collision_layer_value(INTERACTION_LAYER, available)

func _on_reception_changed(body: Node3D, inside: bool) -> void:
	if body == _player and phase == Phase.EXTERIOR:
		_under_cover = inside
		_update_environment()

func _update_environment() -> void:
	var location: StringName
	var motion: StringName
	match phase:
		Phase.APPROACH, Phase.GEAR:
			location = &"cabin"
			motion = &"truck.engine" if phase == Phase.APPROACH else &""
		Phase.EXTERIOR:
			location = &"reception" if _under_cover else &"exterior"
		Phase.DESCENT:
			location = &"lift"
			motion = &"lift.motor"
		Phase.LANDING:
			location = &"landing"
	_cabin.get_node("Weather").visible = location == &"cabin"
	var rain_visible := location in [&"cabin", &"exterior"]
	$Layout/Atmosphere/ExteriorFX.visible = rain_visible
	$Layout/Atmosphere/ExteriorFX/RainParticles.emitting = rain_visible
	_audio.set_context(location, motion, _motor.global_position)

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
	var skip_key_held := Input.is_physical_key_pressed(KEY_SPACE) or Input.is_key_pressed(KEY_ESCAPE)
	var skipping := Input.is_action_pressed("intro_skip") or skip_key_held
	if not skip_key_held:
		_skip_until_released = false
	_skip_elapsed = _skip_elapsed + delta if skipping and not _skip_until_released else 0.0
	_skip_label.text = tr("bd055.skip") if _skip_elapsed == 0.0 else "%s  %d%%" % [tr("bd055.skip"), mini(100, int(_skip_elapsed / SKIP_HOLD * 100))]
	if _skip_elapsed >= SKIP_HOLD:
		_complete(true)
	# The flashlight remains unavailable before its pickup, including after reload.
	if not equipment.flashlight:
		_player.flashlight.hide()

func _input(event: InputEvent) -> void:
	if not _active or _completing or not event is InputEventKey:
		return
	if event.pressed and not event.echo and (event.physical_keycode == KEY_P or event.keycode == KEY_P):
		get_viewport().set_input_as_handled()
		_skip_until_released = true
		_skip_elapsed = 0.0
		$UI/PauseMenu.show_pause()
	elif event.pressed and not event.echo and event.keycode == KEY_F10:
		get_viewport().set_input_as_handled()
		return_from_intro_menu()
	elif event.is_action("intro_skip"):
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("toggle_flashlight") and not equipment.flashlight:
		get_viewport().set_input_as_handled()

func _on_handoff(body: Node3D) -> void:
	if body == _player and phase == Phase.LANDING:
		_complete.call_deferred(false)

func _complete(skipped: bool) -> void:
	if _completing or not _active:
		return
	_completing = true
	if not campaign_service().finish_prologue(self, skipped):
		_completing = false
		_skip_elapsed = 0.0
		_instructions.text = tr(campaign_service().message_key)

func capture_checkpoint() -> Dictionary:
	return {"equipment": equipment.duplicate(), "access_granted": access_granted}

func prepare_campaign_unload() -> void:
	_active = false
	_timeline.stop()
	_audio.stop_all()
	_narrative.stop()
	process_mode = Node.PROCESS_MODE_DISABLED

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and _active and not _completing:
		_close_window.call_deferred()

func _close_window() -> void:
	prepare_campaign_unload()
	await AudioDirector.wait_for_playback_release(get_tree())
	get_tree().quit()

func return_from_intro_menu() -> void:
	campaign_service().return_from_intro(self)

func campaign_service() -> Node:
	return get_node("/root/PrologueCampaign")
