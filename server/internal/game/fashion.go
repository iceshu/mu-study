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

func (c *Content) loadFashion(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	if err := readYAML(path, &c.Fashion); err != nil {
		return err
	}
	g := c.Fashion.Gold
	if len(c.Wardrobe) == 0 || len(g) != 3 || g[0] > 10000000 || g[0] < g[1] || g[1] < g[2] || g[2] < 1 {
		return fmt.Errorf("fashion.yaml requires wardrobe and three descending positive gold prizes up to 10000000")
	}
	return nil
}

func (r *Realm) settleFashion(now time.Time) {
	db, ok := r.players.(*store.SQLiteStore)
	c := r.currentContent()
	if !ok || c == nil || len(c.Fashion.Gold) == 0 {
		return
	}
	mails, err := db.SettleFashion(hallMonday(now).Format(time.DateOnly), c.Fashion.Gold)
	if err != nil {
		r.log.Error("fashion settlement", "err", err)
		return
	}
	r.notifyMails(mails)
}

type fashionResult struct {
	store.FashionBoard
	Week string `json:"week"`
	Gold []int  `json:"gold"`
	Msg  string `json:"msg"`
}

func (w *World) fashion(e *Entity, q proto.FashionRequest, now time.Time) fashionResult {
	db, ok := w.players.(*store.SQLiteStore)
	if !ok || w.content == nil || len(w.content.Fashion.Gold) == 0 {
		return fashionResult{Msg: "时装秀暂未开放"}
	}
	out := fashionResult{Week: hallMonday(now).Format(time.DateOnly), Gold: w.content.Fashion.Gold}
	var costume int
	var vote int64
	if q.Page < 0 || q.Page > 100000 {
		q.Page = 0
	}
	switch {
	case q.Action == "info":
	case q.Week != out.Week:
		out.Msg = "新一周已开始，请重新选择"
		q.Page = 0
	case q.Action == "enter":
		for _, s := range w.content.Wardrobe {
			if s.ID == q.Costume && e.ach.Costumes&s.bit() != 0 {
				costume = s.ID
				break
			}
		}
		if costume == 0 {
			out.Msg = "请选择已收藏的时装"
		}
	case q.Action == "vote" && q.Entry > 0:
		vote = q.Entry
	default:
		out.Msg = "无效操作"
	}
	month := ""
	if len(w.content.FashionSeason) > 0 {
		month = raceMonth(now)
	}
	b, err := db.Fashion(out.Week, month, e.AccountID, costume, vote, q.Page)
	if err != nil {
		return fashionResult{Msg: "时装秀同步失败，请重试"}
	}
	out.FashionBoard = b
	if costume > 0 {
		out.Msg = "本周已报名"
		if b.Entered == 0 {
			out.Msg = "报名已截止"
		}
	}
	if vote > 0 {
		out.Msg = "本周已投票"
		if b.Voted == 0 {
			out.Msg = "不能投自己或已失效的作品"
		}
	}
	return out
}

func (w *World) onFashion(s *net.Session, f proto.Frame) {
	var q proto.FashionRequest
	if json.Unmarshal(f.Payload, &q) != nil {
		return
	}
	w.post(func(w *World) {
		if e := w.playerOf(s); e != nil {
			if q.Action == "season" {
				var gold []int
				if w.content != nil {
					gold = w.content.FashionSeason
				}
				w.send(e, proto.CmdS2CFashion, f.Seq, map[string]any{"season": w.countSeasonBoard(store.FashionSeason, gold, e.AccountID, time.Now())})
				return
			}
			w.send(e, proto.CmdS2CFashion, f.Seq, w.fashion(e, q, time.Now()))
		}
	})
}
