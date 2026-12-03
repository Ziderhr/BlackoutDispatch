extends "res://tests/bd051/probe_intro.gd"

const BANK := preload("res://scenes/bd052/sound_bank.tres")
const ART_SLOTS := [
	"Approach/Follow/Cabin/Visuals", "Approach/Follow/Cabin/Flashlight/Visuals",
	"Approach/Follow/Cabin/Diagnostics/Visuals", "Approach/Follow/Cabin/ExitHandle/Visuals",
	"Exterior/Visuals", "Exterior/Reception/Visuals", "Exterior/Gate/Visual",
	"Exterior/Reader/Visuals", "Lift/Visuals", "Lift/FrontGate/Visual", "Lift/RearGate/Visual",
	"Lift/Panel/Visuals", "ShaftMotion/Visuals", "Landing/Visuals",
]

func _result_prefix() -> String:
	return "BD052"

var _test_bank: Resource = BANK
var _arrivals := 0

func _run() -> void:
	if OS.get_cmdline_user_args()[0] == "swap":
		_test_bank.ambience[&"reception"] = _loop_fixture()
		_test_bank.motion[&"lift.motor"] = _loop_fixture()
	scene_changed.connect(_observe_arrival)
	await super._run()

func _observe_arrival() -> void:
	var events := current_scene.get_node_or_null("CinematicEvents")
	if events:
		events.triggered.connect(_on_cinematic_event)

func _on_cinematic_event(event_id: StringName, _context: Dictionary) -> void:
	if event_id == &"arrival":
		_arrivals += 1

func _before_skip(mode: String) -> void:
	if mode != "late-skip":
		return
	var world := current_scene
	world._timeline.advance(41.0)
	await _steps()
	await _use(world, &"flashlight")
	await _use(world, &"diagnostics")
	await _use(world, &"exit")
	await _walk(world, Vector2(0, -14.6))
	await _use(world, &"reader")
	await create_timer(0.43).timeout
	await _walk(world, Vector2(0, -18.04))
	await _use(world, &"lift")
	world._timeline.advance(26.0)
	await _steps()
	_check(world.phase == INTRO.Phase.DESCENT and world._title.visible
		and service.saves.inspect().data.checkpoint == "lift",
		"omisión tardía durante la animación del pozo")

func _loop_fixture() -> AudioStreamWAV:
	var track := AudioStreamWAV.new()
	var silence := PackedByteArray()
	silence.resize(2048)
	track.data = silence
	track.loop_end = silence.size()
	track.loop_mode = AudioStreamWAV.LOOP_FORWARD
	return track

func _prepare_intro(world: Node) -> void:
	if OS.get_cmdline_user_args()[0] != "swap":
		return
	var clean := true
	for path: String in ART_SLOTS:
		var mount := world.get_node("Layout/" + path) as Node3D
		clean = clean and mount.get_child_count() > 0 and mount.find_children("*", "CollisionObject3D").is_empty()
		for previous in mount.get_children():
			previous.free()
		var proxy := MeshInstance3D.new()
		proxy.mesh = BoxMesh.new()
		mount.add_child(proxy)
	_check(clean, "sustituidas las 14 instancias visuales sin retirar colisiones ni anclajes")

func _check_access(world: Node) -> void:
	var gate := world.get_node("Layout/Exterior/Gate")
	var collision: CollisionShape3D = gate.get_node("Collision")
	_check(world.access_granted and not collision.disabled and gate.get_node("Visual").position.y > 0.0,
		"lector inicia la apertura antes de liberar el paso")
	await create_timer(0.43).timeout
	await super._check_access(world)

func _check_reception(world: Node) -> void:
	_check(not world.get_node("Layout/Atmosphere/ExteriorFX").visible, "la lluvia exterior cesa bajo la recepción")
	if _test_bank.ambience.has(&"reception"):
		_check(world.get_node("Sound/Ambience").stream == _test_bank.ambience[&"reception"],
			"el evento acústico de recepción selecciona su pista")

func _check_lift_resume(world: Node) -> void:
	_check(world.get_node("Sound/Door").stream == null, "recargar el descenso no repite el portazo de partida")
	if _test_bank.motion.has(&"lift.motor"):
		_check(world.get_node("Sound/Motor").stream == _test_bank.motion[&"lift.motor"],
			"recargar el descenso reanuda el motor aprobado cuando está asignado")

func _check_landing(world: Node) -> void:
	await create_timer(0.43).timeout
	_check(world.phase == INTRO.Phase.LANDING and not world._title.visible
		and world.get_node("Layout/Lift/FrontGate/Collision").disabled
		and world.get_node("Sound/Motor").stream == null, "desembarco abre la reja y detiene el motor")

func _check_arrival_story(player: CharacterBody3D, skipped: bool) -> void:
	_check(_arrivals == 1, "Z0 mantiene el evento cinematográfico arrival")
	if skipped:
		_check(player._transmission_key == "bd046.intro", "omitir pasa directamente a las instrucciones de Dispatch")
		return
	_check(player._transmission_key == "bd051.landing_line", "Daniel conserva su última línea tras cruzar a Z0")
	await create_timer(5.15).timeout
	_check(player._transmission_key == "bd046.intro", "Dispatch retoma después de Daniel sin bloquear la partida")
