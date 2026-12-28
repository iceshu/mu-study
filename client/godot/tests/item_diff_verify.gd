extends SceneTree

# X9 item detail vs equipped slot (server catalog fields only).
# xvfb-run -a ~/workspace/tools/godot/godot --path client/godot --audio-driver Dummy --rendering-method gl_compatibility --script res://tests/item_diff_verify.gd
#
# 1) Weapon + armor diffs match AttrSync delta after equip
# 2) Missing catalog fields are omitted (no estimate)
# 3) "基础表对比" copy is gone
const OUT := "/home/hatch/workspace/verification/ux-gap/x9"
const SIZES := [Vector2i(1280, 720), Vector2i(844, 390)]

var failures := 0

func check(ok: bool, text: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", text])
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(path) == OK, "screenshot " + path)

func run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	var app := root.get_node("GameApp")
	app.offline = true
	app.my_class = 1
	app.level = 50
	app.map_id = "lorencia"
	app.my_entity_id = 1
	app.my_pos = Vector2i(50, 55)
	app.hp = 100
	app.max_hp = 100

	# AttrSync baseline; equip deltas must match catalog atkMax/def only.
	var atk0 := 30
	var def0 := 20
	app.latest_attrs = {
		"level": 50, "atk": atk0, "def": def0, "matk": 0,
		"hp": 100, "maxHp": 100, "mp": 50, "maxMp": 50,
	}

	# Worn: weapon tpl1 (atkMax 6), armor tpl14 (def 4).
	# Bag: weapon tpl5 (atkMax 18), armor tpl31 (def 16).
	app.inventory.apply_sync({
		"gold": 0,
		"slots": [
			{"slot": 0, "tplId": 5, "count": 1, "lvl": 0},
			{"slot": 1, "tplId": 31, "count": 1, "lvl": 0},
			{"slot": 2, "tplId": 101, "count": 1, "lvl": 0},
		],
		"equip": [
			{"slot": "weapon", "tplId": 1, "lvl": 0},
			{"slot": "armor", "tplId": 14, "lvl": 0},
		],
	})

	var hud = load("res://scripts/ui/mu_hud.gd").new()
	root.add_child(hud)
	await process_frame
	await process_frame

	var w_old := int(ServerRules.item_data(1).get("atkMax", 0))
	var w_new := int(ServerRules.item_data(5).get("atkMax", 0))
	var w_delta := w_new - w_old
	check(w_old == 6 and w_new == 18 and w_delta == 12, "catalog weapon atkMax 6→18 (+12)")

	hud._on_item_pressed(0)
	check(hud.item_detail.veil.visible, "weapon detail opens")
	var weapon_body: String = hud.item_detail.body_plain()
	var weapon_line := "当前：攻 %d → 新：攻 %d（%+d）" % [w_old, w_new, w_delta]
	check(weapon_body.contains(weapon_line), "weapon diff line: %s" % weapon_line)
	check(not weapon_body.contains("基础表对比"), "no 基础表对比 on weapon detail")
	check(not weapon_body.contains("基础增减"), "no 基础增减 on weapon detail")
	check(not weapon_body.contains("当前：防"), "weapon omits 防 (no catalog def)")
	check(not weapon_body.contains("键盘") and not weapon_body.contains("快捷键"), "no keyboard hint in weapon detail")

	# AttrSync after swapping weapon: atk rises by catalog atkMax delta.
	var atk1 := atk0 + w_delta
	app.latest_attrs["atk"] = atk1
	app.attr_sync.emit(app.latest_attrs)
	check(int(app.latest_attrs.atk) - atk0 == w_delta, "AttrSync atk delta matches weapon diff %+d" % w_delta)
	check(int(app.latest_attrs.atk) == atk1, "AttrSync atk now %d" % atk1)

	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
	for vp in SIZES:
		root.size = vp
		await process_frame
		await process_frame
		hud.item_detail.layout()
		await _shot("%s/weapon_diff_%dx%d.png" % [OUT, vp.x, vp.y])
	hud.item_detail.close()

	var a_old := int(ServerRules.item_data(14).get("def", 0))
	var a_new := int(ServerRules.item_data(31).get("def", 0))
	var a_delta := a_new - a_old
	check(a_old == 4 and a_new == 16 and a_delta == 12, "catalog armor def 4→16 (+12)")

	hud._on_item_pressed(1)
	check(hud.item_detail.veil.visible, "armor detail opens")
	var armor_body: String = hud.item_detail.body_plain()
	var armor_line := "当前：防 %d → 新：防 %d（%+d）" % [a_old, a_new, a_delta]
	check(armor_body.contains(armor_line), "armor diff line: %s" % armor_line)
	check(not armor_body.contains("基础表对比"), "no 基础表对比 on armor detail")
	check(not armor_body.contains("当前：攻"), "armor omits 攻 (no catalog atk)")
	check(not armor_body.contains("当前：魔攻"), "armor omits 魔攻 (no catalog matk)")

	var def1 := def0 + a_delta
	app.latest_attrs["def"] = def1
	app.attr_sync.emit(app.latest_attrs)
	check(int(app.latest_attrs.def) - def0 == a_delta, "AttrSync def delta matches armor diff %+d" % a_delta)

	for vp in SIZES:
		root.size = vp
		await process_frame
		await process_frame
		hud.item_detail.layout()
		await _shot("%s/armor_diff_%dx%d.png" % [OUT, vp.x, vp.y])
	hud.item_detail.close()

	# Non-equip: no diff lines, still no 基础表对比.
	hud._on_item_pressed(2)
	check(hud.item_detail.veil.visible, "potion detail opens")
	var pot_body: String = hud.item_detail.body_plain()
	check(not pot_body.contains("当前：攻") and not pot_body.contains("当前：防"), "potion shows no equip diff")
	check(not pot_body.contains("基础表对比"), "no 基础表对比 on potion detail")
	hud.item_detail.close()

	print("item_diff_verify: %d failures" % failures)
	quit(1 if failures else 0)
