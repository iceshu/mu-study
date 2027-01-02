package proto

type GuildHall struct {
	Level       int `json:"level"`
	Funds       int `json:"funds"`
	NextCost    int `json:"nextCost"`
	MemberCap   int `json:"memberCap"`
	ExpBonusPct int `json:"expBonusPct"`
}

type GuildQuest struct {
	ID       int    `json:"id"`
	Title    string `json:"title"`
	Kind     string `json:"kind"`
	Target   int    `json:"target"`
	Progress int    `json:"progress"`
	Reward   int    `json:"reward"`
	Status   string `json:"status"` // available, active, claimed
}
