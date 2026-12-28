实际模型：`sub2api-gpt61 / gpt-6.1-sol`（本进程 PI_PROVIDER / PI_MODEL）。

# Item 9 — 进图准备前移（部分完成，1 秒整体验收未达标）

## 方法与结论

先只增加 `_ready` / `_load_map_data` 分项计时和独立探针，运行改前测量，再修改功能。环境为同一 VM、Godot 4.2.2、xvfb X11、gl_compatibility、Dummy audio；软件渲染，非移动设备性能结论。每个数据来自独立进程单次运行，OS 页缓存、驱动缓存及并行任务负载不受控，不能将全部变化归因于本项。

探针先等待 item 8 JSON 和资源队列完成，然后计时 `load_world`、PackedScene 实例化、add_child/_ready、首个 frame_post_draw，并额外记录第二帧成本。没有缩小进图总耗时口径以满足指标。

**结果：CPU 进图 1017.807 ms（load_world + instantiate + add_ready），含首次绘制 5984.656 ms，未满足 <1 秒。** 探针保留真实失败断言，exit 1，只有时限断言失败。已有七项回归通过。

## 最终改动

- `scripts/game/static_game_data.gd`：复用四路队列加入 `mu_hud.gd`，提前加载/编译脚本及依赖并保留强引用；没有另造资源队列。JSON 预加载时将墙矩形展开为碰撞字典，与 JSON 一起原子发布，失败重试不暴露半成品。
- `scripts/game/map_world.gd`：仅修改 `_ready` / `_load_map_data` 相关计时及缓存消费。碰撞字典复制后归当前世界独有；独立运行/离线未预加载时仍原样展开。保留线上出生点、离线出生点、地图选择、控制器和战斗逻辑。
- `tests/preload_entry_verify.gd`：新增真实进图/首帧计时、暖进图零新请求、碰撞数据等价及缓存隔离断言。
- 本报告和工作区外同内容报告。

未改 map_loading、manifest、登录 UI、HUD 实现、export_presets、凭证、生产环境；未 commit/push。期间看到并行任务对 `mu_hud.gd` / `game_feel_batch2_verify.gd` 的修改，未触碰或回退；最终 status 中已无这两文件的未提交差异。

## 改前 / 改后分项（ms）

改前原始日志：`~/workspace/mu-game-work/item9-before.log`。
最终日志：`~/workspace/mu-game-work/item9-final-preload_entry_verify.log`。

| 项目 | 改前 | 最终改后 |
|---|---:|---:|
| audio | 1.907 | 5.406 |
| map_data 合计 | 3.355 | 1.100 |
| └ JSON 缓存查表（子项，不重复求和） | 0.013 | 0.018 |
| └ 墙体展开 / 缓存复制（子项） | 3.307 | 1.046 |
| roots / sun | 0.055 | 0.054 |
| ground（构建 mesh/material + 墙视觉实例） | 44.410 | 34.840 |
| ground_skirt | 7.807 | 10.038 |
| sky_environment | 9.710 | 3.656 |
| env_props | 282.473 | 277.801 |
| glow | 4.654 | 1.964 |
| torches_particles | 23.502 | 0.665 |
| portals | 11.039 | 0.836 |
| player | 20.532 | 6.256 |
| offline_entities | 0.370 | 0.313 |
| armor | 8.287 | 4.765 |
| wall_markers | 88.728 | 56.773 |
| ground_details | 157.841 | 142.762 |
| controller / signals / UI | 0.197 | 0.175 |
| HUD（脚本冷加载及控件构建） | 568.433 | 298.418 |
| **load_world** | **98.377** | **122.266** |
| **PackedScene.instantiate** | **0.765** | **0.759** |
| **add_child / _ready** | **1285.405** | **894.782** |
| **first_render** | **8262.496** | **4966.849** |
| **进入总耗时（包含首绘）** | **9647.043** | **5984.656** |
| 第二帧（不计入进图） | 未测 | 3839.353 |

JSON 解析 item 8 已前移，本项不重复做；实际残留主要为实例化、HUD 控件构建、运行时材质创建和绘制。动态地面中心依赖线上到达位置，不能用上次地图的出生点提前固定。

## 材质预热实验（已撤销，不在最终代码中）

试验曾在共享队列排空后使用隔离 64×64 SubViewport，将各 PackedScene 中的 mesh/material 渲染一帧（不执行游戏脚本），逐资源让出主线程。结果首次 entry 6495 ms、重复试验 6467 ms，仍未达标；第二帧也需要 3706 ms，说明首帧成本不全是 shader compilation。transition 的 Devias 达到 144870 ms，240 秒测试超时，因此撤销该方案，未留下有副作用的“预编译”。最终没有声称实现完整 GPU pipeline 预热。

## 回归

命令前缀：`timeout 180 xvfb-run -a ~/workspace/tools/godot/godot --path client/godot --audio-driver Dummy --rendering-method gl_compatibility`，脚本用 `--script res://tests/<name>.gd`；transition 用 timeout 600。日志位于 `~/workspace/mu-game-work/item9-final-<name>.log`。

| 测试 | 结果 |
|---|---|
| preload_login_verify | PASS exit 0（原子缓存调整后重跑通过） |
| preload_parallel_verify | PASS exit 0 |
| preload_world_cache_verify | PASS exit 0 |
| game_feel_verify | PASS exit 0 |
| game_feel_batch2_verify | PASS exit 0；本项未改测试或移动打断规则 |
| transition_verify | PASS exit 0，含快速连续切图、在线坐标和 AOI 顺序 |
| combat_effects_verify | PASS exit 0，使用已有 `res://tests/combat_effects_verify.tscn`（Node 脚本不是 SceneTree） |
| preload_entry_verify（新增验收探针） | FAIL exit 1：总耗时超 1 秒；其余数据/缓存断言通过 |

最终 transition 三次 total/ready：lorencia 22981/744 ms、devias 31579/752 ms、lorencia 27631/769 ms。不能将 ready<1 秒冒充切图总耗时<1秒。

没有新增 class_name，无需新增脚本类导入；`git diff -- client/godot/project.godot` 为空，`git diff --check` 通过。下一步若要满足整体验收，需要 GPU 环境复测和优化实际绘制/场景复杂度，或进一步拆分 HUD 构建；这些均不应靠隐藏首帧耗时完成。
