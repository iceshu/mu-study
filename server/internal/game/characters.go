package game

import (
	"context"
	"encoding/json"
	"errors"
	"os"
	"time"

	"gopkg.in/yaml.v3"

	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

func LoadCharacterGrace(path string) (time.Duration, error) {
	var cfg struct {
		Hours int `yaml:"delete_grace_hours"`
	}
	b, err := os.ReadFile(path)
	if err != nil {
		return 0, err
	}
	if err = yaml.Unmarshal(b, &cfg); err != nil {
		return 0, err
	}
	if cfg.Hours < 1 || cfg.Hours > 720 {
		return 0, errors.New("delete_grace_hours must be 1..720")
	}
	return time.Duration(cfg.Hours) * time.Hour, nil
}
func (r *Realm) StarterClass(id int) bool {
	if !r.HasClass(id) {
		return false
	}
	c := r.currentContent()
	return c == nil || c.Classes[id].AdvanceFrom == 0
}
func (w *World) startCharacter(e *Entity, classID int) {
	initPlayer(e)
	e.bagConfig = w.bagConfig()
	e.BagCapacity = e.bagConfig.Initial
	e.Class = classID
	applyClassBase(w.catalog(), e)
	w.equipStarter(e)
	w.backfillCodex(e)
	w.recompute(e, true)
	w.startGuideQuests(e)
}

type characterRequest struct {
	Action, Token, Password, Name string
	Slot, Class                   int
	ID                            int64
}
type characterResult struct {
	OK         bool              `json:"ok"`
	Msg        string            `json:"msg"`
	Characters []store.Character `json:"characters"`
	Grace      int64             `json:"graceSeconds"`
}

func (r *Realm) onCharacters(s *net.Session, f proto.Frame) {
	var q characterRequest
	fail := func(msg string) { _ = s.Send(proto.CmdS2CCharacters, f.Seq, characterResult{Msg: msg}) }
	if json.Unmarshal(f.Payload, &q) != nil {
		fail("请求无效")
		return
	}
	owner, ok := r.accounts.AccountIDByToken(q.Token)
	db, sqlite := r.players.(*store.SQLiteStore)
	if !ok || !sqlite {
		fail("请重新登录")
		return
	}
	r.mu.Lock()
	live := r.route[s.ID()]
	r.mu.Unlock()
	if q.Action == "leave" {
		if live == nil {
			fail("尚未进入游戏")
			return
		}
		r.leaveToRoster(s, f.Seq, owner, live, db)
		return
	}
	if live != nil {
		fail("请先退出游戏")
		return
	}
	if q.Action == "create" && !r.StarterClass(q.Class) {
		fail("请选择初始职业")
		return
	}
	if q.Action == "delete" {
		if !r.accounts.Confirm(q.Token, q.Password) {
			fail("密码错误")
			return
		}
		if _, err := db.SelectCharacter(owner, q.ID); err != nil {
			fail("角色不可用")
			return
		}
		if _, busy := r.activeCharacters.LoadOrStore(q.ID, s.ID()); busy {
			fail("角色已在线")
			return
		}
		defer r.activeCharacters.CompareAndDelete(q.ID, s.ID())
	}
	r.sendRoster(s, f.Seq, owner, db, q.Action, store.Character{ID: q.ID, Slot: q.Slot, Class: q.Class, Name: q.Name})
}

// Follow any map transfer queued before logout. Acknowledge only after the
// world has removed the entity and released its exclusive gameplay key.
func (r *Realm) leaveToRoster(s *net.Session, seq uint32, owner int64, w *World, db *store.SQLiteStore) {
	w.post(func(w *World) {
		r.mu.Lock()
		current := r.route[s.ID()]
		r.mu.Unlock()
		if current != nil && current != w {
			r.leaveToRoster(s, seq, owner, current, db)
			return
		}
		e := w.entities[w.bySession[s.ID()]]
		if e == nil {
			_ = s.Send(proto.CmdS2CCharacters, seq, characterResult{Msg: "角色不可用"})
			return
		}
		if _, err := db.SelectCharacter(owner, e.AccountID); err != nil {
			_ = s.Send(proto.CmdS2CCharacters, seq, characterResult{Msg: "请重新登录"})
			return
		}
		w.handleLeave(s.ID())
		r.unroute(s.ID(), w)
		r.sendRoster(s, seq, owner, db, "list", store.Character{})
	})
}
func (r *Realm) sendRoster(s *net.Session, seq uint32, owner int64, db *store.SQLiteStore, action string, c store.Character) {
	grace := r.deleteGrace
	if grace == 0 {
		grace = 24 * time.Hour
	}
	rows, err := db.Characters(owner, action, c, time.Now(), grace)
	if err != nil {
		msg := "角色不可用，请检查战盟、师徒关系和寄售"
		if errors.Is(err, store.ErrExists) {
			msg = "角色名或位置已被使用"
		} else if action == "create" {
			msg = "请输入 2–16 个汉字、字母、数字或下划线"
		}
		_ = s.Send(proto.CmdS2CCharacters, seq, characterResult{Msg: msg})
		return
	}
	// Scratch world shares immutable catalog only, never live entity maps.
	w := &World{content: r.currentContent()}
	for i, row := range rows {
		p, err := db.LoadPlayer(context.Background(), row.ID)
		e := &Entity{AccountID: row.ID, Name: row.Name}
		if errors.Is(err, store.ErrNotFound) {
			w.startCharacter(e, row.Class)
		} else if err == nil {
			w.applyPlayerData(e, p)
		} else {
			_ = s.Send(proto.CmdS2CCharacters, seq, characterResult{Msg: "读取角色失败"})
			return
		}
		rows[i].Level = e.Level
		rows[i].Class = e.Class
		rows[i].Rebirth = e.Rebirth
		rows[i].Power = w.combatPower(e)
		rows[i].LastPlayed = p.LastSeen
	}
	_ = s.Send(proto.CmdS2CCharacters, seq, characterResult{OK: true, Characters: rows, Grace: int64(grace / time.Second)})
}
