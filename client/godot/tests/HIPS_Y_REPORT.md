# Hips walk Y loop fix

## Scope

- Baseline: `34c9336`, worktree/branch `wt/anim-yfix`.
- Only runtime Hips position keys change. Existing X/Z neutralization and per-instance library/animation duplication remain unchanged.
- Y is locked to the first key only when the case-insensitive clip name contains walk/run/idle and `abs(last.y - first.y) > 0.25`.
- Explicit attack/death/die/defeat veto protects mixed-name one-shot clips. No dependency on imported loop flags: `_play_clip` establishes looping at playback time.
- Rotation, scale, other bones, speeds, navigation, combat, server, export presets and U2-dark are untouched. No server connection, no push.

## A1: import

Godot 4.2.2, headless editor import completed with **0 errors** on the final pass.

```sh
/home/hatch/workspace/tools/godot/godot --headless --path client/godot --editor --import --quit
```

Logs: `/home/hatch/workspace/verification/anim-yfix/import-final.log`.
The first cold-cache pass (no `.godot` directory) emitted unresolved global-class / not-yet-imported GLB errors and hit the command timeout; these are retained in `import.log`, not counted as a clean pass. The completed repeat pass above had no errors. No `.import` files are included in the change.

## A2: offline xvfb playback

```sh
xvfb-run -a /home/hatch/workspace/tools/godot/godot \
  --path client/godot --audio-driver Dummy --rendering-method gl_compatibility \
  --resolution 1000x750 res://tests/hips_y_verify.tscn
```

Result: `HIPS_Y_VERIFY PASS failures=0`. Software OpenGL (llvmpipe), no login/boot scene. Manual animation stepping at up to 1/60 second, samples at 4.99s and 5.01s, each clip length 5.00s. World coordinates use skeleton global transform times Hips global bone pose, with bone transforms updated before sampling.

| Subject | Before world Hips | After world Hips | Vertical jump | Horizontal jump |
|---|---|---|---:|---:|
| queen | (0.298194, 3.447495, 0.207937) | (0.298194, 3.447495, 0.207937) | 0.000000000 | 0.000000000 |
| hound | (-0.016232, 0.309968, -0.058680) | (-0.016232, 0.309968, -0.058680) | 0.000000000 | 0.000000000 |
| mammoth | (0.031200, 1.049619, -0.046797) | (0.031200, 1.049619, -0.046797) | 0.000000000 | 0.000000000 |

All jumps satisfy `< 0.05`. Log and six PNGs in `/home/hatch/workspace/verification/anim-yfix/`:

- `verify.log`
- `mu_raklion_queen_before.png`, `mu_raklion_queen_after.png`
- `mu_raklion_hound_before.png`, `mu_raklion_hound_after.png`
- `mu_raklion_mammoth_before.png`, `mu_raklion_mammoth_after.png`

The test audits every key of every track on warrior/mage/elf and the icewind/raklion region monster models: only permitted Hips position components may change. It also checks imported source isolation and idempotence per model. Synthetic cases cover case-insensitive walk/run/idle, mixed one-shot names, exactly 0.25 (unchanged), periodic Y (unchanged), no player, no Hips, and empty Hips tracks.

Existing `rootmotion_verify.tscn` also passed (`ROOTMOTION_VERIFY PASS failures=0`); log: `rootmotion-regression.log` in the same directory.

## A3: changed and preserved clips

Only these three clips have Y pinned (original local endpoint delta):

| Model | Clip | Original delta Y |
|---|---|---:|
| mu_raklion_hound.glb | a frost wolf walking forward on all four legs at a steady pace_ | -0.289493 |
| mu_raklion_mammoth.glb | A quadruped ice mammoth walks forward steadily on four legs tr | -0.743117 |
| mu_raklion_queen.glb | a frost spider walking forward on eight legs at a steady pace_0 | -2.739935 |

Every other audited clip retains its original Y keys. Examples:

- queen defeated: +0.509281; ordinary spider defeated: -0.638641; troll defeat: -0.436200; swordspirit defeat: -0.487690 — all preserved despite large endpoint deltas.
- mammoth charge/trample attack: -0.581499 — preserved because it is not walk/run/idle.
- hound attack: -0.003680; queen attack: -0.005305 — preserved.
- hound idle: +0.006794; mammoth idle: -0.003877; queen idle: -0.009271; ordinary spider walk: +0.031010 — preserved, below threshold.
- All remaining audited icewind and character walk/idle clips are below threshold and preserved. Full per-clip list is in `verify.log` (`Y_AUDIT`).

## Not done / acceptance limit

No Mac run, live-server gameplay or production connection; no combat or movement tuning; no other animation seam correction (rotation/other bones). The screenshots are offline renderer artifacts, not a claim of final visual acceptance. Final acceptance remains the user's Mac gameplay test. Changes are local only, not pushed.
