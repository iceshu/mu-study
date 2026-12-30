package proto

const (
	CmdC2SStreak uint16 = 1206 // read-only, empty request
	CmdS2CStreak uint16 = 1207
)

type StreakReward struct {
	Wins int `json:"wins"`
	Gold int `json:"gold"`
}

type StreakState struct {
	Msg        string         `json:"msg,omitempty"`
	Current    int            `json:"current"`
	Best       int            `json:"best"`
	First      int            `json:"first"`
	Claimed    bool           `json:"claimed"`
	Milestones []StreakReward `json:"milestones"`
	Board      []RankEntry    `json:"board"`
}
