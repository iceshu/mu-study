// Package net is the WebSocket front door: one connection, one session, and
// length-prefixed frames. Register, login, heartbeat, and ping stay here. World
// commands are attached with Handle so this package does not import game.
package net

import (
	"context"
	"encoding/json"
	"errors"
	"log/slog"
	stdnet "net"
	"net/http"
	"strconv"
	"sync"
	"sync/atomic"
	"time"

	"nhooyr.io/websocket"

	"mirserver/internal/account"
	"mirserver/internal/conf"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

const (
	msgBadPayload  = "bad payload"
	msgServerError = "server error"
	msgUnknownCmd  = "unknown cmd"

	writeTimeout  = 10 * time.Second
	sendQueueSize = 32
)

var errSessionClosed = errors.New("session closed")

var nextSessionID atomic.Uint64

// Server accepts WebSocket sessions and dispatches frames.
type Server struct {
	cfg      conf.Config
	log      *slog.Logger
	codec    proto.JSONCodec
	accounts *account.Service

	mu       sync.Mutex
	sessions map[uint64]*Session
	handlers map[uint16]func(*Session, proto.Frame)
	onClose  []func(*Session)
	httpSrv  *http.Server
	mounts   map[string]http.Handler
	err      error
}

// Session is one client connection. Send is safe from multiple goroutines.
type Session struct {
	id     uint64
	remote string
	conn   *websocket.Conn
	send   chan []byte
	done   chan struct{}
	once   sync.Once
	server *Server
}

// New builds a server. st must be non-nil. Passwords are never logged.
func New(cfg conf.Config, st store.AccountStore, log *slog.Logger) *Server {
	if log == nil {
		log = slog.Default()
	}
	cfg.Normalize()
	return &Server{
		cfg:      cfg,
		log:      log,
		accounts: account.NewService(st),
		sessions: make(map[uint64]*Session),
		handlers: make(map[uint16]func(*Session, proto.Frame)),
	}
}

// Accounts is the login service owned by this server. World code uses it to
// resolve EnterGame tokens against the same in-memory map as 1003/1004.
func (s *Server) Accounts() *account.Service {
	return s.accounts
}

// Handle registers a command handler. Built-in heartbeat, register, login, and
// ping commands are not replaced. h is called on the session read goroutine.
func (s *Server) Handle(cmd uint16, h func(*Session, proto.Frame)) {
	if s == nil || h == nil {
		return
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	if s.handlers == nil {
		s.handlers = make(map[uint16]func(*Session, proto.Frame))
	}
	s.handlers[cmd] = h
}

// OnSessionClose registers fn, called once when the session is closed.
// fn must not block the connection; queue the work elsewhere.
func (s *Server) OnSessionClose(fn func(*Session)) {
	if s == nil || fn == nil {
		return
	}
	s.mu.Lock()
	s.onClose = append(s.onClose, fn)
	s.mu.Unlock()
}

// ListenAndServe binds cfg.Listen and blocks until Shutdown or a fatal error.
func (s *Server) ListenAndServe() error {
	ln, err := stdnet.Listen("tcp", s.cfg.Listen)
	if err != nil {
		return err
	}
	return s.serve(ln)
}

// Start listens on 127.0.0.1:0 regardless of cfg.Listen and returns host:port.
// It is meant for tests.
func (s *Server) Start() (string, error) {
	ln, err := stdnet.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		return "", err
	}
	errCh := make(chan error, 1)
	go func() {
		errCh <- s.serve(ln)
	}()
	select {
	case err := <-errCh:
		return "", err
	case <-time.After(50 * time.Millisecond):
		return ln.Addr().String(), nil
	}
}

func (s *Server) serve(ln stdnet.Listener) error {
	s.mu.Lock()
	if s.httpSrv != nil {
		s.mu.Unlock()
		_ = ln.Close()
		return errors.New("server already started")
	}
	s.httpSrv = &http.Server{
		Handler:           s.routes(),
		ReadHeaderTimeout: 5 * time.Second,
	}
	s.mu.Unlock()

	s.log.Info("listening", "addr", ln.Addr().String(), "ws", s.cfg.WSPath)
	err := s.httpSrv.Serve(ln)
	if errors.Is(err, http.ErrServerClosed) {
		err = nil
	}
	s.mu.Lock()
	s.err = err
	s.mu.Unlock()
	return err
}

// Shutdown closes sessions, then the HTTP server.
func (s *Server) Shutdown(ctx context.Context) error {
	s.mu.Lock()
	sessions := make([]*Session, 0, len(s.sessions))
	for _, sess := range s.sessions {
		sessions = append(sessions, sess)
	}
	httpSrv := s.httpSrv
	s.mu.Unlock()

	for _, sess := range sessions {
		sess.Close()
	}
	if httpSrv == nil {
		return nil
	}
	return httpSrv.Shutdown(ctx)
}

func (s *Server) routes() http.Handler {
	mux := http.NewServeMux()
	for pattern, handler := range s.mounts {
		mux.Handle(pattern, handler)
	}
	mux.HandleFunc("/healthz", s.handleHealth)
	mux.HandleFunc(s.cfg.WSPath, s.handleWS)
	return mux
}

func (s *Server) handleHealth(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodGet && r.Method != http.MethodHead {
		w.Header().Set("Allow", "GET, HEAD")
		http.Error(w, "method not allowed", http.StatusMethodNotAllowed)
		return
	}
	w.Header().Set("Content-Type", "text/plain; charset=utf-8")
	w.WriteHeader(http.StatusOK)
	if r.Method == http.MethodGet {
		_, _ = w.Write([]byte("ok"))
	}
}

func (s *Server) handleWS(w http.ResponseWriter, r *http.Request) {
	conn, err := websocket.Accept(w, r, &websocket.AcceptOptions{
		InsecureSkipVerify: true,
	})
	if err != nil {
		s.log.Warn("websocket accept", "err", err, "remote", r.RemoteAddr)
		return
	}
	sess := newSession(s, conn, r.RemoteAddr)
	s.track(sess)
	defer s.untrack(sess)
	defer sess.Close()

	s.log.Info("session open", "session", sess.id, "remote", sess.remote)
	defer s.log.Info("session closed", "session", sess.id, "remote", sess.remote)

	go sess.writeLoop(s.log)
	timeout := time.Duration(s.cfg.HeartbeatTimeoutSec) * time.Second
	for {
		readCtx, cancel := context.WithTimeout(r.Context(), timeout)
		typ, data, err := conn.Read(readCtx)
		cancel()
		if err != nil {
			return
		}
		if typ != websocket.MessageBinary {
			return
		}
		frame, err := proto.Decode(data)
		if err != nil {
			s.log.Warn("bad frame", "session", sess.id, "remote", sess.remote, "err", err)
			return
		}
		s.dispatch(sess, frame)
	}
}

func (s *Server) dispatch(sess *Session, f proto.Frame) {
	switch f.Cmd {
	case proto.CmdHeartbeat:
		s.reply(sess, proto.CmdHeartbeat, f.Seq, struct{}{})
	case proto.CmdC2SRegister:
		s.handleRegister(sess, f)
	case proto.CmdC2SLogin:
		s.handleLogin(sess, f)
	case proto.CmdC2SPing:
		s.handlePing(sess, f)
	default:
		if h := s.handler(f.Cmd); h != nil {
			h(sess, f)
			return
		}
		s.log.Warn("unknown cmd", "session", sess.id, "cmd", f.Cmd, "remote", sess.remote)
		s.reply(sess, f.Cmd|proto.CmdErrorFlag, f.Seq, proto.ErrorResult{OK: false, Msg: msgUnknownCmd})
	}
}

func (s *Server) handler(cmd uint16) func(*Session, proto.Frame) {
	s.mu.Lock()
	defer s.mu.Unlock()
	return s.handlers[cmd]
}

// handlePing echoes the payload unchanged. No world, no login: a live session is enough.
func (s *Server) handlePing(sess *Session, f proto.Frame) {
	s.reply(sess, proto.CmdS2CPong, f.Seq, json.RawMessage(f.Payload))
}

func (s *Server) handleRegister(sess *Session, f proto.Frame) {
	var req proto.RegisterReq
	if err := json.Unmarshal(f.Payload, &req); err != nil {
		s.reply(sess, proto.CmdS2CRegisterResult, f.Seq, proto.RegisterResult{OK: false, Msg: msgBadPayload})
		return
	}
	var res account.Result
	var err error
	if req.EmptyRoster {
		res, err = s.accounts.RegisterEmpty(context.Background(), req.Username, req.Password)
	} else {
		res, err = s.accounts.Register(context.Background(), req.Username, req.Password, req.ClassID)
	}
	if err != nil {
		s.log.Error("register", "session", sess.id, "err", err)
		s.reply(sess, proto.CmdS2CRegisterResult, f.Seq, proto.RegisterResult{OK: false, Msg: msgServerError})
		return
	}
	s.reply(sess, proto.CmdS2CRegisterResult, f.Seq, proto.RegisterResult{OK: res.OK, Msg: res.Msg, AccountID: res.AccountID})
}

func (s *Server) handleLogin(sess *Session, f proto.Frame) {
	var req proto.LoginReq
	if err := json.Unmarshal(f.Payload, &req); err != nil {
		s.reply(sess, proto.CmdS2CLoginResult, f.Seq, proto.LoginResult{OK: false, Msg: msgBadPayload})
		return
	}
	res, err := s.accounts.Login(context.Background(), req.Username, req.Password)
	if err != nil {
		s.log.Error("login", "session", sess.id, "err", err)
		s.reply(sess, proto.CmdS2CLoginResult, f.Seq, proto.LoginResult{OK: false, Msg: msgServerError})
		return
	}
	s.reply(sess, proto.CmdS2CLoginResult, f.Seq, proto.LoginResult{OK: res.OK, Msg: res.Msg, AccountID: res.AccountID, Token: res.Token, Class: res.Class})
}

func (s *Server) reply(sess *Session, cmd uint16, seq uint32, payload any) {
	if err := sess.Send(cmd, seq, payload); err != nil && !errors.Is(err, errSessionClosed) {
		s.log.Error("encode reply", "session", sess.id, "cmd", cmd, "err", err)
	}
}

func (s *Server) track(sess *Session) {
	s.mu.Lock()
	s.sessions[sess.id] = sess
	s.mu.Unlock()
}

func (s *Server) untrack(sess *Session) {
	s.mu.Lock()
	delete(s.sessions, sess.id)
	s.mu.Unlock()
}

func (s *Server) notifyClose(sess *Session) {
	s.mu.Lock()
	fns := make([]func(*Session), len(s.onClose))
	copy(fns, s.onClose)
	s.mu.Unlock()
	for _, fn := range fns {
		fn(sess)
	}
}

func newSession(srv *Server, conn *websocket.Conn, remote string) *Session {
	return &Session{
		id:     nextSessionID.Add(1),
		remote: remote,
		conn:   conn,
		send:   make(chan []byte, sendQueueSize),
		done:   make(chan struct{}),
		server: srv,
	}
}

// ID is the stable session id string used to bind an entity.
func (sess *Session) ID() string {
	if sess == nil {
		return ""
	}
	return strconv.FormatUint(sess.id, 10)
}

// Send encodes payload as JSON and queues one frame.
// Server pushes use seq 0; replies should pass the request seq through.
func (sess *Session) Send(cmd uint16, seq uint32, payload any) error {
	if sess == nil || sess.server == nil {
		return errSessionClosed
	}
	buf, err := sess.server.codec.Encode(cmd, seq, payload)
	if err != nil {
		return err
	}
	return sess.enqueue(buf)
}

func (sess *Session) enqueue(b []byte) error {
	if len(b) == 0 {
		return errors.New("empty frame")
	}
	cp := make([]byte, len(b))
	copy(cp, b)
	select {
	case <-sess.done:
		return errSessionClosed
	case sess.send <- cp:
		return nil
	default:
		sess.Close()
		return errors.New("send queue full")
	}
}

// Close unblocks writers and drops the connection. It runs at most once.
// done is closed before callbacks so a callback Send cannot deadlock the queue.
func (sess *Session) Close() {
	if sess == nil {
		return
	}
	sess.once.Do(func() {
		if sess.done == nil {
			sess.done = make(chan struct{})
		}
		close(sess.done)
		if sess.conn != nil {
			_ = sess.conn.CloseNow()
		}
		if sess.server != nil {
			sess.server.notifyClose(sess)
		}
	})
}

func (sess *Session) writeLoop(log *slog.Logger) {
	for {
		select {
		case <-sess.done:
			return
		case payload := <-sess.send:
			ctx, cancel := context.WithTimeout(context.Background(), writeTimeout)
			err := sess.conn.Write(ctx, websocket.MessageBinary, payload)
			cancel()
			if err != nil {
				log.Info("write ended", "session", sess.id, "err", err)
				sess.Close()
				return
			}
		}
	}
}

// Mount attaches an HTTP handler before ListenAndServe, without coupling net to game.
func (s *Server) Mount(pattern string, handler http.Handler) {
	if s.mounts == nil {
		s.mounts = make(map[string]http.Handler)
	}
	s.mounts[pattern] = handler
}
