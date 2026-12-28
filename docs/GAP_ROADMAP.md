# 差距路线图：对照《王者荣耀》操作手感与《奇迹》系统（2026-11-08）

执行约定沿用 `docs/ROADMAP.md` 第 0 节：每项完成后把 `[ ]` 改成 `[x]`，补一行"结果"（提交号 + 实测数据）；不谎报完成；不动与本项无关的未提交文件。

已完成、不再重复的工作：`ROADMAP.md` 1–8、10–13；`ANIMATION_ROADMAP.md` A1–D2；`UI_ROADMAP.md` U1–U14。仍未完成的旧项：`ROADMAP.md` 第 9 项（进图含首帧 <1 秒，需真机重测），本路线图不重复列出。

## 0. 现状证据

### 0.1 服务端已有、客户端没接的功能（最大缺口）

对照 `server/internal/proto/msg.go` 的命令表与客户端 `scripts/`、`autoload/` 的引用（`grep` 命令号与 `Proto.*` 常量）：

| 功能 | 服务端处理 | 客户端现状 |
|---|---|---|
| 聊天 1013/1014 | `realm.go:227 onChat`，`ChatReq{channel,text}` | `proto.gd` 有常量，全项目无引用，无聊天 UI |
| 加点 1043/1044 | `inventory.go:974 onAddStat`，`AddStatReq{stat}`；`AttrSync.freePoints` | 无发送；`freePoints` 无人读取 |
| 技能升级 1041 | `combat.go` `gainSkillExp`，`skillLevelMax=3` | 只收 1042 技能同步，1041 无处理、无提示 |
| 组队 1057–1062 | `party.go:234 onPartyInvite` 等 | 只读 1061 存进 `GameApp.party_members`；没有邀请/回复/离队入口 |
| PK 开关 1071/1072 | `pk.go:169 onPkMode` | 只读 1072 写 `GameApp.pk_mode`；没有发送 1071 的按钮 |
| 仓库 1073–1076 | `vault.go`；NPC 对话带 `hasVault` | 无发送；`npc_dialog.gd` 不读 `hasVault` |
| 活动 1052–1055 | `events.go:265 onEventEnter`；对话带 `eventId`；1054 状态、1055 日程 | 全部无处理；`npc_dialog.gd` 不读 `eventId`，玩家进不了血色城堡/恶魔广场 |

结论：血色城堡、恶魔广场、仓库、组队、PK、加点在服务端都写好且有测试，但手机上玩家无法使用。

### 0.2 《王者荣耀》操作对照

- 摇杆：`virtual_stick.gd` 控件固定 156×156（`DESIGN_SIZE`），只在这块区域内按下才生效。王者是左下 1/4 屏任意位置按下即出现摇杆。
- 技能：每职业 2–3 个技能 + 突进（`skills.yaml`）。施法、拖拽瞄准、取消区已有（`skill_aim.gd`、`skill_range_indicator.gd`）。
- 选敌：`map_world.gd:409 choose_attack_target` 按"玩家优先开关 + 距离 + id"选；没有"切换目标"按钮，也没有"锁血量最低"规则。
- 服务端 tick 100 ms（`world.go:19`），客户端移动已有预测（`map_world.gd:1672 send_predicted_move`）。

### 0.3 《奇迹》系统对照

已有：3 职业 + 转职（`town.go` 转职对话）、卓越装备（`gear.go`）、强化（`gear_upgrade.go`、`upgrades.yaml`）、混沌合成、一代翅膀（`items.yaml:303`）、血色城堡、恶魔广场、交易、仓库、组队、PK、10 张地图、59 种怪、38 件物品、3 个任务。

没有：战盟（行会）、排行榜、邮件、套装、镶嵌、追加属性、二代以上翅膀、世界 Boss、新手引导任务链（只有 3 个任务）。`grep -i "guild|行会|战盟|mail|邮件"` 服务端与客户端均无结果。

### 0.4 与服务端权威冲突的点

- `map_world.gd:1197` 离线预览里写死了 NPC/怪物样本（铁匠汉斯、仓库使者等，id 101–202）。只在离线预览用时没问题，需确认联网时不会出现。

## P0 让服务端已有的功能能用

- [x] **G1 活动入口与日程**
  - 结果：提交 6100c13。`npc_dialog.gd` 的 eventId 按钮发 1052；`game_app.gd` 处理 1053（失败提示）/1054（HUD 顶部横幅）/1055（日程 + 菜单"活动"页倒计时）。实测：event_entry_verify 18/18 PASS；event_entry_live（本机测试服，headless）PASS，1052 → 1053 ok → 1050 bloodcastle → 1054 phase=wait，横幅可见；ui_redesign_verify / npc_dialog_verify 均 0 failures。模型：middle 探路写了 48 分钟活后死于 502（Kiro 池冷却），续接与验收走 Cursor opus-5.5。
  - 现象/原因：对话 payload 里的 `eventId` 被忽略；1053/1054/1055 无处理（见 0.1）。
  - 要做：`npc_dialog.gd` 在 `eventId` 非空时加"进入 <活动名>"按钮，发 1052 `{eventId, npcId}`；`game_app.gd` 处理 1053（失败提示、成功由 1050 换图）、1054（HUD 顶部显示阶段与文本，如"剩余怪物 12"）、1055（存日程，菜单里加"活动"页显示下次开门倒计时）。
  - 验收：本地起服务端，把 `events.yaml` 的 `offsetSec` 临时调到 10 秒，headless 脚本登录 Lv15 角色、找大天使使者进入血色城堡，收到 1054 且地图变为 `bloodcastle`；恢复配置。

- [x] **G2 仓库**
  - 结果：`npc_dialog.gd` 读 `hasVault` 加「仓库」按钮发 1073；新建 `vault_ui.gd`（复用 `BagPanel` 格子/`MuTheme`，双栏背包|仓库，点击 1074/1075，1076 刷新）；`proto.gd` + `game_app.gd` 接线 1073–1076。实测：vault_verify 0 failures；vault_live（本机测试服 headless）PASS：存入→重登→取出 bag/vault 数量还原；ui_redesign_verify PASS（0 failures）。模型：kiki / claude-opus-5.5（Cursor）。
  - 现象/原因：`hasVault` 被忽略，1073–1076 无客户端。
  - 要做：对话有 `hasVault` 时加"仓库"按钮，发 1073；新建 `vault_ui.gd`，复用 `bag_panel.gd` 的格子与 `MuTheme`，双栏（背包/仓库），点击发 1074/1075，按 1076 刷新。
  - 验收：脚本存入一件物品、重登、取出，背包与仓库数量前后一致；`ui_redesign_verify.gd` 仍全过。

- [x] **G3 加点**
  - 现象/原因：`freePoints` 无人读，1043 无发送。
  - 要做：`game_app.gd` 存 `free_points`；装备/角色面板显示四项属性与剩余点数，`freePoints>0` 时每项旁出现"+"，发 1043 `{stat}`；处理 1044 失败消息。菜单按钮在有点数时显示红点。
  - 验收：升级后点"力量 +"，面板力量 +1、剩余点数 -1、攻击按服务端 `AttrSync` 刷新；与 `TestClassCurvesAndMagic` 的数值规则一致（客户端不自行计算）。
  - 结果：`proto.gd` 加 1043/1044；`game_app.gd` 存 free_points 与四项属性（AttrSync/ExpGain/1044 三路收口，派生数值只信服务端）；`equip_panel.gd` 新建属性块（剩余点数标签 + 四项标签 + 44px "+" 按钮 2×2 网格）与菜单红点，`mu_hud.gd` 在 open_equip/布局/面板刷新三处调 `refresh()`；新测 `stat_points_verify.gd` PASS（0 failures，29 项）、`stat_points_live.gd` PASS（本机测试服：力量 28→29、剩余点数 5→4、AttrSync 刷新 atk=11）；`ui_redesign_verify` PASS（0 failures，1050 项）。

- [x] **G4 组队与 PK 开关**
  - 现象/原因：只读同步，不能发起。
  - 要做：点选其他玩家时弹出小菜单"组队 / 交易 / 取消"（交易复用 `trade_ui.gd`），组队发 1057 `{targetId}`；收到 1058 弹确认框，发 1059 `{fromId, accept}`；HUD 显示队伍成员名单与"离队"（1060）；顶栏加 PK 开关发 1071 `{on}`，处理 1062、1072。
  - 验收：两个客户端脚本互相邀请、接受、离队，双方 1061 成员列表正确；PK 开关后 `GameApp.pk_mode` 随 1072 变化，`player_attack_allowed` 行为随之变化。
  - 结果：`proto.gd` 加 1057–1062、1071/1072；`game_app.gd` 加 party_ui 与 1057/1059/1060/1071 发送、1058/1061/1062/1072 处理（1061 存 members、1072 存 on/count/level）；新 `party_ui.gd`（玩家菜单组队/交易/取消 + 1058 确认框）、新 `party_roster.gd`（独立队伍名单 + 离队）、`hud_top_bar.gd` 加 PK 开关与 PK 值标签；点玩家改走 `party_ui.show_player_menu`。新测 `party_verify.gd` PASS（0 failures，55 项，含 `player_attack_allowed` 安全区内外四种情形）；`party_live.gd` 双客户端 PASS（邀请→接受→双方 1061 成员 [g4testa, g4testb]→PK 开/关 1072 跟随→离队后队伍解散、双方 1061 为空）；`trade_verify` 仍为已知的 1 FAIL（new session resets pending trades，干净 main 既有缺陷，无新增回归）；`ui_redesign_verify` PASS（0 failures，1050 项）。

- [x] **G5 聊天**
  - 现象/原因：1013/1014 无任何客户端代码。
  - 要做：HUD 左侧加折叠聊天框（最近 30 条，频道：附近/队伍/系统），输入框发 1013 `{channel, text}`；系统公告 1051 也进同一个框。
  - 验收：两个客户端互发消息，均能显示；长消息和空消息被处理（空消息不发送）。
  - 范围决定：服务端 `handleChat` 只接受 `channel == "world"`（其它频道静默丢弃），故本项频道为 **世界（可发 1013）+ 系统（只收 1051，不可发）**；附近/队伍频道需服务端路由支持，属后续工作。
  - 结果：新 `chat_box.gd`（独立可折叠聊天框，世界/系统页，输入+发送 ≥44px，未读角标）；`game_app.gd` 加 `chat_messages`（最近 30 条）+ `chat_changed`，1013 发送（空/超 140 字/1 秒节流本地拦截），1014/1051 入框（1051 仍 toast）；`mu_hud.gd` 只加挂载一行。新测 `chat_verify.gd` PASS（0 failures，39 项）；`chat_live.gd` 双客户端 PASS（alice 发世界消息 → bob 收到并回复 → alice 收到回复；空/200 字消息本地拦截）；`ui_redesign_verify` PASS（0 failures，1050 项）。

- [x] **G6 技能升级提示**
  - 现象/原因：1041 `{skillId, level}` 无处理。
  - 要做：收到时飘字"<技能名> Lv<level>"，技能按钮角标显示等级。
  - 验收：脚本连续释放直到 1041 到达，按钮角标变化。
  - 结果：`proto.gd` 加 1041/1042；`game_app.gd` 加 `skill_levels`（skillId→level，默认 1）+ `skill_level_up` 信号 + `apply_skill_level_up`/`skill_level`/`_clear_skill_levels`（1041 非法载荷忽略，end_session 清空）；新 `skill_levelup_float.gd`（独立悬浮层，金字飘字，上升+淡出 1.5 秒，多次叠放）；`hud_skill_pad.gd` 加 `skill_badge_text`（仅等级 >1 显示 "Lv<n>"，画在圆右上角）与 `_static_skills` 角标绘制；`mu_hud.gd` 静态画布 key 加 `skill_levels_version`（1041 到即重绘）+ 挂载飘字层。新测 `skill_levelup_verify.gd` PASS（0 failures，18 项）；`skill_levelup_live.gd` 单客户端 PASS（剑士连放 102 半月弯刀 30 次 → 1041 Lv2，skill_levels/飘字/角标全对，0 攻击拒绝；第 1 次跑在进图后约 13 秒 headless 引擎 SIGILL 崩溃，属已知无头不稳定，第 2 次一次通过）；`ui_redesign_verify` PASS（0 failures，1050 项）。注：G6 的 Pi 在约 9 分钟后死于中转断流（`Anthropic stream ended before message_stop`，PI_EXIT=1），只落下 proto 常量与未完成的 dispatch 接线（`apply_skill_level_up`/`_clear_skill_levels` 未定义）；本项实现、两测与验收均由协调员亲手完成，模型 kiki / claude-opus-5.5。

## P1 王者式操作手感

- [x] **G7 浮动摇杆**
  - 现象/原因：只能在 156×156 区域内按下（0.2）。
  - 要做：把输入区扩到安全区左下 45% 宽 × 60% 高（不覆盖聊天框和顶栏），按下处即摇杆圆心，松手回到默认位置并淡出；保留安全区逻辑与 `_safe_area_override` 测试钩子。
  - 验收：模拟在 (屏宽×0.3, 屏高×0.7) 按下拖动，发出非零 `stick_moved`；在右半屏按下不触发；现有 `playable_smoke.gd` 通过。
  - 结果：已实现（本提交 `feat(ui): G7 floating joystick`，分支 wt/gap-p1，基线 375f5ea）。改动 `client/godot/scripts/ui/virtual_stick.gd`（输入区 = 安全区左下 45%×60%，1280×720 下为 (0,288) 576×432；按下点即圆心；松手回默认位 (24,400) 156×156 的中心，并以 TWEEN_PROCESS_PHYSICS 把 modulate.a 淡到 0.45；节点移到兄弟首位作背景层，上层 GUI 先拿触摸；`stick_moved` 方向/力度计算不变；保留 `_safe_area_override`），新增 `client/godot/tests/floating_stick_verify.gd`（14 条 PASS：浮动点发非零、右半屏/顶部不触发、默认区仍触发、松手回位且淡出、叠在区内的 STOP 控件吃掉触摸）。已跑：`floating_stick_verify.gd` failures=0、`playable_smoke.gd` exit 0、`ui_redesign_verify.gd` 0 failures（U5 安全区 stick.x>=44 仍过）。

- [x] **G8 切换目标与选敌规则**
  - 现象/原因：只有自动选最近目标，无手动切换。
  - 要做：技能区加"切换目标"小按钮，按距离顺序在 12 格内轮换；`choose_attack_target` 增加可选规则"血量百分比最低优先"（设置里切换，默认保持现状）。
  - 验收：三只怪围身时连按三次，目标依次轮换且不选中死亡/濒死实体。
  - 结果：已实现（本提交 `feat(ui): G8 target switch button + lowest-HP% target rule`，分支 wt/gap-p1，基线 375f5ea）。改动 `client/godot/scripts/game/map_world.gd`（抽出 `_is_attack_candidate`：活着、不在 DYING_GROUP、怪物或允许 PvP 的玩家；`choose_attack_target` 在 `GameApp.target_lowest_hp_first` 打开时按 hp/max_hp 最低选，平局再比距离和 id，默认仍最近优先；新增 `target_cycle_candidates`（12 格内按距离和 id 排序）与 `cycle_target`（轮到下一个，到头回到最近，换目标时清掉旧锁定圈并给新目标挂圈和提示））、`client/godot/autoload/game_app.gd`（`target_lowest_hp_first` 默认 false，存在 `user://settings.cfg` [gameplay]）、`client/godot/scripts/ui/hud_skill_pad.gd`（`_on_target_switch_pressed`）、`client/godot/scripts/ui/mu_hud.gd`（技能区新增 44×44 "切换"按钮，在攻击圆右上方 atk_c+(18,-86)，不碰攻击键和技能 4；右上功能区"玩家优先"下方新增"最近优先/血量最低"规则按钮），新增 `client/godot/tests/target_switch_verify.gd`（12 条检查）。已跑：`target_switch_verify.gd` failures=0、`target_priority_verify.gd` 全过、`playable_smoke.gd` exit 0、`game_feel_batch2_verify.gd` failures=0、`swing_lock_verify.gd` PASS、`floating_stick_verify.gd` failures=0、`hud_mobile_verify.gd` 和 `ui_redesign_verify.gd` 0 failures。

- [x] **G9 技能按钮的可用状态**
  - 现象/原因（需确认）：MP 不足、距离不够时按钮是否有区别显示未核实。
  - 要做：MP 不足时按钮变灰、显示蓝色数字；目标超出射程时边框变红。数据只取服务端下发的技能表与 `AttrSync`。
  - 验收：MP 调到低于技能消耗，按钮灰显；回蓝后恢复。
  - 结果：已实现（本提交 `feat(ui): G9 skill button availability states`，分支 wt/gap-p1）。核实现状：U12 已有 MP 不足灰显 + 蓝圈，缺蓝色数字与射程提示。改动 `client/godot/scripts/ui/hud_skill_pad.gd`（MP 不足时在按钮下沿画蓝色 "当前/所需" 数字，如 "9/10"，冷却数字仍居中；锁定目标超出射程时画红色边框 MuTheme.HP_LIGHT，压在蓝/金圈之上；每帧绘制写入 `_skill_visual_state` 供测试观测）、`client/godot/scripts/ui/mu_hud.gd`（颜色常量与转发函数）、`client/godot/scripts/game/map_world.gd`（`skill_target_out_of_range`：活着的敌对锁定目标、chebyshev 距离 > 服务端 skill range，口径与 `_send_skill` 相同；buff 技能永不算超距）。消耗与射程只取 ServerRules 技能表，当前 MP 取 AttrSync→set_vitals；施法门控未改，灰显时按钮仍可点。新增 `client/godot/tests/skill_availability_verify.gd`（15 条 PASS）。已跑：`skill_availability_verify.gd` failures=0、`playable_smoke.gd` exit 0、`skill_labels_test.gd` 0 failures、`ui_redesign_verify.gd` 0 failures、`game_feel_batch2_verify.gd` failures=0、`target_switch_verify.gd` failures=0。

## P2 奇迹核心系统补齐（需服务端 + 客户端）

- [x] **G10 排行榜（MU-4e）**
  - 要做：服务端每 5 分钟快照等级榜前 50（等级、经验、职业），新命令 1080/1081 查询；客户端菜单加"排行"页。
  - 验收：Go 测试覆盖排序与并列；客户端页面显示与数据库一致。
  - 结果：提交见 wt/gap-p2（G10）；服务端 5 分钟快照 + 1080/1081 + 并列名次（rank.go，5 个 Go 测试全过）；客户端菜单"排行"+ rank_ui.gd，rank_ui_verify 9/9 PASS，ui_redesign_verify 684 PASS / 0 FAIL，playable_smoke PASS。实测：协调员亲验，服务端 go vet/test 全过。

- [x] **G11 战盟（MU-4c）**
  - 要做：建盟（金币消耗、等级要求）、邀请、退出、盟主转让、战盟聊天频道（接 G5）；存储放 sqlite，新表要有迁移。
  - 验收：Go 测试覆盖建盟、重名、满员、离线成员；两客户端互聊战盟频道。
  - 结果：提交见 wt/gap-p2（G11，`feat(guild): G11 guild create/invite/transfer/chat`）；配置 `configs/guilds.yaml`（上限 50 / 建盟费 100 万 / 等级 100）；迁移 version 3（guilds + guild_members）；命令 1087–1096；盟主不能直接退（须转让或解散）；聊天复用 1013/1014 `channel=guild`。实测：`go vet/test` 全过；`go run tools/guild_chat_check.go` PASS；`TestGuildChannelTwoClients` PASS；guild_ui_verify PASS；菜单「战盟」断言进 ui_redesign/hud_mobile/skill_labels。

- [x] **G12 邮件**
  - 要做：系统邮件（活动奖励、背包满时的掉落/奖励转邮件），附件领取一次性（事务）。先接恶魔广场排名奖励。
  - 验收：背包满时完成活动，奖励进邮件；重复领取被拒。
  - 结果：提交见 wt/gap-p2（G12，`feat(mail): G12 system mail`）；迁移 version 2（mails 表）；命令 1082–1086；`ClaimWithPlayer` 条件更新 + 同事务写背包；恶魔广场/拾取溢出走 `giveItemOrMail`/`sendSystemMail`；客户端菜单「邮件」+ toast 新邮件提示。实测：`go vet/test` 全过；`go run tools/mail_flow_check.go` PASS；mail_ui_verify 9/9；ui_redesign 1065 PASS；hud_mobile/skill_labels/playable_smoke/rank_ui PASS。

- [x] **G13 新手引导任务链**
  - 现象/原因：只有 3 个任务（`quests.yaml`）。
  - 要做：前 10 分钟 8–10 个任务：移动、普攻、技能、拾取、穿装备、加点（接 G3）、强化、传送、进活动（接 G1）；配置驱动，后台可编辑。
  - 验收：新号脚本按任务指引走完全链，无卡死、无跳级。
  - 结果：提交见 wt/gap-p2（G13，`feat(guide): G13 tutorial quest chain 100-108 with client quest UI`，c17d986）；9 个任务 100–108（移动/普攻/技能/拾取/穿装备/加点/强化/传送/进活动），`requires` 顺序解锁、新号 autoStart、达成 autoComplete；钩子挂真实 handler（移动、普攻/技能、拾取、穿装备、1043 加点、强化、传送、1052 进活动）；进度 `QuestProgress.Counts` 随玩家 JSON 存档（无迁移）；后台 `/admin/api/quests` 可编辑；客户端任务 UI 读 `prog[]` 显示动词进度（击杀逻辑不动）。**引导奖励只给金币+药水、不给经验**：Pi 原版 9 任务共 190 经验会让新号白升到约 7 级，并打穿 `TestWorldCombat` 的蜘蛛击杀升 2 级断言（Exp 3 vs 0），已改配置并恢复；`town_test` 任务数断言 3→12（真实增长）。实测：`go vet/test` 全过；4 个新 guide 测试全过；quest_verify failures=0；playable_smoke PASS。

- [x] **G14 追加属性与套装**
  - 要做：追加属性（+4/+8/+12 攻击或防御，混沌合成获得）；套装（同套 2/4 件激活加成）。放进 `items.yaml`/`upgrades.yaml`，`gear.go` 统一计算。
  - 验收：Go 测试覆盖叠加顺序和上限；`inventory_test.go` 原有数值不变。
  - 结果：提交见 wt/gap-p2（G14，`feat(gear): G14 additional options and set bonuses`）；复用 `add:N`/`socket:N` 通道；混沌台生命宝石走同一追加规则；青铜套装 setId=1（2 件 +4/+4，4 件再 +12/+12，累计）；叠加顺序 base→enhance→add→socket→set→atkLvl→percents。实测：`go vet ./...` 干净，`go test ./...` 全过；`inventory_test` 原断言不变。

- [x] **G15 二代翅膀与世界 Boss**
  - 要做：二代翅膀合成配方（一代翅膀 + 卓越装 + 宝石）；世界 Boss 定时刷新，按伤害排名发奖（复用 `events.go` 的计分）。
  - 验收：合成成功率与消耗符合配置；Boss 击杀后排名前 3 收到奖励（走 G12 邮件）。
  - 结果：提交见 wt/gap-p2（G15）；配方 301（jewel 203，rate 40，金 10 万，失败扣 jewel/卓越装/金币、保留一代翅膀）；Boss dark_overlord（tpl 60，lorencia，每小时，提前 60 秒 1051 公告）；前 3 奖励走 G12 邮件，背包满也兜底。实测：8 个新测试全过（翅膀配方/成功率边界/失败消耗/一代配方保留、Boss 配置/刷新周期/伤害排名/满包走邮件），`go vet/test` 全过，playable_smoke PASS。怪物目录 59→60，calmness/elbeland 断言随之更新（非放水）。

## P3 冲突清理

- [x] **G16 离线预览样本**
  - 现象/原因：`map_world.gd:1197` 写死 NPC/怪物样本。
  - 要做：确认只在离线预览分支执行；联网进图时加断言或测试保证不会生成样本实体。
  - 验收：联网进 lorencia，实体列表里没有 id 101–202 的预览样本。
  - 结果：提交 `feat: G16 guard offline preview samples out of online lorencia`（提交号见 gap-p1-progress.md）。核查结论：样本只在 `_spawn_placeholders_if_offline()` 的 `GameApp.offline` 分支生成，联网路径无漏洞（服务端实体 id 从 10000 起分配，`firstEntityID`）。改动：`map_world.gd` 把样本抽成 `_spawn_lorencia_preview_samples()`，在线调用直接拒绝并 `push_error`，样本打 `preview_sample` meta；`_on_aoi_spawn` 在线时若同 id 残留样本节点则先清掉再按服务端数据注册。新增 `tests/offline_samples_verify.gd`（13 PASS，`OFFLINE_SAMPLES failures=0`）；`playable_smoke.gd` exit 0。

## 待用户决定

1. G8 默认选敌规则：保持"最近优先"，还是改成王者式"血量最低优先"。
2. G11 战盟人数上限与建盟费用。
3. G14、G15 是否先做，还是先上线 P0/P1 再评估。

## 收尾

- 回归：`go test ./...`（重点 `devias_test.go`、`town_test.go`、`combat_test.go`、`inventory_test.go`、`admin_*_test.go`）；客户端 `combat_effects_verify.gd`、`dash_verify.gd`、`game_feel_verify.gd`、`playable_smoke.gd`、`skill_labels_test.gd`、`game_feel_batch2_verify.gd`、`swing_lock_verify.gd`、`ui_redesign_verify.gd` 全过。
- 汇报：写 `docs/GAP_REPORT.md`，每项列提交号、改动文件、实测结果、未完成原因。
