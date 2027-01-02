/** Command numbers. Must stay aligned with the Go server. */
export const Cmd = {
  Heartbeat: 0,
  C2S_GuildOp: 1273,
  C2S_Register: 1001,
  S2C_RegisterResult: 1002,
  C2S_Login: 1003,
  S2C_LoginResult: 1004,
  C2S_EnterGame: 1005,
  S2C_EnterGameResult: 1006,
  C2S_Move: 1007,
  S2C_MoveResult: 1008,
  S2C_EntityMove: 1009,
  S2C_AOISpawn: 1011,
  S2C_AOIDespawn: 1012,
  C2S_Chat: 1013,
  S2C_Chat: 1014,
  C2S_Attack: 1015,
  S2C_Damage: 1016,
  S2C_EntityDie: 1017,
  S2C_ExpGain: 1018,
  S2C_DropSpawn: 1019,
  S2C_DropDespawn: 1020,
  C2S_PickUp: 1021,
  S2C_PickUpResult: 1022,
  C2S_UseItem: 1023,
  S2C_AttrSync: 1024,
  S2C_AttackResult: 1025,
  S2C_InventorySync: 1026,
  S2C_EquipResult: 1027,
  C2S_DiscardItem: 1028,
  S2C_DiscardResult: 1029,
  C2S_Equip: 1030,
  C2S_Unequip: 1031,
  C2S_NpcTalk: 1032,
  S2C_NpcDialog: 1033,
  C2S_ShopBuy: 1034,
  S2C_ShopResult: 1035,
  C2S_ShopSell: 1036,
  C2S_QuestAccept: 1037,
  C2S_QuestComplete: 1038,
  S2C_QuestSync: 1039,
  S2C_QuestResult: 1040,
  S2C_SkillLevelUp: 1041,
  S2C_SkillSync: 1042,
  C2S_AddStatPoint: 1043,
  S2C_AddStatResult: 1044,
  C2S_Enhance: 1045,
  S2C_EnhanceResult: 1046,
  C2S_ChaosCombine: 1047,
  S2C_ChaosResult: 1048,
  C2S_Teleport: 1049,
  S2C_MapChange: 1050,
  S2C_SysNotice: 1051,
  C2S_EventEnter: 1052,
  S2C_EventEnterResult: 1053,
  S2C_EventState: 1054,
  S2C_EventSchedule: 1055,
  S2C_TeleportResult: 1056,
  C2S_PartyInvite: 1057,
  S2C_PartyInvite: 1058,
  C2S_PartyReply: 1059,
  C2S_PartyLeave: 1060,
  S2C_PartySync: 1061,
  S2C_PartyResult: 1062,
  C2S_TradeRequest: 1063,
  S2C_TradeRequest: 1064,
  C2S_TradeReply: 1065,
  C2S_TradeOffer: 1066,
  C2S_TradeLock: 1067,
  C2S_TradeCancel: 1068,
  S2C_TradeState: 1069,
  S2C_TradeResult: 1070,
  C2S_PkMode: 1071,
  S2C_PkState: 1072,
  C2S_VaultOpen: 1073,
  C2S_VaultPut: 1074,
  C2S_VaultTake: 1075,
  S2C_VaultSync: 1076,
  C2S_Ping: 1077,
  S2C_Pong: 1078,
} as const;

export type CmdValue = (typeof Cmd)[keyof typeof Cmd];

/** OR this into an unknown cmd; the server replies on that number. */
export const CmdErrorFlag = 0x8000;

export interface RegisterReq {
  username: string;
  password: string;
  /** 1 剑士, 2 魔法师, 3 妖精. Omitted or 0 means the knight. */
  classId?: number;
}

export interface RegisterResult {
  ok: boolean;
  msg: string;
  accountId: number;
}

export interface LoginReq {
  username: string;
  password: string;
}

export interface LoginResult {
  ok: boolean;
  msg: string;
  token: string;
  accountId: number;
  class: number;
}

export interface ErrorResult {
  ok: boolean;
  msg: string;
}

export interface Vec2 {
  x: number;
  y: number;
}

export interface EnterGameReq {
  token: string;
}

export interface EnterGameResult {
  ok: boolean;
  msg: string;
  entityId: number;
  name: string;
  x: number;
  y: number;
  mapId: string;
  class: number;
}

export interface MoveReq {
  path: Vec2[];
}

export interface MoveResult {
  ok: boolean;
  msg: string;
}

export interface EntityMove {
  entityId: number;
  path: Vec2[];
  speed: number;
}

export interface AOIEntity {
  id: number;
  name: string;
  x: number;
  y: number;
  kind: string;
  tplId: number;
  hp: number;
  maxHp: number;
  /** Player class (1 warrior, 2 mage, 3 elf). Omitted for non-players. */
  class?: number;
  /** Worn wings tplId (401-403/411-413). Omitted when none. */
  wings?: number;
  /** Player name colour: 0 normal (omitted), 1 warned, 2 murderer. */
  pk?: number;
}

export interface AttackReq {
  targetId: number;
  skillId: number;
}

export interface AttackResult {
  ok: boolean;
  msg: string;
  crit?: boolean;
  miss?: boolean;
}

/** amount is at least 1 for a hit. amount 0 is a heal: do not subtract it. exc marks an excellent hit. crit/miss are server combat markers. */
export interface Damage {
  attackerId: number;
  targetId: number;
  skillId: number;
  amount: number;
  targetHp: number;
  targetMaxHp: number;
  exc?: boolean;
  crit?: boolean;
  miss?: boolean;
}

export interface EntityDie {
  entityId: number;
  killerId: number;
}

export interface ExpGain {
  entityId: number;
  exp: number;
  level: number;
  leveledUp: boolean;
  hp: number;
  maxHp: number;
  mp: number;
  maxMp: number;
  atk: number;
  def: number;
  matk: number;
  mdef: number;
  str: number;
  agi: number;
  vit: number;
  ene: number;
  freePoints: number;
}

/** lvl/exc: enhancement level and excellent option codes of dropped equipment. */
export interface DropInfo {
  id: number;
  tplId: number;
  count: number;
  x: number;
  y: number;
  lvl?: number;
  exc?: string[];
}

export interface DropSpawn {
  drops: DropInfo[];
}

export interface DropDespawn {
  ids: number[];
}

export interface PickUpReq {
  dropId: number;
}

export interface PickUpResult {
  ok: boolean;
  msg: string;
  dropId: number;
  tplId: number;
  count: number;
}

export interface UseItemReq {
  tplId: number;
}

export interface AttrSync {
  entityId: number;
  hp: number;
  maxHp: number;
  mp: number;
  maxMp: number;
  level: number;
  exp: number;
  atk: number;
  def: number;
  matk: number;
  mdef: number;
  str: number;
  agi: number;
  vit: number;
  ene: number;
  freePoints: number;
}

export interface AddStatReq {
  stat: "str" | "agi" | "vit" | "ene";
}

export interface AddStatResult {
  ok: boolean;
  msg: string;
  stat: string;
  str: number;
  agi: number;
  vit: number;
  ene: number;
  freePoints: number;
}

/** lvl is the enhancement level (+0..+9), exc the excellent option codes. */
export interface InvSlot {
  slot: number;
  tplId: number;
  count: number;
  lvl?: number;
  exc?: string[];
}

export interface WornSlot {
  slot: string;
  tplId: number;
  lvl?: number;
  exc?: string[];
}

export interface InventorySync {
  gold: number;
  slots: InvSlot[];
  equip: WornSlot[];
}

export interface EquipResult {
  ok: boolean;
  msg: string;
  slot: number;
  equipSlot: string;
}

export interface DiscardItemReq {
  slot: number;
}

export interface DiscardResult {
  ok: boolean;
  msg: string;
  slot: number;
}

export interface EquipReq {
  slot: number;
}

export interface UnequipReq {
  equipSlot: string;
}

export interface AOISpawn {
  entities: AOIEntity[];
}

export interface AOIDespawn {
  ids: number[];
}

export interface ChatReq {
  channel: string;
  text: string;
}

export interface ChatMessage {
  fromId: number;
  fromName: string;
  channel: string;
  text: string;
}

export interface NpcTalkReq {
  npcId: number;
}

/** kind: shop, quest, normal, teleport, chaos, event. */
export interface NpcDialog {
  ok: boolean;
  msg: string;
  npcId: number;
  name: string;
  text: string[];
  hasShop: boolean;
  questIds: number[];
  kind?: string;
  teleports?: Teleport[];
  eventId?: string;
  /** This NPC keeps the account's vault (1073). */
  hasVault?: boolean;
}

export interface Teleport {
  mapId: string;
  name: string;
  minLevel: number;
  fee: number;
}

export interface ShopBuyReq {
  npcId: number;
  tplId: number;
  count: number;
}

export interface ShopSellReq {
  npcId: number;
  slot: number;
  count: number;
}

export interface ShopResult {
  ok: boolean;
  msg: string;
  gold: number;
}

export interface QuestIDReq {
  questId: number;
}

export interface QuestKill {
  tplId: number;
  count: number;
}

export interface QuestView {
  id: number;
  kills: QuestKill[];
  done: boolean;
}

export interface QuestSync {
  quests: QuestView[];
}

export interface QuestResult {
  ok: boolean;
  msg: string;
  questId: number;
}

export interface SkillState {
  skillId: number;
  level: number;
}

export interface SkillSync {
  skills: SkillState[];
}

export interface SkillLevelUp {
  skillId: number;
  level: number;
}

export interface EnhanceReq {
  itemSlot: number;
  jewelSlot: number;
}

/** ok: the jewel was used. success: the level went up. level: level afterwards. */
export interface EnhanceResult {
  ok: boolean;
  msg: string;
  itemSlot: number;
  success: boolean;
  level: number;
}

export interface ChaosReq {
  npcId: number;
  slots: number[];
}

/** ok: materials spent. success: resultTplId was made. rate: percent used. */
export interface ChaosResult {
  ok: boolean;
  msg: string;
  success: boolean;
  resultTplId: number;
  rate: number;
}

export interface TeleportReq {
  mapId: string;
}

export interface TeleportResult {
  ok: boolean;
  msg: string;
  mapId: string;
  gold: number;
}

/** Drop every view, load mapId, adopt entityId; the usual enter syncs follow. */
export interface MapChange {
  mapId: string;
  x: number;
  y: number;
  entityId: number;
}

/** kind: event, drop, or system. */
export interface SysNotice {
  text: string;
  kind: string;
}

export interface EventEnterReq {
  eventId: string;
  npcId: number;
}

export interface EventEnterResult {
  ok: boolean;
  msg: string;
  eventId: string;
}

/** phase: wait, kill, gate, boss, crystal, fight, over. endsAt: unix ms. result: win, fail, done. */
export interface EventState {
  eventId: string;
  name: string;
  phase: string;
  text: string;
  endsAt: number;
  kills: number;
  need: number;
  score: number;
  rank: number;
  result?: string;
}

/** state: closed, open (entrance takes players), running. Times are unix ms. */
export interface EventSlot {
  id: string;
  name: string;
  state: string;
  opensAt: number;
  startsAt: number;
  endsAt: number;
  minLevel: number;
}

export interface EventSchedule {
  events: EventSlot[];
}

/** 1057: invite a player in view. */
export interface PartyInviteReq {
  targetId: number;
}

/** 1058: shown to the invited player. */
export interface PartyInvite {
  fromId: number;
  fromName: string;
}

/** 1059: fromId is the inviter's entity id. */
export interface PartyReplyReq {
  fromId: number;
  accept: boolean;
}

/** accountId is the stable key: entity ids change when a member changes map. */
export interface PartyMember {
  accountId: number;
  name: string;
  class: number;
  level: number;
  hp: number;
  maxHp: number;
  mapId: string;
}

/** 1061: pushed on every change; no members means no party. */
export interface PartySync {
  leaderId: number;
  members: PartyMember[];
}

/** 1062: outcome of 1057/1059/1060, or "declined" for the inviter. */
export interface PartyResult {
  ok: boolean;
  msg: string;
}

/** 1063: ask a player nearby to trade. */
export interface TradeRequestReq {
  targetId: number;
}

/** 1064: shown to the asked player. */
export interface TradeRequest {
  fromId: number;
  fromName: string;
}

/** 1065. */
export interface TradeReplyReq {
  fromId: number;
  accept: boolean;
}

/** 1066: the whole offer; replaces the previous one and unlocks both sides. */
export interface TradeOfferReq {
  slots: number[];
  gold: number;
}

export interface TradeSide {
  items: InvSlot[];
  gold: number;
  locked: boolean;
}

/** 1069: open false closes the window. */
export interface TradeState {
  open: boolean;
  partnerId: number;
  partnerName: string;
  mine: TradeSide;
  theirs: TradeSide;
}

/** 1070: refusals, "declined", "cancelled", and ok when the exchange went through. */
export interface TradeResult {
  ok: boolean;
  msg: string;
}

/** 1071: attacking players needs PK mode on. */
export interface PkModeReq {
  on: boolean;
}

/** 1072: level 0 normal, 1 warned (orange), 2 murderer (red). */
export interface PkState {
  on: boolean;
  count: number;
  level: number;
}

/** 1073 open, 1074 put (slot = bag slot), 1075 take (slot = vault slot). */
export interface VaultReq {
  npcId: number;
  slot: number;
}

/** 1076: the whole vault, or ok false with a reason. */
export interface VaultSync {
  ok: boolean;
  msg: string;
  slots: InvSlot[];
}
