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
var gear_score := false
var gold: int = 0
var unsocket_gold := 0
var pity_rules: Dictionary = {}
var last_equip_result: Dictionary = {}

func reset() -> void:
	bag.clear()
	equip.clear()
	gear_score = false
	gold = 0
	unsocket_gold = 0
	pity_rules = {}
	capacity = 40
	maximum = 80
	expand_step = 8
	expand_cost = 50000
	last_equip_result.clear()
	changed.emit()

func apply_sync(payload: Dictionary) -> void:
	bag.clear()
	equip.clear()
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
	unsocket_gold = int(payload.get("unsocketGold", 0))
	gold = int(payload.get("gold", 0))
	changed.emit()

func apply_equip_result(payload: Dictionary) -> void:
	# 1027 contains only ok/msg/slot/equipSlot, not items or operation kind.
	# Never infer a swap/removal here: the following 1026 is authoritative.
	last_equip_result = payload.duplicate(true)
	equip_result_received.emit(last_equip_result)
