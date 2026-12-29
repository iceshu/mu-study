package game

import (
	"context"
	"fmt"
	"path/filepath"
	"testing"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

func TestGuildShop(t *testing.T) {
	cfg := defaultGuildConfig()
	cfg.CreateGold = 0
	dir := filepath.Join(moduleRoot(t), "configs")
	content, err := LoadContent(dir)
	if err != nil {
		t.Fatal(err)
	}
	if err = cfg.LoadShop(filepath.Join(dir, "guildshop.yaml"), content.Items); err != nil {
		t.Fatal(err)
	}
	r, db := newGuildTestRealm(t, cfg)
	ctx := context.Background()
	a, err := db.Create(ctx, "chief", "h", 1)
	if err != nil {
		t.Fatal(err)
	}
	m, err := db.Create(ctx, "mate", "h", 1)
	if err != nil {
		t.Fatal(err)
	}
	g, err := db.CreateGuild(ctx, store.GuildCreate{Name: "星辰", LeaderAccountID: a.ID})
	if err != nil {
		t.Fatal(err)
	}
	if _, err = db.AddMember(ctx, store.GuildAddMember{GuildID: g.ID, AccountID: m.ID, MaxMembers: 10}); err != nil {
		t.Fatal(err)
	}
	callWorld(t, r.World("lorencia"), func(w *World) error {
		chief := socialPlayer(w, "chief", a.ID, classWarrior, 100, 30, 30)
		mate := socialPlayer(w, "mate", m.ID, classMage, 100, 31, 30)
		out := socialPlayer(w, "out", m.ID+1, classMage, 100, 32, 30)
		chief.sess, mate.sess = &net.Session{}, &net.Session{}
		r.guilds.bind(chief)
		r.guilds.bind(mate)
		var failure error
		act := func(who *Entity, action string, id int, want bool) {
			res := w.guildShop(who, proto.GuildShopReq{GuildID: g.ID, Action: action, ID: id})
			if res.OK != want && failure == nil {
				failure = fmt.Errorf("%s %s %d: %+v", who.Name, action, id, res)
			}
		}
		act(out, "learn", 1, false)
		act(mate, "buy", 201, false)
		act(chief, "learn", 1, false)
		today := dailyDate(time.Now())
		if _, _, _, err := db.Donate(ctx, a.ID, g.ID, today, 3, 90); err != nil {
			return err
		}
		act(chief, "buy", 202, false)
		act(chief, "stock", 201, true)
		act(out, "take", 201, false)
		act(mate, "take", 201, true)
		act(mate, "take", 201, false)
		if _, _, _, err := db.Donate(ctx, a.ID, g.ID, today, 3, 400); err != nil {
			return err
		}
		act(mate, "learn", 1, false)
		act(chief, "learn", 2, false)
		act(chief, "learn", 1, true)
		act(chief, "learn", 1, false)
		act(chief, "learn", 2, true)
		act(chief, "learn", 3, false)
		act(chief, "buy", 201, true)
		act(chief, "buy", 201, true)
		act(chief, "buy", 201, false)
		act(chief, "stock", 201, false)
		if failure != nil {
			return failure
		}
		sync, err := r.guilds.syncOf(g.ID)
		if err != nil {
			return err
		}
		if sync.Level != 3 || sync.Supply.Funds != 210 || sync.ExpBonusPct != 5 || sync.Supply.Offers[0].Stock != 0 {
			return fmt.Errorf("sync %+v", sync.Supply)
		}
		for _, row := range sync.Members {
			if row.AccountID == a.ID && (row.Contribution != 490 || row.Balance != 400 || row.Bought[201] != 3) {
				return fmt.Errorf("balance %+v", row)
			}
		}
		for id, n := range map[int64]int{m.ID: 1, a.ID: 2} {
			mails, err := db.ListMails(ctx, id, 10)
			if err != nil || len(mails) != n || mails[0].Attachments[0].TplID != 201 {
				return fmt.Errorf("delivery %+v %v", mails, err)
			}
		}
		w.grantExp(mate, 100)
		w.grantExp(out, 100)
		if mate.Exp != 105 || out.Exp != 100 || r.guilds.goldPct(m.ID) != 5 {
			return fmt.Errorf("benefit %d %d", mate.Exp, out.Exp)
		}
		if w.guildLeave(mate) != msgOK || r.guilds.goldPct(m.ID) != 0 {
			return fmt.Errorf("left with bonus")
		}
		tomorrow := dailyDate(time.Now().Add(24 * time.Hour))
		_, err = db.ChangeSupply(ctx, g.ID, a.ID, tomorrow, cfg.changeSupply(proto.GuildShopReq{Action: "buy", ID: 201}))
		return err
	})
}
