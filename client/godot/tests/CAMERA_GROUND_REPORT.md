# 镜头 / 地面细节交接（基线 bbadffd）

## 状态
客户端离线候选实现；不 push，最终视觉待 Muse / 用户 Mac 验收。
未连接生产服，未改服务端、U2-dark 三文件、export_presets.cfg；没有使用 Tripo。

## 文件
- `scripts/game/camera_follow.gd`：默认 distance 16、pitch 38°；yaw -45° / FOV 30° / 操作范围不变。遮挡淡化代码未动。
- `scenes/map.tscn`：同步镜头默认值。重要：旧场景实际覆盖 pitch 为 **42°**，不是脚本的 32°。
- `scripts/game/map_world.gd`：道具、门户、离线实体、铠甲生成后调用视觉细节构建器。
- `scripts/game/ground_details.gd`：确定性低多边形草、花、石、霜草、雪堆、冰晶；按 16 格空间块和种类组织 MultiMesh。无碰撞、不进 Props 遮挡集合、不改寻路/点击/战斗；不透明面片免透明排序/overdraw，关闭细节阴影，38 格外剔除。
- `tests/camera_ground_verify.gd/.tscn`：三图离线截图、统计、缩放/俯仰限位、移动轴、HUD 存在性测试。

避让：道路（Lorencia 原 road mask 扩一格，Devias road polyline 3.3 格）、出生点/门户 3 格、NPC 2 格、所有道具根 3.6×3.6 粗盒及实际世界包围盒 +0.65 格。Raklion 中心十字通道另留 6 格。生成在地形高度，无 PhysicsBody / Area / CollisionShape。在线 NPC 依赖既有静态布局避让；动态移动实体不会逐帧重建草地。

## 证据
绝对路径 `/home/hatch/workspace/camera-ground-evidence/`（不入 git）：
- `before/{lorencia,devias,raklion}.png`：原始场景、无细节。
- `candidate/`：16 / 38 镜头、未加细节。
- `after/{lorencia,devias,raklion}.png`：最终候选，1280×720。
- `baseline-metrics/`：只恢复旧镜头，带细节；用于控制变量测量，不冒充 before。
- `import-final.log`、`after.log`、`baseline-metrics.log`、`smoke-xvfb.log`。

镜头实际局部高度 7.36 → 9.85 格（+34%）；屏幕归一化 (0.1,0.25) 到 (0.9,0.8) 四射线与玩家脚下平面交点所围面积 53.58 → 118.44 格²（2.21 倍）。这证明几何覆盖增大，不代表人工审美已通过。本执行环境无法审阅图片内容，16 / 38 仍是待视觉签字候选，不声称已满足全部 A2。

全地图细节数量 / 空间批次（不是同屏 draw calls）：
- Lorencia：2801 / 123。
- Devias：202 / 48。
- Raklion：650 / 50。
草/霜草每株 9 三角面，花 13；共享网格/材质，静态构建无每帧更新。未测 Mac 帧时，不能用 llvmpipe 性能代表真机。

## 验收结果与限制
- A1：Godot 4.2.2 `--headless --editor --import --quit` 最终日志 0 ERROR / SCRIPT ERROR。
- 三地图 `camera_ground_verify.tscn` 的结构/HUD存在/移动轴/滚轮 min-max/右键俯仰 min-max 断言通过；最终 xvfb 图使用 GL Compatibility + Dummy audio，日志无 ERROR。
- 原 `playable_smoke.gd` 输出 A*、点击、技能、远端插值、1016伤害、1017死亡、1012移除 PASS，退出 0；但其 `--script` 启动存在 `entity_view.gd:67 Identifier not found: GameApp` 编译诊断，不能作为全绿验收。headless 另有 dummy renderer mesh-null 噪声。本任务未改既有测试启动方式。
- Forward+ 尝试失败：VM 缺 VK_KHR_surface；Compatibility 无 SSAO/glow。未改项目默认渲染器，Mac 需验证真实光照、细节可见性、构图、点击/选中/施放体验和帧率。
- 未完成自动像素视觉判断、Mac 真机、在线实战；无生产网络操作。

## 复现
```sh
GODOT=/home/hatch/workspace/tools/godot/godot
mkdir -p /home/hatch/workspace/camera-ground-evidence/recheck
"$GODOT" --headless --path client/godot --editor --import --quit
CAMERA_GROUND_OUTPUT=/home/hatch/workspace/camera-ground-evidence/recheck \
 xvfb-run -a "$GODOT" --audio-driver Dummy --path client/godot \
 --rendering-method gl_compatibility --resolution 1280x720 \
 res://tests/camera_ground_verify.tscn
```
