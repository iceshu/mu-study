# 全服公告与小喇叭

手动公告沿用下方的管理员 Bearer 鉴权。向 `/admin/api/announce` 发 POST，JSON 例如 `{"text":"服务器将在 20:00 维护，请提前下线。"}`。单行非空、最多 140 个 Unicode 码点；204 表示已提交广播，不保证每个终端收到。无离线补发。客户端通过聊天 → 公告查看本次会话最近 50 条。GM 优先于定时公告，定时公告优先于喇叭；当前条播完再切换，待播上限 20 条。

部署时同步 `configs/announce.yaml`（启动必需）、`items.yaml`、`shops.yaml` 和 `monsters.yaml`，并更新客户端 `assets/catalog.json`。`deploy/deploy.sh` 已整目录同步。配置改后重启生效，不热加载；保留站点自己的禁言名单。`schedule` 从启动后首个默认地图 tick 起每隔 `everySec` 秒发送一次，维护模板默认注释。`mutedCharacters` 填角色 ID，限制 1013 各频道，不影响收公告。

世界聊天输入后点「喇叭 ×1」发送 1013 `{channel:"horn", text}`。小喇叭 206 来自商店 2 或蜘蛛掉落；默认 60 字、60 秒冷却。消耗与角色冷却一同存档。成功后同步背包，复用世界频道双向拉黑过滤，以一条 1014 `channel:"world", horn:true` 同时驱动高亮与横幅，旧客户端只显示世界消息。1051 `kind` 为 `gm` / `announcement`（手动 / 定时），`chat_error` 仅反馈给发送者。

# Local live NPC administration

From `server/`, start the server with `ADMIN_TOKEN` supplied through your local environment, then open `http://127.0.0.1:<listen-port>/admin/`. No default token exists. An unset/empty token disables every `/admin/` route with HTTP 503. The login shell is public when enabled; APIs require `Authorization: Bearer …`. The browser keeps the token only in sessionStorage. Use HTTPS if exposing this beyond loopback; the server does not add TLS or rate limiting.

`/admin/api/npcs` supports GET, PUT (complete record with existing `id`), POST (always assigns current max+1, including when an unused explicit ID is supplied; an explicit existing ID is rejected as a duplicate), and DELETE (JSON `{ "id": … }` or `?id=…`). JSON uses lower camel fields. The editor provides name/map/coordinates/type/shop ID fields and multiline dialog (one line per sentence); it preserves the record's `eventId` and `vault` unchanged. Filter by map; click Edit, or Create NPC. Save/delete require confirmation. HTTP error bodies are shown unchanged.

Mutations validate the complete candidate NPC catalog against existing shops, quests, map terrain, and the normal NPC spawn rules. Shops, quests, monsters, and numeric configs are not modified. Before EACH edit, `configs/npcs.yaml.bak` is replaced with the exact bytes of the immediately previous `npcs.yaml` revision (not the first-ever revision). A pre-existing nonregular backup, including a symlink or directory, is rejected. The original bytes are written to a sibling backup temporary file, synced, closed, then atomically renamed to `.bak` before the source is replaced. A backup failure leaves the source and live catalog unchanged. The NPC YAML document is edited as nodes so headers and existing comments survive. After the backup is installed, persistence writes the new source to a sibling temporary file, syncs/closes it, then atomically renames it before publishing the synchronized catalog.

World refreshes are queued for all shared worlds and active instances. Instance initialization is coordinated with catalog publication. Refreshes preserve entity IDs for same-map updates and send old-neighbor despawn/new-neighbor spawn packets. Acknowledgements mean the world queue processed the update, **not** that every client received a socket packet. A stopped world or three-second acknowledgement timeout returns HTTP 503 with `committed but push failed`; disk/catalog changes are already committed. Refresh before deciding whether to retry. Late queued work reconciles to the latest committed catalog.

Godot clicks send 1032 `npcId` (template ID from AOI `tplId`), and apply 1033 lower-camel `text` only for matching sequence/NPC and an open dialog. Offline text and portraits appear immediately and remain on failure or four-second timeout. Closing the scene frees its signal listeners.

## Verification (local only)

```sh
cd server
go test ./...
go vet ./...
go build ./...
go test -race ./internal/game ./internal/net -run 'TestAdminNPC|TestLiveNPC' -count=1
```

`TestAdminNPCLiveWS` is a reusable loopback smoke test: it starts an ephemeral listener with an in-memory account store and temporary NPC YAML, registers/logs in, enters/moves/talks, changes dialog and AOI positions, verifies despawns/spawns and identity, then deletes the NPC. Its listener/worlds shut down at test completion. It never contacts an external host or writes repository configs.

From the repository root, with Godot 4.2.2 available:

```sh
godot --headless --path client/godot --editor --import
xvfb-run -a godot --path client/godot --audio-driver Dummy --rendering-method gl_compatibility --script res://tests/npc_dialog_verify.gd
xvfb-run -a godot --path client/godot --audio-driver Dummy --rendering-method gl_compatibility --script res://tests/npc_dialog_online_verify.gd
```

A fresh Godot cache may need a second import pass after model imports populate class/resource caches. The original verifier saves its screenshot at its pre-existing absolute screenshot path. The extra verifier checks response correlation, failure fallback, portrait/layout retention, and closed-dialog rejection without any network connection.
