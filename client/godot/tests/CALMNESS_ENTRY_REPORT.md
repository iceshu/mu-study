# Calmness entry verification — 2026-11-06

Base: origin/main 6897b97, branch wt/calmness-entry. No push/merge, production access, credentials or export preset changes.

## Implemented

- Existing teleport NPC -> NpcDialog 1033 list -> 1049 -> MapChange 1050.
- Calmness: minLevel 150, fee 10000, inclusive safe [[34,6,46,18]], TMJ spawn (40,12).
- Server spawn algorithm unchanged: handleTeleport -> target terrain.Spawn().
- Existing HUD previously did not render teleports. Added buttons to the existing NPC dialog (destination, Lv, fee); online request remains server-authoritative.
- Calmness terrain/data no longer offline-gated; synthetic monsters remain offline-only. JSON spawn is [40,12]; replaced offlinePreviewOnly with offlinePreviewMonstersOnly. Offline destination uses JSON arrival.
- Ice City fee/queen stats untouched.

## Results

Evidence directory: `/home/hatch/workspace/verification/calmness-entry/`.

- `cd server && go test ./...`: PASS.
- New `TestCalmnessTeleportEntry`: real-config loopback WS / memory store, NPC lists 安宁池 Lv150 fee10000, Lv149 refused, 9999 gold refused, refused clients keep gold/map, Lv150/20000 arrives (40,12) with10000, return to devias works. No production server involved.
- Game regression: spawn walkable and in configured safe zone, exact safe rectangle and all 25 live monsters.
- `hok_camera_verify`, `npc_dialog_verify`, `hud_mobile_verify`, `ui_redesign_verify`, `shop_verify`, `quest_verify`, `bag_equip_verify`, `walk_cycle_verify`, `game_feel_verify`, `dash_verify`: PASS with Xvfb GL compatibility.
- `transition_verify`: PASS headless. Xvfb software-rendered attempt timed out at150s; headless completed including rapid online transitions/AOI barrier checks.
- `calmness_verify.tscn`: PASS headless; full existing monster/model/grounding checks retained.
- New `calmness_entry_verify.gd`: PASS headless and rendered. Reads actual repository server.yaml, verifies target metadata/safe arrival, renders existing dialog, emits the actual Calmness button, verifies offline arrival and online terrain/no fabricated monsters.
- Final `--headless --editor --import`: 0 errors. First clean-cache import had class registration errors; subsequent imports clean. Dummy headless rendering emits mesh null diagnostics in scene tests; Xvfb startup emits ALSA errors without an audio device. These are not import/script failures.
- `git diff --check`: PASS.

## Screenshots (offline fixtures, not live-server evidence)

- `teleport-1280x720.png`
- `teleport-844x390.png`
- `arrival-1280x720.png`
- `arrival-844x390.png`

All under the evidence directory; PNG dimensions checked. Dialog data is read from real server config, not a separately hardcoded target list. Arrival uses the offline NPC button and approved JSON spawn; server round-trip is covered separately by WS integration tests. Screenshots were generated but visual inspection is not available in this model session.

## Remaining manual verification

On actual Mac with reviewed build/server deployment: click NPC and make the real client/server round-trip, inspect mobile dialog/arrival framing and swamp appearance, verify safe-zone PK at and across rectangle boundaries. No live-server or Mac behavior is claimed here. Final terrain/art/balance and a physical return portal/NPC remain separate scope.
