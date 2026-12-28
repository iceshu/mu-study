package game

// Crywolf (狼魂要塞, S12 map 34 per juejin S12 table) entry gates and defaults.
// Entry: minLevel 97 (equals lowest monster level 刺錘/長矛/魔弓偵察兵 Lv97), fee 10000.
// Official entry level is 10 (report only, crywolf_report.md); not used as the gate.
// HP: 台湾官方表 (regions_research.md)。攻防/经验/金币：地下城守卫 Lv45 × (Lv/45)，四舍五入，atk = damageMax。
// Boss 巴卡斯司令官 tpl 78：Boss 档，atk/def 不套普通怪公式，保留原值（392/113）。
// 暗黑指揮官 tpl 77 HP 1,000,000：用户 2026-11-11 已定照表保留，不改（高于 Boss 的 400,000，故意保留）。
const (
	CrywolfMapID    = "crywolf"
	CrywolfName     = "狼魂要塞"
	CrywolfS12MapID = 34
	CrywolfMinLevel = 97
	CrywolfFee      = 10000
	CrywolfSpawnX   = 40
	CrywolfSpawnY   = 12
	CrywolfTplFirst = 68
	CrywolfTplLast  = 78 // 68-77 normal, 78 boss
	CrywolfBossTpl  = 78
)

// CrywolfSafeZone is the default safe rectangle [x0,y0,x1,y1] (inclusive), copied from the Devias template.
var CrywolfSafeZone = [4]int{34, 4, 46, 16}
