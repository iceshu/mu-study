extends SceneTree

# Disposable SQLite server only. Exercise actual Boot -> Map -> Boot -> Map.
func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	# Keep socket polling independent of llvmpipe's multi-second 3D draws.
	root.disable_3d = true
	root.size = Vector2i(844,390)
	var app = root.get_node("GameApp")
	app.graphics_quality = "low"
	app.tip_dialog_seen = true
	app.toast.connect(func(msg): print("toast: ", msg))
	change_scene_to_file("res://scenes/boot.tscn")
	await process_frame
	while not StaticGameData.is_ready:
		await process_frame
	app.connect_server("ws://127.0.0.1:18723/ws")
	while not app.client.is_open():
		await process_frame
	var suffix := str(Time.get_ticks_usec())
	app.register_account("test" + suffix, "localtest23")
	while not current_scene.has_node("CharacterSelect"):
		await process_frame
	var login_token: String = app.token
	for i in [1, 2]:
		var picker = current_scene.get_node("CharacterSelect")
		picker.cards[i - 1].pressed.emit()
		picker._change("create")
		picker.cards[i - 1].pressed.emit()
		picker.field.text = "R" + str(i) + suffix
		picker._submit()
		while app.roster.size() != i:
			await process_frame
		picker.cards[i - 1].pressed.emit()
		picker._enter()
		while not app.client.game_commands_enabled:
			await process_frame
		assert(app.my_class == i and app.my_name == "R" + str(i) + suffix)
		assert(app.token == login_token)
		print("PASS world ", i)
		current_scene._on_back_pressed()
		while not current_scene or not current_scene.has_node("CharacterSelect"):
			await process_frame
		assert(app.client.is_open() and app.token == login_token)
		assert(app.my_entity_id == 0 and not app.client.game_commands_enabled)
		print("PASS leave ", i)
	app.end_session()
	quit()
