import assert from "node:assert/strict";
import { WebSocket as NodeWebSocket } from "ws";

import { decode, encode } from "../src/codec.js";
import {
  Cmd,
  type AOIEntity,
  type AddStatReq,
  type AddStatResult,
  type AttackReq,
  type AttackResult,
  type AttrSync,
  type ChatMessage,
  type Damage,
  type DropSpawn,
  type EntityDie,
  type EntityMove,
  type ExpGain,
  type MoveReq,
  type NpcDialog,
  type PickUpResult,
  type QuestSync,
  type ShopResult,
  type SkillSync,
  type UseItemReq,
} from "../src/proto.js";

// Produced by Go proto.Encode(CmdC2SRegister, 7, {"username":"hero","password":"secret1"}).
const GOLDEN_REGISTER =
  "0000002e03e9000000077b22757365726e616d65223a226865726f222c2270617373776f7264223a2273656372657431227d";
const GOLDEN_HEARTBEAT = "000000080000000000017b7d";

function hexToBytes(hex: string): Uint8Array {
  if (hex.length % 2 !== 0) {
    throw new Error("odd hex");
  }
  const out = new Uint8Array(hex.length / 2);
  for (let i = 0; i < out.length; i++) {
    out[i] = Number.parseInt(hex.slice(i * 2, i * 2 + 2), 16);
  }
  return out;
}

function bytesToHex(buf: Uint8Array): string {
  return Buffer.from(buf).toString("hex");
}

// The ws package is the test transport. Touch the constructor so the dependency is real.
assert.equal(typeof NodeWebSocket, "function");

const golden = hexToBytes(GOLDEN_REGISTER);
const decoded = decode(golden);
assert.equal(decoded.cmd, Cmd.C2S_Register);
assert.equal(decoded.seq, 7);
assert.deepEqual(decoded.payload, { username: "hero", password: "secret1" });

const reencoded = encode(Cmd.C2S_Register, 7, { username: "hero", password: "secret1" });
assert.equal(bytesToHex(reencoded), GOLDEN_REGISTER);
const roundTrip = decode(reencoded);
assert.equal(roundTrip.cmd, 1001);
assert.equal(roundTrip.seq, 7);
assert.deepEqual(roundTrip.payload, decoded.payload);

const heartbeat = encode(Cmd.Heartbeat, 1, {});
assert.equal(bytesToHex(heartbeat), GOLDEN_HEARTBEAT);
const hb = decode(heartbeat);
assert.equal(hb.cmd, 0);
assert.equal(hb.seq, 1);
assert.deepEqual(hb.payload, {});

const unicode = encode(9, 99, { msg: "传奇" });
assert.deepEqual(decode(unicode).payload, { msg: "传奇" });

const movePayload: MoveReq = {
  path: [
    { x: 32, y: 32 },
    { x: 33, y: 32 },
    { x: 34, y: 32 },
  ],
};
const move = encode(Cmd.C2S_Move, 3, movePayload);
const moveBack = decode(move);
assert.equal(moveBack.cmd, Cmd.C2S_Move);
assert.equal(moveBack.seq, 3);
assert.deepEqual(moveBack.payload, movePayload);

const chatPayload: ChatMessage = {
  fromId: 10000,
  fromName: "hero",
  channel: "world",
  text: "你好",
};
const chat = encode(Cmd.S2C_Chat, 0, chatPayload);
const chatBack = decode(chat);
assert.equal(chatBack.cmd, Cmd.S2C_Chat);
assert.equal(chatBack.seq, 0);
assert.deepEqual(chatBack.payload, chatPayload);

const entityMove: EntityMove = {
  entityId: 10000,
  path: movePayload.path,
  speed: 8,
};
assert.deepEqual(decode(encode(Cmd.S2C_EntityMove, 0, entityMove)).payload, entityMove);

const aoi: AOIEntity = {
  id: 10001,
  name: "\u7a3b\u8349\u4eba",
  x: 33,
  y: 32,
  kind: "monster",
  tplId: 1,
  hp: 30,
  maxHp: 30,
};
assert.deepEqual(decode(encode(Cmd.S2C_AOISpawn, 0, { entities: [aoi] })).payload, {
  entities: [aoi],
});

const attack: AttackReq = { targetId: 10001, skillId: 0 };
assert.deepEqual(decode(encode(Cmd.C2S_Attack, 101, attack)).payload, attack);

const rejected: AttackResult = { ok: false, msg: "out of range" };
assert.deepEqual(decode(encode(Cmd.S2C_AttackResult, 100, rejected)).payload, rejected);

const damage: Damage = {
  attackerId: 10013,
  targetId: 10001,
  skillId: 0,
  amount: 12,
  targetHp: 18,
  targetMaxHp: 30,
};
assert.deepEqual(decode(encode(Cmd.S2C_Damage, 0, damage)).payload, damage);

const died: EntityDie = { entityId: 10001, killerId: 10013 };
assert.deepEqual(decode(encode(Cmd.S2C_EntityDie, 0, died)).payload, died);

const exp: ExpGain = {
  entityId: 10013,
  exp: 20,
  level: 1,
  leveledUp: false,
  hp: 100,
  maxHp: 100,
  mp: 50,
  maxMp: 50,
  atk: 10,
  def: 3,
  matk: 0,
  mdef: 0,
  str: 0,
  agi: 0,
  vit: 0,
  ene: 0,
  freePoints: 0,
};
assert.deepEqual(decode(encode(Cmd.S2C_ExpGain, 0, exp)).payload, exp);

const drops: DropSpawn = {
  drops: [{ id: 10020, tplId: 101, count: 1, x: 33, y: 32 }],
};
assert.deepEqual(decode(encode(Cmd.S2C_DropSpawn, 0, drops)).payload, drops);
assert.deepEqual(decode(encode(Cmd.S2C_DropDespawn, 0, { ids: [10020] })).payload, {
  ids: [10020],
});

const picked: PickUpResult = { ok: true, msg: "ok", dropId: 10020, tplId: 101, count: 1 };
assert.deepEqual(decode(encode(Cmd.S2C_PickUpResult, 200, picked)).payload, picked);

const use: UseItemReq = { tplId: 101 };
assert.deepEqual(decode(encode(Cmd.C2S_UseItem, 210, use)).payload, use);

const attr: AttrSync = {
  entityId: 10013,
  hp: 100,
  maxHp: 100,
  mp: 40,
  maxMp: 50,
  level: 1,
  exp: 20,
  atk: 10,
  def: 3,
  matk: 0,
  mdef: 0,
  str: 0,
  agi: 0,
  vit: 0,
  ene: 0,
  freePoints: 0,
};
assert.deepEqual(decode(encode(Cmd.S2C_AttrSync, 210, attr)).payload, attr);

const addStat: AddStatReq = { stat: "str" };
assert.deepEqual(decode(encode(Cmd.C2S_AddStatPoint, 1043, addStat)).payload, addStat);
const added: AddStatResult = {
  ok: true,
  msg: "ok",
  stat: "str",
  str: 29,
  agi: 20,
  vit: 25,
  ene: 10,
  freePoints: 4,
};
assert.deepEqual(decode(encode(Cmd.S2C_AddStatResult, 1043, added)).payload, added);

const dialog: NpcDialog = {
  ok: true,
  msg: "ok",
  npcId: 3,
  name: "酒吧老板",
  text: ["村子外面不太平"],
  hasShop: false,
  questIds: [1],
};
assert.deepEqual(decode(encode(Cmd.S2C_NpcDialog, 1, dialog)).payload, dialog);

const shop: ShopResult = { ok: true, msg: "ok", gold: 160 };
assert.deepEqual(decode(encode(Cmd.S2C_ShopResult, 2, shop)).payload, shop);

const quests: QuestSync = { quests: [{ id: 1, kills: [{ tplId: 1, count: 10 }], done: true }] };
assert.deepEqual(decode(encode(Cmd.S2C_QuestSync, 0, quests)).payload, quests);

const skills: SkillSync = { skills: [{ skillId: 0, level: 1 }, { skillId: 101, level: 2 }] };
assert.deepEqual(decode(encode(Cmd.S2C_SkillSync, 0, skills)).payload, skills);

assert.throws(() => decode(golden.subarray(0, 4)), /bad frame length|frame length mismatch|frame too short/);

console.log("codec tests passed");
