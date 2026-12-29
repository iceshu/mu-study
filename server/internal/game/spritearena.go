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

type SpriteArenaConfig struct {
	Daily    int
	Gain     int
	Loss     int
	WinGold  int `yaml:"win_gold"`
	LossGold int `yaml:"loss_gold"`
}

func (c *Content) loadSpriteArena(path string) error {
	a := &c.SpriteArena
	if err := readYAML(path, a); err != nil {
		return err
	}
	if a.Daily < 1 || a.Daily > 20 || a.Gain < 1 || a.Gain > 100 || a.Loss < 0 || a.Loss > a.Gain || a.WinGold < 1 || a.WinGold > 100000 || a.LossGold < 0 || a.LossGold > a.WinGold {
		return fmt.Errorf("spritearena.yaml: invalid entries, points or gold")
	}
	return nil
}

type spriteMirror struct {
	account int64
	Name    string `json:"name"`
	ID      int    `json:"id"`
	Level   int    `json:"level"`
	Stage   int    `json:"stage"`
	Quality int    `json:"quality"`
	Points  int    `json:"points"`
}

func makeMirror(account int64, name string, s store.Sprites) spriteMirror {
	i := s.Active - 1
	if i < 0 || i >= len(s.Levels) || s.Levels[i] < 1 || s.Levels[i] > spriteCap {
		return spriteMirror{}
	}
	return spriteMirror{account, name, s.Active, s.Levels[i], s.Stages[i], max(1, s.Quality[i]), s.Arena.Points}
}

func spriteLadder(cands []rankCandidate) []spriteMirror {
	var rows []spriteMirror
	for _, c := range cands {
		if c.Mirror.ID != 0 {
			rows = append(rows, c.Mirror)
		}
	}
	slices.SortFunc(rows, func(a, b spriteMirror) int {
		if a.Points != b.Points {
			return cmp.Compare(b.Points, a.Points)
		}
		return cmp.Compare(a.account, b.account)
	})
	return rows
}

// The rank worker replaces the entire immutable snapshot every five minutes.
// Rotate through nearby ranks without allowing clients to pick easy opponents.
func (w *World) spriteMatch(e *Entity) (spriteMirror, int, []spriteMirror) {
	if w.realm == nil || w.realm.ranks == nil {
		return spriteMirror{}, 0, nil
	}
	b := w.realm.ranks
	b.mu.RLock()
	rows := b.mirrors
	rank := b.mirrorRanks[e.AccountID]
	b.mu.RUnlock()
	a := e.sprites.Arena
	pos, _ := slices.BinarySearchFunc(rows, a.Points, func(m spriteMirror, p int) int { return cmp.Compare(p, m.Points) })
	var rivals []spriteMirror
	for _, m := range rows[max(0, pos-3):min(len(rows), pos+4)] {
		if m.account != e.AccountID {
			rivals = append(rivals, m)
		}
	}
	var rival spriteMirror
	if len(rivals) > 0 {
		rival = rivals[a.Serial%len(rivals)]
	}
	return rival, rank, rows[:min(3, len(rows))]
}

// Echo check for stale panels, not an authorization token.
func (m spriteMirror) ticket() int {
	return int(crc32.ChecksumIEEE([]byte(fmt.Sprint(m))) & 0x7fffffff)
}
func (m spriteMirror) power() int { return 12 + 2*m.Level + 4*m.Stage + 3*(m.Quality-1) }

// Five simultaneous exchanges. The AI guards after losing an exchange,
// then counters on the next attack. A tie goes to the defending mirror.
func spriteBattle(me, enemy spriteMirror, seed int64) (bool, string) {
	rng := rand.New(rand.NewSource(seed))
	var log strings.Builder
	mine, theirs := 0, 0
	guard, counter := false, false
	for round := 1; round <= 5; round++ {
		hit := me.power() * (85 + rng.Intn(31)) / 100
		taken := enemy.power() * (85 + rng.Intn(31)) / 100
		move := "突袭"
		if guard {
			move = "格挡"
			hit = hit * 2 / 3
			taken = taken * 2 / 3
		} else if counter {
			move = "反击"
			taken = taken * 5 / 4
		}
		counter, guard = guard, !guard && !counter && hit > taken
		mine += hit
		theirs += taken
		fmt.Fprintf(&log, "%02d   镜像%s    造成 %d    承受 %d\n", round, move, hit, taken)
	}
	return mine > theirs, log.String()
}

func arenaUsed(a store.SpriteArena, now time.Time) int {
	if a.Day != dailyDate(now) {
		return 0
	}
	return a.Used
}

func (w *World) spriteArenaState(e *Entity, now time.Time) any {
	a, c := e.sprites.Arena, w.content.SpriteArena
	rival, rank, top := w.spriteMatch(e)
	return map[string]any{
		"rival": rival, "ticket": rival.ticket(), "serial": a.Serial,
		"points": a.Points, "rank": rank, "top": top,
		"left": max(0, c.Daily-arenaUsed(a, now)), "daily": c.Daily, "replay": a.Replay,
		"gold": c.WinGold, "gain": c.Gain, "loss": c.Loss, "consolation": c.LossGold,
	}
}

// Called on the staged player copy; spriteAction commits all changes together.
func (w *World) spriteDuel(e *Entity, q spriteRequest, now time.Time) string {
	a, c := &e.sprites.Arena, w.content.SpriteArena
	used := arenaUsed(*a, now)
	if used >= c.Daily {
		return "今日次数已用完"
	}
	me := makeMirror(e.AccountID, e.Name, e.sprites)
	if me.ID == 0 {
		return "请先激活精灵"
	}
	rival, _, _ := w.spriteMatch(e)
	if rival.ID == 0 || q.ID != rival.ticket() || q.Level != a.Serial {
		return "对手或场次已更新"
	}
	won, log := spriteBattle(me, rival, e.AccountID*7919+rival.account*31+int64(a.Serial))
	result, points, gold := "战败", -min(c.Loss, a.Points), c.LossGold
	if won {
		result, points, gold = "胜利", c.Gain, c.WinGold
	}
	a.Day = dailyDate(now)
	a.Used = used + 1
	a.Serial++
	a.Points += points
	e.Gold += gold
	a.Replay = fmt.Sprintf("%s · 对战 %.10s\n%s积分 %+d    金币 +%d", result, rival.Name, log, points, gold)
	return ""
}
