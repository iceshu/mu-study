# Pre-login static data verification

Run from the repository root with Godot 4.2.2:

```sh
godot --headless --path client/godot --import
xvfb-run -a godot --path client/godot --audio-driver Dummy \
  --rendering-method gl_compatibility --script res://tests/preload_login_verify.gd
# Optional screenshot capture; repeat with --resolution 844x390:
xvfb-run -a godot --path client/godot --audio-driver Dummy \
  --rendering-method gl_compatibility --resolution 1280x720 \
  --script res://tests/preload_login_verify.gd -- --screenshots=/absolute/output/path
```

The transport double never opens a network connection. Paused real JSON reads
verify 0/25/50/75/100% progress, all entry-point gates, atomic cache publication,
partial failure, the real retry button, reconnect reauthentication and a fresh
login screen reusing the same cache without additional reads. Optional screenshots
also assert that progress controls and the visible retry button fit the viewport.

## Scope

New session cache, read before accepting login:

- `assets/map_data.json`
- `assets/icewind_region.json`
- `assets/raklion_region.json`
- `assets/calmness_region.json`

Already synchronous script/resource loads are unchanged: the item/skill/quest
catalog in `server_rules.gd` (`user://catalog.json`, else bundled
`assets/catalog.json`), compiled rule constants, and `other_ground_layouts.json` in `other_ground.gd`. These are not new
progress steps. The progress bar counts four completed JSON files, not bytes or
all game assets. Map scenes, models and textures still load during map entry;
server-provided account/player, inventory, quest and AOI state still arrive over
the existing protocol after login.

## Resume verification (2026-11-07)

- Fixed the landed loader's `ready` member collision with native `Node.ready`:
  renamed the flag consistently to `is_ready`. No architecture rewrite.
- Final import: zero errors (display-server cursor and Blender-path warnings only).
- `preload_login`, `walk_cycle`, `game_feel`, `hud_mobile`, `npc_dialog`,
  `hok_camera`, `dash`, `auto_pickup`, `camera_height`, `transition`, `quest`,
  `shop`: final runs all pass, zero failed assertions.
- First `game_feel` run: two flash-timing failures; immediate rerun passed.
- First `hok_camera` and two heavy rendering tests timed out at 150s.
  `hok_camera` rerun had two default-camera failures due to persistent user
  settings; isolated `XDG_DATA_HOME` passed. `camera_height` and `transition`
  ultimately passed with 900s software-rendering budget (360s was insufficient).
  An additional headless transition run passed; headless camera-height capture
  cannot complete its frame-post-draw wait, so its result is not counted.
- Screenshots: `/home/hatch/workspace/verification/preload-login/`, filenames
  `{1280x720,844x390}-{loading,ready,failure}.png`. Both capture runs pass all
  viewport-containment assertions. This model cannot view image attachments;
  **manual image/readability review is still outstanding**, not claimed passed.
- Test logs: the same output directory's `logs/`; preload/import logs also in
  `/home/hatch/workspace/mu-game-work/preload-*.log`.

On the real Mac/phone, check font rendering, touch/scroll usability and actual
cold-load time/progress smoothness. Four small files may finish within a few
frames: the deterministic captures pause real work, not production timers. This
is per-file synchronous parsing with frame yields, not threaded or byte-level
progress and not a promise to eliminate later map/asset loading stalls.
