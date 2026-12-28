# Game-feel batch 1 verification — follow-up on 79d7ff8

Client-only. No server, export preset, or HUD-panel changes.

## Values / hooks
- Small / medium / large: hit-stop 60 / 75 / 90ms, trauma 0.22 / 0.38 / 0.52.
- White body flash 80ms; exact original material restored; newest flash owns restoration.
- Hit haptic 15ms; local monster kill banner 900ms and haptic 40ms.
- Last skill press buffer expires after 200ms real time, waits for controller and map cooldowns, accepts input during hit-stop.
- Camera trauma accumulates/clamps, squared amplitude, decay 2.2/sec; camera-only displacement.
- Impact audio +8dB over slash; no duplicate impact on confirmed damage. Damage/HP remain authoritative.

## Confirmed diagnosis and experiments
Logs: `/home/hatch/workspace/game-feel-followup/`.

1. **Reproduced the exact reported command before editing.** `baseline.log`: exit 1, the identical ten failing assertions. Stops measured 9079 / 4702 / 4700ms.
2. **Frame starvation, not a seconds-long timer configuration.** `render-probe.log` instruments SceneTree `_process` cadence and a same-duration reference timer. After requesting 60ms, the first frame arrived at 3106.38ms (scaled delta 0 while frozen); the timer fired in that frame at 3110.83ms, with scale already restored to 1. The waiting test observed restoration on the following frame at 5797ms. Thus the timer did fire on the first available frame, but software rendering prevented that frame arriving on time. A subsequent scaled delta was only 134.37ms despite a 2690.73ms wall gap: timer waits, real-time buffer expiry, and simulation trauma decay were not advancing on a common clock under this workload.
3. **A second short-timer problem surfaced after suppressing rendering.** `run2.log` recorded a 60ms stop restoring in 52ms; `run3.log` recorded a 90ms stop restoring in 76ms. SceneTreeTimer processes the frame's delta, including elapsed time before timer creation, rather than enforcing a monotonic deadline from the call. Merely disabling rasterization was insufficient. Experimental jitter-compensation changes did not fix this and were removed.
4. **Fix:** hit-stop and flash now check monotonic microsecond deadlines each process frame, preserving newest-token ownership and hit-stop's previous-scale restoration/exit cleanup. They cannot expire early due to a prior frame delta. They still cannot execute during a stalled frame; no claim is made that any frame-driven mechanism can deliver smooth 60ms feedback at multi-second frame times.
5. **Timing harness:** retains the full scene, actual input/physics/presentation handlers, real wall time, and all 27 original assertions (including the original <140ms stop bound). Disables the render loop and viewport 3D, hides test nodes to avoid shader-compilation stalls, caps at 120fps, drains loading frames, and uses monotonic waits. No fixed-fps synthetic clock, widened timing tolerance, mocked controller, or manual trauma/cooldown updates. Rendering tests below still run normally. Append `-- --feel-render-probe` to enable the original full rendered workload and cadence/reference-timer diagnostics; that mode is expected to expose llvmpipe starvation, not pass the timing suite.

## Final verification
Exact game-feel invocation, three consecutive executions after the final code change:

```sh
cd client/godot
xvfb-run -a ~/workspace/tools/godot/godot --path . --audio-driver Dummy --rendering-method gl_compatibility --script res://tests/game_feel_verify.gd
```

| Log | Small / medium / large measured ms | Result |
| --- | --- | --- |
| final1.log | 67 / 83 / 92 | exit 0, 27 PASS, failures=0 |
| final2.log | 67 / 83 / 92 | exit 0, 27 PASS, failures=0 |
| final3.log | 67 / 75 / 91 | exit 0, 27 PASS, failures=0 |

All enforce freeze/restore, newest stop ownership, flash persistence/clear/exact material restoration, buffer execution and expiry, actual key capture during stop, map cooldown buffer, additive trauma/decay to zero, confirmed damage hooks, kill banner lifetime, +8dB layer, and final normal time scale.

Regression runs after the mechanism change:
- Headless editor `--import --quit`: exit 0, zero ERROR lines.
- `hud_mobile_verify.gd`: PASS, 0 failures, normal Xvfb GL.
- `npc_dialog_verify.gd`: PASS, 0 failures, normal Xvfb GL.
- `hok_camera_verify.gd`: PASS, 0 failures, normal Xvfb GL.
- `camera_ground_verify.tscn` (scene invocation, NOT --script): exit 0; PASS for Lorencia, Devias, Raklion, normal Xvfb GL.

These results supersede the previous report's unqualified headless 60/76/96ms claim. Existing compatibility-backend SSAO/glow warnings and runtime ObjectDB leak warnings are not import errors or assertions.

## Still requires real devices
This is automated state/timing verification without drawing combat. On a real Mac, verify visible freeze/flash timing at actual frame cadence, subjective impact weight/comfort, buffered input feel with network latency, and audible impact/swing balance and synchronization. Physical vibration requires Android/iOS hardware; desktop intentionally no-ops. No claim of watching smooth combat, hearing the mix, or feeling vibration in this environment. No production access, merge, or push.
