# G30 世界首领争夺

**部署同步**：随服务端二进制一起同步 `server/configs/worldboss.yaml` 到运行目录 `configs/worldboss.yaml`，保留整套地图、怪物和物品配置。`server/deploy/deploy.sh` 已打包整个 configs；手工发版也必须检查新文件。缺失配置启动失败。停服后备份 SQLite，再启动迁移（追加 `boss_contests` 表）；旧二进制回滚需匹配旧库版本。同步 Godot 客户端才能显示战榜。没有热加载。旧 `events.yaml` 的 `worldBosses` 仅供兼容，不再启动每小时间隔刷怪。

- 每日上海时间 12:30–13:00、20:30–21:00，左闭右开，每窗最多击败一次。勇者大陆 (50,35)，半径 8 格内死亡 5 秒后满血回地图出生点，保留伤害。双方都在圈内不加 PK 点，圈内死亡不触发红名掉落；`pkPenalty: true` 恢复通常惩罚。安全区、组队、PK 模式及自卫规则不变。
- 按角色首次有效命中锁定战盟。第 2–21 名不同参与者每人增加基础生命的 25%，不抹去已造成的伤害，回巢不回血。实际扣血计分，平分按角色或战盟 ID 升序。最后一击额外 10000 金币，不受 500 伤害门槛限制。其余排名奖励按 `rank` 上界匹配，末档 0 兜底。只在击败时邮寄，超时撤离不发奖。屠魔战盟为上次有战盟获胜时的展示称号，无属性加成。
- G6 `1113` 仍提供地图、坐标和下次刷新；G21 提供时段解析。`1154 S2C_BossContest` 在入场、刷新、结算及有伤害变化时（约每秒）发送 `{id,live,hp,maxHp,minDamage,players,guilds,me,champion,killer}`。榜单各取前十，`me` 不限名次；行 `{rank,name,damage}`。点击顶部血条或菜单 → Boss → 战榜，前往沿用原寻路。选中目标时目标框优先。`1017 EntityDie` 新增可选 `respawnSec`，缺省沿用 3 秒。无新增客户端指令。
- 完整结算榜与邮件在一个 SQLite 事务内，以 `(boss,opening)` 去重。重启恢复最近结果与称号；未结算战斗的血量、积分及失败重试只在内存中，窗口内重启会重新开战。建议错峰维护。

验证：`cd server && go test ./...`。Godot 4.2.2 先 `--headless --path client/godot --import`，再 `BOSS_SHOTS=/absolute/existing/dir xvfb-run -a godot --path client/godot --audio-driver Dummy --rendering-method gl_compatibility --script res://tests/worldboss_verify.gd`。截图由模拟服务端帧驱动，不是线上战斗。
