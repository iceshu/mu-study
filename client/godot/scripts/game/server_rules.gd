## 服务端规则表（运行时 catalog）。
##
## 唯一真源是服务端 server/configs/*.yaml，经 GET /content/catalog.json 下发。
## 启动时先读 user:// 缓存，没有就读随包快照 res://assets/catalog.json
## （由 server 的 TestBundledCatalogMatchesConfigs 用 UPDATE_CATALOG=1 生成）。
## 进图时 EnterGameResult.catalogVersion 与本地不同，GameApp 会重新拉取并 apply()。
## 客户端代码不要再手抄任何技能 / 物品 / 商店 / 职业数值。
extends Object
class_name ServerRules

const BUNDLED_PATH := "res://assets/catalog.json"
const CACHE_PATH := "user://catalog.json"

static var version: String = ""
## class id -> {id, key, name, str, agi, vit, ene, skills: [int], wings, ...}
static var CLASSES: Dictionary = {}
## skill id -> {name, kind, range, cdMs, mp, aoe, aoeRadius, classes: [int]}
static var SKILLS: Dictionary = {}
static var cast_costs: Dictionary = {}
## class id -> [skill id]；HUD 第 N 个技能槽按下标取（不足则留空）。
static var CLASS_SKILL_ORDER: Dictionary = {}
# Only the HUD/input order changes; the class catalog remains complete.
static var synced_bars: Dictionary = {}
## tplId(int) -> 名称。tplId 0 是金币，不在表里。
static var ITEM_NAMES: Dictionary = {}
## str(tplId) -> 物品模板（与 items.yaml 字段同名）。
static var ITEMS: Dictionary = {}
static var SETS: Dictionary = {}
## shop id -> {tplId: 买入价}（shops.yaml，不是物品回收价）。
static var SHOPS: Dictionary = {}
## 商店 NPC id -> shop id（npcs.yaml 里 shopId > 0 的 NPC）。
static var NPC_SHOPS: Dictionary = {}
## NPC id -> greeting（npcs.yaml；离线对话首屏，缺省走通用中性台词）。
static var NPC_GREETINGS: Dictionary = {}
## str(quest id) -> 任务定义；objectives 带怪物名 name。
static var QUESTS: Dictionary = {}
## NPC id -> {map, x, y}；任务追踪寻路用（catalog.npcLocations）。
static var NPC_LOCATIONS: Dictionary = {}
## 怪物 tplId -> 首个刷怪点 {map, x, y}（catalog.monsterSpawns）。
static var MONSTER_SPAWNS: Dictionary = {}
static var MONSTER_RATES: Dictionary = {}
## str(tplId) -> display name for previews without AOI template IDs.
static var MONSTER_NAMES: Dictionary = {}
static var EXP_COEFF := 12.0
static var EXP_POWER := 2.2
static var EXP_LINEAR := 8.0
static var EXP_RATE := 10.0
static var _booted: bool = _boot()

static func _boot() -> bool:
	var cached := read_catalog_file(CACHE_PATH)
	if not cached.is_empty() and apply(cached):
		return true
	var bundled := read_catalog_file(BUNDLED_PATH)
	if bundled.is_empty() or not apply(bundled):
		push_error("ServerRules: bundled catalog %s is missing or invalid" % BUNDLED_PATH)
	return true

static func read_catalog_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}

## 用一份完整 catalog 替换全部表。缺少关键段落时拒绝，保留旧表。
static func apply(cat: Dictionary) -> bool:
	if not (cat.get("classes") is Array and cat.get("skills") is Array and cat.get("items") is Array):
		return false
	if (cat.classes as Array).is_empty():
		return false
	var classes := {}
	var order := {}
	for c in cat.classes:
		var entry: Dictionary = (c as Dictionary).duplicate(true)
		var skills: Array = []
		for s in entry.get("skills", []):
			skills.append(int(s))
		entry["id"] = int(entry.get("id", 0))
		entry["skills"] = skills
		entry["wings"] = int(entry.get("wings", 0))
		classes[entry.id] = entry
		order[entry.id] = skills
	var skills_by_id := {}
	for s in cat.skills:
		var sk: Dictionary = (s as Dictionary).duplicate(true)
		sk["id"] = int(sk.get("id", 0))
		sk["classes"] = _int_list(sk.get("classes", []))
		for key in ["range", "cdMs", "mp", "durationMs", "shieldPct", "healFlat"]:
			sk[key] = int(sk.get(key, 0))
		sk["aoe"] = bool(sk.get("aoe", false))
		sk["kind"] = str(sk.get("kind", "phys"))
		skills_by_id[sk.id] = sk
	var items := {}
	var names := {}
	for i in cat.items:
		var it: Dictionary = {}
		for key in i:
			var v: Variant = i[key]
			it[key] = int(v) if v is float else v
		it["classes"] = _int_list(i.get("classes", []))
		if (it.classes as Array).is_empty():
			it.erase("classes")
		var tpl := int(it.get("tplId", 0))
		items[str(tpl)] = it
		names[tpl] = str(it.get("name", ""))
	var shops := {}
	for s in cat.get("shops", []):
		var offers := {}
		for o in s.get("items", []):
			offers[int(o.get("tplId", 0))] = int(o.get("price", 0))
		shops[int(s.get("id", 0))] = offers
	var npc_shops := {}
	var raw_npc: Variant = cat.get("npcShops", {})
	if raw_npc is Dictionary:
		for k in raw_npc:
			npc_shops[int(k)] = int(raw_npc[k])
	var npc_greetings := {}
	var raw_greet: Variant = cat.get("npcGreetings", {})
	if raw_greet is Dictionary:
		for k in raw_greet:
			npc_greetings[int(k)] = str(raw_greet[k])
	var monster_names: Dictionary = cat.get("monsterNames", {}) if cat.get("monsterNames") is Dictionary else {}
	var quests := {}
	for q in cat.get("quests", []):
		var quest: Dictionary = (q as Dictionary).duplicate(true)
		var objectives: Array = []
		for o in quest.get("objectives", []):
			var obj: Dictionary = (o as Dictionary).duplicate()
			obj["tplId"] = int(obj.get("tplId", 0))
			obj["count"] = int(obj.get("count", 0))
			obj["name"] = str(monster_names.get(str(obj.tplId), "怪物 #%d" % obj.tplId))
			objectives.append(obj)
		quest["objectives"] = objectives
		var raw_target: Variant = quest.get("target", null)
		if raw_target is Dictionary:
			var t: Dictionary = (raw_target as Dictionary).duplicate()
			t["x"] = int(t.get("x", 0))
			t["y"] = int(t.get("y", 0))
			t["map"] = str(t.get("map", ""))
			quest["target"] = t
		else:
			quest.erase("target")
		quests[str(int(quest.get("id", 0)))] = quest
	var npc_locations := {}
	var raw_npc_loc: Variant = cat.get("npcLocations", {})
	if raw_npc_loc is Dictionary:
		for k in raw_npc_loc:
			var loc: Dictionary = (raw_npc_loc[k] as Dictionary).duplicate() if raw_npc_loc[k] is Dictionary else {}
			if loc.is_empty(): continue
			npc_locations[int(k)] = {"map": str(loc.get("map", "")), "x": int(loc.get("x", 0)), "y": int(loc.get("y", 0))}
	var monster_spawns := {}
	var raw_spawns: Variant = cat.get("monsterSpawns", {})
	if raw_spawns is Dictionary:
		for k in raw_spawns:
			var sp: Dictionary = (raw_spawns[k] as Dictionary).duplicate() if raw_spawns[k] is Dictionary else {}
			if sp.is_empty(): continue
			monster_spawns[int(k)] = {"map": str(sp.get("map", "")), "x": int(sp.get("x", 0)), "y": int(sp.get("y", 0))}
	var ex: Dictionary = cat.get("exp", {}) if cat.get("exp") is Dictionary else {}
	CLASSES = classes
	CLASS_SKILL_ORDER = order
	SKILLS = skills_by_id
	ITEMS = items
	SETS = {}
	for rule in cat.get("sets", []):
		SETS[int(rule.id)] = rule
	ITEM_NAMES = names
	SHOPS = shops
	NPC_SHOPS = npc_shops
	NPC_GREETINGS = npc_greetings
	NPC_LOCATIONS = npc_locations
	MONSTER_SPAWNS = monster_spawns
	MONSTER_RATES = cat.monsterRates if cat.get("monsterRates") is Dictionary else {}
	MONSTER_NAMES = monster_names
	QUESTS = quests
	EXP_COEFF = float(ex.get("coeff", 12.0))
	EXP_POWER = float(ex.get("power", 2.2))
	EXP_LINEAR = float(ex.get("linear", 8.0))
	EXP_RATE = maxf(float(ex.get("rate", 10.0)), 1.0)
	version = str(cat.get("version", ""))
	return true

static func _int_list(values: Variant) -> Array:
	var out: Array = []
	if values is Array:
		for v in values:
			out.append(int(v))
	return out

## 职业：按 id 升序，登录界面下拉框用。
static func class_ids() -> Array:
	var ids := CLASSES.keys()
	ids.sort()
	return ids

static func class_name_of(class_id: int) -> String:
	return str(CLASSES.get(class_id, {}).get("name", ""))

## 客户端美术 / 特效按 key 查（class_visuals.json）。
static func class_key(class_id: int) -> String:
	return str(CLASSES.get(class_id, {}).get("key", ""))

static func skill(skill_id: int) -> Dictionary:
	return SKILLS.get(skill_id, {})

const PETRIFY_SKILL_ID := 9001

static func skill_icon_id(id: int) -> int:
	# Reuse the class attack art, distinguished by the ultimate badge.
	return int({150: 104, 250: 205, 350: 301, 750: 101}.get(id, id))

static func cast_stat(id: int, key: String, fallback: Variant) -> Variant:
	return cast_costs.get(id, {}).get(key, skill(id).get(key, fallback))

static func skill_name(skill_id: int) -> String:
	if skill_id == PETRIFY_SKILL_ID:
		return "石化"
	return str(skill(skill_id).get("name", "技能 %d" % skill_id))

## Legacy catalogs omit aoeRadius; keep their original splash size.
static func aoe_radius(skill_id: int) -> int:
	var radius := int(cast_stat(skill_id, "aoeRadius", 0))
	return radius if radius > 0 else skill_range(skill_id)

static func aoe_on_caster(skill_id: int) -> bool:
	return skill_range(skill_id) <= 2

## range: 服务端用 chebyshev 距离（格），超出即 "out of range"。
static func skill_range(skill_id: int) -> int:
	return int(cast_stat(skill_id, "range", 1))

## 有效攻击距离：法师(2/5)与弓箭手/圣射手(3/6)的普攻为 5 格远程投射，剑士保持 1 格近战。
static func effective_skill_range(skill_id: int, class_id: int) -> int:
	if skill_id == 0 and class_id in [2, 3, 5, 6]:
		return maxi(skill_range(0), 5)
	return skill_range(skill_id)

static func skill_cd_ms(skill_id: int) -> int:
	return int(cast_costs.get(skill_id, skill(skill_id)).get("cdMs", 600))

static func skill_mp(skill_id: int) -> int:
	return int(cast_costs.get(skill_id, skill(skill_id)).get("mp", 0))

static func skill_duration_ms(skill_id: int) -> int:
	return int(cast_stat(skill_id, "durationMs", 0))

## kind: phys | magic | heal | buff | dot
static func skill_kind(skill_id: int) -> String:
	return str(skill(skill_id).get("kind", "phys"))

## 技能类型本地化映射：配置 kind 原文 -> 中文。未知 kind 回退原文，不编造。
## 放在 ServerRules，供面板/其他 UI 统一调用，避免两处各写一份。
const SKIND_CN: Dictionary = {
	"phys": "物理",
	"magic": "魔法",
	"heal": "治疗",
	"buff": "增益",
	"dash": "突进",
	"dot": "持续伤害",
}

static func skill_kind_cn(skill_id: int) -> String:
	var raw := skill_kind(skill_id)
	return SKIND_CN.get(raw, raw)

static func skill_targets_self(skill_id: int) -> bool:
	# buff（魔法盾）不需要目标；heal（治疗术）优先目标、没有目标时给自己。
	return skill_kind(skill_id) == "buff"

## HUD 第 slot 个技能槽（1 起）对应的服务端技能 id。
static func slot_skill_id(class_id: int, slot: int) -> int:
	var order: Array = synced_bars.get(class_id, CLASS_SKILL_ORDER.get(class_id, []))
	if slot < 1 or slot > order.size():
		return 0
	return int(order[slot - 1])

static func slot_skill_name(class_id: int, slot: int) -> String:
	var id := slot_skill_id(class_id, slot)
	return skill_name(id) if id != 0 else ""

## Class kit + innate 普攻/突进, sorted by id.
static func class_skill_ids(class_id: int) -> Array:
	var ids: Array = []
	var seen := {}
	for sid in [0, 1]:
		ids.append(sid)
		seen[sid] = true
	for sid in CLASS_SKILL_ORDER.get(class_id, []):
		var id := int(sid)
		if seen.has(id):
			continue
		seen[id] = true
		ids.append(id)
	# The default HUD kit is not the complete learnable list. Promotions
	# inherit their ancestor's permissions, just like Content.allowsClass.
	var job := class_id
	var visited := {}
	while job > 0 and CLASSES.has(job) and not visited.has(job):
		visited[job] = true
		for id in SKILLS:
			if not seen.has(id) and job in SKILLS[id].get("classes", []):
				ids.append(id)
				seen[id] = true
		job = int(CLASSES[job].get("advanceFrom", 0))
	ids.sort()
	return ids

static func skill_req_level(skill_id: int) -> int:
	return int(skill(skill_id).get("reqLevel", 0))

static func skill_learn_gold(skill_id: int) -> int:
	return int(skill(skill_id).get("learnGold", 0))

## Cost to reach target_level (2 or 3) via gold; -1 if unavailable.
static func skill_upgrade_gold(skill_id: int, target_level: int) -> int:
	var arr: Variant = skill(skill_id).get("upgradeGold", [])
	if not (arr is Array):
		return -1
	var idx := target_level - 2
	if idx < 0 or idx >= arr.size():
		return -1
	return int(arr[idx])

static func skill_mult(skill_id: int) -> float:
	return float(cast_stat(skill_id, "mult", 1.0))

static func item_data(tpl_id: int) -> Dictionary:
	return ITEMS.get(str(tpl_id), {})

## 卖店价：模板价打五折向下取整（与服务端 shop 规则一致）。
static func sell_price(tpl_id: int) -> int:
	return int(floor(float(item_data(tpl_id).get("price", 0)) / 2.0))

static func item_stats(tpl_id: int) -> String:
	var d := item_data(tpl_id)
	var lines: PackedStringArray = []
	if d.has("atkMin"):
		lines.append("攻击 %d–%d" % [int(d.atkMin), int(d.get("atkMax", d.atkMin))])
	for pair in [["matk", "魔攻"], ["def", "防御"], ["speed", "攻速"], ["amount", "恢复"], ["reqStr", "力量"], ["reqAgi", "敏捷"], ["reqEne", "智力"]]:
		if d.has(pair[0]):
			lines.append("%s %d" % [pair[1], int(d[pair[0]])])
	var allowed: PackedStringArray = []
	for c in d.get("classes", []):
		allowed.append(class_name_of(int(c)))
	if not allowed.is_empty():
		lines.append("/".join(allowed))
	return " · ".join(lines)

static func item_name(tpl_id: int) -> String:
	if tpl_id == 0:
		return "金币"
	return str(ITEM_NAMES.get(tpl_id, "物品 #%d" % tpl_id))

## 只有 hp / mp / equip 有直接操作；宝石不能当 UseItem 发。
static func item_type(tpl_id: int) -> String:
	var t := str(item_data(tpl_id).get("type", ""))
	return t if t in ["hp", "mp", "equip", "treasure"] else ""

## 升到下一级还需要多少经验：max(1, floor(coeff*level^power + linear*level) / rate)
static func exp_to_next(level: int) -> int:
	var lv := maxi(level, 1)
	var raw: float = floor(EXP_COEFF * pow(float(lv), EXP_POWER) + EXP_LINEAR * float(lv))
	return maxi(int(raw) / int(EXP_RATE), 1)

## 经验条比例（当前级内的进度）。
static func exp_ratio(exp: int, level: int) -> float:
	var need := exp_to_next(level)
	return clampf(float(exp) / float(need), 0.0, 1.0)
