extends SceneTree

var failures := 0
var app: Node
var shop: Control

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, text: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", text])
	if not ok:
		failures += 1

func read_server(path: String) -> String:
	return FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://../../server/" + path))

func run() -> void:
	app = root.get_node("GameApp")
	app.offline = true
	app.map_id = "lorencia"
	var server := read_server("internal/proto/msg.go")
	var client := FileAccess.get_file_as_string("res://scripts/net/proto.gd")
	for pair in [["CmdC2SShopBuy", "C2S_SHOP_BUY"], ["CmdS2CShopResult", "S2C_SHOP_RESULT"], ["CmdC2SShopSell", "C2S_SHOP_SELL"]]:
		var a := RegEx.new()
		a.compile(pair[0] + "\\s+uint16\\s*=\\s*(\\d+)")
		var b := RegEx.new()
		b.compile("const " + pair[1] + "\\s*:=\\s*(\\d+)")
		var sa := a.search(server)
		var cb := b.search(client)
		check(sa != null and cb != null and sa.get_string(1) == cb.get_string(1), "protocol read both files: " + pair[0])
	shop = load("res://scripts/ui/shop_ui.gd").new()
	root.add_child(shop)
	await process_frame
	shop.open_shop(1)
	check(shop.visible and shop.rows.get_child_count() == 9, "offline weapon shop opens")
	shop.open_shop(2)
	check(shop.rows.get_child_count() == 9, "offline potion shop opens with gems, horn and charm")
	check(ServerRules.SHOPS[2].has(201) and ServerRules.SHOPS[2][201] == 50000, "shop2 sells bless gem 201")
	check(ServerRules.SHOPS[2].has(202) and ServerRules.SHOPS[2][202] == 60000, "shop2 sells soul gem 202")
	check(ServerRules.SHOPS[2].has(203) and ServerRules.SHOPS[2][203] == 80000, "shop2 sells maya gem 203")
	check(ServerRules.SHOPS[2].has(204) and ServerRules.SHOPS[2][204] == 50000, "shop2 sells life gem 204")
	check(ServerRules.SHOPS[2].has(205) and ServerRules.SHOPS[2][205] == 50000, "shop2 sells seed gem 205")
	var buy: Dictionary = app.shop_buy_payload(2, 101, 3)
	var sell: Dictionary = app.shop_sell_payload(4, 7)
	for spec in [["ShopBuyReq", buy], ["ShopSellReq", sell]]:
		var re := RegEx.new()
		re.compile("type " + spec[0] + " struct \\{([^}]+)\\}")
		var block := re.search(server)
		var tags := RegEx.new()
		tags.compile('json:"([^"]+)"')
		var keys: Array = []
		for tag in tags.search_all(block.get_string(1)):
			keys.append(tag.get_string(1))
		check(keys.size() == spec[1].size(), spec[0] + " exact field count")
		for key in keys:
			check(spec[1].has(key) and typeof(spec[1][key]) == TYPE_INT, spec[0] + " integer " + key)
	check(buy == {"npcId": 2, "tplId": 101, "count": 3}, "buy values and NPC mapping")
	app.map_id = "devias"
	app.shop_npc_id = 0
	check(app.shop_buy_payload(1, 1, 1).npcId == 9201, "Devias NPC mapping")
	app.map_id = "lorencia"
	# Independently read YAML prices, including odd price 35 (floor=17).
	var item_re := RegEx.new()
	item_re.compile("(?s)- [{]?tplId: (\\d+)(.*?)(?=\\n  - [{]?tplId:|\\z)")
	var price_re := RegEx.new()
	price_re.compile("price: (\\d+)")
	var prices: Dictionary = {}
	for item in item_re.search_all(read_server("configs/items.yaml")):
		var price := price_re.search(item.get_string(2))
		if price:
			prices[int(item.get_string(1))] = int(price.get_string(1))
	for id in ServerRules.ITEM_NAMES:
		check(ServerRules.sell_price(id) == int(floor(float(prices.get(id, 0)) / 2.0)), "YAML resale floor item %d" % id)
	var offer_re := RegEx.new()
	offer_re.compile("tplId: (\\d+), price: (\\d+)")
	for offer in offer_re.search_all(read_server("configs/shops.yaml")):
		var id := int(offer.get_string(1))
		var sid := 2 if id >= 101 else 1
		check(ServerRules.SHOPS[sid][id] == int(offer.get_string(2)), "YAML offer %d" % id)
	app.inventory.apply_sync({"gold": 0, "slots": [{"slot": 4, "tplId": 101, "count": 7}], "equip": []})
	shop.open_shop(2)
	shop.select_item(101)
	check(shop.action.disabled and shop.gold_label.text.contains("还差 10 金"), "shortfall shown before confirmation")
	shop.show_confirmation()
	var sent: int = app.shop_send_count
	shop.confirm_trade()
	check(app.shop_send_count == sent and shop.last_message == "金币不足", "insufficient gold visible without sending")
	check(not app.send_shop_sell(4, 1), "reject partial stack sale")
	app._on_frame(Proto.S2C_SHOP_RESULT, 0, {"ok": true, "msg": "ok", "gold": 999})
	check(app.inventory.gold == 0 and app.inventory.bag.has(4), "result cannot mutate authoritative inventory")
	app._on_frame(Proto.S2C_INVENTORY_SYNC, 0, {"gold": 35, "slots": [], "equip": []})
	check(app.inventory.gold == 35 and app.inventory.bag.is_empty(), "1026 refreshes inventory")
	app.inventory.apply_sync({"gold": 250, "slots": [{"slot": 0, "tplId": 101, "count": 30}, {"slot": 1, "tplId": 102, "count": 7}], "buybacks": [{"id": 4, "tplId": 1, "lvl": 6, "count": 1, "price": 40}]})
	shop.open_shop(2)
	check(shop.selected == 102 and shop._refill_count() == 25, "recommend lowest potion stock within budget")
	shop.refill.pressed.emit()
	check(shop.quantity.value == 25 and shop.action.text.contains("250 金"), "bulk total")
	check(shop.gold_label.text.contains("250 → 0") and shop.message.text.contains("7 → 32") and shop.message.text.contains("最多可买 25"), "live balance and stock at budget limit")
	shop.show_confirmation()
	shop.presets.get_child(0).pressed.emit()
	check(not shop.confirm_button.visible and shop.quantity.value == 10, "preset invalidates old confirmation")
	check(shop.compare.text.contains("10") and shop.compare.text.contains("5 金"), "unit price comparison")
	shop.presets.get_child(1).pressed.emit()
	check(shop.action.disabled and shop.gold_label.text.contains("还差 250 金"), "over-budget preset explains shortfall")
	shop.set_tab(true)
	shop.select_item(1)
	check(shop.action.text.contains("35 金") and shop.gold_label.text.contains("250 → 285") and shop.message.text.contains("整组回购 35 金"), "sale previews credit and buyback cost")
	shop.set_tab(false, true)
	check(shop.selected == 4 and shop._selected_tpl() == 1 and shop.action.text.contains("40 金") and not shop.counts.visible, "receipt uses sale price, not catalog price")
	check(app.shop_buy_payload(2, -4, 1) == {"npcId": 2, "tplId": -4, "count": 1}, "redeem only by receipt")
	shop.show_confirmation()
	app.inventory.apply_sync({"gold": 210, "slots": []})
	check(shop.rows.get_child_count() == 1 and shop.action.disabled and not shop.confirm_button.visible and app.inventory.buybacks.is_empty(), "sync consumes receipt and cancels stale confirmation")
	app.inventory.apply_sync({"gold": 500, "capacity": 1, "slots": [{"slot": 0, "tplId": 101, "count": 90}], "buybacks": [{"id": 5, "tplId": 101, "count": 12, "price": 60}]})
	shop.open_shop(2)
	shop.select_item(101)
	shop.quantity.value = 10
	check(shop.action.disabled and shop.message.text.contains("最多可买 9") and shop.gold_label.text.contains("背包空间不足"), "partial stack room limits bulk purchases")
	shop.set_tab(false, true)
	check(shop.action.disabled and shop.action.text.contains("60 金"), "receipt requires space for the entire group")
	app.inventory.apply_sync({"gold": 500, "slots": [], "buybacks": [{"id": 5, "tplId": 101, "count": 12, "price": 60}]})
	check(not shop.action.disabled and shop.compare.text.contains("5 金 × 12") and shop.gold_label.text.contains("500 → 440"), "receipt previews full group and post-buyback balance")
	var captures := OS.get_cmdline_user_args().has("--screenshots")
	if captures:
		await screenshots()
	shop.queue_free()
	print("SHOP_VERIFY %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)

func capture(name: String) -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var frame: Rect2 = shop.detail_host.get_global_rect().grow(1)
	for widget in [shop.compare, shop.action, shop.gold_row]:
		if widget.visible:
			check(frame.encloses(widget.get_global_rect()), name + " in frame: " + str(widget.name))
	var hint: Label = shop.message
	var width := hint.get_theme_font("font").get_string_size(hint.text, HORIZONTAL_ALIGNMENT_LEFT, -1, hint.get_theme_font_size("font_size")).x
	check(width <= hint.size.x, name + " hint fits")
	var out := OS.get_environment("SHOP_SCREEN_DIR")
	if out.is_empty():
		out = "/home/hatch/workspace/verification/shop"
	DirAccess.make_dir_recursive_absolute(out)
	check(root.get_texture().get_image().save_png(out.path_join(name + ".png")) == OK, name)

func screenshots() -> void:
	app.inventory.apply_sync({"gold": 12500, "slots": [{"slot": 0, "tplId": 1, "count": 1}, {"slot": 1, "tplId": 101, "count": 12}, {"slot": 2, "tplId": 102, "count": 8}], "equip": [], "buybacks": [{"id": 6, "tplId": 1, "lvl": 6, "count": 1, "price": ServerRules.sell_price(1)}, {"id": 5, "tplId": 101, "count": 12, "price": 60}, {"id": 4, "tplId": 2, "count": 1, "price": ServerRules.sell_price(2)}]})
	for resolution in [Vector2i(1280, 720), Vector2i(844, 390)]:
		root.content_scale_size = resolution
		root.size = resolution
		await process_frame
		var suffix := "%dx%d" % [resolution.x, resolution.y]
		shop.open_shop(1)
		shop.select_item(2)
		await capture("buy_" + suffix)
		shop.set_tab(true)
		shop.select_item(1)
		await capture("sell_" + suffix)
		shop.set_tab(false, true)
		await capture("receipt_" + suffix)
		shop.select_item(5)
		await capture("stack_" + suffix)
		shop.open_shop(2)
		shop.select_item(201)
		await capture("shortfall_" + suffix)
		shop.select_item(102)
		shop.refill.pressed.emit()
		await capture("supply_" + suffix)
		shop.show_confirmation()
		await capture("confirm_" + suffix)
		var bounds: Rect2 = shop.detail_host.get_global_rect().grow(1)
		for widget in [shop.compare, shop.presets, shop.quantity, shop.confirmation, shop.confirm_button, shop.gold_row]:
			check(bounds.encloses(widget.get_global_rect()), suffix + " unclipped " + str(widget.name))
		check(Rect2(Vector2.ZERO, Vector2(resolution)).grow(1).encloses(shop.panel.get_global_rect()), suffix + " panel inside screen")
