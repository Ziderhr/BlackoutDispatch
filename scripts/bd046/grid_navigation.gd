extends RefCounted
## Build a planar mesh directly from the modular collision boxes. All cells use
## shared vertices, so routing cannot bridge walls by edge proximity.

const RELAY_MARGIN := 0.49
const CLEAR_HEIGHT := 2.49

static func build(modules: Node3D, portal_cuts: Array[Rect2], extra_obstacles: Array[Rect2]) -> NavigationMesh:
	var floors := floor_rects(modules)
	var obstacles: Array[Rect2] = extra_obstacles.duplicate()
	for module: Node3D in modules.get_children():
		for collision: CollisionShape3D in module.get_node("Collision").get_children():
			var height := (collision.shape as BoxShape3D).size.y
			var bottom := collision.position.y - height * 0.5
			if not collision.name.begins_with("Floor") and bottom < CLEAR_HEIGHT:
				obstacles.append(_rect(module, collision).grow(RELAY_MARGIN))
	obstacles.append_array(portal_cuts)

	var xs := _breakpoints(floors, obstacles, Vector2.AXIS_X)
	var zs := _breakpoints(floors, obstacles, Vector2.AXIS_Y)
	var vertices := PackedVector3Array()
	var indices: Dictionary[Vector2i, int] = {}
	var cells: Array[PackedInt32Array] = []
	for x in range(xs.size() - 1):
		for z in range(zs.size() - 1):
			var center := Vector2((xs[x] + xs[x + 1]) * 0.5, (zs[z] + zs[z + 1]) * 0.5)
			if not _contains_point(floors, center) or _contains_point(obstacles, center):
				continue
			var cell := PackedInt32Array()
			for key in [Vector2i(x, z + 1), Vector2i(x + 1, z + 1), Vector2i(x + 1, z), Vector2i(x, z)]:
				if not indices.has(key):
					indices[key] = vertices.size()
					vertices.append(Vector3(xs[key.x], 0.0, zs[key.y]))
				cell.append(indices[key])
			cells.append(cell)
	var mesh := NavigationMesh.new()
	mesh.agent_height = 2.45
	mesh.agent_radius = 0.45
	mesh.vertices = vertices
	for cell in cells:
		mesh.add_polygon(cell)
	return mesh

static func floor_rects(modules: Node3D) -> Array[Rect2]:
	var floors: Array[Rect2] = []
	for module: Node3D in modules.get_children():
		for collision: CollisionShape3D in module.get_node("Collision").get_children():
			if collision.name.begins_with("Floor"):
				floors.append(_rect(module, collision))
	return floors

static func _rect(module: Node3D, collision: CollisionShape3D) -> Rect2:
	var center := module.position + collision.position
	var size := (collision.shape as BoxShape3D).size
	var footprint := Vector2(size.x, size.z)
	return Rect2(Vector2(center.x, center.z) - footprint * 0.5, footprint)

static func _breakpoints(floors: Array[Rect2], obstacles: Array[Rect2], axis: int) -> Array[float]:
	var edges: Dictionary[float, bool] = {}
	for rect: Rect2 in floors + obstacles:
		edges[snappedf(rect.position[axis], 0.001)] = true
		edges[snappedf(rect.end[axis], 0.001)] = true
	var coordinates: Array[float] = []
	coordinates.assign(edges.keys())
	coordinates.sort()
	return coordinates

static func _contains_point(rects: Array[Rect2], point: Vector2) -> bool:
	for rect in rects:
		if rect.has_point(point):
			return true
	return false
