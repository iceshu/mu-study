package store

import (
	"context"
	"database/sql"
	"errors"
	"math"
	"math/rand/v2"
	"time"
)

const packetMigration = `CREATE TABLE packets(id INTEGER PRIMARY KEY AUTOINCREMENT, sender INTEGER NOT NULL REFERENCES characters(id), name TEXT NOT NULL, guild INTEGER NOT NULL, total INTEGER NOT NULL, shares INTEGER NOT NULL, day TEXT NOT NULL, expires INTEGER NOT NULL, settled INTEGER NOT NULL DEFAULT 0);
CREATE INDEX packet_days ON packets(sender,day);
CREATE INDEX packet_due ON packets(expires) WHERE settled=0;
CREATE TABLE packet_claims(packet INTEGER NOT NULL REFERENCES packets(id), recipient INTEGER NOT NULL REFERENCES characters(id), name TEXT NOT NULL, gold INTEGER NOT NULL, day TEXT NOT NULL, PRIMARY KEY(packet,recipient));
CREATE INDEX claim_days ON packet_claims(recipient,day);`

type PacketRules struct {
	MinLevel   int `yaml:"minLevel"`
	MaxGold    int `yaml:"maxGold"`
	MaxCount   int `yaml:"maxCount"`
	DailySend  int `yaml:"dailySend"`
	DailyClaim int `yaml:"dailyClaim"`
	Minutes    int `yaml:"minutes"`
}
type PacketRequest struct {
	Action, Channel string
	ID              int64
	Total, Count    int
}
type PacketClaim struct {
	Name string `json:"name"`
	Gold int    `json:"gold"`
	Mine bool   `json:"mine"`
}
type Packet struct {
	ID      int64         `json:"id"`
	Sender  string        `json:"sender"`
	Guild   int64         `json:"-"`
	Total   int           `json:"total"`
	Count   int           `json:"count"`
	Expires int64         `json:"expires"`
	Closed  bool          `json:"closed"`
	King    int           `json:"king"` // one-based; first wins ties
	Claims  []PacketClaim `json:"claims"`
}

type PacketError string

func (e PacketError) Error() string { return string(e) }

// Twice-mean draw, reserving at least one coin for each remaining share.
func drawGold(left, n int) int {
	if n == 1 {
		return left
	}
	// Stochastic rounding keeps the conditional mean exactly left/n,
	// even when just one extra coin remains.
	upper := (2*left+rand.IntN(n))/n - 1
	return 1 + rand.IntN(upper)
}

func packetClaims(tx *sql.Tx, p *Packet, viewer int64) (int, bool, error) {
	rows, err := tx.Query(`SELECT name,gold,recipient=? FROM packet_claims WHERE packet=? ORDER BY rowid`, viewer, p.ID)
	if err != nil {
		return 0, false, err
	}
	defer rows.Close()
	left, mine := p.Total, false
	p.Claims = []PacketClaim{}
	for rows.Next() {
		var c PacketClaim
		if err = rows.Scan(&c.Name, &c.Gold, &c.Mine); err != nil {
			return 0, false, err
		}
		left -= c.Gold
		mine = mine || c.Mine
		p.Claims = append(p.Claims, c)
	}
	return left, mine, rows.Err()
}

// One writer connection serializes membership, daily limits, player snapshot and escrow.
func (s *SQLiteStore) RedPacket(r PacketRules, q PacketRequest, u PlayerData, now time.Time, seasonMonth string) (Packet, int, error) {
	var p Packet
	if q.Action != "info" && u.Level < r.MinLevel {
		return p, 0, PacketError("等级不足")
	}
	tx, err := s.db.Begin()
	if err != nil {
		return p, 0, err
	}
	defer tx.Rollback()
	day := now.Format("2006-01-02")
	var guild int64
	if err = tx.QueryRow(`SELECT guild_id FROM guild_members WHERE account_id=?`, u.AccountID).Scan(&guild); err != nil && !errors.Is(err, sql.ErrNoRows) {
		return p, 0, err
	}
	var used int
	switch q.Action {
	case "send":
		if q.Channel == "world" {
			guild = 0
		} else if q.Channel != "guild" || guild == 0 {
			return p, 0, PacketError("请先加入战盟")
		}
		if q.Count < 1 || q.Count > r.MaxCount || q.Total < q.Count || q.Total > r.MaxGold || q.Total > u.Gold {
			return p, 0, PacketError("金币不足或数量超限")
		}
		if err = tx.QueryRow(`SELECT count(*) FROM packets WHERE sender=? AND day=?`, u.AccountID, day).Scan(&used); err != nil {
			return p, 0, err
		}
		if used >= r.DailySend {
			return p, 0, PacketError("今日发送已达上限")
		}
		p = Packet{Guild: guild, Sender: u.Name, Total: q.Total, Count: q.Count, Expires: now.Unix() + int64(r.Minutes)*60, Claims: []PacketClaim{}}
		err = tx.QueryRow(`INSERT INTO packets(sender,name,guild,total,shares,day,expires) VALUES(?,?,?,?,?,?,?) RETURNING id`, u.AccountID, p.Sender, guild, p.Total, p.Count, day, p.Expires).Scan(&p.ID)
		if err != nil {
			return p, 0, err
		}
		// Rank gross sends, not claims or later refunds. Empty month disables scoring.
		if seasonMonth != "" {
			if err = addSeasonTotalTx(tx, PacketSeason, seasonMonth, u.AccountID, p.Total); err != nil {
				return p, 0, err
			}
		}
		u.Gold -= p.Total
	case "info", "claim":
		p.ID = q.ID
		err = tx.QueryRow(`SELECT name,guild,total,shares,expires,settled FROM packets WHERE id=? AND guild IN (0,?)`, q.ID, guild).Scan(&p.Sender, &p.Guild, &p.Total, &p.Count, &p.Expires, &p.Closed)
		if errors.Is(err, sql.ErrNoRows) {
			return p, 0, PacketError("红包不存在或不属于本盟")
		}
		if err != nil {
			return p, 0, err
		}
		left, mine, err := packetClaims(tx, &p, u.AccountID)
		if err != nil {
			return p, 0, err
		}
		p.Closed = p.Closed || now.Unix() >= p.Expires
		if q.Action == "claim" {
			if mine {
				return p, 0, PacketError("已经领取")
			}
			if p.Closed {
				return p, 0, PacketError("已抢完或已过期")
			}
			if err = tx.QueryRow(`SELECT count(*) FROM packet_claims WHERE recipient=? AND day=?`, u.AccountID, day).Scan(&used); err != nil {
				return p, 0, err
			}
			if used >= r.DailyClaim {
				return p, 0, PacketError("今日领取已达上限")
			}
			gold := drawGold(left, p.Count-len(p.Claims))
			if u.Gold > math.MaxInt-gold {
				return p, 0, PacketError("金币已满")
			}
			if _, err = tx.Exec(`INSERT INTO packet_claims VALUES(?,?,?,?,?)`, p.ID, u.AccountID, u.Name, gold, day); err != nil {
				return p, 0, err
			}
			u.Gold += gold
			p.Claims = append(p.Claims, PacketClaim{u.Name, gold, true})
			if len(p.Claims) == p.Count {
				p.Closed = true
				if _, err = tx.Exec(`UPDATE packets SET settled=1 WHERE id=?`, p.ID); err != nil {
					return p, 0, err
				}
			}
		}
		if p.Closed {
			best := 0
			for i, c := range p.Claims {
				if c.Gold > best {
					best = c.Gold
					p.King = i + 1
				}
			}
		}
	default:
		return p, 0, PacketError("无效操作")
	}
	if q.Action != "info" {
		if err = savePlayerTx(context.Background(), tx, u); err != nil {
			return p, 0, err
		}
	}
	return p, u.Gold, tx.Commit()
}

// Even offline senders receive exactly one attachment. Bound work per tick.
func (s *SQLiteStore) ExpirePackets(now time.Time) ([]Mail, error) {
	tx, err := s.db.Begin()
	if err != nil {
		return nil, err
	}
	defer tx.Rollback()
	var st Settlement
	for range 50 {
		var p Packet
		var owner int64
		err = tx.QueryRow(`UPDATE packets SET settled=1 WHERE id=(SELECT id FROM packets WHERE settled=0 AND expires<=? ORDER BY expires LIMIT 1) RETURNING id,sender,total`, now.Unix()).Scan(&p.ID, &owner, &p.Total)
		if errors.Is(err, sql.ErrNoRows) {
			break
		}
		if err != nil {
			return nil, err
		}
		left, _, err := packetClaims(tx, &p, 0)
		if err != nil {
			return nil, err
		}
		st.Mail = append(st.Mail, MailDraft{AccountID: owner, Title: "红包退回", Body: "红包已到期，未领取的金币已退回。", Attachments: []MailAttachment{{Gold: left}}})
	}
	return commitMarket(context.Background(), tx, st)
}
