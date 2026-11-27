extends Node3D
class_name GameManager

@export var max_breakers := 3

const SPAWN_PEER_1 := Vector3(-2.0, 1.5, 9.0)
const SPAWN_PEER_2 := Vector3(2.0, 1.5, 9.0)

var breakers_activated := 0
var victory := false
var defeat := false

var _breakers: Array = []

@onready var players: Array = get_tree().get_nodes_in_group("players")
@onready var level: Node3D = get_node_or_null("LevelGreybox") as Node3D

func _ready() -> void:
	set_multiplayer_authority(1)
	_breakers = get_tree().get_nodes_in_group("breakers")
	var zone := _get_extraction_zone()
	if zone and zone is Area3D:
		zone.body_entered.connect(_on_extraction_entered)
	# Objetivo inicial
	_sync_objective_text.rpc("Objetivo: Restaurar energía (0/3 interruptores)")
	# Conectar botón de Reiniciar
	var restart_btn := get_node_or_null("UI/GameOverOverlay/RestartButton") as Button
	if restart_btn:
		restart_btn.pressed.connect(_on_restart_pressed)

func _on_restart_pressed() -> void:
	if multiplayer.is_server():
		reset_game()

func _process(_delta: float) -> void:
	if not multiplayer.is_server() or victory or defeat:
		return
	_check_breakers()
	_check_defeat()

func _get_extraction_zone() -> Area3D:
	if not level: return null
	return level.get_node_or_null("ExtractionZone") as Area3D

func _check_breakers() -> void:
	var on_count := 0
	for b in _breakers:
		if b is LightSwitch and b._is_on:
			on_count += 1
	if on_count != breakers_activated:
		breakers_activated = on_count
	_handle_breaker_count()

func _handle_breaker_count() -> void:
	if breakers_activated >= max_breakers:
		# Habilita zona de extracción y luces, pero NO declara victoria aún
		_enable_level_lights()
		_sync_objective_text.rpc("Objetivo: ¡Energía restaurada! Regresa al patio exterior para escapar")
	else:
		_sync_objective_text.rpc("Objetivo: Restaurar energía (%d/3 interruptores)" % breakers_activated)

func _enable_level_lights() -> void:
	if not level: return
	var lvl := level
	var gen: Node3D = lvl.get_node_or_null("Lights/GeneratorLight") as Node3D
	if gen is OmniLight3D:
		gen.visible = true
		gen.light_energy = 2.0
	for lname in ["EmergencyLightCorridor","EmergencyLightCorner","EmergencyLightOffice"]:
		var l: Node3D = lvl.get_node_or_null("Lights/" + lname)
		if l is OmniLight3D:
			l.visible = true
			(l as OmniLight3D).light_energy = l.base_energy
	var porch: Node3D = lvl.get_node_or_null("Lights/PorchLight")
	if porch is OmniLight3D:
		porch.visible = true
		(porch as OmniLight3D).light_energy = 1.0

func _on_extraction_entered(body: Node3D) -> void:
	if not multiplayer.is_server(): return
	if victory or defeat: return
	if breakers_activated < max_breakers: return
	if body is CharacterBody3D and body.is_alive:
		_trigger_victory()

func _check_defeat() -> void:
	if not multiplayer.is_server(): return
	if defeat or victory: return
	var ps: Array = get_tree().get_nodes_in_group("players")
	if ps.is_empty(): return
	for pl in ps:
		if pl is CharacterBody3D and pl.is_alive:
			return
	_trigger_defeat()

func _trigger_victory() -> void:
	if victory: return
	victory = true
	_broadcast_game_over(true)

func _trigger_defeat() -> void:
	if defeat: return
	defeat = true
	_broadcast_game_over(false)

@rpc("authority", "call_local", "reliable")
func _broadcast_game_over(won: bool) -> void:
	victory = won
	defeat = not won
	var overlay := get_node_or_null("UI/GameOverOverlay") as Control
	if not overlay: return
	overlay.visible = true
	var title_lbl := overlay.get_node_or_null("GameOverTitle") as Label
	if title_lbl: title_lbl.text = "MISIÓN COMPLETADA" if won else "SEÑAL PERDIDA - EQUIPO ABATIDO"
	var restart_btn := overlay.get_node_or_null("RestartButton") as Button
	var wait_lbl := overlay.get_node_or_null("WaitingLabel") as Label
	if restart_btn:
		restart_btn.visible = true
		restart_btn.disabled = false
		if not multiplayer.is_server():
			restart_btn.visible = false
	if wait_lbl:
		wait_lbl.visible = not multiplayer.is_server()

@rpc("authority", "call_local", "reliable")
func reset_game() -> void:
	if not multiplayer.is_server(): return
	# Reset breakers
	for b in _breakers:
		if b is LightSwitch:
			b._is_on = false
			b._apply_state.rpc(false, 0)
	# Reset doors
	var door_gd := get_node_or_null("LevelGreybox/GeneratorDoor") as Interactable
	if door_gd: door_gd._apply_state.rpc(false, 0)
	var door_md := get_node_or_null("LevelGreybox/MainEntranceDoor") as Interactable
	if door_md: door_md._apply_state.rpc(false, 0)
	# Reset lights (restore initial state: emergency on, others off)
	_reset_lights()
	# Reset entity position & alive
	var ent := get_node_or_null("Entity") as Node3D
	if ent and ent.has_method("reset_to_start"):
		ent.reset_to_start()
	# Reset players alive + position
	for pl in players:
		if pl is CharacterBody3D:
			pl.set_alive.rpc(true)
			var pos: Vector3 = SPAWN_PEER_1 if pl.name.to_int() == 1 else SPAWN_PEER_2
			pl.position = pos
			pl.velocity = Vector3.ZERO
	victory = false
	defeat = false
	var overlay := get_node_or_null("UI/GameOverOverlay") as Control
	if overlay: overlay.visible = false
	# Ocultar overlay también en clientes
	_hide_overlay.rpc()

@rpc("authority", "call_local", "reliable")
func _hide_overlay() -> void:
	var overlay := get_node_or_null("UI/GameOverOverlay") as Control
	if overlay: overlay.visible = false

@rpc("authority", "call_local", "reliable")
func _sync_objective_text(text: String) -> void:
	for pl in get_tree().get_nodes_in_group("players"):
		if pl.has_method("set_objective_text"):
			pl.set_objective_text(text)

func _reset_lights() -> void:
	if not level: return
	var lvl := level
	# Emergency lights (flicker on, keep visible)
	for lname in ["EmergencyLightCorridor","EmergencyLightCorner","EmergencyLightOffice"]:
		var l: Node3D = lvl.get_node_or_null("Lights/" + lname)
		if l is OmniLight3D:
			l.visible = true
	# Generator light
	var gen: Node3D = lvl.get_node_or_null("Lights/GeneratorLight") as Node3D
	if gen is OmniLight3D:
		gen.visible = false
		gen.light_energy = 0.0
	# Hallway/Office breaker lights off
	var h_light := lvl.get_node_or_null("Lights/HallwayBreakerLight") as Node3D
	if h_light is OmniLight3D:
		h_light.visible = false
		h_light.light_energy = 0.0
	var o_light := lvl.get_node_or_null("Lights/OfficeBreakerLight") as Node3D
	if o_light is OmniLight3D:
		o_light.visible = false
		o_light.light_energy = 0.0
	# Porch light off
	var porch := lvl.get_node_or_null("Lights/PorchLight") as Node3D
	if porch is OmniLight3D:
		porch.visible = false
		porch.light_energy = 0.0
