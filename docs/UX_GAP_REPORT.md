# UX 差距路线图报告（X1–X14）

- 分支：`wt/ux-gap`，基线 main `5bc9789`（"Add UX gap roadmap X1-X14"）
- 日期：2026-11-09
- 执行：Muse 规划 + 验收，Pi 执行；模型全程 **kiki / claude-opus-5.5（Cursor 路）**，
  仅 X1 由 **kiki / claude-opus-5.5-middle（Kiro 路）**整路跑通；**未用 GPT**。
  Middle 在 X5 中途断流（`Anthropic stream ended before message_stop`），
  此后全部后续按简报 fallback 规则走 Cursor。
- 状态：X1–X13 全部完成并提交（一项一提交，共 13 个），X14 回归见第 3 节。
  **未合并、未推送、未部署**——等验收后合。

## 1. 提交一览

| 项 | 提交 | 内容 |
|---|---|---|
| X1 设置面板，收起右上角开关 | `972d5d3` | 菜单加「设置」（操作/画面/声音三页）；新增 `[graphics] max_fps/quality`、`[audio] music/sfx/haptics`；右上角删拾取/玩家优先/最近优先，只留挂机和 PK |
| X5 背包选中态接线 | `6870dc3` | `MuTheme.draw_slot` 加 `selected` 参数，选中铺 `slot_selected.png`（A2 遗留收口） |
| X2 目标框 | `6544b13` | 新 `target_frame.gd`（顶部居中：名字/等级/血条，只读服务端 HP） |
| X3 飘字分类型 | `2ed29f6` | `DamagePopType` 六类颜色/字号；同实体叠高；治疗飘 "+N" |
| X4 死亡与复活界面 | `8061a2e` | 遮罩 + 「你被 <击杀者> 击败」+ 3s 倒计时；服务端无主动复活命令，不加假按钮；真机打死验证 Δt=3.070s |
| X6 地图点击寻路 | `8f11306` | 地图面板点击 → `navigate_to_tile`；墙格 `GridPathfinder` 吸附；摇杆一推取消；只做本图 |
| X7 任务寻路配置驱动 | `98eae95` | catalog 增加 `npcLocations`/`monsterSpawns`；引导 100–108 在 `quests.yaml` 配 `target`；删 `auto_adventure` 写死表；服务端 YAML + catalog 同步 |
| X8 更好装备提示 | `1be1f13` | 技能盘上方小卡片「更好装备 · <名称> [装备]」，点装备发 1030；5 秒收起；同一件只一次；只比服务端攻/防 |
| X9 物品详情差值 | `50690f4` | 详情列「当前：攻 6 → 新：攻 18（+12）」；删「基础表对比」文案；缺字段不显示 |
| X10 红点系统 | `fbc6b5c` | `red_dot_registry.gd`；属性点/邮件/可交付任务/战盟邀请/活动；开页清除；菜单钮聚合 |
| X11 挂机参数 | `5e27b97` | 设置「挂机」页：半径 5/8/12 格、HP/MP 喝药阈值、是否放技能；存 `[auto]`；按钮显示实际半径 |
| X12 Buff 栏 | `d4c63c7` | 头像下 buff 图标 + 剩余秒；服务端不下发 buff，本地估算（见下） |
| X13 技能盘缩放/偏移 | `cb86bbb` | 设置「操作」页：技能盘缩放 90%/100%/115% + 左右偏移 3 档；不做单键拖动 |

## 2. 每项实测（协调员独立复验，非 Pi 自述）

- **X1**：settings_verify / auto_pickup_verify / target_switch_verify / ui_redesign_verify
  均 0 failures；截图：设置操作页、画面页、右上角三张 1280×720。
- **X5**：slot_selected_verify / bag_equip_verify 均 0 failures；第 3 格选中金边截图。
- **X2**：target_frame_verify / target_switch_verify 均 0 failures；锁怪截图
  （顶部居中「Lv.12 蜘蛛」+ 血条 62/100 + 金 ✕）。
- **X3**：damage_pop_verify / combat_effects_verify（.tscn）均 0 failures；
  四色同屏截图（黄 -36、绿卓越、绿 +30、红 -14、白 Miss）。
- **X4**：death_revive_verify 0 failures；live 真打死 Δt=3.070s（服务端 3s，
  误差 <0.5s）；复活后遮罩消失、摇杆可用。
- **X6**：map_click_nav_verify 0 failures（含走到目标格、摇杆取消、墙格吸附）；
  目标圈截图。
- **X7**：quest_verify 0 failures；`TestBundledCatalogMatchesConfigs` 通过
  （重生成后 catalog 无变化）；`go vet` 干净；`go test ./...` 全包 ok。
- **X8**：better_gear_verify 0 failures（27 PASS）；卡片截图
  「更好装备 · 罗马短剑」+「装备」按钮。
- **X9**：item_diff_verify 0 failures；武器 atkMax 6→18、防具 def 4→16，
  与 AttrSync 一致；「基础表对比」已删。
- **X10**：red_dot_verify / stat_points_verify 均 0 failures；邮件、战盟红点截图。
- **X11**：auto_params_verify 0 failures；挂机页截图（半径 5 格、HP 50%、MP 30%、
  自动放技能关）。
- **X12**：buff_bar_verify 0 failures；头像下 buff 图标 + 「30」倒计时截图。
- **X13**：skill_layout_verify 0 failures；115% 截图技能盘在安全区内、未压摇杆区。

截图目录：`~/workspace/verification/ux-gap/<x1|x2|...>/`，均为 1280×720 与 844×390
双分辨率。进度明细：`~/workspace/mu-game-work/ux-gap-progress.md`。

## 3. X14 回归（2026-11-09，回归脚本 `~/workspace/mu-game-work/ux-gap-x14-regression.sh`，日志 `ux-gap-x14-regression.log`）

13 项客户端测试**全部通过，0 failures**；服务端 `go vet` / `go test ./...` 全过。
（日志里的 `ERROR: ... shaders / RID / Texture ... leaked at exit` 是无头 Godot
关服时的资源释放警告，同样出现在已知通过的单项复验里，不是测试失败；
全日志 `FAIL` 计数为 0。）

| 测试 | 结果 |
|---|---|
| ui_redesign_verify | PASS (0 failures) |
| ui_nits_verify | PASS (0 failures) |
| bag_equip_verify | 0 failures |
| hud_mobile_verify | PASS (0 failures) |
| playable_smoke | PASS，exit=0 |
| skill_labels_test | PASS (0 failures) |
| target_switch_verify | failures=0 |
| floating_stick_verify | failures=0 |
| auto_navigation_verify | PASS，exit=0 |
| quest_verify | failures=0 |
| combat_effects_verify（.tscn） | PASS |
| game_feel_verify | failures=0 |
| game_feel_batch2_verify | failures=0 |
| `go vet ./...`（server） | exit=0 |
| `go test ./...`（server） | 全包 ok |

双分辨率截图（X14 要求六组，均已存在，见第 2 节）：主界面（`x6/map_click_route_*`、
`x13/scale_s115_*`）、目标框（`x2/locked_monster_*`）、死亡遮罩（`x4/death_overlay_*`、
`x4/live_death_*`）、设置三页（`x1/settings_control_*`、`x1/settings_graphics_*`、
`x1/settings_audio_*`，挂机页在 `x11/settings_auto_*`）、地图寻路（`x6/map_click_route_*`）、
更好装备卡片（`x8/card_*`）。

## 4. 已知缺口与遗留（非阻塞，均已写进路线图或进度）

1. **X3**：Miss / 暴击在实战中无服务端标记故不触发，属协议缺口而非本项未完成。
2. **X12**：服务端不下发 buff 开始/结束/剩余时间（`AOIEntity` / `AttackResult` /
   `Damage` 均无 shield/buff 字段，盾状态仅存服务端内部
   `Entity.ShieldPct/ShieldUntil`）。本项按默认接受本地估算：自己放
   `skill_kind=="buff"` 技能后按技能表 `durationMs` 计时；当前表仅魔法师 203
   魔法盾 30000ms，**剑士无 buff 技能**（路线图验收写的「剑士」实为法师）。
   服务端权威 buff 同步另行立项。
3. **X4 摆拍 harness**：摆拍截图里全屏遮罩似乎没渲出来（像素采样：live 图亮度
   ≈ 摆拍图 × 0.45，恰为一层 0.55 遮罩），live 真机路径是正常压暗的。属测试
   harness 差异，用户侧 live 已验证。
4. **面板标题栏系统性偏左（验收时发现，已修复，提交 `67fd058`）**：菜单「菜单」、设置「设置」标题左字均被左边框切掉一半，且标题 bar 中线穿过字中部。根因：`panel_title_bar.png` 中线（y=24）正好落在标题字高中间，内框竖线（x=28）切过首字。修复：贴图去中线（保留上下金边与两端圆点）；`mu_hud.gd` 画布标题 x 20→32；`settings_ui.gd` 边距 14→30。复验：settings_verify / red_dot_verify 0 failures，菜单与设置截图标题干净。另：活动/设置两钮颜色偏暗是既有样式；X13 截图右侧「切换」钮与底部「突进」字在屏边略切也是既有布局。
5. **既有缺陷（干净 main 上已有，非本路线图回归）**：`trade_verify` 1 FAIL
   （new session resets pending trades）；G13 rewards_text 显示
   「经验 0 · 金币 N」；G15 二代翅膀模型/图标是占位复用一代；G5 只有世界+系统频道。

## 5. 模型路由记录

- X1：kiki / claude-opus-5.5-middle，整路跑通，约 103 分钟，PI_EXIT=0。
- X5：middle 落盘后断流（`Anthropic stream ended before message_stop`）；续跑
  首派 Cursor 同样断流；第二派 Cursor 跑通。此后全部走 Cursor。
- X3：首派 Cursor 落盘后 SSE 损坏断流
  （`Could not parse Anthropic SSE event content_block_delta: Unterminated string
  in JSON at position 8133`）；续跑 Cursor 跑通。
- X4：首派 Cursor 约 10 分钟被运行时 SIGTERM 杀掉，实现已大部落地；续跑 Cursor
  跑通（约 65 分钟）。
- X9：首派 Cursor 约 7 分钟被运行时 SIGTERM 杀掉，实现与测试已全数落地；
  续跑 Cursor 跑通（约 20 分钟）。
- X2 / X6 / X7 / X8 / X10 / X11 / X12 / X13：Cursor kiki / claude-opus-5.5
  一次跑通（X6 约 25 分钟、X7 约 12 分钟、X8 约 20 分钟、X10 约 42 分钟、
  X11 约 8 分钟、X12 约 47 分钟、X13 约 16 分钟）。
- 全程未用 GPT。以上模型名以实际跑的为准，未编造。
