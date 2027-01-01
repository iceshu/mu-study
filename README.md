# study-with-MU

一个学习性质的 MU-like 手机 MMORPG 复刻练习项目：**Godot 4** 客户端 + **Go** 服务端，
WebSocket + 自研二进制帧协议，服务端权威模拟。

> 本项目为个人学习作品，与 Webzen 及《奇迹 MU》官方无任何关联，
> 不用于商业用途。游戏内名称、地图与美术为学习复刻/致敬性质。

## 功能清单

### 角色与成长

- [x] 四职业（剑士 / 法师 / 妖精 / 魔剑士）、注册选角立绘、加点与属性面板
- [x] 多角色（每账号 4 个角色槽、删角冷静期、退出到选角）
- [x] 20 章主线剧情《暮钟之誓》、区域任务链、任务日志与追踪寻路
- [x] 新手引导（Lv.1–30 六目标）、七日目标、回归礼包
- [x] G190 新手留存：菜单 → 新手引导 → 初行手册查看初装与移动补给、南门蜘蛛寻路和换装指引；师徒堂可匹配在线师父，仅预填名字，需手动邀请和对方同意。回归礼包显示当日领取状态并可直达日常。验收 `tests/newcomer_verify.gd`。
- [x] 转生（最多十转、永久加成与专属称号）
- [x] 战力评分、成就系统（40 项）与称号佩戴、收集图鉴与装备图鉴升星
- [x] 名人堂周冠军、等级 / 战力 / 竞技场 / 万魔塔 / 战盟排行榜
- [x] G198 排行榜：区分等级、万魔塔、竞技总积分和月赛净积分；本人名次固定在榜底。周冠军称号、金币与周结算倒计时独立显示；竞技赛季可预览前三奖励、查看超越第三名所需积分和换季倒计时。验收 `tests/rank_ui_verify.gd`、`tests/hall_verify.gd`。
- [x] G201 竞技场赛季可玩性：挑战面板明确今日已用 / 剩余免费次数、付费挑战、匹配战力档位与分档奖励预览；服务端同步每日额度和奖励层级。验收 `tests/arena_verify.gd`、`tests/arenaseason_verify.gd`。
- [x] G208 战盟：日常清单区分首次参与和次数用满，捐献前比较各档扣后金币或缺口、贡献与升级门槛；成员页展示今日参与人数及每人捐献、远征、战图、赴宴次数。验收 `tests/guild_daily_verify.gd`、`tests/guild_ui_verify.gd`。
- [x] G205 转生可玩性：角色属性 → 转生，对照本次前后累计转生点与永久加成，逐项核对等级、金币及祝福宝石缺口或扣后余额。确认前说明重置范围，成功后在角色属性点 +1 逐点分配。验收 `tests/rebirth_verify.gd`。
- [x] G206 师徒堂：点选徒弟查看个人修行任务、距下一档所差等级、双方邮件奖励与师父额外师徒值；显示在线人数、离线修行及同图组队提示。验收 `tests/mentor_verify.gd`。
- [x] G204 套装可玩性：角色面板显示各套装完成度、缺失部件与获取来源，并预览 2 / 4 / 6 件套装加成；翅膀与宝石玩法保持独立。验收 `tests/set_verify.gd`。

### 战斗与副本

- [x] 服务端权威战斗、技能学习与轮转、飘字 / 连击 / 暴击 / 卓越反馈
- [x] 16 张地图、传送门、自动寻路、智能挂机（索敌 / 技能轮转 / 低血撤退）
- [x] 血色城堡、恶魔广场、组队副本（集结确认、波次 + Boss、扫荡）
- [x] 万魔塔（100 层、每 5 层 Boss、扫荡、排行榜）
- [x] G203 宝石镶嵌：背包 → 宝石，按装备类型和宝石阶数推荐空孔用石，合计本件已激活宝石属性。预览同种同阶全部三合一的产量与余数，点击仍只合成一颗。验收 `tests/gem_verify.gd`。
- [x] G200 万魔塔与无尽试炼：预览迎战层、下个十层首通加奖与祝福宝石概率；每日扫荡显示预计收益、解锁与刷新条件。通关后可比较下一层和重进费用，无尽试炼显示破纪录目标、单波收益与免费重试起点。验收 `tests/tower_verify.gd`、`tests/trial_verify.gd`。
- [x] 世界 Boss 争夺（伤害榜、最后一击、战盟冠军）、Boss 刷新表
- [x] 竞技场异步 PVP（AI 镜像、积分天梯、每日奖励）
- [x] 巅峰天梯（青铜到王者六段位、晋级赛、休战衰减、月度赛季奖励）
- [x] 精灵竞技（精灵镜像对战、天梯、战报回放）
- [x] 限时活动（双倍经验 / 掉落、Boss Rush、黄金哥布林）

### 装备与经济

- [x] 强化、卓越词条、卓越洗练、装备传承、翅膀与二代翅膀合成
- [x] G202 装备成长 → 翅膀合成：对照一代与二代基础防御、增伤和吸收，百分比差值按百分点显示；实时统计背包材料与金币缺口，提示卸装、掉落来源、失败消耗与保底。验收 `tests/advance_verify.gd`、`tests/wings_verify.gd`。
- [x] 宝石镶嵌（打孔、镶嵌、合成升阶、拆卸）、套装效果、装备染色
- [x] 背包扩容 / 丢弃、一键回收、账号仓库（扩容、金币存取）
- [x] 交易行（一口价、拍卖竞价、关注列表、邮件结算）
- [x] G218 拍卖：拍卖、我的竞价、关注可按即将结束优先跨页排序。出价前显示最低价、托管或买断实付、余额及缺口；领先者买断仅补差额，若已被超越则拒绝超出预览金额的扣款。被超越时在线提示拍品及退至邮箱的金币。验收 `tests/auction_verify.gd`。
- [x] 邮件系统（金币 / 物品附件）、商店、NPC 对话与头像
- [x] G199 NPC 商店：本次在线最近 12 组出售（含批量白装）可在任意商店按原售出价整组回购，离线清空。对照店价与售出单价；药水优先展示库存较少的一种，可选 10 / 50 瓶或按金币、背包容量补至 50 瓶。1026 下发 buybacks，1034 负 tplId 指回购编号，先更新服务端。验收 `tests/shop_verify.gd`。
- [x] 锻造打造（矿石 / 药草 / 鱼获配方、品质暴击、锻造等级）
- [x] G194 日常 → 锻造：配方书显示库存可做次数，调整数量可查材料来源、总需和缺口。每批最多 10 次（即食料理限 1 次），逐次等服务器确认；失败消耗材料，拒绝则停止，点停止或关闭不会撤销已发出的请求。矿点显示距离、矿镐与体力限制，靠近可采时亮环提示。验收 `tests/craft_verify.gd`、`tests/mining_verify.gd`。
- [x] G215 挖矿打磨：矿脉耗尽时保留世界标记并显示倒计时，区分可采/不可用状态；精炼行显示原料用途、总需、产出与缺口，支持按库存和背包容量预览并提交最多 10 次的批量精炼，旧单次请求保持兼容。验收 `tests/mining_verify.gd`。

### 社交与战盟
- [x] G191 团本与盟战：队伍 → 团队副本查看报名人数、出发缺口与每人邮件奖励；战盟 → 攻城战核对身份、入围资格与入场时间，封榜和结束倒计时按服务端时间显示。战盟 → 远征可预览各档贡献奖励、已寄状态及差额。
- [x] G188 队伍 → 招募：普通组队副本、团队副本分别匹配，按等级达标或队长相差 10 级内筛选。同图集结显示职业图标、就绪人数和 60 秒倒计时。普通通关每人一份，团本每周个人邮件，夫妻共享亲密度。团灭或超时后点「一键重组」，队长重新发起原模式集结，队员查看集结，出发仍需确认费用。同步 `server/configs/lfg.yaml`。

- [x] 组队、好友（添加 / 屏蔽 / 亲密度）、私聊、世界 / 队伍 / 战盟频道
- [x] 表情轮盘、快捷喊话、聊天屏蔽词、小喇叭与 GM 公告
- [x] 战盟（捐献、等级、经验加成）、战盟商店、战盟技能、共享仓库
- [x] 战盟战（夺旗计分）、攻城战（竞标资格、双门水晶、城主税收加成）
- [x] 师徒系统、结婚系统（求婚、夫妻传送、周年奖励）
- [x] G207 好友 → 姻缘：同图邀请伴侣组队，每分钟亲密度 +1，夫妻副本每周通关 +50。婚后每增加 10 点亲密度，双方各可领取 5000 金币，一次领完已达成的档位，余数保留。旧婚约按超过结婚门槛的部分计。同心传送显示目的地、冷却和不可用原因，可刷新。验收 `tests/marriage_verify.gd`。
- [x] 红包（战盟 / 世界、拼手气）、时装衣柜（染色 / 光环 / 收藏加成）

### 生活玩法

- [x] 钓鱼（抛竿收竿小游戏、鱼种纪录、烹饪 buff、排行）
- [x] 挖矿（9 个矿点、三级矿脉、体力、挖矿等级、精炼宝石）
- [x] 家园种植（种子、浇水、收获、拜访好友偷菜）
- [x] 坐骑（召唤、进阶星级、野生坐骑捕捉、马厩收藏）
- [x] 坐骑竞速（环线计时、金银铜奖励、最佳成绩幽灵）
- [x] 精灵陪伴（四种精灵、喂养升级、三阶进化、孵化）
- [x] 藏宝图寻宝、押镖护送、周赛中心（钓鱼 / 挖矿 / 竞速 / 精灵四榜）

### 日常与系统

- [x] 日常活跃与宝箱、七日签到、赛季通行证（金币解锁精英轨）
- [x] 离线收益、一键日常领取、扫荡一键
- [x] 黑金 UI 全套（HUD、面板、登录、名牌、加载图 16 张地图全齐）
- [x] 手机 / Web / 桌面三端、触屏摇杆、技能圈、844×390 横屏适配
- [x] 压测机器人客户端（tools/bot）、服务端 SQLite 存档与自动迁移

## 截图

| 登录 | 万魔塔 |
|---|---|
| ![登录](docs/screenshots/login.png) | ![万魔塔](docs/screenshots/tower.png) |
| 交易行 | Boss 刷新表 |
| ![交易行](docs/screenshots/market.png) | ![Boss 刷新表](docs/screenshots/boss.png) |

## Todolist

### 已完成

- [x] G157 深色石纹面板：角色、背包、技能、NPC 对话及共用窗口采用半透明石纹、金属金边、银龙角饰和暗红标题栏。修复技能标题不显示及 NPC 长名截断，保留现有 HUD 与各玩法入口。

- [x] 视觉统一 V1–V37（场景光照、HUD / 面板黑金化、登录选角、NPC / Boss 头像、包体瘦身）
- [x] G1 一键回收、G2 离线收益、G3 挂机质量、G4 日常签到、G5 战力评分、G6 Boss 刷新表
- [x] G7 万魔塔、G8 交易行、G9 竞技场 PVP、G10 战盟捐献和等级
- [x] G11 组队副本、G12 成就称号、G13 坐骑、G14 精灵陪伴、G15 转生
- [x] G16 战盟战、G17 师徒、G18 宝石镶嵌、G19 好友私聊、G20 套装
- [x] G21 限时活动、G22 账号仓库、G23 多角色、G24 结婚、G25 七日目标
- [x] G26 喇叭公告、G27 赛季通行证、G28 装备洗练、G29 拍卖竞价、G30 世界 Boss 争夺
- [x] G31 扫荡一键、G32 坐骑进阶与翅膀合成、G33 家园种植、G34 收集图鉴、G35 名人堂
- [x] G36 红包、G37 藏宝图寻宝、G38 押镖护送、G39 回归礼包与新手引导、G40 精灵进化孵化
- [x] G41 装备传承、G42 坐骑捕捉驯服、G43 钓鱼、G44 挖矿、G45 锻造打造
- [x] G46 战盟商店技能、G47 时装衣柜、G48 表情快捷语、G49 精灵竞技、G50 坐骑竞速
- [x] G51 周赛中心、G52 主线剧情、G53 攻城战、G54 巅峰天梯、G55 装备图鉴升星、G56 悬赏任务板
- [x] G57 怪物入侵：勇者大陆南门分波防守、全服贡献进度、个人分档邮件奖励
- [x] G58 秘境钥匙：野外掉落、单人限时词缀挑战、通关奖励与本周最高层
- [x] G59 转职进阶：职业试炼、永久属性加成、职业称号与名牌徽章
- [x] G60 佣兵伙伴：三档招募、跟随协击、日薪、忠诚度、升级、解雇与复活
- [x] G61 每日答题：世界知识五题、速答与连对加分、金币经验、每周前五榜
- [x] G62 强化保底：单件装备累计失败、必成进度与可选幸运符
- [x] G63 战盟远征：全盟周首领、三阶段、个人贡献邮件与击破资金
- [x] G64 元素克制：主手武器附魔、怪物弱点表与克制飘字染色
- [x] G65 装备分解：跨页批量选择、蓝装保护、装备精华商店
- [x] G66 技能符文：攻击技能独立四槽、打怪掉落、精华兑换、镶嵌与卸下、四件套
- [x] G67 副本周词缀：万魔塔、组队副本、秘境共享每周挑战和通关加成
- [x] G68 组队招募大厅：按活动与最低等级招募、自动匹配、超时撤销与组队邀请
- [x] G69 荣誉商店：竞技场、战盟战与攻城战获取荣誉，累计军衔与每周限兑
- [x] G70 每日首胜连胜：竞技场与组队副本共享首胜、连胜奖励及历史连胜榜
- [x] G71 技能连招：连续命中、分档增伤、连击倒计时及角色最佳纪录
- [x] G72 挂机收益报告：停止时弹窗，设置 → 挂机可翻阅角色历史
- [x] G73 装备评分对比：单件评分、同部位升降箭头、背包评分排序与一键最优
- [x] G74 Boss 刷新订阅：刷新表逐项订阅，提前 5 分钟在线私推、离线邮件
- [x] G75 坐骑皮肤：金币收藏染色、全坐骑通用装扮、附近玩家同步与常驻防御
- [x] G76 邮件：一键领取、背包不足部分领取、删除已读、过期清理、未读徽标
- [x] G77 快速旅行：地图 → 世界地图 · 旅行，到访解锁、金币传送、跨图与重登保留冷却
- [x] G196 成就殿堂：「即将达成」跨分类按完成比例排列未解锁成就，不含商店兑换。「一键领取」立即结算全类达标奖励并补领暂存宝石；保留自动发奖，背包满时剩余宝石继续暂存。成就与称号墙均可本地预览未收藏称号，不改变佩戴。1123 新增 `claim_all`，复用 1124，先更新服务端。验收 `tests/achievement_verify.gd`。
- [x] G195 世界地图：按准入等级查看到访解锁进度、推荐练级区间和适合自己的区域。王冠标记首领刷新状态，旗帜标记限时活动地点（仅实际开场地点显示进行中）。首次可找勇者大陆传送使者 (53,63)；快速旅行显示费用、共享冷却及不可用原因。验收 `tests/travel_verify.gd`。
- [x] G89 竞速赛季：坐骑 → 竞速 → 竞速赛季。每角色按北京时间自然月累计，金、银、铜牌分别加 10、6、3 分。达到 60、180、360 分可获 3 万、8 万、16 万金币。次月仅按最高达成档寄一封奖励邮件，未完赛不计分，周赛和单场奖励不变。
- [x] G90 宠物收藏：精灵 → 宠物收藏。塔外首领有 25% 概率掉落宠物蛋（上限 99），消耗一枚自选四种宠物之一孵化。每只初始防御 +2，每升 3 级再 +1；喂养消耗当前等级 × 800 金币，最高 10 级。所有已收藏宠物叠加防御，同时可选一只在本人画面跟随，不占精灵位。
- [x] G118 师徒商店：师徒堂 → 师徒商店。徒弟首次结算 50 / 80 / 100 级奖励时，师父额外获得 50 / 100 / 150 师徒值。原升级、活跃度积分保留。花 50 / 80 / 120 点可分别兑换一颗祝福、灵魂、生命宝石，确认后邮件领取，出师后余额仍可用。
- [x] G125 万魔塔赛季：万魔塔 → 赛季榜。按北京时间自然月记录角色实战通关最高层，扫荡不计，同层按角色 ID 升序。跨月后前三名通过邮件获得 10 万 / 6 万 / 3 万金币，永久纪录不重置。
- [x] G130 锻造赛季：日常 → 锻造 → 赛季榜。北京时间自然月内每次消耗材料的打造计 1 次（含失败，暴击不翻倍），同分按角色 ID 升序。前三名邮件奖励 10 万 / 6 万 / 3 万金币。
- [x] G142 答题赛季：日常 → 答题 → 赛季榜。按北京时间自然月累计答对所得积分（含速答、连对加分），无需领奖，独立于周榜。同分按角色 ID 升序，前三名邮件奖励 10 万 / 6 万 / 3 万金币。
- [x] G156 死亡沙漠（Tarkan）：勇者大陆传送使者 (53,63) → Lv120、7000 金币，抵达西侧安全区 (12,32)。沙海传送使者 (12,35) 提供毒蝶、狼群两段支线（Lv120 / 124）和免费返城；到访后解锁快速旅行。沿石道向东穿过遗迹，9 组共 25 只 Lv120–129 怪物，每 20–25 秒刷新。部署同步 `server/configs/` 下的 `server.yaml`、`npcs.yaml`、`spawns.yaml`、`quests.yaml` 和 `maps/tarkan.tmj`，并更新客户端。
- [x] G155 亚特兰蒂斯（Atlans）：勇者大陆传送使者 (53,63) → Lv100、5000 金币，抵达安全区 (32,10)。深海传送使者 (35,10) 提供两段支线和免费返城；到访后解锁快速旅行。浅滩至海沟有 9 组共 25 只 Lv100–107 怪物，沿用安宁池图鉴与刷新规则。部署同步 `server/configs/` 下的 `server.yaml`、`npcs.yaml`、`spawns.yaml`、`quests.yaml` 和 `maps/atlans.tmj`，并更新客户端。
- [x] G154 托管赛季：日常 → 副本扫荡 → 离线托管 → 赛季榜。按北京时间登录结算所在月累计成功项目，每项计 1，跳过不计。同分角色 ID 小者优先，次月前三名邮件发放 10 万 / 6 万 / 3 万金币。部署同步 [trustseason.yaml](server/deploy/trustseason.md)。
- [x] G152 远征赛季：精灵 → 远征 → 赛季榜。按北京时间自然月累计个人成功领取远征战利品的次数，所有路线每趟计一次，跨月按领取时间算。同次数按角色 ID 升序，前三名邮件奖励 10 万 / 6 万 / 3 万金币。
- [x] G151 盟战赛季：战盟 → 攻城战 → 罗兰盟战 → 赛季榜。每日盟战模式下，按北京时间自然月累计个人击杀敌盟勇者次数，不计攻城战、夺旗或占领积分。同次数按角色 ID 升序，前三名邮件奖励 10 万 / 6 万 / 3 万金币。
- [x] G150 攻城赛季：战盟 → 攻城战 → 赛季榜。按北京时间自然月累计个人在攻城战中击杀敌盟勇者的次数，不计普通战盟战、夺旗或占领积分。同次数按角色 ID 升序，前三名邮件奖励 10 万 / 6 万 / 3 万金币。
- [x] G149 团本赛季：队伍 → 副本 → 团队副本 → 赛季榜。按北京时间通关所在自然月累计每位留队角色的通关次数（含断线席位），每周最多一次，跨月不重置周锁。同次数按角色 ID 升序，前三名邮件奖励 10 万 / 6 万 / 3 万金币。
- [x] G148 红包赛季：聊天 → 发红包 → 赛季榜。按北京时间自然月累计世界与战盟红包成功发出的金币，领取不计、到期退款不扣减。同额按角色 ID 升序，前三名邮件奖励 10 万 / 6 万 / 3 万金币。
- [x] G147 留言赛季：世界留言墙 → 赛季榜。按北京时间点赞所在自然月累计作者收到的有效赞，留言滚出最近 50 条后积分保留。同赞按角色 ID 升序，零赞不上榜，前三名邮件奖励 10 万 / 6 万 / 3 万金币。
- [x] G146 时装赛季：成就 → 时装衣柜 → 每周时装秀 → 赛季榜。按北京时间投票所在自然月累计收到的有效票数，跨月周赛分月计票。同票按角色 ID 升序，零票不上榜，前三名邮件奖励 10 万 / 6 万 / 3 万金币，周赛独立结算。
- [x] G145 神兽赛季：精灵 → 神兽 → 赛季榜。按北京时间自然月累计神兽竞技挑战胜场，战败不扣胜场，不计守方和精灵竞技。同胜场按角色 ID 升序，前三名邮件奖励 10 万 / 6 万 / 3 万金币。
- [x] G144 精灵赛季：精灵 → 竞技 → 赛季榜。按北京时间自然月累计镜像挑战胜场，战败不扣胜场，神兽竞技不计。独立于天梯积分与周榜，同胜场按角色 ID 升序，前三名邮件奖励 10 万 / 6 万 / 3 万金币。
- [x] G143 骰子赛季：日常 → 骰子 → 赛季榜。按北京时间自然月累计胜场，不论押注或连胜，每胜一局计一场，平负不计。同胜场按角色 ID 升序，前三名邮件奖励 10 万 / 6 万 / 3 万金币。
- [x] G141 转盘赛季：日常 → 转盘 → 赛季榜。按北京时间自然月累计成功转盘次数（免费和金币转盘均计），同次数按角色 ID 升序，前三名邮件奖励 10 万 / 6 万 / 3 万金币。
- [x] G140 秘境赛季：万魔塔 → 秘境钥匙 → 赛季榜。按北京时间自然月记录最高通关层数，按最后一只魔物击杀时间归月，与周纪录独立。同层按角色 ID 升序，前三名邮件奖励 10 万 / 6 万 / 3 万金币。
- [x] G139 试炼赛季：万魔塔 → 无尽试炼 → 赛季榜。按北京时间自然月记录最高完整通关波数，按清场时间归月，不受每波奖励倍率上限影响。同波按角色 ID 升序，前三名邮件奖励 10 万 / 6 万 / 3 万金币。
- [x] G138 金库赛季：日常 → 金库 → 赛季榜。按北京时间自然月统计完成三关的次数，青铜、秘银、黄金宝箱均计 1 次，按通关时间归月。同次数按角色 ID 升序，前三名邮件奖励 10 万 / 6 万 / 3 万金币。
- [x] G137 切磋赛季：日常 → 切磋。北京时间自然月按切磋胜场排名，免费和押金局每胜均计 1 场，以应战结算时间为准。同胜场按角色 ID 升序，前三名邮件奖励 10 万 / 6 万 / 3 万金币。
- [x] G136 交易赛季：交易行 → 赛季榜。北京时间自然月按卖家税前成交金币总额排名，一口价、拍卖买断和到期成交按实际结算月计入，摆摊、撤单和未成交出价不计。同额按角色 ID 升序，前三名邮件奖励 10 万 / 6 万 / 3 万金币。
- [x] G135 商队赛季：日常 → 商队 → 赛季榜。北京时间自然月按售出时的净利润排名，同种货物先进先出，盈亏相抵，不扣传送费。仅正利润上榜，同分按角色 ID 升序，前三名邮件奖励 10 万 / 6 万 / 3 万金币。
- [x] G134 悬赏赛季：日常 → 悬赏 → 赛季榜。北京时间自然月内每单成功领奖计 1 次，接取、达标未领和重复领奖不计，品质与声望不加权。同分按角色 ID 升序，前三名邮件奖励 10 万 / 6 万 / 3 万金币。
- [x] G133 寻宝赛季：日常 → 寻宝。北京时间自然月内每次成功挖宝计 1 次，高级藏宝图每段单独计次，开图、失败和伏击不额外计次。同分按角色 ID 升序，前三名邮件奖励 10 万 / 6 万 / 3 万金币。
- [x] G132 押镖赛季：勇者酒馆 → 押镖 → 赛季榜。北京时间自然月内镖主成功送达并领取奖励计 1 次，品质和耐久不影响次数，协护不计。同分按角色 ID 升序，前三名邮件奖励 10 万 / 6 万 / 3 万金币。
- [x] G131 种植赛季：日常 → 家园种植 → 赛季榜。北京时间自然月内每成功收获一块自家成熟作物计 1 次，不看产量，偷摘和帮浇不计。同分按角色 ID 升序，前三名邮件奖励 10 万 / 6 万 / 3 万金币。
- [x] G129 挖矿赛季：日常 → 挖矿 → 赛季榜。按北京时间自然月累计实际采集产量（含晶核），精炼不扣分，同产量按角色 ID 升序。前三名邮件奖励 10 万 / 6 万 / 3 万金币，独立于周赛。
- [x] G128 钓鱼赛季：日常 → 钓鱼 → 赛季榜。按北京时间自然月记录成功收竿的单尾最大克重，同重按角色 ID 升序。每月前三名邮件奖励 10 万 / 6 万 / 3 万金币，独立于鱼王榜、钓鱼大赛和周赛。
- [x] G127 战盟赛季：战盟 → 赛季。按北京时间自然月累计全盟捐献贡献，同分按战盟 ID 升序。前三盟的盟主分别获 10 万 / 6 万 / 3 万金币，其他成员每人获 5 万 / 3 万 / 1.5 万金币，邮件发放。
- [x] G126 竞技赛季：竞技场 → 赛季榜。按北京时间自然月累计主动挑战的实际积分增减，防守不计，净积分大于 0 上榜，同分按角色 ID 升序。月末前三名邮件奖励 10 万 / 6 万 / 3 万金币，独立于常驻积分、每日排名和巅峰天梯。
- [x] G124 副本竞速：组队副本 → 副本竞速。普通组队副本从第一波开始到最后一波通关，按通关时间归周。保留席位的队员各记一次，主动退出、失败、团队及夫妻副本不计。每角色只取最快成绩，同毫秒按角色 ID 升序。北京时间周一零点结算，前三名邮件发放 6 万 / 4 万 / 2 万金币。
- [x] G123 首领竞速：Boss 刷新表 → 首领竞速。单人从满血击杀地下城骷髅王，从首次伤害计至击杀，按击杀时间归周。每个角色只取最快成绩，同毫秒按角色 ID 升序。北京时间周一零点重置，前三名分别邮件发放 5 万 / 3 万 / 1.5 万金币。
- [x] G122 月度签到：日常 → 月度签到。七日签到（含扫荡代签）每次累计一天，断签不清零。自然月累计 7 / 14 / 21 / 28 天分别可领 1 万 / 2 万 / 3 万 / 5 万金币，直接到账，每档限领一次。北京时间每月 1 日零点重置，未领不补发。
- [x] G121 周常宴席：日常 → 宴席。领取日常任务（含扫荡、托管）累计本周活跃，达到 100 / 300 / 500 点可各领取一次 1 万 / 3 万 / 6 万金币邮件。北京时间周一零点重置，未领档位不补发。
- [x] G120 组队篝火：队伍 → 篝火。同图 5 格内至少两名存活队员静止休息，每人每 30 秒自动获得 60 经验，个人每日上限 3600，上海时间零点重置。移动、战斗、阵亡或失去附近队友都会中断计时。关闭面板不影响收益。
- [x] G119 夫妻副本：好友 → 姻缘 → 夫妻副本。与伴侣单独组队，同图确认后挑战同心试炼。240 秒内击败守卫和哥布林王，双方在线通关后共享亲密度 +50。每个角色每周一次，周一 00:00（上海时间）重置；失败或退出不扣次数。
- [x] G117 好友农场互助：日常 → 家园种植 → 好友。点击生长中的作物帮浇，每株限一次，独立于主人浇水。每天可帮 8 次，每次缩短原生长期 15% 并获得 2 友情点，6 点兑换 5 药草。
- [x] G116 战盟宴会：战盟 → 宴会。盟主每天免费开宴一次，盟主和成员各自入席，获 5000 金币邮件及当日个人经验 +10%。北京时间零点重置，退盟失去加成，换盟不能重复领取。

- [x] G221 主线《暮钟之誓》：上章回顾可随时返回当前对话；「仅跳过对话」不改变目标进度，跳过后可重读。领奖前预告下章地点与目标，终章领奖后可回顾终章。1183 新增可选 `previous`、`next`，无需迁表。验收 `tests/story_verify.gd`。
- [x] G222 悬赏任务板：入门收集、进阶精英、困难首领，分别显示品质、金币与单笔领奖后的预计声望。1186 未接行新增可选 `next`，可预览换入目标和奖励，确认才消耗 1 次刷新；已接进度保留，接满或次数用完不可刷新。验收 `tests/bounty_verify.gd`。
- [x] G219 摆摊经营：按同款在售最低或最近成交单价一键填入整组价格，可修改再确认。下线后倒计时不停，成交金币及到期退货查收邮件。「成交记录」保存更新后本角色最近 20 笔摆摊收入（含离线），按成交时税额统计，非待领余额。SQLite 自动新增 `stall_sales`，1116 `scope:stall, action:stallSales`。验收 `tests/stall_verify.gd`。
- [x] G115 玩家摆摊：交易行 → 摆摊。点摊主查看该摊全部商品；在「摆摊上架」整组定价，「我的摊位」可下架。每角色独立限 6 组，24 / 48 小时，离线继续营业。免上架费，成交扣 5% 税，货款和到期物品寄至邮箱，买家背包满时也走邮件。
- [x] G113 黑市：交易行 → 黑市。北京时间每天 0 点随机上架三种不同宝石，按物品原价六至八折出售，每角色每种每日限购 3 颗。刷新只更新报价与库存，不重新抽取。
- [x] G114 价格监控：交易行 → 价格监控。按物品模板查看最近 20 笔成交单价（含拍卖，整组价格除以数量向上取整，不区分强化属性）。每角色可监控 5 种物品；他人新上一口价商品单价不高于上限时寄信，同种物品间隔 30 分钟。
- [x] G112 猎人公会：每日 → 悬赏任务板 → 猎人公会。自动累计每周精英击杀（冰风谷雪人王，首领不计），2 / 5 / 10 只各可领一次猎印和声望。与悬赏共享见习、白银、黄金、传奇四阶，每 100 声望晋升。猎印可按阶兑换祝福、灵魂、生命宝石。北京时间周一 0 点重置追猎、未领奖励和限购，猎印与声望保留，跨周请刷新。
- [x] G111 神兽竞技：精灵陪伴 → 神兽。装备坐骑（含驯服坐骑）并让宠物跟随即可入榜，无需骑乘或激活精灵。每日 5 次挑战附近排名的离线镜像；冲锋、追击、合击三轮总伤害高者胜，平局守方胜。仅挑战者结算，胜 +24 分 / 2000 金币，败 −8 分（最低 0）/ 400 金币。北京时间零点重置次数，积分长期保留。完整队伍每 5 分钟更新排名，同分按角色 ID 升序；暂无对手时请等待刷新。
- [x] G110 战盟远征地图：战盟 → 战图。各盟独立，每角色每日可占领 2 次。占领星沙渡后分两路，赤铜矿、霜林哨都拿下后再攻烬火堡、天穹塔。全盟即时叠加经验、怪物金币增益，满图分别 +10%、+15%。北京时间每日 0 点重置次数，每周一 0 点清空据点和地图增益，跨日请刷新。
- [x] G109 赛季首领：日常 → 首领。每角色每自然月 30 次挑战蚀月之瞳，按单次最高伤害排名，同分角色 ID 小者优先。服务端以 100 + 物攻、魔攻较高者（攻击取 0–99999）乘随机 100%–150% 向下取整。每月 1 日北京时间 0 点换榜，上月前三名邮件奖励 50000 / 30000 / 15000 金币。
- [x] G108 世界团本：日常 → 团本。跨盟共享烬冠魔王 50000 生命，每周一北京时间 0 点重置。每角色每周 10 次出击，伤害为 100 + 物攻、魔攻中较高者（额外最多 400），以实际扣血计贡献。累计 100 / 500 / 1000 / 2000 分逐档邮件奖励 1500 / 3000 / 6000 / 10000 金币，击败即停战。
- [x] G107 钓鱼大赛：日常 → 钓鱼 → 钓鱼大赛。每小时整点开赛 15 分钟，按服务端成功收竿的单尾最大克重排名，同重角色 ID 小者优先，前三名邮件奖励 12000 / 8000 / 5000 金币。与鱼王榜、周赛独立。
- [x] G106 祝福之树：日常 → 祝福。每角色每日免费浇灌 3 次，全服累计 1 / 6 / 15 / 30 次，所有角色（含未浇灌者）击杀怪物经验分别提升 5% / 10% / 15% / 20%，只取当前阶，连杀后、组队分配前向下取整。满阶停止浇灌，北京时间每日 0 点重置树阶、加成和次数。
- [x] G105 图腾：日常 → 图腾。每柱依次消耗 1000 / 2500 / 5000 / 10000 / 20000 金币收集、升级至五级。击杀点 10 格内至少两名同地图存活队员共享经验时，苍鹰柱每级为队伍经验池加 3 个百分点，赤熊柱每级为每人回复 4 生命，灵鹿柱每级为每人回复 3 魔力。同柱取参与分经验者的最高等级，异柱同时生效。单人不触发。
- [x] G104 符文之语：日常 → 符语，切换已穿戴装备（不含翅膀），每次消耗 12 装备精华刻入一枚符文，按顺序填满三槽生效。炎风炎「烈阳」物攻、魔攻各 +15，岩炎岩「磐城」物防 +12，风岩炎「星岚」物攻、魔攻各 +8、物防 +6。可从末槽逐枚移除，不返还精华。符文随装备保留，卸装时加成失效。
- [x] G103 神器锻造：日常 → 神器。击杀普通怪物有 10% 概率获得 1 枚神器碎片（试炼、团本除外）。5 枚合成一星曜金之心，之后依次消耗 10 / 15 / 25 / 40 枚升至五星，满星后不再掉落碎片。装备后每星增加 4 物攻、4 魔攻、2 物防，卸下保留星级。
- [x] G102 商队贸易：日常 → 商队。在勇者大陆、仙踪林、冰风谷低买高卖橡木酒、月光绸、霜水晶。每次交易 1 件，共用 6 格独立货舱，跨图、下线保留。北京时间每日 0 点各地报价浮动 ±10%，当地卖价为买价的九折（向下取整）。异地报价不扣传送费，出发前请预留路费。
- [x] G101 通缉令：日常 → 悬赏 → 通缉令。同地图存活红名（PK ≥ 2）按赏金、PK 降序排列。可为其他红名追加 1000 金币，单人赏池上限 100000；野外有效 PK 击杀者自动取走全部赏金。死亡、离线或消红暂时下榜，未结算赏金随角色保留，再次上榜生效。加赏不退还。
- [x] G100 宝藏金库：日常 → 金库。单人每日可潜入 2 次，开始即扣次数，当天可续玩。三道机关分别有 80% / 65% / 50% 拆解成功率，成功得 2 分，失败得 0 分，也可绕行稳取 1 分。三关后按总分 0–3 / 4–5 / 6 自动发放青铜 / 秘银 / 黄金宝箱（300 / 900 / 2400 金币）。每周首次另奖等额金币，刷新最高档补差价。北京时间零点重置次数并结束未完成局，周一零点重置周奖。
- [x] G99 酒馆骰局：日常 → 骰子。每角色每天 10 局，押 100 / 500 / 1000 金币，与酒馆老板各掷一枚六面骰。赢得等额金币，输扣押注，平局不扣金币、保留连胜，均消耗次数。从第二连胜起每胜额外获得押注的 20%（向下取整），落败清零连胜。北京时间零点重置次数与连胜。
- [x] G98 远征派遣：精灵 → 远征。选择已收回的宠物或在役佣兵，再选路线派遣。林海免费开放，雪原 / 龙巢分别花 6000 / 18000 金币永久解锁；各需 15 / 60 / 180 分钟，可并行、离线计时。领取金币与精华后伙伴归队；期间宠物保留收藏防御但不能跟随，佣兵不助战、不能解雇。精华满时先去精华商店兑换。
- [x] G97 战盟拍卖：战盟 → 拍卖。击败每周远征首领后额外上架生命宝石 ×3，限本盟成员竞拍 24 小时。100 贡献起拍，每次加 20；领先时冻结贡献且不能退盟或解散，被超价立即返还。到期最高价者通过邮件收货，无人竞价则流拍。
- [x] G96 时装秀：成就 → 时装衣柜 → 选中已收藏时装 → 每周时装秀。每角色每周可报名一次、给其他角色投一票，均不可更改。按票数降序，同票先报名优先，零票无奖。北京时间周一 00:00 换周，前三名通过邮件领取 30000 / 18000 / 10000 金币。
- [x] G95 家园住宅：日常 → 种植 → 住宅。依次花费 3000 / 9000 / 20000 金币入住三档住宅，可摆放 2 / 4 / 6 件家具。首次摆放扣费，收起再摆免费。休息时按档位（2 / 4 / 6%）及每件已摆家具（+1%）锁定物理与魔法技能倍率加成，持续 15 分钟，期间不可刷新。可只读拜访互为好友的住宅，包括离线好友。
- [x] G94 切磋决斗：普通地图点击 3 格内玩家 → 切磋，免费或各押 1000 金币。30 秒内可应战、拒绝或撤回。应战时按双方当前属性、独立满血自动交锋，最多 12 回合，按剩余血量比例（含溢出伤害）判胜，完全相同随机决胜。仅记录切磋胜负，押金局由负方转给胜方 1000 金币，不改变真实血量、经验或 PK 值。
- [x] G93 团队副本：队伍 → 副本 → 团队副本。组队与招募上限增至 8 人，普通副本仍限 2–5 人。队长集结，4–8 名同图玩家免费出发，480 秒内依次击败哥布林王的铁冠、血誓、狂怒三种形态。每阶段独立血条，转阶段复活。团灭、超时或主动退出不扣次数。通关时每位留队角色（含断线席位）获邮件 18000 金币和祝福宝石 ×1，不另计击杀收益；每角色每周一次，北京时间周一 00:00 重置。
- [x] G92 无尽试炼：万魔塔 → 无尽试炼。免费单人挑战，每波 4 只牛怪，生命和攻击每波增加基础值的 35% 和 18%。清场后休整 3 秒自动迎战下一波，不设终点。每波结算金币 30、基础经验 15 乘以波数（最高 30 倍），不另计普通击杀收益。死亡、退出或断线结束，保留奖励和最高通关波数。
- [x] G91 卡牌图鉴：成就 → 收集图鉴 → 卡牌图鉴。塔外击杀指定怪物有 10% 概率获得同名卡，首张收录，重复卡消耗 2 / 4 张融合至二星 / 三星，每星生命 +3。勇者大陆、仙踪林、冰风谷各集齐三种卡分别加防御 2 / 3 / 4，可叠加。备齐满星所需卡后停止掉落。
- [x] G88 幸运转盘：日常 → 转盘。每角色每日首转免费，随后每次 5000 金币，最多再转 5 次。按权重获得金币或经验，连续 19 次未中大奖则下次必得 30000 金币；中奖重置保底。北京时间零点只重置次数，不涉及现金。
- [x] G87 世界留言墙：好友 → 世界留言墙。跨地图查看最新 50 条，手动刷新；每角色每天可留言 3 次（每次 1000 金币，最多 20 字）、点赞 10 次（每次 100 金币），北京时间零点重置。不能自赞或重复点赞，违规或失败不扣费。
- [x] G86 副本首通奖励：日常 → 扫荡 → 首通奖励。血色城堡胜利、恶魔广场个人结算得分大于零、组队副本和秘境通关，以及万魔塔第 10/30/50/100 层，各可手动领取一次金币和经验。按角色永久记录，不随日周重置，与扫荡、一键领取及原有结算独立。
- [x] G85 组队跟随：队员在队伍面板的队长行点击「跟随队长」，同地图自动绕障，距队长 2 格内停步，拉开后继续。点击「停止跟随」、手动移动、攻击或受击时关闭；脱战 4 秒后可重新开启。离队、换队长、死亡、切图、无路可走或超过 24 格时停止，不传送。
- [x] G84 成就点数商店：成就殿堂 → 点数商店。每项成就自动获得 10 点（含历史解锁），累计 0/100/250 点开放一至三阶，消费不降阶。20 点可重复兑换祝福宝石；二、三阶分别可用 70/150 点兑换永久称号，在称号墙佩戴。商店称号不再赠点。
- [x] G83 技能栏预设：技能 → 技能栏预设。依次点击两个技能调整顺序，保存到三套方案之一，同时记录每个攻击技能的符文槽。保存不改变当前技能栏；脱战后点击「切换」应用整套方案。符文不足、死亡或交易中不能切换，不重置技能冷却。
- [x] G82 装备预设：角色 → 装备预设。三套方案可分别改名、保存当前穿戴或一键切换。保存覆盖整套（含空位）；只从身上和背包匹配相同属性的装备，不占用或锁定物品。强化、改造后需重新保存。缺件、背包空间不足、死亡或穿戴条件不符时不切换任何部位。
- [x] G81 离线托管：日常 → 扫荡 → 离线托管。勾选计划并保存，离线满 30 分钟后登录，依次完成并领取击怪日常、用一次免费竞技场机会训练（不计排名）、按最高通关层扫荡万魔塔。每项成功扣 100 金币，跳过不扣费；可查看上次报告，取消全选并保存即可关闭。
- [x] G80 战盟公告置顶：盟主在「成员」任命或卸任副盟主；盟主、副盟主在「公告」发布全盟置顶，成员手动确认已读。新公告替换旧公告并重置回执，到期自动隐藏。
- [x] G79 每日任务链：日常 → 任务链，北京时间零点重置。按序完成十环，逐环领取递增的金币和经验；每次回收操作计一次。可付 3000 金币跳过未达标的一环，不发该环奖励；全程未跳环时末环额外奖励 8000 金币。
- [x] G78 称号墙：成就殿堂 → 称号墙，查看来源、收集进度和常驻防御，直接佩戴或卸下。

G153 部署须同步 `server/configs/chainseason.yaml`（保留 `chain.yaml`），重启服务端并更新 Godot 客户端。缺失赛季配置仅关闭任务链月榜、计数和月奖。每日十环全部领取计 1 次；前三名按完成次数排序，月初结算并通过邮件发放金币。协议复用 1216/1217，`{action:"season"}` 返回 `season:{month,gold,top,me}`。\n\nG152 部署须同步 `server/configs/expeditionseason.yaml`，保留 `expedition.yaml`，重启服务端并更新 Godot 客户端。缺失赛季配置仅关闭月榜、计数和月奖。`gold` 为前三名金币（1–1000000，非递增）。复用 SQLite `weekly_speed` / `weekly_speed_clock`，事件 `expedition`，week 为北京时间月份，ms 为负领奖次数；无需迁表，不回填历史。领奖与计数同事务；启动和刷榜时补结旧月，发信与清榜同事务，调奖前先结旧月。1129 `{action:"expedition_season"}` → 1130 `{expedition_season:{month,gold,top,me}}`，行 `{rank,name,count}`，未上榜 rank=0；关闭时榜单为 null，查询失败时为 `{msg}`。

G151 部署须同步 `server/configs/warseason.yaml`、`server/configs/guild_war.yaml`（生产保持 `manual: false`），更新 Godot 客户端并重启服务端。默认仍为周日攻城；设置服务端环境变量 `MU_GUILD_WAR=daily` 改用每日盟战，两种模式互斥，建议在本轮竞标开始前切换。缺失赛季文件仅关闭盟战月榜、计数和月奖。`gold` 为前三名金币（1–1000000，非递增）。复用 SQLite `weekly_speed` / `weekly_speed_clock`，事件 `war`，week 为北京时间月份，ms 为负击杀次数；无需迁表，不回填历史。启动和刷榜时补结旧月，发信与清榜同事务，调奖前先结旧月。复用 1134 `{action:"season"}`，由服务端按活动模式选择榜单；1135 返回 `{season:{month,gold,top,me}}`，行 `{rank,name,count}`，未上榜 rank=0；关闭时 season 为 null，查询失败时为 `{msg}`。

G150 部署须同步 `server/configs/siegeseason.yaml`，保留 `siege.yaml`，重启服务端并更新 Godot 客户端。缺失赛季配置仅关闭月榜、计数与月奖。`gold` 为前三名金币（1–1000000，非递增）。复用 SQLite `weekly_speed` / `weekly_speed_clock`，事件 `siege`，week 为北京时间月份，ms 为负击杀次数。无需迁表，不回填历史。启动和刷榜时补结旧月，发信与清榜同事务，调奖前先结旧月。1134 `{action:"season"}` 独立查询，1135 返回 `{season:{month,gold,top,me}}`，行 `{rank,name,count}`，未上榜 rank=0；关闭时 season 为 null，查询失败时为 `{msg}`。

G149 部署须同步 `server/configs/raidseason.yaml`，保留 `teamraid.yaml`，重启服务端并更新 Godot 客户端。缺失赛季配置仅关闭月榜、计分与月奖。`gold` 为前三名金币（1–1000000，非递增）。复用 SQLite `weekly_speed` / `weekly_speed_clock`，事件 `raid`，week 为北京时间月份，ms 为负通关次数。周锁、战利品邮件与计分同事务，无需迁表，不回填历史。启动和刷榜时补结旧月，发信与清榜同事务，调奖前先结旧月。1121 `{action:"season"}` 独立查询，1122 返回 `{season:{month,gold,top,me}}`，行 `{rank,name,count}`，未上榜 rank=0；关闭时 season 为 null，查询失败时 season 为 `{msg}`。

G148 部署须同步 `server/configs/packetseason.yaml`，保留 `redpacket.yaml`，重启服务端并更新 Godot 客户端。缺失赛季配置仅关闭月榜、计分与月奖。`gold` 为前三名金币（1–1000000，非递增）。复用 SQLite `weekly_speed` / `weekly_speed_clock`，事件 `packet`，week 为北京时间月份，ms 为负发送金额；发包、扣款与计分同事务，无需迁表，不回填历史。启动和刷榜时补结旧月，发信与清榜同事务，调奖前先结旧月。1161 `{action:"season"}` 独立查询，1162 返回 `{season:{month,gold,top,me}}`，行 `{rank,name,count}`（count 为月发出金币），未上榜 rank=0；关闭时 season 为 null，查询失败时为 `{msg}`。

G147 部署须同步 `server/configs/wallseason.yaml`，保留 `wall.yaml`，重启服务端并更新 Godot 客户端。缺失赛季配置仅关闭月榜、计分与月奖。`gold` 为前三名金币（1–1000000，非递增）。复用 SQLite `weekly_speed` / `weekly_speed_clock`，事件 `wall`，week 为北京时间月份，ms 为负获赞数；点赞、扣费与作者计分同事务，无需迁表，不回填历史。启动和刷榜时补结旧月，发信与清榜同事务，调奖前先结旧月。1227 `{action:"season"}` 独立查询，1228 返回 `{season:{month,gold,top,me}}`，行 `{rank,name,count}`（count 为月获赞数），未上榜 rank=0；关闭时 season 为 null，查询失败时 season 为 `{msg}`。

G146 部署须同步 `server/configs/fashionseason.yaml`（依赖 `wardrobe.yaml` 与 `fashion.yaml`，缺失赛季配置仅关闭月榜、计票与月奖），重启服务端并更新 Godot 客户端。`gold` 为前三名金币（1–1000000，非递增）。复用 SQLite `weekly_speed` / `weekly_speed_clock`，事件 `fashion`，week 为北京时间月份，ms 为负票数；周票与月积分同事务，无需迁表，不回填历史。启动和刷榜时补结旧月，发信与清榜同事务，调奖前先结旧月。1238 `{action:"season"}` 独立查询，1239 返回 `{season:{month,gold,top,me}}`，行 `{rank,name,count}`（count 为月获票数），未上榜 rank=0；关闭时 season 为 null，查询失败时为 `{msg}`。

G145 部署须同步 `server/configs/beastseason.yaml`（依赖 `sprites.yaml` 与 `beast.yaml`，缺失赛季配置仅关闭榜单与计胜），重启服务端并更新 Godot 客户端。`gold` 为前三名金币（1–1000000，非递增）。复用 SQLite `weekly_speed` / `weekly_speed_clock`，事件 `beast`，week 为北京时间月份，ms 为负胜场；计胜与对战存档同事务，无需迁表，不回填历史。启动和刷榜时补结旧月，发信与清榜同事务，调奖前先结旧月。1129 `{action:"beast_season"}` 独立查询，1130 返回 `{beast_season:{month,gold,top,me}}`，行 `{rank,name,count}`（count 为月胜场），未上榜 rank=0；关闭时 beast_season 为 null，查询失败时为 `{msg}`。

G144 部署须同步 `server/configs/spriteseason.yaml`（依赖 `sprites.yaml` 与 `spritearena.yaml`，缺失赛季配置仅关闭榜单与计胜），重启服务端并更新 Godot 客户端。`gold` 为前三名金币（1–1000000，非递增）。复用 SQLite `weekly_speed` / `weekly_speed_clock`，事件 `sprite`，week 为北京时间月份，ms 为负胜场；月胜场、周积分、对战存档同事务，无需迁表或回填。启动和刷榜时补结旧月，发信与清榜同事务，调奖前先结旧月。1129 `{action:"season"}` 独立查询，1130 返回 `{season:{month,gold,top,me}}`，行 `{rank,name,count}`（count 为月胜场），未上榜 rank=0；关闭时 season 为 null，查询失败时为 `{msg}`。

G143 部署须同步 `server/configs/diceseason.yaml`（依赖 `dice.yaml`，缺失赛季配置仅关闭榜单与计分），重启服务端并更新 Godot 客户端。`gold` 为前三名金币（1–1000000，非递增）。复用 SQLite `weekly_speed` / `weekly_speed_clock`，事件 `dice`，week 为北京时间月份，ms 为负胜场；胜场、金币、局次同事务，无需迁表或回填。启动和刷榜时补结旧月，发信与清榜同事务，调奖前先结旧月。1241 `{action:"season"}` 独立查询，1242 返回 `{season:{month,gold,top,me}}`，行 `{rank,name,count}`（count 为月胜场），未上榜 rank=0；关闭时 season 为 null，查询失败时为 `{msg}`。

G142 部署须同步 `server/configs/quizseason.yaml`（缺失关闭赛季，依赖 `quiz.yaml`），重启服务端并更新 Godot 客户端。`gold` 为前三名金币（1–1000000，非递增）。复用 SQLite `weekly_speed` / `weekly_speed_clock`，事件 `quiz`，week 为北京时间月份，ms 为负积分；答题进度与积分同事务，无需迁表，不回填历史。启动和刷榜时补结旧月，发信与清榜同事务，调奖前先结旧月。1193 `{action:"season"}` 独立查询，1194 返回 `{season:{month,gold,top,me}}`，行 `{rank,name,count}`（count 为月积分），未上榜 rank=0；关闭时 season 为 null，查询失败时为 `{msg}`。

G141 部署须同步 `server/configs/wheelseason.yaml`（缺失关闭赛季，依赖 `wheel.yaml`），重启服务端并更新 Godot 客户端。`gold` 为前三名金币（1–1000000，非递增）。复用 SQLite `weekly_speed` / `weekly_speed_clock`，事件 `wheel`，week 为北京时间月份，ms 为负次数；转盘存档与计次同事务，无需迁表，不回填历史。启动和刷榜时补结旧月，发信与清榜同事务，调奖前先结旧月。1229 `{action:"season"}` 独立查询，1230 返回 `{season:{month,gold,top,me}}`，行 `{rank,name,count}`，未上榜 rank=0；关闭时 season 为 null，查询失败时为 `{msg}`。

G140 部署须同步 `server/configs/realmseason.yaml`（缺失关闭，依赖 `realm.yaml`），重启服务端并更新 Godot 客户端。`gold` 为前三名金币（1–1000000，非递增）。复用 SQLite `weekly_speed` / `weekly_speed_clock`，事件 `realm`，week 为北京时间月份，ms 为 MaxInt64 减通关层数；无需迁表，不回填历史纪录。启动和刷榜时补结旧月，发信与清榜同事务，调奖前请先结旧月。1188 `{action:"season"}` 独立查询，1189 返回 `{season:{month,gold,top,me}}`，行 `{rank,name,tier}`，未上榜 rank=0；关闭时 season 为 null，查询失败时为 `{msg}`。

G139 部署须同步 `server/configs/trialseason.yaml`（缺失关闭，依赖 `trial.yaml`），重启服务端并更新 Godot 客户端。`gold` 为前三名金币（1–1000000，非递增）。复用 SQLite `weekly_speed` / `weekly_speed_clock`，事件 `trial`，week 为北京时间月份，ms 为 MaxInt64 减通关波数；无需迁表，不回填历史纪录。启动和刷榜时补结旧月，发信与清榜同事务，调奖前请先结旧月。1232 `{action:"season"}` 独立查询，1233 返回 `{season:{month,gold,top,me}}`，行 `{rank,name,wave}`，未上榜 rank=0；关闭时 season 为 null，查询失败时为 `{msg}`。

G138 部署须同步 `server/configs/vaultseason.yaml`（缺失关闭，依赖 `vault.yaml`），重启服务端并更新 Godot 客户端。`gold` 为前三名金币（1–1000000，非递增）。复用 SQLite `weekly_speed` / `weekly_speed_clock`，事件 `vault`，week 为北京时间月份，ms 为通关次数相反数；进度、金币和计数同事务，无需迁表，不追溯历史通关。启动和刷榜时补结旧月，发信与清榜同事务，调奖前请先结旧月。1243 `{action:"season"}` 独立查询，1244 返回 `{season:{month,gold,top,me}}`，行 `{rank,name,count}`，未上榜 rank=0；关闭时 season 为 null，查询失败时为 `{msg}`。

G137 部署须同步 `server/configs/duelseason.yaml`（缺失关闭，依赖 `duel.yaml`），重启服务端并更新 Godot 客户端。`gold` 为前三名金币（1–1000000，非递增）。复用 SQLite `weekly_speed` / `weekly_speed_clock`，事件 `duel`，week 为北京时间月份，ms 为累计胜场相反数，与双方战绩和金币同事务，无需迁表，不追溯历史胜场。启动和刷榜时补结旧月，发信与清榜同事务，调奖前请先结旧月。沿用 1234 `{action:"season"}` 独立查询，不影响邀请；1235 返回 `{phase:"season",season:{month,gold,top,me}}`，行 `{rank,name,count}`，未上榜 rank=0；关闭时 season 为 null，查询失败时为 `{msg}`。

G136 部署须同步 `server/configs/marketseason.yaml`（缺失关闭），重启服务端并更新 Godot 客户端。`gold` 为前三名金币（1–1000000，非递增）。复用 SQLite `weekly_speed` / `weekly_speed_clock`，事件 `market`，week 为北京时间月份，ms 为累计成交额相反数，与交易结算同事务，无需迁表，不追溯历史成交。启动和刷榜时补结旧月，发信与清榜同事务，调奖前请先结旧月。沿用 1116 `{action:"season"}` 查询，1117 成功返回 `season:{month,gold,top,me}`，行 `{rank,name,sales}`，未上榜 rank=0；关闭或查询失败返回 `ok:false,msg`。

G135 部署须同步 `server/configs/caravanseason.yaml`（缺失关闭，依赖 `caravan.yaml`），重启服务端并更新 Godot 客户端。`gold` 为前三名金币（1–1000000，非递增）。角色快照新增 `cargoCosts`，跨月保留实际买价，升级前无成本记录的存货优先售出且不计分。复用 SQLite `weekly_speed` / `weekly_speed_clock`，事件 `caravan`，week 为北京时间月份，ms 为累计净利润相反数，与卖出同事务写入，无需迁表。启动和刷榜时补结旧月，发信与清榜同事务，调奖前请先结旧月。沿用 1247 `{action:"info"}` 刷新，1248 增加 `season:{month,gold,top,me}`，行 `{rank,name,profit}`，未上榜 rank=0；关闭时为 null，查询失败时为 `{msg}`。

G134 部署须同步 `server/configs/bountyseason.yaml`（缺失关闭，依赖 `bounty.yaml`），重启服务端并更新 Godot 客户端。`gold` 为前三名金币（1–1000000，非递增）。复用 SQLite `weekly_speed` / `weekly_speed_clock`，事件 `bounty`，week 为北京时间月份，ms 为领奖单数相反数，与领奖标记、金币、声望同事务写入。无需迁表，不追溯历史。启动和刷榜时补结旧月，发信与清榜同事务，调奖前请先结旧月。沿用 1185 `{action:"info"}` 刷新，1186 请求响应增加 `season:{month,gold,top,me}`，行 `{rank,name,count}`，未上榜 rank=0；关闭时为 null，查询失败时为 `{msg}`。进度推送不查榜，省略 season。

G133 部署须同步 `server/configs/treasureseason.yaml`（缺失关闭，依赖 `treasure.yaml`），重启服务端并更新 Godot 客户端。`gold` 为前三名金币（1–1000000，非递增）。复用 SQLite `weekly_speed` / `weekly_speed_clock`，事件 `treasure`，week 为北京时间月份，ms 为挖宝次数相反数，与战利品、阶段及每日用量同事务写入。无需迁表，不追溯历史。启动和刷榜时补结旧月，发信与清榜同事务，调奖前请先结旧月。沿用 1163 `{action:"info"}` 刷新，1164 快照增加 `season:{month,gold,top,me}`，行 `{rank,name,count}`，未上榜 rank=0；关闭时为 null，查询失败时为 `{msg}`。

G132 部署须同步 `server/configs/escortseason.yaml`（缺失关闭，依赖 `escort.yaml`），重启服务端并更新 Godot 客户端。`gold` 为前三名金币（1–1000000，非递增）。复用 SQLite `weekly_speed` / `weekly_speed_clock`，事件 `escort`，week 为北京时间月份，ms 为送达次数相反数，与镖主奖励同事务写入。无需迁表，不追溯历史。启动和刷榜时补结旧月，发信与清榜同事务，调奖前请先结旧月。沿用 1165 `{action:"info"}` 刷新，1166 非在途快照增加 `season:{month,gold,top,me}`，行 `{rank,name,count}`，未上榜 rank=0；关闭时为 null，查询失败时为 `{msg}`。在途推送不查榜。

G131 部署须同步 `server/configs/farmseason.yaml`（缺失关闭，依赖 `farm.yaml`），重启服务端并更新 Godot 客户端。`gold` 为前三名金币（1–1000000，非递增）。复用 SQLite `weekly_speed` / `weekly_speed_clock`，事件 `farm`，week 为北京时间月份，ms 为收获次数相反数，与地块、药草和经验同事务写入。无需迁表，不追溯历史。启动和刷榜时补结旧月，发信与清榜同事务，调奖前请先结旧月。沿用 1157 `{action:"info"}` 刷新，1158 家园快照增加 `season:{month,gold,top,me}`，行 `{rank,name,count}`，未上榜 rank=0；关闭时为 null，查询失败时 season 为 `{msg}`。

G130 部署须同步 `server/configs/craftseason.yaml`（缺失关闭，依赖 `craft.yaml`），重启服务端并更新 Godot 客户端。`gold` 为前三名金币（1–1000000，非递增）。复用 SQLite `weekly_speed` / `weekly_speed_clock`，事件 `craft`，week 为北京时间月份，ms 为打造次数相反数，与材料、产物和经验同事务写入。无需迁表，不追溯历史。启动和刷榜时补结旧月，发信与清榜同事务，调奖前请先结旧月。沿用 1175 `{action:"info"}` 刷新，1176 增加 `season:{month,gold,top,me}`，行 `{rank,name,count}`，未上榜 rank=0；关闭时为 null，查询失败返回 `{msg}`。

G129 部署须同步 `server/configs/mineseason.yaml`（缺失关闭，依赖 `mining.yaml`），重启服务端并更新 Godot 客户端。`gold` 为前三名金币（1–1000000，非递增）。复用 SQLite `weekly_speed` / `weekly_speed_clock`，事件 `mine`，week 存北京时间月份，ms 存累计产量相反数，与采集同事务写入，无需迁表，不追溯历史。启动及刷榜时补结旧月，发信与清榜同事务，调奖前请先结旧月。沿用 1173 `{action:"info"}` 刷新，1174 增加 `season:{month,gold,top,me}`，成绩 `{rank,name,ore}`，未上榜 rank=0；关闭时为 null，查询失败返回 `{msg}`。

G128 部署须同步 `server/configs/fishseason.yaml`（缺失关闭，依赖 `fishing.yaml`），重启服务端并更新 Godot 客户端。`gold` 为前三名金币（1–1000000，非递增）。复用 SQLite `weekly_speed` / `weekly_speed_clock`，事件 `fish`，week 存北京时间月份，ms 存 1000001 减克重，与渔获同事务写入，无需迁表，不追溯历史。启动及刷榜时补结旧月，邮件与清榜同事务，调奖前请先结旧月。沿用 1171 `{action:"info"}` 刷新，1172 增加 `season:{month,gold,top,me}`，成绩 `{rank,name,grams}`，未上榜 rank=0；关闭时为 null，查询失败返回 `{msg}`。

G127 部署须同步 `server/configs/guildseason.yaml`（必需，`leader` / `member` 各三档金币，1–1000000，非递增），重启服务端并更新 Godot 客户端。复用 SQLite `weekly_speed` / `weekly_speed_clock`，事件 `guild`，week 为北京时间月份，id 为战盟 ID，ms 为贡献相反数，与捐献同事务累计，无需迁表。上线前贡献不追溯；退盟不扣分，已解散战盟不参榜。启动及每次刷榜补结旧月，按结算时的成员和盟主身份发信（含离线），发信、清榜同事务；调奖前先结旧月。1095 新增可选 `season:{month,leader,member,top,me}`，top 为前三盟，me 为本盟，行 `{guildId,name,points,rank}`，未上榜 rank=0；沿用战盟刷新，跨月请刷新。

G126 部署须同步 `server/configs/arenaseason.yaml`（缺失关闭，依赖 `arena.yaml`），更新 Godot 客户端并重启服务端。`gold` 为前三名金币（1–1000000，非递增）。复用 SQLite `weekly_speed` 与 `weekly_speed_clock`，事件 `arena`，week 存北京时间月份，ms 存净积分的相反数，与对战同事务写入，无需迁表。启动及刷榜时补结旧月，发信与清榜同事务，调整奖励前先结算旧月。1118 `{action:"season"}` 只查询，不重抽对手；1119 的 `season:{month,gold,top,me}` 或 `season:{msg}` 独立处理，不替换挑战报价。成绩 `{rank,name,points}`，未上榜 rank=0。

G125 部署须同步 `server/configs/towerseason.yaml`（缺失关闭，依赖 `tower.yaml`），更新 Godot 客户端并重启服务端。`gold` 为前三名金币（1–1000000，非递增）。复用 SQLite `weekly_speed` 与 `weekly_speed_clock`，独立事件 `tower`，week 列存北京时间月份，ms 列存 10001 减通关层数，无需迁表。跨月启动补发，发信与清榜同事务，调整奖励前先完成旧月结算。1114 `{action:"season"}` 只查询，1115 原状态附带 `season:{month,gold,top,me}` 或 `season:{msg}`；成绩 `{rank,name,floor}`，未上榜 rank=0。

G124 部署须同步 `server/configs/dungeonspeed.yaml`（缺失关闭，依赖 `party_dungeon.yaml`），更新 Godot 客户端并重启服务端。`gold` 为前三名金币（1–1000000，非递增）。先备份 SQLite；自动迁移 G123 成绩及结算水位至 `weekly_speed`、`weekly_speed_clock` 并移除原两表，两项竞速独立结算。跨周启动补发，邮件与清榜同事务，调整奖励前先完成旧周结算。1271 `{}` 只查询，1272 返回 `{week,gold,top,me}` 或 `{msg}`；成绩 `{rank,name,ms}`，未通关 rank=0，按服务端通关帧计时。

G123 部署须同步 `server/configs/bossrush.yaml`（缺失关闭），更新 Godot 客户端并重启服务端。SQLite 自动新增 `bossrush`、`bossrush_clock`。`target` 必须为有刷新点的野外首领模板，`gold` 为前三名奖励（1–1000000，非递增）。跨周启动补结算，发信与清榜同事务；奖励读取结算时配置，调整前先完成旧周结算，周内不要更换目标。1269 `{}` 仅查询，1270 返回 `{week,tplId,boss,gold,top,me}` 或 `{msg}`；成绩为 `{rank,name,ms}`，未上榜 rank=0，同次伤害秒杀按 1 毫秒计。副本、多人造成伤害不计，回满血重新计时。

G122 部署须同步 `server/configs/monthsignin.yaml`（缺失关闭，依赖 `daily.yaml`），重启服务端并更新 Godot 客户端。`milestones` 按 7、14、21、28 天固定顺序配置，`gold` 1–1000000。角色成就 JSON 新增 `MonthSignin`，无需迁表，上线前签到不追溯。1110 新增可选 `monthsignin:{month,days,milestones:[{days,gold,claimed}]}`；1111 发送 `{date,kind:"monthsignin",id:档位天数}`，复用 1112 结果和背包同步。

G121 部署须同步 `server/configs/weeklyact.yaml`（缺失关闭，依赖 `daily.yaml`），重启服务端并更新 Godot 客户端。`milestones` 固定三档，`points` 正数递增且不超过七天任务总分，`gold` 1–1000000。按档位保存领取标记，仅在周重置时调整配置；上线前的活跃不追溯。角色成就 JSON 新增 `WeeklyAct`，无需迁表。1110 增加可选 `weeklyact:{week,points,milestones:[{points,gold,claimed}]}`；1111 发送 `{date,kind:"weeklyact",id:档位分数}`，复用 1112 结果与新邮件通知，领取标记和邮件同事务写入。

G120 部署须同步 `server/configs/campfire.yaml`（缺失关闭），重启服务端并更新 Godot 客户端。`range` 1–20 格、`seconds` 5–600 秒、`exp` 1–10000、`cap` 从单次经验到 1000000。服务端按秒检查，脱战 5 秒后开始计时；固定经验不叠加倍率、不离线补发，最后一次按余额截断。角色成就 JSON 新增 `Campfire` 日期及已得经验，无需迁表。复用 1061，新增可选个人字段 `campfire:{range,seconds,exp,cap,earned,nearby}`，nearby 为可同休队友数；沿用经验推送，无新增请求。

G119 部署须同步 `server/configs/coupledungeon.yaml`（缺失时关闭，依赖好友和姻缘配置），重启服务端并更新 Godot 客户端。SQLite 自动新增 `couple_clear`，双方周记录和 `friend_pair` 亲密度同事务保存。复用 1121/1122 组队副本协议，加 `couple:true`（与 `raid` 互斥）；队长 `open`、伴侣 `confirm`、队长 `start`，确认和出发带回 `check`，费用为零。1122 `loot` 为共享奖励，`locked` 和 `msg` 提示限制。按结算周计，不消耗普通副本次数。

G118 部署须同步 `server/configs/mentorshop.yaml`（启用 `mentor.yaml` 时必需，三档加分、三件商品，名称取自 `items.yaml`），重启服务端并更新 Godot 客户端。复用 SQLite `mentorship` JSON，新增 `ShopSerial`，无需迁表，已发过的里程碑不补点。1136 `{action:"buy",id,cost,serial}` 原样回传 1137 的 `rules.shop.offers[]` 商品模板 ID、价格及顶层下一次 `serial`。1137 另含 `rules.shop.bonuses`、余额 `points`、结果 `msg`。扣点、序号和邮件同事务保存。

G117 部署须同步 `server/configs/farmhelp.yaml`（启用家园时必需），重启服务器后更新 Godot 客户端。沿用 1157/1158 与现有 JSON，无需迁表。详见[家园部署说明](server/deploy/farm.md)。

G116 部署须同步 `server/configs/guildfeast.yaml`（必需，`exp` 为个人经验加成百分比，`gold` 为礼金），重启服务器并更新 Godot 客户端。复用 SQLite `guild_supply` 和 `guild_quota` JSON，无需迁表。1268 `{guildId,day,action:"open"|"join"}`，day 取 1095 `feast:{day,open,exp,gold}`；`members[].feasted` 表示今日已赴宴（缺省 false）。1096 返回结果，成功推送 1095，入席另发邮件通知。跨日页面请点刷新。

G115 部署须同步 `server/configs/stall.yaml`（必需，`limit`、`hours`、`tax`）及 `market.yaml`（共用 `maxPrice`），备份 SQLite 后重启并更新 Godot 客户端。自动新增 `market.stall` 和索引，旧挂单默认 0；独立浏览和限额，共享交易行托管、价格监控、成交历史及过期处理。复用 1116 `{scope:"stall",action:"browse"|"list"|"buy"|"cancel"}`：browse 可传 `stallId` 指定摊主或 `mine:true` 查看自己，list 传 `slot,item,price,hours`，buy/cancel 传挂单 `id`；1117 沿用交易行回包，`config` 为摆摊规则，`rows[].stallId` 为摊主角色 ID。

G114 部署须同步 `server/configs/pricewatch.yaml`（必需，`limit`、`cooldownMinutes`）与 `market.yaml`、`items.yaml`，备份 SQLite 后重启并更新 Godot 客户端。自动新增 `price_history`、`price_watch`，不回填旧成交。1266 `{action:"info"|"set"|"remove",id,price}`（物品模板 ID，info 省略时默认 201，set 传单价上限）；1267 `{id,items:[{id,name,price}],history:[{unit,sold}],count,limit,cooldown,msg}`（未监控价格为 0，成交按从旧到新排列，Unix 秒），失败仅返回 `{msg}`。提醒与上架同事务写入邮箱，不追溯现有挂单。

G113 部署须同步 `server/configs/blackmarket.yaml`（必需）及 `items.yaml`，备份 SQLite 后重启并更新 Godot 客户端。`player_data` JSON 新增 `blackmarket`，无需迁表。每日报价按北京时间日期生成，三档已购数按位置保存，商品池、折扣、原价和库存仅在换日时调整。1264 `{action:"info"}` 或 `{action:"buy",day,id,price,bought}`（日期 YYYYMMDD、物品模板 ID、报价、已购数均回传服务端值）；1265 `{day,gold,offers:[{id,name,base,tenths,price,stock,bought}],msg}`，购买成功另同步背包。

G112 部署须同步 `server/configs/hunter.yaml`（必需，依赖 `bounty.yaml` 的 ranks / step），备份 SQLite 后重启并更新 Godot 客户端。`player_data` JSON 新增 `hunter`，复用 `bounty.points`，无需迁表。追猎和商店各三行，按位置保存领取和限购，仅周切换时调表；tier 从 0 起。1262 `{action:"info"}` 刷新，`{action:"claim"|"buy",week,id,bought}` 使用服务端周码、对应行号 1–3，购买须带该行已购数。1263 `{week,kills,tokens,claimed,bought,hunts,shop,points,rank,tier,next,msg}`，next 为下阶声望门槛，满阶为 0。领取同步悬赏板，兑换同步背包。

G111 部署须同步 `server/configs/beast.yaml`（启用精灵时必需），备份 SQLite 后重启并更新 Godot 客户端。复用 `player_data` JSON 的 `sprites.beast` 保存积分、日期、次数、场次和最近战报，无需迁表。1129 `{action:"info"}` 刷新，`{action:"beast",id:ticket,level:serial}` 挑战；1130 新增 `beast:{me,rival,rank,top,ticket,serial,left,daily,gain,loss,gold,consolation,replay}`，失败沿用 `msg`。阵容、日期或场次变化会拒绝旧请求，不计入精灵竞技周榜。

G110 部署须同步 `server/configs/guildmap.yaml`（必需），备份 SQLite 后重启并更新 Godot 客户端。复用 guild_supply、guild_quota JSON，无需迁表。daily 1–5，五个据点按顺序编号 1–5，名称 1–4 字，经验、金币各 0–10 个百分点，至少一项非零。仅周切换时调表。1261 `{guildId,day,node,attempt}`（服务端日期、据点编号、今日第几次），1095 增加 `guildMap:{day,week,daily,nodes:[{name,exp,gold,taken,open}],exp,gold}` 和成员 `captures`（缺省 0），1096 返回结果。成功推送全盟，时间切换后查询刷新。

G109 部署须同步 `server/configs/seasonboss.yaml`，备份 SQLite 后重启（新增 `seasonboss`、`seasonboss_clock`），同步 Godot 客户端。缺配置或非 SQLite 时关闭。`limit` 1–99，`gold` 三项非递增（1–999999）；排名轮询时补结过期月份，按结算时配置发奖，调奖前先确认上月已结。1259 `{action:info|strike,month,used}`，查询仅需 action，挑战回传 `month`（YYYY-MM）及 `me.used` 防重。1260 `{month,limit,base,gold,top,me,msg}`，榜项 `{name,rank,damage,used}`，未上榜 rank 为 0。打开、刷新或挑战时更新。

G108 部署须同步 `server/configs/worldraid.yaml`，备份 SQLite 后重启（自动新增 `worldraid` 表），更新 Godot 客户端。缺配置或非 SQLite 关闭。仅在周切换时调整生命、次数及档位（1–4 档）。1257 `info` / `strike`（回传 `week`、`used` 防重），1258 返回全服血量、个人进度与奖励档位。打开、刷新或出击时更新。

G107 部署须同步 `server/configs/fishcontest.yaml`，备份 SQLite 后重启（新增 `fish_contest`、`fish_clock`），更新 Godot 客户端。沿用 1171，1172 增加 `contest`。配置与结算见 [部署说明](server/deploy/fishcontest.md)。

G106 部署须同步 `server/configs/blessing.yaml`，备份 SQLite 后重启服务端（自动新增 `blessing_water` 表），更新 Godot 客户端。缺配置关闭浇灌和加成。`limit` 1–99，`stages` 2–4 档，累计 `water` 1–99999、`exp` 百分比 1–100，均须严格递增。1255 `{action:info|water,day,used}`，查询只需 action，浇灌回传服务端日期和个人已用次数防重。1256 `{day,used,limit,total,level,bonus,stages:[{water,exp}],msg}`，关闭仅返回 msg。其他玩家浇灌后加成即时生效，面板点刷新查看最新进度。单 Realm 进程共享；内存模式重启清空。

G105 部署须同步 `server/configs/totem.yaml`，重启服务端并更新 Godot 客户端。缺配置关闭收集与光环。`costs` 2–5 档（每档 1–999999），`exp` 1–20，`hp`、`mp` 1–100。沿用角色成就 JSON `Totems`，无需迁表，勿降低等级上限。1253 `{action:info|collect|upgrade,id,level,cost}`，查询只需 action，变更回传柱 ID（1 苍鹰、2 赤熊、3 灵鹿）、当前等级及本次金币价格。1254 `{levels,costs,steps,range,gold,msg}`，levels、steps 按柱 ID 排列，关闭仅返回 msg。成功另推背包，光环随经验包同步。

G104 部署须同步 `server/configs/runeword.yaml`，重启服务端并更新 Godot 客户端。缺配置关闭加成与刻印，保留现有装备 `exc` 中的 `word:序列`，无需迁表。`cost` 1–999，配方 1–3 条，序列为炎、岩、风组成的三个字，不可重复配置同序列。1251 `{action:info|socket|remove,slot,token,rune,cost}` 查询只需 action，变更回传装备部位和当前 token，刻印另传单个符文及单价。1252 `{gear:[{slot,name,level,sequence,token,active}],balance,cost,recipes,runes,msg}`，关闭仅返回 msg，成功变更另推背包和属性。

G103 部署须同步 `server/configs/artifact.yaml`，重启服务端并更新 Godot 客户端。缺配置关闭。`drop` 为掉落百分比 1–100，`costs` 按星级列出 2–5 档消耗（每档 1–9999），`attack`、`defense` 为每星加成 1–100。沿用角色成就 JSON `Artifact`，无需迁表；勿将星级上限调低至已有角色星级以下。1249 `{action:info|combine|upgrade|equip|unequip,stars,cost}`，查询只需 action，变更回传当前星级，锻造另校验消耗。1250 `{stars,max,fragments,equipped,cost,attack,defense,drop,msg}`，满星 cost 为 0，关闭时仅返回 msg。掉落推送 1250，操作成功同步属性。

G102 部署须同步 `server/configs/caravan.yaml`，重启服务端并更新 Godot 客户端。缺配置关闭。`capacity` 1–99，`markets` 至少两站，`goods` 1–3 种，每站基价 10–90000。货物 ID 存入角色 JSON `cargo`，与金币一并保存，无需迁表；有库存时勿删除或更名 ID。1247 `{action:info|buy|sell,map,day,id,price,held}`，查询只需 action，交易回传地图、日期、货物 ID、对应单价与持有量；1248 `{market,map,day,gold,capacity,used,rows:[{id,name,buy,sell,held,dest,best}],msg}`。服务端按当前地图复核，成功同步背包。

G101 部署须同步 `server/configs/wanted.yaml`（`step` 每次加赏额，`cap` 为其正整数倍且 ≤ 100000000），重启服务端并更新 Godot 客户端。缺配置关闭。角色 JSON `wantedGold/wantedRev` 与对方金币同事务保存，无需迁表。1245 `{action:info|fund,page,target,rev,step}`，页码从 0 起，每页 3 人，加赏须回传实体 ID、赏池版本和单次金额；1246 `{page,pages,total,gold,step,cap,rows:[{id,name,level,pk,pool,rev,mine}],msg}`。无客户端领奖请求，击杀结算同步背包及系统消息。

G100 部署须同步 `server/configs/vault.yaml`（`daily` 1–100、`chance` 三关概率各 1–100、`loot` 三档递增正整数且最高 100000），重启服务端并更新 Godot 客户端。缺配置关闭，沿用角色成就 JSON `Heist` 与金币一起保存，无需迁表。独立于仓库 1073–1076。1243 `{action:info|start|bypass|disarm,day,played,step}`，除查询外回传服务端日期、已用次数和关号（0 空闲，1–3 进行中）。1244 `{day,week,daily,chance,loot,played,step,score,best,gold,msg,tier?,bonus?,gain?}`，`week` 为周一日期，`best` 为本周已奖金额，结算额外返回档位 1–3、周奖增量和含周奖总收益，并同步背包。

G99 部署须同步 `server/configs/dice.yaml`（`daily` 1–100 局、`wagers` 三档递增正整数且最高 10000、`bonus` 1–100%，最低档额外奖励至少 1 金币），重启服务端并更新 Godot 客户端。缺配置关闭，沿用角色成就 JSON 的 `Dice` 字段，与金币一起保存，无需迁表。1241 `{action:info|roll,day,round,wager}`，掷骰须回传服务端日期、下一局号 `played+1` 和押注。1242 `{day,daily,wagers,bonus,played,streak,gold,msg,mine?,npc?,delta?}`，成功掷骰才返回双方点数与金币净变化，另同步背包。

G98 部署须同步 `server/configs/expedition.yaml`（三条路线 `name,fee,seconds,gold,essence`，顺序为永久槽位 ID），重启服务端并更新 Godot 客户端。启用精灵时配置必需；沿用角色精灵 JSON `expeditions`，无需迁表，出发时固定时长与奖励。复用 1129 `{action:info|unlock_trip|dispatch|claim_trip,id:槽位1–3,level:该槽serial,fee:解锁金币或派遣伙伴ID或领取时0}`；伙伴 1–4 为宠物，5 为佣兵。1130 新增 `expedition:{routes,trips,available,now,gold}`，`ready` 与 `now` 均为服务端 Unix 秒，失败返回 `msg` 和最新状态。

G97 部署须同步 `server/configs/guildauction.yaml`（`tpl,count,start,step,seconds`）并重启服务端、更新 Godot 客户端。缺失或无效阻止启动；SQLite 自动新增 `guild_lots` 和退盟保护触发器，沿用 `guild_spent`。在拍规则随拍品保存，勿移除未结算物品模板。默认地图每 2 秒处理最多 10 件，到期删除与邮件同事务，重启补结算。1240 `{guildId,lot,price}` 必须回传下一口价；1095 新增可选 `lots:[{lot,tpl,name,count,price,next,step,bidder,left}]`（left 为剩余秒数），1096 返回结果。

G96 部署须同步 `server/configs/fashion.yaml`（`gold` 为前三名金币，依赖 `wardrobe.yaml`，保留参赛时装 ID），重启服务端并更新 Godot 客户端。缺配置或非 SQLite 关闭。自动新增 `fashion_entries`、`fashion_votes`、`fashion_clock`，榜单刷新时补结算，清榜与邮件同事务。1238 `{action:info|enter|vote,week,costume,entry,page}`，报名传时装 ID、投票传作品编号，均须回传周一日期 week。1239 `{week,gold,entered,voted,page,more,rows:[{entry,name,costume,votes,mine}],msg}`，entered 为报名时装 ID，voted 为已投作品编号，0 表示未操作；页码从 0 起，每页 10 条，出错时以 msg 为准。

G95 部署须同步 `server/configs/housing.yaml`（`seconds`、三档 `tiers`、六件 `furniture`，列表顺序为永久 ID，不要重排），重启服务端并更新 Godot 客户端。缺配置或非 SQLite 时关闭。沿用 farms JSON 存住宅，角色 Garden 存休息效果，与金币同事务保存，无需迁表。1236 `{action:info|buy|place|remove|rest,id,peer}`，id 为目标档位或家具编号（从 1 开始），peer 仅 info 可填好友名。1237 `{house:{tier,owned,placed},tiers,furniture,seconds,left,bonus,peer,friends,gold,msg}`，家具位图从最低位起，访客仅见已摆家具；left 为剩余秒数，失败可仅返回 msg。

G94 部署须同步 `server/configs/duel.yaml`（`seconds` 邀请秒数，`wager` 单方赌金，0 仅免费），重启服务端并更新 Godot 客户端。缺配置或非 SQLite 关闭。角色 JSON 新增 `duelWins,duelLosses`，无需迁表，双方记录和金币同事务保存。1234 `{action:info|invite|accept|cancel,target,token,gold}`，target 为地图实体 ID，应战与取消须回传邀请 token 和原赌金。1235 `{phase:setup|incoming|waiting|win|loss|closed,target,name,token,seconds,wager,gold,wins,losses,rounds?,msg?}`，rounds 依次为初始和每回合结束时的 `[己方血量,对方血量]`。邀请不预扣，结算时复查距离和余额。

G93 部署须同步 `server/configs/teamraid.yaml`、重启服务端并更新 Godot 客户端。缺配置关闭团队副本。SQLite 自动新增 `teamraid_clear`，每角色的通关周与奖励邮件同事务写入。复用 1121 `{action,check,fee,raid?:true}`（info/open/confirm/decline/start/leave），1122 新增 `raid,locked,boss,loot,form` 可选字段，`wave/waves` 表示阶段；普通副本不传 raid。沿用邮件通知与领取协议。

G92 部署须同步 `server/configs/trial.yaml`、重启服务端并更新 Godot 客户端。缺配置关闭。角色 JSON 新增 `trialBest`，无需迁表。1232 `{action: info|enter|leave}`，1233 `{wave,remaining,best,count,breakSec,gold,exp,rewardCap,msg?}`，场外 wave 为 0；入场、击杀和换波由服务端推送，退出沿用地图切换。金币与经验场外显示基础值，场内显示该波奖励。

G91 部署须同步 `server/configs/cardalbum.yaml`、重启服务端并更新 Godot 客户端。依赖 `codex.yaml`，缺卡牌配置关闭。复用角色图鉴 JSON 的 `cards`（怪物模板 ID → `stars,copies`），无需迁表。1159 查询，1231 `{id,target}` 收录或融合（目标星级 1–3），均返回 1160 新增 `album:{rules,names,cards,bonus}`；成功另同步属性。掉落直接入图鉴，不占背包。

G90 部署须同步 `server/configs/pet.yaml`、服务端与 Godot 客户端。启用精灵时配置必需，名称顺序对应存档 ID，不要重排。复用角色精灵 JSON，无需迁表。1129 `action` 新增 `pet_hatch`、`pet_feed`、`pet_follow`、`pet_rest`（`id` 1–4，喂养校验 `level` 和 `fee`）；1130 新增 `pets:{collection:{eggs,levels,active},rules,bonus}`，与精灵蛋独立。

G89 部署须同步 `server/configs/raceseason.yaml`（缺失或非法配置阻止启动），备份 SQLite 后重启自动创建 `race_seasons`、`race_clock`，并更新 Godot 客户端。沿用 1126 坐骑请求，1127 `race.season` 新增 `{month:"YYYY-MM",score,rules:{points:[金,银,铜],tiers:[{need,gold}]}}`。完赛按服务端计时入账；启动及榜单刷新时按结算时配置补发已结束月份，邮件和清账同事务，改档位请避开待结算赛季。

G88 部署须同步 `server/configs/wheel.yaml`，重启服务端并更新 Godot 客户端；缺失或非法配置阻止启动。`limit` 含免费次数，8 个奖项按顺时针排列，唯一 `jackpot` 为保底奖。次数、日期和保底随角色成就 JSON 保存，无需改表。1229 `{action:"info"}` / `{action:"spin",used,fee}` → 1230 `{rules,used,gold,misses,winner,msg}`，`winner` 从 0 开始，-1 表示未发奖。服务端校验已用次数和报价，结算成功另发背包及相应经验同步。

G87 部署须同步 `server/configs/wall.yaml` 并更新 Godot 客户端；缺文件或无效配置阻止启动。备份 SQLite 后重启自动新增 `wall_posts`、`wall_likes`、`wall_usage`；扣金、配额与留言/赞同事务保存。`blocked` 为服务端禁词子串，匹配忽略大小写、全角 ASCII 差异、空格与标点，另拒绝空白、纯符号和不可打印内容。1227 `{action:"info"}` / `{action:"post",text}` / `{action:"like",id}` → 1228 `{rules,posts,likes,rows:[{id,name,text,stamp,likes,mine,liked}],msg}`，posts/likes 为今日已用次数；不可用时仅返回 msg，成功扣费另发背包同步。

G86 部署须同步 `server/configs/firstclear.yaml`，重启服务端并更新 Godot 客户端。缺文件关闭领取；ID 1–64 永久保留，不得重用或重编号。角色 JSON `achievements.FirstClaimed` 位图与奖励同时保存，`SecretWon` 保留秘境通关，无需迁表。兼容已有通关记录，旧秘境周最佳已清零的需再通关一次。沿用 1155 `{action:"info"}` 查询、`{action:"first",id}` 领取；1156 新增 `best`（万魔塔最高层）、`first:[{id,kind,name,floor,gold,exp,clear,claimed}]`，结果见 `msg`，成功另同步背包与经验。顶层 `claimed` 仍仅表示每日福利领取成功。

G85 部署须同步 `server/configs/follow.yaml`（`distance: 2`，范围 1–4；`leash: 24`，须大于 distance 且不超过 32，单位为格），重启服务端并更新 Godot 客户端。缺文件关闭功能，状态不持久化，无需迁表。1225 `{enabled:bool}` 只请求开关；服务端按队伍和地图确定队长、路线与步速，1226 `{enabled,msg,move?}` 推送本人状态和路径（move 沿用 1008 快照，省略 path 表示停步），旁观者沿用 1009。

G84 部署须同步 `server/configs/achievshop.yaml`，重启服务端并更新 Godot 客户端。缺文件关闭商店；称号 ID 61–64 为永久保留位，不可复用或移除（否则对应称号和加成不可用）。角色 JSON `achievements.Unlocked` 低 60 位计算累计点，`PointsSpent` 记录消费，与称号或背包同时保存，无需迁表。1123 新增 `{action:"buy",id}`；1124 新增 `shop:{balance,lifetime,tier,tiers,offers:[{id,tier,cost,gems,title,defense}]}`，`rows` 中 `metric:"shop"` 表示兑换称号，`done` 表示持有。兑换结果见 `msg`，成功另同步背包或属性。背包满、死亡或交易中不扣点。

G83 部署须同步 `server/configs/skillpreset.yaml`（`combat_seconds: 4`，范围 4–60 秒，缺文件关闭功能），重启服务端并更新 Godot 客户端。角色 JSON `achievements.SkillBar` / `SkillPresets` 持久化，无需迁表。1223 `{action,slot,bar}`：`info` 查询，`save` / `swap` 指定 `slot` 1–3；保存可传本职业技能排列 `bar`（四格，末尾补 0，省略则保存当前顺序），符文取自服务端。1224 `{ok,msg,bar,rows:[{bar,masks,active}]}`，每格符文位按强攻、迅捷、凝神、会心从低到高。登录及切换时 1042 增加 `bar`，切换另同步符文库存与槽位。

G82 部署须同步 `server/configs/preset.yaml`（`name_limit: 8`，范围 1–8 字，缺文件关闭功能），重启服务端并更新 Godot 客户端。角色 JSON `achievements.Presets` 持久化，无需迁表。1221 `{action,slot,name}`：`info` 查询，`save` / `swap` / `rename` 指定 `slot` 1–3，改名另传 `name`；1222 `{ok,msg,limit,rows:[{name,count,score,active}]}` 返回三套状态。评分为保存时的装备评分之和。成功切换另同步背包、属性及翅膀变化。

G81 部署须同步 `server/configs/trust.yaml`（`minutes: 30`、`fee: 100`、`arena_exp: 150`），重启服务端并更新 Godot 客户端。缺文件关闭功能，费用变更须重新保存。北京时间每日最多结算一次，全部跳过也计入，当天重登或修改计划不重跑，不补往日。共用日常领取、竞技场免费次数和塔扫荡额度。角色 JSON `achievements.Trust` 与离线收益一起保存，无需迁表。1219 `{action:"info"}` 查询或 `{action:"save",mask,fee}` 保存（1 日常、2 竞技场、4 万魔塔，按位组合，0 关闭）；1220 `{mask,fee,minutes,arenaExp,day,results,paid,msg}` 回复或登录结算推送，`results` 按上述顺序列出上次结果，`paid` 为总扣费。

G80 部署须同步 `server/configs/guildpin.yaml`（默认 `limit: 100` 字、`hours: 48` 小时；缺失或无效时启动失败），重启服务端自动迁移 SQLite `guild_pin`、`guild_members.pin_read`，并更新 Godot 客户端。1218 `{guildId,action}`：`publish` 带 `text`，`read` 带公告 `id`，`promote` / `demote` 带成员 `target`；1096 返回结果，1095 战盟同步新增 `pin`（`limit,hours,id,author,text,remaining` 秒、`readers` 已读成员 ID；无有效公告时 `id=0`）。过期以服务器时间为准，旧记录在替换或解散时清除。

G79 部署须同步 `server/configs/chain.yaml`，重启服务端并更新 Godot 客户端。缺文件关闭功能。角色 JSON 新增 `chain`，无需迁表。1216 `{action:"info"}` 查询，`{action:"claim"|"skip",date,ring}` 指定日期和当前环号（1–10）；1217 返回或推送 `{date,done,count,skipped,skip,bonus,gold,rings,msg}`，`skipped` 最低位对应第一环。只累计当前环服务器事件，不追溯。

G78 部署须同步 `server/configs/titlewall.yaml`，重启服务端并更新 Godot 客户端。按已解锁的可佩戴称号数取最高档（3/8/15/25 枚分别 +2/5/9/15 物防），可叠加佩戴属性，临时头衔不计；缺文件不加成。沿用成就存档和 1123 `{action:"info"}` / `{action:"equip",id}`（0 卸下），1124 新增 `wall:{owned,total,defense,tiers:[{count,defense}]}`，来源沿用 `rows`。无需迁表。

G77 部署须同步 `server/configs/travel.yaml`，重启服务端并更新 Godot 客户端；缺文件关闭。每张支持普通传送的共享地图有一个旅行点（TMJ 出生点），沿用角色图鉴到访记录，角色 JSON 新增 `travelReadyMs`，无需迁表。1214 `{}` 查询或 `{mapId}` 传送 → 1215 `{moved,msg?,gold,cooldownSec,remaining,points:[{mapId,name,minLevel,fee,current,unlocked}]}`，剩余时间单位为秒。服务端校验目标、到访、存活、等级、非副本、余额和冷却；成功扣 `gold`（默认 300），开始 `cooldownSec`（默认 60 秒）全点共享冷却，随后走原跨图同步。普通传送 1049 仍按原价和等级开放，可用于首次到访。

- [x] G197 收件箱：一键领取前预览全箱可领封数、金币、物品件数与保留封数，按当前背包模拟，实际领取时重新核算。附件显示名称、数量、强化和词条；正文与已领邮件临期变色提醒，未领附件不过期。

G76 部署须同步 `server/configs/mail.yaml`，重启服务端并更新 Godot 客户端，无需迁表。`expiryDays` 默认配置 30 天（0–3650，0 或缺文件关闭过期清理），查询收件箱时按发件时间清理过期正文和已领邮件；未领取的附件（含交易行结算）永不自动删除。1082 → 1083 新增全箱 `unread`，列表显示最多 50 封。1084 保留 `{mailId}` 单领或纯文字已阅，新增 `{action:"claimAll"}`、`{action:"deleteRead"}`；1085 返回 `ok,msg` 和非零的 `claimed,skipped,deleted`。一键领取遍历全箱，从新到旧按整封试放，放不下的留待下次，继续领取其他邮件；成功后同步背包。删除已读只删已读且无待领附件的邮件。

G75 部署须同步 `server/configs/mountskin.yaml`，重启服务端并更新 Godot 客户端；角色 JSON `mounts` 新增 `skins` 位图和 `dye`，无需迁表。缺文件关闭，保留存档；配置 1–4 色，永久 ID 1–64 不复用，`tint` 为六位 RGB。坐骑 → 染色：1126 `{action:skin_unlock,id,fee}` 按服务端报价一次性扣金币，已收藏的配置项逐项累加防御（步行也有效）；`{action:skin_equip,id}` 免费切换，0 恢复原色。1127 增加 `skins:[{id,name,tint,gold,defense,owned}]`、`dye`、`skinDefense`；1127、1128 和 AOI 入场的 `mountTint` 空或缺省表示原色。同步部署，不新增模型。

G74 部署须同步 `server/configs/bossalert.yaml`、重启服务端并更新 Godot 客户端；SQLite 自动迁移新增 `boss_alerts`。`warningSec` 默认配置 300 秒（1–3600），缺文件关闭。菜单 → Boss 刷新表；1212 `{}` 查询或 `{id,enabled}` 设置（id 取自 1113），1213 `{warningSec,ids,msg?}` 返回本角色订阅快照。每轮首次进入提醒窗口时按当时订阅名单发送，短冷却在倒计时开始后即提醒，错过窗口的订阅从下一轮生效。在线用 1051 `event` 私推，离线发无附件系统邮件。与原有刷新当刻的本地提醒开关独立。

G73 部署须同步 `server/configs/gearscore.yaml`、重启服务端并更新 Godot 客户端；缺文件关闭，无需迁表。1026 新增 `gearScore` 开关、背包和已穿装备 `score`、背包装备 `scoreDelta`（相对当前同部位，空位按 0）。1210 `{action: sort|best}` → 1211 `{ok,msg}`，成功后推 1026，换装另推属性。排序按全部已开格降序，同分稳定，非装备在后、空格最后。一键最优只换满足等级、职业、属性且严格升分的装备，同分优先原穿戴、再按背包格序。单件评分按物攻均值、魔攻、双防、生命、魔法、翅膀增减伤、强化、追加、镶嵌、卓越、幸运加权，不计算套装联动，不等同于角色战力变化。

G72 部署须同步 `server/configs/afkreport.yaml`、重启服务端并更新 Godot 客户端。`history` 默认 10 条（1–30），缺文件关闭；角色 JSON 新增 `afkHistory`，无需迁表。1208 请求 `{action: start|stop|history}`，1209 返回 `{action,history?,msg?}`，最新记录在前。服务端按挂机时间段统计 `end`（Unix 秒）、`seconds`、`xp`（加成后授予经验）、`gold`（拾取金币）、`drops`（拾取物品件数）、`kills`（击杀怪物）、`deaths`；不扣除消耗，不重复发奖。跨图或退出也结束记录，可从历史查看。

G71 部署须同步 `server/configs/combo.yaml`、重启服务端并更新 Godot 客户端。缺文件关闭；角色 JSON 新增 `comboBest`，无需迁表。普攻或技能直接命中后 3 秒内续击，可换目标；同次群攻只计一次。第 3 / 5 / 10 击起分别增伤 5% / 10% / 20%，取最高档，不叠加。未命中、毒伤跳字、反伤不续击；超时、死亡、跨图或重登重置当前连击。服务端 1016 伤害包可选 `combo:{hits,best,bonus,windowMs}`（bonus 为百分数），本人 HUD 按包显示并倒计时，无新增请求。

G70 部署须同步 `server/configs/streak.yaml` 并重启服务端，配套更新 Godot 客户端；缺文件关闭，角色 JSON 存档，无需迁表。菜单 → 竞技场 → 首胜连胜。上海时间每日 00:00 刷新首胜（3000 金币），连胜跨日保留；每轮达 3 / 5 / 10 胜自动加 2000 / 5000 / 12000 金币，可与首胜叠加。竞技场败北、组队副本团灭、超时或主动退出中断连胜；掉线留座按全队结果结算，扫荡不计。历史最佳前五每 5 分钟刷新，同分同名次。1206 `{}` 只读查询，1207 `{msg?,current,best,first,claimed,milestones:[{wins,gold}],board:[{rank,name,best,…}]}`；结算推个人通知，奖励另推背包同步。

G69 部署须同步 `server/configs/honor.yaml` 并重启服务端，配套更新 Godot 客户端；缺文件关闭，角色 JSON 存档，无需迁表。菜单 → 竞技场 → 荣誉商店。竞技场胜利结算成功 +10；战盟战有效击杀 +15，周日攻城模式改为 +25（不叠加，当前服务端启用攻城模式）。累计荣誉达到 0 / 100 / 300 / 800 / 2000 晋升新兵、卫士、骑士、统领、元帅，兑换只扣可用余额。每次兑换一件，按物品模板每周限购，上海时间周一 00:00 重置。1204 `{action:view|buy,id}`，1205 `{ok,msg,balance,earned,tier,ranks,offers,arena,war,siege}`，tier 从 0 起，offers 含 `{id,name,cost,limit,left}`；购买成功另推背包同步。

G68 部署须同步 `server/configs/lfg.yaml` 并重启服务端，更新 Godot 客户端，无需迁表。队伍 → 招募：当前公共地图内，单人或未满队队长可发布；最低等级为 1 至本人等级。单人自动匹配同活动且满足门槛的招募，也可与排队者配对（先到者转为队长招募）。每人一条，发布与排队相互替换，默认 300 秒到期，切图、下线或重启清除。缺文件关闭。1202 `{action:view|post|queue|join|cancel,activity,minLevel,id}`，1203 `{ok,msg,activities,rows,queue,seconds,capacity}`。加入或匹配仅向申请者发送 1058，须在 30 秒内且招募有效时用 1059 确认，1061 同步队伍；不预留席位。

G67 部署须同步 `server/configs/affix.yaml` 并重启服务端，配套更新 Godot 客户端，无需迁表。以 2026-01-05 为首周，上海时间每周一 00:00 按列表循环，入场锁定至退出。魔物生命、攻击（含伤害区间）在原难度倍率后加成；每层或副本通关的金币和经验（含首通金币）再乘 `(100 + reward) / 100`，每步向下取整。不影响扫荡、击杀掉落、宝石数量或门票。缺文件则关闭词缀。S2C 1115 / 1122 / 1189 状态新增 `affix:{name,hp,attack,reward}`，数值均为加成百分比，无新请求。

G66 部署须同步 `server/configs/rune.yaml` 并重启服务端，配套更新 Godot 客户端。技能 → 技能符文：本职业已学物理或魔法攻击技能（不含普攻）各有强攻、迅捷、凝神、会心四槽。每次击杀怪物有 5‰ 概率直接获得随机绑定符文，也可用 120 装备精华（211）兑换指定一种，卸下免费返还。默认技能倍率 +12%、冷却 −10%、耗蓝 −20%（向下取整，最低 1）、暴击率 +6 个百分点；同一技能四槽齐全再加 8% 倍率（共 +20%）。库存与槽位保存在角色 JSON，无需迁表。

协议：1200 `{action:"view"}`、`{action:"buy",kind}`、`{action:"equip"|"unequip",skill,kind}`。1201 返回 `ok,msg,balance,cost,set,effects,stock,skills:[{id,name,learned,mask}]`，掉落主动推送。`kind` 顺序为 `damage,cooldown,mana,crit`，对应两个数组及 mask 低四位。购买后发 1026，装卸后发 1042（新增实际 `mp,cdMs`，`cooldownMs` 为剩余时间）。

G65 部署须同步 `server/configs/salvage.yaml` 和 `server/configs/items.yaml` 并重启服务端，客户端同步 `assets/catalog.json`。背包 → 分解：白装每件 2 + 强化等级，蓝装（+7 至 +9）每件 8 + 强化等级，蓝装默认保护。排除穿戴中、翅膀、+10 及以上、幸运、卓越、追加、镶嵌、元素、保底或重铸状态装备。精华为背包物品 211（99 一组），可换祝福、灵魂、生命宝石及幸运符。调整价格时注意商店买装备 → 分解 → 兑换卖店的套利风险。1198 `{action:"view"}` 查询，`{action:"break",token,slots,blue}` 确认分解，`{action:"buy",token,tpl}` 兑换一件；1199 返回 `ok,msg,token,balance,protected,pieces,shop`，变更成功后发 1026。报价过期、交易中、死亡、空间不足或保存失败不扣物品。

G64 部署须同步 `server/configs/element.yaml` 并重启服务端，缺失或无效将阻止启动。已装备武器详情 → 附魔（或强化 → 元素附魔），主手武器可选火、冰、雷、毒，首次和切换各付 5000 金币，同元素不可重复购买。附魔以 `element:<key>` 随武器保存在 `exc` 中，不算卓越、无需迁表。玩家对匹配弱点的怪物伤害在减伤前增加 25%（向下取整，至少增加 1），未列出、属性不符及 PvP 无加成。1026 `equip[].attune` 下发费用、倍率、弱点名单及报价 token；1196 `{element,token}` → 1197 `{ok,msg}`，成功后以 1026 刷新。1016 `element` 仅在克制命中时下发，用于飘字染色。

G63 部署须同步 `server/configs/guildraid.yaml` 并重启服务端（缺失或无效会阻止启动）。复用战盟物资与日限额 JSON，无需迁表。战盟 → 远征，每人每天 3 次，换盟不刷新次数；北京时间周一 00:00 重置首领和个人周贡献，跨日可点刷新。服务端按出手前血量三等分，伤害为 `min(1200, 400 + 等级 + max(物攻, 魔攻))` 的 100% / 85% / 70%，仅实扣计入贡献。每盟每周个人达到 500 / 3000 / 7500 各自动寄送一档宝石，击破 60000 血首领另加 180 战盟资金，可用于技能和竞标，不增加战盟等级。1195 `{guildId,day,hit}` 使用 1095 `raid.day` 与当日下一次序号；1095 新增 `raid`、成员 `raidDamage/raidHits`（缺省 0），结果走 1096。

G62 部署时同步 `server/configs/pity.yaml`、`items.yaml`、`shops.yaml` 并重启服务端，客户端同步 `assets/catalog.json`。缺少 pity.yaml 时关闭保底与幸运符。装备强化每连续失败一次，下次成功率加 10 个百分点，失败 4 次后下次必成；仍按 upgrades.yaml 降级，任何强化成功都清零（含祝福宝石）。追加、镶嵌和卸孔不影响计数。商店 2 出售幸运符（210，3 万金币），可在强化时勾选一张，本次加 15 个百分点，最高 100%，失败也消耗。已必成不可用。1045 增加可选 `useCharm`，1046 结果不变，1026 下发 `pityRules` 与装备 `pity`（缺省 0）。

G61 部署时同步 `server/configs/quiz.yaml` 并重启服务端；缺失时关闭答题。题库按北京时间每日轮换，请在零点换题库，避免改变进行中的题目。日常 → 答题，启动后每题独立计时（关闭或重登不重置），答对得 100 分 + 剩余秒数 + 10 × 此前连续答对数。答错清空连对，不扣分。完成五题后当日可领一次基础金币和经验，各加当日积分。每次答对即计入周榜，周一零点重置，约 5 分钟刷新。协议 1193 `{action:info|start|answer|claim,day,index,choice}`（题号、选项从 1 开始），1194 返回进度、当前题目、剩余秒数、奖励与周榜。

G60 部署时须随服务端同步 `server/configs/merc.yaml` 并重启；缺失时关闭功能，保留角色 JSON 契约。配置行序为永久档位 ID。角色属性 → 佣兵，每人限一名。招募含当日薪酬，北京时间零点停战，手动续薪当日生效（不补扣，忠诚 +10）。命中普通战斗目标中的怪物时每 2 秒最多协击一次，伤害并入该次命中，不打玩家和可捕获坐骑。每 10 次升一级（上限 20，忠诚 +2），每级追加基础伤害 5%，每 5 忠诚追加 1%。随主人阵亡时忠诚 -15，复活需金币；解雇清空进度。协议：1191 `{action: hire|wage|revive|dismiss, tier, fee}`；1024 `merc`/`mercMsg` 返回契约、报价和错误；AOI 快照 `mercTier`，1192 `{id,tier,x?,y?}` 同步出战、撤下与协击目标。
- [x] 开源整理（去生产地址、MIT 许可、README 与截图）

### 进行中 / 待做

- [x] G211 宠物成长：精灵 → 宠物，可选喂养 1 级或批量到下一生命被动（不超过满级），预览等级、防御、生命与金币费用或缺口。批量按逐级总价一次结算。收藏加成不需跟随，集齐四只另加 20 生命。验收 `tests/pet_verify.gd`。
- [x] G212 坐骑：常规坐骑与马厩均按当前装备比较移速和防御；马厩显示空位、今日剩余捕获数和材料消耗。靠近野生坐骑提示距离、削弱门槛和捕捉概率。验收 `tests/mount_verify.gd`。
- [x] G214 日常 → 钓鱼：显示同图最近钓点的距离与抛竿范围，异图提示换图，可刷新位置。渔获手册按历史纪录统计收集进度，列出各鱼种重量范围；出售、烹饪不影响收集。大赛与月榜说明计分、同重排序和领奖方式。验收 `tests/fishing_verify.gd`、`tests/fishcontest_verify.gd`、`tests/fishseason_verify.gd`。
- [x] G213 精灵陪伴：进化预览当前等级下的下一阶加成、等级缺口和宝石消耗；孵化区分免费破壳、同类提质和放生换精华；竞技显示出战精灵、匹配与次数重置提示，可手动刷新。验收 `tests/sprite_verify.gd`、`tests/spritearena_verify.gd`。
- [x] G216 家园种植：按服务器时间本地逐秒倒计时，成熟即更新操作；自家一键收获按地块逐次确认，失败停止。好友地块标示可帮浇、已帮浇和今日剩余次数。验收 `tests/farm_verify.gd`、`tests/farmhelp_verify.gd`、`tests/farmseason_verify.gd`。
- [x] G210 组队可玩性：招募大厅明确空位/等级状态，普通组队入口固定到组队副本；就绪检查显示出发规则与倒计时，副本大厅展示战利品模式预览。验收 `tests/lfg_verify.gd`、`tests/party_dungeon_verify.gd`。

- [x] G173 Trade disconnect hotfix: pre-login connection failures silently reset trade state; active trades still show the disconnect result. Regression coverage in `client/godot/tests/trade_verify.gd`.
- [x] G168 Loot/economy pacing audit: server-config source/sink review and potion shop correction (101/102: 20 -> 10 gold); see `docs/G168-ECONOMY-AUDIT.md`.
- [x] G158 模型库存审计：怪物/NPC/职业装备/地图道具盘点与补模优先级
- [x] G159 CC0 怪物替换：Quaternius/KayKit 模型、区域映射与四段动画验收
- [x] G161 CC0 场景与随从：KayKit 城镇、地牢道具，Quaternius 四档坐骑、四宠物与四精灵（`tests/cc0_props_verify.gd`）
- [x] G162 模型瘦身：删除 22 个已无代码/JSON/场景/transition_resources 引用的旧 Tripo 模型（节省 84.72 MiB）
- [x] G165 天空之城（Icarus）：勇者大陆传送使者 (53,63) → Lv140、9000 金币，抵达云桥南侧安全区 (36,80)，到访后解锁快速旅行。云端传送使者 (39,80) 提供两段支线（Lv140 / 141）和免费返城。九座浮岛共 9 组 25 只怪，复用 Lv140 / 142 / 146 模板，外观为 CC0 羽卫、星魂与飞龙。验收：`tests/icarus_verify.gd`。
- [x] G167 战斗手感（仅 Godot 客户端）：按服务端伤害反馈分级闪光与模型后仰，目标血条显示四等分刻度和掉血残影；技能按实际 ID 表现（含魔剑士），多重箭朝向目标。挂机击杀后在原巡逻区内接续索敌，不覆盖新锁定。设置 → 挂机可分别调整红蓝药阈值（10%–90%，低于时触发）。验收：`tests/combat_polish_verify.gd`、`tests/skill_vfx_range_verify.gd`。
- [x] G169 社交：组队大厅副本/世界首领一键入队（自动匹配仍需确认），战盟页同地图招募（盟主发布 5 分钟、可撤销），好友上线提示与同地图快捷组队，队伍/战盟快捷语（自定义槽位共用）。验收 `tests/social_verify.gd`。
- [x] G170 副本机制：血色城堡每 15 秒、恶魔广场每 10 秒补波，狂袭/疾行精英交替预警；万魔塔普通层 20 秒内清场可阻止增援。首领半血召唤（城堡）或狂暴（广场、塔）。活动页预览奖励，开门时在使者附近一键进入；塔通关后可按显示费用重新入塔。验收 `tests/dungeon_verify.gd`。
- [x] G171 移动操作润色（仅 Godot 客户端）：摇杆死区与响应曲线、技能扇区轻微瞄准辅助、拖动取消施法、摇杆与点地寻路互斥、安全区布局与可调触控按钮大小。验收 `tests/hud_mobile_verify.gd`、`tests/scene_polish_verify.gd`。
- [x] G220 任务追踪：已接任务按同图目标直线距离优先，手动追踪及新手引导优先于自动推荐。追踪卡显示寻路状态、方向和距离；任务日志可预览奖励、目标坐标与交付地点（`tests/quest_verify.gd`）。
- [x] G166 新手引导：角色首次登录六步提示（可跳过）、任务寻路与方位距离、日常和任务链入口、复活/满包/升级提示（`tests/onboarding_verify.gd`）。进度仅保存在本机，任务与装备以服务端同步为准。
- [x] G163 CC0 画风统一：色块地表、日光与地牢分区光照、奶油木色圆角登录/HUD/面板、名牌和飘字。`tools/run_godot_tests.sh monster_models_verify mount_verify sprite_verify` 会先补全中断的模型导入。
- [x] G160 CC0 人物替换：KayKit 15 套 NPC、6 套职业、四部位染色与动作验收（`tests/cc0_people_verify.gd`）
- [x] G157 深色石纹面板风格合并
- [x] G155 新地图开放：Atlans（亚特兰蒂斯）
- [x] G156 新地图开放：Tarkan（死亡沙漠）
- [ ] 新地图开放（Icarus 加载图已备，地图未配置）
- [x] G164 魔剑士（7）→ 魔剑圣（8）：150 级完成任务 3 后转职，另有 30/100/200 级试炼。力量强化近战，智力强化魔攻和蓝量；刻纹剑与皮甲起步，可换剑、秘银轻装和恶魔之翼。烈火剑法、雷电术、半月弯刀、魔法盾配合通用突进。组队集齐任意三条不同职业路线获得组合加成。

G164 部署须同步 `server/configs/{classes,skills,items,advance}.yaml`、服务端和 Godot 客户端（含 `assets/catalog.json` 与 KayKit 模型），无需迁表。
- [ ] 剩余怪物 / 道具模型补齐（二代翅膀专属模型等）
- [ ] 真机（手机 / Mac）全面验收与手感调优
- [x] G175 任务指引：主线与支线进度、日志追踪并寻路、小地图与场景的接取 (!) / 交付 (?) / 目标标记、实际路线预览和交付庆祝。日常一键领取已达标任务及随之解锁的活跃宝箱，不代签。验收 `tests/quest_verify.gd`、`tests/daily_verify.gd`。
- [x] G178 PvP：竞技场显示匹配范围、镜像时限、转生与战力差、首胜及连胜下一档金币；开启野外 PK 需确认，关闭一键生效。附近玩家菜单可观看最近 60 秒切磋回放，参战者可一键免费再邀，不沿用赌金。验收 `tests/pvp_verify.gd`、`tests/party_verify.gd`。
- [x] G179 伙伴成长：精灵 → 宠物预览喂养与自动进化；坐骑 → 坐骑进阶预览材料、概率和属性。每只宠物 4/7/10 级、每匹常规坐骑 3/6/10 星依次解锁强身、坚韧、不屈（基础生命上限 +5/+10/+15）；两套各集齐四种再自动 +20，无需出战。HUD 上下骑、唤宠/换宠跳过远征伙伴。验收 `tests/pet_verify.gd`。
- [x] G177 战盟日常：捐献、远征、战图、宴会参与清单及最低档一键捐献；成员按在线与今日参与项目数排序。首领周重置、日常重置及拍卖倒计时，最后五分钟游戏内提醒。新成员可编辑入盟问候后发送。验收 `tests/guild_daily_verify.gd`、`tests/guild_ui_verify.gd`。
- [x] G182 世界首领与活动：菜单 → Boss 查看每日北京时间场次、撤离倒计时、伤害门槛和分档邮件奖励；存活期间可直接传送（同图免费，跨图沿用地图等级与费用），实时榜显示个人/战盟贡献。活动日程汇总首领、限时增益和副本倒计时。验收 `tests/boss_verify.gd`、`tests/worldboss_verify.gd`。
- [x] G180 登录连接：直接填写 ws:// 或 wss:// 地址，成功登录后本机记住账号和最近 5 个服务器（不保存密码）。连接显示 10 秒进度，区分地址无效、拒绝或不可达、超时；「重连」只建立连接，不自动提交密码。验收 `tests/preload_login_verify.gd`。
- [x] G181 技能树：按职业与已学技能推荐群攻、爆发、续航顺序，逐项预览单目标 DPS、耗蓝与符文选择。脱战后一键调整技能栏或恢复职业默认顺序，不覆盖三组预设、不改符文、不重置技能等级或退金。验收 `tests/skill_build_verify.gd`、`tests/skills_panel_verify.gd`、`tests/skillpreset_verify.gd`。
- [x] G174 战斗音效与升级反馈：暴击、技能命中、死亡、拾取、升级分层音效及限幅；金星螺旋、细光柱、扩散地环、彩纸与 LEVEL UP 飘字取代罩身光效。验收 `tests/combat_audio_verify.gd`、`tests/level_up_verify.gd`。
- [x] G176 装备成长：工坊同屏展示强化、洗练与套装进度，预览下一级消耗、成功率和穿戴战力变化，提供下一步建议与材料掉落、购买地点。验收 `tests/equip_growth_verify.gd`。
- [x] G186 成长路线：角色属性 → 战力 · 成长，查看当前练级点与坐标、后续地图和试炼等级、登录期间最近 20 条战力变化；转生预览列出费用缺口、永久收益与重置范围。验收 `tests/rebirth_verify.gd`。
- [x] G187 聊天与社交：频道未读与 @本人 高亮、分频道草稿及快捷语预填；好友上线可同图邀请或跨图查看；屏蔽前确认，举报资料需附截图手动交给管理员。验收 `tests/chat_verify.gd`、`tests/social_verify.gd`、`tests/friend_verify.gd`。
- [x] G209 好友易用性：好友录在线优先且按名字稳定排序，在线好友使用明确的「邀组队」快捷入口；私聊、亲密度、离线时间和屏蔽确认保持清晰。验收 `tests/friend_verify.gd`。
- [x] G189 设置与无障碍：画面页可选低/中/高画质、30/60 FPS；省电临时切到低画质 30 FPS，关闭恢复原选择。三档字号用于设置、NPC 对话、头顶名称和掉落；色弱辅助为背包、装备与掉落添加品质文字。操作页可关受击震动，设置本地保存。验收 `tests/settings_verify.gd`。
- [x] G193 每日清单：菜单 → 日常，同屏查看任务进度、活跃宝箱、七日连签与北京零点倒计时。一键领取包含任务及随之解锁的宝箱，不代签；其他玩法从「更多活动」进入。1110 新增 `resetIn`（距刷新秒数），旧服按本机时间估算。验收 `tests/daily_verify.gd`。
- [x] G192 成就殿堂 → 时装衣柜：查看套装收藏进度与防御，试穿未解锁时装、拖动旋转，点色盘预览染色与光环，点称号切换已获得的称号并查看来源。试染和称号展示仅本地预览，不改变实际穿戴或时装秀作品。验收 `tests/fashion_verify.gd`。
- [x] G183 背包：评分排序、名称或编号搜索、分类与提升筛选；详情星标在本机按角色锁定同款，防止出售、回收、分解和丢弃。背包按当前筛选跨页回收，商店批量卖未强化白装；逐件预览收益并校验背包快照。满包提示回收、扩容及邮件，拾取显示与穿戴装备的评分差。验收 `tests/bag_verify.gd`。
- [x] G184 挂机与离线：设置 → 挂机按等级与战力估算本图练级点，点击寻路、到达后挂机。红蓝药可选节省、均衡、保命或单独微调；挂机拾取可选全部、跳过白装、不拾取，仍受操作页总开关控制。挂机报告可原地续挂；离线收益区分累计计奖时间与单次上限，可稍后领取并原地挂机。验收 `tests/afk_verify.gd`、`tests/offline_rewards_verify.gd`。
- [x] G185 交易行：一口价及摆摊点「行情提醒」查看同款近 20 笔成交单价走势，设置新挂单到价邮件。出售时对比他人在售最低单价（无挂单则参考最近成交），低价二次提示；预览上架费、成交税、邮件到账与净得金币。自己的在售一口价可「重挂」改价续期，重新扣费，旧单同步失效。验收 `tests/market_verify.gd`、`tests/pricewatch_verify.gd`。
- [x] G217 交易行可玩性：行情监控面板补充监控清单、最近成交的参考区间 / 均价 / 最新价与趋势提示；上架前可据历史价格和最低在售价调整价格，费用预览与关注提醒保持可见。避免改动拍卖（G218）和摆摊（G219）。验收 `tests/market_verify.gd`、`tests/pricewatch_verify.gd`。
- [x] G172 loading/perf：移除暖切图固定等待，保留冷资源加载遮罩；完成 CC0 资产体积审计与 FPS/PING 开发开关复核（`tests/preload_entry_verify.gd`、`tests/hud_mobile_verify.gd`）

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

G56 部署时须随服务端同步 `server/configs/bounty.yaml` 并重启；缺失时悬赏功能不启用。入口：日常 → 悬赏。北京时间零点重置任务，保留声望；配置中的任务 ID 不可复用。

G59 部署时须随服务端同步 `server/configs/advance.yaml` 并重启；缺失时不启用（已有进度保留，配置恢复前不生效）。角色属性 → 转职进阶。四条职业路线的基础及进阶形态在 30 / 100 / 200 级自动开启逐阶试炼，亲自击杀非副本怪物 20 / 80 / 200 只后点击进阶。最高已领阶永久提升生命、魔力、物攻、魔攻、双防 5% / 12% / 20%（不累加），名牌显示阶数和职业称号。不改变职业，转生保留，导师转职沿用进度并切换称号。协议：1190 `{tier}` 请求领取；1024 AttrSync `advance` 下发阶段表、进度与徽章，`advanceMsg` 返回结果。进度存入角色 JSON，无需迁表。

G58 部署时须随服务端同步 `server/configs/realm.yaml` 并重启；缺失时不开放。入口：万魔塔 → 秘境钥匙。野外击杀有 3% 概率获得角色绑定钥匙，任选三层之一消耗一把，120 秒内击败 6 只魔物。坚壁、狂怒、灾厄逐层提高难度及通关金币、经验、祝福宝石数量。通关自动结算，8 秒后回城；死亡、退出、断线、超时不退钥匙。个人最高层按北京时间周一零点重置，钥匙保留。协议：1188 `info|enter|leave`（入场带 `tier`），1189 服务端状态及倒计时。

G57 部署时须同步 `server/configs/invasion.yaml` 并重启；缺失时不启用。默认开服 5 分钟后、此后每小时在勇者大陆南门 (50,74) 开启，每分钟一波，第四波为哥布林王。全部击退或满 6 分钟结算。仅入侵怪的实际扣血计入账号贡献，50/500/1500 点分别邮件发放 1/2/4 颗祝福宝石（只发最高档）。全服 HUD 由服务端 `S2C_Invasion` (1187) 每秒推送，无客户端领奖请求。活动进度不跨重启保留。

## 许可

- 代码：MIT，见 [LICENSE](LICENSE)
- `client/art/` 内第三方素材按各自 CC 许可，署名见 `client/art/CREDITS.md`
- 部分模型与图片由 AI 工具（Tripo / GPT / Nano Banana）生成，仅供学习
