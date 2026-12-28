extends SceneTree
func _initialize() -> void:
	print("VP root.size=", root.size, " visible=", root.get_visible_rect().size, " display=", DisplayServer.window_get_size())
	quit()
