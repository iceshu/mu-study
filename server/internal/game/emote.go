package game

import (
	"context"
	"fmt"
	"slices"
	"strings"
	"time"

	"mirserver/internal/proto"
)

type EmoteConfig struct {
	Wheel   []string `yaml:"wheel"`
	Blocked []string `yaml:"blocked"`
}

func LoadEmotes(path string) (EmoteConfig, error) {
	var c EmoteConfig
	if err := readYAML(path, &c); err != nil {
		return c, err
	}
	if len(c.Wheel) != 8 {
		return c, fmt.Errorf("expected eight wheel entries in %s", path)
	}
	for i, word := range c.Blocked {
		word = strings.TrimSpace(word)
		if word == "" {
			return c, fmt.Errorf("empty blocked word in %s", path)
		}
		c.Blocked[i] = strings.ToLower(word)
	}
	for i, text := range c.Wheel {
		if !validNotice(text, 4) || slices.Contains(c.Wheel[:i], text) || c.blocked(text) {
			return c, fmt.Errorf("invalid wheel entry %d in %s", i, path)
		}
	}
	return c, nil
}
func (c EmoteConfig) allowed(text string) bool { return slices.Contains(c.Wheel, text) }
func (c EmoteConfig) blocked(text string) bool {
	text = strings.ToLower(text)
	for _, word := range c.Blocked {
		if strings.Contains(text, word) {
			return true
		}
	}
	return false
}
func (w *World) emoteConfig() EmoteConfig {
	if w.realm == nil {
		return EmoteConfig{}
	}
	return w.realm.emotes
}
func (w *World) emoteRecipients(e *Entity) []*Entity {
	var skip map[int64]bool
	if w.realm != nil {
		skip = w.realm.friends.exclusions(e.AccountID)
	}
	var out []*Entity
	for _, id := range w.grid.Neighbors9(e.X, e.Y) {
		if t := w.entities[id]; t != nil && t.Kind == "player" && !skip[t.AccountID] {
			out = append(out, t)
		}
	}
	return out
}

// Only acknowledge a committed character snapshot, never broadcast slot edits.
func (w *World) savePhrase(e *Entity, q proto.ChatReq, now time.Time) {
	if e == nil || q.Slot < 1 || q.Slot > len(e.QuickPhrases) || !e.acceptChat(q.Text, now) {
		return
	}
	text := strings.TrimSpace(q.Text)
	if !validNotice(text, 24) || w.emoteConfig().blocked(text) {
		w.chatError(e, "快捷语须为 1–24 字且不含屏蔽词")
		return
	}
	data := w.snapshotPlayer(e)
	data.QuickPhrases[q.Slot-1] = text
	if w.players == nil || w.players.SavePlayer(context.Background(), data) != nil {
		w.chatError(e, "快捷语保存失败")
		return
	}
	e.QuickPhrases = data.QuickPhrases
	w.send(e, proto.CmdS2CChat, 0, proto.ChatMsg{Channel: "phrase", Slot: q.Slot, Text: text, FromID: e.ID})
}
