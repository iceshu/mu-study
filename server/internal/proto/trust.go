package proto

const (
	CmdC2STrust uint16 = 1219
	CmdS2CTrust uint16 = 1220
)

type TrustRequest struct {
	Action string `json:"action"`
	Mask   int    `json:"mask"`
	Fee    int    `json:"fee"`
}
