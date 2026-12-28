# Godot client third-party assets

All shipped models under `models/` are **CC0** (public domain). No Webzen / commercial MU BMD assets.

## Characters (`models/characters/`)

| File | Source pack | Author | Notes |
|------|-------------|--------|-------|
| `warrior.glb` | [Ultimate Animated Character Pack](https://opengameart.org/content/animated-characters-pack) (Knight_Golden_Male) | Quaternius | Idle/Walk/Run + combat clips |
| `mage.glb` | same (Wizard) | Quaternius | |
| `elf.glb` | same (Elf) | Quaternius | |
| `wizard.glb` | same (Witch) | Quaternius | spare caster look |
| `npc_merchant.glb` | same (Viking_Male) | Quaternius | NPCs |
| `hound.glb` | same (Pug) | Quaternius | 猎犬 |
| `spider.glb` | [Cute Animated Monsters](https://opengameart.org/content/textured-cute-monster-pack) (Crab) | Quaternius | arthropod stand-in for 蜘蛛 |
| `giant.glb` | same (Cyclops) | Quaternius | 巨人 |
| `skeleton.glb` | [LowPoly Animated Monsters](https://opengameart.org/content/lowpoly-animated-monsters) (Skeleton) | Quaternius | Skeleton_Idle / Skeleton_Running |

Converted from `.blend` → `.glb` with Blender 4.3 (all actions exported).

License: [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/)

## Environment (`models/env/`)

| Files | Source | Author |
|-------|--------|--------|
| `tree_*.glb`, `rock_*.glb`, `stone_*.glb`, `fence_simple*.glb`, `path_stone*.glb`, `bridge_wood.glb`, `flower_*.glb`, `stump_old.glb`, `log_large.glb`, `campfire_logs.glb` | [Kenney Nature Kit](https://kenney.nl/assets/nature-kit) | Kenney |
| `house_*.glb` (assembled), `wall*.glb`, `roof-*.glb`, `chimney.glb`, `windmill.glb`, `fountain-center.glb`, `stall*.glb`, `cart*.glb`, `tree-high.glb`, `tree-crooked.glb`, `hedge*.glb`, `fence.glb` | [Kenney Fantasy Town Kit 2.0](https://kenney.nl/assets/fantasy-town-kit) | Kenney |

Houses were assembled from modular Fantasy Town wall/roof/door/chimney GLBs (still CC0).

`models/env/Textures/colormap.png` restores the case-sensitive external image URI used by 19 Fantasy Town GLBs. It is a byte-for-byte copy of the existing `models/env/house_a_colormap.png` (also identical to the house_b / house_tavern colormaps), not a generated placeholder or a new asset download. Keep this PNG and its relative path when distributing the models. These assets are recorded here as Kenney Fantasy Town, not KayKit. Godot 4.3 headless re-import completes without missing-texture errors; on-screen palette/UV review remains a manual check.

License: [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/)

## Textures

`textures/grass.png`, `dirt.png`, `road.png` — simple procedural / prior client textures (treat as project-owned).

## CC0 shopping list / 待补素材

Only acquire packs whose **individual download explicitly states CC0**; a free download is not necessarily CC0. Keep the pack URL, author, version/date and license text alongside provenance records before shipping replacements.

| Priority | Need | CC0 candidates / acceptance |
| --- | --- | --- |
| P0 | Distinct warrior / mage / elf silhouettes, attack and hit animations | [Quaternius](https://quaternius.com/) animated characters; verify Idle, Walk/Run, Attack and Hit clips |
| P0 | Sword, staff, bow, seven equipment-slot icons | [Kenney](https://kenney.nl/assets) CC0 weapon/UI packs; matching palette and readable small icons |
| P1 | Spider rather than crab, hound, skeleton, giant | Quaternius CC0 monsters; consistent foot origin and scale |
| P1 | Modular town, doors, collision-ready rocks and trees | Kenney Fantasy Town / Nature kits; low-poly silhouettes and simple collision proxies |
| P1 | Feather wing meshes and weapon trails | Original project-authored meshes or explicitly CC0 Quaternius/Kenney pack; no ripped MU art |
| P2 | Ground PBR maps, ambient and impact audio | [Poly Haven](https://polyhaven.com/) / [ambientCG](https://ambientcg.com/) CC0 textures; Kenney CC0 audio; verify each source |

No new third-party downloads are required for this overhaul. The shopping list is not a claim that every suggested pack contains every desired asset.

## GLB import / replace workflow

1. Record source/license first; never copy proprietary client files or reference trees into the project.
2. In Blender, use metres, apply object transforms, place feet at origin, keep skeleton/skin weights, and export **glTF 2.0 Binary (.glb)** with materials/textures embedded and all required animation actions. Avoid root-motion translation for the current tween-driven controller.
3. Replace a stable filename under `models/characters/` (table above), or add a new file and update `_glb_path()` in `scripts/game/entity_view.gd`. Environment filenames are mapped in `map_world.gd`.
4. Open Godot and let it import; Advanced Import can inspect meshes, materials and animation tracks. Do not edit or commit `.godot/` generated files. Verify imported albedo and UVs; external PNGs must remain inside `res://assets/`.
5. Tune `_scale_for()` / `_yaw_offset` and clip preference lists in `entity_view.gd`. Check idle, run, attack, hit, feet touching terrain, nameplate height and back-mounted wing placement for all three classes.
6. Player StandardMaterial albedo/texture is copied into `shaders/equip_stream.gdshader`; `enhance_level` defaults to 13. Set it before `setup()` when testing unenhanced gear. The current enhancement applies to all player mesh surfaces, not separate inventory pieces. Non-player materials retain their original StandardMaterial path.
7. Test offline: movement around walls, camera rotation, UV stream and rim at night, additive feather flow, skill VFX, damage labels and foot rings. Check Forward+ and a low-end renderer separately (glow/SSAO availability differs).
8. Update this manifest with the actual file, author, pack link and CC0 evidence. Confirm no unintended binary/license changes before review.

## Do not commit

- `_ref/` OpenMU / Babylon / Mono reference trees
- Any Webzen client `Data/` / BMD / original MU textures

## UI chrome (`ui/chrome/`)

Project-authored dark-blue + gold nine-slice / HUD chrome matching `MuTheme` (`scripts/ui/mu_theme.gd`). Generated 2026-11-08 with PIL; not ripped from MU/official packs. Kenney UI Pack + RPG Expansion (CC0) were downloaded for reference only and are kept outside the repo under `~/workspace/mu-game-work/ui-art-downloads/`.

| File | Source URL | Author | License | Date |
|------|------------|--------|---------|------|
| `panel_frame.png` (512×512, 9-slice margin 28px) | self-drawn / MuTheme | project | project-owned | 2026-11-08 |
| `panel_title_bar.png` | self-drawn / MuTheme | project | project-owned | 2026-11-08 |
| `btn_close.png` | self-drawn / MuTheme | project | project-owned | 2026-11-08 |
| `btn_normal.png`, `btn_pressed.png` | self-drawn / MuTheme | project | project-owned | 2026-11-08 |
| `slot_empty.png`, `slot_selected.png` (96×96) | self-drawn / MuTheme | project | project-owned | 2026-11-08 |
| `bar_track.png`, `bar_hp.png`, `bar_mp.png`, `bar_xp.png`, `bar_fill.png` | self-drawn / MuTheme | project | project-owned | 2026-11-08 |
| `btn_attack_frame.png`, `btn_skill_frame.png`, `btn_potion_frame.png` | self-drawn / MuTheme | project | project-owned | 2026-11-08 |
| `stick_base.png`, `stick_knob.png` | self-drawn / MuTheme | project | project-owned | 2026-11-08 |
| `minimap_frame.png` | self-drawn / MuTheme | project | project-owned | 2026-11-08 |
| `login_bg.png` (512×512 vertical gradient, LOGIN_* palette) | self-drawn PIL / MuTheme LOGIN_BG | project | project-owned | 2026-11-09 |
| `detail_header.png` (512×133, ~76 KB, RGBA) | project GPT (`gpt-image-1-mini`) via Muse; script `tools/gen_attr_chrome.py` | project | project-owned | 2026-11-11 |
| `attr_divider.png` (512×34, ~4.6 KB, RGBA) | project GPT (`gpt-image-1-mini`) via Muse; script `tools/gen_attr_chrome.py` | project | project-owned | 2026-11-11 |
| `badge_enhance.png` (96×96, ~17 KB, RGBA) | project GPT (`gpt-image-1-mini`) via Muse; script `tools/gen_attr_chrome.py` | project | project-owned | 2026-11-11 |

UI_ATTR B5 prompts (suffix: `mobile RPG UI ornament, dark fantasy, muted gold rim, centered, soft rim light, solid transparent background, no text, no watermark`; generation also used `isolated object on a fully transparent background, PNG with alpha channel, no background color`): header=`Wide horizontal ornamental header band for a mobile RPG item detail card, thin muted gold filigree along top and bottom edges, subtle glowing sapphire centerpiece`; divider=`Thin elegant horizontal divider line ornament, muted gold, small diamond centerpiece`; badge=`Small circular enhancement badge emblem, muted gold rim, glowing blue gemstone center`. PIL offline fallback lives in the same script (`--pil-only`, default).

Reference downloads (not shipped): [Kenney UI Pack](https://kenney.nl/assets/ui-pack) / [UI Pack RPG Expansion](https://kenney.nl/assets/ui-pack-rpg-expansion) (Kenney, CC0); mirrors also via [OpenGameArt UI Pack](https://opengameart.org/content/ui-pack) and [UI Pack RPG Extension](https://opengameart.org/content/ui-pack-rpg-extension).

## Equip panel (`ui/equip/`)

Paperdoll silhouette + empty-slot part icons for the equipment panel (A3). Generated 2026-11-09 via the project OpenAI Images route (`gpt-image-1-mini`), then cropped to transparent RGBA and resized. Project-owned; not ripped from MU/official packs.

| File | Source URL | Author | License | Date |
|------|------------|--------|---------|------|
| `paperdoll.png` (160×280, semi-transparent muted-gold silhouette) | generated via OpenAI gpt-image-1-mini, project-owned | project | project-owned | 2026-11-09 |
| `slot_weapon.png` (64×64) | generated via OpenAI gpt-image-1-mini, project-owned | project | project-owned | 2026-11-09 |
| `slot_helmet.png` (64×64) | generated via OpenAI gpt-image-1-mini, project-owned | project | project-owned | 2026-11-09 |
| `slot_armor.png` (64×64) | generated via OpenAI gpt-image-1-mini, project-owned | project | project-owned | 2026-11-09 |
| `slot_pants.png` (64×64) | generated via OpenAI gpt-image-1-mini, project-owned | project | project-owned | 2026-11-09 |
| `slot_gloves.png` (64×64) | generated via OpenAI gpt-image-1-mini, project-owned | project | project-owned | 2026-11-09 |
| `slot_boots.png` (64×64) | generated via OpenAI gpt-image-1-mini, project-owned | project | project-owned | 2026-11-09 |
| `slot_wings.png` (64×64) | generated via OpenAI gpt-image-1-mini, project-owned | project | project-owned | 2026-11-09 |

Prompt base (paperdoll, re-shot 2026-11-09 — first take was gold-on-gold linework that keyed out to near-invisible; re-prompted to flat silhouette on pure black, then `to_muted_gold_silhouette` alpha floor raised 40→100 so it reads through the panel's transparent centre): `flat solid gold armored warrior silhouette, front view, full body, single solid color, pure black background, high contrast, no shading, no gradient, no border, no frame, no text, no watermark`. Slot icons use the §0.5 suffix with per-part subjects (sword / helmet / chest plate / leggings / gauntlets / boots / wings). Raw 1024×1024 kept outside the repo under `~/workspace/verification/ui-art/a3/gen/` (paperdoll_raw2.png is the shipped take); shipped PNGs are post-processed (bg key-out, autocrop, fit).

## Item icons (`ui/icons/`) — A8 replacements

Eight placeholder-copy icons replaced 2026-11-09 via OpenAI `gpt-image-1-mini` (generator `tools/gen_a8_icons.py`). Post-processed to 128×128 RGBA (corner flood-fill key-out, autocrop, fit). Project-owned; raw 1024×1024 kept under `~/workspace/verification/ui-art/a8/gen/`.

| File | Item | Source | License | Date |
|------|------|--------|---------|------|
| `item_30.png` | 青铜盔 | gpt-image-1-mini | project-owned | 2026-11-09 |
| `item_31.png` | 青铜甲 | gpt-image-1-mini | project-owned | 2026-11-09 |
| `item_32.png` | 青铜裤 | gpt-image-1-mini | project-owned | 2026-11-09 |
| `item_33.png` | 青铜手套 | gpt-image-1-mini | project-owned | 2026-11-09 |
| `item_34.png` | 青铜靴 | gpt-image-1-mini | project-owned | 2026-11-09 |
| `item_411.png` | 精灵之翼Ⅱ | gpt-image-1-mini | project-owned | 2026-11-09 |
| `item_412.png` | 天使之翼Ⅱ | gpt-image-1-mini | project-owned | 2026-11-09 |
| `item_413.png` | 恶魔之翼Ⅱ | gpt-image-1-mini | project-owned | 2026-11-09 |

Wings II prompts ask for double/triple layers and a visibly upgraded tier vs I (`item_401`/`402`/`403`).

## Skill icons (`ui/skills/`) — A8 addition

| File | Skill | Source | License | Date |
|------|-------|--------|---------|------|
| `skill_1.webp` | 突进 (dash) | gpt-image-1-mini → 1600×1600 RGB webp q90 | project-owned | 2026-11-09 |

Older `skill_*.webp` / `potion_*.webp` provenance is not recorded here.

## Fonts (`ui/fonts/`)

| File | Source URL | Author | License | Date |
|------|------------|--------|---------|------|
| `NotoSerifSC-Regular.otf` (full static Noto Serif CJK SC Regular; titles) | https://github.com/notofonts/noto-cjk/raw/main/Serif/OTF/SimplifiedChinese/NotoSerifCJKsc-Regular.otf | Google / Adobe | OFL 1.1 (`OFL.txt`) | 2026-11-14 |
| `NotoSansSC-Regular.otf` (full static Noto Sans CJK SC Regular; body) | https://github.com/notofonts/noto-cjk/raw/main/Sans/OTF/SimplifiedChinese/NotoSansCJKsc-Regular.otf | Google / Adobe | OFL 1.1 (`OFL-NotoSansSC.txt`) | 2026-11-14 |

Full static OTFs from notofonts/noto-cjk (not variable, not subset). Replaced the previous ~1182-glyph UI subsets so web builds (no system font fallback) cover all in-game CJK.

## Portraits (`ui/portraits/`) — O13 downscale

HUD draws player portraits at `PORTRAIT_D = 64` px; NPC dialog uses up to `min(128, panel_width * 0.32)` px. Shipped files were 1024×1024 RGBA (~6.0 MB for 6 files). O13 re-exported in place to **256×256** (max display ×2 for Retina) without redrawing art. Total ~0.35 MB.

| File | Role | Size after |
|------|------|------------|
| `player_1.png` / `player_2.png` / `player_3.png` | class portraits | 256×256 RGBA |
| `npc_9201.png` / `npc_9202.png` / `npc_9203.png` | NPC dialog | 256×256 RGBA |

Raw 1024×1024 kept outside the repo if needed for future re-export; do not bump past 256 unless a new surface displays larger than 128 CSS px.

## Audio (`audio/`) — BGM

`MusicDirector` (`scripts/game/music_director.gd`) looks for these paths and silently falls back to `battle_loop.wav` when missing. **Do not** extract tracks from commercial MU clients/APKs. All BGM tracks below are CC0 1.0 and were transcoded from the listed MP3 source to Ogg Vorbis (ffmpeg libvorbis, q:a 4, 44.1 kHz stereo) before shipping.

| File | Source URL | Author | License | Date |
|------|------------|--------|---------|------|
| `bgm_login.ogg` | [The Field Of Dreams](https://opengameart.org/content/the-field-of-dreams) (source MP3) | Paulius Jurgelevičius | CC0 1.0 | 2026-11-17 |
| `bgm_town_lorencia.ogg` | [Town Theme RPG](https://opengameart.org/content/town-theme-rpg) (source MP3) | cynicmusic | CC0 1.0 | 2026-11-17 |
| `bgm_battle.ogg` | [Battle Theme A](https://opengameart.org/content/battle-theme-a) (source MP3) | cynicmusic (The Cynic Project) | CC0 1.0 | 2026-11-17 |
| `battle_loop.wav` | existing project asset | project-owned | project-owned | — |
| `slash.wav` / `impact.wav` / `material.wav` / `magic_zap.wav` / `death_sting.wav` / `heal_chime.wav` | existing project assets (+ batch3 material layer) | project-owned | project-owned | — |

License: [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) for the three BGM tracks above.
