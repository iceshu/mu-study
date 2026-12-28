extends SceneTree
const Legacy = preload("res://tests/legacy_pathfinder.gd")
var walls := {}
func blocked(x: int, y: int) -> bool:
	return x < 0 or y < 0 or x >= 16 or y >= 16 or walls.has(Vector2i(x, y))
func _initialize() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 417
	var count := 0
	for map_index in range(20):
		walls.clear()
		for y in range(16):
			for x in range(16):
				if (map_index > 1 and rng.randf() < 0.25) or (map_index == 1 and x == 8):
					walls[Vector2i(x, y)] = true
		for pair in range(25):
			var start := Vector2i(rng.randi_range(0, 15), rng.randi_range(0, 15))
			var goal := Vector2i(rng.randi_range(0, 15), rng.randi_range(0, 15))
			for cap in [0, 1, 8, 40, 400]:
				var old := Legacy.find_path(blocked, start, goal, cap)
				var actual := GridPathfinder.find_path(blocked, start, goal, cap)
				if old != actual:
					push_error("Path mismatch map=%s from=%s to=%s cap=%s old=%s new=%s" % [map_index, start, goal, cap, old, actual])
					quit(1)
					return
				count += 1
	print("PASS exact legacy path parity: ", count, " cases (empty, partitioned, seeded blocked maps, diagonal and caps)")
	quit()
