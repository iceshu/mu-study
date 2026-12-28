extends SceneTree
## Regression: imported attack clips run 6-9 s (warrior SwordSlash 6.58 s,
## elf Shoot_OneHanded 9.04 s). With a locked target in range, auto-attack
## re-swung every 0.65 s and the clip-length lock blocked the stick forever.

var failures := 0

func check(ok: bool, message: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", message])
	if not ok:
		failures += 1

func wait_real(seconds: float) -> void:
	var deadline := Time.get_ticks_usec() + int(seconds * 1000000)
	while Time.get_ticks_usec() < deadline:
		await process_frame

# Probe both sides of the damage frame without wall-clock scheduling noise,
# then let the real physics/tween path demonstrate immediate movement.
func verify_movement_window(player, ctrl, world, label: String) -> void:
	ctrl.set_physics_process(false)
	player.set_process(false)
	ctrl.set_stick(Vector2.RIGHT)
	var start: Vector3 = player.position
	for remaining_fraction in [1.0, 0.401]:
		player._attack_remaining = player._attack_duration * remaining_fraction
		ctrl._physics_process(1.0 / 60.0)
		check(player.position == start and not player._moving and player._attack_remaining > 0.0,
			"%s: movement cannot interrupt first 60%% (remaining %.3f)" % [label, remaining_fraction])
	check(world._selected_target == null, label + ": steering clears target even during wind-up")
	player._attack_remaining = player._attack_duration * 0.4
	ctrl._physics_process(1.0 / 60.0)
	check(player._attack_remaining == 0.0 and player._moving,
		label + ": at 60% steering cancels recovery and starts movement in same physics tick")
	player.set_process(true)
	ctrl.set_physics_process(true)
	var began := Time.get_ticks_msec()
	while player.position.distance_to(start) < 0.01 and Time.get_ticks_msec() - began < 100:
		await process_frame
	check(player.position.distance_to(start) >= 0.01, label + ": real tween moves within 100ms")
	print("OBSERVED ", label, " recovery movement latency_ms=", Time.get_ticks_msec() - began)
	ctrl.set_stick(Vector2.ZERO)
	player.stop_movement()

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	RenderingServer.render_loop_enabled = false
	root.disable_3d = true
	Engine.max_fps = 120
	var app = root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_class = 1
	# The cast path refuses unlearned skills (skill learning module), and this
	# test never syncs skills from a server: learn the resolved slot-1 skill
	# so trigger_mu_skill can exercise the presentation + buffering path.
	# Same fixture as skills_panel_verify.
	app.skill_levels[ServerRules.slot_skill_id(app.my_class, 1)] = 1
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
	var anim := AnimationPlayer.new()
	player.add_child(anim)
	player._anim = anim
	var lib := AnimationLibrary.new()
	var attack := Animation.new()
	attack.length = 6.58 # warrior.glb SwordSlash
	lib.add_animation("SwordSlash", attack)
	var walk := Animation.new()
	walk.length = 1.0
	lib.add_animation("Walk", walk)
	anim.add_animation_library("", lib)
	world._me = player
	var cam = world.get_node("CameraRig")
	var ctrl = load("res://scripts/game/player_controller.gd").new()
	world.add_child(ctrl)
	ctrl.setup(player, cam, world)
	world._controller = ctrl
	var target = load("res://scripts/game/entity_view.gd").new()
	world.add_child(target)
	target.entity_id = 2
	target.kind = 1
	target.hp = 100
	target.tile = Vector2i(50, 56)
	target.position = player.position + Vector3(0, 0, GameConfig.TILE)
	world._entities[2] = target
	world._selected_target = target
	await wait_real(0.1)
	# Let auto-attack swing a few times on the locked, in-range target.
	await wait_real(1.5)
	check(player._attack_duration <= player.MAX_SWING_LOCK, "swing lock capped (%.2fs)" % player._attack_duration)
	ctrl.set_stick(Vector2.RIGHT)
	var start: Vector3 = player.position
	var began := Time.get_ticks_msec()
	while player.position.distance_to(start) < 0.05 and Time.get_ticks_msec() - began < 1500:
		await process_frame
	var waited := Time.get_ticks_msec() - began
	check(player.position.distance_to(start) >= 0.05, "held stick moves within 1.5s of auto-attack (waited %dms)" % waited)
	check(world._selected_target == null, "steering drops the auto-attack lock")
	ctrl.set_stick(Vector2.ZERO)
	player.stop_movement()
	world._selected_target = target
	player.play_attack_towards(target.position)
	await verify_movement_window(player, ctrl, world, "normal attack")

	# Go through the actual skill request and presentation, not just play_attack.
	world._selected_target = target
	ctrl._skill_cd = 0.0
	var casts_before: int = world.casts.size()
	ctrl.trigger_mu_skill(1)
	check(world.casts.size() == casts_before + 1 and player._attack_remaining > 0.0,
		"skill request starts a capped attack presentation")
	check(player._attack_duration <= player.MAX_SWING_LOCK, "skill swing uses MAX_SWING_LOCK")
	await verify_movement_window(player, ctrl, world, "skill cast")

	# Actual key delivery must survive a real GameFeel stop (not a manually
	# restored time_scale). The stick remains held across the frozen interval.
	var feel = load("res://scripts/game/game_feel.gd").new()
	world.add_child(feel)
	ctrl._skill_cd = 0.0
	player._attack_remaining = 0.0
	casts_before = world.casts.size()
	start = player.position
	feel.hit_stop(0.090)
	check(Engine.time_scale == 0.0, "GameFeel.hit_stop freezes simulation")
	ctrl.set_stick(Vector2.RIGHT)
	var key := InputEventKey.new()
	key.keycode = KEY_1
	key.pressed = true
	root.push_input(key, true)
	await process_frame
	check(Engine.time_scale == 0.0 and ctrl._pending_slot == 1,
		"actual skill key is buffered while time_scale is zero")
	check(world.casts.size() == casts_before and player.position == start,
		"frozen input neither casts nor moves early")
	while Engine.time_scale == 0.0:
		await process_frame
	var resumed := Time.get_ticks_msec()
	while world.casts.size() == casts_before and Time.get_ticks_msec() - resumed < 100:
		await process_frame
	check(ctrl._pending_slot == 0 and world.casts.size() == casts_before + 1,
		"buffered skill fires exactly once after hit-stop restores")
	check(ctrl._stick == Vector2.RIGHT, "stick input survives hit-stop")
	# The buffered skill still enforces its wind-up; held movement then wins.
	check(player.position == start and player._attack_remaining > player._attack_duration * 0.4,
		"buffered skill cannot move before its damage frame")
	var deadline := Time.get_ticks_msec() + 1500
	while player.position.distance_to(start) < 0.01 and Time.get_ticks_msec() < deadline:
		await process_frame
	check(player.position.distance_to(start) >= 0.01 and player._attack_remaining == 0.0,
		"stick held during hit-stop moves after buffered skill wind-up")
	check(world.casts.size() == casts_before + 1 and Engine.time_scale == 1.0,
		"hit-stop leaves normal time scale and no duplicate cast")
	ctrl.set_stick(Vector2.ZERO)
	world.queue_free()
	await process_frame
	print("SWING_LOCK ", "PASS" if failures == 0 else "FAIL")
	quit(1 if failures else 0)
