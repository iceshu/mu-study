# mirserver

奇迹-like 手游服务端。WebSocket 二进制帧，注册/登录走 bcrypt。一个 `Realm` 管多张地图，每张地图（`World`）一个逻辑协程：移动、AOI、怪物 AI、伤害、掉落都在这根协程里改状态；活动副本是临时开出来的 `World`。

账号和角色存在 SQLite 文件里（`dbPath`，缺省 `data/mirserver.db`），重启不丢档。测试用内存库。

### G34 收集图鉴部署

先备份 SQLite，再随二进制同步 **`configs/codex.yaml`** 及同版 `server.yaml`、怪物、物品、宝石、成就与称号相关配置。启动自动迁移至 v25，缺图鉴配置不发奖励。里程碑 ID 绑定永久领取位，不可重排复用；预留称号 ID 53。每页 8 条（各分类末页按实际条数），完整页数取历史最高值。可调 `defense_per_page`、`defense_cap` 和最多 5 档奖励。满包时祝福宝石沿用成就待发队列。

成就 → 收集图鉴：`1159 {}` 只读查询，`1160` 返回 `tabs`（怪物、物品、地图、称号）、`total/size/pages/defense/per/cap/rewards/pending`。怪物 `count` 为击杀数，`first` 为首次击杀 Unix 秒；旧角色按同模板任务计数最大值回填，不从总击杀推算时间或种类。背包、装备、镶嵌宝石、已解锁称号、存档所在地图和有通关或积分记录的活动地图可追溯；共享仓库不归属单一角色。

### G18 宝石镶嵌部署

备份 SQLite 后将新二进制与 **`configs/gems.yaml` 一起同步**；缺文件启动失败。无需改表。四组 `first` 为永久模板 ID 起点，每组连续五阶，勿重排或复用。模板自动进入 catalog，不要重复写入 items.yaml。调整模板后运行 `UPDATE_CATALOG=1 go test ./internal/game -run TestBundledCatalog` 更新 Godot 随包快照。旧版服务端会过滤新选项，出现新存档后不要直接回滚旧二进制。

`1138` 请求 `{action,gemId,slot,itemId,index}`：`combine` 仅需 gemId，跨堆消耗三个同模板；`socket` 追加至背包装备；`unsocket` 按从零开始的宝石序号拆卸、扣金币并原样返还。`1139` 返回 `{ok,msg}`，成功后 `1026` 同步 `unsocketGold`、装备 `gemSlots` 和有序可重复的 `exc` 标记 `gem:模板ID`。卓越与强化决定 0–3 孔；降级时保留超额宝石，暂停其加成，可拆卸。与 205 种子宝石的 `socket:N` 和 `1097/1098` 独立。

### G10 战盟捐献与等级部署

G46 部署：先备份 SQLite，随二进制同步 **`configs/guildshop.yaml`**、`configs/guilds.yaml` 与匹配的 `items.yaml`，缺商店配置启动失败。自动迁移 v28；旧盟累计经验、个人贡献作为初始可用额。技能按前置顺序配置，勿复用技能 ID 或物品模板 ID。激活消耗可用经验，不降低盟等级；消费不影响贡献排行。仓库是全盟共享的商店物资，不接收背包装备；备货和直接购买共用每日限额，领取另计，同一角色换盟不重置，上海时间零点刷新。购买与领取由邮件发放。

协议：1177 `{guildId,action:buy|stock|take|learn,id}`（物品模板 ID 或技能 ID），沿用 1096 结果、1095 战盟快照（新增 `supply.{funds,skills,offers}`、成员 `balance/bought/taken`）。

备份 SQLite 后随新二进制同步 `configs/guilds.yaml`。启动自动迁移至 v9，旧盟从 Lv.1 开始；旧配置缺少的捐献和等级参数使用默认值。捐献按上海时间零点重置次数，退盟清除个人贡献，不扣战盟经验。

### G9 竞技场部署

**G54 巅峰天梯部署**：备份 SQLite，随服务端同步 `configs/ladder.yaml` 和 `configs/arena.yaml`，启动自动追加 v31 `ladder` 表。缺 ladder 配置时仅保留原竞技场。沿用 1118 请求，1119 可选 `ladder` 对象的 division / peak 是 divisions 零基下标。仅挑战者结算，按上海时间完赛月份计入；晋级赛前停在门槛前 1 分，先胜两场晋级，先负两场扣一场败分。跨日超过宽限期后逐日扣分并取消晋级赛，最高段位保留。下月首次排行刷新按最高段位给所有参赛角色寄信，包括离线角色。奖励按结算时配置计算，调整门槛或奖励前先确认旧赛季已结清。

备份 SQLite 后随新二进制同步 `configs/arena.yaml`，保留 `devilsquare` 副本地图；启动自动追加 `arena`、`arena_payout` 表。缺配置不开竞技场。角色登录后进入候选池，按积分降序、角色 ID 升序排名。上海时间跨日后首次排行刷新（约每 5 分钟）按档位一次性发邮件，不补发停机期间错过的多天奖励。

`1118` 请求 `info` / `refresh` / `challenge`（`target`、`fee` 需匹配服务端报价）/ `leave`；`1119` 返回候选、战斗状态或结算。`1081` 增加 `arena` 榜。AOI 中 `kind=monster, tplId=-9` 是可选中的职业镜像。超时、认输或战斗中掉线判负，不走普通死亡掉落或 PK 惩罚。

## 运行

在 `server/` 目录：

```bash
go run ./cmd/server
```

读 `configs/server.yaml`（路径写死，工作目录必须是 `server/` 或带同样 `configs/` 的目录）。

- `GET /healthz` 返回正文 `ok`
- WebSocket 入口：`ws://<listen>/ws`

`SIGINT` / `SIGTERM` 会关闭会话并退出。

`server.yaml`：

| 字段 | 缺省 | 含义 |
| --- | --- | --- |
| `listen` | `127.0.0.1:18080` | HTTP / WebSocket 监听地址（仓库里的配置是 `0.0.0.0:18080`） |
| `wsPath` | `/ws` | WebSocket 路径 |
| `heartbeatTimeoutSec` | `60` | 多久收不到任何帧就断开 |
| `defaultMap` | `maps` 第一项 | 新角色、复活、离开副本回到的地图，不能是副本 |
| `maps` | — | `{id, path, name, minLevel, fee, instance, safe}`。`path` 是 Tiled JSON，相对工作目录；`minLevel`/`fee` 是传送门槛和路费；`instance: true` 是活动副本，不能直接传送；`safe` 是安全区矩形列表 `[x0, y0, x1, y1]`（含两端），区内不能 PK |
| `dbPath` | `data/mirserver.db` | SQLite 文件，相对工作目录；目录不存在会自动建。备份就是拷这个文件（连同同目录的 `-wal`/`-shm`，或先停服） |

启动顺序：加载 `maps` 里的每张图 → `configs/` 下的内容表（`monsters.yaml`、`spawns.yaml`、`items.yaml`、`skills.yaml`、`npcs.yaml`、`shops.yaml`、`quests.yaml`、`exp.yaml`）→ `configs/events.yaml` → 打开数据库并迁移表结构。任何一步失败都打 Error 并退出，不监听端口。正常启动的 Info 行是每张图一条 `map loaded`、`content loaded`、`store opened`、每张非副本图一条 `spawns ready`、`listening`。

地图由生成器写出，改地图改 `tools/mapgen`，不要手改 tmj：

```bash
go -C server run ./tools/mapgen     # 写 configs/maps/*.tmj，并校验出生点/NPC 可达、没有看不见的墙
bun client/tools/gen-map.ts         # 再生成 client/godot/assets/map_data.json
```

## 协议帧

传输是 WebSocket **二进制消息**，一条消息一帧，多字节整数均为**大端**：

```
 0                   4       6             10
 +-------------------+-------+-------------+------------------+
 | len uint32        | cmd   | seq uint32  | payload JSON     |
 | = 2+4+len(payload)| uint16|             | camelCase 对象   |
 +-------------------+-------+-------------+------------------+
```

- `len` 只计算 `cmd + seq + payload`，不含自己这 4 字节。
- 请求的回包（`*Result`、`1033`、`1056` 等）原样回传请求 seq；服务端推送（`1009`、`1011`、`1012`、`1014`、`1016`–`1020`、`1026`、`1050`、`1051`、`1054`、`1055`，以及复活时的 `1024`）seq 固定为 `0`。
- 单帧上限 1MB。读超时等于 `heartbeatTimeoutSec`。
- 客户端应每 15 秒发送一次心跳（cmd `0`，payload `{}`）。
- 未知 cmd：用 `cmd | 0x8000` 回包，payload 为 `{"ok":false,"msg":"unknown cmd"}`。

日志只记录用户名和结果，不记录密码明文。登录成功签发 32 字节随机数的 hex token，保存在进程内。用户名 3~16 个字符 `[A-Za-z0-9_]`；密码至少 6 个字符，不超过 bcrypt 的 72 字节。

## cmd 表

Go 定义在 `internal/proto/msg.go`，TypeScript 参考在 `client/net/src/proto.ts`；Godot 在 `client/godot/scripts/net/proto.gd`。

| cmd | 方向 | 名称 | payload |
| --- | --- | --- | --- |
| 0 | 双向 | Heartbeat | `{}` |
| 1001 | C2S | Register | `{"username","password","classId?"}` |
| 1002 | S2C | RegisterResult | `{"ok","msg","accountId"}` |
| 1003 | C2S | Login | `{"username","password"}` |
| 1004 | S2C | LoginResult | `{"ok","msg","token","accountId","class"}` |
| 1005 | C2S | EnterGame | `{"token"}` |
| 1006 | S2C | EnterGameResult | `{"ok","msg","entityId","name","x","y","mapId","class"}` |
| 1007 | C2S | Move | `{"path":[{"x","y"}, ...]}` |
| 1008 | S2C | MoveResult | `{"ok","msg"}` |
| 1009 | S2C | EntityMove | `{"entityId","path","speed"}` |
| 1011 | S2C | AOISpawn | `{"entities":[{"id","name","x","y","kind","tplId","hp","maxHp","class?","wings?","pk?"}]}`（`pk` 是玩家名字颜色：1 警告，2 杀人狂） |
| 1012 | S2C | AOIDespawn | `{"ids":[...]}` |
| 1013 | C2S | Chat | `{"channel":"world","text"}` |
| 1014 | S2C | Chat | `{"fromId","fromName","channel","text"}` |
| 1015 | C2S | Attack | `{"targetId","skillId"}` |
| 1016 | S2C | Damage | `{"attackerId","targetId","skillId","amount","targetHp","targetMaxHp","exc?"}` |
| 1017 | S2C | EntityDie | `{"entityId","killerId"}` |
| 1018 | S2C | ExpGain | 经验、等级、`leveledUp` 和全部属性 |
| 1019 | S2C | DropSpawn | `{"drops":[{"id","tplId","count","x","y","lvl?","exc?"}]}` |
| 1020 | S2C | DropDespawn | `{"ids":[...]}` |
| 1021 | C2S | PickUp | `{"dropId"}` |
| 1022 | S2C | PickUpResult | `{"ok","msg","dropId","tplId","count"}` |
| 1023 | C2S | UseItem | `{"tplId"}` |
| 1024 | S2C | AttrSync | 血蓝、等级、经验、攻防、四维、自由点数、战力 `power`（只用于展示，权重见 `internal/game/power.go`） |
| 1025 | S2C | AttackResult | `{"ok","msg"}` |
| 1026 | S2C | InventorySync | `{"gold","slots":[{"slot","tplId","count","lvl?","exc?","powerDelta?"}],"equip":[{"slot","tplId","lvl?","exc?"}]}` |
| 1027 | S2C | EquipResult | `{"ok","msg","slot","equipSlot"}` |
| 1028 | C2S | DiscardItem | `{"slot"}` |
| 1029 | S2C | DiscardResult | `{"ok","msg","slot"}` |
| 1030 | C2S | Equip | `{"slot"}` |
| 1031 | C2S | Unequip | `{"equipSlot"}` |
| 1032 | C2S | NpcTalk | `{"npcId"}` |
| 1033 | S2C | NpcDialog | `{"ok","msg","npcId","name","text":[],"hasShop","questIds":[],"kind?","teleports?":[{"mapId","name","minLevel","fee"}],"eventId?","hasVault?"}` |
| 1034 | C2S | ShopBuy | `{"npcId","tplId","count"}` |
| 1035 | S2C | ShopResult | `{"ok","msg","gold"}` |
| 1036 | C2S | ShopSell | `{"npcId","slot","count"}` |
| 1037 | C2S | QuestAccept | `{"questId"}` |
| 1038 | C2S | QuestComplete | `{"questId"}` |
| 1039 | S2C | QuestSync | `{"quests":[{"id","kills":[{"tplId","count"}],"done"}]}` |
| 1040 | S2C | QuestResult | `{"ok","msg","questId"}` |
| 1041 | S2C | SkillLevelUp | `{"skillId","level"}` |
| 1042 | S2C | SkillSync | `{"skills":[{"skillId","level"}]}` |
| 1043 | C2S | AddStatPoint | `{"stat"}`（`str` / `agi` / `vit` / `ene`） |
| 1044 | S2C | AddStatResult | `{"ok","msg","stat","str","agi","vit","ene","freePoints"}` |
| 1045 | C2S | Enhance | `{"itemSlot","jewelSlot"}` |
| 1046 | S2C | EnhanceResult | `{"ok","msg","itemSlot","success","level"}` |
| 1047 | C2S | ChaosCombine | `{"npcId","slots":[...]}` |
| 1048 | S2C | ChaosResult | `{"ok","msg","success","resultTplId","rate"}` |
| 1049 | C2S | Teleport | `{"mapId"}` |
| 1050 | S2C | MapChange | `{"mapId","x","y","entityId"}` |
| 1051 | S2C | SysNotice | `{"text","kind"}`（`event` / `drop` / `system`） |
| 1052 | C2S | EventEnter | `{"eventId","npcId"}` |
| 1053 | S2C | EventEnterResult | `{"ok","msg","eventId"}` |
| 1054 | S2C | EventState | `{"eventId","name","phase","text","endsAt","kills","need","score","rank","result?"}` |
| 1055 | S2C | EventSchedule | `{"events":[{"id","name","state","opensAt","startsAt","endsAt","minLevel"}]}` |
| 1056 | S2C | TeleportResult | `{"ok","msg","mapId","gold"}` |
| 1057 | C2S | PartyInvite | `{"targetId"}` |
| 1058 | S2C | PartyInvite | `{"fromId","fromName"}` |
| 1059 | C2S | PartyReply | `{"fromId","accept"}` |
| 1060 | C2S | PartyLeave | `{}` |
| 1061 | S2C | PartySync | `{"leaderId","members":[{"accountId","name","class","level","hp","maxHp","mapId"}]}`（`leaderId` 是账号 id；没有队员就是不在队伍里） |
| 1062 | S2C | PartyResult | `{"ok","msg"}` |
| 1063 | C2S | TradeRequest | `{"targetId"}` |
| 1064 | S2C | TradeRequest | `{"fromId","fromName"}` |
| 1065 | C2S | TradeReply | `{"fromId","accept"}` |
| 1066 | C2S | TradeOffer | `{"slots":[背包格...],"gold"}` |
| 1067 | C2S | TradeLock | `{}` |
| 1068 | C2S | TradeCancel | `{}` |
| 1069 | S2C | TradeState | `{"open","partnerId","partnerName","mine":{"items","gold","locked"},"theirs":{...}}` |
| 1070 | S2C | TradeResult | `{"ok","msg"}` |
| 1071 | C2S | PkMode | `{"on"}` |
| 1072 | S2C | PkState | `{"on","count","level"}` |
| 1073 | C2S | VaultOpen | `{"npcId"}` |
| 1074 | C2S | VaultPut | `{"npcId","slot"}`（背包格） |
| 1075 | C2S | VaultTake | `{"npcId","slot"}`（仓库格） |
| 1076 | S2C | VaultSync | `{"ok","msg","slots":[{"slot","tplId","count","lvl?","exc?","luck?"}],"gold","goldCap","capacity","maximum","expandStep","expandCost"}` |
| 1143 | C2S | Warehouse | `{"npcId","action":"deposit/withdraw/expand","amount?"}` 金币存取（正整数）或扩容，回复 1076 |

进图成功时先推 `1026`、`1039`、`1042`，再推 `1011`（视野内的其他实体，不含自己），最后推 `1055` 和 `1072`。新角色按账号职业创建（1 剑士、2 法师、3 妖精）；有存档就按存档进图。

## 地图、移动、AOI、聊天

六张图（`configs/maps/*.tmj`，tile 48×48，正交 Tiled JSON，三层：`collision`、`ground`、`props`；服务端只读 `collision`）：

| id | 名字 | 尺寸 | 说明 |
| --- | --- | --- | --- |
| `lorencia` | 勇者大陆 | 100×100 | 主城：城墙、城楼、东西南三座城门、广场喷泉；城外有河、桥、树林和低级怪 |
| `noria` | 仙踪林 | 80×80 | Lv10+，林地 |
| `devias` | 冰风谷 | 80×80 | Lv20+，雪原 |
| `dungeon` | 地下城 | 80×80 | Lv30+，岩洞走廊 |
| `bloodcastle` | 血色城堡 | 30×90 | 活动副本 |
| `devilsquare` | 恶魔广场 | 40×40 | 活动副本 |

坐标是 tile 整数，移动 8 方向、8 tile/秒，斜向一步按 √2 计时，A* 不切角。`1007` 的路径点 1~64 个、相邻 8 邻接、不越界不撞墙；起点可以是当前格、它的邻居，或正在走的路径上的下一格（连续摇杆不回退）；限速是令牌桶，突发多几步不拒。失败只回 `1008 {"ok":false}`，不广播。

AOI 格子边长 16 tile，九宫格可见。世界聊天跨所有地图：`channel` 必须是 `"world"`，1~140 个字符，每人每秒 1 条，超限直接丢。

实体 id 全服一个分配器，从 10000 起递增。**换图（传送、进出副本）后实体 id 会变**，以 `1050` 的 `entityId` 为准。

### 传送（1049）

在哪都能传（和奇迹的 `/move` 一样），传送 NPC 只是列出目的地（`1033` 的 `teleports`）。校验：活着、不在副本里、目标存在且不是副本、不是当前图、等级 ≥ `minLevel`、金币 ≥ `fee`。失败回 `1056 {"ok":false}`；成功扣路费、回 `1056`，再推 `1050`，随后像进图一样推 `1026`/`1039`/`1042`/`1055`/`1011`。

## 战斗

职业和四维（力量、敏捷、体力、智力）决定裸装属性，升级给自由点数，`1043` 加点；装备、强化、卓越和翅膀再往上加。公式在 `internal/game/combat.go`（`nakedStats`、`physicalDamage`、`magicDamage`）。技能在 `configs/skills.yaml`：剑士 101 烈火剑法、102 半月弯刀；法师 201 雷电术、202 冰咆哮、203 魔法盾；妖精 301 穿透箭、302 多重箭、303 治疗术；0 普攻全职业。`1016` 的 `amount` 为 0 表示治疗。

怪物在 `configs/monsters.yaml`（tpl 1–8 勇者大陆，9–13 仙踪林，14–18 冰风谷，19–23 地下城，24–28 血色城堡，29–32 恶魔广场），刷怪点在 `spawns.yaml`（每行带 `map`）。`boss: true` 掉卓越和宝石的概率更高；`static: true` 不走不打（城门、水晶）；`event: true` 只在活动里刷。

玩家死亡 3 秒后在本图出生点满血复活；在副本里死亡则送回 `defaultMap`。

## 装备：强化、卓越、翅膀、混沌合成

战力字段为兼容旧客户端的 JSON 增量。`1026` 的装备格 `powerDelta` 是本次同步时试穿后的战力差，无法穿戴时为 0。`1081` 等级榜的 `power` 使用在线快照或离线最后存档，不参与排序；旧档未保存战力时省略。

背包 40 格，装备位 `weapon`、`helmet`、`armor`、`pants`、`gloves`、`boots`、`shield`、`wings` 等（`internal/game/inventory.go`）。每件物品带强化等级 `lvl`（0–9）和卓越属性 `exc`，都在 `1026` 里。数值在 `internal/game/gear.go`。

- **掉落**：装备有概率带卓越属性（boss 更高），武器从 `excDmg`/`atkLvl`/`atkPct`/`hpKill`/`mpKill` 抽，防具从 `hpPct`/`mpPct`/`dmgRed`/`reflect`/`goldKill` 抽；怪物另有小概率掉祝福宝石（201）、灵魂宝石（202）、玛雅之石（203）。卓越掉落全服公告（`1051 kind=drop`）。
- **强化（1045）**：祝福宝石把 +0..+5 的装备必定 +1；灵魂宝石把 +6..+8 的装备 +1，成功率 50%，失败掉 1 级但不低于 +6；最高 +9。每级加固定攻防。
- **翅膀（401–403 一代 / 411–413 二代）**：加防御、按百分比增伤和吸收伤害；穿脱翅膀会重发 `1011`（AOI `wings` 为任意已装备 TplID），别人能看到。
- **混沌合成（1047）**：在混沌哥布林旁边，放 1 颗玛雅之石 + 1 件 +4 以上的装备（不能是翅膀）+ 任意祝福/灵魂宝石，花 5000 金币，成功率 `20 + 5×强化等级 + 5×祝福 + 4×灵魂`，上限 75%。成功得到本职业的翅膀并全服公告，失败材料全没。

## 定时活动（`configs/events.yaml`）

从服务器启动时刻起算，每 `everySec` 一轮：第 `offsetSec` 秒开门，入口开放 `openSec` 秒，然后进行 `durationSec` 秒。开门时全服公告，开出一份新的副本 `World`；状态变化时推 `1055`。玩家在勇者大陆找对应 NPC（大天使使者、卡隆），`1052` 进入（等级、开放时间、距离都校验），成功回 `1053` 再推 `1050`。活动里每秒左右推 `1054`。

- **血色城堡**：杀够 `kills` 只怪 → 城门解除无敌、打破城门 → 击败血色巫师长 → 打碎大天使水晶，成功发奖；时间到就失败。城门立着时第 50 行的门洞挡路。
- **恶魔广场**：限时刷怪，过半时出首领；按杀怪分数（首领 10 分）排名发奖。

活动结束后留一小段时间再把人送回 `defaultMap`，然后销毁副本。在副本里下线，存档写成 `defaultMap` 的出生点。

## 组队、交易、PK、仓库

- **组队**（`internal/game/party.go`）：队伍挂在 Realm 上、按账号 id 记，所以队员换图还在队里。视野里的玩家才能邀请，30 秒内同意有效，最多 5 人；任何队员都能拉人。下线就离队；队长走了下一个人当队长，只剩一人队伍解散。每张地图每秒把队员的等级、血、所在地图报上去，有变化就给全队推 `1061`。打怪的经验分给同一张图、离怪 10 格内的活着的队员：每多一人总经验 +10%，三个职业都在再 +20%，按等级比例分。
- **交易**（`trade.go`）：两人 3 格内、都活着、都不在交易中。报价是背包格子加金币，改报价会解开双方的确认；双方都确认时在本图协程里一次性换完：先核对报价里的物品还是原样、双方背包放得下，再换、推 `1026`、马上存档。走开、换图、死亡、下线都会取消。
- **PK**（`pk.go`）：打玩家要开 PK 模式（`1071`，不存档、换图后要重开），安全区（`safe`）、活动副本里不能打，队友不能打。被打的人 60 秒内可以不开 PK 还手（正当防卫）。杀死一个没有 PK 值、也不是在正当防卫的人 PK 值 +1：1 点名字变橙，2 点以上变红（杀人狂，全服公告）。在线每 10 分钟减 1 点。杀人狂死亡有 50% 掉一件背包或身上的东西（翅膀除外）在地上。PK 值存档。
- **仓库**（`vault.go`）：仅限 Lorencia 仓库管理员（NPC 2，44,62）对话范围内，逐次校验。整格存取、可叠加的会合并。初始 40 格，每次从背包扣 10 万金币增加 20 格，最多 120 格，仓库金币上限 20 亿。当前每账号只有一个角色存档，仓库独立按账号存储；每次变更与角色在同一事务提交。
- **G22 部署**：启动前同步 `configs/warehouse.yaml`（必需），停服备份 SQLite。首次启动自动迁移 v17，将旧 `player_data.vault` 转到 `warehouse` 表；回退旧程序需同时还原迁移前备份。

## 团队副本：周锁、匹配与成就

团队副本的最终三阶段首领由服务端在副本结算时确认。`raid_boss_lockouts` 按角色、`teamraid`、首领名称和周一周次保存，重试不会重复写入；因此同一周重打已清首领会被拒绝，但其他首领/下一周仍可进入。团队副本信息响应（1122）包含 `lockouts`，每项带首领名和剩余秒数。LFG 的 `queue`/`cancel`/`view` 仍使用 1202/1203；团队副本入队前也执行服务端锁定检查，匹配成功后进入既有队伍集结流程。清首领会递增角色的 `raid_boss` 成就计数，成就结算保持现有幂等奖励流程。

## 存档

角色在断线、升级、加点、以及每 5 分钟写一次存档（账号、名字、职业、等级、经验、四维、血蓝、金币、坐标、地图、背包和装备（含强化和卓越）、技能、任务）。`SIGINT`/`SIGTERM` 时先断开所有会话，再让每张地图把在线角色写一遍，最后关库，所以停服重启不丢进度。读档时清洗物品：叠加数量和强化等级夹到合法范围，这件物品不能带的卓越属性去掉。读档失败（不是“还没有角色”）拒绝进图。

SQLite 表：`accounts`（用户名、bcrypt 哈希、职业）和 `player_data`（一个角色一份 JSON 文档）。表结构变更写进 `internal/store/sqlite.go` 的 `migrations`，按 `PRAGMA user_version` 顺序执行；比服务端新的库拒绝打开。

## 部署

测试服用用户级 systemd（`deploy/mirserver.service`，不需要 sudo，要开 linger），程序和配置放在远端 `~/mirserver`，存档在 `~/mirserver/data`。

```bash
server/deploy/deploy.sh   # 环境变量可改 DEPLOY_HOST / DEPLOY_PORT / DEPLOY_USER / DEPLOY_DIR / DEPLOY_HEALTH
```

它交叉编译 linux/amd64（纯 Go，不需要 cgo），把新二进制和整套 `configs/` 传到暂存位置，再 `systemctl --user stop`（SIGTERM，在线角色先存档）、把旧的二进制/configs/data 打包备份成 `~/mirserver-backup-<时间>.tgz`、换上新文件、启动，最后从本机请求 `http://<host>:18080/healthz`。`data/` 不会被覆盖。

注意：这个脚本只在测试服上跑通过「编译 + 上传暂存」那一段（上传二进制时手动取消了），停服/备份/替换/启动那一段还没在真机上跑过；第一次用时盯着它的输出。

## 测试

```bash
go test -race ./...
```

- `internal/proto`：帧 round-trip，和 TypeScript 客户端共用的十六进制向量。
- `internal/conf`：配置缺省、`maps` / `defaultMap` 校验。
- `internal/game`：伤害公式、技能、怪物 AI 和刷怪、背包/装备、强化/混沌/卓越（`gear_test.go`，用固定随机源）、多地图和传送（`realm_test.go`）、活动时间窗和脚本（`events_test.go`）、NPC/商店/任务、组队分经验/交易/PK/仓库（`social_test.go`）。
- `internal/store`：内存库和 SQLite 行为一致（建号、重名、读写角色文档、覆盖保存），SQLite 关了再开数据还在，比服务端新的库拒绝打开；`raid_test.go` 覆盖独立首领、重复清除幂等和周重置。
- `internal/net`：起真实服务、用 WebSocket 走完整流程：注册登录心跳、两人同屏移动聊天、战斗掉落拾取、传送换图（`realm_test.go`）、进出血色城堡（`event_test.go`）、在线时停服再起同一个 SQLite 文件，账号能登、人还在原地（`persist_test.go`）。
