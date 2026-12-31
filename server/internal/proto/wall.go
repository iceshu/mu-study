package proto

const (
	CmdC2SWall uint16 = 1227 // info | post(text) | like(id) | season
	CmdS2CWall uint16 = 1228 // store.WallState | {season: count board or null} | msg
)
