import {
  Camera,
  Canvas,
  Color,
  cclegacy,
  director,
  game,
  Layers,
  Node,
  ResolutionPolicy,
  Scene,
  UITransform,
  view,
} from 'cc';
import { Boot } from '../dist/game.js';

/**
 * 调试/自动化辅助：把引擎命名空间挂到全局，供 headless 浏览器（shot.mjs 或 Eval 片段）
 * 读场景树、找 Label/EditBox/Button 组件、驱动登录 UI。游戏代码不依赖它。
 */
(globalThis as unknown as Record<string, unknown>).cclegacy = cclegacy;

/** 与 assets/scripts/config.ts 的 DESIGN_WIDTH / DESIGN_HEIGHT 保持一致。 */
const DESIGN_WIDTH = 1280;
const DESIGN_HEIGHT = 720;

/**
 * 内置材质/effect 的 uuid 列表，来自 Cocos Creator 3.8 官方 web 构建产物的
 * src/settings.json 的 engine.builtinAssets（见 README「内置资源包」）。
 * builtinResMgr.loadBuiltinAssets() 会按这份列表去 internal bundle 里加载
 * ui-sprite-material / ui-graphics-material / default-clear-stencil 等材质，
 * 否则 2D/UI 渲染会因材质 pass 为空而崩溃。
 */
const BUILTIN_ASSETS = [
  '60f7195c-ec2a-45eb-ba94-8955f60e81d0', // builtin-sprite
  '1c02ae6f-4492-4915-b8f8-7492a3b1e4cd', // builtin-graphics
  '810e96e4-e456-4468-9b59-f4e8f39732c0', // builtin-clear-stencil
  'efe8e2a3-eace-427b-b4f1-cb8a937ec77d', // ui-sprite-gray-material
  'e9aa9a3e-5b2b-4ac7-a2c7-073de2b2b24f', // ui-base-material
  '8bbdbcdd-5cd4-4100-b6d5-b7c9625b6107', // default-clear-stencil
  '50f4348b-c883-4e2f-8f11-ce233b859fa1', // ui-alpha-test-material
  'fda095cb-831d-4601-ad94-846013963de8', // ui-sprite-material
  'f92806d7-1768-443f-afe8-12bcde84d0f0', // ui-sprite-alpha-sep-material
  'dd3a144d-ab7f-41f0-82b8-2e43a090d496', // ui-sprite-gray-alpha-sep-material
  'f0416e68-0200-4b77-a926-4f9d16e494da', // ui-graphics-material
  '511d2633-09a7-4bdd-ac42-f778032124b3', // skybox
  '5d45aa00-e064-4938-b314-4265f0c2258c', // deferred-lighting
  '9361fd90-ba52-4f84-aa93-6e878fd576ca', // planar-shadow
  '970b0598-bcb0-4714-91fb-2e81440dccd8', // splash-screen
  'bcd64cc6-2dd9-43f6-abbe-66318d332032', // missing-effect-material
  'd930590d-bb92-4cc8-8bd1-23cd027f9edf', // missing-material
  'a3cd009f-0ab0-420d-9278-b9fdab939bbc', // builtin-unlit
  '6a2d0734-bd9e-4ddf-946e-caa52498cb75', // tone-mapping
  'c27215d8-6835-4b68-bfbb-bdeac6100c04', // builtin-spine
  'b5d6115f-0370-4d7c-aad3-c194cc71cf98', // default-spine-material
  '4bb480dd-8384-4bc9-987f-de67cc53052a', // builtin-geometry-renderer
  'd1346436-ac96-4271-b863-1f4fdead95b0', // builtin-particle
  '971bdb23-3ff6-43eb-b422-1c30165a3663', // builtin-particle-gpu
  '17debcc3-0a6b-4b8a-b00b-dc58b885581e', // builtin-particle-trail
  '711ebe11-f673-4cd9-9a83-63c60ba54c5b', // builtin-billboard
  'c0143906-9aed-447e-9436-2ae8512d1b6e', // default-particle-material
  '14da1725-c4c2-42b4-ab08-ee0aeb6898b3', // default-particle-gpu-material
  '081cab31-dccd-428e-8652-f2404cc81c47', // default-trail-material
  '78e0584a-4343-4727-8f37-e14e65c2a2db', // default-billboard-material
  'ba21476f-2866-4f81-9c4d-6e359316e448', // default-physics-material
  '871c3b6c-7379-419d-bda3-794b239ab90d', // profiler
];

/**
 * 引擎启动后搭建场景骨架：Scene -> Canvas（含正交相机）-> Boot 节点。
 * 真正的游戏逻辑都在 dist/game.js 的 Boot 组件里，这里只做脚手架。
 */
function buildScene(): void {
  // 设计分辨率在 game.init 时已通过 overrideSettings 设置，这里再设一次保证幂等。
  view.setDesignResolutionSize(DESIGN_WIDTH, DESIGN_HEIGHT, ResolutionPolicy.SHOW_ALL);

  const scene = new Scene('MU');
  director.runSceneImmediate(scene);

  // Canvas 节点：UITransform + Canvas，内容尺寸对齐设计分辨率。
  // 编辑器场景里 Canvas 的世界坐标是 (宽/2, 高/2)，这样 UI 坐标（左下角原点）和世界坐标重合；
  // 游戏里摇杆、点地都用 convertToNodeSpaceAR(getUILocation()) 依赖这一点。放在原点的话所有触摸都会偏 (640,360)。
  const canvasNode = new Node('Canvas');
  canvasNode.layer = Layers.Enum.UI_2D;
  canvasNode.setPosition(DESIGN_WIDTH / 2, DESIGN_HEIGHT / 2, 0);
  const canvasUi = canvasNode.addComponent(UITransform);
  canvasUi.setContentSize(DESIGN_WIDTH, DESIGN_HEIGHT);
  canvasUi.setAnchorPoint(0.5, 0.5);
  const canvas = canvasNode.addComponent(Canvas);
  scene.addChild(canvasNode);

  // 正交相机：只渲染 UI_2D，实色清屏。
  const cameraNode = new Node('Camera');
  cameraNode.layer = Layers.Enum.UI_2D;
  const camera = cameraNode.addComponent(Camera);
  camera.projection = Camera.ProjectionType.ORTHO;
  camera.visibility = Layers.Enum.UI_2D;
  camera.clearFlags = Camera.ClearFlag.SOLID_COLOR;
  camera.clearColor = new Color(10, 12, 16, 255);
  canvasNode.addChild(cameraNode);
  canvas.cameraComponent = camera;

  // 挂 Boot 组件：入口 + 登录界面 + 游戏世界。
  const bootNode = new Node('Boot');
  bootNode.layer = Layers.Enum.UI_2D;
  bootNode.addComponent(Boot);
  canvasNode.addChild(bootNode);
}

game
  .init({
    overrideSettings: {
      engine: {
        // 内置材质/effect 的 uuid 列表，builtinResMgr 会按它去 internal bundle 里加载。
        builtinAssets: BUILTIN_ASSETS,
      },
      assets: {
        // internal bundle 从相对页面的 assets/internal/ 加载（serve.mjs 挂到缓存目录）。
        server: '',
        bundleVers: {},
      },
      screen: {
        exactFitScreen: true,
        frameRate: 60,
        designResolution: {
          width: DESIGN_WIDTH,
          height: DESIGN_HEIGHT,
          policy: ResolutionPolicy.SHOW_ALL,
        },
      },
      rendering: {
        renderMode: 0,
      },
    },
  })
  .then(() => {
    game.run(buildScene);
  })
  .catch((err) => {
    console.error('[MU] game.init 失败：', err);
  });
