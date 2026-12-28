/**
 * headless 场景驱动：用真实的游戏脚本（Boot / HUD / SkillBar / NpcPanel /
 * ShopPanel / BagPanel / QuestPanel + core/GameApp + net）连本地真服务器，
 * 走一遍注册 -> 登录 -> 进游戏 -> 和 NPC / 商店 / 任务 / 技能交互，
 * 把每个面板真正显示出来的文字 dump 出来。
 *
 * `cc` 由 preload.ts 解析到 headless/cc-shim.ts（见 bunfig.toml / README）。
 */
import {
  Node,
  Button,
  EditBox,
  Label,
  Sprite,
  UITransform,
  click,
  resourceLog,
  tick,
  type Constructor,
  type Component,
} from "cc";

import { GameApp } from "../../cocos/assets/scripts/core/GameApp";
import { Boot } from "../../cocos/assets/scripts/scenes/Boot";
import { HUD } from "../../cocos/assets/scripts/ui/HUD";
import { MovePanel } from "../../cocos/assets/scripts/ui/MovePanel";
import { NpcPanel } from "../../cocos/assets/scripts/ui/NpcPanel";
import { ShopPanel } from "../../cocos/assets/scripts/ui/ShopPanel";
import { BagPanel } from "../../cocos/assets/scripts/ui/BagPanel";
import { QuestPanel } from "../../cocos/assets/scripts/ui/QuestPanel";
import { SkillBar } from "../../cocos/assets/scripts/ui/SkillBar";
import { LoginUI } from "../../cocos/assets/scripts/ui/LoginUI";
import { GameWorld } from "../../cocos/assets/scripts/game/GameWorld";
import type { EntityView } from "../../cocos/assets/scripts/game/EntityView";
import { SERVER_WS_URL, TILE_PER_SEC } from "../../cocos/assets/scripts/config";

/* ------------------------------------------------------------------ *
 * 游戏组件把 TS `private` 编译成普通实例属性；测试工具按已知形状读取。
 * 形状与各 UI 文件的私有字段逐字段对应。
 * ------------------------------------------------------------------ */
interface HudView {
  levelLabel: Label | null;
  goldLabel: Label | null;
  mapLabel: Label | null;
}
interface SkillBarView {
  buttons: Array<{ node: Node; icon: Sprite; name: Label; level: Label; cost: Label; cd: Label; skillId: number }>;
}
interface NpcView {
  talkNode: Node | null;
  nameLabel: Label | null;
  textLabel: Label | null;
  shopNode: Node | null;
  rows: Array<{ node: Node; label: Label; questId: number; act: (() => void) | null }>;
}
interface ShopView {
  titleLabel: Label | null;
  goldLabel: Label | null;
  pageLabel: Label | null;
  buyRows: Array<{ node: Node; label: Label; tplId: number }>;
  sellRows: Array<{ node: Node; label: Label; slot: number }>;
}
interface BagView {
  goldLabel: Label | null;
  combatLabel: Label | null;
  pointsLabel: Label | null;
  strLabel: Label | null;
  agiLabel: Label | null;
  vitLabel: Label | null;
  eneLabel: Label | null;
  wornUi: Array<{ slot: string; title: string; node: Node; icon: Sprite; label: Label }>;
  cells: Array<{ node: Node; icon: Sprite; label: Label }>;
}
interface QuestView {
  emptyLabel: Label | null;
  rows: Label[];
}

function internals<T>(component: object): T {
  return component as T;
}

function requireNode(n: Node | null, what: string): Node {
  if (!n) throw new Error(`缺少节点：${what}`);
  return n;
}

/* ------------------------------------------------------------------ *
 * 树遍历 / 查找。
 * ------------------------------------------------------------------ */
function walk(node: Node, visit: (n: Node) => void): void {
  visit(node);
  for (const child of node.children) walk(child, visit);
}

function findNodeByName(root: Node, name: string): Node | null {
  let found: Node | null = null;
  walk(root, (n) => {
    if (!found && n.name === name) found = n;
  });
  return found;
}

function findAllComponents<T extends Component>(root: Node, ctor: Constructor<T>): T[] {
  const out: T[] = [];
  walk(root, (n) => {
    const comp = n.getComponent(ctor);
    if (comp) out.push(comp);
  });
  return out;
}

/** 按钮的文字是它的一个 child Label（见 uiFactory.createButton / buttonLabel）。 */
function buttonNodeWithLabel(root: Node, text: string): Node | null {
  let found: Node | null = null;
  walk(root, (n) => {
    if (found) return;
    if (!n.getComponent(Button)) return;
    for (const child of n.children) {
      const label = child.getComponent(Label);
      if (label && label.string === text) {
        found = n;
        return;
      }
    }
  });
  return found;
}

function clickButton(root: Node, text: string): void {
  click(requireNode(buttonNodeWithLabel(root, text), `按钮 ${text}`));
}

/* ------------------------------------------------------------------ *
 * 时间与游戏循环。
 * ------------------------------------------------------------------ */
const sleep = (ms: number) => new Promise<void>((resolve) => setTimeout(resolve, ms));

/** 边睡边 tick，让 SkillBar / EntityView 的 update 持续走。dt 单位是秒。 */
async function pump(ms: number): Promise<void> {
  const step = 33;
  for (let left = ms; left > 0; left -= step) {
    const dt = Math.min(step, left);
    tick(dt / 1000);
    await sleep(dt);
  }
}

async function waitUntil(cond: () => boolean, timeoutMs: number, what: string): Promise<void> {
  const start = Date.now();
  while (Date.now() - start < timeoutMs) {
    if (cond()) return;
    tick(1 / 30);
    await sleep(20);
  }
  throw new Error(`等待超时：${what}`);
}

/* ------------------------------------------------------------------ *
 * 走路的朴素实现：正交一步一格，起点相邻，终点不越过任何墙。
 * ------------------------------------------------------------------ */
function manhattanPath(from: { x: number; y: number }, to: { x: number; y: number }) {
  const out: Array<{ x: number; y: number }> = [];
  let cx = from.x;
  let cy = from.y;
  while (cx !== to.x) {
    cx += Math.sign(to.x - cx);
    out.push({ x: cx, y: cy });
  }
  while (cy !== to.y) {
    cy += Math.sign(to.y - cy);
    out.push({ x: cx, y: cy });
  }
  return out;
}

async function walkTo(app: GameApp, tx: number, ty: number): Promise<void> {
  const path = manhattanPath(app.myPos, { x: tx, y: ty });
  if (path.length === 0) return;
  app.sendMove(path);
  // 服务端按 8 tile/s 走完，留余量。期间持续 tick。
  await pump(Math.ceil((path.length / TILE_PER_SEC) * 1000) + 400);
}

/* ------------------------------------------------------------------ *
 * SVG 快照：面板矩形 + 文字，按世界坐标画到 1280x720（原点居中）。
 * ------------------------------------------------------------------ */
const SCREEN_W = 1280;
const SCREEN_H = 720;

function worldPos(node: Node): { x: number; y: number } {
  let x = 0;
  let y = 0;
  for (let n: Node | null = node; n; n = n.parent) {
    const p = n.getPosition();
    x += p.x;
    y += p.y;
  }
  return { x, y };
}

function escapeXml(text: string): string {
  return text.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
}

function svgOf(root: Node, title: string, exclude: ReadonlySet<string>): { svg: string; offscreen: string[] } {
  const rects: string[] = [];
  const texts: string[] = [];
  const offscreen: string[] = [];

  const visit = (n: Node): void => {
    if (!n.active) return;
    if (exclude.has(n.name)) return;
    const pos = worldPos(n);
    const ui = n.getComponent(UITransform);
    if (ui && ui.width > 0 && ui.height > 0) {
      const left = pos.x - ui.width / 2;
      const bottom = pos.y - ui.height / 2;
      const isButton = n.getComponent(Button) !== null;
      rects.push(
        `<rect x="${(SCREEN_W / 2 + left).toFixed(1)}" y="${(SCREEN_H / 2 - pos.y - ui.height / 2).toFixed(1)}" ` +
          `width="${ui.width.toFixed(1)}" height="${ui.height.toFixed(1)}" ` +
          `fill="${isButton ? "#2c3a56" : "#1e2229"}" stroke="${isButton ? "#5a7bb0" : "#3a3f4a"}"/>`,
      );
      if (left < -SCREEN_W / 2 || left + ui.width > SCREEN_W / 2 || bottom < -SCREEN_H / 2 || pos.y + ui.height / 2 > SCREEN_H / 2) {
        offscreen.push(`${n.name || "(unnamed)"} ${ui.width}x${ui.height} @ (${pos.x},${pos.y})`);
      }
    }
    const label = n.getComponent(Label);
    if (label && label.string) {
      const lines = label.string.split("\n");
      const lineH = label.lineHeight || label.fontSize || 12;
      const startY = pos.y + ((lines.length - 1) * lineH) / 2;
      lines.forEach((line, i) => {
        texts.push(
          `<text x="${(SCREEN_W / 2 + pos.x).toFixed(1)}" y="${(SCREEN_H / 2 - startY + i * lineH).toFixed(1)}" ` +
            `font-size="${label.fontSize || 12}" fill="#e0e4ea" text-anchor="middle" dominant-baseline="middle">${escapeXml(line)}</text>`,
        );
      });
    }
    for (const child of n.children) visit(child);
  };
  visit(root);

  const svg =
    `<svg xmlns="http://www.w3.org/2000/svg" width="${SCREEN_W}" height="${SCREEN_H}" viewBox="0 0 ${SCREEN_W} ${SCREEN_H}">\n` +
    `<rect width="${SCREEN_W}" height="${SCREEN_H}" fill="#0b0d11"/>\n` +
    `<rect x="0" y="0" width="${SCREEN_W}" height="24" fill="#161a20"/>\n` +
    `<text x="8" y="16" font-size="13" fill="#8a93a2">${escapeXml(title)} (1280x720, origin centre)</text>\n` +
    rects.join("\n") + "\n" + texts.join("\n") + "\n</svg>";
  return { svg, offscreen };
}

function snapshot(name: string, root: Node, exclude: ReadonlySet<string> = new Set()): void {
  const { svg, offscreen } = svgOf(root, name, exclude);
  const path = `/tmp/mu-ui-${name}.svg`;
  Bun.write(path, svg);
  dump(`  ${name}: 越界元素 ${offscreen.length} 个${offscreen.length ? "\n    " + offscreen.join("\n    ") : ""} -> ${path}`);
}

/* ------------------------------------------------------------------ *
 * 报告输出。
 * ------------------------------------------------------------------ */
const sections: string[] = [];
function dump(block: string): void {
  sections.push(block);
  console.log(block);
}

function show(label: string, text: string): string {
  return `${label}: ${JSON.stringify(text)}`;
}

/* ------------------------------------------------------------------ *
 * 主流程。
 * ------------------------------------------------------------------ */
async function main(): Promise<void> {
  console.log("== MU headless UI 场景驱动 ==");
  console.log("server:", SERVER_WS_URL);

  // (a) 搭场景：一个挂 Boot 组件的节点（和 web 壳一致）。
  const bootNode = new Node("Boot");
  bootNode.addComponent(Boot);
  const app = GameApp.instance;

  const toasts: string[] = [];
  app.on("toast", (t) => {
    if (typeof t === "string" && t) toasts.push(t);
  });

  // (b) 通过真实 LoginUI 注册 + 登录（剑士）。
  // Boot 先加载完素材才建登录界面。
  await waitUntil(() => findNodeByName(bootNode, "Login") !== null, 5000, "登录界面出现");
  const loginNode = requireNode(findNodeByName(bootNode, "Login"), "Login 节点");
  const edits = findAllComponents(loginNode, EditBox);
  const account = edits.find((e) => e.placeholder === "账号");
  const password = edits.find((e) => e.placeholder === "密码");
  if (!account || !password) throw new Error("找不到账号/密码输入框");
  const username = "u" + Date.now().toString(36);
  account.string = username;
  password.string = "pw123456";
  dump(`== 登录 ==\n用户名: ${username}  职业: 剑士(classId 1)`);

  const tipLabel = findAllComponents(loginNode, Label).find((l) => l.fontSize === 18);
  clickButton(loginNode, "注册");
  await waitUntil(() => (tipLabel?.string ?? "").includes("注册成功"), 10000, "注册成功提示");
  dump(`注册结果: ${JSON.stringify(tipLabel?.string ?? "")}`);

  clickButton(loginNode, "登录");
  await waitUntil(() => app.myEntityId !== 0, 10000, "进入游戏");
  await waitUntil(() => findNodeByName(bootNode, "HUD") !== null, 5000, "HUD 出现");
  await pump(120);

  const hudNode = requireNode(findNodeByName(bootNode, "HUD"), "HUD");
  const npcNode = requireNode(findNodeByName(bootNode, "Npc"), "Npc");
  const shopNode = requireNode(findNodeByName(bootNode, "Shop"), "Shop");
  const bagNode = requireNode(findNodeByName(bootNode, "Bag"), "Bag");
  const questNode = requireNode(findNodeByName(bootNode, "Quest"), "Quest");
  const skillNode = requireNode(findNodeByName(bootNode, "SkillBar"), "SkillBar");
  const moveNode = requireNode(findNodeByName(bootNode, "Move"), "Move");
  const hud = hudNode.getComponent(HUD)!;
  const npc = npcNode.getComponent(NpcPanel)!;
  const shop = shopNode.getComponent(ShopPanel)!;
  const bag = bagNode.getComponent(BagPanel)!;
  const quest = questNode.getComponent(QuestPanel)!;
  const skillBar = skillNode.getComponent(SkillBar)!;
  const move = moveNode.getComponent(MovePanel)!;

  // (c) HUD。
  const hudV = internals<HudView>(hud);
  const skillV = internals<SkillBarView>(skillBar);
  const pct = (a: number, b: number) => (b > 0 ? Math.round((a / b) * 100) : 0);
  dump(`\n== (c) HUD ==\n${show("HP", `${app.hp}/${app.maxHp} (${pct(app.hp, app.maxHp)}%)`)}
${show("MP", `${app.mp}/${app.maxMp} (${pct(app.mp, app.maxMp)}%)`)}
${show("EXP", `${app.exp}/${app.maxExp} (${pct(app.exp, app.maxExp)}%)`)}
${show("levelLabel", hudV.levelLabel?.string ?? "")}
${show("goldLabel", hudV.goldLabel?.string ?? "")}
${show("mapLabel", hudV.mapLabel?.string ?? "")}
SkillBar 按钮（剑士应显示 普攻/烈火/半月）:`);
  for (let i = 0; i < skillV.buttons.length; i++) {
    const btn = skillV.buttons[i];
    dump(
      `  [${i}] active=${btn.node.active} skillId=${btn.skillId} 图标=${btn.icon.spriteFrame ? "有" : "无"} ` +
        `${show("名字", btn.name.string)} ${show("等级", btn.level.string)} ${show("蓝耗", btn.cost.string)}`,
    );
  }
  snapshot("HUD", hudNode, new Set(["Bag", "Quest", "Shop", "Npc", "Chaos", "Move"]));

  // (d) 走到酒吧老板 (50,53)，talkNpc(3)。
  await walkTo(app, 50, 53);
  dump(`\n== (d) 走到酒吧老板 ==\n当前位置: (${app.myPos.x},${app.myPos.y})`);
  // 走到旁边后 PlayerController 每帧经 HUD 调 NpcPanel.tick，NPC 头顶应浮出「对话」按钮；点它，不直接调 talkNpc。
  const npcPre = internals<NpcView>(npc);
  await waitUntil(() => npcPre.talkNode?.active === true, 3000, "「对话」按钮出现");
  const talkPos = npcPre.talkNode!.getPosition();
  dump(`「对话」按钮: active=true 位置=(${Math.round(talkPos.x)},${Math.round(talkPos.y)})（相对 Game 节点，应在屏幕中央上方）`);
  click(npcPre.talkNode!);
  await waitUntil(() => npc.isOpen, 3000, "NpcPanel 打开");
  // 隐藏发生在下一帧的 tick 里，先走一帧再看。
  await pump(50);
  dump(`对话框打开后「对话」按钮隐藏: ${npcPre.talkNode?.active === false}`);
  if (npcPre.talkNode?.active) throw new Error("对话框开着时「对话」按钮没有隐藏");

  // (e) NpcPanel。
  const npcV = internals<NpcView>(npc);
  dump(`\n== (e) NpcPanel ==\nactive: ${npc.isOpen}
${show("name", npcV.nameLabel?.string ?? "")}
dialog:
  ${(npcV.textLabel?.string ?? "").split("\n").join("\n  ")}
商店按钮显示: ${npcV.shopNode?.active === true}
选项行:`);
  for (let i = 0; i < npcV.rows.length; i++) {
    const row = npcV.rows[i];
    dump(`  [${i}] active=${row.node.active} questId=${row.questId} ${show("label", row.label.string)}`);
  }
  snapshot("NpcPanel", npcNode);

  // (f) 点第一个任务行（接取 ...），等 1039，再看 QuestPanel。
  const firstRow = npcV.rows[0];
  const beforeText = firstRow.label.string;
  click(firstRow.node);
  await waitUntil(() => firstRow.label.string.startsWith("交付"), 5000, "任务翻转为交付");
  dump(`\n== (f) 接取任务后 ==\n接取前: ${JSON.stringify(beforeText)}\n接取后: ${JSON.stringify(firstRow.label.string)}`);
  for (let i = 0; i < npcV.rows.length; i++) {
    const row = npcV.rows[i];
    dump(`  row[${i}] active=${row.node.active} ${show("label", row.label.string)}`);
  }

  clickButton(bootNode, "任务");
  await waitUntil(() => quest.node.active, 3000, "QuestPanel 打开");
  const questV = internals<QuestView>(quest);
  dump(`== QuestPanel ==\nactive: ${quest.node.active}\nemptyLabel shown: ${questV.emptyLabel?.node.active === true}`);
  questV.rows.forEach((row, i) => {
    dump(`  row[${i}] active=${row.node.active} ${show("text", row.string)}`);
  });
  snapshot("QuestPanel", questNode);

  // 关掉任务和 NPC 面板，走向仓库管理员 (44,62)。
  clickButton(bootNode, "任务");
  npc.close();
  await walkTo(app, 44, 62);
  dump(`\n== (g) 走到仓库管理员 ==\n当前位置: (${app.myPos.x},${app.myPos.y})`);
  app.talkNpc(2);
  await waitUntil(() => npc.isOpen, 3000, "NpcPanel 打开（仓库管理员）");
  dump(`NPC 对话: name=${JSON.stringify(npcV.nameLabel?.string ?? "")} hasShop=${npcV.shopNode?.active === true}`);
  click(requireNode(npcV.shopNode, "商店按钮"));
  await waitUntil(() => shop.node.active, 3000, "ShopPanel 打开");

  const shopV = internals<ShopView>(shop);
  dump(`\n== ShopPanel ==\nactive: ${shop.node.active}
${show("title", shopV.titleLabel?.string ?? "")}
${show("gold", shopV.goldLabel?.string ?? "")}
买入行:`);
  shopV.buyRows.forEach((row, i) => {
    dump(`  buy[${i}] active=${row.node.active} ${show("label", row.label.string)}`);
  });
  dump("卖出行:");
  const activeSells = shopV.sellRows.filter((r) => r.node.active);
  if (activeSells.length === 0) dump("  (无，背包是空的)");
  activeSells.forEach((row, i) => {
    dump(`  sell[${i}] slot=${row.slot} ${show("label", row.label.string)}`);
  });
  dump(show("page", shopV.pageLabel?.string ?? ""));
  snapshot("ShopPanel", shopNode);

  // (h) 买 治疗药水（0 金币），应弹「金币不足」。
  const buyPotion = shopV.buyRows.find((r) => r.label.string.startsWith("治疗药水"));
  if (!buyPotion) throw new Error("找不到 治疗药水 买入行");
  const toastStart = toasts.length;
  click(buyPotion.node);
  await waitUntil(() => toasts.length > toastStart, 3000, "买到金币不足的 toast");
  dump(`\n== (h) 买治疗药水（0 金币）==\n买入行: ${JSON.stringify(buyPotion.label.string)}\nHUD toast: ${JSON.stringify(toasts[toasts.length - 1])}`);

  // (h2) 商店开着走出对话距离（3 格），商店和对话框都要自动关。
  await walkTo(app, 44, 57);
  await pump(200);
  dump(`\n== (h2) 走远 5 格后 ==\n当前位置: (${app.myPos.x},${app.myPos.y})\n商店自动关闭: ${!shop.node.active}  对话框关闭: ${!npc.isOpen}`);
  if (shop.node.active || npc.isOpen) throw new Error("走出对话距离后面板没有自动关闭");

  // (i) 点 HUD 角色按钮 -> BagPanel。
  clickButton(bootNode, "角色");
  await waitUntil(() => bag.node.active, 3000, "BagPanel 打开");
  const bagV = internals<BagView>(bag);
  dump(`\n== (i) BagPanel ==\nactive: ${bag.node.active}
四维:
  ${show("力量", bagV.strLabel?.string ?? "")}
  ${show("敏捷", bagV.agiLabel?.string ?? "")}
  ${show("体力", bagV.vitLabel?.string ?? "")}
  ${show("智力", bagV.eneLabel?.string ?? "")}
${show("自由点数", bagV.pointsLabel?.string ?? "")}
${show("金币", bagV.goldLabel?.string ?? "")}
${show("战斗", bagV.combatLabel?.string ?? "")}
已穿槽位:`);
  bagV.wornUi.forEach((w) => {
    dump(`  ${w.title}: 图标=${w.icon.node.active ? "有" : "无"} ${show("字", w.label.string)}`);
  });
  dump("背包前 8 格:");
  for (let i = 0; i < 8; i++) {
    const cell = bagV.cells[i];
    dump(`  slot${i}: 图标=${cell.icon.node.active ? "有" : "无"} ${show("字", cell.label.string)}`);
  }
  snapshot("BagPanel", bagNode);

  // (j) 没怪时放 101（烈火），应弹「没有目标」；tick 1s 后技能栏标签稳定。
  app.useSkill(101);
  dump(`\n== (j) useSkill(101) 无目标 ==\nHUD toast: ${JSON.stringify(toasts[toasts.length - 1] ?? "")}`);
  await pump(1000);
  dump("tick 1s 后 SkillBar 标签（应稳定、无冷却倒计时）:");
  for (let i = 0; i < skillV.buttons.length; i++) {
    const btn = skillV.buttons[i];
    dump(`  [${i}] active=${btn.node.active} ${show("等级", btn.level.string)} ${show("冷却", btn.cd.string)}`);
  }

  // (k) 素材：资源包按真实规则查表，不能有一次失败；视野里每个实体都得挂上贴图，不能是圆点。
  const failed = resourceLog.filter((r) => !r.ok);
  dump(`\n== (k) 素材 ==\nresources.load 次数: ${resourceLog.length}  失败: ${failed.length}`);
  for (const f of failed) dump(`  失败 ${f.path}: ${f.error}`);
  const worldNode = requireNode(findNodeByName(bootNode, "World"), "World");
  const world = worldNode.getComponent(GameWorld)!;
  const views = internals<{ views: Map<number, EntityView> }>(world).views;
  const KIND = ["", "玩家", "怪物", "掉落", "NPC"];
  let circles = 0;
  let oversized = 0;
  for (const [id, view] of views) {
    if (!view.node.active) continue;
    const v = internals<{ artName: string | null; dropIcon: boolean; playerClass: number; sprite: Sprite | null }>(view);
    const shown = v.artName ?? (v.dropIcon ? "物品图标" : null);
    if (!shown) circles++;
    // RAW 模式按 originalSize 画：必须是单格（≤64），否则整张行走表会被画成巨人。
    const size = v.sprite?.spriteFrame?.originalSize;
    if (shown && size && (size.width > 64 || size.height > 64)) oversized++;
    dump(
      `  实体 ${id} ${KIND[view.kind]} tpl=${view.tplId} 职业=${v.playerClass} -> ${shown ?? "圆点（缺图）"}` +
        (size ? ` 帧 ${size.width}x${size.height}` : ""),
    );
  }
  // 地表：每个分块下面是 Ground 贴图；道具在 Depth 层，每个都得挂上道具图集里的帧。
  const terrain = requireNode(findNodeByName(worldNode, "Terrain"), "Terrain");
  const depth = requireNode(findNodeByName(worldNode, "Depth"), "Depth");
  let groundTiles = 0;
  let chunks = 0;
  walk(terrain, (n) => {
    if (n.name === "Ground" && n.getComponent(Sprite)?.spriteFrame) groundTiles++;
    if (n.name.startsWith("Chunk_")) chunks++;
  });
  const props = depth.children.filter((n) => n.name.startsWith("Prop_"));
  const bare = props.filter((p) => !p.children.some((c) => c.getComponent(Sprite)?.spriteFrame));
  const propKinds = new Set(props.map((p) => p.name.slice(5)));
  dump(
    `地形: 分块 ${chunks}  地表贴图 ${groundTiles}  地物 ${props.length}（${propKinds.size} 种）  缺图地物 ${bare.length}` +
      (bare.length ? ` -> ${[...new Set(bare.map((p) => p.name))].join(", ")}` : ""),
  );
  if (failed.length > 0 || circles > 0 || oversized > 0 || groundTiles === 0 || bare.length > 0) {
    throw new Error(
      `素材没对上：加载失败 ${failed.length}，圆点实体 ${circles}，超大帧 ${oversized}，地表贴图 ${groundTiles}，缺图道具 ${bare.length}`,
    );
  }

  // (l) HUD「移动」：列出能去的地图；点仙踪林。等级/路费不够时服务端拒绝并提示，够的话换图（1050）后地形重建。
  clickButton(bootNode, "角色");
  clickButton(bootNode, "移动");
  await waitUntil(() => move.node.active, 3000, "MovePanel 打开");
  const moveRows = findAllComponents(moveNode, Button).map((b) => b.node.children.map((c) => c.getComponent(Label)?.string ?? "").join(""));
  dump(`\n== (l) MovePanel ==\n${moveRows.map((t) => `  ${JSON.stringify(t)}`).join("\n")}`);
  snapshot("MovePanel", moveNode);
  const moveToast = toasts.length;
  const chunkBefore = terrain.children[0]?.name ?? "";
  clickButton(moveNode, moveRows.find((t) => t.startsWith("仙踪林")) ?? "仙踪林");
  await waitUntil(() => toasts.length > moveToast || app.mapId !== "lorencia", 5000, "传送结果");
  if (app.mapId === "lorencia") {
    dump(`传送被拒: ${JSON.stringify(toasts[toasts.length - 1])}（仍在 ${app.mapId}）`);
  } else {
    await pump(500);
    const groundAfter = terrain.children.length;
    dump(
      `已换图: ${app.mapId} 位置 (${app.myPos.x},${app.myPos.y}) 实体号 ${app.myEntityId}\n` +
        `  ${show("mapLabel", hudV.mapLabel?.string ?? "")}  分块 ${chunkBefore} -> ${groundAfter} 个` +
        `  道具 ${depth.children.filter((n) => n.name.startsWith("Prop_")).length}  视图 ${views.size}`,
    );
    if (!views.has(app.myEntityId)) throw new Error("换图后没有自己的视图");
  }

  console.log("\n== 完成 ==");
}

// 游戏客户端带心跳和重连，WebSocket 会一直挂着进程；跑完就退出，失败时非零退出码。
try {
  await main();
  process.exit(0);
} catch (err) {
  console.error(err);
  process.exit(1);
}
