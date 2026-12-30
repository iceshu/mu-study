package proto

const (
	CmdC2SHousing uint16 = 1236
	CmdS2CHousing uint16 = 1237
)

type HousingRequest struct {
	Action string `json:"action"`
	Peer   string `json:"peer"`
	ID     int    `json:"id"`
}
