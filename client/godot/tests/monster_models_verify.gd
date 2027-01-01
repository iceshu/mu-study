extends SceneTree
## Run after --import. Check real EntityView playback, not just imported clip names.
const Models := preload("res://scripts/game/monster_models.gd")
var failed := false
var seen := {}

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		push_error(message)

func verify(label: String, expected: String) -> void:
	var ev = load("res://scripts/game/entity_view.gd").new()
	root.add_child(ev)
	ev.setup_logical(501, label, 0, 0, 1, 1)
	var path: String = ev._glb_path(1)
	check(path == expected and path.begins_with(Models.DIR), label + " resolved " + path)
	if seen.has(path):
		ev.free()
		return
	seen[path] = true
	for step in 600:
		if ev.build_visual_step():
			break
		await process_frame
	if not ev.visuals_ready or not ev._anim:
		check(false, path + " missing rig")
		ev.free()
		return
	var rigs: Array = ev._model.find_children("*", "Skeleton3D", true, false)
	for clip in ["Idle", "Walk", "Attack", "Defeat"]:
		match clip:
			"Idle": ev._play_idle()
			"Walk": ev._play_walk()
			"Attack": ev.play_attack_towards(Vector3.BACK)
			"Defeat": ev._play_death()
		var player: AnimationPlayer = ev._anim
		check(player.current_animation == clip, path + " missing " + clip)
		player.advance(0.2) # finish crossfade before measuring pose deltas
		var first := []
		var moved := false
		for phase in [0.05, 0.32, 0.68, 0.92]:
			player.seek(player.current_animation_length * phase, true)
			var idx := 0
			for rig in rigs:
				for j in rig.get_bone_count():
					var pose: Transform3D = rig.get_bone_pose(j)
					if idx >= first.size():
						first.append(pose)
					elif not pose.is_equal_approx(first[idx]):
						moved = true
					idx += 1
		check(moved, path + " static " + clip)
	ev.free()

func run() -> void:
	var app = root.get_node("GameApp")
	app.offline = true
	var count := 0
	for region in ["icewind", "raklion", "calmness", "elbeland", "darkforest", "crywolf", "kanturu", "kalima", "karutan", "loren"]:
		app.map_id = "devias" if region == "icewind" else region
		var data = JSON.parse_string(FileAccess.get_file_as_string("res://assets/%s_region.json" % region))
		for row in data.monsters:
			await verify(row.name, row.model)
			count += 1
	print("Regional rows: ", count, ", distinct: ", seen.size())
	check(count == 81 and seen.size() >= 61, "regional coverage")
	for mid in Models.LOCAL:
		app.map_id = mid
		for region in ["calmness", "elbeland", "darkforest"]:
			var data = JSON.parse_string(FileAccess.get_file_as_string("res://assets/%s_region.json" % region))
			for row in data.monsters:
				if Models.LOCAL[mid].has(int(row.tplId)):
					await verify(row.name, Models.DIR + Models.LOCAL[mid][int(row.tplId)] + ".glb")
					count += 1
	check(count == 88, "Atlans and Tarkan coverage")
	app.map_id = "lorencia"
	for label in Models.FIELD:
		await verify(label, Models.DIR + Models.FIELD[label] + ".glb")
	print("Monster models: ", seen.size(), " x 4 clips ", "FAIL" if failed else "PASS")
	quit(1 if failed else 0)
