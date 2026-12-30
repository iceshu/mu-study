package proto

type GuildBid struct {
	GuildID int64 `json:"guildId"`
	Lot     int64 `json:"lot"`
	Price   int   `json:"price"`
}

type GuildLot struct {
	Lot    int64  `json:"lot"`
	Tpl    int    `json:"tpl"`
	Name   string `json:"name"`
	Count  int    `json:"count"`
	Price  int    `json:"price"`
	Next   int    `json:"next"`
	Step   int    `json:"step"`
	Bidder int64  `json:"bidder"`
	Left   int64  `json:"left"`
}
