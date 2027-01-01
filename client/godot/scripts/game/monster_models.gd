extends RefCounted
## Non-regional AOI payloads carry display names, not model IDs.
const DIR := "res://assets/models/monsters/"
const FIELD := {
	"蜘蛛": "armabee_594",
	"幼龙兽": "dragon_599",
	"牛怪": "bull_1082",
	"猎犬怪": "husky_1077",
	"毒牛怪": "cow_1085",
	"巫师": "wizard_577",
	"巨人": "monkroose_567",
	"骷髅战士": "skeleton_warrior",
	"黄金哥布林": "orc_enemy_606",
	"哥布林": "orc_enemy_606",
	"蘑菇怪": "mushnub_604",
	"黑熊": "yeti_570",
	"食人花": "mushnub_evolved_603",
	"哥布林王": "orc_571",
	"幽灵": "ghost_581",
	"骷髅弓手": "skeleton_rogue",
	"巨鼠": "cat_597",
	"地下城守卫": "skeleton_minion",
	"骷髅王": "skeleton_warrior",
	"血色骷髅兵": "skeleton_minion",
	"血色弓箭手": "skeleton_rogue",
	"血色巫师长": "skeleton_mage",
	"地狱猎犬": "wolf_1078",
	"恶魔骑士": "demon_582",
	"恶魔法师": "tribal_585",
	"恶魔之王": "demon_572",
	"暗黑魔王": "blue_demon_565",
	"幼龙蜘蛛": "dragon_599",
	"剧毒蜘蛛": "green_spiky_blob_602",
	"蛮牛怪": "bull_1082",
	"魔猎犬": "wolf_1078",
	"骷髅队长": "skeleton_warrior",
	"野生战狼": "wolf_1078",
	"雪虫": "glub_588",
	"寒冰魔": "demon_582",
	"蓝魔枪": "blue_demon_565",
	"暗杀者": "ninja_605",
	"雪人": "yeti_579",
	"雪人王": "yeti_570",
	"冰后": "glub_evolved_575",
	"默认": "orc_enemy_606",
}

# These maps borrow stats and spawn identities, but not visuals.
const LOCAL := {
	"icarus": {57: "birb_595", 65: "ghost_581", 58: "dragon_599"},
	"atlans": {
		45: "shark_1374",
		46: "manta_ray_1373",
		48: "anglerfish_809",
		49: "goblin_shark_833",
	},
	"tarkan": {
		53: "cactoro_596",
		63: "cactoro_574",
		55: "wolf_1078",
	},
}

static func local(map_id: String, row: Dictionary) -> Dictionary:
	if not LOCAL.has(map_id) or not LOCAL[map_id].has(int(row.tplId)):
		return row
	var result := row.duplicate()
	result.model = DIR + LOCAL[map_id][int(row.tplId)] + ".glb"
	if map_id == "icarus":
		result.tint = {57: "fff2b5", 65: "a9eaff", 58: "e1ceff"}[int(row.tplId)]
		result.scale = 2.8 if int(row.tplId) == 58 else 2.2
		return result
	result.scale = 2.45 if map_id == "atlans" else 2.1
	result.tint = "ffffff" if map_id == "atlans" else "ffca88"
	return result

static func field(label: String) -> Dictionary:
	var elite := label in ["黄金哥布林", "哥布林王", "骷髅王", "骷髅队长", "血色巫师长", "恶魔之王", "暗黑魔王", "冰后", "雪人王"]
	var size := 3.2 if elite else 2.0
	if label in ["蜘蛛", "剧毒蜘蛛", "哥布林", "蘑菇怪"]:
		size = 1.5
	var model: String = FIELD.get(label, FIELD["默认"])
	# G159 baked a +0.16 hover into both Lorencia flying rigs (skinned idle min Y).
	var ground := -0.16 * size if model in ["armabee_594", "dragon_599"] else 0.0
	return {"model": DIR + model + ".glb", "scale": size, "yOffset": ground,
		"attackClip": "Attack", "tint": "ffb971" if elite else "ffffff"}
