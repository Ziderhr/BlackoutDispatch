extends "res://scripts/bd046/grid_world.gd"

const Z3 := preload("res://scripts/bd048/z3_presentation.gd")
const EVENTS := preload("res://scripts/bd048/cinematic_events.gd")
const RECORD := preload("res://scripts/bd048/document_record.gd")
const VIEWER := preload("res://scripts/bd048/document_viewer.gd")
const UI_STYLE := preload("res://scripts/bd048/erebus_ui.gd")

var _z3: Node3D
var _document: Control
var _cinematics: Node
var _last_tape_locale := ""

func _prepare_geometry(level: Node3D, geometry: Node3D) -> void:
	super._prepare_geometry(level, geometry)
	geometry.get_node("RelayExitEast").position = _world(58, 32.15)

func _make_z3() -> Node3D:
	return Z3.new()

func _build_objectives(level: Node3D) -> void:
	super._build_objectives(level)
	_z3 = _make_z3()
	_z3.name = "Z3Presentation"
	_z3.mount($SpatialModules/Z3, level)
	add_child(_z3)
	var dossier := RECORD.new()
	dossier.name = "ElenaDossier"
	dossier.persistent_id = "elena_dossier"
	dossier.message_key = "bd048.dossier"
	dossier.position = Vector3(15.74, 0.87, -1.16)
	dossier.collision_layer = 0
	dossier.collision_mask = 0
	dossier.set_collision_layer_value(CONTROL.INTERACTION_LAYER, true)
	var shape := CollisionShape3D.new()
	shape.name = "Collision"
	_set_box(shape, Vector3(0.33, 0.22, 0.36))
	dossier.add_child(shape)
	level.add_child(dossier)

func _ready() -> void:
	super._ready()
	var environment := $WorldEnvironment.environment.duplicate() as Environment
	environment.ssr_enabled = true
	$WorldEnvironment.environment = environment
	_document = VIEWER.new()
	_document.name = "DocumentViewer"
	$UI.add_child(_document)
	_document.dismissed.connect(_restore_cursor)
	_cinematics = EVENTS.new()
	_cinematics.name = "CinematicEvents"
	add_child(_cinematics)
	UI_STYLE.style_menus($UI)
	_z3.mission = $GameManager
	_z3.audio = $AudioDirector
	$GameManager.field_state_changed.connect(_z3.refresh)
	$LevelGreybox/Breaker.preparation_changed.connect(_z3.refresh)
	$GameManager.round_ended.connect(_document.close_document)
	$GameManager.round_ended.connect(_cinematics.cancel)
	get_node("/root/Translations").language_changed.connect(func(_language: String) -> void: _z3.refresh())
	_z3.refresh()

func _input(event: InputEvent) -> void:
	if is_instance_valid(_document) and _document.visible:
		if UI_STYLE.cancel_pressed(event) or event.is_action_pressed("interact"):
			_document.close_document()
			get_viewport().set_input_as_handled()
		return
	super._input(event)

func start_campaign_round(snapshot: Dictionary, spawn: Vector3, show_intro: bool) -> void:
	_cinematics.begin(snapshot, show_intro)
	super.start_campaign_round(snapshot, spawn, show_intro)
	UI_STYLE.style_hud(players_container.get_node("1"))
	if show_intro:
		_cinematics.publish(&"arrival", {"checkpoint": "entry", "position": spawn})

func _on_power_updated(update: Dictionary) -> void:
	if update.live and (update.session_epoch != _epoch or update.power_revision <= _consumed_revision):
		return
	super._on_power_updated(update)
	_z3.refresh(update.live)
	if update.live:
		var id := &"b02.resonance" if update.power_restored else &"b01.purge"
		_cinematics.publish(id, update)
		var avatar := players_container.get_node_or_null("1")
		if avatar:
			avatar.caption_sound("bd055.caption." + str(id), update.position)

func toggle_exit_seal() -> void:
	var was_sealed := exit_is_sealed()
	super.toggle_exit_seal()
	if not was_sealed and exit_is_sealed():
		_cinematics.publish(&"extraction.sealed", {"checkpoint": "powered", "position": _gate.position})

func cleanup_session() -> void:
	if is_instance_valid(_document):
		_document.close_document()
	if is_instance_valid(_cinematics):
		_cinematics.cancel()
	if is_instance_valid(_z3):
		_z3.play_tape(null)
	super.cleanup_session()

func show_document(key: String) -> void:
	_document.open_document(key)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _restore_cursor() -> void:
	var player := players_container.get_node_or_null("1")
	if player and player.is_alive and not player._is_ui_blocking_gameplay():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func voice_for(id: String) -> AudioStream:
	if id == "substation":
		var locale := TranslationServer.get_locale()
		if locale.begins_with("es"):
			return Z3.LOG_ES
		if locale.begins_with("en"):
			return Z3.LOG_EN
		return null
	return super.voice_for(id)

func speak(key: String, voice: AudioStream = null) -> void:
	if key != "slice.substation_voice":
		super.speak(key, voice)
		return
	if voice == null:
		super.speak("bd048.elena_text")
		return
	_last_tape_locale = "es" if voice == Z3.LOG_ES else "en"
	super.speak("bd048.elena_title", voice)
	_z3.play_tape(voice)

func present_tape_caption(cue: int, duration: float) -> void:
	var player := players_container.get_node_or_null("1")
	if player and player.is_alive:
		# Spoken language stays tied to the clip even if the menu language changes mid-playback.
		var text := TranslationServer.get_translation_object(_last_tape_locale).get_message("bd048.elena_%d" % cue)
		player._show_transmission("Elena Vargas  ·  " + text, duration, false)
