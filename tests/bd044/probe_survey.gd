extends SceneTree

const SCENE := "res://scenes/depth_slice/depth.tscn"
const PLAN := preload("res://scripts/depth_slice/plan_space.gd")
const PLAN_ORIGIN := Vector3(-32, 0, 25)
const ENDPOINT_TOLERANCE := 0.20

var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _wait_physics(count: int = 8) -> void:
	for step in count:
		await physics_frame
		await process_frame

func _xyz(value: Vector3) -> Array:
	return [snappedf(value.x, 0.001), snappedf(value.y, 0.001), snappedf(value.z, 0.001)]

func _locate(point: Vector3) -> Dictionary:
	var plan := PLAN.to_plan(point, PLAN_ORIGIN)
	return {"xyz_m": _xyz(point), "uv_m_provisional": [snappedf(plan.x, 0.001), snappedf(plan.y, 0.001)]}

func _path(map: RID, from: Vector3, to: Vector3, expected: bool, id: String) -> Dictionary:
	var route := NavigationServer3D.map_get_path(map, from, to, true, 1)
	var length := 0.0
	for i in range(1, route.size()):
		length += route[i - 1].distance_to(route[i])
	var start_error := -1.0 if route.is_empty() else route[0].distance_to(from)
	var end_error := -1.0 if route.is_empty() else route[-1].distance_to(to)
	var exact := not route.is_empty() and start_error < ENDPOINT_TOLERANCE and end_error < ENDPOINT_TOLERANCE
	var ok := exact == expected
	if not ok:
		failures += 1
	print("PASS: " if ok else "FAIL: ", id, " exact=", exact, " end_error_m=", snappedf(end_error, 0.001))
	return {"exact": exact, "expected": expected, "start_error_m": snappedf(start_error, 0.001),
		"end_error_m": snappedf(end_error, 0.001), "length_m": snappedf(length, 0.001),
		"points_xyz_m": Array(route).map(_xyz)}

func _boxes(container: Node) -> Dictionary:
	var result := {}
	for node: Node in container.get_children():
		if node is CSGBox3D and node.use_collision:
			result[str(node.name)] = {"center_xyz_m": _xyz(node.global_position), "size_local_m": _xyz(node.size),
				"yaw_deg": snappedf(rad_to_deg(node.global_rotation.y), 0.001)}
	return result

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		push_error("Indica la ruta JSON de salida tras --")
		quit(2)
		return
	var result_file := FileAccess.open(args[0], FileAccess.WRITE)
	if result_file == null:
		push_error("No se pudo abrir el inventario de planta")
		quit(2)
		return
	Engine.max_fps = 90
	var service := root.get_node("DepthCampaign")
	change_scene_to_file(SCENE)
	await scene_changed
	service.new_campaign()
	await service.chapter_started
	await _wait_physics(12)
	var world := current_scene
	var level := world.get_node("LevelGreybox") as Node3D
	var relay := world.get_node("Entity") as Entity
	var nav := relay.navigation_agent.get_navigation_map()
	var floor_mesh := world.get_node("Floor") as CSGBox3D
	var region := level.get_node("NavigationRegion3D")
	var result := {
		"engine": Engine.get_version_info().string,
		"scene": SCENE,
		"provisional_datum_xyz_m": _xyz(PLAN_ORIGIN),
		"floor": {"center_xyz_m": _xyz(floor_mesh.global_position), "size_m": _xyz(floor_mesh.size)},
		"anchors": {}, "checkpoints": {}, "links": {}, "navigation_rects_xz": [], "routes": {},
		"geometry_boxes": _boxes(level.get_node("Geometry")), "prop_boxes": _boxes(level.get_node("Props")),
	}
	for key in ["MainEntranceDoor", "ArchiveRecord", "FieldMap", "BreakerHallway", "RadioRecord", "B02Auxiliary",
			"IncidentRecord", "GeneratorDoor", "GeneratorRecord", "Breaker", "SliceGate", "ExitSeal", "ExtractionZone"]:
		var node := level.get_node(key) as Node3D
		result.anchors[key] = _locate(node.global_position)
	for key in ["ServiceNavigationLink", "ExitNavigationLink"]:
		var link := level.get_node(key) as NavigationLink3D
		result.links[key] = {"start": _locate(link.to_global(link.start_position)),
			"end": _locate(link.to_global(link.end_position)), "initially_enabled": link.enabled}
	for waypoint: Node3D in level.get_node("Geometry").find_children("Waypoint*", "Marker3D", false, false):
		result.anchors[str(waypoint.name)] = _locate(waypoint.global_position)
	var definition := load("res://scenes/depth_slice/depth.tres") as CampaignChapterDefinition
	for key in definition.checkpoints:
		result.checkpoints[key] = _locate(definition.checkpoints[key])
	for rect: Rect2 in region.layout_rects:
		result.navigation_rects_xz.append([rect.position.x, rect.position.y, rect.size.x, rect.size.y])
	var entry := Vector3(-2, 0, 14)
	var reception := Vector3(-2.2, 0, 1.7)
	var corridor_a := Vector3(0, 0, -7.55)
	var aux := Vector3(-8.5, 0, -8.55)
	var corridor_b := Vector3(5.13, 0, -11.75)
	var generators := Vector3(5.13, 0, -16.36)
	var cabin := Vector3(8.5, 0, 1.0)
	var incident := Vector3(7.35, 0, -11.65)
	var exit := Vector3(14.15, 0, -11.70)
	var legs := {
		"z0_to_z1": [entry, reception],
		"z1_to_a": [reception, corridor_a],
		"a_to_aux": [corridor_a, aux],
		"aux_to_a": [aux, corridor_a],
		"a_to_b": [corridor_a, corridor_b],
		"b_to_generators": [corridor_b, generators],
		"generators_to_b": [generators, corridor_b],
		"reception_to_cabin": [reception, cabin],
		"cabin_to_reception": [cabin, reception],
		"b_to_incident": [corridor_b, incident]
	}
	for id in legs:
		result.routes[id] = _path(nav, legs[id][0], legs[id][1], true, id)
	result.routes["b_to_exit_locked"] = _path(nav, corridor_b, exit, false, "b_to_exit_locked")
	# Isolate the gate geometry while the route regression exercises mission progression.
	world._gate.unlocked = true
	world._gate._apply_state(true, 0)
	await create_timer(0.8).timeout
	await _wait_physics()
	result.routes["b_to_exit_open"] = _path(nav, corridor_b, exit, true, "b_to_exit_open")
	world._gate.unlocked = false
	world._gate._apply_state(false, 0)
	await create_timer(1.2).timeout
	await _wait_physics()
	result.routes["b_to_exit_resealed"] = _path(nav, corridor_b, exit, false, "b_to_exit_resealed")
	result.routes["cabin_to_exit_resealed"] = _path(nav, cabin, exit, false, "cabin_to_exit_resealed")
	result.routes["aux_to_exit_resealed"] = _path(nav, aux, exit, false, "aux_to_exit_resealed")
	result["failures"] = failures
	result_file.store_string(JSON.stringify(result, "  ") + "\n")
	result_file.close()
	world.prepare_campaign_unload()
	await AudioDirector.wait_for_playback_release(self)
	unload_current_scene()
	await process_frame
	await AudioDirector.wait_for_playback_release(self)
	print("BD044_SURVEY_RESULT checks=", result.routes.size(), " failures=", failures)
	quit(1 if failures else 0)
