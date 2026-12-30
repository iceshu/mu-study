package proto

const (
	CmdC2SSkillPreset uint16 = 1223
	CmdS2CSkillPreset uint16 = 1224
)

type SkillPresetRequest struct {
	Action string `json:"action"`
	Slot   int    `json:"slot"`
	Bar    []int  `json:"bar"`
}

type SkillPresetRow struct {
	Bar    [4]int `json:"bar"`
	Masks  [4]int `json:"masks"`
	Active bool   `json:"active"`
}

type SkillPresetState struct {
	OK   bool              `json:"ok"`
	Msg  string            `json:"msg"`
	Bar  [4]int            `json:"bar"`
	Rows [3]SkillPresetRow `json:"rows"`
}
