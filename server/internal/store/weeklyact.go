package store

import "context"

type WeeklyActProgress struct {
	Week    string
	Points  int
	Claimed [3]bool
}

// Save the claim flag and its attachment together, including on process restart.
func (s *SQLiteStore) SaveWeeklyAct(p PlayerData, draft MailDraft) (Mail, error) {
	ctx := context.Background()
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return Mail{}, err
	}
	defer tx.Rollback()
	sent, err := commitMarket(ctx, tx, Settlement{Player: &p, Mail: []MailDraft{draft}})
	if err != nil {
		return Mail{}, err
	}
	return sent[0], nil
}
