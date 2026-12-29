package store

func (s *SQLiteStore) FriendTarget(name string) (id, last int64, err error) {
	err = s.db.QueryRow(`SELECT a.id,coalesce(p.last_seen,0) FROM characters a LEFT JOIN player_data p ON a.id=p.account_id WHERE a.username=? AND a.delete_at=0`, name).Scan(&id, &last)
	return
}

// Sender is the requesting account, -1 for accepted or 0 for no request.
// Bits 1 and 2 of Blocks belong to Lo and Hi respectively.
type FriendPair struct {
	Lo, Hi, Sender int64
	Blocks, Points int
}

type Whisper struct {
	From int64  `json:"-"`
	Mine bool   `json:"mine"`
	Text string `json:"text"`
	Sent int64  `json:"sent"`
}

func (s *SQLiteStore) LoadFriends(add func(FriendPair, string, string, int64, int64, int, int)) error {
	rows, err := s.db.Query(`SELECT f.lo,f.hi,f.sender,f.blocks,f.points,a.username,b.username,
 coalesce(p.last_seen,0),coalesce(q.last_seen,0),
 (SELECT count(*) FROM whispers WHERE lo=f.lo AND hi=f.hi AND sender=f.hi AND unread=1),
 (SELECT count(*) FROM whispers WHERE lo=f.lo AND hi=f.hi AND sender=f.lo AND unread=1)
 FROM friend_pair f JOIN characters a ON a.id=f.lo JOIN characters b ON b.id=f.hi
 LEFT JOIN player_data p ON p.account_id=f.lo LEFT JOIN player_data q ON q.account_id=f.hi`)
	if err != nil {
		return err
	}
	defer rows.Close()
	for rows.Next() {
		var p FriendPair
		var a, b string
		var x, y int64
		var u, v int
		if err = rows.Scan(&p.Lo, &p.Hi, &p.Sender, &p.Blocks, &p.Points, &a, &b, &x, &y, &u, &v); err != nil {
			return err
		}
		add(p, a, b, x, y, u, v)
	}
	return rows.Err()
}
func (s *SQLiteStore) SaveFriend(p FriendPair) error {
	tx, err := s.db.Begin()
	if err != nil {
		return err
	}
	defer tx.Rollback()
	if p.Sender == 0 {
		// Retain history on removal, but don't resurrect old badges after re-adding.
		if _, err = tx.Exec(`UPDATE whispers SET unread=0 WHERE lo=? AND hi=? AND unread=1`, p.Lo, p.Hi); err != nil {
			return err
		}
	}
	if p.Sender == 0 && p.Blocks == 0 {
		_, err = tx.Exec(`DELETE FROM friend_pair WHERE lo=? AND hi=?`, p.Lo, p.Hi)
	} else {
		_, err = tx.Exec(`INSERT INTO friend_pair VALUES(?,?,?,?,?) ON CONFLICT(lo,hi) DO UPDATE SET sender=excluded.sender,blocks=excluded.blocks,points=excluded.points`, p.Lo, p.Hi, p.Sender, p.Blocks, p.Points)
	}
	if err != nil {
		return err
	}
	return tx.Commit()
}
func (s *SQLiteStore) AddWhisper(p FriendPair, m Whisper) error {
	tx, err := s.db.Begin()
	if err != nil {
		return err
	}
	defer tx.Rollback()
	if _, err = tx.Exec(`INSERT INTO whispers(lo,hi,sender,body,sent) VALUES(?,?,?,?,?)`, p.Lo, p.Hi, m.From, m.Text, m.Sent); err != nil {
		return err
	}
	if _, err = tx.Exec(`DELETE FROM whispers WHERE lo=? AND hi=? AND id IN (SELECT id FROM whispers WHERE lo=? AND hi=? ORDER BY id DESC LIMIT -1 OFFSET 50)`, p.Lo, p.Hi, p.Lo, p.Hi); err != nil {
		return err
	}
	return tx.Commit()
}
func (s *SQLiteStore) ReadWhispers(p FriendPair, reader int64) ([]Whisper, error) {
	tx, err := s.db.Begin()
	if err != nil {
		return nil, err
	}
	defer tx.Rollback()
	rows, err := tx.Query(`SELECT sender,body,sent FROM whispers WHERE lo=? AND hi=? ORDER BY id`, p.Lo, p.Hi)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := []Whisper{}
	for rows.Next() {
		var m Whisper
		if err = rows.Scan(&m.From, &m.Text, &m.Sent); err != nil {
			return nil, err
		}
		m.Mine = m.From == reader
		out = append(out, m)
	}
	if err = rows.Err(); err != nil {
		return nil, err
	}
	if _, err = tx.Exec(`UPDATE whispers SET unread=0 WHERE lo=? AND hi=? AND sender<>? AND unread=1`, p.Lo, p.Hi, reader); err != nil {
		return nil, err
	}
	return out, tx.Commit()
}
