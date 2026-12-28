package proto

import (
	"encoding/hex"
	"encoding/json"
	"errors"
	"testing"
)

// goldenRegisterHex is the interop vector consumed by the TypeScript codec test.
// cmd=1001 seq=7 payload={"username":"hero","password":"secret1"}
const goldenRegisterHex = "0000002e03e9000000077b22757365726e616d65223a226865726f222c2270617373776f7264223a2273656372657431227d"

func TestEncodeDecodeRoundTrip(t *testing.T) {
	cases := []struct {
		name    string
		cmd     uint16
		seq     uint32
		payload string
	}{
		{name: "heartbeat", cmd: CmdHeartbeat, seq: 1, payload: "{}"},
		{name: "register", cmd: CmdC2SRegister, seq: 7, payload: `{"username":"hero","password":"secret1"}`},
		{name: "unicode", cmd: 9, seq: 99, payload: `{"msg":"传奇"}`},
		{name: "empty", cmd: CmdHeartbeat, seq: 0, payload: ""},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			frame, err := Encode(tc.cmd, tc.seq, []byte(tc.payload))
			if err != nil {
				t.Fatal(err)
			}
			got, err := Decode(frame)
			if err != nil {
				t.Fatal(err)
			}
			if got.Cmd != tc.cmd || got.Seq != tc.seq || string(got.Payload) != tc.payload {
				t.Fatalf("got cmd=%d seq=%d payload=%q", got.Cmd, got.Seq, got.Payload)
			}
		})
	}
}

func TestGoldenInteropVector(t *testing.T) {
	raw, err := json.Marshal(RegisterReq{Username: "hero", Password: "secret1"})
	if err != nil {
		t.Fatal(err)
	}
	if string(raw) != `{"username":"hero","password":"secret1"}` {
		t.Fatalf("json = %s", raw)
	}
	frame, err := Encode(CmdC2SRegister, 7, raw)
	if err != nil {
		t.Fatal(err)
	}
	got := hex.EncodeToString(frame)
	if got != goldenRegisterHex {
		t.Fatalf("golden mismatch\n got %s\nwant %s", got, goldenRegisterHex)
	}
	decoded, err := Decode(frame)
	if err != nil {
		t.Fatal(err)
	}
	if decoded.Cmd != CmdC2SRegister || decoded.Seq != 7 || string(decoded.Payload) != string(raw) {
		t.Fatalf("decoded = %+v", decoded)
	}

	hb, err := Encode(CmdHeartbeat, 1, []byte("{}"))
	if err != nil {
		t.Fatal(err)
	}
	if hex.EncodeToString(hb) != "000000080000000000017b7d" {
		t.Fatalf("heartbeat hex %s", hex.EncodeToString(hb))
	}
}

func TestJSONCodecRoundTrip(t *testing.T) {
	codec := JSONCodec{}
	in := RegisterResult{OK: true, Msg: "ok", AccountID: 42}
	buf, err := codec.Encode(CmdS2CRegisterResult, 3, in)
	if err != nil {
		t.Fatal(err)
	}
	frame, err := codec.Decode(buf)
	if err != nil {
		t.Fatal(err)
	}
	if frame.Cmd != CmdS2CRegisterResult || frame.Seq != 3 {
		t.Fatalf("frame cmd=%d seq=%d", frame.Cmd, frame.Seq)
	}
	var out RegisterResult
	if err := json.Unmarshal(frame.Payload, &out); err != nil {
		t.Fatal(err)
	}
	if out != in {
		t.Fatalf("out = %+v", out)
	}
}

func TestDecodeRejectsBadFrames(t *testing.T) {
	if _, err := Decode(nil); !errors.Is(err, ErrBadFrame) {
		t.Fatalf("nil: %v", err)
	}
	if _, err := Decode([]byte{0, 0, 0, 1}); !errors.Is(err, ErrBadFrame) {
		t.Fatalf("short len: %v", err)
	}
	// len says 8 (total 12 bytes) but the buffer is one byte short.
	bad := []byte{0, 0, 0, 8, 0, 0, 0, 0, 0, 1, '{'}
	if _, err := Decode(bad); !errors.Is(err, ErrBadFrame) {
		t.Fatalf("mismatch: %v", err)
	}
	// len field claims a frame bigger than 1 MiB while the buffer itself is short.
	huge := []byte{0x00, 0x20, 0x00, 0x00, 0, 0, 0, 0, 0, 1}
	if _, err := Decode(huge); !errors.Is(err, ErrFrameTooLarge) {
		t.Fatalf("huge: %v", err)
	}
	payload := make([]byte, MaxFrameSize)
	if _, err := Encode(1, 1, payload); !errors.Is(err, ErrFrameTooLarge) {
		t.Fatalf("encode huge: %v", err)
	}
}
