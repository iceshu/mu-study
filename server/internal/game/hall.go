package game

import (
	"cmp"
	"encoding/json"
	"fmt"
	"os"
	"slices"
	"strings"
	"time"

	"mirserver/internal/proto"
	"mirserver/internal/store"
)

type HallConfig struct {
	Gold        int  `yaml:"gold"`
	History     int  `yaml:"history"`
	RewardFirst bool `yaml:"reward_first"`
}

func (c *Content) loadHall(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	if err := readYAML(path, &c.Hall); err != nil {
		return err
	}
	if c.Hall.Gold < 1 || c.Hall.Gold > 10000000 || c.Hall.History < 2 || c.Hall.History > 26 {
		return fmt.Errorf("hall.yaml: invalid gold or history")
	}
	return nil
}
func hallMonday(now time.Time) time.Time {
	t := now.In(shanghai)
	return time.Date(t.Year(), t.Month(), t.Day()-(int(t.Weekday())+6)%7, 0, 0, 0, 0, shanghai)
}

// IDs are character keys, stored only in SQLite, never in RankResult.
type hallRecord struct {
	proto.HallWeek
	Titles map[int64]string
}

func pickHall(start time.Time, baseline bool, gold int, players []rankCandidate, arena store.ArenaRow, g store.Guild) (hallRecord, []store.MailDraft) {
	rec := hallRecord{HallWeek: proto.HallWeek{Week: start.Format(time.DateOnly), Baseline: baseline, Until: start.AddDate(0, 0, 7).Unix(), Champions: []proto.HallChampion{}}, Titles: map[int64]string{}}
	var mails []store.MailDraft
	add := func(board, name, score, title string, id int64) {
		if id == 0 || name == "" {
			return
		}
		rec.Champions = append(rec.Champions, proto.HallChampion{Board: board, Name: name, Score: score, Title: title})
		if baseline {
			return
		}
		if rec.Titles[id] != "" {
			rec.Titles[id] += " · "
		}
		rec.Titles[id] += title
		mails = append(mails, store.MailDraft{AccountID: id, Sender: "名人堂", Title: "周冠军 · " + title, Body: rec.Week + " 荣登名人堂，称号有效至下周一零点。", Attachments: []store.MailAttachment{{Gold: gold}}})
	}
	var tower rankCandidate
	if len(players) > 0 {
		l := slices.MinFunc(players, compareLevel)
		add("等级", l.Name, fmt.Sprintf("%d 转 · Lv.%d", l.Rebirth, l.Level), "巅峰王者", l.AccountID)
		best := func(value func(rankCandidate) int) rankCandidate {
			return slices.MinFunc(players, func(a, b rankCandidate) int {
				return cmp.Or(cmp.Compare(value(b), value(a)), strings.Compare(a.Name, b.Name), cmp.Compare(a.AccountID, b.AccountID))
			})
		}
		p := best(func(c rankCandidate) int { return c.Power })
		if p.Power > 0 {
			add("战力", p.Name, fmt.Sprintf("%d 战力", p.Power), "无双战神", p.AccountID)
		}
		tower = best(func(c rankCandidate) int { return c.Best })
	}
	add("竞技场", arena.Defense.Name, fmt.Sprintf("%d 分", arena.Points), "竞技之王", arena.ID)
	if tower.Best > 0 {
		add("万魔塔", tower.Name, fmt.Sprintf("第 %d 层", tower.Best), "通天霸主", tower.AccountID)
	}
	add("战盟", g.Name, fmt.Sprintf("%d 盟经验", g.Exp), "荣耀盟主", g.LeaderAccountID)
	return rec, mails
}

func (b *rankBoard) hallTitle(id int64, now time.Time) string {
	if b == nil {
		return ""
	}
	b.mu.RLock()
	defer b.mu.RUnlock()
	if len(b.hall) == 0 || now.Unix() >= b.hall[0].Until {
		return ""
	}
	return b.titles[id]
}

func (r *Realm) refreshHall(now time.Time, players []rankCandidate) error {
	db, ok := r.players.(*store.SQLiteStore)
	c := r.currentContent()
	if !ok || c == nil || c.Hall.History == 0 {
		return nil
	}
	start := hallMonday(now)
	key := start.Format(time.DateOnly)
	b := r.ranks
	b.mu.RLock()
	current := len(b.hall) > 0 && b.hall[0].Week == key
	b.mu.RUnlock()
	if current {
		return nil
	}
	raw, err := db.HallHistory(c.Hall.History)
	if err != nil {
		return err
	}
	var last hallRecord
	if len(raw) > 0 {
		if err = json.Unmarshal(raw[0], &last); err != nil {
			return err
		}
	}
	announce := false
	if last.Week < key {
		arena, err := db.HallArena()
		if err != nil {
			return err
		}
		guild, err := db.HallGuild()
		if err != nil {
			return err
		}
		baseline := last.Week != start.AddDate(0, 0, -7).Format(time.DateOnly) && !c.Hall.RewardFirst
		rec, mails := pickHall(start, baseline, c.Hall.Gold, players, arena, guild)
		data, err := json.Marshal(rec)
		if err != nil {
			return err
		}
		inserted, err := db.SettleHall(key, data, mails)
		if err != nil {
			return err
		}
		announce = inserted && len(mails) > 0
		raw, err = db.HallHistory(c.Hall.History)
		if err != nil {
			return err
		}
	}
	weeks := make([]proto.HallWeek, len(raw))
	var titles map[int64]string
	for i, data := range raw {
		var rec hallRecord
		if err = json.Unmarshal(data, &rec); err != nil {
			return err
		}
		weeks[i] = rec.HallWeek
		if i == 0 {
			titles = rec.Titles
		}
	}
	b.mu.Lock()
	old := b.titles
	b.hall = weeks
	b.titles = titles
	b.mu.Unlock()
	for _, w := range r.allWorlds() {
		w.post(func(w *World) {
			for _, e := range w.playerEntities() {
				if old[e.AccountID] != "" || titles[e.AccountID] != "" {
					w.broadcastTitle(e)
					if w.content != nil {
						w.sendAchievements(e, 0, nil, "")
					}
				}
			}
		})
	}
	if announce {
		var names []string
		for _, winner := range weeks[0].Champions {
			names = append(names, winner.Board+"·"+winner.Name)
		}
		r.Announce("名人堂周冠军："+strings.Join(names, "，"), "event")
	}
	return nil
}
