# GAP 路线图总汇报（G1–G16 全部完成）

日期：2026-11-08 夜。路线图：`docs/GAP_ROADMAP.md`。三路全部合入 main，未部署（生产服仍是 2026-11-08 11:28 的版本，部署前须先跟用户说一声）。

## 合入记录

| 路 | 分支 | 合入提交 | 内容 |
|---|---|---|---|
| P1+P3 | `wt/gap-p1` | `5bcf21b` | G7 浮动摇杆、G8 切换目标、G9 技能按钮状态、G16 离线预览样本护栏 |
| P0 | `wt/gap-p0` | `b6086fe` | G1 活动入口、G2 仓库、G3 加点、G4 组队与 PK、G5 聊天、G6 技能升级提示 |
| P2 | `wt/gap-p2` | `54a8b95` | G10 排行榜、G11 战盟、G12 邮件、G13 新手引导链、G14 追加/套装、G15 二代翅膀 + 世界 Boss |

各路详细报告：`~/workspace/mu-game-work/gap-p1-report.md`、`gap-p0-report.md`、`gap-p2-report.md`。

## 模型实际使用（用户指令：Kiro 优先、其次 Cursor，绝不用 GPT）

- **全程零 GPT。**
- P1：Kiro `claude-opus-5.5-middle` 整路落盘成功（此前两次探路失败后首次整路跑通）。
- P0：middle 在 G1 死于 502（Kiro 号池冷却），之后全走 Cursor `kiki / claude-opus-5.5`；G6 的 Pi 死于中转断流后由协调员亲手完成实现与验收。
- P2：middle 探路 502（Kiro 号池冷却），之后全走 Cursor `kiki / claude-opus-5.5`；G13 服务端 Pi 断流一次，从断点续做。
- 瓶颈在 kiki 中转稳定性（502/断流），模型本身能力无问题。

## 合入后回归（main `54a8b95`，父代理亲跑，全绿）

- 服务端：`go vet ./...` 干净；`go test ./...` 全包通过。
- 客户端：`combat_effects_verify`（.tscn 方式）PASS；`dash_verify`、`game_feel_verify`、`playable_smoke`、`skill_labels_test`、`game_feel_batch2_verify`、`swing_lock_verify`、`quest_verify`、`guild_ui_verify`、`mail_ui_verify`、`rank_ui_verify`、`ui_redesign_verify` 全部 0 failures。
- 关键交互已验：P0 聊天框压在 P1 摇杆之上，点聊天框不触发摇杆（`floating_stick_verify` 0 failures，含重叠区断言）。

## 各项目要点

- **G1 活动入口**：1052–1055，横幅 + 日程倒计时；events.yaml 已恢复。
- **G2 仓库**：1073–1076，双栏仓库 UI，复用背包格子。
- **G3 加点**：1043/1044，属性块 + 菜单红点；派生数值只信服务端。
- **G4 组队与 PK**：1057–1062、1071/1072，队伍名单 + PK 开关（安全区内外四种情形已测）。
- **G5 聊天**：1013/1014、1051，世界 + 系统频道；附近/队伍频道需服务端路由支持，属后续工作。
- **G6 技能升级提示**：1041，金字飘字 + 技能角标 "Lv<n>"。
- **G7 浮动摇杆**：安全区左下 45%×60%，按下点即圆心，松手回默认位淡出。
- **G8 切换目标**：44×44 按钮，12 格内按距离轮换；默认最近优先（可切最低血量百分比）。
- **G9 技能按钮状态**：MP 不足灰显 + 蓝色"当前/所需"，超射程红边，buff 技能永不算超距。
- **G10 排行榜**：5 分钟快照前 50，命令 1080/1081。
- **G11 战盟**：配置驱动（上限 50 / 费 100 万 / 等级 100，用户定"随便设，后面再改"）；迁移 v3；命令 1087–1096；聊天复用 1013/1014 channel=guild。
- **G12 邮件**：迁移 v2；命令 1082–1086；溢出奖励走邮件；一次性领取事务。
- **G13 新手引导链**：任务 100–108，顺序解锁、新号 autoStart；奖励只给金币 + 药水、不给经验（Pi 原版 190 经验会让新号白升约 7 级并打穿 TestWorldCombat，已修正）。
- **G14 追加/套装**：复用 add:N/socket:N；叠加顺序 base→enhance→add→socket→set→atkLvl→percents；`inventory_test.go` 原断言未动。
- **G15 二代翅膀 + 世界 Boss**：配方 301（rate 40，金 10 万）；Boss dark_overlord 每小时，1051 预告；前 3 奖励走邮件；二代模型/图标暂复用一代占位。
- **G16 离线预览护栏**：样本只在 `GameApp.offline` 分支生成、打 `preview_sample` meta，在线调用拒绝。

## 已知遗留（非回归）

- `trade_verify` 1 FAIL（new session resets pending trades）是干净 main 上已有的既有缺陷，另立项修。
- G13 的 `rewards_text` 仍显示"经验 0 · 金币 N"（数值正确，文案略怪，可后续再修）。
- G15 二代翅膀模型/图标是占位复用一代；Tripo 余额 30 不动（用户定先不充值）。
- G5 只有世界 + 系统频道；附近/队伍频道待服务端路由。
- G8 切换按钮与技能 4 的圆只隔约 0.9px（无重叠），需真机看。
- Mac 真机验证仍待用户：排行/战盟/邮件/引导在真机上的观感与手感。
