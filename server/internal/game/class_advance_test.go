package game

import (
	"path/filepath"
	"slices"
	"testing"
)

func TestClassAdvanceDialog(t *testing.T) {
	c, err := LoadContent(filepath.Join(moduleRoot(t), "configs"))
	if err != nil {
		t.Fatal(err)
	}
	for _, tc := range []struct {
		name  string
		level int
		done  bool
		want  int
	}{
		{"level insufficient", 149, true, 1}, {"quest incomplete", 150, false, 1}, {"success", 150, true, 4},
	} {
		t.Run(tc.name, func(t *testing.T) {
			w := &World{content: c, entities: map[int64]*Entity{99: {ID: 99, Kind: "npc", TplID: 3, X: 10, Y: 10}}}
			e := &Entity{Kind: "player", Class: 1, Level: tc.level, X: 10, Y: 10, Str: 40, Agi: 30, Vit: 50, Ene: 20, FreePoints: 17, Quests: map[int]*QuestState{3: {Done: tc.done}}}
			res := w.talkResult(e, 3)
			if !res.OK || e.Class != tc.want {
				t.Fatalf("dialog=%+v class=%d want=%d", res, e.Class, tc.want)
			}
			if tc.want == 4 {
				cl := classOf(c, 4)
				if cl.ID != 4 {
					t.Fatal("advanced class absent")
				}
				if e.MaxHP != cl.BaseHP+50*cl.HPPerVit || e.FreePoints != 17 || e.Str != 40 {
					t.Fatalf("stats not recomputed or allocated points lost: %+v", e)
				}
				for _, id := range cl.Skills {
					found := false
					for _, sk := range skillSyncOf(w, e).Skills {
						if sk.SkillID == id {
							found = true
						}
					}
					if !found {
						t.Fatalf("missing skill %d", id)
					}
				}
				if !slices.Contains(cl.Skills, 101) {
					t.Fatal("missing knight kit")
				}
				w.talkResult(e, 3)
				if e.Class != 4 {
					t.Fatal("repeat dialog changed class")
				}
			}
		})
	}
	for _, id := range []int{4, 5, 6} {
		cl := classOf(c, id)
		if cl.ID != id {
			t.Errorf("class %d absent", id)
		}
	}
}

func TestAdminClassAdvanceFields(t *testing.T) {
	r, p := adminFixture(t)
	dir := filepath.Dir(p)
	// JSON round trip through the actual table API, including reload validation.
	cl := r.content.Classes[4]
	cl.AdvanceLevel = 151
	out := tableRequest(r, dir, "PUT", "classes", "", cl)
	if out.Code != 200 {
		t.Fatalf("edit %d %s", out.Code, out.Body.String())
	}
	c, err := LoadContent(dir)
	if err != nil {
		t.Fatal(err)
	}
	if got := c.Classes[4]; got.AdvanceFrom != 1 || got.AdvanceLevel != 151 || got.AdvanceQuestID != 3 {
		t.Fatalf("advancement fields not persisted: %+v", got)
	}
	cl.AdvanceQuestID = 999
	if out := tableRequest(r, dir, "PUT", "classes", "", cl); out.Code != 400 {
		t.Fatalf("invalid quest accepted: %d %s", out.Code, out.Body.String())
	}
	cl.AdvanceQuestID = 3
	cl.AdvanceFrom = 999
	if out := tableRequest(r, dir, "PUT", "classes", "", cl); out.Code != 400 {
		t.Fatalf("invalid parent accepted: %d %s", out.Code, out.Body.String())
	}
	// Referenced classes cannot be removed while descendants depend on them.
	if out := tableRequest(r, dir, "DELETE", "classes", "?id=1", nil); out.Code == 200 {
		t.Fatal("deleted advancement parent")
	}
}
