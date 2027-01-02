package game

import (
	"mirserver/internal/proto"
	"sort"
	"time"
)

// Reads never enter the instance or expose mutable entities, account IDs or gear.
func (r *Realm) arenaBroadcasts(id int64) []proto.ArenaLive {
	out := []proto.ArenaLive{}
	if id != 0 {
		if v, ok := r.arenaLive.Load(id); ok {
			out = append(out, v.(proto.ArenaLive))
		}
		return out
	}
	r.arenaLive.Range(func(_, v any) bool { out = append(out, v.(proto.ArenaLive)); return true })
	sort.Slice(out, func(i, j int) bool { return out[i].ID > out[j].ID })
	return out[:min(20, len(out))]
}

func (w *World) publishArena(now time.Time, result string) {
	r := w.duel
	p, b := r.player, r.bot
	v := proto.ArenaLive{ID: b.ID, Names: [2]string{p.Name, b.Name}, Classes: [2]int{p.Class, b.Class}, HP: [2]int{p.HP, b.HP}, MaxHP: [2]int{p.MaxHP, b.MaxHP}, Score: r.score, Seconds: max(0, int((r.deadline.Sub(now)+time.Second-1)/time.Second)), Result: result}
	if now.Before(r.ready) {
		v.Result = "准备"
		v.Seconds = int((r.ready.Sub(now) + time.Second - 1) / time.Second)
	}
	if v == r.last {
		return
	}
	r.last = v
	w.realm.arenaLive.Store(v.ID, v)
	if result == "" {
		w.send(p, proto.CmdS2CArenaState, 0, proto.ArenaState{Active: true, Msg: b.Name, Live: &v})
	}
}

// A knockout or timeout decides one point; only the series pays out.
func (w *World) arenaPoint(win bool, now time.Time) {
	r := w.duel
	if !r.exit.IsZero() || !r.ready.IsZero() {
		return
	}
	side := 1
	if win {
		side = 0
	}
	r.score[side]++
	if r.score[side] == 2 {
		w.finishArena(win, now)
		return
	}
	r.ready = now.Add(3 * time.Second)
	r.deadline = r.ready.Add(time.Duration(w.content.Arena.Seconds) * time.Second)
	for i, e := range []*Entity{r.player, r.bot} {
		clearCombatStatus(e)
		e.Invulnerable = true
		e.HP, e.MP = e.MaxHP, e.MaxMP
		e.Path, e.PathIdx, e.frac = nil, 0, 0
		e.DashUntil, e.LastAttack = time.Time{}, time.Time{}
		clear(e.SkillCD)
		w.relocate(e, 20, 7+5*i)
	}
	p := r.player
	w.send(p, proto.CmdS2CAttrSync, 0, w.attrSyncOf(p))
	w.send(p, proto.CmdS2CAOIspawn, 0, proto.AOISpawn{Entities: w.snapshots([]int64{p.ID, r.bot.ID})})
	w.publishArena(now, "")
}
