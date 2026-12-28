extends SceneTree

## O14: nearest pending AOI visuals finish before far (>40 m) ones.
var failures := 0

func check(ok: bool, message: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", message])
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var out := OS.get_environment("O14_OUT")
	if out.is_empty():
		out = "/home/hatch/workspace/verification/opt/O14/after"
	DirAccess.make_dir_recursive_absolute(out)
	var app := root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_name = "O14"
	app.my_class = 1
	app.map_id = "lorencia"
	app.my_pos = Vector2i(50, 55)
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	# Drain offline placeholder visuals so they do not compete with the probe batch.
	var drain := 0
	while not world._visual_queue.is_empty() and drain < 8000:
		for _i in range(32):
			if world._visual_queue.is_empty():
				break
			world._process_visual_queue()
		drain += 1
		if drain % 64 == 0:
			await process_frame
	check(world._visual_queue.is_empty(), "offline visual queue drained (left=%d)" % world._visual_queue.size())
	var px := int(app.my_pos.x)
	var py := int(app.my_pos.y)
	var batch: Array = []
	# Spawn far entities first so FIFO would prefer them; distance order must invert that.
	for i in range(10):
		batch.append({"id": 3000 + i, "name": "远骷髅%d" % i, "x": px + 55, "y": py + (i % 5), "kind": "monster", "hp": 10, "maxHp": 10})
	for i in range(10):
		batch.append({"id": 2000 + i, "name": "近骷髅%d" % i, "x": px + 2 + (i % 3), "y": py + int(i / 3), "kind": "monster", "hp": 10, "maxHp": 10})
	world._on_aoi_spawn(batch)
	var tracked := 0
	for id in world._entities.keys():
		var eid := int(id)
		if eid >= 2000 and eid < 3010:
			tracked += 1
	check(tracked == 20, "spawned 20 probe entities (got %d)" % tracked)
	check(world._visual_queue.size() >= 20, "queued ≥20 visuals (got %d)" % world._visual_queue.size())
	var ready_at: Dictionary = {} # id -> msec since spawn
	var t0 := Time.get_ticks_msec()
	var guard := 0
	while ready_at.size() < 20 and guard < 20000:
		guard += 1
		# Pump many queue steps without waiting on llvmpipe redraw every step.
		for _j in range(24):
			if ready_at.size() >= 20:
				break
			world._process_visual_queue()
			for id in world._entities.keys():
				var eid := int(id)
				if eid < 2000 or eid >= 3010:
					continue
				if ready_at.has(eid):
					continue
				var ev = world._entities[id]
				if ev != null and is_instance_valid(ev) and bool(ev.get("visuals_ready")):
					ready_at[eid] = Time.get_ticks_msec() - t0
		if guard % 40 == 0:
			await process_frame
	check(ready_at.size() == 20, "all 20 visuals_ready (%d)" % ready_at.size())
	var near_times: Array = []
	var far_times: Array = []
	for eid in ready_at.keys():
		var ms := int(ready_at[eid])
		if int(eid) >= 3000:
			far_times.append(ms)
		else:
			near_times.append(ms)
	near_times.sort()
	far_times.sort()
	check(near_times.size() == 10 and far_times.size() == 10, "split near/far ready counts")
	if near_times.size() >= 5 and far_times.size() >= 1:
		var near5_max := int(near_times[4])
		var far_min := int(far_times[0])
		check(near5_max <= far_min, "nearest 5 ready before any far (near5_max=%d far_min=%d)" % [near5_max, far_min])
	var payload := {"ready_at_ms": ready_at, "near_sorted": near_times, "far_sorted": far_times, "pumps": guard}
	var f := FileAccess.open("%s/visual_order.json" % out, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(payload))
	print("O14_VISUAL_ORDER ", JSON.stringify(payload))
	print("O14_VISUAL_ORDER_VERIFY failures=%d" % failures)
	quit(1 if failures else 0)
