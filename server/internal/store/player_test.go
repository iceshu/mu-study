package store

import (
	"context"
	"errors"
	"testing"
)

func TestMemoryPlayerRoundTrip(t *testing.T) {
	ctx := context.Background()
	st := NewMemory()
	if _, err := st.LoadPlayer(ctx, 1); !errors.Is(err, ErrNotFound) {
		t.Fatalf("missing: %v", err)
	}
	row := PlayerData{
		AccountID: 7,
		Name:      "hero",
		Class:     1,
		Level:     4,
		Exp:       12,
		HP:        40,
		MP:        11,
		Gold:      80,
		X:         9,
		Y:         8,
		MapID:     "newbie",
		Inventory: []InvSlot{{Slot: 3, TplID: 101, Count: 2}},
		Equipment: []EquipSlot{{Slot: "weapon", TplID: 1}, {Slot: "armor", TplID: 2}},
	}
	if err := st.SavePlayer(ctx, row); err != nil {
		t.Fatal(err)
	}
	row.Inventory[0].Count = 99
	row.Gold = 1
	got, err := st.LoadPlayer(ctx, 7)
	if err != nil {
		t.Fatal(err)
	}
	if got.Name != "hero" || got.Level != 4 || got.Gold != 80 || got.HP != 40 || len(got.Inventory) != 1 || got.Inventory[0].Count != 2 {
		t.Fatalf("load %+v", got)
	}
	if len(got.Equipment) != 2 || got.Equipment[0].TplID != 1 {
		t.Fatalf("gear %+v", got.Equipment)
	}
	got.Inventory[0].Count = 1
	again, err := st.LoadPlayer(ctx, 7)
	if err != nil || again.Inventory[0].Count != 2 {
		t.Fatalf("store alias %+v %v", again, err)
	}
	if err := st.SavePlayer(ctx, PlayerData{AccountID: 0}); err == nil {
		t.Fatal("account 0 was stored")
	}
}


func TestMemoryListPlayers(t *testing.T) {
	ctx := context.Background()
	st := NewMemory()
	if rows, err := st.ListPlayers(ctx); err != nil || len(rows) != 0 {
		t.Fatalf("empty %+v %v", rows, err)
	}
	for _, row := range []PlayerData{
		{AccountID: 1, Name: "a", Level: 2, Exp: 3, Class: 1},
		{AccountID: 2, Name: "b", Level: 9, Exp: 1, Class: 2},
	} {
		if err := st.SavePlayer(ctx, row); err != nil {
			t.Fatal(err)
		}
	}
	rows, err := st.ListPlayers(ctx)
	if err != nil || len(rows) != 2 {
		t.Fatalf("list %+v %v", rows, err)
	}
	byID := map[int64]PlayerData{}
	for _, r := range rows {
		byID[r.AccountID] = r
	}
	if byID[1].Name != "a" || byID[2].Level != 9 {
		t.Fatalf("rows %+v", rows)
	}
	rows[0].Level = 99
	again, err := st.LoadPlayer(ctx, rows[0].AccountID)
	if err != nil || again.Level == 99 {
		t.Fatalf("list aliased store %+v %v", again, err)
	}
}
