package proto

const (
	CmdC2SAFK uint16 = 1208
	CmdS2CAFK uint16 = 1209
)

type AFKRequest struct {
	Action string `json:"action"` // start, stop, history
}

type AFKReport struct {
	End     int64 `json:"end"`
	Seconds int   `json:"seconds"`
	XP      int   `json:"xp"`
	Gold    int   `json:"gold"`
	Drops   int   `json:"drops"`
	Kills   int   `json:"kills"`
	Deaths  int   `json:"deaths"`
}

type AFKState struct {
	Action  string      `json:"action"`
	History []AFKReport `json:"history,omitempty"`
	Msg     string      `json:"msg,omitempty"`
}
