extends Control

const PLAN := preload("res://scripts/depth_slice/plan_space.gd")
const DATUM := Vector3(-32, 0, 25)
const BACKGROUND := Color("#0e171df4")
const ROOM := Color("#304e53")
const LINE := Color("#364950")
const DETAIL := Color("#e6eef2")
const MUTED := Color("#9fb1bc")
const ACTIVE := Color("#f0b974")
const MARKS := [
	["Z0", Vector3(-3, 0, 13)], ["Z1 · B-01", Vector3(-4, 0, 1)], ["Z2", Vector3(0, 0, -8)],
	["AUX", Vector3(-8.0, 0, -7.9)], ["Z3 · B-02", Vector3(5.3, 0, -16.6)],
	["Z5", Vector3(13.6, 0, -11.7)],
]

var marks := MARKS
var regions: Array[Rect2]
var player: CharacterBody3D
var paused_view := false

func _ready() -> void:
	visibility_changed.connect(queue_redraw)
	resized.connect(queue_redraw)

func _process(_delta: float) -> void:
	if visible:
		queue_redraw()

func _point(location: Vector3, origin: Vector2, scale_factor: float) -> Vector2:
	var meters := PLAN.to_plan(location, DATUM)
	return origin + Vector2(meters.x, PLAN.EXTENT.y - meters.y) * scale_factor

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BACKGROUND)
	draw_rect(Rect2(Vector2.ONE, size - Vector2(2, 2)), LINE, false, 1.0)
	var definition := Vector2(PLAN.EXTENT)
	var factor := minf((size.x - 48.0) / definition.x, (size.y - 116.0) / definition.y)
	if factor <= 0.0:
		return
	var bounds := definition * factor
	var origin := Vector2((size.x - bounds.x) * 0.5, 54)
	var frame := Rect2(origin, bounds)
	draw_rect(frame, LINE, false, 1.0)
	for column in range(4, int(definition.x), 4):
		var x := origin.x + factor * column
		draw_line(Vector2(x, origin.y), Vector2(x, frame.end.y), LINE, 1.0)
	for row in range(4, int(definition.y), 4):
		var y := origin.y + factor * row
		draw_line(Vector2(origin.x, y), Vector2(frame.end.x, y), LINE, 1.0)
	var font := get_theme_default_font()
	draw_string(font, Vector2(24, 34), tr("depth.map_heading"), HORIZONTAL_ALIGNMENT_LEFT, -1, 24, DETAIL)
	for region in regions:
		var corner := _point(Vector3(region.position.x, 0, region.position.y), origin, factor)
		draw_rect(Rect2(corner, region.size * factor), ROOM)
	for mark in marks:
		var at := _point(mark[1], origin, factor)
		draw_string(font, at + Vector2(-2, 4), mark[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, DETAIL)
	if is_instance_valid(player):
		var location := _point(player.position, origin, factor)
		var forward := -player.transform.basis.z
		draw_arc(location, 7, 0.0, TAU, 24, BACKGROUND, 3.0, true)
		draw_circle(location, 4.5, ACTIVE)
		draw_line(location, location + Vector2(forward.x, forward.z) * 14, ACTIVE, 2.0, true)
	draw_circle(Vector2(29, size.y - 43), 4.5, ACTIVE)
	draw_string(font, Vector2(43, size.y - 38), tr("bd055.you_are_here"), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, DETAIL)
	var key: String = "Esc" if paused_view else get_node("/root/SettingsManager").action_name("field_map")
	draw_string(font, Vector2(24, size.y - 15), tr("bd055.close_map") % key, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, MUTED)
