/**
 * client/web/shot.mjs —— 无头浏览器里把游戏跑到登录界面 + 进游戏，各截一张图。
 *
 * 依赖：
 *   1. 静态服务器已启动：`cd client/web && node serve.mjs`（默认 http://127.0.0.1:8899/）。
 *   2. 游戏服务器已启动：ws://127.0.0.1:18090/ws（本机 server/，无需重启）。
 *   3. 已 `node build.mjs` 构建过 dist/。
 *
 * 运行方式（二选一）：
 *   A) 在 Eval 的 JS 内核里（`browser` 全局已就绪）：
 *        await import('file:///home/r00t/work/lqd/study-with-MU/client/web/shot.mjs')
 *          .then(m => m.main())
 *   B) 命令行（本机没有 puppeteer，会打印上面的提示）：
 *        node shot.mjs
 *
 * 产物：/tmp/login.png（登录界面）、/tmp/ingame.png（进游戏后的画面）。
 * 引擎命名空间挂在 globalThis.cclegacy（src/main.ts 里做的），脚本靠它读场景树、算坐标、驱动 UI。
 */

const DESIGN_W = 1280;
const DESIGN_H = 720;

function toCss(pos) {
  // Canvas 摆在世界 (640,360)（和编辑器场景一致），世界坐标以左下角为原点、y 向上；CSS 以左上角为原点、y 向下。
  return { x: Math.round(pos.x), y: Math.round(DESIGN_H - pos.y) };
}

export async function main(opts = {}) {
  const base = opts.base || process.env.MU_WEB_BASE || 'http://127.0.0.1:8899/';
  const outDir = opts.outDir || '/tmp';
  const browser = globalThis.browser;
  if (!browser) {
    console.error('[shot] 找不到 browser 全局：请在 Eval 的 JS 内核里用 import(...).then(m => m.main()) 运行；');
    console.error('       或本机安装 puppeteer 后自行适配。见 client/web/README.md「截图脚本」。');
    return;
  }

  // 用自己的标签页：复用别人的标签页时改视口会触发重载，前面输的账号密码就丢了。
  const tab = await browser.open({ name: 'mu-shot', url: base, viewport: { width: DESIGN_W, height: DESIGN_H }, wait_until: 'load' });

  // 等引擎起来、登录界面出现。
  const evalScene = (code) => tab.evaluate(code);
  for (let i = 0; i < 60; i++) {
    const ready = await evalScene(
      `(() => { const cc = globalThis.cclegacy; if (!cc || !cc.director) return false; const s = cc.director.getScene(); if (!s) return false; let ok = false; const w = (n) => { if (n.name === 'Login') ok = n.activeInHierarchy; n.children.forEach(w); }; w(s); return ok; })()`,
    );
    if (ready) break;
    await new Promise((r) => setTimeout(r, 250));
  }

  // 场景树里拿 账号/密码 输入框和 注册/登录 按钮的世界坐标。
  const ui = await evalScene(`
    (() => {
      const cc = globalThis.cclegacy; const s = cc.director.getScene();
      const edits = []; const btns = {};
      const walk = (n) => {
        const e = n.components.find(c => c.constructor.name === 'EditBox');
        if (e && n.activeInHierarchy) { const p = n.worldPosition; edits.push({ x: p.x, y: p.y }); }
        if ((n.name === '注册' || n.name === '登录') && n.activeInHierarchy) { const p = n.worldPosition; btns[n.name] = { x: p.x, y: p.y }; }
        n.children.forEach(walk);
      };
      walk(s);
      return { edits, btns };
    })()
  `);

  const account = toCss(ui.edits[0]);
  const password = toCss(ui.edits[1]);
  const reg = toCss(ui.btns['注册']);
  const login = toCss(ui.btns['登录']);

  // 1) 登录界面截图
  await tab.run(async ({ page }, p) => { await page.screenshot({ path: p }); }, { args: [`${outDir}/login.png`], timeout: 20000 });

  // 2) 注册（时间戳账号避免重复）+ 登录
  const uname = 'agent' + Date.now().toString().slice(-8);
  const pwd = 'pass1234';

  // 页面刚加载完的第一次点击有时只把焦点给了画布，EditBox 的 DOM 输入框没起来，字就丢了。
  // 所以每次输完都回场景里读 EditBox.string 核对，不对就重新点一次再输。
  const editStrings = () =>
    evalScene(`(() => { const out = []; const w = (n) => { const e = n.components.find(c => c.constructor.name === 'EditBox'); if (e && n.activeInHierarchy) out.push(e.string); n.children.forEach(w); }; w(cclegacy.director.getScene()); return out; })()`);
  const typeInto = async (index, at, text) => {
    for (let attempt = 0; attempt < 4; attempt++) {
      await tab.clickAt(at.x, at.y);
      await new Promise((r) => setTimeout(r, 300));
      await tab.run(async ({ page }, t) => { await page.keyboard.type(t, { delay: 20 }); }, { args: [text], timeout: 15000 });
      const now = await editStrings();
      if (now[index] === text) return;
    }
    throw new Error(`[shot] 输入框 ${index} 输不进字`);
  };
  await typeInto(0, account, uname);
  await typeInto(1, password, pwd);

  await tab.clickAt(reg.x, reg.y);
  await new Promise((r) => setTimeout(r, 2200));
  await tab.clickAt(login.x, login.y);
  // 等到真的进了游戏（GameWorld 出现）再截图，最多 10 秒。
  for (let i = 0; i < 40; i++) {
    const inGame = await evalScene(`(() => { let ok = false; const w = (n) => { if (n.components.some(c => c.constructor.name === 'GameWorld')) ok = true; n.children.forEach(w); }; w(cclegacy.director.getScene()); return ok; })()`);
    if (inGame) break;
    await new Promise((r) => setTimeout(r, 250));
  }
  await new Promise((r) => setTimeout(r, 1500));

  // 3) 进游戏截图
  await tab.run(async ({ page }, p) => { await page.screenshot({ path: p }); }, { args: [`${outDir}/ingame.png`], timeout: 20000 });

  // 控制台错误（供排查）
  const errs = await tab.errors();
  const errors = (errs.entries || []).map((e) => e.text || String(e));
  console.log('[shot] 完成：', `${outDir}/login.png`, `${outDir}/ingame.png`);
  console.log('[shot] 账号：', uname);
  console.log('[shot] 控制台错误：', errors.length ? JSON.stringify(errors, null, 2) : '（无）');

  return { login: `${outDir}/login.png`, ingame: `${outDir}/ingame.png`, username: uname, errors };
}

// 直接 `node shot.mjs` 时也尝试跑一次（无 browser 全局时上面的 main 会打印提示）。
if (import.meta.url === `file://${process.argv[1]}`) {
  main().catch((e) => { console.error(e); process.exit(1); });
}
