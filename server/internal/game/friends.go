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
	"unicode"
	"unicode/utf8"

	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

type FriendConfig struct {
	Seconds  int `yaml:"partySeconds"`
	Points   int `yaml:"intimacyPoints"`
	Interval int `yaml:"chatIntervalMs"`
	Runes    int `yaml:"chatRunes"`
}

func (c *Content) loadFriends(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	f := &c.Friends
	if err := readYAML(path, f); err != nil {
		return err
	}
	if f.Seconds < 1 || f.Seconds > 86400 || f.Points < 1 || f.Points > 1000 || f.Interval < 100 || f.Interval > 60000 || f.Runes < 1 || f.Runes > 256 {
		return fmt.Errorf("invalid friends.yaml rules")
	}
	return nil
}

const mutual = -1
const friendLimit = 50

type friendUser struct {
	name, zone             string
	level, x, y            int
	dead                   bool
	world                  *World
	session                *net.Session
	last                   int64
	next                   time.Time
	pairs                  map[int64]store.FriendPair
	unread                 map[int64]int
	summon                 partyInvite
	nextSummon, nextTravel time.Time
}

// All worlds share this lock. Publish both adjacency entries only after commit.
type friendBook struct {
	sync.Mutex
	db       *store.SQLiteStore
	cfg      FriendConfig
	users    map[int64]*friendUser
	together map[[2]int64]time.Time
	nextTick time.Time
	marriage MarriageConfig
	bonds    map[int64]store.Marriage
	offers   map[int64]proposal
}

func (b *friendBook) user(id int64, name string, last int64) *friendUser {
	if b.users[id] == nil {
		b.users[id] = &friendUser{name: name, last: last, pairs: map[int64]store.FriendPair{}, unread: map[int64]int{}}
	}
	return b.users[id]
}
func newFriendBook(db *store.SQLiteStore, c FriendConfig) (*friendBook, error) {
	b := &friendBook{db: db, cfg: c, users: map[int64]*friendUser{}, together: map[[2]int64]time.Time{}}
	err := db.LoadFriends(func(p store.FriendPair, a, z string, x, y int64, u, v int) {
		l, h := b.user(p.Lo, a, x), b.user(p.Hi, z, y)
		l.pairs[p.Hi] = p
		h.pairs[p.Lo] = p
		if p.Sender == mutual {
			l.unread[p.Hi] = u
			h.unread[p.Lo] = v
		}
	})
	return b, err
}

// Snapshot before acquiring party/guild locks or posting to other worlds.
func (b *friendBook) exclusions(id int64) map[int64]bool {
	if b == nil {
		return nil
	}
	b.Lock()
	defer b.Unlock()
	u := b.users[id]
	if u == nil {
		return nil
	}
	out := map[int64]bool{}
	for k, p := range u.pairs {
		if p.Blocks != 0 {
			out[k] = true
		}
	}
	return out
}

func (b *friendBook) blocked(a, z int64) bool {
	if b == nil {
		return false
	}
	b.Lock()
	defer b.Unlock()
	return b.users[a] != nil && b.users[a].pairs[z].Blocks != 0
}
func (w *World) blocked(a, z int64) bool { return w.realm != nil && w.realm.friends.blocked(a, z) }
func bit(id, lo int64) int {
	if id == lo {
		return 1
	}
	return 2
}
func (u *friendUser) count() int {
	n := 0
	for _, p := range u.pairs {
		if p.Sender == mutual {
			n++
		}
	}
	return n
}

type friendRow struct {
	Name   string `json:"name"`
	Kind   string `json:"kind"`
	Online bool   `json:"online"`
	Zone   string `json:"map"`
	Last   int64  `json:"last"`
	Points int    `json:"points"`
	Unread int    `json:"unread"`
	Summon string `json:"summon,omitempty"`
}

func (b *friendBook) rows(id int64) []friendRow {
	u := b.users[id]
	out := []friendRow{}
	for k, p := range u.pairs {
		v := b.users[k]
		r := friendRow{Name: v.name}
		switch {
		case p.Blocks&bit(id, p.Lo) != 0:
			r.Kind = "block"
		case p.Sender == k:
			r.Kind = "request"
		case p.Sender == mutual:
			r.Kind = "friend"
			r.Online = v.session != nil
			r.Zone = v.zone
			r.Last = v.last
			r.Points = p.Points
			r.Unread = u.unread[k]
			if u.summon.from == k && time.Since(u.summon.at) < partyInviteTTL {
				r.Summon = summonToken(u.summon)
			}
		default:
			continue
		}
		out = append(out, r)
	}
	slices.SortFunc(out, func(a, z friendRow) int {
		if a.Online != z.Online {
			if a.Online {
				return -1
			}
			return 1
		}
		return strings.Compare(a.Name, z.Name)
	})
	return out
}
func (b *friendBook) push(id int64, seq uint32, msg, peer string, history []store.Whisper) {
	b.pushState(id, seq, msg, peer, history, "")
}
func (b *friendBook) pushState(id int64, seq uint32, msg, peer string, history []store.Whisper, onlineFriend string) {
	u := b.users[id]
	if u.session == nil {
		return
	}
	data := map[string]any{"rows": b.rows(id), "msg": msg, "limit": b.cfg.Runes}
	if onlineFriend != "" {
		data["onlineFriend"] = onlineFriend
	}
	if history != nil {
		data["peer"] = peer
		data["history"] = history
	}
	_ = u.session.Send(proto.CmdS2CFriend, seq, data)
}
func (b *friendBook) presence(e *Entity, zone string) {
	if b == nil || e.AccountID == 0 {
		return
	}
	b.Lock()
	defer b.Unlock()
	id := e.AccountID
	u := b.user(id, e.Name, 0)
	msg, onlineFriend := "", ""
	if zone == "" {
		u.summon = partyInvite{}
		u.session = nil
		u.world = nil
		u.last = time.Now().Unix()
	} else {
		if u.session == nil {
			msg = e.Name + " 上线了"
			onlineFriend = e.Name
		}
		u.session = e.sess
	}
	u.zone = zone
	u.observe(e)
	b.pushMarriage(id, 0, "", time.Now().Unix())
	if k := b.bonds[id].Partner; k != 0 {
		b.pushMarriage(k, 0, "", time.Now().Unix())
	}
	b.push(id, 0, "", "", nil)
	for k, p := range u.pairs {
		if p.Sender == mutual && p.Blocks == 0 {
			if zone == "" && b.users[k].summon.from == id {
				b.users[k].summon = partyInvite{}
			}
			b.pushState(k, 0, msg, "", nil, onlineFriend)
			if zone == "" {
				delete(b.together, [2]int64{p.Lo, p.Hi})
			}
		}
	}
}
func friendError(err error) string {
	slog.Error("friends", "err", err)
	return "操作失败，请重试"
}
func (b *friendBook) action(id int64, action, name, text string, now time.Time) (string, []store.Whisper) {
	if action == "info" {
		return "", nil
	}
	k, last, err := b.db.FriendTarget(name)
	if err != nil || id == k {
		return "请选择其他角色", nil
	}
	u, v := b.users[id], b.user(k, name, last)
	p := u.pairs[k]
	p.Lo, p.Hi = min(id, k), max(id, k)
	mask := bit(id, p.Lo)
	if p.Blocks != 0 && action != "block" && action != "unblock" {
		return "无法与该角色互动", nil
	}
	msg, notice := "", ""
	switch action {
	case "request", "accept":
		if u.count() >= friendLimit || v.count() >= friendLimit {
			return "好友已满（50）", nil
		}
		if action == "request" {
			if p.Sender != 0 {
				return "已有好友关系或待处理申请", nil
			}
			pending := 0
			for from, pair := range v.pairs {
				if pair.Sender == from {
					pending++
				}
			}
			if pending >= 50 {
				return "申请列表已满", nil
			}
			p.Sender = id
			msg = "已发送申请"
			notice = u.name + " 申请添加好友"
		} else {
			if p.Sender != k {
				return "申请不存在", nil
			}
			p.Sender = mutual
			msg = "已成为好友"
			notice = u.name + " 接受了好友申请"
		}
	case "decline":
		if p.Sender != k {
			return "申请不存在", nil
		}
		p.Sender = 0
		notice = u.name + " 婉拒了好友申请"
	case "remove":
		if p.Sender != mutual {
			return "不是好友", nil
		}
		p.Sender = 0
	case "block":
		p.Blocks |= mask
		p.Sender = 0
		p.Points = 0
	case "unblock":
		if p.Blocks&mask == 0 {
			return "未屏蔽", nil
		}
		p.Blocks &^= mask
	case "history", "send":
		if p.Sender != mutual {
			return "请先添加好友", nil
		}
		if action == "send" {
			text = strings.TrimSpace(text)
			if text == "" || utf8.RuneCountInString(text) > b.cfg.Runes || strings.IndexFunc(text, unicode.IsControl) >= 0 {
				return "消息为空、过长或含控制符", nil
			}
			if now.Before(u.next) {
				return "发送太快，请稍候", nil
			}
			if err = b.db.AddWhisper(p, store.Whisper{From: id, Text: text, Sent: now.Unix()}); err != nil {
				return friendError(err), nil
			}
			u.next = now.Add(time.Duration(b.cfg.Interval) * time.Millisecond)
			v.unread[id] = min(50, v.unread[id]+1)
			b.push(k, 0, "", "", nil)
		}
		h, err := b.db.ReadWhispers(p, id)
		if err != nil {
			return friendError(err), nil
		}
		delete(u.unread, k)
		return "", h
	default:
		return "操作无效", nil
	}
	if err = b.db.SaveFriend(p); err != nil {
		return friendError(err), nil
	}
	if p.Sender == 0 && p.Blocks == 0 {
		delete(u.pairs, k)
		delete(v.pairs, id)
	} else {
		u.pairs[k] = p
		v.pairs[id] = p
	}
	if p.Sender == 0 {
		delete(b.together, [2]int64{p.Lo, p.Hi})
		if u.summon.from == k {
			u.summon = partyInvite{}
		}
		if v.summon.from == id {
			v.summon = partyInvite{}
		}
		delete(u.unread, k)
		delete(v.unread, id)
		if b.offers[id].from == k {
			delete(b.offers, id)
			b.pushMarriage(id, 0, "", now.Unix())
		}
		if b.offers[k].from == id {
			delete(b.offers, k)
			b.pushMarriage(k, 0, "", now.Unix())
		}
		if b.bonds[id].Partner == k {
			b.pushMarriage(id, 0, "", now.Unix())
			b.pushMarriage(k, 0, "", now.Unix())
		}
	}
	b.push(k, 0, notice, "", nil)
	return msg, nil
}

// Sample once per second on the shared default world, never per instance.
func (b *friendBook) tick(parties *partyBook, now time.Time) {
	b.Lock()
	defer b.Unlock()
	if now.Before(b.nextTick) {
		return
	}
	b.nextTick = now.Add(time.Second)
	for id, u := range b.users {
		if u.session == nil {
			continue
		}
		if u.summon.from != 0 && now.Sub(u.summon.at) >= partyInviteTTL {
			u.summon = partyInvite{}
			b.push(id, 0, "召唤已过期", "", nil)
		}
		for k, p := range u.pairs {
			if k <= id || p.Sender != mutual {
				continue
			}
			key := [2]int64{id, k}
			v := b.users[k]
			if v.session == nil || !parties.sameParty(id, k) {
				delete(b.together, key)
				continue
			}
			start, ok := b.together[key]
			if !ok {
				b.together[key] = now
				continue
			}
			if now.Sub(start) < time.Duration(b.cfg.Seconds)*time.Second {
				continue
			}
			p.Points += b.cfg.Points
			if err := b.db.SaveFriend(p); err != nil {
				friendError(err)
				continue
			}
			b.together[key] = now
			u.pairs[k] = p
			v.pairs[id] = p
			if b.bonds[id].Partner == k {
				b.pushMarriage(id, 0, "", now.Unix())
				b.pushMarriage(k, 0, "", now.Unix())
			}
			b.push(id, 0, "", "", nil)
			b.push(k, 0, "", "", nil)
		}
	}
}
func (w *World) inviteFriend(e *Entity, name string) string {
	b := w.realm.friends
	var target *Entity
	for _, p := range w.entities {
		if p.Kind == "player" && p.Name == name {
			target = p
			break
		}
	}
	if target == nil || target == e {
		return "请在同一地图邀请在线好友"
	}
	b.Lock()
	u := b.users[e.AccountID]
	var mutualFriend bool
	if u != nil {
		pair, ok := u.pairs[target.AccountID]
		mutualFriend = ok && pair.Sender == mutual && pair.Blocks == 0
	}
	b.Unlock()
	if !mutualFriend {
		return "无法邀请该好友"
	}
	if msg := w.invitePartyMember(e, target, time.Now()); msg != msgPartyInvited {
		return msg
	}
	return "已邀请「" + name + "」组队"
}

func (w *World) onFriend(s *net.Session, f proto.Frame) {
	var q struct{ Action, Name, Text string }
	if json.Unmarshal(f.Payload, &q) != nil {
		return
	}
	w.post(func(w *World) {
		e := w.playerOf(s)
		if e == nil {
			return
		}
		b := w.realm.friends
		if b == nil {
			w.send(e, proto.CmdS2CFriend, f.Seq, map[string]string{"msg": "好友暂未开放"})
			return
		}
		name := strings.TrimSpace(q.Name)
		if q.Action == "summon" || q.Action == "travel" || q.Action == "refuse" {
			b.Lock()
			to, x, y, msg := b.friendSummon(w, e, q.Action, name, q.Text, time.Now())
			b.push(e.AccountID, f.Seq, msg, "", nil)
			b.Unlock()
			if to == w {
				w.jumpLocal(e, x, y)
			} else if to != nil {
				w.transfer(e, to, x, y)
			}
			return
		}
		if q.Action == "invite" {
			w.send(e, proto.CmdS2CFriend, f.Seq, map[string]string{"msg": w.inviteFriend(e, name)})
			return
		}
		b.Lock()
		defer b.Unlock()
		if q.Action == "send" && w.emoteConfig().blocked(q.Text) {
			b.push(e.AccountID, f.Seq, "消息包含屏蔽词", name, nil)
			return
		}
		msg, h := b.action(e.AccountID, q.Action, name, q.Text, time.Now())
		b.push(e.AccountID, f.Seq, msg, name, h)
	})
}
