package game

import (
	"slices"

	"mirserver/internal/proto"
)

// Guide objective types tracked in QuestState.Counts (kill still uses Kills).
const (
	guideMove     = "move"
	guideAttack   = "attack"
	guideSkill    = "skill"
	guidePickup   = "pickup"
	guideEquip    = "equip"
	guideAddStat  = "add_stat"
	guideEnhance  = "enhance"
	guideTeleport = "teleport"
	guideEvent    = "event"
)

var guideObjectiveTypes = map[string]bool{
	guideMove: true, guideAttack: true, guideSkill: true, guidePickup: true,
	guideEquip: true, guideAddStat: true, guideEnhance: true, guideTeleport: true,
	guideEvent: true,
}

func isGuideObjective(typ string) bool { return guideObjectiveTypes[typ] }

// startGuideQuests auto-accepts AutoStart quests for a brand-new character.
func (w *World) startGuideQuests(e *Entity) {
	if e == nil || w == nil || w.content == nil {
		return
	}
	if e.Quests == nil {
		e.Quests = map[int]*QuestState{}
	}
	ids := make([]int, 0, len(w.content.Quests))
	for id, q := range w.content.Quests {
		if q.AutoStart && q.Requires == 0 {
			ids = append(ids, id)
		}
	}
	slices.Sort(ids)
	for _, id := range ids {
		if e.Quests[id] != nil {
			continue
		}
		e.Quests[id] = &QuestState{Kills: map[int]int{}, Counts: map[string]int{}}
	}
}

// unlockNextGuide accepts every quest whose Requires equals completedID.
func (w *World) unlockNextGuide(e *Entity, completedID int) {
	if e == nil || w == nil || w.content == nil || completedID <= 0 {
		return
	}
	if e.Quests == nil {
		e.Quests = map[int]*QuestState{}
	}
	ids := make([]int, 0)
	for id, q := range w.content.Quests {
		if q.Requires == completedID {
			ids = append(ids, id)
		}
	}
	slices.Sort(ids)
	for _, id := range ids {
		if e.Quests[id] != nil {
			continue
		}
		e.Quests[id] = &QuestState{Kills: map[int]int{}, Counts: map[string]int{}}
	}
}

// advanceGuide bumps progress for non-kill objectives and auto-completes
// ready AutoComplete quests, unlocking the next link in the chain.
func (w *World) advanceGuide(e *Entity, action string) {
	if e == nil || e.Kind != "player" || action == "" || w == nil || w.content == nil || len(e.Quests) == 0 {
		return
	}
	if !isGuideObjective(action) {
		return
	}
	changed := false
	completed := []int{}
	for id, st := range e.Quests {
		if st == nil || st.Done {
			continue
		}
		q, ok := w.content.Quests[id]
		if !ok {
			continue
		}
		capN := 0
		for _, obj := range q.Objectives {
			if obj.Type == action && obj.Count > capN {
				capN = obj.Count
			}
		}
		if capN <= 0 {
			continue
		}
		if st.Counts == nil {
			st.Counts = map[string]int{}
		}
		if st.Counts[action] < capN {
			st.Counts[action]++
			changed = true
		}
		if q.AutoComplete && questReady(q, st) {
			res := w.completeQuest(e, id)
			if res.OK {
				completed = append(completed, id)
				changed = true
			}
		}
	}
	if !changed {
		return
	}
	w.send(e, proto.CmdS2CQuestSync, 0, questSyncOf(e))
	if len(completed) > 0 {
		w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
		w.send(e, proto.CmdS2CAttrSync, 0, w.attrSyncOf(e))
	}
}

func guideActionForSkill(skillID int) string {
	if skillID == 0 {
		return guideAttack
	}
	return guideSkill
}
