package main

// The central causeway and two outer channels connect through breaks in the reefs.
func atlans(_ spawnSet) *grid {
	g := newGrid("atlans", "亚特兰蒂斯", "atlans", 64, 64, gSand)
	g.SpawnX, g.SpawnY = 32, 10
	g.paint(29, 6, 35, 57, gFloor)
	g.paint(6, 35, 57, 41, gFloor)
	for _, reef := range [][4]int{
		{0, 0, 63, 1}, {0, 62, 63, 63}, {0, 2, 1, 61}, {62, 2, 63, 61},
		{2, 2, 19, 7}, {44, 2, 61, 7}, {2, 54, 10, 61}, {53, 54, 61, 61},
		{23, 12, 25, 21}, {39, 12, 41, 21}, {15, 26, 24, 29}, {40, 26, 49, 29},
		{20, 42, 25, 44}, {39, 42, 44, 44}, {26, 49, 28, 56}, {36, 49, 38, 56},
	} {
		g.solid(reef[0], reef[1], reef[2], reef[3], gRock)
	}
	return g
}
