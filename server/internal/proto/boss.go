package proto

const CmdS2CBossSchedule uint16 = 1113

// BossSchedule is a complete snapshot. Spawned identifies a reminder, never
// set on login/transfer. Both timestamps are Unix milliseconds.
type BossSchedule struct {
	ServerMS int64     `json:"serverMs"`
	Bosses   []BossRow `json:"bosses"`
	Spawned  string    `json:"spawned,omitempty"`
}

type BossRow struct {
	ID      string `json:"id"`
	TplID   int    `json:"tplId"`
	Name    string `json:"name"`
	Map     string `json:"map"`
	MapName string `json:"mapName"`
	X       int    `json:"x"`
	Y       int    `json:"y"`
	Alive   bool   `json:"alive"`
	NextMS  int64  `json:"nextMs"`
	World   bool   `json:"world"`
}
