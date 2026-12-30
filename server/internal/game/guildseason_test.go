package game

import (
	"context"
	"fmt"
	"os"
	"path/filepath"
	"testing"
	"time"

	"mirserver/internal/store"
)

func TestGuildSeason(t *testing.T) {
	cfg := defaultGuildConfig()
	if err := cfg.LoadSeason(filepath.Join(moduleRoot(t), "configs/guildseason.yaml")); err != nil {
		t.Fatal(err)
	}
	r, db := newGuildTestRealm(t, cfg)
	ctx := context.Background()
	now := time.Now().In(shanghai)
	next := time.Date(now.Year(), now.Month()+1, 1, 0, 0, 0, 0, shanghai)
	day := dailyDate(now)
	var guilds []store.Guild
	var ids []int64
	for i := 0; i < 5; i++ {
		name := fmt.Sprintf("guild%d", i)
		a, err := db.Create(ctx, name, "h", 1)
		if err != nil {
			t.Fatal(err)
		}
		ids = append(ids, a.ID)
		if i == 4 {
			break
		}
		g, err := db.CreateGuild(ctx, store.GuildCreate{Name: name, LeaderAccountID: a.ID})
		if err != nil {
			t.Fatal(err)
		}
		guilds = append(guilds, g)
		if _, _, _, err = db.Donate(ctx, a.ID, g.ID, day, 1, []int{40, 80, 80, 10}[i]); err != nil {
			t.Fatal(err)
		}
	}
	gid := guilds[0].ID
	if _, err := db.AddMember(ctx, store.GuildAddMember{GuildID: gid, AccountID: ids[4], MaxMembers: 10}); err != nil {
		t.Fatal(err)
	}
	if _, _, _, err := db.Donate(ctx, ids[4], gid, day, 1, 50); err != nil {
		t.Fatal(err)
	}
	if _, _, _, err := db.Donate(ctx, ids[4], gid, day, 1, 50); err == nil {
		t.Fatal("limit")
	}
	snap, err := r.guilds.syncOf(guilds[3].ID)
	if err != nil {
		t.Fatal(err)
	}
	s := snap.Season
	if s == nil || s.Month != ladderSeason(now) || len(s.Top) != 3 || s.Me.Rank != 4 || s.Top[0].Points != 90 || s.Top[1].GuildID != guilds[1].ID {
		t.Fatalf("board %+v", s)
	}
	if err = db.TransferLeader(ctx, gid, ids[0], ids[4]); err != nil {
		t.Fatal(err)
	}
	if _, _, _, err = db.Donate(ctx, ids[3], guilds[3].ID, dailyDate(next), 1, 20); err != nil {
		t.Fatal(err)
	}
	r.settleGuildSeason(next.UTC())
	if _, _, _, err = db.Donate(ctx, ids[1], guilds[1].ID, day, 2, 10); err != nil {
		t.Fatal(err)
	}
	r.settleGuildSeason(next.Add(time.Hour))
	for i, gold := range []int{50000, 60000, 30000, 0, 100000} {
		mail, err := db.ListMails(ctx, ids[i], 10)
		if err != nil {
			t.Fatal(err)
		}
		if gold == 0 && len(mail) == 0 {
			continue
		}
		if len(mail) != 1 || len(mail[0].Attachments) != 1 || mail[0].Attachments[0].Gold != gold {
			t.Fatalf("recipient %d: %+v", i, mail)
		}
	}
	old, err := db.GuildBoard(s.Month, gid)
	if err != nil || len(old) != 0 {
		t.Fatal(old, err)
	}
	fresh, err := r.guilds.seasonBoard(guilds[0], next)
	if err != nil || fresh.Me.Rank != 0 || len(fresh.Top) != 1 || fresh.Top[0].Points != 20 {
		t.Fatal(fresh, err)
	}
}

func TestGuildSeasonConfig(t *testing.T) {
	var cfg GuildConfig
	path := filepath.Join(t.TempDir(), "guildseason.yaml")
	if cfg.LoadSeason(path) == nil {
		t.Fatal("missing config accepted")
	}
	if err := os.WriteFile(path, []byte("leader: [3,2,1]\nmember: [1,2,3]\n"), 0600); err != nil {
		t.Fatal(err)
	}
	if cfg.LoadSeason(path) == nil {
		t.Fatal("invalid awards accepted")
	}
}
