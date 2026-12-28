/**
 * Bun 预加载脚本：headless 跑真客户端脚本时，把 `import ... from "cc"`
 * 解析到本地的运行时替身，并在任何游戏脚本加载前写好两个入口全局量。
 *
 * 注册方式见 bunfig.toml 的 `preload`。裸模块名 "cc" 走不了 onResolve
 * （Bun 运行时对 bare specifier 的自动安装解析绕过了它），所以这里用
 * build.module 把 "cc" 直接注册成虚拟模块，导出 cc-shim.ts 的全部符号。
 */
import { plugin } from "bun";
import * as ccShim from "./headless/cc-shim";

(globalThis as Record<string, unknown>).MU_SERVER_WS = process.env.MU_SERVER_WS ?? "ws://127.0.0.1:18090/ws";
(globalThis as Record<string, unknown>).MU_ART_BASE = "";

plugin({
  name: "cc-headless-shim",
  setup(build) {
    build.module("cc", () => ({
      exports: { ...ccShim },
      loader: "object",
    }));
  },
});
