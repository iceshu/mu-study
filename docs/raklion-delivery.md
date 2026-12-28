# Raklion 客户端脚手架验收

基线：613bc24（父提交 de51c0c）；分支 wt/rakilion。仅客户端，未连接生产服，未 push。

## 文件清单
- `client/godot/assets/map_data.json`：新增 raklion；devias 新增入口 (40,16)，raklion 回程门 (44,12) → devias。Lorencia 数据不变。
- `client/godot/assets/raklion_region.json`：六怪生成表、显示缩放、脚位校准。数值来源 `regions_build_plan.md` Raklion 节；Boss level/hp 为 null（未知），隐藏默认血条。
- `client/godot/scripts/game/raklion_region.gd`：平坦冰原、临时冰柱、六怪离线展示。
- `client/godot/scripts/game/map_world.gd`：地区分支接入，复用冰风谷传送门表现。
- `client/godot/scripts/game/entity_view.gd`：地区模型/等级匹配、Y 校准、魔象攻击 clip 显式指定；沿用 `_hide_tripo_helpers` 与 defeat 模糊匹配。
- `client/godot/assets/models/characters/mu_gen/mu_raklion_{hound,mammoth,troll,spider,swordspirit,queen}.glb`（六个文件）。来源：sess-189964495 #18/#15/#12/#19/#13；queen=sess-2703278476 #0。仅 hound 在 Blender 重命名攻击为 attack，其余原件直拷。
- `client/godot/tests/raklion_verify.gd` + `.tscn`：六怪动作匹配、CPU 蒙皮脚位采样、六怪同框渲染、走入门触发真实离线场景切换。

## A1 导入
Godot 4.2.2 headless editor import 最终 0 ERROR / SCRIPT ERROR。
首次空缓存导入曾报全局 class_name 未注册，第二次扫描及最终复验均为 0 错。最终日志 `/home/hatch/workspace/raklion-verification/import-final.log`。

## A2 六怪同框与脚位
输出 `/home/hatch/workspace/raklion-verification/six-monsters.png`、`feet-before.json`、`feet.json`、`render-final.log`。
以 Godot 实际 skin/bone pose 计算可见模型最低顶点，隐藏 Icosphere 不参与测量。每怪 idle 129 个时间点，容差 ±0.06 世界单位；全部通过。

| 怪 | 修正前 idle 起点最低 Y | 固定 yOffset | 修正后整周期最低点范围 |
|---|---:|---:|---:|
| 魔犬 | -1.1290 下沉 | +1.129024 | -0.02372 ~ +0.01176 |
| 魔象 | +0.4152 悬空（随后下沉） | -0.415212 + idle 曲线 | -0.02238 ~ +0.01218 |
| 巨魔 | -0.1141 下沉 | +0.114098 | -0.01221 ~ +0.01011 |
| 魔蛛 | -0.9677 下沉 | +0.967692 | -0.00590 ~ +0.00088 |
| 剑魂 | -0.0550 轻微下沉 | +0.055020 | -0.01446 ~ +0.00003 |
| 女王 | -0.2822 下沉（不是 bind-pose 悬空） | +0.282203 + idle 曲线 | -0.04447 ~ +0.00726 |

魔象和女王动画存在根骨漂移，以 65 个 idle 采样点补偿，并以 129 点复验；运行时只做插值，不逐帧 CPU 蒙皮。其他动作仅验证 clip 可选，不宣称行走/攻击/死亡全周期脚位已校准。女王沿用已批准普通魔蛛四动作，无后仰攻击。

## A3 双向传送
测试强制 `GameApp.offline = true`，分别把角色 tile 走入 devias→raklion 和 raklion→devias 门，执行正常 `_process` proximity trigger + deferred `request_teleport`，验证目标地图、出生点同步、门格可通行。全部 PASS；Lorencia→devias 保持不变。未做联网测试，服务端尚未实现新区。

## 复现
```sh
GODOT=/home/hatch/workspace/tools/godot/godot
$GODOT --headless --audio-driver Dummy --path client/godot --editor --import
xvfb-run -a $GODOT --audio-driver Dummy --path client/godot \
  --rendering-method gl_compatibility res://tests/raklion_verify.tscn
```
可设 `RAKLION_OUTPUT` 指定输出目录（需事先创建）。渲染采用 xvfb + llvmpipe；headless dummy 渲染器释放场景时有引擎 mesh RID 噪声，故渲染/拓扑验收使用实际 OpenGL。

## 未做项与边界
- 无服务端地图、等级/费用裁决、刷怪 AI、战斗平衡或生产连接；minLevel=270 仅数据声明，离线不检查。
- 地图是客户端脚手架，不是最终冰城美术；六怪每类只生成一只用于展示。
- Boss 官方等级/HP 未知，不设假数值；不加入 S16 精英四怪。
- 当前模型资源与脚位报告已生成，但本轮工具无法查看图像内容；六怪同框构图仍请 Muse 目视验收。
- 不改 U2-dark 三文件、export_presets.cfg；不提交任何 .import 或导入拆出的纹理（GLB 自带贴图，可重新导入生成）。
