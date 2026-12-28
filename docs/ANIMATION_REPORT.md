# 动画路线图汇报（A1–D2 + 收尾回归）

**模型**：`kiki / claude-opus-5.5`（Cursor 路由）。全程未用 GPT；middle 已弃用（401）。
**分支**：`wt/anim-roadmap` @ tip `e6e148e`（D2）+ 本汇报相关回归修补提交。
**基线**：`origin/main = 70d3940`，merge-base 一致，**无需 rebase**。未 push / 未 merge / 未部署。

---

## A1 — 攻击只播放挥砍段并压到出招时长

| | 改前 | 改后 |
|---|---|---|
| 表现 | 整段 `SwordSlash` 等长片段，收招拖沓 | 只播截取区间，压到约 0.6s |
| API | 路线图写 `play_section` | Godot **4.2.2 无** `play_section`（`has_method` = false）→ 手动 `stop` + `play` + `seek(from)` + `speed_scale=(to-from)/duration`，`_process` 钳到 `to` |

**区间与伤害帧**：

| 职业 | clip | from–to | duration | 备注 |
|---|---|---|---|---|
| 剑士 / blade_master / default | SwordSlash | 1.25–2.75 | 0.6 | 峰值 2.0s 落在区间 **50%**，伤害帧约定 **60%**，偏差已接受，待 Mac 目视微调 |
| 妖精 / high_elf | Shoot_OneHanded | 0.25–1.25 | 0.6 | 峰值居中 |
| 法师 / grand_master | SwordSlash | 0–1.04 | 0.6 | 整段可用 |

**改动文件**：`class_visuals.json`、`class_visuals.gd`、`entity_view.gd`、`tests/attack_clip_verify.gd`。

---

## A2 — 攻击起手缩短混合

| 改前 | 改后 |
|---|---|
| 一律 `blend=0.18`，起手发糊 | 攻击 0.05、受击 0.08、默认走路仍 0.18 |

**改动**：`entity_view.gd` `_play_clip(blend, restart)`。

---

## A3 — 受击不打断自己的攻击

| 改前 | 改后 |
|---|---|
| 挨打会切受击片段，自己的挥砍被顶掉 | `_attack_remaining > 0` 时跳过受击片段（仍闪白 + CombatEffect） |

**改动**：`entity_view.gd`，`tests/hit_during_attack_verify.gd`。

---

## B1 — 攻击方也播攻击动作

| 改前 | 改后 |
|---|---|
| 只有受击方有反馈，远程怪“静默出伤” | `_on_damage` 对非己方攻击者 `play_attack_towards`；AOE 多包不重起手 |

**候选命中注意**：

- `mu_raklion_mammoth`：候选名无命中，靠区域表 `attackClip: "charges forward"` 模糊匹配。
- `skeleton.glb` → `Skeleton_Attack` 可模糊命中；片段长度 **0.9333s**（O8 复核：旧 0.00s 是 `anim_profile` 骨名过滤误报，非空轨）。

**改动**：`map_world.gd`，`tests/attacker_anim_verify.gd`。

---

## C1 — idle 跳过静止片头

| 改前 | 改后 |
|---|---|
| warrior/elf idle 前 4.5s 几乎静止 | `idle.from=4.5`，LOOP 回到 0 时再 `seek(from)` |

法师 Idle 全程有动作，不处理。

---

## C2 — 走路 speed_scale 对齐移速

| 职业 | walkStride | 公式 scale | 结论 |
|---|---|---|---|
| 剑士 / 妖精 | 3.7 / 3.8 | 触顶 **3.0** | 循环仍约 6.2 格 vs 步幅 ~3.7 → **约 1.7× 残留打滑，需重做走路动作** |
| 法师 | 3.2（Run） | ≈2.20 | **对齐良好** |

截图：`~/workspace/verification/anim-walk/`（knight/mage 各 8 帧）。

---

## D1 — 一次出招只顿帧一次

| 改前 | 改后 |
|---|---|
| AOE 多包多次 `GameFeel.landed()` / hit_stop | 同 `skillId` 100ms 内只顿帧一次；更高档卓越走 `upgrade_landed` 补 trauma |

---

## D2 — 远程实体匀速移动

| 指标 | 改前（指数插值） | 改后（匀速） |
|---|---|---|
| mid-chase fluct `(max-min)/mean` | **~208.7%**（约 204–209%） | **0.0%** |
| mean / min / max | 5.67 / 0.22 / 12.06 | 8.0 / 8.0 / 8.0 |

**改动**：`entity_view.gd` `_process`；探针 `net_move_speed_probe.gd` / `net_move_speed_recorder.gd`。
提交：`e6e148e`。

---

## 攻击截图序列

目录：`~/workspace/verification/anim-attack/`
脚本：`client/godot/tests/attack_clip_screenshots.gd`（对照 `walk_speed_screenshots.gd`，可跑）。

| 文件 | 含义 |
|---|---|
| `knight_attack_00.png` … `04.png` | 剑士 SwordSlash 区间 1.25→2.75，5 帧；**02 = 峰值 phase 0.50 / t=2.000** |
| `elf_attack_00.png` … `04.png` | 妖精 Shoot_OneHanded 0.25→1.25；**02 = 峰值 t=0.750** |

本轮 `ATTACK_CLIP_SHOTS PASS`。峰值帧已落盘；VM 观感不能代替 Mac，待用户仲裁。

---

## 全量回归（tip `e6e148e` + 回归修补）

先 `--headless --editor --import`，再 `xvfb-run -a godot --path client/godot --audio-driver Dummy --rendering-method gl_compatibility`。

| # | 测试 | 结果 | 备注 |
|---|---|---|---|
| 1 | `attack_clip_verify` | **PASS** | |
| 2 | `swing_lock_verify` | **PASS** | |
| 3 | `game_feel_verify` | **PASS** failures=0 | VM 高负载时短定时断言可能抖，待 Mac 仲裁 |
| 4 | `game_feel_batch2_verify` | **PASS** failures=0 | |
| 5 | `combat_effects_verify` (.tscn) | **PASS** | 退出有 GLES shader/RID 泄漏噪音 |
| 6 | `dash_verify` | **PASS** failures=0 | 初跑 slot 3/4 FAIL：剑士仅 2 技能，空槽早退；测试跳过 `skill_id==0`（对齐 HUD/控制器） |
| 7 | `playable_smoke` | **PASS** | 初跑 HpBar：离线占位分帧构建 + llvmpipe 慢帧；对 201 busy-flush；保留无类型 EntityView（typed 会在 `--script` 下先于 GameApp 编译） |

---

## 待用户验证 / 未完成

- Mac 真机看挥砍、走路打滑、翅膀等外观。
- 剑士峰值 50% vs 伤害帧 60% 的目视微调。
- 剑士/妖精走路动作重做（C2 算术结论）。
- `game_feel_verify` 短定时在 VM 上的抖动，以 Mac 为准。
- 骷髅 `Skeleton_Attack` 长度 0.00s 疑点 → **已关闭（O8）**：实测 0.9333s。
- 本分支未 push / 未 merge。
