extends NavigationRegion3D
## A hand-authored static navigation mesh for the current one-floor greybox.
## Walkable cells follow existing rooms and door openings instead of routing
## the enemy through wall geometry or the full ground plane.

const WALKABLE_RECTS := [
	# Reception, courtyard doorway and yard.
	Rect2(-5.7, -2.8, 11.4, 7.6),
	Rect2(-0.52, 4.8, 1.04, 0.4),
	Rect2(-14.8, 5.2, 29.6, 14.6),
	# Reception doorway into corridor A, then the A/B elbow.
	Rect2(-1.02, -3.15, 2.04, 0.35),
	Rect2(-1.02, -10.7, 2.04, 7.55),
	# Split corridor B at its north wall so the generator route must use the
	# narrow opening instead of cutting through the concrete wall.
	Rect2(-1.02, -12.9, 5.72, 2.2),
	Rect2(4.7, -12.9, 0.6, 2.2),
	Rect2(5.3, -12.9, 3.58, 2.2),
	# Generator door throat and room.
	Rect2(4.7, -13.45, 0.6, 0.55),
	Rect2(3.2, -17.7, 4.6, 4.25),
	# Office doorway throat and room.
	Rect2(5.7, 0.4, 0.45, 1.2),
	Rect2(6.15, -2.65, 4.65, 5.5),
]

var layout_rects: Array[Rect2] = []

func _ready() -> void:
	if not multiplayer.is_server():
		return
	# Keep each walkable room/corridor as a region. Godot connects their exact
	# shared edges through the navigation map, which also makes door thresholds
	# explicit and easy to extend as the level grows.
	NavigationServer3D.map_set_edge_connection_margin(get_navigation_map(), 0.15)
	if navigation_mesh:
		# The modular grid welds authoring vertices on a 1 mm grid.
		NavigationServer3D.map_set_merge_rasterizer_cell_scale(get_navigation_map(), 0.002)
		return
	NavigationServer3D.map_set_merge_rasterizer_cell_scale(get_navigation_map(),
		float(ProjectSettings.get_setting("navigation/3d/merge_rasterizer_cell_scale")))
	var rects: Array = WALKABLE_RECTS if layout_rects.is_empty() else layout_rects
	for i in rects.size():
		var value: Variant = rects[i]
		var rect: Rect2 = value
		var x0: float = rect.position.x
		var z0: float = rect.position.y
		var x1: float = rect.end.x
		var z1: float = rect.end.y
		var nav_mesh := NavigationMesh.new()
		nav_mesh.agent_radius = 0.0
		nav_mesh.agent_height = 1.9
		nav_mesh.agent_max_climb = 0.25
		nav_mesh.agent_max_slope = 45.0
		nav_mesh.vertices = PackedVector3Array([
			Vector3(x0, 0.0, z1), Vector3(x1, 0.0, z1),
			Vector3(x1, 0.0, z0), Vector3(x0, 0.0, z0),
		])
		nav_mesh.add_polygon(PackedInt32Array([0, 1, 2, 3]))
		var region := NavigationRegion3D.new()
		region.name = "WalkableRegion%02d" % i
		region.navigation_layers = 1
		region.navigation_mesh = nav_mesh
		add_child(region)
