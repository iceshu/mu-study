#!/usr/bin/env node
/**
 * client/web 构建脚本 —— 在没有 Cocos Creator 编辑器的情况下，
 * 把真实引擎 + 游戏脚本打成浏览器可直接运行的产物。
 *
 * 步骤：
 *   1. 用 @cocos/ccbuild 构建引擎（最小 2D/UI 特性集，输出 dist/engine/cc.js，带缓存）。
 *   2. 用 esbuild 打包游戏脚本（Boot.ts 及其依赖）-> dist/game.js（external: cc）。
 *   3. 用 esbuild 打包浏览器壳 src/main.ts -> dist/main.js（external: cc）。
 *
 * 用法：
 *   node build.mjs                       # 构建；引擎产物存在且较新时跳过
 *   node build.mjs --force               # 强制重新构建引擎
 *   COCOS_ENGINE=/path/to/engine node build.mjs
 */
import { buildEngine } from '@cocos/ccbuild';
import { build } from 'esbuild';
import { fileURLToPath } from 'node:url';
import { dirname, join, resolve } from 'node:path';
import { execFileSync } from 'node:child_process';
import { existsSync, mkdirSync, readFileSync, statSync, writeFileSync } from 'node:fs';
import os from 'node:os';

const __dirname = dirname(fileURLToPath(import.meta.url));
const ROOT = resolve(__dirname);
const ENGINE_ROOT = resolve(process.env.COCOS_ENGINE ?? join(os.homedir(), '.cache/cocos/engine'));
const DIST = join(ROOT, 'dist');
const ENGINE_OUT = join(DIST, 'engine');
const ENGINE_ENTRY = join(ENGINE_OUT, 'cc.js');
const GAME_ENTRY = resolve(ROOT, '../cocos/assets/scripts/scenes/Boot.ts');
const GAME_OUT = join(DIST, 'game.js');
const MAIN_ENTRY = join(ROOT, 'src/main.ts');
const MAIN_OUT = join(DIST, 'main.js');

const FORCE = process.argv.includes('--force');

const FEATURES_MANIFEST = join(ENGINE_OUT, 'features.json');

/**
 * 2D + UI 游戏所需的最小特性集合。
 * 名称来自 ~/.cache/cocos/engine/cc.config.json 的 features 键，
 * 只保留精灵/UI/Graphics/补间/传统渲染管线与 WebGL1/2 后端，
 * 剔除 3D、物理、粒子、视频、webview。
 * legacy-pipeline 是默认（非 custom）渲染管线，2D/UI 渲染都靠它。
 */
const FEATURES = ['base', 'gfx-webgl', 'gfx-webgl2', '2d', 'ui', 'graphics', 'tween', 'legacy-pipeline'];

/**
 * 引擎仓库需要 DebugInfos.json（由 EngineErrorMap.md 生成，克隆后缺失）。
 * 无 chalk 依赖，这里按 engine/scripts/build-debug-infos.js 的逻辑内联生成。
 */
function ensureDebugInfos() {
  const md = join(ENGINE_ROOT, 'EngineErrorMap.md');
  const json = join(ENGINE_ROOT, 'DebugInfos.json');
  if (!existsSync(md)) return;
  if (existsSync(json) && statSync(json).mtimeMs >= statSync(md).mtimeMs) return;

  const content = readFileSync(md, 'utf-8');
  const re = /### \d+/g;
  const debugInfos = {};
  let m = re.exec(content);
  while (m) {
    const next = re.exec(content);
    const head = m.index + m[0].length;
    const tail = next ? next.index : content.length;
    const code = /\d+/.exec(m[0])[0];
    const info = content.slice(head, tail).replace(/```/g, ' ').trim().replace(/\r\n/g, '\n');
    if (!info.includes('<!-- DEPRECATED -->')) debugInfos[code] = info;
    m = next;
  }
  writeFileSync(json, `${JSON.stringify(debugInfos, null, 4)}\n`);
  console.log(`[engine] 生成 ${json}（${Object.keys(debugInfos).length} 条错误信息）`);
}

/** 引擎“版本”参照时间：优先用 git 最近一次提交，否则退回 cc.config.json 的 mtime。 */
function engineRefTime() {
  try {
    const sec = execFileSync('git', ['-C', ENGINE_ROOT, 'log', '-1', '--format=%ct'], {
      encoding: 'utf8',
      stdio: ['ignore', 'pipe', 'ignore'],
    }).trim();
    const t = Number(sec);
    if (Number.isFinite(t) && t > 0) return t * 1000;
  } catch {
    // 不是 git 仓库，走下面的兜底。
  }
  return statSync(join(ENGINE_ROOT, 'cc.config.json')).mtimeMs;
}

/** dist/engine/cc.js 是否已比引擎更“新”，可直接跳过重建。 */
function engineUpToDate() {
  if (!existsSync(ENGINE_ENTRY)) return false;
  if (statSync(ENGINE_ENTRY).mtimeMs < engineRefTime()) return false;
  // 特性集变了也视为过期，避免静默沿用旧引擎。
  try {
    const prev = JSON.parse(readFileSync(FEATURES_MANIFEST, 'utf8'));
    if (JSON.stringify(prev) !== JSON.stringify(FEATURES)) return false;
  } catch {
    return false;
  }
  return true;
}

async function buildEngineCached() {
  console.log(`[engine] 特性集: ${FEATURES.join(', ')}`);
  if (!FORCE && engineUpToDate()) {
    console.log(`[engine] 缓存命中，跳过重建（--force 可强制重建）。`);
    return;
  }
  console.log(`[engine] 构建引擎 -> ${ENGINE_OUT}`);
  mkdirSync(ENGINE_OUT, { recursive: true });
  const res = await buildEngine({
    engine: ENGINE_ROOT,
    out: ENGINE_OUT,
    mode: 'BUILD',
    platform: 'HTML5',
    moduleFormat: 'esm',
    split: false,
    features: FEATURES,
  });
  const ccChunk = res.exports.cc;
  if (!ccChunk) throw new Error('[engine] 构建结果里缺少 cc 入口 chunk');
  writeFileSync(FEATURES_MANIFEST, `${JSON.stringify(FEATURES, null, 2)}\n`);
  console.log(`[engine] 完成 -> ${join(ENGINE_OUT, ccChunk)}`);
}

const TS_COMPILER_OPTIONS = {
  experimentalDecorators: true,
  useDefineForClassFields: false,
  target: 'ES2017',
  module: 'ESNext',
};

/** 游戏脚本 -> dist/game.js。@ccclass 装饰器依赖实验装饰器 + 经典类字段语义。 */
async function buildGame() {
  console.log(`[game] 打包游戏脚本 -> ${GAME_OUT}`);
  await build({
    entryPoints: [GAME_ENTRY],
    bundle: true,
    outfile: GAME_OUT,
    format: 'esm',
    target: 'es2017',
    external: ['cc'],
    tsconfigRaw: { compilerOptions: TS_COMPILER_OPTIONS },
    logLevel: 'warning',
  });
  console.log(`[game] 完成 -> ${GAME_OUT}`);
}

/** 浏览器壳 src/main.ts -> dist/main.js。Boot 组件从 dist/game.js 引入后被一并打包。 */
async function buildMain() {
  console.log(`[main] 打包浏览器壳 -> ${MAIN_OUT}`);
  await build({
    entryPoints: [MAIN_ENTRY],
    bundle: true,
    outfile: MAIN_OUT,
    format: 'esm',
    target: 'es2017',
    external: ['cc'],
    tsconfigRaw: { compilerOptions: TS_COMPILER_OPTIONS },
    logLevel: 'warning',
  });
  console.log(`[main] 完成 -> ${MAIN_OUT}`);
}

async function main() {
  if (!existsSync(ENGINE_ROOT)) {
    throw new Error(`[engine] 找不到引擎仓库: ${ENGINE_ROOT}（可用 COCOS_ENGINE 环境变量指定）`);
  }
  ensureDebugInfos();
  mkdirSync(DIST, { recursive: true });
  await buildEngineCached();
  await buildGame();
  await buildMain();
  console.log('[build] 全部完成。运行 `npm run serve` 后用浏览器打开。');
}

main().catch((err) => {
  console.error(err && err.stack ? err.stack : err);
  process.exit(1);
});
