extends SceneTree

var failures := 0
var hud
var world
var app
var output := ""

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + message)
	if not ok: failures += 1

func settle() -> void:
	await process_frame
	await process_frame
	hud._layout_touch_ui()
	hud.set_minimap_entities(hud._markers, hud._map_size)
	await process_frame
	await RenderingServer.frame_post_draw

func shots(tag: String) -> void:
	for dims in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = dims
		await settle()
		var card: Rect2 = hud.quest_tracker.get_global_rect()
		var extra: Rect2 = (hud.onboarding if tag == "guide" else hud.errands).get_global_rect()
		check(Rect2(Vector2.ZERO, dims).encloses(extra) and not extra.intersects(card), "%s %s in bounds, clear of tracker" % [tag,dims])
		var chat = hud.get_node("ChatBox")
		check(not extra.intersects(chat.get_global_rect()) and not extra.intersects(chat.emote_button.get_global_rect()), "clear of chat and emotes")
		check(not extra.intersects(hud._skill_cluster_rect(Vector2(dims))) and not extra.intersects(hud._sprite_button.get_global_rect()), "clear of skills and sprite")
		if output != "":
			var image := root.get_texture().get_image()
			check(image.get_size() == dims and image.save_png(output + "/%s_%dx%d.png" % [tag,dims.x,dims.y]) == OK, "saved " + tag)

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	if "--screenshots" in OS.get_cmdline_user_args():
		output = OS.get_environment("HOME") + "/workspace/mu-game-work/onboard-g166/after"
		DirAccess.make_dir_recursive_absolute(output)
	app = root.get_node("GameApp")
	app.offline = true
	app.ws_url = "ws://onboarding.invalid/" + str(Time.get_ticks_usec())
	app.character_id = 166
	app.my_entity_id = 1
	app.my_name = "初心勇士"
	app.level = 1
	app.map_id = "lorencia"
	app.my_pos = Vector2i(50,55)
	var state = app.quest_state
	state.apply_sync({"quests":[{"id":100}]})
	world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	hud = world._hud
	hud._ensure_hud_phase2()
	var guide = hud.onboarding
	var path: String = guide._save_path
	await settle()
	check(guide.visible and guide.step == 1 and guide.mouse_filter == Control.MOUSE_FILTER_IGNORE, "first-login non-modal hint")
	check(state.tracked_id() == 1 and world._adventure.quest_destination().get("npc") == 3, "offer overrides auto-start chain")
	check(hud._top_bar.guide.quest == Vector2i(50,53), "giver pin")
	app.inventory.apply_sync({"equip":[{"slot":"weapon","tplId":1}]})
	await shots("guide")
	hud.quest_tracker.pressed.emit()
	check(hud._panel == "npc" and hud._dialog_npc_id == 3, "tracker arrival opens dialog in range")
	hud._npc_pending_id = 3
	hud._npc_pending_seq = 77
	hud._on_npc_frame(1033,77,{"ok":true,"npcId":3,"questIds":[1,2],"kind":"quest"})
	check(guide.step == 2 and not guide.visible, "real NPC response, no guide above panel")
	hud.close_panel()
	await create_timer(0.2).timeout
	var quest := {"id":1,"kills":[{"tplId":1,"count":4}]}
	state.apply_sync({"quests":[{"id":100},quest]})
	await settle()
	check(guide.step == 3 and hud._top_bar.guide.route_text.contains("格"), "kill hint with live direction and distance")
	hud.quest_tracker.pressed.emit()
	check(world._adventure.navigation_id == 1 and not world._adventure.navigation_goal.is_empty(), "tracker starts spider path")
	world._adventure.set_enabled(false)
	quest.kills[0].count = 10
	state.apply_sync({"quests":[quest]})
	check(guide.step == 4 and world._adventure.quest_destination().is_empty() and guide.action.text.contains("原地"), "turn in without returning")
	quest.done = true
	state.apply_sync({"quests":[quest]})
	check(guide.step == 5, "turn-in waits for equip")
	app.inventory.apply_sync({"equip":[{"slot":"weapon","tplId":2}]})
	check(guide.step == 6 and not world._adventure.enabled, "equip sync offers auto without enabling")
	guide.action.pressed.emit()
	check(not guide.visible and world._adventure.enabled and FileAccess.get_file_as_string(path) == "done", "explicit auto opt-in completes")
	world._adventure.set_enabled(false)
	state.apply_sync({"quests":[{"id":2,"kills":[{"tplId":3,"count":2}]}]})
	app.daily_state = {"date":"test","tasks":[{"count":1,"target":1},{"count":2,"target":5}]}
	app.daily_changed.emit()
	app.chain_changed.emit({"done":3,"rings":range(10)})
	check(hud.errands.daily.text.contains("1/2") and hud.errands.chain.text.contains("3/10"), "daily and chain snapshots")
	await shots("tracker")
	hud.show_death_overlay("蜘蛛")
	check(hud.death_overlay().hint.text.contains("寻路"), "respawn route hint")
	hud.hide_death_overlay()
	app.inventory.apply_sync({"capacity":1,"slots":[{"slot":0,"tplId":101,"count":1}]})
	await process_frame
	check(hud.has_node("MuTopToast") and hud.get_node("MuTopToast")._label.text.contains("背包已满"), "bag full hint")
	hud.show_level_up_banner(2)
	check(hud.get_node("MuTopToast")._label.text.contains("牛怪之患"), "next goal toast")
	await create_timer(4.0, true, false, true).timeout
	world.queue_free()
	await process_frame
	var second = load("res://scripts/ui/mu_hud.gd").new()
	root.add_child(second)
	second._ensure_hud_phase2()
	check(second.onboarding.step == 0, "completed guide stays dismissed")
	second.queue_free()
	await process_frame
	DirAccess.remove_absolute(path)
	var third = load("res://scripts/ui/mu_hud.gd").new()
	root.add_child(third)
	third._ensure_hud_phase2()
	third.onboarding.skip.pressed.emit()
	check(not third.onboarding.visible and state.tracked_id() == 2 and FileAccess.get_file_as_string(path) == "done", "skip persists and releases focus")
	DirAccess.remove_absolute(path)
	third.queue_free()
	await process_frame
	print("onboarding_verify failures=", failures)
	quit(1 if failures else 0)
