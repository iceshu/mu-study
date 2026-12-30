package proto

const (
	CmdC2SAttune       uint16 = 1196
	CmdS2CAttuneResult uint16 = 1197
)

type AttuneReq struct {
	Token   string `json:"token"`
	Element string `json:"element"`
}
type AttuneResult struct {
	OK  bool   `json:"ok"`
	Msg string `json:"msg"`
}
type ElementView struct {
	Token    string              `json:"token"`
	Gold     int                 `json:"gold"`
	Bonus    int                 `json:"bonus"`
	Weakness map[string][]string `json:"weakness"`
}
