package game

// Karutan (卡伦特, PC S12) entry gates and defaults.
// 定稿 2026-11-13（锚定灰熊队长 + 卡利马公式）；keep all call sites on these constants.
// No S12 map number for Karutan was found in regions_research.md; the map id is a new slug.
// PC entry is from Dark Forest into Karutan A; scaffold uses teleport NPC only (Lost Map / layered play out of scope).
// Boss: none found on official pages or Fandom — all 8 templates are normal (do not promote Nacondra).
const (
	KarutanMapID    = "karutan"
	KarutanName     = "卡伦特"
	KarutanMinLevel = 170   // equals lowest monster working level (剧毒勾尾蝎 Lv170)
	KarutanFee      = 10000 // same band as Calmness/Elbeland/Dark Forest/Crywolf/Kanturu/Kalima
	KarutanSpawnX   = 40    // Devias-style default arrival; matches karutan_region.json spawn
	KarutanSpawnY   = 12
	KarutanTplFirst = 96
	KarutanTplLast  = 103 // 96-103 all normal; no boss
)

// KarutanSafeZone is the default safe rectangle [x0,y0,x1,y1] (inclusive).
// Matches karutan_region.json layout.previewStagingArea and server.yaml safe.
var KarutanSafeZone = [4]int{34, 4, 46, 16}
