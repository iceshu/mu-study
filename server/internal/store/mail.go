package store

import (
	"context"
	"errors"
)

var (
	// ErrAlreadyClaimed means the mail attachment was already taken.
	ErrAlreadyClaimed = errors.New("mail already claimed")
	// ErrMailNotFound means the mail id is missing or not owned by the account.
	ErrMailNotFound = errors.New("mail not found")
)

// MailAttachment is one item attached to a system mail.
type MailAttachment struct {
	Pity    int           `json:"pity,omitempty"`
	Reforge *ReforgeState `json:"reforge,omitempty"`
	Gold    int           `json:"gold,omitempty"`
	TplID   int           `json:"tplId"`
	Count   int           `json:"count"`
	Level   int           `json:"level,omitempty"`
	Exc     []string      `json:"exc,omitempty"`
	Luck    bool          `json:"luck,omitempty"`
}

// Mail is one inbox row. Attachments is empty when the mail is text-only or
// after a successful claim (the stored JSON is kept for history; IsClaimed
// is the source of truth for whether it may be taken again).
type Mail struct {
	ID          int64            `json:"id"`
	AccountID   int64            `json:"accountId"`
	Sender      string           `json:"sender"`
	Title       string           `json:"title"`
	Body        string           `json:"body"`
	Attachments []MailAttachment `json:"attachments"`
	IsRead      bool             `json:"isRead"`
	IsClaimed   bool             `json:"isClaimed"`
	CreatedAt   string           `json:"createdAt"`
}

// MailDraft is the input for InsertMail.
type MailDraft struct {
	AccountID   int64
	Sender      string
	Title       string
	Body        string
	Attachments []MailAttachment
}

// MailStore persists system mail. Implementations must claim attachments
// at most once (conditional update) and, when giving items, do so in the
// same database transaction as the claim flag.
type MailStore interface {
	InsertMail(ctx context.Context, draft MailDraft) (Mail, error)
	ListMails(ctx context.Context, accountID int64, limit int) ([]Mail, error)
	GetMail(ctx context.Context, mailID, accountID int64) (Mail, error)
	// ClaimWithPlayer marks the mail claimed (is_claimed=0 → 1) and upserts
	// the player document in one transaction. A second call returns
	// ErrAlreadyClaimed and leaves player data unchanged.
	ClaimWithPlayer(ctx context.Context, mailID, accountID int64, data PlayerData) error
	CountUnclaimed(ctx context.Context, accountID int64) (int, error)
}
