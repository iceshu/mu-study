package proto

type TowerRequest struct {
	Tpl    int    `json:"tpl"`    // buy
	Action string `json:"action"` // info, season, enter, repeat, next, leave, sweep, buy
	Fee    int    `json:"fee"`    // enter requires acknowledgement of current price
}

// Affix percentages are bonuses, not final multipliers.
type Affix struct {
	Name   string `json:"name"`
	HP     int    `json:"hp"`
	Attack int    `json:"attack"`
	Reward int    `json:"reward"`
}

type TowerOffer struct {
	Tpl   int    `json:"tpl"`
	Cost  int    `json:"cost"`
	Name  string `json:"name"`
	Stats string `json:"stats"`
}

type TowerState struct {
	Entry int          `json:"entry"`
	Seals int          `json:"seals"`
	Shop  []TowerOffer `json:"shop,omitempty"`
	Depth Affix        `json:"depth"`
	Encounter
	PreviewEnemy  string         `json:"previewEnemy,omitempty"`
	SweepGold     int            `json:"sweepGold,omitempty"`
	SweepExp      int            `json:"sweepExp,omitempty"`
	Milestone     int            `json:"milestone,omitempty"`
	MilestoneGold int            `json:"milestoneGold,omitempty"`
	GemPercent    int            `json:"gemPercent"`
	CanRepeat     bool           `json:"canRepeat,omitempty"`
	PreviewGold   int            `json:"previewGold,omitempty"`
	PreviewExp    int            `json:"previewExp,omitempty"`
	Season        map[string]any `json:"season,omitempty"`
	Affix         Affix          `json:"affix"`
	Floor         int            `json:"floor"` // 0 outside
	Best          int            `json:"best"`
	Remaining     int            `json:"remaining"`
	Free          int            `json:"free"`
	Fee           int            `json:"fee"`
	Swept         bool           `json:"swept"`
	SweepPercent  int            `json:"sweepPercent"`
	Msg           string         `json:"msg,omitempty"`
}
