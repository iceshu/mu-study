package proto

type GuildShopReq struct {
	GuildID int64  `json:"guildId"`
	Action  string `json:"action"` // buy, stock, take, learn
	ID      int    `json:"id"`     // item template or skill ID
}
type GuildOffer struct {
	Tpl   int    `json:"tpl"`
	Name  string `json:"name"`
	Cost  int    `json:"cost"`
	Level int    `json:"level"`
	Daily int    `json:"daily"`
	Stock int    `json:"stock" yaml:"-"`
}
type GuildSkill struct {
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
	Funds  int          `json:"funds"`
	Offers []GuildOffer `json:"offers"`
	Skills []GuildSkill `json:"skills"`
}
