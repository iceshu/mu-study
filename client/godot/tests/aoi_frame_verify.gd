extends SceneTree
func _initialize():
	call_deferred("run")
func run():
	root.get_node("GameApp").offline = true
	var maximum := 0.0
	for pass_index in range(2):
		var entities := []
		for i in range(30):
			var entity = load("res://scripts/game/entity_view.gd").new()
			root.add_child(entity)
			entity.setup_logical(91000 + i, "骷髅战士", i, 0, 1)
			entities.append(entity)
		var peak := 0.0
		while not entities.is_empty():
			var e = entities[0]
			var stage = e._visual_stage
			var started := Time.get_ticks_usec()
			var done = e.build_visual_step()
			var ms := (Time.get_ticks_usec() - started) / 1000.0
			if ms > 8.0:
				print("SLOW stage=", stage, " ms=", ms)
			peak = maxf(peak, ms)
			if done:
				entities.pop_front()
				e.queue_free()
			await process_frame
		print("AOI ", "cold" if pass_index == 0 else "warm", " max construction ms=", peak)
		maximum = maxf(maximum, peak)
	# Pending despawn must free a partially constructed detached hierarchy.
	var pending = load("res://scripts/game/entity_view.gd").new()
	root.add_child(pending)
	pending.setup_logical(99000, "骷髅战士", 0, 0, 1)
	pending.build_visual_step()
	var partial = pending._model_builder.root if pending._model_builder != null else null
	pending.free()
	if is_instance_valid(partial):
		push_error("Detached model leaked after despawn")
		quit(1)
		return
	print("PASS despawn during staged construction")
	quit(0 if maximum < 16.0 else 1)
