package proto

const (
	CmdC2SDuel uint16 = 1234
	CmdS2CDuel uint16 = 1235
)

type DuelRequest struct {
	Action string `json:"action"`
	Target int64  `json:"target"`
	Token  int64  `json:"token"`
	Gold   int    `json:"gold"`
}

type DuelState struct {
	Fighter  string `json:"fighter,omitempty"`
	Winner   string `json:"winner,omitempty"`
	Cooldown int    `json:"cooldown,omitempty"`
	Phase    string `json:"phase"`
	Target   int64  `json:"target"`
	Name     string `json:"name"`
	Token    int64  `json:"token"`
	Seconds  int    `json:"seconds"`
	Wager    int    `json:"wager"`
	Gold     int    `json:"gold"`
	Wins     int    `json:"wins"`
	Losses   int    `json:"losses"`
	Msg      string `json:"msg,omitempty"`
	// Remaining virtual HP, self then opponent, including opening values.
	Rounds [][2]int `json:"rounds,omitempty"`
}
