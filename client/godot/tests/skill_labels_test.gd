extends SceneTree

# Offline only. Run with --headless --script res://tests/skill_labels_test.gd.
# For actual HUD captures: xvfb-run ... --script ... -- --capture-dir=/absolute/path
class InputProbe extends Node:
	var slots: Array[int] = []
	var map_world = null  ## HUD _process reads dash cooldown via controller.map_world
	func trigger_mu_skill(slot: int) -> void:
		slots.append(slot)

class RequestProbe extends Node:
	var slots: Array[int] = []
	func request_skill(slot: int) -> bool:
		slots.append(slot)
		return false

var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var app := root.get_node("GameApp")
	var old_class: int = app.my_class
	var hud = load("res://scripts/ui/mu_hud.gd").new()
	root.add_child(hud)
	var probe := InputProbe.new()
	root.add_child(probe)
	hud._controller = probe
	var capture_dir := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):
			capture_dir = arg.trim_prefix("--capture-dir=")
	if not capture_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(capture_dir)
	for class_id in [1, 2, 3, 0, 99]:
		app.my_class = class_id
		var names: Array[String] = []
		for index in range(4):
			var slot := index + 1
			var skill_id := ServerRules.slot_skill_id(class_id, slot)
			var icon_path: String = hud._skill_icon_path(index)
			var expected_count := (2 if class_id == 1 else 3) if class_id in [1, 2, 3] else 0
			check((skill_id != 0) == (slot <= expected_count), "one skill per slot; no wrapping")
			if slot > expected_count:
				check(icon_path.is_empty() and hud._skill_display_name(index).is_empty(), "empty slot has no artwork/name")
				continue
			check(icon_path == "res://assets/ui/skills/skill_%d.webp" % skill_id, "icon id agrees with cast mapping")
			check(FileAccess.file_exists(icon_path) and ResourceLoader.exists(icon_path), "skill icon exists and is imported")
			check(load(icon_path) is Texture2D, "skill icon loads as texture")
			if class_id in [0, 99]:
				check(skill_id == 0 and icon_path.ends_with("/skill_0.webp"), "unknown class uses basic attack artwork")
			var displayed: String = hud._skill_display_name(index)
			check(displayed == str(ServerRules.SKILLS[skill_id]["name"]), "class %d slot %d matches server table" % [class_id, slot])
			check(displayed == ServerRules.slot_skill_name(class_id, slot), "display and cast mapping agree")
			names.append(displayed)
		await process_frame
		await process_frame
		hud._layout_touch_ui()
		if hud._static_skills:
			hud._static_skills.queue_redraw()
		await process_frame
		for index in range(4):
			var tip: String = hud._skill_buttons[index].tooltip_text
			var empty: bool = ServerRules.slot_skill_id(class_id, index + 1) == 0
			check(tip == hud._skill_display_name(index), "tooltip follows live class")
			check(hud._skill_buttons[index].disabled == empty, "empty button disabled")
			check(hud._skill_buttons[index].visible == (not empty), "empty button hidden (U8)")
			check(hud._drawn_skill_slots[index] == (not empty), "empty slot undrawn (U8)")
		print("class %d: %s" % [class_id, " / ".join(names)])
		if not capture_dir.is_empty() and class_id in [1, 2, 3]:
			for flashing in [false, true]:
				hud._skill_flash = 0.65 if flashing else 0.0
				hud.queue_redraw()
				await process_frame
				await RenderingServer.frame_post_draw
				var image := root.get_texture().get_image()
				var crop := image.get_region(Rect2i(image.get_width() - 300, image.get_height() - 240, 300, 240))
				var suffix := "-flash" if flashing else ""
				check(crop.save_png(capture_dir.path_join("skills-class-%d%s.png" % [class_id, suffix])) == OK, "save HUD crop")
			hud._skill_flash = 0.0
	app.my_class = 1
	# Learning module: mark DK kit learned so cast_skill still fires.
	for sid in ServerRules.class_skill_ids(1):
		app.skill_levels[int(sid)] = 1
	app.skill_levels_version += 1
	probe.slots.clear()
	# Skill 0-3 go through skill_aim; a tap without drag ends in cast_skill(slot).
	for index in range(4):
		hud.cast_skill(index)
	check(probe.slots == [1, 2], "touch ignores empty swordsman slots")
	# Load after autoload initialization, avoiding early GameApp resolution.
	var controller = load("res://scripts/game/player_controller.gd").new()
	var world := RequestProbe.new()
	controller.player = load("res://scripts/game/entity_view.gd").new()
	controller.map_world = world
	var was_offline: bool = app.offline
	var was_cmds: bool = app.client.game_commands_enabled
	app.offline = false # request probe returns false: no effects/network follow-up.
	app.client.game_commands_enabled = true # allow trigger_mu_skill past the session gate
	for key in [KEY_1, KEY_2, KEY_3, KEY_4, KEY_SPACE]:
		var event := InputEventKey.new()
		event.keycode = key
		event.pressed = true
		controller._unhandled_input(event)
	check(world.slots == [1, 2], "keyboard ignores empty swordsman slots")
	var touch_slots: Array = probe.slots.duplicate()
	var key_slots: Array = world.slots.duplicate()
	app.offline = was_offline
	app.client.game_commands_enabled = was_cmds
	controller.player.free()
	controller.free()
	world.free()
	for index in [4, 5]:
		var potion_path: String = hud._skill_icon_path(index)
		check(potion_path == "res://assets/ui/skills/potion_%s.webp" % ("hp" if index == 4 else "mp"), "potion artwork mapping")
		check(FileAccess.file_exists(potion_path) and load(potion_path) is Texture2D, "potion icon exists and loads")
	for button in hud._fn_buttons:
		check(button.text in ["背包", "装备", "技能", "地图", "排行", "邮件", "战盟"], "no function-key hints")
	check(hud._skill_display_name(4) == "治疗药水" and hud._skill_display_name(5) == "魔力药水", "potion labels unchanged")
	app.my_class = old_class
	hud.free()
	probe.free()
	print("skill_labels_test: %s (%d failures); touch=%s keyboard=%s" % ["PASS" if failures == 0 else "FAIL", failures, str(touch_slots), str(key_slots)])
	quit(0 if failures == 0 else 1)
