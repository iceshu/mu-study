package game

import (
	"context"
	"encoding/json"
	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
	"time"
)

func (w *World) onCommission(s *net.Session, f proto.Frame) {
	var q struct {
		Action                string
		ID                    int64
		Recipe, Count, Reward int
		Expires               int64
	}
	if json.Unmarshal(f.Payload, &q) != nil {
		return
	}
	w.post(func(w *World) {
		e := w.playerOf(s)
		db, ok := w.players.(*store.SQLiteStore)
		if e == nil || !ok {
			return
		}
		now := time.Now().Unix()
		var out any
		msg := ""
		ctx := context.Background()
		switch q.Action {
		case "create":
			var recipe craftRecipe
			found := false
			for _, v := range w.content.Craft.Recipes {
				if v.ID == q.Recipe {
					recipe, found = v, true
					break
				}
			}
			if !found || q.Count != recipe.Count || q.Reward <= 0 {
				msg = "委托配方或产量无效"
				break
			}
			if q.Expires == 0 {
				q.Expires = now + 86400
			}
			if q.Reward > e.Gold {
				msg = "金币不足"
				break
			}
			c, err := db.CreateCommission(ctx, store.Commission{Owner: e.AccountID, OwnerName: e.Name, Recipe: q.Recipe, Count: q.Count, Reward: q.Reward, Expires: q.Expires})
			if err != nil {
				msg = "委托参数无效"
				break
			}
			next := *e
			next.Gold -= q.Reward
			if err = w.persistBag(&next); err != nil {
				_ = db.DeleteCommission(ctx, c.ID, e.AccountID)
				msg = "保存失败，请重试"
				break
			}
			*e = next
			out = c
		case "list":
			out, _ = db.ListCommissions(ctx, now, e.AccountID)
		case "accept":
			c, err := db.AcceptCommission(ctx, q.ID, e.AccountID, now)
			if err != nil {
				msg = "委托不可接取"
			} else {
				out = c
			}
		case "complete":
			c0, err := db.GetCommission(ctx, q.ID)
			if err != nil || c0.Crafter != e.AccountID || c0.Status != "accepted" || c0.Expires <= now {
				msg = "委托不可结算"
				break
			}
			var recipe craftRecipe
			found := false
			for _, v := range w.content.Craft.Recipes {
				if v.ID == c0.Recipe {
					recipe, found = v, true
					break
				}
			}
			if !found || q.Recipe != c0.Recipe || q.Count != recipe.Count || c0.Count != recipe.Count {
				msg = "交付配方或产量无效"
				break
			}
			before := w.snapshotPlayer(e)
			quality, craftMsg := w.craft(e, c0.Recipe, time.Unix(now, 0))
			if quality == "" {
				msg = craftMsg
				break
			}
			c, err := db.CompleteCommissionWithMail(ctx, q.ID, e.AccountID, c0.Recipe, recipe.Count, now, store.MailDraft{AccountID: c0.Owner, Sender: e.Name, Title: "玩家委托完成", Body: craftMsg + " · 质量: " + quality, Attachments: []store.MailAttachment{{Gold: c0.Reward}}})
			if err != nil {
				// Reward settlement is atomic; compensate the already persisted craft if it fails.
				_ = w.players.SavePlayer(ctx, before)
				w.applyPlayerData(e, before)
				msg = "结算邮件失败"
			} else {
				out = c
			}
		default:
			msg = "无效操作"
		}
		w.send(e, proto.CmdS2CCommission, f.Seq, map[string]any{"action": q.Action, "data": out, "msg": msg})
	})
}
