extends Node
## Owns saved campaign progress and the hand-off between chapter scenes.

signal status_changed(message_key: String)
signal chapter_started(chapter_id: String, checkpoint_id: String)

@export var first_chapter := "blackout"
@export var definitions := [
	"res://scenes/campaign/blackout.tres",
	"res://scenes/campaign/annex.tres",
]
const STATE_ARRAYS := ["completed", "records", "breakers", "doors"]

@export var save_directory := "user://campaign"
var saves: CampaignSaveRepository
var _catalog: Dictionary[String, CampaignChapterDefinition] = {}
var _slot: Dictionary
var _snapshot: Dictionary
var _world: Node
var _transitioning := false
var _quitting := false
var message_key := ""

func _ready() -> void:
	saves = CampaignSaveRepository.new(save_directory)
	for path in definitions:
		var definition := load(path) as CampaignChapterDefinition
		_catalog[definition.id] = definition
	refresh_save()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and _transitioning:
		_quitting = true

func refresh_save() -> void:
	_slot = saves.inspect()
	match _slot.error:
		OK:
			if not _valid(_slot.data):
				_slot = {"error": ERR_INVALID_DATA}
				_report("campaign.save_incompatible")
			else:
				_report("campaign.save_recovered" if _slot.recovered else "")
		ERR_FILE_NOT_FOUND:
			_report("")
		ERR_FILE_CORRUPT:
			_report("campaign.save_corrupt")
		ERR_UNAVAILABLE:
			_report("campaign.save_incompatible")
		_:
			_report("campaign.save_failed")

func is_transitioning() -> bool:
	return _transitioning

func leave(world: Node) -> void:
	_release_world(world)
	refresh_save()

func _release_world(world: Node) -> void:
	if world == _world:
		_world = null
		_snapshot = {}

func save_summary() -> Dictionary:
	if _slot.error != OK:
		return {}
	var data: Dictionary = _slot.data
	return {"chapter": data.chapter, "checkpoint": data.checkpoint, "finished": data.finished}

func can_continue() -> bool:
	return _slot.error == OK and not _slot.data.finished

func requires_new_confirmation() -> bool:
	return _slot.error == OK or _slot.error == ERR_FILE_CORRUPT

func can_start_new() -> bool:
	return _slot.error in [OK, ERR_FILE_NOT_FOUND, ERR_FILE_CORRUPT]

func new_campaign() -> void:
	if _transitioning or not can_start_new():
		return
	var starting := _catalog[first_chapter].entry_state()
	if _save(starting, true):
		_load_chapter(starting, true)

func resume() -> void:
	if not _transitioning and can_continue():
		_load_chapter(_slot.data, false)

func retry_checkpoint() -> void:
	if not _transitioning and can_continue():
		_load_chapter(_slot.data, false)

func remember_record(world: Node, id: String) -> void:
	if world != _world or _transitioning or id.is_empty():
		return
	var key := "%s/%s" % [_snapshot.chapter, id]
	if not _snapshot.records.has(key):
		_snapshot.records.append(key)

func reach_checkpoint(world: Node, id: String, refresh := false) -> void:
	if world != _world or _transitioning or (_snapshot.checkpoint == id and not refresh):
		return
	if not _catalog[_snapshot.chapter].checkpoints.has(id):
		return
	var state := _snapshot.duplicate(true)
	state.checkpoint = id
	state.merge(_capture_checkpoint(world), true)
	if _save(state):
		_snapshot = state
		_report("campaign.checkpoint_saved")

func _capture_checkpoint(world: Node) -> Dictionary:
	return (world.get_node("GameManager") as GameManager).capture_checkpoint()

func on_victory(world: Node) -> void:
	if world != _world or _transitioning or _snapshot.is_empty():
		return
	_save_completed_chapter()

func continue_after_victory() -> void:
	if _transitioning or not is_instance_valid(_world) or _snapshot.is_empty():
		return
	if not _world.get_node("GameManager").victory or not _save_completed_chapter():
		return
	if _slot.data.finished:
		_return_to_title()
	else:
		_load_chapter(_slot.data, true)

func _save_completed_chapter() -> bool:
	var chapter: String = _snapshot.chapter
	if _slot.error == OK and _slot.data.completed.has(chapter):
		return true
	var definition := _catalog[chapter]
	var completed: Array = _snapshot.completed.duplicate()
	completed.append(chapter)
	if definition.next_id.is_empty():
		var finished := _snapshot.duplicate(true)
		finished.completed = completed
		finished.finished = true
		return _save(finished)
	var next := _catalog[definition.next_id]
	return _save(next.entry_state(_snapshot.records, completed))

func _save(data: Dictionary, replace_corrupt := false) -> bool:
	var err := saves.write_snapshot(data, replace_corrupt)
	if err != OK:
		_report("campaign.save_failed")
		return false
	refresh_save()
	return _slot.error == OK

func _return_to_title() -> void:
	_load_chapter(_catalog[first_chapter].entry_state(), false, false)

func _cover_loading(_data: Dictionary, _play: bool) -> void:
	pass

func _reveal_loaded() -> void:
	pass

func _load_chapter(data: Dictionary, show_intro: bool, play := true) -> void:
	_transitioning = true
	var definition := _catalog[data.chapter]
	var tree := get_tree()
	var previous := tree.current_scene
	if is_instance_valid(previous) and previous.has_method("prepare_campaign_unload"):
		previous.prepare_campaign_unload()
	await _cover_loading(data, play)
	if is_instance_valid(previous) and previous.has_method("prepare_campaign_unload"):
		await AudioDirector.wait_for_playback_release(tree)
	var err := tree.change_scene_to_packed(definition.scene)
	if err != OK:
		_report("campaign.load_failed")
		if is_instance_valid(previous) and previous.has_method("show_campaign_menu"):
			previous.show_campaign_menu()
		await _reveal_loaded()
		_transitioning = false
		if _quitting:
			tree.quit()
		return
	await tree.scene_changed
	await tree.physics_frame
	if _quitting:
		tree.quit()
		return
	_world = tree.current_scene if play else null
	if play:
		_world.tree_exiting.connect(_release_world.bind(_world), CONNECT_ONE_SHOT)
		_snapshot = data.duplicate(true)
		_world.start_campaign_round(_snapshot, definition.checkpoints[_snapshot.checkpoint], show_intro)
	else:
		_snapshot = {}
	await _reveal_loaded()
	if _quitting:
		tree.quit()
		return
	_transitioning = false
	if play:
		chapter_started.emit(_snapshot.chapter, _snapshot.checkpoint)

func _valid(data: Dictionary) -> bool:
	var chapter: Variant = data.get("chapter")
	var checkpoint: Variant = data.get("checkpoint")
	if not chapter is String or not checkpoint is String or not data.get("finished") is bool:
		return false
	var definition := _catalog.get(chapter) as CampaignChapterDefinition
	if definition == null or not definition.checkpoints.has(checkpoint):
		return false
	for key in STATE_ARRAYS:
		var collection: Variant = data.get(key)
		if not collection is Array:
			return false
		var seen := {}
		for value: Variant in collection:
			if not value is String or value.is_empty() or seen.has(value):
				return false
			seen[value] = true
	if data.finished and (not definition.next_id.is_empty() or not data.completed.has(chapter)):
		return false
	return not data.completed.has(chapter) or data.finished

func _report(key: String) -> void:
	message_key = key
	status_changed.emit(key)
