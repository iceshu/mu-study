package game

// Collection passives are derived, not claimed: reloads and retries cannot stack them.
type growthTrack struct {
	Gates    [3]int `json:"gates"`
	Gains    [3]int `json:"gains"`
	Complete int    `json:"complete"`
	HP       int    `json:"hp"`
}

func growth(gates [3]int, levels [4]int, owned [4]bool) growthTrack {
	t := growthTrack{Gates: gates, Gains: [3]int{5, 10, 15}, Complete: 20}
	count := 0
	for i, ok := range owned {
		if !ok {
			continue
		}
		count++
		for j, gate := range gates {
			if levels[i] >= gate {
				t.HP += t.Gains[j]
			}
		}
	}
	if count == len(owned) {
		t.HP += t.Complete
	}
	return t
}

func (e *Entity) petGrowth() growthTrack {
	levels := e.sprites.Pets.Levels
	var owned [4]bool
	for i, lv := range levels {
		owned[i] = lv > 0
	}
	return growth([3]int{4, 7, 10}, levels, owned)
}

func (e *Entity) mountGrowth() growthTrack {
	var owned [4]bool
	for i := range owned {
		owned[i] = (Mount{ID: i + 1}).owned(e)
	}
	return growth([3]int{3, 6, 10}, e.mounts.Stars, owned)
}
