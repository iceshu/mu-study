extends "res://tests/slot_selected_verify.gd"

# Real rendered rim sampling with the detail OPEN (no hide workaround).
const DOCK_OUT := "/home/hatch/workspace/mu-game-work/detail-dock"

func run() -> void:
	DirAccess.make_dir_recursive_absolute(DOCK_OUT)
	var app := root.get_node("GameApp")
	app.offline = true
	app.inventory.apply_sync({"slots": [{"slot": 3, "tplId": 2, "count": 1, "lvl": 3, "exc": ["atk_rate"]}], "equip": [], "gold": 3622})
	var hud = load("res://scripts/ui/mu_hud.gd").new()
	root.add_child(hud)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
	for vp in SIZES:
		root.size = vp
		hud._test_vp = Vector2(vp)
		await _settle()
		hud.open_bag()
		await _settle()
		var tag := "%dx%d" % [vp.x, vp.y]
		var centered_bag: Rect2 = hud._panel_rect(hud._vp())
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(DOCK_OUT.path_join("before_%s.png" % tag))
		hud._on_item_pressed(3)
		await _settle()
		var detail = hud.item_detail
		var bag: Rect2 = hud._panel_rect(hud._vp())
		var popup: Rect2 = detail.panel.get_global_rect()
		var safe: Rect2 = hud._safe_rect()
		check(detail.veil.visible and detail.is_visible_in_tree(), "%s detail remains open" % tag)
		check(safe.encloses(bag) and safe.encloses(popup), "%s safe contains bag %s and detail %s" % [tag, bag, popup])
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		image.save_png(DOCK_OUT.path_join("open_%s.png" % tag))
		if vp.x >= 1100:
			check(not bag.intersects(popup), "%s bag/detail do not overlap" % tag)
			var gap := maxf(popup.position.x - bag.end.x, bag.position.x - popup.end.x)
			check(gap >= 12 and gap <= 16, "%s gap = %.1f" % [tag, gap])
			var gold := _count_gold_rim(image, hud._bag_rect(bag, 3))
			check(gold > 0, "%s selected rim visible with detail OPEN: %d pixels" % [tag, gold])
		else:
			check(bag == centered_bag and bag.intersects(popup), "%s unchanged centered bag + overlapping detail" % tag)
			check(popup.position.is_equal_approx((Vector2(vp) - popup.size) * 0.5), "%s detail centered at %s" % [tag, popup.position])
			var dual: Rect2 = detail.dual_row.get_global_rect()
			var buttons: Rect2 = detail.buttons_row.get_global_rect()
			check(detail.dual_row.visible and popup.encloses(dual), "%s dual requirements visible: %s" % [tag, dual])
			check(dual.end.y + 2 <= buttons.position.y and popup.encloses(buttons), "%s buttons clear requirements: gap %.1f" % [tag, buttons.position.y - dual.end.y])
		detail.hide()
		await _settle()
		check(detail.selected == 3 and hud._panel_rect(hud._vp()) == centered_bag, "%s hide retains selection, restores centered bag" % tag)
		detail.show_item(3)
		check(not detail.visible and detail.veil.visible, "%s show_item does not show hidden root" % tag)
		detail.show()
		await _settle()
		check(hud._panel_rect(hud._vp()) == bag, "%s explicit show restores docking" % tag)
		detail.close()
		await _settle()
		check(detail.selected == -1 and not detail.veil.visible and hud._panel_rect(hud._vp()) == centered_bag, "%s close clears selection and restores bag" % tag)
		hud._on_item_pressed(3)
		await _settle()
		check(detail.veil.visible and hud._panel_rect(hud._vp()) == bag, "%s reopen restores layout" % tag)
		detail.close()
		hud.close_panel()
	hud.queue_free()
	await process_frame
	app.inventory.reset()
	print("item_detail_dock_verify: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)
