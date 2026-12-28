# Walk authority regression

Run only against a local server (127.0.0.1:18081), never production:

```sh
# terminal 1, from server/: go run ./cmd/server
~/workspace/tools/godot/godot --headless --path client/godot --script res://tests/move_freeze_diagnose.gd
```

Stop the local server afterwards; with `go run`, also stop the compiled
`/tmp/go-build*/exe/server` child and verify port 18080 is no longer listening.

## Contract

- 1007 already uses MirClient's monotonically increasing frame sequence.
- 1008 echoes that sequence in the header and additive `seq` field. For an
  in-world entity it includes `entityId`, completed `tile`, fractional `position`,
  remaining `path`, and `speed`. Bad-payload recovery is snapshotted on the world
  goroutine too. A not-in-game rejection has no recoverable world position.
- Successful ACKs retire pending predictions, not replay historical positions.
  Older/equal ACK sequences cannot overwrite newer acknowledged state.
- A rejection rebuilds the authority queue, replaying only adjacent inputs newer
  than the rejected sequence. Small errors tween; errors over half a tile snap
  explicitly first. Held manual input waits for recovery to finish.
- Ordinary 1009 is remote interpolation only; neighbors' path format is unchanged.
  Dash 1009 remains authoritative, and walk rejection recovery cannot interrupt
  an active dash.
- Manual step dispatch waits the full geometric step duration (no 0.92 lead).
  Neither speed constants nor server path validation were relaxed.

## Verified locally

`go test ./...`, Godot editor import (exit 0, no errors), walk_cycle_verify,
move_freeze_diagnose, dash_verify, game_feel_verify, transition_verify,
combat_live all pass. hud_mobile_verify and npc_dialog_verify pass using Xvfb
and gl_compatibility (their screenshot waits cannot finish with the headless
renderer). Headless scene tests can emit existing dummy mesh/resource warnings.

Online regression: lag=0 and additional delivery lag=250ms both have zero reverse
physics frames and zero ordinary self echoes; historical [53,54,55] leaves x=55;
real invalid-path rejection recovers; stale rejection is ignored. Synthetic
small/large errors and replay of a newer pending input also pass.

Evidence logs: `~/workspace/mu-game-work/move-authority-evidence/`.

Still requires Mac/device verification: multi-minute running, frequent turns,
map transitions, packet loss and mixed combat/dash; headless/local tests do not
prove device rendering behavior or eliminate the separately investigated freeze.
