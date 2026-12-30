package proto

type GuildRaidReq struct {
	GuildID int64  `json:"guildId"`
	Day     string `json:"day"`
	Hit     int    `json:"hit"` // next daily ordinal; rejects repeated taps
}

type RaidTier struct {
	Damage int    `json:"damage"`
	Tpl    int    `json:"tpl"`
	Name   string `json:"name" yaml:"-"`
}

type GuildRaid struct {
	Day    string     `json:"day"`
	Boss   string     `json:"boss"`
	HP     int        `json:"hp"`
	Damage int        `json:"damage"`
	Phase  int        `json:"phase"`
	Scale  int        `json:"scale"`
	Daily  int        `json:"daily"`
	Funds  int        `json:"funds"`
	Tiers  []RaidTier `json:"tiers"`
}
