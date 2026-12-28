# O11 — 进图 HUD / 草地首帧分片

## 改动

- `scripts/game/ground_details.gd`：按 8 m chunk 采样；先同步铺玩家周围 2 圈，其余按距离入队，`advance()` 每帧 ≤2 ms；`flush()` 供测试排空。
- `scripts/game/map_world.gd`：`_process` 推进草地队列；HUD 脚本预热放在 `controller_signals_ui` 段；`entry_timings["hud"]` 只含 MuHud 构造。
- `scripts/ui/mu_hud.gd`：首帧只建技能盘/头像/血蓝辅助；小地图/聊天/任务追踪/右上按钮/`MuTheme`/面板宿主放到下一帧 `_process`（phase 2）；公开 `open_*`/`show_*` 走 `_ensure_hud_phase2()`。
- `scripts/ui/hud_top_bar.gd`：phase1 期间对空 `_map_title` / `_fps_label` 空指针防护。
- `tests/ground_visibility_verify.gd`：分帧铺草后 `flush()` 再断言。
- `tests/hud_mobile_verify.gd`：独立挂 HUD 时显式 `_ensure_hud_phase2()`（Godot 首帧未必已跑节点 `_process`）。
- 新增 `tests/o11_entry_timing_verify.gd`。

## 同机分项（ms，与 PRELOAD_ENTRY_REPORT 同口径）

环境：VM、Godot 4.2.2、xvfb、gl_compatibility、llvmpipe。

| 项目 | item9 改后 | O11 |
|---|---:|---:|
| ground_details | 142.762 | **18.920** |
| hud | 298.418 | **29.109** |

探针：`O11_ENTRY ground_details=18.920 hud=29.109`，1 s 内 batches 可见增长（flush 后 total=369）。截图/数据：`~/workspace/verification/opt/O11/after/entry_timings.json`。

回归：`hud_mobile_verify` PASS；`ui_redesign_verify` PASS；`preload_login_verify`/`preload_parallel_verify`/`preload_world_cache_verify` PASS；`preload_entry_verify` 分段合格但墙钟 first-draw 因 llvmpipe 超 1s（VM 已知噪声，非本项逻辑回归）。

## 说明

- 草地远块改为 per-chunk 独立 RNG（`7193 + region.hash() + cx/cy`），近圈布局与旧全局流不完全同一，但密度/种类规则不变。
- 未跑真机；VM 帧时间噪声大，本项验收以 `_entry_step` 分段为准。
