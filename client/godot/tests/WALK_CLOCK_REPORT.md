# Walk follow-up: physics/render clock mismatch

## Experiment on 247d59c

Temporarily logged every `_play_clip` request for the test player, including current animation, playing state, position and movement generation. Removed instrumentation after diagnosis. Full logs: `/home/hatch/workspace/walk-followup-logs/probe*.log` (outside git).

The first run passed; the next four reproduced the failure. Representative failing run (`probe3.log`):

```
t=13394 request=walk current=idle playing=true pos=0.0000 gen=3
t=13705 request=walk current=walk playing=true pos=0.0000 gen=5
t=13892 request=walk current=walk playing=true pos=0.1203 gen=7
WALK_STEP 2 position=0.2537 clip=walk
t=14100 request=idle current=walk playing=true pos=0.3870 gen=7
FAIL: held input stays walk
FAIL: only natural loop wrap, no step reset
t=14281 request=walk current=idle playing=true pos=0.0000 gen=9
WALK_STEP 3 position=0.0000 clip=walk
```

This refutes the blend guard hypothesis: repeated walk calls correctly see walk playing. An explicit idle request interrupts playback. The current-generation path completion can expire on the render clock before the physics-clock controller renews input, particularly during startup/slow software rendering. Generation checking cannot reject it because the next physics renewal has not happened yet.

## Fix

Process the path tween on `Tween.TWEEN_PROCESS_PHYSICS`, matching the controller. Keep the generation-guarded idle callback, original movement durations, grace interval, speed, tile logic, wall sliding and 0.92 factor. No changes to animation playback/guard or one-shot semantics. No test assertions changed.

## Verification

Three consecutive unchanged `walk_cycle_verify.gd` runs: exit 0, PASS; no idle flash/reset; release returns to idle within 0.5 seconds. Run-length encoded position traces (`value×sample count`):

1. `0×12, 0.117×8, 0.258×8, 0.399×8, 0.525×8, 0.65×8, 0.783×8, 0.923×8, 1.066×8, 1.183×5`
2. `0×12, 0.132×8, 0.266×8, 0.391×8, 0.524×8, 0.658×8, 0.791×8, 0.941×8, 1.074×8, 1.208×5`
3. `0×10, 0.121×8, 0.258×8, 0.392×8, 0.538×8, 0.671×8, 0.792×8, 0.921×8, 1.055×8, 1.188×7`

Godot 4.2.2, Xvfb, GL compatibility, Dummy audio. Full traces/logs in `/home/hatch/workspace/walk-followup-logs/walk{1,2,3}.log`.

- Headless editor import: exit 0, zero ERROR entries.
- `transition_verify.gd`: PASS, exit 0.
- `hok_camera_verify.gd`: PASS, zero failures, exit 0 (documented `--resolution 1280x720`; an earlier default-resolution attempt timed out).
- `npc_dialog_verify.gd`: PASS, zero failures, exit 0.
- `hud_mobile_verify.gd`: PASS, zero failures, exit 0.
- `calmness_verify.tscn`: CALMNESS_VERIFY PASS, exit 0. This Node-based test must run as its scene, not with `--script` (the latter is not a SceneTree entry point).
- `git diff --check`: clean.

Real Mac verification remains required for subjective walk feel at 60 fps, including the visual smoothness of physics-clock positional updates. Linux software-rendered tests establish continuity, not that subjective feel.
