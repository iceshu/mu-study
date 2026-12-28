extends SceneTree

## G6 离线单测：1041 技能升级（skill_levels + 信号 + 飘字 + 角标 + 清空）。
## Run: godot --headless --path client/godot --script res://tests/skill_levelup_verify.gd

var failures := 0
var level_ups: Array = []

func check(ok: bool, message: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", message])
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var app: Node = root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_name = "我"
	app.map_id = "lorencia"
	app.my_class = 1
	ServerRules.SKILLS = {101: {"name": "烈火剑法"}, 102: {"name": "半月弯刀"}}
	ServerRules.CLASS_SKILL_ORDER = {1: [101, 102]}
	app._clear_skill_levels()
	app.skill_level_up.connect(func(skill_id: int, level: int) -> void:
		level_ups.append({"skillId": skill_id, "level": level})
	)

	check(Proto.S2C_SKILL_LEVEL_UP == 1041 and Proto.S2C_SKILL_SYNC == 1042, "proto 1041/1042")
	check(app.skill_level(102) == 0, "default learnable skill level is 0 (unlearned)")
	check(app.skill_level(0) == 1 and app.skill_learned(0), "innate basic defaults to learned lv1")

	var hud: Control = load("res://scripts/ui/mu_hud.gd").new()
	root.add_child(hud)
	await process_frame
	var pad: RefCounted = hud._skill_pad
	check(pad != null, "skill pad exists")
	check(pad.skill_badge_text(1) == "锁", "unlearned 102 shows lock badge")
	check(pad.skill_badge_text(0) == "锁", "unlearned 101 shows lock badge")

	# —— 1041 正常路径 ——
	var version_before: int = app.skill_levels_version
	app._dispatch_frame(Proto.S2C_SKILL_LEVEL_UP, 1, {"skillId": 102, "level": 2})
	check(app.skill_level(102) == 2, "1041 stores level 2")
	check(app.skill_levels_version == version_before + 1, "1041 bumps skill_levels_version")
	check(level_ups.size() == 1 and int(level_ups[0]["skillId"]) == 102 and int(level_ups[0]["level"]) == 2, "1041 emits skill_level_up(102, 2)")
	check(pad.skill_badge_text(1) == "Lv2", "badge Lv2 for 102 slot")
	check(pad.skill_badge_text(0) == "锁", "101 still locked")
	# 静态画布 key 含 version，_process 一帧后应刷新。
	await process_frame
	check(hud._static_key.size() >= 4 and int(hud._static_key[3]) == app.skill_levels_version, "static key carries skill_levels_version")

	# —— 1041 非法载荷忽略（skillId 0 合法：普攻可升级）——
	level_ups.clear()
	app._dispatch_frame(Proto.S2C_SKILL_LEVEL_UP, 2, {"skillId": -1, "level": 2})
	app._dispatch_frame(Proto.S2C_SKILL_LEVEL_UP, 3, {"skillId": 102, "level": 0})
	app._dispatch_frame(Proto.S2C_SKILL_LEVEL_UP, 4, {"skillId": 102, "level": 4})
	app._dispatch_frame(Proto.S2C_SKILL_LEVEL_UP, 5, "junk")
	check(app.skill_level(102) == 2 and level_ups.is_empty(), "invalid 1041 ignored")

	# —— 飘字 ——
	var float_node: Control = hud.get_node_or_null("SkillLevelUpFloat")
	check(float_node != null, "SkillLevelUpFloat attached")
	if float_node == null:
		_finish()
		return
	check(float_node.levelup_text(102, 2) == "半月弯刀 Lv2", "float text 半月弯刀 Lv2")
	# 1041 已通过信号产生一个飘字（端到端接线证明）。
	var labels: Array = []
	for child in float_node.get_children():
		if child is Label:
			labels.append(child)
	check(labels.size() == 1 and str(labels[0].text) == "半月弯刀 Lv2", "1041 signal spawns one float label")
	# 多次升级叠放不覆盖。
	float_node.show_levelup(101, 3)
	await process_frame
	labels.clear()
	for child in float_node.get_children():
		if child is Label:
			labels.append(child)
	var stacked := false
	if labels.size() == 2:
		stacked = labels[0].position.y != labels[1].position.y
	check(labels.size() == 2 and stacked, "two floats stacked at different y")

	# —— end_session 清空 ——
	app.end_session()
	check(app.skill_levels.is_empty() and app.skill_level(102) == 0, "end_session clears skill_levels")
	check(pad.skill_badge_text(1) == "锁", "lock badge restored after end_session")

	hud.queue_free()
	await process_frame
	_finish()

func _finish() -> void:
	print("skill_levelup_verify: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)
