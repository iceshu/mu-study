package proto

const (
	CmdC2SFashion uint16 = 1238 // info | enter | vote | season
	CmdS2CFashion uint16 = 1239 // weekly show or {season: {month,gold,top,me} | {msg} | null}
)

type FashionRequest struct {
	Action  string `json:"action"`
	Week    string `json:"week"`
	Costume int    `json:"costume"`
	Entry   int64  `json:"entry"`
	Page    int    `json:"page"`
}
