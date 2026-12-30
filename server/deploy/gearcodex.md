# G55 – 装备图鉴升星

Sync `configs/gearcodex.yaml` alongside `configs/codex.yaml` and the server binary before restart. Missing gear config disables feeding and bonuses. Keep template IDs and tier order stable; append tiers rather than removing earned levels. `cost` is per step; `hp` and `def` are cumulative per template. No SQL migration: character JSON `codex.stars` maps template IDs to tiers. Back up saves before rollback: an older binary may discard unknown fields on save.

1159 still reads the codex. 1184 `{id,target}` requests exactly the next star. 1160 keeps the original four tabs and adds `gear` (`tiers`, `rows` with `count` = stars and `spare` = usable copies, `hp`, `def`) and optional `msg`. Success also syncs inventory and attributes. Only plain bag duplicates are spent; worn or modified gear counts toward the one retained copy. Vault contents are excluded.

Verification from `server/`: export `GEARCODEX_FIXTURE` as an absolute writable JSON path, run `go test ./internal/game -run TestGearCodexFixture -count=1`, then run Godot 4.2.2 `--path ../client/godot --rendering-method gl_compatibility -s res://tests/gearcodex_verify.gd` with the same environment. Set `GEARCODEX_OUT` to an existing directory for screenshots.
