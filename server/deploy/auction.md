# G29 — market / SQLite v22

Stop the previous server and retain a verified backup of its database (including WAL/SHM), binary and configs. Sync `configs/market.yaml` with the G29 binary **before** starting it. The new auction keys are required. First open migrates automatically: fixed-price rows keep increment 0, and live auctions share the G8 seller limit. Check `PRAGMA user_version` (22) and `PRAGMA foreign_key_check` (no rows).

Do not run an older binary against active auctions: it cannot distinguish bid escrow from fixed-price stock. Before admitting traffic, rollback requires restoring the matching snapshot, binary and configs. After accepting bids, preserve the ledger and reconcile before any rollback.

## Wire additions (market 1116 → 1117)

- `list`: same whole-stack selection and stale-item check; set `auction:true`, `hours:12|24|48`, `price` (start), optional `buyout` (strictly higher). Listing fee uses start price. `cancel` only before the first bid.
- `browse`: `scope` = `auction`, `bids` (including outbid), or `watch`. Default is fixed price; `mine:true` without scope lists both seller modes. Live rows only. Auction `price` is the opening or leading amount; `minimum` is the next permitted bid (absent at ceiling). `increment` is the percentage. Optional `buyout`, `myBid`, `leading`, `watching`. Use `now` and `expires` in Unix seconds.
- `bid`: `id`, `price` (total, not delta). Exact buyout closes immediately, including for a leader paying the balance. No other self-raise. Outbid gold returns by mail. The default final five-minute window adds five minutes per qualifying bid, at most three times. `watch`: `id`, `watching` boolean.
- Existing mail notifications carry refunds, one ending reminder per watcher/current leader, winner item, seller proceeds after tax, or no-bid return. The G8 ten-second sweep processes up to 64 reminders and 32 expirations per pass. Bids check the actual deadline independently of the sweep.
