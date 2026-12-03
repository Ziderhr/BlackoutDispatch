extends StaticBody3D
## Motion shifts the art mount. The gameplay collider remains at the threshold.

const TRAVEL := 2.85
const DURATION := 0.34

var _desired_open := false
var _motion: Tween
@onready var _visual: Node3D = $Visual
@onready var _collision: CollisionShape3D = $Collision
@onready var _closed_height := _visual.position.y

func present(open: bool, animate: bool) -> void:
	if animate and open == _desired_open:
		return
	_desired_open = open
	if _motion and _motion.is_valid():
		_motion.kill()
		_motion = null
	var height := _closed_height + (TRAVEL if open else 0.0)
	if not animate:
		_visual.position.y = height
		_collision.set_deferred("disabled", open)
		return
	if not open:
		_collision.set_deferred("disabled", false)
	_motion = create_tween().set_trans(Tween.TRANS_SINE)
	_motion.tween_property(_visual, "position:y", height, DURATION)
	if open:
		_motion.tween_callback(_collision.set_deferred.bind("disabled", true))
