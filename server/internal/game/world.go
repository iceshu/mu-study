package game

import (
	"context"
	"encoding/json"
	"fmt"
	"log/slog"
	"math/rand/v2"
	"os"
	"runtime/debug"
	"strings"
	"sync"
	"sync/atomic"
	"time"

	"mirserver/internal/account"
	"mirserver/internal/game/aoi"
	gamemap "mirserver/internal/game/map"
	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

const worldTick = 100 * time.Millisecond

// World is the single authoritative simulation of one map.
// All entity, AOI, and path mutations run on its goroutine. A Realm owns
// several worlds; a World built with NewWorld stands alone (tests).
type World struct {
	pressure   map[int]int // local market demand
	lfg        []*lfgEntry
	recruits   map[int64]guildRecruit
	oreReady   map[int]time.Time // world-loop owned, keyed by configured node ID
	wild       *Entity
	nextPvP    time.Time
	nextWild   time.Time
	clock      *timedManager // only installed on default world after shared maps start
	timedMobs  map[string][]int64
	escorts    map[int64]*escortRun
	invasion   *invasionRun
	eventStart time.Time
	mapEvent   *mapEventRun
	contest    *bossContest
	summonPoll time.Time
	storyPoll  time.Time
	mapID      string
	terrain    *gamemap.Map
	grid       *aoi.Grid
	entities   map[int64]*Entity
	bySession  map[string]int64
	accounts   *account.Service
	log        *slog.Logger
	ids        *atomic.Int64

	content         *Content
	spawns          []spawnGroup
	drops           map[int64]*Drop
	mercDay         string
	dailyDate       string
	passSwept       int
	passRetry       time.Time
	nextAchievement time.Time
	nextPetLoot     time.Time
	players         playerDB

	// realm is nil for a standalone world. instance marks an event copy that
	// is never persisted as a location (see snapshotPlayer).
	realm       *Realm
	instance    bool
	war         *guildWar
	duel        *arenaRun
	dungeon     *dungeonRun
	secret      *secretRun
	cave        *caveRun
	weatherSlot int64
	tower       *towerRun
	trial       *trialRun
	// OnTick runs on the world goroutine after the built-in tick steps.
	// Event scripts use it to drive waves and timers.
	OnTick func(w *World, now time.Time)
	// OnKill runs after a monster's death is resolved (event kill counters).
	OnKill func(w *World, mob, killer *Entity)
	// OnDamage runs after a hit's final amount is applied (world-boss ranking).
	OnDamage func(w *World, attacker, target *Entity, amount int)
	// blockers close tiles on top of the terrain (the Blood Castle gate).
	blockers map[Point]bool
	// rnd drives gear rolls (excellent drops, soul jewels, chaos machine).
	// nil uses the global source; tests inject a fixed one.
	rnd *rand.Rand
	// safe lists no-PvP rectangles [x0, y0, x1, y1] (see pk.go).
	safe [][4]int
	// trades are the open trade windows by entity id (both sides point at
	// the same *trade); tradeAsks maps an asked player to the asker.
	trades    map[int64]*trade
	tradeAsks map[int64]tradeAsk
	// partyClock paces the once-a-second party status report.
	partyClock float64

	cmds     chan func(*World)
	quit     chan struct{}
	stopOnce sync.Once

	// cmdActor tracks the player of the command currently running in loop, so a
	// recovered panic can save and disconnect that session. Cleared each runSafe.
	cmdActorID   int64
	cmdActorSess *net.Session
	// panicAt counts recent panics per handler label ("cmd" / "tick").
	panicAt map[string][]time.Time
	// exitFn overrides process exit after a panic storm; nil means os.Exit.
	exitFn func(int)
}

// NewWorld starts a standalone map goroutine with its own id counter.
// Stop must be called to release it. accounts may be nil only in tests that
// never enter the world.
func NewWorld(mapID string, terrain *gamemap.Map, accounts *account.Service, log *slog.Logger) *World {
	ids := new(atomic.Int64)
	ids.Store(firstEntityID - 1)
	w := newWorld(mapID, terrain, accounts, log, ids)
	w.start()
	return w
}

func newWorld(mapID string, terrain *gamemap.Map, accounts *account.Service, log *slog.Logger, ids *atomic.Int64) *World {
	if log == nil {
		log = slog.Default()
	}
	if mapID == "" {
		mapID = "newbie"
	}
	return &World{
		mapID:     mapID,
		terrain:   terrain,
		grid:      aoi.New(),
		entities:  make(map[int64]*Entity),
		bySession: make(map[string]int64),
		accounts:  accounts,
		log:       log,
		ids:       ids,
		drops:     make(map[int64]*Drop),
		cmds:      make(chan func(*World), 256),
		quit:      make(chan struct{}),
	}
}

func (w *World) start() {
	go w.loop()
}

// Stop ends the simulation goroutine. It is safe to call once.
// It must not be called from the world's own goroutine.
func (w *World) Stop() {
	if w == nil {
		return
	}
	w.stopOnce.Do(func() {
		select {
		case w.cmds <- nil:
		case <-w.quit:
		}
	})
	<-w.quit
}

func (w *World) loop() {
	defer close(w.quit)
	ticker := time.NewTicker(worldTick)
	defer ticker.Stop()
	last := time.Now()
	for {
		select {
		case fn := <-w.cmds:
			if fn == nil {
				w.saveAllPlayers()
				return
			}
			if w.runSafe("cmd", fn) {
				return
			}
		case now := <-ticker.C:
			dt := now.Sub(last).Seconds()
			last = now
			if dt > 1 {
				dt = 1
			}
			if w.runSafe("tick", func(w *World) { w.tick(dt) }) {
				return
			}
		}
	}
}

// runSafe executes fn and recovers panics so one bad handler cannot take down
// the whole world. Returns true when the process should exit after a storm.
func (w *World) runSafe(handler string, fn func(*World)) (fatal bool) {
	w.cmdActorID = 0
	w.cmdActorSess = nil
	defer func() {
		r := recover()
		if r == nil {
			return
		}
		fatal = w.handlePanic(handler, r)
	}()
	fn(w)
	return false
}

func (w *World) handlePanic(handler string, r any) bool {
	playerID := w.cmdActorID
	sess := w.cmdActorSess
	w.log.Error("world panic",
		"handler", handler,
		"player", playerID,
		"panic", fmt.Sprint(r),
		"stack", string(debug.Stack()),
	)
	if playerID != 0 {
		if e := w.entities[playerID]; e != nil {
			w.savePlayer(e)
		}
	}
	if sess != nil {
		sid := sess.ID()
		if e := w.removePlayer(sid); e != nil && w.realm != nil {
			w.realm.activeCharacters.CompareAndDelete(e.AccountID, sid)
		}
		sess.Close()
	}
	if w.recordPanic(handler, time.Now()) {
		w.saveAllPlayers()
		w.fatalExit(1)
		return true
	}
	return false
}

func (w *World) recordPanic(handler string, now time.Time) bool {
	if w.panicAt == nil {
		w.panicAt = make(map[string][]time.Time)
	}
	cutoff := now.Add(-time.Minute)
	old := w.panicAt[handler]
	recent := make([]time.Time, 0, len(old)+1)
	for _, t := range old {
		if t.After(cutoff) {
			recent = append(recent, t)
		}
	}
	recent = append(recent, now)
	w.panicAt[handler] = recent
	return len(recent) > 5
}

func (w *World) fatalExit(code int) {
	if w.exitFn != nil {
		w.exitFn(code)
		return
	}
	os.Exit(code)
}

func (w *World) noteCmdActor(e *Entity) {
	if e == nil {
		return
	}
	w.cmdActorID = e.ID
	w.cmdActorSess = e.sess
}

func (w *World) post(fn func(*World)) {
	if w == nil || fn == nil {
		return
	}
	select {
	case <-w.quit:
		return
	default:
	}
	select {
	case w.cmds <- fn:
	default:
		go func() {
			select {
			case <-w.quit:
			case w.cmds <- fn:
			}
		}()
	}
}

func (w *World) allocID() int64 {
	return w.ids.Add(1)
}

// IsWalkable is the terrain minus the event blockers.
func (w *World) IsWalkable(x, y int) bool {
	return w.terrain.IsWalkable(x, y) && !w.blockers[Point{X: x, Y: y}]
}

func (w *World) tick(dt float64) {
	if dt <= 0 {
		return
	}
	now := time.Now()
	if slot := now.Unix() / skySeconds; slot != w.weatherSlot {
		w.weatherSlot = slot
		if _, ok := w.field(); ok && w.content != nil {
			for _, id := range w.bySession {
				w.sendField(w.entities[id], now, "")
			}
		}
	}
	w.tickDuels(now)
	if r := w.realm; r != nil && !w.instance && w.mapID == r.defaultMap && !now.Before(w.nextPvP) {
		w.nextPvP = now.Add(5 * time.Second)
		if err := w.tickPvP(now); err != nil {
			w.log.Error("pvp settlement", "err", err)
		}
	}
	w.tickInvasion(now)
	w.tickMapEvent(now)
	if r := w.realm; r != nil && r.marketDB != nil && w.mapID == r.defaultMap && !w.instance && now.After(r.nextExpiry) {
		r.nextExpiry = now.Add(10 * time.Second)
		if r.market.Limit > 0 {
			w.expireMarket()
		}
		if sent, err := r.marketDB.ExpirePackets(now); err != nil {
			w.log.Error("packet expiry", "err", err)
		} else {
			r.notifyMails(sent)
		}
	}
	if r := w.realm; r != nil && !w.instance && w.mapID == r.defaultMap {
		r.tickGuildLots(now)
		w.expireSummons(now)
		r.announcements.tick(now, r.Announce)
		if w.content != nil && w.content.BossAlertSec > 0 {
			r.tickBossAlerts(now, w.content.BossAlertSec)
		}
		w.sweepPass(now)
	}
	if w.contest != nil {
		w.contest.tick(w, now)
	}
	if w.clock != nil {
		w.clock.tick(now)
	}
	w.tickMove(dt)
	w.tickTerritory(now)
	if w.content != nil && len(w.content.Story) > 0 && now.After(w.storyPoll) {
		w.storyPoll = now.Add(time.Second)
		for _, e := range w.entities {
			if e != nil && e.Kind == "player" && w.refreshStory(e) {
				w.sendStory(e, 0, "")
			}
		}
	}
	if w.mapID == "lorencia" {
		for _, e := range w.entities {
			if e != nil && e.race != nil {
				w.tickRace(e, now)
			}
		}
	}
	w.tickEscorts(now)
	w.tickRegen(dt)
	w.tickBuffs(dt, now)
	if w.duel != nil {
		w.tickArena(now)
	} else {
		w.tickAI(now)
	}
	if w.trial != nil {
		w.tickTrial(now)
	}
	w.tickRespawn(now)
	w.tickTame(now)
	w.tickDrops(now)
	w.tickPetLoot(now)
	w.tickRevive(now)
	w.tickMerc(now)
	w.tickDaily(now)
	w.tickAchievements(now)
	w.tickAutosave(now)
	w.tickPK(dt)
	w.tickParty(dt)
	if r := w.realm; r != nil && r.friends != nil && !w.instance && w.mapID == r.defaultMap {
		r.friends.tick(r.parties, now)
	}
	if w.OnTick != nil {
		w.OnTick(w, now)
	}
}

func (w *World) tickMove(dt float64) {
	now := time.Now()
	for _, e := range w.entities {
		if e != nil && e.followID != 0 {
			w.stepFollow(e, now, false)
		}
		if e == nil || e.Dead {
			continue
		}
		oldX, oldY := e.X, e.Y
		w.advanceRide(e, dt)
		if e.X == oldX && e.Y == oldY {
			continue
		}
		entered, left := w.grid.Move(e.ID, e.X, e.Y)
		w.emitVisibility(e, entered, left)
	}
}

func (w *World) onMove(sess *net.Session, f proto.Frame) {
	var req proto.MoveReq
	if err := json.Unmarshal(f.Payload, &req); err != nil {
		w.post(func(w *World) {
			r := proto.MoveResult{OK: false, Msg: "bad payload", Seq: f.Seq}
			if e := w.entities[w.bySession[sess.ID()]]; e != nil {
				r = e.moveResult(f.Seq, false, "bad payload")
			}
			_ = sess.Send(proto.CmdS2CMoveResult, f.Seq, r)
		})
		return
	}
	path := make([]Point, len(req.Path))
	for i, p := range req.Path {
		path[i] = Point{X: p.X, Y: p.Y}
	}
	seq := f.Seq
	w.post(func(w *World) { w.handleMove(sess, seq, path) })
}

func (w *World) onChat(sess *net.Session, f proto.Frame) {
	var req proto.ChatReq
	if err := json.Unmarshal(f.Payload, &req); err != nil {
		return
	}
	w.post(func(w *World) {
		if req.Channel == "phrase" {
			w.savePhrase(w.playerOf(sess), req, time.Now())
			return
		}
		w.handleChat(sess, req.Channel, req.Text)
	})
}

func (w *World) handleEnter(sess *net.Session, seq uint32, token string) {
	id, _, _ := w.lookup(token)
	w.enterCharacter(sess, seq, token, id)
}
func (w *World) enterCharacter(sess *net.Session, seq uint32, token string, accountID int64) {
	if sess == nil {
		return
	}
	if _, ok := w.bySession[sess.ID()]; ok {
		_ = sess.Send(proto.CmdS2CEnterGameResult, seq, proto.EnterGameResult{OK: false, Msg: "already in game"})
		return
	}
	owner, username, ok := w.lookup(token)
	if !ok || w.terrain == nil {
		w.log.Info("enter rejected", "session", sess.ID(), "msg", "invalid token")
		w.realm.unroute(sess.ID(), w)
		_ = sess.Send(proto.CmdS2CEnterGameResult, seq, proto.EnterGameResult{OK: false, Msg: "invalid token"})
		return
	}
	if w.dungeon != nil && !w.dungeon.hasSeat(accountID) {
		w.realm.unroute(sess.ID(), w)
		_ = sess.Send(proto.CmdS2CEnterGameResult, seq, proto.EnterGameResult{Msg: "副本已结束，请重新进入"})
		return
	}
	x, y := w.terrain.Spawn()
	e := &Entity{
		ID:        w.allocID(),
		Name:      username,
		X:         x,
		Y:         y,
		Speed:     tilePerSec,
		sess:      sess,
		AccountID: accountID,
	}
	// Only one world may own a character document, including its pending claim.
	if w.realm != nil {
		if _, busy := w.realm.activeCharacters.LoadOrStore(accountID, sess.ID()); busy {
			w.realm.unroute(sess.ID(), w)
			_ = sess.Send(proto.CmdS2CEnterGameResult, seq, proto.EnterGameResult{Msg: "角色已在线"})
			return
		}
		defer func() {
			// Failed load (including panic before placement) must allow retry.
			if w.bySession[sess.ID()] != e.ID {
				w.realm.activeCharacters.CompareAndDelete(accountID, sess.ID())
			}
		}()
	}
	classID := w.accounts.ClassByToken(token)
	var created int64
	// Recheck after claiming: a delete may have raced map resolution.
	if db, yes := w.players.(*store.SQLiteStore); yes {
		c, err := db.SelectCharacter(owner, accountID)
		if err != nil {
			w.realm.unroute(sess.ID(), w)
			_ = sess.Send(proto.CmdS2CEnterGameResult, seq, proto.EnterGameResult{Msg: "角色不可用"})
			return
		}
		username, classID, created = c.Name, c.Class, c.Created
		e.Name = username
	}
	loaded, err := w.loadPlayerInto(e)
	previousMinutes := e.pendingOffline.Minutes
	previousReport := e.ach.Trust.Day
	if loaded && err == nil {
		err = w.bankOffline(e, time.Now())
	}
	if err != nil {
		w.log.Warn("enter load", "session", sess.ID(), "account", accountID, "err", err)
		w.realm.unroute(sess.ID(), w)
		_ = sess.Send(proto.CmdS2CEnterGameResult, seq, proto.EnterGameResult{OK: false, Msg: "server error"})
		return
	}
	if !loaded {
		w.startCharacter(e, classID)
	}
	if w.sevenEnabled() && e.ach.SevenStart == 0 {
		e.ach.SevenStart = created
		if created <= 0 {
			e.ach.SevenStart = time.Now().Unix()
		}
		e.dirty = true
	}
	if w.dungeon != nil {
		e.X, e.Y = 20, 7
	}
	_ = sess.Send(proto.CmdS2CEnterGameResult, seq, proto.EnterGameResult{
		QuickPhrases: e.QuickPhrases, Emotes: w.emoteConfig().Wheel,
		OK: true, CharacterID: accountID, Msg: "ok", EntityID: e.ID, Name: e.Name, X: e.X, Y: e.Y, MapID: w.mapID, Class: e.Class,
		CatalogVersion: w.catalog().CatalogVersion(),
	})
	w.place(e)
	if w.dungeon != nil {
		w.joinDungeon(e)
	} else {
		w.publishDefense(e)
	}
	_ = sess.Send(proto.CmdS2COfflineSummary, 0, offlineSummary(e.pendingOffline, previousMinutes))
	if e.ach.Trust.Day != previousReport {
		w.sendTrust(e, 0, "离线托管已结算，前往日常 → 副本扫荡查看报告")
	}
	w.log.Info("enter", "session", sess.ID(), "entity", e.ID, "name", e.Name, "x", e.X, "y", e.Y, "map", w.mapID)
}

// admit receives a player transferred from another world of the realm.
// data already names this map and the arrival tile. The entity id is new;
// S2C_MapChange tells the client which id is its own before the usual syncs.
func (w *World) admit(sess *net.Session, data store.PlayerData) {
	if _, ok := w.bySession[sess.ID()]; ok {
		return
	}
	e := &Entity{ID: w.allocID(), Speed: tilePerSec, sess: sess, AccountID: data.AccountID}
	w.applyPlayerData(e, data)
	_ = sess.Send(proto.CmdS2CMapChange, 0, proto.MapChange{MapID: w.mapID, X: e.X, Y: e.Y, EntityID: e.ID})
	w.place(e)
	if w.dungeon != nil {
		w.joinDungeon(e)
	}
	if w.duel != nil {
		w.startDuel(e)
	}
	if w.secret != nil {
		w.startSecret(e, time.Now())
	}
	if w.cave != nil {
		w.startCave(e, time.Now())
	}
	if w.trial != nil {
		w.trial.player = e.ID
		w.tickTrial(time.Now())
	}
	if w.tower != nil {
		w.startFloor(e)
		w.sendTower(e, 0, "")
	}
	w.savePlayer(e)
	w.log.Info("arrive", "session", sess.ID(), "entity", e.ID, "name", e.Name, "x", e.X, "y", e.Y, "map", w.mapID)
}

// place puts a player entity into the world and sends it the full state:
// bag, quests, skills, attributes, and everything in view.
func (w *World) place(e *Entity) {
	e.visit(w.mapID)
	sess := e.sess
	e.lastSave = time.Now()
	w.entities[e.ID] = e
	w.bySession[sess.ID()] = e.ID
	w.grid.Add(e.ID, e.X, e.Y)
	w.reportMentor(e)
	if w.realm != nil && w.realm.war != nil {
		w.refreshWarGuild(e)
		w.sendWar(e, 0, "")
	}
	_ = sess.Send(proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
	_ = sess.Send(proto.CmdS2CQuestSync, 0, questSyncOf(e))
	if w.content != nil && len(w.content.Story) > 0 {
		w.refreshStory(e)
		w.sendStory(e, 0, "")
	}
	w.sendDaily(e)
	w.sendMounts(e, 0, "")
	w.sendSprites(e, 0, "")
	if w.content != nil && len(w.content.Achievements) > 0 {
		w.sendAchievements(e, 0, nil, "")
		w.syncJourney(e, time.Now(), true, 0, "")
		w.syncSeven(e, time.Now(), true, 0, "")
		w.syncPass(e, time.Now(), true, 0, "")
	}
	if w.content != nil && len(w.content.Wardrobe) > 0 {
		w.sendWardrobe(e, 0, "")
	}
	_ = sess.Send(proto.CmdS2CSkillSync, 0, skillSyncOf(w, e))
	_ = sess.Send(proto.CmdS2CAttrSync, 0, w.attrSyncOf(e))
	others := w.othersNear(e.X, e.Y, e.ID)
	_ = sess.Send(proto.CmdS2CAOIspawn, 0, proto.AOISpawn{Entities: w.snapshots(others)})
	me := proto.AOISpawn{Entities: w.snapshots([]int64{e.ID})}
	for _, id := range others {
		w.sendID(id, proto.CmdS2CAOIspawn, 0, me)
	}
	if w.realm != nil && w.realm.events != nil {
		_ = sess.Send(proto.CmdS2CEventSchedule, 0, w.realm.events.schedule(time.Now()))
	}
	_ = sess.Send(proto.CmdS2CPkState, 0, pkStateOf(e))
	// A member who changed map: the roster shows the new map and session now.
	if w.realm != nil {
		if m := w.realm.timed; m != nil {
			_ = sess.Send(proto.CmdS2CTimed, 0, m.snapshot(time.Now()))
		}
		_ = sess.Send(proto.CmdS2CBossSchedule, 0, w.realm.schedule.snapshot(""))
		w.sendContest(e)
		w.realm.parties.report(e, w.mapID)
		w.reportMarriage(e)
		w.realm.friends.presence(e, w.mapID)
		if w.realm.guilds != nil {
			w.realm.guilds.bind(e)
		}
	}
}

func (w *World) handleMove(sess *net.Session, seq uint32, path []Point) {
	if sess == nil {
		return
	}
	id, ok := w.bySession[sess.ID()]
	e := w.entities[id]
	if !ok || e == nil {
		_ = sess.Send(proto.CmdS2CMoveResult, seq, proto.MoveResult{OK: false, Msg: "not in game", Seq: seq})
		return
	}
	w.stopFollow(e, "手动移动，停止跟随")
	if petrified(e, time.Now()) {
		return
	}
	if e.Dead {
		_ = sess.Send(proto.CmdS2CMoveResult, seq, e.moveResult(seq, false, "dead"))
		return
	}
	if time.Now().Before(e.DashUntil) {
		_ = sess.Send(proto.CmdS2CMoveResult, seq, e.moveResult(seq, false, "dashing"))
		return
	}
	accepted, msg := e.acceptMove(w, path, time.Now())
	_ = sess.Send(proto.CmdS2CMoveResult, seq, e.moveResult(seq, accepted, msg))
	if !accepted {
		w.log.Info("move rejected", "session", sess.ID(), "entity", e.ID, "msg", msg)
		return
	}
	w.advanceGuide(e, guideMove)
	payload := proto.EntityMove{EntityID: e.ID, Path: toProtoPath(e.Path), Speed: e.Speed}
	for _, nid := range w.grid.Neighbors9(e.X, e.Y) {
		if nid != e.ID { // Ordinary self movement is acknowledged by 1008, not replayed.
			w.sendID(nid, proto.CmdS2CEntityMove, 0, payload)
		}
	}
}

func (w *World) handleChat(sess *net.Session, channel, text string) {
	if sess == nil {
		return
	}
	id, ok := w.bySession[sess.ID()]
	e := w.entities[id]
	if !ok || e == nil {
		return
	}
	now := time.Now()
	cfg := w.emoteConfig()
	if channel == "emote" && !cfg.allowed(text) {
		return
	}
	horn := channel == "horn"
	if horn {
		text = strings.TrimSpace(text)
	}
	if !e.acceptChat(text, now) {
		return
	}
	if w.realm != nil && w.realm.announcements.muted(e.AccountID) {
		w.chatError(e, "角色已被禁言")
		return
	}
	if cfg.blocked(text) {
		w.chatError(e, "消息包含屏蔽词")
		return
	}
	if horn {
		if w.realm == nil {
			return
		}
		if reason := w.useHorn(e, text, now); reason != "" {
			w.chatError(e, reason)
			return
		}
		w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
		channel = "world"
	}
	msg := proto.ChatMsg{FromID: e.ID, FromName: e.Name, Channel: channel, Text: text, Horn: horn}
	w.broadcastChat(e, msg)
}

func (w *World) broadcastChat(e *Entity, msg proto.ChatMsg) {
	switch msg.Channel {
	case "emote":
		for _, target := range w.emoteRecipients(e) {
			w.send(target, proto.CmdS2CChat, 0, msg)
		}
	case "world":
		if w.realm != nil {
			skip := w.realm.friends.exclusions(e.AccountID)
			for _, world := range w.realm.allWorlds() {
				world.post(func(dest *World) {
					for _, target := range dest.entities {
						if target.Kind == "player" && !skip[target.AccountID] {
							dest.send(target, proto.CmdS2CChat, 0, msg)
						}
					}
				})
			}
			return
		}
		w.sendAll(proto.CmdS2CChat, msg)
	case "guild":
		w.handleGuildChat(e, msg)
	case "party":
		w.handlePartyChat(e, msg)
	default:
		return
	}
}

// handleGuildChat delivers 1014 only to online members of the sender's guild.
func (w *World) handleGuildChat(e *Entity, msg proto.ChatMsg) {
	if e == nil || w.realm == nil || w.realm.guilds == nil || w.realm.guilds.db == nil {
		return
	}
	m, err := w.realm.guilds.db.GetMember(context.Background(), e.AccountID)
	if err != nil {
		return
	}
	w.dailyAction(e, "guild")
	w.realm.guilds.broadcastChat(m.GuildID, msg, w.realm.friends.exclusions(e.AccountID))
}

// handlePartyChat delivers 1014 only to online members of the sender's party.
func (w *World) handlePartyChat(e *Entity, msg proto.ChatMsg) {
	if e == nil || w.realm == nil || w.realm.parties == nil {
		return
	}
	w.realm.parties.broadcastChat(e.AccountID, msg, w.realm.friends.exclusions(e.AccountID))
}

// sendAll sends to every player in this world.
func (w *World) sendAll(cmd uint16, payload any) {
	for _, e := range w.entities {
		w.send(e, cmd, 0, payload)
	}
}

// announce is a server-wide notice (event openings, excellent drops).
func (w *World) announce(text, kind string) {
	msg := proto.SysNotice{Text: text, Kind: kind}
	if w.realm != nil {
		w.realm.broadcast(proto.CmdS2CSysNotice, msg)
		return
	}
	w.sendAll(proto.CmdS2CSysNotice, msg)
}

// handleLeave is a logout: save, and leave the party like 奇迹 does.
func (w *World) handleLeave(sessionID string) {
	if e := w.removePlayer(sessionID); e != nil {
		w.afkAction(e, "stop", time.Now())
		w.savePlayer(e)
		if w.realm != nil && e.AccountID != 0 {
			defer w.realm.activeCharacters.CompareAndDelete(e.AccountID, sessionID)
			w.realm.friends.presence(e, "")
			if w.dungeon != nil && w.dungeon.hasSeat(e.AccountID) {
				w.disconnectDungeon(e)
			} else {
				w.realm.parties.leave(e.AccountID)
			}
			// Guild membership persists offline; only clear the live session.
			if w.realm.guilds != nil {
				w.realm.guilds.unbind(e.AccountID)
			}
		}
		w.log.Info("leave", "session", sessionID, "entity", e.ID, "name", e.Name, "x", e.X, "y", e.Y)
	}
}

// removePlayer takes the session's entity out of the world (logout or map
// change), closes its trade window, and tells the neighbours. It does not
// save; callers decide what to persist.
func (w *World) removePlayer(sessionID string) *Entity {
	id, ok := w.bySession[sessionID]
	if !ok {
		return nil
	}
	delete(w.bySession, sessionID)
	if w.duel != nil {
		w.finishArena(false, time.Now())
		if b := w.duel.bot; b != nil {
			w.realm.arenaLive.Delete(b.ID)
		}
	}
	if w.cave != nil || w.secret != nil || w.tower != nil || w.trial != nil || w.duel != nil {
		w.realm.DestroyInstance(w)
	}
	e := w.entities[id]
	if e == nil {
		return nil
	}
	if w.realm != nil && w.realm.mentors != nil {
		w.realm.mentors.leave(e.AccountID)
	}
	e.race = nil
	if r := w.escorts[id]; r != nil {
		w.finishEscort(e, r, time.Now(), "离开地图，押镖失败")
	}
	w.stopFollow(e, "离开地图，停止跟随")
	w.closeDuel(e, "对方已离开")
	w.cancelTrade(id)
	neighbors := w.grid.Neighbors9(e.X, e.Y)
	w.grid.Remove(id)
	w.removeLFG(id)
	delete(w.entities, id)
	payload := proto.AOIDespawn{IDs: []int64{id}}
	for _, nid := range neighbors {
		if nid == id {
			continue
		}
		w.sendID(nid, proto.CmdS2CAOIDespawn, 0, payload)
	}
	return e
}

func (w *World) emitVisibility(e *Entity, entered, left []int64) {
	if e == nil {
		return
	}
	if len(entered) > 0 {
		w.send(e, proto.CmdS2CAOIspawn, 0, proto.AOISpawn{Entities: w.snapshots(entered)})
		me := proto.AOISpawn{Entities: w.snapshots([]int64{e.ID})}
		for _, id := range entered {
			w.sendID(id, proto.CmdS2CAOIspawn, 0, me)
		}
		if rem := remainingPath(e); len(rem) >= 2 {
			move := proto.EntityMove{EntityID: e.ID, Path: toProtoPath(rem), Speed: e.Speed}
			for _, id := range entered {
				w.sendID(id, proto.CmdS2CEntityMove, 0, move)
			}
		}
	}
	if len(left) > 0 {
		w.send(e, proto.CmdS2CAOIDespawn, 0, proto.AOIDespawn{IDs: append([]int64(nil), left...)})
		gone := proto.AOIDespawn{IDs: []int64{e.ID}}
		for _, id := range left {
			w.sendID(id, proto.CmdS2CAOIDespawn, 0, gone)
		}
	}
}

func (w *World) othersNear(x, y int, self int64) []int64 {
	ids := w.grid.Neighbors9(x, y)
	out := make([]int64, 0, len(ids))
	for _, id := range ids {
		if id != self {
			out = append(out, id)
		}
	}
	return out
}

func (w *World) snapshots(ids []int64) []proto.AOIEntity {
	out := make([]proto.AOIEntity, 0, len(ids))
	for _, id := range ids {
		e := w.entities[id]
		if e == nil || (w.dungeon != nil && e.Dead) {
			continue
		}
		snap := proto.AOIEntity{
			ID: e.ID, Name: e.Name, X: e.X, Y: e.Y,
			Kind: e.Kind, TplID: e.TplID, HP: e.HP, MaxHP: e.MaxHP, Wild: e.wildSkin,
		}
		if e.Kind == "player" || (w.duel != nil && e == w.duel.bot) {
			snap.Mount = e.riding
			snap.MercTier = w.activeMerc(e, time.Now())
			snap.MountStar = e.riderStar()
			snap.MountTint = w.mountTint(e)
			snap.Sprite = w.activeSprite(e)
			snap.SpriteStage = w.spriteStage(e)
			snap.Class = e.Class
			snap.Rebirth = e.Rebirth
			snap.Title = w.displayTitle(e)
			snap.Appearance = w.appearance(e)
			snap.Spouse = w.spouseLine(e.AccountID)
			snap.Wings = e.Equip["wings"].TplID
			snap.PK = pkLevel(e.PKCount)
		}
		out = append(out, snap)
	}
	return out
}

func (w *World) sendID(id int64, cmd uint16, seq uint32, payload any) {
	w.send(w.entities[id], cmd, seq, payload)
}

func (w *World) send(e *Entity, cmd uint16, seq uint32, payload any) {
	if e == nil || e.sess == nil {
		return
	}
	_ = e.sess.Send(cmd, seq, payload)
}

func (w *World) lookup(token string) (int64, string, bool) {
	if w.accounts == nil {
		return 0, "", false
	}
	return w.accounts.LookupToken(token)
}

func toProtoPath(path []Point) []proto.Point {
	out := make([]proto.Point, len(path))
	for i, p := range path {
		out[i] = proto.Point{X: p.X, Y: p.Y}
	}
	return out
}
