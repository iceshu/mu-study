package game

import (
	"context"
	"slices"
	"strings"
	"sync"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

const (
	rankBoardLimit    = 50
	rankSnapshotEvery = 5 * time.Minute
)

// rankCandidate is one character considered for the level board. AccountID
// dedupes online overlays against the persisted row.
type rankCandidate struct {
	Pet       petFighter
	Beast     beastTeam
	Mirror    spriteMirror
	Rebirth   int
	RaceMS    int
	Quiz      store.Quiz
	Streak    int
	Fish      int
	Best      int
	Power     int
	AccountID int64
	Name      string
	Level     int
	Exp       int
	Class     int
}

// rankBoard holds the latest level-board snapshot. The snapshot is read-only
// for clients; refreshing never writes player_data.
type rankBoard struct {
	mu          sync.RWMutex
	updated     time.Time
	entries     []proto.RankEntry
	pets        []petFighter
	petRanks    map[int64]int
	beasts      []beastTeam
	beastRanks  map[int64]int
	mirrors     []spriteMirror
	mirrorRanks map[int64]int
	arena       []proto.RankEntry
	fiveTitles  map[int64]string
	fiveMonth   string
	race        []raceEntry
	quizWeek    string
	quiz        []proto.RankEntry
	streak      []proto.RankEntry
	fish        []proto.RankEntry
	tower       []proto.RankEntry
	hall        []proto.HallWeek
	titles      map[int64]string

	stop     chan struct{}
	stopOnce sync.Once
	done     chan struct{}
}

func newRankBoard() *rankBoard {
	return &rankBoard{
		entries: []proto.RankEntry{},
		stop:    make(chan struct{}),
		done:    make(chan struct{}),
	}
}

// buildLevelBoard sorts by rebirth↓, level↓, exp↓, name↑ and assigns competition ranks
// (ties on rebirth+level+exp share a rank; the next distinct score skips). At most
// limit rows are returned.
func buildLevelBoard(cands []rankCandidate, limit int) []proto.RankEntry {
	if limit <= 0 {
		return []proto.RankEntry{}
	}
	sorted := slices.Clone(cands)
	slices.SortStableFunc(sorted, compareLevel)
	return levelEntries(sorted, limit)
}

func compareLevel(a, b rankCandidate) int {
	if a.Rebirth != b.Rebirth {
		return b.Rebirth - a.Rebirth
	}
	if a.Level != b.Level {
		return b.Level - a.Level
	}
	if a.Exp != b.Exp {
		return b.Exp - a.Exp
	}
	if a.Name != b.Name {
		if a.Name < b.Name {
			return -1
		}
		return 1
	}
	if a.AccountID < b.AccountID {
		return -1
	}
	if a.AccountID > b.AccountID {
		return 1
	}
	return 0
}

func levelEntries(sorted []rankCandidate, limit int) []proto.RankEntry {
	if len(sorted) > limit {
		sorted = sorted[:limit]
	}
	out := make([]proto.RankEntry, 0, len(sorted))
	for i, c := range sorted {
		rank := i + 1
		if i > 0 {
			prev := sorted[i-1]
			if c.Rebirth == prev.Rebirth && c.Level == prev.Level && c.Exp == prev.Exp {
				rank = out[i-1].Rank
			}
		}
		out = append(out, proto.RankEntry{
			Rank:    rank,
			Name:    c.Name,
			Level:   c.Level,
			Rebirth: c.Rebirth,
			Exp:     c.Exp,
			Class:   c.Class,
			Power:   c.Power,
		})
	}
	return out
}

func buildTowerBoard(cands []rankCandidate) []proto.RankEntry {
	sorted := slices.Clone(cands)
	slices.SortFunc(sorted, func(a, b rankCandidate) int {
		if a.Best != b.Best {
			return b.Best - a.Best
		}
		return strings.Compare(a.Name, b.Name)
	})
	var rows []proto.RankEntry
	for i, c := range sorted {
		if i >= rankBoardLimit || c.Best <= 0 {
			break
		}
		rank := i + 1
		if i > 0 && rows[i-1].Best == c.Best {
			rank = rows[i-1].Rank
		}
		rows = append(rows, proto.RankEntry{Rank: rank, Name: c.Name, Best: c.Best, Rebirth: c.Rebirth, Level: c.Level, Class: c.Class, Power: c.Power})
	}
	return rows
}

func candidatesFromPlayers(rows []store.PlayerData) []rankCandidate {
	out := make([]rankCandidate, 0, len(rows))
	for _, p := range rows {
		if p.AccountID == 0 || p.Name == "" {
			continue
		}
		out = append(out, rankCandidate{
			Pet:       makePetFighter(p.AccountID, p.Name, p.Sprites),
			Beast:     makeBeast(p.AccountID, p.Name, p.Mounts, p.Sprites),
			Mirror:    makeMirror(p.AccountID, p.Name, p.Sprites),
			AccountID: p.AccountID,
			Name:      p.Name,
			Level:     p.Level,
			Rebirth:   p.Rebirth,
			Exp:       p.Exp,
			Class:     p.Class,
			RaceMS:    p.Achievements.Race.BestMS,
			Quiz:      p.Achievements.Quiz,
			Streak:    p.Streak.Best,
			Fish:      slices.Max(p.Achievements.Fishing.Best[:]),
			Best:      p.Tower.Best,
			Power:     p.Power,
		})
	}
	return out
}

// mergeOnline overlays live in-memory level/exp/class/name onto the persisted
// set without writing anything back. Online rows win for the same AccountID.
func mergeOnline(base []rankCandidate, online []rankCandidate) []rankCandidate {
	byID := make(map[int64]rankCandidate, len(base)+len(online))
	for _, c := range base {
		byID[c.AccountID] = c
	}
	for _, c := range online {
		if c.AccountID == 0 || c.Name == "" {
			continue
		}
		byID[c.AccountID] = c
	}
	out := make([]rankCandidate, 0, len(byID))
	for _, c := range byID {
		out = append(out, c)
	}
	return out
}

func (r *Realm) startRankBoard() {
	if r == nil {
		return
	}
	r.ranks = newRankBoard()
	r.refreshRankSnapshot()
	go r.ranks.loop(r)
}

func (b *rankBoard) loop(r *Realm) {
	defer close(b.done)
	for {
		now := time.Now()
		t := time.NewTimer(min(rankSnapshotEvery, hallMonday(now).AddDate(0, 0, 7).Sub(now)))
		select {
		case <-b.stop:
			t.Stop()
			return
		case <-t.C:
			r.refreshRankSnapshot()
		}
	}
}

func (b *rankBoard) stopBoard() {
	if b == nil {
		return
	}
	b.stopOnce.Do(func() { close(b.stop) })
	<-b.done
}

// refreshRankSnapshot rebuilds the cached top-50 from player_data, overlaying
// online memory state. Only complete reads qualify for weekly settlement.
func (r *Realm) refreshRankSnapshot() {
	if r == nil || r.ranks == nil {
		return
	}
	var base []rankCandidate
	complete := false
	if r.players != nil {
		rows, err := r.players.ListPlayers(context.Background())
		if err == nil {
			base = candidatesFromPlayers(rows)
			complete = true
		}
	}
	online, liveOK := r.onlineRankCandidates()
	cands := mergeOnline(base, online)
	entries := buildLevelBoard(cands, rankBoardLimit)
	tower := buildTowerBoard(cands)
	now := time.Now()
	r.settleWeekly(now)
	r.settleFish(now)
	r.settleSeasonBoss(now)
	r.settleRush(now)
	r.settleDungeonSpeed(now)
	r.settleFashion(now)
	r.settleRaceSeason(now)
	r.settleTowerSeason(now)
	r.settleFishSeason(now)
	r.settleMineSeason(now)
	r.settleCraftSeason(now)
	r.settleFarmSeason(now)
	r.settleEscortSeason(now)
	r.settleTreasureSeason(now)
	r.settleDuelSeason(now)
	r.settleVaultSeason(now)
	r.settleWheelSeason(now)
	r.settleQuizSeason(now)
	r.settleDiceSeason(now)
	r.settleSpriteSeason(now)
	r.settleBeastSeason(now)
	r.settleExpeditionSeason(now)
	r.settleChainSeason(now)
	r.settleTrustSeason(now)
	r.settleFashionSeason(now)
	r.settleWallSeason(now)
	r.settlePacketSeason(now)
	r.settleSiegeSeason(now)
	r.settleWarSeason(now)
	r.settleRaidSeason(now)
	r.settleTrialSeason(now)
	r.settleRealmSeason(now)
	r.settleBountySeason(now)
	r.settleCaravanSeason(now)
	r.settleMarketSeason(now)
	r.settleArenaSeason(now)
	r.settleGuildSeason(now)
	arena := r.arenaBoard(now)
	var fiveTitles map[int64]string
	if db, ok := r.players.(*store.SQLiteStore); ok {
		var err error
		fiveTitles, err = db.FiveTitles(ladderSeason(now))
		if err != nil {
			r.log.Error("five titles", "err", err)
		}
	}
	scores := slices.Clone(cands)
	for i := range scores {
		scores[i].Best = scores[i].Fish
	}
	fish := buildTowerBoard(scores)
	for i := range scores {
		scores[i].Best = scores[i].Streak
	}
	streak := buildTowerBoard(scores)
	week := hallMonday(now).Format(time.DateOnly)
	quiz := quizBoard(cands, week)
	race := raceBoard(cands)
	pets, petRanks := petLadder(cands)
	beasts := beastLadder(cands)
	beastRanks := make(map[int64]int, len(beasts))
	for i, t := range beasts {
		beastRanks[t.account] = i + 1
	}
	mirrors := spriteLadder(cands)
	positions := make(map[int64]int, len(mirrors))
	for i, m := range mirrors {
		positions[m.account] = i + 1
	}
	r.ranks.mu.Lock()
	if complete && liveOK {
		r.ranks.pets, r.ranks.petRanks = pets, petRanks
		r.ranks.beasts, r.ranks.beastRanks = beasts, beastRanks
		r.ranks.mirrors = mirrors
		r.ranks.mirrorRanks = positions
	}
	r.ranks.quizWeek, r.ranks.quiz = week, quiz
	r.ranks.race = race
	r.ranks.streak = streak[:min(len(streak), 5)]
	r.ranks.fish = fish[:min(len(fish), 5)]
	r.ranks.arena = arena
	if fiveTitles != nil {
		r.ranks.fiveTitles, r.ranks.fiveMonth = fiveTitles, ladderSeason(now)
	}
	r.ranks.entries = entries
	r.ranks.tower = tower
	r.ranks.updated = now
	r.ranks.mu.Unlock()
	if complete && liveOK {
		if err := r.refreshHall(now, cands); err != nil {
			r.log.Error("hall settlement", "err", err)
		}
	}
}

func (r *Realm) onlineRankCandidates() ([]rankCandidate, bool) {
	worlds := r.allWorlds()
	type batch struct{ rows []rankCandidate }
	ch := make(chan batch, len(worlds))
	for _, w := range worlds {
		w.post(func(w *World) {
			rows := make([]rankCandidate, 0)
			for _, e := range w.playerEntities() {
				if e == nil || e.AccountID == 0 || e.Name == "" {
					continue
				}
				rows = append(rows, rankCandidate{
					Pet:       makePetFighter(e.AccountID, e.Name, e.sprites),
					Beast:     makeBeast(e.AccountID, e.Name, e.mounts, e.sprites),
					Mirror:    makeMirror(e.AccountID, e.Name, e.sprites),
					AccountID: e.AccountID,
					Name:      e.Name,
					Level:     e.Level,
					Rebirth:   e.Rebirth,
					Exp:       e.Exp,
					Class:     e.Class,
					RaceMS:    e.ach.Race.BestMS,
					Quiz:      e.ach.Quiz,
					Streak:    e.streak.Best,
					Fish:      slices.Max(e.ach.Fishing.Best[:]),
					Best:      e.tower.Best,
					Power:     w.combatPower(e),
				})
			}
			ch <- batch{rows: rows}
		})
	}
	out := []rankCandidate{}
	timeout := time.After(2 * time.Second)
	for range worlds {
		select {
		case b := <-ch:
			out = append(out, b.rows...)
		case <-timeout:
			return out, false
		}
	}
	return out, true
}

func (r *Realm) rankResult() proto.RankResult {
	if r == nil || r.ranks == nil {
		return proto.RankResult{OK: true, Entries: []proto.RankEntry{}}
	}
	var gold int
	if c := r.currentContent(); c != nil && c.Hall.History > 0 {
		gold = c.Hall.Gold
	}
	r.ranks.mu.RLock()
	defer r.ranks.mu.RUnlock()
	entries := slices.Clone(r.ranks.entries)
	if entries == nil {
		entries = []proto.RankEntry{}
	}
	var updated int64
	if !r.ranks.updated.IsZero() {
		updated = r.ranks.updated.UnixMilli()
	}
	return proto.RankResult{OK: true, Msg: msgOK, ServerNow: time.Now().Unix(), HallGold: gold, Updated: updated, Hall: r.ranks.hall, Entries: entries, Arena: slices.Clone(r.ranks.arena), Tower: slices.Clone(r.ranks.tower)}
}

func (w *World) onRankQuery(sess *net.Session, f proto.Frame) {
	seq := f.Seq
	w.post(func(w *World) {
		e := w.playerOf(sess)
		if e == nil {
			_ = sess.Send(proto.CmdS2CRankResult, seq, proto.RankResult{Msg: msgNotInGame, Entries: []proto.RankEntry{}})
			return
		}
		if w.realm == nil {
			_ = sess.Send(proto.CmdS2CRankResult, seq, proto.RankResult{OK: true, Msg: msgOK, Entries: []proto.RankEntry{}})
			return
		}
		// Serve the cached snapshot; a cold board refreshes once on demand.
		if w.realm.ranks != nil {
			w.realm.ranks.mu.RLock()
			cold := w.realm.ranks.updated.IsZero()
			w.realm.ranks.mu.RUnlock()
			if cold {
				w.realm.refreshRankSnapshot()
			}
		}
		_ = sess.Send(proto.CmdS2CRankResult, seq, w.realm.rankResult())
	})
}
