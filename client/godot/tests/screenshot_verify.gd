extends SceneTree

## Visual verification screenshot: offline map with the new materials + camera.
## Run: xvfb-run -a godot --path client/godot --rendering-method gl_compatibility --script res://tests/screenshot_verify.gd
## Output: /home/hatch/workspace/screenshots/batch_integration/map_*.png
##
## 2026-11-06 场景批量集成：除了默认跟随镜头，额外加一台“广场全景”固定机位，
## 保证酒馆 v2 + 喷泉 + 铠甲展示体三者同框（默认镜头看不到身后的酒馆）。
## 机位由 tests/plaza_camera.gd 搜索得出，tests/scene_batch_verify.gd 用同一份参数校验。
const OUT_DIR := "/home/hatch/workspace/screenshots/batch_integration/"
const PlazaCam = preload("res://tests/plaza_camera.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	var app := root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_pos = Vector2i(50, 50)
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	for _i in range(10):
		await process_frame

	# 1) 默认跟随镜头（玩家出生点视角）
	for k in range(2):
		await create_timer(2.0).timeout
		await RenderingServer.frame_post_draw
		var img := root.get_viewport().get_texture().get_image()
		var out := OUT_DIR + "map_default_%d.png" % (k + 1)
		var err := img.save_png(out)
		print("SCREENSHOT_SAVED err=", err, " path=", out, " size=", img.get_width(), "x", img.get_height())

	# 2) 广场全景固定机位：酒馆 v2 + 喷泉 + 铠甲展示体同框
	var sx := float(app.my_pos.x)
	var sz := float(app.my_pos.y)
	var sol: Dictionary = PlazaCam.solve(world, sx, sz)
	if not sol.get("ok", false):
		push_error("广场机位求解失败")
	else:
		PlazaCam.apply(world.camera_rig, sol)
		print("PLAZA_CAMERA focus=", sol["focus"], " yaw=", sol["yaw"], " pitch=", sol["pitch"], " dist=", sol["distance"], " score=", sol["score"])
		for s in sol["screens"]:
			print("PLAZA_TARGET ", s["label"], " screen_center=", s["center"], " rect=", s["rect"])
	for k in range(3):
		await create_timer(2.0).timeout
		await RenderingServer.frame_post_draw
		var img := root.get_viewport().get_texture().get_image()
		var out := OUT_DIR + "map_plaza_%d.png" % (k + 1)
		var err := img.save_png(out)
		print("SCREENSHOT_SAVED err=", err, " path=", out, " size=", img.get_width(), "x", img.get_height())
	quit()
