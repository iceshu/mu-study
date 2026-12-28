extends SceneTree

# Use --headless for assertions, or xvfb-run for in-game screenshots.
const OUT := "/home/hatch/workspace/verification/fps-overlay"
var failures := 0

func check(ok: bool, message: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", message])
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var app := root.get_node("GameApp")
	app.offline = true
	var hud = load("res://scripts/ui/mu_hud.gd").new()
	root.add_child(hud)
	await process_frame
	check(hud.get_node_or_null("FPSLabel") is Label, "FPS label exists after ready")
	check(hud.get_node_or_null("RendererLabel") == null, "no renderer name in HUD")
	var shown: String = hud._fps_label.text.trim_prefix("FPS: ")
	check(shown.is_valid_int() and shown.to_int() >= 0, "FPS is a nonnegative number")
	check(not hud._fps_label.visible and not hud._ping_label.visible, "default diagnostics off")
	app.show_fps = true
	hud._sync_panel_chrome_visibility()
	check(hud._fps_label.visible and hud._ping_label.visible, "show_fps enables both labels")
	check(hud.fps_color(50) == hud.PING_GREEN and hud.fps_color(51) == hud.PING_GREEN, "FPS >=50 green")
	check(hud.fps_color(30) == hud.PING_YELLOW and hud.fps_color(49) == hud.PING_YELLOW, "FPS 30–49 yellow")
	check(hud.fps_color(29) == hud.PING_RED and hud.fps_color(0) == hud.PING_RED, "FPS <30 red")
	# Sentinel proves a refresh even if the measured FPS happens not to change.
	hud.set_process(false)
	hud._fps_elapsed = 0.0
	hud._fps_label.text = "sentinel"
	hud._process(0.2)
	check(hud._fps_label.text == "sentinel", "no refresh before 0.5 seconds")
	hud._process(0.3)
	check(hud._fps_label.text.begins_with("FPS: "), "refresh at 0.5 seconds")
	hud.set_process(true)
	hud._fps_label.text = "sentinel"
	await create_timer(1.2).timeout
	check(hud._fps_label.text.begins_with("FPS: "), "refresh over real elapsed time")
	print("OBSERVED %s display=%s" % [hud._fps_label.text, DisplayServer.get_name()])
	hud.queue_free()
	await process_frame

	if DisplayServer.get_name() != "headless":
		app.map_id = "lorencia"
		app.my_entity_id = 1
		app.my_pos = Vector2i(50, 55)
		app.my_class = 1
		app.level = 17
		var world = load("res://scenes/map.tscn").instantiate()
		root.add_child(world)
		await process_frame
		hud = world._hud
		hud.close_panel()
		hud.set_ping_ms(23)
		DirAccess.make_dir_recursive_absolute(OUT)
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
		for size in [Vector2i(1280, 720), Vector2i(844, 390)]:
			root.size = size
			await process_frame
			await process_frame
			hud._layout_touch_ui()
			await create_timer(1.1).timeout
			var labels: Array = [hud._fps_label, hud._ping_label]
			for i in range(labels.size()):
				var rect := Rect2(labels[i].position, labels[i].size)
				check(Rect2(Vector2.ZERO, Vector2(size)).encloses(rect), "%s on screen at %s" % [labels[i].name, size])
				check(labels[i].get_minimum_size().x <= rect.size.x, "%s text fits fixed slot" % labels[i].name)
				check(not rect.intersects(hud._minimap_rect(Vector2(size))), "%s outside minimap" % labels[i].name)
				if i > 0:
					check(labels[i-1].position.x + labels[i-1].size.x <= rect.position.x, "diagnostic labels do not overlap")
			await RenderingServer.frame_post_draw
			var path := OUT.path_join("hud_%dx%d.png" % [size.x, size.y])
			check(root.get_texture().get_image().save_png(path) == OK, "screenshot: " + path)
			print("SCREENSHOT OBSERVED ", hud._fps_label.text)
		world.queue_free()
		await process_frame
	print("fps_overlay_verify: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)
