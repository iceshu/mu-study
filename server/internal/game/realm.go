package game

import (
	"context"
	"encoding/json"
	"fmt"
	"log/slog"
	"path/filepath"
	"sort"
	"sync"
	"sync/atomic"
	"time"

	"mirserver/internal/account"
	"mirserver/internal/conf"
	gamemap "mirserver/internal/game/map"
	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

const (
	msgUnknownMap  = "unknown map"
	msgAlreadyHere = "already here"
	msgInEvent     = "in event"
)

// RealmMap is one configured map with its loaded terrain.
type RealmMap struct {
	Def     conf.MapDef
	Terrain *gamemap.Map
}

// RealmOptions builds a Realm. Players, Content, and Events may be nil in tests.
type RealmOptions struct {
	DeleteGrace time.Duration
	Maps        []RealmMap
	DefaultMap  string
	Accounts    *account.Service
	Players     playerDB
	Mails       mailDB  // optional; nil disables system mail
	Guilds      guildDB // optional; nil disables guilds
	GuildCfg    GuildConfig
	GuildWar    GuildWarConfig
	Market      MarketConfig
	Packets     store.PacketRules
	Wall        store.WallRules
	Emotes      EmoteConfig
	Content     *Content
	Events      []EventDef
	Timed       []TimedDef
	WorldBosses []WorldBossDef
	Contest     *ContestConfig
	Log         *slog.Logger

	Announcements AnnounceConfig
}

// Realm hosts every map. Each shared map is one World with its own goroutine;
// event maps get a fresh World per run (an instance). The realm owns only the
// session routing table and the instance list, so a world never touches
// another world's state: moving a player is "remove here, post admit there".
type Realm struct {
	blessing    blessingTree
	deleteGrace time.Duration
	defs        map[string]conf.MapDef
	order       []string
	terrains    map[string]*gamemap.Map
	defaultMap  string
	accounts    *account.Service
	players     playerDB
	mails       mailDB
	market      MarketConfig
	packets     store.PacketRules
	wall        store.WallRules
	emotes      EmoteConfig
	marketDB    *store.SQLiteStore
	nextLotScan time.Time
	nextExpiry  time.Time // default world goroutine only
	content     *Content
	contentMu   sync.RWMutex
	log         *slog.Logger
	lfgSerial   atomic.Int64
	arenaLive   sync.Map // arena bot ID -> immutable proto.ArenaLive
	ids         atomic.Int64
	events      *eventManager
	bosses      *worldBossManager
	timed       *timedManager
	schedule    bossSchedule
	warnings    bossWarnings // default world loop only
	mentors     *mentorBook
	friends     *friendBook
	parties     *partyBook
	guilds      *guildBook
	war         *guildWar

	contestBoard     atomic.Pointer[contestSnapshot]
	announcements    AnnounceConfig // schedule advanced by the shared default world only
	npcUpdateMu      sync.Mutex     // coordinates publication with instance initialization
	mu               sync.Mutex
	worlds           map[string]*World
	dungeonSeats     map[int64]*World // protected by mu; only live runs
	instances        map[*World]struct{}
	route            map[string]*World
	activeCharacters sync.Map // accountID -> session ID; held across map transfers until final save
	ranks            *rankBoard
}

// LoadMaps reads every map file in defs, relative to root. A missing or
// broken file is an error naming the file.
func LoadMaps(defs []conf.MapDef, root string) ([]RealmMap, error) {
	out := make([]RealmMap, 0, len(defs))
	for _, d := range defs {
		path := d.Path
		if !filepath.IsAbs(path) {
			path = filepath.Join(root, path)
		}
		m, err := gamemap.Load(path)
		if err != nil {
			return nil, fmt.Errorf("map %s (%s): %w", d.ID, path, err)
		}
		out = append(out, RealmMap{Def: d, Terrain: m})
	}
	return out, nil
}

// NewRealm starts one world per shared map, fills their spawns, and keeps
// instance maps ready for CreateInstance.
func NewRealm(opt RealmOptions) (*Realm, error) {
	log := opt.Log
	if log == nil {
		log = slog.Default()
	}
	r := &Realm{
		announcements: opt.Announcements,

		defs:         map[string]conf.MapDef{},
		terrains:     map[string]*gamemap.Map{},
		defaultMap:   opt.DefaultMap,
		accounts:     opt.Accounts,
		deleteGrace:  opt.DeleteGrace,
		players:      opt.Players,
		mails:        opt.Mails,
		market:       opt.Market,
		content:      opt.Content,
		log:          log,
		worlds:       map[string]*World{},
		dungeonSeats: make(map[int64]*World),
		instances:    map[*World]struct{}{},
		route:        map[string]*World{},
		parties:      newPartyBook(),
		guilds:       newGuildBook(opt.GuildCfg, opt.Guilds),
	}
	r.ids.Store(firstEntityID - 1)
	for _, m := range opt.Maps {
		if m.Terrain == nil {
			return nil, fmt.Errorf("map %s has no terrain", m.Def.ID)
		}
		if _, dup := r.defs[m.Def.ID]; dup {
			return nil, fmt.Errorf("duplicate map %s", m.Def.ID)
		}
		r.defs[m.Def.ID] = m.Def
		r.order = append(r.order, m.Def.ID)
		r.terrains[m.Def.ID] = m.Terrain
	}
	if db, ok := opt.Players.(*store.SQLiteStore); ok && db != nil {
		if err := r.blessing.load(db, dailyDate(time.Now())); err != nil {
			return nil, fmt.Errorf("load blessing tree: %w", err)
		}
	}
	if db, ok := opt.Players.(*store.SQLiteStore); ok && db != nil && opt.Content != nil && opt.Content.Friends.Seconds > 0 {
		book, err := newFriendBook(db, opt.Content.Friends)
		if err != nil {
			return nil, err
		}
		if err := book.initMarriage(opt.Content.Marriage); err != nil {
			return nil, err
		}
		r.friends = book
	}
	if db, ok := opt.Players.(*store.SQLiteStore); ok && db != nil && opt.Content != nil && opt.Content.Mentor.Capacity > 0 {
		book, err := newMentorBook(db, opt.Content.Mentor)
		if err != nil {
			return nil, err
		}
		r.mentors = book
	}
	r.packets = opt.Packets
	r.wall = opt.Wall
	r.emotes = opt.Emotes
	if opt.Market.Limit > 0 || opt.Packets.MinLevel > 0 || opt.Wall.PostGold > 0 {
		db, ok := opt.Mails.(*store.SQLiteStore)
		if !ok || db == nil || opt.Players != db {
			return nil, fmt.Errorf("market requires shared player/mail database")
		}
		r.marketDB = db
	}
	if def, ok := r.defs[r.defaultMap]; !ok || def.Instance {
		return nil, fmt.Errorf("default map %q is not a shared map", r.defaultMap)
	}
	if len(opt.Timed) > 0 {
		m, err := newTimedManager(r, opt.Timed)
		if err != nil {
			return nil, err
		}
		r.timed = m
	}
	if opt.GuildWar.Start != "" {
		if err := r.startWar(opt.GuildWar); err != nil {
			return nil, err
		}
	}
	for _, id := range r.order {
		if r.defs[id].Instance {
			continue
		}
		w, err := r.startWorld(id, false, nil)
		if err != nil {
			r.Stop()
			return nil, err
		}
		// Earlier worlds can already announce a wild mount via allWorlds.
		r.mu.Lock()
		r.worlds[id] = w
		r.mu.Unlock()
	}
	for _, d := range opt.Events {
		if def, ok := r.defs[d.Map]; !ok || !def.Instance {
			r.Stop()
			return nil, fmt.Errorf("event %s needs instance map %q", d.ID, d.Map)
		}
	}
	if len(opt.Events) > 0 {
		r.events = newEventManager(r, opt.Events, time.Now())
		go r.events.loop()
	}
	if opt.Contest != nil {
		if err := r.installContest(opt.Contest); err != nil {
			r.Stop()
			return nil, err
		}
	}
	if len(opt.WorldBosses) > 0 {
		for _, d := range opt.WorldBosses {
			def, ok := r.defs[d.Map]
			if !ok || def.Instance {
				r.Stop()
				return nil, fmt.Errorf("world boss %s needs shared map %q", d.ID, d.Map)
			}
			if r.content != nil {
				if _, ok := r.content.Monsters[d.MonsterTpl]; !ok {
					r.Stop()
					return nil, fmt.Errorf("world boss %s unknown monsterTpl %d", d.ID, d.MonsterTpl)
				}
			}
		}
		r.bosses = newWorldBossManager(r, opt.WorldBosses, time.Now())
		installed := map[string]bool{}
		for _, d := range opt.WorldBosses {
			if installed[d.Map] {
				continue
			}
			w := r.worlds[d.Map]
			if w == nil {
				continue
			}
			installed[d.Map] = true
			m := r.bosses
			done := make(chan struct{})
			w.post(func(w *World) {
				defer close(done)
				w.OnDamage = func(w *World, attacker, target *Entity, amount int) {
					m.noteDamage(attacker, target, amount)
				}
				w.OnKill = func(w *World, mob, killer *Entity) {
					m.onKill(w, mob, killer)
				}
			})
			<-done
		}
		go r.bosses.loop()
	}
	if r.timed != nil {
		r.worlds[r.defaultMap].post(func(w *World) { w.clock = r.timed; w.clock.tick(time.Now()) })
	}
	r.startRankBoard()
	return r, nil
}

// HasClass reports whether id is a playable class in the loaded class table
// (the built-in three when the realm runs without content).
func (r *Realm) HasClass(id int) bool {
	c := r.currentContent()
	if c != nil && len(c.Classes) > 0 {
		_, ok := c.Classes[id]
		return ok
	}
	_, ok := builtinClasses[id]
	return ok
}

// currentContent is the content new worlds and HTTP handlers use. Admin hot
// reload swaps it under contentMu.
func (r *Realm) currentContent() *Content {
	if r == nil {
		return nil
	}
	r.contentMu.RLock()
	defer r.contentMu.RUnlock()
	return r.content
}

// startWorld builds a world; setup runs before its goroutine starts, so it
// may install hooks (event scripts) without racing the first tick.
func (r *Realm) startWorld(mapID string, instance bool, setup func(*World)) (*World, error) {
	w := newWorld(mapID, r.terrains[mapID], r.accounts, r.log, &r.ids)
	w.realm = r
	w.instance = instance
	w.players = r.players
	w.safe = r.defs[mapID].Safe
	if setup != nil {
		setup(w)
	}
	w.start()
	if c := r.currentContent(); c != nil {
		if err := w.UseContent(c); err != nil {
			w.Stop()
			return nil, fmt.Errorf("map %s: %w", mapID, err)
		}
	}
	return w, nil
}

// Stop ends the event clock and rank ticker, then saves and stops every world.
func (r *Realm) Stop() {
	if r.ranks != nil {
		r.ranks.stopBoard()
	}
	if r.events != nil {
		r.events.stopOnce.Do(func() { close(r.events.stop) })
		<-r.events.done
	}
	if r.bosses != nil {
		r.bosses.stopOnce.Do(func() { close(r.bosses.stop) })
		<-r.bosses.done
	}
	r.mu.Lock()
	all := make([]*World, 0, len(r.worlds)+len(r.instances))
	for _, w := range r.worlds {
		all = append(all, w)
	}
	for w := range r.instances {
		all = append(all, w)
	}
	r.mu.Unlock()
	for _, w := range all {
		w.Stop()
	}
}

// World returns the shared world of mapID, or nil.
func (r *Realm) World(mapID string) *World {
	r.mu.Lock()
	defer r.mu.Unlock()
	return r.worlds[mapID]
}

// Register attaches the realm to the network front door. Every command is
// parsed by the world the session currently stands in.
func (r *Realm) Register(srv *net.Server) {
	if r == nil || srv == nil {
		return
	}
	srv.Handle(proto.CmdC2SEnterGame, r.onEnter)
	srv.Handle(proto.CmdC2SCharacters, r.onCharacters)
	handlers := map[uint16]func(*World, *net.Session, proto.Frame){
		proto.CmdC2SConvertMaterial: (*World).onConvertMaterial,
		proto.CmdC2SCommission:      (*World).onCommission,

		proto.CmdC2SGuildWar:      (*World).onGuildWar,
		proto.CmdC2SMove:          (*World).onMove,
		proto.CmdC2SChat:          (*World).onChat,
		proto.CmdC2SAttack:        (*World).onAttack,
		proto.CmdC2SPickUp:        (*World).onPickUp,
		proto.CmdC2SUseItem:       (*World).onUseItem,
		proto.CmdC2SDailyClaim:    (*World).onDailyClaim,
		proto.CmdC2SGem:           (*World).onGem,
		proto.CmdC2SRecycle:       (*World).onRecycle,
		proto.CmdC2SOfflineClaim:  (*World).onOfflineClaim,
		proto.CmdC2SExpandBag:     (*World).onExpandBag,
		proto.CmdC2SDiscardItem:   (*World).onDiscard,
		proto.CmdC2SBossAlert:     (*World).onBossAlert,
		proto.CmdC2SChain:         (*World).onChain,
		proto.CmdC2STravel:        (*World).onTravel,
		proto.CmdC2SGearScore:     (*World).onGearScore,
		proto.CmdC2SEquip:         (*World).onEquip,
		proto.CmdC2SUnequip:       (*World).onUnequip,
		proto.CmdC2SNpcTalk:       (*World).onNpcTalk,
		proto.CmdC2SShopBuy:       (*World).onShopBuy,
		proto.CmdC2SShopSell:      (*World).onShopSell,
		proto.CmdC2SQuestAccept:   (*World).onQuestAccept,
		proto.CmdC2SQuestComplete: (*World).onQuestComplete,
		proto.CmdC2SAddStatPoint:  (*World).onAddStat,
		proto.CmdC2STeleport:      (*World).onTeleport,
		proto.CmdC2SInherit:       (*World).onInherit,
		proto.CmdC2SRune:          (*World).onRune,
		proto.CmdC2SSalvage:       (*World).onSalvage,
		proto.CmdC2SAttune:        (*World).onAttune,
		proto.CmdC2SReforge:       (*World).onReforge,
		proto.CmdC2SEnhance:       (*World).onEnhance,
		proto.CmdC2SUnsocket:      (*World).onUnsocket,
		proto.CmdC2SChaosCombine:  (*World).onChaos,
		proto.CmdC2SEventEnter:    (*World).onEventEnter,
		proto.CmdC2SMarriage:      (*World).onMarriage,
		proto.CmdC2SFriend:        (*World).onFriend,
		proto.CmdC2SMentor:        (*World).onMentor,
		proto.CmdC2SAFK:           (*World).onAFK,
		proto.CmdC2SStreak:        (*World).onStreak,
		proto.CmdC2SHonor:         (*World).onHonor,
		proto.CmdC2SPartyLoot:     (*World).onPartyLoot,
		proto.CmdC2SLFG:           (*World).onLFG,
		proto.CmdC2SPartyInvite:   (*World).onPartyInvite,
		proto.CmdC2SPartyReply:    (*World).onPartyReply,
		proto.CmdC2SFollow:        (*World).onFollow,
		proto.CmdC2SPartyLeave:    (*World).onPartyLeave,
		proto.CmdC2SPartyKick:     (*World).onPartyKick,
		proto.CmdC2SLearnSkill:    (*World).onLearnSkill,
		proto.CmdC2STradeRequest:  (*World).onTradeRequest,
		proto.CmdC2STradeReply:    (*World).onTradeReply,
		proto.CmdC2STradeOffer:    (*World).onTradeOffer,
		proto.CmdC2STradeLock:     (*World).onTradeLock,
		proto.CmdC2STradeCancel:   (*World).onTradeCancel,
		proto.CmdC2SPkMode:        (*World).onPkMode,
		proto.CmdC2SWarehouse:     (*World).onWarehouse,
		proto.CmdC2SVaultOpen:     (*World).onVaultOpen,
		proto.CmdC2SVaultPut:      (*World).onVaultPut,
		proto.CmdC2SVaultTake:     (*World).onVaultTake,
		proto.CmdC2SArena:         (*World).onArena,
		proto.CmdC2SPriceWatch:    (*World).onPriceWatch,
		proto.CmdC2SBlackMarket:   (*World).onBlackMarket,
		proto.CmdC2SHunter:        (*World).onHunter,
		proto.CmdC2SJournal:       (*World).onJournal,
		proto.CmdC2SPvP:           (*World).onPvP,
		proto.CmdC2SBounty:        (*World).onBounty,
		proto.CmdC2SStory:         (*World).onStory,
		proto.CmdC2SCodex:         (*World).onCodex,
		proto.CmdC2SCardAlbum:     (*World).onCardAlbum,
		proto.CmdC2SGearCodex:     (*World).onGearCodex,
		proto.CmdC2SFashion:       (*World).onFashion,
		proto.CmdC2SWardrobe:      (*World).onWardrobe,
		proto.CmdC2SAchievement:   (*World).onAchievement,
		proto.CmdC2SJourney:       (*World).onJourney,
		proto.CmdC2SSevenDay:      (*World).onSevenDay,
		proto.CmdC2SPass:          (*World).onPass,
		proto.CmdC2SMount:         (*World).onMount,
		proto.CmdC2SRebirth:       (*World).onRebirth,
		proto.CmdC2SSprite:        (*World).onSprite,
		proto.CmdC2SHousing:       (*World).onHousing,
		proto.CmdC2SFarm:          (*World).onFarm,
		proto.CmdC2SEscort:        (*World).onEscort,
		proto.CmdC2SCraft:         (*World).onCraft,
		proto.CmdC2SWeekly:        (*World).onWeekly,
		proto.CmdC2SMining:        (*World).onMining,
		proto.CmdC2SFishing:       (*World).onFishing,
		proto.CmdC2STreasure:      (*World).onTreasure,
		proto.CmdC2SHeist:         (*World).onHeist,
		proto.CmdC2SBossRush:      (*World).onBossRush,
		proto.CmdC2SDungeonSpeed:  (*World).onDungeonSpeed,
		proto.CmdC2SSeasonBoss:    (*World).onSeasonBoss,
		proto.CmdC2SWorldRaid:     (*World).onWorldRaid,
		proto.CmdC2SBlessing:      (*World).onBlessing,
		proto.CmdC2STotem:         (*World).onTotem,
		proto.CmdC2SRuneword:      (*World).onRuneword,
		proto.CmdC2SArtifact:      (*World).onArtifact,
		proto.CmdC2SCaravan:       (*World).onCaravan,
		proto.CmdC2SWanted:        (*World).onWanted,
		proto.CmdC2SDice:          (*World).onDice,
		proto.CmdC2SQuiz:          (*World).onQuiz,
		proto.CmdC2SSweep:         (*World).onSweep,
		proto.CmdC2SMerc:          (*World).onMerc,
		proto.CmdC2SClassAdvance:  (*World).onClassAdvance,
		proto.CmdC2SSecret:        (*World).onSecret,
		proto.CmdC2SDuel:          (*World).onDuel,
		proto.CmdC2STrial:         (*World).onTrial,
		proto.CmdC2STower:         (*World).onTower,
		proto.CmdC2SPartyDungeon:  (*World).onDungeon,
		proto.CmdC2SRankQuery:     (*World).onRankQuery,
		proto.CmdC2SWheel:         (*World).onWheel,
		proto.CmdC2SWall:          (*World).onWall,
		proto.CmdC2SRedPacket:     (*World).onRedPacket,
		proto.CmdC2SMarket:        (*World).onMarket,
		proto.CmdC2SMailList:      (*World).onMailList,
		proto.CmdC2SMailClaim:     (*World).onMailClaim,
		proto.CmdC2SGuildCreate:   (*World).onGuildCreate,
		proto.CmdC2SGuildInvite:   (*World).onGuildInvite,
		proto.CmdC2SGuildReply:    (*World).onGuildReply,
		proto.CmdC2SGuildLeave:    (*World).onGuildLeave,
		proto.CmdC2SGuildTransfer: (*World).onGuildTransfer,
		proto.CmdC2SGuildDisband:  (*World).onGuildDisband,
		proto.CmdC2SGuildQuery:    (*World).onGuildQuery,
		proto.CmdC2SGuildDonate:   (*World).onGuildDonate,
		proto.CmdC2SGuildShop:     (*World).onGuildShop,
		proto.CmdC2SSkillPreset:   (*World).onSkillPreset,
		proto.CmdC2SPreset:        (*World).onPreset,
		proto.CmdC2STrust:         (*World).onTrust,
		proto.CmdC2SGuildPin:      (*World).onGuildPin,
		proto.CmdC2SGuildOp:       (*World).onGuildOp,
		proto.CmdC2SGuildHall:     (*World).onGuildHall,
		proto.CmdC2SGuildBid:      (*World).onGuildBid,
		proto.CmdC2SGuildCapture:  (*World).onGuildCapture,
		proto.CmdC2SGuildFeast:    (*World).onGuildFeast,
		proto.CmdC2SGuildRaid:     (*World).onGuildRaid,
	}
	for cmd, h := range handlers {
		srv.Handle(cmd, r.dispatch(h))
	}
	srv.OnSessionClose(r.onSessionClose)
}

// dispatch hands a frame to the session's world. A session that is not in
// game goes to the default world, which answers "not in game".
func (r *Realm) dispatch(h func(*World, *net.Session, proto.Frame)) func(*net.Session, proto.Frame) {
	return func(sess *net.Session, f proto.Frame) {
		r.mu.Lock()
		w := r.route[sess.ID()]
		if w == nil {
			w = r.worlds[r.defaultMap]
		}
		r.mu.Unlock()
		h(w, sess, f)
	}
}

// A live dungeon seat overrides the shared map in the saved row. Queue the
// enter under mu so instance retirement cannot race ahead of the request.
func (r *Realm) onEnter(sess *net.Session, f proto.Frame) {
	var req proto.EnterGameReq
	if err := json.Unmarshal(f.Payload, &req); err != nil {
		_ = sess.Send(proto.CmdS2CEnterGameResult, f.Seq, proto.EnterGameResult{OK: false, Msg: "bad payload"})
		return
	}
	owner, _, ok := r.worlds[r.defaultMap].lookup(req.Token)
	account := req.CharacterID
	if account == 0 {
		account = owner
	}
	if ok {
		if db, yes := r.players.(*store.SQLiteStore); yes {
			if _, err := db.SelectCharacter(owner, account); err != nil {
				_ = sess.Send(proto.CmdS2CEnterGameResult, f.Seq, proto.EnterGameResult{Msg: "角色不可用"})
				return
			}
		} else if account != owner {
			_ = sess.Send(proto.CmdS2CEnterGameResult, f.Seq, proto.EnterGameResult{Msg: "角色不可用"})
			return
		}
	}
	mapID := r.savedMap(account)
	r.mu.Lock()
	if _, in := r.route[sess.ID()]; in {
		r.mu.Unlock()
		_ = sess.Send(proto.CmdS2CEnterGameResult, f.Seq, proto.EnterGameResult{OK: false, Msg: "already in game"})
		return
	}
	w := r.worlds[mapID]
	if arena := r.dungeonSeats[account]; arena != nil {
		w = arena
	}
	r.route[sess.ID()] = w
	w.post(func(w *World) { w.enterCharacter(sess, f.Seq, req.Token, account) })
	r.mu.Unlock()
}

func (r *Realm) savedMap(accountID int64) string {
	if accountID == 0 || r.players == nil {
		return r.defaultMap
	}
	data, err := r.players.LoadPlayer(context.Background(), accountID)
	if err != nil {
		return r.defaultMap
	}
	r.mu.Lock()
	defer r.mu.Unlock()
	if _, shared := r.worlds[data.MapID]; shared {
		return data.MapID
	}
	return r.defaultMap
}

// unroute forgets a session whose enter was refused by w, so it may retry.
// Safe on a nil realm (standalone worlds).
func (r *Realm) unroute(sessionID string, w *World) {
	if r == nil {
		return
	}
	r.mu.Lock()
	if r.route[sessionID] == w {
		delete(r.route, sessionID)
	}
	r.mu.Unlock()
}

func (r *Realm) onSessionClose(sess *net.Session) {
	if sess == nil {
		return
	}
	id := sess.ID()
	r.mu.Lock()
	w := r.route[id]
	delete(r.route, id)
	r.mu.Unlock()
	if w != nil {
		w.post(func(w *World) { w.handleLeave(id) })
	}
}

// handoff moves the routing of sess from `from` to `to` and queues the
// arrival. It runs on from's goroutine after the entity was removed there.
// The lock makes route switch + post atomic against onSessionClose: a close
// either happened before (route no longer from: nothing to admit) or comes
// after, in which case its leave is queued behind the admit.
func (r *Realm) handoff(from *World, sess *net.Session, to *World, data store.PlayerData) bool {
	r.mu.Lock()
	defer r.mu.Unlock()
	if r.route[sess.ID()] != from {
		return false
	}
	r.route[sess.ID()] = to
	to.post(func(w *World) { w.admit(sess, data) })
	return true
}

// broadcast sends one message to every player in every world.
func (r *Realm) broadcast(cmd uint16, payload any) {
	for _, w := range r.allWorlds() {
		w.post(func(w *World) { w.sendAll(cmd, payload) })
	}
}

func (r *Realm) allWorlds() []*World {
	r.mu.Lock()
	defer r.mu.Unlock()
	out := make([]*World, 0, len(r.worlds)+len(r.instances))
	for _, w := range r.worlds {
		out = append(out, w)
	}
	for w := range r.instances {
		out = append(out, w)
	}
	return out
}

// Announce sends S2C_SysNotice to everyone online.
func (r *Realm) Announce(text, kind string) {
	r.broadcast(proto.CmdS2CSysNotice, proto.SysNotice{Text: text, Kind: kind})
}

// CreateInstance starts a fresh copy of an instance map (an event run).
// setup may be nil; it runs before the instance's goroutine starts.
func (r *Realm) CreateInstance(mapID string, setup func(*World)) (*World, error) {
	r.npcUpdateMu.Lock()
	defer r.npcUpdateMu.Unlock()
	return r.createInstanceLocked(mapID, setup)
}

// Caller holds npcUpdateMu across content selection and instance publication.
func (r *Realm) createInstanceLocked(mapID string, setup func(*World)) (*World, error) {
	def, ok := r.defs[mapID]
	if !ok || !def.Instance {
		return nil, fmt.Errorf("map %q is not an instance map", mapID)
	}
	w, err := r.startWorld(mapID, true, setup)
	if err != nil {
		return nil, err
	}
	r.mu.Lock()
	r.instances[w] = struct{}{}
	r.mu.Unlock()
	return w, nil
}

// DestroyInstance sends everyone inside home and stops the instance. It may
// be called from any goroutine, including the instance's own.
func (r *Realm) DestroyInstance(w *World) {
	r.mu.Lock()
	_, ok := r.instances[w]
	delete(r.instances, w)
	r.mu.Unlock()
	if !ok {
		return
	}
	w.post(func(w *World) {
		for _, e := range w.playerEntities() {
			w.returnHome(e)
		}
	})
	go w.Stop()
}

// teleportTargets lists the shared maps a player may pick, in config order.
func (r *Realm) teleportTargets(exclude string) []proto.Teleport {
	out := []proto.Teleport{}
	for _, id := range r.order {
		d := r.defs[id]
		if d.Instance || d.DirectEntryOnly || id == exclude {
			continue
		}
		out = append(out, proto.Teleport{MapID: id, Name: d.Name, MinLevel: d.MinLevel, Fee: d.Fee})
	}
	return out
}

// playerEntities lists the player entities of a world, sorted by id.
func (w *World) playerEntities() []*Entity {
	out := []*Entity{}
	for _, e := range w.entities {
		if e != nil && e.Kind == "player" {
			out = append(out, e)
		}
	}
	sort.Slice(out, func(i, j int) bool { return out[i].ID < out[j].ID })
	return out
}

// transfer moves a live player from w to another world of the realm and
// puts it on tile (x, y) there. It runs on w's goroutine.
func (w *World) transfer(e *Entity, to *World, x, y int) bool {
	if w.realm == nil || to == nil || e == nil || e.sess == nil {
		return false
	}
	sess := e.sess
	if e.afk != nil {
		w.send(e, proto.CmdS2CAFK, 0, w.afkAction(e, "stop", time.Now()))
	}
	w.savePlayer(e)
	data := w.snapshotPlayer(e)
	data.MapID, data.X, data.Y = to.mapID, x, y
	w.removePlayer(sess.ID())
	if !w.realm.handoff(w, sess, to, data) {
		w.realm.activeCharacters.CompareAndDelete(e.AccountID, sess.ID())
		w.log.Info("transfer dropped: session closed", "session", sess.ID(), "entity", e.ID)
		return false
	}
	w.log.Info("transfer", "session", sess.ID(), "entity", e.ID, "from", w.mapID, "to", to.mapID)
	return true
}

// returnHome sends a player to the default map's spawn (event end, death in
// an event). A dead player arrives alive.
func (w *World) returnHome(e *Entity) bool {
	if w.realm == nil {
		return false
	}
	home := w.realm.World(w.realm.defaultMap)
	if home == nil {
		return false
	}
	if e.Dead {
		e.Dead = false
		e.ReviveAt = time.Time{}
		e.HP = e.MaxHP
		e.MP = e.MaxMP
	}
	x, y := home.terrain.Spawn()
	return w.transfer(e, home, x, y)
}

func (w *World) onTeleport(sess *net.Session, f proto.Frame) {
	var req proto.TeleportReq
	if err := json.Unmarshal(f.Payload, &req); err != nil {
		_ = sess.Send(proto.CmdS2CTeleportResult, f.Seq, proto.TeleportResult{OK: false, Msg: msgBadPayload})
		return
	}
	w.post(func(w *World) { w.handleTeleport(sess, f.Seq, req) })
}

func (w *World) handleTeleport(sess *net.Session, seq uint32, req proto.TeleportReq) {
	e := w.playerOf(sess)
	mapID := req.MapID
	to, msg := w.teleportCheck(e, mapID)
	var boss proto.BossRow
	if req.BossID != "" && (msg == "" || msg == msgAlreadyHere) {
		boss, msg = w.contestDestination(req)
		if mapID == w.mapID {
			to = w
		}
	}
	if msg != "" {
		gold := 0
		if e != nil {
			gold = e.Gold
		}
		_ = sess.Send(proto.CmdS2CTeleportResult, seq, proto.TeleportResult{OK: false, Msg: msg, MapID: mapID, Gold: gold})
		return
	}
	if to != w {
		e.Gold -= w.realm.defs[mapID].Fee
	}
	_ = sess.Send(proto.CmdS2CTeleportResult, seq, proto.TeleportResult{OK: true, Msg: msgOK, MapID: mapID, Gold: e.Gold})
	if to == w {
		w.jumpLocal(e, boss.X, boss.Y)
		return
	}
	w.advanceGuide(e, guideTeleport)
	if boss.ID != "" {
		w.transfer(e, to, boss.X, boss.Y)
		return
	}
	x, y := to.terrain.Spawn()
	w.transfer(e, to, x, y)
}

// teleportCheck validates a teleport request and returns the target world.
func (w *World) teleportCheck(e *Entity, mapID string) (*World, string) {
	to, msg := w.sharedDestination(e, mapID)
	if msg == "" && e.Gold < w.realm.defs[mapID].Fee {
		return nil, msgNotEnoughGold
	}
	return to, msg
}

func (w *World) sharedDestination(e *Entity, mapID string) (*World, string) {
	if e == nil {
		return nil, msgNotInGame
	}
	if w.realm == nil {
		return nil, msgUnknownMap
	}
	if w.instance {
		return nil, msgInEvent
	}
	if e.Dead {
		return nil, msgDead
	}
	def, ok := w.realm.defs[mapID]
	if !ok || def.Instance || def.DirectEntryOnly {
		return nil, msgUnknownMap
	}
	if mapID == w.mapID {
		return nil, msgAlreadyHere
	}
	if e.Level < def.MinLevel {
		return nil, msgLevelLow
	}
	to := w.realm.World(mapID)
	if to == nil {
		return nil, msgUnknownMap
	}
	return to, ""
}
