package game

import (
	"cmp"
	"fmt"
	"hash/crc32"
	"math/rand"
	"slices"
	"time"

	"mirserver/internal/store"
)

const (
	petFang   = 1
	petShell  = 2
	petSpring = 3
	petDaily  = 5
	bookPrice = 6000
	bookLimit = 99
)

var petBooks = [3]string{"烈牙", "铁甲", "甘泉"}

type petFighter struct {
	account    int64
	Name       string `json:"name"`
	ID         int    `json:"id"`
	Level      int    `json:"level"`
	Generation int    `json:"generation"`
	Skill      int    `json:"skill"`
	Points     int    `json:"points"`
}

func makePetFighter(account int64, name string, s store.Sprites) petFighter {
	p := s.Pets
	i := p.Active - 1
	e := Entity{sprites: s}
	if i < 0 || i >= len(p.Levels) || p.Levels[i] < 1 || e.away(p.Active) {
		return petFighter{}
	}
	return petFighter{account, name, p.Active, p.Levels[i], p.Lineage[i], p.Skills[i], p.Ladder.Points}
}

func petLadder(cands []rankCandidate) ([]petFighter, map[int64]int) {
	rows := []petFighter{}
	for _, c := range cands {
		if c.Pet.ID != 0 {
			rows = append(rows, c.Pet)
		}
	}
	slices.SortFunc(rows, func(a, b petFighter) int {
		if a.Points != b.Points {
			return cmp.Compare(b.Points, a.Points)
		}
		return cmp.Compare(a.account, b.account)
	})
	ranks := make(map[int64]int, len(rows))
	for i, r := range rows {
		ranks[r.account] = i + 1
	}
	return rows, ranks
}

// Snapshots are immutable after publication. Rotate through nearby non-self mirrors.
func (w *World) petMatch(e *Entity) (petFighter, int, []petFighter) {
	if w.realm == nil || w.realm.ranks == nil {
		return petFighter{}, 0, nil
	}
	b := w.realm.ranks
	b.mu.RLock()
	rows, rank := b.pets, b.petRanks[e.AccountID]
	b.mu.RUnlock()
	a := e.sprites.Pets.Ladder
	pos := rank - 1
	if pos < 0 {
		pos, _ = slices.BinarySearchFunc(rows, a.Points, func(r petFighter, p int) int { return cmp.Compare(p, r.Points) })
	}
	var pool []petFighter
	for _, r := range rows[max(0, pos-3):min(len(rows), pos+4)] {
		if r.account != e.AccountID {
			pool = append(pool, r)
		}
	}
	var rival petFighter
	if len(pool) > 0 {
		rival = pool[a.Serial%len(pool)]
	}
	return rival, rank, rows[:min(3, len(rows))]
}

func petTicket(me, rival petFighter, now time.Time) int {
	return int(crc32.ChecksumIEEE([]byte(fmt.Sprint(me, rival, dailyDate(now)))) & 0x7fffffff)
}

func (w *World) petTrainingState(e *Entity, now time.Time) map[string]any {
	me := makePetFighter(e.AccountID, e.Name, e.sprites)
	rival, rank, top := w.petMatch(e)
	return map[string]any{"names": petBooks, "price": bookPrice, "limit": bookLimit, "rival": rival, "rank": rank, "top": top, "ticket": petTicket(me, rival, now), "left": max(0, petDaily-arenaUsed(e.sprites.Pets.Ladder, now))}
}

// Five simultaneous exchanges; spring heals surviving pets after the second.
func petBattle(me, rival petFighter, seed int64) (bool, string) {
	rng := rand.New(rand.NewSource(seed))
	hp := func(t petFighter) int { return 74 + 5*t.Level + 8*t.Generation }
	hit := func(a, b petFighter) int {
		d := 14 + a.Level + 2*a.Generation + rng.Intn(9)
		if a.Skill == petFang {
			d += 4
		}
		if b.Skill == petShell {
			d -= 4
		}
		return d
	}
	x, y := hp(me), hp(rival)
	round := 0
	for round < 5 && x > 0 && y > 0 {
		round++
		x -= hit(rival, me)
		y -= hit(me, rival)
		if round == 2 {
			if x > 0 && me.Skill == petSpring {
				x += 18
			}
			if y > 0 && rival.Skill == petSpring {
				y += 18
			}
		}
	}
	x, y = max(0, x), max(0, y)
	return x > y, fmt.Sprintf("%d轮 · 余血 %d : %d", round, x, y)
}

// All actions run on the sprite transaction copy. Bind the follower and
// revision so retries cannot spend twice or teach a newly switched pet.
func (w *World) petTraining(e *Entity, q spriteRequest, now time.Time) string {
	p := &e.sprites.Pets
	me := makePetFighter(e.AccountID, e.Name, e.sprites)
	if me.ID == 0 || q.ID != me.ID || q.Level != p.Serial || petrified(e, now) {
		return "请确认跟随宠物与最新状态"
	}
	i := me.ID - 1
	switch q.Action {
	case "pet_breed":
		j := q.Fee - 1
		if j < 0 || j >= len(p.Levels) || j == i || e.away(q.Fee) || min(me.Level, p.Levels[j]) < 4 {
			return "需要两只不同且未远征的四级宠物"
		}
		if me.Generation >= 3 || p.Eggs < 1 {
			return "血脉已满或缺少宠物蛋"
		}
		// The offspring succeeds the follower in its species slot, retaining
		// training and inheriting the other parent's skill only if untrained.
		p.Eggs--
		p.Lineage[i]++
		if me.Skill == 0 {
			p.Skills[i] = p.Skills[j]
		}
	case "pet_buy", "pet_learn":
		j := q.Fee - 1
		if j < 0 || j >= len(p.Books) {
			return "未知技能书"
		}
		if q.Action == "pet_buy" {
			if e.Gold < bookPrice || p.Books[j] >= bookLimit {
				return "金币不足或技能书已满"
			}
			e.Gold -= bookPrice
			p.Books[j]++
		} else {
			if p.Books[j] < 1 || me.Skill == q.Fee {
				return "缺少技能书或已经学会"
			}
			p.Books[j]--
			p.Skills[i] = q.Fee
		}
	case "pet_duel":
		a := &p.Ladder
		used := arenaUsed(*a, now)
		if used >= petDaily {
			return "今日挑战已用完"
		}
		rival, _, _ := w.petMatch(e)
		if rival.ID == 0 || q.Fee != petTicket(me, rival, now) {
			return "对手已更新，请刷新"
		}
		win, log := petBattle(me, rival, now.UnixNano())
		delta, result := -min(a.Points, 8), "败"
		if win {
			delta, result = 24, "胜"
			j := w.rollIntn(len(p.Books))
			if p.Books[j] < bookLimit {
				p.Books[j]++
				result += " · " + petBooks[j] + "书 +1"
			} else {
				result += " · 书已满"
			}
		}
		a.Points += delta
		a.Serial++
		a.Day, a.Used = dailyDate(now), used+1
		a.Replay = fmt.Sprintf("对 %.8s %s · %s · 积分 %+d", rival.Name, result, log, delta)
	default:
		return "无效操作"
	}
	p.Serial++
	return ""
}
