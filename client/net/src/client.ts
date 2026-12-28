import { decode, encode, type DecodedFrame } from "./codec.js";
import { Cmd } from "./proto.js";

export const DEFAULT_HEARTBEAT_MS = 15_000;

const WS_OPEN = 1;

/** Minimal WebSocket surface. Browsers and Node's global WebSocket both match. */
export interface MirWebSocket {
  binaryType: string;
  readyState: number;
  send(data: Uint8Array | ArrayBuffer): void;
  close(): void;
  onopen: ((ev: unknown) => void) | null;
  onclose: ((ev: unknown) => void) | null;
  onerror: ((ev: unknown) => void) | null;
  onmessage: ((ev: { data: unknown }) => void) | null;
}

export interface MirWebSocketConstructor {
  new (url: string): MirWebSocket;
}

export type FrameHandler = (frame: DecodedFrame) => void;

export interface MirClientOptions {
  /** Heartbeat interval. Default 15000. Set 0 to disable. */
  heartbeatIntervalMs?: number;
  /** Reconnect after the socket drops. Default true. */
  reconnect?: boolean;
  /** First reconnect delay. Doubles each attempt. Default 1000. */
  baseReconnectDelayMs?: number;
  /** Cap for the reconnect delay. Default 30000. */
  maxReconnectDelayMs?: number;
  /** Override the WebSocket implementation (tests, or the `ws` package). */
  webSocket?: MirWebSocketConstructor;
}

/**
 * Game client socket: binary frames, 15s heartbeat, exponential reconnect.
 * Does not depend on any game engine (Godot / former Cocos).
 */
export class MirClient {
  private readonly opts: MirClientOptions;
  private ws: MirWebSocket | null = null;
  private url = "";
  private seq = 1;
  private generation = 0;
  private manualClose = false;
  private reconnectAttempt = 0;
  private heartbeatTimer: ReturnType<typeof setInterval> | null = null;
  private reconnectTimer: ReturnType<typeof setTimeout> | null = null;
  private readonly handlers = new Map<number, Set<FrameHandler>>();

  constructor(opts: MirClientOptions = {}) {
    this.opts = opts;
  }

  /** Current socket is open. */
  get connected(): boolean {
    return this.ws !== null && this.ws.readyState === WS_OPEN;
  }

  /**
   * Open `url`. Resolves on the first open, rejects if that attempt fails.
   * Later drops reconnect with exponential backoff unless `close()` was called
   * or `reconnect` is false.
   */
  connect(url: string): Promise<void> {
    this.url = url;
    this.manualClose = false;
    this.clearReconnect();
    this.stopHeartbeat();
    return this.open();
  }

  /** Stop heartbeat and reconnect, then close the socket. */
  close(): void {
    this.manualClose = true;
    this.clearReconnect();
    this.stopHeartbeat();
    this.generation += 1;
    const ws = this.ws;
    this.ws = null;
    ws?.close();
  }

  /** Subscribe to one cmd. The return value unsubscribes. */
  onMessage(cmd: number, handler: FrameHandler): () => void {
    let set = this.handlers.get(cmd);
    if (!set) {
      set = new Set();
      this.handlers.set(cmd, set);
    }
    set.add(handler);
    return () => {
      set.delete(handler);
    };
  }

  /**
   * Send one frame. `seq` increments per send and is returned.
   * Heartbeat uses the same path.
   */
  send(cmd: number, payload: unknown): number {
    if (!this.connected || this.ws === null) {
      throw new Error("not connected");
    }
    const seq = this.seq;
    this.seq = seq >= 0xffffffff ? 1 : seq + 1;
    this.ws.send(encode(cmd, seq, payload));
    return seq;
  }

  private open(): Promise<void> {
    const WS = this.socketCtor();
    const gen = ++this.generation;
    const previous = this.ws;
    this.ws = null;
    previous?.close();

    return new Promise((resolve, reject) => {
      let ws: MirWebSocket;
      try {
        ws = new WS(this.url);
      } catch (err) {
        reject(err instanceof Error ? err : new Error("websocket construct failed"));
        return;
      }
      if (gen !== this.generation) {
        ws.close();
        reject(new Error("connect superseded"));
        return;
      }
      this.ws = ws;
      ws.binaryType = "arraybuffer";
      let settled = false;
      const fail = (message: string) => {
        if (settled || gen !== this.generation) {
          return;
        }
        settled = true;
        reject(new Error(message));
      };

      ws.onopen = () => {
        if (gen !== this.generation || settled) {
          return;
        }
        settled = true;
        this.reconnectAttempt = 0;
        this.startHeartbeat();
        resolve();
      };
      ws.onmessage = (ev) => {
        if (gen !== this.generation) {
          return;
        }
        this.onSocketMessage(ev.data);
      };
      ws.onerror = () => {
        fail("websocket error");
      };
      ws.onclose = () => {
        if (gen !== this.generation) {
          return;
        }
        this.stopHeartbeat();
        if (this.ws === ws) {
          this.ws = null;
        }
        fail("websocket closed");
        if (!this.manualClose) {
          this.scheduleReconnect();
        }
      };
    });
  }

  private onSocketMessage(data: unknown): void {
    const bytes = toBytes(data);
    if (!bytes) {
      return;
    }
    let frame: DecodedFrame;
    try {
      frame = decode(bytes);
    } catch {
      return;
    }
    const set = this.handlers.get(frame.cmd);
    if (!set) {
      return;
    }
    for (const handler of [...set]) {
      handler(frame);
    }
  }

  private startHeartbeat(): void {
    this.stopHeartbeat();
    const interval = this.opts.heartbeatIntervalMs ?? DEFAULT_HEARTBEAT_MS;
    if (interval <= 0) {
      return;
    }
    this.heartbeatTimer = setInterval(() => {
      if (!this.connected) {
        return;
      }
      try {
        this.send(Cmd.Heartbeat, {});
      } catch {
        // Socket is closing; onclose schedules reconnect.
      }
    }, interval);
  }

  private stopHeartbeat(): void {
    if (this.heartbeatTimer !== null) {
      clearInterval(this.heartbeatTimer);
      this.heartbeatTimer = null;
    }
  }

  private scheduleReconnect(): void {
    if (this.manualClose || this.opts.reconnect === false) {
      return;
    }
    if (this.reconnectTimer !== null) {
      return;
    }
    const base = this.opts.baseReconnectDelayMs ?? 1000;
    const max = this.opts.maxReconnectDelayMs ?? 30_000;
    const exp = Math.min(this.reconnectAttempt, 16);
    const delay = Math.min(max, base * 2 ** exp);
    this.reconnectAttempt += 1;
    this.reconnectTimer = setTimeout(() => {
      this.reconnectTimer = null;
      if (this.manualClose) {
        return;
      }
      this.open().catch(() => {
        // onclose schedules the next attempt.
      });
    }, delay);
  }

  private clearReconnect(): void {
    if (this.reconnectTimer !== null) {
      clearTimeout(this.reconnectTimer);
      this.reconnectTimer = null;
    }
  }

  private socketCtor(): MirWebSocketConstructor {
    if (this.opts.webSocket) {
      return this.opts.webSocket;
    }
    const ctor = (globalThis as { WebSocket?: MirWebSocketConstructor }).WebSocket;
    if (!ctor) {
      throw new Error("WebSocket is not available");
    }
    return ctor;
  }
}

function toBytes(data: unknown): Uint8Array | null {
  if (data instanceof Uint8Array) {
    return data;
  }
  if (data instanceof ArrayBuffer) {
    return new Uint8Array(data);
  }
  if (ArrayBuffer.isView(data)) {
    return new Uint8Array(data.buffer, data.byteOffset, data.byteLength);
  }
  return null;
}
