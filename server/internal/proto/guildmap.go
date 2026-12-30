package proto

type GuildCapture struct {
	GuildID int64  `json:"guildId"`
	Day     string `json:"day"`
	Node    int    `json:"node"`
	Attempt int    `json:"attempt"`
}

type GuildMapNode struct {
	Name  string `json:"name"`
	Exp   int    `json:"exp"`
	Gold  int    `json:"gold"`
	Taken bool   `json:"taken" yaml:"-"`
	Open  bool   `json:"open" yaml:"-"`
}

type GuildMap struct {
	Day   string         `json:"day"`
	Week  string         `json:"week"`
	Daily int            `json:"daily"`
	Nodes []GuildMapNode `json:"nodes"`
	Exp   int            `json:"exp"`
	Gold  int            `json:"gold"`
}
