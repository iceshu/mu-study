# 动作流畅度路线图

本文件写给在服务器上执行任务的 AI。请按顺序逐项完成。每完成一项就勾选 `[x]`，并在该项下补一行"结果"，写明改了哪些文件、跑了哪些测试。

通用约定（命令、不能改坏的测试、代码风格）见 `docs/ROADMAP.md` 第 0 节，这里不再重复。

## 0. 已查明的原因

以下数据都在本机测量过。测量工具是 `tools/anim_profile.py`，它只用 Python 标准库，统计每个动画片段里手臂、肩、脊柱骨骼每 0.25 秒的转动量，并给出动作最集中的时间段。

```sh
python3 tools/anim_profile.py client/godot/assets/models/characters/warrior.glb
```

| 模型 | 片段 | 总长 | 动作集中区间（10%–90% 转动量） | 动作峰值 |
|---|---|---|---|---|
| `warrior.glb` | SwordSlash | 6.58 s | 1.25–4.75 s | 2.00 s |
| `elf.glb` | Shoot_OneHanded | 9.04 s | 0.50–6.50 s | 0.75 s |
| `mage.glb` | SwordSlash | 1.04 s | 0.00–1.00 s | 0.25 s |
| `warrior.glb` / `elf.glb` | idle | 15.33 s | 4.50–14.50 s，前 4.5 s 几乎不动 | — |
| `warrior.glb` / `elf.glb` | walk | 2.33 s 一个循环 | — | — |
| `mage.glb` | Run | 0.88 s 一个循环 | — | — |

`warrior.glb` 和 `mu_gen/mu_warrior.glb`、`elf.glb` 和 `mu_gen/mu_mage.glb` 的片段名和片段长度完全一致（骨骼是否相同没有核对），看起来是同一套动作。`mage.glb` 是另一套更短的动作，片段长度在 0.5–2.5 s 之间。

### 原因 1：剑士和妖精的攻击动作只播了开头，看不到真正的挥砍
- `entity_view.gd` 的 `play_attack_towards()` 每次都从片段开头播放。上一次修卡死时，出招锁被限制在 1 秒以内（`MAX_SWING_LOCK`），锁结束后 `_process` 会切回 idle。
- 实测（探针脚本按 0.65 s 的普攻节奏驱动 6.58 s 的 SwordSlash）：4 秒里片段播放位置最远只到 **0.99 s**。剑士的挥砍峰值在 2.0 s，所以玩家只看到一段缓慢的准备动作，看不到砍下去的那一下。
- 修卡死之前，片段能播完，但移动会被锁 4–6 秒。根本问题是这两个片段太长，不能在 0.65 s 的普攻节奏里完整播放。

### 原因 2：idle 片段前 4.5 秒几乎不动
- 每次停下或出招结束都会重新从头播放 idle。剑士和妖精的 idle 前 4.5 s 转动量接近 0，所以角色在战斗间隙看起来像僵住了。

### 原因 3：走路动画和移动速度不匹配
- 移动速度是 8 格/秒（`config.gd` 的 `MOVE_SPEED`）。剑士和妖精的 walk 一个循环 2.33 s，角色走 18 格才迈完一轮腿，看起来像在滑。
- 代码里没有任何地方设置 `AnimationPlayer.speed_scale`，也没有按移动速度调节播放速度。

### 原因 4：怪物和其他玩家不播攻击动作
- 全工程只有两处调用 `play_attack_towards()`：`map_world.gd` 的 `_perform_mu_attack()`（只用于自己）和 `player_controller.gd` 的技能施法（只用于自己）。
- 收到服务端伤害包时（`map_world.gd` 的 `_on_damage()`），只给被打的一方播受击，攻击方不动。所以怪物打你时只见你掉血，怪物本身不挥手。

### 原因 5：受击会打断自己的攻击动作
- `entity_view.gd` 的 `_play_hit_reaction()` 在 0.45 s 后调用 `_play_idle()`，只判断了 `_moving`，没判断是否正在出招。自己出招时被怪打中，攻击动作会被 idle 顶掉。

### 原因 6：所有切换都用 0.18 秒混合
- `_play_clip()` 固定 `_anim.play(clip, 0.18)`。攻击的起手被混合吃掉 0.18 s，出手显得软。
- 同一个片段正在播放时 `_play_clip()` 直接返回，所以连续普攻不会重新起手（目前靠中间插 idle 才重新开始）。

### 原因 7：顿帧会叠加（较轻）
- `_on_damage()` 里每个由自己造成的伤害包都调用 `GameFeel.landed()`，它把 `Engine.time_scale` 设为 0，持续 60–90 ms。一次 AOE 打中多个目标会收到多个伤害包，每个包都会重新开始顿帧，画面会连续停顿。

### 原因 8：其他实体的移动按格子减速（推断，未实测）
- `entity_view.gd` 的 `_process()` 对网络实体用指数插值靠近目标格（速率为 `_net_speed`，即 8）。按这个速率，0.125 s（一格的时间）后还剩 37% 的距离没走完，下一个格子包到达时再重新起步。这样画面上会是一格一格地"冲一下、慢下来"。需要实测确认。

---

## P0：攻击动作

### [x] A1. 攻击只播放挥砍那一段，并压缩到出招时长内
- **结果**：Godot 4.2.2 无 `play_section`（`has_method`=false），改用 `stop`+`play`+`seek(from)`+`speed_scale=(to-from)/duration`，并在 `_process` 钳到 `to`。改动 `class_visuals.json` / `class_visuals.gd` / `entity_view.gd`，新增 `tests/attack_clip_verify.gd`。剑士区间取 1.25–2.75（峰值落在 50%，接受与伤害帧 60% 的偏差）。测试：`attack_clip_verify`、`swing_lock_verify`、`game_feel_verify`、`game_feel_batch2_verify` 均通过。
- **要做**：
  1. 在 `client/godot/assets/class_visuals.json` 每个职业里新增 `attack` 配置，写明片段名、截取区间和目标时长，例如：
     ```json
     "attack": {"clip": "SwordSlash", "from": 1.25, "to": 2.75, "duration": 0.6}
     ```
     区间先用上表的数据，再在编辑器里目视调整，让伤害帧（总时长的 60% 处，`DAMAGE_FRAME_FRACTION`）对上挥砍峰值。
     - 剑士：峰值 2.0 s，区间约 1.25–2.75 s，峰值落在 50%。可以调成 1.10–2.35 s，让峰值落在 72% 附近，或者接受偏差。
     - 妖精：峰值 0.75 s，区间约 0.25–1.25 s。
     - 魔法师：整段 1.04 s 都可用，`from` 0、`to` 1.04。
     - 没有配置的模型保持现在的行为。
  2. `ClassVisuals` 增加读取 `attack` 的函数，没有配置时返回空字典，沿用现有的 `default` 回退写法。
  3. `entity_view.gd` 的 `play_attack_towards()`：
     - 有配置时用 `AnimationPlayer.play_section(clip, from, to, 0.05)`（Godot 4.3 及以上才有），并设置 `speed_scale = (to - from) / duration`。
     - `_attack_duration = duration`，仍然不超过 `MAX_SWING_LOCK`。
     - 每次调用都要重新起手：先 `stop()` 或用 `seek(from, true)`，不能被 `_play_clip()` 的"同片段直接返回"拦住。
  4. 切到其他片段（idle、walk、受击、死亡）时把 `speed_scale` 恢复成 1（如果实现了 A3，就恢复成 A3 计算的值）。
- **验收**：
  - 新增 `tests/attack_clip_verify.gd`：用 6.58 s 的假 SwordSlash 片段，以 0.65 s 的节奏连续出招 3 次，断言每次播放位置都从 `from` 开始、到 `to` 附近结束，并且每次都重新起手。
  - `swing_lock_verify`、`game_feel_verify`、`game_feel_batch2_verify` 仍然通过。

### [x] A2. 攻击起手不用 0.18 秒混合
- **结果**：`_play_clip(prefer, loop, blend=0.18, restart=false)`；攻击（含 `_try_play_attack_section` 与 legacy 候选）走 `blend=0.05` + `restart`，受击 `0.08`，死亡/idle/walk 默认 `0.18`。改动 `entity_view.gd`、`tests/attack_clip_verify.gd`（补 A2 第一帧断言注释）。测试：`attack_clip_verify` PASS、`swing_lock_verify` PASS、`game_feel_verify` failures=0、`game_feel_batch2_verify` failures=0。
- **要做**：`_play_clip()` 增加一个混合时间参数，默认 0.18。攻击用 0.05，受击用 0.08，死亡、idle、walk 保持 0.18。
- **验收**：A1 的测试里断言出招后第一帧 `current_animation` 已经是攻击片段。

### [x] A3. 受击不打断自己的攻击
- **结果**：`_play_hit_reaction()` 在 `_attack_remaining > 0` 时跳过受击片段（仍闪白 + CombatEffect）；0.45 s 回调同时守卫 `_attack_remaining > 0` 与 `_moving`，避免把攻击顶成 idle。改动 `entity_view.gd`，新增 `tests/hit_during_attack_verify.gd`。测试：`hit_during_attack_verify` PASS；`attack_clip_verify` / `swing_lock_verify` / `game_feel_verify` / `game_feel_batch2_verify` 回归 PASS。
- **要做**：在 `entity_view.gd` 的 `_play_hit_reaction()` 里：
  - 正在出招时（`_attack_remaining > 0`）只闪白、出飘字和特效，不播受击片段。
  - 0.45 s 后的回调里，如果 `_attack_remaining > 0` 或 `_moving`，就不切回 idle。
- **验收**：测试中先出招，再调用 `apply_server_damage()`，断言 0.5 s 内攻击片段没有被换成 idle。

---

## P1：怪物和其他玩家的动作

### [x] B1. 攻击方也播攻击动作
- **结果**：`map_world.gd` `_on_damage()` 开头对非己方、在 `_entities`、非死亡、且 `_attack_remaining <= 0` 的攻击者调用 `play_attack_towards`（打自己用 `_me.position`）。AOE 多包靠 `_attack_remaining` 守卫（并与 A1 legacy 同片段早退一致）。`tools/anim_profile.py` + 候选名/`_pick_clip` 模糊匹配检查：怪物侧仅 `mu_gen/mu_raklion_mammoth.glb` 无候选命中（区域表有 `attackClip: "charges forward"` 可走 spec）。改动 `map_world.gd`、新增 `tests/attacker_anim_verify.gd`。测试：`attacker_anim_verify` ATTACKER_ANIM failures=0；回归 `attack_clip_verify` / `hit_during_attack_verify` / `swing_lock_verify` / `game_feel_verify` / `game_feel_batch2_verify` 均 PASS。
- **要做**：
  1. 在 `map_world.gd` 的 `_on_damage()` 开头读取 `attackerId`。如果攻击方不是自己、在 `_entities` 里、没在播死亡，就调用 `attacker.play_attack_towards(target.position)`。被打的是自己时，目标位置用 `_me.position`。
  2. 怪物模型的攻击片段名不统一，`play_attack_towards()` 已经有一串候选名（SwordSlash、Punch、Bite_Front、Attack……）。先运行 `tools/anim_profile.py` 检查 `assets/models/characters/` 下所有怪物模型，把找不到攻击片段的模型列进结果。
  3. AOE 会对同一个攻击者发多个伤害包，同一个攻击者在 `_attack_remaining > 0` 时不要重新起手。
- **验收**：测试中构造一个怪物攻击自己的伤害包，断言怪物的 `current_animation` 变成攻击片段。

---

## P1：待机和走路

### [x] C1. idle 不从静止段开始
- **结果**：`anim_profile.py` 实测 warrior/elf `idle` active `4.50–14.50s`（前 4.5s 静止）；mage `Idle` active `0.00–4.17s`（无需跳过）。Godot 4.2.2 无 `play_section`，改用 `_play_idle()` 后 `seek(from)` + `_process` 在 LOOP 回到 0 时再 `seek(from)`。改动 `class_visuals.json`（knight/elf/blade_master/high_elf/default `idle.from=4.5`，mage/grand_master `idle: {}`）、`class_visuals.gd`（`idle()`）、`entity_view.gd`，新增 `tests/idle_from_verify.gd`。测试：`idle_from_verify` PASS；回归 `attack_clip_verify` / `hit_during_attack_verify` / `swing_lock_verify` / `game_feel_verify` / `game_feel_batch2_verify` PASS。
- **要做**：
  - 在 `class_visuals.json` 加 `idle: {"from": 4.5}` 这类配置。`_play_idle()` 播放后立刻 `seek(from)`，循环时也从这里开始（可以用 `play_section(clip, from, -1)`）。
  - 先用 `tools/anim_profile.py` 确认每个模型 idle 的起始点，魔法师的 idle 不需要处理。
- **验收**：测试断言调用 `_play_idle()` 后播放位置不小于配置的 `from`。

### [x] C2. 走路动画按移动速度调节播放速度
- **结果**：`walkStride` 按 GLB 原速步幅×模型缩放估计（剑士/default/blade_master `3.7`，妖精/high_elf `3.8`，法师/grand_master `3.2`；hip/foot 行程×2.4）。`_play_walk()` 设 `speed_scale = clamp(MOVE_SPEED * length / walkStride, 0.5, 3.0)`；`_play_clip` 仍先恢复 1.0，攻击 section 再设自己的 scale，交互不乱。剑士/妖精 walk 2.33s → 公式≈5.0 被钳到 **3.0**（仍约 6.2 格/循环，相对作者步幅 ~3.7 仍 ~1.7× 打滑）→ **需要重做走路动作**，未再硬抬数字。法师走 `Run` 0.88s → scale≈2.19，与 stride 对齐。截图序列：`~/workspace/verification/anim-walk/`（knight/mage 各 8 帧；elf.glb 无 `.import` 跳过，同 Mixamo 2.33s walk 以 knight 为准）。改动：`class_visuals.json` / `class_visuals.gd` / `entity_view.gd`，新增 `tests/walk_speed_verify.gd`、`tests/walk_speed_screenshots.gd`，`idle_from_verify` 同步 C2 期望。测试：`walk_speed_verify` PASS；回归 `idle_from_verify` / `attack_clip_verify` / `hit_during_attack_verify` / `swing_lock_verify` / `game_feel_verify` / `game_feel_batch2_verify` 均 PASS。
- **要做**：
  1. 在 `class_visuals.json` 每个模型加 `walkStride`：一个 walk 循环在原速下走过的格数。先估计，再在编辑器里看脚是否打滑并调整。
  2. `_play_walk()` 设置 `speed_scale = MOVE_SPEED * 循环时长 / walkStride`，并限制在 0.5–3.0 之间。
  3. 剑士和妖精的 walk 现在 2.33 s 一个循环，大概需要 2 倍以上的播放速度。如果加速后看起来仍不对，在结果里注明需要重做走路动作。
- **验收**：测试断言走路时 `speed_scale` 等于公式计算值；在编辑器里录一段走路视频，写进结果。

---

## P2：打击感细节

### [x] D1. 一次出招只顿帧一次
- **结果**：`map_world.gd` `_on_damage()` 对己方伤害按 `skillId` 做 100ms 去重（`FEEL_LAND_DEDUP_MS`）：同技能窗口内只 `GameFeel.landed()` 一次，后续包仍 `apply_server_damage` + `play_combat_sfx("impact")`；卓越一击若档位更高则 `GameFeel.upgrade_landed()` 补 trauma 差、不二次 `hit_stop`。不同 `skillId` 互不压制；窗口外同技能正常再顿帧。`GameFeel.hit_stop_calls` 供测试计数。新增 `tests/hit_stop_dedup_verify.gd`。测试：`hit_stop_dedup_verify` PASS；回归 `attack_clip_verify` / `hit_during_attack_verify` / `swing_lock_verify` / `game_feel_verify` / `game_feel_batch2_verify` / `combat_effects_verify` 均 PASS。
- **要做**：在 `map_world.gd` 的 `_on_damage()` 里，同一个 `skillId` 在 100 ms 内只调用一次 `GameFeel.landed()`；其他伤害包只出飘字和音效。卓越一击可以升级本次顿帧的档位，但不额外再停一次。
- **验收**：测试中连续发 3 个同技能伤害包，断言 `Engine.time_scale` 只被置 0 一次（可以统计 `GameFeel.hit_stop` 的调用次数）。

### [x] D2. 其他实体的移动改成匀速
- **结果**：探针确认原因 8——指数插值下每格呈"冲一下再减速"锯齿（改前 mid-chase `fluct=(max-min)/mean=208.7%`，mean=5.67、min=0.22、max=12.06）。`entity_view.gd` `_process` 改为匀速：每帧最多走 `_net_speed * TILE * delta`，落后超过 2 格时 `step = max(step, dist - 2*TILE)` 追上。改后 mid-chase `fluct=0.0%`、mean=min=max=8.0。新增 `tests/net_move_speed_probe.gd` + `net_move_speed_recorder.gd`。回归：`attack_clip_verify` / `hit_during_attack_verify` / `swing_lock_verify` / `game_feel_verify` / `game_feel_batch2_verify` / `combat_effects_verify.tscn` 均 PASS。
- **要做**：
  1. 先实测：写探针脚本按 0.125 s 一格给远端实体发 `apply_network_tile()`，记录每帧位移，确认是否存在"一格一冲"的速度波动。
  2. 如果确认存在，把 `_process()` 里的指数插值改成匀速移动：每帧最多走 `MOVE_SPEED * delta`，并且落后超过 2 格时加速追上。
- **验收**：探针记录的每帧速度波动小于 20%。改前和改后的数据都写进结果。

---

## 收尾

### [x] 回归
- 运行 `attack_clip_verify`、`swing_lock_verify`、`game_feel_verify`、`game_feel_batch2_verify`、`combat_effects_verify`、`dash_verify`、`playable_smoke`。
- **结果**：7 项均 PASS（先 `--editor --import`）。`dash_verify` 跳过剑士空技能槽（catalog 仅 2 技能）；`playable_smoke` 对离线占位 busy-flush 视觉构建并保留无类型 EntityView（`--script` 下 typed 会先于 GameApp 编译）。截图：`~/workspace/verification/anim-attack/`（knight/elf 各 5 帧）。

### [x] 汇报
用中文写进 `docs/ANIMATION_REPORT.md`：每一项改前和改后的表现、改了哪些文件、测试结果。最好附上剑士和妖精连续普攻、走路的录屏或截图序列。
- **结果**：已写 `docs/ANIMATION_REPORT.md`（含 A1 play_section/伤害帧偏差、C2 打滑、D2 波动数据、B1 猛犸/骷髅注意点、回归表、待 Mac 验证项）。
