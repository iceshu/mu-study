extends SceneTree

var out := OS.get_environment("SOCIAL_OUT")
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok: failures += 1

func shot(kind: String, panel: Control) -> void:
	for i in 4: await process_frame
	await RenderingServer.frame_post_draw
	check(Rect2(Vector2.ZERO, Vector2(root.size)).encloses(panel.get_global_rect()), kind + " fits")
	var image := root.get_texture().get_image()
	check(image.get_size() == root.size and image.save_png(out+"/%s_%dx%d.png" % [kind,root.size.x,root.size.y]) == OK, kind)

func run() -> void:
	if out.is_empty(): out = ProjectSettings.globalize_path("user://social_g363")
	DirAccess.make_dir_recursive_absolute(out)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app = root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_account_id = 1
	app.my_name = "月影"
	app.map_id = "lorencia"
	app.my_pos = Vector2i(50,55)
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	var hud = world._hud
	hud._ensure_hud_phase2()
	var roster = root.find_child("PartyRoster", true, false)
	var data := {"points":785,"title":"一代名师","gifts":1,"giftSerial":1,"paid":0,"cooldown":0,"level":158,"invite":"","rules":{"hours":24,"gap":30,"min":100,"below":80,"bonus":20,"capacity":3,"points":5,"rewards":[{"level":50,"gold":50000,"gems":1},{"level":80,"gold":100000,"gems":2},{"level":100,"gold":200000,"gems":3}]},"rows":[{"role":"徒弟","name":"苍月剑心","online":true,"level":87,"paid":80}]}
	for dim in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = dim
		await process_frame
		hud._mentor_button.pressed.emit()
		var mentor = hud.get_node("MentorUI")
		app._dispatch_frame(1137,0,data)
		await shot("graduation",mentor.panel)
		mentor.gifts[1].pressed.emit()
		check(mentor.gifts[1].visible and mentor.gifts[1].text == "确认领取", "confirm choice")
		mentor.queue_free()
		await process_frame
		app._dispatch_frame(1141,0,{"rows":[{"name":"星河","kind":"friend","online":true,"map":"lorencia","points":136},{"name":"霜羽","kind":"friend","online":true,"map":"devias","points":420,"summon":"123"}]})
		hud._friend_button.pressed.emit()
		var friends = hud.get_node("FriendUI")
		check(friends.list.get_child(0).get_child(0).text == "霜羽", "incoming summon first")
		await shot("summon",friends.panel)
		friends.queue_free()
		await process_frame
		app.apply_party_sync({"leaderId":1,"lootMode":"hybrid","members":[{"accountId":1,"name":"月影","hp":70,"maxHp":100,"class":2,"level":48},{"accountId":2,"name":"星河","hp":90,"maxHp":100,"class":1,"level":52}]})
		roster.set_open(true)
		check(roster._loot.get_node("hybrid").disabled and not roster._loot.get_node("random").disabled,"synced mode")
		await shot("loot",roster.get_child(0))
		roster.set_open(false)
	print("social_g363_verify: ","PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
