# G107 · 钓鱼大赛

Sync `server/configs/fishcontest.yaml` to active `configs/fishcontest.yaml` with the server binary. Back up SQLite before restart (append-only migration: `fish_contest`, `fish_clock`); roll back the DB and binary together. Update the Godot client. Memory mode or absent config disables scoring and payout. `minutes`: 1–59, `gold`: three non-increasing positive amounts up to 1,000,000. Change rules only between contests after outstanding mail has settled; payouts use current tiers.

Every Beijing hour, successful server reels in [:00, :minutes) count automatically. Chests do not count. The best single weight per character wins, ties by lower character ID. Character save, weekly score and contest score share a transaction. On startup and the five-minute rank refresh, completed buckets are consumed atomically with reward mail, including offline winners. Closed buckets cannot be reopened by delayed writes.

1171 unchanged. 1172 adds `contest: {active, remaining, minutes, gold, top, me}` or null. `remaining` is seconds to the next transition. Rows `{rank,name,grams}`; top three plus the viewer's own row (rank 0 when unplaced). Use `info` to refresh; no scores or timestamps submitted by client.
