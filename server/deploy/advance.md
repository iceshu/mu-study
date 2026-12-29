# G32 release set

With writes stopped, back up the DB (including WAL), binary and configs. Sync `mounts.yaml`, `wings.yaml`, `items.yaml` and `monsters.yaml` together with the new binary (`deploy.sh` transfers the whole config directory). Ship the updated Godot client and bundled catalog. No schema migration: star and pity counters default to zero inside the existing player mounts document. Roll back as a matching set, including data; older binaries do not preserve the counters or feather item.

1126 adds `advance` (id = mount ID) and `wings` (id = zero-based bag slot); fee is the quoted gold cost. 1127 adds gold, star, per-row star/recipe and class-specific wings recipe. 1128 adds star; AOI snapshots add mountStar. Pity includes the guaranteed attempt. Gold is always charged on a valid attempt; fail_consume controls materials only. The separate legacy Chaos Goblin recipe is unchanged.
