package proto

type TowerRequest struct {
	Action string `json:"action"` // info, enter, next, leave, sweep
	Fee    int    `json:"fee"`    // enter requires acknowledgement of current price
}

type TowerState struct {
	Floor        int    `json:"floor"` // 0 outside
	Best         int    `json:"best"`
	Remaining    int    `json:"remaining"`
	Free         int    `json:"free"`
	Fee          int    `json:"fee"`
	Swept        bool   `json:"swept"`
	SweepPercent int    `json:"sweepPercent"`
	Msg          string `json:"msg,omitempty"`
}
