# Bag / equipment finish — verification and limitations

Base: origin/main `0ee135d`, includes UI redesign merge `38a4371`. No server, export preset, camera, combat or ground changes. Not pushed or merged.

## Files / behavior
- `assets/ui/icons/item_*.png`: 36 new official GPT-image-1-mini generations, resized to 128×128; 11 replace the prior shop icons. All generated successfully, zero sibling fallbacks. Provenance in `item_manifest.json`; source originals/API stdout under `~/workspace/verification/bag-equip/icon-generation/`. Icons use a dark navy background (not alpha-cut silhouettes). `.import` files explicitly added despite repository ignore rule.
- `tests/generate_item_icons.py`: repeatable official connector batch, two-attempt policy and sibling fallback recording.
- `scripts/ui/mu_hud.gd`: item art with overlaid count labels, name fallback if resource absent, tap opens detail instead of immediately acting, ≥44px bag/equipment/potion targets at required landscape sizes.
- `scripts/ui/item_detail.gd`: gold modal, icon/name/level/count, raw EXC identifiers, mirrored real item stats/requirements/price, equip/use/unequip/close and outside close. No invented gem operation. Uses existing GameApp functions. Selected item's baseline equipment delta is also appended to character summary.
- `autoload/game_app.gd`: retains latest authoritative 1024, clears it on new login/offline session; diagnostic inventory command signal before connection guard for routing tests.
- `scripts/game/entity_view.gd`, `weapon_prop.gd`: local-player hand BoneAttachment3D, four procedural silhouettes, inventory-sync driven. Axe/mace→axe, blades→sword, skull staff→staff, bows/crossbow→bow. Empty weapon hides prop. No armor changes or speculative equip mutations.
- `tests/bag_equip_verify.gd`: verifies all 36 textures, three detail categories/table text, existing equip/unequip/use protocol routing, latest attrs, offline baseline sum, target sizes, actual skeleton attachment and weapon empty/replacement behavior; emits screenshots when run with display.

## Number provenance
- Live level/attack/defense/magic attack/HP/maxHP/MP/maxMP: **last received 1024 payload**, no derivation.
- Offline attack min/max, defense and magic attack: **sum of equipped item entries in the runtime catalog** (`ServerRules.ITEMS`, from `user://catalog.json` or bundled `assets/catalog.json`), explicitly labelled equipment-only/offline. Level/HP/MP marked waiting for server, not fabricated.
- Candidate deltas: new item's table contribution minus currently worn item in same slot (negative for unequip). Explicit baseline-only disclaimer: not a prediction of server strength formulas, enhancement or EXC.
- Details and requirements: existing `ServerRules.item_stats` + `item_data` (runtime catalog served by `/content/catalog.json`). EXC displayed as raw identifiers rather than fabricated effect magnitudes.
- Potion count: sum of 101/102 bag stacks from authoritative inventory. Server `tryUseItem` has **no cooldown**. Displayed 0.3s gate is local double-tap protection only, not a server cooldown; counts are never decremented optimistically. Actual network consumption still needs online end-to-end validation.

## Weapon verdict — limitation, not a claimed completed visual audit
Inspected GLB JSON: warrior/mage and actual elf fallback each contain ONE skinned tripo mesh and no separately named weapon object. `mu_elf.glb` does not exist, so EntityView falls back to `characters/elf.glb`. Warrior has `SwordSlash`, mage/elf `Shoot_OneHanded`, all have idle/walk/defeat. These facts **do not prove the single mesh has no baked weapon geometry**. This environment cannot visually inspect screenshot pixels. A generic hand attachment was implemented and functionally tested; check for baked-in duplicate weapons and adjust bone-local orientation on the real client before accepting this part. Thus the requested already-carried-vs-newly-attached visual verdict remains **not conclusively verified**. No mesh surgery attempted.

## Verification
Logs under `~/workspace/verification/bag-equip/`:
- Final incremental headless editor import: **0 errors** (`import-final.log`). First fresh-cache import needed a second pass for class/import discovery; existing GLB ownership/LOD warnings occur on initial asset import.
- New bag_equip test: **0 failures**, headless and Xvfb GL compatibility. Headless dummy renderer emits existing `mesh_get_surface_count: m is null` when instantiated character meshes are freed; GL compatibility run has no such errors.
- `hok_camera_verify`: **PASS, 0 failures** (Xvfb, 240s budget; initial 90s attempt timed out).
- `npc_dialog_verify`, `hud_mobile_verify`, `ui_redesign_verify`: **PASS**, exit 0, rerun after final UI changes.
- `calmness_verify.tscn`: **PASS**, exit 0. Must run as scene, not --script (extends Node).
- `git diff --check`: clean.

## Screenshots
`~/workspace/verification/bag-equip/`:
- `bag_1280x720.png`, `bag_844x390.png`
- `equip_1280x720.png`, `equip_844x390.png`
- `detail_1280x720.png`, `detail_844x390.png`
- `weapon_1280x720.png`, `weapon_844x390.png`
UI captures use a deterministic preview; weapon captures use a lit actual warrior EntityView close-up. Files were written successfully, but pixel-level visual review was unavailable to this model.

## Remaining acceptance / future work
- On real Mac: review small icon readability/contrast, long EXC/requirement layout, popup touch feel/outside close/input blocking, and hand orientation/baked weapons during attack clips for all three classes. Current automated capture only covers warrior weapon close-up.
- Online server: validate real equip rejection/success, unequip, potion consumption and resulting 1026/1024 updates. Tests prove function/protocol routing, not server acceptance.
- Armor visuals, drag-and-drop, sorting remain out of scope.
