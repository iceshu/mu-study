extends SceneTree

## Layout/render verify for the MU shop reskin.
## Opens weapon shop with gold + selection, captures a review screenshot.
const OUT := "/home/hatch/workspace/mu-game-work/shop-reskin-sample.png"

var failures := 0
var app: Node

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, text: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", text])
	if not ok:
		failures += 1

func _fully_inside(outer: Control, inner: Control) -> bool:
	if outer == null or inner == null or not inner.visible:
		return false
	var orr := outer.get_global_rect()
	var irr := inner.get_global_rect()
	# Allow 1px float slack for layout rounding.
	return orr.position.x <= irr.position.x + 1.0 \
		and orr.position.y <= irr.position.y + 1.0 \
		and orr.end.x + 1.0 >= irr.end.x \
		and orr.end.y + 1.0 >= irr.end.y

func _gold_inside_detail_content(detail_panel: PanelContainer, gold_row: Control) -> bool:
	if detail_panel == null or gold_row == null or not gold_row.visible:
		return false
	var sb := detail_panel.get_theme_stylebox("panel")
	if sb == null:
		return false
	var pr := detail_panel.get_global_rect()
	var content := Rect2(
		pr.position.x + sb.content_margin_left,
		pr.position.y + sb.content_margin_top,
		pr.size.x - sb.content_margin_left - sb.content_margin_right,
		pr.size.y - sb.content_margin_top - sb.content_margin_bottom,
	)
	var gr := gold_row.get_global_rect()
	# Gold row must sit fully above the ornate bottom rim (content pad).
	return content.position.x <= gr.position.x + 1.0 \
		and content.position.y <= gr.position.y + 1.0 \
		and content.end.x + 1.0 >= gr.end.x \
		and content.end.y + 1.0 >= gr.end.y

func _check_shop_frame_corners_clean() -> void:
	var img := Image.new()
	var path := ProjectSettings.globalize_path("res://assets/ui/chrome/detail_frame_shop.png")
	var err := img.load(path)
	check(err == OK, "detail_frame_shop.png loads")
	if err != OK:
		return
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	var w := img.get_width()
	var h := img.get_height()
	var pads: Array = [
		Rect2i(8, 8, 56, 56),
		Rect2i(w - 64, 8, 56, 56),
		Rect2i(w - 64, h - 64, 56, 56),
	]
	var gem_hits := 0
	var grey_hits := 0
	for pad in pads:
		var r: Rect2i = pad
		for y in range(r.position.y, r.position.y + r.size.y):
			for x in range(r.position.x, r.position.x + r.size.x):
				var c := img.get_pixel(x, y)
				if c.a < 0.15:
					continue
				var is_gem := (c.b > c.r + 0.12 and c.b > c.g + 0.05) \
					or (c.g > c.r + 0.12 and c.g > c.b + 0.05)
				if is_gem:
					gem_hits += 1
				var mx := maxf(c.r, maxf(c.g, c.b))
				var mn := minf(c.r, minf(c.g, c.b))
				# Dull mid grey patch left by bad runtime samples.
				if mx - mn < 0.10 and mx >= 0.24 and mx <= 0.70 and c.a > 0.35:
					grey_hits += 1
	check(gem_hits == 0, "shop frame corners have no saturated gem pixels")
	check(grey_hits == 0, "shop frame corners have no grey patch dots")

func run() -> void:
	app = root.get_node("GameApp")
	app.offline = true
	app.map_id = "lorencia"
	app.inventory.apply_sync({
		"gold": 12500,
		"slots": [
			{"slot": 0, "tplId": 1, "count": 1},
			{"slot": 1, "tplId": 101, "count": 12},
		],
		"equip": [],
	})
	var shop = load("res://scripts/ui/shop_ui.gd").new()
	root.add_child(shop)
	await process_frame
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
	root.content_scale_size = Vector2i(1280, 720)
	root.size = Vector2i(1280, 720)
	await process_frame
	shop.open_shop(1)
	await process_frame
	check(shop.visible, "shop visible")
	check(shop.rows is GridContainer and shop.rows.columns == 3, "left grid is 3 columns")
	check(shop.rows.get_child_count() == 9, "weapon shop has 9 slot cells")
	shop.select_item(2)
	await process_frame
	check(shop.selected == 2, "selected tpl 2")
	check(shop.detail_icon.texture != null, "detail large icon set")
	check(shop.detail_attrs.get_child_count() >= 1, "attr two-col grid populated")
	check(shop.detail_reqs.get_child_count() >= 1, "requirements rows present")
	check(shop.action.text.contains("购买"), "buy CTA labelled 购买")
	check(shop.action.text.contains("金"), "buy CTA shows price")
	check(shop.gold_label.text.contains("12500"), "gold balance row")
	check(shop.action.custom_minimum_size.y >= 44, "buy button ≥44px tall")
	var first: Control = shop.rows.get_child(0)
	check(first.custom_minimum_size.x >= 44 and first.custom_minimum_size.y >= 44, "slot tap target ≥44")
	# Buy + gold must live outside the detail scroll (fixed footer).
	check(shop.detail_footer != null and shop.action.get_parent() == shop.detail_footer, "buy button in fixed footer")
	check(shop.gold_row.get_parent() == shop.detail_footer, "gold row in fixed footer")
	check(not shop.detail_scroll.is_ancestor_of(shop.action), "buy not inside detail scroll")
	check(not shop.detail_scroll.is_ancestor_of(shop.gold_row), "gold not inside detail scroll")
	check(shop.detail_host != null and shop.detail_host.clip_contents, "detail host clips overflow")
	var detail_panel := shop.detail_host.get_node_or_null("DetailPanel") as PanelContainer
	check(detail_panel != null, "DetailPanel present")
	var frame_sb := detail_panel.get_theme_stylebox("panel") as StyleBoxTexture
	check(frame_sb != null and frame_sb.texture != null, "detail uses StyleBoxTexture")
	var frame_path := str(frame_sb.texture.resource_path) if frame_sb.texture != null else ""
	check(frame_path.ends_with("detail_frame_shop.png"), "shop uses baked gem-free frame asset")
	check(frame_sb.content_margin_bottom >= 24.0, "detail bottom content margin clears ornate rim")
	check(not shop.has_method("_detail_frame_without_gems"), "runtime gem paint removed")
	_check_shop_frame_corners_clean()
	# Narrow phone landscape: left/right must both fit; buy+gold visible without scroll.
	root.size = Vector2i(844, 390)
	root.content_scale_size = Vector2i(844, 390)
	await process_frame
	shop._fit()
	await process_frame
	await process_frame
	check(shop.panel.size.x <= 844 and shop.panel.size.y <= 390, "panel fits 844×390")
	check(shop.detail_host.size.x > 0 and shop.rows.get_parent().size.x > 0, "left/right not collapsed")
	check(_fully_inside(shop.panel, shop.action), "buy button inside panel rect (no scroll needed)")
	check(_fully_inside(shop.panel, shop.gold_row), "gold row inside panel rect (no scroll needed)")
	check(shop.action.visible and shop.gold_row.visible, "buy + gold visible")
	check(_gold_inside_detail_content(detail_panel, shop.gold_row), "gold row inside detail content margins (not on rim)")
	# Detail content must not spill past the host (horizontal clip).
	var host_r: Rect2 = shop.detail_host.get_global_rect()
	var desc_r: Rect2 = shop.detail_desc.get_global_rect()
	check(desc_r.end.x <= host_r.end.x + 2.0, "desc does not overflow detail host")
	var qty_r: Rect2 = shop.quantity.get_global_rect()
	check(qty_r.position.x >= host_r.position.x - 2.0 and qty_r.end.x <= host_r.end.x + 2.0, "quantity fits in detail host")
	# Slots should grow to fill left column (not tiny 48px islands).
	shop._resize_slots()
	await process_frame
	var slot0: Control = shop.rows.get_child(0)
	check(slot0.custom_minimum_size.x >= 56.0, "left slots enlarged toward column fill")
	# Capture review shot at desktop size with selection visible.
	root.size = Vector2i(1280, 720)
	root.content_scale_size = Vector2i(1280, 720)
	await process_frame
	shop.open_shop(1)
	shop.select_item(2)
	await process_frame
	shop._fit()
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var err := root.get_texture().get_image().save_png(OUT)
	check(err == OK, "screenshot saved: " + OUT)
	# Desktop capture must also show buy + gold in-panel.
	check(_fully_inside(shop.panel, shop.action), "desktop: buy inside panel")
	check(_fully_inside(shop.panel, shop.gold_row), "desktop: gold inside panel")
	var desk_panel := shop.detail_host.get_node_or_null("DetailPanel") as PanelContainer
	check(_gold_inside_detail_content(desk_panel, shop.gold_row), "desktop: gold inside detail content margins")
	shop.queue_free()
	print("SHOP_LAYOUT_VERIFY %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)
