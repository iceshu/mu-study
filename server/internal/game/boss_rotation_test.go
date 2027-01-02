package game

import (
	"testing"
	"time"

	"mirserver/internal/proto"
)

func TestRotationContributionIndependentOfRank(t *testing.T) {
	d := contestFixture(t)
	now := time.Date(2090, 2, 1, 12, 30, 0, 0, shanghai)
	for i, want := range [][]int{{201, 202, 203}, {202, 204, 205}, {203, 205, 207}} {
		start := now.Add([]time.Duration{0, 8 * time.Hour, 24 * time.Hour}[i]).UnixMilli()
		res := contestResult{Encounter: &proto.BossSlot{StartMS: start}, Killer: 1}
		for j, damage := range []int{20000, 19999, 5000, 4999, 500, 499} {
			res.Players = append(res.Players, contender{ID: int64(j + 1), Damage: damage})
		}
		mails := d.mails(res)
		if len(mails) != 5 {
			t.Fatal(mails)
		}
		for j, k := range []int{2, 1, 1, 0, 0} {
			a := mails[j].Attachments
			if len(a) != []int{5, 4, 4, 3, 3}[j] || a[len(a)-2].TplID != want[k] || a[len(a)-2].Count != 1 {
				t.Fatalf("slot %d rank %d: %+v", i, j+1, a)
			}
		}
		res.Killer = 0
		if len(d.mails(res)) != 0 {
			t.Fatal("withdrawal awarded loot")
		}
	}
}

func TestRotationConfigRejected(t *testing.T) {
	for _, mutate := range []func([]bossVariant){
		func(v []bossVariant) { v[1] = v[0] },
		func(v []bossVariant) { v[0].Loot = nil },
		func(v []bossVariant) { v[0].Loot[0].Damage++ },
		func(v []bossVariant) { v[0].Loot[2].Damage = v[0].Loot[1].Damage },
		func(v []bossVariant) { v[0].Loot[0].Item = 0 },
	} {
		d := contestFixture(t)
		mutate(d.Rotation)
		if d.validateRotation() == nil {
			t.Fatal(d.Rotation)
		}
	}
}
