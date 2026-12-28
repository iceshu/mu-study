extends RefCounted
## Imported GLB scenes are plain native nodes. Reconstruct their SceneState a
## property at a time: PackedScene.instantiate() cannot be time-sliced, and
## Skeleton3D's bone setters are particularly expensive on cold instances.
## The hierarchy stays detached until complete (no partial animation evaluation).
var state: SceneState
var root: Node
var nodes: Dictionary = {}
var index := 0
var property := 0
var current: Node
var done := false

func _init(scene: PackedScene) -> void:
	state = scene.get_state()

func advance() -> bool:
	var started := Time.get_ticks_usec()
	while index < state.get_node_count():
		if current == null:
			# GLB import creates native nodes, not nested scene instances/scripts.
			current = ClassDB.instantiate(state.get_node_type(index)) as Node
			current.name = state.get_node_name(index)
			var path := state.get_node_path(index)
			if index == 0:
				root = current
			else:
				var parent: Node = nodes[NodePath(str(path).get_base_dir())]
				parent.add_child(current)
			nodes[path] = current
		while property < state.get_node_property_count(index):
			current.set(state.get_node_property_name(index, property), state.get_node_property_value(index, property))
			property += 1
			if Time.get_ticks_usec() - started >= 750:
				return false
		index += 1
		property = 0
		current = null
		if Time.get_ticks_usec() - started >= 750:
			return false
	done = true
	return true

func take_root() -> Node:
	var value := root
	root = null
	return value

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and is_instance_valid(root):
		root.free()
