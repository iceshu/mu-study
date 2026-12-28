extends SceneTree

# V18: server markers, inline badges, bounded per-entity reuse and fade.
# xvfb-run -a ~/workspace/tools/godot/godot --path client/godot --audio-driver Dummy --rendering-method gl_compatibility --script res://tests/damage_pop_verify.gd

const OUT_DEFAULT := "/home/hatch/workspace/verification/ux-followup/x3-server"
const OUT_LEGACY := "/home/hatch/workspace/verification/ux-gap/x3"
const SIZES := [Vector2i(1280, 720), Vector2i(844, 390)]

var OUT: String = OUT_DEFAULT
var failures := 0

func check(ok: bool, text: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", text])
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func _pops(ev: Node) -> Array:
	var out: Array = []
	for c in ev.get_children():
		if c is Label3D and c.has_meta("damage_pop_type"):
			out.append(c)
	return out

func _find_pop(ev: Node, pop_type: int) -> Label3D:
	for c in _pops(ev):
		if int(c.get_meta("damage_pop_type")) == pop_type:
			return c
	return null

func run() -> void:
	var env_out := OS.get_environment("MU_VERIFY_OUT")
	if not env_out.is_empty():
		OUT = env_out
	DirAccess.make_dir_recursive_absolute(OUT)
	var app := root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_class = 1
	app.hp = 80
	app.max_hp = 100

	# Load only after SceneTree autoloads exist (--script has no GameApp at parse time).
	var EntityView = load("res://scripts/game/entity_view.gd")
	var enemy = EntityView.new()
	root.add_child(enemy)
	enemy.entity_id = 9001
	enemy.kind = 1
	enemy.max_hp = 100
	enemy.hp = 100
	enemy.position = Vector3(0, 0, 0)

	var self_ev = EntityView.new()
	root.add_child(self_ev)
	self_ev.entity_id = 1
	self_ev.kind = 0
	self_ev.max_hp = 100
	self_ev.hp = 80
	self_ev.position = Vector3(2.5, 0, 0)

	await process_frame
	await process_frame

	# --- type colours / text ---
	enemy._spawn_damage_pop(42, EntityView.DamagePopType.DAMAGE)
	var dmg_pop := _find_pop(enemy, EntityView.DamagePopType.DAMAGE)
	check(dmg_pop != null, "DAMAGE pop spawned")
	if dmg_pop:
		check(dmg_pop.text == "42", "DAMAGE text 42 (got %s)" % dmg_pop.text)
		check(dmg_pop.font_size == 36, "DAMAGE font_size 36 (got %d)" % dmg_pop.font_size)
		check(is_equal_approx(dmg_pop.modulate.r, 1.0) and dmg_pop.modulate.g > 0.9 and dmg_pop.modulate.b < 0.7, "DAMAGE yellow-ish")

	self_ev._spawn_damage_pop(17, EntityView.DamagePopType.HURT)
	var hurt_pop := _find_pop(self_ev, EntityView.DamagePopType.HURT)
	check(hurt_pop != null, "HURT pop spawned")
	if hurt_pop:
		check(hurt_pop.text == "-17", "HURT text -17 (got %s)" % hurt_pop.text)
		check(hurt_pop.font_size == 30, "HURT font_size one step smaller (30, got %d)" % hurt_pop.font_size)
		check(hurt_pop.modulate.r > 0.85 and hurt_pop.modulate.g < 0.45, "HURT red-ish")

	self_ev._spawn_damage_pop(25, EntityView.DamagePopType.HEAL)
	var heal_pop := _find_pop(self_ev, EntityView.DamagePopType.HEAL)
	check(heal_pop != null, "HEAL pop spawned")
	if heal_pop:
		check(heal_pop.text == "+25", "HEAL text +25 (got %s)" % heal_pop.text)
		check(heal_pop.font_size == 34, "HEAL font_size 34 (got %d)" % heal_pop.font_size)
		check(heal_pop.modulate.g > 0.85 and heal_pop.modulate.r < 0.4, "HEAL green-ish")

	enemy._spawn_damage_pop(0, EntityView.DamagePopType.MISS)
	var miss_pop := _find_pop(enemy, EntityView.DamagePopType.MISS)
	check(miss_pop != null, "MISS pop spawned")
	if miss_pop:
		check(miss_pop.text == "Miss", "MISS text Miss (got %s)" % miss_pop.text)
		check(miss_pop.modulate.is_equal_approx(Color("bcc2ce")), "MISS cool grey")

	enemy._spawn_damage_pop(88, EntityView.DamagePopType.EXCELLENT)
	var exc_pop := _find_pop(enemy, EntityView.DamagePopType.EXCELLENT)
	check(exc_pop != null, "EXCELLENT pop spawned")
	if exc_pop:
		check(exc_pop.text == "88!" and exc_pop.get_child(0).text == "卓越", "EXCELLENT amount and badge (got %s)" % exc_pop.text)
		check(exc_pop.font_size == 48, "EXCELLENT font_size 48")
		check(exc_pop.modulate.g > 0.85 and exc_pop.modulate.r > 0.95, "EXCELLENT gold")

	# apply_server_damage resolves self → HURT
	self_ev.apply_server_damage(9, false, 71, 100)
	check(self_ev.hp == 71, "apply_server_damage sets self hp")
	var auto_hurt: Label3D = null
	for c in _pops(self_ev):
		if int(c.get_meta("damage_pop_type")) == EntityView.DamagePopType.HURT and c.text == "-9":
			auto_hurt = c
			break
	check(auto_hurt != null, "self apply_server_damage uses HURT (-9)")

	enemy.apply_server_damage(11, true, 50, 100)
	var auto_exc := _find_pop(enemy, EntityView.DamagePopType.EXCELLENT)
	check(auto_exc != null and auto_exc.get_child(0).text == "卓越", "enemy excellent apply_server_damage")

	# --- server markers: crit + miss via apply_server_damage (real 1016 path fields) ---
	await create_timer(1.0).timeout
	enemy.apply_server_damage(66, false, 40, 100, true, false)
	var crit_pop := _find_pop(enemy, EntityView.DamagePopType.CRIT)
	check(crit_pop != null, "CRIT pop from server crit marker")
	if crit_pop:
		check(crit_pop.text == "66!", "CRIT text 66! (got %s)" % crit_pop.text)
		check(crit_pop.font_size == 50, "CRIT font_size 50")
		check(crit_pop.modulate.r > 0.9 and crit_pop.modulate.g > 0.6 and crit_pop.modulate.g < 0.8, "CRIT amber-orange-ish")
		var crit_badge := crit_pop.get_child(0) as Label3D
		check(crit_badge.visible and crit_badge.text == "暴击", "CRIT inline 暴击 shown")
		if crit_badge:
			check(crit_badge.font_size == 26, "CRIT badge font_size 26")
	enemy.apply_server_damage(0, false, 40, 100, false, true)
	var live_miss := _find_pop(enemy, EntityView.DamagePopType.MISS)
	check(live_miss != null and live_miss.text == "Miss", "MISS pop from server miss marker")
	check(live_miss != null and not live_miss.get_child(0).visible, "MISS has no duplicate badge")


	# --- stack heights within 0.1s ---
	var stacker = EntityView.new()
	root.add_child(stacker)
	stacker.entity_id = 9002
	stacker.position = Vector3(-2.5, 0, 0)
	await process_frame
	var ys: Array[float] = []
	for i in 3:
		stacker._spawn_damage_pop(10 + i, EntityView.DamagePopType.DAMAGE)
	var stacked := _pops(stacker)
	check(stacked.size() >= 3, "stack spawned 3 pops (got %d)" % stacked.size())
	for c in stacked:
		ys.append((c as Label3D).position.y)
	ys.sort()
	check(ys.size() >= 3, "collected stack Ys")
	if ys.size() >= 3:
		check(not is_equal_approx(ys[0], ys[1]) and not is_equal_approx(ys[1], ys[2]) and not is_equal_approx(ys[0], ys[2]),
			"stack Ys distinct within 0.1s: %s" % str(ys))
		check(ys[1] - ys[0] > 0.2 and ys[2] - ys[1] > 0.2, "stack spacing >= stack step")

	for i in 50:
		stacker._spawn_damage_pop(i, EntityView.DamagePopType.CRIT)
	check(_pops(stacker).size() == 3 and _pops(stacker).all(func(p): return stacked.has(p)), "50 hits reuse three rows")
	check(_pops(stacker).any(func(p): return p.text == "49!"), "latest hit survives overflow")
	await create_timer(1.2).timeout
	await process_frame
	check(stacker._damage_pop_active == 0, "pop active count recycled after free (got %d)" % stacker._damage_pop_active)

	check(_pops(stacker).is_empty(), "expired rows lose active metadata")
	stacker._spawn_damage_pop(2, EntityView.DamagePopType.DAMAGE)
	var reused := _find_pop(stacker, EntityView.DamagePopType.DAMAGE)
	check(stacked.has(reused) and not reused.get_child(0).visible and reused.outline_modulate.a == 1.0, "idle reuse restores outline and clears badge")
	stacker.queue_free()

	var stage := Node3D.new()
	root.add_child(stage)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.05, 0.07, 0.12)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.8, 1.0)
	env.environment.ambient_light_energy = 0.85
	stage.add_child(env)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-50, -30, 0)
	light.light_energy = 1.5
	stage.add_child(light)
	var cam := Camera3D.new()
	stage.add_child(cam)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 6.5
	cam.position = Vector3(1.2, 4.2, 7.5)
	cam.look_at(Vector3(1.2, 1.6, 0))
	cam.current = true

	var floor_mesh := MeshInstance3D.new()
	floor_mesh.mesh = PlaneMesh.new()
	(floor_mesh.mesh as PlaneMesh).size = Vector2(20, 20)
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.08, 0.12, 0.18)
	floor_mesh.material_override = floor_mat
	stage.add_child(floor_mesh)

	enemy.reparent(stage)
	self_ev.reparent(stage)
	enemy.position = Vector3(0, 0, 0)
	self_ev.position = Vector3(2.4, 0, 0)

	# Freeze mid-rise at the same instant for both captures.
	enemy._spawn_damage_pop(0, EntityView.DamagePopType.MISS)
	enemy._spawn_damage_pop(55, EntityView.DamagePopType.EXCELLENT)
	enemy._spawn_damage_pop(77, EntityView.DamagePopType.CRIT)
	self_ev._spawn_damage_pop(14, EntityView.DamagePopType.HURT)
	self_ev._spawn_damage_pop(30, EntityView.DamagePopType.HEAL)
	for tween in get_processed_tweens():
		tween.pause()
		tween.custom_step(0.14)

	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
	for vp in SIZES:
		var tag := "%dx%d" % [vp.x, vp.y]
		root.size = vp
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		var path := OUT.path_join("pops_crit_miss_%s.png" % tag)
		check(root.get_texture().get_image().save_png(path) == OK, "screenshot %s" % path)
		var legacy := OUT_LEGACY.path_join("pops_four_types_%s.png" % tag)
		DirAccess.make_dir_recursive_absolute(OUT_LEGACY)
		root.get_texture().get_image().save_png(legacy)

	print("damage_pop_verify: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)
