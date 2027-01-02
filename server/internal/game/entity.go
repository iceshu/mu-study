package game

import (
	"math"
	"time"
	"unicode/utf8"

	gamemap "mirserver/internal/game/map"
	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

const (
	// Base walk speed. The world tick enforces pathLength / walkSpeed(),
	// including the server-selected mount bonus.
	tilePerSec = 8.0

	// moveMinInterval 是平均每条移动请求至少间隔多久；moveBurst 允许网络抖动把几条请求挤在一起到达，
	// 不至于把正常走路的包当成刷屏拒掉（以前硬性拒绝 100ms 内的第二条，客户端就会被拉回一格）。
	// 速度不靠这里限制：advance 按服务端速度走，换路径也不会走得更快。
	moveMinInterval = 100 * time.Millisecond
	moveBurst       = 4
	chatMinInterval = time.Second
	maxChatRunes    = 140
	maxPathPoints   = 64
	firstEntityID   = 10000
)

// Point is an integer tile coordinate.
type Point = gamemap.Point

// walkable is what a path is checked against: plain terrain, or a World,
// whose event blockers (the Blood Castle gate) close extra tiles.
type walkable interface {
	IsWalkable(x, y int) bool
}

// Entity is one player, monster, or npc on a map. Mutations happen only on the world goroutine.
type Entity struct {
	wildSkin       int
	escortRaider   bool
	guardianUntil  time.Time
	PetrifiedUntil time.Time
	NextGaze       time.Time
	aiFleeUntil    time.Time
	bossCast       *bossCast
	bossOwner      int64 // temporary, rewardless summon
	aiSlamUntil    time.Time
	aiSlamReady    time.Time
	ID             int64
	Name           string
	X              int
	Y              int
	Path           []Point
	PathIdx        int
	Speed          float64

	// Kind is "player", "monster", or "npc". Empty means a test double with no combat.
	Kind            string
	TplID           int
	HP              int
	MaxHP           int
	MP              int
	MaxMP           int
	Atk             int
	DmgMin          int
	Def             int
	territoryAttack int
	Matk            int
	Mdef            int
	Level           int
	Exp             int
	// Str, Agi, Vit and Ene are the four MU attributes. FreePoints is unspent.
	Str        int
	Agi        int
	Vit        int
	Ene        int
	FreePoints int
	Rebirth    int
	Dead       bool
	// Invulnerable targets cannot be attacked (an event gate before its phase).
	Invulnerable bool
	frenzied     bool // instance elite or enraged boss

	// ShieldPct is the percent shaved off incoming damage while now is not
	// after ShieldUntil. 35 means the hit is multiplied by 0.65.
	// ShieldSkill is the buff skill id that set it (203 魔法盾), for AttrSync.
	ShieldUntil     time.Time
	ShieldPct       int
	ShieldSkill     int
	followID        int64 // world-local leader entity, never persisted
	nextFollowStart time.Time
	LastCombatAt    time.Time
	LastKillAt      time.Time
	KillStreak      int
	// PoisonDPS is applied once per elapsed second until PoisonUntil.
	// PoisonFrom is the entity credited if the tick kills.
	PoisonUntil time.Time
	PoisonDPS   int
	PoisonFrom  int64
	PoisonSkill int
	poisonMs    int

	// SkillLevel 0 / missing means unlearned (except innate 0/1). Combat still
	// treats a learned missing entry as level 1 via skillLevel(). SkillExp>0
	// also marks a skill learned for legacy rows. Both are per skill id.
	SkillLevel     map[int]int
	SkillExp       map[int]int
	SkillPractice  map[int]int
	Talents        [6]int
	TalentRevision int
	SkillVariants  map[int]int
	ultimateReady  time.Time
	afk            *afkSession
	afkHistory     []proto.AFKReport
	combo          comboChain
	comboBest      int
	streak         store.StreakProgress
	honor          store.HonorProgress
	RuneStock      [4]int
	RuneMasks      map[int]int
	Quests         map[int]*QuestState

	travelReadyMS int64

	// AccountID is the store key. 0 means this player is not persisted.
	AccountID      int64
	warGuild       int64
	Class          int
	Gold           int
	QuickPhrases   [3]string
	HornReadyMS    int64
	BagCapacity    int
	bagConfig      BagConfig
	Inv            [bagSize]Item
	buybacks       []shopReceipt // session only; immutable across staged Entity copies
	lastReceipt    int
	Equip          map[string]Item
	Gear           gearBonus
	lastSave       time.Time
	lastSeen       int64
	merc           store.Mercenary
	mercNext       time.Time
	mounts         store.Mounts
	sprites        store.Sprites
	riding         int
	rideEffort     mountEffort
	race           *raceRun
	hunter         store.HunterProgress
	blackMarket    store.BlackMarketProgress
	bounty         store.BountyProgress
	story          store.StoryProgress
	codex          store.Codex
	cast           fishingCast
	fire           campfireState
	ach            store.Achievements
	sevenSent      sevenProgress
	journeySent    journeyProgress
	pass, passSent store.PassProgress
	arenaUsage     store.TowerProgress
	arenaChoices   [3]int64
	dungeonUsage   store.TowerProgress
	trial          store.AdvanceProgress
	secret         store.SecretProgress
	trialBest      int
	duelWins       int
	duelLosses     int
	challenge      *duelInvite
	duelAfter      time.Time
	lastDuel       *duelReplay
	tower          store.TowerProgress
	chain          store.ChainProgress
	daily          store.DailyProgress
	pendingOffline store.OfflineEarnings
	// dirty marks high-frequency bag changes (pickup/use/equip). tickAutosave
	// persists dirty players every playerDirtySaveEvery instead of playerSaveEvery.
	dirty bool
	// Vault is the account's storage (仓库), opened at a vault NPC.
	Vault                    [vaultSize]Item
	VaultCapacity, VaultGold int
	VaultRevision            int64

	// PKCount is the murderer counter (see pk.go); PKMode lets this player
	// attack other players. pkClock counts online seconds toward the next
	// PKCount decay. defendUntil lists attackers this player may hit back
	// (self-defence) without PK mode and without a PK penalty.
	PKCount     int
	wantedGold  int
	wantedRev   int64
	cargo       map[string]int
	cargoCosts  map[string][]int // immutable FIFO slices, oldest first
	PKMode      bool
	pkClock     float64
	defendUntil map[int64]time.Time

	HomeX      int
	HomeY      int
	rushStart  time.Time
	rushOwner  int64
	SpawnIdx   int // -1 when this entity is not owned by a spawn group
	Roam       int
	AI         aiState
	TargetID   int64
	DashUntil  time.Time
	Facing     Point
	LastAttack time.Time
	NextIdle   time.Time
	ReviveAt   time.Time

	SkillCD map[int]time.Time
	hpAcc   float64
	mpAcc   float64

	sess        *net.Session
	frac        float64
	lastMoveReq time.Time
	moveTokens  float64
	lastChat    time.Time
}

// acceptMove validates and stores a client path.
//
// The client walks ahead of the server: it predicts each step locally and sends
// the next one while the server is still on the previous tile (positions only
// advance on the 100ms world tick). So a new path may continue from where the
// entity is heading, not just where it stands. Anchors, tried in order:
//  1. the end of the remaining queued path -> append, keep the step in progress;
//  2. the tile currently being walked to   -> replace the rest, keep that step;
//  3. the current tile                     -> replace everything, restart.
//
// Travel time is still enforced tile by tile in advance(), so splicing cannot
// make anyone faster. Requests are rate limited by a small token bucket
// (moveBurst tokens, one refilled per moveMinInterval); a rejected request
// does not change the path or the tile.
func (e *Entity) acceptMove(m walkable, path []Point, now time.Time) (bool, string) {
	if petrified(e, now) {
		return false, ""
	}
	if e == nil {
		return false, "not in game"
	}
	if !e.takeMoveToken(now) {
		return false, "move too frequent"
	}
	if len(path) < 1 || len(path) > maxPathPoints {
		return false, "invalid path"
	}
	remaining := []Point(nil)
	if e.PathIdx < len(e.Path) {
		remaining = e.Path[e.PathIdx:]
	}
	if n := len(remaining); n > 0 {
		if spliced, ok := continuePath(m, remaining, path); ok {
			e.setPath(spliced, true)
			return true, "ok"
		}
		if e.frac > 0 {
			if spliced, ok := continuePath(m, remaining[:1], path); ok {
				e.setPath(spliced, true)
				return true, "ok"
			}
		}
	}
	if msg := validateMovePath(m, e.X, e.Y, path); msg != "" {
		return false, msg
	}
	cp := make([]Point, len(path))
	copy(cp, path)
	e.setPath(cp, false)
	return true, "ok"
}

// moveResult snapshots the current fractional step and remaining queue. A
// rejected request never clears the server path, so recovery must rebuild it.
func (e *Entity) moveResult(seq uint32, ok bool, msg string) proto.MoveResult {
	r := proto.MoveResult{OK: ok, Msg: msg, Seq: seq, EntityID: e.ID,
		Tile: &proto.Point{X: e.X, Y: e.Y}, Speed: e.Speed}
	x, y := float64(e.X), float64(e.Y)
	if e.PathIdx < len(e.Path) {
		r.Path = toProtoPath(e.Path[e.PathIdx:])
		next := e.Path[e.PathIdx]
		dx, dy := next.X-e.X, next.Y-e.Y
		cost := math.Hypot(float64(dx), float64(dy))
		if cost > 0 {
			x += float64(dx) * e.frac / cost
			y += float64(dy) * e.frac / cost
		}
	}
	r.Position = &proto.MovePosition{X: x, Y: y}
	return r
}

// takeMoveToken refills one token per moveMinInterval up to moveBurst and spends one.
func (e *Entity) takeMoveToken(now time.Time) bool {
	if e.lastMoveReq.IsZero() {
		e.moveTokens = moveBurst
	} else {
		// Joystick clients submit one tile per request; allow the same
		// jitter margin at mounted speed. advance still caps distance.
		e.moveTokens += float64(now.Sub(e.lastMoveReq)) / float64(moveMinInterval) * (e.walkSpeed() / tilePerSec)
		if e.moveTokens > moveBurst {
			e.moveTokens = moveBurst
		}
	}
	e.lastMoveReq = now
	if e.moveTokens < 1 {
		return false
	}
	e.moveTokens--
	return true
}

// continuePath appends path after head when path starts on, or next to, the last
// point of head. Every new point must be walkable and adjacent to the previous one.
// The result is capped at maxPathPoints from the front of head.
func continuePath(m walkable, head, path []Point) ([]Point, bool) {
	anchor := head[len(head)-1]
	tail := path
	if tail[0] == anchor {
		tail = tail[1:]
	}
	if len(tail) == 0 {
		return nil, false
	}
	if msg := validateMovePath(m, anchor.X, anchor.Y, tail); msg != "" || tail[0] == anchor {
		return nil, false
	}
	out := make([]Point, 0, len(head)+len(tail))
	out = append(out, head...)
	out = append(out, tail...)
	if len(out) > maxPathPoints {
		return nil, false
	}
	return out, true
}

// setPath installs a new path. keepStep keeps the progress of the step in
// flight (the first point of path is the tile currently being walked to).
func (e *Entity) setPath(path []Point, keepStep bool) {
	for _, p := range path {
		if p.X != e.X || p.Y != e.Y {
			e.Facing = Point{X: sign(p.X - e.X), Y: sign(p.Y - e.Y)}
			break
		}
	}
	e.Path = path
	e.PathIdx = 0
	if !keepStep {
		e.frac = 0
	}
	e.Speed = e.walkSpeed()
}

// acceptChat applies the world-chat length and 1 message/second limits.
// Rejected messages do not refresh the rate-limit clock.
func (e *Entity) acceptChat(text string, now time.Time) bool {
	if e == nil {
		return false
	}
	n := utf8.RuneCountInString(text)
	if n == 0 || n > maxChatRunes {
		return false
	}
	if !e.lastChat.IsZero() && now.Sub(e.lastChat) < chatMinInterval {
		return false
	}
	e.lastChat = now
	return true
}

// advance walks along Path at Speed tiles/second. Orthogonal steps cost 1,
// diagonal steps cost sqrt(2), so the geometric length cannot be covered early.
func (e *Entity) advance(dt float64) {
	if e == nil || dt <= 0 || e.Speed <= 0 || e.PathIdx >= len(e.Path) {
		return
	}
	budget := e.Speed * dt
	for guard := 0; budget > 1e-9 && e.PathIdx < len(e.Path) && guard < 512; guard++ {
		tgt := e.Path[e.PathIdx]
		dx := tgt.X - e.X
		dy := tgt.Y - e.Y
		if dx == 0 && dy == 0 {
			e.PathIdx++
			e.frac = 0
			continue
		}
		sx, sy := sign(dx), sign(dy)
		if abs(dx) > 1 || abs(dy) > 1 {
			e.PathIdx = len(e.Path)
			return
		}
		cost := segmentCost(sx, sy)
		remain := cost - e.frac
		if remain < 1e-9 {
			e.X += sx
			e.Y += sy
			e.frac = 0
			continue
		}
		if budget+1e-9 < remain {
			e.frac += budget
			return
		}
		budget -= remain
		e.X += sx
		e.Y += sy
		e.frac = 0
	}
}

func validateMovePath(m walkable, x, y int, path []Point) string {
	if len(path) < 1 || len(path) > maxPathPoints {
		return "invalid path"
	}
	origin := Point{X: x, Y: y}
	if path[0] != origin && !eightAdjacent(origin, path[0]) {
		return "invalid path"
	}
	for i, p := range path {
		if !m.IsWalkable(p.X, p.Y) {
			return "invalid path"
		}
		if i > 0 && !eightAdjacent(path[i-1], p) {
			return "invalid path"
		}
	}
	return ""
}

func eightAdjacent(a, b Point) bool {
	dx := abs(a.X - b.X)
	dy := abs(a.Y - b.Y)
	return dx <= 1 && dy <= 1 && (dx != 0 || dy != 0)
}

func segmentCost(dx, dy int) float64 {
	if dx != 0 && dy != 0 {
		return math.Sqrt2
	}
	return 1
}

func sign(v int) int {
	switch {
	case v > 0:
		return 1
	case v < 0:
		return -1
	default:
		return 0
	}
}

func abs(v int) int {
	if v < 0 {
		return -v
	}
	return v
}

// remainingPath is the not-yet-finished portion, starting at the current tile.
func remainingPath(e *Entity) []Point {
	if e == nil || e.PathIdx >= len(e.Path) {
		return nil
	}
	out := []Point{{X: e.X, Y: e.Y}}
	for _, p := range e.Path[e.PathIdx:] {
		last := out[len(out)-1]
		if p.X == last.X && p.Y == last.Y {
			continue
		}
		out = append(out, p)
	}
	if len(out) < 2 {
		return nil
	}
	return out
}
