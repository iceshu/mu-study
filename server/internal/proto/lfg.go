package proto

const (
	CmdC2SLFG uint16 = 1202
	CmdS2CLFG uint16 = 1203
)

type LFGReq struct {
	Direct   bool   `json:"direct,omitempty"` // explicit join or opt-in auto-match; older queues require confirmation
	Action   string `json:"action"`
	Activity string `json:"activity"`
	MinLevel int    `json:"minLevel"`
	ID       int64  `json:"id"`
}
type LFGRow struct {
	Capacity int    `json:"capacity"`
	Class    int    `json:"class"`
	ID       int64  `json:"id"`
	Name     string `json:"name"`
	Level    int    `json:"level"`
	Activity string `json:"activity"`
	MinLevel int    `json:"minLevel"`
	Count    int    `json:"count"`
	Seconds  int    `json:"seconds"`
	Mine     bool   `json:"mine"`
}
type LFGState struct {
	OK         bool     `json:"ok"`
	Msg        string   `json:"msg"`
	Activities []string `json:"activities"`
	Rows       []LFGRow `json:"rows"`
	Queue      string   `json:"queue"`
	Seconds    int      `json:"seconds"`
	Capacity   int      `json:"capacity"`
}
