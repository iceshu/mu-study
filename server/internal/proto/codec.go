package proto

import (
	"encoding/binary"
	"encoding/json"
	"errors"
)

const (
	// LenFieldBytes is the leading big-endian uint32.
	LenFieldBytes = 4
	// CmdBytes is the big-endian uint16 command.
	CmdBytes = 2
	// SeqBytes is the big-endian uint32 sequence.
	SeqBytes = 4
	// MetaBytes is cmd+seq, which is the minimum value of the len field.
	MetaBytes = CmdBytes + SeqBytes
	// PrefixBytes is len+cmd+seq.
	PrefixBytes = LenFieldBytes + MetaBytes
	// MaxFrameSize is the maximum accepted WebSocket binary message (1 MiB).
	MaxFrameSize = 1 << 20
)

var (
	// ErrBadFrame means the buffer is not a valid frame.
	ErrBadFrame = errors.New("bad frame")
	// ErrFrameTooLarge means the frame exceeds MaxFrameSize.
	ErrFrameTooLarge = errors.New("frame exceeds 1MB limit")
)

// Frame is one decoded binary message.
// Payload is a copy of the JSON bytes; it does not alias the input buffer.
type Frame struct {
	Cmd     uint16
	Seq     uint32
	Payload []byte
}

// Codec encodes a payload value into a frame and decodes a frame.
// JSON parsing of Payload is left to the caller.
type Codec interface {
	Encode(cmd uint16, seq uint32, payload any) ([]byte, error)
	Decode(buf []byte) (Frame, error)
}

// JSONCodec marshals payload with encoding/json (camelCase via struct tags).
type JSONCodec struct{}

// Encode implements Codec.
func (JSONCodec) Encode(cmd uint16, seq uint32, payload any) ([]byte, error) {
	body, err := marshalPayload(payload)
	if err != nil {
		return nil, err
	}
	return Encode(cmd, seq, body)
}

// Decode implements Codec.
func (JSONCodec) Decode(buf []byte) (Frame, error) {
	return Decode(buf)
}

func marshalPayload(payload any) ([]byte, error) {
	switch p := payload.(type) {
	case nil:
		return []byte("{}"), nil
	case []byte:
		if p == nil {
			return []byte("{}"), nil
		}
		return p, nil
	case json.RawMessage:
		if p == nil {
			return []byte("{}"), nil
		}
		return append([]byte(nil), p...), nil
	default:
		return json.Marshal(payload)
	}
}

// Encode builds one big-endian frame: [len u32][cmd u16][seq u32][payload].
// len counts cmd+seq+payload and does not include itself.
func Encode(cmd uint16, seq uint32, payload []byte) ([]byte, error) {
	if payload == nil {
		payload = []byte{}
	}
	if len(payload) > MaxFrameSize-PrefixBytes {
		return nil, ErrFrameTooLarge
	}
	n := MetaBytes + len(payload)
	buf := make([]byte, LenFieldBytes+n)
	binary.BigEndian.PutUint32(buf[:4], uint32(n))
	binary.BigEndian.PutUint16(buf[4:6], cmd)
	binary.BigEndian.PutUint32(buf[6:10], seq)
	copy(buf[10:], payload)
	return buf, nil
}

// Decode parses one frame. The buffer must contain exactly one frame.
func Decode(buf []byte) (Frame, error) {
	if len(buf) < LenFieldBytes {
		return Frame{}, ErrBadFrame
	}
	if len(buf) > MaxFrameSize {
		return Frame{}, ErrFrameTooLarge
	}
	n := binary.BigEndian.Uint32(buf[:4])
	if n < MetaBytes {
		return Frame{}, ErrBadFrame
	}
	total := int(n) + LenFieldBytes
	if total > MaxFrameSize {
		return Frame{}, ErrFrameTooLarge
	}
	if total != len(buf) {
		return Frame{}, ErrBadFrame
	}
	payload := make([]byte, len(buf)-PrefixBytes)
	copy(payload, buf[PrefixBytes:])
	return Frame{
		Cmd:     binary.BigEndian.Uint16(buf[4:6]),
		Seq:     binary.BigEndian.Uint32(buf[6:10]),
		Payload: payload,
	}, nil
}
