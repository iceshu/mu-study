package proto

const CmdS2CBossSchedule uint16 = 1113
const CmdC2SBossAlert uint16 = 1212
const CmdS2CBossAlert uint16 = 1213

type BossAlertReq struct {
	ID      string `json:"id"`
	Enabled *bool  `json:"enabled"`
}

type BossAlerts struct {
	WarningSec int      `json:"warningSec"`
	IDs        []string `json:"ids"`
	Msg        string   `json:"msg,omitempty"`
}

// BossSchedule is a complete snapshot. Spawned identifies a reminder, never
// set on login/transfer. Both timestamps are Unix milliseconds.
type BossSchedule struct {
	ServerMS int64     `json:"serverMs"`
	Bosses   []BossRow `json:"bosses"`
	Spawned  string    `json:"spawned,omitempty"`
}

type BossDrop struct {
	Damage int    `json:"damage"`
	Item   string `json:"item"`
}

type BossSlot struct {
	StartMS int64      `json:"startMs"`
	TplID   int        `json:"tplId"`
	Name    string     `json:"name"`
	Loot    []BossDrop `json:"loot"`
}

type BossCalendar struct {
	Rotation    []BossSlot  `json:"rotation,omitempty"`
	Windows     []string    `json:"windows"`
	EndMS       int64       `json:"endMs"`
	MinDamage   int         `json:"minDamage"`
	LastHitGold int         `json:"lastHitGold"`
	Rewards     []BossPrize `json:"rewards"`
	Fee         int         `json:"fee"`
}

type BossPrize struct {
	Rank  int      `json:"rank"`
	Gold  int      `json:"gold"`
	Items []string `json:"items,omitempty"`
}

type BossRow struct {
	Calendar *BossCalendar `json:"calendar,omitempty"`
	ID       string        `json:"id"`
	TplID    int           `json:"tplId"`
	Name     string        `json:"name"`
	Map      string        `json:"map"`
	MapName  string        `json:"mapName"`
	X        int           `json:"x"`
	Y        int           `json:"y"`
	Alive    bool          `json:"alive"`
	NextMS   int64         `json:"nextMs"`
	World    bool          `json:"world"`
}
