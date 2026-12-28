extends SceneTree
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var app := root.get_node("GameApp")
	app.offline = true
	preload("res://scripts/game/frame_observer.gd").enabled = true
	var hud = load("res://scripts/ui/mu_hud.gd").new()
	root.add_child(hud)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	for size in [Vector2i(1280, 720), Vector2i(844, 390)]:
		root.size = size
		await process_frame
		hud._layout_touch_ui()
		hud.set_ping_ms(23)
		await create_timer(1.2).timeout
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("/home/hatch/workspace/verification/fps-fix/hud_%dx%d.png" % [size.x, size.y])
	quit()
