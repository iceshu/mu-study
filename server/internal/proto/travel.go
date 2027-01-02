package proto

const CmdC2STravel uint16 = 1214
const CmdS2CTravel uint16 = 1215

type TravelReq struct {
	MapID string `json:"mapId"`
}
type TravelPoint struct {
	Teleport
	SpawnSafe bool `json:"spawnSafe"`
	Unlocked  bool `json:"unlocked"`
	Current   bool `json:"current"`
}
type Travel struct {
	Moved       bool          `json:"moved"`
	Msg         string        `json:"msg,omitempty"`
	Gold        int           `json:"gold"`
	Remaining   int64         `json:"remaining"`
	CooldownSec int           `json:"cooldownSec"`
	Points      []TravelPoint `json:"points"`
}
