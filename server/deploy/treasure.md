# G37 treasure sync

Ship `configs/treasure.yaml` and `configs/items.yaml` with the matching server binary and restart. Include the updated `client/godot/assets/catalog.json` and client scripts; 208 and 209 are stackable maps. Keep these IDs stable. Active routes and Shanghai-day counts live in the character achievements document (no schema migration). Avoid rolling back to a writer that drops these fields while routes are active.

- `1023 {tplId:208|209}` consumes one map on successful reveal. `1163 {action:"info"|"dig"}` reads/resumes or digs. `1164 {mapId,x,y,stage,stages,left,msg,ambush,revealed}` is the server snapshot; stage 0 means inactive. Each stage counts against the daily cap. Incomplete routes carry over.
- Elite/boss and ambush/advanced chances are integer percentages. The daily kill task grants one ordinary chart on claim. Only ordinary digs can yield an advanced chart; its three stages pay 2×, 3×, 4×. Guards are non-respawning and expire after three minutes.
