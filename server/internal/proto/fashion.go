package proto

const (
	CmdC2SFashion uint16 = 1238
	CmdS2CFashion uint16 = 1239
)

type FashionRequest struct {
	Action  string `json:"action"`
	Week    string `json:"week"`
	Costume int    `json:"costume"`
	Entry   int64  `json:"entry"`
	Page    int    `json:"page"`
}
