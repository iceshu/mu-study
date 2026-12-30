package game

import (
	"context"
	"mirserver/internal/store"
	"path/filepath"
	"testing"
	"time"
)

func TestFishContestWindow(t *testing.T) {
	c := loadTestContent(t).FishContest
	start := time.Date(2027, 1, 3, 23, 0, 0, 0, shanghai)
	end := start.Add(15 * time.Minute)
	for _, tc := range []struct {
		at        time.Time
		end, left int64
	}{
		{start.Add(-1), 0, 1}, {start, end.Unix(), 900}, {end.Add(-1), end.Unix(), 1}, {end, 0, 2700}, {start.Add(time.Hour), end.Unix() + 3600, 900},
	} {
		if e, l := c.window(tc.at); e != tc.end || l != tc.left {
			t.Errorf("%v got %d %d", tc.at, e, l)
		}
	}
}

func TestFishContestMaxTieAndMail(t *testing.T) {
	ctx := context.Background()
	db, err := store.OpenSQLite(ctx, filepath.Join(t.TempDir(), "fish.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	c := loadTestContent(t)
	c.Weekly = WeeklyConfig{}
	w := &World{players: db, content: c}
	r := &Realm{players: db, content: c, log: discardLog()}
	start := time.Date(2027, 1, 3, 23, 0, 0, 0, shanghai)
	end := start.Add(15 * time.Minute)
	var players []*Entity
	catch := func(e *Entity, at time.Time, g int) {
		t.Helper()
		if err := w.persistWeekly(e, at, store.WeeklyScore{Fish: g}); err != nil {
			t.Fatal(err)
		}
	}
	for i, name := range []string{"Alpha", "Bravo", "Charlie", "Delta"} {
		p, err := db.Create(ctx, name, "hash", 1)
		if err != nil {
			t.Fatal(err)
		}
		e := &Entity{AccountID: p.ID, Name: p.Username, Class: 1, Level: 1}
		players = append(players, e)
		catch(e, start, []int{500, 700, 500, 450}[i])
		catch(e, end.Add(-1), 400)
		catch(e, end, 9000)
	}
	r.settleFish(end.Add(-1))
	board := w.fishContest(players[3].AccountID, start)
	top := board["top"].([]store.FishPlace)
	if len(top) != 3 || top[0].Grams != 700 || top[1].ID != players[0].AccountID || board["me"].(store.FishPlace).Rank != 4 {
		t.Fatal(board)
	}
	catch(players[3], start.Add(time.Hour), 800)
	r.settleFish(end)
	catch(players[3], start, 9999)
	r.settleFish(end.Add(time.Minute))
	for i, g := range []int{8000, 12000, 5000, 0} {
		mails, err := db.ListMails(ctx, players[i].AccountID, 10)
		if err != nil {
			t.Fatal(err)
		}
		if g == 0 && len(mails) == 0 {
			continue
		}
		if len(mails) != 1 || len(mails[0].Attachments) != 1 || mails[0].Attachments[0].Gold != g {
			t.Fatal(i, mails)
		}
	}
	rows, err := db.FishPlaces(end.Unix()+3600, 0)
	if err != nil || len(rows) != 1 || rows[0].Grams != 800 {
		t.Fatal(rows, err)
	}
}
