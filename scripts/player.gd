extends CharacterBody3D

const WALK_SPEED := 5.0
const SPRINT_SPEED := 8.0
const CROUCH_SPEED := 2.35
const CROUCH_HEIGHT := 1.12
const STANDING_HEIGHT := 1.90
const STANDING_EYE := 1.62
const CROUCH_EYE := 0.91
const DEFAULT_MOUSE_SENSITIVITY := 0.002
const MOUSE_SENSITIVITY_SLIDER_DEFAULT := 0.25
const MOUSE_SENSITIVITY_SCALE := DEFAULT_MOUSE_SENSITIVITY / MOUSE_SENSITIVITY_SLIDER_DEFAULT
const FALL_RESPAWN_Y := -5.0

const SPAWN_PEER_1 := Vector3(-2.0, 0.2, 9.0)
const SPAWN_PEER_2 := Vector3(2.0, 0.2, 9.0)

## Stamina
const MAX_STAMINA := 100.0
const STAMINA_DRAIN := 20.0
const STAMINA_REGEN := 15.0
const STAMINA_REGEN_DELAY := 0.8
const STAMINA_MIN_TO_RECOVER := 20.0

## Head-bob
const BOB_FREQUENCY := 9.0
const BOB_AMPLITUDE_WALK := 0.022
const BOB_AMPLITUDE_RUN := 0.045
const BOB_SMOOTH := 12.0

## Dispatch transmissions
const DISPATCH_INTRO := "CENTRAL: Se reportó un apagón total en el Sector B. Entren a la instalación y restauren el interruptor del generador."
const DISPATCH_COMPLETE := "CENTRAL: Bien hecho. Energía restaurada en el Sector B."
const OBJECTIVE_PENDING := "Objetivo: Restaurar el generador"
const OBJECTIVE_DONE := "Objetivo completado: Energía restaurada"
const DEATH_TEXT := "ABATIDO - Esperando al equipo..."

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D
@onready var flashlight: SpotLight3D = $Head/Flashlight
@onready var interact_ray: RayCast3D = $Head/Camera3D/InteractRay
@onready var hud: CanvasLayer = $HUD
@onready var crosshair: ColorRect = $HUD/Root/Crosshair
@onready var prompt_label: Label = $HUD/Root/Prompt
@onready var stamina_bar: Control = $HUD/Root/StaminaBar
@onready var stamina_fill: ColorRect = $HUD/Root/StaminaBar/Fill
@onready var objective_label: Label = $HUD/Root/ObjectivePanel/Objective
@onready var extraction_status_label: Label = $HUD/Root/ObjectivePanel/ExtractionStatus
@onready var extraction_signal: AudioStreamPlayer = $HUD/Root/ExtractionSignal
@onready var transmission_label: Label = $HUD/Root/ObjectivePanel/Transmission
@onready var transmission_timer: Timer = $HUD/Root/ObjectivePanel/TransmissionTimer
@onready var death_label: Label = $HUD/Root/DeathLabel
@onready var mesh_instance: MeshInstance3D = $MeshInstance3D

var crouch_enabled := false
var crouched := false
var _stance_capsule: CapsuleShape3D
var _ceiling_probe: SphereShape3D
@onready var _body_collision: CollisionShape3D = $CollisionShape3D

var campaign_spawn := Vector3.INF
var locomotion_locked := false
var show_intro := true
var stamina := MAX_STAMINA
var _regeneration_delay := 0.0
var _exhausted := false
var _is_sprinting := false
var _footstep_elapsed := 0.0
var _bob_time := 0.0
var _bob_weight := 0.0
var _current_interactable: Interactable = null
var is_alive := true
var _objective_breakers := 0
var objective_total := 3
var interaction_plate: Control
var subtitle_plate: Control
var slice_objectives := false
var slice_extraction_key := "slice.extract"
var _power_restored := false
var _transmission_key := ""
var sound_caption: Label
var sound_caption_plate: PanelContainer
var sound_caption_timer: Timer
var _subtitle_enabled := true
var _captions_enabled := false
var _prompt_contrast := false
var _interact_key := "E"

var _extraction_active := false

var _mouse_sensitivity := DEFAULT_MOUSE_SENSITIVITY
var _invert_y := false
var _head_bob_enabled := true
var _fov := 75.0

func _enter_tree() -> void:
	var peer_id := name.to_int()
	set_multiplayer_authority(peer_id)
	var sync := get_node_or_null("MultiplayerSynchronizer") as MultiplayerSynchronizer
	if sync:
		sync.set_multiplayer_authority(peer_id)

func _spawn_position() -> Vector3:
	if campaign_spawn != Vector3.INF:
		return campaign_spawn
	return SPAWN_PEER_1 if name.to_int() == 1 else SPAWN_PEER_2

func _ready() -> void:
	velocity = Vector3.ZERO
	add_to_group("players")
	_apply_settings()
	if is_multiplayer_authority():
		mesh_instance.visible = false
		position = _spawn_position()
		camera.current = true
		camera.make_current()
		camera.fov = _fov
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		camera.current = false
	hud.visible = is_multiplayer_authority()
	if is_multiplayer_authority():
		transmission_timer.timeout.connect(_hide_transmission)
		if death_label:
			death_label.visible = false
		_refresh_localized_hud()
		if show_intro:
			_show_transmission("dispatch.intro")
	_update_hud()

	# Connect to settings changes
	var sm_node = get_node_or_null("/root/SettingsManager")
	if sm_node:
		sm_node.settings_changed.connect(_apply_settings)
	var translations = get_node_or_null("/root/Translations")
	if translations and not translations.language_changed.is_connected(_on_language_changed):
		translations.language_changed.connect(_on_language_changed)

func _apply_settings() -> void:
	var sm_node = get_node_or_null("/root/SettingsManager")
	if not sm_node:
		return
	var raw_sens := float(sm_node.get_controls_setting("mouse_sensitivity"))
	_mouse_sensitivity = clampf(raw_sens, 0.05, 1.0) * MOUSE_SENSITIVITY_SCALE
	_invert_y = sm_node.get_controls_setting("invert_y")
	_head_bob_enabled = sm_node.get_controls_setting("head_bob_enabled") and not sm_node.get_accessibility_setting("reduced_motion")
	_subtitle_enabled = sm_node.get_accessibility_setting("subtitles")
	_captions_enabled = sm_node.get_accessibility_setting("captions")
	_prompt_contrast = sm_node.get_accessibility_setting("interaction_contrast")
	_interact_key = sm_node.action_name("interact")
	refresh_hud_accessibility()
	_fov = sm_node.get_graphics_setting("fov")
	if camera:
		camera.fov = _fov

## Synced by the server: reachable on every peer copy of this player.
@rpc("any_peer", "call_local", "reliable")
func set_alive(alive: bool) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if sender > 1:
		return
	is_alive = alive
	_apply_alive_state(alive)

func _apply_alive_state(alive: bool) -> void:
	death_label.text = TranslationServer.translate("hud.death")
	death_label.visible = not alive
	if not alive:
		_current_interactable = null
		if crosshair:
			crosshair.visible = false
		if prompt_label:
			prompt_label.text = ""
		if stamina_bar:
			stamina_bar.visible = false
		if flashlight:
			flashlight.visible = false
		velocity = Vector3.ZERO
		_is_sprinting = false
		_exhausted = false
		stamina = MAX_STAMINA
		_regeneration_delay = 0.0
	else:
		if crosshair:
			crosshair.visible = true
		if flashlight:
			flashlight.visible = true
		if head:
			head.rotation.x = 0.0
		position = _spawn_position()
		velocity = Vector3.ZERO
		_is_sprinting = false
		_exhausted = false
		stamina = MAX_STAMINA
		_regeneration_delay = 0.0
		if is_multiplayer_authority():
			_refresh_localized_hud()

func set_game_over_ui(active: bool) -> void:
	if not is_multiplayer_authority():
		return
	if active:
		if death_label:
			death_label.visible = false
		if crosshair:
			crosshair.visible = false
		if prompt_label:
			prompt_label.text = ""
		if stamina_bar:
			stamina_bar.visible = false
	else:
		if crosshair:
			crosshair.visible = is_alive
		if death_label:
			death_label.visible = not is_alive

func _is_ui_blocking_gameplay() -> bool:
	if get_tree().paused:
		return true
	var ui := get_node_or_null("/root/Main/UI")
	if ui:
		for child_name in ["MainMenu", "PauseMenu", "SettingsMenu", "GameOverOverlay", "DocumentViewer"]:
			var ctrl := ui.get_node_or_null(child_name) as Control
			if ctrl and ctrl.visible:
				return true
	return false

func _input(event: InputEvent) -> void:
	if not is_multiplayer_authority() or not is_alive or _is_ui_blocking_gameplay():
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		apply_mouse_look(event.relative)

func apply_mouse_look(relative: Vector2) -> void:
	var invert := -1.0 if _invert_y else 1.0
	rotate_y(-relative.x * _mouse_sensitivity)
	head.rotate_x(-relative.y * _mouse_sensitivity * invert)
	head.rotation.x = clamp(head.rotation.x, deg_to_rad(-85.0), deg_to_rad(85.0))

func _unhandled_input(event: InputEvent) -> void:
	if not is_multiplayer_authority() or not is_alive or _is_ui_blocking_gameplay():
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("toggle_flashlight"):
		flashlight.visible = not flashlight.visible
	if event.is_action_pressed("interact"):
		_try_interact()

func enable_crouch() -> void:
	crouch_enabled = true
	_stance_capsule = _body_collision.shape.duplicate() as CapsuleShape3D
	_body_collision.shape = _stance_capsule
	_ceiling_probe = SphereShape3D.new()
	_ceiling_probe.radius = _stance_capsule.radius - 0.015

func concealment_factor() -> float:
	return 0.72 if crouched and not flashlight.visible else 1.0

func sight_target() -> Vector3:
	return global_position + Vector3.UP * (0.77 if crouched else 1.10)

func _update_stance(delta: float) -> void:
	var requested := Input.is_action_pressed("crouch")
	if requested != crouched and (requested or _can_stand()):
		crouched = requested
		_stance_capsule.height = CROUCH_HEIGHT if crouched else STANDING_HEIGHT
		_body_collision.position.y = _stance_capsule.height * 0.5
	head.position.y = move_toward(head.position.y, CROUCH_EYE if crouched else STANDING_EYE, delta * 4.5)

func _can_stand() -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _ceiling_probe
	query.collision_mask = collision_mask
	query.exclude = [get_rid()]
	var radius := _stance_capsule.radius
	query.transform.origin = global_position + Vector3.UP * (CROUCH_HEIGHT - radius)
	query.motion = Vector3.UP * (STANDING_HEIGHT - CROUCH_HEIGHT)
	var space := get_world_3d().direct_space_state
	if not space.intersect_shape(query, 1).is_empty():
		return false
	return space.cast_motion(query)[0] >= 0.999

func _physics_process(delta: float) -> void:
	if not is_multiplayer_authority():
		return
	if not is_alive:
		_update_hud()
		return
	if _is_ui_blocking_gameplay():
		if not is_on_floor():
			velocity += get_gravity() * delta
		velocity.x = 0.0
		velocity.z = 0.0
		_is_sprinting = false
		move_and_slide()
		_update_head_bob(delta, false)
		_update_hud()
		return

	if locomotion_locked:
		velocity = Vector3.ZERO
		_update_interaction()
		_update_hud()
		return

	if not is_on_floor():
		velocity += get_gravity() * delta

	if crouch_enabled:
		_update_stance(delta)

	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
	var has_input := direction.length_squared() > 0.001

	if _exhausted and stamina >= STAMINA_MIN_TO_RECOVER:
		_exhausted = false
	var wants_sprint := Input.is_action_pressed("sprint")
	_is_sprinting = wants_sprint and has_input and not crouched and not _exhausted and stamina > 0.0
	if _is_sprinting:
		stamina = maxf(0.0, stamina - STAMINA_DRAIN * delta)
		_regeneration_delay = STAMINA_REGEN_DELAY
		if stamina <= 0.0:
			_exhausted = true
			_is_sprinting = false
	else:
		if _regeneration_delay > 0.0:
			_regeneration_delay -= delta
		else:
			stamina = minf(MAX_STAMINA, stamina + STAMINA_REGEN * delta)

	var current_speed := CROUCH_SPEED if crouched else (SPRINT_SPEED if _is_sprinting else WALK_SPEED)

	if has_input:
		velocity.x = direction.x * current_speed
		velocity.z = direction.z * current_speed
	else:
		velocity.x = move_toward(velocity.x, 0, current_speed)
		velocity.z = move_toward(velocity.z, 0, current_speed)

	move_and_slide()
	_emit_movement_noise(delta, has_input)

	_update_head_bob(delta, has_input)
	_update_interaction()
	_update_hud()

	if position.y < FALL_RESPAWN_Y:
		velocity = Vector3.ZERO
		position = _spawn_position()

func _emit_movement_noise(delta: float, has_input: bool) -> void:
	if not has_input or not is_on_floor():
		_footstep_elapsed = 0.0
		return
	_footstep_elapsed += delta
	var interval := 0.78 if crouched else (0.34 if _is_sprinting else 0.58)
	if _footstep_elapsed < interval:
		return
	_footstep_elapsed = 0.0
	var noise_system := get_node_or_null("/root/NoiseSystem")
	if noise_system and noise_system.has_method("emit_noise"):
		var radius := 2.0 if crouched else (10.0 if _is_sprinting else 4.4)
		var loudness := 0.16 if crouched else (1.0 if _is_sprinting else 0.42)
		noise_system.emit_noise(name.to_int(), global_position, radius, loudness)

func _update_head_bob(delta: float, has_input: bool) -> void:
	if not _head_bob_enabled:
		camera.position.y = lerpf(camera.position.y, 0.0, delta * BOB_SMOOTH)
		camera.position.x = lerpf(camera.position.x, 0.0, delta * BOB_SMOOTH)
		return
	var horizontal_speed := Vector2(velocity.x, velocity.z).length()
	var moving := has_input and horizontal_speed > 0.5 and is_on_floor()
	_bob_weight = move_toward(_bob_weight, 1.0 if moving else 0.0, delta * 6.0)
	if moving:
		var frequency := BOB_FREQUENCY * (1.35 if _is_sprinting else 1.0)
		_bob_time += delta * frequency
	var amplitude := 0.010 if crouched else (BOB_AMPLITUDE_RUN if _is_sprinting else BOB_AMPLITUDE_WALK)
	var target_y := sin(_bob_time) * amplitude * _bob_weight
	var target_x := cos(_bob_time * 0.5) * amplitude * 0.6 * _bob_weight
	camera.position.y = lerpf(camera.position.y, target_y, delta * BOB_SMOOTH)
	camera.position.x = lerpf(camera.position.x, target_x, delta * BOB_SMOOTH)

func _update_interaction() -> void:
	_current_interactable = null
	if interact_ray.is_colliding():
		var collider = interact_ray.get_collider()
		if collider is Interactable:
			_current_interactable = collider

func _try_interact() -> void:
	if _current_interactable == null:
		return
	var peer := multiplayer.multiplayer_peer
	if peer != null and not (peer is OfflineMultiplayerPeer) and peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return
	var peer_id := name.to_int()
	if peer == null or peer is OfflineMultiplayerPeer or multiplayer.is_server():
		_current_interactable.request_interact(peer_id)
	else:
		_current_interactable.request_interact.rpc_id(1, peer_id)

func _update_hud() -> void:
	if not hud.visible:
		return
	var hovering := _current_interactable != null
	crosshair.modulate.a = 1.0 if _prompt_contrast else (0.70 if hovering else 0.55)
	crosshair.scale = Vector2(1.6, 1.6) if hovering else Vector2.ONE
	prompt_label.text = _current_interactable.get_interaction_text().replace("[E]", "[%s]" % _interact_key) if hovering else ""
	if is_instance_valid(interaction_plate):
		interaction_plate.visible = hovering and is_alive and not _is_ui_blocking_gameplay()
		crosshair.visible = interaction_plate.visible
	var stamina_ratio := stamina / MAX_STAMINA
	stamina_bar.visible = stamina_ratio < 0.999
	stamina_fill.offset_right = 120.0 * stamina_ratio

func set_objective_state(breakers_on: int, power_restored: bool) -> void:
	_objective_breakers = breakers_on
	_power_restored = power_restored
	_refresh_localized_hud()

func set_extraction_countdown(seconds_remaining: int, active: bool) -> void:
	if not is_multiplayer_authority() or extraction_status_label == null:
		return
	if active and not _extraction_active and extraction_signal:
		extraction_signal.pitch_scale = 1.0
		extraction_signal.play()
	_extraction_active = active
	extraction_status_label.visible = active
	if active:
		extraction_status_label.text = TranslationServer.translate("hud.extraction_hold") % [seconds_remaining]

func play_extraction_success() -> void:
	if not is_multiplayer_authority() or extraction_signal == null:
		return
	_extraction_active = false
	extraction_signal.pitch_scale = 1.22
	extraction_signal.play()

func stop_round_audio() -> void:
	extraction_signal.stop()
	_extraction_active = false
	transmission_timer.stop()
	_hide_transmission()
	if is_instance_valid(sound_caption_timer):
		sound_caption_timer.stop()
		sound_caption_plate.hide()

func refresh_hud_accessibility() -> void:
	if not is_instance_valid(subtitle_plate):
		return
	var size: int = get_node("/root/SettingsManager").get_accessibility_setting("subtitle_size")
	var opacity: float = get_node("/root/SettingsManager").get_accessibility_setting("subtitle_opacity")
	transmission_label.add_theme_font_size_override("font_size", size)
	_style_caption_plate(subtitle_plate, opacity)
	var visible_line := _subtitle_enabled and not transmission_timer.is_stopped() and not _transmission_key.is_empty()
	transmission_label.visible = visible_line
	subtitle_plate.visible = visible_line
	prompt_label.add_theme_font_size_override("font_size", 22 if _prompt_contrast else 17)
	_style_caption_plate(interaction_plate, 1.0 if _prompt_contrast else 0.88)
	if is_instance_valid(sound_caption_plate):
		_style_caption_plate(sound_caption_plate, opacity)
		if not _captions_enabled:
			sound_caption_plate.hide()

func _style_caption_plate(panel: PanelContainer, opacity: float) -> void:
	var style := panel.theme.get_stylebox("panel", "PanelContainer") as StyleBoxFlat
	var local := style.duplicate() as StyleBoxFlat
	local.bg_color.a = opacity
	panel.add_theme_stylebox_override("panel", local)

func caption_sound(key: String, source: Vector3) -> void:
	if not _captions_enabled or not is_instance_valid(sound_caption_plate) or not is_alive:
		return
	var local := camera.to_local(source)
	var direction := "front"
	if absf(local.x) > absf(local.z):
		direction = "left" if local.x < 0.0 else "right"
	elif local.z > 0.0:
		direction = "behind"
	sound_caption.text = "%s  ·  %s" % [tr(key), tr("bd055.direction." + direction)]
	sound_caption_plate.show()
	sound_caption_timer.start(2.8)

func _show_transmission(message_key: String, seconds := 0.0, duck := true) -> void:
	_transmission_key = message_key
	transmission_label.text = TranslationServer.translate(message_key)
	transmission_label.visible = _subtitle_enabled
	if is_instance_valid(subtitle_plate):
		subtitle_plate.visible = _subtitle_enabled
	transmission_timer.start(seconds if seconds > 0.0 else 8.0)
	if duck and is_multiplayer_authority():
		var ad := get_node_or_null("/root/Main/AudioDirector") as AudioDirector
		if ad:
			ad.trigger_dispatch_duck(3.2)

func _on_language_changed(_lang_code: String) -> void:
	_refresh_localized_hud()
	_update_hud()

func _refresh_localized_hud() -> void:
	if objective_label:
		if _power_restored:
			objective_label.text = TranslationServer.translate(slice_extraction_key if slice_objectives else "hud.objective_done")
		else:
			objective_label.text = TranslationServer.translate("slice.progress") % [_objective_breakers, objective_total] if slice_objectives else TranslationServer.translate("hud.objective_pending") % _objective_breakers
	if death_label:
		death_label.text = TranslationServer.translate("hud.death")
	if transmission_label and not _transmission_key.is_empty() and not transmission_timer.is_stopped():
		transmission_label.text = TranslationServer.translate(_transmission_key)

func _hide_transmission() -> void:
	transmission_label.visible = false
	if is_instance_valid(subtitle_plate):
		subtitle_plate.hide()
