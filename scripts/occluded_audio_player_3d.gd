extends AudioStreamPlayer3D
class_name OccludedAudioPlayer3D

const SAMPLE_INTERVAL := 0.12

@export var wall_cutoff_hz := 1100.0
@export var wall_drop_db := 4.0

@onready var _base_volume_db := volume_db
@onready var _open_cutoff_hz := attenuation_filter_cutoff_hz
@onready var _emitter_body := get_parent() as CollisionObject3D

var _sample_time := 0.0
var _occlusion := 0.0

func _ready() -> void:
	set_physics_process(false)
	finished.connect(_on_finished)

func _exit_tree() -> void:
	stop_occluded()

func play_occluded() -> void:
	_sample_time = 0.0
	_occlusion = _sample_occlusion()
	_apply_occlusion()
	play()
	set_physics_process(true)

func stop_occluded() -> void:
	stop()
	set_physics_process(false)

func _on_finished() -> void:
	set_physics_process(false)

func _physics_process(delta: float) -> void:
	if not playing:
		set_physics_process(false)
		return
	_sample_time += delta
	if _sample_time >= SAMPLE_INTERVAL:
		_sample_time -= SAMPLE_INTERVAL
		_occlusion = _sample_occlusion()
	_apply_occlusion()

func _sample_occlusion() -> float:
	var exclusions: Array[RID] = []
	if _emitter_body:
		exclusions.append(_emitter_body.get_rid())
	return AudioOcclusion.compute_occlusion(
		get_world_3d().direct_space_state, global_position,
		get_viewport().get_camera_3d(), exclusions
	)

func _apply_occlusion() -> void:
	AudioOcclusion.apply_occlusion_to_player(
		self, _base_volume_db, _occlusion, _open_cutoff_hz, wall_cutoff_hz, wall_drop_db
	)
