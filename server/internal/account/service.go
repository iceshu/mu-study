package account

import (
	"context"
	"crypto/rand"
	"encoding/hex"
	"errors"
	"regexp"
	"sync"
	"unicode/utf8"

	"golang.org/x/crypto/bcrypt"

	"mirserver/internal/store"
)

const (
	msgOK              = "ok"
	msgInvalidUsername = "invalid username"
	msgInvalidPassword = "invalid password"
	msgUserExists      = "username already exists"
	msgBadCredentials  = "invalid credentials"

	maxPasswordBytes = 72
	minPasswordChars = 6
)

var usernamePattern = regexp.MustCompile(`^[A-Za-z0-9_]{3,16}$`)

// Result is a register or login outcome. Token is set only after a successful login.
// The plaintext password is never part of Result and must not be logged.
type Result struct {
	OK        bool
	Msg       string
	AccountID int64
	Token     string
	Class     int
}

// issuedToken binds a login token to the account that produced it.
// The plaintext password is never stored here.
type issuedToken struct {
	accountID int64
	username  string
	classID   int
}

// Service registers and logs in accounts.
// Passwords are bcrypt-hashed before they reach the store.
// A successful login stores token → accountId in memory.
type Service struct {
	store      store.AccountStore
	cost       int
	mu         sync.Mutex
	tokens     map[string]issuedToken
	validClass func(int) bool
}

// NewService returns a service that hashes with bcrypt.DefaultCost.
func NewService(st store.AccountStore) *Service {
	return newService(st, bcrypt.DefaultCost)
}

func newService(st store.AccountStore, cost int) *Service {
	if cost <= 0 {
		cost = bcrypt.DefaultCost
	}
	return &Service{
		store:  st,
		cost:   cost,
		tokens: make(map[string]issuedToken),
	}
}

// Register validates the username and password, stores a bcrypt hash, and
// rejects duplicate usernames with ok=false.
func (s *Service) Register(ctx context.Context, username, password string, classID int) (Result, error) {
	return s.register(ctx, username, password, classID, false)
}

func (s *Service) RegisterEmpty(ctx context.Context, username, password string) (Result, error) {
	return s.register(ctx, username, password, 0, true)
}

func (s *Service) Confirm(token, password string) bool {
	id, name, ok := s.LookupToken(token)
	if !ok || !validPassword(password) {
		return false
	}
	a, err := s.store.GetByUsername(context.Background(), name)
	return err == nil && a.ID == id && bcrypt.CompareHashAndPassword([]byte(a.PasswordHash), []byte(password)) == nil
}

func (s *Service) register(ctx context.Context, username, password string, classID int, empty bool) (Result, error) {
	if !usernamePattern.MatchString(username) {
		return Result{OK: false, Msg: msgInvalidUsername}, nil
	}
	if !validPassword(password) {
		return Result{OK: false, Msg: msgInvalidPassword}, nil
	}
	if _, err := s.store.GetByUsername(ctx, username); err == nil {
		return Result{OK: false, Msg: msgUserExists}, nil
	} else if !errors.Is(err, store.ErrNotFound) {
		return Result{}, err
	}

	hash, err := bcrypt.GenerateFromPassword([]byte(password), s.cost)
	if err != nil {
		return Result{}, err
	}
	if !empty {
		classID = s.normalizeClass(classID)
	}
	acc, err := s.store.Create(ctx, username, string(hash), classID)
	if errors.Is(err, store.ErrExists) {
		return Result{OK: false, Msg: msgUserExists}, nil
	}
	if err != nil {
		return Result{}, err
	}
	return Result{OK: true, Msg: msgOK, AccountID: acc.ID}, nil
}

// Login checks the bcrypt hash and, on success, returns a 32-byte hex token.
// Unknown users and wrong passwords share the same message.
func (s *Service) Login(ctx context.Context, username, password string) (Result, error) {
	if !usernamePattern.MatchString(username) || !validPassword(password) {
		return Result{OK: false, Msg: msgBadCredentials}, nil
	}
	acc, err := s.store.GetByUsername(ctx, username)
	if errors.Is(err, store.ErrNotFound) {
		return Result{OK: false, Msg: msgBadCredentials}, nil
	}
	if err != nil {
		return Result{}, err
	}
	if err := bcrypt.CompareHashAndPassword([]byte(acc.PasswordHash), []byte(password)); err != nil {
		return Result{OK: false, Msg: msgBadCredentials}, nil
	}
	token, err := newToken()
	if err != nil {
		return Result{}, err
	}
	classID := s.normalizeClass(acc.ClassID)
	s.mu.Lock()
	s.tokens[token] = issuedToken{accountID: acc.ID, username: acc.Username, classID: classID}
	s.mu.Unlock()
	return Result{OK: true, Msg: msgOK, AccountID: acc.ID, Token: token, Class: classID}, nil
}

// ClassByToken reports the class cached at login. A missing token is still 1
// so a half-wired caller does not create a class-0 character.
func (s *Service) ClassByToken(token string) int {
	if s == nil || token == "" {
		return 1
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	e, ok := s.tokens[token]
	if !ok || e.classID == 0 {
		return 1
	}
	return e.classID
}

// SetClassValidator installs the class table check (the account package does
// not import game). Without one, only the built-in classes 1..3 are valid.
// Unknown classes fall back to 1 so a removed class never creates class 0.
func (s *Service) SetClassValidator(valid func(int) bool) {
	s.mu.Lock()
	s.validClass = valid
	s.mu.Unlock()
}

func (s *Service) normalizeClass(id int) int {
	s.mu.Lock()
	valid := s.validClass
	s.mu.Unlock()
	if valid == nil {
		valid = func(id int) bool { return id >= 1 && id <= 3 }
	}
	if valid(id) {
		return id
	}
	return 1
}

// AccountIDByToken reports the account bound to a login token.
func (s *Service) AccountIDByToken(token string) (int64, bool) {
	id, _, ok := s.LookupToken(token)
	return id, ok
}

// LookupToken reports the account id and username bound to a login token.
// The token itself is not a password and callers must not log it.
func (s *Service) LookupToken(token string) (accountID int64, username string, ok bool) {
	if token == "" {
		return 0, "", false
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	e, ok := s.tokens[token]
	if !ok {
		return 0, "", false
	}
	return e.accountID, e.username, true
}

func validPassword(password string) bool {
	if utf8.RuneCountInString(password) < minPasswordChars {
		return false
	}
	// bcrypt only accepts up to 72 bytes.
	return len(password) <= maxPasswordBytes
}

func newToken() (string, error) {
	buf := make([]byte, 32)
	if _, err := rand.Read(buf); err != nil {
		return "", err
	}
	return hex.EncodeToString(buf), nil
}
