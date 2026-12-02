extends Control

const PLAN := preload("res://scripts/depth_slice/plan_space.gd")
const FRAME := Rect2(24, 56, 344, 250)
const SCALE := 5.0
const DATUM := Vector3(-32, 0, 25)
const BACKGROUND := Color(0.034, 0.055, 0.055, 0.97)
const ROOM := Color("#365958")
const DETAIL := Color("#bfdbce")
const ACTIVE := Color("#f0b974")
const MARKS := [
	["Z0", Vector3(-3, 0, 13)], ["Z1 · B-01", Vector3(-4, 0, 1)], ["Z2", Vector3(0, 0, -8)],
	["AUX", Vector3(-8.0, 0, -7.9)], ["Z3 · B-02", Vector3(5.3, 0, -16.6)],
	["Z5", Vector3(13.6, 0, -11.7)],
]

var marks := MARKS
var regions: Array[Rect2]
var player: CharacterBody3D

func _process(_delta: float) -> void:
	if visible:
		queue_redraw()

func _point(location: Vector3) -> Vector2:
	var meters := PLAN.to_plan(location, DATUM)
	return FRAME.position + Vector2(meters.x, PLAN.EXTENT.y - meters.y) * SCALE

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BACKGROUND)
	draw_rect(FRAME, Color("#28413e"), false, 1)
	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(24, 31), TranslationServer.translate("depth.map_heading"), HORIZONTAL_ALIGNMENT_LEFT, -1, 21, DETAIL)
	for region in regions:
		var origin := _point(Vector3(region.position.x, 0, region.position.y))
		draw_rect(Rect2(origin, region.size * SCALE), ROOM)
	for mark in marks:
		var location := _point(mark[1])
		draw_string(font, location + Vector2(-2, 4), mark[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, DETAIL)
	if is_instance_valid(player):
		var location := _point(player.position)
		var forward := -player.transform.basis.z
		draw_circle(location, 3.8, ACTIVE)
		draw_line(location, location + Vector2(forward.x, forward.z) * 10, ACTIVE, 2.0)
	draw_string(font, Vector2(24, size.y - 14), TranslationServer.translate("depth.map_close"), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, DETAIL)
