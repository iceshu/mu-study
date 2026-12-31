package game

import (
	"cmp"
	"fmt"
	"os"
	"slices"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

type WeeklyConfig struct {
	Gold []int `yaml:"gold"`
}

func (c *Content) loadWeekly(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	if err := readYAML(path, &c.Weekly); err != nil {
		return err
	}
	g := c.Weekly.Gold
	if len(g) != 5 || g[0] > 10000000 || g[4] < 1 || !slices.IsSortedFunc(g, func(a, b int) int { return cmp.Compare(b, a) }) {
		return fmt.Errorf("contest.yaml: expected five descending positive gold amounts up to 10000000")
	}
	return nil
}
func (w *World) persistWeekly(e *Entity, now time.Time, d store.WeeklyScore) error {
	db, ok := w.players.(*store.SQLiteStore)
	points := w.content.seasonPoints(d.Race)
	week := ""
	if len(w.content.Weekly.Gold) > 0 {
		week = hallMonday(now).Format(time.DateOnly)
	}
	var fishEnd int64
	if d.Fish > 0 {
		fishEnd, _ = w.content.FishContest.window(now)
	}
	var season store.SpeedEvent
	if d.Fish > 0 && len(w.content.FishSeason) > 0 {
		season = store.FishSeason
	} else if d.Ore > 0 && len(w.content.MineSeason) > 0 {
		season = store.MineSeason
	} else if d.Sprite > 0 && len(w.content.SpriteSeason) > 0 {
		// Only a winning mirror duel gives a positive ladder delta.
		season = store.SpriteSeason
	}
	if !ok || e.AccountID == 0 || (week == "" && points == 0 && fishEnd == 0 && season == "") || d == (store.WeeklyScore{}) {
		return w.persistBag(e)
	}
	if err := db.SaveWeekly(w.snapshotPlayer(e), week, d, raceMonth(now), points, fishEnd, season); err != nil {
		return err
	}
	e.dirty = true
	return nil
}

var weeklyNames = [...]string{"钓鱼", "挖矿", "坐骑竞速", "精灵竞技"}

func weeklyValue(p store.WeeklyScore, i int) int { return [...]int{p.Fish, p.Ore, p.Race, p.Sprite}[i] }

// One ordering for both live results and payout. Only positive results place.
func weeklyBoards(rows []store.WeeklyScore, me int64, winner func(int, int, int64)) (out [4]proto.WeeklyBoard) {
	for i := range out {
		slices.SortFunc(rows, func(a, b store.WeeklyScore) int {
			x, y := weeklyValue(a, i), weeklyValue(b, i)
			if i == 2 {
				x, y = y, x
			}
			return cmp.Or(cmp.Compare(y, x), cmp.Compare(a.ID, b.ID))
		})
		b := &out[i]
		b.Top = []proto.WeeklyRow{}
		rank := 0
		for _, p := range rows {
			score := weeklyValue(p, i)
			if score <= 0 {
				if me == p.ID {
					b.Me.Score = score
				}
				continue
			}
			rank++
			row := proto.WeeklyRow{Rank: rank, Name: p.Name, Score: score}
			if rank <= 5 {
				b.Top = append(b.Top, row)
				if winner != nil {
					winner(i, rank, p.ID)
				}
			}
			if p.ID == me {
				b.Me = row
			}
		}
	}
	return
}
func (c WeeklyConfig) awards(week string, rows []store.WeeklyScore) []store.MailDraft {
	var drafts []store.MailDraft
	weeklyBoards(rows, 0, func(i, rank int, id int64) {
		drafts = append(drafts, store.MailDraft{AccountID: id, Title: fmt.Sprintf("周赛 · %s 第%d名", weeklyNames[i], rank), Body: week + " 周赛已结算，请查收排名奖励。", Attachments: []store.MailAttachment{{Gold: c.Gold[rank-1]}}})
	})
	return drafts
}
func (r *Realm) settleWeekly(now time.Time) {
	db, ok := r.players.(*store.SQLiteStore)
	c := r.currentContent()
	if !ok || c == nil || len(c.Weekly.Gold) == 0 {
		return
	}
	sent, err := db.SettleWeekly(hallMonday(now).Format(time.DateOnly), c.Weekly.awards)
	if err != nil {
		r.log.Error("weekly settlement", "err", err)
		return
	}
	r.notifyMails(sent)
}
func (w *World) onWeekly(s *net.Session, f proto.Frame) {
	w.post(func(w *World) {
		e := w.playerOf(s)
		if e == nil {
			return
		}
		result := proto.WeeklyResult{Msg: "周赛暂未开放"}
		if db, ok := w.players.(*store.SQLiteStore); ok && w.content != nil && len(w.content.Weekly.Gold) > 0 {
			now := time.Now()
			start := hallMonday(now)
			result.Week = start.Format(time.DateOnly)
			rows, err := db.WeeklyScores(result.Week)
			if err != nil {
				result.Msg = "榜单读取失败，请稍后重试"
			} else {
				result.Msg = ""
				result.Gold = w.content.Weekly.Gold
				result.Remaining = start.AddDate(0, 0, 7).Unix() - now.Unix()
				result.Boards = weeklyBoards(rows, e.AccountID, nil)
			}
		}
		w.send(e, proto.CmdS2CWeekly, f.Seq, result)
	})
}
