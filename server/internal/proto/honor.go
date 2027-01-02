package proto

const (
	CmdC2SHonor uint16 = 1204
	CmdS2CHonor uint16 = 1205
)

type HonorReq struct {
	Action string `json:"action"`
	ID     int    `json:"id"`
}

type HonorRank struct {
	Name string `json:"name"`
	Min  int    `json:"min"`
}

type HonorOffer struct {
	Tier  int    `json:"tier"`
	Count int    `json:"count"`
	ID    int    `json:"id"`
	Name  string `json:"name"`
	Cost  int    `json:"cost"`
	Limit int    `json:"limit"`
	Left  int    `json:"left"`
}

type HonorState struct {
	OK      bool         `json:"ok"`
	Msg     string       `json:"msg"`
	Balance int          `json:"balance"`
	Earned  int          `json:"earned"`
	Tier    int          `json:"tier"`
	Ranks   []HonorRank  `json:"ranks"`
	Offers  []HonorOffer `json:"offers"`
	Arena   int          `json:"arena"`
	War     int          `json:"war"`
	Siege   int          `json:"siege"`
}
