# Calmness / 安宁池 — shared teleport destination (balance review remains separate)

Do not merge until the user reviews HP. Local main 8719049 was re-scanned before implementation: monster tplIds are exactly 1–40; 41–50 are unoccupied. No remote/production state was queried.

## Verification / entry

```sh
export PATH="$HOME/go/bin:$PATH"
cd server
go vet ./...
go build ./...
go test ./...
CALMNESS_BINARY_SMOKE=1 go test ./internal/net -run '^TestCalmnessBinarySmoke$' -count=1 -v
```

The opt-in smoke builds and runs **cmd/server**, copies configs to a temporary directory, uses a throwaway SQLite database and loopback port, seeds ten Lv400 test characters with saved `mapId=calmness` at each group center, logs in and sends EnterGame, and checks real monster AOI for all ten templates. It shuts the child process down. No repository database, production credentials, or external server is used. The permanent real-config game test additionally counts all 25 live monsters and checks exact spawn rows, HP, respawns, rank, IDs, bounds and minLevel.

## Approved entry (2026-11-06)

Calmness is a normal shared destination in the **existing teleport NPC** list (`NpcDialog` 1033 → command 1049). No new NPC, physical portal or entry UI is introduced. `directEntryOnly` is removed.

- Minimum level **150**; fee **10000 gold**.
- Arrival **(40,12)**, read by `handleTeleport` from the existing TMJ `spawnX/spawnY` via `terrain.Spawn()`; no second server spawn definition.
- Inclusive safe rectangle **[[34,6,46,18]]** (13×13). Arrival is walkable and inside it; standard server safe-zone PK checks apply.
- Lv149 is refused with `level too low`; insufficient funds with `not enough gold`. Both retain their gold and original map. Lv150 with 20000 arrives with 10000 remaining.
- Existing NPCs elsewhere list Calmness automatically. The map itself still has no new NPC or portal; return uses the existing teleport protocol, not a newly authored physical exit.
- Raklion fee **5000** and frost_spider_queen tpl38 level **150**, HP **150000**, atk **435**, def **126** are unchanged.

`go test ./internal/net -run TestCalmnessTeleportEntry -v` exercises real 1033/1049 frames on an isolated loopback WebSocket and in-memory DB (including refusals, unchanged gold/map, arrival and return). The real-config game regression checks safe arrival and all 25 live monsters. The opt-in binary smoke above remains useful for monster AOI, not entry level gating.

`configs/maps/calmness.tmj` remains flat, walkable 80×80 terrain, reproducible with `go run ./tools/mapgen -map calmness`. Its existing (40,12) spawn is now the approved player arrival. The separate draft observation rectangle remains preview metadata, not the safe-zone source.

Client terrain/region metadata load both online and offline; only synthetic preview monsters remain offline-only. `calmness_region.json` records spawn [40,12] and minLevel 150. Existing NPC dialogue buttons render server-provided destination/name/level/fee and send the existing teleport request; online success/arrival still depend on server 1050. Offline previews remain available without a server.

## Draft-approved inputs (HP still pending user review)

|tplId|key|level|HP|respawn seconds|
|---:|---|---:|---:|---:|
|41|tree_spirit|95|63275|20|
|42|poison_tree_spirit|96|63950|20|
|43|cruel_tree_spirit|102|68000|25|
|44|shadow_minion|98|65300|20|
|45|shadow_knight|100|66650|25|
|46|shadow_warrior|104|69350|25|
|47|lightning_giant|97|64625|25|
|48|ghost_giant|106|70700|30|
|49|frost_giant|107|71375|30|
|50|medusa|175|1400000|600|

IDs are `calmness_` + key. Nine rank=normal/boss=false templates, Medusa rank=boss/boss=true. Layout exactly matches both source drafts: three rows at y=24/40/56, x=18/40/62, counts 3/3/3, 3/3/3, 2/2/2, radius=2; Medusa (40,70), count=1, radius=0. Total 24+1.

## Derived vs defaulted (provisional, not official balance)

`content.go` does NOT derive stats from monster level. Its only relevant combat fallback is atk=damageMax if atk is omitted. Here atk is explicit and equal to damageMax, following Raklion YAML. The following are authored using the **same documented derivation as Raklion**, rounded to nearest integer (not truncation; Raklion Lv102 goldMin=136 and damageMin=209 confirm rounding):

- Normals: dungeon_guard (tpl22), reference Lv45: damage 92–110, def34, exp270, gold60–120, multiply each by L/45.
- Medusa: skeleton_king (tpl23), reference Lv50: damage120–145, def42, exp4000, gold1000–2000, multiply by 175/50.
- Normal HP: draft endpoint formula `68000 + 675*(L-102)`; Medusa HP is draft fixed input, NOT scaled.

|tplId|atk (=max)|def|damage min–max|exp|gold min–max|
|---:|---:|---:|---|---:|---|
|41|232|72|194–232|570|127–253|
|42|235|73|196–235|576|128–256|
|43|249|77|209–249|612|136–272|
|44|240|74|200–240|588|131–261|
|45|244|76|204–244|600|133–267|
|46|254|79|213–254|624|139–277|
|47|237|73|198–237|582|129–259|
|48|259|80|217–259|636|141–283|
|49|262|81|219–262|642|143–285|
|50|508|147|420–508|14000|3500–7000|

**Defaulted, not derived:** all normals use ice_hound (tpl33, closest Raklion level to 95–107): aggroRange=8, speed=6, drops `(101,count3,p=.5),(5,count1,p=.05),(28,count1,p=.05)`. Medusa uses frost_spider_queen (tpl38): aggroRange=8, speed=3, drops `(101,count8,p=1),(102,count8,p=1),(5,count1,p=.5),(28,count1,p=.5)`. These are configuration rolls; existing boss excellent/jewel runtime mechanics remain unchanged. No new drop rules.

**Neutral required placeholder:** scale=1 for every new template because ranked metadata requires a positive scale. Not a measured Raklion/model calibration and not a claim of final model size. Damage, defense, rewards, drops, aggro and speed all remain provisional despite being loadable.

## Still TBD / explicitly not implemented

- User HP review before merge; final balance/rewards/drop rates and refresh cadence.
- Medusa 石化凝视: NOT implemented (`MonsterTpl` has no skill field); duration, cooldown, targeting, resist/dispel rules TBD.
- Final terrain/collision/navigation, models, scale/yOffset, animations, body-size/pathing and camera validation.
- No physical return portal or NPC is authored in Calmness. No boss-kill unlock flag: the approved gate is level 150.
- Verify on the real Mac/live deployment after review: real client/server teleport round-trip, safe-zone PK behavior and arrival appearance. Local screenshot fixtures are not a live deployment verification.
- No export preset changes, production access, push or merge.
