// Command bot is a load test client for the MU game server.
//
// Every bot opens its own websocket, registers, logs in, enters the game and
// then plays: it walks around its spawn point and attacks the closest
// monster it can see. The protocol, the map data and the game numbers (skill
// id, skill range, skill cooldown) all come from the server checkout, so the
// bot never carries a rule of its own.
//
// Usage:
//
//	go run . -addr ws://127.0.0.1:18080/ws -n 50 -dur 75s
package main

import (
	"context"
	"flag"
	"fmt"
	"net/http"
	"net/url"
	"os"
	"os/signal"
	"sync"
	"syscall"
	"time"
)

const (
	defaultAddr      = "ws://127.0.0.1:18080/ws"
	defaultBotCount  = 50
	defaultDuration  = 75 * time.Second
	defaultServerDir = "../../server"
)

type options struct {
	addr      string
	count     int
	duration  time.Duration
	serverDir string
	class     int
	hunt      bool
	password  string
	verbose   bool
}

func main() {
	var opt options
	flag.StringVar(&opt.addr, "addr", defaultAddr, "websocket endpoint of the game server")
	flag.IntVar(&opt.count, "n", defaultBotCount, "number of bots")
	flag.DurationVar(&opt.duration, "dur", defaultDuration, "how long the bots stay in the game")
	flag.StringVar(&opt.serverDir, "server-dir", defaultServerDir, "server checkout that holds configs/ and the maps")
	flag.IntVar(&opt.class, "class", 1, "class id the bots register with")
	flag.BoolVar(&opt.hunt, "hunt", false, "bots walk to the closest visible monster instead of wandering around the spawn")
	flag.StringVar(&opt.password, "password", "bot-test-password", "password of every bot account")
	flag.BoolVar(&opt.verbose, "v", false, "print every bot event")
	flag.Parse()

	if opt.count <= 0 {
		fmt.Fprintln(os.Stderr, "bot: -n must be positive")
		os.Exit(2)
	}

	assets, err := loadAssets(opt.serverDir, opt.class)
	if err != nil {
		fmt.Fprintf(os.Stderr, "bot: %v\n", err)
		os.Exit(2)
	}
	fmt.Printf("bot: server=%s bots=%d dur=%s attack-skill=%d(%s) range=%d cd=%dms maps=%d\n",
		opt.serverDir, opt.count, opt.duration, assets.attack.ID, assets.attack.Name,
		assets.attack.Range, assets.attack.CDMs, len(assets.mapPaths))

	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	sig := make(chan os.Signal, 1)
	signal.Notify(sig, syscall.SIGINT, syscall.SIGTERM)
	go func() {
		<-sig
		fmt.Fprintln(os.Stderr, "bot: interrupted, stopping the bots")
		cancel()
	}()

	runCtx, stopRun := context.WithTimeout(ctx, opt.duration)
	defer stopRun()

	st := newStats()
	var wg sync.WaitGroup
	started := time.Now()
	for i := 0; i < opt.count; i++ {
		name := fmt.Sprintf("bot%03d", i+1)
		seed := time.Now().UnixNano() + int64(i)*7919
		wg.Add(1)
		go func() {
			defer wg.Done()
			newBot(name, opt, assets, st, seed).run(runCtx)
		}()
	}
	wg.Wait()
	elapsed := time.Since(started)

	alive := probeHealth(opt.addr)
	st.print(os.Stdout, elapsed, opt.count, alive)
	os.Exit(st.exitCode(opt.count, alive))
}

// probeHealth asks the server whether it is still alive.
func probeHealth(addr string) bool {
	u, err := url.Parse(addr)
	if err != nil || u.Host == "" {
		return false
	}
	scheme := "http"
	if u.Scheme == "wss" {
		scheme = "https"
	}
	client := &http.Client{Timeout: 3 * time.Second}
	resp, err := client.Get(scheme + "://" + u.Host + "/healthz")
	if err != nil {
		return false
	}
	defer resp.Body.Close()
	return resp.StatusCode == http.StatusOK
}
