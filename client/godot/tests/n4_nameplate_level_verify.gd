extends SceneTree

## N4: monster nameplate level from region online/offline; no Lv.12 invent.
## Run: xvfb-run -a ~/workspace/tools/godot/godot --path client/godot --audio-driver Dummy --rendering-method gl_compatibility --script res://tests/n4_nameplate_level_verify.gd
const EV := preload("res://scripts/game/entity_view.gd")
const Region := preload("res://scripts/game/darkforest_region.gd")

var failures := 0

func check(ok: bool, text: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", text])
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("_run")

func _assert_level_for(map_id: String, offline: bool, monster_name: String, expect_level: int, tag: String) -> void:
	var app := root.get_node("GameApp")
	app.map_id = map_id
	app.offline = offline
	var ev = EV.new()
	ev.setup_logical(88001, monster_name, 20, 20, 1, 1)
	var spec: Dictionary = ev.monster_spec()
	check(not spec.is_empty(), "%s monster_spec non-empty" % tag)
	check(int(spec.get("level", -1)) == expect_level, "%s spec.level == %d" % [tag, expect_level])
	ev._build_label()
	check(ev._label != null, "%s _label exists" % tag)
	if ev._label != null:
		var expect_text := "Lv.%d %s" % [expect_level, monster_name]
		check(ev._label.text == expect_text, "%s nameplate '%s'" % [tag, ev._label.text])
		check(not ev._label.text.begins_with("Lv.12 "), "%s no Lv.12 invent" % tag)
	ev.free()

func _assert_no_invented_level(map_id: String, offline: bool, tag: String) -> void:
	var app := root.get_node("GameApp")
	app.map_id = map_id
	app.offline = offline
	var ev = EV.new()
	ev.setup_logical(88002, "不存在的怪", 20, 20, 1, 1)
	check(ev.monster_spec().is_empty(), "%s unknown monster empty spec" % tag)
	ev._build_label()
	check(ev._label != null, "%s _label exists" % tag)
	if ev._label != null:
		check(ev._label.text == "不存在的怪", "%s name only (got '%s')" % [tag, ev._label.text])
		check(not ("Lv.12" in ev._label.text), "%s no Lv.12 invent" % tag)
	ev.free()

func _run() -> void:
	var app := root.get_node("GameApp")
	app.my_entity_id = 1
	app.my_pos = Vector2i(20, 20)
	app.hp = 100
	app.max_hp = 100

	var monsters: Array = Region.read_data().get("monsters", [])
	check(not monsters.is_empty(), "darkforest region has monsters")
	var sample: Dictionary = monsters[0] if not monsters.is_empty() else {}
	var sample_name := str(sample.get("name", ""))
	var sample_level := int(sample.get("level", -1))
	check(sample_name != "" and sample_level > 0, "sample monster name/level usable")

	# Online and offline must resolve the same region level for the same map/monster.
	_assert_level_for("darkforest", false, sample_name, sample_level, "online darkforest")
	_assert_level_for("darkforest", true, sample_name, sample_level, "offline darkforest")

	# Maps that previously gated region specs behind GameApp.offline.
	for map_id in ["calmness", "kalima", "karutan"]:
		var region_script := load("res://scripts/game/%s_region.gd" % map_id)
		var rows: Array = region_script.read_data().get("monsters", [])
		check(not rows.is_empty(), "%s region monsters" % map_id)
		if rows.is_empty():
			continue
		var row: Dictionary = rows[0]
		_assert_level_for(map_id, false, str(row.name), int(row.level), "online %s" % map_id)
		_assert_level_for(map_id, true, str(row.name), int(row.level), "offline %s" % map_id)

	# Lorencia has no region monster table -> never invent Lv.12.
	_assert_no_invented_level("lorencia", false, "online lorencia unknown")
	_assert_no_invented_level("lorencia", true, "offline lorencia unknown")

	print("n4_nameplate_level_verify: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)
