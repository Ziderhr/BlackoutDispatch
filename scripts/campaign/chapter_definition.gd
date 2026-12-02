extends Resource
class_name CampaignChapterDefinition

@export var id: String
@export var scene: PackedScene
@export var next_id: String
@export var initial_open_doors: Array[String] = []
@export var checkpoints: Dictionary[String, Vector3]

func entry_state(records: Array = [], completed: Array = []) -> Dictionary:
	return {
		"chapter": id,
		"checkpoint": "entry",
		"completed": completed.duplicate(),
		"records": records.duplicate(),
		"breakers": [],
		"doors": Array(initial_open_doors),
		"finished": false,
	}
