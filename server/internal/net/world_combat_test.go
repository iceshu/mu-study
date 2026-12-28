package net_test

import (
	"context"
	"encoding/json"
	"io"
	"log/slog"
	"path/filepath"
	"strconv"
	"sync"
	"testing"
	"time"

	"nhooyr.io/websocket"

	"mirserver/internal/conf"
	"mirserver/internal/game"
	gamenet "mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

// TestWorldCombat walks a geared knight south from Lorencia, kills the
// pinned spider, loots the potion, and spends one free point.
func TestWorldCombat(t *testing.T) {
	ctx, cancel := context.WithTimeout(context.Background(), 45*time.Second)
	t.Cleanup(cancel)

	cfg := conf.Config{Listen: "127.0.0.1:0", WSPath: "/ws", HeartbeatTimeoutSec: 90,
		DefaultMap: "lorencia", Maps: []conf.MapDef{{ID: "lorencia", Path: "configs/maps/lorencia.tmj"}}}
	cfg.Normalize()
	maps, err := game.LoadMaps(cfg.Maps, moduleRoot(t))
	if err != nil {
		t.Fatal(err)
	}
	content, err := game.LoadContent(filepath.Join(moduleRoot(t), "configs"))
	if err != nil {
		t.Fatal(err)
	}
	// The potion is a 60% roll in monsters.yaml; pin it so the test checks
	// looting, not luck.
	spiderTpl := content.Monsters[1]
	spiderTpl.Drops = []game.DropTpl{{TplID: 101, Count: 1, Chance: 1}}
	content.Monsters[1] = spiderTpl
	log := slog.New(slog.NewTextHandler(io.Discard, nil))
	srv := gamenet.New(cfg, store.NewMemory(), log)
	realm, err := game.NewRealm(game.RealmOptions{
		Maps: maps, DefaultMap: cfg.DefaultMap, Accounts: srv.Accounts(),
		Players: store.NewMemory(), Content: content, Log: log,
	})
	if err != nil {
		t.Fatal(err)
	}
	realm.Register(srv)
	t.Cleanup(realm.Stop)
	addr, err := srv.Start()
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() {
		sctx, scancel := context.WithTimeout(context.Background(), 3*time.Second)
		defer scancel()
		_ = srv.Shutdown(sctx)
	})
	waitHealth(t, "http://"+addr+"/healthz")

	conn := dial(t, ctx, addr)
	defer conn.Close(websocket.StatusNormalClosure, "bye")

	user := "hero" + strconv.FormatInt(time.Now().UnixNano(), 36)
	token := loginUser(t, ctx, conn, user)
	c := newCombatClient(t, ctx, conn)

	c.write(proto.CmdC2SEnterGame, 1, proto.EnterGameReq{Token: token})
	entered := decodeEnter(t, c.wait(5*time.Second, "enter", func(f proto.Frame) bool {
		return f.Cmd == proto.CmdS2CEnterGameResult && f.Seq == 1
	}))
	if !entered.body.OK || entered.body.X != 50 || entered.body.Y != 55 || entered.body.MapID != "lorencia" {
		t.Fatalf("enter %+v", entered.body)
	}
	playerID := entered.body.EntityID

	seen := decodeAOI(t, c.wait(5*time.Second, "spawn", func(f proto.Frame) bool {
		return f.Cmd == proto.CmdS2CAOIspawn
	}))
	spider := findAOI(seen, 1, 50, 68)
	if spider.ID == 0 || spider.Kind != "monster" || spider.MaxHP != 30 || spider.HP != 30 {
		t.Fatalf("pinned spider missing in %+v", seen.Entities)
	}

	c.write(proto.CmdC2SNpcTalk, 20, proto.NpcTalkReq{NpcID: 3})
	var dlg proto.NpcDialog
	if err := json.Unmarshal(c.wait(5*time.Second, "talk", func(f proto.Frame) bool {
		return f.Cmd == proto.CmdS2CNpcDialog && f.Seq == 20
	}).Payload, &dlg); err != nil {
		t.Fatal(err)
	}
	if !dlg.OK || dlg.NpcID != 3 || dlg.Name != "酒吧老板" {
		t.Fatalf("bar %+v", dlg)
	}
	c.write(proto.CmdC2SQuestAccept, 21, proto.QuestIDReq{QuestID: 1})
	var quest proto.QuestResult
	if err := json.Unmarshal(c.wait(5*time.Second, "quest", func(f proto.Frame) bool {
		return f.Cmd == proto.CmdS2CQuestResult && f.Seq == 21
	}).Payload, &quest); err != nil {
		t.Fatal(err)
	}
	if !quest.OK {
		t.Fatalf("accept %+v", quest)
	}

	c.write(proto.CmdC2SAttack, 100, proto.AttackReq{TargetID: spider.ID, SkillID: 0})
	miss := decodeAttackResult(t, c.wait(5*time.Second, "range", func(f proto.Frame) bool {
		return f.Cmd == proto.CmdS2CAttackResult && f.Seq == 100
	}))
	if miss.OK || miss.Msg != "out of range" || c.countDamage(spider.ID) != 0 {
		t.Fatalf("range %+v hits=%d", miss, c.countDamage(spider.ID))
	}

	c.write(proto.CmdC2SMove, 50, proto.MoveReq{Path: vLine(50, 55, 67)})
	moved := decodeMoveResult(t, c.wait(5*time.Second, "move", func(f proto.Frame) bool {
		return f.Cmd == proto.CmdS2CMoveResult && f.Seq == 50
	}))
	if !moved.body.OK {
		t.Fatalf("move %+v", moved.body)
	}
	time.Sleep(2500 * time.Millisecond)

	hit := false
	seq := uint32(100)
	deadline := time.Now().Add(15 * time.Second)
	for time.Now().Before(deadline) && !hit {
		c.maybeHeartbeat()
		seq++
		c.write(proto.CmdC2SAttack, seq, proto.AttackReq{TargetID: spider.ID, SkillID: 0})
		res := decodeAttackResult(t, c.wait(5*time.Second, "swing", func(f proto.Frame) bool {
			return f.Cmd == proto.CmdS2CAttackResult && f.Seq == seq
		}))
		if res.OK {
			hit = true
			seq++
			c.write(proto.CmdC2SAttack, seq, proto.AttackReq{TargetID: spider.ID, SkillID: 0})
			second := decodeAttackResult(t, c.wait(5*time.Second, "cooldown", func(f proto.Frame) bool {
				return f.Cmd == proto.CmdS2CAttackResult && f.Seq == seq
			}))
			if second.OK || second.Msg != "skill cooling" {
				t.Fatalf("cooldown %+v", second)
			}
			break
		}
		if res.Msg != "out of range" && res.Msg != "skill cooling" {
			t.Fatalf("approach %+v", res)
		}
		time.Sleep(200 * time.Millisecond)
	}
	if !hit {
		t.Fatal("never reached the spider")
	}

	killBy := time.Now().Add(20 * time.Second)
	for time.Now().Before(killBy) && !c.hasDie(spider.ID) {
		c.maybeHeartbeat()
		seq++
		c.write(proto.CmdC2SAttack, seq, proto.AttackReq{TargetID: spider.ID, SkillID: 0})
		res := decodeAttackResult(t, c.wait(5*time.Second, "kill swing", func(f proto.Frame) bool {
			return f.Cmd == proto.CmdS2CAttackResult && f.Seq == seq
		}))
		if !res.OK && res.Msg != "skill cooling" && res.Msg != "invalid target" && res.Msg != "out of range" {
			t.Fatalf("kill swing %+v", res)
		}
		time.Sleep(650 * time.Millisecond)
	}
	if !c.hasDie(spider.ID) {
		t.Fatal("spider did not die")
	}
	hits := 0
	c.each(func(f proto.Frame) {
		if f.Cmd != proto.CmdS2CDamage {
			return
		}
		var body proto.Damage
		if json.Unmarshal(f.Payload, &body) != nil || body.AttackerID != playerID || body.TargetID != spider.ID {
			return
		}
		if body.Miss || body.Amount == 0 {
			return
		}
		if body.Amount < 3 || body.Amount > 10 {
			t.Errorf("hit %d outside 3..10", body.Amount)
		}
		hits++
	})
	if hits < 1 {
		t.Fatal("no damage frames")
	}

	var gain proto.ExpGain
	if err := json.Unmarshal(c.wait(5*time.Second, "exp", func(f proto.Frame) bool {
		return f.Cmd == proto.CmdS2CExpGain
	}).Payload, &gain); err != nil {
		t.Fatal(err)
	}
	if gain.EntityID != playerID || !gain.LeveledUp || gain.Level != 2 || gain.Exp != 0 || gain.FreePoints != 5 || gain.Atk != 11 || gain.Def != 30 || gain.MaxHP != 185 || gain.Str != 28 {
		t.Fatalf("exp %+v", gain)
	}

	var loot proto.DropSpawn
	if err := json.Unmarshal(c.wait(5*time.Second, "drop", func(f proto.Frame) bool {
		return f.Cmd == proto.CmdS2CDropSpawn
	}).Payload, &loot); err != nil {
		t.Fatal(err)
	}
	var potion proto.DropInfo
	for _, d := range loot.Drops {
		if d.TplID == 101 {
			potion = d
		}
	}
	if potion.ID == 0 || potion.Count != 1 {
		t.Fatalf("potion missing in %+v", loot.Drops)
	}
	c.write(proto.CmdC2SPickUp, 210, proto.PickUpReq{DropID: potion.ID})
	var picked proto.PickUpResult
	if err := json.Unmarshal(c.wait(5*time.Second, "pickup", func(f proto.Frame) bool {
		return f.Cmd == proto.CmdS2CPickUpResult && f.Seq == 210
	}).Payload, &picked); err != nil {
		t.Fatal(err)
	}
	if !picked.OK || picked.TplID != 101 {
		t.Fatalf("pickup %+v", picked)
	}
	c.write(proto.CmdC2SUseItem, 211, proto.UseItemReq{TplID: 101})
	var used proto.AttrSync
	if err := json.Unmarshal(c.wait(5*time.Second, "use", func(f proto.Frame) bool {
		return f.Cmd == proto.CmdS2CAttrSync && f.Seq == 211
	}).Payload, &used); err != nil {
		t.Fatal(err)
	}
	if used.EntityID != playerID || used.HP != used.MaxHP || used.MaxHP != 185 {
		t.Fatalf("use %+v", used)
	}

	c.write(proto.CmdC2SAddStatPoint, 220, proto.AddStatReq{Stat: "str"})
	var spent proto.AddStatResult
	if err := json.Unmarshal(c.wait(5*time.Second, "stat", func(f proto.Frame) bool {
		return f.Cmd == proto.CmdS2CAddStatResult && f.Seq == 220
	}).Payload, &spent); err != nil {
		t.Fatal(err)
	}
	if !spent.OK || spent.Str != 29 || spent.FreePoints != 4 || spent.Agi != 20 || spent.Vit != 25 || spent.Ene != 10 {
		t.Fatalf("stat %+v", spent)
	}
}

func vLine(x, y0, y1 int) []proto.Point {
	path := make([]proto.Point, 0, 16)
	step := 1
	if y1 < y0 {
		step = -1
	}
	for y := y0; y != y1+step; y += step {
		path = append(path, proto.Point{X: x, Y: y})
	}
	return path
}

func decodeAOI(t *testing.T, f proto.Frame) proto.AOISpawn {
	t.Helper()
	var body proto.AOISpawn
	if err := json.Unmarshal(f.Payload, &body); err != nil {
		t.Fatal(err)
	}
	return body
}

func findAOI(sp proto.AOISpawn, tpl, x, y int) proto.AOIEntity {
	for _, e := range sp.Entities {
		if e.TplID == tpl && e.X == x && e.Y == y {
			return e
		}
	}
	return proto.AOIEntity{}
}

func decodeAttackResult(t *testing.T, f proto.Frame) proto.AttackResult {
	t.Helper()
	var body proto.AttackResult
	if err := json.Unmarshal(f.Payload, &body); err != nil {
		t.Fatal(err)
	}
	return body
}

type combatClient struct {
	t      *testing.T
	ctx    context.Context
	conn   *websocket.Conn
	log    *frameLog
	seq    uint32
	lastHB time.Time
}

type frameLog struct {
	mu     sync.Mutex
	frames []stampedFrame
}

type stampedFrame struct {
	at time.Time
	f  proto.Frame
}

func newCombatClient(t *testing.T, ctx context.Context, conn *websocket.Conn) *combatClient {
	t.Helper()
	c := &combatClient{
		t: t, ctx: ctx, conn: conn,
		log: &frameLog{},
		seq: 1000,
	}
	go c.collect()
	return c
}

func (c *combatClient) collect() {
	for {
		typ, data, err := c.conn.Read(c.ctx)
		if err != nil {
			return
		}
		if typ != websocket.MessageBinary {
			continue
		}
		f, err := proto.Decode(data)
		if err != nil {
			return
		}
		c.log.mu.Lock()
		c.log.frames = append(c.log.frames, stampedFrame{at: time.Now(), f: f})
		c.log.mu.Unlock()
	}
}

func (c *combatClient) write(cmd uint16, seq uint32, payload any) {
	c.t.Helper()
	writeFrame(c.t, c.ctx, c.conn, cmd, seq, payload)
}

func (c *combatClient) maybeHeartbeat() {
	if !c.lastHB.IsZero() && time.Since(c.lastHB) < 15*time.Second {
		return
	}
	c.lastHB = time.Now()
	c.seq++
	c.write(proto.CmdHeartbeat, c.seq, struct{}{})
}

func (c *combatClient) wait(timeout time.Duration, desc string, pred func(proto.Frame) bool) proto.Frame {
	c.t.Helper()
	deadline := time.Now().Add(timeout)
	for {
		c.maybeHeartbeat()
		c.log.mu.Lock()
		var found proto.Frame
		ok := false
		for _, s := range c.log.frames {
			if pred(s.f) {
				found = s.f
				ok = true
				break
			}
		}
		c.log.mu.Unlock()
		if ok {
			return found
		}
		if time.Now().After(deadline) {
			c.t.Fatalf("timeout waiting for %s, tail=%s", desc, c.tail())
		}
		select {
		case <-c.ctx.Done():
			c.t.Fatalf("context while waiting for %s: %v tail=%s", desc, c.ctx.Err(), c.tail())
		case <-time.After(20 * time.Millisecond):
		}
	}
}

func (c *combatClient) countDamage(target int64) int {
	n := 0
	c.each(func(f proto.Frame) {
		if f.Cmd != proto.CmdS2CDamage {
			return
		}
		var body proto.Damage
		if json.Unmarshal(f.Payload, &body) == nil && body.TargetID == target {
			n++
		}
	})
	return n
}

func (c *combatClient) hasDie(id int64) bool {
	return c.hasCmd(proto.CmdS2CEntityDie, func(f proto.Frame) bool {
		var body proto.EntityDie
		return json.Unmarshal(f.Payload, &body) == nil && body.EntityID == id
	})
}

func (c *combatClient) hasCmd(cmd uint16, pred func(proto.Frame) bool) bool {
	found := false
	c.each(func(f proto.Frame) {
		if f.Cmd == cmd && pred(f) {
			found = true
		}
	})
	return found
}

func (c *combatClient) findDamageAfter(after time.Time, pred func(proto.Damage) bool) (proto.Damage, bool) {
	var found proto.Damage
	ok := false
	c.log.mu.Lock()
	defer c.log.mu.Unlock()
	for _, s := range c.log.frames {
		if s.at.Before(after) || s.f.Cmd != proto.CmdS2CDamage {
			continue
		}
		var body proto.Damage
		if json.Unmarshal(s.f.Payload, &body) == nil && pred(body) {
			found = body
			ok = true
		}
	}
	return found, ok
}

func (c *combatClient) receivedAt(f proto.Frame) time.Time {
	c.log.mu.Lock()
	defer c.log.mu.Unlock()
	for _, s := range c.log.frames {
		if s.f.Cmd == f.Cmd && s.f.Seq == f.Seq && string(s.f.Payload) == string(f.Payload) {
			return s.at
		}
	}
	return time.Time{}
}

func (c *combatClient) each(fn func(proto.Frame)) {
	c.log.mu.Lock()
	defer c.log.mu.Unlock()
	for _, s := range c.log.frames {
		fn(s.f)
	}
}

func (c *combatClient) tail() string {
	c.log.mu.Lock()
	defer c.log.mu.Unlock()
	start := 0
	if n := len(c.log.frames); n > 15 {
		start = n - 15
	}
	buf := make([]byte, 0, 64)
	for _, s := range c.log.frames[start:] {
		buf = append(buf, ' ')
		buf = append(buf, []byte(itoa(int(s.f.Cmd)))...)
	}
	return string(buf)
}

func itoa(n int) string {
	if n == 0 {
		return "0"
	}
	var b [8]byte
	i := len(b)
	for n > 0 {
		i--
		b[i] = byte('0' + n%10)
		n /= 10
	}
	return string(b[i:])
}
