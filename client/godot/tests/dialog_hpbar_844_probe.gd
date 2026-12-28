extends SceneTree

# Probe: NPC dialog panel rect vs vitals (HP bar) rect at 844x390 and 1280x720.
# xvfb-run -a godot --path client/godot --rendering-method gl_compatibility --script res://tests/dialog_hpbar_844_probe.gd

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
		var overlap: Rect2 = dialog.intersection(vitals)
		var overlaps: bool = dialog.intersects(vitals)
		print("SIZE %dx%d" % [size.x, size.y])
		print("  dialog rect: pos=(%.1f,%.1f) size=(%.1f,%.1f) end=(%.1f,%.1f)" % [
			dialog.position.x, dialog.position.y, dialog.size.x, dialog.size.y, dialog.end.x, dialog.end.y])
		print("  vitals rect: pos=(%.1f,%.1f) size=(%.1f,%.1f) end=(%.1f,%.1f)" % [
			vitals.position.x, vitals.position.y, vitals.size.x, vitals.size.y, vitals.end.x, vitals.end.y])
		if overlaps:
			print("  OVERLAP: size=(%.1f,%.1f) area=%.1f" % [overlap.size.x, overlap.size.y, overlap.get_area()])
		else:
			var gap_y: float = dialog.position.y - vitals.end.y
			print("  NO OVERLAP; dialog.top - vitals.bottom = %.1f" % gap_y)
		var tag: String = "%dx%d" % [size.x, size.y]
		var path: String = OUT.path_join("dialog_%s_before.png" % tag)
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png(path) == OK, "screenshot saved: " + path)
		check(hud._panel == "npc", "%s panel is npc" % tag)

	world.queue_free()
	await process_frame
	print("dialog_hpbar_844_probe: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)
