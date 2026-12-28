# 数据来源 (SOURCES)

> 采集日期:2026-10-11。只用公开粉丝 wiki/资料站,未下载任何商业服务端泄露包。
> 只记录事实数值,未复制原文大段描述,未使用任何原版图片/音乐资源。

## 怪物数值(勇者大陆 8 种)

- https://muonline.net/guides/mu-online-lorencia/ — 8 种怪完整数值表(Lv/HP/伤害/防御/
  魔防/命中/格挡/射程/刷新/刷怪点数,自称来自 Season 21 服务器文件)+ 经验值表
  (ExpLevel:蜘蛛 2/幼龙兽 4/牛怪 5/猎犬 7/毒牛怪 9/巫师 11/巨人 14/骷髅 16)
  + 掉落表(各怪掉落的武器/防具/药水/技能书)
- https://lostmu.wiki/map/lorencia/ — 8 种怪数值交叉验证(level/damage/attack rate/
  defense/defense rate/HP)+ 各怪栖息地文字描述(南门/左右城门/北部/上部/地下城口)

## 职业初始属性

- https://mu.lv/guides/read/dark-knight/1016 — 剑士:28/20/25/10,HP110/Mana20/AG25/SD100
- https://wiki.bless.gs/index.php?title=Dark_Knight — 剑士交叉验证(28/20/25/10)+ 公式
  (防御=敏捷/4,最小伤害=力量/8,最大伤害=力量/5,技能%=200+智力/10)
- https://www.divinitymu.org/index.php?%2Fmu-online-subject%2F13-dark-knight%2F —
  剑士三源验证(28/20/25/10,每级 5 点/+2HP/+0.5Mana)
- https://mu.lv/guides/read/grand-master/1017/ — 法师:18/18/15/30,HP60/Mana60
- https://strategywiki.org/w/index.php?title=Mu_Online/Dark_Wizard& — 法师交叉验证
  (18/18/15/30,每级 5 点/+1HP/+2Mana)+ 法术列表
- https://www.divinitymu.org/index.php?/mu-online-subject/12-dark-wizard/ — 法师三源验证
- https://wiki.bless.gs/index.php?title=Fairy_Elf — 妖精:22/25/20/15 + 公式
  (防御=敏捷/8+体力/10,伤害公式,Buff 公式,1 体力=2HP)
- https://www.divinitymu.org/index.php?/mu-online-subject/14-fairy-elf/ — 妖精交叉验证
  (22/25/20/15,HP80/Mana30)+ 技能列表(Heal/Greater Defense/Greater Damage/Triple Shot 等)
- https://www.dlh.net/de/cheats/31476/mu-online.html — 属性成长通用规则
  (骑士 2HP/级+3HP/体力,法师/妖精 1HP/级;敏捷-防御换算:骑士 3:1,法师 4:1,妖精 8:1)

## 装备数值

- https://lostmu.wiki/item/sword/ — 短剑 3-7(力量 25)/Kris 6-11(力量 27+敏捷 27)/
  Rapier 9-15(力量 33+敏捷 30)/格斗剑 12-18(力量 41+敏捷 34,带 Uppercut)
- https://lostmu.wiki/item/rapier/?level=0&quality=normal — Rapier 单页交叉验证
- 掉落佐证:muonline.net 勇者大陆掉落表(小斧/短弓/十字弓/铁锤/骷髅杖/布/皮/藤套装均有掉落)

## 地图布局

- https://www.dlh.net/de/cheats/31476/mu-online.html — 城镇内 NPC 相对位置
  (Pasi 西北/铁匠东北/酒吧中央/仓库南角/药水女孩西门/杂货商南门/安全小屋城北/
  地下城入口东北蛇头/Noria 入口东南角/Devias 入口西北)
- https://Strategywiki.org/wiki/Mu_Online/Maps — Noria 在东、地下城在其北、Devias 在西北边缘
- https://lostmu.wiki/map/lorencia/ — 各怪栖息地(南门蜘蛛/幼龙兽、左右城门牛怪、
  北部西部猎犬、上部毒牛怪/巨人、右城门巫师、地下城口骷髅)

## 经验曲线

- MU 官服经验表未在公开 wiki 找到精确值;exp.yaml 为按 MU 风格设计的估算曲线
  (公式 floor(12*n^2.2+8*n),1~60 级),已用 estimated: true 标注。

## 估算项清单(estimated: true)

- exp.yaml:整条曲线
- classes.yaml:出生装备(starter_kit_estimated)、初始技能(starter_skills_estimated)
- items-starter.yaml:除小斧/短剑/Kris/Rapier/格斗剑/十字弓外的攻击/防御/需求数值
- lorencia-map.md:2D 重画坐标与分区(原版为 3D 地形)
