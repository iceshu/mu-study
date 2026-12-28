extends SceneTree
const OUT := "/home/hatch/workspace/verification/bag-equip"
var failures := 0
var commands: Array = []
func check(ok: bool, text: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL",text])
	if not ok: failures += 1
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var app := root.get_node("GameApp")
	app.offline = true
	app.inventory_command_requested.connect(func(cmd: int, payload: Dictionary) -> void: commands.append([cmd,payload]))
	app.latest_attrs.clear()
	var slots: Array = []
	var index := 0
	for key in ServerRules.ITEMS:
		slots.append({"slot":index,"tplId":int(key),"count":3,"lvl":2})
		index += 1
	app.inventory.apply_sync({"slots":slots,"equip":[{"slot":"weapon","tplId":1},{"slot":"armor","tplId":14}],"gold":12345})
	var hud = load("res://scripts/ui/mu_hud.gd").new()
	root.add_child(hud)
	await process_frame
	for key in ServerRules.ITEMS:
		check(hud.item_detail.texture(int(key)) != null,"icon %s" % key)
	hud._debug_build_override = true
	check(hud.item_detail.stat_text().contains("攻击 1–6") and hud.item_detail.stat_text().contains("离线"),"offline equipment-only table stats")
	hud._debug_build_override = null
	for tpl in [2,14,101]:
		for i in app.inventory.bag:
			if int(app.inventory.bag[i].tplId) == tpl:
				hud._on_item_pressed(i)
				check(hud.item_detail.veil.visible,"detail opens %d" % tpl)
				var plain: String = hud.item_detail.body_plain()
				var stats_ok := true
				for part in ServerRules.item_stats(tpl).split(" · "):
					if not plain.contains(part):
						stats_ok = false
						break
				check(stats_ok, "table stats %d" % tpl)
	app.latest_attrs = {"level":23,"atk":47,"def":29,"matk":13,"hp":145,"maxHp":200,"mp":62,"maxMp":100}
	app.attr_sync.emit(app.latest_attrs)
	check(hud.item_detail.stat_text().contains("攻击 47  防御 29") and hud.item_detail.stat_text().contains("HP 145/200"),"latest AttrSync exact stats")
	hud._on_item_pressed(1)
	hud.item_detail.action.pressed.emit()
	check(commands.back()[0] == Proto.C2S_EQUIP and commands.back()[1] == {"slot":1},"equip routes activate_bag_slot")
	hud._on_item_pressed(80)
	hud.item_detail.action.pressed.emit()
	check(commands.back()[0] == Proto.C2S_UNEQUIP and commands.back()[1] == {"equipSlot":"weapon"},"unequip routes send_unequip")
	hud.use_hp_potion()
	check(commands.back()[0] == Proto.C2S_USE_ITEM and commands.back()[1] == {"tplId":101},"red potion existing protocol")
	hud.use_mp_potion()
	check(commands.back()[1] == {"tplId":102},"blue potion existing protocol")
	# quick_potion 有 0.3 秒同种药水冷却，直接连按会被吞掉，断言先等冷却过去。
	await create_timer(0.35).timeout
	var key_e := InputEventKey.new()
	key_e.keycode = KEY_E
	key_e.pressed = true
	hud._input(key_e)
	check(commands.back()[1] == {"tplId":102},"E key drinks blue potion")
	await create_timer(0.35).timeout
	var key_q := InputEventKey.new()
	key_q.keycode = KEY_Q
	key_q.pressed = true
	hud._input(key_q)
	check(commands.back()[1] == {"tplId":101},"Q key drinks red potion")
	hud.item_detail.close()
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
	for vp in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = vp
		await process_frame
		hud.open_bag()
		hud._refresh_inventory()
		check(hud._item_buttons[0].size.x >= 44 and hud._item_buttons[0].size.y >= 44,"bag tap target %s" % vp)
		await shot("bag_%dx%d.png" % [vp.x,vp.y])
		hud.open_equip()
		await shot("equip_%dx%d.png" % [vp.x,vp.y])
		hud._on_item_pressed(1)
		await shot("detail_%dx%d.png" % [vp.x,vp.y])
		hud.item_detail.close()
		hud.close_panel()
	hud.queue_free()
	await process_frame
	app.my_entity_id = 1
	var stage := Node3D.new()
	root.add_child(stage)
	var view = load("res://scripts/game/entity_view.gd").new()
	stage.add_child(view)
	view.setup(1,"Warrior",0,0,0,1)
	check(view.weapon_prop != null and view.weapon_prop.visible,"weapon attached to actual hand bone")
	app.inventory.equip.erase("weapon")
	app.inventory.changed.emit()
	check(not view.weapon_prop.visible,"weapon hides on empty slot")
	app.inventory.equip["weapon"] = {"tplId":2}
	app.inventory.changed.emit()
	check(view.weapon_prop.visible and view.weapon_prop.tpl_id == 2,"weapon updates on sync")
	var cam := Camera3D.new()
	stage.add_child(cam)
	cam.position = Vector3(2.6,1.8,3.3)
	cam.look_at(Vector3(0,1,0))
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35,-25,0)
	stage.add_child(sun)
	for vp in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = vp
		await shot("weapon_%dx%d.png" % [vp.x,vp.y])
	stage.queue_free()
	await process_frame
	print("bag_equip_verify: %d failures" % failures)
	quit(1 if failures else 0)
func shot(filename: String) -> void:
	await process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(OUT+"/"+filename)
