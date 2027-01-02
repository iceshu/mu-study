package proto

const CmdS2CBossCast uint16 = 1592

type BossZone struct {
	X      int `json:"x"`
	Y      int `json:"y"`
	Radius int `json:"radius"`
}

// Empty zones cancel a pending cast. Coordinates are locked until impact.
type BossCast struct {
	EntityID   int64      `json:"entityId"`
	Name       string     `json:"name"`
	Phase      int        `json:"phase"`
	Transition bool       `json:"transition"`
	WindupMS   int        `json:"windupMs"`
	Zones      []BossZone `json:"zones"`
}
