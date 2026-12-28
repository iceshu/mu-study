extends SceneTree

var failures := 0
func check(ok: bool, message: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", message])
	if not ok:
		failures += 1

func wait_real(seconds: float) -> void:
	var until := Time.get_ticks_msec() + int(seconds * 1000)
	while Time.get_ticks_msec() < until:
		await process_frame

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	Engine.max_fps = 120
	RenderingServer.render_loop_enabled = false
	var app := root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.map_id = "lorencia"
	app.my_pos = Vector2i(50, 55)
	var world = load("res://scenes/map.tscn").instantiate()
	world.hide()
	root.add_child(world)
	await wait_real(1.0)
	var me = world._me
	var ctrl = world._controller
	# Locate a clear corridor using the production collision helper.
	var start := Vector2i(30, 30)
	for y in range(10, 70):
		for x in range(10, 70):
			var clear := true
			for i in range(4):
				clear = clear and not world.is_blocked(x+i, y)
			if clear:
				start = Vector2i(x,y)
				break
	me.set_tile_instant(start.x, start.y)
	ctrl.set_physics_process(false)
	check(world.request_dash(Vector2i.RIGHT), "offline dash accepted")
	check(not world.request_dash(Vector2i.RIGHT), "second dash cannot double-displace")
	await wait_real(0.12)
	check(me.position.x > start.x and me.position.x < start.x+3, "physics tween mid-dash")
	await wait_real(0.20)
	check(me.tile == start+Vector2i(3,0), "dash lands exactly three tiles ahead")
	check(world.dash_cooldown() > 2.0, "3s cooldown running")
	await wait_real(0.35)
	check(world.find_children("DashGhost", "", false).is_empty(), "trail cleaned up")
	me._target_yaw = PI/2
	check(ctrl.dash_direction() == Vector2i.RIGHT, "no input uses facing")
	ctrl.set_stick(Vector2(0, -1))
	var axes: Dictionary = world.camera_rig.move_axes()
	var direction: Vector2i = ctrl.dash_direction()
	check(direction != Vector2i.ZERO and Vector3(direction.x,0,direction.y).dot(axes.forward) > 0, "held joystick uses camera-relative movement")
	ctrl.set_stick(Vector2.ZERO)
	# Exercise the real controller/world path; freeze controller callbacks so
	# global-CD and buffer assertions do not depend on frame timing.
	ctrl.set_process(false)
	world._skill_cd[1] = 0.0
	world._dash_until = 0
	me.set_tile_instant(start.x, start.y)
	ctrl.trigger_mu_skill(1)
	var global_cd: float = ctrl._skill_cd
	check(global_cd > 0.0, "damage skill establishes global cooldown")
	ctrl.trigger_mu_skill(5)
	check(world.dash_cooldown() > 2.9 and ctrl._pending_slot == 0, "dash fires immediately after skill despite global cooldown")
	check(ctrl._skill_cd == global_cd, "dash does not reset damage-skill global cooldown")
	await wait_real(0.25)
	var landed: Vector2i = me.tile
	check(landed == start + Vector2i.RIGHT * 3, "post-skill dash actually displaces player")
	ctrl.trigger_mu_skill(5)
	ctrl._process(0.0)
	check(ctrl._pending_slot == 5 and me.tile == landed, "own 3s cooldown still blocks dash with global cooldown active")
	ctrl._pending_until = Time.get_ticks_msec() - 1
	ctrl._process(0.0)
	check(ctrl._pending_slot == 0, "blocked dash expires instead of firing after buffer window")

	world._skill_cd[1] = 0.0
	world._dash_until = 0
	world._dash_pending = true
	world._dash_sent_at = Time.get_ticks_msec()
	ctrl.trigger_mu_skill(5)
	ctrl._process(0.0)
	check(ctrl._pending_slot == 5 and world._dash_pending and me.tile == landed and world.dash_cooldown() == 0.0, "pending-1009 busy flag still blocks dash")
	world._dash_pending = false
	me.set_tile_instant(start.x, start.y)
	ctrl._process(0.0)
	check(ctrl._pending_slot == 0 and world.dash_cooldown() > 2.9 and ctrl._skill_cd == global_cd, "buffered dash fires when ready even while global cooldown remains")
	await wait_real(0.25)

	world._skill_cd[1] = 0.0
	world._dash_until = 0
	me.set_tile_instant(start.x, start.y)
	Engine.time_scale = 0.0
	ctrl.trigger_mu_skill(5)
	ctrl._process(0.0)
	check(ctrl._pending_slot == 5 and world.dash_cooldown() == 0.0, "hit-stop still buffers dash despite global cooldown exemption")
	Engine.time_scale = 1.0
	ctrl._process(0.0)
	check(ctrl._pending_slot == 0 and world.dash_cooldown() > 2.9, "hit-stop buffered dash fires on restore during global cooldown")
	await wait_real(0.25)

	for slot in range(1, 5):
		var skill_id: int = ServerRules.slot_skill_id(app.my_class, slot)
		# Knight only has 2 skills; empty slots early-return in trigger_mu_skill (no buffer).
		if skill_id == 0:
			continue
		world._skill_cd[skill_id] = 0.0
		ctrl._skill_cd = 1.5
		ctrl.trigger_mu_skill(slot)
		ctrl._process(0.0)
		check(ctrl._pending_slot == slot and ctrl._skill_cd == 1.5, "slot %d still buffers during global cooldown" % slot)
		ctrl._skill_cd = 0.0
		ctrl._process(0.0)
		check(ctrl._pending_slot == 0 and ctrl._skill_cd > 0.0, "slot %d buffered skill fires when global cooldown clears" % slot)
	ctrl._skill_cd = 0.0
	ctrl.set_process(true)
	world._skill_cd[1] = 0.1
	ctrl.trigger_mu_skill(5)
	check(ctrl._pending_slot == 5, "dash reuses 200ms skill buffer")
	await wait_real(0.35)
	check(world.dash_cooldown() > 2.0, "buffer fires when cooldown ends")
	world._skill_cd[1] = 0.0
	world._dash_until = 0
	me.set_tile_instant(0,0)
	check(not world.request_dash(Vector2i.LEFT), "map bound rejects without teleport")
	check(me.tile == Vector2i.ZERO, "never outside bounds")
	# Find a real adjacent wall and assert zero-displacement rejection.
	var wall_tested := false
	for y in range(0, 100):
		for x in range(0, 100):
			if not world.is_blocked(x,y) and world.is_blocked(x+1,y):
				me.set_tile_instant(x,y)
				check(not world.request_dash(Vector2i.RIGHT), "immediate wall rejected")
				check(not world.is_blocked(me.tile.x,me.tile.y), "never inside wall")
				wall_tested = true
				break
		if wall_tested:
			break
	check(wall_tested, "tested real wall")
	app.offline = false
	world._skill_cd[1] = 2.9
	check(not world.request_dash(Vector2i.RIGHT), "authoritative cooldown prevents online request")
	world._skill_cd[1] = 0.0
	check(not world.request_dash(Vector2i.RIGHT), "disconnected online dash never teleports")
	print("dash_verify failures=", failures)
	quit(1 if failures else 0)
