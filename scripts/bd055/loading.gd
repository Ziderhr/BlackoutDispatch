extends CanvasLayer

const EREBUS := preload("res://ui/erebus_theme.tres")
const ART := preload("res://ui/erebus_art.tres")
const CARD := preload("res://scripts/bd055/checkpoint_card.gd")

var _screen: Control
var _destination: Label
var _status: Label

func _ready() -> void:
	layer = 90
	process_mode = Node.PROCESS_MODE_ALWAYS
	_screen = Control.new()
	_screen.theme = EREBUS
	_screen.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_screen)
	_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var backdrop := TextureRect.new()
	backdrop.texture = ART.loading_backdrop
	backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_screen.add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color("#0b1116df") if backdrop.texture else Color("#0b1116")
	_screen.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var layout := VBoxContainer.new()
	_screen.add_child(layout)
	layout.anchor_top = 1.0
	layout.anchor_bottom = 1.0
	layout.offset_left = 48
	layout.offset_top = -157
	var accent := ColorRect.new()
	accent.custom_minimum_size = Vector2(54, 2)
	accent.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	accent.color = Color("#d98a2b")
	layout.add_child(accent)
	_destination = Label.new()
	_destination.theme_type_variation = &"ErebusSection"
	layout.add_child(_destination)
	_status = Label.new()
	_status.theme_type_variation = &"ErebusSecondary"
	layout.add_child(_status)
	_screen.hide()

func cover(data: Dictionary, playing: bool) -> void:
	_destination.text = CARD.describe(data) if playing else tr("menu.main_menu")
	_status.text = "bd055.loading"
	_screen.modulate.a = 0.0
	_screen.show()
	await _fade(1.0, 0.19)
	# Present the loading panel before PackedScene instantiation takes the main thread.
	await get_tree().process_frame

func reveal() -> void:
	_status.text = ""
	await _fade(0.0, 0.26)
	_screen.hide()

func _fade(alpha: float, duration: float) -> void:
	if DisplayServer.get_name() == "headless" or get_node("/root/SettingsManager").get_accessibility_setting("reduced_motion"):
		_screen.modulate.a = alpha
		return
	await create_tween().tween_property(_screen, "modulate:a", alpha, duration).finished

func _input(_event: InputEvent) -> void:
	if is_instance_valid(_screen) and _screen.visible:
		get_viewport().set_input_as_handled()
