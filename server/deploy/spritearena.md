# G49 · 精灵竞技

Sync `configs/spritearena.yaml` alongside `sprites.yaml` and `spriteevo.yaml` before restarting the updated server. With sprites enabled, missing or invalid arena settings fail content loading. No SQL migration: `player_data` JSON stores `sprites.arena` (points, Shanghai day, used entries, serial and latest text replay); absent fields start at zero.

Existing 1129 C2S sprite action `duel`: echo the offered `arena.ticket` as `id` and `arena.serial` as `level`. 1130 S2C sprite state now includes `arena` with the rival, ticket, serial, top three, rank, points, daily allowance/remaining, reward rules and replay. No new command IDs. Old clients ignore the extension.

Only active sprites appear in the five-minute realm ranking snapshot. A second character with an active sprite is needed for a match. Points and gold settle immediately for the challenger only; rank and opponents refresh with the board. Default daily allowance: 5, reset at midnight Asia/Shanghai. Win: +20 and 1500 gold; loss or draw: −8 (floor zero) and 300 gold.
