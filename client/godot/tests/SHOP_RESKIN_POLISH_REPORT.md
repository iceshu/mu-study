# Shop reskin polish report (shop-reskin-polish)

Baseline: `d9b15b0` on branch `shop-reskin` (after ab24f05 reskin + d9b15b0 fix).
This commit polishes two leftover visual nits before merge. No server / protocol /
price / credential / deploy changes; **no push**.

## Defects → fixes

### 1. Grey patch dots on detail-frame corners
**Cause:** Fix-round `_detail_frame_without_gems()` painted gem pixels at runtime
from nearby samples. On the real (or decompressed) image those samples could be
grey, leaving tiny grey circles where the sapphire/emerald used to be. Runtime
paint also depends on `tex.get_image()` + `decompress()` inside exported PCK
VRAM textures — never proven in a real export.

**Fix (root cause):** Bake a shop-only asset ahead of time.

- Script: `tools/bake_shop_detail_frame.py`
- Input: `client/godot/assets/ui/chrome/detail_frame.png` (unchanged, still used
  by item_detail)
- Output: `client/godot/assets/ui/chrome/detail_frame_shop.png`
- Method: replace TL/TR/BR gem pixels (saturated blue/green + near-white facet
  glow, plus 1px fringe) with ornate border gold `(180, 130, 40, 235)`
- `shop_ui.gd` `_detail_frame_style()` now loads `detail_frame_shop.png` directly
- **Deleted** `_detail_frame_without_gems()` and all runtime image mutation

### 2. Gold balance row flush against bottom ornate rim
**Cause:** Detail StyleBox used `set_content_margin_all(16)`. The nine-slice rim
is ~28px; the balance row sat in the decorative scrollwork so the "金" glyph was
half-covered and hard to read.

**Fix:** Keep L/T/R content margins at **16**, raise **bottom** content margin
to **28** so buy + gold sit in clear inner space above the carved bottom edge.

## Files changed
- `tools/bake_shop_detail_frame.py` — one-shot bake script (new)
- `client/godot/assets/ui/chrome/detail_frame_shop.png` (+ `.import`) — baked asset
- `client/godot/scripts/ui/shop_ui.gd` — use baked frame; drop runtime paint;
  bottom content margin 16 → 28
- `client/godot/tests/shop_layout_verify.gd` — assert baked path, no runtime
  painter, corner pixels clean, gold row inside content margins
- `client/godot/tests/SHOP_RESKIN_POLISH_REPORT.md` — this report

## Tests
```
~/workspace/tools/godot/godot --headless --path client/godot \
  --script res://tests/shop_verify.gd
# → SHOP_VERIFY PASS

xvfb-run -a ~/workspace/tools/godot/godot --path client/godot --audio-driver Dummy \
  --rendering-method gl_compatibility --script res://tests/shop_layout_verify.gd
# → SHOP_LAYOUT_VERIFY PASS
```

## Screenshot
`/home/hatch/workspace/mu-game-work/shop-reskin-sample.png`
Must show: 3-col large slots, selected gold frame, large detail icon, attrs,
requirements, description, buy CTA, **fully readable gold balance**, clean
corners (no grey dots / no gem colours).
