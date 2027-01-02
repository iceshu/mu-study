extends SceneTree

var failures := 0
var out := OS.get_environment("TOWER_OUT")

func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func shot(tag: String) -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	if not out.is_empty():
		var path := out.path_join("%s-%dx%d.png" % [tag, root.size.x, root.size.y])
		check(root.get_texture().get_image().save_png(path) == OK, path)

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app = root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_name = "Preview"
	for mid in ["lorencia", "devilsquare"]:
		app.map_id = mid
		app.my_pos = Vector2i(20,7) if mid == "devilsquare" else Vector2i(50,55)
		var world = load("res://scenes/map.tscn").instantiate()
		root.add_child(world)
		await process_frame
		var hud = world._hud
		hud._ensure_hud_phase2()
		var data := {"best": 38, "entry": 31, "seals": 53, "floor": 0, "remaining": 0, "free": 1, "fee": 0, "swept": false, "sweepPercent": 50}
		data.merge({"previewEnemy":"蜘蛛 ×4", "preview":"31 层 · 1162 金币 · 581 经验", "milestone":40, "milestoneGold":2500, "gemPercent":35,
			"sweepGold":11115, "sweepExp":5557, "affix":{"name":"狂怒", "hp":0, "attack":20, "reward":25}})
		data.shop = [{"tpl":37,"name":"守塔之戒","cost":30,"stats":"防御 +12   生命 +80"}, {"tpl":38,"name":"深渊王戒","cost":120,"stats":"防御 +18   攻击 +24   魔攻 +24"}]
		var ui
		if mid == "lorencia":
			hud.open_menu()
			await process_frame
			check(hud._tower_button.visible, "menu entry")
			hud._tower_button.pressed.emit()
			ui = hud.get_node("TowerUI")
		else:
			data.floor = 114
			data.best = 113
			data.entry = 111
			data.depth = {"name":"血怒", "hp":10, "attack":16, "reward":10}
			data.warning = "火焰精英"
			data.remaining = 3
			ui = hud.get_node("TowerBanner")
			for i in 3:
				world._on_aoi_spawn([{"id": 92000+i, "name": "哥布林", "tplId": 9, "x": 19+i, "y": 10, "kind": "monster", "hp": 473, "maxHp": 473}])
		app._on_frame(1115, 0, data)
		for dims in [Vector2i(1280,720), Vector2i(844,390)]:
			root.size = dims
			await shot("panel" if mid == "lorencia" else "hud")
			check(ui.visible and Rect2(Vector2.ZERO,Vector2(dims)).encloses(ui.panel.get_global_rect()), "fits %s" % dims)
			if mid == "lorencia":
				check(ui.primary.text.contains("31"), "server checkpoint")
				ui.shop.pressed.emit()
				await shot("shop")
				check(ui.buys[0].visible and not ui.buys[0].disabled and ui.buys[1].disabled and not ui.primary.visible, "shop affordability")
				ui.shop.pressed.emit()
				var deep := data.duplicate()
				deep.merge({"best":113,"entry":111,"milestone":120,"preview":"111 层 · 4578 金币 · 2289 经验","previewEnemy":"魔王扎坎 ×4","depth":{"name":"血怒","hp":10,"attack":16,"reward":10}}, true)
				app._on_frame(1115, 0, deep)
				await shot("endless")
				app._on_frame(1115, 0, data)
			check(ui.secondary.size.y >= 44 and not ui.secondary.disabled, "touch control")
		if mid == "lorencia":
			check(ui._milestone(38).contains("2500") and ui._sweep_hint(38).contains("11115"), "server rewards")
			var fresh := data.duplicate()
			fresh.best = 0
			fresh.milestone = 10
			app._on_frame(1115, 0, fresh)
			check(ui.secondary.disabled and ui._sweep_hint(0).contains("第 1 层"), "first clear unlock")
			data.free = 0
			data.fee = 5000
			data.swept = true
			app._on_frame(1115, 0, data)
			check(ui.secondary.disabled and ui.primary.text.contains("5000"), "sweep lock and paid price")
			check(ui._sweep_hint(38).contains("零点"), "daily reset hint")
			await shot("swept")
			ui.queue_free()
			hud.open_rank()
			var board = hud.get_node("RankUI")
			app._on_frame(1081, 0, {"ok":true, "entries":[], "tower":[{"rank":1,"name":"Preview","best":38,"class":1}]})
			board.tower_tab.pressed.emit()
			check(board.footer.visible, "tower rank tab shows own record")
			board.queue_free()
			hud.show_npc_dialog(7, "卡隆")
			hud._dialog_payload = {"eventId": "devilsquare"}
			hud._rebuild_dialog_actions()
			check(hud.dialog_actions.has_node("TowerEntry"), "Lorencia NPC entry")
		else:
			check(hud._map_title.text == "万魔塔", "tower map title")
			check(ui.primary.disabled, "cannot skip wave")
			data.remaining = 0
			app._on_frame(1115, 0, data)
			check(not ui.primary.disabled and ui.primary.text == "下一层", "next after clear")
			data.floor = 39
			data.best = 39
			data.canRepeat = true
			data.previewEnemy = "血色巫师长 ×1"
			data.previewGold = 4000
			data.previewExp = 750
			app._on_frame(1115, 0, data)
			check(ui.repeat.visible and ui.primary.text == "下一层", "milestone or retry")
			await shot("milestone")
			data.floor = 100
			app._on_frame(1115, 0, data)
			check(not ui.primary.disabled and ui.primary.text == "下一层", "continue beyond 100")
		world.queue_free()
		await process_frame
	print("tower_verify: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(1 if failures else 0)
