# O14 — 怪物模型出现顺序按距离

## 改动

- `scripts/game/map_world.gd`：`_visual_queue_pick_index()` 每帧优先推进距玩家 ≤40 m 的最近实体；仅当近距队列为空时才推进远处。`_process_visual_queue` 每帧仍只走一步（预算不变）。
- 新增 `tests/o14_visual_order_verify.gd`：先排空离线占位队列，再先远后近生成 20 只怪，记录 `visuals_ready` 时刻。

## 实测（VM headless）

| 指标 | 值 |
|---|---:|
| near 5 最晚 ready | 25 ms |
| far 最早 ready | 53 ms |
| near 全部 | 5–49 ms |
| far 全部 | 53–94 ms |

断言：`near5_max <= far_min` PASS。数据：`~/workspace/verification/opt/O14/after/visual_order.json`。

## 回归

- `aoi_frame_verify` EXIT 0（含 despawn during staged construction PASS）
- `playable_smoke` PASS
- 未跑真机
