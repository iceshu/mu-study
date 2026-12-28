# 路线图夜班汇报（2026-11-07）

分支 `wt/roadmap`，基线 main c213920，未合 main、未推送。12 项中 11 项完成，1 项（第 9 项）部分完成。全部执行模型均为 GPT（sub2api-gpt61 / gpt-6.1-sol）；用户指定的 kiki `claude-opus-5.5-middle` 只做了一次 trivial 探路：Pi 退出码 0 且返回了可用计划，但日志警告 `Model "claude-opus-5.5-middle" not found for provider "kiki". Using custom model id.`——身份无法验证，中转实际跑了什么未知，夜班全部工作均未再用它。

## 第 2 项：AOE 伤害只有一个人掉血 ✅（提交 2f8b3b3）

- **改前**：`splashMonsters` 只溅射怪物，主目标以外的玩家不受 AOE 伤害。
- **改后**：`combat.go` 增加 `splash(e, target, skill, mult, now)`：主目标必中一次，范围内怪物全中，PvP 合法玩家才中，排除自己、NPC、`Invulnerable` 与死亡实体。
- **文件**：`server/internal/game/combat.go`、新增测试。
- **测试**：新增 `TestAOESplashPlayers`（102/202/302 × PK 开/关，6 子测试）与 `TestAOESplashRespectsSafeZone`；`go test -run 'AOE|Splash'` 与全量通过。

## 第 3 项：技能特效跟着技能走，特效半径等于判定范围 ✅（提交 ed492ec）

- **改前**：特效按技能槽位（1–4 键）硬编码，换职业/换技能后特效与实际技能对不上，半径与判定范围无关。
- **改后**：特效改由解析出的技能 id 驱动：`trigger_mu_skill` 先取 `slot_skill_id()`，再调新增 `skill_vfx_spec()` / `play_skill_vfx()`——AOE 用 TorusMesh 圆环（外径恰好 `skill_range * TILE`）、近战 phys 复用 `_spawn_slash_vfx`、单体 magic/远程发一支投射物到真实目标、buff/heal 播光环；`_vfx_twisting_slash` / `_vfx_evil_spirit` 改为接收半径参数；`map_world._send_skill` 把真实目标位置记进 `skill_vfx_target` 元数据。`class_visuals.json` 未动（按技能 id 配置是可选项，默认规则已够用）。
- **文件**：`client/godot/scripts/game/player_controller.gd`、`map_world.gd`（1 处元数据）、`combat_effects_verify.gd`，新增 `tests/skill_vfx_range_verify.gd`。
- **测试**：`skill_vfx_range_verify` PASS（逐技能断言特效半径 == `skill_range`）；`combat_effects_verify`（.tscn）PASS；`skill_labels_test`、`game_feel_verify`、`game_feel_batch2_verify` 全过。

## 第 4 项：一个技能只占一个槽位 ✅（提交 c882b33）

- **改前**：`slot_skill_id()` 用取模循环，技能不足 4 个时槽位 3、4 会循环显示已有技能；空槽按下去会重复施放。
- **改后**：`slot > order.size()` 返回 0；空槽在 HUD 上显示为空且禁用点击；`trigger_mu_skill` / `request_skill` / `request_aimed_skill` / `cast_skill` 遇 id 0 直接返回，不发请求、不播特效；dash（槽 5）不受影响。剑士 2 个可用键，魔法师和妖精各 3 个。
- **文件**：`server_rules.gd`、`mu_hud.gd`、`player_controller.gd`（空槽 early return 部分）、`map_world.gd`（空槽 early return 部分）、`skill_labels_test.gd`、`hud_mobile_verify.gd`、`game_feel_verify.gd`。
- **测试**：`skill_labels_test` PASS（剑士 [1,2]）；`hud_mobile_verify`、`game_feel_verify`、`game_feel_batch2_verify` 全过。另：`game_feel_verify` 里 hit-stop 缓冲断言原用 KEY_4（剑士空槽，与新语义直接矛盾），按新语义改用 KEY_2，断言意图（缓冲后恰好施法一次）不变。

## 第 5 项：技能范围指示器和取消施法 ✅（提交 d6aa5f9）

- **改前**：`mu_hud.gd` 已有 `_skill_aim` 拖动瞄准，但没有范围圈，也没有取消施法的区域。
- **改后**：新增 `skill_range_indicator.gd`（继承 `skill_aim.gd`，无 class_name）：按住技能键在角色脚下画射程圈，半径 `skill_range * TILE`；AOE 另在瞄准点画作用范围圈；方向技能画箭头；拖动时屏幕上方显示"取消施法"区（宽 50%、高 max(64px, 14% 视口)），松手在区内即取消（以松手坐标为准，触屏纯松手取消也成立）；空槽（id 0）不显示指示器、不施法；点按行为不变。`mu_hud.gd` 只改 1 行（`_skill_aim` 改 preload 新脚本）。
- **文件**：`skill_range_indicator.gd`（新建）、`mu_hud.gd`、`game_feel_batch2_verify.gd`。
- **测试**：`game_feel_batch2_verify` 22 PASS 0 failures（含两新用例：取消区松手 `world.casts` 不变、指示器半径等于射程；另有 AOE 圈、空槽、点按不变、拖回取消、200ms 缓冲等用例）；`combat_effects_verify`（.tscn）PASS。注：`game_feel_verify` 在 VM 上抖动（同轮 0 failures 与 2 failures 交替，均为 30–65ms hit-stop/flash 短定时断言），属已知 llvmpipe 抖动，与本项无关，待 Mac 真机仲裁；真机触屏外观未验。

## 第 6 项：普攻目标优先级 ✅（提交 0158b42）

- **改前**：普攻自动选目标没有优先级设置，玩家想打玩家时也可能总锁怪物。
- **改后**：新增 `attack_players_first` 设置（默认 false = 优先怪物），存现有 `user://settings.cfg`，断线时清除 PK/队伍状态；`map_world.gd` 新增共享 `choose_attack_target()` / `player_attack_allowed()` / `request_basic_attack()`，玩家目标在同队、任一方在安全区、PK 关闭或地图未知时均排除（未知地图 fail closed，安全区表与 `server/configs/server.yaml` 镜像）；HUD 加 112×44 优先级切换按钮，现有攻击键改走共享选择器。
- **文件**：`game_app.gd`、`map_world.gd`、`mu_hud.gd`，新增 `target_priority_verify.gd`。
- **测试**：`target_priority_verify` 8/8 PASS；`game_feel_batch2_verify` 0 failures。注：服务端 `pvpBlock` 仍是最终裁决；PK 关闭时保守拒绝玩家目标（协议未暴露自卫过期）。

## 第 7 项：移动优先打断后摇 ✅（提交 f06b803）

- **改前**：需核对第 1 项修复后的整体行为是否符合四条规则。
- **改后**：四条行为全部通过，无需改代码，只补测试（+84 行）：出招前 60% 不可移动、后 40% 当帧打断、技能施法同样遵守、hit_stop 期间输入被缓冲且恢复后恰好施法一次。
- **文件**：仅测试（`swing_lock_verify.gd` 扩展）。
- **测试**：`swing_lock_verify` 23 PASS。

## 第 8 项：登录前后台预加载，并改成并行加载 ✅（提交 54bd8cb）

- **改前**：登录界面静态数据逐个加载，进图时现拉资源；停留 5 秒后进图约 5347ms。
- **改后**：`StaticGameData` 增加 4 路并行 `load_threaded_request` 队列 + 强引用缓存，登录即预加载 common + 上次地图；登录进度条显示地图进度但按钮不等它；`load_world()` 暖加载零新请求。
- **文件**：`static_game_data.gd` 及相关加载逻辑、预加载测试。
- **测试**：`preload_parallel_verify`、`preload_world_cache_verify`、`preload_login_verify` 全过。实测 lorencia：停留 5 秒后进图 5347ms → 206ms（独立重跑 198ms，retained 77，requests_before 77，failures=0）；停留 0 秒约 2.6–3.4 秒（VM 抖动 ±30%）。注意：改前基线只留存 59 个资源、改后 77 个（改前 18 个模型因旧 import 缓存被跳过），5 秒档提升不全归功于并行，但暖加载 206ms 是实测。

## 第 9 项：进图只剩实例化 ⚠️ 部分完成（提交 4b13f26，未达验收）

- **改前**：进图时 `_ready` + `_load_map_data` 还在现场做墙矩形展开、HUD 脚本加载等生成场景以外的工作；总耗时约 9647ms。
- **改后**：墙矩形展开移入 JSON 预加载（`static_game_data.gd` 新增 `wall_tables` + `expand_walls()`，`_load_map_data` 直接拷贝缓存表、未预加载时回退现场展开）；`mu_hud.gd` 也走第 8 项的 4 路预加载队列。
- **卡在哪里**：验收要求"预加载完成后进图耗时小于 1 秒"。实测（同 VM、xvfb + gl_compatibility）：总耗时 9647ms → 6039–6237ms；CPU 侧进图 load_world 91ms + instantiate 0.7ms + _ready 878ms ≈ 0.97 秒，已压进 1 秒；但首帧渲染 5.3 秒、第二帧 3.7 秒占大头——这是 llvmpipe 软件渲染的成本，不是预加载能解决的问题；材质预热实验（隔离 SubViewport 渲染）反而让 transition 的 Devias 步骤冲到 144870ms 超时，已回退。结论：<1 秒验收（按含首帧计）在这台 VM 上无法靠预加载达成，**需 Mac 真机重测首帧**（或后续拆 HUD 构建、降场景复杂度）。本项在 ROADMAP 中留 `[ ]`，不谎报完成。
- **文件**：`static_game_data.gd`、`map_world.gd`，新增 `preload_entry_verify.gd` + `tests/PRELOAD_ENTRY_REPORT.md`。
- **测试**：`preload_entry_verify` 仅 <1 秒断言失败，其余数据/缓存断言全过；`preload_login_verify`、`preload_parallel_verify`（5 秒停留进图 210ms）、`preload_world_cache_verify`、`game_feel_verify`、`game_feel_batch2_verify`、`transition_verify`、`combat_effects_verify`（.tscn）全过。

## 第 10 项：打开翅膀显示 ✅（提交 c1c94fd）

- **改前**：翅膀在 commit `b2e0bbc`（2026-11-04，用户决定）被关掉——`_attach_mu_wings()` 开头提前 `return`，原因是 `blend_add` 翅膀膜材质在软件渲染下渲成白板。
- **改后**：删提前 `return`；additive 路径换 GLB 自身材质的不透明 `StandardMaterial3D` 拷贝（MIX、双面、emission 0.3）；本地 `inventory.equip["wings"].tplId`、远程 AOI `wings` 字段；仅 kind-0 玩家且 tplId 401/402/403 才显示。协调员验收抓到初版缺陷：翅膀浮在头顶 1.03m（8.55m 宽），直接修了 counter-scale（`wing_root` 位置与缩放除以 `_model.scale.x`），现 y [1.41, 2.78]、3.56m 宽贴背挂载。
- **文件**：翅膀挂载与渲染相关脚本、AOI 字段、`wings_verify.gd`。
- **测试**：`wings_verify` failures=0；`equipped_close.png` 贴背、羽毛结构可见、无白板（偏白偏平是无贴图资产本身）。脚本开销不变；llvmpipe 帧率抖动大，需 Mac 真机复核外观与帧率。

## 第 11 项：转职 ✅（提交 a88d02a）

- **改前**：只有 1–3 职业，没有转职。
- **改后**：`classes.yaml` 加 4–6 职业（剑圣/魔导师/圣射手，`advanceFrom` / `advanceLevel: 150` / `advanceQuestId: 3`），转职走任务 3 完成后的 NPC 3（酒吧老板）对话；`validateCatalog` 校验转职关系；`/admin/api/classes` 支持新字段；catalog 重生成；`class_visuals.json` 为新职业加了沿用父职业外观的条目。
- **文件**：`server/configs/classes.yaml`、catalog、后台 classes 接口、`class_visuals.json`。
- **测试**：三种转职情况测试全过，全量通过。

## 第 12 项：自动挂机和任务寻路 ✅（提交 47959a4）

- **改前**：没有挂机，任务追踪栏点按不寻路。
- **改后**：新增 `auto_adventure.gd`：挂机自动锁怪（复用第 6 项的 `choose_attack_target()`）、普攻、技能冷却结束放技能、HP < 40% 自动喝药（1 秒节流）、限制在开启点周围 8 格（切比雪夫）内活动，寻路避开传送点；死亡/断线/位移/手动输入时停止。任务寻路：点追踪栏用 `GridPathfinder` 走到 NPC/怪区，跨地图先走传送点、进图后按 `GameApp` 元数据续跑；HUD 加 112×44 挂机开关，追踪栏点击开始寻路（无目标时回落任务面板）。
- **文件**：`auto_adventure.gd`（新建）、`map_world.gd`、`player_controller.gd`（手动摇杆输入取消挂机）、`mu_hud.gd`，新增 `auto_navigation_verify.gd`。
- **测试**：`auto_navigation_verify` 15/15 PASS；`target_priority_verify` 8/8 PASS；`game_feel_batch2_verify` 0 failures（60% 风口规则 intact）。注：寻路坐标只覆盖当前 3 个内置任务；挂机技能/喝药为离线客户端入口验证，非联机端到端。

## 第 13 项：装备强化、追加、镶嵌 ✅（提交 9eb43eb + 图标修复 0842df9）

- **改前**：已有祝福 +0–5（100%）、灵魂 +6–8（50%，失败 −1，保底 +6）、上限 +9、混沌翅膀、卓越属性；缺少 +10–15、追加、镶嵌，且数值全硬编码、后台改不了。
- **改后**：新建 `server/configs/upgrades.yaml`（27 条规则）——强化到 +15（+7–9 50% 失败回 +6/+6/+7；+10–15 成功率 45%→20%，失败回 +0，1–6 万金，+3/级）；7 档追加（生命宝石 204，50%，5 千金，+4–28，失败保档）；5 孔镶嵌（种子宝石 205，70%，1 万金，每孔 +5，顺序填充，失败保孔）。追加/镶嵌以 `add:N` / `socket:N` 存进现有卓越码，无新数据库列；后台新增 `upgrades` 表（`/admin/api/upgrades`，热重载，catalog 广播）；catalog 已重生成；客户端 `enhance_ui.gd` 改读 catalog 规则（去 +9 上限、去硬编码概率）。仍缺：镶嵌卸下/替换、多类种子、套装组合；宝石 204/205 暂无掉落/商店来源。
- **文件**：服务端 `gear.go`、`gear_upgrade.go`（新）、`catalog.go`、`content.go`、`inventory.go`、`admin.html`、`admin_content.go`、`items.yaml`、`upgrades.yaml`（新）、catalog、`enhance_ui.gd` 与测试。
- **测试**：服务端测试用固定 PCG 种子（1–32）覆盖成功与失败分支；`go vet ./... && go test ./...` 全过，`enhance_chaos_verify` 0 失败。
- **回归补漏**：全量回归发现 204/205 入 catalog 后缺图标，`bag_equip_verify` 挂 2 项（icon 204/205）。已补 GPT 官方生成图标 `item_204.png`（绿宝石生命）/`item_205.png`（青色种子球，gpt-image-1-mini，以 item_201.png 为参照）+ manifest 条目 + `.import`（按仓库惯例强制入库），`bag_equip_verify` 回到 0 failures（提交 0842df9）。

## 全量回归（分支 tip 0842df9）

- **服务端**：`go vet ./...` 干净；`go test ./...` 全部 ok（account、conf、game、aoi、map、net、proto、store）。
- **客户端 10 个测试，全部通过**：
  - `game_feel_verify` failures=0（注：同轮曾出现 0 与 2 交替，均为 30–65ms 短定时断言，llvmpipe 抖动；回归轮为 0）
  - `game_feel_batch2_verify` failures=0
  - `swing_lock_verify` PASS
  - `combat_effects_verify`（.tscn）PASS
  - `quest_verify` failures=0
  - `shop_verify` PASS（0 failures）
  - `skill_labels_test` PASS（剑士 [1,2]）
  - `bag_equip_verify` 0 failures（经图标修复后）
  - `hud_mobile_verify` PASS（0 failures）
  - `preload_login_verify` PASS failures=0

## 未完成 / 待用户验证

1. **第 9 项未达验收**：CPU 进图已 ~0.97 秒，但含首帧总耗时约 6.2 秒（首帧 5.3 秒，llvmpipe 软件渲染），需 Mac 真机重测首帧才能定论。
2. **Mac 真机验证积压**（只能用户验）：翅膀外观与帧率；`game_feel_verify` 短定时断言仲裁；item 5 指示器/取消区的真机触屏手感；item 8 冷启动时长与进度条顺滑度；item 9 首帧耗时；item 12 挂机与寻路实机表现。
3. **已知缺口**：镶嵌卸下/替换、多类种子、套装组合未做；宝石 204/205 暂无掉落/商店来源；任务寻路坐标只覆盖当前 3 个内置任务；PK 关闭时保守拒绝玩家目标（协议未暴露自卫过期）。
