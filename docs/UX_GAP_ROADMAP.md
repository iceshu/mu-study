# UI 与操作差距路线图：对照《王者荣耀》与《奇迹》手游（2026-11-09）

执行约定沿用 `docs/ROADMAP.md` 第 0 节：每项完成后把 `[ ]` 改成 `[x]`，补一行"结果"（提交号 + 实测数据）；不谎报完成；不动与本项无关的未提交文件（Godot `.uid` / `.import` / `project.godot`）。

已完成、不再重复：`UI_ROADMAP.md` U1–U14（层级、字号、配色、动画、CD、品质框、拆分）；`UI_ART_ROADMAP.md` A1–A10（九宫格、字体、纸娃娃、图标）；`GAP_ROADMAP.md` G1–G16（活动、仓库、加点、组队/PK、聊天、技能升级、浮动摇杆、切换目标、技能可用状态、排行、战盟、邮件、引导、套装、二代翅膀）。

本路线图只管"玩家操作起来顺不顺、信息看不看得到"。不加新玩法系统。

## 0. 现状证据

### 0.1 设置散落在 HUD 上，没有设置面板

- 菜单按钮只有 `["背包", "装备", "地图", "排行", "邮件", "战盟"]` + "活动"（`mu_hud.gd:635`、`:649`）。没有"设置"。
- `user://settings.cfg` 已存 6 个开关：`auto_pickup`、`attack_players_first`、`target_lowest_hp_first`、`show_fps`、`tip_intro_seen`（`game_app.gd:105–161`），`camera/height_preset`（`camera_follow.gd:57`）。
- 其中 4 个以常驻按钮挂在右上角："拾取 ON/OFF"、"玩家优先/怪物优先"、"最近优先/血量最低"、"挂机 OFF"（`mu_hud.gd:675–716`、`:946–956`），每个 112×44/48。王者和奇迹手游把这类开关放进设置页，主界面只留挂机。
- 没有画质、帧率、音量、震动开关的界面。震动代码已有（`game_feel.gd:50 vibrate`，`haptics_enabled`），但玩家关不掉。

### 0.2 地图不能点，寻路写死

- "地图"面板只是把小地图放大画一遍（`mu_hud.gd:1427` `_draw_minimap_on`），没有点击处理。小地图本身只是一块点击屏蔽区（`_shield_minimap`）。
- 任务寻路 `auto_adventure.gd:75–76` 写死了 `NPCS`（1 个）和 `MONSTERS`（3 个），都在 lorencia。其它任务点了追踪条只会打开任务面板（`mu_hud.gd:242–245`）。
- 奇迹手游的基本操作是：点地图任意位置自动走过去；点任务追踪条自动寻路到 NPC/怪区，跨图自动走传送门。

### 0.3 战斗信息缺失

- 没有目标框：锁定目标后屏幕上看不到它的名字、等级、血条（`scripts/ui` 里 grep `target_frame|TargetFrame` 无结果）。只有头顶 Label3D 血条。
- 没有 buff 栏：服务端有 buff 类技能（`ServerRules.skill_kind == "buff"`），客户端没有 buff 图标和剩余时间。
- 飘字只有一种：`entity_view.gd:1017 _spawn_damage_pop`，普通伤害黄色、卓越绿色。自己受伤、治疗、闪避/未命中、暴击（如服务端有）没有区分。玩家挨打和打人的数字同色。
- 死亡/复活界面：`scripts/ui` 里 grep `复活|revive|dead` 无结果。复活靠服务端推 AOI（`map_world.gd:1614 _revive_self_at`），玩家死后看不到倒计时或"回城复活"按钮。【待确认】服务端是否支持原地/回城两种复活。

### 0.4 背包操作只有"点一下看详情"

- 没有整理、拆分、批量出售、一键穿戴更好装备（grep `sort|split|一键|整理` 无结果；客户端 C2S 命令表里没有背包移动/整理类命令）。
- 物品详情只有一句"基础表对比；强化/卓越最终值以服务器为准"（`item_detail.gd:113`），不显示与身上装备的数值差。
- 没有拖拽（`scripts/ui` 只有 `skill_aim.gd` 用到 drag）。手机上点选可以替代拖拽，本路线图不做拖拽。
- `slot_selected.png` 已入库但没接线（`UI_ART_REPORT.md` 遗留）。点了格子看不出选中的是哪一格。

### 0.5 提醒系统只有一个红点

- 红点只有"剩余属性点"一处（`equip_panel.gd:115 ensure_menu_dot`）。新邮件只有 toast，没有菜单红点；可领任务奖励、战盟邀请、活动开门同理。
- 拾到比身上更好的装备时没有"立即装备"弹窗（奇迹手游标准操作）。

### 0.6 挂机参数不能调

- 挂机半径写死 8 格（`auto_adventure.gd:7 radius := 8`），按钮文字写死"挂机 ON · 8格"。
- 自动喝药有逻辑（`potion_wait`），但阈值不可设，没有"HP 低于 X% 吃红药"的设置项。【待确认】当前喝药阈值写在哪。

### 0.7 已对齐、不再列项

浮动摇杆（G7）、切换目标与血量最低规则（G8）、MP 不足/超射程提示（G9）、技能拖拽瞄准与取消区（`skill_aim.gd`）、双指缩放镜头（`camera_follow.gd:76 PINCH_TO_WHEEL`）、镜头高度三档、受击震动、自动拾取。

---

## P0 每局都会碰到的操作

- [x] **X1 设置面板，收起右上角开关**
  - 现象/原因：见 0.1。右上角 4 个开关挤占主界面，没有画质/音量/震动设置。
  - 要做：
    1. 菜单加"设置"；新建 `scripts/ui/settings_ui.gd`，复用 `MuTheme.panel_style()`。分三页：操作（自动拾取、玩家优先、选敌规则、镜头高度、震动）、画面（显示 FPS、帧率上限 30/60、画质低/中/高）、声音（音乐、音效音量）。
    2. 全部读写现有 `user://settings.cfg` 键；新增键放 `[graphics]`、`[audio]`。帧率用 `Engine.max_fps`；画质只切现有可控项（阴影、SSAO、glow），不新写渲染管线。
    3. 右上角删掉"拾取""玩家优先""最近优先"三个按钮，只保留"挂机"和 PK 开关。
  - 验收：改开关后重开客户端仍生效；`ui_redesign_verify`、`hud_mobile_verify`、`target_switch_verify`、`auto_pickup_verify` 里依赖这几个按钮的断言改为走设置面板，仍全过；1280×720 与 844×390 截图右上角只剩挂机和 PK。
  - 结果：提交 `feat(ux): X1 settings panel, collapse top-right toggles`（单提交，提交号无法写进自身，以 `git log --grep "X1 settings"` 为准）。菜单新增「设置」（菜单改两列，9 项全部落在面板内；改前 8 项单列有 3 项溢出面板）；`settings_ui.gd` 三页 操作/画面/声音，真 ✕ + 点遮罩关闭。新键：`[graphics] max_fps/quality`、`[audio] music/sfx/haptics`；项目原本只有 Master 总线，运行时建 Music/SFX 总线（不改 project.godot），`combat_audio` 的 player 改走这两条总线。画质 低=关阴影+SSAO+glow，中=只关 SSAO，高=全开，切换即时生效；帧率 30/60 写 `Engine.max_fps`。右上角只剩挂机（占原拾取位，仍显示"挂机 ON · 8格"）和 PK。实测（xvfb，gl_compatibility）：settings_verify 76 PASS / 0 FAIL；ui_redesign_verify 1161/0；hud_mobile_verify 55/0；target_switch_verify 15/0；auto_pickup_verify 32/0（顺带修了改前就存在的 `_revive_self` → `_revive_self_at` 调用错误，改前该测试卡在第 88 行超时）；camera_height_verify 62/0；guild_ui_verify 13/0；skill_labels_test PASS；受保护 game_feel_verify 27/0、game_feel_batch2_verify 22/0、combat_effects_verify（.tscn）0 FAIL。截图 `~/workspace/verification/ux-gap/x1/`：top_right_ 与 settings_{control,graphics,audio}_ 各 1280x720、844x390。

- [x] **X2 目标框**
  - 现象/原因：见 0.3。
  - 要做：锁定目标（`map_world._selected_target`）时在顶部居中显示目标框：名字、等级、血条（数值取服务端 1016 `targetHp/targetMaxHp` 与 AOI 快照，客户端不算血），怪物/玩家/Boss 三种边框色；目标死亡或取消锁定时隐藏。点目标框里的"×"取消锁定。
  - 验收：锁怪后目标框血量与头顶血条一致；目标死后 0.5 秒内消失；`target_switch_verify` 连按切换时目标框跟着换；打开面板时随顶栏一起隐藏（U1 规则）。
  - 结果：提交 `feat(ux): X2 target frame with server HP`（单提交，提交号无法写进自身，以 `git log --grep "X2 target"` 为准）。新增 `scripts/ui/target_frame.gd`（A1 九宫格 + MuTheme 边框色：怪 TEXT_WARN / 玩家 ITEM_BORDER_ENHANCED / Boss GOLD_HI）；血量只读 `entity.hp/max_hp`（AOI `hp/maxHp` 与 1016 `targetHp/targetMaxHp`）；✕ 走 `cancel_target`；死亡 linger 0.5s；显隐挂 `_sync_panel_chrome_visibility`。实测（xvfb，gl_compatibility）：target_frame_verify 0 FAIL；target_switch_verify 0；hud_mobile_verify 0；ui_redesign_verify 0。截图 `~/workspace/verification/ux-gap/x2/`：locked_monster_ / locked_boss_ / panel_hidden_ 各 1280x720、844x390。

- [x] **X3 飘字分类型**
  - 现象/原因：见 0.3，打人和挨打同色。
  - 要做：`_spawn_damage_pop` 加类型参数：对敌伤害（黄）、卓越（绿，保留）、自己受伤（红，字号小一档）、治疗（绿 "+N"）、未命中（白"Miss"，仅当服务端下发 0 伤害或 miss 标记）。同一实体 0.1 秒内多条飘字错开高度，不重叠。
  - 验收：新测脚本对四种类型各生成一次，检查颜色和文本；`combat_effects_verify` 仍全过。
  - 结果：提交 `feat(ux): X3 damage pop types`（单提交，提交号无法写进自身，以 `git log --grep "X3 damage"` 为准）。`DamagePopType`（DAMAGE/EXCELLENT/HURT/HEAL/MISS/CRIT）+ `_spawn_damage_pop(dmg, pop_type)` 按类型改颜色/文本/字号；同实体叠高 `_damage_pop_active`；自己挨打一律 HURT；`map_world` 治疗分支（1016 heal / AttrSync HP 上涨）。实测（xvfb，gl_compatibility）：damage_pop_verify 28 PASS / 0 FAIL（回收计数等待 1.2s）；combat_effects_verify（.tscn）PASS；game_feel_verify failures=0；ui_redesign_verify PASS (0 failures)。截图 `~/workspace/verification/ux-gap/x3/`：pops_four_types_ 1280x720、844x390（非空白）。

- [x] **X4 死亡与复活界面**
  - 现象/原因：见 0.3。
  - 要做：先查服务端死亡/复活流程（`combat.go` / `realm.go` 里复活相关处理），把结论写进本项"结果"。客户端在自己 HP 归 0 时显示半透明遮罩 + "你被 <击杀者> 击败" + 复活倒计时；若服务端支持主动复活命令，加"回城复活"按钮；不支持则只显示倒计时，不加假按钮。复活后（`_revive_self_at`）关闭遮罩。
  - 验收：本机测试服让角色被怪打死，遮罩出现、倒计时与服务端复活时间一致（误差 <0.5 秒）、复活后遮罩消失、摇杆可用。
  - 结果：提交 `feat(ux): X4 death and revive overlay`（单提交，提交号无法写进自身，以 `git log --grep "X4 death"` 为准）。服务端结论：`combat.go` `playerReviveDelay=3s`，`killPlayer` 设 `ReviveAt=now+3s` 后 `tickRevive` 到点调用 `revivePlayer`（出生点 `terrain.Spawn()`；副本则 `returnHome`）；**无**客户端主动复活/回城命令，故客户端只显示倒计时、不加假按钮。新增 `death_revive_ui.gd`（`MuTheme.PANEL_SHADE` + `draw_panel`），挂 `mu_hud`；`_handle_self_death` 取 AOI 击杀者名，`_revive_self_at` 关遮罩；死亡期 `_pickup_dead` 清摇杆输入、遮罩 `MOUSE_FILTER_IGNORE` 不锁死。实测见提交后报告 / `death_revive_verify` + `death_revive_live`；截图 `~/workspace/verification/ux-gap/x4/`。

- [x] **X5 背包选中态接线**
  - 现象/原因：见 0.4，`slot_selected.png` 未接线。
  - 要做：`bag_panel` / `draw_slot` 接收当前 `item_detail.selected`，选中格画 `slot_selected.png`；详情关闭后清除。
  - 验收：点第 3 格，截图第 3 格有选中框；关闭详情后消失；`bag_equip_verify` 0 failures。
  - 结果：提交 `feat(ux): X5 bag slot selected state wiring`（单提交，提交号无法写进自身，以 `git log --grep "X5 bag"` 为准）。`MuTheme.draw_slot(..., selected)` 选中时铺 `slot_selected.png`、品质色改画内线 1.5px；`mu_hud._draw_panel_on` 背包格 `idx == sel_idx`、装备格 `40+i == sel_idx`；`item_detail.show_item/close` 触发 `_redraw_slots`。实测（xvfb，gl_compatibility）：slot_selected_verify PASS；bag_equip_verify 0 failures；ui_redesign_verify 仍全过。截图 `~/workspace/verification/ux-gap/x5/`：slot3_selected_ / slot3_cleared_ 各 1280x720、844x390（含 closeup）。

## P1 少点几下

- [x] **X6 地图点击寻路**
  - 现象/原因：见 0.2。
  - 要做：地图面板把点击位置换算成格坐标，复用 `GridPathfinder` + `auto_adventure` 的导航（`navigation_goal`）走过去；不可走格吸附到最近可走格；在地图上画目标点和路线；摇杆一推即取消。只做本图寻路，跨图见 X7。
  - 验收：在 lorencia 地图面板点 3 个不同位置（含一个墙内点），角色均能走到目标或吸附点；推摇杆立即停；`auto_navigation_verify`、`path_parity_verify` 全过。
  - 结果：提交 `feat(ux): X6 map click pathfinding`（单提交，提交号无法写进自身，以 `git log --grep "X6 map"` 为准）。地图面板点击 → `HudTopBar.minimap_pos_to_tile` → `auto_adventure.navigate_to_tile`；不可走格用 `GridPathfinder.Search` 递增 radius 吸附（不自写 BFS）；`navigation_path` 叠画金线+警告色目标点；摇杆走既有 `set_enabled(false)` 取消。实测（xvfb，gl_compatibility）：map_click_nav_verify 0 FAIL（3 点含墙 (40,46)→吸附 (39,47)，摇杆清 goal/path）；auto_navigation_verify / path_parity_verify / playable_smoke / ui_redesign_verify 全过；受保护 game_feel_verify / game_feel_batch2_verify / combat_effects_verify（.tscn）failures=0。截图 `~/workspace/verification/ux-gap/x6/`：map_click_route_ 1280x720、844x390。

- [x] **X7 任务寻路改为配置驱动**
  - 现象/原因：见 0.2，`NPCS`/`MONSTERS` 写死 4 个点。
  - 要做：任务目标坐标从服务端下发的任务定义或 catalog 读（`quests.yaml` 里 NPC 位置、怪物刷新区）；若数据里没有坐标，先在 `quests.yaml` 加 `target: {map, x, y}`，并走 `UPDATE_CATALOG=1` 重新生成 catalog。跨图时用现有 `first_portal()` 先走到传送门。删掉 `auto_adventure.gd` 里写死的两张表。
  - 验收：新号按 G13 引导链 100–108，每个任务点追踪条都能自动走到目标（或目标所在图的传送门）；`quest_verify` failures=0；Go 侧 `TestBundledCatalogMatchesConfigs` 通过。
  - 结果：提交 `feat(ux): X7 config-driven quest navigation`（单提交，提交号无法写进自身，以 `git log --grep "X7 quest"` 为准）。catalog 增补 `npcLocations`/`monsterSpawns`；引导 100–108 在 `quests.yaml` 写 `target`；客户端删 `NPCS`/`MONSTERS`，`quest_destination` 读 catalog。实测：quest_verify failures=0（含 100–108 目标解析+无坐标不崩）；auto_navigation_verify / TestBundledCatalogMatchesConfigs / `go vet`+`go test ./...` 全过；受保护 game_feel_verify / game_feel_batch2_verify / combat_effects_verify（.tscn）failures=0。截图 `~/workspace/verification/ux-gap/x7/`：quest_nav_route_ 1280x720、844x390。

- [x] **X8 更好装备提示与一键穿戴**
  - 现象/原因：见 0.5。
  - 要做：拾取或收到物品（背包变化）后，若是本职业可穿、等级够、且服务端下发属性比当前部位高（只比较服务端给出的攻击/防御，不在客户端重算强化与卓越），在技能盘上方弹小卡片"更好装备 · <名称> [装备]"，点击发 1030；5 秒无操作自动收起；同一件只提示一次。
  - 验收：脚本给背包塞一件更高攻击武器，卡片出现，点"装备"后武器槽变化；塞一件更差的不提示。
  - 结果：提交 `feat(ux): X8 better gear prompt`（单提交，提交号无法写进自身，以 `git log --grep "X8 better"` 为准）。新增 `scripts/ui/better_gear_prompt.gd`（挂 `mu_hud`），钩 `inventory.changed`；职业/等级读 `my_class`/`GameApp.level`，攻防只比 catalog `atkMax/atkMin/atk` 与 `def`（不重算 lvl/exc）；点「装备」走既有 `activate_bag_slot`→1030；5s 自动收起；指纹同一件只提示一次。实测（xvfb，gl_compatibility）：better_gear_verify 0 FAIL；bag_equip_verify / ui_redesign_verify / game_feel_verify 全过。截图 `~/workspace/verification/ux-gap/x8/`：card_ 1280x720、844x390。

- [x] **X9 物品详情显示与身上装备的差值**
  - 现象/原因：见 0.4。
  - 要做：详情里列出"当前：攻 30 → 新：攻 42（+12）"，数值只用服务端属性字段；没有对应字段的项不显示，不估算。删掉"基础表对比"那句开发口吻文案。
  - 验收：对比数值与服务端 AttrSync 穿上后的变化一致（至少测一件武器、一件防具）。
  - 结果：提交 `feat(ux): X9 item diff vs equipped`（单提交，提交号无法写进自身，以 `git log --grep "X9 item"` 为准）。`item_detail.delta_text` 按 catalog 攻/防/魔攻字段对比身上同槽；缺字段不显示；删"基础表对比"文案。实测（xvfb，gl_compatibility）：item_diff_verify 0 FAIL（武器 atkMax 6→18、防具 def 4→16，与 AttrSync 差值一致）；bag_equip_verify / ui_redesign_verify 全过。截图 `~/workspace/verification/ux-gap/x9/`：weapon_diff_ / armor_diff_ 1280x720、844x390。

- [x] **X10 红点系统**
  - 现象/原因：见 0.5，只有属性点一处红点。
  - 要做：抽一个小的红点注册表（菜单项 → 是否有待处理），复用 `equip_panel` 现有红点画法。接入：剩余属性点（已有，迁过来）、未读邮件、可交付任务、战盟邀请、活动开门中。打开对应页面后清除。菜单按钮本身在任一子项有红点时也显示。
  - 验收：收到新邮件后"菜单"和"邮件"都有红点，打开邮件页后两处都消失；`stat_points_verify` 原有红点断言仍过。
  - 结果：提交 `feat(ux): X10 red dot registry`（单提交，提交号无法写进自身，以 `git log --grep "X10 red"` 为准）。新增 `scripts/ui/red_dot_registry.gd`，复用 `equip_panel` ColorRect 画法；属性点迁入注册表；邮件/可交付任务/战盟邀请/活动开门接入，打开对应页清除；菜单钮=任一子项。实测（xvfb，gl_compatibility）：red_dot_verify / stat_points_verify / ui_redesign_verify / bag_equip_verify 全过。截图 `~/workspace/verification/ux-gap/x10/`：mail_dots_ / guild_dots_ 1280x720、844x390。

## P2 挂机与习惯设置

- [x] **X11 挂机参数**
  - 现象/原因：见 0.6。
  - 要做：先找到当前喝药阈值与挂机技能逻辑写在哪，结果写进本项。设置面板"挂机"页：半径（5/8/12 格）、HP 低于 X% 喝红药、MP 低于 X% 喝蓝药、是否放技能。存 `settings.cfg [auto]`。挂机按钮文字显示实际半径。
  - 验收：半径设 5 后挂机不追出 5 格；HP 阈值设 50% 时 HP 跌破一半自动喝药（离线脚本模拟）；`auto_navigation_verify` 全过。
  - 结果：提交 `feat(ux): X11 auto-battle params`（单提交，提交号无法写进自身，以 `git log --grep "X11 auto"` 为准）。喝药阈值原写死在 `auto_adventure.gd` `tick`（`GameApp.hp < max_hp * 0.4` 调 `use_hp_potion`，无 MP 阈值）；挂机技能原同文件 `skill_wait` 循环槽 1–4 `trigger_mu_skill`。现 `[auto] radius/hp_pct/mp_pct/use_skills` + 设置「挂机」页；按钮显示实际半径。实测（xvfb，gl_compatibility）：auto_params_verify / auto_navigation_verify 全过。截图 `~/workspace/verification/ux-gap/x11/`：settings_auto_ / afk_radius_ 1280x720、844x390。

- [x] **X12 Buff 栏**
  - 现象/原因：见 0.3。
  - 要做：先查服务端是否下发 buff 开始/结束或剩余时间。有：头像下方显示 buff 图标 + 剩余秒数（图标复用 `skills/skill_<id>.webp`）。没有：本项只做到"自己放 buff 技能后按技能表的持续时间本地计时显示"，并在结果里写明是本地估算、服务端权威缺口另行立项。
  - 验收：剑士放 buff 技能后头像下出现图标并倒计时，到期消失。
  - 结果：提交 `feat(ux): X12 buff bar`（单提交，提交号无法写进自身，以 `git log --grep "X12 buff"` 为准）。查实服务端 **不下发** buff 开始/结束/剩余时间：`AOIEntity`/`AttackResult`/`Damage` 均无 shield/buff 字段，盾状态仅存 `Entity.ShieldPct/ShieldUntil` 服务端内部。本项按默认接受 **本地估算**：自己放 `skill_kind=="buff"` 技能后按技能表 `durationMs` 计时（当前表仅魔法师 203 魔法盾 30000ms；剑士无 buff 技能）。头像下 `BuffBar` 图标复用 `skills/skill_<id>.webp`。实测（xvfb，gl_compatibility）：buff_bar_verify / ui_redesign_verify / skill_labels_test 全过。截图 `~/workspace/verification/ux-gap/x12/`：buff_active_ / buff_clear_ 1280x720、844x390。服务端权威 buff 同步另行立项。

- [x] **X13 技能按键布局微调**（对标王者“自定义布局”的最小版）
  - 现象/原因：`SKILL_OFFSETS` / `POT_OFFSETS` 写死（`mu_hud.gd:102–103`），手大手小没法调。
  - 要做：设置面板“操作”页提供技能盘整体缩放（90%/100%/115%）与整体左右偏移 3 档。不做单个按键拖动。存 `settings.cfg`。
  - 验收：三档缩放截图技能盘不越出安全区、不压摇杆输入区（G7 的左下 45%）；`hud_mobile_verify` 全过。
  - 结果：提交 `feat(ux): X13 skill pad scale and offset`（单提交，提交号无法写进自身，以 `git log --grep "X13 skill"` 为准）。设置→操作新增技能盘缩放 90%/100%/115% 与左右偏移三档；`settings.cfg [control] skill_pad_scale/skill_pad_offset`；整体缩放平移攻击键+技能扇+药水，超限钳制避开 G7 左下 45% 摇杆区与安全区外。实测（xvfb，gl_compatibility）：skill_layout_verify 0 FAIL；hud_mobile_verify 0 FAIL。截图 `~/workspace/verification/ux-gap/x13/`：scale_s90/s100/s115_ 与 offset_left/center/right_ 各 1280x720、844x390。

- [x] **X14 回归 + 报告**
  - 要做：跑 `ui_redesign_verify`、`ui_nits_verify`、`bag_equip_verify`、`hud_mobile_verify`、`playable_smoke`、`skill_labels_test`、`target_switch_verify`、`floating_stick_verify`、`auto_navigation_verify`、`quest_verify`、`combat_effects_verify`、`game_feel_verify`、`game_feel_batch2_verify`；改了服务端或 YAML 时加跑 `cd server && go vet ./... && go test ./...`。双分辨率截图：主界面、目标框、死亡遮罩、设置三页、地图寻路、更好装备卡片。写 `docs/UX_GAP_REPORT.md`（每项提交号、文件、实测、未完成原因）。
  - 验收：上述测试全过（`trade_verify` 既有 1 FAIL 不算回归，但需注明）。
  - 结果：提交 `feat(ux): X14 regression and report`（单提交，提交号无法写进自身，以 `git log --grep "X14 regression"` 为准）。13 项客户端测试全部通过（0 failures），`go vet` / `go test ./...` 全过；六组双分辨率截图齐全；报告 `docs/UX_GAP_REPORT.md`。`trade_verify` 既有 1 FAIL（干净 main 上已有）不算回归，已在报告第 4 节注明。

---

## 建议顺序

1. X1 → X5（改动小、每局都碰到）。X1 先做，因为 X11、X13 要往设置面板里加页。
2. X2 → X3 → X4（战斗信息）。
3. X6 → X7（寻路）。
4. X8 → X9 → X10。
5. X11 → X12 → X13 → X14。

## 待用户决定

1. X1 删右上角三个开关：玩家可能习惯了直接点。默认删，放进设置；如要保留，改成可在设置里选"显示在主界面"。
2. X4 若服务端没有主动复活命令，是否要加（需服务端改动，超出本路线图"只改操作和信息"的范围）。默认不加，只显示倒计时。**已按默认落地**：查实无主动复活命令，客户端只显示 3s 倒计时。
3. X12 若服务端不下发 buff 状态，是否接受本地估算。默认接受，并在报告里标明。
4. 本路线图不包含：单键拖拽自定义布局、拖拽换格、PC 键鼠改键。需要的话另立项。
