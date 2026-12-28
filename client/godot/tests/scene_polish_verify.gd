extends SceneTree

# Headless: structural/title/bounds checks. Xvfb: additionally asserts actual
# outside-edge pixels differ from the original sky and contain texture detail.
const OUT := "/home/hatch/workspace/verification/scene-polish"
var failures := 0

func check(ok: bool, message: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", message])
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func frame() -> void:
	await process_frame
	await process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw

func run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app := root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_name = "Preview"
	var map_data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/map_data.json"))
	for mid in ["lorencia", "devias", "calmness", "raklion"]:
		app.map_id = mid
		app.my_pos = Vector2i(40, 40)
		var world = load("res://scenes/map.tscn").instantiate()
		root.add_child(world)
		await frame()
		var data: Dictionary = map_data.maps.get(mid, {})
		if mid == "calmness":
			data = JSON.parse_string(FileAccess.get_file_as_string("res://assets/calmness_region.json"))
		var expected := str(data.get("name", data.get("englishName", mid)))
		check(world._hud._map_title.text == expected and not expected.is_empty(), mid + " title label = " + expected)
		var saved: Dictionary = world._region_data
		world._region_data = {}
		world._hud._refresh_map_title()
		check(world._hud._map_title.text == mid, mid + " missing name falls back to id")
		world._region_data = saved
		world._hud._refresh_map_title()
		var skirt: MeshInstance3D = world.get_node("GroundSkirt")
		check(skirt.mesh.size.x >= world._map_w + 128 and skirt.mesh.size.y >= world._map_h + 128, mid + " visual margin 64m on all sides")
		check(skirt.get_child_count() == 0, mid + " skirt has no collision")
		var walls_before: Dictionary = world._walls.duplicate()
		var blocks: Array = []
		for y in range(-1, world._map_h + 1):
			for x in range(-1, world._map_w + 1):
				blocks.append(world.is_blocked(x, y))
		skirt.visible = false
		var index := 0
		var unchanged := true
		for y in range(-1, world._map_h + 1):
			for x in range(-1, world._map_w + 1):
				unchanged = unchanged and blocks[index] == world.is_blocked(x, y)
				index += 1
		check(unchanged and walls_before == world._walls, mid + " visual toggle preserves every collision tile")
		skirt.visible = true
		# Pan the normal camera to the western map edge, without changing zoom/pitch.
		world.camera_rig.target = null
		world.camera_rig.set_process(false)
		var camera: Camera3D = world.camera_rig.get_node("Camera3D")
		var focus := Vector3(2, 0, 40)
		var pitch := deg_to_rad(50.0)
		var yaw := deg_to_rad(-45.0)
		camera.global_position = focus + Vector3(cos(pitch) * sin(yaw), sin(pitch), cos(pitch) * cos(yaw)) * 22.0
		camera.look_at(focus)
		# The pixel sampling measures 3D ground only, but the HUD (the chat
		# panel especially) covers part of the sampled screen area at
		# 844x390 and its pixels never change when the skirt toggles, so
		# they dilute the changed ratio below the threshold on grass maps
		# while snow maps pass. Hide the HUD for the captures; the
		# assertions are untouched. See NIGHT_QUEUE #185.
		world._hud.hide()
		for size in [Vector2i(1280, 720), Vector2i(844, 390)]:
			root.size = size
			var tag := "%s_%dx%d" % [mid, size.x, size.y]
			if DisplayServer.get_name() == "headless":
				continue
			skirt.visible = false
			await frame()
			var before := root.get_texture().get_image()
			before.save_png(OUT + "/edge_before_" + tag + ".png")
			skirt.visible = true
			await frame()
			var after := root.get_texture().get_image()
			after.save_png(OUT + "/edge_after_" + tag + ".png")
			var samples := 0
			var changed := 0
			var colors := {}
			# Screen rays select only pixels whose ground intersection is just
			# outside the actual map rectangle, away from the HUD.
			for sy in range(110, size.y - 110, 3):
				for sx in range(220, size.x - 220, 3):
					var screen := Vector2(sx, sy)
					var origin := camera.project_ray_origin(screen)
					var ray := camera.project_ray_normal(screen)
					var hit := origin + ray * (-origin.y / ray.y)
					if hit.x > -10 and hit.x < -2 and hit.z > 5 and hit.z < world._map_h - 5:
						var a := after.get_pixel(sx, sy)
						var b := before.get_pixel(sx, sy)
						samples += 1
						if Vector3(a.r-b.r, a.g-b.g, a.b-b.b).length() > 0.035:
							changed += 1
						colors[a.to_html()] = true
			check(samples > 50 and changed > samples * 0.8 and colors.size() > 64, tag + " outside-edge pixels replace sky with textured terrain (%d/%d changed, %d colors)" % [changed, samples, colors.size()])
		world._hud.show()
		world.queue_free()
		await frame()
	if DisplayServer.get_name() == "headless":
		print("SKIP rendered pixels/screenshots: run this same test under xvfb (headless has no framebuffer)")
	print("scene_polish_verify: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)
