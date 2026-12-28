package game

// Dark Forest (幽暗森林, PC S12) entry gates and defaults.
// 定稿 2026-11-13（锚定灰熊队长 + 卡利马公式）；keep all call sites on these constants.
// No S12 map number for Dark Forest was found in regions_research.md; the map id is a new slug.
// Boss: 丛林召唤者（首领）tpl 67 finalized; 觉醒魔龙 alternate not adopted.
const (
	DarkForestMapID    = "darkforest"
	DarkForestName     = "幽暗森林"
	DarkForestMinLevel = 110   // equals lowest monster level (丛林树精灵 Lv110)
	DarkForestFee      = 10000 // same band as Calmness/Elbeland
	DarkForestSpawnX   = 40    // Devias-style default arrival; matches darkforest_region.json spawn
	DarkForestSpawnY   = 12
	DarkForestTplFirst = 61
	DarkForestTplLast  = 67 // 61-66 normal, 67 boss
	DarkForestBossTpl  = 67
)

// DarkForestSafeZone is the default safe rectangle [x0,y0,x1,y1] (inclusive).
// Matches darkforest_region.json layout.previewStagingArea and server.yaml safe.
var DarkForestSafeZone = [4]int{34, 4, 46, 16}
