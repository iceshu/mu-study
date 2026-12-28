# 装备属性与品质展示路线图（2026-11-11）

执行约定沿用 `docs/ROADMAP.md` 第 0 节：每项完成后把 `[ ]` 改成 `[x]`，补一行「结果」（提交号 + 截图路径 + 实测）；不谎报完成；不动与本项无关的未提交文件（Godot `.uid` / `.import` / `project.godot`）。提交时只用 `git commit -- <本项路径>`。

已完成、不再重复：`UI_ART_ROADMAP.md` A1–A9（九宫格边框、格子底、纸娃娃、字体、血条、技能框、小地图、图标补缺、登录条）。本路线图只解决用户反馈：**属性/装备详情仍像色块后台、属性不分色、强化/追加/镶嵌/卓越展示不完整**。

范围：**不加新玩法、不改服务端数值公式**；只做客户端展示 + 必要的贴图/生图工具。数值真源仍是 `server/configs/*.yaml` → catalog → `ServerRules`。素材只用 CC0 / 明确可商用 / 项目自产或 GPT 自产（登记 `ASSETS.md`）；禁止 Webzen/官方拆包。

---

## 0. 现状证据（读代码 + 既有截图）

### 0.1 用户痛点对照

| 反馈 | 现状（读代码） | 截图（既有基线） |
|---|---|---|
| UI 太丑，尤其属性面板 | `item_detail.gd` 用 `MuTheme.panel_style()` 外壳 + 单块 `body` Label；属性一行白字 | `/tmp/ui_shots/equipment_844x390.png`：装备页底部「实时属性」纯文字；详情弹层同系 |
| 属性要分色（红/黄等） | `body`/`stats` 固定 `TEXT_MAIN` / `TEXT_GOLD`；`ServerRules.item_stats` 拼成一条 `" · "` 字符串，无法按行着色 | 背包格仅有边框品质色（U13），**属性字无色阶** |
| 强化/配置要做全 | 标题写 `名称 +N`；`exc` 原样 `卓越 · excDmg`；`add:`/`socket:` 无中文、无分色；装备页不展示单件强化明细 | 背包角标有 `+3`，但详情/对比未按强化后数值分行 |

### 0.2 关键代码位置

- 详情弹层：`client/godot/scripts/ui/item_detail.gd`（`show_item` 107–114：标题/数量/stats/卓越码；`stat_text` 190–202：装备页实时属性）。
- 装备页布局与四维加点：`equip_panel.gd`（纸娃娃 + `STAT_BLOCK_TOP=256` 力量/敏捷…）。
- 背包格文案：`bag_panel.gd` `_item_text`（名称/`+lvl`/`EXC:code`）。
- 主题色与格边品质：`mu_theme.gd` `item_quality_kind` / `slot_border_color`（empty / common / enhanced≥+7 / excellent）——**只有描边，没有属性行色**。
- 模板查询：`server_rules.gd` `item_data` / `item_stats` / `item_name` / `item_type`。
- 实例字段（协议/库存）：`tplId`、`count`、`lvl`（强化 0–15）、`exc: []`（卓越码 + `add:N` + `socket:N`）。
- 服务端叠算顺序（展示必须与此一致，读 `gear.go:99–110`）：模板基础 → 强化 → 追加(`add:N`→+4/+8/+12…) → 镶嵌(`socket:N` 每孔+5，最多5) → 套装 → 卓越 flat/百分比。
- 卓越池：武器 `excDmg/atkLvl/atkPct/hpKill/mpKill`；防具 `hpPct/mpPct/dmgRed/reflect/goldKill`（`gear.go:61–62`）。翅膀不 Roll 卓越。
- 生图工具链（复用）：`tools/gen_a8_icons.py`、`tools/gen_equip_art.py` → `gpt-image-1-mini` + `~/workspace/custom-connectors/custom.openai/bin/openai_image.py`；失败 PIL 兜底。

### 0.3 换皮与生图原则（本路线图）

1. **部件化，禁止整屏死图。** 不要生成「一张完整装备界面」贴死；文字/按钮仍是 Control，可滚动、可点强化。
2. **属性必须按行 Control 着色。** 禁止继续用单 Label 拼色；用 `VBox`/`RichTextLabel`（BBCode）或每行一个 Label。
3. **集中色板。** 新色常量进 `MuTheme`（如 `ATTR_BASE`/`ATTR_ENHANCE`/`ATTR_ADD`/`ATTR_EXCELLENT`/`ATTR_SOCKET`/`ATTR_REQ_FAIL`），详情/交易/商店/更好装备提示共用。
4. **AI 生图边界。** 适合：详情卡顶栏饰条、品质角饰、分隔线、空属性行底纹、强化等级徽章底。不适合：含可读汉字底板、可拉伸大边框（边框已有 A1）。
5. **客户端不算私货数值。** 强化后攻防若服务端未下发「单件最终值」，详情里对强化/追加/镶嵌用**公式说明 + 等级展示**；对比条（X9）继续只用 catalog 字段。最终战力以 `AttrSync` / `latest_attrs` 为准。

### 0.4 属性色阶（执行默认，对齐奇迹阅读习惯）

| 色 | `MuTheme` 建议常量 | 用于 | 数据来源 |
|---|---|---|---|
| 白 | `ATTR_BASE` ≈ `TEXT_MAIN` | 模板基础：攻击区间/魔攻/防御/攻速/恢复量 | `item_data` 字段 |
| 蓝 | `ATTR_ENHANCE` ≈ `ITEM_BORDER_ENHANCED` | 强化等级行：`强化 +N`（N=1…15） | `item.lvl` |
| 黄 | `ATTR_ADD` / 标题金 ≈ `TEXT_GOLD` | 追加 `add:N`（显示为「追加 +4/+8/…」）；卓越装标题名；套装名 | `exc` 中 `add:*`；`setId` |
| 绿 | `ATTR_EXCELLENT` = `EXCELLENT` | 卓越选项中文行（见 0.5） | `exc` 中非 add/socket 码 |
| 青/紫 | `ATTR_SOCKET`（新建，如 `(0.55,0.75,1.0)`） | 镶嵌孔 `socket:1…5`（「镶嵌 ×K · 每孔+5」） | `exc` 中 `socket:*` |
| 红 | `ATTR_REQ_FAIL` = `TEXT_WARN` | **不满足**的需求：等级/力量/敏捷/智力/职业 | `reqLevel/reqStr/reqAgi/reqEne/classes` vs `GameApp` |
| 灰 | `ATTR_REQ_OK` = `TEXT_MUTED` | 已满足的需求、价格、数量 | 同上 |

格边品质逻辑（U13）保持：空金暗 / 普通白 / +7+蓝 / 卓越绿。本路线图**不改**格边规则，只补**字色**与详情结构。

### 0.5 卓越 / 追加 / 镶嵌中文表（客户端映射，禁止直接甩英文码）

| code | 中文（详情行） |
|---|---|
| `excDmg` | 卓越一击概率 +10% |
| `atkLvl` | 攻击力随角色等级提升（等级/20） |
| `atkPct` | 攻击力提升 +2% |
| `hpKill` | 击杀回血（最大生命/8） |
| `mpKill` | 击杀回蓝（最大魔力/8） |
| `hpPct` | 生命提升 +4% |
| `mpPct` | 魔力提升 +4% |
| `dmgRed` | 伤害减少 +4% |
| `reflect` | 反伤 +5% |
| `goldKill` | 击杀掉金 +30% |
| `add:N` | 追加 +{4×N}（N 取自码） |
| `socket:N` | 镶嵌孔 N（累计孔数展示，可合并为一行） |

未知码：灰字 `未识别选项 · {code}`，不静默丢弃。

### 0.6 目录与生图约定

```
client/godot/assets/ui/chrome/     # 可增：detail_header.png、attr_row.png、badge_plus.png
client/godot/assets/ui/equip/      # 已有 paperdoll/slot_*；本项一般不重做
tools/gen_attr_chrome.py           # 新建：详情饰条/徽章 GPT 生图 + PIL 兜底
```

统一提示词后缀（与 A8 一致）：
`mobile RPG UI ornament, dark fantasy, muted gold rim, centered, soft rim light, solid transparent background, no text, no watermark`

导出：PNG 透明底；饰条建议 512×64 可横拉；徽章 64×64 或 96×96。登记 `ASSETS.md`（来源=项目 GPT 生成、日期、脚本路径）。

---

## P0 属性可读性（必须完整）

- [x] **B1 属性行渲染器（MuTheme / 共享模块）**
  - 现象/原因：`item_stats` 返回单字符串；详情/交易无法分色。
  - 要做：
    1. 新增 `scripts/ui/item_attr_view.gd`（或 `MuTheme` 静态方法）：输入 `item: Dictionary` → 产出分行结构 `{text, color, kind}` 列表。
    2. 行顺序固定：基础属性 → 强化 → 追加 → 镶嵌 → 卓越选项 → 套装 → 需求 → 价格/数量。
    3. 中文映射表放同一文件常量；与 0.5 一致。
    4. `ServerRules.item_stats` 可保留给 tooltip 兼容，但详情/交易改走新渲染器。
  - 验收：`tests/` 探针构造 `lvl=9`、`exc=["atkPct","add:2","socket:1"]` 的武器，断言行数、中文、色 kind；`ui_redesign_verify` / `bag_equip_verify` 不破。
  - 结果：`c0cb2b9`；`ItemAttrView` + `MuTheme.ATTR_*`；探针 `tests/item_attr_color_verify.gd` 0 failures（行序/中文/色 kind）；`bag_equip_verify` / `item_diff_verify` / `ui_redesign_verify` 0 failures。

- [x] **B2 改造 `item_detail` 详情弹层**
  - 现象/原因：单 `body` Label；卓越显示原始 code；+0 也写 `+0`。
  - 要做：
    1. `body` 改为 `VBoxContainer` 动态清建（手机优选多 Label，避免 BBCode 字体回退）。
    2. 标题：普通白/金；`lvl≥7` 蓝名；有卓越选项（非 add/socket）绿名或绿前缀「卓越的」。`lvl==0` 不显示 `+0`。
    3. 接入 B1 分行着色；保留 X9 `delta_text`，增量：正绿 `TEXT_OK`、负红 `TEXT_WARN`、零灰。
    4. 需求不满足时对应行红色，满足灰色；职业不符红色。
    5. 「强化」按钮逻辑不变（仍须先卸下）。
  - 验收：双分辨率截图 `item_detail_common` / `item_detail_plus9` / `item_detail_excellent`（844×390 与 1280×720）；目视分色正确；点击装备/使用/卸下仍走原协议。
  - 结果：`c0cb2b9`；详情改 VBox 分行着色；截图 `~/workspace/verification/ui-attr/B2/after/item_detail_{common,plus9,excellent}_{1280x720,844x390}.png`；像素抽样见蓝强化/绿卓越/金追加；协议断言仍由 `bag_equip_verify` 覆盖。

- [x] **B3 装备面板「实时属性」与单件信息**
  - 现象/原因：`stat_text()` 整块金字；选中槽位时强化/卓越只靠格边。
  - 要做：
    1. 装备页底部保留总属性（`latest_attrs`），排版改为多行 Label（攻击/防御/魔攻/HP/MP）。
    2. 选中已装备槽时，在总属性上方或详情弹层展示该件 B1 完整行（与背包详情同一套）。
    3. 空槽仍显示部位名 + `SlotArt`（A3）；不新增玩法。
  - 验收：`equipment_844x390` 前后对比；选中卓越/+15 武器时可见绿选项与蓝强化行；`bag_equip_verify` PASS。
  - 结果：`9cca533`；`item_detail.stats`→VBox 多行；选中装备槽 live 区 + 详情弹层双通道 B1；截图 `~/workspace/verification/ui-attr/B3/after/equipment_{,selected_plus15_}{1280x720,844x390}.png`；`bag_equip_verify` 0 failures。

- [x] **B4 强化 / 追加 / 镶嵌展示做全（配置完整性）**
  - 现象/原因：`enhance_ui` 摘要仍「基础表」；背包 `EXC:code`；交易 `_item` 卓越原始串。
  - 要做：
    1. `bag_panel` tooltip/`_item_text`：卓越用中文短名；追加/镶嵌与 `+N` 并存（例：`短剑 +9 · 追加+8 · 孔2`）。
    2. `trade_ui._item`、`gear_panel.item_text`、`better_gear_prompt` 文案走同一格式化函数（放 B1 文件）。
    3. `enhance_ui.summary`：展示当前 `强化+N / 追加等级 / 已镶嵌孔数 / 已有卓越短名`，以及下一档规则（已有 rate/gold）；成功回包后刷新。
    4. 不改 `upgrades.yaml`、不改成功率。
  - 验收：强化界面截图含完整配置摘要；交易两侧物品可见中文卓越；相关 verify PASS。
  - 结果：`602a455`；`ItemAttrView.compact_text`/`bag_line`/`config_summary`；截图 `~/workspace/verification/ui-attr/B4/after/enhance_summary_{1280x720,844x390}.png`；`enhance_chaos_verify` failures=0；compact 实测 `小型斧 +9 · 追加+8 · 孔2 · 攻+2%`。

- [x] **B5 GPT 生图替换详情「色块感」饰件**
  - 现象/原因：详情仅有通用 `panel_frame`；内部仍是空 VBox，观感像表单。
  - 要做：
    1. 用 `tools/gen_attr_chrome.py` 生成并入库：`detail_header.png`（顶栏饰）、`attr_divider.png`、`badge_enhance.png`（可选 modulate 蓝/绿）。
    2. `item_detail` 顶栏图标旁铺 header；属性区分隔线用 divider；强化等级旁可选小徽章。
    3. PIL 兜底必须可离线跑通；GPT 成功则覆盖。
    4. `ASSETS.md` 登记；沿用 AI 边界（无汉字）。
  - 验收：详情截图相对 B2 仅代码分色版，多出可见饰条材质；包体新增 PNG 合计建议 < 400 KB；缺图回退不崩。
  - 结果：`5aaced3`；PNG 合计 ~92 KB；`tools/gen_attr_chrome.py`（默认 `--pil-only`，未跑 GPT）；截图 `~/workspace/verification/ui-attr/B5/after/item_detail_chrome_*.png`；缺图回退 PASS。

---

## P1 联动与验收加固

- [x] **B6 商店 / NPC / 更好装备提示同分色**
  - 要做：`shop_ui` 物品行、`better_gear_prompt` 卡片标题按品质着色；仍不把整屏改成死图。
  - 验收：商店与拾取「更好装备」条截图；比较公式**默认不改**（仍只比 catalog atk/def）。
  - 结果：`cbea3cd`；`shop_ui` 行/详情 `title_color`；`better_gear_prompt` 标题同分色（B4 已接 compact）；截图 `~/workspace/verification/ui-attr/B6/after/`；`better_gear_verify` 0 failures。

- [x] **B7 验证脚本扩展**
  - 要做：扩展 `tests/ui_redesign_verify.gd` 或新增 `tests/item_attr_color_verify.gd`：构造内存物品，断言 B1 行 kind 序列；打开详情检查子节点颜色/可见性。
  - 验收：headless 退出码 0；不重录 `wall_scatter_verify`。
  - 结果：`e4de1bb`；扩展 `tests/item_attr_color_verify.gd`（kind 序列 / compact / chrome / live VBox / body 分色）；`item_attr_color_verify` 0 failures；截图 `~/workspace/verification/ui-attr/B7/after/`。

---

## P2 明确不做（除非用户另开项）

- 不开 MSDF、不重导出头像（属 `OPT_ROADMAP` O12/O13）。
- 不改暴击/卓越一击战斗公式、不改掉落。
- 不引入服务端没有的「古代套装红名」品质枚举；有 `setId` 仅黄字套装名（套装加成已在 AttrSync）。
- 不批量重画已有 `item_*.png`（A8 已补齐）。
- 不把 GPT 整屏装备 UI 当唯一图层。

---

## 建议顺序

1. **B1** 渲染器 + 中文表（无贴图也可验收）
2. **B2** 详情弹层分色
3. **B4** 背包/交易/强化摘要统一（配置完整性）
4. **B3** 装备页总属性排版 + 选中件详情
5. **B5** GPT 饰条（视觉抬升）
6. **B6 → B7** 联动与测试

每项独立提交；截图落到 `~/workspace/verification/ui-attr/<Bx>/after/`（服务器执行 AI 按本机约定改 OUT）。

---

## 给执行 AI 的检查清单

- [ ] `git pull --ff-only` 后基于最新 `main` 开工
- [ ] 只改本项文件；不碰无关 `.import` / `.uid`
- [ ] 跑：`bag_equip_verify`、`ui_redesign_verify`；若改了交易/强化再补对应 verify
- [ ] Go 侧测试无需动；若误改 yaml 必须重跑 `TestBundledCatalogMatchesConfigs`
- [ ] 结论区分「读代码」与「截图实测」；未跑真机标【推断】
- [ ] 完成后勾选 + 「结果」行；用户未说提交则不 push
