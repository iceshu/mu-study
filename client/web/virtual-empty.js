// 占位模块：引擎在 createBundle() 里会 `import('virtual:///prerequisite-imports/<bundle>')`
// 来加载 bundle 的预加载脚本（编辑器 GameView 专用）。本壳用原生 ES 模块 + import map，
// 没有那些预加载脚本，把它们统一映射到这里的空模块，让 dynamic import 成功即可。
export default {};
