# G33 · 家园种植

Sync `server/configs/farm.yaml` alongside the server binary (missing file disables farming). Back up SQLite first: migration 24 adds `farms`, keyed by character ID. Keep the three crop entries in stable ID order. Seeds and herbs are character-bound counters, not tradable items. Crafting uses existing HP potion 101; no catalog update.

Godot: 日常任务 → 家园种植. Deploy server first. 1157 requests `action` (`info`, `buy`, `plant`, `water`, `harvest`, `expand`, `potion`, `food`, `steal`), `seed` (1–3), `plot` (zero-based), `peer` (mutual friend's character name for info/steal only). 1158 returns the current view with Unix seconds and actor resources, or `msg` on failure. Food is cooked and consumed immediately. Daily theft resets at Beijing midnight. Online owners get a friend notification; the most recent visit that took a herb is shown on reopening the owner's farm.
