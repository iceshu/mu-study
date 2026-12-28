# 手感与玩法改进路线图

本文件写给在服务器上执行任务的 AI。请按顺序逐项完成。每完成一项就勾选 `[x]`，并在该项下补一行"结果"，写明改了哪些文件、跑了哪些测试。

## 0. 执行前必读

### 项目结构
- 服务端：`server/`，Go module `mirserver`，`go 1.27.2`。命令在 `server/` 目录下运行。
- 客户端：`client/godot/`，Godot 4。命令在 `client/godot/` 目录下运行。
- 配置是唯一的数据源：`server/configs/{classes,skills,items}.yaml`。客户端读取 `client/godot/assets/catalog.json`，它由服务端配置生成。
  - 改了 YAML 以后，要在 `server/` 下运行 `UPDATE_CATALOG=1 go test ./internal/game -run TestBundledCatalogMatchesConfigs` 重新生成 catalog。

### 常用命令
```sh
# 服务端
cd server && go vet ./... && go test ./...

# 客户端：新增 class_name 脚本后先导入一次
cd client/godot && godot --headless --import
cd client/godot && godot --headless --audio-driver Dummy --path . -s tests/<name>.gd
```
在 macOS 上，`godot` 的路径是 `/Applications/Godot.app/Contents/MacOS/Godot`。在 Linux 服务器上请装 Godot 4 headless 版本，用 `godot` 或实际路径代替。

### 必须遵守
- 不要改坏现有测试。尤其是以下几处：
  - `server/internal/game/devias_test.go` 里的 `len(cm.Walls)==304`。
  - `town_test.go` 的 `TestClassCurvesAndMagic`，以及 `combat_test.go` 的 `TestLevelUpAndRevive` 和 `TestAOESpendsMPOnce`。
  - `inventory_test.go`、`admin_npc_test.go` 和 `admin_content_test.go`。
  - 客户端的 `tests/game_feel_verify.gd`、`tests/game_feel_batch2_verify.gd` 和 `tests/combat_effects_verify.gd`。
- `game_feel_batch2_verify.gd:92` 规定：攻击出招的前 60%（伤害帧之前）不能被移动打断。这条设计要保留。
- 不要重新录制 `wall_scatter_verify` 的基线。它在干净的 HEAD 上也会失败，这是已知问题。
- 新写的 Go 代码随机数用 `math/rand/v2`，并使用 range-over-int、`max`/`min`、`slices`、`maps` 这些写法。
- Godot 的 `JSON.stringify` 会把整数写成 `1.0`，Go 的 int 字段解析会报错。从 Godot 发送 JSON 前，要先把整数值的 float 转回 int。
- 每一项都要先复现问题（写测试或探针脚本），再修改，最后确认测试通过。

---

## P0：明显的 bug

### [x] 1. 打着打着角色不能动
- **原因**：摇杆移动前会调用 `EntityView.cancel_attack_recovery()`。只要攻击剩余时间超过总时长的 40%，这一帧的移动就被拦下。总时长取自动画片段长度，导入的片段很长：`warrior.glb` 的 SwordSlash 长 6.58 秒，`elf.glb` 的 Shoot_OneHanded 长 9.04 秒。自动普攻每 0.65 秒出一刀（`map_world.gd` 的 `_process_combat_auto_attack`），每次都重置剩余时间，所以移动被一直拦住。
- **已做**：
  - `scripts/game/entity_view.gd`：新增 `const MAX_SWING_LOCK := 1.0`，`play_attack_towards()` 里的 `_attack_duration` 不超过这个值。
  - `scripts/game/player_controller.gd`：`_physics_process` 里先调用 `map_world.cancel_target()`，再检查出招锁。这样推摇杆时会立即放掉锁定的目标，自动普攻不会再出下一刀。
  - 新增测试 `tests/swing_lock_verify.gd`，本机结果 `SWING_LOCK PASS`，摇杆在 18ms 内开始移动。
- **结果**：本机已跑 `tests/game_feel_batch2_verify.gd`、`tests/game_feel_verify.gd` 和 `tests/swing_lock_verify.gd`，三个测试都以退出码 0 结束，没有 FAIL。出招前 60% 不能移动的旧断言也仍然通过。

### [x] 2. AOE 伤害只有一个人掉血
- **原因**：`server/internal/game/combat.go` 里的 `splashMonsters` 只遍历 `Kind == "monster"` 的实体。
  - 对玩家放 AOE 时，连锁定的那个目标都不掉血。
  - 判定范围以施法者为中心，半径是 `skill.Range`（102、202、302 分别是 2、3、3 格）。
- **要做**：
  1. 把 `splashMonsters` 改名为 `splash`，判定条件改为以下三条：
     - 锁定的主目标一定吃到伤害。把 `target` 作为参数传进来。
     - 范围里的怪物都吃伤害。
     - 范围里的其他玩家，只有当 `w.pvpBlock(e, other, now) == ""` 时才吃伤害。不能打到自己，也不能打到 NPC 或 `Invulnerable` 的实体。
  2. 修改 `tryAttack` 里的调用处（`case "magic", "phys":` 分支）。
  3. 在 `combat_test.go` 里新增测试：
     - PK 模式下，AOE 打中范围内的两个玩家。
     - 非 PK 模式下，AOE 只打怪物。
     - 主目标在 AOE 半径边缘、刚好在射程内时，一定会被打中。
  4. `TestAOESpendsMPOnce` 必须仍然通过。
- **验收**：`go test ./internal/game -run 'AOE|Splash'` 通过。
- **结果**：`splashMonsters` 改名为 `splash(e, target, skill, mult, now)`，主目标必中一次，范围内怪物全中，范围内其他玩家仅当 `pvpBlock` 允许时才中，排除自己/NPC/`Invulnerable`/死亡实体；新增 `TestAOESplashPlayers`（102/202/302 × PK 开/关，6 子测试）与 `TestAOESplashRespectsSafeZone`；`go test ./internal/game -run 'AOE|Splash'` 与 `go vet ./... && go test ./...` 全过。改了 `server/internal/game/combat.go`、`combat_test.go`。实际跑的模型：GPT sub2api-gpt61/gpt-6.1-sol。

### [x] 3. 技能特效跟着技能走，特效半径等于判定范围
- **原因**：`client/godot/scripts/game/player_controller.gd` 的 `trigger_mu_skill()` 用 `match slot:` 按槽位编号播特效：
  - 1 号键：旋风斩；2 号键：回旋斩；3 号键：黑龙波，半径约 7.8 格；4 号键：五支箭。
  - 服务端技能是按槽位轮流分配的。比如剑士按 3 号键，画面是全屏黑龙波，服务端执行的却是 101，单体攻击。
- **要做**：
  1. 用 `ServerRules.slot_skill_id()` 取出技能 id，再按技能数据选特效：
     - `aoe == true`：以施法者为中心播放圆环或刀轮，半径等于 `ServerRules.skill_range(id) * GameConfig.TILE`。`_vfx_twisting_slash` 和 `_vfx_evil_spirit` 改成接收半径参数。
     - 单体 `phys`：从施法者到目标播刀光，复用 `map_world._spawn_slash_vfx`。
     - 单体 `magic` 或远程：向目标发射投射物，复用 `_vfx_triple_shot` 的箭矢，只发一支。
     - `buff` / `heal`：在自身或目标身上播光环。
  2. 特效的选择可以放进 `assets/class_visuals.json`，按技能 id 配置，没有配置时用上面的默认规则，沿用 `ClassVisuals` 现有的 fallback 写法。
  3. 更新 `tests/combat_effects_verify.gd`，它目前按槽位调用 `_vfx_*`。
- **验收**：每个职业的每个技能，特效半径都和 `skill_range` 一致。写一个测试逐个技能断言。
- **结果**：特效改由技能 id 驱动：`trigger_mu_skill` 先取 `slot_skill_id()`，再调新增 `skill_vfx_spec()`/`play_skill_vfx()`——AOE 用 TorusMesh 圆环（外径恰好 `skill_range * TILE`）、近战 phys 复用 `_spawn_slash_vfx`、单体 magic/远程发一支投射物到真实目标、buff/heal 播光环；`_vfx_twisting_slash`/`_vfx_evil_spirit` 改为接收半径参数；`map_world._send_skill` 把真实目标位置记进 `skill_vfx_target` 元数据。`class_visuals.json` 未动（按技能 id 配置是可选项，默认规则已够用）。新增 `skill_vfx_range_verify.gd` 逐技能断言特效半径 == `skill_range`；`combat_effects_verify`（.tscn）、`skill_labels_test`、`game_feel_verify`、`game_feel_batch2_verify` 全过。改了 `player_controller.gd`、`map_world.gd`（1 处元数据）、`combat_effects_verify.gd`。实际跑的模型：GPT sub2api-gpt61/gpt-6.1-sol。

### [x] 4. 一个技能只占一个槽位
- **原因**：`server_rules.gd` 的 `slot_skill_id()` 用 `order[(slot-1) % order.size()]`，剑士只有 2 个技能，却会出现在 4 个槽位上。
- **要做**：
  1. 当 `slot > order.size()` 时返回 0。
  2. `scripts/ui/mu_hud.gd` 遇到技能 id 为 0 的槽位时显示为空，并禁止点击。
  3. `trigger_mu_skill` 和 `request_skill` 遇到 id 为 0 时直接返回，不发请求，也不播特效。
  4. 检查 `tests/skill_labels_test.gd` 和 `tests/hud_mobile_verify.gd`，如果它们断言过"4 个槽位都有技能"，按新规则修改。
- **验收**：剑士只有 2 个可用技能键，魔法师和妖精各 3 个。
- **结果**：`slot_skill_id()` 不再取模循环，`slot > order.size()` 返回 0（`slot_skill_name` 空槽返回 ""）；空槽在 HUD 上显示为空且禁用点击（触屏与 _process 刷新均处理）；`trigger_mu_skill`、`request_skill`、`request_aimed_skill`、`cast_skill` 遇 id 0 直接返回，不发请求、不播特效；dash（槽 5）不受影响。剑士 2 键、魔法师/妖精各 3 键。另：`game_feel_verify` 里 hit-stop 缓冲断言原用 KEY_4（剑士空槽），按新语义改用 KEY_2，断言意图（缓冲后恰好施法一次）不变。`skill_labels_test`、`hud_mobile_verify`、`game_feel_verify`、`game_feel_batch2_verify` 全过。改了 `server_rules.gd`、`mu_hud.gd`、`player_controller.gd`（空槽 early return 部分）、`map_world.gd`（空槽 early return 部分）、`skill_labels_test.gd`、`hud_mobile_verify.gd`、`game_feel_verify.gd`。实际跑的模型：GPT sub2api-gpt61/gpt-6.1-sol。

---

## P1：操作手感（对标王者荣耀）

### [x] 5. 技能范围指示器和取消施法
- **现状**：`mu_hud.gd` 里已经有 `_skill_aim` 拖动瞄准（见 `game_feel_batch2_verify.gd` 中的手势测试），但没有范围圈，也没有取消施法的区域。
- **要做**：
  1. 按住技能键时，在角色脚下画出射程圈，半径等于 `skill_range`。AOE 技能另外画出作用范围；方向技能画一个扇形或箭头。
  2. 拖动时在屏幕上方显示"取消施法"区域，松手时如果在这个区域里就不施法。
  3. 点按（不拖动）的行为保持不变，仍然自动选目标并施法。
- **验收**：在 `game_feel_batch2_verify.gd` 中加入两个用例：拖到取消区域松手时 `world.casts` 不增加；指示器的半径等于技能射程。
- **结果**：新增 `skill_range_indicator.gd`（继承 `skill_aim.gd`，无 class_name）：按住技能键在角色脚下画射程圈，半径 `skill_range * TILE`；AOE 另在瞄准点画作用范围圈；方向技能画箭头；拖动时屏幕上方显示"取消施法"区（宽 50%、高 max(64px, 14% 视口)），松手在区内即取消（以松手坐标为准，触屏纯松手取消也成立）；空槽（id 0）不显示指示器、不施法；点按行为不变。`mu_hud.gd` 只改 1 行（`_skill_aim` 改 preload 新脚本）。`game_feel_batch2_verify` 22 PASS 0 failures（含两新用例：取消区松手 `world.casts` 不变、指示器半径等于射程；另有 AOE 圈、空槽、点按不变、拖回取消、200ms 缓冲等用例）；`combat_effects_verify`（.tscn）PASS。注：`game_feel_verify` 在 VM 上抖动（同轮 0 failures 与 2 failures 交替，均为 30–65ms hit-stop/flash 短定时断言），与 item 5 无关（该测试不引用 mu_hud/skill_aim），待 Mac 真机仲裁；真机触屏外观未验。改了 `skill_range_indicator.gd`（新建）、`mu_hud.gd`、`game_feel_batch2_verify.gd`。实际跑的模型：GPT sub2api-gpt61/gpt-6.1-sol。

### [x] 6. 普攻目标优先级
- **要做**：
  1. 普攻键在没有锁定目标时，自动选择射程内最近的敌人。
  2. 在设置里提供"优先怪物"和"优先玩家"两种选项，默认优先怪物。把设置存到 `user://` 下现有的设置文件里，先用 grep 找到现有设置的读写位置。
  3. 优先玩家时，只选择 `pvpBlock` 允许攻击的玩家。客户端没有完整规则，可以先只排除同队成员和安全区里的玩家，服务端拒绝时提示原因。
- **验收**：写测试分别覆盖两种设置的选择结果。
- **结果**：新增 `attack_players_first` 设置（默认 false = 优先怪物），存现有 `user://settings.cfg`，断线时清除 PK/队伍状态；`map_world.gd` 新增共享 `choose_attack_target()` / `player_attack_allowed()` / `request_basic_attack()`，玩家目标在同队、任一方在安全区、PK 关闭或地图未知时均排除（未知地图 fail closed，安全区表与 `server/configs/server.yaml` 镜像）；HUD 加 112×44 优先级切换按钮，现有攻击键改走共享选择器。`target_priority_verify` 8/8 PASS；`game_feel_batch2_verify` 0 failures。注：服务端 `pvpBlock` 仍是最终裁决；PK 关闭时保守拒绝玩家目标（协议未暴露自卫过期）。改了 `game_app.gd`、`map_world.gd`、`mu_hud.gd`，新增 `target_priority_verify.gd`。实际跑的模型：GPT sub2api-gpt61/gpt-6.1-sol。

### [x] 7. 移动优先打断后摇
- **要做**：核对第 1 项修复后的整体行为：
  - 出招前 60%：不能移动。
  - 出招后 40%：推摇杆立刻打断并开始移动。
  - 技能施法同样遵守这条规则。
  - 用 `GameFeel.hit_stop` 时 `Engine.time_scale = 0`，确认此时输入会被缓冲，而不是丢失。
- **验收**：在 `swing_lock_verify.gd` 中补充技能施法和 hit stop 两个场景。
- **结果**：四条行为全部核对通过，无需改代码，只补了测试（+84 行）：出招前 60% 不能移动；出招后 40% 推摇杆当物理帧打断并移动；技能施法同样遵守（受 `MAX_SWING_LOCK` 限制）；`hit_stop`（`time_scale = 0`）期间按键输入被缓冲（`pending_slot=1`，不提前施法/移动），恢复后恰好施法一次，摇杆保持随后在后摇结束移动。`swing_lock_verify` 23 PASS（恢复移动延迟普攻 16ms/技能 13ms），`game_feel_verify`、`game_feel_batch2_verify`、`combat_effects_verify` 全过。只改了 `tests/swing_lock_verify.gd`。实际跑的模型：GPT sub2api-gpt61/gpt-6.1-sol。

---

## P2：加载

### [x] 8. 登录前后台预加载，并改成并行加载
- **原因**：登录前，`scripts/game/static_game_data.gd` 只读 5 个 JSON 文件。地图资源要等进图时才由 `scripts/game/map_loading.gd` 的 `load_world()` 加载：
  - 清单在 `assets/transition_resources.gd`，一共 111 个路径。
  - 加载方式是一次只发一个请求，等它完成再发下一个，完全串行。
  - 勇者大陆（lorencia）有 59 个资源，磁盘上约 222 MB；公共资源 17 个，约 112 MB。
- **要做**：
  1. 新建 autoload 或者扩展 `StaticGameData`，登录界面出现时就对 `common` 和上次所在地图的资源发起 `ResourceLoader.load_threaded_request`。
     - 上次所在地图记录在 `user://` 里，没有记录时用 lorencia。
     - 加载完成后的资源要保存在数组里，因为 ResourceLoader 的缓存是弱引用，不保存就会被释放。
  2. 改成并行加载：同时最多 4 个请求，用一个队列来调度。
  3. 登录界面的进度条要显示这部分的加载进度，但登录按钮不需要等它加载完。
  4. `map_loading.gd` 的 `load_world()` 对已经加载好的资源直接使用，不再请求。
  5. 不要一次性预加载 5 张地图：它们一共 619 MB，Android 设备放不下。
- **验收**：
  - 写一个测试脚本，模拟登录界面停留 N 秒后再进图，记录 `load_world` 的耗时。
  - 在 `client/godot/tests/` 下写一份报告，对比改前和改后的进图时间。
- **结果**：`StaticGameData` 增加 4 路并行 `load_threaded_request` 队列（强引用缓存，common + 上次地图默认 lorencia，登录界面即开始），登录进度条显示地图资源进度但登录按钮不等它；`load_world()` 复用已加载资源零新请求。实测 lorencia：停留 5 秒后进图 5347ms → 206ms（暖加载零新请求，我独立重跑 198ms）；停留 0 秒 5945ms → 约 2.6–3.4 秒（VM 抖动 ±30%）。注意：改前基线只留存 59 个资源、改后 77 个（改前 18 个模型因旧 import 缓存被跳过，修缓存后才齐），所以 5 秒档的提升不全归功于并行，但暖加载 206ms 是实测。`preload_parallel_verify`、`preload_world_cache_verify`、`preload_login_verify`、`game_feel_verify` 全过。改了 `static_game_data.gd`、`map_loading.gd`、`login_ui.gd`，新增两个测试与 `PRELOAD_PARALLEL_REPORT.md`。实际跑的模型：GPT sub2api-gpt61/gpt-6.1-sol。

### [ ] 9. 进图只剩实例化
- **要做**：在第 8 项完成后，分析 `map_world.gd` 的 `_ready` 和 `_load_map_data`，把生成场景以外的工作也提前到预加载阶段，比如 JSON 解析和材质预编译。
- **验收**：预加载完成后进图耗时小于 1 秒，并把测量结果写进报告。
- **结果（部分完成，未达验收）**：墙矩形展开移入 JSON 预加载（`static_game_data.gd` 新增 `wall_tables` + `expand_walls()`，`_load_map_data` 直接拷贝缓存表、未预加载时回退现场展开）；`mu_hud.gd` 也走 item 8 的 4 路预加载队列。实测（同 VM、xvfb + gl_compatibility）：总耗时 9647ms → 6039–6237ms；CPU 侧进图 load_world 91ms + instantiate 0.7ms + _ready 878ms ≈ 0.97 秒，已压进 1 秒；但首帧渲染 5.3 秒、第二帧 3.7 秒占大头——llvmpipe 软件渲染成本，材质预热实验反而让 transition 超时（已回退）。结论：<1 秒验收（按含首帧计）在本 VM 上无法靠预加载达成，需 Mac 真机重测首帧（或后续拆 HUD 构建/降场景复杂度）。`preload_entry_verify` 仅 <1 秒断言失败，其余全过；`preload_login_verify`、`preload_parallel_verify`（5 秒停留进图 210ms）、`preload_world_cache_verify`、`game_feel_verify`、`game_feel_batch2_verify`、`transition_verify`、`combat_effects_verify`（.tscn）全过。改了 `static_game_data.gd`、`map_world.gd`，新增 `preload_entry_verify.gd` + `PRELOAD_ENTRY_REPORT.md`。实际跑的模型：GPT sub2api-gpt61/gpt-6.1-sol。

---

## P3：玩法（对标奇迹）

### [x] 10. 打开翅膀显示
- **现状**：`scripts/game/entity_view.gd` 的 `_attach_mu_wings()` 开头有一个提前的 `return`，大约在第 1075 行，所以翅膀从不显示。
- **要做**：
  1. 用 `git log -S "_attach_mu_wings"` 查出当初为什么关掉。如果是因为性能或模型有问题，先修好再打开。
  2. 只有装备了翅膀的玩家才显示翅膀。翅膀物品 id 在 `classes.yaml` 的 wings 字段里：剑士 403，魔法师 402，妖精 401。
- **验收**：装备翅膀后能看到翅膀，卸下后翅膀消失，并测量帧率没有明显下降。
- **结果**：查到翅膀是 commit `b2e0bbc`（2026-11-04，用户决定）关掉的：`blend_add` 翅膀膜材质在软件渲染下渲成白板。修法：删掉 `_attach_mu_wings()` 开头的提前 `return`，并把 additive shader 路径换成 GLB 自身材质的不透明 `StandardMaterial3D` 拷贝（MIX、双面、emission 0.3）；本地按 `inventory.equip["wings"].tplId` 读取、换装即时刷新，远程走 AOI `wings` 字段；仅 kind-0 玩家且 tplId 401/402/403 才显示。另修一处 Pi 初版缺陷：翅膀曾以世界单位挂在已缩放的 `_model` 下、浮在头顶 1.03m（8.55m 宽），改为 counter-scale（`wing_root` 位置与缩放除以 `_model.scale.x`），现翅膀 y [1.41, 2.78]、3.56m 宽，贴背挂载。脚本开销不变（`_sync_wings` ~1.3µs）；llvmpipe 帧率抖动大、无法定论，需 Mac 真机复核。`wings_verify`、`game_feel_verify`、`game_feel_batch2_verify`、`combat_effects_verify` 全过。改了 `entity_view.gd`、`map_world.gd`（1 行）、新增 `wings_verify.gd`。实际跑的模型：GPT sub2api-gpt61/gpt-6.1-sol。

### [x] 11. 转职
- **要做**：
  1. 在 `classes.yaml` 中增加转职关系：`advanceFrom`、需要的等级、需要完成的任务 id。职业 id 4–6 分别对应剑圣、魔导师、圣射手。
  2. 服务端在 `validateCatalog` 中加入校验，并新增"转职 NPC 对话"或"转职任务"的处理。
  3. 转职以后，技能列表和属性成长按新职业计算。`recompute` 已经按 `classOf` 计算，确认新职业能正常生效。
  4. 后台 `/admin/api/classes` 要支持编辑新的字段。
  5. 客户端的 `class_visuals.json` 为新职业添加条目，没有美术资源时使用 `default`。
- **验收**：服务端测试覆盖等级不足、任务未完成、转职成功三种情况；`admin_content_test.go` 仍然通过。
- **结果**：`classes.yaml` 增加 4–6 职业（剑圣/魔导师/圣射手，`advanceFrom`/`advanceLevel: 150`/`advanceQuestId: 3`），转职走任务 3 完成后的 NPC 3（酒吧老板）对话；`validateCatalog` 校验转职关系（未知父职业/等级/任务、环、孤儿、歧义目标均拒绝）；`recompute` 按新职业曲线重算，属性/自由点/技能保留，祖先技能与装备/翅膀权限继承；`/admin/api/classes` 支持新字段；catalog 已重生成（`TestBundledCatalogMatchesConfigs` 通过）；`class_visuals.json` 为新职业加了沿用父职业外观的条目。`go vet ./... && go test ./...` 全过。改了 `server/configs/classes.yaml`、`content.go`、`inventory.go`、`town.go`、`admin_content_test.go`、新增两个转职测试、`client/godot/assets/catalog.json`、`client/godot/assets/class_visuals.json`、`server/internal/game/combat.go`（1 行 `allowsClass` 走 catalog）。实际跑的模型：GPT sub2api-gpt61/gpt-6.1-sol。

### [x] 12. 自动挂机和任务寻路
- **要做**：
  1. 先 grep `auto`、`挂机`、`autoBattle`，确认现有程度。
  2. 挂机：开启后自动锁定附近的怪物、自动普攻、在技能冷却结束时放技能、低血量时自动喝药，并且限制在开启位置周围 N 格以内活动。
  3. 任务寻路：点击任务追踪栏后，用 `GridPathfinder` 自动走到任务 NPC 或任务怪所在的区域。如果需要跨地图，先走到传送点。
- **验收**：写客户端测试覆盖挂机的选怪、放技能和范围限制，以及任务寻路到达目标格子。
- **结果**：新增 `auto_adventure.gd`：挂机自动锁怪（复用 item 6 的 `choose_attack_target()`）、普攻、技能冷却结束放技能、HP < 40% 自动喝药（1 秒节流）、限制在开启点周围 8 格（切比雪夫）内活动，寻路避开传送点；死亡/断线/位移/手动输入时停止。任务寻路：点追踪栏用 `GridPathfinder` 走到 NPC/怪区，跨地图先走传送点、进图后按 `GameApp` 元数据续跑；HUD 加 112×44 挂机开关，追踪栏点击开始寻路（无目标时回落任务面板）。`auto_navigation_verify` 15/15 PASS；`target_priority_verify` 8/8 PASS；`game_feel_batch2_verify` 0 failures（60% 风口规则 intact）。注：寻路坐标只覆盖当前 3 个内置任务；挂机技能/喝药为离线客户端入口验证，非联机端到端。改了 `map_world.gd`、`player_controller.gd`（手动摇杆输入取消挂机）、`mu_hud.gd`，新增 `auto_adventure.gd`、`auto_navigation_verify.gd`。实际跑的模型：GPT sub2api-gpt61/gpt-6.1-sol。

### [x] 13. 装备强化、追加、镶嵌
- **要做**：
  1. 阅读 `client/godot/tests/ENHANCE_CHAOS_REPORT.md` 以及服务端相关代码（grep `enhance`、`chaos`、`socket`），列出已实现和缺少的功能。
  2. 只补齐缺少的部分。优先级：强化 +1 到 +15 的成功率与失败惩罚，然后是追加属性，最后是镶嵌。
  3. 所有数值都放进 YAML 配置，并且能在后台编辑。
- **验收**：在服务端测试中，用固定的随机数种子覆盖成功和失败两种结果。
- **结果**：先读报告列出已实现/缺少：已有祝福 +0–5（100%）、灵魂 +6–8（50%，失败 −1，保底 +6）、上限 +9、混沌翅膀、卓越属性；缺少 +10–15、追加、镶嵌，且数值全硬编码、后台改不了。本项补齐：新建 `server/configs/upgrades.yaml`（27 条规则）——强化到 +15（+7–9 50% 失败回 +6/+6/+7；+10–15 成功率 45%→20%，失败回 +0，1–6 万金，+3/级）；7 档追加（生命宝石 204，50%，5 千金，+4–28，失败保档）；5 孔镶嵌（种子宝石 205，70%，1 万金，每孔 +5，顺序填充，失败保孔）。追加/镶嵌以 `add:N`/`socket:N` 存进现有卓越码，无新数据库列；后台新增 `upgrades` 表（`/admin/api/upgrades`，热重载，catalog 广播）；catalog 已重生成；客户端 `enhance_ui.gd` 改读 catalog 规则（去 +9 上限、去硬编码概率）。服务端测试用固定 PCG 种子（1–32）覆盖成功与失败分支；`go vet ./... && go test ./...` 全过，`enhance_chaos_verify` 0 失败。仍缺：镶嵌卸下/替换、多类种子、套装组合；宝石 204/205 暂无掉落/商店来源。补：全量回归发现 204/205 入 catalog 后缺图标，`bag_equip_verify` 挂 2 项（icon 204/205），已补 GPT 官方生成图标 `item_204.png`（绿宝石生命）/`item_205.png`（青色种子球）+ manifest 条目，`bag_equip_verify` 回到 0 failures。改了服务端 `gear.go`、`gear_upgrade.go`（新）、`catalog.go`、`content.go`、`inventory.go`、`admin.html`、`admin_content.go`、`items.yaml`、`upgrades.yaml`（新）、catalog、`enhance_ui.gd` 与测试。实际跑的模型：GPT sub2api-gpt61/gpt-6.1-sol。

---

## 收尾

### [x] 全量回归
- 服务端：`go vet ./... && go test ./...`。
- 客户端：`game_feel_verify`、`game_feel_batch2_verify`、`swing_lock_verify`、`combat_effects_verify`、`quest_verify`、`shop_verify`、`skill_labels_test`、`bag_equip_verify`、`hud_mobile_verify`、`preload_login_verify`。
  - `hud_mobile_verify` 和 `preload_login_verify` 两个测试加起来大约需要 400 秒。
- **结果**：服务端 `go vet` 干净、`go test ./...` 全部 ok；客户端 10 个测试全部通过（game_feel 0、batch2 0、swing_lock PASS、combat_effects .tscn PASS、quest 0、shop PASS、skill_labels PASS、bag_equip 0、hud_mobile PASS、preload_login PASS）。回归中发现 item 13 的 204/205 缺图标致 `bag_equip_verify` 挂 2 项，已补 GPT 生成图标并提交 0842df9，复测 0 failures。

### [x] 汇报
用中文写一份汇报，放在 `docs/ROADMAP_REPORT.md`。每一项写明改前和改后的行为、改了哪些文件、测试结果。没完成的项要写清楚卡在哪里。
- **结果**：`docs/ROADMAP_REPORT.md` 已写（12 项逐项 + 全量回归 + 未完成/待验清单）。
