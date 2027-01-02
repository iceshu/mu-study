package proto

type TalentAction struct {
	Class    int `json:"class"`
	Revision int `json:"revision"`
	Node     int `json:"node"` // 1..6, -1 resets
	Cost     int `json:"cost"`
}

type TalentNode struct {
	Name   string `json:"name"`
	Effect string `json:"effect"`
	Rank   int    `json:"rank"`
	Max    int    `json:"max"`
	Locked bool   `json:"locked"`
}

type TalentTree struct {
	Class     int          `json:"class"`
	Revision  int          `json:"revision"`
	Available int          `json:"available"`
	Spent     int          `json:"spent"`
	Cost      int          `json:"cost"`
	Nodes     []TalentNode `json:"nodes"`
	Masteries []TalentNode `json:"masteries"`
}
