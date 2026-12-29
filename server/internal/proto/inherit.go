package proto

const (
	CmdC2SInherit       uint16 = 1169
	CmdS2CInheritResult uint16 = 1170
)

type InheritReq struct {
	Action  string `json:"action"` // preview | confirm
	Source  int    `json:"source"`
	Target  int    `json:"target"`
	Sockets bool   `json:"sockets"`
	Token   string `json:"token"`
}

type InheritResult struct {
	OK      bool            `json:"ok"`
	Msg     string          `json:"msg"`
	Preview *InheritPreview `json:"preview,omitempty"`
}

type InheritPreview struct {
	Token  string  `json:"token"`
	Source InvSlot `json:"source"` // count zero means consumed
	Target InvSlot `json:"target"`
	Gold   int     `json:"gold"`
	Jewel  int     `json:"jewel"`
	Count  int     `json:"count"`
	Cap    int     `json:"cap"`
}
