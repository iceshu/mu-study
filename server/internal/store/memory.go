package store

import (
	"context"
	"errors"
	"sync"
)

// MemoryStore keeps rows in process memory, so a restart drops them.
// Tests use it; the server uses SQLiteStore.
type MemoryStore struct {
	mu      sync.Mutex
	nextID  int64
	byName  map[string]Account
	players map[int64]PlayerData
}

// NewMemory returns an empty in-memory store.
func NewMemory() *MemoryStore {
	return &MemoryStore{
		byName:  make(map[string]Account),
		players: make(map[int64]PlayerData),
	}
}

// Create inserts a new account. passwordHash must already be hashed.
func (m *MemoryStore) Create(ctx context.Context, username, passwordHash string, classID int) (Account, error) {
	if err := ctx.Err(); err != nil {
		return Account{}, err
	}
	m.mu.Lock()
	defer m.mu.Unlock()
	if _, ok := m.byName[username]; ok {
		return Account{}, ErrExists
	}
	m.nextID++
	acc := Account{ID: m.nextID, Username: username, PasswordHash: passwordHash, ClassID: classID}
	m.byName[username] = acc
	return acc, nil
}

// GetByUsername returns a copy of the account.
func (m *MemoryStore) GetByUsername(ctx context.Context, username string) (Account, error) {
	if err := ctx.Err(); err != nil {
		return Account{}, err
	}
	m.mu.Lock()
	defer m.mu.Unlock()
	acc, ok := m.byName[username]
	if !ok {
		return Account{}, ErrNotFound
	}
	return acc, nil
}

// SavePlayer copies the character row. The caller's slices are not retained.
func (m *MemoryStore) SavePlayer(ctx context.Context, data PlayerData) error {
	if err := ctx.Err(); err != nil {
		return err
	}
	if data.AccountID == 0 {
		return errors.New("player account id is 0")
	}
	m.mu.Lock()
	defer m.mu.Unlock()
	m.saveLocked(data)
	return nil
}

func (m *MemoryStore) saveLocked(data PlayerData) {
	old := m.players[data.AccountID]
	data.Vault, data.VaultCapacity, data.VaultGold, data.VaultRevision = old.Vault, old.VaultCapacity, old.VaultGold, old.VaultRevision
	m.players[data.AccountID] = clonePlayer(data)
}

func (m *MemoryStore) SaveWanted(ctx context.Context, a, b PlayerData) error {
	if err := ctx.Err(); err != nil {
		return err
	}
	if a.AccountID <= 0 || b.AccountID <= 0 || a.AccountID == b.AccountID {
		return errors.New("invalid wanted transfer")
	}
	return m.SavePlayers(ctx, []PlayerData{a, b})
}

func (m *MemoryStore) SavePlayers(ctx context.Context, players []PlayerData) error {
	if err := ctx.Err(); err != nil {
		return err
	}
	for _, p := range players {
		if p.AccountID <= 0 {
			return errors.New("invalid player")
		}
	}
	m.mu.Lock()
	defer m.mu.Unlock()
	for _, p := range players {
		m.saveLocked(p)
	}
	return nil
}

// SaveWarehouse mirrors SQLite's atomic account update under the memory store lock.
func (m *MemoryStore) SaveWarehouse(ctx context.Context, data PlayerData) error {
	if err := ctx.Err(); err != nil {
		return err
	}
	m.mu.Lock()
	defer m.mu.Unlock()
	if data.AccountID == 0 || m.players[data.AccountID].VaultRevision != data.VaultRevision {
		return errors.New("invalid or stale warehouse")
	}
	data.VaultRevision++
	m.players[data.AccountID] = clonePlayer(data)
	return nil
}

// LoadPlayer returns a copy, or ErrNotFound when this account has no character.
func (m *MemoryStore) LoadPlayer(ctx context.Context, accountID int64) (PlayerData, error) {
	if err := ctx.Err(); err != nil {
		return PlayerData{}, err
	}
	m.mu.Lock()
	defer m.mu.Unlock()
	data, ok := m.players[accountID]
	if !ok {
		return PlayerData{}, ErrNotFound
	}
	return clonePlayer(data), nil
}

// ListPlayers returns a copy of every stored character.
func (m *MemoryStore) ListPlayers(ctx context.Context) ([]PlayerData, error) {
	if err := ctx.Err(); err != nil {
		return nil, err
	}
	m.mu.Lock()
	defer m.mu.Unlock()
	out := make([]PlayerData, 0, len(m.players))
	for _, p := range m.players {
		out = append(out, clonePlayer(p))
	}
	return out, nil
}

func clonePlayer(p PlayerData) PlayerData {
	if p.Inventory != nil {
		inv := make([]InvSlot, len(p.Inventory))
		copy(inv, p.Inventory)
		p.Inventory = inv
	}
	if p.Equipment != nil {
		eq := make([]EquipSlot, len(p.Equipment))
		copy(eq, p.Equipment)
		p.Equipment = eq
	}
	if p.Vault != nil {
		v := make([]InvSlot, len(p.Vault))
		copy(v, p.Vault)
		p.Vault = v
	}
	p.SkillLevels = copyIntMap(p.SkillLevels)
	p.SkillExp = copyIntMap(p.SkillExp)
	p.SkillPractice = copyIntMap(p.SkillPractice)
	p.SkillVariants = copyIntMap(p.SkillVariants)
	p.RuneMasks = copyIntMap(p.RuneMasks)
	if p.Quests != nil {
		q := make(map[int]QuestProgress, len(p.Quests))
		for id, st := range p.Quests {
			st.Kills = copyIntMap(st.Kills)
			st.Counts = copyStringIntMap(st.Counts)
			q[id] = st
		}
		p.Quests = q
	}
	return p
}

func copyIntMap(src map[int]int) map[int]int {
	if src == nil {
		return nil
	}
	dst := make(map[int]int, len(src))
	for k, v := range src {
		dst[k] = v
	}
	return dst
}

func copyStringIntMap(src map[string]int) map[string]int {
	if src == nil {
		return nil
	}
	dst := make(map[string]int, len(src))
	for k, v := range src {
		dst[k] = v
	}
	return dst
}

var _ AccountStore = (*MemoryStore)(nil)
