package game

import "testing"

func TestRunewordSocketAndBonus(t *testing.T) {
	w := &World{content: loadTestContent(t)}
	cfg := w.content.Runeword
	e := &Entity{Kind: "player", AccountID: 1, Level: 10, Equip: map[string]Item{"weapon": {TplID: 1, Count: 1, Exc: []string{"add:1"}}}}
	w.recompute(e, true)
	atk, lo, magic, def := e.Atk, e.DmgMin, e.Matk, e.Def
	e.Inv[0] = Item{TplID: essenceID, Count: 6 * cfg.Cost}
	request := func(r string) wordRequest {
		return wordRequest{"socket", "weapon", presetKey(e.Equip["weapon"]), r, cfg.Cost}
	}
	first := request("风")
	w.players = failingBagStore{}
	w.inscribe(e, first)
	w.players = nil
	for _, q := range []wordRequest{request("炎风"), request("火"), {Action: "socket", Slot: "weapon", Token: first.Token, Rune: "风", Cost: 1}} {
		w.inscribe(e, q)
	}
	if e.Inv[0].Count != 6*cfg.Cost || wordSequence(e.Equip["weapon"]) != "" {
		t.Fatal("failed requests changed gear or balance")
	}
	w.inscribe(e, first)
	w.inscribe(e, first)
	w.inscribe(e, request("岩"))
	if e.Inv[0].Count != 4*cfg.Cost || wordSequence(e.Equip["weapon"]) != "风岩" || e.Atk != atk || e.Def != def {
		t.Fatal("stale request or partial bonus")
	}
	w.inscribe(e, request("炎"))
	w.inscribe(e, request("岩"))
	if e.Inv[0].Count != 3*cfg.Cost || e.Atk != atk+8 || e.DmgMin != lo+8 || e.Matk != magic+8 || e.Def != def+6 {
		t.Fatalf("word stats or cap: %+v %v", e.Equip, e.Inv[0])
	}
	saved := w.snapshotPlayer(e).Equipment[0]
	it := w.storedItem(saved.TplID, 1, saved.Level, saved.Exc, saved.Luck)
	if cfg.match(it).Name != "星岚" || len(it.Exc) != 2 {
		t.Fatal("lost option on restore", it)
	}
	q := request("")
	q.Action = "remove"
	w.inscribe(e, q)
	w.inscribe(e, request("岩"))
	if wordSequence(e.Equip["weapon"]) != "风岩岩" || e.Atk != atk || e.Def != def || e.Inv[0].Count != 2*cfg.Cost {
		t.Fatal("wrong sequence gave bonus or refund")
	}
	q = request("")
	q.Action = "remove"
	w.inscribe(e, q)
	e.Inv[0].Count = cfg.Cost - 1
	w.inscribe(e, request("炎"))
	if wordSequence(e.Equip["weapon"]) != "风岩" || e.Inv[0].Count != cfg.Cost-1 {
		t.Fatal("insufficient essence")
	}
}
