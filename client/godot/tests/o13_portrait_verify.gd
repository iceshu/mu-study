extends SceneTree

## O13: portraits are 256×256 and total under 1 MB; capture HUD + NPC shots.
var failures := 0

func check(ok: bool, message: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", message])
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var out := OS.get_environment("O13_OUT")
	if out.is_empty():
		out = "/home/hatch/workspace/verification/opt/O13/after"
	DirAccess.make_dir_recursive_absolute(out)
	var total := 0
	for name in ["player_1.png", "player_2.png", "player_3.png", "npc_9201.png", "npc_9202.png", "npc_9203.png"]:
		var path: String = "res://assets/ui/portraits/%s" % name
		check(ResourceLoader.exists(path), "%s exists" % name)
		var tex: Texture2D = load(path) as Texture2D
		check(tex != null and tex.get_width() == 256 and tex.get_height() == 256, "%s is 256×256" % name)
		var abs_path: String = ProjectSettings.globalize_path(path)
		var f := FileAccess.open(abs_path, FileAccess.READ)
		if f:
			total += f.get_length()
	check(total < 1024 * 1024, "six portraits total <1MB (%d bytes)" % total)
	var app := root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_class = 1
	app.map_id = "lorencia"
	app.my_pos = Vector2i(50, 55)
	root.size = Vector2i(1280, 720)
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	if world._hud and world._hud.has_method("_ensure_hud_phase2"):
		world._hud._ensure_hud_phase2()
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/hud_portrait.png" % out)
	world._hud.show_npc_dialog(9201, "武器商人安菲")
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/npc_dialog_portrait.png" % out)
	print("O13_PORTRAIT total_bytes=%d" % total)
	print("O13_PORTRAIT_VERIFY failures=%d" % failures)
	quit(1 if failures else 0)
