package game

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

const (
	msgMailClaimed  = "附件已领取"
	msgMailMissing  = "邮件不存在"
	msgMailNoStore  = "邮件服务不可用"
	msgMailNoAttach = "没有可领取的附件"
	mailListLimit   = 50
)

// mailDB is the persistence used by the inbox. nil disables mail (tests
// that never wire a store keep the old "bag full drops the item" behaviour).
type mailDB interface {
	InsertMail(ctx context.Context, draft store.MailDraft) (store.Mail, error)
	ListMails(ctx context.Context, accountID int64, limit int) ([]store.Mail, error)
	GetMail(ctx context.Context, mailID, accountID int64) (store.Mail, error)
	ClaimMailsWithPlayer(context.Context, []int64, int64, store.PlayerData) error
	PendingMails(context.Context, int64) ([]store.Mail, error)
	CleanupMail(context.Context, int64, int, bool) (int64, error)
	UnreadMail(context.Context, int64) (int, error)
}

func (r *Realm) mailStore() mailDB {
	if r == nil {
		return nil
	}
	return r.mails
}

func (w *World) mailStore() mailDB {
	if w == nil {
		return nil
	}
	if w.realm != nil {
		return w.realm.mailStore()
	}
	return nil
}

// giveItemOrMail puts it into the bag, or — when the bag cannot hold it —
// sends a system mail with the item as an attachment. Returns whether the
// item landed in the bag (true) or was mailed / dropped (false).
func (w *World) giveItemOrMail(e *Entity, it Item, title, body string) bool {
	if e == nil || it.TplID <= 0 || it.Count <= 0 {
		return false
	}
	if w.addItem(e, it) {
		return true
	}
	w.sendSystemMail(e, title, body, []store.MailAttachment{{
		TplID: it.TplID, Count: it.Count, Level: it.Level, Exc: append([]string(nil), it.Exc...), Luck: it.Luck, Pity: it.Pity, Reforge: it.Reforge,
	}})
	return false
}

// sendSystemMail inserts one inbox row and pushes S2C_MailNotify. No-op when
// mail storage is unavailable (standalone test worlds).
func (w *World) sendSystemMail(e *Entity, title, body string, atts []store.MailAttachment) {
	if e == nil || e.AccountID == 0 || title == "" {
		return
	}
	mdb := w.mailStore()
	if mdb == nil {
		if w.log != nil {
			w.log.Warn("mail undeliverable: no store", "account", e.AccountID, "title", title)
		}
		return
	}
	if atts == nil {
		atts = []store.MailAttachment{}
	}
	mail, err := mdb.InsertMail(context.Background(), store.MailDraft{
		AccountID: e.AccountID, Sender: "系统", Title: title, Body: body, Attachments: atts,
	})
	if err != nil {
		if w.log != nil {
			w.log.Warn("mail insert", "account", e.AccountID, "err", err)
		}
		return
	}
	w.send(e, proto.CmdS2CMailNotify, 0, proto.MailNotify{
		ID: mail.ID, Title: mail.Title, Msg: "新邮件：" + mail.Title,
	})
}

func (w *World) onMailList(sess *net.Session, f proto.Frame) {
	seq := f.Seq
	w.post(func(w *World) {
		e := w.playerOf(sess)
		if e == nil {
			_ = sess.Send(proto.CmdS2CMailList, seq, proto.MailList{Msg: msgNotInGame, Mails: []proto.MailEntry{}})
			return
		}
		mdb := w.mailStore()
		if mdb == nil {
			_ = sess.Send(proto.CmdS2CMailList, seq, proto.MailList{OK: true, Msg: msgOK, Mails: []proto.MailEntry{}})
			return
		}
		ctx := context.Background()
		unread, err := w.mailUnread(ctx, e.AccountID)
		if err != nil {
			_ = sess.Send(proto.CmdS2CMailList, seq, proto.MailList{Msg: err.Error(), Mails: []proto.MailEntry{}})
			return
		}
		rows, err := mdb.ListMails(ctx, e.AccountID, mailListLimit)
		if err != nil {
			_ = sess.Send(proto.CmdS2CMailList, seq, proto.MailList{Msg: err.Error(), Mails: []proto.MailEntry{}})
			return
		}
		pending, err := mdb.PendingMails(ctx, e.AccountID)
		if err != nil {
			_ = sess.Send(proto.CmdS2CMailList, seq, proto.MailList{Msg: err.Error(), Mails: []proto.MailEntry{}})
			return
		}
		plan := w.planMail(e, pending)
		now := time.Now()
		out := make([]proto.MailEntry, 0, len(rows))
		for _, m := range rows {
			row := protoMail(m)
			row.SkipReason = plan.skips[m.ID]
			if w.content != nil {
				row.ExpiresIn = mailTTL(m, w.content.MailDays, now)
			}
			out = append(out, row)
		}
		_ = sess.Send(proto.CmdS2CMailList, seq, proto.MailList{OK: true, Msg: msgOK, Mails: out, Unread: unread, Preview: &plan.preview})
	})
}

func (w *World) onMailClaim(sess *net.Session, f proto.Frame) {
	var req proto.MailClaimReq
	if err := json.Unmarshal(f.Payload, &req); err != nil {
		_ = sess.Send(proto.CmdS2CMailClaim, f.Seq, proto.MailClaimResult{Msg: msgBadPayload})
		return
	}
	seq := f.Seq
	w.post(func(w *World) {
		e := w.playerOf(sess)
		res := w.mailAction(e, req)
		_ = sess.Send(proto.CmdS2CMailClaim, seq, res)
		if res.OK && req.Action != "deleteRead" {
			w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
		}
	})
}

// tryClaimMail grants attachments once: fit check → mutate bag → conditional
// claim + SavePlayer in one SQLite transaction. A second call is rejected.
func (w *World) tryClaimMail(e *Entity, mailID int64) (bool, string) {
	if e == nil {
		return false, msgNotInGame
	}
	if e.Dead {
		return false, msgDead
	}
	if mailID <= 0 {
		return false, msgMailMissing
	}
	mdb := w.mailStore()
	if mdb == nil {
		return false, msgMailNoStore
	}
	mail, err := mdb.GetMail(context.Background(), mailID, e.AccountID)
	if errors.Is(err, store.ErrMailNotFound) {
		return false, msgMailMissing
	}
	if err != nil {
		return false, err.Error()
	}
	if mail.IsClaimed {
		return false, msgMailClaimed
	}
	next := *e
	if msg := w.applyMail(&next, mail); msg != msgOK {
		return false, msg
	}
	return w.commitMail(e, &next, []int64{mail.ID})
}

// Only mutate a staging copy: a later attachment can fail after an earlier one fits.
func (w *World) applyMail(e *Entity, mail store.Mail) string {
	gold := e.Gold
	for _, a := range mail.Attachments {
		if a.Gold < 0 || gold+a.Gold < gold {
			return "金币超出上限"
		}
		gold += a.Gold
		if a.TplID <= 0 || a.Count <= 0 {
			continue
		}
		if !w.addItem(e, Item{TplID: a.TplID, Count: a.Count, Level: a.Level, Exc: append([]string(nil), a.Exc...), Luck: a.Luck, Pity: a.Pity, Reforge: a.Reforge}) {
			return msgBagFull
		}
	}
	e.ach.Earned += gold - e.Gold
	e.Gold = gold
	return msgOK
}

func (w *World) commitMail(live, next *Entity, ids []int64) (bool, string) {
	if err := w.mailStore().ClaimMailsWithPlayer(context.Background(), ids, live.AccountID, w.snapshotPlayer(next)); err != nil {
		return false, claimErrMsg(err)
	}
	*live = *next
	return true, msgOK
}

func claimErrMsg(err error) string {
	switch {
	case errors.Is(err, store.ErrAlreadyClaimed):
		return msgMailClaimed
	case errors.Is(err, store.ErrMailNotFound):
		return msgMailMissing
	default:
		return err.Error()
	}
}

func mailTTL(m store.Mail, days int, now time.Time) *int64 {
	if days <= 0 || (!m.IsClaimed && len(m.Attachments) > 0) {
		return nil
	}
	created, err := time.Parse(time.DateTime, m.CreatedAt)
	if err != nil {
		return nil
	}
	seconds := max(int64(0), created.AddDate(0, 0, days).Unix()-now.Unix())
	return &seconds
}

func protoMail(m store.Mail) proto.MailEntry {
	atts := make([]proto.MailAttachment, 0, len(m.Attachments))
	for _, a := range m.Attachments {
		atts = append(atts, proto.MailAttachment{Gold: a.Gold, TplID: a.TplID, Count: a.Count, Level: a.Level, Exc: a.Exc, Luck: a.Luck})
	}
	return proto.MailEntry{
		ID: m.ID, Sender: m.Sender, Title: m.Title, Body: m.Body,
		Attachments: atts, IsRead: m.IsRead, IsClaimed: m.IsClaimed, CreatedAt: m.CreatedAt,
	}
}

// mailRewardTitle is used when event loot cannot fit in the bag.
func mailRewardTitle(eventName string) string {
	if eventName == "" {
		return "活动奖励"
	}
	return fmt.Sprintf("%s奖励", eventName)
}
