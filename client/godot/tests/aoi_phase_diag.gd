extends SceneTree

func _initialize():
	call_deferred("run")

func run():
	root.get_node("GameApp").offline = true
	var part_peaks := {}
	var stage_peaks := {}
	var warmup_peaks := {}
	var steady_peaks := {}
	var slow_lines := []
	for pass_index in range(2):
		var entities := []
		for i in range(30):
			var entity = load("res://tests/entity_view_aoi_diag.gd").new()
			entity.diag_index = i
			root.add_child(entity)
			entity.setup_logical(91000 + i, "骷髅战士", i, 0, 1)
			entities.append(entity)
		var peak := 0.0
		var entity_ordinal := 0
		while not entities.is_empty():
			var e = entities[0]
			var stage = e._visual_stage
			var phase = e._attach_phase
			var started := Time.get_ticks_usec()
			var done = e.build_visual_step()
			var ms := (Time.get_ticks_usec() - started) / 1000.0
			var key := "%d/%d" % [stage, phase]
			stage_peaks[key] = maxf(float(stage_peaks.get(key, 0.0)), ms)
			var bucket = warmup_peaks if e.diag_index < 2 else steady_peaks
			bucket[key] = maxf(float(bucket.get(key, 0.0)), ms)
			for part_key in e.last_parts.keys():
				if part_key in ["idx", "stage", "phase", "warmup"]:
					continue
				var part_ms = float(e.last_parts[part_key])
				part_peaks[part_key] = maxf(float(part_peaks.get(part_key, 0.0)), part_ms)
				if part_ms > 4.0:
					var line := "DETAIL idx=%d warmup=%s stage=%d phase=%d part=%s ms=%.3f total=%.3f pass=%s" % [
						e.diag_index,
						str(e.diag_index < 2),
						stage,
						phase,
						part_key,
						part_ms,
						ms,
						("cold" if pass_index == 0 else "warm"),
					]
					print(line)
					slow_lines.append(line)
			if ms > 8.0:
				var line2 := "SLOW key=%s idx=%d warmup=%s ms=%.3f parts=%s" % [
					key, e.diag_index, str(e.diag_index < 2), ms, str(e.last_parts)
				]
				print(line2)
				slow_lines.append(line2)
			peak = maxf(peak, ms)
			if done:
				entities.pop_front()
				e.queue_free()
				entity_ordinal += 1
			await process_frame
		print("AOI ", "cold" if pass_index == 0 else "warm", " max construction ms=", peak)
	print("PHASE_PEAKS ", stage_peaks)
	print("PART_PEAKS ", part_peaks)
	print("WARMUP_PEAKS ", warmup_peaks)
	print("STEADY_PEAKS ", steady_peaks)
	print("DETAIL_SLOW_COUNT ", slow_lines.size())
	quit(0)
