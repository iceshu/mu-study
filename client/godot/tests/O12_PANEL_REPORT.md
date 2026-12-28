# O12 — 面板首次打开不卡

## 改动

- 新增 `scripts/ui/ui_prefetch.gd`：进图后空闲预取排行/邮件/战盟/设置/任务脚本与技能/背包图标（`ResourceLoader.load_threaded_request`）；脚本就绪后每帧预构建 1 个隐藏面板实例；离屏 Label 预热常用中文文案（不改字体、不开 MSDF）。
- `map_world.gd`：HUD 建好后挂 `UiPrefetch` 并 `call_deferred("start")`。
- `mu_hud.gd` / `npc_dialog.gd`：打开面板走 `take_panel`（有预构建则直接用，否则同步 `load`）。
- `item_detail.gd` / `hud_skill_pad.gd`：图标优先取预取缓存。
- 新测 `tests/o12_panel_open_verify.gd`。

## 同机「点击 → 面板可见」耗时（ms，仅同步构建，不含 llvmpipe 帧等待）

| 面板 | 改前 cold | 改后 warm |
|---|---:|---:|
| rank | 153.466 | **12.889** |
| mail | 25.842 | **5.362** |
| guild | 166.360 | **18.000** |
| settings | 222.428 | **21.861** |
| quest | 164.652 | **30.779** |

数据：`~/workspace/verification/opt/O12/after/panel_open_ms.json`。

## 回归

- `skill_labels_test` / `ui_nits_verify`：见本批跑测日志。
- 未跑真机；VM llvmpipe。
