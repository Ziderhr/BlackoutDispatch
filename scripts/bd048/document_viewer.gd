extends Control

signal dismissed
const EREBUS_THEME := preload("res://ui/erebus_theme.tres")
var body: RichTextLabel
var title: Label
var close_button: Button
var _document_key := ""

func _ready() -> void:
	theme = EREBUS_THEME
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.025, 0.03, 0.76)
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	add_child(panel)
	panel.anchor_left = 0.18
	panel.anchor_right = 0.82
	panel.anchor_top = 0.14
	panel.anchor_bottom = 0.86
	var margins := MarginContainer.new()
	for side in ["left", "top", "right", "bottom"]:
		margins.add_theme_constant_override("margin_" + side, 16)
	panel.add_child(margins)
	var layout := VBoxContainer.new()
	margins.add_child(layout)
	title = Label.new()
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.add_theme_font_size_override("font_size", 26)
	layout.add_child(title)
	body = RichTextLabel.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_font_size_override("normal_font_size", 19)
	layout.add_child(body)
	close_button = Button.new()
	close_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	close_button.pressed.connect(close_document)
	layout.add_child(close_button)
	get_node("/root/Translations").language_changed.connect(func(_language: String) -> void: _translate())
	hide()

func open_document(document_key: String) -> void:
	_document_key = document_key
	_translate()
	body.scroll_to_line(0)
	show()
	close_button.grab_focus()

func close_document() -> void:
	if visible:
		hide()
		dismissed.emit()

func _translate() -> void:
	close_button.text = tr("bd048.document_close")
	if not _document_key.is_empty():
		title.text = tr(_document_key + ".title")
		body.text = tr(_document_key + ".body")
