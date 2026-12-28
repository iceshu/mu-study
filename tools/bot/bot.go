package main

import (
	"context"
	"encoding/json"
	"fmt"
	"math"
	"math/rand"
	"strings"
	"sync"
	"time"

	"nhooyr.io/websocket"

	"mirserver/internal/proto"
)

// Bot side behaviour knobs. They are not game rules, they only say how often
// a bot acts and how far it walks.
const (
	moveInterval      = 1200 * time.Millisecond
	attackInterval    = 900 * time.Millisecond
	heartbeatInterval = 20 * time.Second
	wanderRadius      = 5
	maxPathPoints     = 4
	callTimeout       = 5 * time.Second
	pushBuffer        = 8192
)

// monster is a monster the bot has seen through the AOI.
type monster struct {
	id    int64
	tplID int
	hp    int
	maxHP int
	x     int
	y     int
	// path is the last movement path the server pushed for this monster.
	path  []proto.Point
	at    time.Time
	speed float64
}

// pos estimates where the monster is now. The server pushes the whole path,
// so the monster walks along it at its own speed.
func (m *monster) pos(now time.Time) (int, int) {
	if len(m.path) == 0 {
		return m.x, m.y
	}
	x, y, _ := walkPos(m.path, m.path[0].X, m.path[0].Y, m.speed, now.Sub(m.at))
	return x, y
}

// botState is the part of the bot state the behaviour loop needs.
type botState struct {
	entityID  int64
	mapID     string
	spawnX    int
	spawnY    int
	x         int
	y         int
	dead      bool
	walkKnown bool
	walkDone  bool
	// walkStarted is true once the bot sent its first path. Before that the
	// bot still stands on the tile the enter result gave it.
	walkStarted bool
}

// bot is one websocket client that plays the game.
type bot struct {
	name     string
	password string
	class    int
	addr     string
	assets   *assets
	stats    *stats
	hunt     bool
	verbose  bool
	rng      *rand.Rand

	ctx  context.Context
	conn *websocket.Conn

	seqMu sync.Mutex
	seq   uint32

	pendMu sync.Mutex
	pend   map[uint32]chan proto.Frame

	pushes chan proto.Frame

	mu          sync.Mutex
	entityID    int64
	mapID       string
	spawnX      int
	spawnY      int
	ownPath     []proto.Point
	ownSpeed    float64
	ownAt       time.Time
	dead        bool
	monsters    map[int64]*monster
	connErr     error
	lastAttack  time.Time
	walkStarted bool
}

func newBot(name string, opt options, assets *assets, st *stats, seed int64) *bot {
	return &bot{
		name:     name,
		password: opt.password,
		class:    opt.class,
		addr:     opt.addr,
		assets:   assets,
		stats:    st,
		hunt:     opt.hunt,
		verbose:  opt.verbose,
		rng:      rand.New(rand.NewSource(seed)),
		pend:     map[uint32]chan proto.Frame{},
		pushes:   make(chan proto.Frame, pushBuffer),
		monsters: map[int64]*monster{},
	}
}

// run plays one bot from registration to the end of the run. Every error is
// reported to the stats, the other bots keep running.
func (b *bot) run(ctx context.Context) {
	b.ctx = ctx
	conn, _, err := websocket.Dial(ctx, b.addr, nil)
	if err != nil {
		b.fail("dial: %v", err)
		return
	}
	b.conn = conn
	b.stats.addConnected()
	go b.readLoop()
	go b.pushLoop()

	if err := b.register(ctx); err != nil {
		b.fail("register: %v", err)
		return
	}
	token, err := b.login(ctx)
	if err != nil {
		b.fail("login: %v", err)
		return
	}
	if err := b.enter(ctx, token); err != nil {
		b.fail("enter: %v", err)
		return
	}
	if _, err := b.assets.mapFor(b.currentMapID()); err != nil {
		// Not fatal: the bot stays in the game but cannot plan a path.
		b.logf("map load failed: %v", err)
	}
	b.play(ctx)
}

func (b *bot) register(ctx context.Context) error {
	var res proto.RegisterResult
	req := proto.RegisterReq{Username: b.name, Password: b.password, ClassID: b.class}
	attempts, err := b.callRetry(ctx, proto.CmdC2SRegister, proto.CmdS2CRegisterResult, req, &res)
	if err != nil {
		return err
	}
	if attempts > 1 {
		b.stats.addRegisterRetry()
	}
	switch {
	case res.OK:
		b.stats.addRegistered(false)
		return nil
	case res.Msg == "username already exists":
		if attempts > 1 {
			// The first attempt did reach the server and created the
			// account, only the reply was late. This bot owns the
			// account, it is not a pre-existing one.
			b.stats.addRegistered(false)
			return nil
		}
		// The account is still usable, the login below decides.
		b.stats.addRegistered(true)
		return nil
	default:
		return fmt.Errorf("rejected: %s", res.Msg)
	}
}

func (b *bot) login(ctx context.Context) (string, error) {
	var res proto.LoginResult
	req := proto.LoginReq{Username: b.name, Password: b.password}
	attempts, err := b.callRetry(ctx, proto.CmdC2SLogin, proto.CmdS2CLoginResult, req, &res)
	if err != nil {
		return "", err
	}
	if attempts > 1 {
		b.stats.addLoginRetry()
	}
	if !res.OK {
		return "", fmt.Errorf("rejected: %s", res.Msg)
	}
	b.stats.addLoggedIn()
	return res.Token, nil
}

func (b *bot) enter(ctx context.Context, token string) error {
	var res proto.EnterGameResult
	req := proto.EnterGameReq{Token: token}
	if err := b.call(ctx, proto.CmdC2SEnterGame, proto.CmdS2CEnterGameResult, req, &res); err != nil {
		return err
	}
	if !res.OK {
		return fmt.Errorf("rejected: %s", res.Msg)
	}
	b.mu.Lock()
	b.entityID = res.EntityID
	b.mapID = res.MapID
	b.spawnX = res.X
	b.spawnY = res.Y
	b.mu.Unlock()
	b.stats.addEntered()
	b.logf("entered entity=%d map=%s pos=(%d,%d) class=%d", res.EntityID, res.MapID, res.X, res.Y, res.Class)
	return nil
}

// play is the behaviour loop: walk, fight, keep the session alive.
func (b *bot) play(ctx context.Context) {
	moveTick := time.NewTicker(moveInterval)
	attackTick := time.NewTicker(attackInterval)
	hbTick := time.NewTicker(heartbeatInterval)
	defer moveTick.Stop()
	defer attackTick.Stop()
	defer hbTick.Stop()
	for {
		select {
		case <-ctx.Done():
			return
		case <-moveTick.C:
			b.tryMove(ctx)
		case <-attackTick.C:
			b.tryAttack(ctx)
		case <-hbTick.C:
			b.heartbeat(ctx)
		}
	}
}

// tryMove walks a short path around the spawn point. The path always starts
// on the tile the server has the bot on, so the server accepts it.
func (b *bot) tryMove(ctx context.Context) {
	if b.connFailed() {
		return
	}
	st := b.snapshot()
	if st.dead {
		return
	}
	if st.walkStarted && (!st.walkKnown || !st.walkDone) {
		// The server still walks the previous path, or its echo is missing.
		return
	}
	path := b.planPath(st)
	if len(path) < 2 {
		return
	}
	var res proto.MoveResult
	err := b.call(ctx, proto.CmdC2SMove, proto.CmdS2CMoveResult, proto.MoveReq{Path: path}, &res)
	if err != nil {
		b.fail("move: %v", err)
		return
	}
	b.stats.addMove(res.OK, res.Msg)
	if !res.OK {
		b.logf("move rejected: %s", res.Msg)
		return
	}
	b.mu.Lock()
	b.walkStarted = true
	b.mu.Unlock()
}

// tryAttack hits the closest monster the bot knows about. The server checks
// the range, so a bot that is too far away gets an "out of range" answer.
func (b *bot) tryAttack(ctx context.Context) {
	if b.connFailed() {
		return
	}
	st := b.snapshot()
	if st.dead {
		return
	}
	mon, ok := b.nearestMonster(st.x, st.y)
	if !ok {
		return
	}
	now := time.Now()
	cd := time.Duration(b.assets.attack.CDMs) * time.Millisecond
	b.mu.Lock()
	last := b.lastAttack
	b.mu.Unlock()
	if !last.IsZero() && now.Sub(last) < cd {
		return
	}
	mx, my := mon.pos(now)
	if b.hunt && chebyshev(st.x, st.y, mx, my) > b.assets.attack.Range {
		// In hunt mode the bot only swings when the target is in range.
		return
	}
	var res proto.AttackResult
	req := proto.AttackReq{TargetID: mon.id, SkillID: b.assets.attack.ID}
	err := b.call(ctx, proto.CmdC2SAttack, proto.CmdS2CAttackResult, req, &res)
	if err != nil {
		b.fail("attack: %v", err)
		return
	}
	b.mu.Lock()
	b.lastAttack = now
	b.mu.Unlock()
	b.stats.addAttack(res.OK, res.Msg)
	if !res.OK && b.verbose {
		b.logf("attack rejected: %s", res.Msg)
	}
}

// heartbeat keeps the session alive: the server drops a session that stays
// silent for heartbeatTimeoutSec.
func (b *bot) heartbeat(ctx context.Context) {
	if b.connFailed() {
		return
	}
	_ = b.write(proto.CmdHeartbeat, b.nextSeq(), struct{}{})
}

// planPath builds a walkable path for the bot.
func (b *bot) planPath(st botState) []proto.Point {
	m, err := b.assets.mapFor(st.mapID)
	if err != nil || m == nil {
		return nil
	}
	targetX, targetY := st.spawnX, st.spawnY
	hunting := false
	if b.hunt {
		if mon, ok := b.nearestMonster(st.x, st.y); ok {
			mx, my := mon.pos(time.Now())
			targetX, targetY = mx, my
			hunting = true
		}
	}
	if !hunting {
		// Wander inside a small box around the spawn point.
		for i := 0; i < 16; i++ {
			nx := st.spawnX + b.rng.Intn(2*wanderRadius+1) - wanderRadius
			ny := st.spawnY + b.rng.Intn(2*wanderRadius+1) - wanderRadius
			if m.IsWalkable(nx, ny) {
				targetX, targetY = nx, ny
				break
			}
		}
	}
	pts, ok := m.FindPath(st.x, st.y, targetX, targetY)
	if !ok || len(pts) == 0 {
		return nil
	}
	if hunting && len(pts) > 1 {
		// Stop one tile before the monster instead of stepping on it.
		last := pts[len(pts)-1]
		if last.X == targetX && last.Y == targetY {
			pts = pts[:len(pts)-1]
		}
	}
	if len(pts) > maxPathPoints {
		pts = pts[:maxPathPoints]
	}
	if len(pts) < 2 {
		return nil
	}
	out := make([]proto.Point, 0, len(pts))
	for _, p := range pts {
		out = append(out, proto.Point{X: p.X, Y: p.Y})
	}
	return out
}

// nearestMonster returns the monster that is closest to the bot.
func (b *bot) nearestMonster(x, y int) (*monster, bool) {
	b.mu.Lock()
	defer b.mu.Unlock()
	now := time.Now()
	var best *monster
	bestDist := math.MaxInt32
	for _, m := range b.monsters {
		mx, my := m.pos(now)
		d := chebyshev(x, y, mx, my)
		if d < bestDist {
			bestDist = d
			best = m
		}
	}
	return best, best != nil
}

// snapshot returns the current bot state.
func (b *bot) snapshot() botState {
	b.mu.Lock()
	defer b.mu.Unlock()
	st := botState{
		entityID:    b.entityID,
		mapID:       b.mapID,
		spawnX:      b.spawnX,
		spawnY:      b.spawnY,
		dead:        b.dead,
		walkStarted: b.walkStarted,
	}
	if len(b.ownPath) > 0 && b.ownSpeed > 0 {
		nx, ny, done := walkPos(b.ownPath, b.ownPath[0].X, b.ownPath[0].Y, b.ownSpeed, time.Since(b.ownAt))
		st.x, st.y = nx, ny
		st.walkKnown = true
		st.walkDone = done
		return st
	}
	st.x, st.y = b.spawnX, b.spawnY
	st.walkDone = true
	return st
}

func (b *bot) currentMapID() string {
	b.mu.Lock()
	defer b.mu.Unlock()
	return b.mapID
}

// readLoop decodes the frames of the connection. Replies are handed to the
// waiting request, everything else is a push.
func (b *bot) readLoop() {
	for {
		typ, data, err := b.conn.Read(b.ctx)
		if err != nil {
			b.setConnErr(err)
			return
		}
		if typ != websocket.MessageBinary {
			continue
		}
		f, err := proto.Decode(data)
		if err != nil {
			b.setConnErr(fmt.Errorf("decode frame: %w", err))
			return
		}
		if f.Seq != 0 {
			b.pendMu.Lock()
			ch, ok := b.pend[f.Seq]
			if ok {
				delete(b.pend, f.Seq)
			}
			b.pendMu.Unlock()
			if ok {
				ch <- f
				continue
			}
		}
		select {
		case b.pushes <- f:
		default:
			b.stats.addPushOverflow()
		}
	}
}

// pushLoop applies the server pushes to the bot state.
func (b *bot) pushLoop() {
	for {
		select {
		case <-b.ctx.Done():
			return
		case f := <-b.pushes:
			b.handlePush(f)
		}
	}
}

func (b *bot) handlePush(f proto.Frame) {
	switch f.Cmd {
	case proto.CmdS2CAOIspawn:
		var p proto.AOISpawn
		if err := json.Unmarshal(f.Payload, &p); err != nil {
			return
		}
		b.applySpawn(p)
	case proto.CmdS2CAOIDespawn:
		var p proto.AOIDespawn
		if err := json.Unmarshal(f.Payload, &p); err != nil {
			return
		}
		b.mu.Lock()
		for _, id := range p.IDs {
			delete(b.monsters, id)
		}
		b.mu.Unlock()
	case proto.CmdS2CEntityMove:
		var p proto.EntityMove
		if err := json.Unmarshal(f.Payload, &p); err != nil {
			return
		}
		b.applyMove(p)
	case proto.CmdS2CDamage:
		var p proto.Damage
		if err := json.Unmarshal(f.Payload, &p); err != nil {
			return
		}
		b.mu.Lock()
		self := p.TargetID == b.entityID
		b.mu.Unlock()
		b.stats.addDamage(self)
	case proto.CmdS2CEntityDie:
		var p proto.EntityDie
		if err := json.Unmarshal(f.Payload, &p); err != nil {
			return
		}
		b.mu.Lock()
		_, wasMonster := b.monsters[p.EntityID]
		delete(b.monsters, p.EntityID)
		self := p.EntityID == b.entityID
		if self {
			b.dead = true
			b.ownPath = nil
			b.ownSpeed = 0
		}
		b.mu.Unlock()
		if wasMonster {
			b.stats.addMonsterKill()
		}
		if self {
			b.stats.addPlayerDeath()
			b.logf("died")
		}
	case proto.CmdS2CExpGain:
		b.stats.addExpGain()
	}
}

// applySpawn records the monsters of an AOI snapshot. The own entity in the
// snapshot means the bot was revived and stands on the spawn tile again.
func (b *bot) applySpawn(p proto.AOISpawn) {
	b.mu.Lock()
	self := false
	for _, e := range p.Entities {
		if e.ID == b.entityID {
			self = true
			b.spawnX, b.spawnY = e.X, e.Y
			b.dead = false
			b.ownPath = nil
			b.ownSpeed = 0
			b.walkStarted = false
			continue
		}
		if e.Kind != "monster" {
			continue
		}
		b.monsters[e.ID] = &monster{id: e.ID, tplID: e.TplID, hp: e.HP, maxHP: e.MaxHP, x: e.X, y: e.Y}
	}
	b.mu.Unlock()
	if self {
		b.stats.addPlayerRevive()
		b.logf("revived")
	}
}

// applyMove records a movement push. The own entity updates the walk model,
// a monster updates its estimated position.
func (b *bot) applyMove(p proto.EntityMove) {
	now := time.Now()
	b.mu.Lock()
	defer b.mu.Unlock()
	if p.EntityID == b.entityID {
		b.ownPath = p.Path
		b.ownSpeed = p.Speed
		b.ownAt = now
		return
	}
	if m, ok := b.monsters[p.EntityID]; ok {
		m.path = p.Path
		m.at = now
		m.speed = p.Speed
	}
}

// call sends one request and waits for its reply.
func (b *bot) call(ctx context.Context, cmd uint16, replyCmd uint16, req any, out any) error {
	seq := b.nextSeq()
	ch := make(chan proto.Frame, 1)
	b.pendMu.Lock()
	b.pend[seq] = ch
	b.pendMu.Unlock()
	defer func() {
		b.pendMu.Lock()
		delete(b.pend, seq)
		b.pendMu.Unlock()
	}()
	if err := b.write(cmd, seq, req); err != nil {
		return err
	}
	timer := time.NewTimer(callTimeout)
	defer timer.Stop()
	select {
	case f := <-ch:
		if f.Cmd != replyCmd {
			return fmt.Errorf("unexpected reply cmd %d for cmd %d", f.Cmd, cmd)
		}
		if out != nil {
			if err := json.Unmarshal(f.Payload, out); err != nil {
				return fmt.Errorf("decode %d: %w", replyCmd, err)
			}
		}
		return nil
	case <-timer.C:
		return fmt.Errorf("timeout waiting for cmd %d", replyCmd)
	case <-ctx.Done():
		return ctx.Err()
	}
}

// callRetry retries a request once when the reply times out and returns the
// number of attempts it made (1 means no retry happened). Registration
// hashes a bcrypt password, so a 50-bot burst can push one reply past the
// 5s call timeout even though the server is healthy; retrying is safe here
// because register tolerates "username already exists" and login is
// idempotent. Enter is deliberately NOT retried: a second enter could
// double-spawn the player.
func (b *bot) callRetry(ctx context.Context, cmd uint16, replyCmd uint16, req any, out any) (int, error) {
	var err error
	for attempt := 1; attempt <= 2; attempt++ {
		err = b.call(ctx, cmd, replyCmd, req, out)
		if err == nil || !strings.Contains(err.Error(), "timeout") {
			return attempt, err
		}
	}
	return 2, err
}

func (b *bot) write(cmd uint16, seq uint32, payload any) error {
	buf, err := proto.JSONCodec{}.Encode(cmd, seq, payload)
	if err != nil {
		return err
	}
	return b.conn.Write(b.ctx, websocket.MessageBinary, buf)
}

func (b *bot) nextSeq() uint32 {
	b.seqMu.Lock()
	defer b.seqMu.Unlock()
	b.seq++
	return b.seq
}

func (b *bot) setConnErr(err error) {
	b.mu.Lock()
	if b.connErr == nil {
		b.connErr = err
	}
	b.mu.Unlock()
}

func (b *bot) connFailed() bool {
	b.mu.Lock()
	defer b.mu.Unlock()
	return b.connErr != nil
}

// fail records a bot error. It never stops the other bots.
func (b *bot) fail(format string, args ...any) {
	msg := fmt.Sprintf(format, args...)
	b.stats.botError(msg)
	b.logf("ERROR %s", msg)
}

func (b *bot) logf(format string, args ...any) {
	if !b.verbose {
		return
	}
	fmt.Printf("[%s] %s\n", b.name, fmt.Sprintf(format, args...))
}

// walkPos walks a path the way the server walks it: orthogonal steps cost 1
// tile, diagonal steps cost sqrt(2). It returns the reached tile and whether
// the path is finished.
func walkPos(path []proto.Point, x, y int, speed float64, elapsed time.Duration) (int, int, bool) {
	if len(path) == 0 || speed <= 0 {
		return x, y, true
	}
	budget := speed * elapsed.Seconds()
	for _, tgt := range path {
		dx, dy := tgt.X-x, tgt.Y-y
		if dx == 0 && dy == 0 {
			continue
		}
		sx, sy := sign(dx), sign(dy)
		cost := 1.0
		if sx != 0 && sy != 0 {
			cost = math.Sqrt2
		}
		if budget+1e-9 < cost {
			// The entity is between two tiles, stay on the last one.
			return x, y, false
		}
		budget -= cost
		x += sx
		y += sy
	}
	return x, y, true
}

func sign(v int) int {
	switch {
	case v > 0:
		return 1
	case v < 0:
		return -1
	default:
		return 0
	}
}

func chebyshev(ax, ay, bx, by int) int {
	dx := ax - bx
	if dx < 0 {
		dx = -dx
	}
	dy := ay - by
	if dy < 0 {
		dy = -dy
	}
	if dx > dy {
		return dx
	}
	return dy
}
