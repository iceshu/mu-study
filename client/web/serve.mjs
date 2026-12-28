#!/usr/bin/env node
/**
 * 极简静态服务器（仅 node:http，无第三方依赖）。
 *   - 根目录：client/web/（index.html、dist/ 等）
 *   - /res/   -> client/cocos/assets/resources/（对应 index.html 里的 MU_ART_BASE=/res）
 *
 * 默认端口 8899，可用 PORT 环境变量覆盖：`PORT=9000 npm run serve`。
 */
import { createServer } from 'node:http';
import { readFile } from 'node:fs/promises';
import { extname, resolve, sep } from 'node:path';
import { homedir } from 'node:os';
import { fileURLToPath } from 'node:url';

const __dirname = fileURLToPath(new URL('.', import.meta.url));
const WEB_ROOT = resolve(__dirname);
const RES_ROOT = resolve(__dirname, '../cocos/assets/resources');
const RES_MOUNT = '/res';

// Cocos 引擎内置资源包（ui-sprite-material / ui-graphics-material 等材质与 effect）。
// 这些是别人构建产物的内部 bundle，不入库，只放本机缓存（见 README「内置资源包」）。
// 引擎的 downloadBundle() 会按相对页面的 `assets/internal/` 路径来取 config.json。
const INTERNAL_ROOT = resolve(process.env.COCOS_INTERNAL ?? `${homedir()}/.cache/cocos/internal-3.8`);
const INTERNAL_MOUNT = '/assets/internal';

const PORT = Number(process.env.PORT || 8899);

const MIME = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.mjs': 'text/javascript; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.png': 'image/png',
  '.jpg': 'image/jpeg',
  '.jpeg': 'image/jpeg',
  '.webp': 'image/webp',
  '.svg': 'image/svg+xml',
  '.wasm': 'application/wasm',
  '.effect': 'text/plain; charset=utf-8',
  '.ttf': 'font/ttf',
  '.ico': 'image/x-icon',
};

/** 把 URL 路径映射到 root 下的文件，越界返回 null（防目录穿越）。 */
function safeJoin(root, urlPath) {
  const rel = urlPath.replace(/^\/+/, '');
  const target = resolve(root, rel);
  if (target !== root && !target.startsWith(root + sep)) return null;
  return target;
}

function send(res, status, body, type) {
  res.writeHead(status, {
    'Content-Type': type || 'text/plain; charset=utf-8',
    'Cache-Control': 'no-cache',
    'Content-Length': Buffer.byteLength(body),
  });
  res.end(body);
}

const server = createServer(async (req, res) => {
  try {
    const url = new URL(req.url, `http://${req.headers.host || 'localhost'}`);
    let pathname = decodeURIComponent(url.pathname);
    if (pathname === '/') pathname = '/index.html';

    let file;
    if (pathname === INTERNAL_MOUNT || pathname.startsWith(`${INTERNAL_MOUNT}/`)) {
      file = safeJoin(INTERNAL_ROOT, pathname.slice(INTERNAL_MOUNT.length));
    } else if (pathname === RES_MOUNT || pathname.startsWith(`${RES_MOUNT}/`)) {
      file = safeJoin(RES_ROOT, pathname.slice(RES_MOUNT.length));
    } else {
      file = safeJoin(WEB_ROOT, pathname);
    }

    if (!file) return send(res, 403, 'Forbidden');

    const data = await readFile(file);
    if (req.method === 'HEAD') {
      res.writeHead(200, { 'Content-Type': MIME[extname(file).toLowerCase()] || 'application/octet-stream' });
      return res.end();
    }
    send(res, 200, data, MIME[extname(file).toLowerCase()] || 'application/octet-stream');
  } catch {
    send(res, 404, 'Not Found');
  }
});

server.listen(PORT, () => {
  console.log(`[serve] 页面: http://localhost:${PORT}/`);
  console.log(`[serve] 内置: http://localhost:${PORT}${INTERNAL_MOUNT}/ -> ${INTERNAL_ROOT}`);
  console.log(`[serve] 素材: http://localhost:${PORT}${RES_MOUNT}/ -> ${RES_ROOT}`);
});
