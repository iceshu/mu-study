## B1/B4: coloured attribute rows + shared compact / enhance summary text.
extends RefCounted
class_name ItemAttrView

## Excellent / option codes → Chinese detail lines (no raw English codes in UI).
const EXC_LABELS := {
	"excDmg": "卓越一击概率 +10%",
	"atkLvl": "攻击力随角色等级提升（等级/20）",
	"atkPct": "攻击力提升 +2%",
	"atk_rate": "攻击成功率 +10%",
	"atkRate": "攻击成功率 +10%",
	"hpKill": "击杀回血（最大生命/8）",
	"mpKill": "击杀回蓝（最大魔力/8）",
	"hpPct": "生命提升 +4%",
	"mpPct": "魔力提升 +4%",
	"dmgRed": "伤害减少 +4%",
	"reflect": "反伤 +5%",
	"goldKill": "击杀掉金 +30%",
	"luck": "幸运 · 可暴击",
}

## Short Chinese names for bag / trade / enhance one-liners.
const EXC_SHORT := {
	"excDmg": "卓一击",
	"atkLvl": "攻随等级",
	"atkPct": "攻+2%",
	"atk_rate": "命中+10%",
	"atkRate": "命中+10%",
	"hpKill": "击杀回血",
	"mpKill": "击杀回蓝",
	"hpPct": "生命+4%",
	"mpPct": "魔力+4%",
	"dmgRed": "减伤+4%",
	"reflect": "反伤+5%",
	"goldKill": "掉金+30%",
	"luck": "幸运",
}

const ELEMENTS := {"fire":"烈火", "ice":"寒冰", "lightning":"雷电", "poison":"剧毒"}
const TINT := {"fire":Color("ff8459"), "ice":Color("78ddff"), "lightning":Color("c4a0ff"), "poison":Color("92e777")}

static func affinity(item: Dictionary) -> String:
	for raw in item.get("exc", []):
		if str(raw).begins_with("element:"):
			return str(raw).trim_prefix("element:")
	return ""

const SET_STATS := {"atk":"攻击", "matk":"魔攻", "def":"防御", "hp":"生命", "critPct":"暴击", "expPct":"经验"}
const SET_ACTIVE := Color("80e3b3")

## Build ordered rows: base → enhance → add → socket → excellent → set → req → meta.
## Each row: {text: String, color: Color, kind: String}.
static func build_rows(item: Dictionary) -> Array:
	var rows: Array = []
	if item.is_empty():
		return rows
	var tpl := int(item.get("tplId", 0))
	var data := ServerRules.item_data(tpl)
	_append_base(rows, data)
	if data.has("gem"):
		rows.append(_row(gem_bonus(tpl), MuTheme.ATTR_SOCKET, "socket"))
	var ids := gems(item)
	var cap := int(item.get("gemSlots", ids.size()))
	if item.has("gemSlots") or not ids.is_empty():
		rows.append(_row("宝石孔  %d / %d" % [ids.size(), cap], MuTheme.ATTR_SOCKET, "socket"))
		for i in ids.size():
			var bonus := gem_bonus(ids[i]) if i < cap else "未激活"
			rows.append(_row("%s  ·  %s" % [ServerRules.item_name(ids[i]), bonus], MuTheme.ATTR_SOCKET, "socket"))
	_append_enhance(rows, item)
	for code in item.get("exc", []):
		if str(code).begins_with("word:"):
			rows.append(_row(exc_short(code), MuTheme.ATTR_SOCKET, "socket"))
	var key := affinity(item)
	if ELEMENTS.has(key):
		rows.append(_row("元素附魔 · " + ELEMENTS[key], TINT[key], "element"))
	var parsed := parse_exc(item)
	var add_n := int(parsed.add)
	var socket_n := int(parsed.socket)
	if add_n > 0:
		rows.append(_row("追加 +%d" % (4 * add_n), MuTheme.ATTR_ADD, "add"))
	if socket_n > 0:
		rows.append(_row("镶嵌 ×%d · 每孔+5" % socket_n, MuTheme.ATTR_SOCKET, "socket"))
	for code in parsed.excellent:
		var c := str(code)
		var label := str(EXC_LABELS[c]) if EXC_LABELS.has(c) else exc_short(c)
		if item.get("reforge", {}).get("lock", "") == c:
			label += "  [洗练锁定]"
		rows.append(_row(label, MuTheme.ATTR_EXCELLENT, "excellent"))
	for code in parsed.unknown:
		rows.append(_row("未识别选项 · %s" % code, MuTheme.ATTR_REQ_OK, "unknown"))
	if item.get("luck", false):
		rows.append(_row(str(EXC_LABELS["luck"]), MuTheme.ATTR_EXCELLENT, "excellent"))
	_append_set(rows, data)
	_append_reqs(rows, data)
	_append_meta(rows, item, data)
	return rows

## Title text + colour for the detail header.
## Green only when a true excellent option exists (not add/socket); +0 omitted.
static func title_info(item: Dictionary) -> Dictionary:
	var tpl := int(item.get("tplId", 0))
	var lvl := int(item.get("lvl", 0))
	var name := ServerRules.item_name(tpl)
	var has_exc := has_excellent_option(item)
	var text := ("卓越的 %s" % name) if has_exc else name
	if lvl > 0:
		text = "%s +%d" % [text, lvl]
	var color := MuTheme.ATTR_ADD
	var kind := "normal"
	if has_exc:
		color = MuTheme.ATTR_EXCELLENT
		kind = "excellent"
	elif lvl >= 7:
		color = MuTheme.ATTR_ENHANCE
		kind = "enhanced"
	else:
		color = MuTheme.TEXT_GOLD
		kind = "normal"
	return {"text": text, "color": color, "kind": kind}

static func has_excellent_option(item: Dictionary) -> bool:
	for raw in item.get("exc", []):
		var code := str(raw)
		if code.begins_with("add:") or code.begins_with("socket:") or code.begins_with("gem:") or code.begins_with("element:") or code.begins_with("word:"):
			continue
		return true
	return false

## Parse add / socket ranks and excellent codes from item.exc.
static func parse_exc(item: Dictionary) -> Dictionary:
	var add_n := 0
	var socket_n := 0
	var excellent: Array = []
	var unknown: Array = []
	for raw in item.get("exc", []):
		var code := str(raw)
		if code.begins_with("add:"):
			add_n = maxi(add_n, int(code.substr(4)))
		elif code.begins_with("socket:"):
			# socket:N — N is the filled-hole count (server may keep socket:1..N cumulatively).
			socket_n = maxi(socket_n, int(code.substr(7)))
		elif code.begins_with("gem:") or code.begins_with("element:") or code.begins_with("word:"):
			continue
		elif EXC_LABELS.has(code) or EXC_SHORT.has(code):
			excellent.append(code)
		else:
			unknown.append(code)
	return {"add": add_n, "socket": socket_n, "excellent": excellent, "unknown": unknown}

static func gems(item: Dictionary) -> Array[int]:
	var ids: Array[int] = []
	for code in item.get("exc", []):
		if str(code).begins_with("gem:"):
			ids.append(int(str(code).substr(4)))
	return ids

static func gem_bonus(id: int) -> String:
	var g: Dictionary = ServerRules.item_data(id).get("gem", {})
	if g.is_empty(): return ""
	return gem_stat(g.stat, int(g.value))

static func gem_stat(stat: String, value: int) -> String:
	return "%s +%d%s" % [{"atk":"攻击", "def":"防御", "hp":"生命", "crit":"暴击"}[stat], value, "%" if stat == "crit" else ""]

static func exc_short(code: String) -> String:
	if code.begins_with("word:"):
		return "符文之语 · " + code.trim_prefix("word:")
	if code.begins_with("element:"):
		return ELEMENTS.get(code.trim_prefix("element:"), "元素")
	if code.begins_with("gem:"):
		return ServerRules.item_name(int(code.substr(4)))
	if EXC_SHORT.has(code):
		return str(EXC_SHORT[code])
	if EXC_LABELS.has(code):
		return str(EXC_LABELS[code])
	return code

## One-line list text: `短剑 +9 · 追加+8 · 孔2 · 攻+2%` (no count).
static func compact_text(item: Dictionary) -> String:
	if item.is_empty():
		return ""
	var tpl := int(item.get("tplId", 0))
	var lvl := int(item.get("lvl", 0))
	var parts: PackedStringArray = []
	var name := ServerRules.item_name(tpl)
	if lvl > 0:
		parts.append("%s +%d" % [name, lvl])
	else:
		parts.append(name)
	var key := affinity(item)
	if ELEMENTS.has(key): parts.append(ELEMENTS[key])
	var parsed := parse_exc(item)
	var add_n := int(parsed.add)
	var socket_n := int(parsed.socket)
	if add_n > 0:
		parts.append("追加+%d" % (4 * add_n))
	if socket_n > 0:
		parts.append("孔%d" % socket_n)
	for code in parsed.excellent:
		parts.append(exc_short(str(code)))
	for code in parsed.unknown:
		parts.append(str(code))
	return " · ".join(parts)

## Bag tooltip / equip-row style: compact + always ` ×N`.
static func bag_line(item: Dictionary) -> String:
	if item.is_empty():
		return ""
	return "%s ×%d" % [compact_text(item), int(item.get("count", 1))]

## Multi-line enhance / gear summary: current config (refreshed after success sync).
static func config_summary(item: Dictionary) -> String:
	if item.is_empty():
		return ""
	var lines: PackedStringArray = []
	var info := title_info(item)
	lines.append(str(info.text))
	var lvl := int(item.get("lvl", 0))
	lines.append("强化 +%d" % lvl)
	var parsed := parse_exc(item)
	var add_n := int(parsed.add)
	var socket_n := int(parsed.socket)
	if add_n > 0:
		lines.append("追加 +%d（等级 %d）" % [4 * add_n, add_n])
	else:
		lines.append("追加 无")
	if socket_n > 0:
		lines.append("已镶嵌 %d 孔" % socket_n)
	else:
		lines.append("镶嵌 无")
	var exc_parts: PackedStringArray = []
	for code in parsed.excellent:
		exc_parts.append(exc_short(str(code)))
	for code in parsed.unknown:
		exc_parts.append(str(code))
	if item.get("luck", false):
		exc_parts.append(exc_short("luck"))
	if exc_parts.is_empty():
		lines.append("卓越 无")
	else:
		lines.append("卓越 · %s" % " · ".join(exc_parts))
	lines.append("最终属性以服务器同步为准")
	return "\n".join(lines)

## Colour for list / shop / prompt titles (same rules as detail title).
static func title_color(item: Dictionary) -> Color:
	return title_info(item).color

static func color_for_kind(kind: String) -> Color:
	match kind:
		"base":
			return MuTheme.ATTR_BASE
		"enhance":
			return MuTheme.ATTR_ENHANCE
		"add":
			return MuTheme.ATTR_ADD
		"socket":
			return MuTheme.ATTR_SOCKET
		"excellent":
			return MuTheme.ATTR_EXCELLENT
		"set":
			return MuTheme.ATTR_ADD
		"req_fail":
			return MuTheme.ATTR_REQ_FAIL
		"req", "meta", "unknown":
			return MuTheme.ATTR_REQ_OK
		"delta_up":
			return MuTheme.TEXT_OK
		"delta_down":
			return MuTheme.TEXT_WARN
		"delta_flat":
			return MuTheme.ATTR_REQ_OK
		_:
			return MuTheme.ATTR_BASE

static func _row(text: String, color: Color, kind: String) -> Dictionary:
	return {"text": text, "color": color, "kind": kind}

static func _append_base(rows: Array, data: Dictionary) -> void:
	if data.has("atkMin"):
		var lo := int(data.atkMin)
		var hi := int(data.get("atkMax", lo))
		rows.append(_row("攻击 %d–%d" % [lo, hi], MuTheme.ATTR_BASE, "base"))
	elif data.has("atk"):
		rows.append(_row("攻击 %d" % int(data.atk), MuTheme.ATTR_BASE, "base"))
	for pair in [["matk", "魔攻"], ["def", "防御"], ["speed", "攻速"], ["amount", "恢复"]]:
		if data.has(pair[0]):
			rows.append(_row("%s %d" % [pair[1], int(data[pair[0]])], MuTheme.ATTR_BASE, "base"))

static func _append_enhance(rows: Array, item: Dictionary) -> void:
	var lvl := int(item.get("lvl", 0))
	if lvl >= 1:
		rows.append(_row("强化 +%d" % lvl, MuTheme.ATTR_ENHANCE, "enhance"))

static func _append_set(rows: Array, data: Dictionary) -> void:
	if not data.has("setId"):
		return
	var set_id := int(data.setId)
	var rule: Dictionary = ServerRules.SETS.get(set_id, {})
	var worn := int(set_counts().get(set_id, 0))
	var title := str(rule.get("name", "套装 #%d" % set_id))
	rows.append(_row("%s   ·   已装备 %d 件" % [title, worn], MuTheme.ATTR_ADD, "set"))
	for tier in rule.get("bonuses", []):
		var parts := PackedStringArray()
		for key in SET_STATS:
			var value := int(tier.get(key, 0))
			if value > 0:
				parts.append("%s+%d%s" % [SET_STATS[key], value, "%" if key.ends_with("Pct") else ""])
		var active := worn >= int(tier.count)
		var text := "%s %d件   %s" % ["◆" if active else "◇", int(tier.count), "  ".join(parts)]
		rows.append(_row(text, SET_ACTIVE if active else Color("b4b2ae"), "set"))

static func _append_reqs(rows: Array, data: Dictionary) -> void:
	var level := 1
	var strength := 0
	var agility := 0
	var energy := 0
	var class_id := 1
	var app = _game_app()
	if app != null:
		level = int(app.level)
		strength = int(app.stat_str)
		agility = int(app.stat_agi)
		energy = int(app.stat_ene)
		class_id = int(app.my_class)
		var attrs: Dictionary = app.latest_attrs
		if attrs.has("level"):
			level = int(attrs.level)
		if attrs.has("str"):
			strength = int(attrs.str)
		if attrs.has("agi"):
			agility = int(attrs.agi)
		if attrs.has("ene"):
			energy = int(attrs.ene)
	if data.has("reqLevel"):
		var need := int(data.reqLevel)
		var ok := level >= need
		rows.append(_row("需要等级 %d" % need, _req_color(ok), "req" if ok else "req_fail"))
	for pair in [["reqStr", "力量", strength], ["reqAgi", "敏捷", agility], ["reqEne", "智力", energy]]:
		if data.has(pair[0]):
			var need2 := int(data[pair[0]])
			var ok2 := int(pair[2]) >= need2
			rows.append(_row("需要%s %d" % [pair[1], need2], _req_color(ok2), "req" if ok2 else "req_fail"))
	var allowed: Array = data.get("classes", [])
	if allowed is Array and not (allowed as Array).is_empty():
		var names: PackedStringArray = []
		var ok_class := false
		for c in allowed:
			var cid := int(c)
			names.append(ServerRules.class_name_of(cid))
			if cid == class_id:
				ok_class = true
		rows.append(_row("职业 · %s" % "/".join(names), _req_color(ok_class), "req" if ok_class else "req_fail"))

static func _append_meta(rows: Array, item: Dictionary, data: Dictionary) -> void:
	var count := int(item.get("count", 1))
	rows.append(_row("数量 %d" % count, MuTheme.ATTR_REQ_OK, "meta"))
	var price := int(data.get("price", 0))
	rows.append(_row("价格 %d 金币" % price, MuTheme.ATTR_REQ_OK, "meta"))

static func _req_color(ok: bool) -> Color:
	return MuTheme.ATTR_REQ_OK if ok else MuTheme.ATTR_REQ_FAIL

static func set_change_text(change: Dictionary) -> String:
	var before := int(change.before)
	var after := int(change.after)
	var direction := 1 if after > before else -1
	var parts := PackedStringArray()
	for key in SET_STATS:
		var value := int(change.stats.get(key, 0)) * direction
		if value:
			parts.append("%s%+d%s" % [SET_STATS[key], value, "%" if key.ends_with("Pct") else ""])
	return "%s %d→%d件 %s%d件档 %s" % [str(change.name).trim_suffix("套装"), before, after, "激活" if direction > 0 else "失去", maxi(before,after), " ".join(parts)]

static func set_counts() -> Dictionary:
	var counts := {}
	var app = _game_app()
	if app != null:
		for item in app.inventory.equip.values():
			var data := ServerRules.item_data(int(item.get("tplId", 0)))
			var id := int(data.get("setId", 0))
			if ServerRules.SETS.has(id):
				counts[id] = int(counts.get(id, 0)) + 1
	return counts

static func _game_app():
	var tree := Engine.get_main_loop()
	if tree is SceneTree:
		return (tree as SceneTree).root.get_node_or_null("GameApp")
	return null
