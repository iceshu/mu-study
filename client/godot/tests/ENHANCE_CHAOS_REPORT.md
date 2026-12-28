# Enhance / chaos client verification

Branch: wt/enhance-chaos, base origin/main 770fe93. Client only; no push/merge, no export preset edits.

## Implementation
- net/proto.gd: 1045–1048.
- autoload/game_app.gd: exact request builders, connection-guarded senders, result signals/toasts; no speculative inventory writes.
- scripts/ui/gear_panel.gd: shared standalone scrolling MU overlay using mu_hud.MuTheme, touch/outside/cross close, gold success flash.
- scripts/ui/enhance_ui.gd: bag equipment/jewel selection, equipped item guidance to unequip first (server accepts BAG indexes only), exact rates, explicit server-result level and failure text; lock until 1026.
- scripts/ui/chaos_ui.gd: NPC context, material selection, rate/guards, spent/rejected distinction and wing result name/id/icon.
- scripts/ui/item_detail.gd: enhancement entry; existing equip/use action preserved.
- scripts/ui/mu_hud.gd: chaos-kind dialog action only.
- tests/enhance_chaos_verify.gd: protocol/struct checks against server source, result non-mutation and sync behavior, Maya/gold guards, rate check and optional rendered screenshots.

## Rules read directly from server/internal/game/gear.go
Bless 201: current +0 through +5, 100%, adds 1. Soul 202: current +6 through +8, 50%; failure drops one level but never below +6. Maximum +9. One jewel spent on accepted attempts regardless of success; equipment retained. Rejections spend nothing.
Chaos: nearby chaos NPC, exactly one selected Maya stack (203, consumes ONE stone), exactly one non-wings equip at least +4, optional Bless/Soul stacks (consumes WHOLE stacks), 5000 gold. Rate min(75,20+5*base_level+5*Bless_count+4*Soul_count). Accepted attempts consume all selected materials and gold even on failure, except leftover Maya stack. Wings: warrior 403, mage 402, taoist 401.
No client enhancement bonus calculation. Existing bag/equipment names show +lvl. Item detail and enhancement panel explicitly label table stats as BASE stats, because inventory provides tplId/lvl/exc, not authoritative per-item numerical stats. Character stats use retained server AttrSync. Weapon prop remains existing inventory-driven visual; no invented damage calculation.

## Results
PASS: enhance_chaos_verify (22 assertions), server go test ./..., shop_verify, quest_verify, bag_equip_verify, walk_cycle_verify, transition_verify, game_feel_verify.
PASS with Xvfb/OpenGL: npc_dialog_verify, hud_mobile_verify, calmness_verify (run its .tscn, not --script).
NOT PASS: hok_camera_verify and ui_redesign_verify timed out at 100 seconds with rendered runs; their earlier headless runs also wait on frame_post_draw. dash_verify exits 1: physics tween mid-dash assertion (other dash assertions pass). Not changed to conceal these failures.
Import: --editor --import --quit timed out at 100 seconds; log has no ERROR, but completion/zero-error import is NOT certified. Existing glTF invalid UID warnings occur in scene tests.
Diff whitespace check: PASS.

Artifacts: /home/hatch/workspace/verification/enhance-chaos/. Logs per test, go-test.log, import.log, screenshots.log.
12 rendered fixture screenshots (not live server captures): enhance, enhance_success, enhance_failure, chaos, chaos_success, chaos_failure, each suffixed _1280x720.png and _844x390.png. Generated with Xvfb + gl_compatibility. Automated fixture results only; visual review on Mac remains necessary.

## Remaining real-device/live verification
Mac layout/scroll/touch/flash and modal interaction review; real NPC proximity and request/result/1026 ordering, authoritative gold/material deduction, disconnect behavior, wing equip after success, server AttrSync on re-equipping enhanced equipment. Equipped gear must be manually unequipped first, not automatically moved or guessed locally. Full all-green regression/import gate has not been achieved in this VM.
