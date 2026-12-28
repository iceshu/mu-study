package game

// Elbeland (幻术园, S12 map 51) entry gates and defaults.
// 定稿 2026-11-13：HP 来自 PC 表按比例放大（elbeland-report.md）；攻防/经验/金币 = 地下城守卫公式；keep all call sites on these constants.
// No Boss; 9 normal monsters tpl 51–59.
const (
	ElbelandMapID    = "elbeland"
	ElbelandName     = "幻术园"
	ElbelandMinLevel = 110   // equals lowest monster level (蜘蛛 Lv110)
	ElbelandFee      = 10000 // same band as Calmness
	ElbelandSpawnX   = 40    // Devias-style default arrival; matches elbeland_region.json spawn
	ElbelandSpawnY   = 12
	ElbelandTplFirst = 51
	ElbelandTplLast  = 59
)

// ElbelandSafeZone is the default safe rectangle [x0,y0,x1,y1] (inclusive).
// Matches elbeland_region.json layout.previewStagingArea and server.yaml safe.
var ElbelandSafeZone = [4]int{34, 4, 46, 16}
