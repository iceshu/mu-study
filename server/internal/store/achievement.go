package store

type MonthSigninProgress struct {
	Month   string
	Days    int
	Claimed [4]bool
}

// Treasure keeps the active route across midnight; only Used resets.
type Treasure struct {
	Day, Map                  string
	Used, X, Y, Stage, Stages int
}

// WheelResult snapshots the actual award, independent of later prize edits.
type WheelResult struct {
	Day     string `json:"day"`
	Spin    int    `json:"spin"`
	Fee     int    `json:"fee"`
	Gold    int    `json:"gold"`
	Exp     int    `json:"exp"`
	Jackpot bool   `json:"jackpot"`
	Pity    bool   `json:"pity"`
}

type Fishing struct {
	Day                string
	Used, Catches, Rod int
	Best, Stock        [4]int
}

// Value-only so staged bag/market transactions cannot mutate live progress.
// Bit n-1 belongs to achievement id n forever, independent of config order.
type WorkshopDay struct {
	Day      string
	Progress [3]int
	Claimed  [3]bool
}

type Mining struct {
	Wear              int // Missing on legacy saves means fully repaired.
	Day               string
	Used, Pick, Mined int
	Stock             [4]int
}

type RaceRecord struct {
	Day          string
	Used, BestMS int
	Splits       [12]int
}

type Artifact struct {
	Fragments, Stars int
	Equipped         bool
}

type Heist struct {
	Week, Day                 string
	Played, Step, Score, Best int
}

type DiceRound struct {
	Round int `json:"round"`
	Mine  int `json:"mine"`
	NPC   int `json:"npc"`
	Wager int `json:"wager"`
	Delta int `json:"delta"`
}

type Dice struct {
	Day            string
	Played, Streak int
	Recent         [3]DiceRound
}

type Quiz struct {
	Day, Week                                string
	Answered, Correct, Streak, Score, Weekly int
	StartedMS                                int64
	Claimed                                  bool
}

type Trust struct {
	Mask, Fee int
	Day       string
	Results   [3]string
	Paid      int
}

// GearPreset stores immutable match keys, never redeemable item copies.
type GearPreset struct {
	Name  string
	Keys  [11]string
	Score int
}

// Masks follow the skill at the same index, not a quantity of owned runes.
type SkillPreset struct {
	Bar   [4]int `json:"bar"`
	Masks [4]int `json:"masks"`
}

type CampfireProgress struct {
	Day string
	Exp int
}

type CraftSpecialization struct {
	Path string `json:"path,omitempty"` // artisan, alchemist, or quartermaster
	Rank int    `json:"rank,omitempty"`
}

type JournalSlot struct {
	Target, Count  int
	Accepted, Paid bool
}

type Journal struct {
	Day           string
	Rolls         int
	Jobs          [3]JournalSlot
	Leg, Progress int
	Secrets       [2]JournalSlot
}

type FestivalProgress struct {
	Date, Season   string
	Days, Lanterns int
	Claimed        bool
	Bought         [3]int // offer ID - 1; value copy for staged daily claims
}

type Achievements struct {
	Festival                                                FestivalProgress
	CaveDay                                                 string
	CaveClears                                              uint32
	Journal                                                 Journal
	ExcellentMisses                                         int        `json:"excellentMisses,omitempty"`
	LootTarget                                              int        `json:"lootTarget,omitempty"`
	LootFilter                                              int        `json:"lootFilter,omitempty"`
	SkipPotions                                             bool       `json:"skipPotions,omitempty"`
	BossMisses                                              [128]uint8 `json:"bossMisses"` // indexed by monster template, value-copied with player snapshots
	int                                                     `json:"excellentMisses,omitempty"`
	Campfire                                                CampfireProgress
	WeeklyAct                                               WeeklyActProgress
	MonthSignin                                             MonthSigninProgress
	SkillBar                                                [4]int
	SkillPresets                                            [3]SkillPreset
	Presets                                                 [3]GearPreset
	Trust                                                   Trust
	Artifact                                                Artifact
	Totems                                                  [3]int
	Heist                                                   Heist
	Dice                                                    Dice
	Quiz                                                    Quiz
	Race                                                    RaceRecord
	Costumes                                                uint64
	Costume                                                 int
	Workshop                                                WorkshopDay
	CraftXP                                                 int
	CraftSpec                                               CraftSpecialization `json:"craftSpec,omitempty"`
	Mining                                                  Mining
	Fishing                                                 Fishing
	ComebackStart                                           int64
	ComebackClaims, GuideDone, GuideClaims                  uint8
	EscortDay                                               string
	EscortUsed, EscortTier, EscortShares                    int
	Treasure                                                Treasure
	Garden                                                  Garden
	CastleWon                                               bool
	SquareBest                                              int
	WheelDay                                                string
	WheelSpins, WheelMisses                                 int
	WheelHistory                                            [5]WheelResult
	FirstClaimed                                            uint64 // G86: stable reward IDs, independent of config order
	SecretWon                                               bool
	SweepDay                                                string
	SweepUsed                                               [3]int // castle, square, party (stable order)
	SevenStart                                              int64  // Unix seconds, per character
	SevenClaims                                             uint64 // goals 0..27, daily bonuses 28..34, finale 35
	SevenGear                                               int
	HasFriend, Socketed                                     bool
	Kills, Bosses, Enhance, Excellent, Wings                int
	Wins, Rank, Trades, Contribution, Clears, Signs, Earned int
	Unlocked                                                uint64
	Title, PendingGems, PointsSpent                         int
}
