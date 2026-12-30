package game

import (
	"encoding/json"
	"fmt"
	"os"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

const passMailTitle = "赛季通行证补发"
const passTitle = 52
const passTiers = 30
const seasonLength = 30 * 24 * time.Hour

var passEpoch = time.Date(2020, 1, 1, 0, 0, 0, 0, shanghai)

func passSeason(now time.Time) int { return 1 + int(now.Sub(passEpoch)/seasonLength) }

type passReward struct {
	Gold    int `json:"gold,omitempty"`
	Gems    int `json:"gems,omitempty"`
	Horn    int `json:"horn,omitempty"`
	Potions int `json:"potions,omitempty"`
}
type PassConfig struct {
	Step, Cost  int
	Gain        map[string]int
	Title       string
	Free, Elite []passReward
}

func (c *Content) loadPass(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	p := &c.Pass
	if err := readYAML(path, p); err != nil {
		return err
	}
	if p.Step < 1 || p.Step > 100000 || p.Cost < 1 || p.Cost > 100000000 || p.Title == "" || len(p.Free) != 5 || len(p.Elite) != 5 {
		return fmt.Errorf("pass.yaml: invalid economy or reward cycle")
	}
	for _, key := range []string{"daily", "tower", "arena", "dungeon", "event"} {
		if p.Gain[key] < 1 || p.Gain[key] > p.Step {
			return fmt.Errorf("pass.yaml: invalid %s gain", key)
		}
	}
	for _, track := range [][]passReward{p.Free, p.Elite} {
		for _, r := range track {
			if r.Gold < 0 || r.Gold > 1000000 || r.Gems < 0 || r.Gems > 10 || r.Horn < 0 || r.Horn > 10 || r.Potions < 0 || r.Potions > 50 || r == (passReward{}) {
				return fmt.Errorf("pass.yaml: invalid reward")
			}
			for _, a := range r.items() {
				if c.Items[a.TplID].Name == "" {
					return fmt.Errorf("pass.yaml: missing item %d", a.TplID)
				}
			}
		}
	}
	for _, a := range c.Achievements {
		if a.ID == passTitle {
			return fmt.Errorf("pass.yaml: title id %d reserved", passTitle)
		}
	}
	c.Achievements = append(c.Achievements, Achievement{ID: passTitle, Name: "赛季满阶", Group: "成长", Metric: "pass", Goal: 1, Title: p.Title})
	return nil
}
func (r passReward) items() []store.MailAttachment {
	var items []store.MailAttachment
	for _, a := range []store.MailAttachment{{TplID: tplBless, Count: r.Gems}, {TplID: 206, Count: r.Horn}, {TplID: 101, Count: r.Potions}} {
		if a.Count > 0 {
			items = append(items, a)
		}
	}
	return items
}
func (r *passReward) add(v passReward) {
	r.Gold += v.Gold
	r.Gems += v.Gems
	r.Horn += v.Horn
	r.Potions += v.Potions
}
func (c PassConfig) tier(p store.PassProgress) int { return min(passTiers, max(0, p.XP/c.Step)) }
func (c PassConfig) settle(db *store.SQLiteStore, id int64, p store.PassProgress) (int64, error) {
	var r passReward
	for i := 0; i < c.tier(p); i++ {
		if p.EliteClaims&(1<<i) == 0 {
			r.add(c.Elite[i%len(c.Elite)])
		}
	}
	items := r.items()
	if r.Gold > 0 {
		items = append(items, store.MailAttachment{Gold: r.Gold})
	}
	return db.SettlePass(p.Season, store.MailDraft{AccountID: id, Sender: "系统", Title: passMailTitle, Body: fmt.Sprintf("第 %d 赛季未领取的精英奖励", p.Season), Attachments: items})
}
func (w *World) passEnabled() bool { return w.content != nil && w.content.Pass.Step > 0 }

// Run once on startup and once per boundary, including characters offline
// throughout the rollover. The same receipt protects the live rollover path.
func (w *World) sweepPass(now time.Time) {
	season := passSeason(now)
	if !w.passEnabled() || w.passSwept == season || now.Before(w.passRetry) {
		return
	}
	db, ok := w.players.(*store.SQLiteStore)
	if !ok {
		return
	}
	w.passRetry = now.Add(time.Minute)
	pending, err := db.ExpiredPasses(season)
	if err == nil {
		for id, p := range pending {
			var mailID int64
			mailID, err = w.content.Pass.settle(db, id, p)
			if err != nil {
				break
			}
			if mailID > 0 && w.realm != nil {
				w.realm.notifyMails([]store.Mail{{ID: mailID, AccountID: id, Title: passMailTitle}})
			}
		}
	}
	if err != nil {
		w.log.Warn("pass settlement", "err", err)
		return
	}
	w.passSwept = season
}
func (w *World) rollPass(e *Entity, now time.Time) bool {
	season := passSeason(now)
	if e.pass.Season == season {
		return true
	}
	if e.pass.Season > season {
		return false
	}
	if e.pass.Elite {
		db, ok := w.players.(*store.SQLiteStore)
		if !ok {
			return false
		}
		id, err := w.content.Pass.settle(db, e.AccountID, e.pass)
		if err != nil {
			w.log.Warn("pass rollover", "err", err)
			return false
		}
		if id > 0 {
			w.send(e, proto.CmdS2CMailNotify, 0, proto.MailNotify{ID: id, Title: passMailTitle, Msg: "新邮件：" + passMailTitle})
		}
	}
	e.pass = store.PassProgress{Season: season}
	e.dirty = true
	return true
}
func (w *World) gainPass(e *Entity, now time.Time, source string, n int) {
	if !w.passEnabled() || n <= 0 || !w.rollPass(e, now) {
		return
	}
	if source == "event" {
		day := dailyDate(now)
		if e.pass.EventDay == day {
			return
		}
		e.pass.EventDay = day
	}
	c := w.content.Pass
	e.pass.XP = min(c.Step*passTiers, e.pass.XP+n*c.Gain[source])
	e.dirty = true
}

type passRequest struct {
	Action, Track string
	Season, Tier  int
}
type passCell struct {
	passReward
	Claimed bool   `json:"claimed"`
	Ready   bool   `json:"ready"`
	Title   string `json:"title,omitempty"`
}

func (c PassConfig) cell(p store.PassProgress, i int, elite bool) passCell {
	cycle, mask := c.Free, p.FreeClaims
	if elite {
		cycle, mask = c.Elite, p.EliteClaims
	}
	cell := passCell{passReward: cycle[i%len(cycle)], Claimed: mask&(1<<i) != 0}
	cell.Ready = !cell.Claimed && i < c.tier(p) && (!elite || p.Elite)
	if !elite && i == passTiers-1 {
		cell.Title = c.Title
	}
	return cell
}
func (c PassConfig) state(p store.PassProgress, msg string) map[string]any {
	rows := make([]map[string]passCell, passTiers)
	ready := false
	for i := range rows {
		free, elite := c.cell(p, i, false), c.cell(p, i, true)
		rows[i] = map[string]passCell{"free": free, "elite": elite}
		ready = ready || free.Ready || elite.Ready
	}
	return map[string]any{"season": p.Season, "end": dailyDate(passEpoch.Add(time.Duration(p.Season) * seasonLength)), "xp": p.XP, "step": c.Step, "tier": c.tier(p), "cost": c.Cost, "elite": p.Elite, "rows": rows, "claimable": ready, "msg": msg}
}
func (w *World) syncPass(e *Entity, now time.Time, force bool, seq uint32, msg string) {
	if !w.passEnabled() || !w.rollPass(e, now) {
		if force {
			w.send(e, proto.CmdS2CPass, seq, map[string]string{"msg": "赛季暂不可用"})
		}
		return
	}
	if !force && e.passSent == e.pass {
		return
	}
	e.passSent = e.pass
	w.send(e, proto.CmdS2CPass, seq, w.content.Pass.state(e.pass, msg))
}
func (w *World) passAction(e *Entity, q passRequest, now time.Time) string {
	if !w.passEnabled() || !w.rollPass(e, now) || q.Season != e.pass.Season {
		return "赛季已刷新"
	}
	if e.Dead || w.trades[e.ID] != nil {
		return "请复活或结束交易后再试"
	}
	next := *e
	c := w.content.Pass
	switch q.Action {
	case "unlock":
		if next.pass.Elite {
			return "已解锁"
		}
		if next.Gold < c.Cost {
			return "金币不足"
		}
		next.Gold -= c.Cost
		next.pass.Elite = true
	case "claim", "all":
		if count, msg := w.stagePass(&next, q); msg != "" {
			return msg
		} else if count == 0 {
			return "暂无可领取奖励"
		}
	default:
		return msgBadPayload
	}
	return w.commitPass(e, next)
}

func (w *World) stagePass(e *Entity, q passRequest) (int, string) {
	c, next, count := w.content.Pass, *e, 0
	var reward passReward
	for i := 0; i < c.tier(e.pass); i++ {
		for _, track := range []string{"free", "elite"} {
			if q.Action == "claim" && (q.Tier != i+1 || q.Track != track) {
				continue
			}
			cell := c.cell(e.pass, i, track == "elite")
			if !cell.Ready {
				continue
			}
			count++
			reward.add(cell.passReward)
			if track == "elite" {
				next.pass.EliteClaims |= 1 << i
			} else {
				next.pass.FreeClaims |= 1 << i
			}
			if cell.Title != "" {
				next.ach.Unlocked |= Achievement{ID: passTitle}.bit()
				w.recompute(&next, false)
			}
		}
	}
	gold, ok := addGold(next.Gold, reward.Gold)
	if !ok {
		return 0, "金币已达上限"
	}
	next.Gold = gold
	next.ach.Earned += reward.Gold
	for _, a := range reward.items() {
		if !w.addItem(&next, Item{TplID: a.TplID, Count: a.Count}) {
			return 0, msgBagFull
		}
	}
	*e = next
	return count, ""
}

func (w *World) commitPass(e *Entity, next Entity) string {
	if err := w.persistBag(&next); err != nil {
		return "保存失败，请重试"
	}
	title := next.ach.Unlocked != e.ach.Unlocked
	*e = next
	w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
	w.send(e, proto.CmdS2CAttrSync, 0, w.attrSyncOf(e))
	if title {
		w.sendAchievements(e, 0, []int{passTitle}, "")
	}
	return ""
}
func (w *World) onPass(s *net.Session, f proto.Frame) {
	var q passRequest
	if json.Unmarshal(f.Payload, &q) != nil {
		return
	}
	w.post(func(w *World) {
		e := w.playerOf(s)
		if e == nil {
			return
		}
		now := time.Now()
		msg := ""
		if q.Action != "info" {
			msg = w.passAction(e, q, now)
			if msg == "" {
				if q.Action == "unlock" {
					msg = "精英通行证已解锁"
				} else {
					msg = "奖励已领取"
				}
			}
		}
		w.syncPass(e, now, true, f.Seq, msg)
	})
}
