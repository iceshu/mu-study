package game

// Loren Canyon uses Land of Trials monsters (17173 / globalmuonline).
// The original siege map normally has no monsters; shared teleport scaffold only.
const (
	LorenMapID    = "loren"
	LorenName     = "罗兰峡谷"
	LorenMinLevel = 70
	LorenFee      = 5000
	LorenSpawnX   = 40
	LorenSpawnY   = 12
	LorenTplFirst = 104
	LorenTplLast  = 109
)

// LorenSafeZone matches server.yaml and loren_region.json (inclusive).
var LorenSafeZone = [4]int{34, 4, 46, 16}
