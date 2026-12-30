package game

import (
	"mirserver/internal/proto"
	"testing"
	"time"
)

func TestChainProgression(t *testing.T) {
	w := &World{content: loadTestContent(t)}
	e := &Entity{Kind: "player", Level: 50}
	now := time.Now()
	total := w.content.Chain.Bonus
	if !w.chainEnabled() {
		t.Fatal("missing chain")
	}
	for i, r := range w.content.Chain.Rings {
		req := proto.ChainReq{Action: "claim", Date: dailyDate(now), Ring: i + 1}
		if _, ok := w.chainAction(e, req, now); ok || w.advanceChain(e, "other", now) {
			t.Fatal("premature")
		}
		for j := 0; j < r.Target; j++ {
			if !w.advanceChain(e, r.Kind, now) {
				t.Fatal(i, j)
			}
		}
		if w.advanceChain(e, r.Kind, now) {
			t.Fatal("overflow")
		}
		if msg, ok := w.chainAction(e, req, now); !ok || e.chain.Done != i+1 || e.chain.Count != 0 {
			t.Fatal(i, msg)
		}
		if _, ok := w.chainAction(e, req, now); ok {
			t.Fatal("duplicate")
		}
		total += r.Gold
	}
	if e.Gold != total || w.advanceChain(e, "kill", now) {
		t.Fatal(e.Gold, total)
	}
}

func TestChainSkipReset(t *testing.T) {
	w := &World{content: loadTestContent(t)}
	cost := w.content.Chain.Skip
	e := &Entity{Kind: "player", Level: 50, Gold: cost - 1}
	now := time.Date(2026, 1, 1, 23, 59, 59, 0, shanghai)
	req := proto.ChainReq{Action: "skip", Ring: 1, Date: dailyDate(now)}
	if _, ok := w.chainAction(e, req, now); ok || e.Gold != cost-1 {
		t.Fatal("underfunded")
	}
	e.Gold = cost
	if _, ok := w.chainAction(e, req, now); !ok || e.Gold != 0 || e.chain.Skipped != 1 || e.chain.Done != 1 {
		t.Fatal("skip")
	}
	restored := &Entity{Kind: "player"}
	w.applyPlayerData(restored, w.snapshotPlayer(e))
	if restored.chain != e.chain {
		t.Fatal("persistence")
	}
	restored.chain.Done = 9
	last := w.content.Chain.Rings[9]
	restored.chain.Count = last.Target
	if _, ok := w.chainAction(restored, proto.ChainReq{Action: "claim", Ring: 10, Date: req.Date}, now); !ok || restored.Gold != last.Gold {
		t.Fatal("skip bonus")
	}
	restored.Gold = cost
	if _, ok := w.chainAction(restored, req, now.Add(time.Second)); ok || restored.chain.Done != 0 || restored.chain.Skipped != 0 || restored.Gold != cost || restored.chain.Date == req.Date {
		t.Fatal("midnight replay")
	}
}
