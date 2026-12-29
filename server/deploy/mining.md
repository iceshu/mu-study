# G44 mining

Sync `server/configs/mining.yaml` into the server configs directory with the matching binary **before restart**. Ship the matching client (1173 request / 1174 state). No database migration: player JSON `achievements.Mining` defaults to zero, including a free tier-1 pick. Keep recipe order stable: stock slots 1–3 correspond to vein tiers, 4 is the bonus crystal. Only existing inventory templates 201/202/203 are awarded; no new item catalog entries.

Configure up to three distinct walkable nodes per map. Node IDs are one-based YAML positions; world-local depletion timers reset on restart. Player stamina resets at Beijing midnight. Daily → 挖矿 opens the workshop.
