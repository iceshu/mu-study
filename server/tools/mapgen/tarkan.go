package main

// The east road crosses two breached ramparts. Flanking paths loop around
// the central courtyard to the wolf dens at the far end of the road.
func tarkan(_ spawnSet) *grid {
	g := newGrid("tarkan", "死亡沙漠", "tarkan", 72, 64, gSand)
	g.SpawnX, g.SpawnY = 12, 32
	g.paint(6, 29, 65, 35, gFloor)
	g.paint(36, 12, 42, 52, gFloor)
	for _, r := range [][4]int{
		{0, 0, 71, 2}, {0, 61, 71, 63}, {0, 3, 2, 60}, {69, 3, 71, 60},
		{3, 3, 15, 12}, {3, 51, 15, 60}, {60, 3, 68, 9}, {60, 54, 68, 60},
		{8, 23, 19, 25}, {8, 39, 19, 41}, {17, 26, 19, 28}, {17, 36, 19, 38},
		{29, 14, 31, 27}, {29, 37, 31, 50}, {32, 14, 35, 16}, {32, 48, 35, 50},
		{47, 20, 49, 28}, {47, 36, 49, 44}, {50, 20, 56, 22}, {50, 42, 56, 44},
		{56, 27, 58, 29}, {56, 35, 58, 37},
	} {
		g.solid(r[0], r[1], r[2], r[3], gRock)
	}
	return g
}
