extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	for f in ["mu_landmark_tree", "mu_fountain", "mu_stone_a", "mu_deadtree"]:
		var path: String = "res://assets/models/env/mu_gen/%s.glb" % f
		var packed: Resource = load(path)
		if packed == null or not (packed is PackedScene):
			print("MISSING ", path)
			continue
		var n: Node = (packed as PackedScene).instantiate()
		print("=== ", f)
		_walk(n, 0)
	quit(0)

func _walk(n: Node, depth: int) -> void:
	var pad := "  ".repeat(depth)
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		print("%sMI name=%s mesh=%s surfaces=%d" % [pad, str(n.name), str(mi.mesh.resource_name) if mi.mesh else "null", mi.mesh.get_surface_count() if mi.mesh else 0])
		if mi.mesh:
			for i in range(mi.mesh.get_surface_count()):
				var mat := mi.get_active_material(i)
				var mats: Array = [mi.mesh.surface_get_material(i)]
				var mnames: Array = []
				for m in mats:
					mnames.append(str((m as Resource).resource_name) if m else "null")
				print("%s  surf[%d] active=%s(%s) all=%s" % [pad, i, str((mat as Resource).resource_name) if mat else "null", mat.get_class() if mat else "-", str(mnames)])
	for c in n.get_children():
		_walk(c, depth + 1)
