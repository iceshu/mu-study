# 手机版资源分析与 Unity 3D 路线评估

日期：2026-10-11。项目基线：`ac42791`。

## 结论与决策状态

`十字奇迹s3.apk` 是已有的 Unity 3D 手机版客户端。相比 PC 客户端的 BMD 模型和 EncTerrain 数据，这份 APK 更适合先验证手机版的资源管线：包内保留了模型、骨骼渲染组件、动作、场景摆放和地图配置。

如果目标是接近 MU 的人物、装备、建筑和翅膀观感，建议优先验证 **Unity 3D 客户端 + 现有 Go 服务端**。先导入一个人物/怪物和一块地图并完成真机样片，再决定是否正式迁移 Cocos 客户端。

这是技术评估和建议，尚未决定切换引擎，也未改动游戏实现。当前 Cocos 2.5D 主线见 [MU 路线图](MU-ROADMAP.md)。

## 分析对象与边界

| 对象 | 本地分析路径 |
|---|---|
| 手机版 | `G:\BaiduYunDownload\十字奇迹s3.apk` |
| PC 版 | `G:\games\魔戒S21-最新区-完整客户端` |

APK SHA-256：`48323b085c9f2df93e75ad414b964111ce174a4d19fc133ce8cb170e9a640a83`。

本次仅静态分析，未安装/运行 APK，未访问包内服务器，未修改原包。APK 文件名中的“s3”不能证明它完整对应某一 Season，更不能认定它与魔戒 S21 PC 版是同版本移植。

REA 完成包结构与主 C# 程序集身份检查；普通只读工具补充图片解码、Android 二进制 XML、Unity 对象表和场景数据。没有恢复完整源代码或服务端规则。

## 已验证的 APK 结构

| 项目 | 结果 |
|---|---|
| 大小 / 文件数 | 805,015,087 字节（约 767.7 MiB），20,973 个文件条目 |
| 展开大小 | 1,107,478,015 字节（约 1.03 GiB），不是运行时内存量 |
| Android 包名 / 版本 | `com.tmsk.qmqj.android.xy`，`8.3.0` / versionCode `830` |
| 包内品牌字段 | `TMSK_APPNAME=天权奇迹` |
| 主入口 | `UnityPlayerNativeActivity`，声明横屏 |
| 引擎 / 脚本 | Unity 5.2.x + Mono/CIL，含 `libunity.so`、`libmono.so` 和 `Assembly-CSharp.dll` |
| 原生库 | `armeabi-v7a` / `armeabi`，未发现 arm64-v8a 游戏库 |
| Unity 包 | 4,065 个 `.unity3d`，均为 UnityWeb 文件头；5.2.4f1 有 3,781 个，5.2.2f1 有 277 个，5.2.3f1 有 7 个 |
| 主程序集 | 9,495,552 字节；REA 确认 Unity Mono，4,456 TypeDef、43,943 MethodDef；包括编译器生成类型，数量不代表独立玩法模块 |

普通静态名称索引中可见 `RoleSkeletonManager`、`RoleResLoader.MergeRoleObject`、`AssetBundleManager`、`MapGrid.CanMove`、`PathFinder`、`TCPClient`、`TCPGame`、摇杆与自动战斗相关类型。名称说明这些声明存在，不能单独证明实现细节、完整行为或协议兼容。

### 图片

对 `.qj`、`.QJ` 和误拼 `.png,qj` 全量检查，共 11,317 张：10,886 PNG、431 JPEG，全部成功解码，0 失败。这一批主要是改变后缀的标准图片，可导出成正常 PNG/JPEG。

常见尺寸包括 64×64 装备图标、150×68 称号和 960×540 背景。该结果只覆盖这一批图片，不代表 Unity 内嵌贴图或全部资源均已验证。

资源目录文件数：Equip 1,533、Decoration 1,227、Monster 356、NPC 130、Map 91、MapConfig 107、Audio 387、NetImages 11,437。文件数不等于独立装备/地图数量。

### 模型、动画和场景样本

5 个代表性 UnityWeb 包通过 LZMA 解压，解析 Unity v15 序列化对象表：

| 样本 | 确认内容 |
|---|---|
| `Monster_064.unity3d` | 1 Mesh、2 Texture2D、1 SkinnedMeshRenderer；7 AnimationClip：Walk / Attack / Stand / Relax / Magic / Hit / Die |
| `GS_chest_1001.unity3d` | 1 Mesh、5 Texture2D、2 Material、50 GameObject/Transform、1 SkinnedMeshRenderer |
| `yongzhedalu.unity3d` 场景 | 2,476 GameObject/Transform、2,058 MeshRenderer/MeshFilter、37 MeshCollider、22 BoxCollider、24 ParticleSystem |
| 同地图 sharedAssets | 188 Texture2D、36 Mesh、185 Material、6 AnimationClip |
| `MapConfig1.unity3d` | 3 TextAsset：obs / Region / Mask |
| 音频样本 | AudioClip 和伴随 resource；内部音频编码未完成解码验证 |

勇者大陆全部 2,476 个 Transform 已读取位置、四元数旋转、缩放和父子关系，并对应 GameObject 名称，完成长度、旋转和父引用一致性检查。场景还依赖 sharedAssets 与 Unity 内建资源。

`obs` 有 40,009 字节：前 8 字节按小端解释为 200/200，第 9 字节为 50，之后恰好 40,000 字节。格网值为 0、1、255，分别 24,998、12,496、2,506 个。各值意义、坐标比例/方向及其与勇者大陆的运行配对尚未从代码确认，不能直接当作服务端阻挡图。

`Region` 是空 root XML；`Mask` 是 XML，Width=10000、Height=7500、SectWith=400、SectHeight=300，Images/Sections 为空。

**已证明压缩层、对象表及部分场景数据可读取；未完成模型、蒙皮权重、动画曲线和材质的标准格式导出、导入或渲染验证。**

### 资源包与画质

`version.xml` 声明 `IsMiniPack=false`；`NotInPackage.xml` 列出的 316 条路径全部已在 APK 内，不能仅凭该文件名判断包不完整。后续服务器更新资源的运行行为未知。

`quality_config.xml` 有四档：VisiblePlayer=30/20/10/0、MaxSkillCount=9/6/4/0、MaxRes=1080/960/720/540，以及粒子、阴影、后处理和水面效果开关。可参考“分辨率 + 同屏数量 + 特效数量”共同分档；具体字段单位和 0 的运行含义尚未验证。

## 与最新项目的关系

拉取到 `ac42791` 后重新核对：

- 现有客户端已迁至 Godot 4（原为 Cocos 二维精灵 + 2:1 等距投影框架，已有攻击/受击/死亡等表现；仍不是骨骼 3D 场景。相关历史实现已随 Cocos 目录删除；见 `client/godot/`。
- Go 启动入口已经通过 `store.OpenSQLite` 接入持久化，使用 `Realm` 管理多地图。此前旧版本“启动使用内存存储”的判断已经不适用于最新代码。
- 最新代码和路线图已有强化、卓越、翅膀、多个地图、活动、组队、交易、PK 和仓库。迁移应复用这些服务端规则，不能按原来的单地图原型重新估算。
- 本次只检查代码与已有文档，未重新跑完整游戏验收或确认线上部署状态。路线图注明测试服仍为旧版。

建议保留二维权威逻辑坐标，新客户端映射到 3D X/Z 并采样高度。为了改变画面，不必先把服务端改成三维物理模拟。

## 切 Unity 的成本，以及资源能复用多少

主要代价是 **客户端表现和交互重建 + 旧资源转换**。可以保留 Go 服务端、配置与数值、SQLite 存档和现有协议语义；Unity 需要新的 C# 网络适配，Cocos 的 TypeScript/Sprite/UI 实现不能直接作为 Unity 工程运行。

| 部分 | 可复用程度 | 仍需工作 |
|---|---|---|
| 已验证的 PNG/JPEG | 高，图像数据可直接解码 | 尺寸/切图、图集、压缩、UI 引用和分包 |
| 模型与骨骼动画 | 有明确对象证据，完整复用尚待验证 | 导出网格/权重/动作、坐标与骨架校正、导入、换装挂点 |
| 地图摆放 | 大量位置/旋转/父子数据已读取 | 网格/材质依赖、场景重建、遮挡、碰撞和寻路数据对齐 |
| 材质、Shader、粒子 | 数据和效果设计可参考 | 旧 Shader/特效适配现代渲染流程，可能需要重做 |
| 界面、镜头、摇杆 | 图片和设计可参考 | Unity UI/交互实现、触控尺寸、屏幕安全区；Cocos UI 不能直接迁移 |
| 游戏逻辑与网络 | 现有 Go 规则与协议语义可复用 | 新 Unity 客户端匹配当前 WebSocket 协议；APK 的 TCP 风格命令层不能假定兼容 |
| APK 的 C# 代码 | 能看到程序集和声明 | 尚未完整反编译，不能直接当成可编译工程；也不能据此恢复原服务器 |

因此，“切 Unity 后所有资源可以直接复用”目前不成立。它能减少跨引擎的概念转换，但现代 Unity 仍不保证原样加载 Unity 5 的旧 bundle。旧 runtime/ARM32 库也不能作为现代新包直接沿用。

### 初步工期预算

以下按 **一名熟悉 Unity、能持续投入的开发者** 估计，属于规划范围而非实测承诺。不包含完整 S21 系统、原服务器还原、重新制作大量美术或正式运营上线；多人协作也不能简单按人数等比例缩短。

| 范围 | 从启动算起的粗估 | 完成门槛 |
|---|---|---|
| 资源/兼容性验证 | 约 1–2 周 | 一个角色或怪物、装备与小场景，动画/蒙皮/材质正确，能在目标手机显示 |
| 单地图可玩样片 | 约 4–8 周，包含前面的验证 | 登录、移动、攻击、掉落、拾取、穿装备、保存重登，接自己的 Go 服务端 |
| 补齐当前项目已有体验 | 约 2–4 个月，包含样片 | 多地图、职业/技能、背包/强化/翅膀、任务/商店、活动、社交/PK/仓库及手机版适配 |

这些不是三个阶段相加工期。最大变量是旧包完整导出、新引擎兼容、骨骼换装和 Shader/粒子；如果需要重建资源或大量重新制作美术，上述范围会延长。达到发布质量的持续帧率、机型兼容、异常恢复和运营工具还需独立验收。

已有后端可用，因此建议先投入验证样片，验证成功后再作正式迁移和排期决定。

## 验证顺序与验收门槛

1. 一个怪物或人物骨架、一套装备：正确导出并导入网格、蒙皮、待机/走路/攻击动作、贴图与挂点。仅静态模型成功不算通过。
2. 一个地图小区域：读取摆放、恢复依赖，确认轴向、缩放、高度；追踪 obs 读取代码后生成与服务端一致的阻挡数据。
3. 用自己的 Go 服务端完成移动→攻击→掉落→拾取→穿装备→保存→重登。Unity 重新实现与现有协议匹配的网络层。
4. Android 真机验证持续帧率、内存、载入、同屏和粒子预算、断网重连及前后台恢复。预算由目标机型实测决定。
5. 通过后扩职业、地图和当前已有玩法，重新评估正式迁移工期。

## REA 证据与未完成项

| 操作 | Evidence / 结果 |
|---|---|
| APK 包检查 | `ev_6d8dd6acf56ad620cd053850e342bb213a97200fbe81dfc17ba63977a70941f2` |
| inventory 子步骤 | `ev_4368d4de459c3f381aa6dac6f0b5b6cd3bb9af470a91a08c80bd2833b6133ee6` |
| 主程序集身份检查 | `ev_dc761c5edf392951f02959f93f23a5023efc123659dbc44bd7c5079b61968bd0` |
| 主程序集完整成员检查 | `ev_622a90d244aaafb879892d0a60da27b6614b65be6162a39b0f16038fee8f330c`；超出 64 MiB 表示预算，coverage=unavailable |
| Android 声明/Java 反编译工具 | JADX provider 未配置；manifest 由普通二进制 XML 解析补充，未做 Java/Kotlin 反编译 |
| ClientTools 成员检查 | REA 不接受其 PE optional-header magic/architecture 组合，未成功分析成员；不能据此断言文件损坏 |

APK 包图 manifest ID：`agm_b645b78d0a72110d098b02b773fa0472a4f5a9adf1fcc63c1ce934d311b8940b`。

完整 REA JSON、逐文件清单、图像统计、Unity 对象表、场景 Transform 和预览保存在本机分析目录：

`C:\Users\a5205\.codex\visualizations\2026\10\11\01a12aa9-1328-7870-9de0-5861d30d5e9c\apk-analysis`。

此目录不是仓库交付依赖；本文包含可独立阅读的结论、样本和指纹。原 APK、提取素材和大型证据文件没有加入仓库。

仍未验证：完整模型/动画导入、换装绑定、材质/粒子迁移、格网语义、运行时镜头/战斗/联网行为、目标手机性能，以及原服务器的私服数值和完整规则。
