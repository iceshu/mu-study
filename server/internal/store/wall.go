package store

import (
	"context"
	"database/sql"
	"errors"
	"strings"
	"time"
	"unicode"
	"unicode/utf8"
)

const wallMigration = `CREATE TABLE wall_posts(id INTEGER PRIMARY KEY AUTOINCREMENT, author INTEGER NOT NULL, name TEXT NOT NULL, body TEXT NOT NULL, stamp TEXT NOT NULL);
CREATE TABLE wall_likes(post INTEGER NOT NULL REFERENCES wall_posts(id) ON DELETE CASCADE, actor INTEGER NOT NULL, PRIMARY KEY(post,actor));
CREATE TABLE wall_usage(actor INTEGER PRIMARY KEY, day TEXT NOT NULL, posts INTEGER NOT NULL, likes INTEGER NOT NULL);`

type WallRules struct {
	PostGold   int      `yaml:"postGold" json:"postGold"`
	LikeGold   int      `yaml:"likeGold" json:"likeGold"`
	DailyPosts int      `yaml:"dailyPosts" json:"dailyPosts"`
	DailyLikes int      `yaml:"dailyLikes" json:"dailyLikes"`
	MaxChars   int      `yaml:"maxChars" json:"maxChars"`
	Blocked    []string `yaml:"blocked" json:"-"`
}
type WallRequest struct {
	Action, Text string
	ID           int64
}
type WallPost struct {
	ID    int64  `json:"id"`
	Name  string `json:"name"`
	Text  string `json:"text"`
	Stamp string `json:"stamp"`
	Likes int    `json:"likes"`
	Mine  bool   `json:"mine"`
	Liked bool   `json:"liked"`
}
type WallState struct {
	Rules WallRules  `json:"rules"`
	Posts int        `json:"posts"`
	Likes int        `json:"likes"`
	Rows  []WallPost `json:"rows"`
	Msg   string     `json:"msg"`
}

func wallKey(text string) string {
	return strings.Map(func(c rune) rune {
		if c >= '！' && c <= '～' {
			c -= 0xfee0
		}
		if unicode.IsLetter(c) || unicode.IsNumber(c) {
			return unicode.ToLower(c)
		}
		return -1
	}, text)
}
func (r WallRules) Validate() error {
	if r.PostGold < 1 || r.PostGold > 1e9 || r.LikeGold < 1 || r.LikeGold > 1e9 || r.DailyPosts < 1 || r.DailyPosts > 100 || r.DailyLikes < 1 || r.DailyLikes > 1000 || r.MaxChars < 1 || r.MaxChars > 20 || len(r.Blocked) == 0 {
		return errors.New("invalid wall rules")
	}
	for _, w := range r.Blocked {
		if wallKey(w) == "" {
			return errors.New("invalid wall filter")
		}
	}
	return nil
}
func (r WallRules) accepts(text string) bool {
	if utf8.RuneCountInString(text) > r.MaxChars || strings.IndexFunc(text, func(c rune) bool { return !unicode.IsPrint(c) || c == utf8.RuneError }) >= 0 {
		return false
	}
	key := wallKey(text)
	if key == "" {
		return false
	}
	for _, w := range r.Blocked {
		if strings.Contains(key, wallKey(w)) {
			return false
		}
	}
	return true
}

// Keep usage independent of the rolling feed so eviction never refunds quota.
func (s *SQLiteStore) Wall(r WallRules, q WallRequest, u PlayerData, now time.Time, seasonEnabled bool) (WallState, int, error) {
	state := WallState{Rules: r, Rows: []WallPost{}}
	tx, err := s.db.Begin()
	if err != nil {
		return state, u.Gold, err
	}
	defer tx.Rollback()
	actor, day := u.AccountID, now.Format("2006-01-02")
	err = tx.QueryRow(`SELECT posts,likes FROM wall_usage WHERE actor=? AND day=?`, actor, day).Scan(&state.Posts, &state.Likes)
	if errors.Is(err, sql.ErrNoRows) {
		err = nil
	} else if err != nil {
		return state, u.Gold, err
	}
	fee := 0
	switch q.Action {
	case "info":
	case "post":
		text := strings.TrimSpace(q.Text)
		switch {
		case state.Posts >= r.DailyPosts:
			state.Msg = "今日留言已达上限"
		case !r.accepts(text):
			state.Msg = "请检查留言长度或内容"
		case u.Gold < r.PostGold:
			state.Msg = "金币不足"
		default:
			_, err = tx.Exec(`INSERT INTO wall_posts(author,name,body,stamp) VALUES(?,?,?,?)`, actor, u.Name, text, now.Format("01-02 15:04"))
			if err == nil {
				_, err = tx.Exec(`DELETE FROM wall_posts WHERE id <= (SELECT id FROM wall_posts ORDER BY id DESC LIMIT 1 OFFSET 50)`)
			}
			fee = r.PostGold
			state.Posts++
		}
	case "like":
		switch {
		case state.Likes >= r.DailyLikes:
			state.Msg = "今日点赞已达上限"
		case u.Gold < r.LikeGold:
			state.Msg = "金币不足"
		default:
			var res sql.Result
			res, err = tx.Exec(`INSERT OR IGNORE INTO wall_likes SELECT id,? FROM wall_posts WHERE id=? AND author<>?`, actor, q.ID, actor)
			if err == nil {
				var n int64
				n, err = res.RowsAffected()
				if n == 1 {
					fee = r.LikeGold
					state.Likes++
					// Credit the author before rolling-feed eviction can erase the like.
					if seasonEnabled {
						var author int64
						if err = tx.QueryRow(`SELECT author FROM wall_posts WHERE id=?`, q.ID).Scan(&author); err == nil {
							err = addSeasonTotalTx(tx, WallSeason, now.Format("2006-01"), author, 1)
						}
					}
				} else {
					state.Msg = "不能重复点赞、给自己或已过期留言点赞"
				}
			}
		}
	default:
		state.Msg = "无效操作"
	}
	if err != nil {
		return state, u.Gold, err
	}
	if fee > 0 {
		u.Gold -= fee
		_, err = tx.Exec(`INSERT OR REPLACE INTO wall_usage VALUES(?,?,?,?)`, actor, day, state.Posts, state.Likes)
		if err != nil {
			return state, u.Gold, err
		}
		if err = savePlayerTx(context.Background(), tx, u); err != nil {
			return state, u.Gold, err
		}
	}
	rows, err := tx.Query(`SELECT id,name,body,stamp,author=?,(SELECT count(*) FROM wall_likes WHERE post=id),EXISTS(SELECT 1 FROM wall_likes WHERE post=id AND actor=?) FROM wall_posts ORDER BY id DESC`, actor, actor)
	if err != nil {
		return state, u.Gold, err
	}
	defer rows.Close()
	for rows.Next() {
		var p WallPost
		if err = rows.Scan(&p.ID, &p.Name, &p.Text, &p.Stamp, &p.Mine, &p.Likes, &p.Liked); err != nil {
			return state, u.Gold, err
		}
		state.Rows = append(state.Rows, p)
	}
	if err = rows.Err(); err != nil {
		return state, u.Gold, err
	}
	return state, u.Gold, tx.Commit()
}
