package game

// Kalima (卡利马, PC S12 野外分层图) entry gates and defaults.
// 定稿 2026-11-13（锚定灰熊队长 + 卡利马公式）； keep all call sites on these constants.
// No S12 map number for Kalima was found in regions_research.md; the map id is a new slug.
// Lost Map / layered 1–7 entry gameplay is out of scope for this scaffold (teleport NPC only).
const (
	KalimaMapID    = "kalima"
	KalimaName     = "卡利马"
	KalimaMinLevel = 175   // equals lowest monster working level (守护者 Lv175)
	KalimaFee      = 10000 // same band as Calmness/Elbeland/Dark Forest/Crywolf/Kanturu
	KalimaSpawnX   = 40    // Devias-style default arrival; matches kalima_region.json spawn
	KalimaSpawnY   = 12
	KalimaTplFirst = 88
	KalimaTplLast  = 95 // 88-94 normal, 95 boss
	KalimaBossTpl  = 95
)

// KalimaSafeZone is the default safe rectangle [x0,y0,x1,y1] (inclusive).
// Matches kalima_region.json layout.previewStagingArea and server.yaml safe.
var KalimaSafeZone = [4]int{34, 4, 46, 16}
