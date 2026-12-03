extends "res://scripts/bd048/z3_presentation.gd"

const UPDATED_ROOM := preload("res://assets/models/bd051/z3_visuals.glb")
const CONCRETE := preload("res://assets/materials/bd049/mat_concrete_034.tres")
const STEEL := preload("res://assets/materials/bd049/mat_metal_038.tres")
const TUBE_GLASS := preload("res://assets/materials/bd049/mounted_fluorescent_lights_glass.tres")

var _fixture_glass: StandardMaterial3D
var _tape_indicator: Node3D

func _room_model() -> PackedScene:
	return UPDATED_ROOM

func mount(shell: Node3D, level: Node3D) -> void:
	super.mount(shell, level)
	for door in ["GeneratorDoor", "TunnelControlDoor"]:
		level.get_node(door + "/Hinge/BD047Leaf").material_override = STEEL
	var panel_shape := level.get_node("B02Auxiliary/Collision") as CollisionShape3D
	panel_shape.position.z = 0.26

func _finish_shell(shell: Node3D) -> void:
	super._finish_shell(shell)
	for mesh: MeshInstance3D in shell.get_node("Visuals").get_children():
		if mesh.name != "Floor":
			mesh.material_override = CONCRETE
	var cabinet := shell.get_node("Collision/Filing") as CollisionShape3D
	var bounds := BoxShape3D.new()
	bounds.size = Vector3(2.32, 1.45, 0.75)
	cabinet.shape = bounds
	cabinet.position.x = 2.91

func _ready() -> void:
	super._ready()
	_fixture_glass = TUBE_GLASS.duplicate() as StandardMaterial3D
	for index in range(1, 5):
		_mesh("Fluo_Tube_%d" % index).hide()
		var fixture := room.find_child("FluoFixture_%d" % index, true, false) as Node3D
		for mesh: MeshInstance3D in fixture.find_children("*", "MeshInstance3D", true, false):
			for surface in mesh.mesh.get_surface_count():
				if mesh.get_active_material(surface).resource_path == TUBE_GLASS.resource_path:
					mesh.set_surface_override_material(surface, _fixture_glass)
	_tape_indicator = _lamp(self, Vector3(-4.0, 0.90, 3.42), Color("#d19449"), 0.28, 0.38)
	_tape_indicator.hide()

func refresh(live := false) -> void:
	super.refresh(live)
	_fixture_glass.emission_energy_multiplier = 2.0 if _powered else 0.0

func _animate_recorder(_delta: float) -> void:
	_tape_indicator.show()

func _process(delta: float) -> void:
	super._process(delta)
	if not is_processing():
		_tape_indicator.hide()

func play_tape(track: AudioStream) -> void:
	super.play_tape(track)
	_tape_indicator.hide()
