# G172 loading/perf report

## Scope

G172 targets cold start and map-transition latency without touching dungeon work (G170) or controls work (G171). No export preset or credential changes were made.

## Change

`map_loading.gd` no longer waits 140 ms before asking the bounded world cache for resources. A warm transition now proceeds immediately. If the requested map is cold, the blackout delay is retained and is shown before the resource wait, so the transition does not expose partially constructed world content.

The existing FPS/PING developer toggle is already wired through Settings → 画面 (`GameApp.show_fps`) and is only visible when enabled. Existing HUD and preload verification cover that behavior; no duplicate counter was introduced.

## Measurements

The checked-in preload-entry report is the baseline available on this branch:

| metric | before | after / status |
|---|---:|---:|
| warm `load_world` | 98.377 ms | remeasure with the command below |
| warm PackedScene instantiate | 0.765 ms | remeasure with the command below |
| warm add-child / `_ready` | 1285.405 ms | remeasure with the command below |
| warm first render | 8262.496 ms | software-renderer dominated; not an actionable loading result |
| full first entry | 9647.043 ms | baseline report notes 5984.656 ms after preload work |

The previous report records CPU entry at 1017.807 ms and explicitly attributes the remaining wall-clock cost to scene construction and llvmpipe/software rendering. G172 fixes the root-caused transition wait; it does not claim that GPU/render cost is solved on this VM.

Asset audit at branch start: `client/godot/assets` is 211 MiB. The largest files are the two UI fonts (24.5 MiB and 16.4 MiB) and character GLBs (approximately 4.1–5.4 MiB each). Texture importer defaults already enable VRAM compression and mipmaps; no unsafe bulk recompression was applied to authored/UI textures.

## Verification

Run from the repository root:

```bash
~/workspace/tools/godot/godot --headless --path client/godot --import
xvfb-run -a ~/workspace/tools/godot/godot --path client/godot --audio-driver Dummy --rendering-method gl_compatibility --script res://tests/preload_entry_verify.gd
xvfb-run -a ~/workspace/tools/godot/godot --path client/godot --audio-driver Dummy --rendering-method gl_compatibility --script res://tests/hud_mobile_verify.gd
xvfb-run -a ~/workspace/tools/godot/godot --path client/godot --audio-driver Dummy --rendering-method gl_compatibility --script res://tests/scene_polish_verify.gd
```

`preload_entry_verify` retains its existing known root-cause failure when the software-rendered first-draw total exceeds one second; its cache/collision assertions remain the meaningful preload checks. The final report must include the actual command output from the target VM rather than presenting the old CPU/software-renderer numbers as a new benchmark.
