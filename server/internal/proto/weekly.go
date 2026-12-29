package proto

const (
	CmdC2SWeekly uint16 = 1180 // {} read-only
	CmdS2CWeekly uint16 = 1181
)

type WeeklyRow struct {
	Rank  int    `json:"rank"`
	Name  string `json:"name"`
	Score int    `json:"score"`
}
type WeeklyBoard struct {
	Top []WeeklyRow `json:"top"`
	Me  WeeklyRow   `json:"me"`
}
type WeeklyResult struct {
	Week      string         `json:"week"`
	Remaining int64          `json:"remaining"`
	Gold      []int          `json:"gold"`
	Boards    [4]WeeklyBoard `json:"boards"` // grams, ore, milliseconds, arena net
	Msg       string         `json:"msg"`
}
