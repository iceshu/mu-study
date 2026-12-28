# Per-map wall scatter verification

Baseline: `945426b` (origin/main, fetched before changes). Branch: `wt/wall-scatter`.
Only client files changed; no models, wall data, server, export presets, credentials,
collision, ground, portals, spawn, authored props or lantern placement changed.

## Pools

| Maps | Ordered pool slots (model / multiplier) |
|---|---|
| Lorencia, Noria | stone_b / .281877470; stone_b / .466859615; stone_a / 1.019339224; tree_pine / 1.580403350 (original pool unchanged) |
| Dungeon, Blood Castle, Devil Square | stone_b / .281877470; stone_b / .466859615; stone_a / 1.019339224; stone_b / .466859615; stone_b / .281877470; stone_a / 1.019339224; stone_b / .466859615; deadtree / 1.024180888 |

All paths are existing `assets/models/env/mu_gen/mu_*.glb`. Dead-tree multiplier
normalizes its existing .976391196 height to about one world unit, like stone_a.
The pool has 1/8 dead-tree slots; observed share is below 1/6 on all three maps.
Selection hash, iteration, 220 cap, outer 32 / inner 10 rules, yaw and scale
formulas are unchanged. The inner exclusion also excludes spawn-adjacent dead trees.

Actual counts (220 each):
- Dungeon: stone_b 138, stone_a 54, deadtree 28, living trees 0.
- Blood Castle: stone_b 137, stone_a 55, deadtree 28, living trees 0.
- Devil Square: stone_b 139, stone_a 54, deadtree 27, living trees 0.
- Lorencia: stone_b 103, stone_a 63, pine 54.
- Noria: stone_b 108, stone_a 56, pine 56.

## Tests

- `wall_scatter_verify.gd`: PASS, rendered Xvfb / GL compatibility. Invokes scatter
  into an isolated props root, verifies actual instantiated models, clearance,
  cap, minority share, unchanged tile/height/yaw on changed maps, and complete
  per-tile model/position/yaw/scale equality for both forest maps against
  `wall_scatter_baseline.json`, captured from the unmodified baseline.
- map_props, other_ground, tree_replace, walk_cycle, transition, scene_polish:
  PASS headless. other_ground/scene_polish pixel assertions are skipped headless.
- calmness via `tests/calmness_verify.tscn`: PASS headless.
- hok_camera, hud_mobile, npc_dialog: PASS rendered Xvfb / GL compatibility.
- Final editor import: exit 0, zero ERROR lines (`import-final.log`). Initial
  import also had zero ERROR lines, but asset/Blender warnings are pre-existing.
- `git diff --check`: PASS.

`map_props_verify.gd` required a test-only correction: its Devil Square
"authored scenery keeps fighting centre open" check previously identified
props solely by model name. Wall scatter now legitimately uses deadtree too.
It now obtains authored model/position identities from an isolated call to
`_place_env_props()` and applies that assertion only to authored instances.
No gameplay placement was changed to satisfy this assertion.

Headless dummy renderer logs contain known `mesh_get_surface_count: Parameter
"m" is null` teardown diagnostics and some existing exit-leak warnings; these
are not import errors. The rendered wall-scatter run has zero ERROR lines.

## Screenshots / logs

Directory: `/home/hatch/workspace/verification/wall-scatter/`

For each of dungeon, bloodcastle, devilsquare, lorencia (plus noria), all four:
- `before_<map>_1280x720.png`
- `before_<map>_844x390.png`
- `after_<map>_1280x720.png`
- `after_<map>_844x390.png`

20 PNGs total. Dimensions checked using Pillow. Before/after use identical
camera focus/offset and actual map spawn. Forest model manifests are identical;
whole screenshots are not pixel-identical because particles/animations are live.
Per-test logs, before.log, after.log, import.log and import-final.log are beside
the screenshots. To reproduce captures:

```sh
LP_NUM_THREADS=2 xvfb-run -a /home/hatch/workspace/tools/godot/godot \
  --audio-driver Dummy --path client/godot --rendering-method gl_compatibility \
  --script res://tests/wall_scatter_verify.gd
```

`-- --baseline` overwrites the baseline and should ONLY be run on the original
pre-change code. It was captured before editing the production function.

## Real Mac follow-up

Linux software-rendered captures and structural assertions cannot decide if
removing tall pines makes arena floors feel too empty at the real Mac's renderer,
gameplay camera and display scale. Review both sizes on Mac and walk the three
maps; assess rock/dead-tree silhouette density and visual readability in motion.
This run does not claim human visual approval of the captures.

No push or merge performed.
