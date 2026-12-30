package proto

const (
	CmdC2SSalvage       uint16 = 1198
	CmdS2CSalvageResult uint16 = 1199
)

type SalvageReq struct {
	Action string `json:"action"`
	Token  string `json:"token"`
	Slots  []int  `json:"slots"`
	Blue   bool   `json:"blue"`
	Tpl    int    `json:"tpl"`
}
type SalvagePiece struct {
	Slot  int `json:"slot"`
	Tpl   int `json:"tpl"`
	Level int `json:"level"`
	Yield int `json:"yield"`
}
type EssenceOffer struct {
	Tpl  int `json:"tpl"`
	Cost int `json:"cost"`
}
type SalvageResult struct {
	OK        bool           `json:"ok"`
	Msg       string         `json:"msg"`
	Token     string         `json:"token"`
	Balance   int            `json:"balance"`
	Protected int            `json:"protected"`
	Pieces    []SalvagePiece `json:"pieces"`
	Shop      []EssenceOffer `json:"shop"`
}
