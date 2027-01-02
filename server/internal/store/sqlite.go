package store

import (
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"strings"

	_ "modernc.org/sqlite" // registers the pure-Go "sqlite" driver
)

// migrations[i] moves the schema from user_version i to i+1. Append only:
// a database that already ran a step never runs it again.
var migrations = []string{
	`CREATE TABLE accounts (
		id            INTEGER PRIMARY KEY AUTOINCREMENT,
		username      TEXT    NOT NULL UNIQUE,
		password_hash TEXT    NOT NULL,
		class_id      INTEGER NOT NULL DEFAULT 1,
		created_at    TEXT    NOT NULL DEFAULT CURRENT_TIMESTAMP
	);
	CREATE TABLE player_data (
		account_id INTEGER PRIMARY KEY REFERENCES accounts(id),
		data       TEXT    NOT NULL,
		updated_at TEXT    NOT NULL DEFAULT CURRENT_TIMESTAMP
	);`,
	// version 2: system mail inbox (G12). Claim uses conditional UPDATE on
	// is_claimed so a second take is rejected inside the same transaction
	// that writes the player's new inventory.
	`CREATE TABLE mails (
		id           INTEGER PRIMARY KEY AUTOINCREMENT,
		account_id   INTEGER NOT NULL REFERENCES accounts(id),
		sender       TEXT    NOT NULL DEFAULT '系统',
		title        TEXT    NOT NULL,
		body         TEXT    NOT NULL DEFAULT '',
		attachments  TEXT    NOT NULL DEFAULT '[]',
		is_read      INTEGER NOT NULL DEFAULT 0,
		is_claimed   INTEGER NOT NULL DEFAULT 0,
		created_at   TEXT    NOT NULL DEFAULT CURRENT_TIMESTAMP
	);
	CREATE INDEX idx_mails_account ON mails(account_id, created_at DESC);`,
	// version 3: guilds + members (G11). Offline members stay in guild_members;
	// online state is derived at runtime from the live session book.
	`CREATE TABLE guilds (
		id                 INTEGER PRIMARY KEY AUTOINCREMENT,
		name               TEXT    NOT NULL UNIQUE,
		leader_account_id  INTEGER NOT NULL,
		created_at         TEXT    NOT NULL DEFAULT CURRENT_TIMESTAMP
	);
	CREATE TABLE guild_members (
		account_id  INTEGER PRIMARY KEY,
		guild_id    INTEGER NOT NULL REFERENCES guilds(id) ON DELETE CASCADE,
		role        TEXT    NOT NULL DEFAULT 'member',
		name        TEXT    NOT NULL DEFAULT '',
		class       INTEGER NOT NULL DEFAULT 1,
		level       INTEGER NOT NULL DEFAULT 1,
		joined_at   TEXT    NOT NULL DEFAULT CURRENT_TIMESTAMP,
		last_online TEXT    NOT NULL DEFAULT CURRENT_TIMESTAMP
	);
	CREATE INDEX idx_guild_members_guild ON guild_members(guild_id);`,
	// version 4: don't award time predating the rollout.
	`ALTER TABLE player_data ADD COLUMN last_seen INTEGER NOT NULL DEFAULT 0;`,
	// Backfill only missing daily state; grants and claims share one document.
	`UPDATE player_data SET data = json_insert(data, '$.daily', json('{}')) WHERE json_type(data, '$.daily') IS NULL;`,
	`UPDATE player_data SET data = json_insert(data, '$.tower', json('{}')) WHERE json_type(data, '$.tower') IS NULL;`,
	// v7: live escrow only. Never reuse an id after settlement.
	`CREATE TABLE market (
		id INTEGER PRIMARY KEY AUTOINCREMENT, seller INTEGER NOT NULL REFERENCES accounts(id),
		seller_name TEXT NOT NULL, name TEXT NOT NULL, category TEXT NOT NULL,
		item TEXT NOT NULL, price INTEGER NOT NULL CHECK(price > 0), expires INTEGER NOT NULL
	);
	CREATE INDEX market_owner ON market(seller,expires);
	CREATE INDEX market_expiry ON market(expires);`,
	`CREATE TABLE arena (id INTEGER PRIMARY KEY, points INTEGER NOT NULL DEFAULT 1000, defense TEXT NOT NULL, joined TEXT NOT NULL);
	CREATE TABLE arena_payout(day TEXT PRIMARY KEY);
	CREATE INDEX arena_rank ON arena(points DESC,id);`,
	// version 9: cumulative guild exp and per-membership donations.
	`ALTER TABLE guilds ADD exp INTEGER NOT NULL DEFAULT 0;
	ALTER TABLE guild_members ADD contribution INTEGER NOT NULL DEFAULT 0;
	ALTER TABLE guild_members ADD donate_day TEXT NOT NULL DEFAULT '';
	ALTER TABLE guild_members ADD donate_count INTEGER NOT NULL DEFAULT 0;`,
	// v10: lifetime progress and title ownership share the player transaction.
	`UPDATE player_data SET data=json_insert(data,'$.achievements',json('{}')) WHERE json_type(data,'$.achievements') IS NULL;`,
	`UPDATE player_data SET data=json_insert(data,'$.mounts',json('{}')) WHERE json_type(data,'$.mounts') IS NULL;`,
	`UPDATE player_data SET data=json_insert(data,'$.sprites',json('{}')) WHERE json_type(data,'$.sprites') IS NULL;`,
	`UPDATE player_data SET data=json_insert(data,'$.rebirth',0) WHERE json_type(data,'$.rebirth') IS NULL;`,
	`CREATE TABLE castle_lords(day TEXT PRIMARY KEY, guild_id INTEGER NOT NULL, name TEXT NOT NULL);`,
	// v15: one lifetime ledger per account, independent of player autosave.
	`CREATE TABLE mentorship(account_id INTEGER PRIMARY KEY REFERENCES accounts(id), data TEXT NOT NULL);`,
	// v16: one canonical row per pair. Blocks can coexist in both directions.
	`CREATE TABLE friend_pair(lo INTEGER REFERENCES accounts(id), hi INTEGER REFERENCES accounts(id),
		sender INTEGER NOT NULL, blocks INTEGER NOT NULL, points INTEGER NOT NULL,
		PRIMARY KEY(lo,hi), CHECK(lo < hi));
	CREATE TABLE whispers(id INTEGER PRIMARY KEY, lo INTEGER NOT NULL, hi INTEGER NOT NULL,
		sender INTEGER NOT NULL, body TEXT NOT NULL, sent INTEGER NOT NULL, unread INTEGER NOT NULL DEFAULT 1);
	CREATE INDEX whispers_pair ON whispers(lo,hi,id);`,
	// v17: preserve legacy cells and separate ownership from character saves.
	`CREATE TABLE warehouse(account_id INTEGER PRIMARY KEY REFERENCES accounts(id),
		capacity INTEGER NOT NULL, gold INTEGER NOT NULL CHECK(gold>=0), slots TEXT NOT NULL, revision INTEGER NOT NULL);
	INSERT INTO warehouse SELECT account_id,40,0,json_extract(data,'$.vault'),1 FROM player_data WHERE json_type(data,'$.vault')='array';
	UPDATE player_data SET data=json_remove(data,'$.vault') WHERE json_type(data,'$.vault') IS NOT NULL;`,
	characterMigration,
	// v19: retain individual cooldowns after separation.
	`CREATE TABLE marriage(id INTEGER PRIMARY KEY REFERENCES characters(id), spouse INTEGER REFERENCES characters(id), data TEXT NOT NULL, CHECK(id<>spouse));
	CREATE UNIQUE INDEX marriage_partner ON marriage(spouse);`,
	// v20: pin the original character creation time, not the account age.
	// Leave missing timestamps for first login. Preserve player JSON verbatim.
	`ALTER TABLE characters ADD COLUMN seven_start INTEGER NOT NULL DEFAULT 0;
	UPDATE characters SET seven_start=coalesce(unixepoch(created_at),0);`,
	`UPDATE player_data SET data=json_insert(data,'$.pass',json('{}')) WHERE json_type(data,'$.pass') IS NULL;
	CREATE TABLE pass_mail(account_id INTEGER NOT NULL, season INTEGER NOT NULL, PRIMARY KEY(account_id,season));`,
	// v22: zero increment preserves all existing fixed-price listings.
	`ALTER TABLE market ADD increment INTEGER NOT NULL DEFAULT 0;
	ALTER TABLE market ADD buyout INTEGER NOT NULL DEFAULT 0;
	ALTER TABLE market ADD bidder INTEGER REFERENCES characters(id);
	ALTER TABLE market ADD extensions INTEGER NOT NULL DEFAULT 0;
	CREATE TABLE auction_interest(
	 listing INTEGER REFERENCES market(id) ON DELETE CASCADE,
	 viewer INTEGER REFERENCES characters(id), bid INTEGER NOT NULL DEFAULT 0,
	 watching INTEGER NOT NULL DEFAULT 0, notified INTEGER NOT NULL DEFAULT 0,
	 PRIMARY KEY(listing,viewer));`,
	`CREATE TABLE boss_contests(boss TEXT NOT NULL, opening INTEGER NOT NULL, result TEXT NOT NULL, PRIMARY KEY(boss,opening));`,
	`CREATE TABLE farms(owner INTEGER PRIMARY KEY REFERENCES characters(id), plots TEXT NOT NULL);`,
	// v25: seed missing ledgers; game load backfills quest evidence and holdings.
	`UPDATE player_data SET data=json_insert(data,'$.codex',json('{}')) WHERE json_type(data,'$.codex') IS NULL;`,
	`CREATE TABLE hall_weeks(week TEXT PRIMARY KEY, snapshot TEXT NOT NULL);`,
	packetMigration, // v27
	`CREATE TABLE guild_supply(guild_id INTEGER PRIMARY KEY REFERENCES guilds(id) ON DELETE CASCADE, data TEXT NOT NULL);
	CREATE TABLE guild_spent(account_id INTEGER PRIMARY KEY REFERENCES guild_members(account_id) ON DELETE CASCADE, spent INTEGER NOT NULL);
	CREATE TABLE guild_quota(account_id INTEGER PRIMARY KEY, day TEXT NOT NULL, data TEXT NOT NULL);`,
	`CREATE TABLE weekly_scores(week TEXT NOT NULL, id INTEGER NOT NULL, fish INTEGER NOT NULL, ore INTEGER NOT NULL, race INTEGER NOT NULL, sprite INTEGER NOT NULL, PRIMARY KEY(week,id));
	CREATE TABLE contest_clock(singleton INTEGER PRIMARY KEY CHECK(singleton=1), week TEXT NOT NULL);`,
	`CREATE TABLE siege_bids(start INTEGER NOT NULL, guild_id INTEGER NOT NULL REFERENCES guilds(id) ON DELETE CASCADE, amount INTEGER NOT NULL, PRIMARY KEY(start,guild_id));`,
	`CREATE TABLE ladder(season TEXT NOT NULL, id INTEGER NOT NULL, data TEXT NOT NULL, PRIMARY KEY(season,id));`,
	`CREATE TABLE boss_alerts(character INTEGER NOT NULL REFERENCES characters(id) ON DELETE CASCADE, boss TEXT NOT NULL, PRIMARY KEY(character,boss));
	CREATE INDEX boss_alert_target ON boss_alerts(boss);`,
	`CREATE TABLE guild_pin(id INTEGER PRIMARY KEY AUTOINCREMENT, guild_id INTEGER NOT NULL UNIQUE REFERENCES guilds(id) ON DELETE CASCADE,
	 author TEXT NOT NULL, body TEXT NOT NULL, expires INTEGER NOT NULL);
	 ALTER TABLE guild_members ADD COLUMN pin_read INTEGER NOT NULL DEFAULT 0;`,
	wallMigration,
	`CREATE TABLE race_seasons(month TEXT NOT NULL, id INTEGER NOT NULL REFERENCES characters(id) ON DELETE CASCADE, points INTEGER NOT NULL, PRIMARY KEY(month,id));
	CREATE TABLE race_clock(singleton INTEGER PRIMARY KEY CHECK(singleton=1), month TEXT NOT NULL);`,
	`CREATE TABLE teamraid_clear(id INTEGER PRIMARY KEY REFERENCES characters(id) ON DELETE CASCADE, week TEXT NOT NULL);`,
	`CREATE TABLE fashion_entries(serial INTEGER PRIMARY KEY AUTOINCREMENT, week TEXT NOT NULL, id INTEGER NOT NULL REFERENCES characters(id) ON DELETE CASCADE, costume INTEGER NOT NULL, UNIQUE(week,id));
	CREATE TABLE fashion_votes(week TEXT NOT NULL, voter INTEGER NOT NULL, entry INTEGER NOT NULL REFERENCES fashion_entries(serial) ON DELETE CASCADE, PRIMARY KEY(week,voter));
	CREATE INDEX fashion_count ON fashion_votes(entry);
	CREATE TABLE fashion_clock(singleton INTEGER PRIMARY KEY CHECK(singleton=1), week TEXT NOT NULL);`,
	`CREATE TABLE guild_lots(
		id INTEGER PRIMARY KEY AUTOINCREMENT, guild_id INTEGER NOT NULL REFERENCES guilds(id) ON DELETE CASCADE,
		tpl INTEGER NOT NULL, name TEXT NOT NULL, quantity INTEGER NOT NULL, opening INTEGER NOT NULL,
		step INTEGER NOT NULL, deadline INTEGER NOT NULL, bidder INTEGER NOT NULL DEFAULT 0, price INTEGER NOT NULL DEFAULT 0);
	CREATE INDEX guild_lots_due ON guild_lots(deadline);
	CREATE INDEX guild_lots_owner ON guild_lots(guild_id);
	CREATE TRIGGER guild_bid_hold BEFORE DELETE ON guild_members
	WHEN EXISTS(SELECT 1 FROM guild_lots WHERE guild_id=OLD.guild_id AND bidder=OLD.account_id)
	BEGIN SELECT RAISE(ABORT,'拍卖领先中，结算前无法退盟或解散'); END;`,
	`CREATE TABLE blessing_water(character_id INTEGER PRIMARY KEY, day TEXT NOT NULL, used INTEGER NOT NULL);`,
	`CREATE TABLE fish_contest(ends INTEGER NOT NULL,id INTEGER NOT NULL,grams INTEGER NOT NULL,PRIMARY KEY(ends,id));
	CREATE TABLE fish_clock(singleton INTEGER PRIMARY KEY CHECK(singleton=1), through INTEGER NOT NULL);`,
	`CREATE TABLE worldraid(id INTEGER PRIMARY KEY, week TEXT NOT NULL, used INTEGER NOT NULL, damage INTEGER NOT NULL, tier INTEGER NOT NULL);`,
	`CREATE TABLE seasonboss(month TEXT NOT NULL, id INTEGER NOT NULL, used INTEGER NOT NULL, damage INTEGER NOT NULL, PRIMARY KEY(month,id));
	 CREATE TABLE seasonboss_clock(singleton INTEGER PRIMARY KEY, month TEXT NOT NULL);`,
	priceMigration,
	`ALTER TABLE market ADD COLUMN stall INTEGER NOT NULL DEFAULT 0;
	 CREATE INDEX stall_sellers ON market(stall,seller,expires);`,
	`CREATE TABLE couple_clear(id INTEGER PRIMARY KEY, week TEXT NOT NULL);`,
	`CREATE TABLE bossrush(week TEXT NOT NULL, id INTEGER NOT NULL, ms INTEGER NOT NULL, PRIMARY KEY(week,id));
	 CREATE TABLE bossrush_clock(singleton INTEGER PRIMARY KEY, week TEXT NOT NULL);`,
	`CREATE TABLE weekly_speed(event TEXT NOT NULL, week TEXT NOT NULL, id INTEGER NOT NULL, ms INTEGER NOT NULL, PRIMARY KEY(event,week,id));
	 CREATE TABLE weekly_speed_clock(event TEXT PRIMARY KEY, week TEXT NOT NULL);
	 INSERT INTO weekly_speed SELECT 'boss',week,id,ms FROM bossrush;
	 INSERT INTO weekly_speed_clock SELECT 'boss',week FROM bossrush_clock;
	 DROP TABLE bossrush;
	 DROP TABLE bossrush_clock;`,
	stallSalesMigration,
	`CREATE TABLE IF NOT EXISTS commissions(id INTEGER PRIMARY KEY AUTOINCREMENT, owner INTEGER NOT NULL REFERENCES accounts(id), owner_name TEXT NOT NULL, recipe INTEGER NOT NULL, count INTEGER NOT NULL, reward INTEGER NOT NULL, expires INTEGER NOT NULL, crafter INTEGER NOT NULL DEFAULT 0, status TEXT NOT NULL); CREATE INDEX IF NOT EXISTS commissions_status ON commissions(status,expires);`,
	guildOpsMigration,
	tradeDepthMigration,
	`CREATE TABLE IF NOT EXISTS arena_trio(month TEXT NOT NULL, id INTEGER NOT NULL, revision INTEGER NOT NULL,
	 day TEXT NOT NULL, used INTEGER NOT NULL, points INTEGER NOT NULL, peak INTEGER NOT NULL,
	 draft TEXT NOT NULL, paid INTEGER NOT NULL DEFAULT 0, PRIMARY KEY(month,id));
	 CREATE INDEX IF NOT EXISTS trio_pending ON arena_trio(paid,month);`,
	`CREATE TABLE IF NOT EXISTS castle_tax(day TEXT PRIMARY KEY, rate INTEGER NOT NULL CHECK(rate IN (0,5,10)));`,
	guildPactMigration,
	exchangeMigration,
	`CREATE TABLE IF NOT EXISTS castle_tax(day TEXT PRIMARY KEY, rate INTEGER NOT NULL CHECK(rate IN (0,5,10)));`,
	`CREATE TABLE IF NOT EXISTS arena_five(id INTEGER PRIMARY KEY AUTOINCREMENT, month TEXT NOT NULL, captain INTEGER NOT NULL, name TEXT NOT NULL, day TEXT NOT NULL, close_at INTEGER NOT NULL, battle TEXT NOT NULL, winner INTEGER NOT NULL, delta INTEGER NOT NULL, settled INTEGER NOT NULL DEFAULT 0);
	 CREATE INDEX IF NOT EXISTS five_open ON arena_five(settled,close_at);
	 CREATE INDEX IF NOT EXISTS five_rank ON arena_five(month,captain,id);
	 CREATE TABLE IF NOT EXISTS five_ticket(match INTEGER NOT NULL, spectator INTEGER NOT NULL, side INTEGER NOT NULL, stake INTEGER NOT NULL, PRIMARY KEY(match,spectator));`,
	`CREATE TABLE IF NOT EXISTS raid_boss_lockouts(character_id INTEGER NOT NULL REFERENCES characters(id) ON DELETE CASCADE, raid TEXT NOT NULL, boss TEXT NOT NULL, week TEXT NOT NULL, cleared_at INTEGER NOT NULL, PRIMARY KEY(character_id,raid,boss));`,
	guildHallMigration,
	pvpMigration,
}

// SQLiteStore keeps accounts and characters in one SQLite file. A character
// is one JSON document (PlayerData), so new fields need no migration.
type SQLiteStore struct {
	db *sql.DB
}

// OpenSQLite opens (creating if needed) the database at path and brings the
// schema up to date. The parent directory is created too.
func OpenSQLite(ctx context.Context, path string) (*SQLiteStore, error) {
	if path == "" {
		return nil, errors.New("sqlite path is empty")
	}
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		return nil, fmt.Errorf("sqlite dir: %w", err)
	}
	// WAL lets the autosave of one map not block reads; busy_timeout covers
	// the moment a checkpoint holds the lock. Pragmas apply per connection.
	dsn := "file:" + path + "?_pragma=busy_timeout(5000)&_pragma=journal_mode(WAL)&_pragma=synchronous(NORMAL)&_pragma=foreign_keys(1)"
	db, err := sql.Open("sqlite", dsn)
	if err != nil {
		return nil, fmt.Errorf("open sqlite: %w", err)
	}
	// One writer at a time is all SQLite allows anyway; a single connection
	// queues the worlds' saves instead of failing them with SQLITE_BUSY.
	db.SetMaxOpenConns(1)
	s := &SQLiteStore{db: db}
	if err := s.migrate(ctx); err != nil {
		_ = db.Close()
		return nil, err
	}
	return s, nil
}

func (s *SQLiteStore) migrate(ctx context.Context) error {
	var version int
	if err := s.db.QueryRowContext(ctx, `PRAGMA user_version`).Scan(&version); err != nil {
		return fmt.Errorf("schema version: %w", err)
	}
	if version > len(migrations) {
		return fmt.Errorf("database schema %d is newer than this server (%d)", version, len(migrations))
	}
	for v := version; v < len(migrations); v++ {
		tx, err := s.db.BeginTx(ctx, nil)
		if err != nil {
			return fmt.Errorf("migrate %d: %w", v+1, err)
		}
		if _, err := tx.ExecContext(ctx, migrations[v]); err != nil {
			_ = tx.Rollback()
			return fmt.Errorf("migrate %d: %w", v+1, err)
		}
		// PRAGMA takes no bind parameters; v is our own integer.
		if _, err := tx.ExecContext(ctx, fmt.Sprintf(`PRAGMA user_version = %d`, v+1)); err != nil {
			_ = tx.Rollback()
			return fmt.Errorf("migrate %d: %w", v+1, err)
		}
		if err := tx.Commit(); err != nil {
			return fmt.Errorf("migrate %d: %w", v+1, err)
		}
	}
	return nil
}

// Close closes the database. Call it after every world has saved.
func (s *SQLiteStore) Close() error {
	return s.db.Close()
}

// Create inserts an account. Duplicate usernames return ErrExists.
func (s *SQLiteStore) Create(ctx context.Context, username, passwordHash string, classID int) (Account, error) {
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return Account{}, err
	}
	defer tx.Rollback()
	res, err := tx.ExecContext(ctx,
		`INSERT INTO accounts (id,username, password_hash, class_id) VALUES ((SELECT max(coalesce((SELECT max(id) FROM characters),0),coalesce(max(id),0))+1 FROM accounts),?, ?, ?) ON CONFLICT(username) DO NOTHING`,
		username, passwordHash, classID)
	if err != nil {
		return Account{}, err
	}
	if n, err := res.RowsAffected(); err != nil {
		return Account{}, err
	} else if n == 0 {
		return Account{}, ErrExists
	}
	id, err := res.LastInsertId()
	if err != nil {
		return Account{}, err
	}
	if classID != 0 {
		if _, err = tx.ExecContext(ctx, `INSERT INTO characters(id,owner,slot,username,class_id) VALUES(?1,?1,1,?2,?3)`, id, username, classID); err != nil {
			return Account{}, ErrExists
		}
	}
	return Account{ID: id, Username: username, PasswordHash: passwordHash, ClassID: classID}, tx.Commit()
}

// GetByUsername loads one account or returns ErrNotFound.
func (s *SQLiteStore) GetByUsername(ctx context.Context, username string) (Account, error) {
	var acc Account
	err := s.db.QueryRowContext(ctx,
		`SELECT id, username, password_hash, class_id FROM accounts WHERE username = ?`,
		username).Scan(&acc.ID, &acc.Username, &acc.PasswordHash, &acc.ClassID)
	if errors.Is(err, sql.ErrNoRows) {
		return Account{}, ErrNotFound
	}
	if err != nil {
		return Account{}, err
	}
	return acc, nil
}

const saveCharacter = `INSERT INTO player_data (account_id, data, last_seen) VALUES (?, ?, ?)
ON CONFLICT(account_id) DO UPDATE SET data = excluded.data, last_seen = excluded.last_seen, updated_at = CURRENT_TIMESTAMP`

// SavePlayer upserts the character document.
func (s *SQLiteStore) SavePlayer(ctx context.Context, data PlayerData) error {
	if data.AccountID == 0 {
		return errors.New("player account id is 0")
	}
	blob, err := json.Marshal(data)
	if err != nil {
		return err
	}
	_, err = s.db.ExecContext(ctx, saveCharacter, data.AccountID, string(blob), data.LastSeen)
	return err
}

// SaveWanted commits both sides of a contribution or kill payout together.
func (s *SQLiteStore) SaveWanted(ctx context.Context, a, b PlayerData) error {
	if a.AccountID <= 0 || b.AccountID <= 0 || a.AccountID == b.AccountID {
		return errors.New("invalid wanted transfer")
	}
	return s.SavePlayers(ctx, []PlayerData{a, b})
}

// SavePlayers commits a party's character snapshots as one entry charge.
func (s *SQLiteStore) SavePlayers(ctx context.Context, players []PlayerData) error {
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	defer tx.Rollback()
	for _, p := range players {
		if p.AccountID <= 0 {
			return errors.New("invalid player")
		}
		if err := savePlayerTx(ctx, tx, p); err != nil {
			return err
		}
	}
	return tx.Commit()
}

// LoadPlayer reads one character document, or ErrNotFound when it is missing.
func (s *SQLiteStore) LoadPlayer(ctx context.Context, accountID int64) (PlayerData, error) {
	var blob, slots string
	var data PlayerData
	err := s.db.QueryRowContext(ctx,
		`SELECT coalesce(p.data,'null'), coalesce(p.last_seen,0), coalesce(w.capacity,0), coalesce(w.gold,0), coalesce(w.slots,'null'), coalesce(w.revision,0)
		FROM characters c LEFT JOIN player_data p ON c.id=p.account_id LEFT JOIN warehouse w ON w.account_id=c.owner WHERE c.id = ? AND c.slot IS NOT NULL`, accountID).Scan(&blob, &data.LastSeen, &data.VaultCapacity, &data.VaultGold, &slots, &data.VaultRevision)
	if errors.Is(err, sql.ErrNoRows) {
		return PlayerData{}, ErrNotFound
	}
	if err != nil {
		return PlayerData{}, err
	}
	if err := json.Unmarshal([]byte(blob), &data); err != nil {
		return PlayerData{}, fmt.Errorf("player %d: %w", accountID, err)
	}
	if err := json.Unmarshal([]byte(slots), &data.Vault); err != nil {
		return PlayerData{}, err
	}
	if blob == "null" {
		return data, ErrNotFound
	} // first enter still needs the owner's warehouse
	return data, nil
}

// SaveWarehouse commits both sides before acknowledging a move. Reject stale snapshots
// even when the account row was absent when the character entered the world.
func (s *SQLiteStore) SaveWarehouse(ctx context.Context, p PlayerData) error {
	b, err := json.Marshal(p.Vault)
	if err != nil {
		return err
	}
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	defer tx.Rollback()
	r, err := tx.ExecContext(ctx, `INSERT INTO warehouse(account_id,capacity,gold,slots,revision)
		SELECT owner,?,?,?,1 FROM characters WHERE id=? AND slot IS NOT NULL ON CONFLICT(account_id) DO UPDATE SET capacity=excluded.capacity,
		gold=excluded.gold, slots=excluded.slots, revision=warehouse.revision+1 WHERE warehouse.revision=?`,
		p.VaultCapacity, p.VaultGold, string(b), p.AccountID, p.VaultRevision)
	if err != nil {
		return err
	}
	if n, err := r.RowsAffected(); err != nil || n != 1 {
		return errors.New("stale warehouse")
	}
	if err := savePlayerTx(ctx, tx, p); err != nil {
		return err
	}
	return tx.Commit()
}

// ListPlayers reads every character document. Broken rows are skipped with a
// soft error so one corrupt JSON cannot blank the whole board.
func (s *SQLiteStore) ListPlayers(ctx context.Context) ([]PlayerData, error) {
	rows, err := s.db.QueryContext(ctx, `SELECT account_id, data, last_seen FROM player_data JOIN characters ON id=account_id WHERE delete_at=0 AND slot IS NOT NULL`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := []PlayerData{}
	for rows.Next() {
		var accountID int64
		var blob string
		var data PlayerData
		if err := rows.Scan(&accountID, &blob, &data.LastSeen); err != nil {
			return nil, err
		}
		if err := json.Unmarshal([]byte(blob), &data); err != nil {
			continue
		}
		if data.AccountID == 0 {
			data.AccountID = accountID
		}
		out = append(out, data)
	}
	return out, rows.Err()
}

// InsertMail writes one system mail and returns the stored row (with id).
func (s *SQLiteStore) InsertMail(ctx context.Context, draft MailDraft) (Mail, error) {
	if draft.AccountID == 0 {
		return Mail{}, errors.New("mail account id is 0")
	}
	if draft.Title == "" {
		return Mail{}, errors.New("mail title is empty")
	}
	sender := draft.Sender
	if sender == "" {
		sender = "系统"
	}
	atts := draft.Attachments
	if atts == nil {
		atts = []MailAttachment{}
	}
	blob, err := json.Marshal(atts)
	if err != nil {
		return Mail{}, err
	}
	res, err := s.db.ExecContext(ctx, `
INSERT INTO mails (account_id, sender, title, body, attachments)
VALUES (?, ?, ?, ?, ?)`,
		draft.AccountID, sender, draft.Title, draft.Body, string(blob))
	if err != nil {
		return Mail{}, err
	}
	id, err := res.LastInsertId()
	if err != nil {
		return Mail{}, err
	}
	var created string
	_ = s.db.QueryRowContext(ctx, `SELECT created_at FROM mails WHERE id = ?`, id).Scan(&created)
	return Mail{
		ID: id, AccountID: draft.AccountID, Sender: sender,
		Title: draft.Title, Body: draft.Body, Attachments: atts,
		CreatedAt: created,
	}, nil
}

// ListMails puts pending attachments first, then history (newest first in
// each group), so older escrow returns remain reachable through a capped inbox.
func (s *SQLiteStore) ListMails(ctx context.Context, accountID int64, limit int) ([]Mail, error) {
	if accountID == 0 {
		return nil, errors.New("mail account id is 0")
	}
	if limit <= 0 {
		limit = 50
	}
	return s.mailRows(ctx, accountID, `ORDER BY (is_claimed=0 AND attachments!='[]') DESC, is_read, id DESC LIMIT ?`, limit)
}

func (s *SQLiteStore) PendingMails(ctx context.Context, accountID int64) ([]Mail, error) {
	return s.mailRows(ctx, accountID, `AND is_claimed=0 AND attachments!='[]' ORDER BY id DESC LIMIT ?`, -1)
}

func (s *SQLiteStore) mailRows(ctx context.Context, accountID int64, clause string, limit int) ([]Mail, error) {
	rows, err := s.db.QueryContext(ctx, `
SELECT id, account_id, sender, title, body, attachments, is_read, is_claimed, created_at
FROM mails WHERE account_id = ? `+clause, accountID, limit)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := []Mail{}
	for rows.Next() {
		m, err := scanMail(rows)
		if err != nil {
			return nil, err
		}
		out = append(out, m)
	}
	return out, rows.Err()
}

type mailScanner interface {
	Scan(dest ...any) error
}

func scanMail(row mailScanner) (Mail, error) {
	var m Mail
	var blob string
	var read, claimed int
	if err := row.Scan(&m.ID, &m.AccountID, &m.Sender, &m.Title, &m.Body, &blob, &read, &claimed, &m.CreatedAt); err != nil {
		return Mail{}, err
	}
	m.IsRead = read != 0
	m.IsClaimed = claimed != 0
	m.Attachments = []MailAttachment{}
	if blob != "" {
		if err := json.Unmarshal([]byte(blob), &m.Attachments); err != nil {
			return Mail{}, fmt.Errorf("mail %d attachments: %w", m.ID, err)
		}
	}
	if m.Attachments == nil {
		m.Attachments = []MailAttachment{}
	}
	return m, nil
}

// GetMail loads one mail owned by accountID, or ErrMailNotFound.
func (s *SQLiteStore) GetMail(ctx context.Context, mailID, accountID int64) (Mail, error) {
	if mailID == 0 || accountID == 0 {
		return Mail{}, ErrMailNotFound
	}
	row := s.db.QueryRowContext(ctx, `
SELECT id, account_id, sender, title, body, attachments, is_read, is_claimed, created_at
FROM mails WHERE id = ? AND account_id = ?`, mailID, accountID)
	m, err := scanMail(row)
	if errors.Is(err, sql.ErrNoRows) {
		return Mail{}, ErrMailNotFound
	}
	return m, err
}

// ClaimWithPlayer marks the mail claimed and saves the player document in
// one transaction. The conditional UPDATE is what blocks a double claim.
func (s *SQLiteStore) ClaimWithPlayer(ctx context.Context, mailID, accountID int64, data PlayerData) error {
	return s.ClaimMailsWithPlayer(ctx, []int64{mailID}, accountID, data)
}

func (s *SQLiteStore) ClaimMailsWithPlayer(ctx context.Context, ids []int64, accountID int64, data PlayerData) error {
	if len(ids) == 0 || accountID == 0 {
		return ErrMailNotFound
	}
	if data.AccountID != accountID {
		return errors.New("claim player account mismatch")
	}
	blob, err := json.Marshal(data)
	if err != nil {
		return err
	}
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	defer func() { _ = tx.Rollback() }()

	for _, mailID := range ids {
		res, err := tx.ExecContext(ctx, `
UPDATE mails SET is_claimed = 1, is_read = 1
WHERE id = ? AND account_id = ? AND is_claimed = 0`, mailID, accountID)
		if err != nil {
			return err
		}
		n, err := res.RowsAffected()
		if err != nil {
			return err
		}
		if n != 1 {
			var exists int
			err = tx.QueryRowContext(ctx, `SELECT 1 FROM mails WHERE id = ? AND account_id = ?`, mailID, accountID).Scan(&exists)
			if errors.Is(err, sql.ErrNoRows) {
				return ErrMailNotFound
			}
			if err != nil {
				return err
			}
			return ErrAlreadyClaimed
		}
	}
	_, err = tx.ExecContext(ctx, saveCharacter, accountID, string(blob), data.LastSeen)
	if err != nil {
		return err
	}
	return tx.Commit()
}

// CountUnclaimed returns how many mails still have unclaimed attachments
// (including text-only rows that were never "claimed"; callers that only
// care about loot should filter attachments client-side).
func (s *SQLiteStore) CountUnclaimed(ctx context.Context, accountID int64) (int, error) {
	var n int
	err := s.db.QueryRowContext(ctx,
		`SELECT COUNT(*) FROM mails WHERE account_id = ? AND is_claimed = 0 AND attachments != '[]'`,
		accountID).Scan(&n)
	return n, err
}

// CreateGuild inserts a guild and its founding leader in one transaction.
func (s *SQLiteStore) CreateGuild(ctx context.Context, in GuildCreate) (Guild, error) {
	if in.Name == "" || in.LeaderAccountID == 0 {
		return Guild{}, errors.New("guild create incomplete")
	}
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return Guild{}, err
	}
	defer func() { _ = tx.Rollback() }()

	var existing int64
	err = tx.QueryRowContext(ctx, `SELECT guild_id FROM guild_members WHERE account_id = ?`, in.LeaderAccountID).Scan(&existing)
	if err == nil {
		return Guild{}, ErrAlreadyInGuild
	}
	if !errors.Is(err, sql.ErrNoRows) {
		return Guild{}, err
	}
	res, err := tx.ExecContext(ctx,
		`INSERT INTO guilds (name, leader_account_id) VALUES (?, ?)`,
		in.Name, in.LeaderAccountID)
	if err != nil {
		if isUniqueViolation(err) {
			return Guild{}, ErrGuildExists
		}
		return Guild{}, err
	}
	id, err := res.LastInsertId()
	if err != nil {
		return Guild{}, err
	}
	_, err = tx.ExecContext(ctx, `
INSERT INTO guild_members (account_id, guild_id, role, name, class, level)
VALUES (?, ?, ?, ?, ?, ?)`,
		in.LeaderAccountID, id, GuildRoleLeader, in.LeaderName, in.LeaderClass, in.LeaderLevel)
	if err != nil {
		return Guild{}, err
	}
	if err := tx.Commit(); err != nil {
		return Guild{}, err
	}
	var created string
	_ = s.db.QueryRowContext(ctx, `SELECT created_at FROM guilds WHERE id = ?`, id).Scan(&created)
	return Guild{ID: id, Name: in.Name, LeaderAccountID: in.LeaderAccountID, CreatedAt: created}, nil
}

func isUniqueViolation(err error) bool {
	if err == nil {
		return false
	}
	s := err.Error()
	return strings.Contains(s, "UNIQUE") || strings.Contains(s, "unique")
}

// GetGuild loads one guild by id.
func (s *SQLiteStore) GetGuild(ctx context.Context, guildID int64) (Guild, error) {
	if guildID == 0 {
		return Guild{}, ErrGuildNotFound
	}
	var g Guild
	err := s.db.QueryRowContext(ctx,
		`SELECT id, name, leader_account_id, created_at, exp FROM guilds WHERE id = ?`, guildID).
		Scan(&g.ID, &g.Name, &g.LeaderAccountID, &g.CreatedAt, &g.Exp)
	if errors.Is(err, sql.ErrNoRows) {
		return Guild{}, ErrGuildNotFound
	}
	return g, err
}

// GetGuildByName loads one guild by exact name.
func (s *SQLiteStore) GetGuildByName(ctx context.Context, name string) (Guild, error) {
	if name == "" {
		return Guild{}, ErrGuildNotFound
	}
	var g Guild
	err := s.db.QueryRowContext(ctx,
		`SELECT id, name, leader_account_id, created_at, exp FROM guilds WHERE name = ?`, name).
		Scan(&g.ID, &g.Name, &g.LeaderAccountID, &g.CreatedAt, &g.Exp)
	if errors.Is(err, sql.ErrNoRows) {
		return Guild{}, ErrGuildNotFound
	}
	return g, err
}

// GetMember loads the guild membership of an account, or ErrGuildMemberNotFound.
func (s *SQLiteStore) GetMember(ctx context.Context, accountID int64) (GuildMember, error) {
	if accountID == 0 {
		return GuildMember{}, ErrGuildMemberNotFound
	}
	m, err := scanGuildMember(s.db.QueryRowContext(ctx, `
SELECT account_id, guild_id, role, name, class, level, joined_at, last_online, contribution, donate_day, donate_count
FROM guild_members WHERE account_id = ?`, accountID))
	if errors.Is(err, sql.ErrNoRows) {
		return GuildMember{}, ErrGuildMemberNotFound
	}
	return m, err
}

// ListMembers returns every member of a guild (online and offline).
func (s *SQLiteStore) ListMembers(ctx context.Context, guildID int64) ([]GuildMember, error) {
	if guildID == 0 {
		return nil, ErrGuildNotFound
	}
	rows, err := s.db.QueryContext(ctx, `
SELECT account_id, guild_id, role, name, class, level, joined_at, last_online, contribution, donate_day, donate_count
FROM guild_members WHERE guild_id = ? ORDER BY joined_at ASC, account_id ASC`, guildID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := []GuildMember{}
	for rows.Next() {
		m, err := scanGuildMember(rows)
		if err != nil {
			return nil, err
		}
		out = append(out, m)
	}
	return out, rows.Err()
}

// CountMembers returns how many accounts belong to the guild.
func (s *SQLiteStore) CountMembers(ctx context.Context, guildID int64) (int, error) {
	var n int
	err := s.db.QueryRowContext(ctx,
		`SELECT COUNT(*) FROM guild_members WHERE guild_id = ?`, guildID).Scan(&n)
	return n, err
}

type guildMemberScanner interface {
	Scan(dest ...any) error
}

func scanGuildMember(row guildMemberScanner) (GuildMember, error) {
	var m GuildMember
	err := row.Scan(&m.AccountID, &m.GuildID, &m.Role, &m.Name, &m.Class, &m.Level, &m.JoinedAt, &m.LastOnline, &m.Contribution, &m.DonateDay, &m.DonateCount)
	return m, err
}

// Donate updates both counters in one transaction. Start with a conditional
// write so concurrent requests cannot both consume the last available slot.
func (s *SQLiteStore) Donate(ctx context.Context, accountID, guildID int64, day string, dailyMax, expGain int) (exp, contribution, count int, err error) {
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return 0, 0, 0, err
	}
	defer tx.Rollback()
	err = tx.QueryRowContext(ctx, `UPDATE guild_members SET
		contribution = contribution + ?, donate_day = ?,
		donate_count = CASE WHEN donate_day = ? THEN donate_count + 1 ELSE 1 END
		WHERE account_id = ? AND guild_id = ? AND ? > 0 AND (donate_day <> ? OR donate_count < ?)
		RETURNING contribution, donate_count`, expGain, day, day, accountID, guildID, dailyMax, day, dailyMax).Scan(&contribution, &count)
	if errors.Is(err, sql.ErrNoRows) {
		var one int
		err = tx.QueryRowContext(ctx, `SELECT 1 FROM guild_members WHERE account_id = ? AND guild_id = ?`, accountID, guildID).Scan(&one)
		if errors.Is(err, sql.ErrNoRows) {
			return 0, 0, 0, ErrGuildMemberNotFound
		}
		if err == nil {
			return 0, 0, 0, ErrGuildDonateLimit
		}
	}
	if err != nil {
		return 0, 0, 0, err
	}
	err = tx.QueryRowContext(ctx, `UPDATE guilds SET exp = exp + ? WHERE id = ? RETURNING exp`, expGain, guildID).Scan(&exp)
	if errors.Is(err, sql.ErrNoRows) {
		return 0, 0, 0, ErrGuildNotFound
	}
	if err != nil {
		return 0, 0, 0, err
	}
	// Donation day is the server's Shanghai date. Never reopen a paid month.
	if expGain > 0 {
		_, err = tx.ExecContext(ctx, `INSERT INTO weekly_speed(event,week,id,ms)
 SELECT 'guild',substr(?,1,7),?,? WHERE NOT EXISTS
 (SELECT 1 FROM weekly_speed_clock WHERE event='guild' AND week>substr(?,1,7))
 ON CONFLICT(event,week,id) DO UPDATE SET ms=ms+excluded.ms`, day, guildID, -expGain, day)
		if err != nil {
			return 0, 0, 0, err
		}
	}
	return exp, contribution, count, tx.Commit()
}

// AddMember inserts a member if the guild is under MaxMembers.
func (s *SQLiteStore) AddMember(ctx context.Context, in GuildAddMember) (GuildMember, error) {
	if in.AccountID == 0 || in.GuildID == 0 {
		return GuildMember{}, errors.New("guild add incomplete")
	}
	if in.MaxMembers <= 0 {
		return GuildMember{}, errors.New("guild max members unset")
	}
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return GuildMember{}, err
	}
	defer func() { _ = tx.Rollback() }()

	var existing int64
	err = tx.QueryRowContext(ctx, `SELECT guild_id FROM guild_members WHERE account_id = ?`, in.AccountID).Scan(&existing)
	if err == nil {
		return GuildMember{}, ErrAlreadyInGuild
	}
	if !errors.Is(err, sql.ErrNoRows) {
		return GuildMember{}, err
	}
	var gID int64
	err = tx.QueryRowContext(ctx, `SELECT id FROM guilds WHERE id = ?`, in.GuildID).Scan(&gID)
	if errors.Is(err, sql.ErrNoRows) {
		return GuildMember{}, ErrGuildNotFound
	}
	if err != nil {
		return GuildMember{}, err
	}
	var n int
	if err := tx.QueryRowContext(ctx, `SELECT COUNT(*) FROM guild_members WHERE guild_id = ?`, in.GuildID).Scan(&n); err != nil {
		return GuildMember{}, err
	}
	if n >= in.MaxMembers {
		return GuildMember{}, ErrGuildFull
	}
	_, err = tx.ExecContext(ctx, `
INSERT INTO guild_members (account_id, guild_id, role, name, class, level)
VALUES (?, ?, ?, ?, ?, ?)`,
		in.AccountID, in.GuildID, GuildRoleMember, in.Name, in.Class, in.Level)
	if err != nil {
		return GuildMember{}, err
	}
	if err := tx.Commit(); err != nil {
		return GuildMember{}, err
	}
	return s.GetMember(ctx, in.AccountID)
}

// RemoveMember deletes one membership row.
func (s *SQLiteStore) RemoveMember(ctx context.Context, accountID, guildID int64) error {
	res, err := s.db.ExecContext(ctx,
		`DELETE FROM guild_members WHERE account_id = ? AND guild_id = ?`, accountID, guildID)
	if err != nil {
		return err
	}
	n, err := res.RowsAffected()
	if err != nil {
		return err
	}
	if n == 0 {
		return ErrGuildMemberNotFound
	}
	return nil
}

// TransferLeader moves leadership to another member of the same guild.
func (s *SQLiteStore) TransferLeader(ctx context.Context, guildID, fromAccount, toAccount int64) error {
	if guildID == 0 || fromAccount == 0 || toAccount == 0 || fromAccount == toAccount {
		return errors.New("guild transfer incomplete")
	}
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	defer func() { _ = tx.Rollback() }()

	var leader int64
	err = tx.QueryRowContext(ctx, `SELECT leader_account_id FROM guilds WHERE id = ?`, guildID).Scan(&leader)
	if errors.Is(err, sql.ErrNoRows) {
		return ErrGuildNotFound
	}
	if err != nil {
		return err
	}
	if leader != fromAccount {
		return errors.New("not guild leader")
	}
	var toGuild int64
	var toRole string
	err = tx.QueryRowContext(ctx,
		`SELECT guild_id, role FROM guild_members WHERE account_id = ?`, toAccount).
		Scan(&toGuild, &toRole)
	if errors.Is(err, sql.ErrNoRows) {
		return ErrGuildMemberNotFound
	}
	if err != nil {
		return err
	}
	if toGuild != guildID {
		return ErrGuildMemberNotFound
	}
	if _, err := tx.ExecContext(ctx, `UPDATE guilds SET leader_account_id = ? WHERE id = ?`, toAccount, guildID); err != nil {
		return err
	}
	if _, err := tx.ExecContext(ctx,
		`UPDATE guild_members SET role = ? WHERE account_id = ? AND guild_id = ?`,
		GuildRoleMember, fromAccount, guildID); err != nil {
		return err
	}
	if _, err := tx.ExecContext(ctx,
		`UPDATE guild_members SET role = ? WHERE account_id = ? AND guild_id = ?`,
		GuildRoleLeader, toAccount, guildID); err != nil {
		return err
	}
	return tx.Commit()
}

// DisbandGuild removes the guild and every member. Only the current leader may.
func (s *SQLiteStore) DisbandGuild(ctx context.Context, guildID, leaderAccount int64) error {
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	defer func() { _ = tx.Rollback() }()
	var leader int64
	err = tx.QueryRowContext(ctx, `SELECT leader_account_id FROM guilds WHERE id = ?`, guildID).Scan(&leader)
	if errors.Is(err, sql.ErrNoRows) {
		return ErrGuildNotFound
	}
	if err != nil {
		return err
	}
	if leader != leaderAccount {
		return errors.New("not guild leader")
	}
	if _, err := tx.ExecContext(ctx, `DELETE FROM guild_members WHERE guild_id = ?`, guildID); err != nil {
		return err
	}
	res, err := tx.ExecContext(ctx, `DELETE FROM guilds WHERE id = ?`, guildID)
	if err != nil {
		return err
	}
	if n, err := res.RowsAffected(); err != nil {
		return err
	} else if n != 1 {
		return ErrGuildNotFound
	}
	return tx.Commit()
}

// TouchMember refreshes cached name/level/class and last_online for a member.
func (s *SQLiteStore) TouchMember(ctx context.Context, accountID int64, name string, class, level int) error {
	res, err := s.db.ExecContext(ctx, `
UPDATE guild_members
SET name = ?, class = ?, level = ?, last_online = CURRENT_TIMESTAMP
WHERE account_id = ?`, name, class, level, accountID)
	if err != nil {
		return err
	}
	n, err := res.RowsAffected()
	if err != nil {
		return err
	}
	if n == 0 {
		return ErrGuildMemberNotFound
	}
	return nil
}

var (
	_ AccountStore = (*SQLiteStore)(nil)
	_ MailStore    = (*SQLiteStore)(nil)
	_ GuildStore   = (*SQLiteStore)(nil)
)
