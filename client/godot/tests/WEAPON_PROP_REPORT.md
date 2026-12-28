# Weapon prop follow-up

Changed only `scripts/game/weapon_prop.gd`; added `tests/weapon_pose_verify.gd` and this report. Existing batch edits left alone. No commit/push/merge.

## Geometry-child transform (relative to RightHand BoneAttachment3D)

| | Old | New |
|---|---|---|
| Position | (0, 0, 0) | (0.008, 0.065, 0.012) |
| Rotation degrees | (0, 0, 0) | (210, 0, 0) |
| Uniform scale | 1 | 0.42 |

The attachment itself remains skeleton-driven. The warrior's model scale is 2.4, so the old 0.65-unit blade was 1.56m long. New blade length is 0.6552m. Idle RightHand +Y points mostly downward; the rotation reverses the blade and tilts it outboard. The grip is shifted 0.160m from the wrist toward the finger/palm region. One static transform is used for idle and SwordSlash; no world-space or animation-dependent correction.

## Evidence

Output directory: `/home/hatch/workspace/verification/bag-equip/`.

- Sword: `weapon_1280x720.png`, `weapon_844x390.png` overwritten.
- Axe/staff/bow: `weapon_{axe,staff,bow}_{1280x720,844x390}.png`.
- SwordSlash: `weapon_attack_{000,025,050,075,100}.png`.
- Geometry checks: idle lowest AABB corner sword/axe 1.017m, staff 0.939m, bow 0.711m above y=0. Entire sword attack sampled at 101 times: no ground contact; fixed wrist-to-grip distance throughout.

These checks establish ground clearance and rigid attachment, NOT visual palm contact or absence of torso clipping. The assistant's image reader reports that the current model cannot view images; therefore visual acceptance remains outstanding. Do not describe this as visually signed off without reviewing the screenshots.

## Validation

Godot 4.2.2 import: zero ERROR/SCRIPT ERROR entries (`import-weapon-fix.log`).

Rendered under xvfb with GL compatibility and `--audio-driver Dummy`:

- bag_equip_verify: exit 0, 0 failures
- hud_mobile_verify: exit 0, 0 failures
- npc_dialog_verify: exit 0, 0 failures
- shop_verify: exit 0, 0 failures
- weapon_pose_verify: exit 0, 0 failures

All five final logs contain no ERROR/FAIL entries. Earlier runs without Dummy audio reported the VM's missing ALSA device; final runs eliminate that unrelated diagnostic.
