extends Node3D
class_name GameManager

signal round_started
signal round_ended
signal session_reset
signal round_restarted
signal breaker_milestone_reached(count: int, position: Vector3)

@export var max_breakers := 3
@export var extraction_duration := 8.0

const SPAWN_PEER_1 := Vector3(-2.0, 0.2, 9.0)
const SPAWN_PEER_2 := Vector3(2.0, 0.2, 9.0)
const BREAKER_POWERUP_STREAM: AudioStream = preload("res://assets/audio/bd024/props/SFX_Breaker_PowerUp.wav")

var breakers_activated := 0
var victory := false
var defeat := false
var extraction_enabled := false
var _extraction_elapsed := 0.0
var _last_extraction_second := -1
var _extraction_was_active := false

var _breakers: Array[LightSwitch] = []
var _powered_breakers: Array[LightSwitch] = []
var _highest_breaker_count := 0
var _powerup_player: OccludedAudioPlayer3D
var _was_level_powered := false

@onready var level: Node3D = get_parent().get_node_or_null("LevelGreybox") as Node3D

func _is_authoritative_server() -> bool:
	var peer := multiplayer.multiplayer_peer
	if peer == null or peer is OfflineMultiplayerPeer:
		return true
	if peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return false
	return multiplayer.is_server()

func _ready() -> void:
	set_multiplayer_authority(1)
	_breakers.clear()
	if level:
		for candidate in level.find_children("*", "StaticBody3D", true, false):
			if candidate is LightSwitch:
				_breakers.append(candidate)
	var zone := _get_extraction_zone()
	if zone and zone is Area3D:
		zone.body_entered.connect(_on_extraction_entered)
	# Objetivo inicial
	if _is_authoritative_server():
		_sync_objective_state.rpc(0, false)
	# Conectar botón de Reiniciar
	var restart_btn := get_node_or_null("../UI/GameOverOverlay/RestartButton") as Button
	if restart_btn:
		restart_btn.pressed.connect(_on_restart_pressed)
	var translations := get_node_or_null("/root/Translations")
	if translations:
		translations.language_changed.connect(_on_language_changed)

func _on_restart_pressed() -> void:
	if get_parent().is_in_group("campaign_chapters"):
		if victory:
			get_parent().campaign_service().continue_after_victory()
		else:
			get_parent().campaign_service().retry_checkpoint()
	elif _is_authoritative_server():
		reset_game()

func start_round() -> void:
	if _is_authoritative_server():
		round_started.emit()

func _process(delta: float) -> void:
	if not _is_authoritative_server() or victory or defeat:
		return
	_check_breakers()
	_check_defeat()
	_check_extraction(delta)

func _get_extraction_zone() -> Area3D:
	if not level: return null
	return level.get_node_or_null("ExtractionZone") as Area3D

func _check_breakers() -> void:
	var powered: Array[LightSwitch] = []
	var latest_breaker: LightSwitch
	for b in _breakers:
		if b._is_on:
			powered.append(b)
			if not _powered_breakers.has(b):
				latest_breaker = b
	_powered_breakers = powered
	var on_count := powered.size()
	if on_count != breakers_activated:
		breakers_activated = on_count
		_handle_breaker_count(latest_breaker)
	if on_count > _highest_breaker_count:
		_highest_breaker_count = on_count
		breaker_milestone_reached.emit(on_count, latest_breaker.global_position if latest_breaker else Vector3.ZERO)

func _handle_breaker_count(_latest_breaker: LightSwitch) -> void:
	extraction_enabled = breakers_activated >= max_breakers
	if not extraction_enabled:
		_extraction_elapsed = 0.0
		_last_extraction_second = -1
		_extraction_was_active = false
		_sync_extraction_status.rpc(0, false)
	_sync_level_power.rpc(extraction_enabled, extraction_enabled)
	_sync_objective_state.rpc(breakers_activated, extraction_enabled)

func _ensure_powerup_player() -> void:
	if _powerup_player != null or not level:
		return
	var gen := level.get_node_or_null("Lights/GeneratorLight") as Node3D
	if gen == null:
		return
	_powerup_player = OccludedAudioPlayer3D.new()
	_powerup_player.name = "GeneratorPowerUpAudio"
	_powerup_player.stream = BREAKER_POWERUP_STREAM
	_powerup_player.bus = &"Props_World"
	_powerup_player.volume_db = -4.0
	_powerup_player.unit_size = 4.0
	_powerup_player.max_distance = 28.0
	_powerup_player.area_mask = AudioDirector.PROP_AREA_MASK
	_powerup_player.wall_cutoff_hz = 1200.0
	_powerup_player.attenuation_filter_cutoff_hz = 4200.0
	_powerup_player.attenuation_filter_db = -18.0
	gen.add_child(_powerup_player)

@rpc("authority", "call_local", "reliable")
func _sync_level_power(powered: bool, play_powerup_sfx: bool = false) -> void:
	if not level:
		return
	var gen := level.get_node_or_null("Lights/GeneratorLight") as OmniLight3D
	if gen:
		gen.visible = powered
		gen.light_energy = 2.0 if powered else 0.0
	var porch := level.get_node_or_null("Lights/PorchLight") as OmniLight3D
	if porch:
		porch.visible = true
		porch.light_energy = 1.2 if powered else 0.45
	_ensure_powerup_player()
	if _powerup_player:
		if not powered:
			if _powerup_player.playing:
				_powerup_player.stop_occluded()
		elif play_powerup_sfx and not _was_level_powered:
			_powerup_player.play_occluded()
	_was_level_powered = powered

func _on_extraction_entered(body: Node3D) -> void:
	if not _is_authoritative_server(): return
	if victory or defeat: return
	if not extraction_enabled: return
	if body is CharacterBody3D and body.is_in_group("players") and body.is_alive:
		# Area membership is checked continuously in _check_extraction so that
		# the whole living team must remain inside for the extraction sequence.
		_extraction_elapsed = 0.0

func _check_extraction(delta: float) -> void:
	if not _is_authoritative_server() or victory or defeat or not extraction_enabled:
		return
	var zone := _get_extraction_zone()
	if zone == null:
		return
	var alive_count := 0
	var everyone_inside := true
	var overlapping := zone.get_overlapping_bodies()
	for node in get_tree().get_nodes_in_group("players"):
		if node is CharacterBody3D and node.is_alive:
			alive_count += 1
			if not overlapping.has(node):
				everyone_inside = false
	var active := alive_count > 0 and everyone_inside
	if active:
		_extraction_elapsed = minf(extraction_duration, _extraction_elapsed + delta)
	else:
		_extraction_elapsed = 0.0
	var remaining := ceili(maxf(0.0, extraction_duration - _extraction_elapsed)) if active else 0
	if remaining != _last_extraction_second or active != _extraction_was_active:
		_last_extraction_second = remaining if active else -1
		_extraction_was_active = active
		_sync_extraction_status.rpc(remaining, active)
	if _extraction_elapsed >= extraction_duration:
		_trigger_victory()

@rpc("authority", "call_local", "reliable")
func _sync_extraction_status(seconds_remaining: int, active: bool) -> void:
	for player in get_tree().get_nodes_in_group("players"):
		if player.has_method("set_extraction_countdown"):
			player.set_extraction_countdown(seconds_remaining, active)

func _check_defeat() -> void:
	if not _is_authoritative_server(): return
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
	round_ended.emit()
	_sync_extraction_status.rpc(0, false)
	_broadcast_game_over.rpc(true)
	if get_parent().is_in_group("campaign_chapters"):
		get_parent().campaign_service().on_victory(get_parent())

func _trigger_defeat() -> void:
	if defeat: return
	defeat = true
	round_ended.emit()
	_broadcast_game_over.rpc(false)

@rpc("authority", "call_local", "reliable")
func _broadcast_game_over(won: bool) -> void:
	victory = won
	defeat = not won
	for player in get_tree().get_nodes_in_group("players"):
		if player.has_method("set_extraction_countdown"):
			player.set_extraction_countdown(0, false)
		if player.has_method("set_game_over_ui"):
			player.set_game_over_ui(true)
		if won and player.has_method("play_extraction_success"):
			player.play_extraction_success()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var pause_menu := get_node_or_null("../UI/PauseMenu") as Control
	if pause_menu:
		pause_menu.visible = false
	var settings_menu := get_node_or_null("../UI/SettingsMenu") as Control
	if settings_menu:
		settings_menu.visible = false
	var overlay := get_node_or_null("../UI/GameOverOverlay") as Control
	if not overlay: return
	overlay.visible = true
	var title_lbl := overlay.get_node_or_null("GameOverTitle") as Label
	if title_lbl:
		title_lbl.text = TranslationServer.translate("hud.victory" if won else "hud.defeat")
	var restart_btn := overlay.get_node_or_null("RestartButton") as Button
	var wait_lbl := overlay.get_node_or_null("WaitingLabel") as Label
	if restart_btn:
		restart_btn.text = _restart_text()
		restart_btn.visible = _is_authoritative_server()
		restart_btn.disabled = false
	if wait_lbl:
		wait_lbl.text = TranslationServer.translate("hud.waiting_host")
		wait_lbl.visible = not _is_authoritative_server()

@rpc("authority", "call_local", "reliable")
func reset_game() -> void:
	if not _is_authoritative_server(): return
	for breaker in _breakers:
		breaker.sync_initial_state.rpc(false)
	for door in get_tree().get_nodes_in_group("doors"):
		if door is Door:
			door.sync_initial_state.rpc(false)
	# Reset mission state and restore lights on every peer.
	breakers_activated = 0
	_powered_breakers.clear()
	_highest_breaker_count = 0
	extraction_enabled = false
	_extraction_elapsed = 0.0
	_last_extraction_second = -1
	_extraction_was_active = false
	_sync_extraction_status.rpc(0, false)
	_sync_level_power.rpc(false)
	# Reset players alive + position
	for pl in get_tree().get_nodes_in_group("players"):
		if pl is CharacterBody3D:
			pl.set_alive.rpc(true)
	victory = false
	defeat = false
	_sync_objective_state.rpc(0, false)
	var overlay := get_node_or_null("../UI/GameOverOverlay") as Control
	if overlay: overlay.visible = false
	# Ocultar overlay también en clientes
	_hide_overlay.rpc()
	start_round()

@rpc("authority", "call_local", "reliable")
func _hide_overlay() -> void:
	round_restarted.emit()
	victory = false
	defeat = false
	breakers_activated = 0
	extraction_enabled = false
	_extraction_elapsed = 0.0
	_last_extraction_second = -1
	_extraction_was_active = false
	for player in get_tree().get_nodes_in_group("players"):
		if player.has_method("set_game_over_ui"):
			player.set_game_over_ui(false)
	var overlay := get_node_or_null("../UI/GameOverOverlay") as Control
	if overlay:
		overlay.visible = false
		var restart_btn := overlay.get_node_or_null("RestartButton") as Button
		if restart_btn:
			restart_btn.release_focus()
	var main_menu := get_node_or_null("../UI/MainMenu") as Control
	var pause_menu := get_node_or_null("../UI/PauseMenu") as Control
	var settings_menu := get_node_or_null("../UI/SettingsMenu") as Control
	if pause_menu:
		pause_menu.visible = false
	if settings_menu:
		settings_menu.visible = false
	if (main_menu == null or not main_menu.visible):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func reset_local_state() -> void:
	victory = false
	defeat = false
	breakers_activated = 0
	_powered_breakers.clear()
	_highest_breaker_count = 0
	extraction_enabled = false
	_extraction_elapsed = 0.0
	_last_extraction_second = -1
	_extraction_was_active = false
	for b in _breakers:
		if b is LightSwitch:
			b.sync_initial_state(false)
	for node in get_tree().get_nodes_in_group("doors"):
		if node is Door:
			node.sync_initial_state(false)
	_sync_level_power(false)
	session_reset.emit()
	var overlay := get_node_or_null("../UI/GameOverOverlay") as Control
	if overlay:
		overlay.visible = false

@rpc("authority", "call_local", "reliable")
func _sync_objective_state(breakers_on: int, power_restored: bool) -> void:
	breakers_activated = breakers_on
	extraction_enabled = power_restored
	for pl in get_tree().get_nodes_in_group("players"):
		if pl.has_method("set_objective_state"):
			pl.set_objective_state(breakers_on, power_restored)

func _restart_text() -> String:
	if get_parent().is_in_group("campaign_chapters"):
		return TranslationServer.translate("campaign.next" if victory else "campaign.retry")
	return TranslationServer.translate("hud.restart")

func capture_checkpoint() -> Dictionary:
	var breakers := []
	var doors := []
	for breaker in _breakers:
		if breaker._is_on and not breaker.persistent_id.is_empty():
			breakers.append(breaker.persistent_id)
	for door in get_tree().get_nodes_in_group("doors"):
		if door is Door and door.is_open() and not door.persistent_id.is_empty():
			doors.append(door.persistent_id)
	return {"breakers": breakers, "doors": doors}

func restore_checkpoint(snapshot: Dictionary) -> void:
	_powered_breakers.clear()
	for breaker in _breakers:
		var active: bool = snapshot.breakers.has(breaker.persistent_id)
		breaker.sync_initial_state(active)
		if active:
			_powered_breakers.append(breaker)
	for door in get_tree().get_nodes_in_group("doors"):
		if door is Door:
			door.sync_initial_state(snapshot.doors.has(door.persistent_id))
	_highest_breaker_count = _powered_breakers.size()
	var powered := _highest_breaker_count >= max_breakers
	_sync_level_power(powered)
	_sync_objective_state(_highest_breaker_count, powered)

func sync_player_state(peer_id: int) -> void:
	if not multiplayer.has_multiplayer_peer() or not _is_authoritative_server():
		return
	if multiplayer.get_unique_id() == peer_id:
		_sync_objective_state(breakers_activated, extraction_enabled)
		_sync_level_power(extraction_enabled)
		return
	if not multiplayer.get_peers().has(peer_id):
		return
	_sync_objective_state.rpc_id(peer_id, breakers_activated, extraction_enabled)
	_sync_level_power.rpc_id(peer_id, extraction_enabled)
	var entity := get_node_or_null("../Entity") as Entity
	if entity:
		entity.sync_pacing_to_peer(peer_id)
	for b in _breakers:
		if b is LightSwitch:
			b.sync_initial_state.rpc_id(peer_id, b._is_on)
	for node in get_tree().get_nodes_in_group("doors"):
		if node is Door:
			node.sync_initial_state.rpc_id(peer_id, node.is_open())

func _on_language_changed(_lang_code: String) -> void:
	var overlay := get_node_or_null("../UI/GameOverOverlay") as Control
	if not overlay or not overlay.visible:
		return
	var title := overlay.get_node_or_null("GameOverTitle") as Label
	if title:
		title.text = TranslationServer.translate("hud.victory" if victory else "hud.defeat")
	var restart_btn := overlay.get_node_or_null("RestartButton") as Button
	if restart_btn:
		restart_btn.text = _restart_text()
	var wait_lbl := overlay.get_node_or_null("WaitingLabel") as Label
	if wait_lbl:
		wait_lbl.text = TranslationServer.translate("hud.waiting_host")
