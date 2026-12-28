# Scene polish verification

Base: `wt/scene-polish`, `9e30e70` (origin/main verified after fetch). Client only; no push/merge.

## Changes

- `scripts/game/map_world.gd`: add a visual-only GroundSkirt, 64m beyond each rectangular map edge and 4cm below the playable ground. Reuse each map's existing material and world-space texturing/height function. Devias skirt alone omits the diamond discard; playable diamond and all collision rules are unchanged. Raklion reuses its existing flat ice material. Existing sky/fog untouched.
- `scripts/ui/mu_hud.gd`: replace hardcoded drawn Lorencia title with a gold `MinimapTitle` Label, centered inside the existing red/gold banner. Source: loaded world's `_region_data`, `name`, then `englishName`, then current map id. Fresh world/HUD on transitions, plus map-id refresh for persistent HUDs. Long names ellipsize. No new name table or keyboard hints.
- `tests/scene_polish_verify.gd`: offline world switches, actual title Label checks, missing-name fallback, skirt dimensions/no collision children, all tile collision results unchanged when skirt is hidden, paired edge screenshots and rendered pixel checks.

Current data produces `lorencia` (no display name in map_data), `冰风谷`, `安宁池`, `冰霜之城`. Lowercase Lorencia fallback is intentionally the exact id, not a new hardcoded English name.

## Cost / limitations

One additional MeshInstance/opaque draw per map; no new textures/models/colliders, shadows disabled. About 26,450 triangles for the 228m Lorencia plane and 22,050 for the 208m regional plane, at roughly 2m tessellation to follow existing ground displacement. Reuses texture resources; duplicates shader/material for the shader-backed maps. Interior is below the original ground and depth-tested. Outside terrain continues the original regional palette instead of terminating in pale-blue sky. This is not new playable land or a redesign.

64m margin targets normal play cameras, not arbitrary detached/debug cameras. Actual mobile GPU cost and visual seam quality still need real-device review.

## Results

Final editor import: **0 errors**, `import.log`.

Rendered regression runs (Xvfb, GL compatibility, llvmpipe):

| Test | Result |
|---|---|
| hok_camera_verify | PASS, 0 failures |
| npc_dialog_verify | PASS, 0 failures |
| hud_mobile_verify | PASS, 0 failures |
| calmness_verify | PASS (use `res://tests/calmness_verify.tscn`, not --script) |
| ui_redesign_verify | PASS, 0 failures |
| shop_verify | PASS, 0 failures |
| walk_cycle_verify | PASS |
| transition_verify | PASS |
| scene_polish_verify | PASS, 0 failures |

New test also passes headlessly. Godot's dummy renderer emits existing `mesh_get_surface_count: Parameter m is null` diagnostics when model worlds are freed; headless has no framebuffer, so it explicitly skips pixel checks. Rendered run has no such errors. Initial transition run exceeded 240s under CPU rendering; full rerun with 540s limit passed. No transition/walk code modified.

Outside-edge screen rays select ground intersections x=-10..-2m, excluding HUD. At both 1280×720 and 844×390, >98% of sampled pixels change from the original sky. Lorencia: 3478/923 colors; Devias: 274/153; Calmness: 2764/632. Raklion uses its pre-existing flat ice material, so only replacement coverage is asserted there, not a texture-detail threshold.

## Evidence

Directory: `/home/hatch/workspace/verification/scene-polish/`

- `edge_before_{lorencia,devias,calmness,raklion}_{1280x720,844x390}.png`
- `edge_after_{lorencia,devias,calmness,raklion}_{1280x720,844x390}.png`
- Devias/Calmness after shots also show their actual minimap title Labels.
- Before/after use the identical normal 22m / 50-degree camera panned to the west edge, toggling only the new skirt; this is a controlled edge comparison, not a checkout of the entire old UI.
- Per-test logs, `headless.log`, `import.log` in the same directory.

The reference `ui-redesign/vitals.png` was opened with the read tool, but this session's model cannot consume images. Pixel assertions are automated evidence, not a claim of human visual approval.

## Real Mac / phone follow-up

Review edge continuity, saturated terrain/fog palette and shimmer/seams on the real renderer, phone-size title readability/CJK font and ellipsis behavior, and actual GPU/frame-time cost. No production/export preset/auth files touched.
