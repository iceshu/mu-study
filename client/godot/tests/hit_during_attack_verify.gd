extends SceneTree
## A3: hit reaction during own attack must not replace the attack clip with idle.
## Mid-swing apply_server_damage() still flashes / FX / float text, but keeps SwordSlash.

var failures := 0

func check(ok: bool, message: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", message])
	if not ok:
		failures += 1

func wait_real(seconds: float) -> void:
	var deadline := Time.get_ticks_usec() + int(seconds * 1000000.0)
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
	app.my_class = 1

	var player = load("res://scripts/game/entity_view.gd").new()
	root.add_child(player)
	player.entity_id = 1
	player._class_id = 1
	player.max_hp = 100
	player.hp = 100
	player.position = Vector3(50, 0, 55)
	var anim := AnimationPlayer.new()
	player.add_child(anim)
	player._anim = anim
	var lib := AnimationLibrary.new()
	var attack := Animation.new()
	attack.length = 6.58
	lib.add_animation("SwordSlash", attack)
	var idle := Animation.new()
	idle.length = 2.0
	lib.add_animation("Idle", idle)
	var hit := Animation.new()
	hit.length = 1.0
	lib.add_animation("HitRecieve", hit)
	anim.add_animation_library("", lib)

	for _i in range(20):
		await process_frame

	var cfg: Dictionary = ClassVisuals.attack(1)
	var clip := str(cfg.get("clip", "SwordSlash"))
	var duration := float(cfg.get("duration", 0.6))

	player.play_attack_towards(player.position + Vector3(1.0, 0.0, 0.0))
	# Hold the swing lock across the sample window so hitch frames cannot idle early.
	player._attack_remaining = maxf(player._attack_remaining, duration + 0.6)
	check(anim.current_animation == clip, "pre-hit current_animation is %s" % clip)
	check(player._attack_remaining > 0.0, "pre-hit _attack_remaining > 0")

	player.apply_server_damage(12, false, 88, 100)
	check(player.hp == 88, "server hp applied (got %d)" % player.hp)
	# Must not switch onto the hit clip while swinging.
	check(anim.current_animation == clip, "post-hit still on attack clip (got %s)" % anim.current_animation)
	check(anim.current_animation != "HitRecieve", "post-hit did not play HitRecieve")
	check(anim.current_animation != "Idle", "post-hit did not switch to Idle")

	var marked := Time.get_ticks_usec()
	while (Time.get_ticks_usec() - marked) / 1000000.0 < 0.5:
		player._attack_remaining = maxf(player._attack_remaining, 0.25)
		check(anim.current_animation == clip, "within 0.5s still on attack (got %s)" % anim.current_animation)
		if anim.current_animation != clip:
			break
		await process_frame

	check(anim.current_animation != "Idle", "0.5s window never fell to Idle")
	check(player._attack_remaining > 0.0, "attack lock still held after 0.5s")

	# Control: when not attacking, hit reaction may play HitRecieve.
	player._attack_remaining = 0.0
	player._play_idle()
	check(anim.current_animation == "Idle", "control idle before non-attack hit")
	player._play_hit_reaction()
	check(anim.current_animation == "HitRecieve", "non-attack hit plays HitRecieve")

	print("RESULT failures=%d" % failures)
	quit(1 if failures > 0 else 0)
