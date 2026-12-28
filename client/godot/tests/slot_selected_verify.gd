extends SceneTree

# X5 bag/equip slot selected-state wiring.
# xvfb-run -a ~/workspace/tools/godot/godot --path client/godot --audio-driver Dummy --rendering-method gl_compatibility --script res://tests/slot_selected_verify.gd
const OUT := "/home/hatch/workspace/verification/ux-gap/x5"
const SIZES := [Vector2i(1280, 720), Vector2i(844, 390)]

var failures := 0

func check(ok: bool, text: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", text])
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	var app := root.get_node("GameApp")
	app.offline = true
	app.inventory.apply_sync({
		"slots": [
			{"slot": 0, "tplId": 101, "count": 5},
			{"slot": 3, "tplId": 2, "count": 1, "lvl": 3, "exc": ["atk_rate"]},
		],
		"equip": [{"slot": "weapon", "tplId": 1, "lvl": 2}],
		"gold": 3622,
	})

	var sel_tex := MuTheme.chrome_tex("slot_selected.png")
	var empty_tex := MuTheme.chrome_tex("slot_empty.png")
	check(sel_tex != null, "slot_selected.png loads via chrome_tex")
	check(empty_tex != null, "slot_empty.png loads via chrome_tex")
	check(sel_tex != empty_tex, "selected chrome differs from empty chrome")

	var hud = load("res://scripts/ui/mu_hud.gd").new()
	root.add_child(hud)
	await process_frame
	hud.set_vitals(1234, 3303, 440, 500, 0.62)

	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE

	for vp in SIZES:
		await _verify_size(hud, vp)

	# Equip slot index convention: selected >= 80.
	root.size = Vector2i(1280, 720)
	hud._test_vp = Vector2.ZERO
	await process_frame
	hud.open_equip()
	await _settle()
	hud._on_item_pressed(80)
	check(hud.item_detail.selected == 80, "equip weapon slot selected index == 80")
	hud.item_detail.close()
	check(hud.item_detail.selected == -1, "equip detail close clears selected")
	hud.close_panel()

	hud.queue_free()
	await process_frame
	app.inventory.reset()
	print("slot_selected_verify: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)

func _verify_size(hud, vp: Vector2i) -> void:
	var tag := "%dx%d" % [vp.x, vp.y]
	root.size = vp
	hud._test_vp = Vector2(vp)
	await process_frame
	await process_frame
	hud._layout_touch_ui()
	hud.open_bag()
	await _settle()
	hud._refresh_inventory()

	# Baseline: no selection.
	check(hud.item_detail.selected == -1, "%s bag opens with selected == -1" % tag)
	hud._panel_layer.queue_redraw()
	hud.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	var baseline := root.get_texture().get_image()
	var panel: Rect2 = hud._panel_rect(hud._vp())
	var slot3: Rect2 = hud._bag_rect(panel, 3)
	var gold_before := _count_gold_rim(baseline, slot3)

	# Select bag slot 3.
	hud._on_item_pressed(3)
	check(hud.item_detail.selected == 3, "%s press slot 3 → selected == 3" % tag)
	check(hud.item_detail.veil.visible, "%s detail veil visible after select" % tag)
	# The detail panel is centered and wider than the bag panel, so while it
	# is open it covers the bag completely and the selected slot's gold rim
	# is not observable in the capture. Hide the detail (selection is
	# retained — only close() clears it) so the capture measures the rim
	# the X5 wiring draws on the HUD canvas. Restored right after the
	# capture; see NIGHT_QUEUE #185. Product note: in the real flow the
	# rim is invisible while the detail is open — docking the detail
	# beside the bag on wide viewports is a follow-up, not this fix.
	hud.item_detail.hide()
	hud._panel_layer.queue_redraw()
	hud.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	var selected_img := root.get_texture().get_image()
	var gold_selected := _count_gold_rim(selected_img, slot3)
	check(gold_selected > gold_before, "%s slot 3 gold rim increases when selected (%d → %d)" % [tag, gold_before, gold_selected])
	check(gold_selected >= 8, "%s slot 3 selected rim has enough gold pixels (%d)" % [tag, gold_selected])

	var path_sel := OUT.path_join("slot3_selected_%s.png" % tag)
	check(selected_img.save_png(path_sel) == OK, "%s selected screenshot: %s" % [tag, path_sel])
	var crop_sel := _crop_slots(selected_img, hud)
	check(crop_sel.save_png(OUT.path_join("slot3_selected_closeup_%s.png" % tag)) == OK, "%s selected closeup saved" % tag)

	# Close detail → selection clears and rim drops.
	# Restore the detail root hidden for the rim capture above; show_item
	# only ever shows the veil, never the root, so without this the next
	# open would stay invisible.
	hud.item_detail.show()
	hud.item_detail.close()
	check(hud.item_detail.selected == -1, "%s close clears selected" % tag)
	check(not hud.item_detail.veil.visible, "%s detail veil hidden after close" % tag)
	await process_frame
	await RenderingServer.frame_post_draw
	var cleared_img := root.get_texture().get_image()
	var gold_after := _count_gold_rim(cleared_img, slot3)
	check(gold_after < gold_selected, "%s slot 3 gold rim drops after close (%d → %d)" % [tag, gold_selected, gold_after])

	var path_clr := OUT.path_join("slot3_cleared_%s.png" % tag)
	check(cleared_img.save_png(path_clr) == OK, "%s cleared screenshot: %s" % [tag, path_clr])
	var crop_clr := _crop_slots(cleared_img, hud)
	check(crop_clr.save_png(OUT.path_join("slot3_cleared_closeup_%s.png" % tag)) == OK, "%s cleared closeup saved" % tag)

	hud.close_panel()
	await process_frame

func _settle() -> void:
	var n := 0
	while n < 24:
		await process_frame
		n += 1
	await process_frame

## Crop first-row bag slots (0..3) for visual review.
func _crop_slots(image: Image, hud) -> Image:
	var panel: Rect2 = hud._panel_rect(hud._vp())
	var slot0: Rect2 = hud._bag_rect(panel, 0)
	var slot3: Rect2 = hud._bag_rect(panel, 3)
	var pad := 12.0
	var x0 := maxi(0, int(slot0.position.x - pad))
	var y0 := maxi(0, int(slot0.position.y - pad))
	var x1 := mini(image.get_width(), int(maxf(slot0.end.x, slot3.end.x) + pad))
	var y1 := mini(image.get_height(), int(slot0.end.y + pad + slot0.size.y))
	return image.get_region(Rect2i(x0, y0, maxi(1, x1 - x0), maxi(1, y1 - y0)))

## Count gold-ish rim pixels inside a 3px border band of the slot rect.
func _count_gold_rim(image: Image, slot: Rect2) -> int:
	var count := 0
	var x0 := clampi(int(slot.position.x), 0, image.get_width() - 1)
	var y0 := clampi(int(slot.position.y), 0, image.get_height() - 1)
	var x1 := clampi(int(slot.end.x), 0, image.get_width())
	var y1 := clampi(int(slot.end.y), 0, image.get_height())
	for y in range(y0, y1):
		for x in range(x0, x1):
			var dx := mini(x - x0, x1 - 1 - x)
			var dy := mini(y - y0, y1 - 1 - y)
			if mini(dx, dy) > 3:
				continue
			var c := image.get_pixel(x, y)
			if _is_goldish(c):
				count += 1
	return count

func _is_goldish(c: Color) -> bool:
	# MuTheme.GOLD ≈ (1.0, 0.84, 0.28); selected chrome is a bright gold frame.
	return c.r > 0.55 and c.g > 0.35 and c.b < 0.55 and c.r > c.b + 0.15 and c.a > 0.4
