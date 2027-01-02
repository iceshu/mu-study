# G52 · 暮钟之誓

Sync `configs/story.yaml` with the matching server binary and restart. Verify the file exists on the host: missing YAML disables the chain for older content packs. Keep chapter IDs/order stable across updates. Progress lives in each character's existing JSON document (`story.completed`, `story.count`, `story.second` bitmask of second choices, bit = chapter ID − 1); no SQL migration. Do not roll back to a writer that drops these fields without preserving player data.

- C2S 1182: `{"action":"info"}` or `{"action":"claim","id":1}` (one-based current chapter). Chapters 22, 26 and 30 require `choice:1` or `choice:2` in the claim. Other chapters accept absent/zero only. Use a matching client.
- S2C 1183: `{chapter,completed,total,count,msg}` on entry, progress and response. `chapter` is null after the finale. Dialogue/skip is local only. `chapter.choices` lists bonuses; `routes` gives next titles in choice order. The server saves gold, bonus gems, route and progress together. `previous` reports the resolved chapter and, where applicable, `decision` and `outcome`.
- Kill/talk require the target and map. Reach means arriving on a map. Collect means current bag possession, not consumption; count refreshes within one second and at claim. Regional level and teleport fees still apply.

Smoke test: enter Lorencia, open 主线, talk to 酒吧老板 (50,53), claim once, reconnect and verify chapter 2. Run `go test ./...` from `server`; Godot `res://tests/story_verify.gd` uses offline frames and optionally writes screenshots to an existing `STORY_OUT` directory.
