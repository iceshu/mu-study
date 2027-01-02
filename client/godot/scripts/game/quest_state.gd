extends RefCounted
class_name QuestState

signal changed
signal turned_in(id: int)
signal advanced(id: int, text: String)
signal auto_tracked(id: int)
var focused_id := 0
var _synced := false
## Quest definitions come from the runtime catalog (ServerRules.QUESTS).
var quests: Dictionary = {}
var npc_quest_ids: Array = []
# Local focus only. An unaccepted offer routes to its giver, never the spawn.
var guide_offer := 0

const Adventure = preload("res://scripts/game/auto_adventure.gd")

func destination(id: int) -> Dictionary:
	return Adventure.resolve_quest(self, id)

# Local straight-line distance, then other maps, then unknown destinations.
func distance_rank(id: int) -> float:
	if remote_ready(id): return -1.0
	var dest := destination(id)
	if dest.is_empty(): return INF
	if dest.map != GameApp.map_id: return 1e12
	return Vector2(GameApp.my_pos - dest.tile).length_squared()

func tracked_id() -> int:
	if guide_offer and not is_finished(guide_offer):
		return guide_offer
	if focused_id: return focused_id
	var best := 0
	var distance := INF
	for id in quests:
		if is_finished(id): continue
		var rank := distance_rank(id)
		if not best or rank < distance or (rank == distance and id < best):
			best = id
			distance = rank
	return best

const GUIDE_VERBS := {
	"move": "移动",
	"attack": "攻击",
	"skill": "释放技能",
	"pickup": "拾取物品",
	"equip": "穿戴装备",
	"addstat": "分配属性点",
	"enhance": "强化装备",
	"teleport": "传送",
	"event": "参加活动",
}

func reset() -> void:
	_synced = false
	guide_offer = 0
	focused_id = 0
	quests.clear()
	npc_quest_ids.clear()
	changed.emit()

func apply_sync(payload: Dictionary) -> void:
	var previous := quests
	var tracked := tracked_id()
	quests = {}
	for entry in payload.get("quests", []):
		var id := int(entry.get("id", 0))
		quests[id] = entry.duplicate(true)
	if not quests.has(focused_id) or is_finished(focused_id): focused_id = 0
	# A new acceptance extends the snapshot; a login/replacement does not.
	var extended := _synced and quests.has_all(previous.keys())
	_synced = true
	var next := 0
	for id in quests:
		if previous.has(id) or is_finished(id): continue
		var req := int(definition(id).get("requires", 0))
		if req and req == tracked and is_finished(req):
			next = id
			break
		if extended and _has_kill_objective(id): next = id
	if next:
		focused_id = next
		auto_tracked.emit(next)
	changed.emit()
	for id in previous:
		if previous[id].get("done", false) or not quests.has(id): continue
		for obj in definition(id).get("objectives", []):
			var kind := str(obj.get("type", "kill"))
			if kind not in ["kill", "pickup", "collect"]: continue
			var tpl := int(obj.get("tplId", 0))
			var old := progress(id, tpl, previous) if kind == "kill" else guide_progress(id, kind, previous)
			var count := progress(id, tpl) if kind == "kill" else guide_progress(id, kind)
			if count > old:
				var label := "击杀 · " + str(obj.get("name", "目标")) if kind == "kill" else "收集 · 战利品"
				advanced.emit(id, "%s   %d/%d" % [label, count, int(obj.count)])
	# No celebration for login history, failed requests or replayed snapshots.
	for id in previous:
		if not previous[id].get("done", false) and is_finished(id): turned_in.emit(id)

func focus(id: int) -> void:
	if quests.has(id) and not is_finished(id) and focused_id != id:
		focused_id = id
		changed.emit()

func available(id: int, level: int) -> bool:
	var data := definition(id)
	var req := int(data.get("requires", 0))
	return id > 0 and not data.is_empty() and not quests.has(id) and level >= int(data.get("minLevel", 1)) and (req == 0 or is_finished(req))

func set_npc_quests(ids: Array) -> void:
	npc_quest_ids.clear()
	for v in ids:
		npc_quest_ids.append(int(v))
	changed.emit()

func definition(id: int) -> Dictionary:
	return ServerRules.QUESTS.get(str(id), {})

func progress(id: int, tpl_id: int, snapshot := quests) -> int:
	for kill in snapshot.get(id, {}).get("kills", []):
		if int(kill.get("tplId", 0)) == tpl_id:
			return int(kill.get("count", 0))
	return 0

func guide_progress(id: int, type: String, snapshot := quests) -> int:
	for entry in snapshot.get(id, {}).get("prog", []):
		if str(entry.get("type", "")) == type:
			return int(entry.get("count", 0))
	return 0

func total(id: int) -> Vector2i:
	var value := Vector2i.ZERO
	for objective in definition(id).get("objectives", []):
		var needed := int(objective.count)
		value.y += needed
		var obj_type := str(objective.get("type", "kill"))
		if obj_type == "kill":
			value.x += mini(progress(id, int(objective.tplId)), needed)
		else:
			value.x += mini(guide_progress(id, obj_type), needed)
	return value

func is_finished(id: int) -> bool:
	return bool(quests.get(id, {}).get("done", false))

func _has_kill_objective(id: int) -> bool:
	for objective in definition(id).get("objectives", []):
		if str(objective.get("type", "kill")) == "kill":
			return true
	return false

func remote_ready(id: int) -> bool:
	return complete_reason(id).is_empty() and _has_kill_objective(id)

func travel_reward(id: int) -> String:
	var mid := str(definition(id).get("travelUnlock", ""))
	if mid.is_empty(): return ""
	return "快速旅行 · " + map_label(mid)

static func map_label(mid: String) -> String:
	const NAMES := {
		"lorencia": "勇者大陆", "devias": "冰风谷", "noria": "仙踪林",
		"dungeon": "地下城", "bloodcastle": "血色城堡", "devilsquare": "恶魔广场",
		"kanturu_ruins": "坎特鲁遗迹", "icarus": "天空之城", "tarkan": "死亡沙漠", "atlans": "亚特兰蒂斯",
		"raklion": "冰霜之城", "loren": "罗兰峡谷", "karutan": "卡伦特",
		"elbeland": "幻术园", "darkforest": "幽暗森林", "kanturu": "坎特鲁",
		"calmness": "安宁池", "kalima": "卡利马", "crywolf": "狼魂要塞",
	}
	return str(NAMES.get(mid, mid))

func complete_reason(id: int) -> String:
	if not quests.has(id): return "尚未接受任务"
	if is_finished(id): return "已完成"
	var value := total(id)
	if value.y == 0 or value.x < value.y:
		if _has_kill_objective(id):
			return "击杀目标尚未达成"
		return "目标尚未达成"
	return ""

func status_text(id: int) -> String:
	if is_finished(id): return "已完成"
	if not quests.has(id): return "可接"
	if complete_reason(id).is_empty(): return "可交"
	var value := total(id)
	return "进行中 %d/%d" % [value.x, value.y]

func tracker_text() -> String:
	var id := tracked_id()
	if not id: return ""
	if not quests.has(id): return "%s · 可接" % definition(id).name
	var value := total(id)
	return "%s  %d/%d" % [definition(id).get("name", str(id)), value.x, value.y]

func objectives_text(id: int) -> String:
	var lines := PackedStringArray()
	for objective in definition(id).get("objectives", []):
		var obj_type := str(objective.get("type", "kill"))
		var needed := int(objective.count)
		if obj_type == "kill":
			lines.append("击杀 %s ×%d (%d/%d)" % [objective.name, needed, progress(id, int(objective.tplId)), needed])
		else:
			var verb := str(GUIDE_VERBS.get(obj_type, obj_type))
			var cur := guide_progress(id, obj_type)
			lines.append("%s %d 次 (%d/%d)" % [verb, needed, cur, needed])
	return "\n".join(lines)

func rewards_text(id: int) -> String:
	var rewards: Dictionary = definition(id).get("rewards", {})
	var parts: Array[String] = []
	var exp_n := int(rewards.get("exp", 0))
	var gold_n := int(rewards.get("gold", 0))
	if exp_n > 0:
		parts.append("经验 %d" % exp_n)
	if gold_n > 0:
		parts.append("金币 %d" % gold_n)
	var text := " · ".join(parts)
	for item in rewards.get("items", []):
		var line := "%s ×%d" % [ServerRules.item_name(int(item.tplId)), int(item.count)]
		text = line if text.is_empty() else text + "\n" + line
	return text
