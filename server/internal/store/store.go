package store

import (
	"context"
	"errors"

	"mirserver/internal/proto"
)

var (
	// ErrNotFound means the account or the player row is missing.
	ErrNotFound = errors.New("account not found")
	// ErrExists means the username is already registered.
	ErrExists = errors.New("account already exists")
)

// Account is a stored user. PasswordHash is a bcrypt hash, never plaintext.
type Account struct {
	ID           int64
	Username     string
	PasswordHash string
	ClassID      int
}

// InvSlot is one occupied bag cell. Empty cells are not stored.
// Level and Exc are the enhancement level and excellent option codes of an
// equipment piece; Luck is the lucky flag; rows saved before they existed
// load as +0, no options, not lucky.
type InvSlot struct {
	Pity    int           `json:"pity,omitempty"`
	Reforge *ReforgeState `json:"reforge,omitempty"`
	Slot    int           `json:"slot"`
	TplID   int           `json:"tplId"`
	Count   int           `json:"count"`
	Level   int           `json:"level,omitempty"`
	Exc     []string      `json:"exc,omitempty"`
	Luck    bool          `json:"luck,omitempty"`
}

// EquipSlot is one worn item. Slot is the equipment name, not a bag index.
type EquipSlot struct {
	Pity    int           `json:"pity,omitempty"`
	Reforge *ReforgeState `json:"reforge,omitempty"`
	Slot    string        `json:"slot"`
	TplID   int           `json:"tplId"`
	Level   int           `json:"level,omitempty"`
	Exc     []string      `json:"exc,omitempty"`
	Luck    bool          `json:"luck,omitempty"`
}

// ReforgeState is immutable once attached to an item (snapshots share it).
type ReforgeState struct {
	Pity    int      `json:"pity"`
	Lock    string   `json:"lock,omitempty"`
	Pending []string `json:"pending,omitempty"`
}

type SpriteArena struct {
	Day    string `json:"day"`
	Used   int    `json:"used"`
	Points int    `json:"points"`
	Serial int    `json:"serial"`
	Replay string `json:"replay"`
}

type Pets struct {
	Lineage     [4]int      `json:"lineage"`
	Skills      [4]int      `json:"skills"`
	Books       [3]int      `json:"books"`
	Serial      int         `json:"serial"`
	Ladder      SpriteArena `json:"ladder"`
	AutoLoot    bool        `json:"autoLoot"`
	HealReadyAt int64       `json:"healReadyAt"` // Unix milliseconds, shared across followers
	Eggs        int         `json:"eggs"`
	Active      int         `json:"active"`
	Levels      [4]int      `json:"levels"`
}

type Expedition struct {
	Unlocked bool  `json:"unlocked"`
	Agent    int   `json:"agent"` // 1–4 pets, 5 mercenary, 0 idle
	Ready    int64 `json:"ready"`
	Seconds  int   `json:"seconds"`
	Gold     int   `json:"gold"`
	Essence  int   `json:"essence"`
	Serial   int   `json:"serial"`
}

type Sprites struct {
	Expeditions [3]Expedition `json:"expeditions"`
	Pets        Pets          `json:"pets"`
	Arena       SpriteArena   `json:"arena"`
	Beast       SpriteArena   `json:"beast"`
	Stages      [4]int        `json:"stages"`
	Quality     [4]int        `json:"quality"`
	Eggs        int           `json:"eggs"`
	Essence     int           `json:"essence"`
	ReadyAt     int64         `json:"ready_at"`
	Brood       int           `json:"brood"`
	Baby        int           `json:"baby"`
	Grade       int           `json:"grade"`
	Levels      [4]int        `json:"levels"` // zero = locked
	Active      int           `json:"active"`
}

type Capture struct {
	ID      int    `json:"id"`
	Skin    int    `json:"skin"`
	Name    string `json:"name"`
	Speed   int    `json:"speed"`
	Defense int    `json:"defense"`
}

type Mercenary struct {
	Tier    int    `json:"tier"`
	Level   int    `json:"level"`
	XP      int    `json:"xp"`
	Loyalty int    `json:"loyalty"`
	Paid    string `json:"paid"`
	Fallen  bool   `json:"fallen"`
}

type Mounts struct {
	Skins                                     uint64 `json:"skins,omitempty"`
	Dye                                       int    `json:"dye,omitempty"`
	Stable                                    [4]Capture
	ActiveCapture, LastCapture, DailyCaptures int
	CaptureDay                                string
	Stars                                     [4]int
	Failures                                  [4]int
	WingFailures                              int
	Owned                                     uint8
	Equipped                                  int
}

type AdvanceProgress struct {
	Tier  int `json:"tier"`
	Kills int `json:"kills"`
}

type SecretProgress struct {
	Keys int    `json:"keys"`
	Week string `json:"week"`
	Best int    `json:"best"`
}

type TowerProgress struct {
	Spent    int    `json:"spent,omitempty"` // Tower seals earned are derived from lifetime Best.
	Best     int    `json:"best"`
	Keystone int    `json:"keystone,omitempty"` // Mythic keystones reserved for party dungeon depth.
	Day      string `json:"day"`
	Used     int    `json:"used"`
	Swept    bool   `json:"swept"`
}

type ChainProgress struct {
	Date    string `json:"date"`
	Done    int    `json:"done"`
	Count   int    `json:"count"`
	Skipped uint16 `json:"skipped"`
}

// DailyProgress uses stable task slots, not YAML display order. Value-only
// fields keep speculative reward transactions isolated from live state.
type DailyProgress struct {
	Date                         string
	Counts                       [5]int
	Claimed                      [5]bool
	Points                       int
	Chests                       [3]bool
	LastSign                     string
	Streak                       int
	Recover                      int
	FeaturedClear, FeaturedClaim bool
	RushWeek                     string
	RushKills, RushClaims        int
	FreezeUsed                   bool
}

// QuestProgress is one accepted or finished quest. Kills is keyed by monster tpl;
// Counts is keyed by guide objective type (move/attack/…).
type QuestProgress struct {
	Kills  map[int]int    `json:"kills,omitempty"`
	Counts map[string]int `json:"counts,omitempty"`
	Done   bool           `json:"done,omitempty"`
}

// OfflineEarnings banks whole minutes at each absence's original level.
type OfflineEarnings struct {
	Minutes int  `json:"minutes"`
	Exp     int  `json:"exp"`
	Gold    int  `json:"gold"`
	Capped  bool `json:"capped"`
}

type BountySlot struct {
	ID       int  `json:"id"`
	Count    int  `json:"count"`
	Accepted bool `json:"accepted"`
	Claimed  bool `json:"claimed"`
}

type BlackMarketProgress struct {
	Day    int    `json:"day"`
	Bought [3]int `json:"bought"`
}

type HunterProgress struct {
	Week, Kills, Tokens int
	Claimed             [3]bool
	Bought              [3]int
}

type BountyProgress struct {
	Date    string        `json:"date"`
	Refresh int           `json:"refresh"`
	Points  int           `json:"points"`
	Slots   [3]BountySlot `json:"slots"`
}

type StoryProgress struct {
	ScenePaid bool   `json:"scene_paid,omitempty"` // current chapter only
	Second    uint64 `json:"second,omitempty"`     // bit (chapter ID - 1): second option in completed prefix
	Completed int    `json:"completed"`
	Count     int    `json:"count"`
}

type StreakProgress struct {
	Day     string `json:"day"`
	Current int    `json:"current"`
	Best    int    `json:"best"`
}

type HonorProgress struct {
	Balance int         `json:"balance"`
	Earned  int         `json:"earned"`
	Week    int         `json:"week"`
	Bought  map[int]int `json:"bought"`
}

// PlayerData is the persisted character. SQLite stores it as one JSON document.
type PlayerData struct {
	SkillPractice   map[int]int `json:"skillPractice,omitempty"`
	Talents         [6]int      `json:"talents"`
	TalentRevision  int         `json:"talentRevision,omitempty"`
	SkillVariants   map[int]int `json:"skillVariants,omitempty"`
	UltimateReadyMS int64       `json:"ultimateReadyMs,omitempty"`
	TravelReadyMS   int64       `json:"travelReadyMs,omitempty"`

	QuickPhrases [3]string             `json:"quickPhrases"`
	BlackMarket  BlackMarketProgress   `json:"blackmarket"`
	Hunter       HunterProgress        `json:"hunter"`
	Bounty       BountyProgress        `json:"bounty"`
	Story        StoryProgress         `json:"story"`
	Codex        Codex                 `json:"codex"`
	Sprites      Sprites               `json:"sprites"`
	Merc         Mercenary             `json:"merc"`
	Mounts       Mounts                `json:"mounts"`
	Pass         PassProgress          `json:"pass"`
	Achievements Achievements          `json:"achievements"`
	Power        int                   `json:"power,omitempty"` // last saved rank display only; never restore into combat stats
	LastSeen     int64                 `json:"-"`               // Unix seconds in player_data.last_seen; zero before first G2 save.
	Pending      OfflineEarnings       `json:"offline"`
	HornReadyMS  int64                 `json:"hornReadyMs,omitempty"`
	BagCapacity  int                   `json:"bagCapacity,omitempty"`
	AccountID    int64                 `json:"accountId"`
	Name         string                `json:"name"`
	Class        int                   `json:"class"`
	Level        int                   `json:"level"`
	Exp          int                   `json:"exp"`
	Str          int                   `json:"str"`
	Agi          int                   `json:"agi"`
	Vit          int                   `json:"vit"`
	Ene          int                   `json:"ene"`
	Rebirth      int                   `json:"rebirth"`
	FreePoints   int                   `json:"freePoints"`
	HP           int                   `json:"hp"`
	MP           int                   `json:"mp"`
	Gold         int                   `json:"gold"`
	X            int                   `json:"x"`
	Y            int                   `json:"y"`
	MapID        string                `json:"mapId"`
	Inventory    []InvSlot             `json:"inventory"`
	Equipment    []EquipSlot           `json:"equipment"`
	SkillLevels  map[int]int           `json:"skillLevels,omitempty"`
	AFKHistory   []proto.AFKReport     `json:"afkHistory,omitempty"`
	ComboBest    int                   `json:"comboBest,omitempty"`
	Streak       StreakProgress        `json:"streak"`
	Honor        HonorProgress         `json:"honor"`
	RuneStock    [4]int                `json:"runeStock"`
	RuneMasks    map[int]int           `json:"runeMasks,omitempty"`
	SkillExp     map[int]int           `json:"skillExp,omitempty"`
	Arena        TowerProgress         `json:"arena"`
	Dungeon      TowerProgress         `json:"partyDungeon"`
	Advance      AdvanceProgress       `json:"advance"`
	Secret       SecretProgress        `json:"secret"`
	TrialBest    int                   `json:"trialBest,omitempty"`
	DuelWins     int                   `json:"duelWins,omitempty"`
	DuelLosses   int                   `json:"duelLosses,omitempty"`
	Tower        TowerProgress         `json:"tower"`
	Chain        ChainProgress         `json:"chain"`
	Daily        DailyProgress         `json:"daily"`
	Quests       map[int]QuestProgress `json:"quests,omitempty"`
	// PKCount is the murderer counter: each kill of an innocent player adds 1,
	// online time takes it back down.
	PKCount    int              `json:"pkCount,omitempty"`
	WantedGold int              `json:"wantedGold,omitempty"`
	WantedRev  int64            `json:"wantedRev,omitempty"`
	Cargo      map[string]int   `json:"cargo,omitempty"`
	CargoCosts map[string][]int `json:"cargoCosts,omitempty"`
	// Vault is the account's storage at the vault keeper (仓库), occupied slots only.
	// SQLite hydrates these separately; ordinary character saves must never replace account storage.
	Vault         []InvSlot `json:"-"`
	VaultCapacity int       `json:"-"`
	VaultGold     int       `json:"-"`
	VaultRevision int64     `json:"-"`
}

// AccountStore persists accounts and player rows.
// Implementations must not log passwordHash.
type AccountStore interface {
	Create(ctx context.Context, username, passwordHash string, classID int) (Account, error)
	GetByUsername(ctx context.Context, username string) (Account, error)
	SavePlayer(ctx context.Context, data PlayerData) error
	LoadPlayer(ctx context.Context, accountID int64) (PlayerData, error)
	// ListPlayers returns every persisted character (read-only copies).
	// Used by the level board snapshot; it must not mutate stored rows.
	ListPlayers(ctx context.Context) ([]PlayerData, error)
}
