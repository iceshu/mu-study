package game

import (
	"fmt"
	"time"
)

type SiegeRules struct {
	Slots   int `json:"slots"`
	Bid     int `json:"bid"`
	Crystal int `json:"crystal"`
	Wave    int `json:"wave"`
	Gold    int `json:"gold"`
	Exp     int `json:"exp"`
}

func LoadSiegeConfig(path string) (GuildWarConfig, error) {
	c, err := LoadGuildWarConfig(path)
	if err != nil {
		return c, err
	}
	if c.Manual || c.Slots < 1 || c.Slots > 32 || c.Bid < 1 || c.Crystal <= c.Hold || c.Wave < 1 || c.Wave > 120 || c.Gold < 1 || c.Gold > 100 || c.Exp < 1 || c.Exp > 100 {
		return c, fmt.Errorf("invalid siege config %s", path)
	}
	return c, nil
}

func (s *warState) qualified(id int64) bool {
	if s.Slots == 0 {
		return true
	}
	for _, b := range s.Bids {
		if b.ID == id {
			return true
		}
	}
	return false
}

// Called only on the Loren loop. Published slices are never mutated.
func (a *guildWar) loadBids() error {
	if a.cfg.Slots == 0 {
		return nil
	}
	bids, err := a.db.SiegeBids(a.start.Unix(), a.cfg.Slots)
	if err != nil {
		return err
	}
	a.bids = bids
	return nil
}

func (a *guildWar) bid(w *World, e *Entity, seq uint32) {
	gid, account, start, id := e.warGuild, e.AccountID, a.view.Load().Start, e.ID
	a.world.post(func(arena *World) {
		msg := "竞标已截止"
		if a.cfg.Slots > 0 && a.start.Unix() == start && time.Now().Before(a.start) {
			if err := a.db.RaiseSiegeBid(start, gid, account, a.cfg.Bid); err != nil {
				msg = err.Error()
			} else {
				msg = "竞标成功"
				if err := a.loadBids(); err != nil {
					arena.log.Error("siege bids", "err", err)
				} else {
					a.publish()
				}
				arena.realm.guilds.pushGuild(gid)
			}
		}
		w.post(func(dst *World) {
			if dst.entities[id] == e {
				dst.sendWar(e, seq, msg)
			}
		})
	})
}

func (a *guildWar) nextWave(now time.Time) time.Time {
	interval := time.Duration(a.cfg.Wave) * time.Second
	return a.start.Add((now.Sub(a.start)/interval + 1) * interval)
}

func (w *World) castleBonus(e *Entity) SiegeRules {
	if e.warGuild != 0 && w.realm != nil && w.realm.war != nil {
		s := w.realm.war.view.Load()
		if s.Lord.ID == e.warGuild {
			return s.SiegeRules
		}
	}
	return SiegeRules{}
}

func (a *guildWar) hasGate(id int64) bool {
	return id != 0 && (a.flags[0].Owner == id || a.flags[2].Owner == id)
}
