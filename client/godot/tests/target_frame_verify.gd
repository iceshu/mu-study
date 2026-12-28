extends SceneTree

# X2 target frame.
# xvfb-run -a ~/workspace/tools/godot/godot --path client/godot --audio-driver Dummy --rendering-method gl_compatibility --script res://tests/target_frame_verify.gd
#
# Covers: lock → frame shows name/level/HP matching overhead (same server numbers);
# death hides within 0.5s; ✕ cancels via cancel_target; panel open hides with chrome;
# cycle_target updates the frame; boss border colour; 1280×720 + 844×390 screenshots.
const OUT := "/home/hatch/workspace/verification/ux-gap/x2"
const SIZES := [Vector2i(1280, 720), Vector2i(844, 390)]

var failures := 0

func check(ok: bool, text: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", text])
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func _wait(sec: float) -> void:
	await create_timer(sec).timeout

func _frame() -> Control:
	var world = root.get_node_or_null("MapWorld")
	if world == null:
		for c in root.get_children():
			if c.has_method("cancel_target"):
				world = c
				break
	if world == null or world._hud == null:
		return null
	return world._hud.get_node_or_null("TargetFrame")

func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(path) == OK, "screenshot " + path)

func run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	var app := root.get_node("GameApp")
	app.offline = true
	app.map_id = "lorencia"
	app.my_entity_id = 1
	app.my_pos = Vector2i(50, 55)
	app.hp = 100
	app.max_hp = 100
	app.pk_mode = false
	app.attack_players_first = false
	app.target_lowest_hp_first = false

	var world = load("res://scenes/map.tscn").instantiate()
	world.name = "MapWorld"
	root.add_child(world)
	await process_frame
	await process_frame
	var hud = world._hud
	var tf: Control = hud.get_node_or_null("TargetFrame")
	check(tf != null, "TargetFrame mounted on HUD")
	check(not tf.visible, "hidden with no lock")

	# Three dedicated monsters (high ids avoid lorencia preview 201–206).
	# Resolve after autoload startup; EntityView references GameApp.
	var EV = load("res://scripts/game/entity_view.gd")
	var NEAR := 99001
	var MID := 99002
	var BOSS := 99003
	var rows := [
		[NEAR, Vector2i(52, 55), 80, 100, "蜘蛛", false],
		[MID, Vector2i(50, 60), 30, 100, "猎犬怪", false],
		[BOSS, Vector2i(41, 55), 120, 200, "美杜莎", true],
	]
	for row in rows:
		var ev = EV.new()
		ev.setup_logical(row[0], row[4], row[1].x, row[1].y, 1, 1)
		ev.visible = true
		ev.max_hp = row[3]
		ev.hp = row[2]
		if row[5]:
			ev.set_meta("boss", true)
			ev.set_meta("level", 175)
		world._entities[ev.entity_id] = ev
		world.add_child(ev)
	# Isolate cycle/lock to our three (preview monsters sit within 12 tiles).
	for id in world._entities.keys():
		if int(id) in [NEAR, MID, BOSS]:
			continue
		var other = world._entities[id]
		if other != null and other.kind == 1:
			other.hp = 0

	if not is_instance_valid(world._me):
		world._me = EV.new()
		world._me.setup_logical(1, "hero", 50, 55, 0, 1)
		world.add_child(world._me)
	else:
		world._me.tile = Vector2i(50, 55)

	# --- Lock monster: frame appears, HP matches server/overhead numbers ---
	world.cancel_target()
	world._selected_target = world._entities[NEAR]
	world._selected_target.set_selected(true)
	await process_frame
	await process_frame
	tf = hud.get_node_or_null("TargetFrame")
	check(tf.visible, "lock shows target frame")
	check(tf.name_label.text == "蜘蛛", "name is 蜘蛛")
	check(tf.level_label.text == "Lv.?", "unknown monster level is Lv.? (no Lv.12 invent)")
	check(tf._snap_hp == 80 and tf._snap_max_hp == 100, "snap HP 80/100 from entity (server)")
	check(tf.hp_label.text == "80/100", "hp label 80/100")
	check(is_equal_approx(tf.hp_ratio, 0.8), "hp_ratio 0.8 matches overhead source")
	check(tf.border_color == tf.BORDER_MONSTER, "monster border colour")

	# Same-frame server 1016 numbers drive both overhead bar and target frame.
	world._entities[NEAR].apply_server_damage(15, false, 65, 100)
	await process_frame
	check(world._entities[NEAR].hp == 65 and tf._snap_hp == 65 and tf.hp_label.text == "65/100",
		"1016 targetHp drives frame and entity together (65/100)")

	# --- cycle_target updates frame ---
	var seq: Array[int] = []
	for i in 3:
		var n = world.cycle_target()
		seq.append(n.entity_id if n else -1)
		await process_frame
	print("cycle sequence: ", seq)
	check(seq == [MID, BOSS, NEAR], "cycle distance order mid/boss/near")
	check(tf.visible and tf.name_label.text == "蜘蛛", "frame follows cycle back to 蜘蛛")
	world.cycle_target()
	await process_frame
	check(tf.name_label.text == "猎犬怪" and tf._snap_hp == 30, "frame follows next cycle to 猎犬怪")

	# --- ✕ cancels via existing cancel_target ---
	world._selected_target = world._entities[NEAR]
	world._selected_target.set_selected(true)
	await process_frame
	check(tf.visible, "re-lock before ✕")
	tf.close_button.pressed.emit()
	await process_frame
	check(world._selected_target == null, "✕ calls cancel_target")
	check(not tf.visible and not tf._has_snap, "✕ hides frame immediately")

	# --- Death: hide within 0.5s ---
	var victim = world._entities[MID]
	world._selected_target = victim
	victim.set_selected(true)
	await process_frame
	check(tf.visible, "locked before death")
	victim.set_server_hp(0, 100)
	# Mirror map_world._on_entity_die selection clear + dying group.
	world.cancel_target()
	victim.add_to_group(world.DYING_GROUP)
	await process_frame
	check(tf.visible and tf._has_snap and tf._hide_deadline_ms > 0, "still visible right after death (deadline armed)")
	var deadline: int = tf._hide_deadline_ms
	# Linger: still up halfway to the 0.5s deadline.
	while Time.get_ticks_msec() < deadline - 250:
		await process_frame
	check(tf.visible and tf._has_snap, "still visible midway through 0.5s death linger")
	while Time.get_ticks_msec() < deadline + 30:
		await process_frame
	# Ensure at least one _process runs after the deadline clock.
	await process_frame
	await process_frame
	check(not tf.visible and not tf._has_snap, "hidden within 0.5s after death")

	# --- Panel open hides with top-bar chrome (U1) ---
	world._entities[NEAR].set_server_hp(80, 100)
	world._selected_target = world._entities[NEAR]
	world._selected_target.set_selected(true)
	await process_frame
	check(tf.visible, "visible before panel")
	hud.open_panel("bag")
	await process_frame
	check(hud._panel == "bag" and not tf.visible, "panel open hides target frame with chrome")
	check(tf._has_snap, "snap kept while panel open")
	hud.close_panel()
	await _wait(0.15)
	await process_frame
	await process_frame
	check(hud._panel == "" and tf.visible, "panel close restores target frame")

	# --- Screenshots @ dual resolutions ---
	for res in SIZES:
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
		root.size = res
		hud._test_vp = Vector2.ZERO
		await process_frame
		await process_frame
		hud._layout_touch_ui()
		var tag := "%dx%d" % [res.x, res.y]
		var safe: Rect2 = hud._safe_rect()
		var fr := Rect2(tf.position, tf.size)
		check(safe.grow(1.0).encloses(fr), "%s frame inside safe area" % tag)
		var mini: Rect2 = hud._minimap_rect(Vector2(res))
		check(not fr.intersects(mini), "%s frame clear of minimap" % tag)
		var menu_r: Rect2 = hud._menu_button_rect()
		check(not fr.intersects(menu_r), "%s frame clear of menu button" % tag)

		# Locked normal monster.
		world.cancel_target()
		world._selected_target = world._entities[NEAR]
		world._entities[NEAR].set_server_hp(65, 100)
		world._selected_target.set_selected(true)
		hud.close_panel()
		await _wait(0.12)
		await process_frame
		tf._sync_from_world()
		tf._layout()
		check(tf._portrait == null and tf._hp_rect().position.x == 13.0, "%s normal layout unchanged" % tag)
		await _shot(OUT.path_join("locked_monster_%s.png" % tag))

		# Boss border.
		world.cancel_target()
		world._selected_target = world._entities[BOSS]
		world._selected_target.set_selected(true)
		await process_frame
		tf._sync_from_world()
		tf._layout()
		check(tf.border_color == tf.BORDER_BOSS and tf._snap_kind == "boss", "%s boss border" % tag)
		check(tf.level_label.text == "Lv.175", "%s boss level from meta" % tag)
		check(tf._portrait != null and tf._portrait.resource_path.ends_with("/boss_50.png"), "%s preview portrait by catalog name" % tag)
		var boss_frame := Rect2(tf.position, tf.size)
		check(tf._hp_rect().position.x > 65 and not boss_frame.intersects(mini), "%s portrait clear of HP and frame clear of map" % tag)
		check(not boss_frame.intersects(hud._vitals_block_rect(Vector2(res))) and not boss_frame.intersects(menu_r), "%s boss frame clear of vitals and menu" % tag)
		await _shot(OUT.path_join("locked_boss_%s.png" % tag))

		# AOI templates without local region rows or boss flags on this map.
		for sample in [[18, "冰后", 12000], [60, "暗黑魔王", 50000]]:
			var boss = EV.new()
			boss.setup_logical(99004, sample[1], 51, 55, 1, 1)
			boss.set_meta("npc_tpl_id", sample[0])
			if sample[0] == 18:
				boss.set_meta("level", 40)
			boss.set_server_hp(int(sample[2] * 0.7), sample[2])
			world.add_child(boss)
			world.cancel_target()
			world._selected_target = boss
			boss.set_selected(true)
			await process_frame
			tf._sync_from_world()
			tf._layout()
			var stem: String = "boss_%d" % sample[0]
			check(tf._snap_kind == "boss" and tf._portrait != null and tf._portrait.resource_path.ends_with("/%s.png" % stem), "%s AOI portrait %s" % [tag, stem])
			await _shot(OUT.path_join("%s_%s.png" % [stem, tag]))
			world.cancel_target()
			boss.queue_free()
		world._selected_target = world._entities[BOSS]
		await process_frame

		# Panel open → hidden.
		hud.open_panel("bag")
		await process_frame
		check(not tf.visible, "%s hidden while panel open" % tag)
		await _shot(OUT.path_join("panel_hidden_%s.png" % tag))
		hud.close_panel()
		await _wait(0.12)

	world.queue_free()
	await process_frame
	root.size = Vector2i(1280, 720)
	print("TARGET_FRAME failures=%d" % failures)
	quit(failures)
