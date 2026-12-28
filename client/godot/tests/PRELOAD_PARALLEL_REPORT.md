# Item 8 — 登录前后台预加载与四路并行

实际模型：`sub2api-gpt61 / gpt-6.1-sol`（PI_PROVIDER / PI_MODEL）。

## 实现

- `scripts/game/static_game_data.gd`：保留原有 JSON 原子发布与重试逻辑；新增最多 4 个 `load_threaded_request` 的共享队列、进度、错误记录和强引用缓存。登录时读取 `user://last_world.cfg`，无记录默认 lorencia。只保留 common + 当前一张地图 + map.tscn，切图丢弃旧地图队列及缓存；不可取消的旧请求仍占原四个槽，完成后丢弃。加载返回 null 也作为错误处理。
- `scripts/ui/login_ui.gd`：登录页出现即后台预加载，新增独立地图资源进度条；按钮仍只受轻量 JSON 数据就绪条件约束，不等待地图模型。原 JSON 进度、错误和重试不变。
- `scripts/game/map_loading.gd`：使用同一个队列和缓存，已加载路径不重复请求；overlay 持有同一批资源强引用。加载成功后记录地图。
- `tests/preload_parallel_verify.gd`：沿用恢复前探针，增加 overlay 引用非空与共享缓存断言。
- `tests/preload_world_cache_verify.gd`：验证上次地图选择、队列中切图、四路上限、只留一张地图、重复请求零新增、未知地图回退。测试恢复原 user:// 偏好文件。

## 计时

同一 VM、Godot 4.2.2、xvfb、gl_compatibility、Dummy audio；独立进程各一次，不是清空操作系统页缓存后的磁盘冷启动，不能当作 Android 性能结论。

| 登录停留 | 改前 load_world | 改后 load_world | 降幅 |
| --- | ---: | ---: | ---: |
| dwell=0 | 5945 ms | 2620 ms | 55.9% |
| dwell=5 | 5347 ms | 206 ms | 96.1% |

原始日志位于 `~/workspace/mu-game-work/`：

```text
item8-before-0.log: PRELOAD_BENCH upgraded=false dwell_s=0.0 load_world_ms=5945 retained=59 requests_before=0 failures=0
item8-before-5.log: PRELOAD_BENCH upgraded=false dwell_s=5.0 load_world_ms=5347 retained=59 requests_before=0 failures=0
item8-after-0.log: PRELOAD_BENCH upgraded=true dwell_s=0.0 load_world_ms=2620 retained=77 requests_before=4 failures=0
item8-after-5.log: PRELOAD_BENCH upgraded=true dwell_s=5.0 load_world_ms=206 retained=77 requests_before=77 failures=0
```

**可比性限制：**改前探针仅 retained=59，而改后为完整 77（59 lorencia + 17 common + map.tscn）。原实现通过 `ResourceLoader.exists()` 跳过未正确导入的资源。加强非空断言后发现本地导入缓存中 18 个模型出现 `No loader found`，重跑 `--headless --import` 后完整加载通过。上表严格保留真实改前记录，没有改写原实现或伪造同等资源的基线；改善不完全可归因于并行度。原始基线日志有导入 UID 警告。改后 warm 206 ms 包含原有 140 ms 黑屏展示与帧等待，且前后请求数均为 77，确认零新增请求。

## 最终验证

| 测试 | 结果 | 日志 |
| --- | --- | --- |
| preload_parallel_verify dwell=0 | PASS，0 failures | item8-after-0.log |
| preload_parallel_verify dwell=5 | PASS，0 failures，暖加载零新增 | item8-after-5.log |
| preload_login_verify | PASS，0 failures | item8-preload_login_verify-final.log |
| game_feel_verify | PASS，0 failures | item8-game_feel_verify-final.log |
| game_feel_batch2_verify | PASS，0 failures | item8-game_feel_batch2_verify-final.log |
| preload_world_cache_verify | PASS，0 failures | item8-preload_world_cache_verify-final.log |
| combat_effects_verify.tscn | PASS，exit 0，截图与无残留特效断言通过 | item8-combat-effects-final.log |

`combat_effects_verify.gd` 继承 Node，不是 SceneTree；直接 `--script` 两次均报 `Identifier not found: GameApp`，使用仓库已有 `res://tests/combat_effects_verify.tscn` 正确执行，未修改测试。退出仍有现有 shader/RID/ObjectDB 回收警告。

所有命令使用 180 秒 timeout。恢复前配额写入探针成功。未新增 class_name；为修复资源导入缓存运行一次 headless import，`project.godot` 无 diff。未修改 export_presets.cfg、生产凭证、服务端或其他任务文件；未 commit / push / 部署。
