extends RefCounted

const EREBUS_THEME := preload("res://ui/erebus_theme.tres")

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
	var subtitles := _plate(hud, "DialogueSubtitles", 0.18, 0.82, 0.80, 0.80)
	player.transmission_label.reparent(subtitles, false)
	player.transmission_label.add_theme_font_size_override("font_size", 19)
	player.transmission_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	player.transmission_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	player.subtitle_plate = subtitles
	subtitles.visible = player.transmission_label.visible and not player.transmission_label.text.is_empty()

static func _plate(parent: Control, node_name: String, left: float, right: float, top: float, bottom: float) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = node_name
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(panel)
	panel.anchor_left = left
	panel.anchor_right = right
	panel.anchor_top = top
	panel.anchor_bottom = bottom
	return panel
