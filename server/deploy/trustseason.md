# G154 托管赛季

同步 `server/configs/trustseason.yaml`（保留 `trust.yaml`），重启服务端并更新 Godot 客户端。`gold` 为前三名邮件金币，须为三个非递增整数（1–1000000）。缺少配置仅停用赛季计数、查询和发奖，离线托管仍可用。调奖前先结清旧月。

复用 SQLite `weekly_speed` / `weekly_speed_clock`，事件 `trust`，week 为北京时间登录结算月份，ms 为负成功项目数。无迁表、不回填。计数与登录存档同事务；启动和刷榜时补结旧月，发信与清榜同事务。

1219 `{action:"season"}` → 1220 `{season:{month,gold,top,me}}`，行 `{rank,name,count}`，未上榜 rank=0。关闭时 `season:null`，查询失败时 `season:{msg}`。普通托管报告和保存回包不变。
