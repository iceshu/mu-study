package game

import (
	"encoding/json"
	"fmt"
	"log/slog"
	"os"
	"slices"
	"strings"
	"sync"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

type MentorConfig struct {
	Shop     MentorShop `yaml:"-" json:"shop"`
	Min      int        `yaml:"mentorLevel" json:"min"`
	Below    int        `yaml:"apprenticeBelow" json:"below"`
	Gap      int        `json:"gap"`
	Capacity int        `json:"capacity"`
	Hours    int        `yaml:"cooldownHours" json:"hours"`
	Bonus    int        `json:"bonus"`
	Points   int        `yaml:"levelPoints" json:"points"`
	Rewards  []struct {
		Level int `json:"level"`
		Gold  int `json:"gold"`
		Gems  int `json:"gems"`
	} `json:"rewards"`
}

func (c *Content) loadMentor(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	} // legacy packs
	m := &c.Mentor
	if err := readYAML(path, m); err != nil {
		return err
	}
	if m.Min < m.Below || m.Below < 2 || m.Below > 100 || m.Gap < 1 || m.Capacity < 1 || m.Capacity > 3 || m.Hours < 1 || m.Bonus < 1 || m.Bonus > 100 || m.Points < 1 || len(m.Rewards) != 3 {
		return fmt.Errorf("invalid mentor.yaml rules")
	}
	for i, r := range m.Rewards {
		if r.Level != [3]int{50, 80, 100}[i] || r.Gold <= 0 || r.Gems <= 0 {
			return fmt.Errorf("invalid mentor milestone %d", i)
		}
	}
	return nil
}

// Live snapshots contain no foreign-world entity pointers. One lock serializes
// competing accepts with graduation, logout and SQLite commits.
type mentorLive struct {
	name            string
	level, activity int
	day             string
	world           *World
	session         *net.Session
}
type mentorBook struct {
	sync.Mutex
	cfg      MentorConfig
	db       *store.SQLiteStore
	records  map[int64]store.MentorRecord
	pupils   map[int64][]int64
	nextJump map[int64]time.Time
	online   map[int64]mentorLive
	invites  map[int64]partyInvite
}

func newMentorBook(db *store.SQLiteStore, c MentorConfig) (*mentorBook, error) {
	records, err := db.Mentors()
	if err != nil {
		return nil, err
	}
	b := &mentorBook{cfg: c, db: db, records: records, pupils: map[int64][]int64{}, online: map[int64]mentorLive{}, invites: map[int64]partyInvite{}}
	for id, m := range records {
		if m.Teacher != 0 {
			b.pupils[m.Teacher] = append(b.pupils[m.Teacher], id)
		}
	}
	return b, nil
}

func (b *mentorBook) title(id int64) string {
	b.Lock()
	defer b.Unlock()
	return b.records[id].Title
}

func (w *World) mentorBonus(id int64) int {
	if w.realm == nil || w.realm.mentors == nil {
		return 0
	}
	b := w.realm.mentors
	b.Lock()
	defer b.Unlock()
	t := b.records[id].Teacher
	if t != 0 && b.online[t].world == w && w.realm.parties.sameParty(t, id) {
		return b.cfg.Bonus
	}
	return 0
}
func (b *mentorBook) leave(id int64) {
	b.Lock()
	defer b.Unlock()
	delete(b.online, id)
	delete(b.invites, id)
	for k, v := range b.invites {
		if v.from == id {
			delete(b.invites, k)
		}
	}
	b.notify(id)
}
func (w *World) reportMentor(e *Entity) {
	if w.realm == nil || w.realm.mentors == nil || e.AccountID == 0 {
		return
	}
	b := w.realm.mentors
	id := e.AccountID
	b.Lock()
	b.online[id] = mentorLive{e.Name, e.Level, e.daily.Points, e.daily.Date, w, e.sess}
	p := b.records[id]
	old := p.Title
	if p.Teacher != 0 {
		if msg := b.progress(b.records[p.Teacher], p, false); msg != "" {
			b.push(id, 0, msg)
		}
	} else if len(b.pupils[id]) > 0 {
		if p.Level != e.Level {
			p.Level = e.Level
			if msg := b.commit(p, b.records[b.pupils[id][0]], nil); msg != "" {
				b.push(id, 0, msg)
			}
		}
		b.notify(id)
	}
	changed := old != b.records[id].Title
	teacher := b.online[p.Teacher]
	b.Unlock()
	if changed && teacher.session != nil {
		teacher.world.post(func(world *World) {
			if online := world.playerOf(teacher.session); online != nil {
				world.broadcastTitle(online)
			}
		})
	}
	if changed {
		w.broadcastTitle(e)
	}
}
func (b *mentorBook) notify(id int64) {
	for _, k := range b.pupils[id] {
		b.push(k, 0, "")
	}
	if t := b.records[id].Teacher; t != 0 {
		b.push(t, 0, "")
	}
}
func (b *mentorBook) commit(t, p store.MentorRecord, mails []store.MailDraft) string {
	if err := b.db.SaveMentors([]store.MentorRecord{t, p}, mails); err != nil {
		slog.Error("mentor save", "err", err)
		return "师徒保存失败，请重试"
	}
	if b.records[p.ID].Teacher != p.Teacher {
		if p.Teacher == 0 {
			b.pupils[t.ID] = slices.DeleteFunc(b.pupils[t.ID], func(id int64) bool { return id == p.ID })
		} else {
			b.pupils[t.ID] = append(b.pupils[t.ID], p.ID)
		}
	}
	b.records[t.ID] = t
	b.records[p.ID] = p
	return ""
}

// Progress is a high-water mark: retries, same-day re-pairing and map
// transfers must not credit the same activity or milestone twice.
func (b *mentorBook) progress(t, p store.MentorRecord, joining bool) string {
	live := b.online[p.ID]
	p.Level = live.level
	if live.day != p.Day {
		p.Day = live.day
		p.Activity = 0
	}
	if !joining {
		t.Points += max(0, min(100, p.Level)-p.High)*b.cfg.Points + max(0, live.activity-p.Activity)
	}
	p.Activity = max(live.activity, p.Activity)
	p.High = max(p.High, p.Level)
	var mails []store.MailDraft
	msg := ""
	if joining {
		msg = "结为师徒"
	}
	for i, r := range b.cfg.Rewards {
		if p.Level < r.Level || p.Paid >= r.Level {
			continue
		}
		p.Paid = r.Level
		if i < len(b.cfg.Shop.Bonuses) {
			t.Points += b.cfg.Shop.Bonuses[i]
		}
		msg = fmt.Sprintf("师徒 · Lv.%d 奖励已寄送", r.Level)
		if r.Level == 100 {
			p.Teacher = 0
			t.Graduates++
			t.Title = "一代名师"
			p.Title = "青出于蓝"
			msg = "出师成功 · 称号已解锁，奖励已寄送"
		}
		for _, id := range []int64{t.ID, p.ID} {
			mails = append(mails, store.MailDraft{AccountID: id, Title: fmt.Sprintf("师徒 · Lv.%d", r.Level), Body: t.Name + " 与 " + p.Name + " 的修行奖励", Attachments: []store.MailAttachment{{Gold: r.Gold}, {TplID: tplBless, Count: r.Gems}}})
		}
	}
	if p != b.records[p.ID] || t != b.records[t.ID] {
		if err := b.commit(t, p, mails); err != "" {
			return err
		}
	}
	b.push(t.ID, 0, msg)
	b.push(p.ID, 0, msg)
	return ""
}

// Paid also credits pupils who graduated before the gift system launched.
func graduationCredits(m store.MentorRecord) int {
	n := m.Graduates - m.GiftsClaimed
	if m.Paid >= 100 {
		n++
	}
	return n
}

func (b *mentorBook) graduateGift(id int64, choice string, serial int64) string {
	m := b.records[id]
	if graduationCredits(m) <= 0 || serial != int64(m.GiftsClaimed+1) {
		return "出师礼已领取或尚未解锁"
	}
	gift := store.MailAttachment{}
	switch choice {
	case "soul":
		gift.TplID, gift.Count = tplSoul, 3
	case "chaos":
		gift.TplID, gift.Count = tplChaos, 2
	default:
		return "请选择出师礼"
	}
	m.GiftsClaimed++
	mail := store.MailDraft{AccountID: id, Title: "百级出师礼", Body: "师徒堂 · 自选宝石", Attachments: []store.MailAttachment{gift}}
	if err := b.db.SaveMentors([]store.MentorRecord{m}, []store.MailDraft{mail}); err != nil {
		return "寄送失败，请重试"
	}
	b.records[id] = m
	return "出师礼已寄送，请查收邮件"
}

func (b *mentorBook) eligible(t, p int64, now time.Time) string {
	a, c := b.online[t], b.online[p]
	cfg := b.cfg
	if t == p || a.world == nil || c.world == nil {
		return "请选择其他在线角色"
	}
	if a.level < cfg.Min || c.level >= cfg.Below || a.level-c.level < cfg.Gap {
		return "等级或等级差不符合条件"
	}
	if b.records[t].Until > now.Unix() || b.records[p].Until > now.Unix() {
		return "解除冷却中"
	}
	if b.records[p].Paid >= 100 || b.records[p].Teacher != 0 || b.records[t].Teacher != 0 || len(b.pupils[p]) != 0 {
		return "已有师承或已出师"
	}
	if len(b.pupils[t]) >= cfg.Capacity {
		return "徒弟名额已满"
	}
	return ""
}
func (b *mentorBook) action(id int64, action, name string, now time.Time) string {
	if action == "info" {
		return ""
	}
	if action == "dissolve" {
		p := b.records[id]
		if p.Teacher == 0 {
			for _, k := range b.pupils[id] {
				if b.records[k].Name == name {
					p = b.records[k]
					break
				}
			}
		}
		t := b.records[p.Teacher]
		if t.ID == 0 || id != t.ID && name != t.Name {
			return "师徒关系不存在"
		}
		p.Teacher = 0
		p.Until = now.Add(time.Duration(b.cfg.Hours) * time.Hour).Unix()
		t.Until = p.Until
		if err := b.commit(t, p, nil); err != "" {
			return err
		}
		other := p.ID
		if other == id {
			other = t.ID
		}
		b.push(other, 0, "师徒关系已解除")
		return "师徒关系已解除"
	}
	var other int64
	for k, v := range b.online {
		if v.name == name {
			other = k
			break
		}
	}
	if other == 0 || other == id {
		return "请选择其他在线角色"
	}
	t, p := id, other
	if b.online[id].level < b.online[other].level {
		t, p = p, t
	}
	switch action {
	case "invite":
		if msg := b.eligible(t, p, now); msg != "" {
			return msg
		}
		b.invites[other] = partyInvite{from: id, at: now}
		b.push(other, 0, b.online[id].name+" 邀请你结为师徒 · 请打开师徒面板")
		return "已发送邀请 · 30 秒内有效"
	case "accept", "decline":
		inv := b.invites[id]
		if inv.from != other || now.Sub(inv.at) >= partyInviteTTL {
			return "邀请已失效"
		}
		delete(b.invites, id)
		if action == "decline" {
			b.push(other, 0, "对方婉拒了邀请")
			return "已拒绝"
		}
		if msg := b.eligible(t, p, now); msg != "" {
			return msg
		}
		a, c := b.records[t], b.records[p]
		a.ID = t
		a.Name = b.online[t].name
		a.Level = b.online[t].level
		c.ID = p
		c.Name = b.online[p].name
		c.Teacher = t
		return b.progress(a, c, true)
	}
	return "操作无效"
}

// Called under the book lock. A suggestion never reserves a slot or sends an invite.
func (b *mentorBook) suggest(id int64, now time.Time, blocked func(int64, int64) bool) string {
	var best int64
	for k := range b.online {
		if b.eligible(k, id, now) != "" || now.Sub(b.invites[k].at) < partyInviteTTL || blocked(id, k) {
			continue
		}
		if best == 0 || len(b.pupils[k]) < len(b.pupils[best]) || (len(b.pupils[k]) == len(b.pupils[best]) && k < best) {
			best = k
		}
	}
	return b.online[best].name
}

func (b *mentorBook) push(id int64, seq uint32, msg string) {
	b.snapshot(id, seq, msg, "")
}

func (b *mentorBook) snapshot(id int64, seq uint32, msg, suggestion string) {
	s := b.online[id].session
	if s == nil {
		return
	}
	m := b.records[id]
	rows := []map[string]any{}
	add := func(k int64, role string) {
		v := b.records[k]
		live, ok := b.online[k]
		if ok {
			v.Level = live.level
		}
		rows = append(rows, map[string]any{"name": v.Name, "level": v.Level, "role": role, "online": ok, "paid": v.Paid})
	}
	if m.Teacher != 0 {
		add(m.Teacher, "师父")
	}
	for _, k := range b.pupils[id] {
		add(k, "徒弟")
	}
	invite := ""
	if i := b.invites[id]; time.Since(i.at) < partyInviteTTL {
		invite = b.online[i.from].name
	}
	_ = s.Send(proto.CmdS2CMentor, seq, map[string]any{"rows": rows, "level": b.online[id].level, "points": m.Points, "gifts": graduationCredits(m), "giftSerial": m.GiftsClaimed + 1, "serial": m.ShopSerial + 1, "title": m.Title, "paid": m.Paid, "cooldown": max(0, m.Until-time.Now().Unix()), "rules": b.cfg, "invite": invite, "msg": msg, "suggestion": suggestion})
}

// Caller holds the mentor lock. Snapshot the destination under the same
// presence lock as spouse jumps; never transfer while holding either lock.
func (b *mentorBook) pupilJump(w *World, e *Entity, name string, now time.Time) (*World, int, int, string) {
	id := e.AccountID
	if now.Before(b.nextJump[id]) {
		return nil, 0, 0, "师徒传送冷却中"
	}
	f := w.realm.friends
	if f == nil || e.Dead || petrified(e, now) {
		return nil, 0, 0, "当前无法传送"
	}
	f.Lock()
	defer f.Unlock()
	for _, k := range b.pupils[id] {
		live := b.online[k]
		v := f.users[k]
		if live.name != name || live.session == nil || b.records[k].Teacher != id || v == nil || v.session != live.session || v.world != live.world || v.pairs[id].Blocks != 0 {
			continue
		}
		u := &friendUser{}
		u.observe(e)
		if reason := jumpBlock(w, u, v); reason != "" {
			return nil, 0, 0, reason
		}
		if b.nextJump == nil {
			b.nextJump = map[int64]time.Time{}
		}
		b.nextJump[id] = now.Add(time.Minute)
		return v.world, v.x, v.y, "传送至徒弟 · " + name
	}
	return nil, 0, 0, "徒弟不在线或关系已解除"
}

func (w *World) onMentor(s *net.Session, f proto.Frame) {
	var q struct {
		Action, Name string
		ID, Cost     int
		Serial       int64
	}
	if json.Unmarshal(f.Payload, &q) != nil {
		return
	}
	w.post(func(w *World) {
		e := w.playerOf(s)
		if e == nil {
			return
		}
		b := w.realm.mentors
		if b == nil {
			w.send(e, proto.CmdS2CMentor, f.Seq, map[string]string{"msg": "师徒暂未开放"})
			return
		}
		if q.Action == "teleport" {
			b.Lock()
			to, x, y, msg := b.pupilJump(w, e, strings.TrimSpace(q.Name), time.Now())
			b.push(e.AccountID, f.Seq, msg)
			b.Unlock()
			if to == w {
				w.jumpLocal(e, x, y)
			} else if to != nil {
				w.transfer(e, to, x, y)
			}
			return
		}
		b.Lock()
		defer b.Unlock()
		if q.Action == "suggest" {
			name := b.suggest(e.AccountID, time.Now(), w.blocked)
			msg := "暂无合适的在线师父，请稍后再试"
			if name != "" {
				msg = "已填入在线师父，确认后再发起邀请"
			}
			b.snapshot(e.AccountID, f.Seq, msg, name)
			return
		}
		if q.Action == "graduate" {
			msg := b.graduateGift(e.AccountID, q.Name, q.Serial)
			b.push(e.AccountID, f.Seq, msg)
			return
		}
		if q.Action == "buy" {
			msg := b.exchange(e.AccountID, q.ID, q.Cost, q.Serial)
			b.push(e.AccountID, f.Seq, msg)
			return
		}
		if q.Action == "invite" || q.Action == "accept" {
			for id, v := range b.online {
				if v.name == strings.TrimSpace(q.Name) && w.blocked(e.AccountID, id) {
					b.push(e.AccountID, f.Seq, "无法与该角色互动")
					return
				}
			}
		}
		msg := b.action(e.AccountID, q.Action, strings.TrimSpace(q.Name), time.Now())
		if q.Action != "accept" || msg != "" { // successful accept already pushed both snapshots
			b.push(e.AccountID, f.Seq, msg)
		}
	})
}
