# Item detail docking (#185)

Baseline: `1d044d4`. Runtime: Godot 4.2.2, gl_compatibility under Xvfb for rendered probes.

## Implementation

`item_detail.gd::bag_detail_dock()` owns the shared calculation; HUD `_panel_rect()` only consumes its bag rect. With an open, visible bag detail and viewport width >=1100, use a 14px gap, choose the side requiring the least bag displacement (right on ties), and preserve the centered bag when there is enough room. If the safe area cannot fit both widths, retain the overlay fallback. Narrow viewport position/sizing and NPC/equipment layouts remain unchanged. No style, text, inventory actions or open/close semantics changed.

## Results

Artifacts/logs: `/home/hatch/workspace/mu-game-work/detail-dock/`.

| Check | Result |
| --- | --- |
| `--headless --import --quit` | exit 0 |
| `bag_equip_verify` | exit 0, 67 PASS, 0 failures |
| `slot_selected_verify` (unchanged) | exit 0, 29 PASS, 0 failures |
| `playable_smoke` (headless, per script instructions) | exit 0, 2 PASS summaries |
| `item_detail_844_verify` | exit 0, 6 PASS, 0 failures |
| `item_detail_dock_verify` | exit 0, 21 PASS, 0 failures |
| `git diff --check` | exit 0 |

1280x720, detail open:
- Bag rect: `(280,145,460,390)`.
- Detail rect: `(754,16,510,688)`.
- No intersection; both inside safe rect; gap **14px**.
- Selected slot 3 gold rim: **60 pixels**, using the inherited slot_selected gold predicate and 3px border-band sampler, without hiding detail.

844x390:
- Bag rect: `(192,8,460,382)`, unchanged by opening detail.
- Detail rect: `(167,12,510,366)`, centered, overlapping bag.
- Requirements rect: `(219,200,406,74)`, fully inside popup.
- Requirements/buttons gap: **4px**; no intersection; buttons contained.
- Existing 844-specific probe also passes requirement/body text and scrolling checks.

At both sizes, probes assert hide retains selection, show_item does not unhide root, explicit show restores layout, close clears selection/restores bag, and reopen restores detail layout.

Screenshots: `before_1280x720.png`, `open_1280x720.png`, `before_844x390.png`, `open_844x390.png` in the artifact directory. **Visual review remains pending:** the active model cannot consume images; read attempts returned “Current model does not support images”. Geometry and rendered-pixel checks passed, but are not claimed as a substitute for visual review.

Notes: initial import invocation without `--quit` timed out after 200s; repeated with `--quit` exited 0. Initial graphical playable_smoke timed out at 100s; documented headless invocation passed. Headless smoke emits dummy-renderer mesh/leak diagnostics on shutdown despite exit 0 and PASS summaries. Import-generated `.import` version churn was restored and excluded from commit.
