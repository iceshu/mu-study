extends SceneTree

var failures := 0

func check(ok: bool, what: String) -> void:
	print("PASS " if ok else "FAIL ", what)
	if not ok: failures += 1

func _initialize() -> void:
	call_deferred("run")

func tracker_has(tracker: Button, text: String) -> bool:
	for label in tracker.find_children("*", "Label", true, false):
		if label.is_visible_in_tree() and label.text.contains(text):
			return true
	return false

func snapshot(count: int) -> Dictionary:
	return {"completed":10, "total":20, "count":count, "msg":"",
		"previous":{"id":10,"title":"雪线以北","region":"冰风谷","map":"devias","speaker":"旅人",
			"lines":["铜环合拢，霜花从指尖一路爬上了手腕。北方传来我的声音。","二十级后前往冰风谷。我要先找到那声音的主人。"],"objective":"抵达冰风谷","gold":1800},
		"next":{"title":"白色路标","region":"冰风谷","objective":"击败雪人","goal":5,"gold":2300}, "chapter":{
		"kind":"kill",
		"id":11, "title":"冰下有火", "map":"devias", "region":"冰风谷", "speaker":"伊芙的回声",
		"lines":["别回答它！靠近冰面的那些蓝火，是被夺去名字的人。", "击碎寒冰魔的外壳，火就能回到他们身边。"],
		"objective":"击败寒冰魔", "goal":4, "gold":2100}}

func shot(prefix: String) -> void:
	for i in 4: await process_frame
	await RenderingServer.frame_post_draw
	var out := OS.get_environment("STORY_OUT")
	if out:
		var path := out.path_join("%s-%dx%d.png" % [prefix,root.size.x,root.size.y])
		check(root.get_texture().get_image().save_png(path) == OK, path)

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app = root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_name = "Preview"
	app.map_id = "devias"
	app.my_pos = Vector2i(40,10)
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	var hud = world._hud
	hud._ensure_hud_phase2()
	await create_timer(0.6).timeout
	for dims in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = dims
		app._on_frame(1183,0,snapshot(2))
		await process_frame
		check(hud._story_tab.visible, "story available")
		hud._story_tab.pressed.emit()
		var ui = hud.get_node("StoryUI")
		await shot("dialogue")
		check(Rect2(Vector2.ZERO,Vector2(dims)).encloses(ui.panel.get_global_rect()), "panel fits")
		check(ui.speech.text == snapshot(2).chapter.lines[0], "first line")
		check(ui.preview.text.contains("白色路标") and ui.preview.text.contains("+2300 金币") and ui.preview.text.contains("击败雪人 ×5"), "next task and reward during dialogue")
		check(ui.claim.text == "还差 2", "remaining count")
		ui.advance.pressed.emit()
		check(ui.speech.text == snapshot(2).chapter.lines[1], "advance")
		ui.recap.pressed.emit()
		check(ui.speech.text == snapshot(2).previous.lines[0] and not ui.claim.visible and not ui.skip.visible, "read-only recap")
		await shot("recap")
		ui.advance.pressed.emit()
		ui.advance.pressed.emit()
		check(ui.speech.text == snapshot(2).chapter.lines[1], "resume current page")
		ui.skip.pressed.emit()
		check(ui.replay.visible and ui.skip.text == "仅跳过对话", "skip is reversible")
		ui.replay.pressed.emit()
		check(ui.speech.text == snapshot(2).chapter.lines[0], "reread from start")
		ui.skip.pressed.emit()
		check(ui.claim.disabled and not ui.advance.visible, "skip cannot bypass progress")
		check(ui.speech.text.contains("还需击败 2 只"), "kill guidance")
		await shot("objective")
		var collecting := snapshot(3)
		collecting.chapter.kind = "collect"
		collecting.next.erase("gold")
		app._on_frame(1183,0,collecting)
		check(ui.speech.text.contains("还缺 1 件") and ui.speech.text.contains("不扣除") and not ui.preview.text.contains("金币"), "bag recheck and legacy preview")
		app._on_frame(1183,0,snapshot(2))
		ui.queue_free()
		await process_frame
		await shot("tracker")
		check(tracker_has(hud.quest_tracker, "2/4"), "tracker progress")
		check(not hud._story_tab.get_global_rect().intersects(hud._tracker_party_btn.get_global_rect()), "separate tabs")
		hud.quest_tracker.pressed.emit()
		ui = hud.get_node("StoryUI")
		ui.skip.pressed.emit()
		app._on_frame(1183,0,snapshot(4))
		check(not ui.claim.disabled, "server ready")
		await shot("reward")
		ui.queue_free()
		for i in 4: await process_frame
		check(tracker_has(hud.quest_tracker, "点击领奖"), "ready tracker after overlay closes")
		hud.quest_tracker.pressed.emit()
		ui = hud.get_node("StoryUI")
		check(ui.claim.disabled and ui.claim.text == "结束对话后领取", "ready while reading")
		ui.recap.pressed.emit()
		var last := snapshot(1).chapter as Dictionary
		last.id = 20
		last.title = "暮钟之誓"
		app._on_frame(1183,0,{"chapter":last,"count":0,"total":20,"completed":19})
		check(not ui.reviewing and not ui.recap.visible and ui.page == 0, "chapter change resets recap; optional fields absent")
		check(ui.preview.text.contains("尾声"), "final unlock")
		app._on_frame(1183,0,{"chapter":null,"previous":last,"count":0,"total":20,"completed":20})
		await process_frame
		check(not ui.claim.visible and not ui.skip.visible, "ending")
		ui.recap.pressed.emit()
		check(ui.reviewing and not ui.claim.visible, "final chapter recap")
		ui.recap.pressed.emit()
		check(ui.speech.text.contains("酒馆"), "back to epilogue")
		var fork := {"completed":21, "total":30, "count":0, "routes":["舵上的手", "水下鼓点"], "previous":last, "chapter":{
			"id":22, "title":"两道求救声", "map":"atlans", "region":"亚特兰蒂斯", "speaker":"旅人", "kind":"talk",
			"lines":["一百级后，我带着船票潜入亚特兰蒂斯。海底竟有两盏灯在交替闪烁。", "深海传送使者｜一盏照着船头，一盏照着船尾。潮水只够你游一个来回。"],
			"objective":"与深海传送使者交谈 (35,10)", "goal":1, "gold":6200,
			"choices":[{"label":"先救船头", "name":"祝福宝石", "amount":3}, {"label":"先救船尾", "name":"灵魂宝石", "amount":2}]}}
		fork.bonds = [0,0]
		fork.sceneGold = 620
		fork.scenePaid = false
		fork.chapter.choices[0].friend = "伊芙"
		fork.chapter.choices[1].friend = "小鼓手"
		app._on_frame(1183,0,fork)
		ui.advance.pressed.emit()
		check(ui.cinematic and ui.speaker == "深海传送使者" and not ui.speech.text.contains("｜"), "cutscene switches speaker")
		await shot("cutscene")
		check(ui.skip.text.contains("领旅费"), "skip offers scene reward")
		ui.skip.pressed.emit()
		check(ui.stipend.visible and ui.claim.disabled, "unacknowledged scene can retry")
		fork.scenePaid = true
		app._on_frame(1183,0,fork)
		check(not ui.stipend.visible and ui.options[0].text.contains("伊芙"), "server settled and affinity shown")
		ui.options[0].pressed.emit()
		check(ui.claim.disabled, "choice does not bypass talk")
		fork.count = 1
		app._on_frame(1183,0,fork)
		check(ui.selected == 1 and not ui.claim.disabled, "selection survives progress")
		ui.options[1].pressed.emit()
		check(ui.selected == 2 and ui.options[1].text.contains("灵魂宝石") and ui.preview.text.contains("水下鼓点"), "switch before claim")
		await shot("decision")
		ui.recap.pressed.emit()
		check(not ui.options[0].visible and not ui.claim.visible, "recap cannot change branch")
		fork = fork.duplicate(true)
		fork.chapter.id = 30
		fork.chapter.title = "白鹭再起航"
		fork.erase("routes")
		fork.bonds = [0,2]
		fork.sceneGold = 1800
		fork.chapter.map = "lorencia"
		fork.chapter.region = "勇者大陆"
		fork.chapter.objective = "与酒吧老板交谈 (50,53)"
		fork.chapter.gold = 18000
		fork.chapter.choices = [{"label":"交给伊芙","friend":"伊芙","name":"生命宝石","amount":4,"finale":"无人的渡口"}, {"label":"交给鼓手","friend":"小鼓手","name":"祝福宝石","amount":8,"gift":2,"finale":"千帆应和"}]
		app._on_frame(1183,0,fork)
		check(ui.replay.visible and not ui.stipend.visible, "paid scene resumes on decisions")
		ui.replay.pressed.emit()
		ui.advance.pressed.emit()
		ui.advance.pressed.emit()
		check(ui.selected == 0 and ui.claim.disabled, "must choose again for new chapter")
		ui.options[1].pressed.emit()
		check(ui.preview.text.contains("千帆应和") and ui.options[1].text.contains("赠 ×2"), "ending and gift forecast")
		await shot("affinity")
		fork.chapter.outcome = "孩子叫它「明天」。"
		app._on_frame(1183,0,{"chapter":null,"previous":fork.chapter,"count":0,"total":30,"completed":30})
		check(ui.speech.text.contains("明天") and not ui.options[1].visible, "legacy ending")
		fork.chapter.decision = "交给鼓手 · 祝福宝石 ×10 · 小鼓手好感 +1"
		app._on_frame(1183,0,{"chapter":null,"previous":fork.chapter,"count":0,"total":30,"completed":30,"bonds":[0,3],"ending":{"title":"千帆应和","text":"你和鼓手在「明天」上敲响归港的暗号。十年前失散的船队，一艘接一艘地穿过了钟声。"}})
		check(ui.speech.text.contains("归港") and not ui.stipend.visible, "server-selected bond ending")
		await shot("ending")
		ui.queue_free()
		await process_frame
	print("story_verify: ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
