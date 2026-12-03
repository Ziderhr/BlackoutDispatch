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
	for rect in _walkable_rectangles(xs, zs, floors, obstacles):
		var cell := PackedInt32Array()
		for key in _perimeter(rect):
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

static func _walkable_rectangles(xs: Array[float], zs: Array[float], floors: Array[Rect2], obstacles: Array[Rect2]) -> Array[Rect2i]:
	var rectangles: Array[Rect2i] = []
	var active: Dictionary[Vector2i, int] = {}
	# Merge equal walkable runs in neighboring columns. This keeps local props
	# from multiplying the path search cost throughout unrelated rooms.
	for x in xs.size():
		var runs: Dictionary[Vector2i, int] = {}
		if x + 1 < xs.size():
			var start := -1
			for z in zs.size():
				var walkable := false
				if z + 1 < zs.size():
					var center := Vector2((xs[x] + xs[x + 1]) * 0.5, (zs[z] + zs[z + 1]) * 0.5)
					walkable = _contains_point(floors, center) and not _contains_point(obstacles, center)
				if walkable and start < 0:
					start = z
				elif not walkable and start >= 0:
					var run := Vector2i(start, z)
					runs[run] = active.get(run, x)
					start = -1
		for run in active:
			if not runs.has(run):
				rectangles.append(Rect2i(active[run], run.x, x - active[run], run.y - run.x))
		active = runs
	return rectangles

static func _perimeter(rect: Rect2i) -> Array[Vector2i]:
	# Keep the shared breakpoints along each edge to avoid T-junctions.
	var points: Array[Vector2i] = []
	for x in range(rect.position.x, rect.end.x):
		points.append(Vector2i(x, rect.end.y))
	for z in range(rect.end.y, rect.position.y, -1):
		points.append(Vector2i(rect.end.x, z))
	for x in range(rect.end.x, rect.position.x, -1):
		points.append(Vector2i(x, rect.position.y))
	for z in range(rect.position.y, rect.end.y):
		points.append(Vector2i(rect.position.x, z))
	return points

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
