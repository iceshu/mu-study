package game

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"strings"
	"sync"
	"time"
	"unicode/utf8"

	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

const (
	guildInviteTTL   = 30 * time.Second
	guildNameMinRune = 2
	guildNameMaxRune = 12

	msgGuildCreated   = "guild created"
	msgGuildInvited   = "invited"
	msgGuildDeclined  = "declined"
	msgGuildNameTaken = "guild name taken"
	msgGuildNameBad   = "bad guild name"
	msgInGuild        = "already in guild"
	msgNotInGuild     = "not in guild"
	msgGuildFull      = "guild full"
	msgNoGuildInvite  = "no invite"
	msgGuildLevel     = "level too low"
	msgGuildLeaderOut = "leader must transfer or disband"
	msgNotGuildLeader = "not guild leader"
	msgGuildNoStore   = "guild service unavailable"
	msgGuildGone      = "guild not found"
)

// GuildConfig is configs/guilds.yaml.
type GuildConfig struct {
	Ops                 *GuildOpsConfig    `yaml:"-"`
	Season              *GuildSeasonConfig `yaml:"-"`
	Feast               *FeastConfig       `yaml:"-"`
	Map                 *GuildMapConfig    `yaml:"-"`
	Pin                 *PinConfig         `yaml:"-"`
	Raid                *RaidConfig        `yaml:"-"`
	Shop                *proto.GuildSupply `yaml:"-"`
	DonateOptions       []int              `yaml:"donateOptions"`
	DonateDailyMax      int                `yaml:"donateDailyMax"`
	DonateExpPerGold    int                `yaml:"donateExpPerGold"`
	LevelExp            []int              `yaml:"levelExp"`
	MemberCapPerLevel   int                `yaml:"memberCapPerLevel"`
	ExpBonusPctPerLevel int                `yaml:"expBonusPctPerLevel"`
	MaxMembers          int                `yaml:"maxMembers"`
	CreateGold          int                `yaml:"createGold"`
	CreateLevel         int                `yaml:"createLevel"`
}

// LoadGuildConfig reads configs/guilds.yaml.
func LoadGuildConfig(path string) (GuildConfig, error) {
	cfg := defaultGuildConfig()
	cfg.MaxMembers, cfg.CreateLevel, cfg.CreateGold = 0, 0, 0
	if err := readYAML(path, &cfg); err != nil {
		return GuildConfig{}, err
	}
	if cfg.MaxMembers <= 0 || cfg.CreateGold < 0 || cfg.CreateLevel <= 0 || !cfg.validProgression() {
		return GuildConfig{}, fmt.Errorf("guilds config incomplete: %+v", cfg)
	}
	return cfg, nil
}

func defaultGuildConfig() GuildConfig {
	return GuildConfig{MaxMembers: 50, CreateGold: 1_000_000, CreateLevel: 100,
		DonateOptions: []int{10000, 50000, 200000}, DonateDailyMax: 3, DonateExpPerGold: 1000,
		LevelExp: []int{100, 300, 600, 1000, 1500, 2200, 3000, 4000, 5500}, MemberCapPerLevel: 5, ExpBonusPctPerLevel: 1}
}

type guildDB interface {
	Encounter(context.Context, int64) (store.Encounter, error)
	FightEncounter(context.Context, int64, int64, int64, int64, *store.Encounter, int) ([]store.Mail, error)
	ExpireEncounter(context.Context, int64) (int64, []store.Mail, error)
	GuildBank(context.Context, int64) (proto.GuildBank, error)
	ChangeBank(context.Context, int64, proto.GuildOp, store.BankRules, func() (store.PlayerData, error)) ([]store.Mail, error)
	GuildBoard(string, int64) ([]proto.GuildPlace, error)
	SettleGuildSeason(string, func(string, proto.GuildPlace, int64, bool) store.MailDraft) ([]store.Mail, error)
	GuildLots(context.Context, int64) ([]proto.GuildLot, error)
	BidGuildLot(context.Context, int64, proto.GuildBid) error
	SettleGuildLot(context.Context, int64) (int64, store.Mail, error)
	ActivePin(context.Context, int64, int64) (store.GuildPin, error)
	PublishPin(context.Context, int64, int64, string, int64) error
	ReadPin(context.Context, int64, int64, int64, int64) error
	SetOfficer(context.Context, int64, int64, int64, bool) error
	GuildPartners(context.Context, int64) ([]proto.GuildPartner, error)
	ChangePact(context.Context, int64, int64, int64, string) ([]int64, error)
	GuildSupply(context.Context, int64, string) (store.GuildSupply, map[int64]store.GuildQuota, error)
	ChangeSupply(context.Context, int64, int64, string, store.SupplyChange) (int64, error)
	Donate(context.Context, int64, int64, string, int, int) (int, int, int, error)
	CreateGuild(ctx context.Context, in store.GuildCreate) (store.Guild, error)
	GetGuild(ctx context.Context, guildID int64) (store.Guild, error)
	GetGuildByName(ctx context.Context, name string) (store.Guild, error)
	GetMember(ctx context.Context, accountID int64) (store.GuildMember, error)
	ListMembers(ctx context.Context, guildID int64) ([]store.GuildMember, error)
	CountMembers(ctx context.Context, guildID int64) (int, error)
	AddMember(ctx context.Context, in store.GuildAddMember) (store.GuildMember, error)
	RemoveMember(ctx context.Context, accountID, guildID int64) error
	TransferLeader(ctx context.Context, guildID, fromAccount, toAccount int64) error
	DisbandGuild(ctx context.Context, guildID, leaderAccount int64) error
	TouchMember(ctx context.Context, accountID int64, name string, class, level int) error
	GuildHall(context.Context, int64) (proto.GuildHall, []proto.GuildQuest, error)
	GuildHallAction(context.Context, int64, int64, string, int) error
}

type guildInvite struct {
	fromAccount int64
	guildID     int64
	at          time.Time
}

// guildBook tracks online sessions for guild chat / sync. Membership lives in
// sqlite; logging out only clears the session pointer.
type guildBook struct {
	refresh sync.Mutex // serialize snapshots across worlds without blocking bonus lookups
	bonus   map[int64]guildBonus
	mu      sync.Mutex
	cfg     GuildConfig
	db      guildDB
	online  map[int64]*net.Session // account -> session
	invites map[int64]guildInvite  // invitee account -> invite
}

func newGuildBook(cfg GuildConfig, db guildDB) *guildBook {
	if cfg.MaxMembers <= 0 {
		cfg = defaultGuildConfig()
	}
	if cfg.DonateOptions == nil && cfg.LevelExp == nil {
		defaults := defaultGuildConfig()
		defaults.MaxMembers, defaults.CreateGold, defaults.CreateLevel = cfg.MaxMembers, cfg.CreateGold, cfg.CreateLevel
		cfg = defaults
	}
	return &guildBook{
		bonus:   make(map[int64]guildBonus),
		cfg:     cfg,
		db:      db,
		online:  map[int64]*net.Session{},
		invites: map[int64]guildInvite{},
	}
}

func (r *Realm) guildStore() guildDB {
	if r == nil || r.guilds == nil {
		return nil
	}
	return r.guilds.db
}

func (b *guildBook) config() GuildConfig {
	if b == nil {
		return defaultGuildConfig()
	}
	b.mu.Lock()
	defer b.mu.Unlock()
	return b.cfg
}

func normalizeGuildName(name string) string {
	return strings.TrimSpace(name)
}

func validGuildName(name string) bool {
	n := utf8.RuneCountInString(name)
	return n >= guildNameMinRune && n <= guildNameMaxRune
}

// bind marks an account online for guild delivery and refreshes member info.
func (b *guildBook) bind(e *Entity) {
	if b == nil || b.db == nil || e == nil || e.AccountID == 0 || e.sess == nil {
		return
	}
	b.mu.Lock()
	b.online[e.AccountID] = e.sess
	b.mu.Unlock()
	_ = b.db.TouchMember(context.Background(), e.AccountID, e.Name, e.Class, e.Level)
	b.pushAccount(e.AccountID)
}

// unbind clears the live session but keeps the membership row.
func (b *guildBook) unbind(accountID int64) {
	if b == nil || accountID == 0 {
		return
	}
	b.mu.Lock()
	delete(b.online, accountID)
	delete(b.bonus, accountID)
	b.mu.Unlock()
	if b.db == nil {
		return
	}
	m, err := b.db.GetMember(context.Background(), accountID)
	if err != nil {
		return
	}
	_ = b.db.TouchMember(context.Background(), accountID, m.Name, m.Class, m.Level)
	b.pushGuild(m.GuildID)
}

func (b *guildBook) isOnline(accountID int64) bool {
	b.mu.Lock()
	defer b.mu.Unlock()
	return b.online[accountID] != nil
}

func (b *guildBook) sessionOf(accountID int64) *net.Session {
	b.mu.Lock()
	defer b.mu.Unlock()
	return b.online[accountID]
}

func (b *guildBook) emptySync() proto.GuildSync {
	return proto.GuildSync{Members: []proto.GuildMemberRow{}}
}

func (b *guildBook) syncOf(guildID int64) (proto.GuildSync, error) {
	if b == nil || b.db == nil || guildID == 0 {
		return b.emptySync(), nil
	}
	b.refresh.Lock()
	defer b.refresh.Unlock()
	g, err := b.db.GetGuild(context.Background(), guildID)
	if err != nil {
		return proto.GuildSync{}, err
	}
	members, err := b.db.ListMembers(context.Background(), guildID)
	if err != nil {
		return proto.GuildSync{}, err
	}
	cfg := b.cfg
	level, into, next := guildLevel(g.Exp, cfg)
	now := time.Now()
	today := dailyDate(now)
	year, month, day := now.In(shanghai).Date()
	tomorrow := time.Date(year, month, day+1, 0, 0, 0, 0, shanghai)
	out := proto.GuildSync{
		DailyResetIn: tomorrow.Unix() - now.Unix(),
		Level:        level, Exp: into, ExpNext: next, MemberCap: memberCap(cfg, level), ExpBonusPct: expBonusPct(cfg, level),
		DonateOptions: cfg.DonateOptions, DonateDailyMax: cfg.DonateDailyMax, DonateExpPerGold: cfg.DonateExpPerGold,
		GuildID: g.ID, Name: g.Name, LeaderID: g.LeaderAccountID,
		Members: make([]proto.GuildMemberRow, 0, len(members)),
	}
	if cfg.Season != nil {
		out.Season, err = b.seasonBoard(g, now)
		if err != nil {
			return proto.GuildSync{}, err
		}
	}
	if cfg.Pin != nil {
		p, err := b.db.ActivePin(context.Background(), guildID, now.Unix())
		if err != nil {
			return proto.GuildSync{}, err
		}
		out.Pin = &proto.GuildPin{Limit: cfg.Pin.Limit, Hours: cfg.Pin.Hours, ID: p.ID, Author: p.Author, Text: p.Body, Remaining: max(0, p.Expires-now.Unix()), Readers: p.Readers}
	}
	var quotas map[int64]store.GuildQuota
	bonus := guildBonus{exp: out.ExpBonusPct}
	var damage map[int64]int
	if cfg.Shop != nil || cfg.Raid != nil || cfg.Map != nil || cfg.Feast != nil {
		s, q, err := b.db.GuildSupply(context.Background(), guildID, today)
		if err != nil {
			return proto.GuildSync{}, err
		}
		quotas = q
		if f := cfg.Feast; f != nil {
			out.Feast = &proto.GuildFeast{Day: today, Open: s.FeastDay == today, Exp: f.Exp, Gold: f.Gold}
		}
		if cfg.Shop != nil {
			out.Supply = cfg.supplySnapshot(g.Exp, s, &bonus)
			out.Supply.Partners, err = b.db.GuildPartners(context.Background(), guildID)
			if err != nil {
				return proto.GuildSync{}, err
			}
			out.Supply.PactRaid = pactRaidPct
		}
		if cfg.Raid != nil {
			out.RaidResetIn = hallMonday(now).AddDate(0, 0, 7).Unix() - now.Unix()
			out.Raid = cfg.Raid.snapshot(&s.Raid, now)
			damage = s.Raid.Members
			if cfg.Raid.Auction != nil {
				out.Lots, err = b.db.GuildLots(context.Background(), guildID)
				if err != nil {
					return proto.GuildSync{}, err
				}
			}
		}
		if cfg.Map != nil {
			out.Map = cfg.Map.snapshot(&s, now)
			bonus.mapExp, bonus.mapGold = out.Map.Exp, out.Map.Gold
			bonus.until = hallMonday(now).AddDate(0, 0, 7)
		}
		if cfg.Ops != nil {
			out.Ops, err = b.opsSnapshot(guildID, s.Captured, now)
			if err != nil {
				return proto.GuildSync{}, err
			}
			bonus.held = s.Captured
		}
		out.ExpBonusPct = bonus.exp + bonus.mapExp
	}
	b.mu.Lock()
	defer b.mu.Unlock()
	for _, m := range members {
		left := cfg.DonateDailyMax
		if m.DonateDay == today {
			left = max(0, left-m.DonateCount)
		}
		q := quotas[m.AccountID]
		if b.online[m.AccountID] != nil {
			personal := bonus
			if out.Feast != nil && out.Feast.Open && q.FeastGuild == guildID {
				personal.feastExp, personal.feastDay = out.Feast.Exp, today
			}
			b.bonus[m.AccountID] = personal
		}
		out.Members = append(out.Members, proto.GuildMemberRow{
			Feasted:  q.FeastGuild != 0,
			Captures: q.Captures, RaidDamage: damage[m.AccountID], RaidHits: q.RaidHits,
			Balance: m.Contribution - q.Spent, Bought: q.Bought, Taken: q.Taken,
			Contribution: m.Contribution, DonateLeft: left,
			AccountID: m.AccountID, Name: m.Name, Class: m.Class, Level: m.Level,
			Role: m.Role, Online: b.online[m.AccountID] != nil,
		})
	}
	return out, nil
}

func (b *guildBook) pushGuild(guildID int64) {
	if b == nil || guildID == 0 {
		return
	}
	msg, err := b.syncOf(guildID)
	if err != nil {
		return
	}
	b.mu.Lock()
	defer b.mu.Unlock()
	for _, m := range msg.Members {
		if sess := b.online[m.AccountID]; sess != nil {
			_ = sess.Send(proto.CmdS2CGuildSync, 0, msg)
		}
	}
}

func (b *guildBook) pushAccount(accountID int64) {
	if b == nil || b.db == nil || accountID == 0 {
		return
	}
	m, err := b.db.GetMember(context.Background(), accountID)
	if errors.Is(err, store.ErrGuildMemberNotFound) {
		if sess := b.sessionOf(accountID); sess != nil {
			_ = sess.Send(proto.CmdS2CGuildSync, 0, b.emptySync())
		}
		return
	}
	if err != nil {
		return
	}
	b.pushGuild(m.GuildID)
}

func (b *guildBook) sendEmpty(accountID int64) {
	b.refresh.Lock()
	defer b.refresh.Unlock()
	b.mu.Lock()
	delete(b.bonus, accountID)
	b.mu.Unlock()
	if sess := b.sessionOf(accountID); sess != nil {
		_ = sess.Send(proto.CmdS2CGuildSync, 0, b.emptySync())
	}
}

func (b *guildBook) broadcastChat(guildID int64, msg proto.ChatMsg, skip map[int64]bool) {
	if b == nil || guildID == 0 {
		return
	}
	members, err := b.db.ListMembers(context.Background(), guildID)
	if err != nil {
		return
	}
	b.mu.Lock()
	defer b.mu.Unlock()
	for _, m := range members {
		if sess := b.online[m.AccountID]; sess != nil && !skip[m.AccountID] {
			_ = sess.Send(proto.CmdS2CChat, 0, msg)
		}
	}
}

func (b *guildBook) setInvite(toAccount, fromAccount, guildID int64, now time.Time) {
	b.mu.Lock()
	defer b.mu.Unlock()
	b.invites[toAccount] = guildInvite{fromAccount: fromAccount, guildID: guildID, at: now}
}

func (b *guildBook) takeInvite(toAccount, fromAccount int64, now time.Time) (guildInvite, bool) {
	b.mu.Lock()
	defer b.mu.Unlock()
	inv, ok := b.invites[toAccount]
	if !ok || inv.fromAccount != fromAccount || now.Sub(inv.at) > guildInviteTTL {
		return guildInvite{}, false
	}
	delete(b.invites, toAccount)
	return inv, true
}

func (b *guildBook) dropInvite(toAccount, fromAccount int64) bool {
	b.mu.Lock()
	defer b.mu.Unlock()
	inv, ok := b.invites[toAccount]
	if !ok || inv.fromAccount != fromAccount {
		return false
	}
	delete(b.invites, toAccount)
	return true
}

// ---------------------------------------------------------------- world side

func (w *World) onGuildCreate(sess *net.Session, f proto.Frame) {
	var req proto.GuildCreateReq
	if err := json.Unmarshal(f.Payload, &req); err != nil {
		_ = sess.Send(proto.CmdS2CGuildResult, f.Seq, proto.GuildResult{Msg: msgBadPayload})
		return
	}
	seq := f.Seq
	name := normalizeGuildName(req.Name)
	w.post(func(w *World) {
		ok, msg, gold := w.guildCreate(w.playerOf(sess), name)
		_ = sess.Send(proto.CmdS2CGuildResult, seq, proto.GuildResult{OK: ok, Msg: msg, Gold: gold})
	})
}

func (w *World) guildCreate(e *Entity, name string) (bool, string, int) {
	if e == nil {
		return false, msgNotInGame, 0
	}
	if w.realm == nil || w.realm.guilds == nil || w.realm.guilds.db == nil {
		return false, msgGuildNoStore, e.Gold
	}
	b := w.realm.guilds
	cfg := b.config()
	if !validGuildName(name) {
		return false, msgGuildNameBad, e.Gold
	}
	if e.Level < cfg.CreateLevel {
		return false, msgGuildLevel, e.Gold
	}
	if e.Gold < cfg.CreateGold {
		return false, msgNotEnoughGold, e.Gold
	}
	if _, err := b.db.GetMember(context.Background(), e.AccountID); err == nil {
		return false, msgInGuild, e.Gold
	} else if !errors.Is(err, store.ErrGuildMemberNotFound) {
		return false, err.Error(), e.Gold
	}
	if _, err := b.db.GetGuildByName(context.Background(), name); err == nil {
		return false, msgGuildNameTaken, e.Gold
	} else if !errors.Is(err, store.ErrGuildNotFound) {
		return false, err.Error(), e.Gold
	}
	e.Gold -= cfg.CreateGold
	w.savePlayer(e)
	g, err := b.db.CreateGuild(context.Background(), store.GuildCreate{
		Name: name, LeaderAccountID: e.AccountID,
		LeaderName: e.Name, LeaderClass: e.Class, LeaderLevel: e.Level,
	})
	if err != nil {
		e.Gold += cfg.CreateGold
		w.savePlayer(e)
		switch {
		case errors.Is(err, store.ErrGuildExists):
			return false, msgGuildNameTaken, e.Gold
		case errors.Is(err, store.ErrAlreadyInGuild):
			return false, msgInGuild, e.Gold
		default:
			return false, err.Error(), e.Gold
		}
	}
	b.mu.Lock()
	if e.sess != nil {
		b.online[e.AccountID] = e.sess
	}
	b.mu.Unlock()
	w.refreshWarGuild(e)
	b.pushGuild(g.ID)
	w.send(e, proto.CmdS2CAttrSync, 0, w.attrSyncOf(e))
	return true, msgGuildCreated, e.Gold
}

func (w *World) onGuildInvite(sess *net.Session, f proto.Frame) {
	var req proto.GuildInviteReq
	if err := json.Unmarshal(f.Payload, &req); err != nil {
		_ = sess.Send(proto.CmdS2CGuildResult, f.Seq, proto.GuildResult{Msg: msgBadPayload})
		return
	}
	seq := f.Seq
	w.post(func(w *World) {
		msg := w.guildInvite(w.playerOf(sess), req.TargetID, time.Now())
		_ = sess.Send(proto.CmdS2CGuildResult, seq, proto.GuildResult{OK: msg == msgGuildInvited, Msg: msg})
	})
}

func (w *World) guildInvite(e *Entity, targetID int64, now time.Time) string {
	if e == nil {
		return msgNotInGame
	}
	if w.realm == nil || w.realm.guilds == nil || w.realm.guilds.db == nil {
		return msgGuildNoStore
	}
	t := w.entities[targetID]
	if t == nil || t.Kind != "player" || t.ID == e.ID || !w.inView(e.X, e.Y, t.ID) {
		return msgInvalidTarget
	}
	b := w.realm.guilds
	if w.blocked(e.AccountID, t.AccountID) {
		return msgInvalidTarget
	}
	from, err := b.db.GetMember(context.Background(), e.AccountID)
	if errors.Is(err, store.ErrGuildMemberNotFound) {
		return msgNotInGuild
	}
	if err != nil {
		return err.Error()
	}
	if _, err := b.db.GetMember(context.Background(), t.AccountID); err == nil {
		return msgInGuild
	} else if !errors.Is(err, store.ErrGuildMemberNotFound) {
		return err.Error()
	}
	n, err := b.db.CountMembers(context.Background(), from.GuildID)
	if err != nil {
		return err.Error()
	}
	g, err := b.db.GetGuild(context.Background(), from.GuildID)
	if err != nil {
		return err.Error()
	}
	level, _, _ := guildLevel(g.Exp, b.cfg)
	if n >= memberCap(b.cfg, level) {
		return msgGuildFull
	}
	b.setInvite(t.AccountID, e.AccountID, from.GuildID, now)
	w.send(t, proto.CmdS2CGuildInvite, 0, proto.GuildInvite{
		FromID: e.ID, FromName: e.Name, GuildID: g.ID, GuildName: g.Name,
	})
	return msgGuildInvited
}

func (w *World) onGuildReply(sess *net.Session, f proto.Frame) {
	var req proto.GuildReplyReq
	if err := json.Unmarshal(f.Payload, &req); err != nil {
		_ = sess.Send(proto.CmdS2CGuildResult, f.Seq, proto.GuildResult{Msg: msgBadPayload})
		return
	}
	seq := f.Seq
	w.post(func(w *World) {
		msg := w.guildReply(w.playerOf(sess), req.FromID, req.Accept, time.Now())
		_ = sess.Send(proto.CmdS2CGuildResult, seq, proto.GuildResult{OK: msg == msgOK, Msg: msg})
	})
}

func (w *World) guildReply(e *Entity, fromID int64, accept bool, now time.Time) string {
	if e == nil || w.realm == nil || w.realm.guilds == nil || w.realm.guilds.db == nil {
		return msgNotInGame
	}
	from := w.entities[fromID]
	if from == nil || from.Kind != "player" {
		return msgNoGuildInvite
	}
	b := w.realm.guilds
	if !accept {
		if b.dropInvite(e.AccountID, from.AccountID) {
			w.send(from, proto.CmdS2CGuildResult, 0, proto.GuildResult{Msg: msgGuildDeclined})
		}
		return msgOK
	}
	if w.blocked(e.AccountID, from.AccountID) {
		return msgNoGuildInvite
	}
	inv, ok := b.takeInvite(e.AccountID, from.AccountID, now)
	if !ok {
		return msgNoGuildInvite
	}
	return w.joinGuild(e, inv.guildID)
}

func (w *World) joinGuild(e *Entity, guildID int64) string {
	b := w.realm.guilds
	g, err := b.db.GetGuild(context.Background(), guildID)
	if err != nil {
		return msgGuildGone
	}
	level, _, _ := guildLevel(g.Exp, b.cfg)
	_, err = b.db.AddMember(context.Background(), store.GuildAddMember{
		AccountID: e.AccountID, GuildID: guildID,
		Name: e.Name, Class: e.Class, Level: e.Level,
		MaxMembers: memberCap(b.cfg, level),
	})
	if err != nil {
		switch {
		case errors.Is(err, store.ErrGuildFull):
			return msgGuildFull
		case errors.Is(err, store.ErrAlreadyInGuild):
			return msgInGuild
		case errors.Is(err, store.ErrGuildNotFound):
			return msgGuildGone
		default:
			return err.Error()
		}
	}
	b.mu.Lock()
	if e.sess != nil {
		b.online[e.AccountID] = e.sess
	}
	b.mu.Unlock()
	w.refreshWarGuild(e)
	if e.warGuild != 0 {
		w.broadcastTitle(e)
	}
	b.pushGuild(guildID)
	return msgOK
}

func (w *World) onGuildLeave(sess *net.Session, f proto.Frame) {
	seq := f.Seq
	w.post(func(w *World) {
		msg := w.guildLeave(w.playerOf(sess))
		_ = sess.Send(proto.CmdS2CGuildResult, seq, proto.GuildResult{OK: msg == msgOK, Msg: msg})
	})
}

func (w *World) guildLeave(e *Entity) string {
	if w.war != nil {
		return msgInEvent
	}
	if e == nil {
		return msgNotInGame
	}
	if w.realm == nil || w.realm.guilds == nil || w.realm.guilds.db == nil {
		return msgGuildNoStore
	}
	b := w.realm.guilds
	m, err := b.db.GetMember(context.Background(), e.AccountID)
	if errors.Is(err, store.ErrGuildMemberNotFound) {
		return msgNotInGuild
	}
	if err != nil {
		return err.Error()
	}
	g, err := b.db.GetGuild(context.Background(), m.GuildID)
	if err != nil {
		return err.Error()
	}
	n, err := b.db.CountMembers(context.Background(), m.GuildID)
	if err != nil {
		return err.Error()
	}
	if g.LeaderAccountID == e.AccountID {
		if n > 1 {
			// MU 惯例：盟主不能直接退，须先转让或解散。
			return msgGuildLeaderOut
		}
		if err := b.disband(m.GuildID, e.AccountID); err != nil {
			return err.Error()
		}
		e.warGuild = 0
		w.broadcastTitle(e)
		b.sendEmpty(e.AccountID)
		return msgOK
	}
	if err := b.db.RemoveMember(context.Background(), e.AccountID, m.GuildID); err != nil {
		return err.Error()
	}
	e.warGuild = 0
	w.broadcastTitle(e)
	b.sendEmpty(e.AccountID)
	b.pushGuild(m.GuildID)
	return msgOK
}

func (w *World) onGuildTransfer(sess *net.Session, f proto.Frame) {
	var req proto.GuildTransferReq
	if err := json.Unmarshal(f.Payload, &req); err != nil {
		_ = sess.Send(proto.CmdS2CGuildResult, f.Seq, proto.GuildResult{Msg: msgBadPayload})
		return
	}
	seq := f.Seq
	w.post(func(w *World) {
		msg := w.guildTransfer(w.playerOf(sess), req.TargetAccountID)
		_ = sess.Send(proto.CmdS2CGuildResult, seq, proto.GuildResult{OK: msg == msgOK, Msg: msg})
	})
}

func (w *World) guildTransfer(e *Entity, targetAccount int64) string {
	if e == nil {
		return msgNotInGame
	}
	if w.realm == nil || w.realm.guilds == nil || w.realm.guilds.db == nil {
		return msgGuildNoStore
	}
	if targetAccount == 0 || targetAccount == e.AccountID {
		return msgInvalidTarget
	}
	b := w.realm.guilds
	m, err := b.db.GetMember(context.Background(), e.AccountID)
	if errors.Is(err, store.ErrGuildMemberNotFound) {
		return msgNotInGuild
	}
	if err != nil {
		return err.Error()
	}
	g, err := b.db.GetGuild(context.Background(), m.GuildID)
	if err != nil {
		return err.Error()
	}
	if g.LeaderAccountID != e.AccountID {
		return msgNotGuildLeader
	}
	if err := b.db.TransferLeader(context.Background(), m.GuildID, e.AccountID, targetAccount); err != nil {
		switch {
		case errors.Is(err, store.ErrGuildMemberNotFound):
			return msgInvalidTarget
		default:
			if err.Error() == "not guild leader" {
				return msgNotGuildLeader
			}
			return err.Error()
		}
	}
	b.pushGuild(m.GuildID)
	return msgOK
}

func (w *World) onGuildDisband(sess *net.Session, f proto.Frame) {
	seq := f.Seq
	w.post(func(w *World) {
		msg := w.guildDisband(w.playerOf(sess))
		_ = sess.Send(proto.CmdS2CGuildResult, seq, proto.GuildResult{OK: msg == msgOK, Msg: msg})
	})
}

func (b *guildBook) disband(gid, actor int64) error {
	ctx := context.Background()
	partners, err := b.db.GuildPartners(ctx, gid)
	if err != nil {
		return err
	}
	if err = b.db.DisbandGuild(ctx, gid, actor); err != nil {
		return err
	}
	for _, partner := range partners {
		if partner.State != "open" {
			b.pushGuild(partner.ID)
		}
	}
	return nil
}

func (w *World) guildDisband(e *Entity) string {
	if e == nil {
		return msgNotInGame
	}
	if w.realm == nil || w.realm.guilds == nil || w.realm.guilds.db == nil {
		return msgGuildNoStore
	}
	b := w.realm.guilds
	m, err := b.db.GetMember(context.Background(), e.AccountID)
	if errors.Is(err, store.ErrGuildMemberNotFound) {
		return msgNotInGuild
	}
	if err != nil {
		return err.Error()
	}
	members, err := b.db.ListMembers(context.Background(), m.GuildID)
	if err != nil {
		return err.Error()
	}
	if err := b.disband(m.GuildID, e.AccountID); err != nil {
		if err.Error() == "not guild leader" {
			return msgNotGuildLeader
		}
		return err.Error()
	}
	if w.realm.war != nil {
		for _, dst := range w.realm.allWorlds() {
			dst.post(func(dst *World) {
				for _, p := range dst.playerEntities() {
					if p.warGuild == m.GuildID {
						p.warGuild = 0
						dst.broadcastTitle(p)
					}
				}
			})
		}
	}
	for _, mem := range members {
		b.sendEmpty(mem.AccountID)
	}
	return msgOK
}

func (w *World) onGuildQuery(sess *net.Session, f proto.Frame) {
	seq := f.Seq
	w.post(func(w *World) {
		e := w.playerOf(sess)
		if e == nil {
			_ = sess.Send(proto.CmdS2CGuildResult, seq, proto.GuildResult{Msg: msgNotInGame})
			return
		}
		e.markGuide(guideGuild)
		if w.realm == nil || w.realm.guilds == nil {
			_ = sess.Send(proto.CmdS2CGuildSync, seq, proto.GuildSync{Members: []proto.GuildMemberRow{}})
			_ = sess.Send(proto.CmdS2CGuildResult, seq, proto.GuildResult{OK: true, Msg: msgOK})
			return
		}
		b := w.realm.guilds
		if b.db == nil {
			_ = sess.Send(proto.CmdS2CGuildSync, seq, b.emptySync())
			_ = sess.Send(proto.CmdS2CGuildResult, seq, proto.GuildResult{OK: true, Msg: msgOK})
			return
		}
		var req struct {
			Recruit string
			GuildID int64
		}
		if len(f.Payload) > 0 && json.Unmarshal(f.Payload, &req) != nil {
			_ = sess.Send(proto.CmdS2CGuildResult, seq, proto.GuildResult{Msg: msgBadPayload})
			return
		}
		now := time.Now()
		if req.Recruit != "" {
			if reason := w.recruitAction(e, req.Recruit, req.GuildID, now); reason != msgOK {
				_ = sess.Send(proto.CmdS2CGuildResult, seq, proto.GuildResult{Msg: reason})
				return
			}
		}
		m, err := b.db.GetMember(context.Background(), e.AccountID)
		if errors.Is(err, store.ErrGuildMemberNotFound) {
			board := b.emptySync()
			board.Recruits = w.recruitBoard(e, now)
			_ = sess.Send(proto.CmdS2CGuildSync, seq, board)
			_ = sess.Send(proto.CmdS2CGuildResult, seq, proto.GuildResult{OK: true, Msg: msgOK})
			return
		}
		if err != nil {
			_ = sess.Send(proto.CmdS2CGuildResult, seq, proto.GuildResult{Msg: err.Error()})
			return
		}
		msg, err := b.syncOf(m.GuildID)
		if err != nil {
			_ = sess.Send(proto.CmdS2CGuildResult, seq, proto.GuildResult{Msg: err.Error()})
			return
		}
		ad := w.recruits[m.GuildID]
		active := ad.leader == e.ID && now.Before(ad.until)
		msg.Recruiting = &active
		_ = sess.Send(proto.CmdS2CGuildSync, seq, msg)
		_ = sess.Send(proto.CmdS2CGuildResult, seq, proto.GuildResult{OK: true, Msg: msgOK})
	})
}
