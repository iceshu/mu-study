package proto

const (
	CmdC2SReforge       uint16 = 1152
	CmdS2CReforgeResult uint16 = 1153
)

type ReforgeReq struct {
	Action string `json:"action"` // preview, reroll, confirm or keep
	Slot   int    `json:"slot"`
	ItemID int    `json:"itemId"`
	Lock   string `json:"lock,omitempty"`
	Token  string `json:"token"`
}
type ReforgeResult struct {
	OK   bool   `json:"ok"`
	Slot int    `json:"slot"`
	Msg  string `json:"msg"`
}
type ReforgeView struct {
	Gold           int      `json:"gold"`
	Jewel          int      `json:"jewel"`
	Count          int      `json:"count"`
	LockMultiplier int      `json:"lockMultiplier"`
	Lock           string   `json:"lock,omitempty"`
	Pending        []string `json:"pending,omitempty"`
	Pity           int      `json:"pity"`
	PityCap        int      `json:"pityCap"`
	Token          string   `json:"token"`
}
