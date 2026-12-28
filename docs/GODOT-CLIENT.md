# Godot 4 客户端

工程路径：`client/godot/`。

## 为何换引擎

原 `client/cocos`（Cocos Creator 3.8）预览问题多，已从仓库删除。现用 Godot 4 + GDScript：登录（或离线）、进图、第三人称 MU 相机、**相机相对且不反向**的 WASD/摇杆、罗兰西亚风地形与 HUD。

## MU 观感（本通）

证据与数字见 `docs/REA-MU-GODOT.md`（OpenMU Babylon 相机/HUD 静态分析 + Mono 交叉对照）：

- 相机默认俯仰 **48.5°**、朝向 **-45°**、FOV **30°**、距离 **12** 格
- 草地高度起伏 + Kenney Nature/Fantasy Town 场景；Quaternius 动画角色/怪（见 assets/ASSETS.md）
- 水晶 HP/MP + 技能格；V 8×5 背包/金币、I 七槽装备、M 大地图和常驻小地图（stub）
- +13 UV 流光 / rim emission 与独立羽翼 additive shader
- 8 邻居 A*（不穿墙角，默认最多展开 400 节点），点击追击、远端位置软插值

## 打开方式

见 `client/godot/README.md`。F5 →「离线进图」即可验收画面。

## Controls / 操作

- WASD / 左下摇杆：相机相对移动，取消点击路径及自动追击。
- LMB：空地寻路（清除目标）；怪物锁定，寻路到相邻格，距离 ≤2.8 攻击；NPC 打开对话。
- 右键拖动 / 滚轮：旋转 / 缩放。
- 1–4：技能；Space：技能 3。成功施放高亮技能格并扣演示 MP。
- V：背包 8×5 + 金币；I：装备 7 槽；M：大地图；Esc：关闭。
- Q / W：本地演示 HP / MP 药水。W 保留前进，同时每次新按键补 MP（非自动重复）；正式版待重新绑定。
- 小地图颜色：青=自己、绿=玩家、红=怪物、金=NPC；当前为实体位置图，不是导航地图。

默认连接 `ws://127.0.0.1:18080/ws`。远端仅保留于 `GameConfig.SERVER_WS_URL_REMOTE`，需手动选择。
背包/装备/对话/药水和伤害仍是 demo，不具备库存持久化、商店交易或服务端权威战斗。移动通过既有 `GameApp.send_move` 协议发送。

## 协议

与 Go `mirserver` 相同：WebSocket 二进制帧 `[len u32 BE][cmd u16 BE][seq u32 BE][JSON]`。

实现：`scripts/net/codec.gd`、`mir_client.gd`、`autoload/game_app.gd`。

## 本机清理

仓库已不含 Cocos。本机 Creator 可自行卸载。
