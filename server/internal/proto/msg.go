package proto

const PetrifySkillID = 9001
const CmdS2CMonsterGaze uint16 = 1104

// MonsterGaze is a cosmetic cast notification, not a damage hit.
type MonsterGaze struct {
	EntityID int64 `json:"entityId"`
	X        int   `json:"x"`
	Y        int   `json:"y"`
	Radius   int   `json:"radius"`
}

// Command numbers shared with the TypeScript client.
const (
	CmdHeartbeat          uint16 = 0
	CmdC2SRegister        uint16 = 1001
	CmdS2CRegisterResult  uint16 = 1002
	CmdC2SLogin           uint16 = 1003
	CmdS2CLoginResult     uint16 = 1004
	CmdC2SCharacters      uint16 = 1144
	CmdS2CCharacters      uint16 = 1145
	CmdC2SEnterGame       uint16 = 1005
	CmdS2CEnterGameResult uint16 = 1006
	CmdC2SMove            uint16 = 1007
	CmdS2CMoveResult      uint16 = 1008
	CmdS2CEntityMove      uint16 = 1009
	CmdS2CAOIspawn        uint16 = 1011
	CmdS2CAOIDespawn      uint16 = 1012
	CmdC2SChat            uint16 = 1013
	CmdS2CChat            uint16 = 1014
	CmdC2SAttack          uint16 = 1015
	CmdS2CDamage          uint16 = 1016
	CmdS2CEntityDie       uint16 = 1017
	CmdS2CExpGain         uint16 = 1018
	CmdS2CDropSpawn       uint16 = 1019
	CmdS2CDropDespawn     uint16 = 1020
	CmdC2SPickUp          uint16 = 1021
	CmdS2CPickUpResult    uint16 = 1022
	CmdC2SUseItem         uint16 = 1023
	CmdS2CAttrSync        uint16 = 1024
	CmdS2CAttackResult    uint16 = 1025
	CmdS2CInventorySync   uint16 = 1026
	CmdS2CEquipResult     uint16 = 1027
	CmdC2SDiscardItem     uint16 = 1028
	CmdS2CDiscardResult   uint16 = 1029
	CmdC2SGearScore       uint16 = 1210
	CmdS2CGearScore       uint16 = 1211
	CmdC2SEquip           uint16 = 1030
	CmdC2SUnequip         uint16 = 1031
	CmdC2SNpcTalk         uint16 = 1032
	CmdS2CNpcDialog       uint16 = 1033
	CmdC2SPartyLoot       uint16 = 1339
	CmdS2CPartyLoot       uint16 = 1340
	CmdC2SConvertMaterial uint16 = 1281
	CmdS2CConvertMaterial uint16 = 1282
	CmdC2SShopBuy         uint16 = 1034
	CmdS2CShopResult      uint16 = 1035
	CmdC2SShopSell        uint16 = 1036
	CmdC2SQuestAccept     uint16 = 1037
	CmdC2SQuestComplete   uint16 = 1038
	CmdS2CQuestSync       uint16 = 1039
	CmdS2CQuestResult     uint16 = 1040
	CmdS2CSkillLevelUp    uint16 = 1041
	CmdS2CSkillSync       uint16 = 1042
	CmdC2SAddStatPoint    uint16 = 1043
	CmdS2CAddStatResult   uint16 = 1044
	CmdC2SEnhance         uint16 = 1045
	CmdS2CEnhanceResult   uint16 = 1046
	CmdC2SChaosCombine    uint16 = 1047
	CmdS2CChaosResult     uint16 = 1048
	CmdC2STeleport        uint16 = 1049
	CmdS2CMapChange       uint16 = 1050
	CmdS2CSysNotice       uint16 = 1051
	CmdC2SEventEnter      uint16 = 1052
	CmdS2CEventEnter      uint16 = 1053
	CmdS2CEventState      uint16 = 1054
	CmdS2CEventSchedule   uint16 = 1055
	CmdS2CTeleportResult  uint16 = 1056
	CmdC2SPartyInvite     uint16 = 1057
	CmdS2CPartyInvite     uint16 = 1058
	CmdC2SPartyReply      uint16 = 1059
	CmdC2SPartyLeave      uint16 = 1060
	CmdS2CPartySync       uint16 = 1061
	CmdS2CPartyResult     uint16 = 1062
	CmdC2STradeRequest    uint16 = 1063
	CmdS2CTradeRequest    uint16 = 1064
	CmdC2STradeReply      uint16 = 1065
	CmdC2STradeOffer      uint16 = 1066
	CmdC2STradeLock       uint16 = 1067
	CmdC2STradeCancel     uint16 = 1068
	CmdS2CTradeState      uint16 = 1069
	CmdS2CTradeResult     uint16 = 1070
	CmdC2SPkMode          uint16 = 1071
	CmdS2CPkState         uint16 = 1072
	CmdC2SWarehouse       uint16 = 1143 // {npcId, action: deposit|withdraw|expand, amount?}; response 1076
	CmdC2SVaultOpen       uint16 = 1073
	CmdC2SVaultPut        uint16 = 1074
	CmdC2SVaultTake       uint16 = 1075
	CmdS2CVaultSync       uint16 = 1076
	// Ping uses 1077/1078 — 1028/1029 are discard. Payload is the client's
	// send timestamp (JSON number, ms); S2C_Pong echoes it unchanged.
	CmdC2SPing uint16 = 1077
	CmdS2CPong uint16 = 1078
	// CmdS2CContentChanged tells clients the catalog was edited live; they
	// refetch /content/catalog.json when Version differs from their cache.
	CmdS2CContentChanged uint16 = 1079
	// Level board: C2S_RankQuery asks for the latest snapshot; S2C_RankResult
	// returns up to 50 rows (level, exp, class) with competition ranks.
	CmdC2SRankQuery  uint16 = 1080
	CmdS2CRankResult uint16 = 1081
	// System mail inbox (G12): list, claim attachments once, notify on arrival.
	CmdC2SMailList   uint16 = 1082
	CmdS2CMailList   uint16 = 1083
	CmdC2SMailClaim  uint16 = 1084
	CmdS2CMailClaim  uint16 = 1085
	CmdS2CMailNotify uint16 = 1086
	CmdC2SMarket     uint16 = 1116
	CmdS2CMarket     uint16 = 1117
	// Guild (G11): create/invite/reply/leave/transfer/disband/query + sync/result.
	// Chat still uses 1013/1014 with channel="guild".
	CmdC2SGuildCreate   uint16 = 1087
	CmdC2SGuildInvite   uint16 = 1088
	CmdS2CGuildInvite   uint16 = 1089
	CmdC2SGuildReply    uint16 = 1090
	CmdC2SGuildLeave    uint16 = 1091
	CmdC2SGuildTransfer uint16 = 1092
	CmdC2SGuildDisband  uint16 = 1093
	CmdC2SGuildQuery    uint16 = 1094
	CmdS2CGuildSync     uint16 = 1095
	CmdS2CGuildResult   uint16 = 1096
	// Unsocket (N6): clear one filled socket:N from bag gear.
	CmdC2SUnsocket       uint16 = 1097
	CmdS2CUnsocketResult uint16 = 1098
	// Party kick (N11): leader removes a member by account id; reply is 1062.
	CmdC2SPartyKick uint16 = 1099
	// Skill learn / gold upgrade (shared pair).
	CmdC2SExpandBag        uint16 = 1102
	CmdS2CExpandBagResult  uint16 = 1103
	CmdC2SLearnSkill       uint16 = 1100
	CmdS2CLearnSkillResult uint16 = 1101

	CmdC2SRecycle            uint16 = 1105
	CmdS2CRecycleResult      uint16 = 1106
	CmdS2COfflineSummary     uint16 = 1107 // {minutes,exp,gold,capped,sessionMinutes} on enter
	CmdC2SOfflineClaim       uint16 = 1108 // {} (no client-supplied amounts)
	CmdS2COfflineClaimResult uint16 = 1109
	CmdS2CDailyState         uint16 = 1110
	CmdC2SDailyClaim         uint16 = 1111
	CmdS2CDailyResult        uint16 = 1112
	CmdC2SArena              uint16 = 1118
	CmdS2CArenaState         uint16 = 1119
	CmdC2SGuildDonate        uint16 = 1120
	CmdC2SGuildShop          uint16 = 1177
	CmdC2SGuildRaid          uint16 = 1195
	CmdC2SGuildCapture       uint16 = 1261
	CmdC2SGuildFeast         uint16 = 1268
	CmdC2SBossRush           uint16 = 1269 // read only
	CmdS2CBossRush           uint16 = 1270 // weekly fastest kills
	CmdC2SDungeonSpeed       uint16 = 1271 // read only
	CmdS2CDungeonSpeed       uint16 = 1272 // weekly fastest party clears
	CmdC2SHunter             uint16 = 1262 // info | claim | buy, week, id, bought
	CmdS2CHunter             uint16 = 1263 // hunter rank, hunts and shop
	CmdC2SPriceWatch         uint16 = 1266 // info | set | remove, id, price
	CmdS2CPriceWatch         uint16 = 1267 // items, history, limit, cooldown, msg
	CmdC2SBlackMarket        uint16 = 1264 // info | buy, day, id, price, bought
	CmdS2CBlackMarket        uint16 = 1265 // day, gold, offers, msg
	CmdC2SArtifact           uint16 = 1249 // info | combine | upgrade | equip | unequip
	CmdS2CArtifact           uint16 = 1250 // forge state
	CmdC2STotem              uint16 = 1253 // info | collect | upgrade
	CmdS2CTotem              uint16 = 1254 // pole levels and aura
	CmdC2SBlessing           uint16 = 1255 // info | water
	CmdS2CBlessing           uint16 = 1256 // shared tree and personal quota
	CmdC2SWorldRaid          uint16 = 1257 // info | strike (week, used)
	CmdS2CWorldRaid          uint16 = 1258 // shared boss HP and personal tiers
	CmdC2SSeasonBoss         uint16 = 1259 // info | strike (month, used)
	CmdS2CSeasonBoss         uint16 = 1260 // monthly best, podium and rewards
	CmdC2SRuneword           uint16 = 1251 // info | socket | remove
	CmdS2CRuneword           uint16 = 1252 // worn gear and recipes
	CmdC2SCaravan            uint16 = 1247 // info | buy | sell
	CmdS2CCaravan            uint16 = 1248 // current market, quotes and cargo
	CmdC2SWanted             uint16 = 1245 // info | fund(target,rev,step), page
	CmdS2CWanted             uint16 = 1246 // local PK board and gold pools
	CmdC2SHeist              uint16 = 1243 // info | start | bypass | disarm | season
	CmdS2CHeist              uint16 = 1244 // solo vault state and optional loot, or {season}
	CmdC2SDice               uint16 = 1241 // info | roll(day,round,wager) | season
	CmdS2CDice               uint16 = 1242 // daily rules, progress, balance and optional roll, or {season}
	CmdC2SGuildOp            uint16 = 1273 // GuildOp -> GuildResult + GuildSync
	CmdC2SGuildHall          uint16 = 1274 // {action:info|upgrade|quests|accept|claim,id?}
	CmdS2CGuildHall          uint16 = 1275
	CmdC2SGuildBid           uint16 = 1240
	CmdC2SPass               uint16 = 1150 // {action:info|unlock|claim|all, season, tier?, track?:free|elite}
	CmdS2CPass               uint16 = 1151 // {season,end,xp,step,tier,cost,elite,rows,claimable,msg}
	CmdC2SJourney            uint16 = 1167 // {action:info|daily|guide,id?:1-based,start?:daily cycle}
	CmdS2CJourney            uint16 = 1168 // {start,day,expPct,daily,guide,level,msg}
	CmdC2SSevenDay           uint16 = 1148 // {action:info|claim,id?:1..36}
	CmdS2CSevenDay           uint16 = 1149 // {day,rows,claimable,msg}
	CmdC2SWardrobe           uint16 = 1178 // info | unlock | equip (id 0 clears)
	CmdS2CWardrobe           uint16 = 1179
	CmdC2SAchievement        uint16 = 1123
	CmdS2CAchievements       uint16 = 1124
	CmdS2CTitle              uint16 = 1125
	CmdC2SMount              uint16 = 1126
	CmdS2CMountState         uint16 = 1127
	CmdS2CRider              uint16 = 1128
	CmdC2SSprite             uint16 = 1129 // sprite actions | season | beast_season | expedition_season
	CmdS2CSpriteState        uint16 = 1130 // sprite state, {season}, {beast_season} or {expedition_season}
	CmdS2CSpriteChange       uint16 = 1131
	CmdC2SRebirth            uint16 = 1132
	CmdS2CRebirthResult      uint16 = 1133
	CmdC2SGuildWar           uint16 = 1134 // {action: query|enter|bid|season}; bid raises by one configured step
	CmdS2CGuildWar           uint16 = 1135 // schedule, siege rules, bids, scores, flags, lord and result OR {season}
	CmdC2SMarriage           uint16 = 1146 // {action:info|propose|accept|decline|teleport|claim|divorce,name?}
	CmdS2CMarriage           uint16 = 1147 // private spouse, proposal, costs and cooldowns
	CmdC2SFriend             uint16 = 1140 // {action:info|request|accept|decline|remove|block|unblock|history|send,name?,text?}
	CmdS2CFriend             uint16 = 1141 // {rows,limit,msg,peer?,history?}; history marks the thread read
	CmdC2SMentor             uint16 = 1136 // {action: info|invite|accept|decline|dissolve|buy, name?: string, buy requires id,cost,serial}
	CmdS2CMentor             uint16 = 1137 // authoritative roster, pending invite, rules, rewards and result
	CmdC2SEscort             uint16 = 1165 // {action: info|refresh|accept}
	CmdS2CEscort             uint16 = 1166 // offer, active cart snapshot or settlement
	CmdC2SMining             uint16 = 1173 // {action: info|mine|upgrade|refine, id?: node or recipe ID, count?: 1..10 for batch refine}
	CmdS2CMining             uint16 = 1174 // current map nodes, progression, stock and recipes
	CmdC2SCraft              uint16 = 1175 // {action: info|make, id?: recipe ID}
	CmdS2CCraft              uint16 = 1176 // recipe states, progression, quality, message and optional season {month,gold,top,me}
	CmdC2SFishing            uint16 = 1171 // {action: info|cast|reel|upgrade|sell|cook, species?:1..4}
	CmdS2CFishing            uint16 = 1172 // timing, stock, records and leaderboard
	CmdC2STreasure           uint16 = 1163 // {action: info|dig|cave|claimCave|leaveCave}
	CmdS2CTreasure           uint16 = 1164 // {mapId,x,y,stage,stages,left,msg,ambush,revealed,season,field} or {field,notice}
	CmdC2SSweep              uint16 = 1155 // {action:info|claim|sweep|first, kind?, fee?, id?}
	CmdS2CSweep              uint16 = 1156 // {rows,msg,claimed,first,best}
	CmdC2SStory              uint16 = 1182 // {action:info|scene|claim,id?:one-based chapter,choice?:1|2}
	CmdS2CStory              uint16 = 1183 // {chapter,completed,total,count,msg}
	CmdC2SCardAlbum          uint16 = 1231 // {id,target} -> S2CCodex
	CmdC2SCodex              uint16 = 1159 // {} read-only
	CmdC2SQuiz               uint16 = 1193 // info | start | answer(day,index,choice) | claim(day) | season
	CmdS2CQuiz               uint16 = 1194 // current question, progress, reward and weekly top five, or {season}
	CmdC2SMerc               uint16 = 1191
	CmdS2CMercAOI            uint16 = 1192
	CmdC2SClassAdvance       uint16 = 1190 // {tier}, reply via AttrSync
	CmdC2SSecret             uint16 = 1188 // {action:info|enter|leave|season,tier}
	CmdS2CSecret             uint16 = 1189 // {keys,best,tiers,tier,left,seconds,msg} or {season}
	CmdS2CMapEvent           uint16 = 1308 // mapId,active,kind,x,y,left,seconds,mine,goal,reward
	CmdS2CInvasion           uint16 = 1187 // {active,wave,waves,x,y,left,total,points,mine,seconds}
	CmdC2SJournal            uint16 = 1359 // action, day, slot, target, rolls
	CmdS2CJournal            uint16 = 1360 // daily jobs, escort chain and discoveries
	CmdC2SPvP                uint16 = 1900 // contracts: info|post|accept|claim; cup: info|join|leave
	CmdS2CPvP                uint16 = 1901
	CmdC2SBounty             uint16 = 1185 // {action:info|accept|refresh|claim,date,refresh,id}
	CmdS2CBounty             uint16 = 1186 // {date,refresh,remaining,limit,accepted,rank,points,rows,msg,season?} (progress pushes omit season)
	CmdC2SGearCodex          uint16 = 1184 // {id,target} -> S2CCodex with gear and msg
	CmdC2SRedPacket          uint16 = 1161 // season | rules | send(channel,total,count) | info(id) | claim(id)
	CmdS2CRedPacket          uint16 = 1162 // {season} or action, id, msg, rules? or packet?
	CmdS2CCodex              uint16 = 1160 // tabs [monsters,items,maps,titles], pages, defense, rewards
	CmdC2SFarm               uint16 = 1157 // {action,peer?,plot? (zero-based),seed? (1..3)}
	CmdS2CFarm               uint16 = 1158 // farm snapshot or {msg}
	CmdC2STower              uint16 = 1114
	CmdS2CTowerState         uint16 = 1115

	// CmdErrorFlag is OR'ed into an unknown cmd when rejecting it.
	CmdErrorFlag uint16 = 0x8000
)

// RegisterReq is C2S_Register (1001).
type RegisterReq struct {
	EmptyRoster bool   `json:"emptyRoster,omitempty"`
	Username    string `json:"username"`
	Password    string `json:"password"`
	ClassID     int    `json:"classId,omitempty"`
}

// RegisterResult is S2C_RegisterResult (1002).
type RegisterResult struct {
	OK        bool   `json:"ok"`
	Msg       string `json:"msg"`
	AccountID int64  `json:"accountId"`
}

// LoginReq is C2S_Login (1003).
type LoginReq struct {
	Username string `json:"username"`
	Password string `json:"password"`
}

// LoginResult is S2C_LoginResult (1004).
type LoginResult struct {
	OK        bool   `json:"ok"`
	Msg       string `json:"msg"`
	Token     string `json:"token"`
	AccountID int64  `json:"accountId"`
	Class     int    `json:"class"`
}

// ErrorResult is the payload for an unknown cmd (cmd|CmdErrorFlag).
type ErrorResult struct {
	OK  bool   `json:"ok"`
	Msg string `json:"msg"`
}

// Point is an integer tile coordinate.
type Point struct {
	X int `json:"x"`
	Y int `json:"y"`
}

// EnterGameReq is C2S_EnterGame (1005).
type EnterGameReq struct {
	CharacterID int64  `json:"characterId,omitempty"`
	Token       string `json:"token"`
}

// EnterGameResult is S2C_EnterGameResult (1006).
type EnterGameResult struct {
	QuickPhrases [3]string `json:"quickPhrases"`
	Emotes       []string  `json:"emotes,omitempty"`
	CharacterID  int64     `json:"characterId,omitempty"`
	OK           bool      `json:"ok"`
	Msg          string    `json:"msg"`
	EntityID     int64     `json:"entityId"`
	Name         string    `json:"name"`
	X            int       `json:"x"`
	Y            int       `json:"y"`
	MapID        string    `json:"mapId"`
	Class        int       `json:"class"`
	// CatalogVersion is the hash of /content/catalog.json; the client
	// refetches its cached catalog when it differs.
	CatalogVersion string `json:"catalogVersion,omitempty"`
}

// ContentChanged is S2C_ContentChanged (1079).
type ContentChanged struct {
	Version string `json:"version"`
}

// MoveReq is C2S_Move (1007).
type MoveReq struct {
	Path []Point `json:"path"`
}

// MoveResult is S2C_MoveResult (1008).
type MoveResult struct {
	OK  bool   `json:"ok"`
	Msg string `json:"msg"`
	// Seq also lives in the frame header; these additive fields let a rejected
	// prediction recover without interpreting a remote interpolation broadcast.
	Seq      uint32        `json:"seq"`
	EntityID int64         `json:"entityId,omitempty"`
	Tile     *Point        `json:"tile,omitempty"`
	Position *MovePosition `json:"position,omitempty"`
	Path     []Point       `json:"path,omitempty"`
	Speed    float64       `json:"speed,omitempty"`
}

type MovePosition struct {
	X float64 `json:"x"`
	Y float64 `json:"y"`
}

// EntityMove is S2C_EntityMove (1009).
type EntityMove struct {
	MountJump bool    `json:"mountJump,omitempty"`
	SkillID   int     `json:"skillId,omitempty"`
	EntityID  int64   `json:"entityId"`
	Path      []Point `json:"path"`
	Speed     float64 `json:"speed"`
}

type Appearance struct {
	ID    int    `json:"id" yaml:"id"`
	Tint  string `json:"tint" yaml:"tint"`
	Aura  string `json:"aura" yaml:"aura"`
	Frame string `json:"frame" yaml:"frame"`
}

// AOIEntity is one visible player or monster inside an AOI snapshot.
// Class is the player's class (1 warrior, 2 mage, 3 elf) so other clients draw the right sprite;
// it is omitted for monsters, npcs and drops. Wings is the worn wings tplId
// (401-403/411-413), omitted when none.
type AOIEntity struct {
	Appearance  *Appearance `json:"appearance,omitempty"`
	Wild        int         `json:"wild,omitempty"`
	Rebirth     int         `json:"rebirth,omitempty"`
	Mount       int         `json:"mount,omitempty"`
	MercTier    int         `json:"mercTier,omitempty"`
	MountStar   int         `json:"mountStar,omitempty"`
	MountTint   string      `json:"mountTint,omitempty"`
	Sprite      int         `json:"sprite,omitempty"`
	SpriteStage int         `json:"sprite_stage,omitempty"`
	Title       string      `json:"title,omitempty"`
	Spouse      string      `json:"spouse,omitempty"`
	ID          int64       `json:"id"`
	Name        string      `json:"name"`
	X           int         `json:"x"`
	Y           int         `json:"y"`
	Kind        string      `json:"kind"`
	TplID       int         `json:"tplId"`
	HP          int         `json:"hp"`
	MaxHP       int         `json:"maxHp"`
	Class       int         `json:"class,omitempty"`
	Wings       int         `json:"wings,omitempty"`
	// PK is the name colour of a player: 0 normal, 1 warned, 2 murderer, 3 outlaw.
	PK int `json:"pk,omitempty"`
}

// AttackReq is C2S_Attack (1015). The client names a target and a skill; the server rolls the hit.
type AttackReq struct {
	TargetID  int64  `json:"targetId"`
	SkillID   int    `json:"skillId"`
	Direction *Point `json:"direction,omitempty"`
}

// AttackResult is S2C_AttackResult (1025). A false result means no Damage was emitted for that swing.
// Crit/Miss summarize the primary target of an accepted swing (AOE uses the first target).
type AttackResult struct {
	OK   bool   `json:"ok"`
	Msg  string `json:"msg"`
	Crit bool   `json:"crit,omitempty"`
	Miss bool   `json:"miss,omitempty"`
}

// Damage is S2C_Damage (1016), one event per defender hit.
// Amount is at least 1 for a real hit. Amount 0 is a heal: do not subtract it.
// The healed total is TargetHP (also pushed as AttrSync). SkillID is the skill,
// so 303 with amount 0 is 治愈术 and not a zero-damage strike. Exc marks an
// excellent hit (卓越一击, x1.5) so clients can show it.
// Crit is the luck-style critical (max roll); Miss is a failed hit check (amount 0).
type Damage struct {
	Combo       *Combo `json:"combo,omitempty"`
	Element     string `json:"element,omitempty"`
	AttackerID  int64  `json:"attackerId"`
	TargetID    int64  `json:"targetId"`
	SkillID     int    `json:"skillId"`
	Amount      int    `json:"amount"`
	TargetHP    int    `json:"targetHp"`
	TargetMaxHP int    `json:"targetMaxHp"`
	Exc         bool   `json:"exc,omitempty"`
	Crit        bool   `json:"crit,omitempty"`
	Miss        bool   `json:"miss,omitempty"`
}

type Combo struct {
	LinkBonus  int `json:"linkBonus,omitempty"` // included in bonus
	Hits       int `json:"hits"`
	Best       int `json:"best"`
	Bonus      int `json:"bonus"`
	WindowMS   int `json:"windowMs"`
	NextHits   int `json:"nextHits"`
	NextBonus  int `json:"nextBonus"`
	BaseDamage int `json:"baseDamage"` // Before combo, elemental modifiers and mitigation.
}

// EntityDie is S2C_EntityDie (1017).
type EntityDie struct {
	RespawnSec int   `json:"respawnSec,omitempty"`
	EntityID   int64 `json:"entityId"`
	KillerID   int64 `json:"killerId"`
}

// ExpGain is S2C_ExpGain (1018). Exp and Level are the player's totals after the grant.
// On level-up the combat stats are the new values and hp/mp are full.
type ExpGain struct {
	EntityID   int64 `json:"entityId"`
	Exp        int   `json:"exp"`
	Level      int   `json:"level"`
	LeveledUp  bool  `json:"leveledUp"`
	HP         int   `json:"hp"`
	MaxHP      int   `json:"maxHp"`
	MP         int   `json:"mp"`
	MaxMP      int   `json:"maxMp"`
	Atk        int   `json:"atk"`
	Def        int   `json:"def"`
	Matk       int   `json:"matk"`
	Mdef       int   `json:"mdef"`
	Str        int   `json:"str"`
	Agi        int   `json:"agi"`
	Vit        int   `json:"vit"`
	Ene        int   `json:"ene"`
	FreePoints int   `json:"freePoints"`
}

// DropInfo is one stack lying on a tile. Lvl and Exc describe a dropped
// equipment piece (enhancement level, excellent option codes). Luck marks
// whether the drop carries the lucky flag.
type DropInfo struct {
	ID    int64    `json:"id"`
	TplID int      `json:"tplId"`
	Count int      `json:"count"`
	X     int      `json:"x"`
	Y     int      `json:"y"`
	Lvl   int      `json:"lvl,omitempty"`
	Exc   []string `json:"exc,omitempty"`
	Luck  bool     `json:"luck,omitempty"`
}

// DropSpawn is S2C_DropSpawn (1019).
type DropSpawn struct {
	Drops []DropInfo `json:"drops"`
}

// DropDespawn is S2C_DropDespawn (1020).
type DropDespawn struct {
	IDs []int64 `json:"ids"`
}

// PickUpReq is C2S_PickUp (1021).
type PickUpReq struct {
	Auto   bool  `json:"auto,omitempty"`
	DropID int64 `json:"dropId"`
}

// PickUpResult is S2C_PickUpResult (1022). Count is the picker's stack of TplID after the attempt.
// The same shape is reused when UseItem fails.
type PickUpResult struct {
	ScoreDelta *int   `json:"scoreDelta,omitempty"`
	Mailed     bool   `json:"mailed,omitempty"`
	OK         bool   `json:"ok"`
	Msg        string `json:"msg"`
	DropID     int64  `json:"dropId"`
	TplID      int    `json:"tplId"`
	Count      int    `json:"count"`
}

// UseItemReq is C2S_UseItem (1023).
type UseItemReq struct {
	TplID int `json:"tplId"`
}

// BuffState is one active timed buff on the AttrSync owner. RemainMs is the
// server time left (ShieldUntil - now) when the frame was built, at least 1.
type BuffState struct {
	SkillID  int `json:"skillId"`
	RemainMs int `json:"remainMs"`
}

type RebirthRequest struct {
	Next int `json:"next"`
	Gold int `json:"gold"`
	Gems int `json:"gems"`
}

type Advancement struct {
	Tier   int            `json:"tier"`
	Kills  int            `json:"kills"`
	Badge  string         `json:"badge"`
	Stages []AdvanceStage `json:"stages"`
}
type AdvanceStage struct {
	Level   int    `json:"level"`
	Goal    int    `json:"goal"`
	Percent int    `json:"percent"`
	Title   string `json:"title"`
}

type RebirthBase struct {
	Str int `json:"str"`
	Agi int `json:"agi"`
	Vit int `json:"vit"`
	Ene int `json:"ene"`
}

type RebirthOffer struct {
	Base    *RebirthBase `json:"base,omitempty"` // Lv.1 before spending reissued points
	Max     int          `json:"max"`
	Level   int          `json:"level"`
	Points  int          `json:"points"`
	Percent int          `json:"percent"`
	Gold    int          `json:"gold"`
	Gems    int          `json:"gems"`
	GemID   int          `json:"gemId"`
	Title   string       `json:"title"`
}

// AttrSync is S2C_AttrSync (1024). Combat stats include worn gear.
// Buffs is always present (empty when none) so clients can tell a server that
// syncs buffs from an old one; it lists only the owner's active buffs.
type AttrSync struct {
	TerritoryAttack int           `json:"territoryAttack"`
	Rebirth         int           `json:"rebirth"`
	Advance         *Advancement  `json:"advance,omitempty"`
	Merc            any           `json:"merc,omitempty"`
	MercMsg         string        `json:"mercMsg,omitempty"`
	AdvanceMsg      string        `json:"advanceMsg,omitempty"`
	RebirthOffer    *RebirthOffer `json:"rebirthOffer,omitempty"`
	Power           int           `json:"power"`
	EntityID        int64         `json:"entityId"`
	HP              int           `json:"hp"`
	MaxHP           int           `json:"maxHp"`
	MP              int           `json:"mp"`
	MaxMP           int           `json:"maxMp"`
	Level           int           `json:"level"`
	Exp             int           `json:"exp"`
	Atk             int           `json:"atk"`
	Def             int           `json:"def"`
	Matk            int           `json:"matk"`
	Mdef            int           `json:"mdef"`
	Str             int           `json:"str"`
	Agi             int           `json:"agi"`
	Vit             int           `json:"vit"`
	Ene             int           `json:"ene"`
	FreePoints      int           `json:"freePoints"`
	Buffs           []BuffState   `json:"buffs"`
	// Rounded PvE ratings (not target-specific chances) and on-hit percentages.
	// Send zero explicitly. No leadership stat or rebirth counter exists yet.
	AttackRate  int `json:"attackRate"`
	DefenseRate int `json:"defenseRate"`
	CritRatePct int `json:"critRatePct"`
	ExcRatePct  int `json:"excRatePct"`
}

// AddStatReq is C2S_AddStatPoint (1043). Stat is str, agi, vit, or ene.
type AddStatReq struct {
	Stat string `json:"stat"`
}

// AddStatResult is S2C_AddStatResult (1044).
type AddStatResult struct {
	OK         bool   `json:"ok"`
	Msg        string `json:"msg"`
	Stat       string `json:"stat"`
	Str        int    `json:"str"`
	Agi        int    `json:"agi"`
	Vit        int    `json:"vit"`
	Ene        int    `json:"ene"`
	FreePoints int    `json:"freePoints"`
}

// InvSlot is one bag cell. Slot is the index; tplId 0 is empty. Lvl is the
// enhancement level (+0..+9) and Exc the excellent option codes of equipment.
// Luck marks whether the item carries the lucky flag.
type InvSlot struct {
	EquipBlocked bool         `json:"equipBlocked,omitempty"`
	SetChanges   []SetChange  `json:"setChanges,omitempty"`
	Score        int          `json:"score,omitempty"`
	ScoreDelta   *int         `json:"scoreDelta,omitempty"`
	Pity         int          `json:"pity,omitempty"`
	Reforge      *ReforgeView `json:"reforge,omitempty"`
	GemSlots     *int         `json:"gemSlots,omitempty"`
	PowerDelta   *int         `json:"powerDelta,omitempty"`  // signed swap preview; zero is distinct from absent
	EnhanceGain  *int         `json:"enhanceGain,omitempty"` // next successful +level vs wearing this item as-is
	Slot         int          `json:"slot"`
	TplID        int          `json:"tplId"`
	Count        int          `json:"count"`
	Lvl          int          `json:"lvl,omitempty"`
	Exc          []string     `json:"exc,omitempty"`
	Luck         bool         `json:"luck,omitempty"`
}

// WornSlot is one equipped item inside an inventory sync.
type WornSlot struct {
	Score    int          `json:"score,omitempty"`
	Attune   *ElementView `json:"attune,omitempty"`
	Pity     int          `json:"pity,omitempty"`
	Reforge  *ReforgeView `json:"reforge,omitempty"`
	GemSlots *int         `json:"gemSlots,omitempty"`
	Slot     string       `json:"slot"`
	TplID    int          `json:"tplId"`
	Lvl      int          `json:"lvl,omitempty"`
	Exc      []string     `json:"exc,omitempty"`
	Luck     bool         `json:"luck,omitempty"`
}

// EnhanceReq is C2S_Enhance (1045): put the jewel in JewelSlot on the bag
// item in ItemSlot. Both are bag indexes.
type EnhanceReq struct {
	UseCharm  bool `json:"useCharm"`
	ItemSlot  int  `json:"itemSlot"`
	JewelSlot int  `json:"jewelSlot"`
}

// EnhanceResult is S2C_EnhanceResult (1046). OK means the jewel was used;
// Success says whether the level went up. Level is the level afterwards.
type EnhanceResult struct {
	OK       bool   `json:"ok"`
	Msg      string `json:"msg"`
	ItemSlot int    `json:"itemSlot"`
	Success  bool   `json:"success"`
	Level    int    `json:"level"`
}

// ChaosReq is C2S_ChaosCombine (1047): combine these bag slots at a chaos NPC.
type ChaosReq struct {
	NpcID int   `json:"npcId"`
	Slots []int `json:"slots"`
}

// ChaosResult is S2C_ChaosResult (1048). OK means the materials were spent;
// Success says whether ResultTplID was made. Rate is the percent used.
type ChaosResult struct {
	OK          bool   `json:"ok"`
	Msg         string `json:"msg"`
	Success     bool   `json:"success"`
	ResultTplID int    `json:"resultTplId"`
	Rate        int    `json:"rate"`
}

// PityRules describes enhancement bonuses in percentage points for 1026.
type PityRules struct {
	Cap   int `yaml:"cap" json:"cap"`
	Step  int `yaml:"step" json:"step"`
	Charm int `yaml:"charm" json:"charm"`
	Boost int `yaml:"boost" json:"boost"`
}

// InventorySync is S2C_InventorySync (1026), the whole bag, worn gear, and gold.
type LootRules struct {
	Target      int  `json:"target"`
	Filter      int  `json:"filter"`
	SkipPotions bool `json:"skipPotions"`
}

type LootState struct {
	LootRules
	Misses map[int]int `json:"misses"`
	Every  int         `json:"every"`
	Chance int         `json:"chance"`
}

type InventorySync struct {
	Loot            *LootState    `json:"loot,omitempty"`
	ExcellentMisses int           `json:"excellentMisses"`
	ExcellentEvery  int           `json:"excellentEvery"`
	Buybacks        []ShopReceipt `json:"buybacks,omitempty"`
	BagToken        string        `json:"bagToken,omitempty"`
	GearScore       bool          `json:"gearScore,omitempty"`
	PityRules       *PityRules    `json:"pityRules,omitempty"`
	UnsocketGold    int           `json:"unsocketGold,omitempty"`
	Capacity        int           `json:"capacity"`
	Maximum         int           `json:"maximum"`
	ExpandStep      int           `json:"expandStep"`
	ExpandCost      int           `json:"expandCost"`
	Gold            int           `json:"gold"`
	Slots           []InvSlot     `json:"slots"`
	Equip           []WornSlot    `json:"equip"`
}

// EquipResult is S2C_EquipResult (1027), the ack for 1030 and 1031.
type EquipResult struct {
	OK        bool   `json:"ok"`
	Msg       string `json:"msg"`
	Slot      int    `json:"slot"`
	EquipSlot string `json:"equipSlot"`
}

// DiscardItemReq is C2S_DiscardItem (1028).
type DiscardItemReq struct {
	Count int `json:"count"`
	Slot  int `json:"slot"`
}

// DiscardResult is S2C_DiscardResult (1029).
type DiscardResult struct {
	OK   bool   `json:"ok"`
	Msg  string `json:"msg"`
	Slot int    `json:"slot"`
}

type GearScoreReq struct {
	Loot   *LootRules `json:"loot,omitempty"`
	Action string     `json:"action"`
}

type GearScoreResult struct {
	OK  bool   `json:"ok"`
	Msg string `json:"msg"`
}

// EquipReq is C2S_Equip (1030). Slot is a bag index.
type EquipReq struct {
	Slot int `json:"slot"`
}

// UnequipReq is C2S_Unequip (1031).
type UnequipReq struct {
	EquipSlot string `json:"equipSlot"`
}

// AOISpawn is S2C_AOISpawn (1011).
type AOISpawn struct {
	Entities []AOIEntity `json:"entities"`
}

// AOIDespawn is S2C_AOIDespawn (1012).
type AOIDespawn struct {
	IDs []int64 `json:"ids"`
}

// ChatReq is C2S_Chat (1013).
type ChatReq struct {
	Slot    int    `json:"slot,omitempty"` // phrase: 1..3
	Channel string `json:"channel"`
	Text    string `json:"text"`
}

// ChatMsg is S2C_Chat (1014).
type ChatMsg struct {
	Slot     int    `json:"slot,omitempty"`
	PacketID int64  `json:"packetId,omitempty"`
	Horn     bool   `json:"horn,omitempty"`
	FromID   int64  `json:"fromId"`
	FromName string `json:"fromName"`
	Channel  string `json:"channel"`
	Text     string `json:"text"`
}

// NpcTalkReq is C2S_NpcTalk (1032). NpcID is the template id, which is also AOI tplId.
type NpcTalkReq struct {
	NpcID int `json:"npcId"`
}

// NpcDialog is S2C_NpcDialog (1033).
// QuestIDs are quests this NPC can accept or turn in right now.
// Kind is shop, quest, teleport, chaos, or event. Teleports lists the
// non-instance maps this teleport NPC can send the player to (never the
// current map). EventID names the activity an event NPC gates. HasVault
// means this NPC keeps the account's vault (1073).
// Too far or unknown is the same cmd with OK false and empty Text/QuestIDs.
type NpcDialog struct {
	Quotes      []ShopQuote  `json:"quotes,omitempty"`
	Conversions []Conversion `json:"conversions,omitempty"`
	OK          bool         `json:"ok"`
	Msg         string       `json:"msg"`
	NpcID       int          `json:"npcId"`
	Name        string       `json:"name"`
	Text        []string     `json:"text"`
	HasShop     bool         `json:"hasShop"`
	QuestIDs    []int        `json:"questIds"`
	Kind        string       `json:"kind,omitempty"`
	Teleports   []Teleport   `json:"teleports,omitempty"`
	EventID     string       `json:"eventId,omitempty"`
	HasVault    bool         `json:"hasVault,omitempty"`
}

// Teleport is one destination a teleport NPC offers.
type Teleport struct {
	MapID    string `json:"mapId"`
	Name     string `json:"name"`
	MinLevel int    `json:"minLevel"`
	Fee      int    `json:"fee"`
}

// TeleportReq is C2S_Teleport (1049). It works anywhere outside an event,
// like MU's /move; the teleport NPC only lists the destinations.
type TeleportReq struct {
	MapID  string `json:"mapId"`
	BossID string `json:"bossId,omitempty"`
}

// TeleportResult is S2C_TeleportResult (1056), the reply to 1049.
// On success S2C_MapChange follows, then the usual enter syncs.
type TeleportResult struct {
	OK    bool   `json:"ok"`
	Msg   string `json:"msg"`
	MapID string `json:"mapId"`
	Gold  int    `json:"gold"`
}

// MapChange is S2C_MapChange (1050). The client drops every view, loads
// MapID, and adopts EntityID as its own id. Inventory, quest, skill, attr
// syncs and the AOI spawn follow as on enter.
type MapChange struct {
	MapID    string `json:"mapId"`
	X        int    `json:"x"`
	Y        int    `json:"y"`
	EntityID int64  `json:"entityId"`
}

// EventEnterReq is C2S_EventEnter (1052), sent at the event's NPC.
type EventEnterReq struct {
	EventID string `json:"eventId"`
	NpcID   int    `json:"npcId"`
}

// EventEnterResult is S2C_EventEnterResult (1053). On success S2C_MapChange
// into the event map follows.
type EventEnterResult struct {
	OK      bool   `json:"ok"`
	Msg     string `json:"msg"`
	EventID string `json:"eventId"`
}

// Encounter shares the server wave deadline (Unix ms) and hints across instances.
type Encounter struct {
	Wave       int    `json:"wave,omitempty"`
	NextWaveAt int64  `json:"nextWaveAt,omitempty"`
	Warning    string `json:"warning,omitempty"`
	Preview    string `json:"preview,omitempty"`
}

// EventState is S2C_EventState (1054), pushed about once a second to every
// player inside an event. Phase is wait, kill, gate, boss, crystal, fight,
// or over. EndsAt is unix ms of the current deadline. Kills/Need track the
// current goal; Score and Rank are this player's (Devil Square). Result is
// empty until the end: win, fail, or done.
type EventState struct {
	Encounter
	EventID string `json:"eventId"`
	Name    string `json:"name"`
	Phase   string `json:"phase"`
	Text    string `json:"text"`
	EndsAt  int64  `json:"endsAt"`
	Kills   int    `json:"kills"`
	Need    int    `json:"need"`
	Score   int    `json:"score"`
	Rank    int    `json:"rank"`
	Result  string `json:"result,omitempty"`
}

// EventSlot is one event in S2C_EventSchedule. State is closed, open (the
// entrance takes players), or running. Times are unix ms of the current or
// next run.
type EventSlot struct {
	Preview  string `json:"preview,omitempty"`
	NpcID    int    `json:"npcId,omitempty"`
	Map      string `json:"map,omitempty"`
	X        int    `json:"x"`
	Y        int    `json:"y"`
	Range    int    `json:"range,omitempty"`
	ID       string `json:"id"`
	Name     string `json:"name"`
	State    string `json:"state"`
	OpensAt  int64  `json:"opensAt"`
	StartsAt int64  `json:"startsAt"`
	EndsAt   int64  `json:"endsAt"`
	MinLevel int    `json:"minLevel"`
}

// EventSchedule is S2C_EventSchedule (1055), sent on enter and whenever an
// event opens, starts, or ends.
type EventSchedule struct {
	Events []EventSlot `json:"events"`
}

// SysNotice is S2C_SysNotice (1051), a server-wide announcement.
// Kind is event, drop, or system.
type SysNotice struct {
	Text string `json:"text"`
	Kind string `json:"kind"`
}

// ShopBuyReq is C2S_ShopBuy (1034).
// Negative tplId redeems a session receipt (-id), count must be 1.
type ShopBuyReq struct {
	NpcID int `json:"npcId"`
	TplID int `json:"tplId"`
	Count int `json:"count"`
}

// OfflineSummary totals all unclaimed intervals. Capped indicates at least
// one reached its 12h limit, not that the aggregate is limited to 720 minutes.
type OfflineSummary struct {
	SessionMinutes int  `json:"sessionMinutes"` // credited this login only, zero on quick reconnect
	Minutes        int  `json:"minutes"`
	Exp            int  `json:"exp"`
	Gold           int  `json:"gold"`
	Capped         bool `json:"capped"`
}

type FestivalOffer struct {
	ID     int    `json:"id"`
	Name   string `json:"name"`
	Count  int    `json:"count"`
	Cost   int    `json:"cost"`
	Left   int    `json:"left"`
	Bought int    `json:"bought"`
}
type FestivalState struct {
	Name         string          `json:"name"`
	Start        string          `json:"start"`
	End          string          `json:"end"`
	Open         bool            `json:"open"`
	Balance      int             `json:"balance"`
	Offers       []FestivalOffer `json:"offers"`
	Days         int             `json:"days"`
	Day          int             `json:"day"`
	Claimed      bool            `json:"claimed"`
	Gold         []int           `json:"gold"`
	Lanterns     []int           `json:"lanterns"`
	BoostSeconds int64           `json:"boostSeconds"`
	ExpPct       int             `json:"expPct"`
	OfflineDays  int64           `json:"offlineDays"`
	CooldownDays int64           `json:"cooldownDays"`
}

type DailyClaim struct {
	Bought *int   `json:"bought,omitempty"` // festival: expected purchase count, including zero
	Date   string `json:"date"`
	Kind   string `json:"kind"` // task, chest, signin, weeklyact, monthsignin, login, festival
	ID     int    `json:"id"`   // stable task slot (1-based), threshold or cycle day
}
type DailyResult struct {
	OK  bool   `json:"ok"`
	Msg string `json:"msg"`
}
type DailyTask struct {
	ID      int    `json:"id"`
	Name    string `json:"name"`
	Count   int    `json:"count"`
	Target  int    `json:"target"`
	Points  int    `json:"points"`
	Gold    int    `json:"gold"`
	Exp     int    `json:"exp"`
	Claimed bool   `json:"claimed"`
}
type DailyChest struct {
	Points  int  `json:"points"`
	Gold    int  `json:"gold"`
	Chance  int  `json:"chance"`
	Claimed bool `json:"claimed"`
}
type WeeklyActTier struct {
	Points  int  `json:"points"`
	Gold    int  `json:"gold"`
	Claimed bool `json:"claimed"`
}
type WeeklyActState struct {
	Week       string          `json:"week"`
	Points     int             `json:"points"`
	Milestones []WeeklyActTier `json:"milestones"`
}

type MonthSigninTier struct {
	Days    int  `json:"days"`
	Gold    int  `json:"gold"`
	Claimed bool `json:"claimed"`
}
type MonthSigninState struct {
	Month      string            `json:"month"`
	Days       int               `json:"days"`
	Milestones []MonthSigninTier `json:"milestones"`
}

type DailyCircuit struct {
	Dungeon    string      `json:"dungeon"`
	Tomorrow   string      `json:"tomorrow"`
	Loot       int         `json:"loot"`
	Clear      bool        `json:"clear"`
	Claimed    bool        `json:"claimed"`
	Recover    int         `json:"recover"`
	FreezeUsed bool        `json:"freezeUsed"`
	Week       string      `json:"week"`
	Rush       []RushStage `json:"rush"`
}

type RushStage struct {
	Name    string `json:"name"`
	Site    string `json:"site"`
	Gold    int    `json:"gold"`
	Done    bool   `json:"done"`
	Claimed bool   `json:"claimed"`
}

type DailyState struct {
	Circuit     DailyCircuit      `json:"circuit"`
	ResetIn     int               `json:"resetIn"` // seconds to Shanghai midnight
	Festival    *FestivalState    `json:"festival,omitempty"`
	MonthSignin *MonthSigninState `json:"monthsignin,omitempty"`
	WeeklyAct   *WeeklyActState   `json:"weeklyact,omitempty"`
	Date        string            `json:"date"`
	Tasks       []DailyTask       `json:"tasks"`
	Points      int               `json:"points"`
	Chests      []DailyChest      `json:"chests"`
	Signin      []int             `json:"signin"`
	Day         int               `json:"day"`
	Signed      bool              `json:"signed"`
	Claimable   bool              `json:"claimable"`
}

type OfflineClaimResult struct {
	OK  bool   `json:"ok"`
	Msg string `json:"msg"`
}

type RecycleReq struct {
	Quality string `json:"quality"` // legacy white/white_blue or scoped pick_white/pick_white_blue/sell
	Slots   []int  `json:"slots,omitempty"`
	Token   string `json:"token,omitempty"`
	NpcID   int    `json:"npcId,omitempty"`
}

type RecycleResult struct {
	Sold  bool   `json:"sold,omitempty"`
	OK    bool   `json:"ok"`
	Msg   string `json:"msg"`
	Count int    `json:"count"`
	Gold  int    `json:"gold"` // gains, not balances
	Exp   int    `json:"exp"`
}

// ShopSellReq is C2S_ShopSell (1036). Count must equal the whole stack in Slot.
type ShopSellReq struct {
	NpcID int `json:"npcId"`
	Slot  int `json:"slot"`
	Count int `json:"count"`
}

// ShopQuote is a snapshot. Optional expectedUnit guards a trade, never sets its price.
type ShopQuote struct {
	TplID int `json:"tplId"`
	Base  int `json:"base"`
	Buy   int `json:"buy"`
	Sell  int `json:"sell"`
}

type Conversion struct {
	ID     int `json:"id"`
	Input  int `json:"input"`
	Need   int `json:"need"`
	Output int `json:"output"`
	Yield  int `json:"yield"`
}

type ConvertMaterialReq struct {
	NpcID int `json:"npcId"`
	ID    int `json:"id"`
	Count int `json:"count"`
}

type ConvertMaterialResult struct {
	OK     bool   `json:"ok"`
	Msg    string `json:"msg"`
	Output int    `json:"output,omitempty"`
	Count  int    `json:"count,omitempty"`
}

// ShopResult reports the traded unit and refreshed prices after the attempt.
type ShopResult struct {
	Quotes []ShopQuote `json:"quotes,omitempty"`
	Unit   int         `json:"unit,omitempty"`
	OK     bool        `json:"ok"`
	Msg    string      `json:"msg"`
	Gold   int         `json:"gold"`
}

// QuestIDReq is C2S_QuestAccept (1037) and C2S_QuestComplete (1038).
type QuestIDReq struct {
	QuestID int `json:"questId"`
}

// QuestKill is progress on one monster template.
type QuestKill struct {
	TplID int `json:"tplId"`
	Count int `json:"count"`
}

// QuestProg is progress on one non-kill (guide) objective type.
type QuestProg struct {
	Type  string `json:"type"`
	Count int    `json:"count"`
}

// QuestView is one accepted or finished quest.
type QuestView struct {
	ID    int         `json:"id"`
	Kills []QuestKill `json:"kills"`
	Prog  []QuestProg `json:"prog,omitempty"`
	Done  bool        `json:"done"`
}

// QuestSync is S2C_QuestSync (1039), the full quest list including finished ones.
type QuestSync struct {
	Quests []QuestView `json:"quests"`
}

// QuestResult is S2C_QuestResult (1040).
type QuestResult struct {
	OK      bool   `json:"ok"`
	Msg     string `json:"msg"`
	QuestID int    `json:"questId"`
}

// SkillState is one skill this class can cast. Level 0 means unlearned
// (except innate 普攻/突进 which always report at least 1).
type SkillState struct {
	Mastery      int     `json:"mastery"`
	Practice     int     `json:"practice,omitempty"`
	NextPractice int     `json:"nextPractice,omitempty"`
	Variant      int     `json:"variant,omitempty"`
	Mult         float64 `json:"mult,omitempty"`
	DurationMs   int     `json:"durationMs,omitempty"`
	Range        int     `json:"range,omitempty"`
	AOERadius    int     `json:"aoeRadius,omitempty"`
	MP           int     `json:"mp"`
	CDMs         int     `json:"cdMs"`
	CooldownMs   int64   `json:"cooldownMs"`
	SkillID      int     `json:"skillId"`
	Level        int     `json:"level"`
	Exp          int     `json:"exp,omitempty"`
}

// SkillSync is S2C_SkillSync (1042), sent after EnterGame.
type SkillSync struct {
	Talents *TalentTree  `json:"talents,omitempty"`
	Bar     [4]int       `json:"bar"`
	Skills  []SkillState `json:"skills"`
}

// SkillLevelUp is S2C_SkillLevelUp (1041), pushed when a cast levels a skill.
type SkillLevelUp struct {
	SkillID int `json:"skillId"`
	Level   int `json:"level"`
}

// LearnSkillReq is C2S_LearnSkill (1100): learn (level=1) or gold-upgrade to Level.
type LearnSkillReq struct {
	Talent  *TalentAction `json:"talent,omitempty"`
	Variant *int          `json:"variant,omitempty"` // 1 potency / 2 haste instead of level
	SkillID int           `json:"skillId"`
	Level   int           `json:"level"`
}

// LearnSkillResult is S2C_LearnSkillResult (1101).
type LearnSkillResult struct {
	OK      bool   `json:"ok"`
	Msg     string `json:"msg"`
	SkillID int    `json:"skillId"`
	Level   int    `json:"level"`
	Gold    int    `json:"gold"`
}

// PartyInviteReq is C2S_PartyInvite (1057): invite a player in view.
type PartyInviteReq struct {
	TargetID int64 `json:"targetId"`
}

// PartyInvite is S2C_PartyInvite (1058), shown to the invited player.
type PartyInvite struct {
	FromID   int64  `json:"fromId"`
	FromName string `json:"fromName"`
}

// PartyReplyReq is C2S_PartyReply (1059). FromID is the inviter's entity id.
type PartyReplyReq struct {
	FromID int64 `json:"fromId"`
	Accept bool  `json:"accept"`
}

// PartyMember is one row of S2C_PartySync. AccountID is the stable key:
// entity ids change when a member changes map.
type PartyMember struct {
	AccountID int64  `json:"accountId"`
	Name      string `json:"name"`
	Class     int    `json:"class"`
	Level     int    `json:"level"`
	HP        int    `json:"hp"`
	MaxHP     int    `json:"maxHp"`
	MapID     string `json:"mapId"`
}

// PartySync is S2C_PartySync (1061), pushed on every change. No members
// means the player is not in a party.
type PartySync struct {
	LootMode string        `json:"lootMode,omitempty"`
	Campfire *Campfire     `json:"campfire,omitempty"`
	LeaderID int64         `json:"leaderId"`
	Members  []PartyMember `json:"members"`
}

// Campfire is personal, even when the roster is shared.
type Campfire struct {
	Range   int `json:"range"`
	Seconds int `json:"seconds"`
	Exp     int `json:"exp"`
	Cap     int `json:"cap"`
	Earned  int `json:"earned"`
	Nearby  int `json:"nearby"`
}

// PartyKickReq is C2S_PartyKick (1099). TargetAccountID is the stable
// PartyMember.AccountID (entity ids change on map transfer).
type PartyKickReq struct {
	TargetAccountID int64 `json:"targetAccountId"`
}

// PartyResult is S2C_PartyResult (1062): the outcome of 1057/1059/1060/1099 for
// the sender, and "declined" for an inviter whose invite was turned down.
type PartyResult struct {
	OK  bool   `json:"ok"`
	Msg string `json:"msg"`
}

// TradeRequestReq is C2S_TradeRequest (1063): ask a player nearby to trade.
type TradeRequestReq struct {
	TargetID int64 `json:"targetId"`
}

// TradeRequest is S2C_TradeRequest (1064), shown to the asked player.
type TradeRequest struct {
	FromID   int64  `json:"fromId"`
	FromName string `json:"fromName"`
}

// TradeReplyReq is C2S_TradeReply (1065).
type TradeReplyReq struct {
	FromID int64 `json:"fromId"`
	Accept bool  `json:"accept"`
}

// TradeOfferReq is C2S_TradeOffer (1066): the whole offer, bag slots and
// gold. It replaces the previous offer and unlocks both sides.
type TradeOfferReq struct {
	Slots []int `json:"slots"`
	Gold  int   `json:"gold"`
}

// TradeSide is one side of S2C_TradeState.
type TradeSide struct {
	Items  []InvSlot `json:"items"`
	Gold   int       `json:"gold"`
	Locked bool      `json:"locked"`
}

// TradeState is S2C_TradeState (1069). Open false closes the window.
type TradeState struct {
	Open        bool      `json:"open"`
	PartnerID   int64     `json:"partnerId"`
	PartnerName string    `json:"partnerName"`
	Mine        TradeSide `json:"mine"`
	Theirs      TradeSide `json:"theirs"`
}

// TradeResult is S2C_TradeResult (1070): request/offer refusals, "declined",
// "cancelled", and OK true when the exchange went through.
type TradeResult struct {
	OK  bool   `json:"ok"`
	Msg string `json:"msg"`
}

// PkModeReq is C2S_PkMode (1071). Attacking players needs PK mode on.
type PkModeReq struct {
	On bool `json:"on"`
}

// PkState is S2C_PkState (1072): sent on enter, on toggle, and when the PK
// count changes. Level 0 normal, 1 warned (orange), 2 murderer (red).
type PkState struct {
	On    bool `json:"on"`
	Count int  `json:"count"`
	Level int  `json:"level"`
}

// VaultReq is C2S_VaultOpen (1073), C2S_VaultPut (1074, Slot = bag slot),
// and C2S_VaultTake (1075, Slot = vault slot).
type VaultReq struct {
	Action string `json:"action,omitempty"`
	Amount int    `json:"amount,omitempty"`
	NpcID  int    `json:"npcId"`
	Slot   int    `json:"slot"`
}

// VaultSync is S2C_VaultSync (1076): the whole vault after open/put/take,
// or OK false with a reason. A successful put/take also pushes 1026.
type VaultSync struct {
	Capacity   int       `json:"capacity"`
	Maximum    int       `json:"maximum"`
	ExpandStep int       `json:"expandStep"`
	ExpandCost int       `json:"expandCost"`
	Gold       int       `json:"gold"`
	GoldCap    int       `json:"goldCap"`
	OK         bool      `json:"ok"`
	Msg        string    `json:"msg"`
	Slots      []InvSlot `json:"slots"`
}

// ArenaRequest accepts info, season, refresh, challenge (offered target and quoted fee), or leave.
type ArenaRequest struct {
	Month    string `json:"month"`
	Revision int    `json:"revision"`
	Ban      int    `json:"ban"`
	Picks    []int  `json:"picks"`
	Focus    int    `json:"focus"`
	Action   string `json:"action"`
	Target   int64  `json:"target"`
	Fee      int    `json:"fee"`
}
type LadderDivision struct {
	Name string `json:"name"`
	Min  int    `json:"min"`
	Gold int    `json:"gold"`
}
type LadderState struct {
	LastDay   int              `json:"lastDay"`
	NextDecay int              `json:"nextDecay"`
	NextLoss  int              `json:"nextLoss"`
	Season    string           `json:"season"`
	Days      int              `json:"days"`
	Score     int              `json:"score"`
	Division  int              `json:"division"`
	Peak      int              `json:"peak"`
	Promoting bool             `json:"promoting"`
	Wins      int              `json:"wins"`
	Losses    int              `json:"losses"`
	Series    int              `json:"series"`
	Grace     int              `json:"grace"`
	Decay     int              `json:"decay"`
	Win       int              `json:"win"`
	Loss      int              `json:"loss"`
	Divisions []LadderDivision `json:"divisions"`
}
type ArenaReward struct {
	Rank int `json:"rank"`
	Gold int `json:"gold"`
}

type ArenaLive struct {
	ID      int64     `json:"id"`
	Names   [2]string `json:"names"`
	Classes [2]int    `json:"classes"`
	Score   [2]int    `json:"score"`
	HP      [2]int    `json:"hp"`
	MaxHP   [2]int    `json:"maxHp"`
	Seconds int       `json:"seconds"`
	Result  string    `json:"result"`
}

type ArenaState struct {
	Live     *ArenaLive     `json:"live,omitempty"`
	Band     int            `json:"band,omitempty"`
	Seconds  int            `json:"seconds,omitempty"`
	Power    int            `json:"power,omitempty"`
	Season   map[string]any `json:"season,omitempty"`
	Ladder   *LadderState   `json:"ladder,omitempty"`
	Rank     int            `json:"rank"`
	Points   int            `json:"points"`
	Free     int            `json:"free"`
	Daily    int            `json:"daily,omitempty"`
	PaidFee  int            `json:"paidFee,omitempty"`
	PaidUsed int            `json:"paidUsed,omitempty"`
	Fee      int            `json:"fee"`
	Rewards  []ArenaReward  `json:"rewards,omitempty"`
	Choices  []RankEntry    `json:"choices"`
	Active   bool           `json:"active"`
	Result   string         `json:"result"`
	Delta    int            `json:"delta"`
	Msg      string         `json:"msg"`
}

// RankEntry is one row of S2C_RankResult (1081). Equal rebirth+level+exp share a
// competition rank; arena ties are broken by character ID.
type RankEntry struct {
	WinDelta  int    `json:"winDelta,omitempty"` // arena challenge estimates at offer time
	LossDelta int    `json:"lossDelta,omitempty"`
	Rebirth   int    `json:"rebirth"`
	ID        int64  `json:"id,omitempty"`
	Points    int    `json:"points,omitempty"`
	Best      int    `json:"best,omitempty"`
	Power     int    `json:"power,omitempty"` // absent on legacy offline snapshots
	Rank      int    `json:"rank"`
	Name      string `json:"name"`
	Level     int    `json:"level"`
	Exp       int    `json:"exp"`
	Class     int    `json:"class"`
}

type HallChampion struct {
	Board string `json:"board"`
	Name  string `json:"name"`
	Score string `json:"score"`
	Title string `json:"title"`
}

type HallWeek struct {
	Week      string         `json:"week"`
	Baseline  bool           `json:"baseline"`
	Until     int64          `json:"until"` // exclusive Unix seconds, Shanghai Monday
	Champions []HallChampion `json:"champions"`
}

// RankResult is S2C_RankResult (1081). Updated is the snapshot unix ms.
type RankResult struct {
	ServerNow int64       `json:"serverNow,omitempty"` // Unix seconds, not the cached snapshot time
	HallGold  int         `json:"hallGold,omitempty"`
	Hall      []HallWeek  `json:"hall,omitempty"`
	OK        bool        `json:"ok"`
	Msg       string      `json:"msg,omitempty"`
	Updated   int64       `json:"updated"`
	Entries   []RankEntry `json:"entries"`
	Arena     []RankEntry `json:"arena,omitempty"`
	Tower     []RankEntry `json:"tower,omitempty"`
}

// MailAttachment is one attached item on a system mail.
type MailAttachment struct {
	Gold  int      `json:"gold,omitempty"`
	TplID int      `json:"tplId"`
	Count int      `json:"count"`
	Level int      `json:"level,omitempty"`
	Exc   []string `json:"exc,omitempty"`
	Luck  bool     `json:"luck,omitempty"`
}

// MailPreview projects the entire inbox, not just the latest 50 rows.
type MailPreview struct {
	Ready   int `json:"ready"`
	Skipped int `json:"skipped"`
	Gold    int `json:"gold"`
	Items   int `json:"items"`
}

// MailEntry is one inbox row in S2C_MailList (1083).
type MailEntry struct {
	ExpiresIn   *int64           `json:"expiresIn,omitempty"` // seconds; omitted when protected or disabled
	SkipReason  string           `json:"skipReason,omitempty"`
	ID          int64            `json:"id"`
	Sender      string           `json:"sender"`
	Title       string           `json:"title"`
	Body        string           `json:"body"`
	Attachments []MailAttachment `json:"attachments"`
	IsRead      bool             `json:"isRead"`
	IsClaimed   bool             `json:"isClaimed"`
	CreatedAt   string           `json:"createdAt"`
}

// MailList is S2C_MailList (1083).
type MailList struct {
	Preview *MailPreview `json:"preview,omitempty"`
	OK      bool         `json:"ok"`
	Msg     string       `json:"msg,omitempty"`
	Mails   []MailEntry  `json:"mails"`
	Unread  int          `json:"unread"`
}

// MailClaimReq is C2S_MailClaim (1084).
type MailClaimReq struct {
	Action string `json:"action,omitempty"`
	MailID int64  `json:"mailId"`
}

// MailClaimResult is S2C_MailClaim (1085).
type MailClaimResult struct {
	Claimed int    `json:"claimed,omitempty"`
	Skipped int    `json:"skipped,omitempty"`
	Deleted int64  `json:"deleted,omitempty"`
	OK      bool   `json:"ok"`
	Msg     string `json:"msg,omitempty"`
	MailID  int64  `json:"mailId"`
}

// MailNotify is S2C_MailNotify (1086): pushed when a new system mail arrives.
type MailNotify struct {
	ID    int64  `json:"id"`
	Title string `json:"title"`
	Msg   string `json:"msg,omitempty"`
}

// GuildCreateReq is C2S_GuildCreate (1087).
type GuildCreateReq struct {
	Name string `json:"name"`
}

// GuildInviteReq is C2S_GuildInvite (1088): invite a player in view.
type GuildInviteReq struct {
	TargetID int64 `json:"targetId"`
}

// GuildInvite is S2C_GuildInvite (1089), shown to the invited player.
type GuildInvite struct {
	FromID    int64  `json:"fromId"`
	FromName  string `json:"fromName"`
	GuildID   int64  `json:"guildId"`
	GuildName string `json:"guildName"`
}

// GuildReplyReq is C2S_GuildReply (1090). FromID is the inviter's entity id.
type GuildReplyReq struct {
	FromID int64 `json:"fromId"`
	Accept bool  `json:"accept"`
}

// GuildTransferReq is C2S_GuildTransfer (1092). Target is a guild member
// account id (online or offline).
type GuildTransferReq struct {
	TargetAccountID int64 `json:"targetAccountId"`
}

type GuildDonateReq struct {
	Gold int `json:"gold"`
}

// GuildFeastReq echoes the server day from GuildSync.
type GuildFeastReq struct {
	GuildID int64  `json:"guildId"`
	Day     string `json:"day"`
	Action  string `json:"action"`
}

type GuildFeast struct {
	Day  string `json:"day"`
	Open bool   `json:"open"`
	Exp  int    `json:"exp"`
	Gold int    `json:"gold"`
}

// GuildMemberRow is one row of S2C_GuildSync.
type GuildMemberRow struct {
	Feasted      bool        `json:"feasted,omitempty"`
	RaidDamage   int         `json:"raidDamage,omitempty"`
	Captures     int         `json:"captures,omitempty"`
	RaidHits     int         `json:"raidHits,omitempty"`
	Balance      int         `json:"balance"`
	Bought       map[int]int `json:"bought,omitempty"`
	Taken        map[int]int `json:"taken,omitempty"`
	Contribution int         `json:"contribution"`
	DonateLeft   int         `json:"donateLeft"`
	AccountID    int64       `json:"accountId"`
	Name         string      `json:"name"`
	Class        int         `json:"class"`
	Level        int         `json:"level"`
	Role         string      `json:"role"`
	Online       bool        `json:"online"`
}

type GuildPlace struct {
	GuildID int64  `json:"guildId"`
	Name    string `json:"name"`
	Points  int64  `json:"points"`
	Rank    int    `json:"rank"`
}

type GuildSeason struct {
	Month  string       `json:"month"`
	Leader []int        `json:"leader"`
	Member []int        `json:"member"`
	Top    []GuildPlace `json:"top"`
	Me     GuildPlace   `json:"me"`
}

type GuildRecruit struct {
	ID       int64  `json:"id"`
	Name     string `json:"name"`
	Leader   string `json:"leader"`
	Level    int    `json:"level"`
	Count    int    `json:"count"`
	Capacity int    `json:"capacity"`
}

// GuildSync is S2C_GuildSync (1095). GuildID 0 / empty members means not in a guild.
type GuildSync struct {
	Ops              *GuildOps        `json:"ops,omitempty"`
	DailyResetIn     int64            `json:"dailyResetIn,omitempty"`
	RaidResetIn      int64            `json:"raidResetIn,omitempty"`
	Recruits         []GuildRecruit   `json:"recruits,omitempty"`
	Recruiting       *bool            `json:"recruiting,omitempty"`
	Season           *GuildSeason     `json:"season,omitempty"`
	Feast            *GuildFeast      `json:"feast,omitempty"`
	Map              *GuildMap        `json:"guildMap,omitempty"`
	Lots             []GuildLot       `json:"lots,omitempty"`
	Pin              *GuildPin        `json:"pin,omitempty"`
	Raid             *GuildRaid       `json:"raid,omitempty"`
	Supply           *GuildSupply     `json:"supply,omitempty"`
	Level            int              `json:"level"`
	Exp              int              `json:"exp"`
	ExpNext          int              `json:"expNext"`
	MemberCap        int              `json:"memberCap"`
	ExpBonusPct      int              `json:"expBonusPct"`
	DonateOptions    []int            `json:"donateOptions"`
	DonateDailyMax   int              `json:"donateDailyMax"`
	DonateExpPerGold int              `json:"donateExpPerGold"`
	GuildID          int64            `json:"guildId"`
	Name             string           `json:"name"`
	LeaderID         int64            `json:"leaderId"`
	Members          []GuildMemberRow `json:"members"`
}

// GuildResult is S2C_GuildResult (1096): outcome of create/invite/reply/leave/
// transfer/disband/query for the sender, and "declined" for an inviter.
type GuildHallResult struct {
	OK     bool         `json:"ok"`
	Msg    string       `json:"msg"`
	Hall   GuildHall    `json:"hall"`
	Quests []GuildQuest `json:"quests,omitempty"`
}

type GuildHallReq struct {
	GuildID int64  `json:"guildId"`
	Action  string `json:"action"`
	ID      int    `json:"id"`
}

type GuildResult struct {
	OK   bool   `json:"ok"`
	Msg  string `json:"msg"`
	Gold int    `json:"gold,omitempty"`
}

// UnsocketReq is C2S_Unsocket (1097): clear one socket:N on the bag item in
// ItemSlot. Socket 0 means the highest filled socket; 1..5 is that hole if
// present. JewelSlot holds the cost jewel from upgrades.yaml unsocket rules.
type UnsocketReq struct {
	ItemSlot  int `json:"itemSlot"`
	JewelSlot int `json:"jewelSlot"`
	Socket    int `json:"socket"`
}

// UnsocketResult is S2C_UnsocketResult (1098). OK means gold/jewel were spent;
// Success means socket:N was removed. Socket is the hole that was targeted.
type UnsocketResult struct {
	OK       bool   `json:"ok"`
	Msg      string `json:"msg"`
	ItemSlot int    `json:"itemSlot"`
	Success  bool   `json:"success"`
	Socket   int    `json:"socket"`
}
