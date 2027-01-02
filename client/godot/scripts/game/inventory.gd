## Server-authoritative inventory, owned by GameApp so scene changes cannot lose syncs.
extends RefCounted

signal changed
signal equip_result_received(payload: Dictionary)

const BAG_SIZE := 80
var capacity: int = 40
var maximum: int = 80
var expand_step: int = 8
var expand_cost: int = 50000
var bag: Dictionary = {} # bag index -> item
var equip: Dictionary = {} # equipment slot -> item
var gold: int = 0
var unsocket_gold := 0
var pity_rules: Dictionary = {}
var loot: Dictionary = {}
var excellent_every := 0
var excellent_misses := 0
var last_equip_result: Dictionary = {}
var gear_score := false
var bag_token := ""
var buybacks: Dictionary = {} # receipt id -> entire sold stack
# Slots are not identities (sort, equip, and stack moves). Protect every copy
# of a favorite template on this device, scoped to the active character.
var favorites: Array = []
var _owner := ""

func load_favorites(owner: String, path: String) -> void:
	if owner == _owner:
		return
	_owner = owner
	var cfg := ConfigFile.new()
	favorites = cfg.get_value("bag_favorites", owner, []) if cfg.load(path) == OK else []

func locked(item: Dictionary) -> bool:
	return int(item.get("tplId", 0)) in favorites

func batch_slots(blue: bool, selling := false) -> Array:
	var slots := []
	for slot in bag:
		var item: Dictionary = bag[slot]
		var id := int(item.tplId)
		var level := int(item.get("lvl", 0))
		if locked(item) or int(item.count) != 1 or ServerRules.item_type(id) != "equip" or ServerRules.sell_price(id) <= 0:
			continue
		if item.get("luck", false) or item.get("reforge") != null or int(item.get("pity", 0)) != 0 or not item.get("exc", []).is_empty():
			continue
		if level >= 0 and (level == 0 if selling else (blue or level < 7)):
			slots.append(slot)
	return slots

func batch_names(slots: Array) -> String:
	var lines := PackedStringArray()
	for slot in slots:
		var item: Dictionary = bag[slot]
		lines.append("#%02d    %s +%d    ·    %d 金" % [slot + 1, ServerRules.item_name(item.tplId), item.get("lvl", 0), ServerRules.sell_price(item.tplId)])
	return "\n".join(lines)

func reset() -> void:
	bag.clear()
	equip.clear()
	gear_score = false
	bag_token = ""
	buybacks.clear()
	favorites = []
	_owner = ""
	gold = 0
	unsocket_gold = 0
	pity_rules = {}
	loot = {}
	excellent_every = 0
	excellent_misses = 0
	capacity = 40
	maximum = 80
	expand_step = 8
	expand_cost = 50000
	last_equip_result.clear()
	changed.emit()

func apply_sync(payload: Dictionary) -> void:
	bag.clear()
	equip.clear()
	bag_token = str(payload.get("bagToken", ""))
	buybacks.clear()
	for receipt in payload.get("buybacks", []):
		buybacks[int(receipt.id)] = receipt.duplicate(true)
	gear_score = bool(payload.get("gearScore", false))
	capacity = clampi(int(payload.get("capacity", 40)), 1, BAG_SIZE)
	maximum = int(payload.get("maximum", 80))
	expand_step = int(payload.get("expandStep", 8))
	expand_cost = int(payload.get("expandCost", 50000))
	for item in payload.get("slots", []):
		var index := int(item.get("slot", -1))
		if index >= 0 and index < capacity and int(item.get("tplId", 0)) > 0 and int(item.get("count", 0)) > 0:
			bag[index] = item.duplicate(true)
	for item in payload.get("equip", []):
		if int(item.get("tplId", 0)) > 0:
			equip[str(item.get("slot", ""))] = item.duplicate(true)
	pity_rules = payload.get("pityRules", {})
	loot = payload.get("loot", {})
	excellent_every = int(payload.get("excellentEvery", 0))
	excellent_misses = int(payload.get("excellentMisses", 0))
	unsocket_gold = int(payload.get("unsocketGold", 0))
	gold = int(payload.get("gold", 0))
	changed.emit()

func auto_allows(tpl: int, bonus: int) -> bool:
	if loot.is_empty() or tpl == 0 or bonus >= 2:
		return true
	var item := ServerRules.item_data(tpl)
	if item.get("type") in ["hp", "mp"]:
		return not loot.get("skipPotions", false)
	if item.get("type") != "equip":
		return true
	var target := ServerRules.item_data(int(loot.get("target", 0)))
	if int(target.get("setId", 0)) > 0 and target.get("setId") == item.get("setId"):
		return true
	return bonus >= int(loot.get("filter", 0))

func apply_equip_result(payload: Dictionary) -> void:
	# 1027 contains only ok/msg/slot/equipSlot, not items or operation kind.
	# Never infer a swap/removal here: the following 1026 is authoritative.
	last_equip_result = payload.duplicate(true)
	equip_result_received.emit(last_equip_result)
