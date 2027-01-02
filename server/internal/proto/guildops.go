package proto

// GuildID, revisions and bag token are preconditions, never authority.
type GuildOp struct {
	GuildID int64  `json:"guildId"`
	Action  string `json:"action"`
	Rev     int64  `json:"rev"`
	Request int64  `json:"request"`
	Kind    string `json:"kind"`
	Slot    int    `json:"slot"`
	Tpl     int    `json:"tpl"`
	Count   int    `json:"count"`
	Token   string `json:"token"`
}

type Territory struct {
	Node   int    `json:"node"`
	Map    string `json:"map"`
	X      int    `json:"x"`
	Y      int    `json:"y"`
	Radius int    `json:"radius"`
	Attack int    `json:"attack"`
	Owned  bool   `json:"owned" yaml:"-"`
}

type Summon struct {
	Rev      int64         `json:"rev"`
	Name     string        `json:"name"`
	HP       int           `json:"hp"`
	Left     int           `json:"left"`
	Cost     int           `json:"cost"`
	Status   string        `json:"status"`
	Seconds  int64         `json:"seconds"`
	Cooldown int64         `json:"cooldown"`
	Minimum  int           `json:"minimum"`
	Reward   string        `json:"reward"`
	Damage   map[int64]int `json:"damage"`
}

type BankEntry struct {
	ID       int64  `json:"id"`
	Owner    int64  `json:"owner"`
	Name     string `json:"name"`
	Action   string `json:"action"`
	Tpl      int    `json:"tpl"`
	Count    int    `json:"count"`
	Status   string `json:"status"`
	Reviewer int64  `json:"reviewer"`
}

type GuildBank struct {
	Rev     int64       `json:"rev"`
	Gold    int         `json:"gold"`
	Items   map[int]int `json:"items"`
	Entries []BankEntry `json:"entries"`
}

type GuildOps struct {
	Boss     Summon         `json:"boss"`
	Zones    []Territory    `json:"zones"`
	Bank     GuildBank      `json:"bank"`
	Names    map[int]string `json:"names"`
	Capacity int            `json:"capacity"`
	GoldCap  int            `json:"goldCap"`
}
