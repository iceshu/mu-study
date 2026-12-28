package game

// Kanturu (坎特鲁, PC S12) entry gates and defaults.
// 定稿 2026-11-13（锚定灰熊队长 + 坎特鲁公式）；keep all call sites on these constants.
// No S12 map number for Kanturu was found in regions_research.md; the map id is a new slug.
const (
	KanturuMapID    = "kanturu"
	KanturuName     = "坎特鲁"
	KanturuMinLevel = 135   // equals lowest monster working level (分裂之狼 Lv135)
	KanturuFee      = 10000 // same band as Calmness/Elbeland/Dark Forest/Crywolf
	KanturuSpawnX   = 40    // Devias-style default arrival; matches kanturu_region.json spawn
	KanturuSpawnY   = 12
	KanturuTplFirst = 79
	KanturuTplLast  = 87 // 79-86 normal, 87 boss
	KanturuBossTpl  = 87
)

// KanturuSafeZone is the default safe rectangle [x0,y0,x1,y1] (inclusive).
// Matches kanturu_region.json layout.previewStagingArea and server.yaml safe.
var KanturuSafeZone = [4]int{34, 4, 46, 16}
