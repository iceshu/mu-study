# Game feel batch 2 — implementation / verification status

Branch: `wt/game-feel-2`, based on fetched `origin/main` 2398f10. Client only; no push/merge.

## Changes
- `scripts/game/entity_view.gd`: cancellable recovery after 60% of actual clip duration (animation speed accounted for; fallback 650ms). Scaled simulation delta freezes progress during hit-stop. Removed old unowned attack-idle timer; death clears attack state.
- `scripts/game/player_controller.gd`: held manual movement cannot interrupt wind-up, then yields immediately without waiting for another step cadence; walk tween and dash unchanged. Optional aimed payload follows the existing last-input-wins 200ms real-time buffer.
- `scripts/ui/skill_aim.gd` + `mu_hud.gd`: skill slots 1–4 capture mouse/touch, retain pointer until release outside button, tap uses original cast path, 18px drag threshold / return-to-button cancellation, 90px full range. Potions/attack/dash keep their original callbacks and sizes. Losing application focus discards gesture.
- `scripts/game/map_world.gd`: aimed target selection without replacing auto-attack lock. Original target-ID protocol retained.
- New `tests/game_feel_batch2_verify.gd` and recording-world fixture; original batch1 assertions unchanged.

## Data / limitations
Ranges come exclusively from ServerRules: 101=1, 102=2, 201=6, 202=3, 203=0, 301=6, 302=3, 303=3 tiles, multiplied by GameConfig.TILE. phys/directional attacks show ±30° fan; magic AoE (202) shows the cast-range circle and point-direction line. Buff/heal show circles, preserving their existing targeting semantics. There is no ground-target kind or AoE-radius field in the table: the circle is CAST RANGE, not an invented explosion size.

The server accepts target IDs for these skills, not arbitrary ground points/directions. Drag therefore resolves a live in-range monster in the aimed sector (magic AoE prefers closest to indicated point), and sends the existing target-ID attack. A truly free-ground attack requires a separate protocol/server change outside this brief. No claim of server-side DPS increase: server cooldown/damage and immediate attack request timing are unchanged; 60% is the local estimated damage frame.

## Verification
Logs: `/home/hatch/workspace/verification/game-feel-2/`.
- Final headless import: exit 0, zero errors.
- Batch2 scripted minimal in-game scene: 15 assertions pass. Uses actual player/controller/HUD GUI pointer routing and world aim resolver, with only attack transport recorded. Mouse tap casts current target; touch drag creates visible indicator; release chooses aimed target and turns player; drag-back sends nothing; buffered aim survives cooldown; selected auto-attack target unchanged. Measured post-threshold movement 0–11ms in runs. Pre-threshold held movement does not move.
- `game_feel_verify`: retry exit 0, failures=0. Earlier shared-VM runs failed two 80ms flash assertions; untouched assertions passed on retry.
- `hud_mobile_verify`, `npc_dialog_verify`: xvfb GL compatibility exit 0, zero failures. Headless runs stall at frame_post_draw and are unsuitable for their screenshot steps.
- `dash_verify`, `walk_cycle_verify`, `transition_verify`, `bag_equip_verify`: exit 0.
- `hok_camera_verify`: NOT COMPLETE. Headless cannot capture; two xvfb GL runs timed out (400s/500s), after all initial framing checks and successful BEFORE capture/measurement, before AFTER capture. No camera code modified. Must rerun before calling the batch fully verified.
- `git diff --check`: clean.

Godot dummy renderer emits existing `mesh_get_surface_count: Parameter m is null` messages during mesh destruction in headless tests; not script errors. Fixture confirms indicator existence/geometry/visibility but does not establish visual contrast, terrain conformity, live network damage behavior, Mac touch comfort or subjective feel. Those need a rendered/live Mac playthrough. Work remains uncommitted pending review / incomplete camera regression.
