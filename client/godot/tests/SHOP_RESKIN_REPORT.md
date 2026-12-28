# Shop reskin fix report (shop-reskin-fix)

Baseline: `ab24f05` on branch `shop-reskin`. This commit fixes three visual defects
from the first reskin pass (screenshot review). No server/protocol/price changes;
no push; no deploy; no production credentials touched.

## Defects → fixes

### 1. Buy button + gold balance scrolled out of view (critical)
**Cause:** `action` / confirmation / `gold_row` lived inside `detail_scroll`, so tall
detail content pushed them below the ornate panel’s visible area.

**Fix:** Restructured the right pane as `detail_host` → ornate `DetailPanel` →
`VBox` with (a) `detail_scroll` for icon/name/attrs/reqs/desc only, and (b)
fixed `detail_footer` holding quantity, buy/confirm, and gold row. Footer never
scrolls away. Also tightened short-viewport icon size / separations so 844×390
still shows CTA + balance inside the panel rect.

### 2. Detail horizontal overflow (desc / quantity clipped)
**Cause:** Detail content width was not clipped to the frame; labels and SpinBox
could paint past the right edge of the nine-slice.

**Fix:** `detail_host.clip_contents = true` and `DetailPanel.clip_contents = true`;
detail/`detail_desc`/`detail_reqs` use `SIZE_EXPAND_FILL` + autowrap; quantity
row uses constrained min sizes; `_fit()` sets `detail.custom_minimum_size.x` from
the host width minus frame padding. Layout verify asserts desc/quantity stay
inside the host rect.

### 3. Stray blue / green dots on the detail frame top
**What they were:** Not scrollbars or misplaced nodes. They are **corner gems
baked into `assets/ui/chrome/detail_frame.png`** — top-left sapphire (blue),
top-right emerald (green), plus a bottom-right sapphire. With StyleBoxTexture
margin 28, gem pixels spilled into the nine-slice stretch strip and showed as
the “mystery” blobs on the gilded frame (same asset `item_detail.gd` comments
as “corner gem / scrollwork”).

**Fix:** Shop-only runtime copy of the PNG via `_detail_frame_without_gems()`:
load the source PNG, replace saturated blue/green gem pixels in the three
corners with nearby border samples, feed that `ImageTexture` into the shop’s
detail StyleBox. Shared `detail_frame.png` on disk is unchanged (item detail
still uses the original).

### 4. Secondary — left cells too small / empty left column
**Fix:** `_slot_side()` sizes squares from the left scroll width (3-col fill),
capped so ~3 rows remain readable on short viewports; slots use
`SIZE_EXPAND_FILL` so the grid fills the left column instead of 48px islands.

## Files changed
- `client/godot/scripts/ui/shop_ui.gd` — layout restructure, clip, gem strip, slot sizing
- `client/godot/tests/shop_layout_verify.gd` — visibility assertions (buy/gold in panel,
  not in scroll; clip; overflow; enlarged slots) + screenshot
- `client/godot/tests/SHOP_RESKIN_REPORT.md` — this report

## Tests
```
~/workspace/tools/godot/godot --headless --path client/godot --script res://tests/shop_verify.gd
# → SHOP_VERIFY PASS (0 failures)

xvfb-run -a ~/workspace/tools/godot/godot --path client/godot --audio-driver Dummy \
  --rendering-method gl_compatibility --script res://tests/shop_layout_verify.gd
# → SHOP_LAYOUT_VERIFY PASS (0 failures)
```
Layout verify now asserts buy + gold are **fully inside the panel rect** at
844×390 and 1280×720 (not merely that their text exists).

## Screenshot
`/home/hatch/workspace/mu-game-work/shop-reskin-sample.png`
Shows: 3-col grid, selected gold frame, large detail icon, attr columns,
requirements, description, **buy button**, **gold balance**, no corner gems,
no horizontal clip of desc/qty.
