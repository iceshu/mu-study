/**
 * headless 的 `cc` 运行时替身。
 *
 * 只实现 client/cocos/types/cc.d.ts 里声明的那个面：节点树、组件生命周期、
 * UITransform、Label、Graphics、Button、EditBox、Sprite、Layers、Color、Vec2/Vec3、
 * Rect、Size、Texture2D/ImageAsset/SpriteFrame、resources、assetManager、_decorator。
 *
 * 不做渲染：Graphics 不画，Label 只保存字符串。事件只做注册/派发。
 * 游戏脚本调用到没实现的面会抛错，不会静默吞掉（见各方法里的显式实现）。
 */
import { readdirSync, readFileSync, statSync } from "node:fs";
import { join, relative, sep } from "node:path";

export type Constructor<T> = new (...args: unknown[]) => T;

/* ------------------------------------------------------------------ *
 * 内部生命周期注册表。驱动用 tick() 驱动 update(dt)，SkillBar 的冷却重绘
 * 每帧依赖它。addComponent 时立刻 onLoad()（本任务约定），start() 延后到
 * 第一次 tick 前补发（Cocos 的 onLoad -> start -> update 顺序）。
 * ------------------------------------------------------------------ */
const registry: Component[] = [];

export function tick(dt: number): void {
  for (const comp of [...registry]) {
    if (!comp.__started) {
      comp.__started = true;
      comp.start?.();
    }
    comp.update?.(dt);
  }
}

/** 给驱动做事件派发：点一个 Button 节点，等同玩家点中它。 */
export function click(node: Node): void {
  node.emit(Button.EventType.CLICK);
}

/* ------------------------------------------------------------------ *
 * 装饰器。游戏脚本只用 @ccclass("X")。
 * ------------------------------------------------------------------ */
function ccclass(_name?: string): ClassDecorator {
  return (target) => target;
}

function property(..._args: unknown[]): PropertyDecorator {
  return () => {
    /* 游戏脚本没有用到 @property */
  };
}

export const _decorator = { ccclass, property };

export const Layers = {
  Enum: {
    UI_2D: 1 << 25,
    DEFAULT: 1 << 30,
  },
};

/* ------------------------------------------------------------------ *
 * 数学 / 基础类型。
 * ------------------------------------------------------------------ */
export class Vec2 {
  x: number;
  y: number;
  constructor(x = 0, y = 0) {
    this.x = x;
    this.y = y;
  }
}

export class Vec3 {
  x: number;
  y: number;
  z: number;
  constructor(x = 0, y = 0, z = 0) {
    this.x = x;
    this.y = y;
    this.z = z;
  }
}

export class Color {
  r: number;
  g: number;
  b: number;
  a: number;
  constructor(r = 0, g = 0, b = 0, a = 255) {
    this.r = r;
    this.g = g;
    this.b = b;
    this.a = a;
  }
}

export class Rect {
  x: number;
  y: number;
  width: number;
  height: number;
  constructor(x = 0, y = 0, width = 0, height = 0) {
    this.x = x;
    this.y = y;
    this.width = width;
    this.height = height;
  }
}

export class Size {
  width: number;
  height: number;
  constructor(width = 0, height = 0) {
    this.width = width;
    this.height = height;
  }
}

/* ------------------------------------------------------------------ *
 * Node 与事件。
 * ------------------------------------------------------------------ */
interface Listener {
  cb: (...args: unknown[]) => void;
  target: unknown;
}

export class Node {
  static EventType = {
    TOUCH_START: "touch-start",
    TOUCH_MOVE: "touch-move",
    TOUCH_END: "touch-end",
    TOUCH_CANCEL: "touch-cancel",
  };

  name: string;
  active: boolean;
  layer: number;
  parent: Node | null;
  children: Node[];
  angle = 0;

  private _pos = new Vec3(0, 0, 0);
  private _scale = new Vec3(1, 1, 1);
  private readonly _components: Component[] = [];
  private readonly _listeners = new Map<string, Listener[]>();

  constructor(name = "") {
    this.name = name;
    this.active = true;
    this.layer = 0;
    this.parent = null;
    this.children = [];
  }

  addChild(child: Node): void {
    if (child === this) throw new Error(`cc.Node.addChild: 不能把节点加到自己下面`);
    if (child.parent === this) return;
    if (child.parent) {
      const idx = child.parent.children.indexOf(child);
      if (idx >= 0) child.parent.children.splice(idx, 1);
    }
    child.parent = this;
    this.children.push(child);
  }

  addComponent<T extends Component>(type: Constructor<T>): T {
    const comp = new type();
    comp.node = this;
    comp.__ctor = type;
    this._components.push(comp);
    registry.push(comp);
    comp.onLoad?.();
    return comp;
  }

  getComponent<T extends Component>(type: Constructor<T>): T | null {
    for (const comp of this._components) {
      if (comp.__ctor === type) return comp as T;
    }
    return null;
  }

  setPosition(x: number, y: number, z = 0): void {
    this._pos = new Vec3(x, y, z);
  }

  getPosition(): Vec3 {
    return this._pos;
  }

  setScale(x: number, y = x, z = x): void {
    this._scale = new Vec3(x, y, z);
  }

  getScale(): Vec3 {
    return this._scale;
  }

  setSiblingIndex(index: number): void {
    const parent = this.parent;
    if (!parent) return;
    const arr = parent.children;
    const i = arr.indexOf(this);
    if (i >= 0) arr.splice(i, 1);
    const clamped = Math.max(0, Math.min(index, arr.length));
    arr.splice(clamped, 0, this);
  }

  on(type: string, callback: (...args: unknown[]) => void, target?: unknown): void {
    let list = this._listeners.get(type);
    if (!list) {
      list = [];
      this._listeners.set(type, list);
    }
    list.push({ cb: callback, target });
  }

  off(type: string, callback?: (...args: unknown[]) => void, target?: unknown): void {
    const list = this._listeners.get(type);
    if (!list) return;
    if (!callback) {
      this._listeners.delete(type);
      return;
    }
    this._listeners.set(
      type,
      list.filter((l) => !(l.cb === callback && (target === undefined || l.target === target))),
    );
  }

  /** 派发事件（内部用）。驱动 click() 走这里。 */
  emit(type: string, ...args: unknown[]): void {
    const list = this._listeners.get(type);
    if (!list) return;
    for (const l of [...list]) {
      l.cb.apply(l.target ?? null, args);
    }
  }

  destroy(): void {
    this.active = false;
    if (this.parent) {
      const idx = this.parent.children.indexOf(this);
      if (idx >= 0) this.parent.children.splice(idx, 1);
      this.parent = null;
    }
    for (const comp of this._components) {
      comp.onDestroy?.();
      const ri = registry.indexOf(comp);
      if (ri >= 0) registry.splice(ri, 1);
    }
    this._components.length = 0;
  }
}

/* ------------------------------------------------------------------ *
 * Component 基类。onLoad/start/update/onDestroy 是可选声明，子类覆盖；
 * 这样 addComponent / tick / destroy 能直接调用而不用强转。
 * ------------------------------------------------------------------ */
export class Component {
  node!: Node;
  enabled = true;

  /** 内部：start 是否补发过。 */
  __started = false;
  /** 内部：挂载时登记的构造器，getComponent 用它做精确匹配。 */
  __ctor: Constructor<Component> | null = null;

  onLoad?(): void;
  start?(): void;
  update?(dt: number): void;
  onDestroy?(): void;

  private _scheduled: Array<{ timer: ReturnType<typeof setTimeout> }> = [];

  scheduleOnce(callback: () => void, delay = 0): void {
    const timer = setTimeout(() => {
      this._scheduled = this._scheduled.filter((s) => s.timer !== timer);
      callback();
    }, Math.max(0, delay * 1000));
    this._scheduled.push({ timer });
  }

  unscheduleAllCallbacks(): void {
    for (const s of this._scheduled) clearTimeout(s.timer);
    this._scheduled.length = 0;
  }
}

/* ------------------------------------------------------------------ *
 * UI 组件。
 * ------------------------------------------------------------------ */
export class UITransform extends Component {
  width = 0;
  height = 0;
  anchorX = 0.5;
  anchorY = 0.5;

  setContentSize(width: number, height: number): void {
    this.width = width;
    this.height = height;
  }

  setAnchorPoint(x: number, y: number): void {
    this.anchorX = x;
    this.anchorY = y;
  }

  /** 世界坐标 -> 本节点本地（锚点相对）。headless 下无渲染，只做近似换算。 */
  convertToNodeSpaceAR(worldPoint: Vec3, out?: Vec3): Vec3 {
    const r = out ?? new Vec3();
    let nx = 0;
    let ny = 0;
    for (let n: Node | null = this.node; n; n = n.parent) {
      const p = n.getPosition();
      nx += p.x;
      ny += p.y;
    }
    r.x = worldPoint.x - nx + (this.anchorX - 0.5) * this.width;
    r.y = worldPoint.y - ny + (this.anchorY - 0.5) * this.height;
    r.z = 0;
    return r;
  }
}

export class Widget extends Component {
  static AlignMode = { ONCE: 0, ON_WINDOW_RESIZE: 1, ALWAYS: 2 };
  isAlignTop = false;
  isAlignBottom = false;
  isAlignLeft = false;
  isAlignRight = false;
  top = 0;
  bottom = 0;
  left = 0;
  right = 0;
  alignMode = 0;

  updateAlignment(): void {
    // headless：不重算尺寸。contentSize() 会回退到 UITransform / 设计分辨率。
  }
}

export class Graphics extends Component {
  lineWidth = 0;
  fillColor = new Color();
  strokeColor = new Color();

  clear(): void {}
  circle(_cx: number, _cy: number, _r: number): void {}
  ellipse(_cx: number, _cy: number, _rx: number, _ry: number): void {}
  rect(_x: number, _y: number, _w: number, _h: number): void {}
  roundRect(_x: number, _y: number, _w: number, _h: number, _r: number): void {}
  fill(): void {}
  stroke(): void {}
  moveTo(_x: number, _y: number): void {}
  lineTo(_x: number, _y: number): void {}
  close(): void {}
}

export class Label extends Component {
  static HorizontalAlign = { LEFT: 0, CENTER: 1, RIGHT: 2 };
  static VerticalAlign = { TOP: 0, CENTER: 1, BOTTOM: 2 };
  static Overflow = { NONE: 0, CLAMP: 1, SHRINK: 2, RESIZE_HEIGHT: 3 };

  string = "";
  fontSize = 0;
  lineHeight = 0;
  color = new Color();
  useSystemFont = false;
  fontFamily = "";
  horizontalAlign = Label.HorizontalAlign.CENTER;
  verticalAlign = Label.VerticalAlign.CENTER;
  overflow = Label.Overflow.CLAMP;
  enableWrapText = false;
  isBold = false;
  enableOutline = false;
  outlineColor = new Color(0, 0, 0, 255);
  outlineWidth = 0;
}

export class Button extends Component {
  static Transition = { NONE: 0, COLOR: 1, SPRITE: 2, SCALE: 3 };
  static EventType = { CLICK: "click" };
  transition = 0;
  zoomScale = 1;
  target: Node | null = null;
  normalSprite: SpriteFrame | null = null;
  pressedSprite: SpriteFrame | null = null;
  hoverSprite: SpriteFrame | null = null;
  disabledSprite: SpriteFrame | null = null;
}

export class EditBox extends Component {
  static InputFlag = { PASSWORD: 1, DEFAULT: 0 };
  static InputMode = { ANY: 0, SINGLE_LINE: 1 };
  static EventType = { EDITING_RETURN: "editing-return", TEXT_CHANGED: "text-changed" };

  string = "";
  placeholder = "";
  maxLength = 0;
  inputFlag = 0;
  inputMode = 0;
  textLabel: Label | null = null;
  placeholderLabel: Label | null = null;
  backgroundImage: SpriteFrame | null = null;
}

export class EventTouch {
  target: Node | null = null;
  propagationStopped = false;
  propagationImmediateStopped = false;
  private readonly _x: number;
  private readonly _y: number;

  constructor(x = 0, y = 0, target: Node | null = null) {
    this._x = x;
    this._y = y;
    this.target = target;
  }

  getUILocation(out?: Vec2): Vec2 {
    const r = out ?? new Vec2();
    r.x = this._x;
    r.y = this._y;
    return r;
  }
}

/* ------------------------------------------------------------------ *
 * 纹理 / 精灵。
 * ------------------------------------------------------------------ */
export class ImageAsset {
  width = 0;
  height = 0;
}

export class Texture2D {
  static WrapMode = { REPEAT: 0, MIRRORED_REPEAT: 1, CLAMP_TO_EDGE: 2, CLAMP_TO_BORDER: 3 };
  width = 0;
  height = 0;
  image: ImageAsset | null = null;

  setWrapMode(_wrapS: number, _wrapT: number): void {}
}

/**
 * 和引擎一样：只赋 texture 时 rect/originalSize 是整张图；reset 里给了 rect/originalSize 才覆盖。
 * 驱动据此检查实体帧的 originalSize 是单格大小，而不是整张行走表（那样 RAW 模式会画得巨大）。
 */
export class SpriteFrame {
  rect = new Rect();
  originalSize = new Size();
  borders = { top: 0, bottom: 0, left: 0, right: 0 };
  private tex: Texture2D | null = null;

  get texture(): Texture2D | null {
    return this.tex;
  }

  set texture(value: Texture2D | null) {
    this.tex = value;
    if (value) {
      this.rect = new Rect(0, 0, value.width, value.height);
      this.originalSize = new Size(value.width, value.height);
    }
  }

  reset(
    info?: {
      texture?: Texture2D;
      rect?: Rect;
      originalSize?: Size;
      borderTop?: number;
      borderBottom?: number;
      borderLeft?: number;
      borderRight?: number;
    },
    _clearData = false,
  ): void {
    if (!info) return;
    if (info.texture) this.texture = info.texture;
    if (info.originalSize) this.originalSize = new Size(info.originalSize.width, info.originalSize.height);
    if (info.rect) this.rect = new Rect(info.rect.x, info.rect.y, info.rect.width, info.rect.height);
    if (info.borderTop !== undefined) this.borders.top = info.borderTop;
    if (info.borderBottom !== undefined) this.borders.bottom = info.borderBottom;
    if (info.borderLeft !== undefined) this.borders.left = info.borderLeft;
    if (info.borderRight !== undefined) this.borders.right = info.borderRight;
  }
}

export class Sprite extends Component {
  static Type = { NONE: 0, SIMPLE: 1, SLICED: 2, TILED: 3, FILLED: 4, MESH: 5 };
  static SizeMode = { TRIMMED: 0, RAW: 1, CUSTOM: 2 };

  spriteFrame: SpriteFrame | null = null;
  type = 0;
  sizeMode = 0;
  color = new Color(255, 255, 255, 255);
}

/* ------------------------------------------------------------------ *
 * 资源加载：按编辑器构建出来的 resources 资源包同样的规矩查表。
 *
 * 编辑器把 assets/resources 下每张 png 登记成：
 *   主资源  art/warrior           -> ImageAsset
 *   子资源  art/warrior/texture   -> Texture2D
 *   子资源  art/warrior/spriteFrame -> SpriteFrame
 * 引擎 Config.getInfoWithPath 要求「路径完全相同 + 类型匹配」，这里照做。
 * 这样游戏脚本写错路径（比如拿 Texture2D 去查 art/warrior）在 headless 下也会失败，
 * 而不是悄悄通过。表是从 .meta 文件读出来的，和编辑器看到的是同一份。
 * ------------------------------------------------------------------ */
const RESOURCES_DIR = join(import.meta.dir, "..", "..", "cocos", "assets", "resources");

interface BundleEntry {
  ctor: Constructor<unknown>;
  /** 对应的 png 文件，Texture2D/ImageAsset 读它的尺寸。 */
  file: string;
}

interface ImageMeta {
  importer?: string;
  subMetas?: Record<string, { importer?: string; name?: string }>;
}

/** resources.meta 必须标成资源包，否则编辑器不会打 resources 这个包，运行时 resources 不存在。 */
function resourcesIsBundle(): boolean {
  const meta = JSON.parse(readFileSync(`${RESOURCES_DIR}.meta`, "utf8")) as { userData?: { isBundle?: boolean } };
  return meta.userData?.isBundle === true;
}

function indexBundle(): Map<string, BundleEntry[]> {
  const out = new Map<string, BundleEntry[]>();
  const add = (path: string, entry: BundleEntry): void => {
    const list = out.get(path) ?? [];
    list.push(entry);
    out.set(path, list);
  };
  const walk = (dir: string): void => {
    for (const name of readdirSync(dir)) {
      const full = join(dir, name);
      if (statSync(full).isDirectory()) {
        walk(full);
        continue;
      }
      if (!name.endsWith(".png.meta")) continue;
      const meta = JSON.parse(readFileSync(full, "utf8")) as ImageMeta;
      if (meta.importer !== "image") continue;
      const png = full.slice(0, -".meta".length);
      const main = relative(RESOURCES_DIR, png).split(sep).join("/").replace(/\.png$/, "");
      add(main, { ctor: ImageAsset, file: png });
      for (const sub of Object.values(meta.subMetas ?? {})) {
        if (!sub.name) continue;
        if (sub.importer === "texture") add(`${main}/${sub.name}`, { ctor: Texture2D, file: png });
        else if (sub.importer === "sprite-frame") add(`${main}/${sub.name}`, { ctor: SpriteFrame, file: png });
      }
    }
  };
  walk(RESOURCES_DIR);
  return out;
}

const bundleIsMarked = resourcesIsBundle();
const bundle = indexBundle();

/** 驱动用：每次 resources.load 的路径和结果，跑完可以断言没有失败。 */
export const resourceLog: Array<{ path: string; ok: boolean; error?: string }> = [];

function pngSize(file: string): { width: number; height: number } {
  const head = readFileSync(file).subarray(0, 24);
  return { width: head.readUInt32BE(16), height: head.readUInt32BE(20) };
}

export const resources = {
  load<T>(
    path: string,
    type: Constructor<T>,
    onComplete: (err: Error | null, asset: T | null) => void,
  ): void {
    queueMicrotask(() => {
      if (!bundleIsMarked) {
        const error = "assets/resources.meta 没有 isBundle: true，编辑器不会打出 resources 包";
        resourceLog.push({ path, ok: false, error });
        onComplete(new Error(error), null);
        return;
      }
      const hit = (bundle.get(path) ?? []).find(
        (e) => e.ctor === (type as unknown) || (e.ctor.prototype as object) instanceof (type as unknown as Function),
      );
      if (!hit) {
        // 和引擎同一句报错。
        const error = `Bundle resources doesn't contain ${path}`;
        resourceLog.push({ path, ok: false, error });
        onComplete(new Error(error), null);
        return;
      }
      resourceLog.push({ path, ok: true });
      const size = pngSize(hit.file);
      if (hit.ctor === Texture2D) {
        const tex = new Texture2D();
        tex.width = size.width;
        tex.height = size.height;
        onComplete(null, tex as unknown as T);
        return;
      }
      throw new Error(`shim 只实现了 Texture2D 的加载，游戏要了 ${path} 的其它类型`);
    });
  },
};

export const assetManager = {
  loadRemote<T>(
    url: string,
    _options: { ext?: string } | null,
    onComplete: (err: Error | null, asset: T | null) => void,
  ): void {
    queueMicrotask(() =>
      onComplete(new Error(`cc.assetManager.loadRemote 不支持网络取图（headless）：${url}`), null),
    );
  },
};
