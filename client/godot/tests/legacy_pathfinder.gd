extends RefCounted
# Frozen verbatim from 57aa73e (only class_name removed).

## blocked(x, y) must include map bounds. Empty means already there or unreachable.
## max_steps bounds expanded nodes; diagonals never cut blocked corners.
static func find_path(blocked: Callable, from: Vector2i, to: Vector2i, max_steps: int = 400) -> Array:
	if not blocked.is_valid() or max_steps <= 0 or from == to or blocked.call(to.x, to.y):
		return []
	var open: Array[Vector2i] = [from]
	var parents: Dictionary = {}
	var costs: Dictionary = {from: 0.0}
	var closed: Dictionary = {}
	var expanded := 0
	while not open.is_empty() and expanded < max_steps:
		var best := 0
		var best_score := INF
		for i in range(open.size()):
			var score: float = float(costs[open[i]]) + _heuristic(open[i], to)
			if score < best_score:
				best = i
				best_score = score
		var current: Vector2i = open[best]
		open.remove_at(best)
		if current == to:
			var result: Array = []
			while current != from:
				result.push_front({"x": current.x, "y": current.y})
				current = parents[current]
			return result
		closed[current] = true
		expanded += 1
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				if dx == 0 and dy == 0:
					continue
				var next := current + Vector2i(dx, dy)
				if closed.has(next) or blocked.call(next.x, next.y):
					continue
				if dx != 0 and dy != 0 and (blocked.call(current.x + dx, current.y) or blocked.call(current.x, current.y + dy)):
					continue
				var cost: float = float(costs[current]) + (sqrt(2.0) if dx != 0 and dy != 0 else 1.0)
				if cost < float(costs.get(next, INF)):
					costs[next] = cost
					parents[next] = current
					if not open.has(next):
						open.append(next)
	return []

static func _heuristic(a: Vector2i, b: Vector2i) -> float:
	var d := (a - b).abs()
	return float(maxi(d.x, d.y)) + (sqrt(2.0) - 1.0) * mini(d.x, d.y)
