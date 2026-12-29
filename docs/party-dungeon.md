# G11 · 组队副本

入口：队伍 → 副本。队长发起 60 秒集结，队员确认后，队长点击「确认出发」作为自己的确认。仅已确认的 2–5 人进场。队员在不同地图时仍可收到提示，需在队长发起集结的共享地图确认、入场。队伍名单变化取消集结，个人退出副本放弃奖励。

- C2S `1121` `{action, check, fee}`: `info`, `open`, `confirm`, `decline`, `start`, `leave`. Echo the invitation ID and the character's own quoted fee. The server rechecks the roster, map, state, price and funds before transfer.
- S2C `1122`: `phase` = `lobby`, `check`, `closed`, `run`, `result` or `error`. Lobby/check carry `members`, `leader`, `ready`, `check`, `free`, `fee`; run carries `wave`, `waves`, `seconds`, `remaining`, `dead`; `msg` carries hints and settlement text.
- Instance uses `devilsquare` and existing monster templates. HP and attack percentages add the configured steps for each member above one and each whole average level above one. Scaling is fixed at launch. Spectators receive local combat updates and revive on wave clear. A disconnected character keeps a seat and remains eligible for settlement until the run ends. No in-progress instances survive a server restart.
- `partyDungeon` in the character JSON tracks usage by Shanghai date. Completion advances the existing `event` daily slot. Rewards are per participant, with item overflow via system mail. The server uses individual player saves with compensating saves on entry failure, not a single multi-character transaction.

## Release sync

Ship the matching client and server with **both** `server/configs/party_dungeon.yaml` and `server/configs/daily.yaml` under the runtime configs directory. Restart the server to load. Missing dungeon config disables entry; no new map, models or schema migration required. Verify with two characters, check the third entry quotes 5000 gold, and reconnect during a live wave.

Tests: from `server`, `go test ./...` and `go test -race ./internal/game ./internal/net -run PartyDungeon`. From `client/godot`, import first, then run `DUNGEON_OUT=<existing-directory> xvfb-run -a godot --rendering-method gl_compatibility --script tests/party_dungeon_verify.gd`.
