# Other-map ground (2026-11-06)

Base: `770fe93` (fetched origin/main); branch `wt/ground-other-maps`. Client only; no push/merge, server changes, model additions, collision changes or export preset changes.

## Findings / implementation

`server.yaml` lists Lorencia, Noria, Devias, Dungeon, Raklion, Calmness and two instance maps Blood Castle / Devil Square. `map_data.json` contains all except Calmness (its existing regional loader supplies it). All four non-regional/non-Lorencia maps now dispatch to `other_ground.gd`. Event maps are included defensively because they are configured server instances, regardless of availability of an event-entry UI in this client.

The old shader already overrides its `(50,55)` default with GameApp.my_pos after map loading. The bug was its Lorencia-shaped radial plaza and cross roads, not an always-hardcoded center.

- Noria: spawn `(40,12)`, 80×80. Original mapgen forest (11), moss (12) village `[32,6..48,19]`, vertical path `[39,19..41,74]`, horizontal paths at y29–31,47–49,61–63; pond (4). Existing grass/dirt textures, green modulation. No invented cobbled plaza.
- Dungeon: spawn `(8,8)`, 80×80. Original dungeon tile (9) rooms centered on 10/30/50/70 and their connecting corridors, surrounding rock (15). Existing stone_tiles/cobble, darker neutral stone modulation; no grass or radial plaza.
- Blood Castle: spawn `(15,4)`, 30×90. Original corridor/crystal room floor (13), bridge (5), lava (16), rock (15).
- Devil Square: spawn `(20,6)`, 40×40. Original arena floor (14), corner lava (16), surrounding rock (15). No town plaza around arrival.

`other_ground_layouts.json` is a lossless RLE snapshot of the existing TMJ ground layers, not inferred from walls. `check_other_ground_layouts.py` verifies every tile against source. The small runtime R8 lookup image contains tile IDs (not new art). One shared new shader is justified by four maps requiring authored room/path/arena masks rather than Lorencia's analytic radial weights. All four existing texture assets are reused; no texture asset added.

All meshes remain PlaneMesh; height formula matches prior visual height_at. Existing props are preserved by extracting their unchanged builder. Lorencia's shader, parameters and roads are unchanged. Existing skirt builder duplicates the shader, extending forest/rock beyond the map rather than repeating villages/arenas; 64m margin retained.

## Verification

Evidence/log root: `/home/hatch/workspace/verification/ground-other-maps/`.

- Import final: zero ERROR / SCRIPT ERROR (existing model owner warnings remain).
- Python source-layout check: PASS for all 4 maps, 17,100 tile IDs.
- `other_ground_verify.gd` headless: failures=0 for all five tested maps; PlaneMesh, skirt, spawn parameters, dimensions, no Lorencia road mask, Noria/Dungeon layout checks. Dummy renderer prints existing null mesh warnings; this is not pixel evidence.
- Independent Xvfb / GL compatibility pixel isolation renders: Noria PASS (762 sampled center colors), Dungeon PASS (614), Blood Castle PASS (744). Each run exits 0. Devil Square capture run killed (137); no claim of completed pixel verification there.
- Existing suite PASS: npc_dialog, hud_mobile, ui_redesign, shop, quest, bag_equip, walk_cycle, calmness via .tscn, dash.
- scene_polish headless PASS (exit 0); rendered run timed out before all maps finished.
- hok_camera and transition: timed out (124), including retries at 360 seconds. Not PASS.
- game_feel: 3 FAIL on both runs: older stop does not cut newer stop short; flash persists before 80ms; new flash owns its restore. Other checks PASS. Shared VM software rendering was heavily contended (multiple other worktrees rendering, memory pressure); timing may be involved but no baseline comparison proves that. These failures are unresolved, not waived.

## Screenshots

1280×720 and 844×390 files:
- `before_noria_*`, `after_noria_*`
- `before_dungeon_*`, `after_dungeon_*`
- `before_lorencia_*`, `after_lorencia_*` (regression)
- bonus `after_bloodcastle_*` and partial Devil Square captures
- isolated center material evidence `pixels_noria.png`, `pixels_dungeon.png`, `pixels_bloodcastle.png`

Before shots use the exact original inline shader extracted from base HEAD into `original_lorencia.gdshader`, applied to ground and skirt only; all props/camera/UI are the same. This avoids reverting source during parallel verification. Whole-screen pixel equality is not asserted (animation/UI timing varies); the Lorencia shader code itself is untouched. Lorencia after capture produced both wide shots but timed out in the additional isolated pixel stage.

Reproduce rendered check:

```sh
LP_NUM_THREADS=2 xvfb-run -a /home/hatch/workspace/tools/godot/godot \
  --audio-driver Dummy --path client/godot --rendering-method gl_compatibility \
  --script tests/other_ground_verify.gd -- --map=noria
```

Omit `--map` to test all maps, or add `--baseline --baseline-shader=/absolute/path/original_lorencia.gdshader` for before captures. Real fragment/pixel tests explicitly require a display; headless dummy rendering cannot establish actual pixel appearance.

## Remaining acceptance

Not all requested regression tests are green; see exact failures/timeouts above. Mac/real phone verification is still required for driver behavior, perceived per-map palette/brightness, actual phone readability, and edge ground appearance while panning. Screenshots were generated and programmatically pixel-checked; this session's model cannot view image attachments, so no subjective visual sign-off is claimed.
