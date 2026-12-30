package proto

const (
	CmdC2SFollow uint16 = 1225
	CmdS2CFollow uint16 = 1226
)

type FollowReq struct {
	Enabled *bool `json:"enabled"`
}
type FollowState struct {
	Enabled bool        `json:"enabled"`
	Msg     string      `json:"msg"`
	Move    *MoveResult `json:"move,omitempty"`
}
