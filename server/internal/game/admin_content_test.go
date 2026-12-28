package game

import (
	"bytes"
	"encoding/json"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func tableRequest(r *Realm, dir, method, table, query string, body any) *httptest.ResponseRecorder {
	var b bytes.Buffer
	if body != nil {
		json.NewEncoder(&b).Encode(body)
	}
	req := httptest.NewRequest(method, "/admin/api/"+table+query, &b)
	req.Header.Set("Authorization", "Bearer test-token")
	out := httptest.NewRecorder()
	r.AdminHandler("test-token", filepath.Join(dir, "npcs.yaml")).ServeHTTP(out, req)
	return out
}

// onlinePlayer puts a session-less player into w and returns its id.
func onlinePlayer(t *testing.T, w *World, class int, weapon int) int64 {
	t.Helper()
	var id int64
	callWorld(t, w, func(w *World) error {
		e := &Entity{ID: w.allocID(), Kind: "player", Class: class, Level: 1, SpawnIdx: -1, Equip: map[string]Item{}}
		if weapon != 0 {
			e.Equip["weapon"] = Item{TplID: weapon, Count: 1}
		}
		w.entities[e.ID] = e
		w.recompute(e, true)
		id = e.ID
		return nil
	})
	return id
}

func TestAdminSkillEditHotReloads(t *testing.T) {
	r, npcPath := adminFixture(t)
	dir := filepath.Dir(npcPath)
	path := filepath.Join(dir, "skills.yaml")
	original, _ := os.ReadFile(path)
	before := r.currentContent()
	sk := before.Skills[101]
	sk.CDMs += 250
	out := tableRequest(r, dir, "PUT", "skills", "", sk)
	if out.Code != 200 {
		t.Fatalf("put %d %s", out.Code, out.Body.String())
	}
	now := r.currentContent()
	if now == before || now.Skills[101].CDMs != sk.CDMs {
		t.Fatalf("live skill cd %d want %d", now.Skills[101].CDMs, sk.CDMs)
	}
	if now.CatalogVersion() == before.CatalogVersion() {
		t.Fatal("catalog version unchanged")
	}
	if bak, _ := os.ReadFile(path + ".bak"); !bytes.Equal(bak, original) {
		t.Fatal("backup is not previous revision")
	}
	disk, err := LoadContent(dir)
	if err != nil {
		t.Fatal(err)
	}
	if disk.Skills[101].CDMs != sk.CDMs || disk.CatalogVersion() != now.CatalogVersion() {
		t.Fatal("disk and live content differ")
	}
	written, _ := os.ReadFile(path)
	if !strings.HasPrefix(string(written), strings.SplitN(string(original), "\n", 2)[0]) {
		t.Fatal("header comment lost")
	}
	w := r.World(r.defaultMap)
	callWorld(t, w, func(w *World) error {
		if w.content != now {
			t.Error("world kept old content")
		}
		return nil
	})
	// GET reflects the edit.
	var got []SkillTpl
	get := tableRequest(r, dir, "GET", "skills", "", nil)
	if err := json.Unmarshal(get.Body.Bytes(), &got); err != nil || len(got) != len(now.Skills) {
		t.Fatalf("get %d %s", get.Code, get.Body.String())
	}
}

func TestAdminRejectsInvalidEditWithoutTouchingDisk(t *testing.T) {
	r, npcPath := adminFixture(t)
	dir := filepath.Dir(npcPath)
	path := filepath.Join(dir, "classes.yaml")
	original, _ := os.ReadFile(path)
	before := r.currentContent()
	cl := before.Classes[1]
	cl.Skills = append(cl.Skills, 9999)
	out := tableRequest(r, dir, "PUT", "classes", "", cl)
	if out.Code != 400 || !strings.Contains(out.Body.String(), "unknown skill 9999") {
		t.Fatalf("got %d %s", out.Code, out.Body.String())
	}
	if after, _ := os.ReadFile(path); !bytes.Equal(after, original) {
		t.Fatal("rejected edit reached disk")
	}
	if r.currentContent() != before {
		t.Fatal("rejected edit published")
	}
	for _, tc := range []struct {
		method, query string
		body          any
		code          int
	}{
		{"POST", "", before.Classes[1], 400},
		{"PUT", "", ClassTpl{ID: 77, Key: "x", Name: "x"}, 404},
		{"DELETE", "", nil, 400},
		{"PATCH", "", nil, 405},
	} {
		if out := tableRequest(r, dir, tc.method, "classes", tc.query, tc.body); out.Code != tc.code {
			t.Errorf("%s %d want %d: %s", tc.method, out.Code, tc.code, out.Body.String())
		}
	}
}

func TestAdminClassLifecycleAndInUse(t *testing.T) {
	r, npcPath := adminFixture(t)
	dir := filepath.Dir(npcPath)
	w := r.World(r.defaultMap)
	onlinePlayer(t, w, 2, 0)
	if out := tableRequest(r, dir, "DELETE", "classes", "?id=2", nil); out.Code != 409 {
		t.Fatalf("delete in-use class %d %s", out.Code, out.Body.String())
	}
	nc := ClassTpl{ID: 77, Key: "summoner", Name: "召唤师", Str: 15, Agi: 20, Vit: 18, Ene: 28, BaseHP: 70, HPPerVit: 2, BaseMP: 50, MPPerEne: 1.5, MatkFromEne: true, Skills: []int{0}}
	if out := tableRequest(r, dir, "POST", "classes", "", nc); out.Code != 200 {
		t.Fatalf("create %d %s", out.Code, out.Body.String())
	}
	if !r.HasClass(77) {
		t.Fatal("new class not live")
	}
	disk, err := LoadContent(dir)
	if err != nil {
		t.Fatal(err)
	}
	if got := disk.Classes[77]; got.Key != "summoner" || got.MPPerEne != 1.5 {
		t.Fatalf("disk class %+v", got)
	}
	if out := tableRequest(r, dir, "DELETE", "classes", "?id=77", nil); out.Code != 200 {
		t.Fatalf("delete %d %s", out.Code, out.Body.String())
	}
	if r.HasClass(77) {
		t.Fatal("deleted class still live")
	}
}

func TestAdminItemEditRecomputesOnlinePlayers(t *testing.T) {
	r, npcPath := adminFixture(t)
	dir := filepath.Dir(npcPath)
	w := r.World(r.defaultMap)
	id := onlinePlayer(t, w, 1, 1)
	var atk0 int
	callWorld(t, w, func(w *World) error { atk0 = w.entities[id].Atk; return nil })
	it := r.currentContent().Items[1]
	if it.AtkMin != 0 || it.AtkMax != 0 {
		it.AtkMax += 10
	} else {
		it.Atk += 10
	}
	if out := tableRequest(r, dir, "PUT", "items", "", it); out.Code != 200 {
		t.Fatalf("put %d %s", out.Code, out.Body.String())
	}
	callWorld(t, w, func(w *World) error {
		if got := w.entities[id].Atk; got != atk0+10 {
			t.Errorf("atk %d want %d", got, atk0+10)
		}
		return nil
	})
	if out := tableRequest(r, dir, "DELETE", "items", "?id=1", nil); out.Code != 409 {
		t.Fatalf("delete worn item %d %s", out.Code, out.Body.String())
	}
}
