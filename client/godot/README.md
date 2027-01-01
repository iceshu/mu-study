# study-with-MU · Godot 4 客户端

路径：`client/godot/`（本目录即 Godot 工程根，含 `project.godot`）。

## 打开

1. 安装 **Godot 4.2+**（推荐 4.3+；本工程为 **GDScript**）。
2. Godot → **Import / Open** → 选本目录。
3. 第一次打开会生成 `.godot/`（已 gitignore），并导入 `assets/models/*.glb` 与 `assets/textures/`。
4. 主场景 `scenes/boot.tscn`，**Play (F5)**。

```bash
godot4 --path ~/Desktop/projects/study-with-MU/client/godot
```

## 操作

| 操作 | 说明 |
| --- | --- |
| 登录 / 注册 | 默认本机 `ws://127.0.0.1:18080/ws`；远端需手动填写 |
| 离线进图 | 罗兰西亚风地形 + 房屋/树/NPC/怪 + MU HUD |
| WASD | **相对相机**：W 远离相机 |
| 右键拖 / 滚轮 | 转镜头 / 缩放（距离约 6–24） |
| LMB 左键 | 地面 A* 寻路；怪物锁定追击/近身攻击；NPC 对话 |
| 1–4 / Space | 四种技能；Space = 技能 3，消耗演示 MP |
| V / I / M | 8×5 背包 + 金币 / 7 槽装备 / 大地图（stub） |
| Q / W | 演示生命 / 魔力药水；W 同时仍为前进，新按一次补 MP |
| Esc | 关闭面板 / NPC 对话 |
| 左下摇杆 | 触控移动 |

右上小地图常驻：青色自己、绿色玩家、红色怪物、金色 NPC。面板拦截鼠标，WASD 可取消点击路径/追击。药水、背包、装备、金币和战斗伤害均为本地演示，不代表服务端库存或战斗结算。

相机默认对齐经典奇迹：俯仰 48.5°、朝向 -45°、FOV 30°（见 `docs/REA-MU-GODOT.md`）。

## 服务端

```bash
cd server && go run ./cmd/server
```

## 目录

```
client/godot/
  scenes/boot.tscn      登录（MU 风 chrome）
  scenes/map.tscn       地图 + HUD
  scripts/game/         地图、相机、移动、实体 GLB
  scripts/ui/mu_hud.gd  水晶 HP/MP、技能条、背包/装备/地图/NPC stub
  assets/models/        Quaternius + Kenney CC0 glb (see assets/ASSETS.md)
  assets/textures/      grass/dirt/road
```
