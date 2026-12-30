package proto

const CmdC2SGuildPin uint16 = 1218

type GuildPinReq struct {
	GuildID int64  `json:"guildId"`
	Action  string `json:"action"`
	Text    string `json:"text"`
	ID      int64  `json:"id"`
	Target  int64  `json:"target"`
}

type GuildPin struct {
	Limit     int     `json:"limit"`
	Hours     int     `json:"hours"`
	ID        int64   `json:"id"`
	Author    string  `json:"author,omitempty"`
	Text      string  `json:"text,omitempty"`
	Remaining int64   `json:"remaining,omitempty"`
	Readers   []int64 `json:"readers,omitempty"`
}
