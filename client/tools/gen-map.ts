/**
 * 从服务端地图 server/configs/maps/*.tmj 和 server/configs/server.yaml 的 maps
 * 生成 Godot 客户端可用的 map_data.json。
 *
 * tmj 由 `go -C server run ./tools/mapgen` 生成。改了地图或 server.yaml 之后重跑：
 *
 *   bun client/tools/gen-map.ts
 *
 * 输出 client/godot/assets/map_data.json（生成文件，不要手改）。
 */
import { join } from "node:path";
import { mkdir } from "node:fs/promises";

const root = join(import.meta.dir, "..", "..");
const serverDir = join(root, "server");
const outDir = join(root, "client", "godot", "assets");
const out = join(outDir, "map_data.json");

interface MapDef {
  id: string;
  path: string;
  name: string;
  minLevel?: number;
  fee?: number;
  instance?: boolean;
}
const conf = Bun.YAML.parse(await Bun.file(join(serverDir, "configs", "server.yaml")).text()) as { maps?: MapDef[] };
const defs = conf.maps ?? [];
if (defs.length === 0) throw new Error("server.yaml 没有 maps");

interface TiledLayer {
  name: string;
  type: string;
  data?: number[];
  objects?: { type: string; x: number; y: number; width: number; height: number }[];
}
interface TiledMap {
  width: number;
  height: number;
  tilewidth: number;
  layers: TiledLayer[];
  properties?: { name: string; value: string | number }[];
}

type Rect = [number, number, number, number];

function mergeRects(W: number, H: number, blocked: (x: number, y: number) => boolean): Rect[] {
  const rects: Rect[] = [];
  let open = new Map<string, Rect>();
  for (let y = 0; y < H; y++) {
    const next = new Map<string, Rect>();
    let x = 0;
    while (x < W) {
      if (!blocked(x, y)) {
        x++;
        continue;
      }
      let x1 = x;
      while (x1 + 1 < W && blocked(x1 + 1, y)) x1++;
      const key = `${x},${x1}`;
      const prev = open.get(key);
      if (prev) {
        prev[3] = y;
        next.set(key, prev);
      } else {
        next.set(key, [x, y, x1, y]);
      }
      x = x1 + 1;
    }
    for (const [k, r] of open) {
      if (!next.has(k)) rects.push(r);
    }
    open = next;
  }
  for (const r of open.values()) rects.push(r);
  return rects;
}

// --map atlans preserves hand-authored portal and region metadata on other maps.
const only = Bun.argv[2] === "--map" ? Bun.argv[3] : undefined;
if (Bun.argv[2] === "--map" && !defs.some(d => d.id === only)) throw new Error(`Unknown map: ${only}`);
const maps: Record<string, unknown> = only ? (await Bun.file(out).json()).maps : {};
for (const def of defs) {
  if (only && def.id !== only) continue;
  const tmj = join(serverDir, def.path);
  const tiled = (await Bun.file(tmj).json()) as TiledMap;
  const W = tiled.width;
  const H = tiled.height;
  const collision = tiled.layers.find((l) => l.name === "collision" && l.type === "tilelayer");
  const data = collision?.data ?? [];
  const blocked = (x: number, y: number) => {
    if (x < 0 || y < 0 || x >= W || y >= H) return true;
    return (data[y * W + x] ?? 0) !== 0;
  };
  const walls = mergeRects(W, H, blocked);
  let spawnX = Math.floor(W / 2);
  let spawnY = Math.floor(H / 2);
  for (const p of tiled.properties ?? []) {
    if (p.name === "spawnX") spawnX = Number(p.value);
    if (p.name === "spawnY") spawnY = Number(p.value);
  }
  maps[def.id] = {
    id: def.id,
    name: def.name,
    width: W,
    height: H,
    tile: tiled.tilewidth,
    spawn: { x: spawnX, y: spawnY },
    minLevel: def.minLevel ?? 1,
    fee: def.fee ?? 0,
    instance: !!def.instance,
    walls,
  };
}

await mkdir(outDir, { recursive: true });
await Bun.write(out, only ? JSON.stringify({ maps }) : JSON.stringify({ maps }, null, 2) + "\n");
console.log("wrote", out, "maps:", Object.keys(maps).join(", "));
