# G47 时装衣柜

发布时将 `configs/wardrobe.yaml`、`configs/achievements.yaml` 与服务端二进制同步，重启加载。`deploy.sh` 已打包整套 configs；手工发布也要核对目标目录。缺少 wardrobe.yaml 时目录为空，已存时装及其加成不生效。角色沿用 Achievements 存档，无需 SQL 迁移；回滚前备份角色数据，旧版写回可能丢弃新增字段。

- ID 1–64 对应永久收藏位，不能复用。每套只配置一个来源：achievement、gold 或 event: castle。颜色为六位 RGB。每套 +1 防御，上限 +3，与当前穿戴无关。
- 客户端入口：成就殿堂 → 时装衣柜。1178 请求 info / unlock / equip（id 0 卸下），1179 返回角色衣柜。AOI 出生快照带可选 appearance；1125 实时更新，null 清除。
- 验收：用两名邻近角色查看穿戴、换装、卸下与重进视野；重登检查收藏、金币和防御。
