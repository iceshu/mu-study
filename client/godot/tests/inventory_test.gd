extends SceneTree

var failures := 0

func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var app := root.get_node("GameApp")
	var inv = app.inventory
	var sync := {
		"slots": [
			{"slot": 0, "tplId": 101, "count": 5},
			{"slot": 17, "tplId": 2, "count": 1, "lvl": 3, "exc": ["atk_rate"]}
		],
		"equip": [{"slot": "weapon", "tplId": 1, "lvl": 2, "exc": ["atk_rate"]}],
		"gold": 1234
	}
	app._on_frame(1026, 0, sync)
	check(inv.bag.size() == 2, "two occupied bag cells")
	check(inv.bag[0] == sync.slots[0] and inv.bag[17] == sync.slots[1], "bag matches sync including lvl/exc and sparse slot index")
	check(inv.equip.size() == 1 and inv.equip.weapon == sync.equip[0], "worn item matches sync")
	check(inv.gold == 1234, "gold matches sync")
	print("PASS: 1026 -> two bag items, one worn item, gold=1234")

	# ACK cannot change a slot: it has no item data or equip/unequip discriminator.
	var ack := {"ok": true, "msg": "ok", "slot": 17, "equipSlot": "weapon"}
	app._on_frame(1027, 0, ack)
	check(inv.last_equip_result == ack, "1027 result stored")
	check(inv.equip.weapon.tplId == 1, "ACK must not invent a swap")
	sync.slots[1] = {"slot": 17, "tplId": 1, "count": 1, "lvl": 2, "exc": ["atk_rate"]}
	sync.equip = [{"slot": "weapon", "tplId": 2, "lvl": 3, "exc": ["atk_rate"]}]
	app._on_frame(1026, 0, sync)
	check(inv.equip.weapon.tplId == 2 and inv.bag[17].tplId == 1, "1027 + authoritative 1026 swaps equipment")
	print("PASS: 1027 ACK preserved state; following 1026 swapped weapon 1 -> 2")
	app._on_frame(1027, 0, {"ok": true, "msg": "ok", "equipSlot": "weapon", "slot": 0})
	sync.equip = []
	sync.slots.append({"slot": 1, "tplId": 2, "count": 1, "lvl": 3, "exc": ["atk_rate"]})
	app._on_frame(1026, 0, sync)
	check(inv.equip.is_empty() and inv.bag[1].tplId == 2, "unequip follow-up clears worn slot")
	app._on_frame(1027, 0, {"ok": false, "msg": "level too low", "slot": 1, "equipSlot": "weapon"})
	check(inv.equip.is_empty() and inv.bag[1].tplId == 2, "failed ACK does not mutate items")
	print("PASS: unequip sync clears slot; failed ACK leaves inventory intact")

	# Build the HUD without a world or renderer: its buttons must match the store.
	var hud = load("res://scripts/ui/mu_hud.gd").new()
	root.add_child(hud)
	hud.open_bag()
	# 965ec25 opened shield/ring (7→9); bag indices 40–46 stay stable, +2 at end.
	check(hud._item_buttons.size() == 80 + hud.EQUIP_KEYS.size(), "80 bag and %d equipment buttons" % hud.EQUIP_KEYS.size())
	var bag0: Button = hud._item_buttons[0]
	var count_badge := bag0.get_node_or_null("Count") as Label
	var count_shown: bool = bag0.text.contains("×5") or (count_badge != null and count_badge.text.contains("×5"))
	check(count_shown, "bag button shows real count")
	check(not bag0.text.contains("#101"), "bag uses localized item name, not raw tpl id")
	check(hud._item_buttons[17].tooltip_text.contains("+2"), "tooltip preserves enhancement")
	hud.open_equip()
	check(hud._item_buttons[80].text == "武器", "empty equipment row shows part name")
	check(not hud._item_buttons[80].text.contains("空"), "empty equipment row has no 空")
	check(hud._item_buttons[80].visible and not hud._item_buttons[0].visible, "panel buttons switch visibility")
	check(hud._bag_rect(hud._panel_rect(Vector2(1280, 720)), 8).position.x == hud._bag_rect(hud._panel_rect(Vector2(1280, 720)), 0).position.x, "second row aligned")
	hud.free()
	inv.reset()
	check(inv.bag.is_empty() and inv.equip.is_empty() and inv.gold == 0, "session reset clears state")
	print("PASS: headless HUD binding and session reset")
	print("inventory_test: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)
