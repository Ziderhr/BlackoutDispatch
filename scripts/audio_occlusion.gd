extends RefCounted
class_name AudioOcclusion
## Utilidad ligera compartida de oclusión acústica 3D sin modificar colisiones de IA ni navegación.

const WALL_LAYER_MASK := 1

static func compute_occlusion(
	space_state: PhysicsDirectSpaceState3D,
	emitter_pos: Vector3,
	listener_cam: Camera3D,
	exclude_rids: Array[RID] = []
) -> float:
	if space_state == null or listener_cam == null or not listener_cam.is_inside_tree():
		return 0.0
	var listener_pos := listener_cam.global_position
	if emitter_pos.distance_squared_to(listener_pos) < 0.25:
		return 0.0
	var excl := exclude_rids.duplicate()
	var cam_parent := listener_cam.get_parent()
	if cam_parent and cam_parent.get_parent() is CollisionObject3D:
		excl.append((cam_parent.get_parent() as CollisionObject3D).get_rid())
	var query := PhysicsRayQueryParameters3D.create(emitter_pos, listener_pos, WALL_LAYER_MASK, excl)
	query.collide_with_areas = false
	query.collide_with_bodies = true
	# Characters are not walls. Continue through their bodies so a
	# character in front of a wall does not erase the wall's occlusion.
	var hit := space_state.intersect_ray(query)
	while hit.get("collider") is CharacterBody3D:
		excl.append(hit["rid"])
		query.exclude = excl
		hit = space_state.intersect_ray(query)
	return 0.0 if hit.is_empty() else 1.0

static func apply_occlusion_to_player(
	player: AudioStreamPlayer3D,
	base_volume_db: float,
	occlusion: float,
	open_cutoff_hz: float = 4200.0,
	occluded_cutoff_hz: float = 1050.0,
	occluded_drop_db: float = 4.5
) -> void:
	if player == null:
		return
	var t := clampf(occlusion, 0.0, 1.0)
	player.volume_db = base_volume_db - occluded_drop_db * t
	player.attenuation_filter_cutoff_hz = lerpf(open_cutoff_hz, occluded_cutoff_hz, t)
