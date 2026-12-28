# UX 遗留三项跟进报告（X3-SERVER / X12-SERVER / trade_verify）

- 分支：`wt/ux-followup`，基线 main `8f139c9`（UX X1–X14 已合 + 标题栏修复）
- 日期：2026-11-09
- 来源：用户 2026-11-09 19:06「全部都做吧」——做 UX 报告里全部非阻塞遗留
- 执行：Muse 规划 + 验收，Pi 执行；**未用 GPT**（模型路由实录见第 5 节）
- 状态：三项全部完成并提交（一项一提交，共 3 个），收尾回归见第 4 节。
  **未合并、未推送、未部署**——等验收后合。

## 1. 提交一览

| 项 | 提交 | 内容 |
|---|---|---|
| X3-SERVER | `30d5f42` | Miss / 暴击服务端标记：OpenMU 命中公式 + 暴击 5%，`Damage`/`AttackResult` 带 crit/miss，客户端飘字读服务端标记 |
| X12-SERVER | `a580c08` | 服务端权威 Buff 同步：`AttrSync.Buffs[{skillId,remainMs}]`，`buff_bar.gd` 读服务端数据，本地估算仅兜底 |
| trade_verify | `aa05b7b` | 既有 1 FAIL：根因在测试 harness（`enter_offline()` 被静态数据门控提前 return），测改 +6 行补前置加载，断言未动 |

## 2. 每项实测（协调员独立复验，非 Pi 自述）

### X3-SERVER：Miss / 暴击服务端标记

- **规则与数值来源**（写进提交说明）：
  - 命中用 OpenMU `GetHitChanceTo`（`defenseRate < attackRate` 时 `1 - def/atk`，否则 `hitChanceFloor` 0.03）。
  - 玩家 PvM：攻击 `5×Lv + 1.5×Agi + 0.25×Str`；防御骑士/法师 `Agi/3`、妖精 `0.25×Agi`。PvP 在 PvM 之上叠加 OpenMU 职业项（DK 攻击 `4.5×Agi+3×Lv`、DW `4×Agi+3×Lv`、Elf `0.6×Agi+3×Lv`；三职业 PvP 防御均含 `2×Lv`）。
  - 怪物 tplId 1–8 的 `attackRate`/`defenseRate` 来自 `docs/mu-data/monsters-lorencia.yaml`（已接进 `monsters.yaml` 与 catalog）；**tplId ≥ 9 无文档数值，yaml 不填，`attackRate==0` 跳过命中判定（必中），暴击照常**。
  - 暴击：通用 5%（原版 MU"幸运"规则，伤害取本次上限）；当前物品模型没有幸运选项，先对所有攻击统一按 5% 触发（等幸运物品选项建模后再挂接）。可调项在 `server/configs/combat.yaml`（`hitChanceFloor` 0.03、`critRatePct` 5），不 hardcode。
  - 判定走 `w.rnd`：`alwaysLow` 必中且暴击、`alwaysHigh` 不暴击；`newCombatWorld`/`newLorenciaWorld` 默认 `alwaysLow`。
- **改动**：新 `server/configs/combat.yaml`；`monsters.yaml` tplId 1–8 写 rates；新 `server/internal/game/hit.go`（182 行）；`combat.go`/`monster.go`（`strike`/`monsterSwing` 走命中与暴击，`tryAttack` 返回值 2→4，`Damage`/`AttackResult` 带 crit/miss）；`proto/msg.go`、`catalog.go`、`content.go`、`catalog.json`、`proto.ts` 同步；新 `hit_test.go`（`TestGetHitChanceToOpenMU` / `TestRollHitAlwaysLowHigh` / `TestMonsterRatesLoaded`）。
- **测试改动**：`tryAttack` 签名变化的机械适配（`combat_test.go`、`dash_test.go`、`events_test.go`、`town_test.go`、`class_advance_validation_test.go`）；`world_combat_test` 时间窗 8→15s、12→20s，Miss 包跳过伤害区间断言（Miss 伤害 0 按设计不入 3..10 区间，**断言本身未改弱**）。
- **复验**：`go vet` 过；`go test ./...` 全包 ok；`damage_pop_verify` PASS (0 failures，含 `CRIT pop from server crit marker` / `MISS pop from server miss marker`)；`combat_effects_verify`（.tscn）PASS。截图 `~/workspace/verification/ux-followup/x3-server/pops_crit_miss_{1280x720,844x390}.png` 亲眼看过：橙色暴击 "-77!"、白色 Miss、绿卓越、绿 +30、黄 -36、红 -14 六色齐全。

### X12-SERVER：服务端权威 Buff 同步

- **同步方式选择理由**（写进提交说明）：Buff 栏是本机玩家 UI；`AttrSync`（1024）本就只推给 owner，施法时立即推一帧，`expireShields` 挂在 `worldTick` 100ms 上（过期滞后 ≤100ms，倒计时误差 <1s）；AOI 是 enter/leave/revive 事件驱动、无周期 remainMs，塞进去要么 caster 中途拿不到权威剩余时间、要么向全视野广播本地 UI 状态。包增量约 +32B/buff；空列表恒编码 `"buffs":[]`，便于客户端识别会同步 buff 的服务端。
- **改动**：`proto/msg.go` 新增 `BuffState{skillId, remainMs}` + `AttrSync.Buffs`（恒存在）；`entity.go` 加 `ShieldSkill`；`combat.go` 放盾记 skillId、立即推 AttrSync、`buffsOf` / `expireShields`、过期推空 buffs；`buff_bar.gd` 读 `AttrSync.buffs` 为权威；`buff_bar_verify.gd` 加权威同步断言。
- **兜底条件**：仅当 AttrSync **没有** `buffs` 键时（旧服务端 / 旧快照 / 同步前离线）才用本地 `durationMs` 估算；一旦收到带 `buffs` 的帧即进入权威模式，本地施法估算不再覆盖；`buffs=[]` 后仍保持权威模式。
- **复验**：`go vet` 过；`go test ./...` 全包 ok（含 `TestBuffSyncShield`）；`buff_bar_verify` PASS (0 failures，含 `countdown follows server remainMs` 误差 <1s、`icon clears when AttrSync buffs=[]`、缺键回落本地估算）；`playable_smoke` PASS。截图 `~/workspace/verification/ux-followup/x12-server/buff_active_{1280x720,844x390}.png` 与 `buff_clear_{1280x720,844x390}.png` 亲眼看过：头像下金色盾图标 + 倒计时 "19"。

### trade_verify 既有 1 FAIL

- **根因**（测试 harness，非会话生命周期）：`trade_verify` 从未加载静态游戏数据，`GameApp.enter_offline()` 首行 `static_data_available()` 门控直接 return，`trade_state.reset()` 没跑到，之前收到的 1064 交易请求留在 `incoming` 里，第 98 行断言失败。生产代码在每次会话进出都重置 trade_state（`connect_server` / `enter_offline` / `end_session` / `_on_disconnected` 四处）；门控是有意设计且由 `preload_login_verify` 断言（全部入口在数据未加载时阻塞、登录按钮禁用）；真实客户端登录入口在数据加载完前禁用，所以真实新会话必定从数据就绪开始。
- **修法**：仅测改（`trade_verify.gd` +6 行）：最后一次 `enter_offline()` 前加 `app.static_data.start()` + 等 `StaticGameData.is_ready`（照搬 `quest_verify.gd:116-117` 的写法，加注释说明原因）；**断言本身未动**。
- **复验**：`trade_verify` PASS (0 failures，29 条 PASS，含 `new session resets pending trades`)；`playable_smoke` PASS。截图 `~/workspace/verification/ux-followup/trade/offers_locked_1280x720.png` 亲眼看过：交易窗口正常（对方 勇者·星辰、我交出 小型斧 +3 卓越、对方 治疗药水 ×12、锁定并确认成交 / 取消交易按钮齐全）。

## 3. 模型路由记录

- **X3-SERVER**：middle 首派查证、零落盘、主动停下问决策（服务端无任何暴击/命中/闪避规则）；middle 续派 1 调研、零落盘、又停下问两件事（tplId ≥ 9 无文档数值；约 26 处旧测试可能随机失败）；middle 续派 2 被运行时 SIGTERM 杀掉（~64 分钟）、**零落盘**；按 fallback 改走 **Cursor kiki / claude-opus-5.5**，一次跑通提交 `30d5f42`（~24 分钟）。
- **X12-SERVER**：middle 首派断流（`Anthropic stream ended before message_stop`，PI_EXIT=1，~27 分钟），已落盘服务端半成品（msg.go `BuffState` + `AttrSync.Buffs`、combat.go +37、entity.go +2、新 `buff_sync_test.go`）；按 fallback 改走 **Cursor kiki / claude-opus-5.5**，从断点续做提交 `a580c08`（~7 分钟）。
- **trade_verify**：middle 首派一次跑通提交 `aa05b7b`（~7 分钟）。
- **全程未用 GPT。**以上模型名以实际跑的为准，未编造。

## 4. 收尾回归（2026-11-09，回归脚本 `~/workspace/mu-game-work/ux-followup-regression.sh`，日志 `ux-followup-regression.log`）

16 项客户端测试**全部通过，0 failures**；服务端 `go vet` / `go test ./...` 全过。全日志 `FAIL` 计数为 0。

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
| game_feel_verify | failures=0 |
| game_feel_batch2_verify | failures=0 |
| damage_pop_verify | PASS (0 failures) |
| buff_bar_verify | PASS (0 failures) |
| trade_verify | PASS (0 failures) |
| combat_effects_verify（.tscn） | PASS |
| `go vet ./...`（server） | exit=0 |
| `go test ./...`（server） | 全包 ok |

## 5. 遗留（非阻塞）

1. **暴击通用 5% 待挂接幸运选项**：当前所有攻击统一按 5% 暴击（原版幸运规则）；等物品模型有了幸运选项后，暴击应改为"幸运物品才触发"，另立项。
2. **tplId ≥ 9 的怪物无命中/闪避数值**：`attackRate==0` 时跳过命中判定（必中），暴击照常；若以后要给高阶怪补 rates，从 `docs/mu-data` 或原版数据接，不要外推。
3. **既有遗留（本批未动）**：G13 rewards_text 显示"经验 0 · 金币 N"；G15 二代翅膀模型/图标是占位复用一代；G5 只有世界+系统频道。
