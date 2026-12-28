extends SceneTree

var failures := 0

func check(ok: bool, message: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", message])
	if not ok:
		failures += 1

func wait_real(seconds: float) -> void:
	var deadline := Time.get_ticks_usec() + int(seconds * 1000000)
	while Time.get_ticks_usec() < deadline:
		await process_frame

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	RenderingServer.render_loop_enabled = false
	root.disable_3d = true
	Engine.max_fps = 120
	var app = root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_class = 3
	# b2e9733 gated casts on skill_learned; seed class kits like other skill verifies.
	for sid in ServerRules.class_skill_ids(3):
		app.skill_levels[int(sid)] = 1
	for sid in ServerRules.class_skill_ids(2):
		app.skill_levels[int(sid)] = 1
	app.skill_levels_version += 1
	var world = load("res://tests/game_feel_recording_world.gd").new()
	for node_name in ["Entities", "Ground", "CameraRig", "HudName", "HudPos", "Tip", "Sun"]:
		var child: Node
		if node_name == "CameraRig":
			child = load("res://scripts/game/camera_follow.gd").new()
			var camera_child := Camera3D.new()
			camera_child.name = "Camera3D"
			child.add_child(camera_child)
		elif node_name == "Ground":
			child = MeshInstance3D.new()
		elif node_name == "Sun":
			child = DirectionalLight3D.new()
		elif node_name in ["HudName", "HudPos", "Tip"]:
			child = Label.new()
		else:
			child = Node3D.new()
		child.name = node_name
		world.add_child(child)
		child.owner = world
		child.unique_name_in_owner = true
	root.add_child(world)
	var player = load("res://scripts/game/entity_view.gd").new()
	world.add_child(player)
	player.entity_id = 1
	player.tile = Vector2i(50, 55)
	player.position = Vector3(50, 0, 55) * GameConfig.TILE
	# Deterministic one-second attack clip, no model import/compile timing noise.
	var anim := AnimationPlayer.new()
	player.add_child(anim)
	player._anim = anim
	var lib := AnimationLibrary.new()
	var attack := Animation.new()
	attack.length = 1.0
	lib.add_animation("Attack", attack)
	var walk := Animation.new()
	walk.length = 1.0
	lib.add_animation("Walk", walk)
	anim.add_animation_library("", lib)
	world._me = player
	var cam = load("res://scripts/game/camera_follow.gd").new()
	var camera := Camera3D.new()
	camera.name = "Camera3D"
	cam.add_child(camera)
	world.add_child(cam)
	var ctrl = load("res://scripts/game/player_controller.gd").new()
	world.add_child(ctrl)
	ctrl.setup(player, cam, world)
	world._controller = ctrl
	var hud = load("res://scripts/ui/mu_hud.gd").new()
	hud._controller = ctrl
	world.add_child(hud)
	world._hud = hud
	var target = load("res://scripts/game/entity_view.gd").new()
	world.add_child(target)
	target.entity_id = 2
	target.kind = 1
	target.tile = Vector2i(50, 56)
	target.position = player.position + Vector3(0, 0, GameConfig.TILE)
	world._entities[2] = target
	world._selected_target = target
	await wait_real(0.1)
	player.play_attack_towards(target.position)
	ctrl.set_stick(Vector2.RIGHT)
	ctrl._acc = 1.0
	var start: Vector3 = player.position
	await wait_real(0.2)
	check(player.position == start and player._attack_remaining > 0.4, "held movement cannot cancel pre-damage swing")
	# Wait on swing progress, not frame count or a loaded wall-clock assumption.
	while player._attack_remaining > 0.4:
		await process_frame
	var began := Time.get_ticks_msec()
	while player.position == start and Time.get_ticks_msec() - began < 100:
		await process_frame
	check(player.position != start and player._attack_remaining == 0, "post-60% movement cancels recovery and moves within 100ms")
	print("OBSERVED recovery movement latency_ms=", Time.get_ticks_msec() - began)
	ctrl.set_stick(Vector2.ZERO)
	player.stop_movement()
	player.tile = Vector2i(50, 55)
	player.position = start
	world._selected_target = target
	var gesture = hud._skill_aim
	# Dispatch actual pointer events through the GUI and global capture, outside button on release.
	var button: Button = hud._skill_buttons[0]
	var center := button.get_global_rect().get_center()
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = center
	root.push_input(down, true)
	var held_radius := 0.0
	if is_instance_valid(gesture.indicator):
		held_radius = gesture.indicator.mesh.get_aabb().size.x * 0.5
	check(is_equal_approx(held_radius, ServerRules.skill_range(ServerRules.slot_skill_id(app.my_class, 1)) * GameConfig.TILE), "held indicator radius equals ServerRules skill range before dragging")
	var up := down.duplicate()
	up.pressed = false
	root.push_input(up, true)
	await process_frame
	check(world.casts.size() == 1 and world.casts[-1].target == 2, "quick mouse tap casts at current target")
	ctrl._skill_cd = 0
	var axes: Dictionary = cam.move_axes()
	var aimed = load("res://scripts/game/entity_view.gd").new()
	world.add_child(aimed)
	aimed.kind = 1
	aimed.entity_id = 3
	aimed.position = start + axes.right * GameConfig.TILE * 2
	aimed.tile = Vector2i(roundi(aimed.position.x / GameConfig.TILE), roundi(aimed.position.z / GameConfig.TILE))
	world._entities[3] = aimed
	var touch := InputEventScreenTouch.new()
	touch.index = 7
	touch.pressed = true
	touch.position = center
	root.push_input(touch, true)
	var drag := InputEventScreenDrag.new()
	drag.index = 7
	drag.position = center + Vector2(100, 0)
	root.push_input(drag, true)
	await process_frame
	check(is_instance_valid(gesture.indicator) and gesture.indicator.visible, "touch drag displays world indicator")
	var direction: Vector3 = gesture.aim.direction
	touch.pressed = false
	touch.position = drag.position
	root.push_input(touch, true)
	await process_frame
	check(world.casts.size() == 2 and world.casts[-1].target == 3, "drag release casts in aimed direction, not old target")
	check(Vector3(sin(player._target_yaw), 0, cos(player._target_yaw)).dot(direction) > 0.99, "attack presentation faces aim")
	check(world._selected_target == target, "aim does not replace auto-attack lock")
	ctrl._skill_cd = 0
	root.push_input(down, true)
	var motion := InputEventMouseMotion.new()
	motion.position = center + Vector2(100, 0)
	root.push_input(motion, true)
	motion = motion.duplicate()
	motion.position = center
	root.push_input(motion, true)
	root.push_input(up, true)
	await process_frame
	check(world.casts.size() == 2, "drag back cancels without casting")
	ctrl._skill_cd = 0
	root.push_input(down, true)
	motion = motion.duplicate()
	motion.position = Vector2(root.get_visible_rect().size.x * 0.5, 50)
	root.push_input(motion, true)
	var cancel_zone := gesture.get_node_or_null("CancelZone") as Control
	check(cancel_zone != null and cancel_zone.visible and cancel_zone.size.y >= 44 and cancel_zone.get_global_rect().has_point(motion.position), "drag reveals phone-sized top cancel zone")
	var cancel_up := up.duplicate()
	cancel_up.position = motion.position
	var casts_before_cancel: int = world.casts.size()
	root.push_input(cancel_up, true)
	await process_frame
	check(world.casts.size() == casts_before_cancel, "release in top cancel zone does not cast")
	# Release-only position must cancel too, without relying on a final drag event.
	touch.pressed = true
	touch.position = center
	root.push_input(touch, true)
	root.push_input(drag, true)
	check(gesture.aim.direction.dot(axes.right) > 0.99, "cancel test first aims toward an eligible target")
	touch.pressed = false
	touch.position = cancel_up.position
	root.push_input(touch, true)
	await process_frame
	check(world.casts.size() == casts_before_cancel and ctrl._pending_slot == 0, "touch release-only top cancel prevents eligible cast and buffer")
	check(not is_instance_valid(gesture.indicator) and not cancel_zone.visible, "cancel clears indicator and zone")
	ctrl._skill_cd = 0.06
	gesture.begin(0, -1, center)
	gesture.update_drag(center + Vector2(100, 0))
	gesture.finish()
	check(ctrl._pending_slot == 1 and not ctrl._pending_aim.is_empty(), "aim survives 200ms skill buffer")
	await wait_real(0.12)
	check(world.casts.size() == 3 and world.casts[-1].target == 3, "buffered aim casts toward original direction")
	ctrl._skill_cd = 0
	app.my_class = 2
	gesture.begin(1, -1, center)
	gesture.update_drag(center + Vector2(45, 0))
	var indicator_mesh: Mesh = gesture.indicator.mesh
	var vertices: PackedVector3Array = indicator_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var expected_radius := ServerRules.skill_range(202) * GameConfig.TILE
	check(is_equal_approx(vertices[32].length(), expected_radius), "magic AoE cast circle uses existing 3-tile cast range, not invented radius")
	var aoe_center: Vector3 = gesture.aim.direction * float(gesture.aim.distance) + Vector3(0, 0.025, 0)
	check(is_equal_approx(vertices[128].distance_to(aoe_center), expected_radius), "AoE adds effect circle at aimed point using shared effect radius")
	gesture.update_drag(center)
	gesture.finish()
	app.my_class = 3
	# Unlearned aimed skill must hard-fail like request_skill (defense-in-depth gate).
	var unlearned_id := ServerRules.slot_skill_id(3, 1)
	var learned_backup: int = int(app.skill_levels.get(unlearned_id, 0))
	app.skill_levels.erase(unlearned_id)
	app.skill_levels_version += 1
	var casts_before_unlearned: int = world.casts.size()
	var unlearned_aim := {"direction": axes.right, "distance": 2.0}
	var unlearned_sent := bool(world.request_aimed_skill(1, unlearned_aim))
	check(not unlearned_sent and world.casts.size() == casts_before_unlearned, "unlearned skill via request_aimed_skill returns false and does not cast")
	app.skill_levels[unlearned_id] = learned_backup
	app.skill_levels_version += 1
	var before_empty: int = world.casts.size()
	gesture.begin(3, 7, center)
	gesture.update_drag(center + Vector2(100, 0))
	gesture.finish()
	check(gesture.index == -1 and not is_instance_valid(gesture.indicator) and world.casts.size() == before_empty, "empty skill slot never previews or casts")
	# Existing potion/attack entry points and dash are exercised by their full regression scripts.
	check(hud._skill_buttons[4].pressed.is_connected(hud._on_skill_button_pressed.bind(4)), "potion button retains pressed callback")
	check(hud._attack_button.pressed.is_connected(hud._on_attack_button_pressed), "attack button retains pressed callback")
	check(hud._dash_button != null, "dash button retained")
	world.queue_free()
	await process_frame
	print("GAME_FEEL_BATCH2 failures=", failures)
	quit(0 if failures == 0 else 1)
