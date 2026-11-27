extends CharacterBody3D

const WALK_SPEED := 5.0
const SPRINT_SPEED := 8.0
const DEFAULT_MOUSE_SENSITIVITY := 0.002
const FALL_RESPAWN_Y := -5.0

const SPAWN_PEER_1 := Vector3(-2.0, 1.5, 9.0)
const SPAWN_PEER_2 := Vector3(2.0, 1.5, 9.0)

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
@onready var synchronizer: MultiplayerSynchronizer = $MultiplayerSynchronizer
@onready var interact_ray: RayCast3D = $Head/Camera3D/InteractRay
@onready var hud: CanvasLayer = $HUD
@onready var crosshair: ColorRect = $HUD/Root/Crosshair
@onready var prompt_label: Label = $HUD/Root/Prompt
@onready var stamina_bar: Control = $HUD/Root/StaminaBar
@onready var stamina_fill: ColorRect = $HUD/Root/StaminaBar/Fill
@onready var objective_label: Label = $HUD/Root/ObjectivePanel/Objective
@onready var transmission_label: Label = $HUD/Root/ObjectivePanel/Transmission
@onready var transmission_timer: Timer = $HUD/Root/ObjectivePanel/TransmissionTimer
@onready var death_label: Label = $HUD/Root/DeathLabel
@onready var mesh_instance: MeshInstance3D = $MeshInstance3D

var stamina := MAX_STAMINA
var _regeneration_delay := 0.0
var _exhausted := false
var _is_sprinting := false
var _bob_time := 0.0
var _bob_weight := 0.0
var _current_interactable: Interactable = null
var is_alive := true

var _mouse_sensitivity := DEFAULT_MOUSE_SENSITIVITY
var _invert_y := false
var _head_bob_enabled := true
var _fov := 75.0

func _enter_tree() -> void:
	var peer_id := name.to_int()
	set_multiplayer_authority(peer_id)
	if synchronizer:
		synchronizer.set_multiplayer_authority(peer_id)

func _ready() -> void:
	velocity = Vector3.ZERO
	add_to_group("players")
	_apply_settings()
	if is_multiplayer_authority():
		mesh_instance.visible = false
		position = SPAWN_PEER_1 if name.to_int() == 1 else SPAWN_PEER_2
		camera.current = true
		camera.fov = _fov
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		camera.current = false
	hud.visible = is_multiplayer_authority()
	if is_multiplayer_authority():
		transmission_timer.timeout.connect(_hide_transmission)
		if death_label:
			death_label.visible = false
		objective_label.text = OBJECTIVE_PENDING
		_show_transmission(DISPATCH_INTRO)
	_update_hud()

	# Connect to settings changes
	var sm_node = get_node_or_null("/root/SettingsManager")
	if sm_node:
		sm_node.settings_changed.connect(_apply_settings)

func _apply_settings() -> void:
	var sm_node = get_node_or_null("/root/SettingsManager")
	if not sm_node:
		return
	_mouse_sensitivity = sm_node.get_controls_setting("mouse_sensitivity")
	_invert_y = sm_node.get_controls_setting("invert_y")
	_head_bob_enabled = sm_node.get_controls_setting("head_bob_enabled")
	_fov = sm_node.get_graphics_setting("fov")
	if camera:
		camera.fov = deg_to_rad(_fov)

## Synced by the server: reachable on every peer copy of this player.
@rpc("any_peer", "call_local", "reliable")
func set_alive(alive: bool) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if sender > 1:
		return
	is_alive = alive
	_apply_alive_state(alive)

func _apply_alive_state(alive: bool) -> void:
	death_label.text = DEATH_TEXT
	death_label.visible = not alive
	if not alive:
		_current_interactable = null
		if flashlight:
			flashlight.visible = false
		velocity = Vector3.ZERO
		_is_sprinting = false
		_exhausted = false
		stamina = MAX_STAMINA
		_regeneration_delay = 0.0
	else:
		position = SPAWN_PEER_1 if name.to_int() == 1 else SPAWN_PEER_2
		velocity = Vector3.ZERO

func _input(event: InputEvent) -> void:
	if not is_multiplayer_authority() or not is_alive:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var sens := _mouse_sensitivity
		var invert := -1.0 if _invert_y else 1.0
		rotate_y(-event.relative.x * sens)
		head.rotate_x(-event.relative.y * sens * invert)
		head.rotation.x = clamp(head.rotation.x, deg_to_rad(-85.0), deg_to_rad(85.0))
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _unhandled_input(event: InputEvent) -> void:
	if not is_multiplayer_authority() or not is_alive:
		return
	if event.is_action_pressed("toggle_flashlight"):
		flashlight.visible = not flashlight.visible
	if event.is_action_pressed("interact"):
		_try_interact()
	if event.is_action_pressed("ui_cancel"):
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _physics_process(delta: float) -> void:
	if not is_multiplayer_authority():
		return
	if not is_alive:
		_update_hud()
		return

	if not is_on_floor():
		velocity += get_gravity() * delta

	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
	var has_input := direction.length_squared() > 0.001

	if _exhausted and stamina >= STAMINA_MIN_TO_RECOVER:
		_exhausted = false
	var wants_sprint := Input.is_key_pressed(KEY_SHIFT)
	_is_sprinting = wants_sprint and has_input and not _exhausted and stamina > 0.0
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

	var current_speed := SPRINT_SPEED if _is_sprinting else WALK_SPEED

	if has_input:
		velocity.x = direction.x * current_speed
		velocity.z = direction.z * current_speed
	else:
		velocity.x = move_toward(velocity.x, 0, current_speed)
		velocity.z = move_toward(velocity.z, 0, current_speed)

	move_and_slide()

	_update_head_bob(delta, has_input)
	_update_interaction()
	_update_hud()

	if position.y < FALL_RESPAWN_Y:
		velocity = Vector3.ZERO
		position = SPAWN_PEER_1 if name.to_int() == 1 else SPAWN_PEER_2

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
	var amplitude := BOB_AMPLITUDE_RUN if _is_sprinting else BOB_AMPLITUDE_WALK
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
	var peer_id := name.to_int()
	if multiplayer.is_server():
		_current_interactable.request_interact(peer_id)
	else:
		_current_interactable.request_interact.rpc_id(1, peer_id)

func _update_hud() -> void:
	if not hud.visible:
		return
	var hovering := _current_interactable != null
	crosshair.modulate.a = 1.0 if hovering else 0.55
	crosshair.scale = Vector2(1.6, 1.6) if hovering else Vector2.ONE
	prompt_label.text = _current_interactable.get_interaction_text() if hovering else ""
	var stamina_ratio := stamina / MAX_STAMINA
	stamina_bar.visible = stamina_ratio < 0.999
	stamina_fill.offset_right = 120.0 * stamina_ratio

func set_objective_text(text: String) -> void:
	objective_label.text = text

func _show_transmission(text: String) -> void:
	transmission_label.text = text
	transmission_label.visible = true
	transmission_timer.start()

func _hide_transmission() -> void:
	transmission_label.visible = false
