extends MapWorld
## DROPS_OUTPUT=/absolute/path godot --fixed-fps 30 --rendering-method gl_compatibility res://tests/drops_verify.tscn
## Inherit the real marker and death hooks without networking, auto-pickup or map streaming.
var output := OS.get_environment("DROPS_OUTPUT")
var failed := false

func _ready() -> void:
	GameApp.offline = true
	GameApp.my_entity_id = 100
	_town_center = Vector2.ZERO # The test floor is flat.
	set_process(false)
	camera_rig.set_process(false)
	$UI.hide()
	var plane := PlaneMesh.new()
	plane.size = Vector2(60, 60)
	ground.mesh = plane
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("283748")
	ground.material_override = mat
	sun.shadow_enabled = false
	sun.light_energy = 1.25
	_me = EntityView.new()
	entities_root.add_child(_me)
	_me.setup(100, "骑士", -2, -2)
	_me.hide_plate()
	call_deferred("run")

func run() -> void:
	if output.is_empty():
		output = OS.get_user_data_dir()
	DirAccess.make_dir_recursive_absolute(output)
	for size in [Vector2i(1280, 720), Vector2i(844, 390)]:
		var camera := $CameraRig/Camera3D as Camera3D
		camera.global_position = Vector3(0, 10, 11)
		camera.look_at(Vector3(0, 0.7, 0))
		get_tree().root.size = size
		await get_tree().process_frame
		var mob := EntityView.new()
		entities_root.add_child(mob)
		mob.setup(200, "骷髅", 2, -2, 1)
		mob.hide_plate()
		_spawn_drop_marker(1, 1, 1, -6, 1)
		_spawn_drop_marker(2, 2, 1, -3, 2, 3)
		_spawn_drop_marker(3, 14, 1, 0, 1, 6, ["exc"])
		_spawn_drop_marker(4, 204, 2, 3, 2)
		_spawn_drop_marker(5, 411, 1, 6, 1)
		for i in 8:
			await get_tree().process_frame
		_layout_plates()
		await snap("drops", size)
		var styles := {}
		for marker in _drops.values():
			check(marker.label.visible, "visible label: " + marker.label.text)
			styles[marker.get_child(0).mesh] = true
		check(styles.size() == 5, "five distinct light styles")
		_on_drop_despawn([1, 2, 3, 4, 5])
		camera.global_position = Vector3(1, 4.6, 3.3)
		camera.look_at(Vector3(1, 0.8, -2))
		_layout_plates()
		_despawn_with_death(mob)
		if is_instance_valid(mob._anim):
			print("Death clip: ", mob._anim.current_animation, " length ", mob._anim.current_animation_length)
		for i in 24:
			await get_tree().process_frame
		await snap("death", size)
		check(is_instance_valid(mob) and mob.position.y < 0.0, "corpse sinking, not gone")
		for i in 54:
			await get_tree().process_frame
		if is_instance_valid(mob):
			push_error("Corpse not released")
			failed = true
		await get_tree().process_frame
		if not _drops.is_empty() or entities_root.get_child_count() != 1:
			push_error("Drop marker leak")
			failed = true
	await verify_lifetime()
	print("drops_verify: ", "FAIL" if failed else "PASS")
	get_tree().quit(1 if failed else 0)

func check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		push_error(message)

func verify_lifetime() -> void:
	_spawn_drop_marker(6, 0, 1, 1, -2)
	_spawn_drop_marker(7, 999999, 1, 1, -2)
	var first = _drops[6]
	var second = _drops[7]
	check(first.get_child(0).mesh == second.get_child(0).mesh, "unknown and gold share neutral light")
	_layout_plates()
	check(first.label.visible and second.label.visible and first.label.offset.y != second.label.offset.y, "stacked labels separated")
	_me.position.x = -10
	_layout_plates()
	check(first.label.modulate.a > 0 and first.label.modulate.a < 1 and first.label.modulate.a == first.label.outline_modulate.a, "text and outline fade together")
	_me.position.x = -16
	_layout_plates()
	check(not first.label.visible, "distant text hidden")
	_on_drop_despawn([6, 7])
	var fallback := EntityView.new()
	entities_root.add_child(fallback)
	fallback._build_capsule_fallback()
	var original := fallback._mesh.material_override as StandardMaterial3D
	_despawn_with_death(fallback)
	_pickup_dead = true
	var halo := _me.get_node("FootInnerRing").material_override as StandardMaterial3D
	var resting := halo.albedo_color
	_revive_self_at(-2, -2, 100, 100)
	for i in 3:
		await get_tree().process_frame
	check(halo.albedo_color.a > resting.a, "revive pulse")
	for i in 21:
		await get_tree().process_frame
	check(halo.albedo_color.is_equal_approx(resting), "revive pulse restored")
	check(is_instance_valid(fallback) and fallback._mesh.material_override.albedo_color.a < 1.0 and original.albedo_color.a == 1.0, "missing clip fades without tinting shared material")
	for i in 18:
		await get_tree().process_frame
	check(not is_instance_valid(fallback), "missing clip cleanup")

func snap(moment: String, size: Vector2i) -> void:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	if image.get_size() != size or image.save_png(output.path_join("%s_%dx%d.png" % [moment, size.x, size.y])) != OK:
		push_error("Capture failed: " + moment)
		failed = true
