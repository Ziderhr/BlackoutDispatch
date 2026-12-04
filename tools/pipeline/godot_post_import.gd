@tool
extends EditorScenePostImport
## Post-importador reutilizable BD-033 / BD-036 para Godot 4.7.2 Forward+.
## - Reasigna materiales por nombre a los StandardMaterial3D compartidos (.tres)
##   evitando duplicar texturas en cada GLB importado.
## - Configura LOOP_LINEAR en animaciones ciclicas canonicas.

const SHARED_MAT_DIRS := ["res://assets/materials/bd036/", "res://assets/materials/bd047/", "res://assets/materials/bd049/", "res://assets/materials/bd053/", "res://assets/materials/bd058/"]
const CYCLIC_ANIMS := ["Idle", "Walk", "Investigate", "Chase", "Retreat"]

var _mat_cache: Dictionary = {}

func _post_import(scene: Node) -> Object:
	_mat_cache.clear()
	_process_node(scene)
	return scene

func _process_node(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for s in range(mi.mesh.get_surface_count()):
				var src_mat := mi.mesh.surface_get_material(s)
				var mat_name := ""
				if src_mat != null:
					mat_name = src_mat.resource_name
				var shared := _resolve_shared_material(mat_name)
				if shared != null:
					mi.mesh.surface_set_material(s, shared)
	elif node is AnimationPlayer:
		var ap := node as AnimationPlayer
		for anim_name in CYCLIC_ANIMS:
			if ap.has_animation(anim_name):
				ap.get_animation(anim_name).loop_mode = Animation.LOOP_LINEAR

	for child in node.get_children():
		_process_node(child)

func _resolve_shared_material(mat_name: String) -> Material:
	if mat_name.is_empty():
		return null
	var clean := mat_name.strip_edges()
	# Blender puede agregar sufijos .001 al duplicar materiales en escena
	var dot_idx := clean.rfind(".")
	if dot_idx > 0 and clean.substr(dot_idx + 1).is_valid_int():
		clean = clean.substr(0, dot_idx)

	if _mat_cache.has(clean):
		return _mat_cache[clean]

	for dir_path in SHARED_MAT_DIRS:
		var tres_path := "%s%s.tres" % [dir_path, clean]
		if ResourceLoader.exists(tres_path):
			var loaded := ResourceLoader.load(tres_path) as Material
			_mat_cache[clean] = loaded
			return loaded
	return null
