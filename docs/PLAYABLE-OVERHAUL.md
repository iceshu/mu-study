# Playable overhaul — 完成情况 / Next steps

This is a continuation of the existing Godot client, not a rewrite. 当前目标是 offline playable demo；尚不是完整服务端权威 MMO。

## Done / 已完成

- **Pathfinding & combat demo:** LMB ground click uses bounded A* (400-node budget), avoids blocked diagonal corners; monster selection drives chase to adjacent tiles and timed attacks. NPC clicks open a dialog stub. Damage feedback is local/demo, not server-authoritative combat.
- **Remote movement:** `EntityView.apply_network_tile()` interpolates remote tile updates; path-based movement remains supported.
- **Shaders:** equipment UV stream/rim glow with default `enhance_level = 13`, preserving source albedo/texture; additive wing flow. These are visual effects, not real per-item equipment stats.
- **HUD stubs:** crystal HP/MP orbs, experience display, skill bar/notification and MP spending; V backpack, I equipment, M minimap/entity markers, NPC dialog. 背包/装备/商店仍是演示界面。
- **Local connection:** default `ws://127.0.0.1:18080/ws`; remote endpoint retained in config.
- **Environment texture repair:** restored `client/godot/assets/models/env/Textures/colormap.png` from the existing `house_a_colormap.png`. All three house colormaps have identical SHA-256; 19 GLBs reference this exact case-sensitive relative path. Existing provenance identifies the pack as Kenney Fantasy Town, not KayKit. No new download, no model rewrite. Re-import has no missing-texture errors.

## Verification / 验证

Engine: **Godot v4.3.stable.official.77dcf97d8**.

From repository root (substitute your Godot executable):

```sh
godot --headless --path client/godot --editor --import
godot --headless --path client/godot --script res://tests/playable_smoke.gd
```

Both commands completed with exit code 0. Smoke output:

```text
PASS: A* bounds/corners/budget, world startup, HUD, skill, click and remote interpolation
```

No GDScript parse/runtime failures were reported. Import emitted one `Ignoring face with non-finite normal in LOD generation` warning. Headless smoke emitted `Parameter "m" is null` from Godot's dummy renderer (`mesh_get_surface_count`), including during teardown; this is not a clean rendering validation. The existing smoke exercises startup/HUD/skill/click and schedules a remote interpolation target; it is not an exhaustive combat or network test.

## Next / 下一步（未完成）

1. **Real bag/equipment data / 真实背包装备：** item IDs, slot rules, stack counts, stats, equip/unequip requests, persistence and server reconciliation. Drive per-item appearance/enhancement from authoritative data instead of demo defaults.
2. **Shop & warehouse / 商店仓库：** NPC interaction range, catalog/prices, currency, buy/sell/storage transactions and failure feedback. Current dialog does not perform transactions.
3. **Server combat sync / 战斗同步：** authoritative target/range/cooldown/MP validation, damage/HP/death/loot events, prediction reconciliation and multiplayer latency/disconnect tests. Do not treat local random damage labels as real damage.
4. **Visual QA / 素材验收：** inspect town albedo/UVs, all three classes, equipment/wing shaders, VFX and HUD at supported resolutions on a real renderer. The missing texture path is repaired; if palette/UVs are still wrong, obtain the exact original pack colormap or re-export embedded textures with provenance, rather than substituting an unrelated palette. Review the import LOD warning and dummy-renderer diagnostics separately.
5. **Broader tests:** chase around obstacles, NPC click flow, actual remote arrival, panel hotkeys, online AOI/combat and Forward+/low-end renderer behavior.

## Scope / 本轮边界

Existing gameplay implementation was preserved; this finishing pass added the shared texture and its Godot import sidecar, recorded provenance and this handoff, and re-ran import/smoke. No commit or push. No secrets, reference trees or excluded source/archive dumps were accessed or changed.
