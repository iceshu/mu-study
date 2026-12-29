# G39 · 回归礼包 / 新手引导

Sync `server/configs/comeback.yaml` into the live `configs/` alongside the full config set **before restarting** with the matching server and Godot client. Missing YAML disables the feature for legacy packs. Back up SQLite (including WAL), configs and binary together. No migration: per-character state lives in the existing achievements JSON. Older writers can drop these fields; do not mix versions or roll back the binary alone.

- Real login only: `last_seen` at least 72 hours ago, previous start at least 30 days ago. Seven consecutive 24-hour windows from login, no missed-day claims. +50% on `grantExp` awards; not offline earnings or direct `applyExp` settlements.
- Guide IDs 1–6 are persisted bit positions. Do not reorder. Evidence can be earned early; level gates apply to claims. Starter gear does not count. Guild and market steps require a query and successful browse respectively, not membership or purchases.
- 1167 request: `{action: info|daily|guide, id?: 1-based, start?: Unix seconds}`. Daily claims require the echoed cycle start. 1168 response/push: `{day, start, level, expPct, offlineDays, cooldownDays, daily, guide, msg}`; rows include `name, level, gold, ready, claimed`. Day/start zero means inactive. Successful claims also sync inventory.
- Smoke: verify offline summary closes before welcome, menu entry reopens both tabs, duplicate claims leave gold unchanged after reconnect, and map transfers never restart the cycle.
