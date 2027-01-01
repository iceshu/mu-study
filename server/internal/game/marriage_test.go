package game

import (
	"context"
	"fmt"
	"testing"
	"time"

	"mirserver/internal/conf"
	"mirserver/internal/net"
	"mirserver/internal/store"
)

func TestMarriageLifecycle(t *testing.T) {
	b, reopen := friendFixture(t, 2)
	var content Content
	if err := content.loadMarriage("../../configs/marriage.yaml"); err != nil {
		t.Fatal(err)
	}
	c := content.Marriage
	if err := b.initMarriage(c); err != nil {
		t.Fatal(err)
	}
	parties := newPartyBook()
	w := &World{mapID: "home", terrain: loadNewbie(t), realm: &Realm{friends: b, parties: parties, defs: map[string]conf.MapDef{"home": {}}}}
	a, z := b.users[1], b.users[2]
	a.session = &net.Session{}
	a.level = 50
	a.world = w
	a.x, a.y = w.terrain.Spawn()
	z.level = 50
	z.world = w
	now := int64(1700000000)
	p := store.FriendPair{Lo: 1, Hi: 2, Sender: mutual, Points: c.Points}
	a.pairs[2] = p
	z.pairs[1] = p
	if b.eligible(1, 2, now) == "" {
		t.Fatal("offline")
	}
	z.session = &net.Session{}
	a.level = 49
	if b.eligible(1, 2, now) == "" {
		t.Fatal("level")
	}
	a.level = 50
	p.Points--
	a.pairs[2] = p
	if b.eligible(1, 2, now) == "" {
		t.Fatal("intimacy")
	}
	p.Points++
	a.pairs[2] = p
	if b.eligible(1, 2, now) != "" {
		t.Fatal("eligible")
	}
	one := &Entity{AccountID: 1, Name: a.name, Level: 50, X: a.x, Y: a.y}
	two := &Entity{AccountID: 2, Name: z.name, Level: 50}
	act := func(e *Entity, action, expect string) marriageEffect {
		t.Helper()
		var fx marriageEffect
		name := b.users[3-e.AccountID].name
		if msg := b.marriageAction(w, e, action, name, now, &fx); msg != expect {
			t.Fatalf("%s: %s expected %s", action, msg, expect)
		}
		return fx
	}
	act(two, "accept", "求婚已失效")
	act(one, "propose", "求婚已送达，有效期两分钟")
	act(two, "decline", "已婉拒")
	act(two, "accept", "求婚已失效")
	act(one, "propose", "求婚已送达，有效期两分钟")
	now += 120
	act(two, "accept", "求婚已失效")
	act(one, "propose", "求婚已送达，有效期两分钟")
	act(two, "accept", msgNotEnoughGold)
	two.Gold = c.Wedding
	a.level = 49
	act(two, "accept", "双方需达到 50 级")
	a.level = 50
	if fx := act(two, "accept", "喜结良缘"); fx.announcement == "" || two.Gold != 0 || b.bonds[1].Partner != 2 || b.eligible(1, 2, now) == "" {
		t.Fatal("wedding")
	}
	if w.coupleBonus(2) != 0 {
		t.Fatal("not party")
	}
	parties.byAccount[1] = &party{}
	parties.byAccount[2] = parties.byAccount[1]
	if w.coupleBonus(2) != c.Bonus {
		t.Fatal("party bonus")
	}
	b.tick(parties, time.Unix(now, 0))
	b.tick(parties, time.Unix(now+int64(b.cfg.Seconds), 0))
	if a.pairs[2].Points != c.Points+b.cfg.Points {
		t.Fatal("party intimacy")
	}
	a.world = &World{instance: true}
	act(two, "teleport", "副本内不可传送")
	if w.coupleBonus(2) != 0 {
		t.Fatal("remote bonus")
	}
	a.world = w
	if fx := act(two, "teleport", "同心传送"); fx.jump != w || fx.x != a.x || fx.y != a.y {
		t.Fatal("jump")
	}
	rows, err := b.db.Marriages()
	if err != nil || rows[2].NextJump != now+c.Jump || rows[1].Partner != 2 {
		t.Fatal("persisted jump", err)
	}
	act(two, "teleport", "传送冷却中")
	act(two, "divorce", "离婚冷却中")
	now += c.Jump
	act(two, "teleport", "同心传送")
	act(two, "claim", "尚未到纪念日")
	now += 86400 * c.Days
	act(two, "claim", fmt.Sprintf("纪念日奖励 · %d 金币", c.Reward))
	act(two, "claim", "尚未到纪念日")
	saved, err := b.db.LoadPlayer(context.Background(), 2)
	if err != nil || saved.Gold != c.Reward {
		t.Fatal(err, saved.Gold)
	}
	act(two, "bond", "亲密度任务未完成")
	p.Points += 23
	a.pairs[2], z.pairs[1] = p, p
	act(two, "bond", "同心任务 ×2 · 10000 金币")
	act(two, "bond", "亲密度任务未完成")
	rows, err = b.db.Marriages()
	saved, loadErr := b.db.LoadPlayer(context.Background(), 2)
	if err != nil || loadErr != nil || saved.Gold != c.Reward+10000 || b.bondProgress(rows[2], p.Points) != 3 || b.bondProgress(rows[1], p.Points) != 23 {
		t.Fatal("individual bond payout and rollover", err, loadErr)
	}
	act(one, "divorce", msgNotEnoughGold)
	one.Gold = c.Divorce
	z.session = nil
	act(one, "divorce", "姻缘已解除")
	z.session = &net.Session{}
	if one.Gold != 0 || b.eligible(1, 2, now) == "" || b.eligible(1, 2, now+c.Remarry) != "" {
		t.Fatal("remarriage")
	}
	b = reopen()
	if err := b.initMarriage(c); err != nil || b.bonds[2].Remarry != now+c.Remarry || b.bonds[1].Partner != 0 {
		t.Fatal("persistence", err)
	}
}
