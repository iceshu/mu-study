package proto

type GuildShopReq struct {
	GuildID int64  `json:"guildId"`
	Action  string `json:"action"` // buy, stock, take, learn or pact_*
	ID      int    `json:"id"`     // item template, skill ID or counterpart guild ID
}
type GuildPartner struct {
	ID    int64  `json:"id"`
	Name  string `json:"name"`
	State string `json:"state"` // open, incoming, outgoing, allied
}
type GuildOffer struct {
	Earned int    `json:"earned"`
	Tpl    int    `json:"tpl"`
	Name   string `json:"name"`
	Cost   int    `json:"cost"`
	Level  int    `json:"level"`
	Daily  int    `json:"daily"`
	Stock  int    `json:"stock" yaml:"-"`
}
type GuildSkill struct {
	Also   int    `json:"also"`
	Raid   int    `json:"raid"`
	ID     int    `json:"id"`
	Name   string `json:"name"`
	Cost   int    `json:"cost"`
	Level  int    `json:"level"`
	Parent int    `json:"parent"`
	Exp    int    `json:"exp"`
	Gold   int    `json:"gold"`
	Active bool   `json:"active" yaml:"-"`
}
type GuildSupply struct {
	Partners []GuildPartner `json:"partners" yaml:"-"`
	PactRaid int            `json:"pactRaid" yaml:"-"`
	Funds    int            `json:"funds"`
	Offers   []GuildOffer   `json:"offers"`
	Skills   []GuildSkill   `json:"skills"`
}
