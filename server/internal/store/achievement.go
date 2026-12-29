package store

// Value-only so staged bag/market transactions cannot mutate live progress.
// Bit n-1 belongs to achievement id n forever, independent of config order.
type Achievements struct {
	Kills, Bosses, Enhance, Excellent, Wings                int
	Wins, Rank, Trades, Contribution, Clears, Signs, Earned int
	Unlocked                                                uint64
	Title, PendingGems                                      int
}
