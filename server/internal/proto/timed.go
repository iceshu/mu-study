package proto

const CmdS2CTimed uint16 = 1142

type TimedSchedule struct {
	ServerMS int64      `json:"serverMs"`
	Rows     []TimedRow `json:"rows"`
}

type TimedRow struct {
	Kind     string `json:"kind"`
	Name     string `json:"name"`
	Schedule string `json:"schedule"`
	Location string `json:"location,omitempty"`
	EndMS    int64  `json:"endMs"` // zero outside a window
	NextMS   int64  `json:"nextMs"`
}
