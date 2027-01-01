# 美术素材来源与许可证

## G174 · 战斗音效

`client/godot/assets/audio/` 的 `crit.wav`、`spell_hit.wav`、`collapse.wav`、`loot.wav`、`level_up.wav` 为项目原创，用 `python3 tools/gen_combat_sfx.py` 合成（正弦波、滤波噪声，44.1 kHz 单声道 PCM，无外部采样）。其余沿用项目已有战斗音效，见 `client/godot/assets/ASSETS.md`。

## G161 · 场景、坐骑与随从（2027-01-01）

以下四包均逐包核对 [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/)。KayKit 选件位于 `client/godot/assets/models/env/kaykit/`，取作者仓 `Assets/gltf`，简化部分文件后缀；各包许可见链接。

- Kay Lousberg — [KayKit Medieval Hexagon Pack 1.0 · LICENSE](https://github.com/KayKit-Game-Assets/KayKit-Medieval-Hexagon-Pack-1.0/blob/84fa4e91af6a88989be7c99e0891cede11f2ca38/LICENSE.txt)：两栋民房、铁匠铺、酒馆、风车、三色市场、木栅栏、树 A/B、岩石 A/C 与共享图集。
- Kay Lousberg — [KayKit Dungeon Remastered 1.0 · LICENSE](https://github.com/KayKit-Game-Assets/KayKit-Dungeon-Remastered-1.0/blob/b0ca9bd96a8072ab36a3a5464f00ed1e06a16d07/LICENSE.txt)：木桶、箱堆、壁柱、碎石、金宝箱。
- Quaternius — [Ultimate Animated Animal Pack](https://quaternius.com/packs/ultimateanimatedanimals.html)：坐骑 horse、stag、bull、wolf，地面宠物 fox、husky、shiba_inu、alpaca。
- Quaternius — [Ultimate Monsters](https://quaternius.com/packs/ultimatemonsters.html)：悬浮精灵 birb、ghost、armabee、dragon。两套 Quaternius 模型均复用 G159 已归一化 GLB 及原包 Idle/Walk，逐件作者 Poly Pizza 链接见下方 G159。角色翅膀未替换。

## G160 · NPC 与职业（2027-01-01）

- Kay Lousberg — [KayKit: Adventurers Character Pack 1.0 免费版](https://kaylousberg.itch.io/kaykit-adventurers)，[CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/)。已核对作者包页与 [GitHub 源包 LICENSE.txt](https://github.com/KayKit-Game-Assets/KayKit-Character-Pack-Adventures-1.0/blob/main/addons/kaykit_character_pack_adventures/LICENSE.txt)。下载 main.zip SHA-256 `e19176d799036452bc783c00dd1036e158c66c5a43b7285ccbfea3466d6f57bf`。
- `client/godot/assets/models/characters/adventurers/`：取 Knight、Barbarian、Mage、Rogue、Rogue_Hooded 的蒙皮部件、道具、贴图和同包动作，重组为 15 个 NPC 与 6 个职业，拆分袖口/靴子表面。仓库根目录运行 `python3 tools/build_adventurers.py <解压目录>/addons/kaykit_character_pack_adventures/Characters/gltf` 后 Godot 4.2.2 导入。未使用付费扩展或其他动画包。

本目录用到的图都是 CC0、CC-BY 或 CC-BY-SA。没有 AI 图，没有商业游戏拆包。
行走帧都是原作者画的。没有把缺失方向复制、镜像，也没有把射击/施法帧填进走路。
CC-BY-SA 的合成图仍是 CC-BY-SA，署名就是本文件。

许可证原文：

- CC0 1.0：https://creativecommons.org/publicdomain/zero/1.0/
- CC-BY 3.0：https://creativecommons.org/licenses/by/3.0/
- CC-BY 4.0：https://creativecommons.org/licenses/by/4.0/
- CC-BY-SA 3.0：https://creativecommons.org/licenses/by-sa/3.0/

Universal LPC 仓库同时提供 GPL 3.0 和 CC-BY-SA 3.0。这里按 CC-BY-SA 3.0 使用。
https://github.com/makrohn/Universal-LPC-spritesheet

## 当前会加载的文件

| 文件 | 内容 | 来源 | 作者 | 许可证 |
|---|---|---|---|---|
| `warrior.png` | 玩家剑士 | 既有合成，见下文 | 本项目合成；原画见下文 | CC-BY-SA 3.0 |
| `mage.png` | 玩家法师 | Universal LPC 分层合成 | 见「法师」 | CC-BY-SA 3.0 |
| `elf.png` | 玩家妖精（女弓手） | Universal LPC 分层合成 | 见「妖精」 | CC-BY-SA 3.0 |
| `spider.png` | 蜘蛛（tplId 1） | https://opengameart.org/content/lpc-spider | William.Thompsonj；蜘蛛概念 Daniel Eddeland（Daneeklu） | CC-BY-SA 3.0 |
| `drake.png` | 幼龙（tplId 2） | https://opengameart.org/content/drakes-and-lizardfolk | Nila122 | CC-BY-SA 3.0 |
| `bull.png` | 牛头怪（tplId 3） | https://opengameart.org/content/lpc-faun-and-minotaur 的 `lpc_muscular_minotaur.png` | bluecarrot16；LPC 体型来自 Johannes Sjölund、Stephen Challener | CC-BY-SA 3.0 |
| `hound.png` | 猎犬（tplId 4） | https://opengameart.org/content/lpc-bears-deer-lions-and-more 里的 `dog, shiba (Sevarihk).png` | Sevarihk 画，tapatilorenzo 收录 | CC-BY 4.0 |
| `poison_bull.png` | 毒牛（tplId 5） | `bull.png` 的色相衍生，不是新动画 | 同牛头怪 | CC-BY-SA 3.0 |
| `wizard.png` | 怪物巫师（tplId 6） | Universal LPC 分层合成 | 见「巫师」 | CC-BY-SA 3.0 |
| `giant.png` | 巨人（tplId 7） | https://opengameart.org/content/lpc-golem 的 `golem-walk.png` | William.Thompsonj；协作者 Redshrike | CC-BY 3.0 |
| `skeleton.png` | 骷髅战士（tplId 8） | Universal LPC 骨架 + 矛的行走帧 | 见「骷髅」 | CC-BY-SA 3.0 |
| `grass.png` | 野外草地 | https://opengameart.org/content/32x32-grass-tile | pboop | CC0 1.0 |

城镇石砖和城墙是 `GameWorld` 里用 Graphics 画的，没有贴图。

## 仍留在目录里、客户端不再加载

| 文件 | 说明 | 来源 | 作者 | 许可证 |
|---|---|---|---|---|
| `orc.png` | 旧半兽人表 | OpenGameArt「LPC Male Sheets」`maleorcfullsheet.png`（https://opengameart.org/sites/default/files/maleorcfullsheet.png） | makrohn；兽人头 MadMarcel（改自 Redshrike） | CC-BY-SA 3.0 |
| `dummy.png` | 旧稻草人 | https://opengameart.org/content/dummy-topdown-pixel-art | ArlanTR | CC0 1.0 |

## warrior.png（原有合成，未改）

底图 `tannedmale.png` 来自 OpenGameArt LPC Male Sheets
（https://opengameart.org/sites/default/files/tannedmale.png ，作者 makrohn）。
铠甲来自 Universal LPC：

- `torso/plate/chest_male.png`
- `torso/plate/arms_male.png`
- `legs/armor/male/metal_pants_male.png`
- `head/helms/male/metal_helm_male.png`

行走/受伤/挥砍/施法：Stephen Challener（Redshrike）。射击/突刺：Johannes Sjölund。整理：Matthew Krohn（makrohn）。

## 法师 `mage.png`

来源仓库：https://github.com/makrohn/Universal-LPC-spritesheet/tree/master 。下面列出的部件相对路径就是该仓库根目录下的源文件。

832×1344，只叠行走能对上的层。没有法杖：木杖的行走行是空的，不能把施法行抄进来。

从下到上：

- 男体浅肤 `body/male/light.png`（Stephen Challener 的行走）
- 棕鞋 `feet/shoes/male/brown_shoes_male.png`（Johannes Sjölund）
- 法袍下摆 `legs/skirt/male/robe_skirt_male.png`，色相拨到蓝（Johannes Sjölund 的 robes 裙，David Conway Jr. 分了性别目录）
- 青色长袖 `torso/shirts/longsleeve/male/teal_longsleeve.png`，再往蓝偏一点（David Conway Jr. 的衬衫重上色）
- 棕色短发 `hair/male/plain/brown.png`（Joe White 的重上色）

## 妖精 `elf.png`

来源仓库：https://github.com/makrohn/Universal-LPC-spritesheet/tree/master 。下面列出的部件相对路径就是该仓库根目录下的源文件。

女弓手。弓的像素只在射击行 16–19，行走行是空的，所以走路图不拿弓。箭袋在行走行有像素，用来认弓手。

从下到上：

- 箭袋 `behind_body/equipment/quiver.png`（Johannes Sjölund；David Conway Jr. 挪进子目录）
- 女体浅肤 `body/female/light.png`（Stephen Challener；女体素材基础有 Luke Mehl）
- 女棕鞋 `feet/shoes/female/brown_shoes_female.png`（Joe White）
- 青色女裤 `legs/pants/female/teal_pants_female.png`（David Conway Jr. 重上色）
- 皮肩、皮胸 `torso/leather/shoulders_female.png`、`torso/leather/chest_female.png`（Matthew Krohn 从 Johannes Sjölund 的男皮甲改的）
- 金发马尾 `hair/female/ponytail/blonde.png`（Manuel Riecke 的马尾，Joe White 重上色）
- 精灵耳 `body/female/ears/elvenears_light.png`（David Conway Jr.，画在头发上面，只是耳朵像素）

## 巫师 `wizard.png`

来源仓库：https://github.com/makrohn/Universal-LPC-spritesheet/tree/master 。下面列出的部件相对路径就是该仓库根目录下的源文件（「同上」指法师那一节里的同仓库路径）。

和玩家法师不是同一张图：兜帽、灰胡子、压暗的袍子。同样不做法杖。

从下到上：

- 男体浅肤、棕鞋（同上）
- 袍裙压暗并偏紫
- 栗色长袖 `torso/shirts/longsleeve/male/maroon_longsleeve.png`（David Conway Jr.）
- 灰胡子 `facial/male/beard/gray.png`（neo4cat6 的胡子，David Conway Jr. 修过重上色）
- 布兜帽 `head/hoods/male/cloth_hood_male.png` 压成深色（Johannes Sjölund 的 robe hood）

## 骷髅 `skeleton.png`

来源仓库：https://github.com/makrohn/Universal-LPC-spritesheet/tree/master 。下面列出的部件相对路径就是该仓库根目录下的源文件。

- `body/male/skeleton.png`（Johannes Sjölund 的骷髅行走；Matthew Krohn 导出）
- `weapons/right hand/male/spear_male.png` 的行走行（XOR 画的矛行走，David Conway Jr. 放进仓库；矛的其它动作是 Johannes Sjölund）

## 幼龙 `drake.png`

Nila122 的 Drake，CC-BY-SA 3.0。同一张 832×1344 上按这个顺序叠：

`TailBack_male` → `WingBack_male` → `Drake_male` → `WingFront_male` → `TailFront_male`

翅膀和尾巴只在原图有像素的帧上出现，空的帧没有补。

## 牛头怪和毒牛

`bull.png` 是 bluecarrot16 的 muscular minotaur 原文件，未改像素。行走就是标准 LPC 第 8–11 行，每行 9 帧都不同。

`poison_bull.png` 是同一张图的色相 +95°、饱和约 1.35 倍、亮度约 1.05 倍。透明度没变，帧数和姿势没变。

## 帧布局（和 `scripts/game/art.ts` 一致）

方向下标固定：0 下，1 左，2 右，3 上。

- LPC 人形和幼龙、牛：64px，行走行 10 / 9 / 11 / 8（下左上下标对应下、左、右、上）。每行 9 帧，第 0 帧是站立。
- 蜘蛛：64px，10 帧。行 0 下、1 左、2 上、3 右。不用第 5 行。行内重复帧是原图节拍。
- 巨人：64px，7 帧，行序和蜘蛛一样。显示放大约 1.85。没有单独待机，站住用第 0 帧。
- 猎犬：48px，8 帧。行 0 下、1 左、2 右、3 上。朝上行里第 0 和第 2 帧原图相同，保留。


## 2026-10-14 流水线扩表（build_world / build_mobs）

本批由 `client/tools/art/build_*.py` 从 OpenGameArt / Universal LPC 合法源包生成。
下载直链与解压位置见同目录 `SOURCES-LPC.md`。

### 地表 `ground/*.png`（192×192 无缝填）与 `props.png`

| 产物 | 来源包 | 作者（摘要） | 许可证 |
|---|---|---|---|
| `ground/*.png` | [LPC] Terrains `terrain-v7.png` | bluecarrot16 等 | CC-BY-SA 3.0 |
| `ground/bridge.png` | LPC Base Assets `bridges.png` | Lanea Zimmerman (Sharm) 等 | CC-BY-SA 3.0 |
| `ground/rockface.png` | LPC Base Assets `dungeon.png` | 同上 | CC-BY-SA 3.0 |
| `props.png` 房屋/城堡 | LPC Base Assets tiles（house/castlewalls/castle_outside/…） | Sharm；城堡 Daniel Armstrong (HughSpectrum) | CC-BY-SA 3.0 |
| `props.png` 墙面 | [LPC] Walls `walls.png` | bluecarrot16 等 | CC-BY-SA 3.0 |
| `props.png` 阔叶树 | [LPC] Trees `trees-green.png` | bluecarrot16 等 | CC-BY-SA 3.0 |
| `props.png` 针叶/雪松 | [LPC] Conifers `conifers.png` | bluecarrot16 等 | CC-BY-SA 3.0 |
| `props.png` 灌木/蘑菇/原木 | [LPC] Flowers/Plants/Fungi/Wood `plants.png` | bluecarrot16 等 | CC-BY-SA 3.0 |
| `props.png` 喷泉/井/木箱/祭坛 | 本脚本用上述纹理绘制 | 本项目合成 | CC-BY-SA 3.0（衍生） |

### 怪物 `mob_<tplId>.png`（tplId 9–32）

| tplId | 内容 | 来源 | 许可证 |
|---|---|---|---|
| 9,13 | 哥布林 / 哥布林王 | Universal LPC 生成器分层（goblin head 等） | CC-BY-SA 3.0 / CC-BY 4.0 |
| 10 | 蘑菇怪 | [LPC] bears… `mushroom walker, fly amanita (Sevarihk).png` | CC-BY 4.0 |
| 11,15 | 黑熊 / 冰熊 | 同上 pack 的 bear sheets | CC-BY 4.0 |
| 12 | 食人花 | LPC Base Assets `man_eater_flower.png`（Charles Sanchez） | CC-BY-SA 3.0 |
| 14 | 雪狐 | 同上 pack `fox, arctic.png` | CC-BY 4.0 |
| 16–18,20,22–25,28,30–32 | 冰巨人/巫师/魔王/骷髅系/恶魔系等 | Universal LPC 分层合成 | CC-BY-SA 3.0 等（见层作者） |
| 19 | 幽灵 | LPC Base Assets `ghost.png`（Charles Sanchez） | CC-BY-SA 3.0 |
| 21 | 巨鼠 | 同上 animals pack `giant rat (Sevarihk).png` | CC-BY 4.0 |
| 26 | 城门 | 本脚本用 castlewalls/castle_outside 拼 | CC-BY-SA 3.0（衍生） |
| 27 | 大天使水晶 | 本脚本绘制 | CC0 |
| 29 | 地狱猎犬（狮形重上色） | animals pack `lion.png` | CC-BY 4.0 |

Universal LPC Character Generator：
https://github.com/liberatedpixelcup/Universal-LPC-Spritesheet-Character-Generator
（按 CC-BY-SA 3.0 使用；层作者见该仓库 credits）

旧 `grass.png`（pboop，CC0）仍保留作兼容；游戏地表优先 `ground/grass.png`。

## G159 · Godot monsters (`assets/models/monsters`)

Verified 2027-01-01. All assets below are [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/).
Quaternius Drive quota exceeded; each linked Poly Pizza record lists Quaternius as uploader and CC0 1.0.
GLBs are scaled, grounded and trimmed to Idle / Walk / Attack / Defeat. Shark and manta use Swim with additional lunge and roll tracks.

- Quaternius — [Ultimate Monsters](https://quaternius.com/packs/ultimatemonsters.html) · CC0 1.0: [bunny_562](https://poly.pizza/m/irZjWFARyl), [frog_563](https://poly.pizza/m/37wofOCOzG), [fish_564](https://poly.pizza/m/ypEYhCImAB), [blue_demon_565](https://poly.pizza/m/S7jYW6Amye), [dino_566](https://poly.pizza/m/wuerCFCWNR), [monkroose_567](https://poly.pizza/m/j4rVPvxyLg), [ninja_568](https://poly.pizza/m/xGYmeDpfTu), [mushroom_king_569](https://poly.pizza/m/grnFTziU8u), [yeti_570](https://poly.pizza/m/ceRHrn8HHE), [orc_571](https://poly.pizza/m/5vO2YJsPEf), [demon_572](https://poly.pizza/m/LnfIziKv4o), [alien_573](https://poly.pizza/m/RRliSQBP7r), [cactoro_574](https://poly.pizza/m/IGn9lhdama), [glub_evolved_575](https://poly.pizza/m/Z9lddNpM1M), [goleling_576](https://poly.pizza/m/71gomWolax), [wizard_577](https://poly.pizza/m/o87Upt5uHX), [goleling_evolved_578](https://poly.pizza/m/iHEuXiH6Aj), [yeti_579](https://poly.pizza/m/S1E7idPFhe), [ghost_skull_580](https://poly.pizza/m/TX8r9WBXpe), [ghost_581](https://poly.pizza/m/Iip30bDHmu), [demon_582](https://poly.pizza/m/Mo2ky6vkf8), [hywirl_583](https://poly.pizza/m/zjr7CmWGER), [dragon_evolved_584](https://poly.pizza/m/LlwD0QNUPj), [tribal_585](https://poly.pizza/m/t91lDHaqRW), [squidle_586](https://poly.pizza/m/54QyRcsogk), [pink_slime_587](https://poly.pizza/m/AyP8sQmDLh), [glub_588](https://poly.pizza/m/x59pqJscry), [pigeon_589](https://poly.pizza/m/9NGlBTpDEr), [alien_590](https://poly.pizza/m/sUTLXji0aL), [alpaking_evolved_591](https://poly.pizza/m/UdJudob66v), [alpaking_592](https://poly.pizza/m/AQ8zbFoDln), [armabee_evolved_593](https://poly.pizza/m/GcttdvsqsQ), [armabee_594](https://poly.pizza/m/42djT5zJnx), [birb_595](https://poly.pizza/m/gZ2ExU9OAB), [cactoro_596](https://poly.pizza/m/66CYX5UhRK), [cat_597](https://poly.pizza/m/2f54vbV0In), [chicken_598](https://poly.pizza/m/ineV9pU5VL), [dragon_599](https://poly.pizza/m/3rUm1cN3yp), [fish_600](https://poly.pizza/m/7V4gaDMQV8), [green_blob_601](https://poly.pizza/m/y4kJh8EeYS), [green_spiky_blob_602](https://poly.pizza/m/IoWG5F9WUc), [mushnub_evolved_603](https://poly.pizza/m/0SZyA6MV51), [mushnub_604](https://poly.pizza/m/LWKmS30Xxl), [ninja_605](https://poly.pizza/m/mCNoqcqpvC), [orc_enemy_606](https://poly.pizza/m/Q3z8ZX4kUy).
- Quaternius — [Animated Fish Pack](https://quaternius.com/packs/animatedfish.html) · CC0 1.0: [manta_ray_1373](https://poly.pizza/m/yzD8b7ZHZm), [shark_1374](https://poly.pizza/m/AyHTK3zUSG).
- Quaternius — [Animated Cute Fish Pack](https://quaternius.com/packs/cutefish.html) · CC0 1.0: [anglerfish_809](https://poly.pizza/m/MRjSlwCjHM), [goblin_shark_833](https://poly.pizza/m/JQrBevTzgD).
- Quaternius — [Ultimate Animated Animal Pack](https://quaternius.com/packs/ultimateanimatedanimals.html) · CC0 1.0: [horse_1074](https://poly.pizza/m/qvTrSG9pZF), [white_horse_1075](https://poly.pizza/m/bEdE4rmZy9), [stag_1076](https://poly.pizza/m/tQdzbZ1Cmw), [husky_1077](https://poly.pizza/m/wcWiuEqwzq), [wolf_1078](https://poly.pizza/m/P1gU3Qkr9r), [shiba_inu_1079](https://poly.pizza/m/y4wdQpg767), [alpaca_1080](https://poly.pizza/m/bCVFD48i2l), [donkey_1081](https://poly.pizza/m/qmX6nhnvp7), [bull_1082](https://poly.pizza/m/a8PIIYwF7r), [deer_1083](https://poly.pizza/m/T6Cs7tmMHJ), [fox_1084](https://poly.pizza/m/Bc97C66HKi), [cow_1085](https://poly.pizza/m/26zM1outCr).
- Kay Lousberg — [KayKit Character Pack: Skeletons](https://kaylousberg.itch.io/kaykit-skeletons) · CC0 1.0: [Mage, Minion, Rogue, Warrior](https://github.com/KayKit-Game-Assets/KayKit-Character-Pack-Skeletons-1.0/tree/main/addons/kaykit_character_pack_skeletons/Characters/gltf).
