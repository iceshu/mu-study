package proto

const (
	CmdC2SPartyDungeon uint16 = 1121
	CmdS2CPartyDungeon uint16 = 1122
)

type DungeonRequest struct {
	Couple bool `json:"couple,omitempty"`
	Depth  int  `json:"depth,omitempty"` // validated mythic keystone level

	Raid   bool   `json:"raid,omitempty"`
	Action string `json:"action"` // info, solo, open, confirm, decline, start, leave, roll, pass, season (read-only raid board)
	Check  int64  `json:"check"`
	Fee    int    `json:"fee"`
}

type DungeonMember struct {
	Role   string `json:"role,omitempty"`
	Class  int    `json:"class"`
	Name   string `json:"name"`
	Level  int    `json:"level"`
	Leader bool   `json:"leader"`
	Ready  bool   `json:"ready"`
}

type TrapTile struct {
	X int `json:"x"`
	Y int `json:"y"`
}

type CouncilRoll struct {
	Name   string `json:"name"`
	Choice string `json:"choice,omitempty"`
	Roll   int    `json:"roll,omitempty"`
}

type RaidLockout struct {
	Boss      string `json:"boss"`
	Remaining int    `json:"remaining"`
}

type DungeonState struct {
	Solo          bool            `json:"solo,omitempty"`
	SoloSeconds   int             `json:"soloSeconds,omitempty"`
	Hazard        string          `json:"hazard,omitempty"`
	MaxDepth      int             `json:"maxDepth,omitempty"`
	Keystone      int             `json:"keystone"`
	ChestGold     int             `json:"chestGold,omitempty"`
	Depth         int             `json:"depth,omitempty"`
	ChestTier     string          `json:"chestTier,omitempty"`
	RewardPreview string          `json:"rewardPreview,omitempty"`
	EnrageIn      int             `json:"enrageIn,omitempty"`
	Enrage        int             `json:"enrage,omitempty"`
	Rolls         []CouncilRoll   `json:"rolls,omitempty"`
	Winner        string          `json:"winner,omitempty"`
	WornScore     int             `json:"wornScore,omitempty"`
	ScoreTarget   int             `json:"scoreTarget,omitempty"`
	Stage         string          `json:"stage,omitempty"`
	SpawnIn       int             `json:"spawnIn,omitempty"`
	Traps         []TrapTile      `json:"traps,omitempty"`
	StrikeIn      int             `json:"strikeIn,omitempty"`
	Grade         string          `json:"grade,omitempty"`
	Bonus         int             `json:"bonus,omitempty"`
	Elapsed       int             `json:"elapsed,omitempty"`
	CheckLeft     int             `json:"checkLeft,omitempty"`
	Regroup       bool            `json:"regroup,omitempty"`
	Couple        bool            `json:"couple,omitempty"`
	Raid          bool            `json:"raid,omitempty"`
	Locked        bool            `json:"locked,omitempty"`
	Boss          string          `json:"boss,omitempty"`
	Loot          string          `json:"loot,omitempty"`
	Form          string          `json:"form,omitempty"`
	Affix         Affix           `json:"affix"`
	Phase         string          `json:"phase"` // lobby, check, run, council, result, closed
	Check         int64           `json:"check"`
	Leader        bool            `json:"leader"`
	Ready         bool            `json:"ready"`
	Members       []DungeonMember `json:"members,omitempty"`
	Lockouts      []RaidLockout   `json:"lockouts,omitempty"`
	Free          int             `json:"free"`
	Fee           int             `json:"fee"`
	Wave          int             `json:"wave"`
	Waves         int             `json:"waves"`
	Remaining     int             `json:"remaining"`
	Seconds       int             `json:"seconds"`
	Dead          bool            `json:"dead"`
	Msg           string          `json:"msg"`
}
