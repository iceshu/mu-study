extends RefCounted

# Preserve default placeholders; learned extras compete for four wire slots.
const PATHS := ["群攻清怪", "单体爆发", "持续作战"]

static func order(job: int, path: int) -> Array:
	var kit: Array = ServerRules.CLASS_SKILL_ORDER.get(job, []).duplicate()
	if path >= 0:
		for id in ServerRules.class_skill_ids(job):
			if id > 1 and id not in kit and GameApp.skill_learned(id):
				kit.append(id)
		kit.sort_custom(func(a, b): return _priority(a, path) > _priority(b, path))
		kit = kit.slice(0, 4)
	while kit.size() < 4:
		kit.append(0)
	return kit

static func _priority(id: int, path: int) -> float:
	var attack := ServerRules.skill_kind(id) in ["phys", "magic"]
	var aoe := bool(ServerRules.skill(id).get("aoe", false))
	var score := 10000.0 if GameApp.skill_learned(id) else 0.0
	if path == 2:
		# Defensive opener when available; otherwise favor low mana per second.
		return score + (100.0 - mana_rate(id) if attack else 200.0)
	if attack:
		score += 100.0 if aoe == (path == 0) else 10.0
		score += ServerRules.skill_mult(id)
	return score

static func mana_rate(id: int) -> float:
	return ServerRules.skill_mp(id) * 1000.0 / maxi(1, ServerRules.skill_cd_ms(id))

static func rune(id: int, path: int) -> String:
	if id <= 1 or ServerRules.skill_kind(id) not in ["phys", "magic"]:
		return ""
	if path == 2:
		return "凝神 · 省蓝"
	if bool(ServerRules.skill(id).get("aoe", false)):
		return "迅捷 · 减冷却"
	return "强攻 · 增伤" if path == 1 else "会心 · 暴击"

static func preview(id: int, level: int, attrs: Dictionary) -> String:
	var kind := ServerRules.skill_kind(id)
	var sk := ServerRules.skill(id)
	if kind == "dash":
		return "位移 %d 格" % ServerRules.skill_range(id)
	if kind == "buff":
		return "减伤 %d%%" % int(sk.shieldPct)
	var key := "atk" if kind == "phys" else "matk"
	var mult := ServerRules.skill_mult(id) * (1.0 + 0.3 * (maxi(1, level) - 1))
	var hit := roundi(float(attrs.get(key, 0)) * mult)
	if kind == "heal":
		return "治疗 %d" % (hit + int(sk.healFlat)) if attrs.has(key) else "治疗 %.2f×魔攻 + %d" % [mult, int(sk.healFlat)]
	var seconds := maxi(ServerRules.skill_cd_ms(id), 1) / 1000.0
	if not attrs.has(key):
		return "DPS %.2f×%s" % [mult / seconds, "物攻" if kind == "phys" else "魔攻"]
	return "DPS %.1f" % (hit / seconds)
