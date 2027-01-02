package main

// Two furnace lanes loop around a molten reservoir and meet at the elite gate.
func kanturuRuins(_ spawnSet) *grid {
	g := newGrid("kanturu_ruins", "坎特鲁遗迹", "kanturu_ruins", 65, 81, gFloor)
	g.SpawnX, g.SpawnY = 32, 73
	g.solid(0, 0, 64, 80, gLava)
	g.open(29, 9, 35, 25, gBridge)
	g.open(29, 56, 35, 73, gBridge)
	g.open(22, 2, 42, 16, gFloor)
	g.open(24, 67, 40, 79, gFloor)
	for _, y := range []int{25, 56} {
		g.open(7, y-6, 57, y+6, gFloor)
	}
	for _, x := range []int{14, 50} {
		g.open(x-3, 32, x+3, 49, gBridge)
		g.open(x-7, 35, x+7, 45, gFloor)
	}
	return g
}
