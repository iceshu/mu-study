# UI 美术换皮路线图（2026-11-08）

执行约定沿用 `docs/ROADMAP.md` 第 0 节：每项完成后把 `[ ]` 改成 `[x]`，补一行「结果」（提交号 + 截图路径 + 实测）；不谎报完成；不动与本项无关的未提交文件（Godot `.uid` / `.import` / `project.godot`）。

已完成、不再重复：`UI_ROADMAP.md` U1–U14（布局/层级/字号/配色常量/面板动画/品质描边/`mu_hud` 拆分）。本路线图只解决「看起来像代码画的后台」→「有贴图质感的手游面板」。

风格默认：**奇迹系暗黑重金属边框**（深蓝底 + 金边）。与 `MuTheme` 现有色板一致；不要做成王者扁平亮色，也不要拆包官方奇迹/王者素材。

## 0. 现状证据

### 0.1 全是代码画的色块

- `MuTheme.draw_panel` / `draw_slot` / `draw_bar` / `button_box`（`scripts/ui/mu_theme.gd`）全部 `draw_rect` + `StyleBoxFlat`。
- 全项目 `StyleBoxTexture` / `NinePatchRect` 引用为 0。
- 面板尺寸（`mu_hud.gd:_panel_rect`）：背包/装备约 `min(460, safe.w-24) × min(390, safe.h-24)`；菜单约 `320 × …`。
- 背包：8×5=40 格，目标格边长约 48px（`bag_panel.gd:_bag_cell`），脚注高 `BAG_FOOTER_H=44`。
- 装备：7 槽（`EQUIP_KEYS`），两列 + 底行翅膀通栏（`equip_panel.gd:_equip_rect`）。
- 技能圆钮：普攻 `ATK_R=42`，技能 `SKILL_R=27`，药水 `POT_R=22`（`mu_hud.gd`）。
- 头像：`PORTRAIT_D=64`；物品图标源文件多为 128×128（`assets/ui/icons/item_*.png`）；技能/药水已有 `assets/ui/skills/*.webp`。
- 字体：无自定义 `.ttf`/`.otf`，用 Godot 默认字体；字号阶梯已在 U6（`FS_TINY=12` … `FS_H1=28`）。
- 截图基线（本机）：`/tmp/ui_shots/backpack_844x390.png`、`equipment_844x390.png`、`vitals_844x390.png`。执行 AI 在服务器上用 `tests/ui_redesign_verify.gd` 重截到自己的 `OUT` 目录。

### 0.2 换皮原则（必须遵守）

1. **部件化，禁止整屏死图。** 不要生成「一整张背包界面」贴上去；文字、格子、按钮必须仍是 Control，可交互、可缩放。
2. **九宫格拉伸。** 边框/底板/按钮用 `StyleBoxTexture` 或 `NinePatchRect`，设好 `texture_margin_*`；内容区透明或可叠色。
3. **集中换皮。** 优先改 `MuTheme`（`draw_panel`/`draw_slot`/`draw_bar`/`button_box`）和 `assets/ui/mu_theme.tres`，让背包/装备/菜单/商店/交易/强化/混沌一起变；不要在每个脚本里复制贴图路径。
4. **授权。** 只许 CC0 / 明确可商用 / 项目自产。禁止 Webzen、官方客户端拆包。新素材写入 `client/godot/assets/ASSETS.md`（来源 URL、作者、授权、日期）。
5. **AI 生图边界。** 适合：单张物品/技能图标、角饰小件。不适合：可拉伸边框（接缝会裂）、含可读汉字的底板。生图后要人工或脚本裁成透明底、固定尺寸。
6. **分辨率。** 面板边框源图建议 ≥512 边；九宫格 margin 先按 24–32px 试。格子底纹 64×64 或 96×96。手机上显示约 45–48px 格，源图过大只浪费包体。

### 0.3 推荐素材来源（执行时任选其一并记录）

| 优先级 | 用途 | 来源 |
|---|---|---|
| P0 | 面板边框/底板/按钮/格子/进度条 | [Kenney UI Pack](https://kenney.nl/assets/ui-pack) + [UI Pack RPG Expansion](https://kenney.nl/assets/ui-pack-rpg-expansion)（CC0，与现有 3D 素材同源）；或 itch.io「fantasy GUI / dark RPG UI」（付费需确认商用条款） |
| P0 | 中文字体 | [Noto Serif SC](https://fonts.google.com/noto/specimen/Noto+Serif+SC) 或思源宋体（OFL）；标题用衬线，正文可用 Noto Sans SC |
| P1 | 缺的物品/技能图标 | AI 统一提示词生图，或 [game-icons.net](https://game-icons.net/)（CC BY 3.0，需署名）上色 |
| P1 | 装备人形剪影、部位占位 | AI 或自绘单色剪影 PNG |
| — | 禁止 | 奇迹/王者官方 UI 拆包、未授权素材站 |

### 0.4 目录约定

新建（执行时创建，本路线图不预建空目录也行）：

```
client/godot/assets/ui/chrome/     # 面板边框、标题条、关闭钮、按钮、格子底、进度条轨/填充
client/godot/assets/ui/fonts/      # .ttf / .otf + OFL 许可副本
client/godot/assets/ui/equip/      # 人形剪影、空槽部位图标（weapon/helmet/…）
```

现有 `icons/`、`skills/`、`portraits/` 保留；缺什么再补，不批量重画已有 128×128 物品图，除非风格严重冲突。

### 0.5 AI 生图提示词模板（仅用于图标类）

统一后缀（保持风格）：
`mobile RPG item icon, dark fantasy, muted gold rim, centered subject, soft rim light, solid transparent background, no text, no watermark, square composition`

示例：
- 短剑：`ornate short sword icon, …` + 统一后缀
- 红药：`small red glass potion vial icon, …`
- 烈火剑法：`fiery sword slash skill icon, …`

导出：PNG 128×128，透明底，居中，主体约占 70% 画幅。

---

## P0 换皮骨架（改主题即全局生效）

- [x] **A1 接入面板九宫格贴图**
  - 现象/原因：`draw_panel` 用纯色矩形+金线角饰，截图里背包像网页弹窗（见 `/tmp/ui_shots/backpack_844x390.png`）。
  - 要做：
    1. 取得一套暗金边框（Kenney RPG UI 或等价 CC0），切出：`panel_frame.png`（建议 512×512，九宫格 margin 记录在 `ASSETS.md`）、`panel_title_bar.png`（可拉伸宽条）、`btn_close.png`（≥44×44 触控）。
    2. `MuTheme` 增加 `panel_style()` → `StyleBoxTexture`（或缓存的 Atlas）；`draw_panel` 改为画九宫格底板 + 可选标题条，去掉手绘双线框（角饰可保留为贴图角或删除）。
    3. `mu_hud._close_button_style` / 菜单按钮改为纹理 StyleBox；关闭钮可用 TextureButton。
    4. `shop_ui` / `trade_ui` / `item_detail` / `gear_panel` / `login_ui` 凡直接 `StyleBoxFlat` 画面板的，改为调用 `MuTheme.panel_style()` / `button_box()`，避免漏网。
  - 验收：`ui_redesign_verify.gd` 全过；`backpack`/`equipment`/`menu`/`npc_dialog` 双分辨率截图边框为贴图而非纯色描边；包体新增 PNG 合计建议 < 1.5 MB。
  - **结果**：本提交 `feat(ui-art): A1 panel nine-patch chrome (StyleBoxTexture, dark gold)`。截图 `~/workspace/verification/ui-art/a1/before/` → `after/`（backpack/equipment/menu/npc_dialog × 1280×720 & 844×390）。`ui_redesign_verify` PASS（0 failures / 1050 PASS）。目视：面板边框与标题条为九宫格/标题条贴图，关闭钮为 `btn_close` 金钮贴图，菜单行按钮为 `btn_normal`/`btn_pressed` 纹理态。随提交入库 chrome/fonts 的 `.import`。明确留到后续：`mu_hud.gd` 击杀横幅 border（~176）、突进 `dash_style`（~766，A6）、`login_ui.gd` ProgressBar fill（~103，A5/A9）。

- [x] **A2 背包格子底纹与品质框**
  - 现象/原因：`draw_slot` 深蓝方块；有物品时靠 `ItemArt` 128→40 缩放，空格无纹理。
  - 要做：
    1. 提供 `slot_empty.png`、`slot_selected.png`（64×64 或 96×96）。
    2. 品质框四态贴图或可染色边框：`empty` / `common`(白) / `enhanced`(蓝,+7+) / `excellent`(绿)——逻辑已在 `item_quality_kind` / `slot_border_color`，改为贴图或 NinePatch 边框着色。
    3. `bag_panel` 保持 8×5 与 `_bag_cell` 逻辑；`ItemArt` 仍 格子内边距 2px；角标 `Count`/`Enhance` 不变。
  - 验收：空背包截图每格有底纹；放 +3 武器与卓越装时边框颜色/贴图正确；`bag_equip_verify` / `ui_redesign_verify` 通过。
  - **结果**：本提交 `feat(ui-art): A2 bag slot textures + quality frames`。`MuTheme.draw_slot` 铺满 `slot_empty.png` + `slot_border_color` 2px 品质框（empty 金暗 / common 白 / enhanced 蓝 / excellent 绿）。截图 `~/workspace/verification/ui-art/a2/after/`（含 `bag_empty_closeup.png`、`bag_quality_demo.png`、backpack/bag_slots_closeup）。`bag_equip_verify` / `ui_redesign_verify` PASS（0 failures）。选中态：`draw_slot` 调用处无选中变量，`slot_selected.png` 留待后续接线。另：rebase 后 G14/G15 缺 icon 导致 `bag_equip_verify` 挂 8 项，用同部位旧图标占位补 `item_30–34`/`item_411–413`（含 `.import`）以过验收，正式美术另开项。

- [x] **A3 装备面板人形与部位图标**
  - 现象/原因：装备页是两列文字按钮（「头盔」「铠甲」…），无纸娃娃（见 `equipment_844x390.png`）。
  - 要做：
    1. `assets/ui/equip/paperdoll.png`：半透明角色剪影，约 160×280（按面板高度可缩放）。
    2. 七个空槽图标：`slot_weapon.png` … `slot_wings.png`（64×64），空槽显示图标+淡色部位名，有装备时显示物品图（复用 `item_detail.texture`）。
    3. 布局可改为「中央剪影 + 左右槽位」，但 `EQUIP_KEYS` 顺序与协议字段不变；`_equip_rect` 重算后更新 `ui_redesign_verify` 里依赖坐标的断言（若有）。
  - 验收：装备面板截图可见剪影与部位图标；穿脱装备仍走现有 1030/1031；属性文案「实时属性」仍显示。
  - **结果**：本提交 `feat(ui-art): A3 paperdoll + equip slot icons`。`MuTheme.equip_tex()`（缓存加载 `assets/ui/equip/`）；`equip_panel._equip_layout()` 中央剪影 + 左右 64 方格 + 底行翅膀通栏，`paperdoll_rect()` 按 160:280 等比适配；`mu_hud._draw_panel_on` 画剪影；`bag_panel` 空槽叠 `SlotArt` 图标（图标在上、淡色部位名在下，翅膀通栏居中），有装时 `ItemArt` 按格尺寸自适应（≥40 不溢出）。8 张图全 GPT 官方生成（`gpt-image-1-mini`，生成器 `tools/gen_equip_art.py`，原图 `~/workspace/verification/ui-art/a3/gen/`）；纸娃娃第一版是金底金线、抠底后只剩 1831 像素近乎隐形，改纯黑底扁平剪影提示词重拍 + 剪影 alpha 下限 40→100 后可见像素 16440、均值 alpha 169.8。截图 `~/workspace/verification/ui-art/a3/after/`（`equipment.png` 双分辨率）。`bag_equip_verify` 0 failures、`ui_redesign_verify` PASS（0 failures）。`EQUIP_KEYS` 顺序与 1030/1031 穿脱未动，「实时属性」仍显示。

- [x] **A4 字体**
  - 现象/原因：默认字体在手机上偏「引擎 Demo」。
  - 要做：把 OFL 字体放入 `assets/ui/fonts/`；`MuTheme.build_theme` / `mu_theme.tres` 设 `default_font`（正文 Sans、标题可选 Serif）；`FS_*` 数值可微调用截图确认，最小正文仍 ≥14（U6 约束）。
  - 验收：背包标题「背包」、菜单、登录页均为新字体；`ui_redesign_verify` 通过；`ASSETS.md` 记录字体许可。
  - **结果**：本提交 `feat(ui-art): A4 Noto Serif/Sans SC fonts`。`mu_theme.tres`/`MuTheme.build_theme` 设 `default_font=NotoSansSC-UI.ttf`；新增 `body_font()`/`title_font()`（缓存 Serif）。背包/装备/菜单/NPC 面板标题 `draw_string` 走 Serif，正文 draw 走 Sans；登录页 Title Label `add_theme_font_override` → NotoSerifSC。全局回退字体已设（`ThemeDB.fallback_font` → Noto Sans SC，在 `game_app._ready` 最早接线），技能盘/NPC 对话/vitals 绘制同字体。截图 `~/workspace/verification/ui-art/a4/after/`（含 login_title_closeup）。`ui_redesign_verify` PASS（0 failures）。临检 `load_theme().default_font` 非空；关键中文字形均在 1182 子集内，截图无缺字方框。FS_* 未改（正文 ≥14）。

## P1 HUD 与技能盘贴图

- [x] **A5 血条 / 蓝条 / 经验条**
  - 现象/原因：`draw_bar` 纯色填充+刻度线。
  - 要做：轨 `bar_track.png` + 填充 `bar_hp.png` / `bar_mp.png` / `bar_xp.png`（或一条可 modulate 的填充）；`draw_bar` 改 NinePatch/纹理绘制；数值字保留描边。
  - 验收：`vitals_844x390.png` 对比改前有明显材质；HP/MP 数值仍可读。
  - **结果**：本提交 `feat(ui-art): A5 textured HP/MP/XP bars`。`MuTheme.draw_bar` 铺 `bar_track` + 按 kind 拉伸 `bar_hp`/`bar_mp`/`bar_xp`（未知 kind→`bar_fill`）；保留金边与填充范围内 25/50/75% 刻度，去掉纯色高光叠层；贴图缺失回退旧纯色路径。`ASSETS.md` chrome 节已含 `bar_*.png`（项目自产 PIL、深蓝+金边）。截图对照 `~/workspace/verification/ui-art/a3/after/vitals.png` → `a5/after/vitals.png`（及 844×390）：轨+渐变填充材质明显，HP/MP 描边数字仍可读；宽经验条 256px 横向拉伸无可见断带。`ui_redesign_verify` PASS（0 failures）。

- [x] **A6 技能圆钮与摇杆**
  - 现象/原因：技能键多为色圆+webp 图标；摇杆是半透明几何圆（`virtual_stick.gd`）。
  - 要做：`btn_attack_frame.png`、`btn_skill_frame.png`、`btn_potion_frame.png`、`stick_base.png`、`stick_knob.png`；尺寸对齐 `ATK_R`/`SKILL_R`/`POT_R` 与摇杆 `DESIGN_SIZE=156`；CD 扇形扫掠（U12）仍叠在框上。
  - 验收：主界面截图右下技能盘与左下摇杆为贴图；`playable_smoke` / `hud_mobile_verify` / `skill_labels_test` 通过。
  - **结果**：本提交 `feat(ui-art): A6 skill buttons + joystick frames`。`hud_skill_pad.gd` 攻击/技能/药水钮铺 chrome 框图（92/62/52），保留 webp 图标与选中态金弧；U12 CD 扇形仍在 runtime overlay 叠于框上。`virtual_stick.gd` 底座/摇杆头改 `stick_base`/`stick_knob`，贴图缺失回退几何圆。`ASSETS.md` chrome 节已含上述 5 张（项目自产 PIL、深蓝+金边）。截图对照 `~/workspace/verification/ui-art/a5/after/vitals.png` → `a6/after/`（技能盘+摇杆贴图框，图标/技能名/CD/摇杆头位置不变）。`ui_redesign_verify` / `playable_smoke` / `hud_mobile_verify` / `skill_labels_test` PASS。

- [x] **A7 小地图与顶栏**
  - 现象/原因：小地图大圆+色点，地图名红条偏简陋。
  - 要做：圆形或带框 `minimap_frame.png`（内容区透明）；地图名条用窄九宫格；PING 颜色逻辑保留。
  - 验收：`vitals` 截图顶栏统一；打开面板时顶栏隐藏逻辑（U1）不回归。
  - **结果**：本提交 `feat(ui-art): A7 minimap + top bar frames`。`hud_top_bar._draw_minimap_on`：banner 铺 `panel_title_bar.png`（保留 1.5px 金边，缺图回退红底）；圆盘/网格/标记色与裁剪逻辑不变；圆盘之上铺 `minimap_frame.png`（边长 `2*(radius+4)`），有贴图时去掉几何 `draw_arc`，缺图回退圆盘+金弧。PING 阈值与顶栏显隐未动。`ASSETS.md` chrome 节已含两图。截图对照 `~/workspace/verification/ui-art/a6/after/vitals.png` → `a7/after/`（金边圆框 + 标题条纹理，标记点仍可见）。`ui_redesign_verify` PASS（0 failures）。

## P2 图标补齐与登录

- [x] **A8 缺失物品/技能图标**
  - 现象/原因：`items.yaml` 若有 tpl 无对应 `icons/item_<id>.png`，格子只显示截断文字。
  - 要做：对照 catalog / `items.yaml` 列出缺图 id；用 AI 模板或 CC0 图标补到 128×128；`item_detail.texture()` 路径约定不变。技能缺图同理补 `skills/`。
  - 验收：脚本遍历全部 tplId，缺图列表为空（或白名单仅未实装道具）；背包有图不再靠四字缩写。
  - **结果**：本提交 `feat(ui-art): A8 missing item/skill icons`。替换 A2 占位 `item_30–34`/`item_411–413`（青铜盔甲裤手套靴 + Ⅱ代翅膀，GPT `gpt-image-1-mini`，与Ⅰ代肉眼可分）并新增 `skill_1.webp`（突进）；`item_manifest.json` 8 条 `source`→`gpt-image-1-mini`；生成器 `tools/gen_a8_icons.py`、检查 `tools/check_icons.py`（缺图列表空）。截图 `~/workspace/verification/ui-art/a8/after/`。`check_icons` OK；`ui_redesign_verify` / `bag_equip_verify` PASS（0 failures）。

- [x] **A9 登录与加载条**
  - 现象/原因：`login_ui.gd` 仍大量 Flat 色块。
  - 要做：复用 A1 面板/按钮纹理；加载 ProgressBar 用 A5 条素材；背景可用暗色渐变+轻 vignette（已有 `LOGIN_*` 色），不要塞一张带字的海报死图。
  - 验收：登录页截图与局内面板同一套边框语言；预加载流程不坏。
  - **结果**：本提交 `feat(ui-art): A9 login + loading bars`。`login_bg.png`（PIL 纵向深蓝→近黑渐变，LOGIN_* 色系）全屏 TextureRect 叠在 Bg 之上；`LoginBtn`→`button_box("primary")`，`RegisterBtn`/`OfflineBtn`/`retry_button`→`secondary`；`preload_bar`/`resource_bar` 改 `bar_track`+`bar_xp` StyleBoxTexture。截图对照 `~/workspace/verification/ui-art/a9/before/` → `a9/after/`（含 login）。`ui_redesign_verify` PASS（0 failures）；`preload_login_verify` PASS。预加载禁用/重试逻辑未动。

## P3 收尾

- [x] **A10 回归 + 报告**
  - 要做：跑 `ui_redesign_verify`、`ui_nits_verify`、`bag_equip_verify`、`hud_mobile_verify`、`playable_smoke`（及现有 UI 相关 verify）；双分辨率截图背包/装备/菜单/对话/vitals 存入 verification 目录；写 `docs/UI_ART_REPORT.md`（每项提交号、文件列表、截图路径、授权记录）。
  - 验收：上述测试全 PASS；`ASSETS.md` 含全部新 UI 素材行；报告标明未采用的付费包与原因。
  - **结果**：本提交 `docs(ui-art): A10 regression + final report`。协调员亲手跑 10 项全绿（`ui_redesign_verify` / `ui_nits_verify` / `bag_equip_verify` / `hud_mobile_verify` / `playable_smoke` / `skill_labels_test` / `preload_login_verify` / `guild_ui_verify` / `mail_ui_verify` / `rank_ui_verify`，均为 0 failures）；`ui_redesign_verify` 的 `OUT` 指到 `a10/after`（24 张双分辨率 + 登录三态截图）。报告 `docs/UI_ART_REPORT.md`（每项提交号、验收实录、未采用付费包与原因、遗留）+ 工作区副本 `~/workspace/mu-game-work/ui-art-report.md`。

---

## 给执行 AI 的实现顺序建议

1. A1 → A2 → A4（玩家打开背包立刻感到「换皮」）。
2. A3（装备页观感第二重要）。
3. A5 → A6 → A7（局内 HUD）。
4. A8 → A9 → A10。

每完成一项：勾选、写「结果」、提交（只含本项文件 + `ASSETS.md` 更新）。不要提交 Godot 自动生成的无关 `.uid`/`.import`，除非新资源必须伴随 `.import` 才能在 headless 加载——若必须提交，在结果里写明。

## 开放问题（用户已选 B 写路线图；执行时若未另行通知则按括号默认）

1. 风格：暗黑金边（默认） vs 更卡通的 Kenney 原色——**默认暗黑金边**；若只用 Kenney 原图，允许 modulate 压暗偏金，不必重绘整套。
2. 装备纸娃娃：写实剪影 vs 简单线框——**默认半透明单色剪影**。
3. 是否付费买 itch UI 包——**默认先 CC0（Kenney）；CC0 不够再停下来在报告里列缺口，不擅自付费。**
