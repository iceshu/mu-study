package proto

const (
	CmdC2SWheel uint16 = 1229 // info | spin with quoted fee and current daily used count
	CmdS2CWheel uint16 = 1230 // wheel rules + used, misses, gold, winner (0-based; -1 without award), msg
)

type WheelRequest struct {
	Action string `json:"action"`
	Fee    int    `json:"fee"`
	Used   int    `json:"used"`
}
