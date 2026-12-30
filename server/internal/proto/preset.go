package proto

const (
	CmdC2SPreset uint16 = 1221
	CmdS2CPreset uint16 = 1222
)

type PresetRequest struct {
	Action string `json:"action"`
	Slot   int    `json:"slot"` // 1..3
	Name   string `json:"name"`
}

type PresetRow struct {
	Name   string `json:"name"`
	Count  int    `json:"count"`
	Score  int    `json:"score"`
	Active bool   `json:"active"`
}

type PresetState struct {
	Rows  [3]PresetRow `json:"rows"`
	Limit int          `json:"limit"`
	OK    bool         `json:"ok"`
	Msg   string       `json:"msg"`
}
