extends SceneTree

var failures := 0
var commands := []

func check(ok: bool, description: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", description])
	if not ok: failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var app := root.get_node("GameApp")
	app.offline = true
	app.my_class = 1
	app.inventory_command_requested.connect(func(cmd: int, payload: Dictionary): commands.append([cmd, payload]))
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var hud = load("res://scripts/ui/mu_hud.gd").new()
	root.add_child(hud)
	await process_frame
	var out := OS.get_environment("RUNE_OUT")
	var rules = load("res://scripts/game/server_rules.gd")
	app._on_frame(1042,1,{"skills":[{"skillId":101,"level":1,"mp":8,"cdMs":7200}]})
	check(rules.skill_mp(101)==8 and rules.skill_cd_ms(101)==7200,"cast costs from server")
	var view := {"ok":true,"msg":"","balance":358,"cost":120,"set":8,"stock":[1,2,0,1],"effects":[12,10,20,6],"skills":[{"id":101,"name":"烈火剑法","learned":true,"mask":15},{"id":102,"name":"半月弯刀","learned":true,"mask":4}]}
	for vp in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = vp
		await process_frame
		hud.open_skills()
		await create_timer(0.3).timeout
		var panel = hud.get_node("SkillsPanel")
		panel.find_child("RuneEntry",true,false).pressed.emit()
		await process_frame
		check(commands.back()==[1200,{"action":"view"}],"skills entry requests state")
		app._on_frame(1201,1,view)
		await process_frame
		var ui = panel.get_node("RuneUI")
		var board: Control = ui.board
		check(Rect2(Vector2.ZERO,vp).encloses(board.get_global_rect()),"board fits %s"%vp)
		var rects := []
		for b in board.get_children():
			if b is Button:
				check(board.get_global_rect().encloses(b.get_global_rect()) and b.size.y>=44,str(b.name))
				for r in rects:
					if r.intersects(b.get_global_rect()): check(false,"overlap %s"%b.name)
				rects.append(b.get_global_rect())
		if not out.is_empty():
			await RenderingServer.frame_post_draw
			check(root.get_texture().get_image().save_png(out.path_join("rune_%dx%d.png"%[vp.x,vp.y]))==OK,"screen")
		board.get_node("Socket0").pressed.emit()
		check(commands.back()==[1200,{"action":"unequip","skill":101,"kind":"damage"}] and board.get_node("Socket0").disabled,"unequip awaits server")
		app._on_frame(1201,2,view)
		board.get_node("Skill102").pressed.emit()
		board.get_node("Socket1").pressed.emit()
		check(commands.back()==[1200,{"action":"equip","skill":102,"kind":"cooldown"}],"equip selected skill")
		app._on_frame(1201,3,view)
		board.get_node("Buy2").pressed.emit()
		check(commands.back()==[1200,{"action":"buy","kind":"mana"}],"exchange")
		var low := view.duplicate(true)
		low.balance = 5
		low.skills[1].learned = false
		app._on_frame(1201,4,low)
		check(board.get_node("Buy3").disabled and board.get_node("Socket1").disabled,"insufficient and unlearned guards")
		for id in [103,104,201,205]:
			low.skills.append({"id":id,"name":rules.skill_name(id),"learned":true,"mask":0})
		app._on_frame(1201,5,low)
		await process_frame
		board.find_child("Skill205",true,false).pressed.emit()
		for i in 4: await process_frame
		var last := board.find_child("Skill205",true,false) as Button
		var list := last.get_parent().get_parent() as ScrollContainer
		check(list.get_global_rect().encloses(last.get_global_rect()),"expanded kit scrolls to selected rune skill")
		panel.queue_free()
		await process_frame
	hud.queue_free()
	await process_frame
	print("rune_verify: %d failures"%failures)
	quit(1 if failures else 0)
