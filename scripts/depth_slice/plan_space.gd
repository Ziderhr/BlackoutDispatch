extends RefCounted
## Applies a calibrated plan to world transform. Values are in meters.

const EXTENT := Vector2(64.0, 50.0)

static func to_world(plan_point: Vector2, southwest: Vector3, east_yaw: float = 0.0) -> Vector3:
	return southwest + Vector3(plan_point.x, 0.0, -plan_point.y).rotated(Vector3.UP, east_yaw)

static func to_plan(world_point: Vector3, southwest: Vector3, east_yaw: float = 0.0) -> Vector2:
	var local := (world_point - southwest).rotated(Vector3.UP, -east_yaw)
	return Vector2(local.x, -local.z)
