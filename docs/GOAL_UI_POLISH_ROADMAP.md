# Goal：原创 MU 气质 UI / 音乐抛光路线图（2026-11-15）

> 给后续执行 AI。本图**禁止**反编译商业 APK/XAPK、禁止拆包官方美术/BGM、禁止把包内资源拷进仓库。
> 合法参考：公开 wiki / 攻略站视觉记忆、`docs/refs/MU-VISUAL-BRIEF.md`、现有 `MuTheme` 暗金边框语言。
> 通用约定见 `docs/ROADMAP.md` §0。已完成且不重复：`UI_ROADMAP` U1–U14、`UI_ART_ROADMAP` A1–A10、`UX_GAP` X1–X14、`GAP_ROADMAP` G1–G9。

## 0. 边界与现状

### 0.1 不能做的事

- 不反编译 `奇蹟MU：暴走之翼` / `奇蹟MU：跨時代` 等商业包。
- 不复刻官方 Logo、专有图标、原版 BGM、SDK 壳层像素布局。
- 不做「把 APK 代码逐步还原进本仓库」。

### 0.2 已经有的基础（不要推倒重来）

- 主题：`scripts/ui/mu_theme.gd` + `assets/ui/chrome/*` 九宫格暗金边框。
- 字体：Noto Sans/Serif SC（OFL）。
- HUD：血蓝条/技能盘/摇杆/小地图均已贴图化。
- 音频：`combat_audio.gd` 仅有战斗 loop + 若干 SFX；登录/主城尚无独立 BGM 槽。
- 登录：`boot.tscn` + `login_ui.gd`；仍暴露平台/角色/参数等开发入口，主路径曾叠一层 activity_login 模态。

### 0.3 玩家感知的最大差距（本图要砍的）

1. **登录页像调试台**：开发按钮、URL、壳层预览与玩家入口混在一起。
2. **品牌弱**：标题/副标题偏引擎 Demo，不像可玩的奇幻 MMORPG 入口。
3. **音乐空**：进图只有战斗 loop，无登录氛围 / 主城氛围分层。
4. **壳层对话框文案仍写「APK 预览」**：面向玩家时应改成自有产品话术（开发折叠区可保留英文技术说明）。

---

## P0 — 入口与品牌（本会话已开做 / 后续 AI 续）

- [x] **P0-1 玩家优先登录布局**
  - 要做：默认只露账号/密码/职业、登录、注册、离线预览、加载条；`Remote/Platform/Role/Params/Url` 与壳层预览收入「开发者选项」；Release 默认折叠。
  - 「登录」走面板表单直连 `GameApp.login`，不再强制再开一层 activity_login。
  - 验收：`preload_login_verify` PASS；未展开开发者区时截图看不到壳层预览按钮。
  - **结果**：见本会话对 `login_ui.gd` / `boot.tscn` 的改动说明。

- [x] **P0-2 登录品牌层（文案+分隔线；远景剪影留给素材 AI）**
  - 要做：标题改为产品名（建议 `Study with MU` / 中文副标「勇者大陆」），副标题去掉「Godot 4」字样；可加轻量金色分隔线（复用 `attr_divider.png`）。
  - 背景：在现有 `login_bg.png` 上可选叠一张 **自产/CC0** 远景剪影（城堡/城门轮廓），禁止带官方 Logo 或可读汉字的死海报。
  - 验收：双分辨率登录截图；`ASSETS.md` 记录新图来源。
  - **结果**：`boot.tscn` + `login_ui._apply_mu_chrome` 标题/副标题已改；`BrandDivider` 用 `attr_divider.png`。远景剪影仍待 P3-1。

- [x] **P0-3 进图过场文案去 APK 味（主路径）**
  - 要做：欢迎条 / 进度框文案改成「欢迎回来」「正在进入勇者大陆…」；协议提示去掉「对应 APK …」句。
  - 验收：进图截图无「APK」「SDK」「RiverSDK」字样（开发者折叠区除外）。
  - **结果**：协议提示与进图进度文案已改。开发者折叠区内壳层预览注释仍可保留技术说明。

---

## P1 — 音乐分层（原创 / CC0）

- [x] **P1-1 MusicDirector（钩子已接；专用 ogg 待投放）**
  - 要做：新建 `scripts/game/music_director.gd`（或扩展 `combat_audio.gd`）：
    - `play_login()` / `play_town(map_id)` / `play_battle()` / `stop_all()`
    - 淡入淡出 0.6–1.0s；同曲不重入。
  - 接线：`login_ui._ready` → login；`map_world` 进安全区/城镇 → town；进入战斗（已有）→ battle。
  - 缺文件时静默跳过，不报错打断进图。
  - **结果**：已新增 `music_director.gd`；`map_world._ready` 城镇图走 `play_town`，其它仍走 `combat_audio`；登录页自播 fallback bed。专用 `bgm_*.ogg` 见 P1-2。

- [ ] **P1-2 投放轨**
  - 路径约定：
    - `assets/audio/bgm_login.ogg`
    - `assets/audio/bgm_town_lorencia.ogg`
    - `assets/audio/bgm_battle.ogg`（可用现有 `battle_loop.wav` 转码或替换）
  - 来源：CC0（OpenGameArt / Kenney）或项目自合成；写入 `ASSETS.md`。
  - **禁止**从商业 MU 客户端/APK 抽取。

- [ ] **P1-3 设置联动**
  - 确认 `GameApp.set_music_volume` 对 MusicDirector 生效；设置面板文案「音乐」覆盖全部 BGM 层。

---

## P2 — HUD / 面板观感二次抛光

- [ ] **P2-1 登录与局内按钮高度统一**
  - 玩家主按钮 ≥44px；主 CTA 用 `button_box("primary")` + 金字。

- [ ] **P2-2 空状态插画**
  - 背包空、邮件空、任务空：各一张自产/CC0 小插画 + 一行引导文案（勿整屏死图）。

- [x] **P2-3 品质发光微动效**
  - 卓越装格子金/绿边 2s 呼吸（alpha 0.55↔1.0）；不影响 `bag_equip_verify` 布局断言。
  - **结果**：`mu_theme.excellent_breath_alpha()` + `_slot_border_modulated()`；`mu_hud._process` 在背包/装备面板打开时刷新 `_panel_layer` 重绘。

- [x] **P2-4 伤害飘字分层**
  - 已有 X3：核对暴击/幸运/miss 颜色与字号是否仍偏「调试」；必要时加轻微缩放 punch。
  - **结果**：`damage_pop_fx.gd` 统一卓越/暴击/受伤/治疗/Miss 配色与 punch；`entity_view.gd` 删除 legacy 字符串内死代码，仅 `DamagePopFx.spawn`。

---

## P3 — 素材管道（交给有生图工具的 AI）

- [ ] **P3-1 登录远景剪影**（见 P0-2）
- [ ] **P3-2 缺失高阶装备图标**（对照 `items.yaml` 跑 `tools/check_icons.py`）
- [ ] **P3-3 二代翅膀独立模型**（NIGHT 已标需用户/余额；勿拆包）
- [ ] **P3-4 BGM 三轨投放**（见 P1-2）

统一生图后缀（图标）：
`mobile RPG item icon, dark fantasy, muted gold rim, centered subject, soft rim light, solid transparent background, no text, no watermark, square composition`

---

## 建议派单顺序

1. P0-2 → P0-3（品牌与文案，立刻改善第一印象）
2. P1-1 → P1-2（音乐钩子先于素材；缺文件可先 no-op）
3. P2-1 → P2-2 → P2-3
4. P3 交给带生图/音频工具的会话并行

## 验收总闸

```sh
cd client/godot
# 按本机 Godot 路径替换
godot --headless --path . -s res://tests/preload_login_verify.gd
godot --headless --path . -s res://tests/ui_redesign_verify.gd
godot --headless --path . -s res://tests/playable_smoke.gd
```

全部 0 failures；新素材必须进 `ASSETS.md`。
