extends SceneTree
## D2 probe: feed apply_network_tile every MOVE_INTERVAL and record per-frame speed.
## Run: xvfb-run -a godot --path client/godot --audio-driver Dummy --rendering-method gl_compatibility --script res://tests/net_move_speed_probe.gd
## Set D2_EXPECT_PASS=1 after the constant-speed fix to gate fluct < 20%.

var failures := 0

func check(ok: bool, message: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", message])
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func _stats(values: Array) -> Dictionary:
	var n := values.size()
	if n == 0:
		return {"n": 0, "mean": 0.0, "min": 0.0, "max": 0.0, "fluct": 0.0, "cv": 0.0, "std": 0.0}
	var smin := float(values[0])
	var smax := float(values[0])
	var sum := 0.0
	for v in values:
		var f := float(v)
		sum += f
		smin = minf(smin, f)
		smax = maxf(smax, f)
	var mean := sum / float(n)
	var fluct := 0.0 if mean <= 0.0001 else (smax - smin) / mean
	var var_sum := 0.0
	for v in values:
		var d := float(v) - mean
		var_sum += d * d
	var std := sqrt(var_sum / float(n))
	var cv := 0.0 if mean <= 0.0001 else std / mean
	return {"n": n, "mean": mean, "min": smin, "max": smax, "fluct": fluct, "cv": cv, "std": std}

func run() -> void:
	Engine.max_fps = 60
	var app = root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1

	for _i in range(10):
		await process_frame

	var remote = load("res://scripts/game/entity_view.gd").new()
	root.add_child(remote)
	remote.entity_id = 201
	remote.kind = 0
	remote.display_name = "probe"
	remote.set_tile_instant(0, 0)

	# Recorder runs after EntityView in tree order so it sees the post-move position.
	var recorder := Node.new()
	recorder.set_script(load("res://tests/net_move_speed_recorder.gd"))
	root.add_child(recorder)
	recorder.target = remote
	recorder.armed = true

	var tile_x := 0
	var steps := 8
	var interval := GameConfig.MOVE_INTERVAL
	var speed := GameConfig.MOVE_SPEED

	while true:
		# Issue every tile whose scheduled time has arrived (catch up if a frame ran long).
		while tile_x < steps and recorder.elapsed + 1e-9 >= float(tile_x) * interval:
			tile_x += 1
			remote.apply_network_tile(tile_x, 0, speed)
			print("TILE t=%.4f -> (%d,0) pos=%.4f" % [recorder.elapsed, tile_x, remote.position.x])

		await process_frame

		if tile_x >= steps and not remote._net_has_target:
			break
		if recorder.elapsed > interval * float(steps) + 1.5:
			break

	recorder.armed = false
	var st := _stats(recorder.speeds)
	print("PROBE_SUMMARY n=%d mean=%.4f min=%.4f max=%.4f fluct=%.4f cv=%.4f std=%.4f expect=%.4f" % [
		st.n, st.mean, st.min, st.max, st.fluct, st.cv, st.std, speed * GameConfig.TILE
	])
	var rows: Array = recorder.frame_rows
	var show_n := mini(24, rows.size())
	for i in range(show_n):
		var r: Dictionary = rows[i]
		print("FRAME i=%d t=%.4f x=%.4f v=%.4f dist=%.5f dt=%.5f" % [i, r.t, r.x, r.v, r.dist, r.dt])

	var expect_pass := OS.get_environment("D2_EXPECT_PASS") == "1"
	if expect_pass:
		check(st.fluct < 0.20, "per-frame speed fluctuation < 20%% (got %.1f%%)" % (st.fluct * 100.0))
		check(absf(st.mean - speed * GameConfig.TILE) / speed < 0.25, "mean speed near MOVE_SPEED (got %.3f)" % st.mean)
	else:
		print("PROBE_MODE=before (no pass/fail gate; fluct=%.1f%%)" % (st.fluct * 100.0))

	print("NET_MOVE_SPEED_PROBE failures=%d fluct=%.4f" % [failures, st.fluct])
	quit(1 if failures > 0 else 0)
