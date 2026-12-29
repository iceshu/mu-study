package store

// Value-only so staged bag/market transactions cannot mutate live progress.
// Bit n-1 belongs to achievement id n forever, independent of config order.
type Achievements struct {
	Garden                                                  Garden
	CastleWon                                               bool
	SquareBest                                              int
	SweepDay                                                string
	SweepUsed                                               [3]int // castle, square, party (stable order)
	SevenStart                                              int64  // Unix seconds, per character
	SevenClaims                                             uint64 // goals 0..27, daily bonuses 28..34, finale 35
	SevenGear                                               int
	HasFriend, Socketed                                     bool
	Kills, Bosses, Enhance, Excellent, Wings                int
	Wins, Rank, Trades, Contribution, Clears, Signs, Earned int
	Unlocked                                                uint64
	Title, PendingGems                                      int
}
