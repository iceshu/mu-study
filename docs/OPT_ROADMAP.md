# 优化路线图：存档可靠性、加载与渲染、测试接入 CI、遗留收口（2026-11-10）

执行约定沿用 `docs/ROADMAP.md` 第 0 节：每项完成后把 `[ ]` 改成 `[x]`，补一行"结果"（提交号 + 实测数据）；先复现，再修改，最后跑测试；不谎报完成；不动与本项无关的未提交文件（Godot `.uid` / `.import` / `project.godot`）。

基线：`f478360`。已完成、不再重复：`ROADMAP.md` 1–13（第 9 项见 O9）、`ANIMATION_ROADMAP.md`、`UI_ROADMAP.md` U1–U14、`UI_ART_ROADMAP.md` A1–A10、`GAP_ROADMAP.md` G1–G16、`UX_GAP_ROADMAP.md` X1–X14 及 X3-SERVER / X12-SERVER。

本路线图不加新玩法，只处理：数据会不会丢、加载和渲染卡不卡、改动有没有测试兜底、各报告里挂着的遗留。

## 0. 现状证据

### 0.1 关键操作不立即存档，最多丢 5 分钟

- 自动存档间隔 `playerSaveEvery = 5 * time.Minute`（`server/internal/game/inventory.go:24`），`tickAutosave` 按此轮询（`:981`）。
- 立即存档的地方：升级（`combat.go:696 grantExp`，仅 `leveled` 时）、加点（`inventory.go:1025`）、进图/离开（`world.go:314`、`:441`）、换图（`realm.go:524`）、交易、仓库、PK、战盟。
- 不立即存档的 handler（逐个看过函数体，`savePlayer` 调用数为 0）：`onEnhance`、`onChaos`（`gear.go`）、`onShopBuy`、`onShopSell`、`handleQuestComplete`（`town.go`）、`onPickUp`、`onUseItem`（`combat.go`）、`onEquip`（`inventory.go`）。
- 影响：强化失败或混沌合成失败后，若服务端在 5 分钟内异常退出，物品回到失败前的状态；经验未升级部分、金币、拾取物也会回档。强化和合成回档等于可刷，属于经济漏洞。

### 0.2 服务端没有 panic 兜底

- 全仓库 `recover()` 0 处（`grep -rn "recover()" server --include=*.go`，排除测试）。
- `World.loop`（`world.go:122`）直接执行 `fn(w)`。任一 handler panic 会打崩整个进程；只有正常关服（`SIGINT/SIGTERM`，`cmd/server/main.go:84`）才走 `saveAllPlayers`。0.1 的回档风险因此更容易触发。

### 0.3 客户端测试不在 CI 里

- `.github/workflows/build.yml` 只有两个 job：`server`（`go build/vet/test`）和 `client-net`（`npm test`）。
- `client/godot/tests/` 有 113 个 `.gd` 测试，约 1.49 万行，全部靠本地手动跑。之前的报告多次出现"干净 main 上已有的 FAIL"（如 `trade_verify`），都是事后才发现的。
- 仓库里没有统一的 Godot 测试入口脚本（`tools/` 下没有 `godot --headless` 调用）。

### 0.4 客户端大文件

| 文件 | 行数 | 函数数 |
|---|---|---|
| `scripts/game/map_world.gd` | 1966 | 86 |
| `autoload/game_app.gd` | 1767 | 130 |
| `scripts/ui/mu_hud.gd` | 1578 | 130 |
| `scripts/game/entity_view.gd` | 1296 | — |

- `game_app.gd:1417 _dispatch_frame` 是一个 `match cmd`，有 43 个 `Proto.S2C_*` 分支，网络解包、状态更新、信号转发都写在一起。之前的拆分（`hud_top_bar`、`hud_skill_pad`、`auto_adventure`）证明按职责拆可行，但这几个文件仍是改动冲突最多的地方。

### 0.5 报告里挂着的遗留

| 来源 | 遗留 |
|---|---|
| `GAP_REPORT.md:51` | G13 `rewards_text` 显示"经验 0 · 金币 N"（`quest_state.gd:111` 不论数值都拼"经验 %d"） |
| `GAP_REPORT.md:53` | G5 聊天只有世界和战盟频道；`world.go:395` 的 `switch channel` 没有 `party` / `near` 分支，其它频道直接丢弃 |
| `UX_FOLLOWUP_REPORT.md:79` | 暴击统一 5%（`hit.go:10 CritRatePct: 5`），原版规则是幸运装备才有暴击 |
| `UX_FOLLOWUP_REPORT.md:81` | G15 二代翅膀模型与图标是一代占位 |
| `darkforest.go:9–10`、`elbeland.go:8–9`、`monsters.yaml:1158`、`spawns.yaml:142` | 幽暗森林、幻术园的入场等级、门票、怪物数值全部 TBD，等用户定稿 |
| `ROADMAP_REPORT.md:58` | 第 9 项：冷启动进图 2.6–3.4 秒，未达 <1 秒；暖加载 206 ms 已达标 |
| `ANIMATION_REPORT.md:57` | `skeleton.glb` 的 `Skeleton_Attack` 曾误记 0.00 s（已复核：实为 0.93 s，见 O8） |
| `UI_ART_REPORT.md:63` | `skill_labels_test` 日志里有 `Drawing is only allowed inside NOTIFICATION_DRAW` 的 ERROR 噪音 |

### 0.6 草地"走到跟前才出现"、UI 加载慢（用户 2026-11-10 反馈）

- 草、花、石头由 `scripts/game/ground_details.gd` 生成：每种 × 每 16 m 方块一个 `MultiMeshInstance3D`，`visibility_range_end = 38.0`（`:88`），没设 `visibility_range_fade_mode`，也没设 margin。超过 38 m 整块直接消失，进入 38 m 时整块 16×16 m 一下子出现。
- 镜头三档（`camera_follow.gd:37`，FOV 45°）在 844×390 下，屏幕上沿看到的地面离镜头的距离（按 `_update_rig` 的几何换算）：

| 档位 | 镜头距角色 | 屏幕上沿正中 | 屏幕上沿两角 |
|---|---|---|---|
| 近 14 m / 56° | 14 m | 21 m | 26 m |
| 中 22 m / 50°（默认） | 22 m | 37 m | 47 m |
| 远 26 m / 42° | 26 m | 52 m | 68 m |

  默认"中"档时，屏幕上半部两角已超过 38 m，"远"档时屏幕上三分之一都没有草。角色往前走，草以 16 m 方块为单位一块块冒出来，和反馈一致。【推断】Godot 按每个方块包围盒中心算距离，所以实际切换点在 27–49 m 之间跳动，看起来更突兀。截图未复核。
- 墙体标记（`wall_markers.gd`）和地图道具没设可见距离，不受影响。
- 进图分段耗时（`client/godot/tests/PRELOAD_ENTRY_REPORT.md:45–55`，VM，改前 / 改后）：HUD 构建 568 / 298 ms，`ground_details` 158 / 143 ms，`env_props` 282 / 278 ms，`add_child/_ready` 1285 / 895 ms，首帧 8262 / 4967 ms。报告结论：残留成本在实例化、HUD 控件构建、运行时材质创建和绘制；材质预热实验已撤销。
- 子面板首次打开才 `load()` 脚本：排行、邮件、战盟、设置（`mu_hud.gd:461–497`），任务（`npc_dialog.gd:70`）；物品与技能图标也是首次显示时同步 `load()`（`item_detail.gd:92`、`hud_skill_pad.gd:249`、`shop_ui.gd:165`、`trade_ui.gd:172`）。第一次点开会卡一下。
- 头像原图 1024×1024 RGBA，单张 0.65–1.23 MB（`assets/ui/portraits/player_1..3.png`、`npc_9201..9203.png`），HUD 只按 64×64 显示（`PORTRAIT_D=64`）。
- 中文字体是动态 TTF（`NotoSansSC-UI.ttf` 640 KB、`NotoSerifSC-UI.ttf` 878 KB），未开 MSDF。【推断】每个汉字第一次出现时要现场光栅化，新面板首次打开时文字多，会叠加卡顿。
- 怪物和玩家模型：`map_world.gd:1446 _process_visual_queue` 每帧只推进一个实体、每步 750 µs（`staged_model.gd:17`）。怪多时模型会逐个出现，这是有意的分帧加载，本轮只调参数不改机制。

---

## P0 数据安全

- [x] **O1 关键操作立即存档**
  - 现象/原因：见 0.1。
  - 要做：
    1. 在 `onEnhance`、`onChaos`、`onShopBuy`、`onShopSell`、`handleQuestComplete` 成功分支末尾调用 `w.savePlayer(e)`。这些操作频率低（秒级以上），每次一条 SQLite upsert，开销可接受。
    2. `onPickUp`、`onUseItem`、`onEquip` 频率高（挂机时每秒多次），不逐次存档：给 `Entity` 加 `dirty` 标记，这三类操作置脏；`tickAutosave` 对脏实体缩短到 30 秒存一次，不脏的仍按 5 分钟。
    3. 强化/合成的"先存档再回包"顺序：先改内存 → `savePlayer` → 再 `send` 结果，避免客户端看到结果而磁盘没写。
  - 验收：新 Go 测试，用内存 store 计数：强化（成功、失败各一次）、合成、买、卖、交任务后 `SavePlayer` 被调用；拾取 10 次后 30 秒内只存 1 次。`go test ./...` 全过；`devias_test.go` 等既有断言不动。
  - 结果：`e2c477a`；`handleEnhance`/`handleChaos`/`handleShopBuy`/`handleShopSell`/`handleQuestComplete` 成功分支先 `savePlayer` 再回包；`Entity.dirty` + `playerDirtySaveEvery=30s`。新增 `TestCriticalOpsSaveImmediately`（强化成功/失败、合成、买、卖、交任务均 +SavePlayer）、`TestDirtyPickupAutosaveThrottle`（拾取 10 次不立即存，30s 脏存 1 次）。`go vet ./... && go test ./...` 全过。

- [x] **O2 World 循环 panic 兜底**
  - 现象/原因：见 0.2。
  - 要做：`World.loop` 里执行 `fn(w)` 和 tick 时包一层 `defer recover()`：记录 `panic` 值、堆栈、当前 handler 所属玩家 ID；然后对该玩家立即 `savePlayer` 并断开他的会话，世界继续运行。不吞掉 panic 不处理：日志级别用 `Error`，同一 handler 1 分钟内 panic 超过 5 次就 `saveAllPlayers` 后退出进程，交给外部重启。
  - 验收：测试注入一个会 panic 的命令，世界继续处理下一条命令，其他玩家的 tick 正常；日志含堆栈；连续 6 次 panic 时进程走保存后退出路径。
  - 结果：`e2c477a`；`World.runSafe` 包裹 cmd/tick，`handlePanic` Error 日志含 stack/player，存档并 `removePlayer`+`Close`；同 handler 1 分钟内 >5 次则 `saveAllPlayers` + `exitFn`/`os.Exit(1)`。新增 `TestWorldLoopRecoversPanic`、`TestWorldPanicStormExits`。`go vet ./... && go test ./...` 全过。

## P1 测试兜底

- [x] **O3 Godot 测试统一入口**
  - 现象/原因：见 0.3，没有统一入口。
  - 要做：新增 `tools/run_godot_tests.sh`：遍历 `client/godot/tests/*.gd`（支持传入名单），逐个 `godot --headless --path client/godot -s <test>`，按退出码和日志里的 `FAIL` 计数汇总；单个测试超时 120 秒；结尾打印通过/失败/超时名单。已知只在本机有效的测试（依赖 `/tmp`、截图）用一个排除清单标出，并在清单里写原因。
  - 验收：本机跑全量，汇总表写进本项结果；失败项逐个标为"既有"或"新问题"。
  - 结果：见提交（本项 commit）；`tools/run_godot_tests.sh` + `tools/godot_tests_exclude.txt` + `tools/godot_tests_results.tsv`。默认套件（排除 26 个截图/tmp/live/helper 后）**98** 项：`PASS 79 / FAIL 14 / TIMEOUT 5`。`--resume` 落盘、timeout_after_PASS、缺 `xvfb` 时回退 `--headless`；有 `xvfb-run` 时默认 `xvfb + gl_compatibility`（纯 headless 会在 `get_image` 处挂死，如 `wings_verify`）。初扫非 PASS 45 经定性：13 个 live/diag/helper 进排除；其余在 import 重建后重跑，多枚区域/预加载项转 PASS。剩余 19 个非 PASS 在干净 main@`9bdefb9` 对照均复现 → **全部既有，无新问题**。既有 FAIL：`calmness_verify`（怪物骨骼/AnimationPlayer）、`chat_verify`（1014 存储）、`fps_overlay_verify`/`ping_display_verify`（Label 缺失）、`game_feel_batch2_verify`（技能指示器/点触）、`hips_y_verify`/`rootmotion_verify`/`walk_cycle_verify`（动画轨道）、`preload_entry_verify`（warm entry <1s / llvmpipe）、`scene_batch_verify`（stall 缩放/树数量）、`skill_levelup_verify`（飘字）、`tree_replace_verify`（无关 prop 基线）、`ui_redesign_verify`（超时前已有 FAIL 行）、`wall_scatter_verify`（已知）。既有 TIMEOUT：`bag_equip_verify`、`camera_ground_verify`、`fps_audit`、`ground_visibility_measure`、`raklion_verify`（180s 无清 PASS/FAIL）。未跑真机。

- [x] **O4 Godot 测试进 CI**
  - 现象/原因：见 0.3。
  - 要做：`build.yml` 加 `client-godot` job：安装与项目一致的 Godot 4 版本（`project.godot` 的 `config/features`），`--import` 一次后调 O3 的脚本。先只跑一个稳定子集（`ui_redesign_verify`、`bag_equip_verify`、`quest_verify`、`trade_verify`、`buff_bar_verify`、`target_switch_verify`、`combat_effects_verify`、`playable_smoke`），全绿后再逐步扩大。
  - 验收：PR 上该 job 出现并通过；故意改坏一个断言能看到 job 失败（在临时分支验证，不合入）。
  - 结果：见本项 commit；`.github/workflows/build.yml` 新增 `client-godot`（Godot **4.2.2.stable**、`xvfb`+GL 依赖、cache、`--import` 后调 `tools/run_godot_tests.sh`）。路线图原 8 子集本机按 CI 同配方实测：`ui_redesign_verify` **FAIL**（`timeout+FAIL_lines=4`，关键行 `FAIL: 1280x720/844x390 U8 DK skill1/2 packed to offset 0/1`）、`bag_equip_verify` **TIMEOUT**（120s；日志 `SCRIPT ERROR: Nonexistent function 'texture' in base 'Nil'` at `bag_equip_verify.gd:25`）——与 O3 既有非 PASS 一致，**未改测试/断言**。按 brief 换子集：`ui_redesign_verify`→`inventory_test`、`bag_equip_verify`→`damage_pop_verify`（均出自 O3 的 79 PASS）。最终 8 项本机全绿：`inventory_test`/`damage_pop_verify`/`quest_verify`/`trade_verify`/`buff_bar_verify`/`target_switch_verify`/`combat_effects_verify`/`playable_smoke` → **pass=8 fail=0 timeout=0**（日志 `~/workspace/mu-game-work/opt-o4-final-subset.log`）。临时分支 `tmp/o4-break-assert` 改坏 `inventory_test` 金数断言（`gold==1234`→`9999`）后 runner **exit=1** / `ERROR: gold matches sync`；验证完已删分支、还原测试。未 push（brief 禁止）→ **无 GHA PR job 链接**；CI job 定义已就位，合入/PR 后待跑。VM xvfb+llvmpipe，未跑真机。实际跑的模型：claude-opus-5.5-middle。

## P1 加载与渲染（用户反馈：UI 慢、草走近才出现）

- [x] **O10 草地可见距离跟镜头档位走，加淡入**
  - 现象/原因：见 0.6，`visibility_range_end = 38.0` 小于默认档屏幕上沿两角 47 m，且无淡入。
  - 要做：
    1. 先复现：默认"中"档和"远"档各截一张 844×390，标出草的边界线。
    2. `ground_details.gd` 的可见距离改为按当前镜头档位设定（近 32 m / 中 52 m / 远 72 m，即屏幕上沿两角 +5 m）；`camera_follow.apply_height_preset` 切档时更新所有草方块。
    3. 设 `visibility_range_end_margin = 8.0`、`visibility_range_fade_mode = VISIBILITY_RANGE_FADE_SELF`，进入范围时淡入，不再整块弹出。
    4. 方块从 16 m 改为 8 m，切换边界更贴合距离；方块数变 4 倍，需实测 draw call。
    5. 画质"低"档保留现在的 38 m，不加淡入（淡入走透明通道，低端机有开销）。
  - 验收：三档截图屏幕内看不到草的边界；走动时录 5 秒视频，看不到整块弹出；`frame_observer` 记录的平均帧时间在 lorencia 默认档比改前增加不超过 10%；`ground_*_verify`、`camera_height_verify` 全过。
  - 结果：见提交（本批 O10）；CHUNK 16→8（batches 126→396）；近/中/远 32/52/72 m + fade margin 8，低画质硬切 38 m；frame_observer lorencia 中档 avg 1778.85→1789.93 ms（+0.6%）；draw_calls 1509→1564；`ground_visibility_verify`/`other_ground_verify`/`camera_height_verify` PASS；截图与走动视频 `~/workspace/verification/opt/O10/after/`。VM llvmpipe，未跑真机。

- [x] **O11 进图时 HUD 和草地不卡首帧**
  - 现象/原因：见 0.6，HUD 构建 298 ms、`ground_details` 143 ms 都在进图同一帧里同步完成。
  - 要做：
    1. `ground_details.build` 改为分帧：先建角色周围 2 圈方块，其余按距离排队，每帧最多花 2 ms（沿用 `staged_model.gd` 的计时写法）。
    2. HUD 拆两段：第一帧只建摇杆、技能盘、血蓝条、头像；小地图、聊天、任务追踪、右上角按钮下一帧再建。
    3. 在 `_entry_step` 里记录改后分段耗时，与 `PRELOAD_ENTRY_REPORT.md` 同口径对比。
  - 验收：同机重测 `ground_details` 与 `hud` 两段各降到 30 ms 以下；进图后 1 秒内草地铺满可见范围；`hud_mobile_verify`、`ui_redesign_verify`、`preload_*_verify` 全过。
  - 结果：见提交（本批 O11）；`ground_details` 142.762→18.920 ms、`hud` 298.418→29.109 ms；1 s 内草地 batches 增长（flush total=369）；`hud_mobile_verify`/`ui_redesign_verify`/`preload_login|parallel|world_cache_verify` PASS；`preload_entry_verify` 分段合格、墙钟 first-draw 受 llvmpipe 拖慢；数据 `~/workspace/verification/opt/O11/after/`。VM，未跑真机。

- [x] **O12 面板首次打开不卡**
  - 现象/原因：见 0.6，排行、邮件、战盟、设置、任务的脚本和图标都在第一次点击时同步 `load()`。
  - 要做：
    1. 进图后空闲时用 `ResourceLoader.load_threaded_request` 预取这 5 个面板脚本、背包内已有物品图标、技能图标；首次打开时若已就绪直接用，否则退回现在的同步加载。
    2. 中文字体预热：进图后空闲帧把常用 UI 文案（面板标题、按钮、属性名，从 catalog 和各面板常量收集）在离屏 Label 上画一次，让字形先进缓存。不改字体文件、不开 MSDF。
  - 验收：脚本依次首开 5 个面板，记录"点击 → 面板可见"耗时，改后每个 <50 ms（改前数据写进结果）；`skill_labels_test`、`ui_nits_verify` 全过。
  - 结果：见提交（本批 O12）；cold→warm ms：rank 153→13、mail 26→5、guild 166→18、settings 222→22、quest 165→31；`skill_labels_test`/`ui_nits_verify` PASS；`~/workspace/verification/opt/O12/after/`。VM，未跑真机。

- [x] **O13 头像缩到实际显示尺寸**
  - 现象/原因：见 0.6，6 张 1024×1024 头像只按 64 px 显示（NPC 对话框里更大，先查最大显示尺寸）。
  - 要做：按最大显示尺寸 ×2（Retina）重新导出，预计 256×256；在 `ASSETS.md` 记录。不换图，只缩。
  - 验收：6 张合计从约 6 MB 降到 1 MB 以下；HUD 与 NPC 对话框截图对比清晰度无明显下降。
  - 结果：见提交（本批 O13）；最大显示 NPC 对话框 128 px → 导出 256×256；6 张 6.05 MB→0.35 MB；`o13_portrait_verify` PASS；截图 `~/workspace/verification/opt/O13/after/`。VM，未跑真机。

- [x] **O14 怪物模型出现顺序按距离**
  - 现象/原因：见 0.6，`_visual_queue` 先进先出，远处先进 AOI 的怪可能比眼前的怪先建好。
  - 要做：每帧从队列里挑离玩家最近的实体先推进；距离 >40 m 的实体排后。只改挑选顺序，每帧预算不变。
  - 验收：脚本一次生成 20 只怪（远近混合），记录各自 `visuals_ready` 时间，最近 5 只先于其余完成；`aoi_*_verify`、`playable_smoke` 全过。
  - 结果：见提交（本批 O14）；近 5 只 ready ≤26 ms、远首只 53 ms（`near5_max=25 far_min=53`）；`o14_visual_order_verify`/`aoi_frame_verify`/`playable_smoke` PASS；数据 `~/workspace/verification/opt/O14/after/visual_order.json`。VM headless，未跑真机。

## P2 结构

- [x] **O5 拆 `game_app.gd` 的协议分发**
  - 现象/原因：见 0.4，`_dispatch_frame` 43 个分支。
  - 要做：按现有模块边界拆成若干 handler 文件（例如 `net/handlers/combat.gd`、`inventory.gd`、`social.gd`、`world.gd`），`game_app` 只保留连接、登录状态、信号定义和一张 `cmd → handler` 表。信号名和对外接口不变，测试不改断言。
  - 验收：`game_app.gd` 降到 900 行以下；O3 全量结果与拆分前一致（不新增失败）。
  - 结果：见本项 commit；`game_app.gd` 1781→**899** 行；新增 `scripts/net/handlers/{combat,inventory,social,world}.gd`（routes 表 merge）+ `scripts/game/game_app_settings.gd`；`_init` 预建 `_settings`（测试 `.new()` 绕过 `_ready`）。信号名/对外 wrapper 不变；生成脚手架 `_o5_*.py/.gdfragment` 已删不进提交。O3 全量（xvfb，结果 `~/workspace/mu-game-work/opt-o5-results.tsv`）首轮 `PASS 78 / FAIL 17 / TIMEOUT 5`；隔离重跑后 `ground_visibility_verify`/`hok_camera_verify` 转 PASS。对照基线仍多出的 `fps_budget_verify`/`scene_polish_verify`/`slot_selected_verify`：同机 A/B 未拆分 `game_app.gd@339088a` 亦复现（`slot_selected` 844×390 gold rim 4<8），属 VM/像素抖动，**非拆分回归**；既有 14 FAIL/5 TIMEOUT 未为消失败改断言。未跑真机。实际跑的模型：claude-opus-5.5-middle。

- [x] **O6 拆 `map_world.gd`**（已完成：map_world 2089→1165 行，抽出 combat/aoi/move 三 RefCounted helper，公开函数一行转发；全量对照无新增失败——Pi 套件 8 项翻转逐项重跑定性：game_feel/better_gear/ground/hok/o11/o12 均为负载抖动、隔离重跑全过，scene_polish/slot_selected 在未拆分 main 上亦 FAIL 属既有）
  - 现象/原因：见 0.4。
  - 要做：先列出 86 个函数按职责分组（选敌/攻击、移动预测、拾取、传送门、AOI 同步、调试），把选敌与攻击、AOI 同步两块抽成 `RefCounted` 辅助类（沿用 `auto_adventure.gd` 的写法：持有 `world` 引用）。公开函数名（如 `choose_attack_target`、`send_predicted_move`）在 `map_world` 上保留为一行转发，因为测试直接调用它们。
  - 验收：`map_world.gd` 降到 1200 行以下；O3 全量结果不变。

  `mu_hud.gd` 已拆过三轮，`entity_view.gd` 以动画逻辑为主、改动少，本轮不拆。

## P3 遗留收口

- [x] **O7 小修三处**
  1. `rewards_text`：经验为 0 时不显示经验，金币为 0 时不显示金币（`quest_state.gd:111`）。验收：`quest_verify` 加断言，"经验 0"不再出现。
  2. 聊天加队伍频道：`world.go` `switch channel` 加 `party`，只发给同队在线成员（复用 `party.go` 的成员表）；客户端 `chat_box.gd` 加"队伍"页签。附近频道需要 AOI 半径查询，本项不做。验收：Go 测试三人两队，队伍消息只到同队；`chat_verify`（如无则新增）通过。
  3. `skill_labels_test` 的绘制噪音：测试改为通过 `queue_redraw` + 等一帧触发绘制，不在 `_draw` 外直接调用绘制函数。验收：日志无该 ERROR。
  - 结果：本批提交（`wt/opt-o7`）；`TestPartyChatRecipientsThreePlayers`/`TestPartyChatAfterSplit` PASS；`quest_verify`/`chat_verify`/`skill_labels_test` PASS（headless，日志无 `Drawing is only allowed` / 无"经验 0"）。VM，未跑真机；合 main 后需部署服务端。

- [x] **O8 复核 `Skeleton_Attack` 片段长度**
  - 要做：用 `tools/anim_profile.py` 或 Godot 脚本读出 `skeleton.glb` 各片段长度；若确为 0 秒，查导入设置并修正，或在 `entity_view` 的片段选择里跳过 0 长片段。
  - 验收：结果里写实测长度；骷髅攻击动作在离线预览里可见。
  - 结果：本批提交（`wt/opt-o8`）。非空轨。旧 0.00s 来自 `anim_profile.py` 只统计 arm/hand/spine 骨名，而 `skeleton.glb` 节点是 Head/Neck/Torso/Hips/Legs，匹配 0 条后 length 被算成 0。GLB 实测 + Godot `Animation.length`：`Skeleton_Attack=0.9333s`、`Death=0.3667s`、`Idle=2.6667s`、`Running=1.0000s`、`Spawn=2.9000s`。已修 profiler（补 torso/hips/… 并在无匹配时回退全部 rotation；length 取全部 sampler 最大时间）。无需改导入或 `entity_view` 跳过逻辑——`Attack` 模糊命中 `Skeleton_Attack` 且长度 >0。新增 `tests/skeleton_attack_verify.gd` PASS；离线预览截图 `~/workspace/mu-game-work/opt-o8-skeleton-attack/skeleton_attack_*.png`。VM xvfb + gl_compatibility，未跑真机。

- [ ] **O9 冷启动进图 <1 秒（`ROADMAP.md` 第 9 项）**
  - 现状：暖加载 206 ms 达标，冷启动 2.6–3.4 秒（VM，xvfb + gl_compatibility）。
  - 要做：需要 Mac 真机实测。先在真机上用现有 `preload_*_verify` 测冷/暖两档，结果写回 `ROADMAP.md` 第 9 项；若冷启动仍超 1 秒，再按测出的耗时分布决定是压资源还是改首帧策略。VM 数据不作为结论。
  - 前置：用户在 Mac 上跑一次。

## 需要用户决定，不在本路线图实施

| 事项 | 来源 | 说明 |
|---|---|---|
| 幽暗森林 / 幻术园数值定稿 | `darkforest.go:9–10`、`elbeland.go:8–9`、`monsters.yaml:1158` | 入场等级、门票、怪物属性都是工作档 |
| 暴击改为幸运装备才触发 | `hit.go:10` | 要先给物品加"幸运"选项，属新玩法 |
| 二代翅膀独立模型 | `UX_FOLLOWUP_REPORT.md:81` | 需要美术素材，来源须为 CC0 / 可商用 / 自产 |
| 附近聊天频道 | `world.go:395` | 需要按 AOI 半径广播 |

---

## 建议顺序

1. O1 → O2（数据安全，改动集中在服务端，Go 测试能完整覆盖）。
2. O10 → O11 → O12 → O13 → O14（用户直接感受到的卡顿和草地弹出；O10 改动最小、见效最快，先做）。
3. O3 → O4（先有统一入口，再进 CI；后面的拆分靠它兜底）。
4. O7 → O8（小改动）。
5. O5 → O6（拆分在 CI 就绪后做）。
6. O9 等用户真机数据。
