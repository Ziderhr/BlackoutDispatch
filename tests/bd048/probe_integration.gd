extends "res://tests/bd046/probe_spatial.gd"

var campaign: Node
var player: CharacterBody3D
var audio: AudioDirector
var room: Node3D
var events: Array[StringName] = []
var cancelled := 0

func _run() -> void:
	change_scene_to_file(_scene_path())
	await scene_changed
	campaign = root.get_node(_campaign_target())
	await _begin_round()
	_bind_world()
	await _settle()
	_measure_shells()
	_check(player.get_script().resource_path == "res://scripts/player.gd", "la campaña conserva el controlador principal")
	_check_room_model()
	var dossier_surface := (room._mesh("Elena_Dossier_Open") as MeshInstance3D).get_active_material(0) as BaseMaterial3D
	var window_surface := (room._mesh("Z3_ObservationWindowGlass") as MeshInstance3D).get_active_material(0) as BaseMaterial3D
	_check(dossier_surface.resource_path.ends_with("mat_z3_dossier_page.tres") and dossier_surface.albedo_texture != null
		and window_surface.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED, "importación usa el dossier PBR y el material traslúcido de BD-047")
	var leaf := level.get_node("GeneratorDoor/Hinge/BD047Leaf") as MeshInstance3D
	_check(leaf.visible and leaf.get_aabb().size.y > 2.7, "la hoja artística se monta en el pivote de campaña")
	_check(room.find_children("*", "AudioStreamPlayer3D", true, false).is_empty()
		and world.find_children("*", "ReflectionProbe", true, false).is_empty(), "el arte carece de emisores y probes propios")
	_check(level.find_children("B02Auxiliary", "StaticBody3D", true, false).size() == 1
		and level.find_children("Breaker", "StaticBody3D", true, false).size() == 1, "un auxiliar y un disyuntor de misión")
	_check(room.resonance_phase == "isolated" and not room._lights.visible, "Z3 inicia con carga aislada")
	_check(player.get_node("HUD/Root").theme == preload("res://ui/erebus_theme.tres"), "HUD usa el Theme Erebus")
	_check(_walkable_route(_p(32, 30), _p(50, 30)) and _walkable_route(_p(50, 30), _p(56.5, 31.4)),
		"The Relay encuentra y barre pasos alrededor de consolas y galería")
	_door("MainEntranceDoor").sync_initial_state(false)
	_door("TunnelReceptionDoor").sync_initial_state(true)
	_door("TunnelControlDoor").sync_initial_state(true)
	await _settle()
	var out := _walkable_route(_p(32, 45), _p(50, 30))
	var back := _walkable_route(_p(50, 30), _p(32, 45))
	if not out or not back:
		for link_name in ["TunnelReceptionDoorLink", "TunnelControlDoorLink"]:
			var link := level.get_node(link_name) as NavigationLink3D
			print(link_name, " enabled=", link.enabled, " ", link.start_position, "–", link.end_position)
		print("ALT OUT ", NavigationServer3D.map_get_path(nav, _p(32, 45), _p(50, 30), true))
		print("ALT BACK ", NavigationServer3D.map_get_path(nav, _p(50, 30), _p(32, 45), true))
	_check(out and back, "Z5-NE sigue siendo alternativa en ambos sentidos a través de Z3")
	_check(not relay.has_clear_view(_p(50, 28, 1.65), _p(57, 28, 1.65)), "la partición da cobertura respecto a la galería")
	_check(not _sweep(_p(51, 32.2), _p(49.4, 32.2)), "los proxies de consola participan en Jolt")
	await _radio_check()
	await _use("BreakerHallway", _p(6, 33.2))
	_check(room.resonance_phase == "route_armed" and not room._lights.visible and events.count(&"b01.purge") == 1,
		"B-01 muestra el retorno parcial y emite exactamente un evento")
	await _use("B02Auxiliary", _p(52.5, 32.5))
	_check(room._aux.text.contains("I") and room._mesh("AuxPanel_LED_Amber").visible, "canal I ámbar consume el estado real")
	await _use("B02Auxiliary", _p(52.5, 32.5))
	_check(room._mesh("AuxPanel_LED_Green").visible and campaign.saves.inspect().data.aux_channel == 2,
		"canal II sincroniza CRT y checkpoint")
	await _use("Breaker", _p(56.5, 31.4))
	_check(level.get_node("Breaker").staged and not room._lights.visible, "preparación visible sin energizar")
	await _use("Breaker", _p(56.5, 31.4))
	await create_timer(0.44).timeout
	_check(room.resonance_phase == "signal_restored" and room._lights.visible and events.count(&"b02.resonance") == 1,
		"B-02 confirma Resonancia y activa las luces del acabado")
	_check(audio._radio_player.volume_db < -75.0, "B-02 carece de estática audible con The Relay ausente")
	await _use("ElenaDossier", _p(47.8, 27.65))
	_check(world._document.visible and player._is_ui_blocking_gameplay()
		and world._document.body.text.contains("B-02"), "expediente abierto por el rayo y modal")
	_press("ui_cancel")
	await _settle()
	_check(not world._document.visible and not player._is_ui_blocking_gameplay(), "Esc cierra el visor y devuelve el control")
	await _use("GeneratorRecord", _p(48.3, 27.5))
	await create_timer(0.4).timeout
	_check(audio.chapter_voice_position(room.LOG_ES) >= 0.0 and player.subtitle_plate.visible
		and player.transmission_label.text.begins_with("Elena Vargas"), "cinta ES y subtítulos en el emisor de capítulo existente")
	_check(audio._radio_player.volume_db < -75.0, "la cinta no activa la radio de proximidad")
	TranslationServer.set_locale("en")
	await _use("GeneratorRecord", _p(48.3, 27.5))
	await create_timer(0.4).timeout
	_check(audio.chapter_voice_position(room.LOG_EN) >= 0.0
		and player.transmission_label.text.contains("Project Return"), "la cinta y los subtítulos cambian al inglés")
	TranslationServer.set_locale("es")
	player.position = _p(32, 25.6, 0.05)
	world.toggle_exit_seal()
	await _settle()
	var saves: Dictionary = campaign.saves.inspect()
	_check(saves.data.records.has("grid_bd046/elena_dossier") and saves.data.records.has("grid_bd046/substation")
		and saves.data.exit_sealed and events.count(&"extraction.sealed") == 1, "expediente y cinta guardados con el cierre real")
	var original_service := root.get_node("GridCampaign")
	original_service.refresh_save()
	_check(original_service.can_continue(), "el mismo snapshot sigue siendo compatible con BD-046")
	var previous_events: int = events.size()
	world.get_node("UI/PauseMenu").main_menu_btn.pressed.emit()
	world.get_node("UI/MainMenu").continue_btn.pressed.emit()
	await campaign.chapter_started
	_bind_world()
	_check(events.size() == previous_events and cancelled == 1 and room._lights.visible
		and not world._document.visible and audio.chapter_voice_position(room.LOG_ES) < 0.0,
		"Continuar aplica el acabado de inmediato sin repetir eventos, cinta o visor")
	_check(world.get_node("GameManager").extraction_enabled and world.exit_is_sealed()
		and player.position.distance_to(Vector3(0, 0.2, 0.15)) < 0.08, "formatos y puntos de control de BD-046 conservados")
	await _after_reload()
	if OS.get_cmdline_user_args().has("close"):
		print("%s_INTEGRATION_RESULT failures=%d" % [_result_prefix(), failures])
		root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
		return
	world.prepare_campaign_unload()
	await AudioDirector.wait_for_playback_release(self)
	unload_current_scene()
	await process_frame
	print("%s_INTEGRATION_RESULT failures=%d" % [_result_prefix(), failures])
	quit(1 if failures else 0)

func _scene_path() -> String:
	return "res://scenes/bd048/grid_integrated.tscn"

func _campaign_target() -> String:
	return "IntegratedCampaign"

func _begin_round() -> void:
	campaign.new_campaign()
	await campaign.chapter_started

func _result_prefix() -> String:
	return "BD048"

func _check_room_model() -> void:
	_check(room.room.find_child("Console_CRT_Hero_Screen", true, false) is MeshInstance3D
		and room.room.find_child("Elena_Tape_Recorder", true, false) is Node3D, "CRT y grabadora de BD-047 montados")

func _after_reload() -> void:
	pass

func _bind_world() -> void:
	world = current_scene
	level = world.get_node("LevelGreybox")
	player = world.get_node("Players/1")
	relay = world.get_node("Entity")
	nav = relay.navigation_agent.get_navigation_map()
	audio = world.get_node("AudioDirector")
	room = world.get_node("Z3Presentation")
	world.get_node("PacingDirector").set_physics_process(false)
	world._cinematics.triggered.connect(func(id: StringName, _context: Dictionary) -> void: events.append(id))
	world._cinematics.cancelled.connect(func() -> void: cancelled += 1)

func _use(name: String, from: Vector3) -> void:
	player.position = from + Vector3.UP * 0.07
	var target := level.get_node(name) as Interactable
	var focus := (target.get_node("Collision") as CollisionShape3D).global_position
	var offset: Vector3 = focus - player.head.global_position
	player.rotation.y = atan2(-offset.x, -offset.z)
	player.head.rotation.x = atan2(offset.y, Vector2(offset.x, offset.z).length())
	await _settle()
	player.interact_ray.force_raycast_update()
	_check(player.interact_ray.get_collider() == target, "apunta con el rayo real a " + name)
	_press("interact")
	await _settle()

func _press(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	Input.parse_input_event(event)
	var release := InputEventAction.new()
	release.action = action
	Input.parse_input_event(release)

func _peak(tap: AudioEffectCapture) -> float:
	var peak := 0.0
	for frame in tap.get_buffer(tap.get_frames_available()):
		peak = maxf(peak, maxf(absf(frame.x), absf(frame.y)))
	return linear_to_db(peak)

func _radio_check() -> void:
	var tap := AudioEffectCapture.new()
	var bus := AudioServer.get_bus_index("Radio_Static")
	var index := AudioServer.get_bus_effect_count(bus)
	AudioServer.add_bus_effect(bus, tap)
	player.position = _p(48, 30, 0.07)
	await create_timer(0.6).timeout
	var calm := _peak(tap)
	var before := audio._radio_player.get_playback_position()
	relay.start_stalking(_p(46, 30))
	await create_timer(0.55).timeout
	var near := _peak(tap)
	_check(calm < -75 and near > calm + 22 and audio._radio_player.get_playback_position() > before,
		"INC-09 radio de proximidad aislada en calma (%.1f dBFS) y audible cerca (%.1f dBFS)" % [calm, near])
	relay.enter_dormant()
	await create_timer(1.65).timeout
	_check(audio._radio_player.volume_db < -75, "radio vuelve al umbral de silencio al retirarse The Relay")
	AudioServer.remove_bus_effect(bus, index)
