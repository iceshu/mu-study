# UI 美术换皮报告（A1–A10）

- 分支：`wt/ui-art`（基线 main `b9357af`，未 merge、未 push、未部署）
- 路线图：`docs/UI_ART_ROADMAP.md`（A1–A10 全部打勾）
- 进度记录：`~/workspace/mu-game-work/ui-art-progress.md`
- 截图总目录：`~/workspace/verification/ui-art/<a1|a2|a4|a3|a5|a6|a7|a8|a9|a10>/after/`（双分辨率 1280×720 / 844×390）
- 素材清单：`client/godot/assets/ASSETS.md`（每张新图：来源、作者、授权、日期）
- 风格：奇迹系暗黑重金属边框（深蓝底 + 金边），与 `MuTheme` 色板一致；部件化 + 九宫格拉伸，禁整屏死图；禁止拆包官方奇迹/王者素材；未购买任何付费包。

## 模型路由（实话）

- 用户指令：不用 GPT 写代码，优先 Kiro、其次 Cursor，最多两路并行。
- 探路时 kiki `claude-opus-5.5-middle`（Kiro 路）断流失败；A1 首派 middle 也在约 80 秒断流。之后全部走 kiki `claude-opus-5.5`（Cursor 路），未用 GPT 写代码。
- 中转断流是本轮最大成本：A1 首轮约 20 分钟、A2 约 31 分钟、A3 约 15 分钟、A4 首派约 80 秒、A9 首派被 SIGTERM 杀掉（约 14 分钟，0 落盘）。每次都由协调员从落盘断点续做或亲手收尾；每项实际跑的模型与失败路线报错原文见进度文件。
- 图片资源按用户定规走 GPT 官方生成（`openai_image.py`，`gpt-image-1-mini`）：仅 A3 的纸娃娃/槽位图标与 A8 的 9 张图标出图用 GPT；其余全部 PIL 自绘。这是图片路线，与代码模型无关。

## 提交一览（一项一提交）

| 项 | 提交 | 内容 |
|---|---|---|
| A1 面板九宫格 | `c3d3eda` | `MuTheme.panel_style()` → StyleBoxTexture（margin 28px）、`button_box()` 纹理化、`close_button_style()`；shop/trade/item_detail/gear_panel/login 面板改走主题；18 张 chrome 贴图 + Noto 字体入库 |
| A2 背包格子底纹与品质框 | `2f6b4f1` | `draw_slot` 铺 `slot_empty.png` + 2px 品质框（empty 金暗 / common 白 / enhanced 蓝 / excellent 绿）；8 张占位图标补 G14/G15 缺图（`placeholder-copy`，A8 已换正式美术） |
| A4 字体 | `218585a` | `mu_theme.tres` + `build_theme()` 设 `default_font`（Noto Sans SC）；标题 Serif、正文 Sans；`ThemeDB.fallback_font` 接线 |
| A3 装备纸娃娃与部位图标 | `16c826b` | 中央剪影 + 左右 64 方格 + 底行翅膀通栏；`MuTheme.equip_tex()`；空槽 `SlotArt` 图标；8 张图 GPT 生成 |
| A5 血条/蓝条/经验条 | `79761aa` | `draw_bar` 铺 `bar_track` + 按 kind 拉伸 `bar_hp`/`bar_mp`/`bar_xp`，缺图回退纯色 |
| A6 技能圆钮与摇杆 | `aaa964c` | 技能盘框图 92/62/52、摇杆底 156/头；U12 CD 扇形仍在独立覆盖层之上 |
| A7 小地图与顶栏 | `af0ceb9` | 地图名条铺 `panel_title_bar.png`；小地图铺 `minimap_frame.png`；PING 逻辑与顶栏显隐未动 |
| A8 缺失物品/技能图标 | `11b28e1` | 8 张占位图换 GPT 正式美术 + 新增 `skill_1.webp`（突进）；`tools/check_icons.py` 遍历核对 |
| A9 登录与加载条 | `310d018` | PIL 纵向渐变 `login_bg.png`；按钮复用 A1 `button_box`；两条加载条复用 A5 条素材 |
| A10 回归 + 报告 | （本提交） | 全量 UI 回归 + 本报告；`ui_redesign_verify` 的 `OUT` 指到 `a10/after` |

全分支统计：9 项提交 + 本提交；100 个文件，+2751/−134 行；新增/替换贴图 35 张 PNG + 1 张 webp，`.import` 38 个（force-add 入库）；新 PNG 合计约 100KB，字体子集 2 个约 1.5MB。

## 各项目验收（协调员独立核查，非 Pi 自述）

- **A1**：`ui_redesign_verify` PASS（0 failures / 1050 项）；改前改后双分辨率截图亲眼看过（金边+角饰、标题条贴图、金色方形 ✕ 钮）。
- **A2**：`bag_equip_verify` 0 failures、`ui_redesign_verify` PASS；亲眼看过空包底纹与品质框（+3 白、+7 蓝、卓越绿）。遗留：选中态 `slot_selected.png` 未接线（`draw_slot` 调用处无选中变量），留待后续。
- **A4**：`ui_redesign_verify` PASS；亲眼看过登录「奇迹」与背包「背包」衬线标题、NPC 对话无缺字。
- **A3**：`bag_equip_verify` 0 failures、`ui_redesign_verify` PASS（1202 条 PASS）；亲眼看过装备面板（中央金色骑士剪影、七槽图标、有装物品图、「实时属性」仍在）。收尾是协调员亲手做的：Pi 的纸娃娃第一版是金底金线、抠底后仅 1831 可见像素近乎隐形，改纯黑底扁平剪影提示词重拍 + alpha 下限 40→100 后可见像素 16440、均值 alpha 169.8。
- **A5**：`ui_redesign_verify` PASS（协调员重跑）；亲眼看过条材质对照（HP/MP 轨+渐变填充，数字可读，宽经验条无断带）。
- **A6**：`ui_redesign_verify` PASS、`hud_mobile_verify` PASS（协调员重跑）；亲眼看过技能盘近景与 CD 扇形近景（"0.5" 扫掠仍在框上）、摇杆底座特写。
- **A7**：`ui_redesign_verify` PASS（协调员重跑）；亲眼看过小地图特写（深蓝标题条 + 金字 Lorencia、金边圆框带角饰、标记点仍可见）。
- **A8**：`check_icons.py`（46 物品 + 10 技能，0 缺失）、`bag_equip_verify` 0 failures、`ui_redesign_verify` PASS（协调员重跑）；亲眼看过背包近景（青铜盔/甲/裤/手套/靴 + 翅膀）与突进图标。附注：简报曾把 30/34 写成「罗马短剑/手斧」是协调员正则抓错块，Pi 对照 YAML 按青铜盔/靴出了图。
- **A9**：`ui_redesign_verify` PASS、`preload_login_verify` PASS（协调员重跑）；亲眼看过登录页（暗色渐变背景、金边按钮、两条加载条 100%/58% 有轨道+金渐变填充）。

## A10 回归（最终 tip `310d018`，协调员亲手跑）

全部 10 项绿灯，0 failures。日志：`~/workspace/mu-game-work/ui-art-a10-verify.log`（第一批）、`ui-art-a10-verify2.log`（第二批）、`ui-art-a10-loginshots.log`（登录截图重跑）。截图：`~/workspace/verification/ui-art/a10/after/`（24 张双分辨率 + 登录三态 `1280x720-loading/ready/failure.png`）。

| 测试 | 结果 |
|---|---|
| `ui_redesign_verify` | PASS（0 failures） |
| `ui_nits_verify` | PASS（0 failures） |
| `bag_equip_verify` | 0 failures |
| `hud_mobile_verify` | PASS（0 failures） |
| `playable_smoke` | EXIT=0，PASS（A* 边界/预算、世界启动、HUD、技能、点击、远端插值；1016/1017/1012 服务端语义） |
| `skill_labels_test` | PASS（0 failures），touch=[1, 2] keyboard=[1, 2] |
| `preload_login_verify` | PASS（failures=0）；另带 `--screenshots` 重跑一遍出登录三态截图，同样 PASS |
| `guild_ui_verify` | PASS（0 failures） |
| `mail_ui_verify` | PASS（0 failures） |
| `rank_ui_verify` | PASS（0 failures） |

说明：`skill_labels_test` 的日志里有若干 Godot `Drawing is only allowed inside NOTIFICATION_DRAW` 的 ERROR 行——那是测试脚手架在 `_draw` 外直接调绘制函数产生的既有噪音（换皮只在同一调用点把圆改成贴图，未改调用时机），测试本身判 PASS（0 failures），不算失败。服务端 `go test` 未跑：本分支零服务端改动（`git diff` 无 `server/` 文件）。`trade_verify` 既有 1 FAIL 不在本回归内（见遗留）。

## 未采用的付费包与原因

- Kenney UI Pack + RPG Expansion（CC0）：探路时下载作参考（`~/workspace/mu-game-work/ui-art-downloads/`，不进仓库），卡通风格不贴合奇迹暗黑金边，最终全部自绘（PIL + GPT 图标）。
- itch.io 付费 UI 包：按路线图开放问题默认，先 CC0，缺口写进报告，不擅自付费购买——本轮无缺口需购买。
- 官方奇迹/王者拆包素材：禁止，未使用。

## 遗留与未完成

- `slot_selected.png`（A2）：选中态贴图已入库但未接线，`draw_slot` 调用处无选中变量，需后续单独接线。
- `trade_verify` 1 FAIL（"new session resets pending trades"）：干净 main 上已有的既有缺陷，非 UI 换皮回归，不在本路线图内，待单独立项。
- GAP 遗留（不在本路线图内）：G13 `rewards_text` 显示"经验 0 · 金币 N"；G15 二代翅膀模型/图标是占位复用一代（A8 只换了图标，模型仍复用）；G5 只有世界+系统频道。
- 幻术园数值定稿、下一地区顺序、Mac 真机验证积压（FPS 仲裁、翅膀外观、指示器手感等）：均待用户，不在本报告内。

## 授权记录

全部新素材见 `client/godot/assets/ASSETS.md`：chrome/equip/fonts/icons/skills 各节。来源三类：项目自产 PIL（chrome 九宫格/条/框/渐变）、GPT 官方生成 project-owned（A3 纸娃娃+槽位图标、A8 物品+技能图标）、OFL 字体（Noto Serif/Sans SC 子集 + OFL 副本）。无第三方付费素材，无拆包素材。
