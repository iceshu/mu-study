# 今晚摸底路线图（NIGHT_ROADMAP）

基线：`wt/night-survey` @ `9bdefb9`（勿 pull）。**只调研、只写本文件**；执行由后续小步派发。

执行约定沿用 `docs/ROADMAP.md` 第 0 节：不谎报完成；不动与本项无关的文件；不动 `export_presets.cfg` / `map_data.json`。

---

## 0. 已排除项（已排队 / 他路负责，本图不展开）

| ID | 说明 |
|---|---|
| O3 | Godot 测试统一入口（RUNNING，middle） |
| O4 | Godot 测试进 CI（依赖 O3） |
| O5 / O6 | 拆 `game_app.gd` / `map_world.gd`（**不要重复列拆分**） |
| O7 | G13 `rewards_text`「经验 0」+ 队伍聊天频道 + `skill_labels` 绘制噪音 |
| O8 | 复核 `Skeleton_Attack` 片段长度 |
| O9 | 冷启动进图 <1s（**需 Mac 真机**） |
| F1 | 详情弹层 844×390 拥挤 / 与装备 footer 重叠 |
| F2 | B5 顶栏饰件与标题重叠 |
| G13 / G5 队伍频道 | 归 O7 |
| 暴击→幸运选项 | 新玩法，等用户 |
| G15 二代翅膀**美术**替换 | 占位模型/图标，等素材（代码白名单见 N3） |
| 幻术园等六区数值 TBD | 等用户定稿 |
| 卡利马 Lost Map 入口与分层 | 另立项，等用户 |

---

## 1. 摸底方法（读代码确认；未跑真机 / 未跑全量测试）

**读过的材料**

- `docs/ROADMAP.md`（§0 硬规则 + 收尾遗留）、`docs/OPT_ROADMAP.md`、`docs/UI_ATTR_ROADMAP.md`
- `docs/GAP_REPORT.md` / `UX_FOLLOWUP_REPORT.md` / `ROADMAP_REPORT.md` / `ANIMATION_REPORT.md` 遗留段
- `~/workspace/goals/like-mobile-mmorpg/hidden_files/NIGHT_QUEUE.md`（至条目 145；OPEN：F1/F2；RUNNING：O3）
- `server/configs/{shops,items,upgrades,monsters,spawns,server}.yaml` 与 `server/internal/game/{world,gear,gear_upgrade,party,hit,elbeland,darkforest,…}.go`
- 客户端：`entity_view.gd`（名牌/翅膀）、`quest_state.gd`、`chat_box.gd`、`enhance_ui.gd`、`codec.gd`；`map_world.gd` / `game_app.gd` / `mu_hud.gd` **仅看行数**（2089 / 1783 / 1621，拆分归 O5/O6）

**跑过的命令（只读）**

- `git rev-parse HEAD` → `9bdefb9…`；`git status -sb` → 干净 `wt/night-survey`
- `rg`：TODO/FIXME/TBD、socket/卸下、204/205、CritRate、channel switch、`no_depth_test`、翅膀白名单、商店/掉落
- `wc -l` 三大客户端脚本；`env | rg PI_` → `PI_MODEL=claude-opus-5.5`
- **未** `go test ./...`、**未** Godot 全量、**未** Mac 真机（结论标【读代码】）

---

## 2. 今晚可派小项（按优先级）

| ID | 标题 | 一句话说明 | 验收标准 | 大小 | 状态 | 依赖 |
|---|---|---|---|---|---|---|
| **N1** | Boss/怪物名牌不被模型挡住 | `_build_label` / `HpBar` 未设 `no_depth_test`，飘字已设（`entity_view.gd` ~927–960 vs ~1099）；高模会挡住名牌半截 | 离线预览高大 Boss：名牌与血条完整可见；可选截图；不破 `playable_smoke` / 相关 entity 测 | S | done | — |
| **N2** | 生命/种子宝石进商店 | `shops.yaml` 仅武器店 1–12 + 药 101/102；204/205 有 `items.yaml`+`upgrades.yaml` 但无商店行【读代码】 | 仓库店（shopId 2）可买 204/205；`UPDATE_CATALOG=1` 后 `TestBundledCatalogMatchesConfigs`；`shop_verify` 能看到新货 | S | done | — |
| **N3** | 二代翅膀客户端显示白名单 | `_sync_wings`：`tpl_id in [401,402,403]`（~1238）；YAML 二代为 411–413，装备后翅膀不显示【读代码】 | 装备 411/412/413 显示翅膀、卸下消失；扩展 `wings_verify`；AOI `wings` 字段远程同显 | S | done | — |
| **N4** | 线上怪物名牌等级别再瞎显示 | `_icewind_spec` 对 calmness/六区等要求 `GameApp.offline`（~139–152）；空 spec 回退 `"Lv.12 "`（~932）——线上新图名牌等级错【读代码】 | 线上/离线同图同怪名牌等级一致（读 region 或 catalog）；无 `Lv.12` 瞎回退；相关 region verify 不破 | S | done | — |
| **N5** | 204/205 掉落来源 | 世界 Boss `dark_overlord` 只掉 201–203（`monsters.yaml` ~2159）；全仓无 204/205 drop 行【读代码】 | Boss 或指定高阶怪表含低概率 204/205；Go 掉落测或配置断言；经济勿过高（建议 ≤201 档） | S | done | — |
| **N6** | 镶嵌卸下·服务端 | `applyUpgrade` 只顺序追加 `socket:N`，无卸孔/替换 API；协议仅 1045/1046【读代码】 | 新 C2S（或约定增强）可清最后一孔或指定孔；耗金/耗宝石规则进 `upgrades.yaml`；固定种子 Go 测；成功先 `savePlayer` | S | done | — |
| **N7** | 镶嵌卸下·客户端 | `enhance_ui.gd` 仅增强/追加/镶嵌正向，无卸孔按钮【读代码】 | 强化台对已镶嵌装备可卸孔并刷新摘要；`enhance_chaos_verify` 扩展断言 | S | done | N6 |
| **N8** | 名牌高度随模型抬头 | `_label.position.y = 2.45` 写死；Boss 缩放后头顶更高，名牌埋进网格【读代码·推断观感】 | 按模型 AABB/scale 抬名牌+血条；与 N1 同截图验收；矮怪不飞太高 | S | done | N1（可同 PR） |
| **N9** | 出站 JSON 整型消毒 | `Codec.encode` 直接 `JSON.stringify`（`codec.gd:9`）；Godot 易把 int 编成 `1.0`，Go 反序列化会炸（ROADMAP §0）【读代码·隐患】 | `Codec` 或 `_request` 递归把整值 float→int；单测覆盖 path/skillId；既有 net 测不破 | S | done | — |
| **N10** | 祝福/灵魂宝石常规可得 | 201–203 `price` 空且不在 `shops.yaml`；除世界 Boss 外难稳定获取【读代码】 | 药商或铁匠小量高价出售 **或** 中层怪极低掉落；更新 catalog；商店/掉落测 | S | done | — |
| **N11** | 队长踢人 | `party.go` 仅 invite/reply/leave，无 kick；客户端无踢人入口【读代码】 | 队长可将成员移出；被踢方收空 PartySync；Go 测 + `party` UI 按钮 | S | done | C2S_PartyKick=1099（不撞 1098），被踢方收空 PartySync、其余成员收更新 PartySync，队长不能踢自己；Go 全过（TestPartyKick PASS），party_verify PASS（0 failures，68 断言） |
| **N12** | AOI/注释与二代翅膀一致 | `proto.AOIEntity` 注释仍写 Wings 401–403（`msg.go`）；服务端已发任意 `Equip["wings"].TplID`【读代码】 | 注释改为 401–403/411–413；可选测 AOI 快照含 411 | S | done | N3 |

### 拆法备忘（若派工时觉得 N6 偏大）

- N6a：协议 + `tryUnsocket` + YAML 费用 + 测试
- N6b：失败/满孔/翅膀不可镶嵌等边界（可并入 N6a 若仍 S）

---

## 3. 需用户 / 需 Mac / blocked（不派代码）

| 事项 | 状态 | 证据 / 原因 |
|---|---|---|
| 幽暗森林 / 幻术园 / 狼魂 / 坎特鲁 / 卡利马 / 卡伦特 **数值定稿** | 需用户 | `*MinLevel`/`Fee`/`monsters.yaml` 段均标 TBD |
| 卡利马 **Lost Map** 入口与分层玩法 | 需用户 | `spawns.yaml` 注释；另立项 |
| 暴击改为 **幸运装备** 才触发 | 需用户 | `hit.go` 默认 `CritRatePct: 5`；需物品幸运选项 |
| G15 二代翅膀 **独立模型/图标** | 需用户 | `items.yaml` 占位注释；Tripo 余额策略 |
| 美杜莎等 **石化凝视** | 需用户 / blocked | `monsters.yaml`「石化凝视未实现」——新战斗状态机 |
| O9 冷启动进图 <1s；翅膀帧率；走路/音效听感 | 需 Mac 真机 | VM llvmpipe 不能作结 |
| O8 `Skeleton_Attack` 0.00s | 需 Mac 或 anim_profile | `ANIMATION_REPORT.md` |

---

## 4. 建议今晚派单顺序

1. **N1 → N3 → N2**（最稳：纯客户端可视 bug → 一处白名单 → 配置商店）
2. N4 → N5 → N10（名牌正确性 + 宝石经济闭环）
3. N6 → N7（镶嵌卸下，服务端先行）
4. N8（可与 N1 合并）、N9、N11、N12 作填缝

**ready 小项合计：10**（N1/N3 已 done；目标 8–15）。前 3 项里下一项：**N2 204/205 进商店**。

### N1 结果
- 提交：本分支 `feat(client): N1 nameplate/HpBar no_depth_test`（单提交，提交号以 `git log --grep "N1 nameplate"` 为准）。
- 改动：`client/godot/scripts/game/entity_view.gd` — `_label` 与 `HpBar` 设 `no_depth_test = true`（与飘字一致）；新增 `client/godot/tests/n1_nameplate_depth_verify.gd`。名牌高度未动（N8）。
- 实测（VM xvfb + gl_compatibility / llvmpipe，未跑真机）：离线 `devias` **冰后**（previewId=9360，`scale=4.5`，`mu_icewind_ice_queen.glb`）；`n1_nameplate_depth_verify` PASS（0 failures，断言 `_label`/`HpBar`.no_depth_test）；`playable_smoke` PASS exit=0；`aoi_phase_diag`（`entity_view_aoi_diag`）EXIT=0。截图（不入库）：`~/workspace/mu-game-work/n1-nameplate-ice-queen.png`。

### N3 结果
- 提交：本分支 `feat(client): N3 gen2 wings display whitelist`（单提交，提交号以 `git log --grep "N3 gen2"` 为准）。
- 改动：`client/godot/scripts/game/entity_view.gd` — `_sync_wings` 白名单扩展为 `401–403, 411–413`（不换模型/图标）；`client/godot/tests/wings_verify.gd` — 本地 411/412/413 装备/卸下 + AOI 远端同显断言。未改 `server/` / `items.yaml`。
- 实测（VM xvfb + gl_compatibility / llvmpipe，未跑真机）：`wings_verify` PASS（`WINGS_VERIFY failures=0`）；`playable_smoke` PASS exit=0。未跑真机。

### N2 结果
- 提交：本分支 `feat(server): N2 life/seed gems in warehouse shop`（单提交，提交号以 `git log --grep "N2 life"` 为准）。
- 改动：`server/configs/shops.yaml` shopId 2 增加 204/205，买入价各 50000（201–203 无商店价；对齐 `items.yaml` price=50000 与升级耗金尺度）；`UPDATE_CATALOG=1` 同步 `client/godot/assets/catalog.json`；`TestWarehouseShopSellsLifeAndSeedGems`；`shop_verify.gd` 断言仓库店 4 行且含 204/205。
- 实测：`go vet ./...` 通过；`go test ./...` 全过（含 catalog / warehouse shop）；`shop_verify` PASS（0 failures，含 YAML offer 204/205）。未跑真机。

### N4 结果
- 提交：本分支 `feat(client): N4 online nameplate levels from region`（单提交，提交号以 `git log --grep "N4 online nameplate"` 为准）。
- 改动：`client/godot/scripts/game/entity_view.gd` — `_icewind_spec` 去掉 calmness/六区 `GameApp.offline` 门控；名牌去掉 `Lv.12` 瞎回退（无 region level 则只显示名字）。`client/godot/scripts/ui/target_frame.gd` — 同步去掉默认 12。`client/godot/tests/target_frame_verify.gd` — 未知等级期望 `Lv.?`。新增 `client/godot/tests/n4_nameplate_level_verify.gd`。未改 `server/`。
- 实测（VM，`PI_MODEL=claude-opus-5.5`，未跑真机）：`n4_nameplate_level_verify` PASS（0 failures；online/offline darkforest/calmness/kalima/karutan 同级，lorencia 无 `Lv.12`）；`darkforest_verify` PASS；`crywolf_verify` PASS；`playable_smoke` PASS；`target_frame_verify` PASS（failures=0）。`kalima_verify`/`karutan_verify` 在基线 `f9dc8dd` 同环境也因 `current_scene==null` 超时（与本改无关）；`calmness_verify` 因模型 bones/AnimationPlayer 断言失败（与名牌无关）。

### N5 结果
- 提交：本分支 `feat(server): N5 dark_overlord drops life/seed gems`（单提交，提交号以 `git log --grep "N5 dark_overlord"` 为准）。
- 改动：`server/configs/monsters.yaml` — 世界 Boss `dark_overlord` drops 增加 204 chance=0.15、205 chance=0.12（均 ≤201 的 0.5）；`TestDarkOverlordDropsLifeAndSeedGems` 配置断言。掉落不进 catalog，未改 `catalog.json`。
- 实测（`PI_MODEL=claude-opus-5.5`）：`go test ./internal/game -run TestDarkOverlordDropsLifeAndSeedGems` PASS；`go vet ./...` 通过；`go test ./...` 全过。未跑真机。

### N6 结果
- 提交：本分支 `feat(server): N6 unsocket API`（单提交，提交号以 `git log --grep "N6 unsocket"` 为准）。
- 改动：协议 `1097/1098`（`CmdC2SUnsocket` / `CmdS2CUnsocketResult`）；`tryUnsocket`/`handleUnsocket`（socket=0 清最高孔，1–5 指定孔；翅膀/无孔/耗尽拒绝且不扣资源；成功先 `savePlayer`）；`upgrades.yaml` 增 `unsocket` 规则 id 210–214（jewel 205、gold 20000、rate 100）；`UPDATE_CATALOG=1` 同步 catalog；固定 PCG 种子测成功/失败分支。
- 实测（`PI_MODEL=claude-opus-5.5`）：`TestUnsocketClearsLastOrSpecific` / `TestUnsocketRejectsPreserveResources` / `TestUnsocketSeededFailureKeepsSocket` / `TestUnsocketSavesOnAcceptedAttempt` PASS；`go vet ./...` 通过；`go test ./...` 全过。未跑真机 / 未做客户端（N7）。

### N7 结果
- 提交：本分支 `feat(client): N7 unsocket UI`（单提交，提交号以 `git log --grep "N7 unsocket"` 为准）。
- 改动：`proto.gd` 同步 `1097/1098`；`inventory.gd`/`game_app.gd` 增加 `unsocket_payload`/`send_unsocket`/`unsocket_result`；`enhance_ui.gd` 对已镶嵌装备显示「卸下镶嵌 · 清最高孔」（耗种子宝石 205 + catalog unsocket 金币，socket=0）；回包不改背包，等 1026 刷新摘要；`enhance_chaos_verify` 扩展协议/字段/按钮/摘要断言。未改 `server/`。
- 实测（`PI_MODEL=claude-opus-5.5`）：`enhance_chaos_verify` failures=0（含 CmdC2SUnsocket/CmdS2CUnsocketResult、UnsocketReq 字段、卸孔按钮可见可点、1098 不改袋、1026 后孔数刷新）。未跑真机 / 未跑截图。

### N10 结果
- 提交：本分支 `feat(server): N10 bless/soul/maya gems in warehouse shop`（单提交，提交号以 `git log --grep "N10 bless"` 为准）。
- 改动：商店路线——`server/configs/items.yaml` 为 201/202/203 设 `stack:99` 与 price `50000/60000/80000`；`shops.yaml` shopId 2 挂售同价（≥ N2 的 204/205=50000，兼顾 N6 卸孔 20000+205）；`UPDATE_CATALOG=1` 同步 `catalog.json`；`TestWarehouseShopSellsBlessSoulMayaGems`；`shop_verify.gd` 断言仓库店 7 行含 201–203。
- 实测（`PI_MODEL=claude-opus-5.5`）：`TestWarehouseShopSellsBlessSoulMayaGems` / `TestBundledCatalogMatchesConfigs` PASS；`go vet ./...` 通过；`go test ./...` 全过；`shop_verify` PASS（0 failures，含 201=50000 / 202=60000 / 203=80000）。未跑真机。

### N12 结果
- 提交：本分支 `chore: N12 AOI wings comment 401-403/411-413`（单提交）。
- 改动：`server/internal/proto/msg.go` / `client/net/src/proto.ts` AOI Wings 注释改为 401-403/411-413；`server/README.md` 翅膀说明同步；`TestSnapshotsCarryPlayerClass` 断言 AOI 快照含 411。未改逻辑/数值/协议。
- 实测：`go vet ./...` 通过；`go test ./...` 全过（含 `TestSnapshotsCarryPlayerClass`）。未跑真机。
