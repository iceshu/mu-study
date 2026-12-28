extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var app := root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_pos = Vector2i(50, 50)
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	for _i in range(6):
		await process_frame
	for c in world._props_root.get_children():
		var n3 := c as Node3D
		if n3 == null:
			continue
		var meshes: Array = []
		_collect_mi(n3, meshes)
		if meshes.is_empty():
			continue
		var gmin := Vector3(1e9, 1e9, 1e9)
		var gmax := Vector3(-1e9, -1e9, -1e9)
		for mi in meshes:
			var w: AABB = (mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).get_aabb()
			gmin = Vector3(minf(gmin.x, w.position.x), minf(gmin.y, w.position.y), minf(gmin.z, w.position.z))
			gmax = Vector3(maxf(gmax.x, w.position.x + w.size.x), maxf(gmax.y, w.position.y + w.size.y), maxf(gmax.z, w.position.z + w.size.z))
		print("PROP %s pos=%.2f,%.2f,%.2f yaw=%.1f scl=%.4f min=%.3f,%.3f,%.3f max=%.3f,%.3f,%.3f" % [
			str(n3.name), n3.position.x, n3.position.y, n3.position.z,
			rad_to_deg(n3.rotation.y), n3.scale.x,
			gmin.x, gmin.y, gmin.z, gmax.x, gmax.y, gmax.z])
	quit(0)

func _collect_mi(n: Node, out: Array) -> void:
	if n is MeshInstance3D:
		out.append(n)
	for c in n.get_children():
		_collect_mi(c, out)
