package main

import (
	"context"
	"log/slog"
	"net/http"
	"os"
	"os/signal"
	"syscall"
	"time"

	"mirserver/internal/conf"
	"mirserver/internal/game"
	gamenet "mirserver/internal/net"
	"mirserver/internal/store"
)

// defaultWebDir is the production Godot web build path. Overridden by MU_WEB_DIR.
const defaultWebDir = "/home/niubi/study-with-MU/client/godot/builds/web"

func main() {
	os.Exit(run())
}

func run() int {
	logger := slog.New(slog.NewTextHandler(os.Stdout, nil))
	cfg, err := conf.Load("configs/server.yaml")
	if err != nil {
		logger.Error("config", "err", err)
		return 1
	}
	maps, err := game.LoadMaps(cfg.Maps, ".")
	if err != nil {
		logger.Error("map", "err", err)
		return 1
	}
	for _, m := range maps {
		sx, sy := m.Terrain.Spawn()
		logger.Info("map loaded", "id", m.Def.ID, "path", m.Def.Path, "instance", m.Def.Instance, "spawnX", sx, "spawnY", sy)
	}

	announcements, err := game.LoadAnnouncements("configs/announce.yaml")
	if err != nil {
		logger.Error("announcements", "err", err)
		return 1
	}
	content, err := game.LoadContent("configs")
	if err != nil {
		logger.Error("content", "err", err)
		return 1
	}
	logger.Info("content loaded", "monsters", len(content.Monsters), "items", len(content.Items), "skills", len(content.Skills), "spawns", len(content.Spawns))
	events, err := game.LoadEvents("configs/events.yaml")
	if err != nil {
		logger.Error("events", "err", err)
		return 1
	}
	timed, err := game.LoadTimed("configs/events.yaml")
	if err != nil {
		logger.Error("timed events", "err", err)
		return 1
	}
	contest, err := game.LoadBossContest("configs/worldboss.yaml")
	if err != nil {
		logger.Error("world bosses", "err", err)
		return 1
	}
	emotes, err := game.LoadEmotes("configs/emote.yaml")
	if err != nil {
		logger.Error("emotes", "err", err)
		return 1
	}
	wall, err := game.LoadWallRules("configs/wall.yaml")
	if err != nil {
		logger.Error("wall", "err", err)
		return 1
	}
	packets, err := game.LoadPacketRules("configs/redpacket.yaml")
	if err != nil {
		logger.Error("redpacket", "err", err)
		return 1
	}
	market, err := game.LoadMarketConfig("configs/market.yaml")
	if err != nil {
		logger.Error("market", "err", err)
		return 1
	}
	var warCfg game.GuildWarConfig
	if os.Getenv("MU_GUILD_WAR") == "daily" {
		warCfg, err = game.LoadGuildWarConfig("configs/guild_war.yaml")
	} else {
		warCfg, err = game.LoadSiegeConfig("configs/siege.yaml")
	}
	if err != nil {
		logger.Error("guild war", "err", err)
		return 1
	}
	guildCfg, err := game.LoadGuildConfig("configs/guilds.yaml")
	if err == nil {
		err = guildCfg.LoadShop("configs/guildshop.yaml", content.Items)
	}
	if err == nil {
		err = guildCfg.LoadRaid("configs/guildraid.yaml", content.Items)
	}
	if err == nil {
		err = guildCfg.Raid.LoadAuction("configs/guildauction.yaml", content.Items)
	}
	if err == nil {
		err = guildCfg.LoadMap("configs/guildmap.yaml")
	}
	if err == nil {
		err = guildCfg.LoadSeason("configs/guildseason.yaml")
	}
	if err == nil {
		err = guildCfg.LoadFeast("configs/guildfeast.yaml")
	}
	if err == nil {
		err = guildCfg.LoadPin("configs/guildpin.yaml")
	}
	if err == nil {
		err = guildCfg.LoadOps("configs/guildops.yaml", content.Items, maps)
	}
	if err != nil {
		logger.Error("guilds", "err", err)
		return 1
	}

	db, err := store.OpenSQLite(context.Background(), cfg.DBPath)
	if err != nil {
		logger.Error("store", "path", cfg.DBPath, "err", err)
		return 1
	}
	// Deferred before realm.Stop, so it runs after every world has saved.
	defer db.Close()
	logger.Info("store opened", "path", cfg.DBPath)
	srv := gamenet.New(cfg, db, logger)
	grace, err := game.LoadCharacterGrace("configs/characters.yaml")
	if err != nil {
		logger.Error("characters", "err", err)
		return 1
	}
	realm, err := game.NewRealm(game.RealmOptions{
		DeleteGrace: grace,
		Maps:        maps, DefaultMap: cfg.DefaultMap, Accounts: srv.Accounts(),
		Players: db, Mails: db, Guilds: db, GuildCfg: guildCfg, GuildWar: warCfg, Market: market, Packets: packets, Wall: wall, Emotes: emotes,
		Announcements: announcements,
		Content:       content, Events: events, Timed: timed, Contest: contest, Log: logger,
	})
	if err != nil {
		logger.Error("realm", "err", err)
		return 1
	}
	defer realm.Stop()
	realm.Register(srv)
	srv.Accounts().SetClassValidator(realm.StarterClass)
	srv.Mount("/content/catalog.json", realm.CatalogHandler())
	srv.Mount("/admin/", realm.AdminHandler(os.Getenv("ADMIN_TOKEN"), "configs/npcs.yaml"))
	mountWebStatic(srv, logger)

	ctx, stop := signal.NotifyContext(context.Background(), syscall.SIGINT, syscall.SIGTERM)
	defer stop()
	errCh := make(chan error, 1)
	go func() {
		errCh <- srv.ListenAndServe()
	}()
	select {
	case <-ctx.Done():
		shutdownCtx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
		defer cancel()
		if err := srv.Shutdown(shutdownCtx); err != nil {
			logger.Error("shutdown", "err", err)
			return 1
		}
		return 0
	case err := <-errCh:
		if err != nil {
			logger.Error("listen", "err", err)
			return 1
		}
		return 0
	}
}

// mountWebStatic serves the Godot web build from MU_WEB_DIR (or defaultWebDir)
// on "/". If the directory is missing, the route is not registered so the game
// server still starts normally. /healthz and /ws are registered separately and
// take precedence over this catch-all. COOP/COEP are applied only to this mount.
func mountWebStatic(srv *gamenet.Server, logger *slog.Logger) {
	webDir := os.Getenv("MU_WEB_DIR")
	if webDir == "" {
		webDir = defaultWebDir
	}
	info, err := os.Stat(webDir)
	if err != nil || !info.IsDir() {
		logger.Info("web static not mounted", "dir", webDir, "reason", "missing or not a directory")
		return
	}
	srv.Mount("/", gamenet.WithCrossOriginIsolation(http.FileServer(http.Dir(webDir))))
	logger.Info("web static mounted", "dir", webDir)
}
