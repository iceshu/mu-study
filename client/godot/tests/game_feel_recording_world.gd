extends "res://scripts/game/map_world.gd"
var casts: Array = []
func _ready() -> void:
	pass
func _process(_delta: float) -> void:
	pass
func _send_skill(skill_id: int, aimed_target: EntityView = null) -> bool:
	var target = aimed_target if aimed_target else _selected_target
	casts.append({"skill": skill_id, "target": target.entity_id if target else 0})
	return true
func play_combat_sfx(_name: String) -> void:
	pass
