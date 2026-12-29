## Command numbers — must stay aligned with server/internal/proto/msg.go
extends Object
class_name Proto

const HEARTBEAT := 0
const C2S_REGISTER := 1001
const S2C_REGISTER_RESULT := 1002
const C2S_LOGIN := 1003
const S2C_LOGIN_RESULT := 1004
const C2S_ENTER_GAME := 1005
const S2C_ENTER_GAME_RESULT := 1006
const C2S_MOVE := 1007
const S2C_MOVE_RESULT := 1008
const S2C_ENTITY_MOVE := 1009
const S2C_AOI_SPAWN := 1011
const S2C_AOI_DESPAWN := 1012
const C2S_CHAT := 1013
const S2C_CHAT := 1014
const C2S_ATTACK := 1015
const S2C_DAMAGE := 1016
const S2C_ENTITY_DIE := 1017
const S2C_EXP_GAIN := 1018
const S2C_DROP_SPAWN := 1019
const S2C_DROP_DESPAWN := 1020
const C2S_PICK_UP := 1021
const S2C_PICK_UP_RESULT := 1022
const C2S_USE_ITEM := 1023
const S2C_ATTR_SYNC := 1024
const S2C_ATTACK_RESULT := 1025
const S2C_INVENTORY_SYNC := 1026
const C2S_ENHANCE := 1045
const S2C_ENHANCE_RESULT := 1046
const C2S_CHAOS_COMBINE := 1047
const S2C_CHAOS_RESULT := 1048
const S2C_EQUIP_RESULT := 1027
const C2S_SHOP_BUY := 1034
const S2C_SHOP_RESULT := 1035
const C2S_SHOP_SELL := 1036
# 染色命令字（1032/1033 为空位，服务端已对齐）。
const C2S_DYE := 1032
const S2C_DYE_RESULT := 1033
# server/internal/proto/msg.go: CmdC2SQuestAccept .. CmdS2CQuestResult
const C2S_QUEST_ACCEPT := 1037
const C2S_QUEST_COMPLETE := 1038
const S2C_QUEST_SYNC := 1039
const S2C_QUEST_RESULT := 1040
const S2C_SKILL_LEVEL_UP := 1041
const S2C_SKILL_SYNC := 1042
const C2S_ADD_STAT_POINT := 1043
const S2C_ADD_STAT_RESULT := 1044
const C2S_EQUIP := 1030
const C2S_UNEQUIP := 1031
const C2S_TELEPORT := 1049
const S2C_MAP_CHANGE := 1050
const S2C_SYS_NOTICE := 1051
const C2S_EVENT_ENTER := 1052
const S2C_EVENT_ENTER := 1053
const S2C_EVENT_STATE := 1054
const S2C_EVENT_SCHEDULE := 1055
const S2C_TELEPORT_RESULT := 1056
const C2S_PARTY_INVITE := 1057
const S2C_PARTY_INVITE := 1058
const C2S_PARTY_REPLY := 1059
const C2S_PARTY_LEAVE := 1060
const S2C_PARTY_SYNC := 1061
const S2C_PARTY_RESULT := 1062
const C2S_PK_MODE := 1071
const S2C_PK_STATE := 1072
const C2S_VAULT_OPEN := 1073
const C2S_VAULT_PUT := 1074
const C2S_VAULT_TAKE := 1075
const S2C_VAULT_SYNC := 1076
## 1028/1029 are discard on the Go server; ping uses the next free pair after vault (1076).
const C2S_PING := 1077
const S2C_PONG := 1078
## Admin edited config live; payload {version}. Client refetches the catalog.
const S2C_CONTENT_CHANGED := 1079
## Level board snapshot query (server/internal/proto/msg.go).
const C2S_RANK_QUERY := 1080
const S2C_RANK_RESULT := 1081
const C2S_MARKET := 1116
const S2C_MARKET := 1117

## System mail inbox (G12).
const C2S_MAIL_LIST := 1082
const S2C_MAIL_LIST := 1083
const C2S_MAIL_CLAIM := 1084
const S2C_MAIL_CLAIM := 1085
const S2C_MAIL_NOTIFY := 1086
## Guild (G11). Chat still uses 1013/1014 with channel="guild".
const C2S_GUILD_CREATE := 1087
const C2S_GUILD_INVITE := 1088
const S2C_GUILD_INVITE := 1089
const C2S_GUILD_REPLY := 1090
const C2S_GUILD_LEAVE := 1091
const C2S_GUILD_TRANSFER := 1092
const C2S_GUILD_DISBAND := 1093
const C2S_GUILD_QUERY := 1094
const C2S_GUILD_DONATE := 1120
const S2C_GUILD_SYNC := 1095
const S2C_GUILD_RESULT := 1096
## Unsocket (N6/N7): clear one filled socket:N from bag gear.
const C2S_UNSOCKET := 1097
const S2C_UNSOCKET_RESULT := 1098
## Party kick (N11): leader removes a member by account id; reply is 1062.
const C2S_PARTY_KICK := 1099
## Skill learn / gold upgrade (shared pair).
const C2S_DISCARD_ITEM := 1028
const S2C_DISCARD_RESULT := 1029
const C2S_EXPAND_BAG := 1102
const S2C_EXPAND_BAG_RESULT := 1103
const C2S_LEARN_SKILL := 1100
const S2C_LEARN_SKILL_RESULT := 1101
const S2C_MONSTER_GAZE := 1104
const S2C_DAILY_STATE := 1110
const C2S_DAILY_CLAIM := 1111
const S2C_DAILY_RESULT := 1112
const S2C_BOSS_SCHEDULE := 1113
const C2S_ARENA := 1118
const S2C_ARENA_STATE := 1119
const C2S_PARTY_DUNGEON := 1121
const S2C_PARTY_DUNGEON := 1122
const C2S_ACHIEVEMENT := 1123
const S2C_ACHIEVEMENTS := 1124
const S2C_TITLE := 1125
const C2S_MOUNT := 1126
const S2C_MOUNT_STATE := 1127
const S2C_RIDER := 1128
const C2S_SPRITE := 1129
const S2C_SPRITE_STATE := 1130
const S2C_SPRITE_CHANGE := 1131
const C2S_TOWER := 1114
const S2C_TOWER_STATE := 1115
const C2S_RECYCLE := 1105
const S2C_RECYCLE_RESULT := 1106
const S2C_OFFLINE_SUMMARY := 1107
const C2S_OFFLINE_CLAIM := 1108
const S2C_OFFLINE_CLAIM_RESULT := 1109
const C2S_TRADE_REQUEST := 1063
const S2C_TRADE_REQUEST := 1064
const C2S_TRADE_REPLY := 1065
const C2S_TRADE_OFFER := 1066
const C2S_TRADE_LOCK := 1067
const C2S_TRADE_CANCEL := 1068
const S2C_TRADE_STATE := 1069
const S2C_TRADE_RESULT := 1070
const CMD_ERROR_FLAG := 0x8000
