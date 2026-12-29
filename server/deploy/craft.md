# G45 — crafting sync

Sync `configs/craft.yaml` alongside `farm.yaml`, `fishing.yaml`, `mining.yaml` and `items.yaml` before restarting the matching server. Ship the matching Godot client (1175 info/make → 1176 snapshot). Keep recipe IDs and 1-based ore/fish stock order stable. The mobile list accepts up to five recipes. No catalog additions or SQL migration: existing items and farm food buff, CraftXP in character achievements (missing = 0).

A paid attempt grants 1 XP even on failure. Critical equipment has two distinct excellent options instead of one; other critical yields/durations double. Food applies immediately and will not overwrite an active meal. Invalid requests, insufficient capacity for maximum yield and failed saves do not consume materials.
