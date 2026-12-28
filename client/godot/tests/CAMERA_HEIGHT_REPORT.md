# 相机高度三档

## 实现
- `scripts/game/camera_follow.gd`：近 14/56°、中 22/50°、远 26/42°；默认中档。数值来自任务 brief 的产品设计选择，不是外部参考复刻。
- `scripts/ui/mu_hud.gd`：48×48 金边按钮，显示近/中/远，循环切换。位于右上菜单按钮左侧，间隔 8px，和菜单同一行。在 1280×720 / 844×390 均避开小地图、菜单、HP/MP、技能区。
- 按钮仅改变目标值；保留既有平滑、跟随、死区、yaw、桌面 orbit、FOV、雾。滚轮/捏合继续直接覆盖目标距离，不会每帧被预设重置。再次点击进入下一档预设（例如中档手动缩放后点击进入远档）。标签代表最近选择的档位，不代表手动缩放后的精确距离。
- `user://settings.cfg` 的 `[camera] height_preset` 保存最后选择档位，不保存临时手动缩放。每次保存重新读取 ConfigFile，保留其他 section/key；损坏/读取失败时不覆盖文件并给出 warning。非法档位回退默认中。
- 基线 main 尚无 settings.cfg / 自动拾取持久化实现；不依赖并行自动拾取分支。后续合并需要检查同一个 settings.cfg 的读改写约定及 mu_hud.gd 的按钮/布局编辑，避免覆盖其他功能配置。

## 验证
Godot 4.2.2，Xvfb + GL Compatibility / llvmpipe；隔离 XDG_DATA_HOME，不写日常游戏配置。
- 最终 editor import：0 ERROR；有既有 Blender 路径/模型 LOD 等 WARNING。首次全新缓存导入出现全局类型扫描启动错误，二次完整 import 消除，最终结果见 import-final.log。
- hok_camera_verify：PASS，退出 0
- hud_mobile_verify：PASS，退出 0
- walk_cycle_verify：PASS，退出 0
- npc_dialog_verify：PASS，退出 0
- transition_verify：PASS，退出 0
- camera_height_verify：PASS，0 failures，退出 0
- 新增测试覆盖循环、目标值、平滑非瞬切、手动缩放不被重置、再次点击选择预设、保存恢复、保留无关配置、两种尺寸按钮几何避让与截图。
- git diff --check：通过。
- 新测试退出有 ObjectDB 实例泄漏 WARNING；没有 SCRIPT ERROR。软件 GL 不支持 SSAO/glow 的 WARNING 属既有运行环境限制。

## 产物
目录：`/home/hatch/workspace/verification/camera-height/`
- `1280x720_near.png` / `1280x720_mid.png` / `1280x720_far.png`
- `844x390_near.png` / `844x390_mid.png` / `844x390_far.png`
- `import-final.log`、各测试同名 `.log`、`results.txt`

截图像素尺寸、保存成功、按钮 visible/边界/避让均由测试校验。本执行环境无法目视读取图像，不能声称已人工验收视觉品质。

## Mac / 真机验收
需在真实 Mac 客户端和手机使用距离确认三档是否舒适、字号与金边可读性、触摸命中率、捏合手感，以及原生渲染效果。软件渲染截图不能替代真机判断。

未修改 server、export_presets.cfg、生产凭据；未 push、未 merge。
