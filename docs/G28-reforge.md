# G28 · 卓越洗练

**Deploy:** ship `server/configs/reforge.yaml` with the matching server binary (the standard `server/deploy/deploy.sh` syncs the whole configs directory). It is required at startup; check staged configs before swapping. No SQL migration: optional `reforge` fields live in existing item JSON. Back up saves before rollback; older writers can discard new fields.

Open bag equipment detail → 强化 → 卓越洗练. Only unequipped, excellent, non-wing items qualify. The tier is the highest configured enhancement threshold reached. Preview consumes gold and jewels once, with a multiplier for locking one of multiple options. No refunds on keep. Each distinct replacement set has weight 1, plus `pity * pityStep` if it contains an unlocked high option. Pity increments on a miss up to `pityCap` and resets on a hit, even when keeping the original. No guaranteed hit. The lock lasts for that preview only.

- 1152 C2S: `{action: preview|confirm|keep, slot, itemId, token, lock?}`. `token` echoes the 1026 view revision for stale UI detection. Never send a desired outcome or cost.
- 1153 S2C: `{ok, slot, msg}`. On success wait for 1026 inventory sync; `slots[]` and `equip[]` can carry `reforge: {gold,jewel,count,lockMultiplier,pity,pityCap,token,lock?,pending?}`. Pending contains excellent codes only. The active options remain in `exc` until confirmed. Bag power deltas use the normal trial equip path.
- Run `go test ./...` in `server/`. After Godot import, run `xvfb-run -a godot --path client/godot --audio-driver Dummy --rendering-method gl_compatibility --script res://tests/reforge_verify.gd` with `REFORGE_SHOTS` pointing to an existing output directory. The verifier uses staged inventory frames, not a live server.
