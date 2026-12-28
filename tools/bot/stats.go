package main

import (
	"fmt"
	"io"
	"sort"
	"sync"
	"time"
)

// stats collects the counters of one whole bot run. Every bot writes into the
// same struct, so all fields are guarded by mu.
type stats struct {
	mu sync.Mutex

	connected     int
	registered    int
	accountExists int
	registerRetry int
	loggedIn      int
	loginRetry    int
	entered       int

	moveSent int
	moveOK   int
	moveFail int
	moveMsgs map[string]int

	attackSent int
	attackOK   int
	attackFail int
	attackMsgs map[string]int

	damage       int
	damageSelf   int
	monsterKills int
	playerDeath  int
	playerRevive int
	expGains     int

	pushOverflow int

	botErrors int
	botMsgs   map[string]int
}

func newStats() *stats {
	return &stats{
		moveMsgs:   map[string]int{},
		attackMsgs: map[string]int{},
		botMsgs:    map[string]int{},
	}
}

func (s *stats) addConnected() {
	s.mu.Lock()
	s.connected++
	s.mu.Unlock()
}

func (s *stats) addRegistered(exists bool) {
	s.mu.Lock()
	if exists {
		s.accountExists++
	} else {
		s.registered++
	}
	s.mu.Unlock()
}

// addRegisterRetry counts a bot whose register had to be retried after the
// reply timed out. The retry is the same bot's own account, so it is not
// counted as "account already exists".
func (s *stats) addRegisterRetry() {
	s.mu.Lock()
	s.registerRetry++
	s.mu.Unlock()
}

// addLoginRetry counts a bot whose login reply timed out once and was
// retried successfully.
func (s *stats) addLoginRetry() {
	s.mu.Lock()
	s.loginRetry++
	s.mu.Unlock()
}

func (s *stats) addLoggedIn() {
	s.mu.Lock()
	s.loggedIn++
	s.mu.Unlock()
}

func (s *stats) addEntered() {
	s.mu.Lock()
	s.entered++
	s.mu.Unlock()
}

func (s *stats) addMove(ok bool, msg string) {
	s.mu.Lock()
	s.moveSent++
	if ok {
		s.moveOK++
	} else {
		s.moveFail++
		s.moveMsgs[msg]++
	}
	s.mu.Unlock()
}

func (s *stats) addAttack(ok bool, msg string) {
	s.mu.Lock()
	s.attackSent++
	if ok {
		s.attackOK++
	} else {
		s.attackFail++
		s.attackMsgs[msg]++
	}
	s.mu.Unlock()
}

func (s *stats) addDamage(toSelf bool) {
	s.mu.Lock()
	s.damage++
	if toSelf {
		s.damageSelf++
	}
	s.mu.Unlock()
}

func (s *stats) addMonsterKill() {
	s.mu.Lock()
	s.monsterKills++
	s.mu.Unlock()
}

func (s *stats) addPlayerDeath() {
	s.mu.Lock()
	s.playerDeath++
	s.mu.Unlock()
}

func (s *stats) addPlayerRevive() {
	s.mu.Lock()
	s.playerRevive++
	s.mu.Unlock()
}

func (s *stats) addExpGain() {
	s.mu.Lock()
	s.expGains++
	s.mu.Unlock()
}

func (s *stats) addPushOverflow() {
	s.mu.Lock()
	s.pushOverflow++
	s.mu.Unlock()
}

// botError records a fatal problem of one bot. The run continues, the other
// bots are not affected.
func (s *stats) botError(msg string) {
	s.mu.Lock()
	s.botErrors++
	s.botMsgs[msg]++
	s.mu.Unlock()
}

// summary is a copy of the counters without the lock.
type summary struct {
	connected     int
	registered    int
	accountExists int
	registerRetry int
	loggedIn      int
	loginRetry    int
	entered       int

	moveSent int
	moveOK   int
	moveFail int

	attackSent int
	attackOK   int
	attackFail int

	damage       int
	damageSelf   int
	monsterKills int
	playerDeath  int
	playerRevive int
	expGains     int

	pushOverflow int

	botErrors int

	moveMsgs   map[string]int
	attackMsgs map[string]int
	botMsgs    map[string]int
}

func (s *stats) snapshot() summary {
	s.mu.Lock()
	defer s.mu.Unlock()
	return summary{
		connected:     s.connected,
		registered:    s.registered,
		accountExists: s.accountExists,
		registerRetry: s.registerRetry,
		loggedIn:      s.loggedIn,
		loginRetry:    s.loginRetry,
		entered:       s.entered,
		moveSent:      s.moveSent,
		moveOK:        s.moveOK,
		moveFail:      s.moveFail,
		attackSent:    s.attackSent,
		attackOK:      s.attackOK,
		attackFail:    s.attackFail,
		damage:        s.damage,
		damageSelf:    s.damageSelf,
		monsterKills:  s.monsterKills,
		playerDeath:   s.playerDeath,
		playerRevive:  s.playerRevive,
		expGains:      s.expGains,
		pushOverflow:  s.pushOverflow,
		botErrors:     s.botErrors,
		moveMsgs:      copyMap(s.moveMsgs),
		attackMsgs:    copyMap(s.attackMsgs),
		botMsgs:       copyMap(s.botMsgs),
	}
}

func copyMap(in map[string]int) map[string]int {
	out := make(map[string]int, len(in))
	for k, v := range in {
		out[k] = v
	}
	return out
}

// top returns the n most frequent reasons of a counter map.
func top(in map[string]int, n int) []string {
	type kv struct {
		k string
		v int
	}
	list := make([]kv, 0, len(in))
	for k, v := range in {
		list = append(list, kv{k, v})
	}
	sort.Slice(list, func(i, j int) bool {
		if list[i].v != list[j].v {
			return list[i].v > list[j].v
		}
		return list[i].k < list[j].k
	})
	if len(list) > n {
		list = list[:n]
	}
	out := make([]string, 0, len(list))
	for _, e := range list {
		out = append(out, fmt.Sprintf("%s: %d", e.k, e.v))
	}
	return out
}

// print writes the run summary.
func (s *stats) print(w io.Writer, elapsed time.Duration, want int, serverAlive bool) {
	snap := s.snapshot()
	fmt.Fprintln(w, "================ bot 压测汇总 ================")
	fmt.Fprintf(w, "运行时长          : %s\n", elapsed.Round(time.Millisecond))
	fmt.Fprintf(w, "连接成功          : %d\n", snap.connected)
	fmt.Fprintf(w, "注册成功          : %d (账号已存在 %d / 超时重试 %d)\n", snap.registered, snap.accountExists, snap.registerRetry)
	fmt.Fprintf(w, "登录成功          : %d (超时重试 %d)\n", snap.loggedIn, snap.loginRetry)
	fmt.Fprintf(w, "进游戏成功        : %d / %d\n", snap.entered, want)
	fmt.Fprintf(w, "发移动 1007       : %d (接受 %d / 拒绝 %d)\n", snap.moveSent, snap.moveOK, snap.moveFail)
	if reasons := top(snap.moveMsgs, 5); len(reasons) > 0 {
		fmt.Fprintf(w, "  移动拒绝原因    : %v\n", reasons)
	}
	fmt.Fprintf(w, "发攻击 1015       : %d (命中 %d / 失败 %d)\n", snap.attackSent, snap.attackOK, snap.attackFail)
	if reasons := top(snap.attackMsgs, 5); len(reasons) > 0 {
		fmt.Fprintf(w, "  攻击失败原因    : %v\n", reasons)
	}
	fmt.Fprintf(w, "收到 Damage 1016  : %d (自身受伤 %d)\n", snap.damage, snap.damageSelf)
	fmt.Fprintf(w, "怪物被击杀        : %d\n", snap.monsterKills)
	fmt.Fprintf(w, "玩家死亡 / 复活   : %d / %d\n", snap.playerDeath, snap.playerRevive)
	fmt.Fprintf(w, "收到 ExpGain      : %d\n", snap.expGains)
	fmt.Fprintf(w, "AOI 推送丢弃      : %d\n", snap.pushOverflow)
	fmt.Fprintf(w, "出错 bot 数       : %d\n", snap.botErrors)
	if reasons := top(snap.botMsgs, 5); len(reasons) > 0 {
		fmt.Fprintf(w, "  前 5 条错误原因 : %v\n", reasons)
	} else {
		fmt.Fprintf(w, "  前 5 条错误原因 : (无)\n")
	}
	fmt.Fprintf(w, "服务端存活        : %v\n", serverAlive)
	fmt.Fprintln(w, "================================================")
}

// exitCode is 0 only when every bot entered the game, no bot failed and the
// server is still alive after the run.
func (s *stats) exitCode(want int, serverAlive bool) int {
	snap := s.snapshot()
	if snap.entered != want {
		return 1
	}
	if snap.botErrors > 0 {
		return 1
	}
	if !serverAlive {
		return 1
	}
	return 0
}
