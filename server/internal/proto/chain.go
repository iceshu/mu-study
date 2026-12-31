package proto

const CmdC2SChain uint16 = 1216
const CmdS2CChain uint16 = 1217

type ChainReq struct {
	Action string `json:"action"`
	Date   string `json:"date"`
	Ring   int    `json:"ring"`
}

type ChainRing struct {
	Kind   string `json:"kind"`
	Target int    `json:"target"`
	Gold   int    `json:"gold"`
	Exp    int    `json:"exp"`
}

type ChainState struct {
	Date    string         `json:"date"`
	Done    int            `json:"done"`
	Skipped uint16         `json:"skipped"`
	Count   int            `json:"count"`
	Skip    int            `json:"skip"`
	Bonus   int            `json:"bonus"`
	Gold    int            `json:"gold"`
	Rings   []ChainRing    `json:"rings"`
	Season  map[string]any `json:"season,omitempty"`
	Msg     string         `json:"msg"`
}
