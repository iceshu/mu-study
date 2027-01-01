# G168 Loot / Economy Pacing Audit

## Scope and method

This is a server-side, config-first audit of the branch at G168. I read
`server/configs/{monsters,items,shops,spawns,exp}.yaml` and the authoritative
loot path in `server/internal/game/combat.go` (`rollDrops`/`rollGold`). Gold is
a uniform integer roll in `[goldMin,goldMax]`; the table below uses the exact
mean `(min+max)/2` as a comparable expectation. During a timed loot window the
combat code multiplies both item rolls and rolled gold by 2. A killer's
`goldKill`/castle/guild percentage bonuses are deliberately excluded from the
baseline because they are player/context dependent.

Potion prices are the shop buy prices. Item sell values are half of the
`items.yaml` price (floor), but potion drops and sale values are not assumed to
be a guaranteed source. Gear drop chance is the sum of the listed equipment
rolls, not a claim that a useful class/slot item will drop. The representative
monster is the nearest authored level row; early rows without a level marker
use the actual early `tplId` progression. This is a pacing audit, not a claim
about kill speed or XP/hour.

## Findings

* The ordinary potion shop price was 20 gold while potion item price was 10,
  so a potion sold back for 5: the minimum early monster (5--15 gold) could
  not reliably fund one potion. That was the clearest early starvation cliff.
* High-level ordinary monsters rise gradually from roughly 100 to 373 gold,
  while their listed gear rolls remain the same 5% weapon + 5% shield pattern;
  this is predictable but makes most late gear drops vendor filler. No
  unsupported “flooding” claim is made: kill time and potion consumption are
  not present in config, and the large gold jumps observed are boss rows.
* `ice_queen` is an explicit boss-like spike (600--1200 gold and a 40% weapon
  roll), not representative of ordinary Lv40--50 income. It should not be
  used to infer normal pacing.

## Explicit source/sink inventory

**Per-kill sources:** monster gold roll; listed monster item rolls (including
potion and equipment); item sales at `floor(items.price/2)`; timed loot doubles
the monster gold and repeats item-roll passes; killer gold bonuses can add a
percentage. Separate configured sources include quests, first-clear/activity
rewards, bosses and seasonal mail, but those are not folded into the per-kill
numbers below.

**Relevant sinks:** potion purchases (the recurring baseline sink), travel
(300 gold), and the configured upgrade/warehouse/wardrobe/other feature costs.
Potion purchase was 20 before this change and is 10 after it. Potion item value
remains 10, so the sell value remains 5. Stable item/catalog IDs and fields are
unchanged; the bundled catalog was regenerated so its shop prices match the
server configuration.

## Representative before/after table

| Level | Representative monster | Gold / kill (mean; range) | Equipment roll chance | Potion cost / kill burden* |
|---:|---|---:|---:|---:|
| 1 | spider (tpl 1) | 10 (5--15) | 17% | 20 -> 10 gold per potion |
| 10 | bull fighter (tpl 3) | 14 (8--20) | 17% | 20 -> 10 |
| 20 | snow worm | 45 (30--60) | 8% | 20 -> 10 |
| 30 | assassin (Lv29) | 67.5 (45--90) | 11% | 20 -> 10 |
| 50 | ice queen (Lv40 boss row) | 900 (600--1200) | 40% | 20 -> 10 |
| 75 | Loren axe warrior | 150 (100--200) | 10% | 20 -> 10 |
| 100 | Calmness shadow knight | 200 (133--267) | 10% | 20 -> 10 |
| 110 | Elbeland spider | 220 (147--293) | 10% | 20 -> 10 |
| 130 | Elbeland werewolf (Lv129) | 258 (172--344) | 10% | 20 -> 10 |
| 140 | Elbeland totem golem | 280 (187--373) | 10% | 20 -> 10 |

\* “Per kill burden” is shown as the price of one potion, because configs do
not specify damage, potion-use cadence, or kills per potion. It must not be
read as a measured potion-per-kill rate.

Early equipment examples are 4%/4% drops from the Lv20 snow worm (藤甲 / 藤裤),
while the Lv29 assassin has 6% + 5% weapon rolls. At Lv75--140 the authored
ordinary rows repeat the 5% weapon + 5% shield pattern (the same early weapon
IDs), so progression is mostly character/stat progression rather than a
strong region-specific gear ladder. The report records that observation but
does not invent new item IDs or alter combat tables.

## Fix and rationale

`server/configs/shops.yaml` now sells both potion IDs 101/102 for 10 gold,
matching their existing item price and reducing the early one-potion burden by
50%. This is the smallest safe economy correction: it preserves stable IDs,
drop rates, sell values, monster gold, boss/event rewards, and all catalog
fields. It directly removes the documented early starvation cliff without
creating a new mid/late source of gold. Existing tests and catalog snapshots
therefore remain applicable.
