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
