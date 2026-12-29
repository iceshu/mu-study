package game

import (
	"bytes"
	"encoding/json"
	"fmt"
	"io"
	"maps"
	"net/http"
	"os"
	"path/filepath"
	"slices"
	"strconv"
	"strings"
	"sync/atomic"
	"time"

	"gopkg.in/yaml.v3"

	"mirserver/internal/proto"
)

// adminTable is one editable config table under /admin/api/.
type adminTable interface {
	serve(r *Realm, w http.ResponseWriter, req *http.Request, dir string)
}

// tableSpec edits one YAML sequence. Every write is validated by loading the
// whole config directory with the candidate file, so disk and live content
// always pass the same rules as a server start.
type tableSpec[T any] struct {
	file, key, noun string
	rows            func(*Content) map[int]T
	id              func(*T) int
	// inUse rejects deleting a row an online player still depends on.
	// Offline saves fall back: unknown classes use the knight curve and
	// unknown items are ignored by gear totals.
	inUse func(e *Entity, id int) bool
}

var adminTables = map[string]adminTable{
	"/admin/api/upgrades": tableSpec[UpgradeRule]{file: "upgrades.yaml", key: "upgrades", noun: "upgrade", rows: func(c *Content) map[int]UpgradeRule { return c.Upgrades }, id: func(t *UpgradeRule) int { return t.ID }},
	"/admin/api/classes": tableSpec[ClassTpl]{
		file: "classes.yaml", key: "classes", noun: "class",
		rows:  func(c *Content) map[int]ClassTpl { return c.Classes },
		id:    func(t *ClassTpl) int { return t.ID },
		inUse: func(e *Entity, id int) bool { return e.Class == id },
	},
	"/admin/api/skills": tableSpec[SkillTpl]{
		file: "skills.yaml", key: "skills", noun: "skill",
		rows: func(c *Content) map[int]SkillTpl { return c.Skills },
		id:   func(t *SkillTpl) int { return t.ID },
	},
	"/admin/api/items": tableSpec[ItemTpl]{
		file: "items.yaml", key: "items", noun: "item",
		rows: func(c *Content) map[int]ItemTpl {
			// Generated templates belong to gems.yaml, never write them to items.yaml.
			rows := make(map[int]ItemTpl)
			for id, it := range c.Items {
				if it.Gem == nil {
					rows[id] = it
				}
			}
			return rows
		},
		id:    func(t *ItemTpl) int { return t.TplID },
		inUse: entityHolds,
	},
	"/admin/api/quests": tableSpec[QuestTpl]{
		file: "quests.yaml", key: "quests", noun: "quest",
		rows: func(c *Content) map[int]QuestTpl { return c.Quests },
		id:   func(t *QuestTpl) int { return t.ID },
	},
}

func entityHolds(e *Entity, tpl int) bool {
	for _, it := range e.Inv {
		if it.TplID == tpl && it.Count > 0 {
			return true
		}
	}
	for _, it := range e.Vault {
		if it.TplID == tpl && it.Count > 0 {
			return true
		}
	}
	for _, it := range e.Equip {
		if it.TplID == tpl {
			return true
		}
	}
	return false
}

func writeJSON(w http.ResponseWriter, v any) {
	w.Header().Set("Content-Type", "application/json")
	_ = json.NewEncoder(w).Encode(v)
}

// decodeOne reads exactly one JSON object with no unknown fields.
func decodeOne(w http.ResponseWriter, req *http.Request, dest any) error {
	dec := json.NewDecoder(http.MaxBytesReader(w, req.Body, 1<<20))
	dec.DisallowUnknownFields()
	if err := dec.Decode(dest); err != nil {
		return err
	}
	if err := dec.Decode(new(any)); err != io.EOF {
		return fmt.Errorf("expected one JSON object")
	}
	return nil
}

func (t tableSpec[T]) serve(r *Realm, w http.ResponseWriter, req *http.Request, dir string) {
	switch req.Method {
	case http.MethodGet:
		cur := r.currentContent()
		if cur == nil {
			http.Error(w, "content unavailable", 503)
			return
		}
		writeJSON(w, sortedValues(t.rows(cur)))
		return
	case http.MethodPut, http.MethodPost, http.MethodDelete:
	default:
		w.Header().Set("Allow", "GET, PUT, POST, DELETE")
		http.Error(w, "method not allowed", 405)
		return
	}
	var row T
	id := 0
	if req.Method == http.MethodDelete {
		id, _ = strconv.Atoi(req.URL.Query().Get("id"))
	} else {
		if err := decodeOne(w, req, &row); err != nil {
			http.Error(w, err.Error(), 400)
			return
		}
		id = t.id(&row)
	}
	if id <= 0 {
		http.Error(w, t.noun+" id required", 400)
		return
	}
	r.npcUpdateMu.Lock()
	defer r.npcUpdateMu.Unlock()
	cur := r.currentContent()
	if cur == nil {
		http.Error(w, "content unavailable", 503)
		return
	}
	rows := maps.Clone(t.rows(cur))
	_, exists := rows[id]
	switch {
	case req.Method == http.MethodPost && exists:
		http.Error(w, fmt.Sprintf("duplicate %s %d", t.noun, id), 400)
		return
	case req.Method != http.MethodPost && !exists:
		http.Error(w, t.noun+" not found", 404)
		return
	}
	if req.Method == http.MethodDelete {
		if t.inUse != nil {
			used, err := r.onlineUse(func(e *Entity) bool { return t.inUse(e, id) })
			if err != nil {
				http.Error(w, err.Error(), 503)
				return
			}
			if used {
				http.Error(w, fmt.Sprintf("%s %d is in use by an online player", t.noun, id), 409)
				return
			}
		}
		delete(rows, id)
	} else {
		rows[id] = row
	}
	path := filepath.Join(dir, t.file)
	original, out, err := renderTable(path, t.key, rows, t.id)
	if err != nil {
		http.Error(w, err.Error(), 500)
		return
	}
	next, err := stageContent(dir, t.file, out)
	if err != nil {
		http.Error(w, err.Error(), 400)
		return
	}
	if err = commitTable(path, original, out); err != nil {
		http.Error(w, err.Error(), 500)
		return
	}
	if err = r.swapContent(next); err != nil {
		http.Error(w, err.Error(), 503)
		return
	}
	if req.Method == http.MethodDelete {
		writeJSON(w, map[string]int{"id": id})
		return
	}
	writeJSON(w, t.rows(next)[id])
}

// stageContent loads the config directory with file replaced by data, in a
// private copy, so a rejected edit never touches the live directory.
func stageContent(dir, file string, data []byte) (*Content, error) {
	tmp, err := os.MkdirTemp("", "mu-content-*")
	if err != nil {
		return nil, err
	}
	defer os.RemoveAll(tmp)
	entries, err := os.ReadDir(dir)
	if err != nil {
		return nil, err
	}
	for _, e := range entries {
		if !e.Type().IsRegular() || !strings.HasSuffix(e.Name(), ".yaml") {
			continue
		}
		b, err := os.ReadFile(filepath.Join(dir, e.Name()))
		if err != nil {
			return nil, err
		}
		if err = os.WriteFile(filepath.Join(tmp, e.Name()), b, 0o600); err != nil {
			return nil, err
		}
	}
	if err = os.WriteFile(filepath.Join(tmp, file), data, 0o600); err != nil {
		return nil, err
	}
	return LoadContent(tmp)
}

// swapContent hot-reloads every world: new worlds and HTTP handlers see next,
// online players get recomputed stats, skills and bag, and clients are told
// to refetch the catalog. Monsters, spawns and NPC entities stay in place.
// Caller holds npcUpdateMu.
func (r *Realm) swapContent(next *Content) error {
	r.contentMu.Lock()
	prev := r.content
	r.content = next
	r.contentMu.Unlock()
	err := r.eachWorldSync("committed but push failed", func(w *World) { w.useLiveContent(next) })
	if prev.CatalogVersion() != next.CatalogVersion() {
		r.broadcast(proto.CmdS2CContentChanged, proto.ContentChanged{Version: next.CatalogVersion()})
	}
	return err
}

// useLiveContent runs on the world goroutine.
func (w *World) useLiveContent(c *Content) {
	w.content = c
	for _, e := range w.entities {
		if e.Kind != "player" {
			continue
		}
		w.recompute(e, false)
		w.send(e, proto.CmdS2CAttrSync, 0, w.attrSyncOf(e))
		w.send(e, proto.CmdS2CSkillSync, 0, skillSyncOf(w, e))
		w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
	}
}

// onlineUse reports whether any online player matches pred.
func (r *Realm) onlineUse(pred func(*Entity) bool) (bool, error) {
	var used atomic.Bool
	err := r.eachWorldSync("in-use check failed", func(w *World) {
		for _, e := range w.entities {
			if e.Kind == "player" && pred(e) {
				used.Store(true)
				return
			}
		}
	})
	return used.Load(), err
}

// eachWorldSync runs fn on every world queue and waits up to 3s for all of
// them. It reports queue acknowledgement, not socket delivery.
func (r *Realm) eachWorldSync(prefix string, fn func(*World)) error {
	type pending struct {
		w   *World
		ack chan struct{}
	}
	var all []pending
	for _, w := range r.allWorlds() {
		ack := make(chan struct{})
		all = append(all, pending{w, ack})
		w.post(func(w *World) {
			fn(w)
			close(ack)
		})
	}
	timer := time.NewTimer(3 * time.Second)
	defer timer.Stop()
	for _, p := range all {
		select {
		case <-p.ack:
		case <-p.w.quit:
			return fmt.Errorf("%s: world %s stopped", prefix, p.w.mapID)
		case <-timer.C:
			return fmt.Errorf("%s: world %s acknowledgement timeout", prefix, p.w.mapID)
		}
	}
	return nil
}

// persistTable rewrites one YAML sequence and keeps the previous file as .bak.
func persistTable[T any](path, key string, rows map[int]T, id func(*T) int) error {
	original, out, err := renderTable(path, key, rows, id)
	if err != nil {
		return err
	}
	return commitTable(path, original, out)
}

// renderTable edits only the key sequence of path. Existing entries keep
// their comments, order and unchanged nodes; new entries go last, sorted by
// id. Zero-valued fields are not added, matching hand-written configs.
// A missing file starts as an empty sequence.
func renderTable[T any](path, key string, rows map[int]T, id func(*T) int) (original, out []byte, err error) {
	original, err = os.ReadFile(path)
	if os.IsNotExist(err) {
		original, err = nil, nil
	}
	if err != nil {
		return nil, nil, err
	}
	src := original
	if len(bytes.TrimSpace(src)) == 0 {
		src = []byte(key + ": []\n")
	}
	var doc yaml.Node
	if err = yaml.Unmarshal(src, &doc); err != nil {
		return nil, nil, err
	}
	if len(doc.Content) != 1 || doc.Content[0].Kind != yaml.MappingNode {
		return nil, nil, fmt.Errorf("invalid %s YAML document", key)
	}
	var seq *yaml.Node
	root := doc.Content[0]
	for i := 0; i+1 < len(root.Content); i += 2 {
		if root.Content[i].Value == key {
			seq = root.Content[i+1]
		}
	}
	if seq == nil || seq.Kind != yaml.SequenceNode {
		return nil, nil, fmt.Errorf("%s YAML has no %s sequence", key, key)
	}
	seq.Style &^= yaml.FlowStyle
	seen := map[int]bool{}
	entries := []*yaml.Node{}
	for _, entry := range seq.Content {
		var old T
		if err = entry.Decode(&old); err != nil {
			return nil, nil, err
		}
		n, ok := rows[id(&old)]
		if !ok {
			continue
		}
		seen[id(&n)] = true
		var fresh yaml.Node
		if err = fresh.Encode(n); err != nil {
			return nil, nil, err
		}
		for i := 0; i+1 < len(fresh.Content); i += 2 {
			k, val := fresh.Content[i], fresh.Content[i+1]
			found := false
			for j := 0; j+1 < len(entry.Content); j += 2 {
				if entry.Content[j].Value != k.Value {
					continue
				}
				found = true
				prev := entry.Content[j+1]
				// Preserve unchanged nodes (including sequence-item comments).
				if !sameNode(prev, val) {
					val.HeadComment = prev.HeadComment
					val.LineComment = prev.LineComment
					val.FootComment = prev.FootComment
					entry.Content[j+1] = val
				}
				break
			}
			if !found && !zeroNode(val) {
				entry.Content = append(entry.Content, k, val)
			}
		}
		entries = append(entries, entry)
	}
	ids := []int{}
	for i := range rows {
		if !seen[i] {
			ids = append(ids, i)
		}
	}
	slices.Sort(ids)
	for _, i := range ids {
		node := new(yaml.Node)
		if err = node.Encode(rows[i]); err != nil {
			return nil, nil, err
		}
		kept := node.Content[:0]
		for j := 0; j+1 < len(node.Content); j += 2 {
			if !zeroNode(node.Content[j+1]) {
				kept = append(kept, node.Content[j], node.Content[j+1])
			}
		}
		node.Content = kept
		entries = append(entries, node)
	}
	seq.Content = entries
	var buf bytes.Buffer
	enc := yaml.NewEncoder(&buf)
	enc.SetIndent(2)
	if err = enc.Encode(&doc); err != nil {
		return nil, nil, err
	}
	if err = enc.Close(); err != nil {
		return nil, nil, err
	}
	return original, buf.Bytes(), nil
}

func sameNode(a, b *yaml.Node) bool {
	var x, y any
	_ = a.Decode(&x)
	_ = b.Decode(&y)
	xa, _ := json.Marshal(x)
	yb, _ := json.Marshal(y)
	return bytes.Equal(xa, yb)
}

func zeroNode(n *yaml.Node) bool {
	var v any
	if err := n.Decode(&v); err != nil {
		return false
	}
	switch x := v.(type) {
	case nil:
		return true
	case bool:
		return !x
	case int:
		return x == 0
	case float64:
		return x == 0
	case string:
		return x == ""
	case []any:
		return len(x) == 0
	case map[string]any:
		return len(x) == 0
	}
	return false
}

// commitTable installs original as path.bak, then out as path, each
// atomically. A file created from nothing gets no backup.
func commitTable(path string, original, out []byte) error {
	mode := os.FileMode(0o644)
	info, err := os.Stat(path)
	switch {
	case err == nil:
		mode = info.Mode().Perm()
	case !os.IsNotExist(err):
		return err
	}
	if err == nil {
		backupInfo, berr := os.Lstat(path + ".bak")
		if berr == nil && !backupInfo.Mode().IsRegular() {
			return fmt.Errorf("%s backup is not a regular file", filepath.Base(path))
		}
		if berr != nil && !os.IsNotExist(berr) {
			return berr
		}
		if err = atomicWrite(path+".bak", original, mode); err != nil {
			return err
		}
	}
	return atomicWrite(path, out, mode)
}

// atomicWrite syncs and closes a sibling temporary file before renaming it.
func atomicWrite(path string, data []byte, mode os.FileMode) error {
	tmp, err := os.CreateTemp(filepath.Dir(path), ".admin-*.yaml")
	if err != nil {
		return err
	}
	name := tmp.Name()
	defer os.Remove(name)
	if err = tmp.Chmod(mode); err == nil {
		_, err = tmp.Write(data)
	}
	if err == nil {
		err = tmp.Sync()
	}
	closeErr := tmp.Close()
	if err == nil {
		err = closeErr
	}
	if err != nil {
		return err
	}
	return os.Rename(name, path)
}
