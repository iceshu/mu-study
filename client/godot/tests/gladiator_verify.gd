extends SceneTree

# Offline presentation check. Run with --fixed-fps 30 --script res://tests/gladiator_verify.gd
func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var out := OS.get_environment("MU_VERIFY_OUT")
	if out.is_empty():
		out = ProjectSettings.globalize_path("user://gladiator")
	DirAccess.make_dir_recursive_absolute(out)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app = root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_name = "暮星"
	app.my_class = 7
	app.map_id = "lorencia"
	app.level = 45
	app.hp = 225
	app.max_hp = 225
	app.mp = 130
	app.max_mp = 130
	app.skill_levels = {101: 1, 201: 1, 102: 1, 203: 1}
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	while not world._me or not world._hud:
		await process_frame
	var me = world._me
	var start: Vector2i = me.tile
	world._add_entity(777, "骷髅战士", start.x + 3, start.y, 1, 1)
	var enemy = world._entities[777]
	world.camera_rig.target = null
	world.camera_rig.set_process(false)
	var camera: Camera3D = world.camera_rig.get_node("Camera3D")
	me._target_yaw = PI / 2
	for i in 10:
		await process_frame
	assert(me._class_id == 7 and me._anim.has_animation("Spellcast_Shoot"))
	for dim in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = dim
		for slot in [2, 1]:
			var cast: bool = slot == 2
			enemy.set_tile_instant(start.x + (3 if cast else 1), start.y)
			var focus: Vector3 = me.position.lerp(enemy.position, 0.43) + Vector3.UP * 0.85
			camera.global_position = focus + Vector3(2.4, 3.6, 6.4)
			camera.look_at(focus)
			world._selected_target = enemy
			world._skill_cd.clear()
			world.set_meta("skill_vfx_target", enemy.position)
			await process_frame
			world._controller.trigger_mu_skill(slot)
			assert(me._anim.current_animation == ("Spellcast_Shoot" if cast else "Attack"))
			await create_timer(0.19).timeout
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			var tag := "cast" if cast else "melee"
			assert(image.get_size() == dim)
			assert(image.save_png(out + "/%s-mg-%dx%d.png" % [tag, dim.x, dim.y]) == OK)
			await create_timer(0.7).timeout
	print("PASS gladiator cast and melee")
	quit()
