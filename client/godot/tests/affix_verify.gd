extends SceneTree

const Affix = preload("res://scripts/ui/weekly_affix.gd")
var failures := 0
var out := OS.get_environment("AFFIX_OUT")

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1

func capture(ui, tag: String) -> void:
	for dims in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = dims
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		var compact := tag.ends_with("hud")
		var text := Affix.caption(ui.state, compact)
		check(text.contains("血月") and text.contains("+25%") and (compact or (text.contains("+20%") and text.contains("+15%"))), tag + " state")
		check(ui.is_visible_in_tree() and Rect2(Vector2.ZERO, Vector2(dims)).encloses(ui.panel.get_global_rect()), tag + " bounds " + str(dims))
		check(ui.primary.size.y >= 44, tag + " touch")
		if not out.is_empty():
			var path := out.path_join("%s-%dx%d.png" % [tag,dims.x,dims.y])
			check(root.get_texture().get_image().save_png(path) == OK, path)

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app = root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_name = "Preview"
	app.map_id = "devilsquare"
	app.my_pos = Vector2i(20,7)
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	var hud = world._hud
	hud._ensure_hud_phase2()
	var a := {"name":"血月", "hp":20, "attack":15, "reward":25}
	check(Affix.caption({}).is_empty(), "legacy state")
	app._on_frame(1115,0,{"affix":a,"best":37,"free":2,"sweepPercent":50})
	var tower = hud.open_tower()
	await capture(tower,"tower")
	tower.queue_free()
	await process_frame
	app._on_frame(1115,0,{"affix":a,"floor":24,"remaining":3})
	await capture(hud.get_node("TowerBanner"),"tower-hud")
	app._on_frame(1115,0,{})
	var tiers := [{"name":"普通","hp":50,"attack":25,"loot":50,"gems":1},{"name":"困难","hp":100,"attack":50,"loot":100,"gems":2},{"name":"噩梦","hp":150,"attack":75,"loot":200,"gems":3}]
	app._on_frame(1189,0,{"affix":a,"keys":3,"count":6,"gold":1500,"exp":800,"tiers":tiers,"seconds":180})
	var secret = load("res://scripts/ui/secret_ui.gd").new()
	hud.add_child(secret)
	await capture(secret,"secret")
	app._on_frame(1189,0,{"affix":a,"tier":2,"left":6,"seconds":110})
	await capture(hud.get_node("SecretBanner"),"secret-hud")
	app._on_frame(1189,0,{})
	app._on_frame(1122,0,{"affix":a,"phase":"lobby","leader":true,"waves":5,"seconds":180,"free":1,"members":[{"name":"夜风","leader":true,"ready":false,"level":35},{"name":"霜月","leader":false,"ready":true,"level":31}]})
	await capture(app.dungeon_ui,"party")
	app._on_frame(1122,0,{"affix":a,"phase":"run","wave":2,"waves":5,"remaining":4,"seconds":128,"dead":false})
	await capture(app.dungeon_ui,"party-hud")
	print("affix_verify: ", "PASS" if failures == 0 else "FAIL")
	quit(int(failures > 0))
