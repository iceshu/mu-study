extends SceneTree

var app: Node
var failures := 0
var sent := {}

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, msg: String) -> void:
	print("PASS: " if ok else "FAIL: ",msg)
	if not ok: failures += 1

func sync(key: String, gold: int) -> void:
	var view := {"token":key+"-quote","gold":5000,"bonus":25,"weakness":{
		"fire":["蜘蛛","蘑菇怪","食人花","雪虫","寒冰魔","冰后","冰之魔犬","冰之魔象","冰之巨魔","冰之魔蛛","冰霜巨蛛","雪人","雪人王","树妖","毒树妖","残忍的树妖","寒冰巨人","丛林树精灵"],
		"ice":["幼龙兽","猎犬怪","毒牛怪"],"lightning":["巫师","骷髅战士"],"poison":["牛怪","巨人"]}}
	app.inventory.apply_sync({"gold":gold,"slots":[],"equip":[{"slot":"weapon","tplId":5,"lvl":8,"exc":["element:"+key],"attune":view}]})

func run() -> void:
	app = root.get_node("GameApp")
	app.offline = true
	app.inventory_command_requested.connect(func(cmd,p):
		if cmd == 1196: sent=p)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	for size in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = size
		await process_frame
		app.map_id = "lorencia"
		sync("ice",42000)
		var ui = load("res://scripts/ui/enhance_ui.gd").new()
		root.add_child(ui)
		for i in 5: await process_frame
		check(root.get_visible_rect().encloses(ui.element_tab.get_global_rect()),"tab reachable")
		ui.element_tab.pressed.emit()
		var tab = ui.element
		check(tab.action.disabled and tab.cost.text.contains("切换元素需 5000"),"same element blocked; switch fee visible")
		tab.choices.get_child(0).pressed.emit()
		for i in 6: await process_frame
		check(tab.targets.text.contains("蜘蛛") and not tab.action.disabled,"weakness preview")
		check(tab.local_targets.fire == PackedStringArray(["蜘蛛"]) and tab.local_targets.ice.has("幼龙兽") and tab.local_targets.lightning.has("巫师") and tab.local_targets.poison.has("巨人"),"four local counters")
		check(tab.weapon.text.contains("寒冰   →   烈火") and tab.cost.text.contains("37000") and app.inventory.gold == 42000 and sent.is_empty(),"preview without spending")
		check(tab.equipped == "ice" and tab.total_targets.fire == 18 and tab.weapon.text.contains("不再克制：幼龙兽"),"preview distinguishes equipped targets")
		check(tab.targets.text.contains("100 → 125") and tab.targets.text.contains("本图：蜘蛛    |    其余") and tab.cost.text.contains("费用 5000"),"damage example, local split and price")
		check(tab.zone.text.contains("克制 3 → 1 种") and tab.widest == 3 and tab.weapon.text.contains("幼龙兽、猎犬怪、毒牛怪"),"compare coverage and list lost weaknesses")
		check(tab.action.text.contains("5000"),"confirm shows quoted price")
		for label in [tab.zone, tab.cost, tab.weapon]:
			check(label.get_line_count() == 1 and label.get_theme_font("font").get_string_size(label.text,HORIZONTAL_ALIGNMENT_LEFT,-1,label.get_theme_font_size("font_size")).x <= label.size.x,"preview fits: " + label.text)
		check(root.get_visible_rect().encloses(ui.panel.get_global_rect()),"panel fits")
		check(tab.targets.size.y <= tab.targets.get_parent().size.y,"full fire chart visible")
		for b in tab.find_children("*","Button",true,false):
			check(ui.panel.get_global_rect().encloses(b.get_global_rect()) and b.size.y >= 44,"button fits: "+b.name)
		await RenderingServer.frame_post_draw
		var path := OS.get_environment("ELEMENT_SHOTS")
		if path.is_empty(): path = "user://"
		check(root.get_texture().get_image().save_png(path.path_join("element_%dx%d.png" % [size.x,size.y]))==OK,"screenshot")
		app.map_id = "noria"
		for i in 2: await process_frame
		check(tab.zone.text.contains("克制 0 → 2 种") and not tab.weapon.text.contains("不再克制"),"map change updates gains and losses")
		app.map_id = "unknown"
		for i in 2: await process_frame
		check(tab.zone.text.contains("暂无") and tab.widest == 0 and tab.targets.text.contains("本图：暂无匹配记录") and tab.local_targets.fire.is_empty() and tab.targets.text.contains("蜘蛛"),"unknown zone keeps full chart")
		tab.action.pressed.emit()
		check(sent=={"element":"fire","token":"ice-quote"},"quote only")
		sent = {}
		tab.busy = true
		app._inventory_handler.gear_result(1197,{"ok":true})
		check(tab.awaiting_sync and app.inventory.gold==42000,"await sync")
		sync("fire",37000)
		check(not tab.busy and tab.action.disabled and tab.weapon.text.contains("烈火"),"authoritative update")
		sync("fire",100)
		check(tab.action.disabled and tab.cost.text.contains("还差 4900"),"switch shortfall before selection")
		app.map_id = "raklion"
		tab.choose("poison")
		check(tab.targets.text.contains("不再克制：冰之魔犬、冰之魔象、冰之巨魔、冰之魔蛛、冰霜巨蛛"),"long loss list moves to scrollable chart")
		check(tab.action.disabled and tab.cost.text.contains("4900") and tab.action.text.contains("4900"),"insufficient funds")
		var fresh: Dictionary = app.inventory.equip.weapon.duplicate(true)
		fresh.exc = []
		fresh.attune.bonus = 17
		fresh.attune.gold = 7500
		app.inventory.apply_sync({"gold":7500,"slots":[],"equip":[fresh]})
		check(tab.weapon.text.contains("首次附魔") and tab.targets.text.contains("100 → 117") and tab.cost.text.contains("附魔后 0") and tab.action.text.contains("7500") and not tab.action.disabled,"first enchant uses live quote at exact balance")
		ui.switch_element()
		check(ui.confirm.visible and not tab.visible,"return to enhancement")
		ui.queue_free()
		await process_frame
	var hud = load("res://scripts/ui/mu_hud.gd").new()
	root.add_child(hud)
	for i in 5: await process_frame
	sync("ice",42000)
	hud.item_detail.show_item(80)
	check(hud.item_detail.enhance.visible and hud.item_detail.enhance.text=="附魔", "worn weapon entry")
	hud.item_detail.enhance.pressed.emit()
	var opened := false
	for child in hud.get_children():
		if child.has_method("switch_element"): opened = child.element.visible
	check(opened,"equipped weapon opens attunement directly")
	var host := Node3D.new()
	root.add_child(host)
	var fx := DamagePopFx.new()
	fx.spawn(host,125,0,"fire")
	check(host.get_child(0).modulate == ItemAttrView.TINT.fire,"server hit tint")
	print("element_verify: ","PASS" if failures==0 else "FAIL")
	quit(1 if failures else 0)
