# Player trade client verification

Base: `770fe93` (`origin/main`, fetched before changes). Existing `wt/trade-client` was already clean at this exact revision; no worktree recreation, push, merge, server changes, credential changes or export preset changes.

## Changed files
- `autoload/game_app.gd`: trade send functions, frame dispatch, persistent model + CanvasLayer UI, session/disconnect cleanup, request expiry.
- `scripts/net/proto.gd`: exact 1063–1070 mirrors.
- `scripts/game/trade_state.gd`: authoritative offers/locks, request and result presentation, receipt retention.
- `scripts/ui/trade_ui.gd`: existing nested MuTheme styling, player menu, prompt, scrollable two-sided offers and editor, explicit cancellation.
- `scripts/game/map_world.gd`: same ground-click entity proximity loop now includes remote players; players open a menu and never become combat targets.
- `tests/trade_verify.gd`: headless protocol/payload/state/lifecycle/inventory tests and optional rendered screenshots.

## Read server state machine
Source: `server/internal/game/trade.go`, protocol tags in `server/internal/proto/msg.go`; cancellation callers checked in `world.go` and `combat.go`.

- Target must be another player in the same World. Both must exist/alive, Chebyshev tile distance <=3. **No level restriction.** Check at request, acceptance and final exchange. Movement away does not immediately close a trade, but final exchange fails.
- Neither may already have an open trade. Pending asks are indexed by recipient; a new ask replaces an earlier one for that recipient. TTL 20 seconds, checked when replying; there is no proactive server expiry notification. Client dismisses/declines incoming requests after a conservative 19 seconds and expires outgoing waiting presentation at 20 seconds. Network latency means server can still reject an apparently timely reply.
- Requester receives 1070 `ok=true,msg=asked`, NOT a completed trade. Accept produces 1069 open=true for both; decline notifies requester via 1070 declined, no success reply to decliner.
- Offer is the WHOLE `slots: int[], gold: int` replacement, at most 12 distinct nonempty valid bag slots. Gold is >=0 and <= current funds. Each selected slot contributes its entire stack with level/excellent attributes. Server snapshots offered items. Any accepted offer replacement unlocks BOTH players.
- Lock sets own flag. First lock sends state. Second lock runs exchange immediately: **there is no intermediate both-locked state and no extra confirmation RPC**.
- Exchange rechecks alive/range/target, sufficient gold, unchanged full items (template/count/level/excellent), and room in both resulting bags. All-or-nothing copies, then server applies gold/items, sends 1026 and saves both players immediately.
- Success/failure closure sends 1069 open=false THEN 1070 outcome to both. Cancel, leaving/disconnect, death and map change cancel open trades with generic `cancelled` (server cannot distinguish those causes in the payload). Pending request keyed by the leaving player's own ID is deleted; a pending ask sent by a departing requester to another player may remain until its TTL/reply validation.
- 1070 is ALSO used for request/offer/lock refusals: a command refusal must NOT close an otherwise live trade. Client closes on 1069 false, not on arbitrary 1070 errors.

## Interaction / safety
Tap a remote player using the existing entity hit loop -> small player menu -> Invite trade. No name entry/new targeting system. Only server checks final eligibility.

Bag picker and gold entry are draft only. Submit sends the entire offer. Both authoritative sides show item icons, counts, level, excellent IDs, base stats and gold; own/other lock flags remain visible. Dirty draft disables lock until a server state arrives. Both locking completes immediately, stated explicitly above offers. Full item lists are scrollable at phone dimensions. Final receipt preserves both offers. Outside taps have no close handler. X during a live trade explains that the explicit Cancel trade button is required; X on incoming request declines; X on a receipt/menu dismisses. Buttons/item rows >=44px. No optimistic inventory writes; only 1026 delivers changes. Disconnect uses the pre-existing inventory reset behavior, not an inferred trade refund.

## Tests
Logs: `/home/hatch/workspace/verification/trade/`.

- `trade_verify.gd`: PASS, 0 failures (headless). Exact server numbers/tags, sends, decline/ignore expiry, authoritative unlock, lock/close/result, refusal stays open, X safety, cancellation, no optimistic inventory mutation, authoritative inventory delivery, disconnect and new-session reset.
- `cd server && go test ./...`: PASS all packages (`go-test.log`).
- Existing: hok_camera, npc_dialog, hud_mobile, ui_redesign, shop, quest, bag_equip, walk_cycle, transition, calmness, game_feel, dash: all PASS.
- hok_camera/npc_dialog/hud_mobile/ui_redesign require real rendering because they await frame_post_draw: use Xvfb + GL compatibility (headless attempts timed out). Initial parallel rendering exhausted resources; sequential retries passed. Calmness is a Node scene test, run `res://tests/calmness_verify.tscn`, not `--script`.
- Existing headless scene teardown emits dummy-renderer `mesh_get_surface_count` null errors in some old tests despite passing assertions. No trade script parse/runtime errors in test runs.
- **Import verification not fully completed:** initial fresh-cache import logged transient class-cache errors then imported assets. Subsequent editor imports reported no ERROR/SCRIPT ERROR (only existing cursor/Blender/non-finite-normal warnings) but failed to exit within 90/180/300 seconds. Cannot claim a completed clean import. See `import-final.log` / `import-complete.log`. All trade scripts and existing regression tests load successfully.
- `git diff --check`: PASS.

## Screenshots
Rendered via Xvfb/GL compatibility; two offline mock player offers delivered through real GameApp frame dispatch, NOT two connected clients. Six PNGs under `/home/hatch/workspace/verification/trade/`:
- `incoming_1280x720.png`, `incoming_844x390.png`
- `offers_locked_1280x720.png`, `offers_locked_844x390.png`
- `completed_1280x720.png`, `completed_844x390.png`

Generate: `xvfb-run -a godot --path client/godot --rendering-method gl_compatibility --script tests/trade_verify.gd -- --screenshots`.

## Remaining real Mac/live checks
Actual two-account request/reply/offer/lock round-trip, range/death/map-change failures, remote disconnect mid-trade, packet timing/late replies, authoritative gold/item delivery and persistence after reconnect, actual touch keyboard/focus and device readability. Screenshots were generated but image visual inspection was unavailable in this execution environment. Full editor import completion also remains to be verified.
