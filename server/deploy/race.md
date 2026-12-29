# G50 · Lorencia mount race

Sync `server/configs/race.yaml` into the server's `configs/` **with the binary** and restart. `deploy.sh` already stages the complete tree. Omission disables racing; verify `1127.race.rules` after rollout. No SQL migration: attempts, best and checkpoint splits live in the character's achievements JSON. Back up player data before rollback; older writers may drop these fields. Keep the route stable: changing geometry requires resetting/versioning best times and splits before comparing records again.

Mount request 1126: `info`, `race_start`, `race_cancel` (action only). Mount state 1127 adds `race`: `rules` (route as [x,y] pairs, radius, daily, tiers in ms/gold), `used`, `best`, `splits`, `board` (top five, five-minute snapshot), `next` (zero = idle), `elapsed` (ms). Existing `msg` reports results; normal inventory sync updates gold. No client checkpoint or clock input.

Ride to (50,55) and open 坐骑 → 竞速. Starts consume one attempt, reset at Shanghai midnight. Follow numbered gates then return to the start. Dismounting, leaving, cancelling or exceeding the bronze time forfeits the attempt. The cyan marker interpolates personal-best splits, not a replay of movement packets.
