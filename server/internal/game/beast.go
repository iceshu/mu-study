package game

import (
	"cmp"
	"fmt"
	"hash/crc32"
	"math/rand"
	"slices"
	"strings"
	"time"

	"mirserver/internal/store"
)

// Names of species are resolved from content only when sending a matchup.
type beastTeam struct {
	account int64
	Name    string `json:"name"`
	Points  int    `json:"points"`
	Mount   int    `json:"mount"`
	Pet     int    `json:"pet"`
	Charge  int    `json:"charge"`
	Strike  int    `json:"strike"`
}

func makeBeast(account int64, name string, m store.Mounts, s store.Sprites) beastTeam {
	e := Entity{mounts: m, sprites: s}
	t := beastTeam{account: account, Name: name, Points: max(0, s.Beast.Points)}
	if c := e.captured(m.ActiveCapture); c != nil && c.Skin >= 1 && c.Skin <= 4 {
		t.Mount = c.Skin
		t.Charge = 20 + min(30, max(0, c.Speed)) + 2*min(6, max(0, c.Defense))
	} else if id := m.Equipped; id >= 1 && id <= 4 && (Mount{ID: id}).owned(&e) {
		t.Mount = id
		t.Charge = 20 + 6*id + 3*e.mountStar(id)
	}
	if id := s.Pets.Active; id >= 1 && id <= 4 && s.Pets.Levels[id-1] > 0 && !e.away(id) {
		t.Pet = id
		t.Strike = 24 + 2*min(50, s.Pets.Levels[id-1])
	}
	return t
}
func (t beastTeam) ready() bool { return t.Mount != 0 && t.Pet != 0 }
func beastLadder(cands []rankCandidate) []beastTeam {
	var rows []beastTeam
	for _, c := range cands {
		if c.Beast.ready() {
			rows = append(rows, c.Beast)
		}
	}
	slices.SortFunc(rows, func(a, b beastTeam) int {
		if a.Points != b.Points {
			return cmp.Compare(b.Points, a.Points)
		}
		return cmp.Compare(a.account, b.account)
	})
	return rows
}

func (w *World) beastMatch(e *Entity) (beastTeam, int, []beastTeam) {
	if w.realm == nil || w.realm.ranks == nil {
		return beastTeam{}, 0, nil
	}
	b := w.realm.ranks
	b.mu.RLock()
	rows, rank := b.beasts, b.beastRanks[e.AccountID]
	b.mu.RUnlock()
	// Rotate among adjacent ranks, using live points for new entrants.
	a := e.sprites.Beast
	pos := rank - 1
	if pos < 0 {
		pos, _ = slices.BinarySearchFunc(rows, a.Points, func(t beastTeam, p int) int { return cmp.Compare(p, t.Points) })
	}
	var pool []beastTeam
	for _, r := range rows[max(0, pos-3):min(len(rows), pos+4)] {
		if r.account != e.AccountID {
			pool = append(pool, r)
		}
	}
	var rival beastTeam
	if len(pool) > 0 {
		rival = pool[a.Serial%len(pool)]
	}
	return rival, rank, rows[:min(3, len(rows))]
}

// Bind the displayed teams and daily reset to the request, not client stats.
func beastTicket(me, rival beastTeam, day string) int {
	return int(crc32.ChecksumIEEE([]byte(fmt.Sprint(me, rival, day))) & 0x7fffffff)
}
func (w *World) beastState(e *Entity, now time.Time) any {
	a, c := e.sprites.Beast, w.content.Beast
	me := makeBeast(e.AccountID, e.Name, e.mounts, e.sprites)
	rival, rank, top := w.beastMatch(e)
	view := func(t beastTeam) any {
		mount, pet := "未装备坐骑", "未跟随宠物"
		if t.Mount > 0 && t.Mount <= len(w.content.Mounts) {
			mount = w.content.Mounts[t.Mount-1].Name
		}
		if t.Pet > 0 && t.Pet <= len(w.content.Pets.Names) {
			pet = w.content.Pets.Names[t.Pet-1]
		}
		return map[string]any{"name": t.Name, "mount": mount, "pet": pet, "charge": t.Charge, "strike": t.Strike, "ready": t.ready(), "points": t.Points}
	}
	return map[string]any{"me": view(me), "rival": view(rival), "rank": rank, "top": top, "ticket": beastTicket(me, rival, dailyDate(now)), "serial": a.Serial, "left": max(0, c.Daily-arenaUsed(a, now)), "daily": c.Daily, "gain": c.Gain, "loss": c.Loss, "gold": c.WinGold, "consolation": c.LossGold, "replay": a.Replay}
}

// Three exchanges, with a synergy bonus for balanced teams. Defender wins ties.
func beastBattle(me, rival beastTeam, seed int64) (bool, string) {
	rng := rand.New(rand.NewSource(seed))
	roll := func(power int) int { return power * (85 + rng.Intn(31)) / 100 }
	combo := func(t beastTeam) int { return t.Charge + t.Strike + min(t.Charge, t.Strike)/2 }
	var log strings.Builder
	diff := 0
	for _, round := range []struct {
		name           string
		attack, defend int
	}{
		{"坐骑冲锋", me.Charge, rival.Charge}, {"宠物追击", me.Strike, rival.Strike}, {"神兽合击", combo(me), combo(rival)},
	} {
		x, y := roll(round.attack), roll(round.defend)
		diff += x - y
		fmt.Fprintf(&log, "%s     我方 %d    对手 %d\n", round.name, x, y)
	}
	return diff > 0, log.String()
}
func (w *World) beastDuel(e *Entity, q spriteRequest, now time.Time) string {
	a, c := &e.sprites.Beast, w.content.Beast
	used := arenaUsed(*a, now)
	if used >= c.Daily {
		return "今日次数已用完"
	}
	me := makeBeast(e.AccountID, e.Name, e.mounts, e.sprites)
	if !me.ready() {
		return "请装备坐骑并让宠物跟随"
	}
	rival, _, _ := w.beastMatch(e)
	day := dailyDate(now)
	if !rival.ready() || q.Level != a.Serial || q.ID != beastTicket(me, rival, day) {
		return "对阵已更新，请重新挑战"
	}
	won, log := beastBattle(me, rival, now.UnixNano())
	result, delta, gold := "战败", -min(a.Points, c.Loss), c.LossGold
	if won {
		result, delta, gold = "胜利", c.Gain, c.WinGold
	}
	a.Day, a.Used = day, used+1
	a.Serial++
	a.Points += delta
	e.Gold += gold
	a.Replay = fmt.Sprintf("%s · 对战 %.8s\n%s积分 %+d    金币 +%d", result, rival.Name, log, delta, gold)
	return ""
}
