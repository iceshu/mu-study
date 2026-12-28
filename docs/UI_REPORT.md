# UI 路线图收尾报告（U1–U14）

- 工作区：`~/workspace/mu-worktrees/wt/ui-roadmap`，分支 `wt/ui-roadmap`
- 实现提交：`767b813`…`fc32f2a`（U1–U14）；收尾回归修复：`55925d6`
- 本收尾会话模型：`kiki` / `claude-opus-5.5`（`PI_PROVIDER=kiki` `PI_MODEL=claude-opus-5.5`；启动 `pi --provider kiki --model claude-opus-5.5`）
- 上一轮收尾 Pi（PID 12937）在回归跑完后被 VM 重启杀掉，日志 `ui-roadmap-final-pi.log` 为 0 字节、退出码未捕获；本轮续做基线核对 + 报告落盘，未重跑已通过的 7 项
- 截图根目录：`/home/hatch/workspace/verification/ui-roadmap/`（下文简称 `verification/ui-roadmap/`）
- 改前总基线：`verification/ui-roadmap/before/`（1280×720 与 844×390：`backpack` / `equipment` / `menu` / `npc_dialog` / `vitals` 均已确认存在）

---

## U1. 打开面板时隐藏顶部铬层

- **模型**：kiki / claude-opus-5.5（先前 middle 502：`kiro auth: Kiro 号池均在冷却中…ids=[16, 19]`，未采用）
- **提交**：`767b813 Hide HUD chrome while panels are open (U1).`
- **改动文件**：`mu_hud.gd`（`open_panel` / `_sync_panel_chrome_visibility`）；`ui_redesign_verify.gd`；`docs/UI_ROADMAP.md`
- **截图**
  - 改前：`verification/ui-roadmap/before/backpack.png`、`backpack_844x390.png`（及 `u1-repro/`）
  - 改后：`verification/ui-roadmap/u1/backpack.png`、`backpack_844x390.png`（另有 equipment/menu/npc/vitals 双分辨率，均存在）
- **测试**：`ui_redesign_verify` PASS (0 failures)

## U2. 操作提示条不能盖在面板上

- **模型**：kiki / claude-opus-5.5；失败路线：无
- **提交**：`1078a2d Hide operation tip while panels are open (U2).`
- **改动文件**：`game_app.gd`、`map_world.gd`、`mu_hud.gd`、`ui_redesign_verify.gd`、`docs/UI_ROADMAP.md`
- **截图**：改前 `u2-repro/` / `before/`；改后 `u2/backpack.png`、`backpack_844x390.png`（及 equipment/menu/npc 双分辨率，均存在）
- **测试**：`ui_redesign_verify` PASS (0 failures)

## U3. 正式包不显示调试信息

- **模型**：kiki / claude-opus-5.5；失败路线：无
- **提交**：`fcd6cc8 Hide FPS and renderer labels outside debug builds (U3).`
- **改动文件**：`game_app.gd`（`show_fps`）、`mu_hud.gd`（`_debug_labels_visible`）、`ui_redesign_verify.gd`、`docs/UI_ROADMAP.md`
- **截图**：改前 `before/vitals.png`、`vitals_844x390.png` / `u3-repro/`；改后 `u3/vitals.png`、`vitals_844x390.png`（均存在）
- **测试**：`ui_redesign_verify` PASS (0 failures)

## U4. 面板遮罩压暗（选 A）

- **模型**：kiki / claude-opus-5.5；失败路线：无
- **提交**：`2bf1445 Dim the HUD behind open panels with a shared shade (U4 A).`
- **改动文件**：`mu_theme.gd`（`PANEL_SHADE`）、`mu_hud.gd`（ColorRect 遮罩 + `_panel_layer`）、`ui_redesign_verify.gd`、`docs/UI_ROADMAP.md`
- **截图**：改前 `u4-repro/` / `before/`；改后 `u4/backpack.png`、`backpack_844x390.png`（均存在）
- **测试**：`ui_redesign_verify` PASS (0 failures)

## U5. 刘海屏和圆角安全区

- **模型**：kiki / claude-opus-5.5；失败路线：无
- **提交**：`fcde894 Inset touch HUD and virtual stick into display safe area (U5).`
- **改动文件**：`mu_hud.gd`、`virtual_stick.gd`、`ui_redesign_verify.gd`、`docs/UI_ROADMAP.md`
- **截图**：改前 `u5-repro/`；改后 `u5/vitals.png`、`vitals_844x390.png`、`vitals_notch.png`、`stick_notch.png`（均存在）
- **测试**：`ui_redesign_verify` PASS (0 failures)；假刘海 portrait/vitals.x=56、stick.x=68

## U6. 字号统一，最小 14

- **模型**：kiki / claude-opus-5.5；失败路线：无
- **提交**：`d240358 Unify UI font sizes via MuTheme scale and shared Theme (U6).`
- **改动文件**：`mu_theme.gd`、`assets/ui/mu_theme.tres`、`mu_hud.gd`、`item_detail.gd`、`shop_ui.gd`、`trade_ui.gd`、`gear_panel.gd`、`login_ui.gd`、`skill_range_indicator.gd`、`ui_redesign_verify.gd`、`docs/UI_ROADMAP.md`
- **截图**：改前 `u6-repro/`；改后 `u6/backpack.png`、`backpack_844x390.png`、`skills_closeup.png`（均存在）
- **测试**：`ui_redesign_verify` PASS (0 failures)；字面数字字号 grep 清零

## U7. 统一配色

- **模型**：kiki / claude-opus-5.5；失败路线：无
- **提交**：`8c79f44 Unify panel chrome colors via MuTheme constants (U7).`
- **改动文件**：`mu_theme.gd`、`shop_ui.gd`、`trade_ui.gd`、`quest_ui.gd`、`gear_panel.gd`、`login_ui.gd`、`ui_redesign_verify.gd`、`docs/UI_ROADMAP.md`
- **截图**：改前 `u7-repro/`；改后 `u7/backpack.png`、`backpack_844x390.png`、`panels_compare_1280x720.png`（均存在）
- **测试**：`ui_redesign_verify` PASS；`shop_verify`/`quest_verify` PASS；`trade_verify` 既有 1 FAIL（见下）

## U8. 空技能槽不显示空圆圈

- **模型**：kiki / claude-opus-5.5；失败路线：无（上一路 Pi 重启，空日志不以空日志编造）
- **提交**：`2a4e1df Hide empty skill slots from the touch skill fan (U8).`
- **改动文件**：`mu_hud.gd`、`ui_redesign_verify.gd`、`skill_labels_test.gd`、`docs/UI_ROADMAP.md`
- **截图**：改后 `u8/skills_closeup.png`、`skills_closeup_844x390.png`（均存在）
- **测试**：`ui_redesign_verify` PASS（851×PASS）；`skill_labels_test` PASS；touch=[1,2] keyboard=[1,2]

## U9. NPC 对话文本从配置读取

- **模型**：kiki / claude-opus-5.5；Pi 日志曾仅一行 `Anthropic stream ended before message_stop`（缓冲问题，以启动参数与落盘代码为准）
- **提交**：`24ba320 Load NPC dialog greetings from catalog config (U9).`
- **改动文件**：`server/configs/npcs.yaml`、`content.go`/`catalog.go`/`catalog_test.go`、`catalog.json`、`server_rules.gd`、`mu_hud.gd`、`npc_dialog_*_verify.gd`、`ui_redesign_verify.gd`、`docs/UI_ROADMAP.md`
- **截图**：改后 `u9/npc_dialog.png`、`npc_dialog_844x390.png`（均存在）
- **测试**：`go vet`/`go test` 全过；`npc_dialog_verify` / `npc_dialog_online_verify` / `ui_redesign_verify` PASS

## U10. 装备面板去掉开发文案

- **模型**：kiki / claude-opus-5.5；失败路线：无
- **提交**：`e7f524f Hide equip-panel offline tip and empty-slot 空 copy (U10).`
- **改动文件**：`item_detail.gd`、`mu_hud.gd`、`ui_redesign_verify.gd`、`inventory_test.gd`、`bag_equip_verify.gd`、`docs/UI_ROADMAP.md`
- **截图**：改前 `u10-repro/`；改后 `u10/equipment.png`、`equipment_844x390.png`（均存在）
- **测试**：`inventory_test` / `bag_equip_verify` / `ui_redesign_verify` 均为 PASS (0 failures)

## U11. 面板打开和关闭动画

- **模型**：kiki / claude-opus-5.5（外层曾 `sub2api-gpt61`/`gpt-6.1-sol` 仅委派）
- **失败路线（原文）**：
  1. Pi exit 1：`Anthropic stream ended before message_stop`
  2. `godot: not found` EXIT:127
  3. 首轮断言 4 FAIL（按钮回弹过冲 / modulate 未到 1）；修后 PASS
- **提交**：`d9ada43 Add panel open/close animation (U11)`
- **改动文件**：`mu_hud.gd`（`_panel_host` 开合动画）、`ui_redesign_verify.gd`、`docs/UI_ROADMAP.md`
- **截图**：改前 `u11-repro/`；改后 `u11/inventory_before/open/closed_{1280x720,844x390}.png` 及 backpack 双分辨率（均存在）
- **测试**：最终 `ui_redesign_verify` PASS（959×PASS）

## U12. 技能冷却和不可用状态

- **模型**：kiki / claude-opus-5.5
- **失败路线（原文）**：上一路 Pi exit 1：`Anthropic stream ended before message_stop`；`u12-repro/` 为改后污染图，非改前基线
- **提交**：`38b521a Unify skill cooldown sweep and low-mana state (U12).`
- **改动文件**：`mu_hud.gd`、`ui_redesign_verify.gd`、`docs/UI_ROADMAP.md`
- **截图**：`u12/skills_cooldown_closeup.png`、`skills_cooldown_closeup_844x390.png`（均存在）
- **测试**：`ui_redesign_verify` PASS（997×PASS）；`skill_labels_test` PASS

## U13. 背包物品品质和数量角标

- **模型**：kiki / claude-opus-5.5
- **失败路线（原文）**：上一路 Pi exit 1：`Anthropic stream ended before message_stop`；本轮首跑 Parse Error（`_shot_bag_slots_closeup` 缺 `Rect2` 注解），修后 PASS
- **提交**：`20096a5 Add bag item quality borders and count/enhance badges (U13).`
- **改动文件**：`mu_theme.gd`、`mu_hud.gd`、`ui_redesign_verify.gd`、`docs/UI_ROADMAP.md`
- **截图**：改前 `u13-repro/`；改后 `u13/bag_slots_closeup.png`、`bag_slots_closeup_844x390.png`、`backpack.png`、`backpack_844x390.png`（均存在）
- **测试**：`ui_redesign_verify` PASS（1050×PASS）；`bag_equip_verify` 0 failures

## U14. 拆分 mu_hud.gd

- **模型**：kiki / claude-opus-5.5；失败路线：无
- **提交**：`fc32f2a Split mu_hud.gd into focused HUD modules (U14).`
- **改动文件**：新增 `hud_vitals.gd` / `hud_skill_pad.gd` / `hud_top_bar.gd` / `bag_panel.gd` / `equip_panel.gd` / `npc_dialog.gd`；`mu_hud.gd`（1934→1379）；`ui_redesign_verify.gd`；`docs/UI_ROADMAP.md`
- **截图**：改前 `u14-repro/`；改后 `u14/` 全套双分辨率（backpack/equipment/skills/bag_slots 等均存在）；`bag_slots_closeup` 逐像素一致
- **测试**：基线与拆后 `ui_redesign_verify` PASS；`bag_equip_verify` 0 failures；`skill_labels_test` PASS

## 收尾回归修复（`55925d6`）

干净 `main`（`3594beb`，worktree `~/workspace/mu-repo`）基线核对：

| 测试 | UI 分支首轮 | 干净 main | 结论 |
|------|-------------|-----------|------|
| `hud_mobile_verify` | FAIL 6 | PASS (0) | **UI 回归**（U5 窄屏 vitals 探测忽略传入 vp；U11 关闭动画后旧测试未等待） |
| `npc_dialog_verify` | FAIL 1 | PASS (0) | **UI 回归**（U11 关闭动画，shield 点按后未等待） |
| `playable_smoke` | Assertion `HpBar != null`（L54）+ `GameApp` 编译错 | PASS (0) | **非 U1–U14 引入**：分支缺 main 上 anim-roadmap 的 visual flush / 去类型注解；不扩范围不修 |

修复（仅 UI 回归）：

- `hud_vitals.gd`：`_safe_rect_for(vp)` 把安全区 inset 映射到探测用视口，窄屏 vitals 正确收缩
- `hud_mobile_verify.gd` / `npc_dialog_verify.gd`：等待 U11 `_panel_closing`；✕ 父节点允许为 `_panel_host`

重跑后（日志已备份 `*.log.bak-pre-rerun` 并覆盖 `ui-final-*.log`）：

- `hud_mobile_verify` → PASS (0 failures)，EXIT 0
- `npc_dialog_verify` → PASS (0 failures)，EXIT 0

---

## 需真机 / 人工确认（主观与环境相关）

- FPS 仲裁；`aoi_frame_verify` / `fps_budget_verify` Mac 仲裁
- U2 首访 8 秒淡出真实流程
- U4 面板下控件真机点击
- U5 指示器 / 取消区触屏手感
- U8 冷启动时长
- U12 冷却扇形 / 低蓝边框观感；U12 repro 非真基线
- U13 品质边框 / 角标观感；+7 蓝边无种子样例实拍
- U14 拆分后真机表现
- U10/U11/U12 日志里既有的 `Drawing is only allowed inside NOTIFICATION_DRAW` ERROR（既有，非本收尾新引入）
- `trade_verify` 既有 1 FAIL：`new session resets pending trades`（U7 已核对，**不修**）
- `playable_smoke` 相对 main 的分支滞后（见上，**不修**）

---

## 全量回归总表（10 项）

日志目录：`~/workspace/mu-game-work/ui-final-<name>.log`。首轮汇总见 `ui-final-summary.txt`（START 2026-11-08T07:17:42Z）。`hud_mobile` / `npc_dialog` 于 2026-11-08T07:46Z 修复后重跑覆盖日志。

| 测试 | 结果 | 备注 | 日志 |
|------|------|------|------|
| `ui_redesign_verify` | PASS (0 failures)，1050×PASS，EXIT 0 | 未重跑 | `ui-final-ui_redesign_verify.log` |
| `ui_nits_verify` | PASS (0 failures)，24×PASS，EXIT 0 | 未重跑 | `ui-final-ui_nits_verify.log` |
| `hud_mobile_verify` | PASS (0 failures)，EXIT 0 | 首轮 FAIL 6 → 修后重跑 PASS | `ui-final-hud_mobile_verify.log` |
| `bag_equip_verify` | 0 failures，55×PASS，EXIT 0 | 未重跑 | `ui-final-bag_equip_verify.log` |
| `shop_verify` | PASS (0 failures)，68×PASS，EXIT 0 | 未重跑 | `ui-final-shop_verify.log` |
| `quest_verify` | failures=0，11×PASS，EXIT 0 | 未重跑 | `ui-final-quest_verify.log` |
| `trade_verify` | FAIL (1 failures)，EXIT 1 | 既有缺陷，不修 | `ui-final-trade_verify.log` |
| `npc_dialog_verify` | PASS (0 failures)，EXIT 0 | 首轮 FAIL 1 → 修后重跑 PASS | `ui-final-npc_dialog_verify.log` |
| `skill_labels_test` | PASS (0 failures)；touch=[1,2] keyboard=[1,2]，EXIT 0 | 未重跑 | `ui-final-skill_labels_test.log` |
| `playable_smoke` | Assertion failed L54（`HpBar`）；另有 `GameApp` Compile Error | 相对 main 分支滞后，非 U1–U14 回归，不修 | `ui-final-playable_smoke.log` |

干净 main 基线日志：`~/workspace/mu-game-work/ui-baseline-main/{hud_mobile_verify,npc_dialog_verify,playable_smoke}.log`（三项均 PASS / EXIT 0）。
