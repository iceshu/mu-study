/** Whole binary message limit, matching the Go server (1 MiB). */
export const MAX_FRAME_SIZE = 1024 * 1024;

export interface DecodedFrame {
  cmd: number;
  seq: number;
  payload: unknown;
}

const textEncoder = new TextEncoder();
const textDecoder = new TextDecoder();

/**
 * Encode one big-endian frame: [len u32][cmd u16][seq u32][payload JSON].
 * `len` is cmd+seq+payload and does not include itself.
 * JSON key order follows the object's insertion order.
 */
export function encode(cmd: number, seq: number, payloadObj: unknown): Uint8Array {
  if (!Number.isInteger(cmd) || cmd < 0 || cmd > 0xffff) {
    throw new Error("cmd out of range");
  }
  if (!Number.isInteger(seq) || seq < 0 || seq > 0xffffffff) {
    throw new Error("seq out of range");
  }
  const json = JSON.stringify(payloadObj ?? {});
  if (json === undefined) {
    throw new Error("payload is not JSON-serializable");
  }
  const payload = textEncoder.encode(json);
  const len = 6 + payload.byteLength;
  const total = 4 + len;
  if (total > MAX_FRAME_SIZE) {
    throw new Error("frame too large");
  }
  const buf = new Uint8Array(total);
  const view = new DataView(buf.buffer);
  view.setUint32(0, len, false);
  view.setUint16(4, cmd, false);
  view.setUint32(6, seq, false);
  buf.set(payload, 10);
  return buf;
}

/** Decode one frame. Throws if the buffer is not exactly one valid frame. */
export function decode(buf: Uint8Array): DecodedFrame {
  if (buf.byteLength < 4) {
    throw new Error("frame too short");
  }
  if (buf.byteLength > MAX_FRAME_SIZE) {
    throw new Error("frame too large");
  }
  const view = new DataView(buf.buffer, buf.byteOffset, buf.byteLength);
  const len = view.getUint32(0, false);
  if (len < 6) {
    throw new Error("bad frame length");
  }
  if (len + 4 !== buf.byteLength) {
    throw new Error("frame length mismatch");
  }
  const cmd = view.getUint16(4, false);
  const seq = view.getUint32(6, false);
  const payloadBytes = buf.subarray(10);
  let payload: unknown = {};
  if (payloadBytes.byteLength > 0) {
    payload = JSON.parse(textDecoder.decode(payloadBytes)) as unknown;
  }
  return { cmd, seq, payload };
}
