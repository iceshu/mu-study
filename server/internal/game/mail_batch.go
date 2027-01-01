package game

import (
	"context"
	"fmt"
	"os"

	"mirserver/internal/proto"
	"mirserver/internal/store"
)

func (c *Content) loadMail(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	var cfg struct {
		Days int `yaml:"expiryDays"`
	}
	if err := readYAML(path, &cfg); err != nil {
		return err
	}
	if cfg.Days < 0 || cfg.Days > 3650 {
		return fmt.Errorf("%s: expiryDays must be 0..3650", path)
	}
	c.MailDays = cfg.Days
	return nil
}

func (w *World) mailUnread(ctx context.Context, id int64) (int, error) {
	db := w.mailStore()
	if w.content != nil && w.content.MailDays > 0 {
		if _, err := db.CleanupMail(ctx, id, w.content.MailDays, false); err != nil {
			return 0, err
		}
	}
	return db.UnreadMail(ctx, id)
}

// Stage whole letters in newest-first order for both preview and commit.
type mailPlan struct {
	next      Entity
	ids       []int64
	skips     map[int64]string
	lastError string
	preview   proto.MailPreview
}

func (w *World) planMail(e *Entity, mails []store.Mail) *mailPlan {
	p := &mailPlan{next: *e, skips: make(map[int64]string), lastError: msgMailNoAttach}
	for _, m := range mails {
		candidate := p.next
		msg := msgDead
		if !e.Dead {
			msg = w.applyMail(&candidate, m)
		}
		if msg != msgOK {
			p.skips[m.ID] = msg
			p.lastError = msg
			continue
		}
		p.next = candidate
		p.ids = append(p.ids, m.ID)
		for _, a := range m.Attachments {
			if a.TplID > 0 && a.Count > 0 {
				p.preview.Items += a.Count
			}
		}
	}
	p.preview.Ready, p.preview.Skipped = len(p.ids), len(p.skips)
	p.preview.Gold = p.next.Gold - e.Gold
	return p
}

func (w *World) mailAction(e *Entity, req proto.MailClaimReq) proto.MailClaimResult {
	res := proto.MailClaimResult{MailID: req.MailID}
	db := w.mailStore()
	ctx := context.Background()
	switch {
	case e == nil:
		res.Msg = msgNotInGame
	case db == nil:
		res.Msg = msgMailNoStore
	case req.Action == "":
		res.OK, res.Msg = w.tryClaimMail(e, req.MailID)
	case req.MailID != 0:
		res.Msg = msgBadPayload
	case req.Action == "deleteRead":
		n, err := db.CleanupMail(ctx, e.AccountID, 0, true)
		if err != nil {
			res.Msg = err.Error()
			break
		}
		res.OK, res.Deleted, res.Msg = true, n, fmt.Sprintf("已清理 %d 封已读邮件", n)
	case req.Action != "claimAll":
		res.Msg = msgBadPayload
	case e.Dead:
		res.Msg = msgDead
	default:
		mails, err := db.PendingMails(ctx, e.AccountID)
		if err != nil {
			res.Msg = err.Error()
			break
		}
		plan := w.planMail(e, mails)
		res.Msg, res.Skipped = plan.lastError, plan.preview.Skipped
		if len(plan.ids) == 0 {
			break
		}
		if ok, msg := w.commitMail(e, &plan.next, plan.ids); !ok {
			res.Msg = msg
			break
		}
		res.OK, res.Claimed = true, plan.preview.Ready
		summary := fmt.Sprintf("已领取 %d 封", res.Claimed)
		if res.Skipped > 0 {
			summary += fmt.Sprintf(" · %s，保留 %d 封", res.Msg, res.Skipped)
		}
		res.Msg = summary
	}
	return res
}
