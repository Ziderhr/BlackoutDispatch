extends "res://scripts/bd048/grid_integrated.gd"

const UPDATED_Z3 := preload("res://scripts/bd051/z3.gd")

func _make_z3() -> Node3D:
	return UPDATED_Z3.new()

func _on_checkpoint_entered(body: Node3D, checkpoint_id: String) -> void:
	if checkpoint_id == "powered" and not $GameManager.extraction_enabled:
		return
	super._on_checkpoint_entered(body, checkpoint_id)
