package proto

const (
	CmdC2SRune       uint16 = 1200
	CmdS2CRuneResult uint16 = 1201
)

type RuneReq struct {
	Action string `json:"action"`
	Skill  int    `json:"skill"`
	Kind   string `json:"kind"`
}

type RuneSkill struct {
	ID      int    `json:"id"`
	Name    string `json:"name"`
	Learned bool   `json:"learned"`
	Mask    int    `json:"mask"`
}

type RuneResult struct {
	OK      bool        `json:"ok"`
	Msg     string      `json:"msg"`
	Balance int         `json:"balance"`
	Cost    int         `json:"cost"`
	Set     int         `json:"set"`
	Effects [4]int      `json:"effects"`
	Stock   [4]int      `json:"stock"`
	Skills  []RuneSkill `json:"skills"`
}
