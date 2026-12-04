extends Node3D
## Presentación arquitectónica de alta fidelidad BD-058 para Z0 (Entrada y Recepción).
## Reemplaza únicamente visuales manteniendo 100% intactos colisionadores, navegación,
## puertas interactivas y estados dinámicos de apagón / energía restablecida.

const Z0_MODEL := preload("res://assets/models/bd058/z0_visuals.glb")
const FLUO_BASE_MAT := preload("res://assets/materials/bd058/mat_z0_fluo_tube.tres")

var visual_root: Node3D
var _greybox_meshes: Array[MeshInstance3D] = []
var _door_skins: Array[Node3D] = []
var _old_door_panels: Array[MeshInstance3D] = []
var _record_proxies: Array[Node3D] = []

var _emergency_lights: Node3D
var _powered_lights: Node3D
var _tube_mat: StandardMaterial3D
var _powered := false
var _flicker_tween: Tween


func mount(z0_module: Node3D, level: Node3D) -> void:
	position = z0_module.position
	_greybox_meshes.clear()
	_door_skins.clear()
	_old_door_panels.clear()
	_record_proxies.clear()

	var visuals := z0_module.get_node_or_null("Visuals")
	if visuals:
		for ch in visuals.get_children():
			if ch is MeshInstance3D:
				_greybox_meshes.append(ch as MeshInstance3D)

	visual_root = Z0_MODEL.instantiate() as Node3D
	visual_root.name = "Z0_BD058_Visuals"
	add_child(visual_root)

	# Añadir colisionadores perimetrales del mobiliario Oeste dentro de franja <= 0.56 m
	# (sin tocar pasillos centrales, puertas ni anchura navegable de 2.80 m)
	var col_body := z0_module.get_node_or_null("Collision") as StaticBody3D
	if col_body:
		for spec in [
			["WestCabinetsCol", Vector3(0.34, 0.68, -1.70), Vector3(0.60, 1.36, 1.35)],
			["WestRackCol", Vector3(0.36, 0.90, -5.60), Vector3(0.60, 1.80, 1.25)],
			["NWToolCartCol", Vector3(0.72, 0.48, -8.38), Vector3(1.10, 0.96, 0.68)],
		]:
			if col_body.get_node_or_null(spec[0]) == null:
				var cs := CollisionShape3D.new()
				cs.name = spec[0]
				var bx := BoxShape3D.new()
				bx.size = spec[2]
				cs.shape = bx
				cs.position = spec[1]
				col_body.add_child(cs)

	# Enlazar hojas blindadas a las puertas reales preservando Collision/Hinge/Controls/Audio
	if level:
		var main_door := level.get_node_or_null("MainEntranceDoor") as Node3D
		if main_door:
			_install_door("Door_South_Leaf", main_door, 0.0)
		var east_door := level.get_node_or_null("TunnelReceptionDoor") as Node3D
		if east_door:
			_install_door("Door_East_Leaf", east_door, 0.0)
		var rec := level.get_node_or_null("ArchiveRecord") as Node3D
		if rec:
			for ch in rec.get_children():
				if ch is MeshInstance3D or ch is Light3D:
					_record_proxies.append(ch as Node3D)

	_setup_lighting()
	set_greybox_compare(false)
	set_power_restored(false, false)


func _install_door(leaf_name: String, door_node: Node3D, yaw_offset: float) -> void:
	var leaf_mesh_node := visual_root.find_child(leaf_name, true, false) as MeshInstance3D
	if leaf_mesh_node == null:
		return
	var hinge := door_node.get_node_or_null("Hinge") as Node3D
	if hinge == null:
		return
	var old_panel := hinge.get_node_or_null("Panel") as MeshInstance3D
	if old_panel:
		_old_door_panels.append(old_panel)

	var skin_root := Node3D.new()
	skin_root.name = "BD058_DoorSkin"
	skin_root.position = Vector3(0.80, 0.0, 0.0)
	skin_root.rotation.y = yaw_offset

	var leaf_copy := MeshInstance3D.new()
	leaf_copy.mesh = leaf_mesh_node.mesh
	skin_root.add_child(leaf_copy)

	var glass_node := visual_root.find_child(leaf_name + "_Glass", true, false) as MeshInstance3D
	if glass_node:
		var gl_copy := MeshInstance3D.new()
		gl_copy.mesh = glass_node.mesh
		skin_root.add_child(gl_copy)
		glass_node.visible = false

	hinge.add_child(skin_root)
	leaf_mesh_node.visible = false
	_door_skins.append(skin_root)


func _setup_lighting() -> void:
	_tube_mat = FLUO_BASE_MAT.duplicate() as StandardMaterial3D
	for i in range(1, 5):
		var tm := visual_root.find_child("Fluo_Tube_%d" % i, true, false) as MeshInstance3D
		if tm:
			tm.material_override = _tube_mat
		# Sobreescribir también el vidrio emisivo interno del modelo CC0 mounted_fluorescent_lights
		for fx_child in visual_root.get_children():
			if fx_child.name.begins_with("FluoFixture_%d" % i) and fx_child is MeshInstance3D:
				var fmi := fx_child as MeshInstance3D
				if fmi.mesh:
					for si in range(fmi.mesh.get_surface_count()):
						var mat := fmi.get_active_material(si)
						if mat and ("glass" in mat.resource_name.to_lower() or "glass" in mat.resource_path.to_lower()):
							fmi.set_surface_override_material(si, _tube_mat)

	_emergency_lights = Node3D.new()
	_emergency_lights.name = "Z0_EmergencyLights"
	add_child(_emergency_lights)

	# Balizas de respaldo ámbar tenue en puntos arquitectónicos clave (sin lavar oscuridad ni simular luz horneada)
	_add_omni(_emergency_lights, Vector3(4.55, 2.50, -8.62), Color("#d98a2b"), 0.55, 5.2, false)
	_add_omni(_emergency_lights, Vector3(7.45, 2.50, -8.62), Color("#d98a2b"), 0.55, 5.2, false)
	_add_omni(_emergency_lights, Vector3(4.76, 2.50, -0.36), Color("#d98a2b"), 0.48, 4.6, false)
	_add_omni(_emergency_lights, Vector3(11.66, 2.50, -2.78), Color("#d98a2b"), 0.48, 4.6, false)
	# Foco corto sobre mostrador de ArchiveRecord y guía tenue sobre plano de campo
	_add_omni(_emergency_lights, Vector3(2.28, 1.32, -3.28), Color("#e6a250"), 0.54, 3.0, false)
	_add_omni(_emergency_lights, Vector3(10.40, 1.56, -8.68), Color("#80bfa6"), 0.28, 2.2, false)

	_powered_lights = Node3D.new()
	_powered_lights.name = "Z0_PoweredFluorescents"
	add_child(_powered_lights)
	for pos in [
		Vector3(3.20, 3.22, -2.60),
		Vector3(8.80, 3.22, -2.60),
		Vector3(3.20, 3.22, -6.40),
		Vector3(8.80, 3.22, -6.40),
	]:
		var l := _add_omni(_powered_lights, pos, Color("#cde6ee"), 2.15, 7.6, pos.x < 5.0 and pos.z < -5.0)
		l.shadow_bias = 0.04


func _add_omni(parent: Node3D, pos: Vector3, col: Color, energy: float, rng: float, shadows: bool) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng
	l.shadow_enabled = shadows
	parent.add_child(l)
	return l


func set_greybox_compare(show_old: bool) -> void:
	if visual_root:
		visual_root.visible = not show_old
	for gm in _greybox_meshes:
		gm.visible = show_old
	for op in _old_door_panels:
		op.visible = show_old
	for ds in _door_skins:
		ds.visible = not show_old
	for rp in _record_proxies:
		rp.visible = show_old


func set_power_restored(powered: bool, animate_flicker := true) -> void:
	if _flicker_tween:
		_flicker_tween.kill()
		_flicker_tween = null
	_powered = powered
	if powered and animate_flicker:
		_tube_mat.emission_energy_multiplier = 0.0
		_powered_lights.visible = false
		_flicker_tween = create_tween()
		_flicker_tween.tween_callback(func() -> void:
			_tube_mat.emission_energy_multiplier = 1.8
			_powered_lights.visible = true
		).set_delay(0.06)
		_flicker_tween.tween_callback(func() -> void:
			_tube_mat.emission_energy_multiplier = 0.2
			_powered_lights.visible = false
		).set_delay(0.06)
		_flicker_tween.tween_callback(func() -> void:
			_tube_mat.emission_energy_multiplier = 2.2
			_powered_lights.visible = true
		).set_delay(0.08)
	else:
		_tube_mat.emission_energy_multiplier = 2.2 if powered else 0.0
		_powered_lights.visible = powered
	for child in _emergency_lights.get_children():
		if child is OmniLight3D:
			var l := child as OmniLight3D
			if not l.has_meta("base_e"):
				l.set_meta("base_e", l.light_energy)
			l.light_energy = float(l.get_meta("base_e")) * (0.45 if powered else 1.0)
