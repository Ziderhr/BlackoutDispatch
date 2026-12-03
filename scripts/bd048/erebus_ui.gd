extends RefCounted

const EREBUS_THEME := preload("res://ui/erebus_theme.tres")

static func cancel_pressed(event: InputEvent) -> bool:
	return event.is_action_pressed("ui_cancel") or (event is InputEventKey and event.pressed
		and (event.physical_keycode == KEY_ESCAPE or event.keycode == KEY_ESCAPE))

static func style_menus(layer: CanvasLayer) -> void:
	for menu in layer.get_children():
		if menu is Control:
			menu.theme = EREBUS_THEME
			for button: Button in menu.find_children("*", "Button", true, false):
				for slot in ["normal", "hover", "pressed", "focus", "disabled"]:
					button.remove_theme_stylebox_override(slot)

static func style_hud(player: CharacterBody3D) -> void:
	var hud := player.get_node("HUD/Root") as Control
	hud.theme = EREBUS_THEME
	var prompt := _plate(hud, "InteractionIndicator", 0.20, 0.80, 0.55, 0.55)
	player.prompt_label.reparent(prompt, false)
	player.prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	player.prompt_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	player.interaction_plate = prompt
	prompt.hide()
	var subtitles := _plate(hud, "DialogueSubtitles", 0.16, 0.84, 0.78, 0.78)
	player.transmission_label.reparent(subtitles, false)
	player.transmission_label.add_theme_font_size_override("font_size", 19)
	player.transmission_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	player.transmission_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	player.subtitle_plate = subtitles
	var captions := _plate(hud, "SoundCaption", 0.27, 0.73, 0.68, 0.68)
	var caption := Label.new()
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	captions.add_child(caption)
	var timer := Timer.new()
	timer.one_shot = true
	timer.timeout.connect(captions.hide)
	captions.add_child(timer)
	player.sound_caption = caption
	player.sound_caption_plate = captions
	player.sound_caption_timer = timer
	captions.hide()
	player.refresh_hud_accessibility()

static func _plate(parent: Control, node_name: String, left: float, right: float, top: float, bottom: float) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = node_name
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.theme = EREBUS_THEME
	parent.add_child(panel)
	panel.anchor_left = left
	panel.anchor_right = right
	panel.anchor_top = top
	panel.anchor_bottom = bottom
	return panel
