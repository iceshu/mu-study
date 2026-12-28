extends SceneTree

# NIGHT_QUEUE #90: NPC dialog must not cover the top HP/vitals block at 844x390.
# xvfb-run -a godot --path client/godot --rendering-method gl_compatibility --script res://tests/dialog_hpbar_844_verify.gd

const OUT := "/home/hatch/workspace/screenshots/dialog-hpbar-844"
const SIZES := [Vector2i(844, 390), Vector2i(1280, 720)]

var failures := 0

func check(ok: bool, message: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", message])
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	var app = root.get_node("GameApp")
	app.offline = true
	app.map_id = "devias"
	app.my_entity_id = 1
	app.my_pos = Vector2i(37, 12)
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	var hud = world._hud
	check(hud != null, "HUD loaded")
	hud.set_vitals(1234, 3303, 440, 500, 0.62)

	for size in SIZES:
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
		root.size = size
		root.content_scale_size = size
		await process_frame
		await process_frame
		hud.show_npc_dialog(9203, "魔导士露茜")
		await process_frame
		await process_frame
		var vp: Vector2 = Vector2(size)
		var dialog: Rect2 = hud._panel_rect(vp)
		var vitals: Rect2 = hud._vitals_block_rect(vp)
		var overlaps: bool = dialog.intersects(vitals)
		var tag: String = "%dx%d" % [size.x, size.y]
		print("SIZE %s dialog=%s vitals=%s" % [tag, dialog, vitals])
		check(hud._panel == "npc", "%s panel is npc" % tag)
		check(not overlaps, "%s dialog does not overlap vitals" % tag)
		check(dialog.position.y >= vitals.end.y + 4.0 - 0.01, "%s dialog top clears vitals+4 (%.1f vs %.1f)" % [tag, dialog.position.y, vitals.end.y])
		check(dialog.end.y <= vp.y + 0.5, "%s dialog fits viewport" % tag)
		check(dialog.size.y >= 120.0, "%s dialog remains usable height" % tag)
		var path: String = OUT.path_join("dialog_%s_after.png" % tag)
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png(path) == OK, "screenshot saved: " + path)

	world.queue_free()
	await process_frame
	print("dialog_hpbar_844_verify: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)
