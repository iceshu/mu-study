package main

// Nine sky courts joined by narrow causeways above the cloud sea.
func icarus(_ spawnSet) *grid {
	g := newGrid("icarus", "天空之城", "icarus", 73, 89, gFloor)
	g.SpawnX, g.SpawnY = 36, 80
	g.solid(0, 0, 72, 88, gRock)
	for _, c := range []int{12, 36, 60} {
		g.open(12, c-2, 60, c+2, gBridge)
		g.open(c-2, 12, c+2, 60, gBridge)
		for _, x := range []int{12, 36, 60} {
			g.open(x-8, c-6, x+8, c+6, gFloor)
			g.open(x-6, c-8, x+6, c+8, gFloor)
		}
	}
	g.open(34, 69, 38, 73, gBridge)
	g.open(29, 74, 43, 86, gFloor)
	return g
}
