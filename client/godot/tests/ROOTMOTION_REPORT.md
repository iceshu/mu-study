# Hips 水平根位移中和验收

基线：`main 41af0cd`；工作分支：`wt/anim-rootmotion`。

## 修改

- `scripts/game/entity_view.gd`：取得 AnimationPlayer 后处理全部库、全部动画；仅对路径含 Hips（不区分大小写）的 POSITION_3D 轨道，将每个 key 的 X/Z 固定为首 key，保留 Y。旋转、缩放及其他骨骼不变。无播放器/无 Hips 时静默跳过。
- 显式新建 AnimationLibrary 并逐个复制 Animation，避免污染导入资源缓存及其他实例。Godot 4.2 中仅 library.duplicate(true) 未能通过共享源资源不变测试。
- `tests/rootmotion_verify.gd`、`.tscn`：离线数值回归、原始动画审计、边界截图。

轨道实际格式（verbose 输出）：`Armature/Skeleton3D:mixamorig_Hips`。

## A1 导入

Godot 4.2.2：

```sh
/home/hatch/workspace/tools/godot/godot --headless --path client/godot --editor --import --quit
```

退出码 0，ERROR / SCRIPT ERROR 为 0。首轮全量导入曾因未带 --quit 等待编辑器退出而超时；随后带 --quit 重跑成功。

## A2 xvfb 数值验证

```sh
ROOTMOTION_OUTPUT=/home/hatch/workspace/verification/anim-rootmotion \
xvfb-run -a /home/hatch/workspace/tools/godot/godot \
  --path client/godot --audio-driver Dummy \
  --rendering-method gl_compatibility --verbose \
  res://tests/rootmotion_verify.tscn
```

退出码 0，ERROR / SCRIPT ERROR 为 0，`ROOTMOTION_VERIFY PASS failures=0`。

- walk 时长：2.333333 s；手动逐帧 advance 实际播放：2.343333 s，越过完整周期。
- 采样时刻：length - 0.01 / length + 0.01。
- 采样对象：Skeleton3D Hips 的**世界坐标**，包含模型缩放（2.4），不是静止的 EntityView 原点。
- 边界前：`(-0.004583, 1.269476, -0.059576)`。
- 边界后：`(-0.004583, 1.268919, -0.059576)`。
- 水平跳变：`0.000000000`，小于 0.05；Y 起伏保留。
- 4 段动画逐 key 验证：Hips X/Z 等于首 key，Y 原值不变；所有非目标轨道原值不变。
- 二次执行结果不变；共享导入源资源不变；无播放器/无 Hips 轨道安全跳过。

渲染为 xvfb + Mesa llvmpipe / Compatibility；使用独立明亮离线测试台，不加载地图、登录或服务器连接。测试隔离动画本身，不更改实体移动/转向逻辑，也不声称完成在线移动验收。

产物目录（本机工作区，未纳入 git）：

- `/home/hatch/workspace/verification/anim-rootmotion/import.log`
- `/home/hatch/workspace/verification/anim-rootmotion/verify.log`
- `/home/hatch/workspace/verification/anim-rootmotion/walk_before_wrap.png`
- `/home/hatch/workspace/verification/anim-rootmotion/walk_after_wrap.png`

截图为同机位的边界前后两帧，已生成；本次接口不支持图像视觉读取，未进行人工观感判定。

## 原始 walk/run 根位移审计（未修改 GLB）

单位为导入动画局部单位，非缩放后世界单位。max XZ 指相对首 key 的最大水平距离；这不是全身 AABB。全部发现的 walk/run 均有 Hips position 轨道。

| 模型 | 时长 s | max XZ |
|---|---:|---:|
| mu_warrior | 2.3333 | 1.533455 |
| mu_mage | 2.3333 | 1.387547 |
| elf（实际回退模型） | 2.3333 | 1.572793 |
| mu_icewind_snow_worm | 2.3750 | 0.529572 |
| mu_icewind_ice_demon | 2.3750 | 1.424532 |
| mu_icewind_blue_spearman | 2.3750 | 1.440853 |
| mu_icewind_assassin | 2.3750 | 1.355932 |
| mu_icewind_yeti | 2.3750 | 1.302019 |
| mu_icewind_yeti_king | 2.3750 | 1.198242 |
| mu_icewind_ice_queen | 2.3750 | 0.193918 |
| mu_raklion_hound | 5.0000 | 0.102194 |
| mu_raklion_mammoth | 5.0000 | 0.124572 |
| mu_raklion_troll | 2.3750 | 1.383888 |
| mu_raklion_spider | 5.0000 | 3.109958 |
| mu_raklion_swordspirit | 2.3750 | 1.547240 |
| mu_raklion_queen | 5.0000 | 0.465564 |

基线不存在 mu_elf.glb，代码会回退到 characters/elf.glb，表中检查的是后者。冰风谷/冰霜之城模型清单取自各 region JSON monsters。

冰霜之城部分 walk 还有独立的 Y 首尾差：hound -0.289493、mammoth -0.743117、queen -2.739935（局部单位）。本次依合同保留 Y，不修正这些竖直漂移；水平中和不保证这些模型全方向无跳变。

## 未做 / 边界

- 未修改任何 GLB、美术材质、战斗判定/伤害/技能/施法、移动速度或寻路。
- 未连接任何服务器，未改服务端、U2-dark、export_presets.cfg。
- 未提交 .import，未 push。最终动作观感与 Mac 渲染仍须用户实测。
