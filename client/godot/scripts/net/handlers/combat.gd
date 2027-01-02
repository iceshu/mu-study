## Combat / vitals / skill / pickup S2C handlers + related C2S helpers.
extends RefCounted
var app: Node

func _init(owner: Node) -> void:
	app = owner


func routes() -> Dictionary:
	return {
		Proto.S2C_BOSS_CAST: handle_boss_cast,
		Proto.S2C_MONSTER_GAZE: handle_monster_gaze,
		Proto.S2C_DAMAGE: handle_damage,
		Proto.S2C_ENTITY_DIE: handle_entity_die,
		Proto.S2C_EXP_GAIN: handle_exp_gain,
		Proto.S2C_ATTR_SYNC: handle_attr_sync,
		Proto.S2C_REBIRTH_RESULT: handle_rebirth,
		Proto.S2C_DROP_SPAWN: handle_drop_spawn,
		Proto.S2C_DROP_DESPAWN: handle_drop_despawn,
		Proto.S2C_SKILL_LEVEL_UP: handle_skill_level_up,
		Proto.S2C_SKILL_SYNC: handle_skill_sync,
		Proto.S2C_SKILL_PRESET: handle_skill_preset,
		Proto.S2C_LEARN_SKILL_RESULT: handle_learn_skill_result,
		Proto.S2C_ATTACK_RESULT: handle_attack_result,
		Proto.S2C_PICK_UP_RESULT: handle_pick_up_result,
	}

func handle_boss_cast(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		app.boss_cast.emit(payload)

func handle_monster_gaze(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		app.monster_gaze.emit(payload)

func handle_damage(_cmd: int, _seq: int, payload: Variant) -> void:
	var pd: Dictionary = payload if payload is Dictionary else {}
	app.damage_event.emit(pd)

func handle_entity_die(_cmd: int, _seq: int, payload: Variant) -> void:
	var pdie: Dictionary = payload if payload is Dictionary else {}
	var id := int(pdie.get("entityId", 0))
	if id == app.my_entity_id:
		app.respawn_sec = int(pdie.get("respawnSec", 0))
	app.entity_die.emit(id, int(pdie.get("killerId", 0)))
	app.respawn_sec = 0

func handle_exp_gain(_cmd: int, _seq: int, payload: Variant) -> void:
	var pe: Dictionary = (payload if payload is Dictionary else {}).duplicate()
	var prev_exp: int = app.exp
	apply_vitals(pe)
	# 服务端的 exp 是“当前级内进度”，升级时会被扣掉，所以增量可能为负。
	pe["gain"] = maxi(app.exp - prev_exp, 0)
	app.exp_gain.emit(pe)

func handle_attr_sync(_cmd: int, _seq: int, payload: Variant) -> void:
	var pa: Dictionary = payload if payload is Dictionary else {}
	apply_vitals(pa)
	app.latest_attrs = pa.duplicate(true)
	if pa.has("power"):
		var power := int(pa.power)
		var history: Array = app.power_history
		if history.is_empty() or history.back() != power:
			history.append(power)
			if history.size() > 20: history.pop_front()
	app.attr_sync.emit(pa)
	if pa.has("merc"):
		app.merc_changed.emit({"id": app.my_entity_id, "tier": pa.merc.active})
	if pa.has("mercMsg"):
		app.toast.emit(str(pa.mercMsg))
	if pa.has("advanceMsg"):
		app.toast.emit(str(pa.advanceMsg))

func handle_rebirth(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		app.rebirth_result.emit(payload)
		app.toast.emit(str(payload.get("msg", "")))

func handle_drop_spawn(_cmd: int, _seq: int, payload: Variant) -> void:
	var pdrop: Dictionary = payload if payload is Dictionary else {}
	app.drop_spawn.emit(pdrop.get("drops", []))

func handle_drop_despawn(_cmd: int, _seq: int, payload: Variant) -> void:
	var pdd: Dictionary = payload if payload is Dictionary else {}
	app.drop_despawn.emit(pdd.get("ids", []))

func handle_skill_level_up(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		apply_skill_level_up(payload)

func handle_skill_preset(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		app.skill_preset_changed.emit(payload)

func handle_skill_sync(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		ServerRules.synced_bars.clear()
		var bar: Variant = payload.get("bar", [])
		if bar is Array and bar.size() == 4 and int(bar[0]) > 0:
			ServerRules.synced_bars[app.my_class] = bar
		app.talent_tree = payload.get("talents", {})
		apply_skill_sync(payload.get("skills", []))

func handle_learn_skill_result(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		apply_learn_skill_result(payload)

func handle_attack_result(_cmd: int, _seq: int, payload: Variant) -> void:
	var par: Dictionary = payload if payload is Dictionary else {}
	app.attack_result.emit(bool(par.get("ok", false)), str(par.get("msg", "")))

func handle_pick_up_result(_cmd: int, _seq: int, payload: Variant) -> void:
	var pp: Dictionary = payload if payload is Dictionary else {}
	app.pick_up_result.emit(pp)

func send_move(path: Array) -> void:
	if app.is_petrified():
		return
	if app.offline:
		return
	if not app.client.is_open():
		return
	app.client.send_cmd(Proto.C2S_MOVE, {"path": path})

## 发一次真实攻击请求（C2S_Attack 1015）。命中与伤害由服务端裁决（1016/1017）。

func send_attack(target_id: int, skill_id: int) -> bool:
	if app.is_petrified():
		return false
	if app.offline:
		return false
	if not app.client.is_open():
		app.toast.emit("未连接服务器")
		return false
	if target_id <= 0:
		return false
	return app.client.send_cmd(Proto.C2S_ATTACK, {"targetId": target_id, "skillId": skill_id}) >= 0

## 拾取地面掉落（C2S_PickUp 1021）。

func send_pick_up(drop_id: int, automatic := false) -> bool:
	if app.offline:
		return false
	if not app.client.is_open():
		return false
	if drop_id <= 0:
		return false
	return app.client.send_cmd(Proto.C2S_PICK_UP, {"dropId": drop_id, "auto": automatic}) >= 0

func skill_level(skill_id: int) -> int:
	# Innate 普攻/突进 default to 1; learnable skills default to 0 (unlearned).
	if skill_id == 0 or skill_id == 1:
		return int(app.skill_levels.get(skill_id, 1))
	return int(app.skill_levels.get(skill_id, 0))

func skill_learned(skill_id: int) -> bool:
	return skill_id == 0 or skill_id == 1 or skill_level(skill_id) > 0

func skill_exp(skill_id: int) -> int:
	return int(app.skill_exps.get(skill_id, 0))

func apply_skill_sync(skills: Variant) -> void:
	if skills is Array:
		for sk in skills:
			if not (sk is Dictionary):
				continue
			var sid := int(sk.get("skillId", -1))
			if sid < 0:
				continue
			if sk.has("mp") and sk.has("cdMs"):
				ServerRules.cast_costs[sid] = sk.duplicate()
				ServerRules.cast_costs[sid].ready_at = Time.get_ticks_msec() + int(sk.get("cooldownMs", 0))
			app.skill_levels[sid] = int(sk.get("level", 0))
			app.skill_exps[sid] = int(sk.get("exp", 0))
		app.skill_levels_version += 1
		app.skills_synced = true
		app.skill_sync.emit(skills)

func apply_skill_level_up(payload: Dictionary) -> void:
	if not (payload is Dictionary):
		return
	var skill_id := int(payload.get("skillId", -1))
	var level := int(payload.get("level", 0))
	if skill_id < 0 or level < 1 or level > 3:
		return
	app.skill_levels[skill_id] = level
	app.skill_exps[skill_id] = 0
	app.skill_levels_version += 1
	app.skill_level_up.emit(skill_id, level)

func apply_learn_skill_result(payload: Dictionary) -> void:
	var ok := bool(payload.get("ok", false))
	var skill_id := int(payload.get("skillId", -1))
	var level := int(payload.get("level", 0))
	var gold := int(payload.get("gold", -1))
	var msg := str(payload.get("msg", ""))
	if gold >= 0:
		app.inventory.gold = gold
		app.inventory.changed.emit()
	if ok and skill_id >= 0 and level >= 1:
		app.skill_levels[skill_id] = level
		app.skill_exps[skill_id] = 0
		app.skill_levels_version += 1
	app.learn_skill_result.emit(payload)
	if not ok and not msg.is_empty():
		app.toast.emit(_learn_msg_cn(msg))

func _learn_msg_cn(msg: String) -> String:
	match msg:
		"skill cooling":
			return "冷却结束后可切换流派"
		"not enough gold":
			return "金币不足"
		"level too low":
			return "等级不足"
		"already learned":
			return "已学会该技能"
		"skill not learned":
			return "未学习该技能"
		"bad skill level":
			return "目标等级无效"
		"skill maxed":
			return "技能已满级"
		"class mismatch":
			return "职业不符"
		"unknown skill":
			return "未知技能"
		_:
			return msg if not msg.is_empty() else "学习失败"

func send_learn_skill(skill_id: int, level: int, variant := 0) -> bool:
	if app.offline or not app.client.is_open():
		app.toast.emit("未连接服务器")
		return false
	var request := {"skillId": skill_id}
	if variant:
		request.variant = variant
	else:
		request.level = level
	return app.client.send_cmd(Proto.C2S_LEARN_SKILL, request) >= 0

func clear_skill_levels() -> void:
	app.talent_tree = {}
	ServerRules.cast_costs.clear()
	ServerRules.synced_bars.clear()
	app.skill_levels.clear()
	app.skill_exps.clear()
	app.skill_levels_version += 1

func apply_vitals(p: Dictionary) -> void:
	if p.is_empty():
		return
	if p.has("hp"):
		app.hp = int(p.get("hp", app.hp))
	if p.has("maxHp"):
		app.max_hp = int(p.get("maxHp", app.max_hp))
	if p.has("mp"):
		app.mp = int(p.get("mp", app.mp))
	if p.has("maxMp"):
		app.max_mp = int(p.get("maxMp", app.max_mp))
	if p.has("level"):
		app.level = int(p.get("level", app.level))
	if p.has("exp"):
		app.exp = int(p.get("exp", app.exp))
	var stats_touched := false
	if p.has("str"):
		app.stat_str = int(p.get("str", app.stat_str))
		stats_touched = true
	if p.has("agi"):
		app.stat_agi = int(p.get("agi", app.stat_agi))
		stats_touched = true
	if p.has("vit"):
		app.stat_vit = int(p.get("vit", app.stat_vit))
		stats_touched = true
	if p.has("ene"):
		app.stat_ene = int(p.get("ene", app.stat_ene))
		stats_touched = true
	if p.has("freePoints"):
		app.free_points = int(p.get("freePoints", app.free_points))
		stats_touched = true
	if stats_touched:
		app.stat_points_changed.emit()
