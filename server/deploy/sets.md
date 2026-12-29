# G20 equipment sets

Sync `configs/sets.yaml`, `configs/items.yaml` and `configs/upgrades.yaml` together with the matching server binary before restarting. The old inline `upgrades.yaml` set table is no longer loaded. Roll back the three files with the binary. No DB migration or new packet is required. Ship `client/godot/assets/catalog.json` for offline/first launch; online clients refresh from `/content/catalog.json` by version.

Membership is `items[].setId`. Tiers stack once at 2/4/6 valid equipped slots, not per stack or enhancement. More than six eligible slots give alternate ways to reach the last tier. The existing combat power formula scores the resulting combat stats, not XP. `expPct` follows the sprite bonus in `grantExp`, not fixed transactional rewards.

| Class | Starter | Mid-game |
|---|---|---|
| 剑士 | 坚革 1, 18–22 | 青铜 5, 28, 30–34, 403 |
| 魔法师 | 灵皮 9, 13–17 | 秘银 40–44, 402 |
| 妖精 | 绿藤 10, 23–27 | 风行 11, 45–49, 401 |

No source changes: 33, 34 and 47 aren't listed in monster drops. The shield and crafted first-generation wings let players reach six without those pieces. Check set loss before upgrading wings.
