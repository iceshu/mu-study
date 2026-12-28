# study-with-MU

一个学习性质的 MU-like 手机 MMORPG 复刻练习项目：**Godot 4** 客户端 + **Go** 服务端，
WebSocket + 自研二进制帧协议，服务端权威模拟。

> 本项目为个人学习作品，与 Webzen 及《奇迹 MU》官方无任何关联，
> 不用于商业用途。游戏内名称、地图与美术为学习复刻/致敬性质。

## 玩法概览

- 三职业（剑士/法师/妖精）、16 张地图、主线与区域任务链
- 强化/卓越装备、翅膀、宝石镶嵌、套装、染色
- 组队、战盟、世界 Boss、血色城堡/恶魔广场副本
- 一键回收、离线收益、智能挂机、日常活跃与签到
- 战力评分、Boss 刷新表、万魔塔爬塔、交易行
- 排行榜、邮件、好友、聊天频道、自动寻路

## 截图

| 登录 | 万魔塔 |
|---|---|
| ![登录](docs/screenshots/login.png) | ![万魔塔](docs/screenshots/tower.png) |
| 交易行 | Boss 刷新表 |
| ![交易行](docs/screenshots/market.png) | ![Boss 刷新表](docs/screenshots/boss.png) |

## 目录

- `client/godot/` — Godot 4.2 客户端（手机/Web/桌面，GL Compatibility）
- `client/net/` — 客户端网络库（TypeScript，协议参考实现）
- `client/art/` — 2D 素材（CC0/CC-BY/CC-BY-SA，见 `client/art/CREDITS.md`）
- `server/` — Go 服务端：账号、世界模拟、AOI、战斗、经济系统，SQLite 存档
- `tools/bot/` — 压测机器人客户端
- `docs/` — 设计与路线图文档

## 快速开始

```bash
# 服务端（需 Go 1.24+）
cd server
go run ./cmd/server          # 默认监听 :18080，/healthz 健康检查，/ws 游戏连接

# 客户端：用 Godot 4.2.2 打开 client/godot/，点 Play
# 默认连接本机 ws://127.0.0.1:18080/ws；
# 连远程服务器时，在登录界面服务器地址栏填入 ws://<你的服务器>:18080/ws
# Web 版会自动按页面来源推导 ws/wss 地址。
```

服务端配置在 `server/configs/*.yaml`（怪物、物品、技能、地图、日常、万魔塔、
交易行等），改完重启生效。部署脚本见 `server/deploy/deploy.sh`
（通过 `DEPLOY_HOST`/`DEPLOY_USER`/`DEPLOY_PORT` 环境变量指定目标机）。

## 许可

- 代码：MIT，见 [LICENSE](LICENSE)
- `client/art/` 内第三方素材按各自 CC 许可，署名见 `client/art/CREDITS.md`
- 部分模型与图片由 AI 工具（Tripo / GPT / Nano Banana）生成，仅供学习
