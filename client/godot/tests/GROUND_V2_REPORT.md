# Ground v2 visibility pass

Baseline: `40241df`; branch `wt/ground-v2`. Offline/client-only.

## Changed files
- `scripts/game/ground_details.gd`: larger/wider grass and flowers; three pink/gold blooms per flower instance; teal frost grass, blue snow hummocks and saturated blue crystals. Devias sample spacing 1.9 → 1.55. Raklion crystal share 20% → 75%, without increasing total instances. Crystal bases widened rather than adding tall spikes.
- `tests/GROUND_V2_REPORT.md`: this report.

All geometry remains opaque, shadow-free, chunked MultiMesh, without collision or Props membership. Existing placement exclusions unchanged. Maximum height <0.9m and footprint radius <0.8m. No camera, pathfinding, server, U2-dark or export preset changes.

## Validation / evidence
Evidence directory: `/home/hatch/workspace/ground-v2-evidence/`

- A1: final `godot --headless --path client/godot --editor --import`: exit 0, zero ERROR/SCRIPT ERROR. Existing headless cursor and Blender-path warnings remain. Initial fresh-cache import had global-class discovery errors; rerun after cache creation is clean.
- A2 capture: `CAMERA_GROUND_OUTPUT=/home/hatch/workspace/ground-v2-evidence xvfb-run -a godot --path client/godot --audio-driver Dummy --rendering-method gl_compatibility --resolution 1280x720 res://tests/camera_ground_verify.tscn`
- Produced `lorencia.png`, `devias.png`, `raklion.png`, `report.json`, `render.log`, `import.log`.
- All three test passes: GroundDetails structure/no collision children, HUD, movement axes, zoom and orbit assertions. Camera captured at distance 16, pitch 38, FOV 30; yaw code unchanged.

| Map | Instances v1 → v2 | v2 batches |
| --- | --- | --- |
| Lorencia | 2801 → 2801 | 123 |
| Devias | 202 → 301 | 47 |
| Raklion | 650 → 650 | 50 |

`git diff --check` passes. Render has no ERROR/SCRIPT ERROR; Compatibility backend reports expected unsupported SSAO/glow and VSync warnings. Colour contrast uses albedo, not glow, so does not depend on bloom support.

## Pending / not claimed
- PNGs generated successfully, but this execution model cannot view image content. **A2 visual approval (recognisability, character occlusion) remains pending Muse/user review**, not asserted from instance counts.
- No Mac gameplay/click-through check or quantitative frame-time benchmark. Batch counts remain small; extra triangles are confined mainly to flower corollas. Performance still needs actual-device verification.
- No web export, deployment, production connection or push. No `.import` files staged.
- Final visual acceptance belongs to the user's Mac test.
