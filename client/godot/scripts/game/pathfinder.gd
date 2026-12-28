extends RefCounted
class_name GridPathfinder

## blocked includes bounds. Synchronous API retained for click-to-move callers.
## Heap ties retain insertion order, matching the old open-array scan.
class Search:
	extends RefCounted
	var blocked: Callable
	var origin: Vector2i
	var goal: Vector2i
	var radius: int
	var limit: int
	var expanded := 0
	var done := false
	var path: Array = []
	var heap: Array = []
	var costs: Dictionary = {}
	var parents: Dictionary = {}
	var closed: Dictionary = {}
	var order: Dictionary = {}
	var serial := 0

	func _init(fn: Callable, start: Vector2i, target: Vector2i, max_steps: int, attack_radius: int = 0) -> void:
		blocked = fn
		origin = start
		goal = target
		limit = max_steps
		radius = attack_radius
		done = not fn.is_valid() or limit <= 0 or _arrived(start)
		if not done and radius == 0:
			done = blocked.call(goal.x, goal.y)
		if not done:
			costs[start] = 0.0
			_push(start, 0.0)

	func _arrived(cell: Vector2i) -> bool:
		return maxi(absi(cell.x - goal.x), absi(cell.y - goal.y)) <= radius

	func _less(a: Array, b: Array) -> bool:
		return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1])

	func _push(cell: Vector2i, cost: float) -> void:
		if not order.has(cell):
			order[cell] = serial
			serial += 1
		var delta := (cell - goal).abs()
		var dx := maxi(0, delta.x - radius)
		var dy := maxi(0, delta.y - radius)
		var h := float(maxi(dx, dy)) + (sqrt(2.0) - 1.0) * mini(dx, dy)
		heap.append([cost + h, order[cell], cell, cost])
		var i := heap.size() - 1
		while i > 0:
			var p := (i - 1) / 2
			if not _less(heap[i], heap[p]):
				break
			var tmp: Array = heap[p]
			heap[p] = heap[i]
			heap[i] = tmp
			i = p

	func _pop() -> Array:
		var top: Array = heap[0]
		var tail: Array = heap.pop_back()
		if not heap.is_empty():
			heap[0] = tail
			var i := 0
			while i * 2 + 1 < heap.size():
				var child := i * 2 + 1
				if child + 1 < heap.size() and _less(heap[child + 1], heap[child]):
					child += 1
				if not _less(heap[child], heap[i]):
					break
				var tmp: Array = heap[i]
				heap[i] = heap[child]
				heap[child] = tmp
				i = child
		return top

	## Both node and wall-clock budgets; checks between expansions (not threads).
	func advance(node_budget: int = 24, usec_budget: int = 2000) -> bool:
		var started := Time.get_ticks_usec()
		var count := 0
		while not done and not heap.is_empty() and expanded < limit:
			if count >= node_budget or Time.get_ticks_usec() - started >= usec_budget:
				return false
			var entry := _pop()
			var current: Vector2i = entry[2]
			if closed.has(current) or float(entry[3]) != float(costs[current]):
				continue
			if _arrived(current):
				while current != origin:
					path.push_front({"x": current.x, "y": current.y})
					current = parents[current]
				done = true
				return true
			closed[current] = true
			expanded += 1
			count += 1
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					if dx == 0 and dy == 0:
						continue
					var next := current + Vector2i(dx, dy)
					if closed.has(next) or blocked.call(next.x, next.y):
						continue
					if dx != 0 and dy != 0 and (blocked.call(current.x + dx, current.y) or blocked.call(current.x, current.y + dy)):
						continue
					var cost := float(costs[current]) + (sqrt(2.0) if dx != 0 and dy != 0 else 1.0)
					if cost < float(costs.get(next, INF)):
						costs[next] = cost
						parents[next] = current
						_push(next, cost)
		if heap.is_empty() or expanded >= limit:
			done = true
		return done

static func find_path(blocked: Callable, from: Vector2i, to: Vector2i, max_steps: int = 2000) -> Array:
	var search := Search.new(blocked, from, to, max_steps)
	while not search.done:
		search.advance(max_steps, 2147483647)
	return search.path

static func _heuristic(a: Vector2i, b: Vector2i) -> float:
	var d := (a - b).abs()
	return float(maxi(d.x, d.y)) + (sqrt(2.0) - 1.0) * mini(d.x, d.y)
