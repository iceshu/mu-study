package proto

const (
	CmdC2STrial uint16 = 1232 // {action: info | enter | leave | season}
	CmdS2CTrial uint16 = 1233 // TrialState or {season: {month,gold,top,me} | {msg} | null}
)

type TrialState struct {
	Wave      int    `json:"wave"` // zero outside
	Remaining int    `json:"remaining"`
	Best      int    `json:"best"`
	Count     int    `json:"count"` // zero when disabled
	BreakSec  int    `json:"breakSec"`
	Gold      int    `json:"gold"` // base outside, current wave inside
	Exp       int    `json:"exp"`
	RewardCap int    `json:"rewardCap"`
	Msg       string `json:"msg,omitempty"`
}
