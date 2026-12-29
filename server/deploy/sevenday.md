# G25 七日目标

- Stop writes and back up the SQLite database (including WAL), configs and binary. Sync `configs/sevenday.yaml` alongside the complete server config set **before restarting**. A missing file disables the feature for legacy content packs. Release the matching Godot client.
- On open, migration v20 pins `characters.created_at` (UTC) for existing characters. Missing timestamps fall back to first login. Verify `PRAGMA user_version` is 20 and check an old and a new character. Roll back with matching backup, binary, configs and client, not a schema version edit.
- Shanghai calendar days unlock cumulatively; no expiry. IDs 1–28 are four goals per day, 29–35 require that day's four claims, 36 requires all seven bonuses. Do not repurpose IDs or achievement/title 51. Rewards and flags save together. Free bag space and retry if a blessing jewel cannot fit.
- C2S 1148: `{"action":"info"}` or `{"action":"claim","id":14}`. S2C 1149: `day`, ordered `rows` (including `count`, `goal`, `claimed`, `ready`, reward fields), `claimable`, `msg`. State also pushes on entry and progress changes. No client-supplied counters, dates or reward values.
- Retroactive evidence comes from achievement counters, tower records, owned companions, current mutual friends and socketed/enhanced bag or equipped items. Historical friendships and gems removed before tracking cannot be inferred.
