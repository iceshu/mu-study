package proto

const (
	CmdC2SGem       uint16 = 1138
	CmdS2CGemResult uint16 = 1139
)

type GemReq struct {
	Expected []int  `json:"expected,omitempty"` // ordered socket snapshot for extractAll
	Action   string `json:"action"`
	Slot     int    `json:"slot"`
	ItemID   int    `json:"itemId"`
	GemID    int    `json:"gemId"`
	Index    int    `json:"index"`
}
type GemResult struct {
	OK  bool   `json:"ok"`
	Msg string `json:"msg"`
}
