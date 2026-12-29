# G43 fishing

Sync `server/configs/fishing.yaml` to the live configs directory with the matching binary before restart. Keep `farm.yaml` (shared food bonus/duration); do not reorder the four species slots. No migration: `achievements.Fishing` in player JSON defaults to zero. Fish are private stock, rods are progression, cooking eats immediately and the chest opens directly into gold. No new inventory templates/catalog entries.

Daily → 钓鱼. Within two tiles of the Lorencia fountain or either Karutan oasis, cast then reel during the green interval. Each cast spends a try, including misses/disconnects. The server checks the spot again at reel. Beijing midnight resets attempts. Level and rod improve rare fish odds; each upgrade adds 100 ms. Top five heaviest personal bests refresh with the realm rank snapshot (5 min).

1171 C2S `{action: info|cast|reel|upgrade|sell|cook, species?: 1..4}`. 1172 S2C snapshot: `near,spot,left,level,progress,goal,rod,cost,elapsed,open,end,species,stock,best,board,bonus,seconds,food,msg`. Signed milliseconds relative to cast start; `[open,end)` on server receipt, end=0 idle. Weight in grams, food in seconds. Gold changes also sync inventory.
