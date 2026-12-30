package game

import (
	"context"
	"fmt"
	"os"

	"mirserver/internal/proto"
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
		next := *e
		ids := make([]int64, 0, len(mails))
		res.Msg = msgMailNoAttach
		for _, m := range mails {
			candidate := next
			if msg := w.applyMail(&candidate, m); msg != msgOK {
				res.Skipped++
				res.Msg = msg
				continue
			}
			next = candidate
			ids = append(ids, m.ID)
		}
		if len(ids) == 0 {
			break
		}
		if ok, msg := w.commitMail(e, &next, ids); !ok {
			res.Msg = msg
			break
		}
		res.OK, res.Claimed = true, len(ids)
		summary := fmt.Sprintf("已领取 %d 封", res.Claimed)
		if res.Skipped > 0 {
			summary += fmt.Sprintf(" · %s，保留 %d 封", res.Msg, res.Skipped)
		}
		res.Msg = summary
	}
	return res
}
