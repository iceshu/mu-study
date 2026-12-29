package store

import (
	"context"
	"errors"
)

var (
	ErrGuildDonateLimit = errors.New("donate limit")
	// ErrGuildExists means the guild name is already taken.
	ErrGuildExists = errors.New("guild name exists")
	// ErrGuildNotFound means the guild id is missing.
	ErrGuildNotFound = errors.New("guild not found")
	// ErrGuildMemberNotFound means the account is not in that guild.
	ErrGuildMemberNotFound = errors.New("guild member not found")
	// ErrAlreadyInGuild means the account already belongs to a guild.
	ErrAlreadyInGuild = errors.New("already in guild")
	// ErrGuildFull means the guild has reached its member cap.
	ErrGuildFull = errors.New("guild full")
)

// GuildRoleLeader / GuildRoleMember are persisted in guild_members.role.
const (
	GuildRoleLeader = "leader"
	GuildRoleMember = "member"
)

// Guild is one row of the guilds table.
type Guild struct {
	Exp             int    `json:"exp"`
	ID              int64  `json:"id"`
	Name            string `json:"name"`
	LeaderAccountID int64  `json:"leaderAccountId"`
	CreatedAt       string `json:"createdAt"`
}

// GuildMember is one row of guild_members. Online is not stored; callers
// derive it from the live session book.
type GuildMember struct {
	Contribution int    `json:"contribution"`
	DonateDay    string `json:"donateDay"`
	DonateCount  int    `json:"donateCount"`
	AccountID    int64  `json:"accountId"`
	GuildID      int64  `json:"guildId"`
	Role         string `json:"role"`
	Name         string `json:"name"`
	Class        int    `json:"class"`
	Level        int    `json:"level"`
	JoinedAt     string `json:"joinedAt"`
	LastOnline   string `json:"lastOnline"`
}

// GuildCreate is the input for creating a guild with its founding leader.
type GuildCreate struct {
	Name            string
	LeaderAccountID int64
	LeaderName      string
	LeaderClass     int
	LeaderLevel     int
}

// GuildAddMember is the input for joining an existing guild.
type GuildAddMember struct {
	AccountID int64
	GuildID   int64
	Name      string
	Class     int
	Level     int
	// MaxMembers rejects the insert when the guild already has this many.
	MaxMembers int
}

// GuildStore persists guilds and members. Offline members stay in the table.
type GuildStore interface {
	Donate(ctx context.Context, accountID, guildID int64, day string, dailyMax, expGain int) (int, int, int, error)
	CreateGuild(ctx context.Context, in GuildCreate) (Guild, error)
	GetGuild(ctx context.Context, guildID int64) (Guild, error)
	GetGuildByName(ctx context.Context, name string) (Guild, error)
	GetMember(ctx context.Context, accountID int64) (GuildMember, error)
	ListMembers(ctx context.Context, guildID int64) ([]GuildMember, error)
	CountMembers(ctx context.Context, guildID int64) (int, error)
	AddMember(ctx context.Context, in GuildAddMember) (GuildMember, error)
	RemoveMember(ctx context.Context, accountID, guildID int64) error
	TransferLeader(ctx context.Context, guildID, fromAccount, toAccount int64) error
	DisbandGuild(ctx context.Context, guildID, leaderAccount int64) error
	TouchMember(ctx context.Context, accountID int64, name string, class, level int) error
}
