extends SceneTree
## Run with MU_VERIFY_OUT set for GL Compatibility screenshots.
const NPCS := ["铁匠铺老板", "仓库管理员", "酒吧老板", "传送使者", "混沌哥布林", "大天使使者", "卡隆",
	"仙踪林传送员", "冰风谷传送员", "地下城传送员", "武器商人安菲", "老板娘莉娜", "魔导士露茜", "深海传送使者", "沙海传送使者"]
const CLASSES := ["剑士", "魔法师", "妖精", "剑圣", "魔导师", "圣射手"]
const SWINGS := ["Attack", "Spellcast_Shoot", "1H_Ranged_Shoot", "2H_Melee_Attack_Slice", "Spellcast_Raise", "2H_Ranged_Shoot"]
var out := OS.get_environment("MU_VERIFY_OUT")
var paths := {}
var failures := 0
var world

func _initialize():
	call_deferred("run")

func check(ok: bool, message: String):
	if not ok:
		push_error(message)
		failures += 1

func run():
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app = root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_class = 1
	app.map_id = "lorencia"
	app.my_name = "苍穹之刃"
	world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	world.process_mode = Node.PROCESS_MODE_DISABLED
	for other in world._entities.values(): other.hide()
	var center := Vector3(75, 0, 74)
	center.y = world.height_at(center.x, center.z)
	var npcs := []
	var players := []
	for i in NPCS.size(): npcs.append(person(NPCS[i], 2, 1))
	for i in CLASSES.size(): players.append(person(CLASSES[i], 0, i + 1))
	check(paths.size() == 21, "expected 21 distinct assets")
	var me = world._me
	check(me.weapon_prop.bone_name == "handslot.r", "missing weapon socket")
	app.inventory.equip["weapon"] = {"tplId": 2}
	me._sync_weapon_prop()
	check(me.weapon_prop.visible and not me._model.find_child("1H_Sword", true, false).visible, "double weapon")
	app.inventory.equip.erase("weapon")
	me._sync_weapon_prop()
	world.get_node("UI").hide()
	me.hide()
	world._props_root.hide()
	await lineup("lorencia_npcs", npcs.slice(0, 7), center)
	await lineup("classes", players, center)
	world._props_root.show()
	world.get_node("UI").show()
	me.show()
	me._anim.advance(0.3)
	var town: Vector3 = me.position
	for i in 2:
		npcs[i].show()
		npcs[i].position = town + Vector3(2.6 if i else -2.6, 0, -1.6)
	var cam := root.get_camera_3d()
	cam.fov = 42
	cam.position = town + Vector3(0, 6, 8)
	cam.look_at(town + Vector3(0, 1, -0.5))
	await shot("in_game")
	print("cc0_people_verify: ", "PASS" if not failures else "FAIL", " paths=", paths.size(), " failures=", failures)
	quit(int(failures > 0))

# Measure the rendered rig in entity space, including model pitch and yaw.
func bone(v, sk: Skeleton3D, key: String) -> Vector3:
	return v.to_local(sk.global_transform * sk.get_bone_global_pose(sk.find_bone(key)).origin)

func standing(v, sk: Skeleton3D, label: String, grounded := false):
	sk.force_update_all_bone_transforms()
	var head := bone(v, sk, "head")
	var floor_y := minf(bone(v, sk, "toes.l").y, bone(v, sk, "toes.r").y)
	check(head.y - floor_y > 0.8, label + " prone: " + str(head))
	if grounded:
		check(absf(floor_y) < 0.06, label + " toes: " + str(floor_y))
		var mesh = v._model.find_child("*_Head*", true, false)
		check(v._label.position.y > mesh.get_aabb().end.y * v._model.scale.y, label + " nameplate")

func person(label: String, kind: int, job: int):
	var v = load("res://scripts/game/entity_view.gd").new()
	world.add_child(v)
	v.setup_logical(800 + paths.size(), label, 0, 0, kind, job)
	var path: String = v._glb_path(job)
	var resource = load(path)
	check(resource is PackedScene and not paths.has(path), label + " " + path)
	paths[path] = true
	for step in 700:
		if v.build_visual_step(): break
	check(v.visuals_ready and v._adventurer and v._anim != null, label + " staged model")
	var a: AnimationPlayer = v._anim
	var sk: Skeleton3D = v._weapon_skeleton(v._model)
	a.advance(0.32)
	sk.force_update_all_bone_transforms()
	var wrist := sk.get_bone_global_pose(sk.find_bone("hand.r")).origin
	check(a.current_animation == "Idle" and wrist.y < 1.02, label + " idle/T pose " + str(wrist))
	standing(v, sk, label + " idle", true)
	v.look_at_pos(v.position + Vector3.RIGHT)
	v._process(0.1)
	v._play_walk()
	# Godot samples blend weights before consuming each advance delta.
	a.advance(0.25)
	a.advance(0.0)
	standing(v, sk, label + " walk")
	# Use the animated root, not a foot that can roll during a stride.
	var forward := sk.global_basis * sk.get_bone_global_pose(sk.find_bone("root")).basis.z
	check(forward.normalized().dot(Vector3.RIGHT) > 0.99, label + " facing")
	v.look_at_pos(v.position + Vector3.BACK)
	v._process(0.1)
	check(a.current_animation == "Walk", label + " walk")
	v.play_attack_towards(Vector3.BACK)
	a.advance(0.15)
	a.advance(0.0)
	standing(v, sk, label + " " + SWINGS[job - 1])
	check(a.current_animation == SWINGS[job - 1], label + " attack " + a.current_animation)
	v._play_death()
	a.advance(0.45)
	a.advance(0.0)
	sk.force_update_all_bone_transforms()
	check(a.current_animation == "Death" and bone(v, sk, "head").y < 0.8, label + " defeat")
	v._play_idle()
	standing(v, sk, label + " respawn", true)
	a.advance(0.35)
	standing(v, sk, label + " lineup", true)
	if kind == 0:
		check(ResourceLoader.exists(ClassVisuals.portrait(job)), label + " portrait")
		for row in [["armor", "Body", 0], ["pants", "LegLeft", 0], ["gloves", "ArmRight", 1], ["boots", "LegLeft", 1]]:
			var mesh = v._model.find_child("*_" + row[1], true, false)
			check(mesh.mesh.get_surface_count() > row[2], label + row[0])
			var base = mesh.get_active_material(row[2])
			v.set_equip_part(row[0], 14, Color.BLUE)
			check(mesh.get_active_material(row[2]) != base, label + " dye " + row[0])
			v.set_equip_part(row[0], 0)
			check(mesh.get_active_material(row[2]) == base, label + " restore " + row[0])
	v.hide()
	return v

func lineup(title: String, actors: Array, center: Vector3):
	var cam := root.get_camera_3d()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	cam.size = actors.size() * 2.45
	cam.position = center + Vector3(0, 6, 12)
	cam.look_at(center + Vector3.UP * 1.5)
	for i in actors.size():
		var v = actors[i]
		v.position = center + Vector3.RIGHT * (i - (actors.size() - 1) * 0.5) * 2.45
		v.position.y = world.height_at(v.position.x, v.position.z)
		v._label.pixel_size = 0.010
		v.show()
	await shot(title)
	if not out.is_empty():
		var before := root.get_texture().get_image()
		for v in actors: v._model.hide()
		await RenderingServer.frame_post_draw
		var after := root.get_texture().get_image()
		var counts := []
		counts.resize(actors.size())
		counts.fill(0)
		for y in range(0, after.get_height(), 2):
			for x in range(0, after.get_width(), 2):
				var d := before.get_pixel(x, y) - after.get_pixel(x, y)
				if absf(d.r) + absf(d.g) + absf(d.b) > 0.2:
					counts[int(float(x) * actors.size() / after.get_width())] += 1
		print(title, " visible model samples: ", counts)
		check(counts.min() > 350, title + " missing silhouette")
	for v in actors:
		v._model.show()
		v.hide()
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	cam.keep_aspect = Camera3D.KEEP_HEIGHT

func shot(title: String):
	if out.is_empty(): return
	for size in [Vector2i(1280, 720), Vector2i(844, 390)]:
		root.size = size
		for frame in 3: await process_frame
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		check(img.get_size() == size and img.save_png("%s/%s_%dx%d.png" % [out, title, size.x, size.y]) == OK, title)
