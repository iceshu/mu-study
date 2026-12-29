package game

import (
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"slices"
	"strings"
	"time"
	"unicode"
	"unicode/utf8"

	"mirserver/internal/proto"
)

const hornID = 206

type AnnounceConfig struct {
	CooldownSec     int               `yaml:"cooldownSec"`
	MaxRunes        int               `yaml:"maxRunes"`
	MutedCharacters []int64           `yaml:"mutedCharacters"`
	Schedule        []scheduledNotice `yaml:"schedule"`
}

type scheduledNotice struct {
	EverySec int    `yaml:"everySec"`
	Text     string `yaml:"text"`
	next     time.Time
}

func validNotice(text string, limit int) bool {
	return strings.TrimSpace(text) != "" && utf8.RuneCountInString(text) <= limit && strings.IndexFunc(text, func(r rune) bool {
		return unicode.IsControl(r) || unicode.Is(unicode.Zl, r) || unicode.Is(unicode.Zp, r)
	}) < 0
}

func LoadAnnouncements(path string) (AnnounceConfig, error) {
	var c AnnounceConfig
	if err := readYAML(path, &c); err != nil {
		return c, err
	}
	if c.CooldownSec < 1 || c.CooldownSec > 86400 || c.MaxRunes < 1 || c.MaxRunes > maxChatRunes {
		return c, fmt.Errorf("invalid horn limits in %s", path)
	}
	for i, s := range c.Schedule {
		if s.EverySec < 1 || s.EverySec > 31536000 || !validNotice(s.Text, maxChatRunes) {
			return c, fmt.Errorf("invalid schedule[%d] in %s", i, path)
		}
	}
	return c, nil
}

// Only the shared default world's loop advances the schedule. Skip missed periods.
func (c *AnnounceConfig) tick(now time.Time, publish func(string, string)) {
	for i := range c.Schedule {
		s := &c.Schedule[i]
		if now.Before(s.next) {
			continue
		}
		if !s.next.IsZero() {
			publish(s.Text, "announcement")
		}
		s.next = now.Add(time.Duration(s.EverySec) * time.Second)
	}
}

func (c *AnnounceConfig) muted(id int64) bool { return slices.Contains(c.MutedCharacters, id) }

func (w *World) chatError(e *Entity, text string) {
	w.send(e, proto.CmdS2CSysNotice, 0, proto.SysNotice{Kind: "chat_error", Text: text})
}

// Commit the bag and deadline in one character snapshot before any broadcast.
func (w *World) useHorn(e *Entity, text string, now time.Time) string {
	c := &w.realm.announcements
	if !validNotice(text, c.MaxRunes) {
		return fmt.Sprintf("喇叭限单行 %d 字", c.MaxRunes)
	}
	if left := e.HornReadyMS - now.UnixMilli(); left > 0 {
		return fmt.Sprintf("喇叭冷却中，还需 %d 秒", (left+999)/1000)
	}
	next := *e
	if tpl, ok := w.itemTpl(hornID); !ok || tpl.Type != "horn" || !consumeOne(&next, hornID) {
		return "缺少小喇叭，可在商店购买"
	}
	next.HornReadyMS = now.Add(time.Duration(c.CooldownSec) * time.Second).UnixMilli()
	if err := w.persistBag(&next); err != nil {
		return "保存失败，请重试"
	}
	*e = next
	return ""
}

func (r *Realm) adminAnnounce(w http.ResponseWriter, req *http.Request) {
	if req.Method != http.MethodPost {
		http.Error(w, "method not allowed", 405)
		return
	}
	var body struct {
		Text string `json:"text"`
	}
	dec := json.NewDecoder(http.MaxBytesReader(w, req.Body, 4096))
	dec.DisallowUnknownFields()
	if dec.Decode(&body) != nil || dec.Decode(new(any)) != io.EOF || !validNotice(body.Text, maxChatRunes) {
		http.Error(w, "expected one single-line text (1-140 characters)", 400)
		return
	}
	r.Announce(strings.TrimSpace(body.Text), "gm")
	w.WriteHeader(http.StatusNoContent)
}
