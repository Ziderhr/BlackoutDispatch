extends SceneTree

const GRID := "res://scenes/bd051/grid.tscn"
var errors := 0
var service: Node
var preferences: Node

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, label: String) -> void:
	if not condition:
		errors += 1
	print("PASS: " if condition else "FAIL: ", label)

func _press(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.device = 0
	event.physical_keycode = code
	event.keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)

func _tap(code: Key) -> void:
	_press(code, true)
	await process_frame
	_press(code, false)
	await process_frame

func _run() -> void:
	change_scene_to_file(GRID)
	await scene_changed
	await process_frame
	service = root.get_node("PrologueCampaign")
	preferences = root.get_node("SettingsManager")
	if OS.get_cmdline_user_args().has("persistence"):
		_check(preferences.action_name("interact") == "J" and preferences.get_language() == "en"
			and preferences.get_accessibility_setting("subtitle_size") == 28, "ajustes recuperados en un nuevo proceso")
		quit(1 if errors else 0)
		return
	await _settings()
	await _campaign()
	await _close()
	print("BD055_UI_RESULT failures=%d" % errors)
	quit(1 if errors else 0)

func _settings() -> void:
	var menu := current_scene.get_node("UI/MainMenu")
	_check(not menu.host_btn.visible and not menu.join_btn.visible and menu._load_button.disabled
		and menu.single_player_btn.has_focus(), "menú individual con foco inicial y Cargar deshabilitado")
	menu.settings_btn.pressed.emit()
	var settings := menu.settings_menu as Control
	_check(settings.visible and settings._tabs.get_tab_count() == 4, "ajustes con cuatro pestañas")
	settings._fields.preset.select(0)
	settings._fields.preset.item_selected.emit(0)
	settings._fields.voice_volume.value = 0.0
	settings._fields.subtitles.button_pressed = false
	settings._fields.subtitle_size.select(2)
	settings._fields.captions.button_pressed = true
	settings._fields.reduced_motion.button_pressed = true
	settings._fields.interaction_contrast.button_pressed = true
	settings._fields.language.select(1)
	settings._key_buttons.interact.pressed.emit()
	await _tap(KEY_W)
	_check(settings._listening == "interact" and settings._draft.bindings.interact == KEY_E,
		"se rechaza una asignación en conflicto")
	await _tap(KEY_SPACE)
	_check(settings._listening == "interact" and settings._draft.bindings.interact == KEY_E,
		"se conserva la tecla de omisión")
	await _tap(KEY_J)
	_check(preferences.action_name("interact") == "E", "la reasignación espera Guardar")
	settings._save.pressed.emit()
	_check(preferences.action_name("interact") == "J"
		and is_equal_approx(root.scaling_3d_scale, 0.8) and root.positional_shadow_atlas_size == 2048,
		"perfil Opt60 y tecla guardados y aplicados")
	_check(AudioServer.is_bus_mute(AudioServer.get_bus_index("Voice"))
		and AudioServer.get_bus_send(AudioServer.get_bus_index("Dispatch")) == &"Voice",
		"volumen nulo silencia el bus efectivo de voz y radio")
	_check(TranslationServer.translate("bd055.accessibility") == &"Accessibility", "ajustes traducidos al cambiar de idioma")
	await _tap(KEY_ESCAPE)
	_check(not settings.visible and menu.settings_btn.has_focus(), "Esc vuelve al menú y restaura el foco")

func _campaign() -> void:
	var menu := current_scene.get_node("UI/MainMenu")
	menu.single_player_btn.pressed.emit()
	var overlay := service.get_node("LoadingScreen")
	_check(overlay._screen.visible and service.is_transitioning(), "la pantalla de carga cubre la transición")
	await service.chapter_started
	var intro := current_scene
	_check(not overlay._screen.visible and intro._timeline.is_playing(), "la carga se retira al entrar al prólogo")
	await _tap(KEY_P)
	_check(paused and intro.get_node("UI/PauseMenu").visible, "P pausa la introducción")
	var time: float = intro._timeline.current_animation_position
	await create_timer(0.18).timeout
	_check(is_equal_approx(time, intro._timeline.current_animation_position), "la pausa detiene la animación")
	_press(KEY_ESCAPE, true)
	await create_timer(1.3).timeout
	_press(KEY_ESCAPE, false)
	await process_frame
	_check(not paused and current_scene == intro and not intro.get_node("UI/PauseMenu").visible,
		"mantener Esc al reanudar no omite el prólogo")
	Input.action_press("intro_skip")
	await service.chapter_started
	Input.action_release("intro_skip")
	var grid := current_scene
	var player := grid.get_node("Players/1")
	_check(not player.transmission_label.visible and player._transmission_key == "bd046.intro",
		"el ajuste de subtítulos oculta el texto y conserva el evento narrativo")
	player.caption_sound("bd055.caption.lift.arrive", player.camera.to_global(Vector3(4, 0, 0)))
	_check(player.sound_caption_plate.visible and player.sound_caption.text.ends_with("Right"),
		"indicación sonora accesible orientada a la cámara")
	var target := grid.get_node("LevelGreybox/FieldMap") as Node3D
	player.global_position = target.global_position + Vector3(0, -1.1, 1.10)
	var dir: Vector3 = target.global_position - player.head.global_position
	player.rotation.y = atan2(-dir.x, -dir.z)
	player.head.rotation.x = atan2(dir.y, Vector2(dir.x, dir.z).length())
	await physics_frame
	await physics_frame
	_check(player.prompt_label.text.contains("[J]") and player.interaction_plate.visible,
		"la indicación de interacción muestra la nueva tecla")
	await _tap(KEY_J)
	_check(grid.get_node("GameManager").map_found and grid._map.visible,
		"la tecla reasignada consulta el mapa mediante el rayo")
	await _tap(KEY_ESCAPE)
	var pause_menu := grid.get_node("UI/PauseMenu")
	_check(paused and pause_menu.map_btn.visible and not pause_menu.map_btn.disabled, "la pausa ofrece el mapa consultado")
	pause_menu.map_btn.pressed.emit()
	_check(grid._map.visible and grid._map.paused_view and not pause_menu.panel.visible
		and pause_menu.get_node("MapBack").has_focus(), "abre el plano desde pausa y ofrece un botón de regreso")
	await _tap(KEY_ESCAPE)
	_check(paused and pause_menu.panel.visible and not grid._map.visible, "Esc cierra el mapa primero")
	pause_menu.settings_btn.pressed.emit()
	_check(paused and pause_menu.settings_menu.visible, "ajustes comparten la pausa")
	await _tap(KEY_ESCAPE)
	_check(paused and pause_menu.panel.visible and pause_menu.settings_btn.has_focus(), "Esc cierra ajustes antes de reanudar")
	pause_menu.resume_btn.pressed.emit()
	grid.show_document("bd048.dossier")
	var document := grid.get_node("UI/DocumentViewer")
	_check(document.visible and document.body.get_theme_font_size("normal_font_size") == 28,
		"el visor aplica el tamaño accesible al texto")
	await _tap(KEY_J)
	_check(not document.visible and not paused, "la tecla reasignada cierra el documento")
	await _tap(KEY_ESCAPE)
	pause_menu.retry_btn.pressed.emit()
	_check(pause_menu._retry_confirm.visible and paused, "reiniciar requiere confirmación")
	pause_menu._retry_confirm.hide()
	pause_menu._retry_confirm.confirmed.emit()
	await service.chapter_started
	grid = current_scene
	_check(not paused and service.save_summary().checkpoint == "entry", "reinicia desde el checkpoint real")
	grid.get_node("UI/PauseMenu").main_menu_btn.pressed.emit()
	menu = grid.get_node("UI/MainMenu")
	menu._load_button.pressed.emit()
	_check(menu._load_view.visible and menu._load_view.dialog_text.contains("Z0"),
		"Cargar identifica el checkpoint disponible")
	menu._load_view.hide()
	menu._load_view.confirmed.emit()
	await service.chapter_started
	_check(current_scene.get_node("Players/1") != null and service.save_summary().chapter == "grid_bd046",
		"el diálogo Cargar recupera la campaña")

func _close() -> void:
	current_scene.prepare_campaign_unload()
	await AudioDirector.wait_for_playback_release(self)
	unload_current_scene()
	await process_frame
