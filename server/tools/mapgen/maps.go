package main

import "math"

// Coordinates are server tiles: x grows east, y grows "south" (the client
// draws higher y further up the screen). Footprints use the bottom-left tile.

// lorencia is the castle town: a walled 21x21 town with corner and gate
// towers, three shops at the NPCs' doors, a fountain plaza, and the wild
// around it with a river, bridges, a pond, and woods.
func lorencia(sp spawnSet) *grid {
	g := newGrid("lorencia", "勇者大陆", "lorencia", 100, 100, gGrass)
	r := &rng{s: 0x10ce7c1a}
	g.SpawnX, g.SpawnY = 50, 55

	// ---- town (x40..60, y45..65) ----
	g.paint(41, 46, 59, 64, gFloor)
	g.paint(41, 54, 59, 56, gRoad) // west gate - plaza - east gate
	g.paint(49, 46, 51, 64, gRoad) // north street - plaza - south gate
	g.paint(46, 52, 56, 60, gRoad) // plaza
	g.paint(40, 54, 40, 56, gRoad)
	g.paint(60, 54, 60, 56, gRoad)
	g.paint(49, 65, 51, 65, gRoad)
	// corner and gate towers, then the wall runs between them
	for _, t := range [][2]int{{39, 44}, {60, 44}, {39, 65}, {60, 65}, {47, 65}, {52, 65}, {39, 52}, {39, 57}, {60, 52}, {60, 57}} {
		g.place("tower", t[0], t[1])
	}
	g.wallH(41, 59, 45)
	g.wallH(41, 46, 65)
	g.wallH(54, 59, 65)
	g.wallV(40, 46, 51)
	g.wallV(40, 59, 64)
	g.wallV(60, 46, 51)
	g.wallV(60, 59, 64)
	// shops: each NPC stands at its door (the house front faces lower y)
	g.place("house_smith", 54, 49)   // smith NPC (56,48)
	g.place("house_bar", 43, 50)     // barkeeper NPC (50,53) by the tavern
	g.place("house_storage", 42, 63) // storage NPC (44,62)
	g.place("house_small", 55, 61)
	g.place("house_small", 41, 46)
	g.place("fountain", 53, 57)
	g.place("well", 45, 58)
	g.place("barrel", 53, 49)
	g.place("barrel", 59, 52)
	g.place("crate", 47, 63)
	g.place("crate", 48, 64)
	g.place("tree_s", 58, 46)
	g.place("tree_s", 42, 60)
	sp.keepNPCs(g)

	// ---- outside ----
	g.paint(49, 66, 51, 97, gDirt) // south road
	g.paint(2, 54, 38, 56, gDirt)  // west road
	g.paint(62, 54, 97, 56, gDirt) // east road (bridge over the river)
	g.paint(29, 12, 31, 53, gDirt) // west road north branch
	g.paint(69, 12, 71, 53, gDirt) // east road north branch
	g.paint(52, 82, 97, 83, gDirt) // south-east trail (second bridge)
	for _, rc := range [][4]int{{49, 66, 51, 97}, {2, 54, 38, 56}, {62, 54, 97, 56}, {29, 12, 31, 53}, {69, 12, 71, 53}, {52, 82, 97, 83}} {
		g.keepRect(rc[0], rc[1], rc[2], rc[3])
	}
	g.keepRect(38, 43, 62, 67) // no random props hugging the walls

	// river: from the south edge down to y=32, then east off the map
	for y := 32; y < g.H; y++ {
		c := 80 + round(math.Sin(float64(y)/7))
		g.solid(c, y, c+3, y, gWater)
	}
	g.solid(80, 31, 99, 34, gWater)
	g.solid(86, 30, 99, 30, gWater)
	for _, y := range []int{54, 55, 56, 82, 83} {
		for x := 70; x < 95; x++ {
			if g.ground[g.at(x, y)] == gWater {
				g.ground[g.at(x, y)] = gBridge
				g.coll[g.at(x, y)] = false
			}
		}
	}
	// pond in the west
	ellipse(8, 40, 4, 3, func(x, y int) { g.solid(x, y, x, y, gWater) })
	ellipse(8, 40, 5, 4, func(x, y int) {
		if g.in(x, y) && !g.coll[g.at(x, y)] {
			g.ground[g.at(x, y)] = gSand
		}
	})

	sp.keepSpawns(g)
	g.edgeForest(r, 3, []string{"tree", "tree", "pine", "tree_s"}, "bush")
	// woods and rocks in the wild
	for range 40 {
		g.cluster(r, 4+r.intn(92), 4+r.intn(92), 4, 4+r.intn(7), []string{"tree", "tree", "pine", "tree_s", "bush", "rockbig"})
	}
	g.scatter(r, 3, 3, 96, 96, 45, []string{"rock", "bush", "tree_s", "pine"})
	return g
}

// noria is a forest with an elf village in the south.
func noria(sp spawnSet) *grid {
	g := newGrid("noria", "仙踪林", "noria", 80, 80, gForest)
	r := &rng{s: 0x4e0217a}
	g.SpawnX, g.SpawnY = 40, 12
	g.paint(32, 6, 48, 19, gMoss)
	g.paint(39, 19, 41, 74, gMoss)
	g.paint(8, 29, 72, 31, gMoss)
	g.paint(8, 47, 72, 49, gMoss)
	g.paint(16, 61, 66, 63, gMoss)
	for _, rc := range [][4]int{{32, 6, 48, 19}, {39, 19, 41, 74}, {8, 29, 72, 31}, {8, 47, 72, 49}, {16, 61, 66, 63}} {
		g.keepRect(rc[0], rc[1], rc[2], rc[3])
	}
	g.keep[g.at(40, 12)] = false
	for _, h := range [][2]int{{33, 15}, {44, 15}, {33, 6}} {
		g.keepClear(h[0], h[1], 4, 3)
		g.place("house_noria", h[0], h[1])
	}
	g.keepClear(46, 8, 1, 1)
	g.place("mushroom", 46, 8)
	g.keepClear(36, 9, 2, 1)
	g.place("log", 36, 9)
	// pond east of the village
	ellipse(62, 17, 5, 3, func(x, y int) { g.solid(x, y, x, y, gWater) })
	sp.keepNPCs(g)
	sp.keepSpawns(g)
	g.edgeForest(r, 3, []string{"bigtree", "tree", "tree"}, "bush")
	for range 55 {
		g.cluster(r, 4+r.intn(72), 4+r.intn(72), 4, 4+r.intn(7), []string{"bigtree", "tree", "tree", "tree_s", "bush", "mushroom", "log"})
	}
	g.scatter(r, 3, 3, 76, 76, 60, []string{"mushroom", "bush", "tree_s", "log"})
	return g
}

// devias is a snowfield with a village in the south and frozen lakes.
func devias(sp spawnSet) *grid {
	g := newGrid("devias", "冰风谷", "devias", 80, 80, gSnow)
	r := &rng{s: 0xde71a5}
	g.SpawnX, g.SpawnY = 40, 10
	g.paint(32, 4, 48, 17, gRoad)
	g.paint(39, 17, 41, 74, gRoad)
	g.paint(8, 27, 72, 28, gRoad)
	g.paint(8, 49, 72, 50, gRoad)
	for _, rc := range [][4]int{{32, 4, 48, 17}, {39, 17, 41, 74}, {8, 27, 72, 28}, {8, 49, 72, 50}} {
		g.keepRect(rc[0], rc[1], rc[2], rc[3])
	}
	for _, h := range [][2]int{{33, 13}, {43, 13}} {
		g.keepClear(h[0], h[1], 5, 3)
		g.place("snowhouse", h[0], h[1])
	}
	// frozen lakes are walkable ice
	ellipse(24, 38, 7, 4, func(x, y int) { g.paint(x, y, x, y, gIce) })
	ellipse(58, 62, 8, 5, func(x, y int) { g.paint(x, y, x, y, gIce) })
	ellipse(20, 70, 5, 3, func(x, y int) { g.paint(x, y, x, y, gIce) })
	sp.keepNPCs(g)
	sp.keepSpawns(g)
	g.edgeForest(r, 3, []string{"snowpine_big", "snowpine_big", "snowpine"}, "snowpine")
	for range 50 {
		g.cluster(r, 4+r.intn(72), 4+r.intn(72), 4, 4+r.intn(7), []string{"snowpine_big", "snowpine", "snowpine", "icerock"})
	}
	g.scatter(r, 3, 3, 76, 76, 40, []string{"snowpine", "icerock"})
	return g
}

// raklion is an open snowfield with walkable frozen lakes and an ice-forest
// border. Keep the arrival/return portal area and the queen's arena clear.
func raklion(sp spawnSet) *grid {
	g := newGrid("raklion", "冰霜之城", "raklion", 80, 80, gSnow)
	r := &rng{s: 0x2a4c110}
	g.SpawnX, g.SpawnY = 40, 12
	g.keepRect(32, 4, 48, 18)
	g.keepRect(32, 30, 62, 56)
	ellipse(20, 34, 7, 5, func(x, y int) { g.paint(x, y, x, y, gIce) })
	ellipse(62, 25, 6, 4, func(x, y int) { g.paint(x, y, x, y, gIce) })
	ellipse(36, 65, 9, 5, func(x, y int) { g.paint(x, y, x, y, gIce) })
	sp.keepNPCs(g)
	sp.keepSpawns(g)
	g.edgeForest(r, 3, []string{"snowpine_big", "snowpine", "icerock"}, "snowpine")
	// Decorations stay near the edges, leaving the interior flat and open.
	for _, rc := range [][4]int{{3, 3, 12, 76}, {67, 3, 76, 76}, {13, 67, 66, 76}} {
		g.scatter(r, rc[0], rc[1], rc[2], rc[3], 35, []string{"snowpine", "icerock"})
	}
	return g
}

// calmness is a server-only verification scaffold, not the final terrain.
// (40,12) is a technical fallback copied from Raklion, NOT an agreed arrival.
// No portals, NPCs, safe zones or return connections are authored here.
func calmness(sp spawnSet) *grid {
	g := newGrid("calmness", "安宁池", "calmness", 80, 80, gGrass)
	g.SpawnX, g.SpawnY = 40, 12
	sp.keepSpawns(g)
	return g
}

// elbeland is a forest-scaffold map (cool blue-green ground is client-side).
// Arrival (40,12) and safe rect follow the Devias template defaults (TBD).
func elbeland(sp spawnSet) *grid {
	g := newGrid("elbeland", "幻术园", "elbeland", 80, 80, gGrass)
	g.SpawnX, g.SpawnY = 40, 12
	sp.keepSpawns(g)
	return g
}

// darkforest is the Dark Forest scaffold (dark deep-green ground is client-side).
// Arrival (40,12) and safe rect follow the Devias template defaults (TBD).
func darkforest(sp spawnSet) *grid {
	g := newGrid("darkforest", "幽暗森林", "darkforest", 80, 80, gGrass)
	g.SpawnX, g.SpawnY = 40, 12
	sp.keepSpawns(g)
	return g
}

// crywolf is the Crywolf fortress scaffold (dark ruined-stone ground is client-side).
// Arrival (40,12) and safe rect follow the Devias template defaults (TBD).
func crywolf(sp spawnSet) *grid {
	g := newGrid("crywolf", "狼魂要塞", "crywolf", 80, 80, gGrass)
	g.SpawnX, g.SpawnY = 40, 12
	sp.keepSpawns(g)
	return g
}

// kanturu is the Kanturu ruins scaffold (warm desert-temple sand ground is client-side).
// Arrival (40,12) and safe rect follow the Devias template defaults (TBD).
func kanturu(sp spawnSet) *grid {
	g := newGrid("kanturu", "坎特鲁", "kanturu", 80, 80, gGrass)
	g.SpawnX, g.SpawnY = 40, 12
	sp.keepSpawns(g)
	return g
}

// dungeon is a 4x4 grid of rock-cut rooms joined by corridors.
func dungeon(sp spawnSet) *grid {
	g := newGrid("dungeon", "地下城", "dungeon", 80, 80, gRock)
	for i := range g.coll {
		g.coll[i] = true
	}
	g.SpawnX, g.SpawnY = 8, 8
	centers := []int{10, 30, 50, 70}
	for _, cy := range centers {
		for _, cx := range centers {
			g.open(cx-6, cy-5, cx+6, cy+5, gDungeon)
		}
	}
	for j, cy := range centers {
		for i, cx := range centers {
			if i+1 < len(centers) {
				g.open(cx+6, cy-1, centers[i+1]-6, cy+1, gDungeon)
			}
			if j+1 < len(centers) {
				g.open(cx-1, cy+5, cx+1, centers[j+1]-5, gDungeon)
			}
		}
	}
	sp.keepNPCs(g)
	sp.keepSpawns(g)
	for _, cy := range centers {
		for _, cx := range centers {
			// torches in the two back corners, pillars in the four inner corners
			g.try("torch", cx-6, cy+5)
			g.try("torch", cx+6, cy+5)
			for _, d := range [][2]int{{-4, -3}, {4, -3}, {-4, 3}, {4, 3}} {
				g.try("pillar", cx+d[0], cy+d[1])
			}
		}
	}
	return g
}

// bloodcastle is the event corridor: entry, lava bridge, the gate line at
// y=50 (the gate monster stands in the 5-tile opening), and the crystal room.
// Event coordinates live in server/configs/events.yaml.
func bloodcastle(sp spawnSet) *grid {
	g := newGrid("bloodcastle", "血色城堡", "bloodcastle", 30, 90, gRock)
	for i := range g.coll {
		g.coll[i] = true
	}
	g.SpawnX, g.SpawnY = 15, 4
	g.open(9, 2, 20, 68, gBCFloor)
	g.solid(9, 26, 11, 34, gLava)
	g.solid(18, 26, 20, 34, gLava)
	g.paint(12, 26, 17, 34, gBridge)
	g.solid(9, 50, 12, 50, gRock)
	g.solid(18, 50, 20, 50, gRock)
	g.open(5, 69, 24, 87, gBCFloor)
	g.keepRect(13, 48, 17, 52)
	g.keepRect(12, 78, 18, 86)
	sp.keepNPCs(g)
	for y := 12; y <= 64; y += 8 {
		if y >= 24 && y <= 36 {
			continue
		}
		g.try("torch", 9, y)
		g.try("torch", 20, y)
	}
	for _, p := range [][2]int{{7, 72}, {22, 72}, {7, 84}, {22, 84}} {
		g.place("pillar", p[0], p[1])
	}
	return g
}

// devilsquare is a square arena with an altar and lava pools in the corners.
func devilsquare(sp spawnSet) *grid {
	g := newGrid("devilsquare", "恶魔广场", "devilsquare", 40, 40, gRock)
	for i := range g.coll {
		g.coll[i] = true
	}
	g.SpawnX, g.SpawnY = 20, 6
	g.open(3, 3, 36, 36, gDSFloor)
	for _, c := range [][2]int{{4, 4}, {32, 4}, {4, 32}, {32, 32}} {
		g.solid(c[0], c[1], c[0]+3, c[1]+3, gLava)
	}
	g.keepRect(18, 4, 22, 8)
	sp.keepNPCs(g)
	g.place("altar", 19, 19)
	for _, p := range [][2]int{{10, 10}, {29, 10}, {10, 29}, {29, 29}} {
		g.place("pillar", p[0], p[1])
	}
	for _, p := range [][2]int{{3, 12}, {36, 12}, {3, 27}, {36, 27}} {
		g.place("torch", p[0], p[1])
	}
	return g
}

// keepClear removes keep marks under a hand-placed footprint (houses sit
// inside the village, whose paths are otherwise kept).
func (g *grid) keepClear(x, y, w, h int) {
	for ty := y; ty < y+h; ty++ {
		for tx := x; tx < x+w; tx++ {
			g.keep[g.at(tx, ty)] = false
		}
	}
}
