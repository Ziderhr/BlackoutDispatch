extends SceneTree

var failures := 0
const PATH := "user://save-probe"

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
	print("PASS: " if ok else "FAIL: ", message)

func _write(name: String, body: String) -> void:
	var file := FileAccess.open(PATH.path_join(name), FileAccess.WRITE)
	file.store_string(body)
	file.close()

func _run() -> void:
	var repo := CampaignSaveRepository.new(PATH)
	_check(repo.inspect().error == ERR_FILE_NOT_FOUND, "el perfil vacío no inventa progreso")
	_check(repo.write_snapshot({"checkpoint": "entry"}) == OK and repo.write_snapshot({"checkpoint": "reception"}) == OK,
		"la escritura completa alterna dos generaciones")
	_check(CampaignSaveRepository.new(PATH).inspect().data.checkpoint == "reception", "una instancia nueva lee el último guardado")
	_write("slot-1.json.tmp", "corte antes de publicar")
	_check(repo.inspect().generation == 2, "un temporal interrumpido no sustituye la generación activa")
	_write("slot-0.json", "{")
	var recovered := CampaignSaveRepository.new(PATH).inspect()
	_check(recovered.error == OK and recovered.recovered and recovered.generation == 1 and recovered.data.checkpoint == "entry",
		"un slot truncado recupera el checkpoint anterior")
	_check(repo.write_snapshot({"checkpoint": "replacement"}) == OK and repo.inspect().generation == 2,
		"un guardado posterior repara el slot dañado")
	var payload := JSON.stringify({"checkpoint": "future"})
	var newest := JSON.stringify({"schema": 2, "generation": 3, "payload": payload,
		"sha256": ("2\n3\n%s" % payload).sha256_text()})
	_write("slot-1.json", newest)
	_check(repo.inspect().error == ERR_UNAVAILABLE and repo.write_snapshot({"checkpoint": "old"}, true) == ERR_UNAVAILABLE
		and FileAccess.get_file_as_string(PATH.path_join("slot-1.json")) == newest, "una versión futura se preserva")
	_write("slot-1.json", "bad")
	_write("slot-0.json", "bad")
	_check(repo.inspect().error == ERR_FILE_CORRUPT and repo.write_snapshot({"checkpoint": "new"}) == ERR_FILE_CORRUPT,
		"dos slots dañados requieren reemplazo explícito")
	_check(repo.write_snapshot({"checkpoint": "confirmed"}, true) == OK, "Nueva partida confirmada recupera un perfil dañado")
	_write("blocked", "un archivo impide crear este directorio")
	var blocked := CampaignSaveRepository.new(PATH.path_join("blocked/subdir"))
	_check(blocked.write_snapshot({"checkpoint": "entry"}) != OK and repo.inspect().data.checkpoint == "confirmed",
		"un destino inaccesible devuelve error y conserva el guardado válido")
	print("BD041_SAVE_RESULT failures=", failures)
	quit(1 if failures else 0)
