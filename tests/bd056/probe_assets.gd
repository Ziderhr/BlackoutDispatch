extends "res://tests/bd055/probe_ui.gd"

const MOUNTS := preload("res://tests/bd052/probe_intro.gd").ART_SLOTS
const LAYOUT := preload("res://scenes/bd051/intro_layout.tscn")
const BANK := preload("res://scenes/bd052/sound_bank.tres")

func _settings() -> void:
	await super._settings()
	_check_mounts()
	var menu := current_scene.get_node("UI/MainMenu")
	_check(menu.get_node("Backdrop").texture.resource_path.ends_with("erebus_superficie.jpg"),
		"fondo de Erebus conectado al contrato visual del menú")
	menu.settings_btn.pressed.emit()
	var settings := menu.settings_menu as Control
	settings._tabs.current_tab = 1
	var preview := settings.find_child("AudioPreview", true, false)
	var player := preview._player as AudioStreamPlayer
	_check(preview._source.selected == 0 and player.stream == null and not player.playing,
		"escucha experimental desactivada al abrir Ajustes")
	preview._source.select(1)
	preview._play.pressed.emit()
	_check(player.stream.resource_path.ends_with("SFX_Door_Metal_Open_V3_SyncPreview.wav")
		and player.bus == &"DoorSFX", "selección B carga su muestra aislada en el bus existente")
	settings.hide()
	_check(player.stream == null and not player.playing and preview._source.selected == 0,
		"salir detiene la muestra y restaura la selección Original")
	_check(BANK.effects[&"reception.gate"].resource_path.ends_with("bd024/props/SFX_Door_Metal_Open.wav"),
		"la campaña conserva su banco original incluso al reproducir B")

func _check_mounts() -> void:
	var layout := LAYOUT.instantiate()
	for path: String in MOUNTS:
		var node := layout.get_node(path)
		var meshes := node.find_children("*", "MeshInstance3D", true, false)
		var bodies := node.find_children("*", "CollisionObject3D", true, false)
		_check(not meshes.is_empty() and bodies.is_empty() and node.get_node("Mesh").scene_file_path.begins_with("res://assets/models/bd053/"),
			"malla BD-053 y contrato sin cuerpos en " + path)
	var glasses := layout.get_node("Approach/Follow/Cabin/Visuals").find_children("*", "MeshInstance3D", true, false)
	var windshield := false
	for part: MeshInstance3D in glasses:
		for surface in part.mesh.get_surface_count():
			var material := part.get_active_material(surface)
			if material is ShaderMaterial and material.shader.resource_path.ends_with("bd053_windshield_rain.gdshader"):
				windshield = true
	_check(windshield, "material de lluvia conectado al parabrisas GLB")
	layout.free()
