extends RefCounted

# Match pet_feed_gate: stop at the next passive, never beyond the configured cap.
static func quote(data: Dictionary, level: int, batch: bool) -> Dictionary:
	var rules: Dictionary = data.rules
	var track: Dictionary = data.get("growth", {})
	var gates: Array = track.get("gates", [])
	var gate := int(rules.cap)
	var hp := 0
	for i in gates.size():
		if level < int(gates[i]) and int(gates[i]) <= gate:
			gate = int(gates[i])
			hp = int(track.gains[i])
			break
	var target := gate if batch else mini(level + 1, gate)
	var fee := 0
	for lv in range(level, target): fee += lv * int(rules.feed)
	var defense := int(rules.defense) + (level-1)/int(rules.step)
	var gain := int(rules.defense) + (target-1)/int(rules.step) - defense
	return {"target":target,"fee":fee,"gate":gate,"hp":hp,"evolves":hp > 0 and gate == target,"defense":defense,"gain":gain}
