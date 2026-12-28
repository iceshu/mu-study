# Walk / transition regression

Run with Godot 4.2.2 after `--headless --editor --import`:

- `--headless --script res://tests/walk_cycle_verify.gd`
- `--headless --script res://tests/transition_verify.gd`
- Under Xvfb + `--rendering-method gl_compatibility`: scripts `hok_camera_verify.gd`, `npc_dialog_verify.gd`, `hud_mobile_verify.gd`, scene `calmness_verify.tscn`.

Resume verification artifacts: `/home/hatch/workspace/verification/walk-stutter/`.
`transition_timing.log` contains both the original interrupted run and a fresh paired baseline/fixed measurement from the resume. Baseline used HEAD's synchronous `game_app.gd`, with identical imported assets and timing instrumentation. Full verbose logs include per-entity setup timings. Headless first-frame timings mean process-frame barriers, **not** GPU-rendered frames.

Final paired measurements (milliseconds):

| Map | Before total | After total incl. fade | Before ready | After ready |
| --- | ---: | ---: | ---: | ---: |
| Lorencia first | 7281.161 | 7386.202 | 6201.318 | 1670.885 |
| Devias | 3576.744 | 5514.896 | 2808.119 | 1721.040 |
| Lorencia return | 5418.340 | 9981.041 | 4714.887 | 1312.069 |

This reduces synchronous world setup, **not consistently total loading latency**. The loader prefetches common entity classes plus map-specific rigs, yielding between threaded requests and painting the overlay before construction. Instantiation, scene-tree mutation, animation duplication and shader compilation still occur on the main/render threads behind blackout. Real Mac/Metal transition smoothness and walking feel require device verification. Known headless dummy-renderer `mesh_get_surface_count` null errors occur in baseline too; final import has zero errors.

Animation libraries intentionally remain per-instance: `_play_clip()` writes `Animation.loop_mode` at playback time, so sharing neutralized libraries cannot currently be proven mutation-safe.

`assets/transition_resources.gd` uses explicit exported resource paths rather than directory scanning (exported GLBs can be remapped). Update it when adding region rigs or map props. No export preset changes are needed for this GDScript resource.
