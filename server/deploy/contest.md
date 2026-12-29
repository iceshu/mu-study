# G51 · 周赛中心

Sync `server/configs/contest.yaml` to the server's active `configs/contest.yaml` alongside the binary. Back up SQLite first: startup appends the `weekly_scores` and `contest_clock` migration. Roll back binary and database together. Missing config disables both scoring and settlement; malformed reward tiers reject loading. `gold` lists five non-increasing, positive amounts (max 10,000,000 each). Settlement uses the active amounts, so change tiers before a season starts.

Daily → 周赛中心 queries **1180** `{}` on open, refresh, and every 10 seconds. **1181** returns week (Monday date), remaining seconds, gold, boards `[fish, ore, race, sprite]` with `top` and `me` (`rank`, `name`, `score`), and `msg` on error. No client score submission. Scores are total grams caught excluding chests, total units mined including bonus crystals, fastest completed milliseconds, and net arena point changes. Only positive scores place. Equal scores favor the lower character ID. Deleted characters are excluded.

At Monday 00:00 Asia/Shanghai (also on startup and rank refresh for catch-up), completed weeks are consumed atomically with separate gold mails per winning discipline. Check logs for `weekly settlement` errors. No historical backfill from lifetime stats.
