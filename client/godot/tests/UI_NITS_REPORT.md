# UI nits verification

Baseline: `2398f10` (`origin/main` fetched before changes). Branch: `wt/ui-nits`.

## Changes
- `scripts/ui/mu_hud.gd`: measure wrapped NPC body and portrait before placing actions. Destination buttons occupy a bounded ScrollContainer below that content instead of growing upward over the body. Existing buttons and callbacks unchanged.
- `scripts/ui/trade_ui.gd`: gold and submit share one row, editor gets a larger column share, bag toggles use two columns with count on a second line. Gold/submit remain outside the bag scroll; offer lists and long bags still scroll. Font sizes and 44px minimum hit heights unchanged. No trade protocol/state changes.
- `tests/ui_nits_verify.gd`: real config destination list; both requested resolutions; text/action bounds; retained buttons; gold/submit bounds; both sample bag toggles fully inside their scroll viewport at scroll offset zero; four rendered screenshots.

## Results
All PASS: ui_nits, npc_dialog, trade, hud_mobile, ui_redesign, shop, quest, bag_equip, hok_camera, walk_cycle.

Ran with Godot 4.2.2, Xvfb, GL compatibility software rendering and Dummy audio. hok_camera initially timed out at 180 seconds; standalone retry with a 600-second limit passed all assertions. Final headless editor import: zero errors. `git diff --check`: clean.

Evidence/log directory: `/home/hatch/workspace/verification/ui-nits/`
- `npc-1280x720.png`
- `npc-844x390.png`
- `trade-1280x720.png`
- `trade-844x390.png`
- `<test>.log` and `import.log`

The phone screenshot uses the existing trade fixture (two bag stacks); additional bag rows remain scrollable by design. NPC destination lists can scroll independently when too long. Real-phone touch scrolling, soft-keyboard occlusion, and subjective two-column readability still need device testing. Screenshots were produced and geometric visibility asserted; no subjective visual review was possible in this model session.

Only client/godot changed. No export preset/server changes, push or merge.
