extends Node3D
## BD-058 — Escena jugable independiente de Z0 (Entrada y Recepción Subterránea).
## Usa Player real (`scenes/player.tscn`), puertas reales, interactivos reales,
## alternancia dinámica Apagón <-> Energía Restablecida (`T`), comparativa
## BD-056 vs BD-058 (`P`) y modo automatizado de capturas + benchmark 1080p Forward+.

const PLAYER_SCENE := preload("res://scenes/player.tscn")
const Z0_SCENE := preload("res://scenes/bd046/modules/z0.tscn")
const Z0Z1_SCENE := preload("res://scenes/bd046/modules/z0z1.tscn")
const Z5NE_SCENE := preload("res://scenes/bd046/modules/z5ne.tscn")
const DOOR_SCENE := preload("res://scenes/interactables/door.tscn")
const STATION_SCRIPT := preload("res://scripts/depth_slice/station.gd")
const Z0_PRESENTATION := preload("res://scripts/bd058/z0_presentation.gd")
const CONTROL := preload("res://scripts/bd046/portal_control.gd")

var _player: CharacterBody3D
var _z0: Node3D
var _z0_pres: Node3D
var _world_env: WorldEnvironment
var _hud_note: Label
var _powered := false
var _greybox := false
var _main_door: Door
var _tunnel_door: Door
var _map_overlay: ColorRect


func _enter_tree() -> void:
	add_to_group("campaign_chapters")


func _ready() -> void:
	_setup_environment()
	_build_z0_modules_and_doors()
	_spawn_real_player()
	_setup_overlay_hud()

	var args := OS.get_cmdline_user_args()
	if "--audit-and-bench" in args:
		call_deferred("_run_audit_and_benchmark")


func _setup_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.020, 0.024, 0.030, 1.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.09, 0.12, 0.14)
	env.ambient_light_energy = 0.22
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.ssr_enabled = true
	env.ssr_max_steps = 48
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.015
	env.volumetric_fog_albedo = Color(0.32, 0.36, 0.40)

	_world_env = WorldEnvironment.new()
	_world_env.name = "WorldEnvironment"
	_world_env.environment = env
	add_child(_world_env)


func _build_z0_modules_and_doors() -> void:
	var mods := Node3D.new()
	mods.name = "SpatialModules"
	add_child(mods)

	_z0 = Z0_SCENE.instantiate() as Node3D
	mods.add_child(_z0)

	var z0z1 := Z0Z1_SCENE.instantiate() as Node3D
	mods.add_child(z0z1)
	var z5ne := Z5NE_SCENE.instantiate() as Node3D
	mods.add_child(z5ne)

	# Tapones oscuros al fondo de pasillos adyacentes para evitar ver el vacío al abrir puertas
	_add_stub_cap(Vector3(0.0, 1.8, -12.1), Vector3(3.2, 3.6, 0.25))
	_add_stub_cap(Vector3(10.5, 1.8, -20.0), Vector3(0.25, 3.6, 3.2))

	var level := Node3D.new()
	level.name = "Level"
	add_child(level)

	# Puerta Sur Z0 <-> Z1 (`MainEntranceDoor` en world (0, 0, -16))
	_main_door = _spawn_door(level, "MainEntranceDoor", Vector3(0.0, 0.0, -16.0), 0.0)
	# Puerta Este Z0 <-> Z5-NE (`TunnelReceptionDoor` en world (6, 0, -20))
	_tunnel_door = _spawn_door(level, "TunnelReceptionDoor", Vector3(6.0, 0.0, -20.0), PI * 0.5)

	# Registro narrativo ArchiveRecord sobre escritorio en (-3.5, 0.91, -19.7)
	var rec := preload("res://scenes/interactables/narrative_record.tscn").instantiate() as Interactable
	rec.name = "ArchiveRecord"
	rec.position = Vector3(-3.5, 0.91, -19.7)
	rec.set_collision_layer_value(1, true)
	rec.set_collision_layer_value(CONTROL.INTERACTION_LAYER, true)
	level.add_child(rec)

	# Estación FieldMap en norte de Z0 (`Z0/Anchors/FieldMap` -> world (4.4, 1.25, -24.9))
	var fmap := _make_map_station(Vector3(4.4, 1.25, -24.9))
	level.add_child(fmap)

	_z0_pres = Z0_PRESENTATION.new()
	_z0_pres.name = "Z0Presentation"
	add_child(_z0_pres)
	_z0_pres.mount(_z0, level)


func _add_stub_cap(pos: Vector3, sz: Vector3) -> void:
	var sb := StaticBody3D.new()
	sb.position = pos
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = sz
	cs.shape = bx
	sb.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.04, 0.05, 0.06)
	bm.material = m
	mi.mesh = bm
	sb.add_child(mi)
	add_child(sb)


func _spawn_door(parent: Node3D, dname: String, pos: Vector3, yaw: float) -> Door:
	var door := DOOR_SCENE.instantiate() as Door
	door.name = dname
	door.position = pos
	door.rotation.y = yaw
	var w := 1.60
	var hinge := door.get_node("Hinge") as Node3D
	hinge.position.x = -w * 0.5
	var panel := hinge.get_node("Panel") as Node3D
	panel.position = Vector3(w * 0.5, 1.40, 0.0)
	panel.scale = Vector3(w, 2.8 / 2.2, 1.0)
	var bx := BoxShape3D.new()
	bx.size = Vector3(w, 2.8, 0.08)
	var col := door.get_node("Collision") as CollisionShape3D
	col.shape = bx
	col.position.y = 1.40
	parent.add_child(door)
	# Controles de puerta en ambas caras
	for spec in [["NearControl", 0.39], ["FarControl", -0.39]]:
		var cname: String = spec[0]
		var side: float = spec[1]
		var p := CONTROL.new()
		p.name = cname
		p.position = Vector3(0.93, 1.14, side)
		p.collision_layer = 0
		p.collision_mask = 0
		p.set_collision_layer_value(CONTROL.INTERACTION_LAYER, true)
		var cs := CollisionShape3D.new()
		var cbx := BoxShape3D.new()
		cbx.size = Vector3(0.20, 0.24, 0.10)
		cs.shape = cbx
		p.add_child(cs)
		var mi := MeshInstance3D.new()
		var mbm := BoxMesh.new()
		mbm.size = cbx.size
		var mm := StandardMaterial3D.new()
		mm.albedo_color = Color("#344442")
		mbm.material = mm
		mi.mesh = mbm
		p.add_child(mi)
		var led := MeshInstance3D.new()
		var lbm := BoxMesh.new()
		lbm.size = Vector3(0.09, 0.03, 0.01)
		var lm := StandardMaterial3D.new()
		lm.albedo_color = Color("#d98a2b")
		lm.emission_enabled = true
		lm.emission = Color("#d98a2b")
		lbm.material = lm
		led.mesh = lbm
		led.position = Vector3(0, 0.025, signf(side) * 0.052)
		p.add_child(led)
		door.add_child(p)
	return door


func _make_map_station(pos: Vector3) -> Interactable:
	var st := STATION_SCRIPT.new()
	st.kind = STATION_SCRIPT.Kind.MAP
	st.name = "FieldMap"
	st.position = pos
	st.set_collision_layer_value(CONTROL.INTERACTION_LAYER, true)
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(0.78, 0.58, 0.12)
	cs.shape = bx
	st.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = bx.size
	var m := StandardMaterial3D.new()
	m.albedo_color = Color("#243331")
	m.roughness = 0.55
	bm.material = m
	mi.mesh = bm
	st.add_child(mi)
	for i in range(4):
		var bar := MeshInstance3D.new()
		var bbm := BoxMesh.new()
		bbm.size = Vector3(0.11, 0.04, 0.025)
		var bm_m := StandardMaterial3D.new()
		bm_m.albedo_color = Color("#7db8a5")
		bm_m.emission_enabled = true
		bm_m.emission = Color("#4d917c")
		bm_m.emission_energy_multiplier = 0.45
		bbm.material = bm_m
		bar.mesh = bbm
		bar.position = Vector3(-0.19 + 0.11 * i, cos(i * 1.8) * 0.09, 0.068)
		st.add_child(bar)
	var snd := AudioStreamPlayer3D.new()
	snd.name = "Sound"
	st.add_child(snd)
	return st


func _spawn_real_player() -> void:
	_player = PLAYER_SCENE.instantiate() as CharacterBody3D
	var sync := _player.get_node_or_null("MultiplayerSynchronizer")
	if sync:
		_player.remove_child(sync)
		sync.free()
	_player.name = "1"
	var entry := _z0.get_node("Anchors/Entry") as Marker3D
	_player.campaign_spawn = _z0.position + entry.position
	_player.position = _player.campaign_spawn
	_player.show_intro = false
	add_child(_player)
	_player.enable_crouch()
	_player.rotation.y = PI
	_player.camera.make_current()
	_player.interact_ray.set_collision_mask_value(CONTROL.INTERACTION_LAYER, true)
	_player.flashlight.visible = true
	if _player.objective_label:
		_player.objective_label.text = "BD-058 Z0 | Sector de Llegada Subterránea"
	if _player.extraction_status_label:
		_player.extraction_status_label.text = "ESTADO: APAGÓN (EMERGENCIA)"


func _setup_overlay_hud() -> void:
	var cl := CanvasLayer.new()
	cl.layer = 8
	add_child(cl)
	var pan := PanelContainer.new()
	pan.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	pan.position = Vector2(18, -56)
	pan.offset_left = 18
	pan.offset_bottom = -16
	pan.offset_top = -54
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.07, 0.08, 0.86)
	sb.border_color = Color(0.85, 0.54, 0.17, 0.90)
	sb.set_border_width_all(1)
	sb.set_content_margin_all(10)
	pan.add_theme_stylebox_override("panel", sb)
	cl.add_child(pan)

	_hud_note = Label.new()
	_hud_note.add_theme_font_size_override("font_size", 15)
	_hud_note.add_theme_color_override("font_color", Color(0.92, 0.95, 0.96))
	_hud_note.text = "BD-058 Z0 (JUGABLE) | [WASD] Mover · [F] Linterna · [E] Puertas/Objetos · [T] Apagón/Energía · [P] Antes/Después"
	pan.add_child(_hud_note)

	_map_overlay = ColorRect.new()
	_map_overlay.color = Color(0.04, 0.08, 0.08, 0.88)
	_map_overlay.size = Vector2(360, 140)
	_map_overlay.position = Vector2(18, 92)
	_map_overlay.visible = false
	cl.add_child(_map_overlay)
	var ml := Label.new()
	ml.text = "PLANO DE CAMPO Z0 RECOGIDO\nRuta Sur: MainEntranceDoor -> Z1 (Hub)\nRuta Este: TunnelReceptionDoor -> Z5-NE"
	ml.position = Vector2(16, 18)
	ml.add_theme_color_override("font_color", Color(0.65, 0.92, 0.80))
	_map_overlay.add_child(ml)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_T:
			_powered = not _powered
			_z0_pres.set_power_restored(_powered, true)
			_apply_env_for_power(_powered)
			if _player.extraction_status_label:
				_player.extraction_status_label.text = "ESTADO: ENERGÍA RESTABLECIDA" if _powered else "ESTADO: APAGÓN (EMERGENCIA)"
		elif event.keycode == KEY_P:
			_greybox = not _greybox
			_z0_pres.set_greybox_compare(_greybox)
			_hud_note.text = ("VISTA COMPARATIVA: BD-056 GREYBOX ANTES" if _greybox else "BD-058 Z0 ALTA FIDELIDAD") + " | [T] Energía · [P] Comparar"


func _apply_env_for_power(powered: bool) -> void:
	var env := _world_env.environment
	env.ambient_light_energy = 0.34 if powered else 0.22


# Hooks mínimos requeridos por Door / ArchiveRecord / FieldMap en ejecución independiente
func speak(key: String, _voice: AudioStream = null) -> void:
	_hud_note.text = "INTERACCIÓN Z0: %s (ArchiveRecord verificado)" % key

func read_map() -> void:
	_map_overlay.visible = not _map_overlay.visible
	_hud_note.text = "PLANO DE CAMPO Z0 (%s)" % ("ABIERTO" if _map_overlay.visible else "CERRADO")

func route_powered() -> bool:
	return _powered

func aux_channel() -> int:
	return 0

func exit_is_sealed() -> bool:
	return true


# =============================================================================
# MODO AUTOMATIZADO: CAPTURAS REALES DESDE CÁMARA DEL JUGADOR + BENCHMARK 1080P
# =============================================================================
func _capture_view(dir: String, fname: String, pos: Vector3, yaw_deg: float, pitch_deg: float, greybox: bool, powered: bool, flashlight_on: bool, note: String) -> void:
	_z0_pres.set_greybox_compare(greybox)
	_z0_pres.set_power_restored(powered, false)
	_apply_env_for_power(powered)
	_player.position = pos
	_player.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	_player.head.position.y = 1.62
	_player.head.rotation_degrees = Vector3(pitch_deg, 0.0, 0.0)
	_player.flashlight.visible = flashlight_on
	_hud_note.text = note
	for _i in range(6):
		await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	img.save_png(dir.path_join(fname))
	print("BD058_CAPTURED=", fname)


func _run_audit_and_benchmark() -> void:
	# Forzar resolución real 1920x1080 en ventana para benchmark/capturas (sin recorte del WM)
	get_window().mode = Window.MODE_FULLSCREEN
	get_window().size = Vector2i(1920, 1080)
	# Evitar que gravedad o física desplace al jugador mientras se fijan poses reales de inspección
	_player.set_physics_process(false)
	_player.locomotion_locked = true
	if _player.hud:
		_player.hud.visible = true

	var cap_dir := ProjectSettings.globalize_path("res://samples/bd058_z0_architecture/captures")
	DirAccess.make_dir_recursive_absolute(cap_dir)
	for _w in range(4):
		await get_tree().process_frame

	# 4 ángulos reales de cámara del jugador (Ojo 1.62m, FOV 75°):
	# 1. Entrada / Compuerta Norte EGS / Suelo húmedo
	await _capture_view(cap_dir, "before_01_entrada_norte.png", Vector3(-1.2, 0.0, -18.5), 14.0, -4.0, true, false, true, "BD-056 ANTES | Z0 Vista hacia Entrada / Compuerta Norte (Apagón + Linterna)")
	await _capture_view(cap_dir, "after_01_blackout_entrada_norte.png", Vector3(-1.2, 0.0, -18.5), 14.0, -4.0, false, false, true, "BD-058 DESPUÉS | Z0 Compuerta Norte + Señalética EGS (Apagón + Linterna)")
	await _capture_view(cap_dir, "after_01_powered_entrada_norte.png", Vector3(-1.2, 0.0, -18.5), 14.0, -4.0, false, true, false, "BD-058 DESPUÉS | Z0 Compuerta Norte + Fluorescentes (Energía Restablecida)")

	# 2. Escritorio Recepción + ArchiveRecord + Narrativa EGS (mirando directo al mostrador desde -X/-Z)
	await _capture_view(cap_dir, "before_02_mostrador_narrativa.png", Vector3(-1.95, 0.0, -18.2), 54.0, -18.0, true, false, true, "BD-056 ANTES | Z0 Mostrador Recepción + ArchiveRecord")
	await _capture_view(cap_dir, "after_02_blackout_mostrador_narrativa.png", Vector3(-1.95, 0.0, -18.2), 54.0, -18.0, false, false, true, "BD-058 DESPUÉS | Z0 Recepción CC0 + ArchiveRecord + Credencial + Bitácora EGS")

	# 3. Panorámica hacia Puertas Z0->Z1 y Z0->Z5-NE + Bandejas y Tuberías
	await _capture_view(cap_dir, "before_03_portales_sur_este.png", Vector3(-2.6, 0.0, -23.0), -142.0, -2.0, true, false, true, "BD-056 ANTES | Z0 Portales MainEntranceDoor (Z1) y TunnelReceptionDoor (Z5-NE)")
	await _capture_view(cap_dir, "after_03_blackout_portales_sur_este.png", Vector3(-2.6, 0.0, -23.0), -142.0, -2.0, false, false, true, "BD-058 DESPUÉS | Z0 Puertas Blindadas + Tuberías + Bandejas (Apagón + Linterna)")
	await _capture_view(cap_dir, "after_03_powered_portales_sur_este.png", Vector3(-2.6, 0.0, -23.0), -142.0, -2.0, false, true, false, "BD-058 DESPUÉS | Z0 Puertas Blindadas + Fluorescentes (Energía Restablecida)")

	# 4. Plano de Campo (`FieldMap`), Estantería y Válvula
	await _capture_view(cap_dir, "after_04_plano_campo_muro_norte.png", Vector3(3.15, 0.0, -22.2), -24.0, -6.0, false, false, true, "BD-058.1 DESPUÉS | Plano de Campo Z0 + Conducto Despejado")

	# 4b. Lectura directa de rótulo Z5-NE desde cámara real del jugador
	await _capture_view(cap_dir, "after_06_z5ne_rotulo_legible.png", Vector3(1.8, 0.0, -20.0), -90.0, 12.0, false, true, false, "BD-058.1 DESPUÉS | Rótulo Z5-NE Libre de Viga y Bandeja")

	# Verificar apertura real de MainEntranceDoor en cámara de jugador
	_main_door._apply_state(true, 0)
	for _j in range(18):
		await get_tree().process_frame
	await _capture_view(cap_dir, "after_05_puerta_z1_abierta.png", Vector3(0.0, 0.0, -18.5), 180.0, -3.0, false, false, true, "BD-058 DESPUÉS | Hoja blindada MainEntranceDoor abierta hacia Z0-Z1")
	_main_door._apply_state(false, 0)

	# --- Benchmark real 1080p Forward+ en 2 fases: Apagón+Linterna (120 frames) + Energizado (120 frames) ---
	_z0_pres.set_greybox_compare(false)
	var frame_times_ms: Array[float] = []
	var peak_vram_mb := 0.0
	for phase in [false, true]:
		_z0_pres.set_power_restored(phase, false)
		_apply_env_for_power(phase)
		_player.flashlight.visible = not phase
		for fi in range(120):
			var u := float(fi) / 120.0
			_player.position = Vector3(-2.5 + 5.0 * sin(u * PI), 0.0, -23.5 + 5.5 * u)
			_player.rotation_degrees.y = -180.0 + 360.0 * u
			_player.head.rotation_degrees.x = -5.0 + 8.0 * sin(u * 2.0 * PI)
			var t0 := Time.get_ticks_usec()
			await get_tree().process_frame
			var dt_ms := float(Time.get_ticks_usec() - t0) / 1000.0
			frame_times_ms.append(dt_ms)
			var vram := float(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)) / (1024.0 * 1024.0)
			peak_vram_mb = maxf(peak_vram_mb, vram)

	var sorted := frame_times_ms.duplicate()
	sorted.sort()
	var n := sorted.size()
	var sum_ms := 0.0
	var over_50 := 0
	for ft in frame_times_ms:
		sum_ms += ft
		if ft > 50.0:
			over_50 += 1
	var avg_ms := sum_ms / maxf(1.0, float(n))
	var p95_ms: float = sorted[mini(n - 1, int(floor(0.95 * float(n))))]
	var max_ms: float = sorted[n - 1]
	var top1_start := maxi(0, n - maxi(1, int(ceil(0.01 * float(n)))))
	var top1_sum := 0.0
	for ti in range(top1_start, n):
		top1_sum += sorted[ti]
	var avg_top1_ms := top1_sum / float(n - top1_start)
	var one_pct_low_fps := 1000.0 / maxf(0.01, avg_top1_ms)

	var rep := {
		"renderer": RenderingServer.get_current_rendering_method(),
		"adapter": RenderingServer.get_video_adapter_name(),
		"resolution": "%dx%d" % [get_viewport().size.x, get_viewport().size.y],
		"frames": n,
		"avg_fps": snappedf(1000.0 / maxf(0.01, avg_ms), 0.1),
		"one_percent_low_fps": snappedf(one_pct_low_fps, 0.1),
		"avg_frame_ms": snappedf(avg_ms, 0.01),
		"p95_frame_ms": snappedf(p95_ms, 0.01),
		"max_frame_ms": snappedf(max_ms, 0.01),
		"frames_over_50ms": over_50,
		"peak_vram_mib": snappedf(peak_vram_mb, 0.1),
	}
	var jf := FileAccess.open("res://samples/bd058_z0_architecture/bd058_z0_benchmark.json", FileAccess.WRITE)
	if jf:
		jf.store_string(JSON.stringify(rep, "\t"))
		jf.close()
	print("BD058_BENCHMARK_RESULT=", JSON.stringify(rep))
	get_tree().quit(0)
