package game

import (
	"bytes"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"reflect"
	"strings"
	"sync"
	"testing"
	"time"

	"mirserver/internal/conf"
)

func adminFixture(t *testing.T) (*Realm, string) {
	t.Helper()
	root := moduleRoot(t)
	dir := t.TempDir()
	files, err := os.ReadDir(filepath.Join(root, "configs"))
	if err != nil {
		t.Fatal(err)
	}
	for _, f := range files {
		if f.IsDir() {
			continue
		}
		b, err := os.ReadFile(filepath.Join(root, "configs", f.Name()))
		if err != nil {
			t.Fatal(err)
		}
		if err = os.WriteFile(filepath.Join(dir, f.Name()), b, 0600); err != nil {
			t.Fatal(err)
		}
	}
	c, err := LoadContent(dir)
	if err != nil {
		t.Fatal(err)
	}
	cfg, err := conf.Load(filepath.Join(root, "configs/server.yaml"))
	if err != nil {
		t.Fatal(err)
	}
	maps, err := LoadMaps(cfg.Maps, root)
	if err != nil {
		t.Fatal(err)
	}
	r, err := NewRealm(RealmOptions{Maps: maps, DefaultMap: cfg.DefaultMap, Content: c, Log: discardLog()})
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(r.Stop)
	return r, filepath.Join(dir, "npcs.yaml")
}
func adminRequest(h http.Handler, method, token string, body any) *httptest.ResponseRecorder {
	var b bytes.Buffer
	if body != nil {
		json.NewEncoder(&b).Encode(body)
	}
	req := httptest.NewRequest(method, "/admin/api/npcs", &b)
	if token != "" {
		req.Header.Set("Authorization", "Bearer "+token)
	}
	out := httptest.NewRecorder()
	h.ServeHTTP(out, req)
	return out
}
func TestAdminNPCAuthAndValidation(t *testing.T) {
	r, path := adminFixture(t)
	before := r.content.SnapshotNPCs()
	original, _ := os.ReadFile(path)
	for _, method := range []string{"GET", "PUT", "POST", "DELETE", "PATCH"} {
		if out := adminRequest(r.AdminHandler("", path), method, "", nil); out.Code != 503 {
			t.Fatalf("disabled %s: %d", method, out.Code)
		}
		for _, token := range []string{"", "wrong"} {
			if out := adminRequest(r.AdminHandler("test-token", path), method, token, before[1]); out.Code != 401 {
				t.Fatalf("unauthorized %s: %d", method, out.Code)
			}
		}
	}
	h := r.AdminHandler("test-token", path)
	shell := httptest.NewRecorder()
	h.ServeHTTP(shell, httptest.NewRequest("GET", "/admin/", nil))
	if shell.Code != 200 || strings.Contains(shell.Body.String(), "test-token") {
		t.Fatal("login shell")
	}
	n := before[1]
	cases := []struct {
		method string
		n      NpcTpl
		want   string
	}{
		{"POST", n, "duplicate npc"},
		{"PUT", func() NpcTpl { v := n; v.Map = "no-map"; return v }(), "unknown map"},
		{"PUT", func() NpcTpl { v := n; v.X = -1; return v }(), "not walkable"},
		{"PUT", func() NpcTpl { v := n; v.Type = "bad"; return v }(), "bad type"},
		{"PUT", NpcTpl{}, "id required"},
		{"DELETE", NpcTpl{ID: 3}, "references unknown npc"},
	}
	for _, tc := range cases {
		out := adminRequest(h, tc.method, "test-token", tc.n)
		if out.Code != 400 || !strings.Contains(out.Body.String(), tc.want) {
			t.Fatalf("%s: %d %s", tc.want, out.Code, out.Body.String())
		}
	}
	if out := adminRequest(h, "PATCH", "test-token", n); out.Code != 405 {
		t.Fatal(out.Code)
	}
	after, _ := os.ReadFile(path)
	if !bytes.Equal(original, after) || !reflect.DeepEqual(before, r.content.SnapshotNPCs()) {
		t.Fatal("invalid/unauthorized mutation")
	}
	if _, err := os.Stat(path + ".bak"); !os.IsNotExist(err) {
		t.Fatal("validation touched backup")
	}
}
func TestAdminNPCCRUDRoundtripAndFailure(t *testing.T) {
	r, path := adminFixture(t)
	original, _ := os.ReadFile(path)
	before := r.content.SnapshotNPCs()
	h := r.AdminHandler("test-token", path)
	n := before[2]
	n.Name = "本地测试仓库"
	n.Dialog = []string{"你好，勇士。", "第二行"}
	n.X++
	out := adminRequest(h, "PUT", "test-token", n)
	if out.Code != 200 {
		t.Fatalf("update %d %s", out.Code, out.Body.String())
	}
	disk, err := LoadContent(filepath.Dir(path))
	if err != nil {
		t.Fatal(err)
	}
	if !reflect.DeepEqual(disk.SnapshotNPCs(), r.content.SnapshotNPCs()) {
		t.Fatal("disk/memory differ")
	}
	if !reflect.DeepEqual(disk.Items, r.content.Items) || !reflect.DeepEqual(disk.Shops, r.content.Shops) || !reflect.DeepEqual(disk.Quests, r.content.Quests) || !reflect.DeepEqual(disk.Monsters, r.content.Monsters) {
		t.Fatal("unrelated content changed")
	}
	if !disk.SnapshotNPCs()[2].Vault {
		t.Fatal("vault lost")
	}
	persisted, _ := os.ReadFile(path)
	if !bytes.Contains(persisted, []byte("# 每个 NPC")) || !bytes.Contains(persisted, []byte("# 勇者大陆城镇")) {
		t.Fatal("Chinese header lost")
	}
	backup, _ := os.ReadFile(path + ".bak")
	if !bytes.Equal(backup, original) {
		t.Fatal("backup not original")
	}
	created := n
	created.ID = 999999 // unused explicit ID must still allocate current max+1
	created.Type = "normal"
	created.ShopID = 0
	created.Vault = false
	created.EventID = "kept-field"
	out = adminRequest(h, "POST", "test-token", created)
	if out.Code != 200 {
		t.Fatalf("create %d %s", out.Code, out.Body.String())
	}
	json.Unmarshal(out.Body.Bytes(), &created)
	max := 0
	for id := range before {
		if id > max {
			max = id
		}
	}
	if created.ID != max+1 {
		t.Fatalf("id %d", created.ID)
	}
	backup, _ = os.ReadFile(path + ".bak")
	if !bytes.Equal(backup, persisted) {
		t.Fatal("create backup is not previous revision")
	}
	beforeDelete, _ := os.ReadFile(path)
	var readback []NpcTpl
	out = adminRequest(h, "GET", "test-token", nil)
	if err = json.Unmarshal(out.Body.Bytes(), &readback); err != nil {
		t.Fatal(err)
	}
	found := false
	for _, v := range readback {
		if v.ID == created.ID {
			found = reflect.DeepEqual(v, created)
		}
	}
	if !found {
		t.Fatal("create readback")
	}
	if out = adminRequest(h, "DELETE", "test-token", NpcTpl{ID: created.ID}); out.Code != 200 {
		t.Fatal(out.Body.String())
	}
	backup, _ = os.ReadFile(path + ".bak")
	if !bytes.Equal(backup, beforeDelete) {
		t.Fatal("delete backup is not previous revision")
	}
	// Use a missing target path to test read failure independently of permissions.
	snapshot := r.content.SnapshotNPCs()
	bad := r.AdminHandler("test-token", filepath.Join(path, "missing"))
	n.Name = "must not publish"
	if out = adminRequest(bad, "PUT", "test-token", n); out.Code != 500 {
		t.Fatalf("failure %d %s", out.Code, out.Body.String())
	}
	if !reflect.DeepEqual(snapshot, r.content.SnapshotNPCs()) {
		t.Fatal("disk failure published")
	}
	// Rename over a directory fails after temp/backup creation.
	target := filepath.Join(filepath.Dir(path), "directory.yaml")
	os.Mkdir(target, 0700)
	if err = persistNPCs(target, snapshot); err == nil {
		t.Fatal("directory write accepted")
	}
}
func TestLiveNPCWorldMutationAndConcurrentReaders(t *testing.T) {
	r, path := adminFixture(t)
	h := r.AdminHandler("test-token", path)
	n, _ := r.content.LookupNPC(1)
	w := r.World(n.Map)
	var oldID int64
	callWorld(t, w, func(w *World) error {
		for _, e := range w.entities {
			if e.Kind == "npc" && e.TplID == n.ID {
				oldID = e.ID
			}
		}
		return nil
	})
	if oldID == 0 {
		t.Fatal("missing original")
	}
	var wg sync.WaitGroup
	done := make(chan struct{})
	wg.Add(1)
	go func() {
		defer wg.Done()
		for {
			select {
			case <-done:
				return
			default:
				r.content.SnapshotNPCs()
				r.content.LookupNPC(1)
			}
		}
	}()
	n.Name = "renamed"
	n.X++
	out := adminRequest(h, "PUT", "test-token", n)
	close(done)
	wg.Wait()
	if out.Code != 200 {
		t.Fatal(out.Body.String())
	}
	callWorld(t, w, func(w *World) error {
		e := w.entities[oldID]
		if e == nil || e.Name != n.Name || e.X != n.X {
			t.Errorf("move lost identity: %+v", e)
		}
		found := false
		for _, id := range w.grid.Neighbors9(n.X, n.Y) {
			if id == oldID {
				found = true
			}
		}
		if !found {
			t.Error("not in new grid")
		}
		return nil
	})
	// Transfer to a different shared map, then delete; source entity must vanish.
	n.Map = "noria"
	n.X, n.Y = r.terrains[n.Map].Spawn()
	out = adminRequest(h, "PUT", "test-token", n)
	if out.Code != 200 {
		t.Fatal(out.Body.String())
	}
	callWorld(t, w, func(w *World) error {
		if w.entities[oldID] != nil {
			t.Error("transfer left source entity")
		}
		return nil
	})
	target := r.World(n.Map)
	callWorld(t, target, func(w *World) error {
		_, tpl, ok := w.findNPC(n.ID)
		if !ok || tpl.Name != n.Name {
			t.Error("transfer dialog catalog missing")
		}
		return nil
	})
	out = adminRequest(h, "DELETE", "test-token", NpcTpl{ID: n.ID})
	if out.Code != 200 {
		t.Fatal(out.Body.String())
	}
	callWorld(t, target, func(w *World) error {
		if _, _, ok := w.findNPC(n.ID); ok {
			t.Error("delete left entity")
		}
		return nil
	})
}
func TestAdminNPCCommittedPushFailure(t *testing.T) {
	r, path := adminFixture(t)
	n, _ := r.content.LookupNPC(1)
	r.World(n.Map).Stop()
	n.Name = "committed while stopped"
	out := adminRequest(r.AdminHandler("test-token", path), "PUT", "test-token", n)
	if out.Code != 503 || !strings.Contains(out.Body.String(), "committed but push failed") {
		t.Fatalf("%d %s", out.Code, out.Body.String())
	}
	disk, err := LoadContent(filepath.Dir(path))
	if err != nil {
		t.Fatal(err)
	}
	got, _ := disk.LookupNPC(n.ID)
	if got.Name != n.Name {
		t.Fatal("not committed")
	}
	got, _ = r.content.LookupNPC(n.ID)
	if got.Name != n.Name {
		t.Fatal("not published")
	}
}

func TestAdminNPCBackupFailureAndFieldComments(t *testing.T) {
	r, path := adminFixture(t)
	original, _ := os.ReadFile(path)
	commented := bytes.Replace(original, []byte("name: 铁匠铺老板"), []byte("name: 铁匠铺老板 # 名字注释"), 1)
	commented = bytes.Replace(commented, []byte("- 新手的斧、杖和弓都在这儿，防具自己去打。"), []byte("- 新手的斧、杖和弓都在这儿，防具自己去打。 # 对话注释"), 1)
	os.WriteFile(path, commented, 0600)
	// A non-file backup blocks persistence before publication.
	os.Mkdir(path+".bak", 0700)
	n, _ := r.content.LookupNPC(1)
	before := r.content.SnapshotNPCs()
	n.Name = "注释测试"
	out := adminRequest(r.AdminHandler("test-token", path), "PUT", "test-token", n)
	if out.Code != 500 || !reflect.DeepEqual(before, r.content.SnapshotNPCs()) {
		t.Fatal("backup failure published", out.Code)
	}
	after, _ := os.ReadFile(path)
	if !bytes.Equal(after, commented) {
		t.Fatal("backup failure modified source")
	}
	os.Remove(path + ".bak")
	out = adminRequest(r.AdminHandler("test-token", path), "PUT", "test-token", n)
	if out.Code != 200 {
		t.Fatal(out.Body.String())
	}
	after, _ = os.ReadFile(path)
	for _, comment := range []string{"# 名字注释", "# 对话注释", "# 每个 NPC"} {
		if !bytes.Contains(after, []byte(comment)) {
			t.Fatal("comment lost", comment)
		}
	}
}
func TestAdminNPCActiveAndConcurrentInstances(t *testing.T) {
	r, path := adminFixture(t)
	h := r.AdminHandler("test-token", path)
	inst, err := r.CreateInstance("bloodcastle", nil)
	if err != nil {
		t.Fatal(err)
	}
	n, _ := r.content.LookupNPC(1)
	n.ID = 0
	n.Type = "normal"
	n.ShopID = 0
	n.Map = "bloodcastle"
	n.X, n.Y = r.terrains[n.Map].Spawn()
	out := adminRequest(h, "POST", "test-token", n)
	if out.Code != 200 {
		t.Fatal(out.Body.String())
	}
	json.Unmarshal(out.Body.Bytes(), &n)
	callWorld(t, inst, func(w *World) error {
		if _, _, ok := w.findNPC(n.ID); !ok {
			t.Error("active instance missed creation")
		}
		return nil
	})
	var wg sync.WaitGroup
	var newer *World
	var createErr error
	wg.Add(1)
	go func() { defer wg.Done(); newer, createErr = r.CreateInstance("bloodcastle", nil) }()
	n.Name = "并发实例新名字"
	out = adminRequest(h, "PUT", "test-token", n)
	wg.Wait()
	if out.Code != 200 || createErr != nil {
		t.Fatal(out.Body.String(), createErr)
	}
	for _, w := range []*World{inst, newer} {
		callWorld(t, w, func(w *World) error {
			e, _, ok := w.findNPC(n.ID)
			if !ok || e.Name != n.Name {
				t.Errorf("instance stale %+v", e)
			}
			return nil
		})
	}
	out = adminRequest(h, "DELETE", "test-token", NpcTpl{ID: n.ID})
	if out.Code != 200 {
		t.Fatal(out.Body.String())
	}
	for _, w := range []*World{inst, newer} {
		callWorld(t, w, func(w *World) error {
			if _, _, ok := w.findNPC(n.ID); ok {
				t.Error("instance deletion missed")
			}
			return nil
		})
	}
}

func TestAdminNPCPushTimeoutThenLatestRevision(t *testing.T) {
	r, path := adminFixture(t)
	w := r.World("lorencia")
	started := make(chan struct{})
	release := make(chan struct{})
	w.post(func(w *World) { close(started); <-release })
	<-started
	released := false
	defer func() {
		if !released {
			close(release)
		}
	}()
	n, _ := r.content.LookupNPC(1)
	n.Name = "timeout committed"
	before := time.Now()
	out := adminRequest(r.AdminHandler("test-token", path), "PUT", "test-token", n)
	if out.Code != 503 || !strings.Contains(out.Body.String(), "acknowledgement timeout") {
		t.Fatalf("%d %s", out.Code, out.Body.String())
	}
	if time.Since(before) > 5*time.Second {
		t.Fatal("timeout not bounded")
	}
	got, _ := r.content.LookupNPC(n.ID)
	if got.Name != n.Name {
		t.Fatal("timeout lost commit")
	}
	close(release)
	released = true
	n.Name = "latest revision"
	out = adminRequest(r.AdminHandler("test-token", path), "PUT", "test-token", n)
	if out.Code != 200 {
		t.Fatal(out.Body.String())
	}
	callWorld(t, w, func(w *World) error {
		e, _, ok := w.findNPC(n.ID)
		if !ok || e.Name != n.Name {
			t.Error("stale queued update won")
		}
		return nil
	})
}
