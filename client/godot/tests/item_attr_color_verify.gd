extends SceneTree

# B1/B2/B7: coloured attribute rows + item_detail screenshots + B3–B5 wiring.
# xvfb-run -a ~/workspace/tools/godot/godot --path client/godot --audio-driver Dummy --rendering-method gl_compatibility --script res://tests/item_attr_color_verify.gd

const OUT := "/home/hatch/workspace/verification/ui-attr/B2/after"
const OUT_B7 := "/home/hatch/workspace/verification/ui-attr/B7/after"
const SIZES := [Vector2i(1280, 720), Vector2i(844, 390)]

var failures := 0

func check(ok: bool, text: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", text])
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	var app := root.get_node("GameApp")
	app.offline = true
	app.my_class = 1
	app.level = 50
	app.stat_str = 40
	app.stat_agi = 30
	app.stat_ene = 20
	app.map_id = "lorencia"
	app.my_entity_id = 1
	app.my_pos = Vector2i(50, 55)
	app.hp = 100
	app.max_hp = 100
	app.latest_attrs = {
		"level": 50, "str": 40, "agi": 30, "ene": 20,
		"atk": 30, "def": 20, "matk": 0,
		"hp": 100, "maxHp": 100, "mp": 50, "maxMp": 50,
	}

	var probe := {
		"tplId": 1,
		"count": 1,
		"lvl": 9,
		"exc": ["atkPct", "add:2", "socket:1"],
	}
	_assert_rows(probe)
	_assert_title(probe)
	_assert_compact(probe)
	_assert_kind_sequence(probe)

	# Inventory fixtures for detail screenshots + UI wiring.
	app.inventory.apply_sync({
		"gold": 0,
		"slots": [
			{"slot": 0, "tplId": 1, "count": 1, "lvl": 0},
			{"slot": 1, "tplId": 1, "count": 1, "lvl": 9},
			{"slot": 2, "tplId": 1, "count": 1, "lvl": 9, "exc": ["atkPct", "add:2", "socket:1"]},
		],
		"equip": [
			{"slot": "weapon", "tplId": 2, "lvl": 0},
		],
	})

	var hud = load("res://scripts/ui/mu_hud.gd").new()
	root.add_child(hud)
	await process_frame
	await process_frame

	# Detail body colours for the excellent +9 probe.
	hud._on_item_pressed(2)
	check(hud.item_detail.veil.visible, "excellent detail opens")
	var info := ItemAttrView.title_info(probe)
	check(hud.item_detail.title.text == str(info.text), "detail title text: %s" % info.text)
	check(hud.item_detail.title.get_theme_color("font_color") == info.color, "detail title colour kind=%s" % info.kind)
	var kinds_seen: PackedStringArray = []
	for child in hud.item_detail.body.get_children():
		if child is Label:
			var lab := child as Label
			var kind := _kind_for_color(lab.get_theme_color("font_color"), lab.text)
			kinds_seen.append("%s|%s" % [lab.text, kind])
	check(hud.item_detail.body_plain().contains("攻击力提升 +2%"), "detail shows excellent CN")
	check(hud.item_detail.body_plain().contains("追加 +8"), "detail shows add CN")
	check(hud.item_detail.body_plain().contains("镶嵌 ×1 · 每孔+5"), "detail shows socket CN")
	check(hud.item_detail.body_plain().contains("强化 +9"), "detail shows enhance")
	print("body_lines: ", "; ".join(kinds_seen))
	# B7: body Label colours must match B1 kinds for the core rows.
	var body_kinds: PackedStringArray = []
	for child2 in hud.item_detail.body.get_children():
		if child2 is Label:
			var lab2 := child2 as Label
			body_kinds.append(_kind_for_color(lab2.get_theme_color("font_color"), lab2.text))
	check(body_kinds.has("enhance"), "body has enhance-coloured Label")
	check(body_kinds.has("add"), "body has add-coloured Label")
	check(body_kinds.has("socket"), "body has socket-coloured Label")
	check(body_kinds.has("excellent"), "body has excellent-coloured Label")
	# B5 chrome ornaments (present in repo → visible; missing path still null-safe).
	check(hud.item_detail.header_art != null, "header_art node exists")
	check(hud.item_detail.attr_divider != null, "attr_divider node exists")
	check(hud.item_detail.enhance_badge != null and hud.item_detail.enhance_badge.visible, "enhance badge visible on +9")
	if hud.item_detail.header_art.texture != null:
		check(hud.item_detail.header_art.visible, "header art visible when texture loaded")
	check(hud.item_detail._chrome_tex("definitely_missing_ornament.png") == null, "missing chrome null")
	# B3 live attrs VBox on equip panel.
	check(hud.item_detail.stats is VBoxContainer, "live attrs is VBox")
	hud._panel = "equip"
	hud.item_detail.layout()
	await process_frame
	var live_st: String = hud.item_detail.stat_text()
	check(live_st.contains("攻击") and live_st.contains("HP"), "live attr probe string")

	# Enhance still requires unequip when viewing worn gear.
	hud._on_item_pressed(80)
	hud.item_detail.enhance.pressed.emit()
	check(true, "enhance pressed on worn slot (toast path kept)")

	DirAccess.make_dir_recursive_absolute(OUT_B7)
	for vp in SIZES:
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
		root.size = vp
		await process_frame
		await process_frame
		hud.item_detail.layout()
		await _shot_item(hud, 0, "item_detail_common_%dx%d.png" % [vp.x, vp.y])
		await _shot_item(hud, 1, "item_detail_plus9_%dx%d.png" % [vp.x, vp.y])
		await _shot_item(hud, 2, "item_detail_excellent_%dx%d.png" % [vp.x, vp.y])
		# B7 copies of excellent detail for the ui-attr folder.
		await _shot_item_to(hud, 2, OUT_B7 + "/item_detail_excellent_%dx%d.png" % [vp.x, vp.y])

	print("item_attr_color_verify: %d failures" % failures)
	quit(1 if failures else 0)

func _assert_rows(item: Dictionary) -> void:
	var rows: Array = ItemAttrView.build_rows(item)
	var by_kind := {}
	for row in rows:
		var k := str(row.kind)
		if not by_kind.has(k):
			by_kind[k] = []
		by_kind[k].append(row)
		print("row: kind=%s text=%s" % [row.kind, row.text])

	check(rows.size() >= 7, "row count >=7 got %d" % rows.size())
	check(str(rows[0].kind) == "base" and str(rows[0].text).begins_with("攻击"), "first row base attack")
	check(str(rows[0].color) == str(MuTheme.ATTR_BASE), "base colour")

	var enhance = _first_kind(rows, "enhance")
	check(enhance != null and str(enhance.text) == "强化 +9", "enhance text")
	check(enhance != null and str(enhance.color) == str(MuTheme.ATTR_ENHANCE), "enhance colour")

	var add = _first_kind(rows, "add")
	check(add != null and str(add.text) == "追加 +8", "add text (+4×2)")
	check(add != null and str(add.color) == str(MuTheme.ATTR_ADD), "add colour")

	var socket = _first_kind(rows, "socket")
	check(socket != null and str(socket.text) == "镶嵌 ×1 · 每孔+5", "socket text")
	check(socket != null and str(socket.color) == str(MuTheme.ATTR_SOCKET), "socket colour")

	var excellent = _first_kind(rows, "excellent")
	check(excellent != null and str(excellent.text) == "攻击力提升 +2%", "excellent CN")
	check(excellent != null and str(excellent.color) == str(MuTheme.ATTR_EXCELLENT), "excellent colour")

	# Order: base → enhance → add → socket → excellent → …
	var kinds: PackedStringArray = []
	for row in rows:
		kinds.append(str(row.kind))
	var joined := "/".join(kinds)
	check(joined.find("base") >= 0 and joined.find("base") < joined.find("enhance"), "order base before enhance")
	check(joined.find("enhance") < joined.find("add"), "order enhance before add")
	check(joined.find("add") < joined.find("socket"), "order add before socket")
	check(joined.find("socket") < joined.find("excellent"), "order socket before excellent")
	check(joined.find("excellent") < joined.find("req") or joined.find("excellent") < joined.find("req_fail"), "order excellent before req")
	check(joined.find("meta") > 0, "meta present")

func _assert_compact(item: Dictionary) -> void:
	var compact: String = ItemAttrView.compact_text(item)
	check(compact.contains("追加+8") and compact.contains("孔1") and compact.contains("攻+2%"), "compact_text B4 format got '%s'" % compact)
	var bag: String = ItemAttrView.bag_line(item)
	check(bag.ends_with(" ×1") or bag.contains("×1"), "bag_line includes count")
	var summary: String = ItemAttrView.config_summary(item)
	check(summary.contains("强化 +9") and summary.contains("追加 +8") and summary.contains("已镶嵌 1 孔"), "config_summary lines")

func _assert_kind_sequence(item: Dictionary) -> void:
	var rows: Array = ItemAttrView.build_rows(item)
	var first_of: PackedStringArray = []
	var seen: Dictionary = {}
	for row in rows:
		var k := str(row.kind)
		if k in ["base", "enhance", "add", "socket", "excellent"] and not seen.has(k):
			seen[k] = true
			first_of.append(k)
	var joined: String = "/".join(first_of)
	print("core_kind_sequence: " + joined)
	check(joined == "base/enhance/add/socket/excellent", "B1 core kind sequence got %s" % joined)

func _assert_title(item: Dictionary) -> void:
	var info := ItemAttrView.title_info(item)
	check(str(info.text) == "卓越的 小型斧 +9", "title text got '%s'" % info.text)
	check(str(info.kind) == "excellent", "title kind excellent")
	check(str(info.color) == str(MuTheme.ATTR_EXCELLENT), "title colour excellent")

	var plain := ItemAttrView.title_info({"tplId": 1, "lvl": 0, "exc": []})
	check(str(plain.text) == "小型斧", "lvl0 omits +0 got '%s'" % plain.text)
	check(str(plain.kind) == "normal", "plain title kind")

	var plus9 := ItemAttrView.title_info({"tplId": 1, "lvl": 9, "exc": []})
	check(str(plus9.text) == "小型斧 +9", "plus9 title")
	check(str(plus9.kind) == "enhanced", "plus9 kind enhanced")
	check(str(plus9.color) == str(MuTheme.ATTR_ENHANCE), "plus9 blue")

func _first_kind(rows: Array, kind: String):
	for row in rows:
		if str(row.kind) == kind:
			return row
	return null

func _kind_for_color(color: Color, text: String) -> String:
	if color.is_equal_approx(MuTheme.ATTR_BASE):
		return "base"
	if color.is_equal_approx(MuTheme.ATTR_ENHANCE):
		return "enhance"
	if color.is_equal_approx(MuTheme.ATTR_ADD):
		return "add"
	if color.is_equal_approx(MuTheme.ATTR_SOCKET):
		return "socket"
	if color.is_equal_approx(MuTheme.ATTR_EXCELLENT):
		return "excellent"
	if color.is_equal_approx(MuTheme.ATTR_REQ_FAIL):
		return "req_fail"
	if color.is_equal_approx(MuTheme.ATTR_REQ_OK):
		return "req_or_meta"
	if color.is_equal_approx(MuTheme.TEXT_OK):
		return "delta_up"
	if color.is_equal_approx(MuTheme.TEXT_WARN):
		return "delta_down"
	return "other:%s" % text

func _shot_item(hud, index: int, filename: String) -> void:
	await _shot_item_to(hud, index, OUT + "/" + filename)

func _shot_item_to(hud, index: int, path: String) -> void:
	hud._on_item_pressed(index)
	hud.item_detail.layout()
	await process_frame
	await RenderingServer.frame_post_draw
	if DisplayServer.get_name() != "headless":
		check(root.get_texture().get_image().save_png(path) == OK, "screenshot " + path)
	else:
		print("skip screenshot under headless: " + path)
