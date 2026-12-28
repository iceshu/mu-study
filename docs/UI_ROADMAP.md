# UI 优化路线图（草案）

本文件写给执行任务的 AI。按顺序做，每项完成后勾选 `[x]`，并补一行"结果"，写明改了哪些文件、跑了哪些测试、截图放在哪里。通用约定（命令、不能改坏的测试、代码风格）见 `docs/ROADMAP.md` 第 0 节。

## 0. 现状依据

截图来源：在本机用 `tests/ui_redesign_verify.gd`（输出目录改为 `/tmp/ui_shots`）渲染了 1280×720 和 844×390 两种分辨率下的 HUD、菜单、背包、装备、NPC 对话。该测试 232 项断言全部通过，但它只检查控件之间是否重叠、是否出屏、点击区域是否够大，不检查面板打开后上层是否还压着别的控件。

截图复现方法：

```sh
cd client/godot
sed 's#/home/hatch/workspace/verification/ui-redesign#/tmp/ui_shots#' tests/ui_redesign_verify.gd > tests/_ui_shots.gd
/Applications/Godot.app/Contents/MacOS/Godot --audio-driver Dummy --path . -s tests/_ui_shots.gd
rm tests/_ui_shots.gd
```

Linux 服务器上把 Godot 路径换成 `xvfb-run -a godot --rendering-method gl_compatibility`。

UI 代码概况：
- `scripts/ui/mu_hud.gd` 1468 行，HUD、菜单、背包、装备、NPC 对话都在这一个文件里，用代码创建控件，再加 `_draw()` 画圆钮和面板底图。
- 主题常量在 `scripts/ui/mu_theme.gd`。`shop_ui.gd` 另外定义了一套颜色（`GOLD`、`TEXT`、`BORDER`、`BG`），和 `MuTheme` 的数值不同。
- 13 个 UI 脚本里有 23 处 `add_theme_font_size_override`，其中多处是写死的 12、14、15、20、24。

---

## P0：面板打开后被压住（影响最大，改动小）

### [x] U1. 打开面板时，顶部按钮和调试文字不能盖在面板上
- **现象**：背包、装备、菜单、NPC 对话打开后，面板内部仍然显示 `forward_plus`、`FPS`、`PING`、`挂机 OFF`、`玩家优先`、`拾取 ON`、`菜单`、镜头高度按钮。背包第一行格子上叠着"玩家"两个字，装备面板里"玩家"看起来像一个页签。
- **原因**：这些按钮在 `mu_hud.gd` 里设了 `z_index = 12`（第 449、458、490 行附近），面板是 HUD 自己在 `_draw()` 里画的，层级是 0，所以按钮浮在面板之上。`_attack_priority_button`、`_auto_battle_button` 没设 z_index，但同样位于面板区域内。
- **要做**：
  1. 在 `mu_hud.gd` 里加一个函数，按 `_panel != ""` 统一切换顶部按钮、调试文字、药水按钮的 `visible`。在 `open_panel` 和 `close_panel` 里调用，`_layout_touch_ui()` 里也调用一次。
  2. 面板外的点击遮罩要拦住这些按钮的点击，确认打开面板后点右上角不会误触挂机。
- **验收**：在 `tests/ui_redesign_verify.gd` 里新增断言：每个面板打开时，上述控件要么 `visible == false`，要么矩形和面板矩形不相交。两种分辨率都要测。
- **结果**：`mu_hud.gd` 新增 `open_panel` / `_sync_panel_chrome_visibility`（`_panel != ""` 时隐藏 renderer/FPS/PING、挂机、玩家优先、拾取、菜单、镜头高度、药水槽；抬高 `_shield_panel` 并保证面板内按钮可点）。`ui_redesign_verify.gd` 增加双分辨率铬层/AFK 点击断言。测试 `ui_redesign_verify: PASS (0 failures)`。截图：`/home/hatch/workspace/verification/ui-roadmap/u1/`（复现：`u1-repro/`）。

### [x] U2. 操作提示条不能盖在面板上
- **现象**：`点地面移动 · 点怪物攻击 · 点NPC对话` 横穿背包和 NPC 对话正中，在菜单里看起来像第三个菜单按钮。
- **原因**：这条提示是 `scenes/map.tscn` 里的 `UI/Tip` 节点，文本在 `map_world.gd:146` 设置，一直显示，不受面板控制。
- **要做**：面板打开时隐藏 Tip。另外建议新玩家首次进入显示 8 秒后淡出，之后不再显示，是否显示过存到 `user://settings.cfg`。
- **验收**：同 U1，加一条 Tip 的断言。
- **结果**：`map_world.gd` 新增 `show_tip` / `sync_tip_visibility` / `_setup_tip_intro`（首启 8s 淡出，`gameplay/tip_intro_seen` 写入 `user://settings.cfg`）；`mu_hud.gd` 面板开闭时同步 Tip；`game_app.gd` 复用设置读写。`ui_redesign_verify.gd` 双分辨率 Tip 断言。截图：`/home/hatch/workspace/verification/ui-roadmap/u2/`。

### [x] U3. 正式包不显示调试信息
- **现象**：右上角一直显示渲染器名 `forward_plus` 和 FPS。
- **要做**：`_fps_label` 和 `_renderer_label` 只在 `OS.is_debug_build()` 或者设置里打开"显示帧率"时显示。PING 保留，玩家需要看。
- **验收**：测试里模拟非调试模式（把判断封装成可覆盖的函数），断言这两个标签不可见。
- **结果**：`mu_hud.gd` 新增 `_debug_labels_visible()` / `_is_debug_build()`（`_debug_build_override` 可测）；`_sync_panel_chrome_visibility` 仅在调试或 `gameplay/show_fps` 时显示 FPS/renderer，PING 仍随铬层。`game_app.gd` 新增 `show_fps`（默认 false）读写 `user://settings.cfg`。`ui_redesign_verify.gd` 双分辨率断言 release/开关/debug 三种模式；截图 `verification/ui-roadmap/u3/`。

### [x] U4. 面板不盖住血蓝条的数字
- **现象**：手机分辨率下打开面板后，左上角 HP、MP 只露出 `1234/`、`440/`。
- **要做**：二选一，执行前在结果里写明选了哪个：
  - A：面板打开时整块遮罩压暗背景，血蓝条一起压暗，不追求能看见（MU 手游的做法）。
  - B：`_panel_rect()` 在手机尺寸下避开左上角血蓝条区域。
  - 建议 A，改动小，面板也能保持 460 宽。
- **验收**：截图对比，写进结果。
- **结果**：选 **A**。`_shield_panel` 改为 `ColorRect`（`MuTheme.PANEL_SHADE`），复用 U1 点击关闭；新增 `_panel_layer` 在遮罩之上绘制面板，保持 460 宽清晰。`ui_redesign_verify.gd` 断言遮罩开/关与覆盖血蓝条。截图：`/home/hatch/workspace/verification/ui-roadmap/u4/`。

---

## P1：手机适配和可读性

### [x] U5. 刘海屏和圆角安全区
- **现象**：代码里没有调用 `DisplayServer.get_display_safe_area()`，所有贴边控件都按整个窗口布局。在有刘海或打孔屏的手机上横屏时，左上血条和右下技能盘会进入不可点区域。
- **要做**：在 `_layout_touch_ui()` 开头计算安全区边距（安全区和窗口坐标要按 `get_window().size` 与视口大小的比例换算），所有贴边布局都基于安全区矩形，而不是 `_vp()`。`virtual_stick.gd` 同样处理。
- **验收**：测试里把安全区函数替换成返回左侧 44 像素刘海的假值，断言血条和摇杆的 `position.x >= 44`。
- **结果**：`mu_hud.gd` / `virtual_stick.gd` 增加可覆盖 `_display_safe_area()`，按 window→viewport 比例换算 `_safe_rect()`；贴边布局（血条/头像/技能盘/小地图/摇杆）改走安全区。`ui_redesign_verify.gd` 假刘海 44px 断言 `portrait/vitals/stick.x >= 44`，U1–U4 回归仍通过。截图 `verification/ui-roadmap/u5/`。

### [x] U6. 字号统一，最小 14
- **现象**：`MuTheme.FS_TINY` 和 `FS_SMALL` 都是 14，没有区分。背包物品按钮、药水数量写死 12（`mu_hud.gd:414`、`item_detail.gd:191`），手机上不易看清。技能名和"x5"这类数量在截图中也很小。
- **要做**：
  1. `mu_theme.gd` 定义一组字号：`FS_TINY 12`（只用于角标数字，必须带描边）、`FS_SMALL 14`、`FS_BODY 16`、`FS_H2 20`、`FS_H1 28`。
  2. 所有写死的字号改为引用常量。用 grep `add_theme_font_size_override` 和 `default_font_size` 逐处替换。
  3. 用 `Theme` 资源统一设置，而不是每个控件单独覆盖；新建 `assets/ui/mu_theme.tres`，HUD 根节点设置 `theme`，子面板继承。
- **验收**：grep 不再出现数字字号（`MuTheme` 本身除外）。截图对比。
- **结果**：`MuTheme` 字号阶梯改为 TINY12/SMALL14/BODY16/H2 20/H1 28；新建 `assets/ui/mu_theme.tres`，HUD `_ready` 加载 Theme；背包格/技能名升到 FS_SMALL，角标/药水数量走 `apply_tiny_outlined`；写死字号全部改常量。`ui_redesign_verify` U1–U6 断言通过。截图 `verification/ui-roadmap/u6/`，改前对照 `u6-repro/`。

### [x] U7. 统一配色
- **现象**：`shop_ui.gd` 自带一套颜色，金色是 `(0.85, 0.68, 0.38)`，`MuTheme.TEXT_GOLD` 是 `(1.0, 0.86, 0.32)`，商店和其他面板颜色不一致。
- **要做**：删除 `shop_ui.gd` 里的颜色常量，改用 `MuTheme`。检查 `trade_ui.gd`、`quest_ui.gd`、`gear_panel.gd`、`login_ui.gd` 里的 `Color(` 字面量，能对应到主题的就替换。
- **验收**：商店、交易、任务三个面板截图放在一起对比。
- **结果**：删除 `shop_ui` 本地 GOLD/TEXT/BORDER/BG；五文件 `Color(` 字面量清零，改挂 `MuTheme`（登录页补 LOGIN_* / TEXT_MUTED / TEXT_WARN / TEXT_OK / SHADOW）。遮罩统一 `PANEL_SHADE`。`ui_redesign_verify` U1–U7 通过；`shop_verify`/`quest_verify` 通过。截图 `verification/ui-roadmap/u7/`（含三面板并列）。

### [x] U8. 空技能槽不显示空圆圈
- **现象**：剑士只有 2 个技能，小地图下方两个空的金边圆圈仍然显示（`mu_hud.gd:291` 只把按钮设为 disabled）。
- **要做**：没有技能的槽位整体隐藏（按钮和 `_draw()` 里画的圆钮都不画）。如果之后要做"转职解锁技能"，改成显示带锁图标的暗色槽，并提示"X 级解锁"。
- **验收**：剑士截图里只出现 2 个技能钮加普攻、突进、两个药水。
- **结果**：以 `slot_skill_id()==0` 为准隐藏空槽：按钮 `visible=false`，`_draw_static_skills` 不画对应圆钮/选中圈/标签；填充技能压进扇形前导位避免空洞。`ui_redesign_verify` 增加 U8 断言（剑士隐藏 2 空槽；魔法师/妖精隐藏 1 空槽）与技能盘特写；`skill_labels_test` 同步 visible/undrawn。截图 `verification/ui-roadmap/u8/`。

---

## P1：内容不再写死

### [x] U9. NPC 对话文本从配置读取
- **现象**：`mu_hud.gd:34` 写死了 3 个 NPC 的台词，武器商人安菲显示"商店尚未开放，敬请期待"。商店功能其实已经存在（`shop_ui.gd`），这句话和实际不符。
- **要做**：NPC 台词放进服务端 NPC 配置（`server/configs/` 下的 npc 配置加 `greeting` 字段），随 catalog 下发（参见 `docs/ROADMAP.md` 的 catalog 生成说明，改完要用 `UPDATE_CATALOG=1` 重新生成 `assets/catalog.json`）。客户端删除 `NPC_LINES`。
- **验收**：`TestBundledCatalogMatchesConfigs` 通过；NPC 对话截图显示新台词。
- **结果**：`npcs.yaml` 为 9201/9202/9203 增加 `greeting`；`NpcTpl.Greeting` + catalog `npcGreetings` 下发；客户端 `ServerRules.NPC_GREETINGS`，删除 `NPC_LINES`，缺省回退中性「你好。」；安菲引导进已开放商店。`go vet`/`go test` 全过；`npc_dialog_verify` / `npc_dialog_online_verify` / `ui_redesign_verify` 通过。截图 `verification/ui-roadmap/u9/`。

### [x] U10. 装备面板去掉开发文案
- **现象**：装备面板底部显示"离线: 仅装备基础衣合计""等级 / HP / MP：等待服务器同步"，空槽位显示"铠甲 空"。
- **要做**：离线提示只在 `GameApp.offline` 时显示，并且只在调试构建里显示。空槽位改成显示部位剪影图标（新增 `assets/ui/icons/slot_*.webp`，没有美术资源时先用暗色部位文字居中，不写"空"）。
- **验收**：在线状态截图里没有上述文字。
- **结果**：`item_detail.stat_text` 仅在 `GameApp.offline` 且 `_is_debug_build()` 时显示离线表；空装备槽改暗色居中部位名（无新图、无"空"）。`ui_redesign_verify` 增加 U10 断言；截图 `verification/ui-roadmap/u10/`。

---

## P2：手感和质感

### [x] U11. 面板打开和关闭动画
- **现象**：面板是瞬间出现和消失的。全部 UI 只有 `gear_panel.gd:94` 一处 tween。
- **要做**：面板打开时从 0.92 倍缩放和 0 透明度过渡到 1，用时 0.12 秒，关闭用时 0.08 秒。按钮按下时缩放到 0.94，松开回弹。动画期间不阻止输入。
- **验收**：测试断言打开 0.2 秒后面板 `modulate.a == 1`；动画不影响 U1 的点击遮罩断言。
- **结果**：`mu_hud.gd` 增加 `_panel_host` 开合缩放/淡入淡出（开 0.12s / 关 0.08s）与按钮 0.94 按下回弹；不锁输入；保留 U1 遮罩叠层与点外关闭。`ui_redesign_verify.gd` 增补 U11 断言（含 close/reopen）。截图 `verification/ui-roadmap/u11/`；复现 `u11-repro/`。日志 `mu-game-work/ui-u11-ui_redesign_verify.log` PASS (0 failures)。

### [x] U12. 技能冷却和不可用状态
- **要做**：先确认 `_draw()` 里技能钮的冷却显示方式，然后统一成：扇形遮罩顺时针转完、中间显示剩余秒数（大于 1 秒显示整数，小于 1 秒显示一位小数），冷却结束时金边闪一下。蓝不够时图标变灰并显示蓝色边框。
- **验收**：测试中设置冷却，断言剩余秒数文本正确；截图。
- **结果**：`mu_hud.gd` 增加冷却扇形（12 点起顺时针剩余比例）、秒数文本（>1s ceil 整数 / <1s 一位小数 / 恰 1.0→"1"）、冷却结束金边闪 0.35s、低蓝灰化+蓝边；`_test_skill_cd` 可注入。`ui_redesign_verify.gd` 增补 `_assert_u12_skill_cooldown` 与双分辨率冷却态特写。`ui_redesign_verify` PASS（997×PASS）；`skill_labels_test` PASS。截图 `verification/ui-roadmap/u12/`（含 `skills_cooldown_closeup*.png`）。注：`u12-repro/` 实为改后渲染，非改前基线。

### [x] U13. 背包物品品质和数量角标
- **要做**：格子边框颜色按物品品质区分（普通白、强化 +7 以上蓝、卓越绿，与 MU 一致），右下角数量角标、左上角强化等级角标。数据来自 inventory 同步里已有的 `lvl` 和 `exc` 字段。
- **验收**：用 `ui_redesign_verify.gd` 里已有的 +3 卓越武器样例截图。
- **结果**：`mu_theme.gd` 新增 `ITEM_BORDER_NORMAL`/`ITEM_BORDER_ENHANCED`、`item_quality_kind`/`slot_border_color`，`draw_slot` 按品质着边框；`mu_hud.gd` 背包格/装备格按品质画边框，右下 `Count`（×n）与左上 `Enhance`（+lvl）。`ui_redesign_verify.gd` 增补 `_assert_u13_item_quality` 与双分辨率 `bag_slots_closeup*`。`ui_redesign_verify` PASS（1050×PASS）；`bag_equip_verify` 0 failures。截图 `verification/ui-roadmap/u13/`（含 +3 卓越武器样例特写）；改前对照 `u13-repro/`。

---

## P3：结构整理（做完 P0–P2 之后再做）

### [x] U14. 拆分 `mu_hud.gd`
- **要做**：按功能拆成 `hud_vitals.gd`、`hud_skill_pad.gd`、`hud_top_bar.gd`、`bag_panel.gd`、`equip_panel.gd`、`npc_dialog.gd`，`mu_hud.gd` 只负责创建子节点、面板切换和布局。每拆一块就跑一次全部 UI 测试。
- 只搬代码，不改行为，不改公开函数名（测试和 `map_world.gd` 会调用 `open_panel`、`close_panel`、`cast_skill`、`use_hp_potion` 等，拆之前先 grep 出全部调用点）。
- **验收**：所有 UI 测试通过，截图和拆分前逐像素一致或只差抗锯齿。
- **结果**：拆成 `hud_vitals.gd` / `hud_skill_pad.gd` / `hud_top_bar.gd` / `bag_panel.gd` / `equip_panel.gd` / `npc_dialog.gd`（`class_name` RefCounted 模块，MuHud 保留公开 API 转发与面板/布局编排）。`mu_hud.gd` 1934→1379 行。调用点 grep 核对仍走 MuHud。`ui_redesign_verify` PASS（1050×PASS）；`bag_equip_verify` 0 failures；`skill_labels_test` PASS。截图 `verification/ui-roadmap/u14/`；改前对照 `u14-repro/`（`bag_slots_closeup` 逐像素一致，其余多为抗锯齿/FPS 等易变叠层）。日志 `mu-game-work/ui-u14-*.log`。

---

## 收尾

### [x] 回归
运行 `ui_redesign_verify`、`ui_nits_verify`、`hud_mobile_verify`、`bag_equip_verify`、`shop_verify`、`quest_verify`、`trade_verify`、`npc_dialog_verify`、`skill_labels_test`、`playable_smoke`。
- **结果**：首轮 10 项日志见 `~/workspace/mu-game-work/ui-final-*.log` / `ui-final-summary.txt`。7 项 PASS；`trade_verify` 既有 1 FAIL（不修）。`hud_mobile_verify`/`npc_dialog_verify` 仅 UI 分支 FAIL（干净 main PASS）→ 修于 `55925d6` 后重跑 PASS。`playable_smoke` 相对 main 缺 anim flush（非 U1–U14），不修。详见 `docs/UI_REPORT.md`。

### [x] 汇报
用中文写进 `docs/UI_REPORT.md`：每一项改前和改后的截图（两种分辨率）、改了哪些文件、测试结果。主观视觉效果需要真机确认的地方单独列出。
- **结果**：`docs/UI_REPORT.md` 已落盘（U1–U14 + 基线核对 + 回归总表 + 真机确认清单）。
