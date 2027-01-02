package game

import (
	"encoding/json"
	"fmt"
	"math"
	"sort"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
)

const (
	msgNoShop          = "no shop"
	msgNotForSale      = "not for sale"
	msgNotEnoughGold   = "not enough gold"
	msgBadCount        = "bad count"
	msgCannotSell      = "cannot sell"
	msgAlreadyAccepted = "already accepted"
	msgAlreadyDone     = "already done"
	msgNotComplete     = "not complete"
	msgNotAccepted     = "not accepted"
	msgQuestLocked     = "quest locked"
)

// QuestState is progress on one accepted quest. A missing entry means not accepted.
// Kills tracks kill objectives; Counts tracks guide objectives (move/attack/…).
type QuestState struct {
	Kills  map[int]int
	Counts map[string]int
	Done   bool
}

func (w *World) onNpcTalk(sess *net.Session, f proto.Frame) {
	var req proto.NpcTalkReq
	if err := json.Unmarshal(f.Payload, &req); err != nil {
		_ = sess.Send(proto.CmdS2CNpcDialog, f.Seq, proto.NpcDialog{OK: false, Msg: msgBadPayload, Text: []string{}, QuestIDs: []int{}})
		return
	}
	seq, npcID := f.Seq, req.NpcID
	w.post(func(w *World) { w.handleNpcTalk(sess, seq, npcID) })
}

func (w *World) onShopBuy(sess *net.Session, f proto.Frame) {
	var req struct {
		proto.ShopBuyReq
		ExpectedUnit int `json:"expectedUnit"`
	}
	if err := json.Unmarshal(f.Payload, &req); err != nil {
		_ = sess.Send(proto.CmdS2CShopResult, f.Seq, proto.ShopResult{OK: false, Msg: msgBadPayload})
		return
	}
	seq, npcID, tpl, count := f.Seq, req.NpcID, req.TplID, req.Count
	w.post(func(w *World) { w.handleShopBuy(sess, seq, npcID, tpl, count, req.ExpectedUnit) })
}

func (w *World) onShopSell(sess *net.Session, f proto.Frame) {
	var req struct {
		proto.ShopSellReq
		ExpectedUnit int `json:"expectedUnit"`
	}
	if err := json.Unmarshal(f.Payload, &req); err != nil {
		_ = sess.Send(proto.CmdS2CShopResult, f.Seq, proto.ShopResult{OK: false, Msg: msgBadPayload})
		return
	}
	seq, npcID, slot, count := f.Seq, req.NpcID, req.Slot, req.Count
	w.post(func(w *World) { w.handleShopSell(sess, seq, npcID, slot, count, req.ExpectedUnit) })
}

func (w *World) onQuestAccept(sess *net.Session, f proto.Frame) {
	var req proto.QuestIDReq
	if err := json.Unmarshal(f.Payload, &req); err != nil {
		_ = sess.Send(proto.CmdS2CQuestResult, f.Seq, proto.QuestResult{OK: false, Msg: msgBadPayload})
		return
	}
	seq, id := f.Seq, req.QuestID
	w.post(func(w *World) { w.handleQuestAccept(sess, seq, id) })
}

func (w *World) onQuestComplete(sess *net.Session, f proto.Frame) {
	var req proto.QuestIDReq
	if err := json.Unmarshal(f.Payload, &req); err != nil {
		_ = sess.Send(proto.CmdS2CQuestResult, f.Seq, proto.QuestResult{OK: false, Msg: msgBadPayload})
		return
	}
	seq, id := f.Seq, req.QuestID
	w.post(func(w *World) { w.handleQuestComplete(sess, seq, id) })
}

func (w *World) handleNpcTalk(sess *net.Session, seq uint32, npcID int) {
	e := w.playerOf(sess)
	if e == nil {
		sendDialog(sess, seq, proto.NpcDialog{OK: false, Msg: msgNotInGame})
		return
	}
	before := e.Class
	sendDialog(sess, seq, w.talkResult(e, npcID))
	if e.Class != before {
		w.send(e, proto.CmdS2CSkillSync, 0, skillSyncOf(w, e))
		w.afterGearChange(e, "wings")
	}
}

func (w *World) talkResult(e *Entity, npcID int) proto.NpcDialog {
	npc, tpl, ok := w.findNPC(npcID)
	if !ok {
		return proto.NpcDialog{OK: false, Msg: msgNotFound, Text: []string{}, QuestIDs: []int{}}
	}
	if e == nil || chebyshevXY(e.X, e.Y, npc.X, npc.Y) > talkRange {
		return proto.NpcDialog{OK: false, Msg: msgTooFar, Text: []string{}, QuestIDs: []int{}}
	}
	w.storyEvent(e, "talk", tpl.ID)
	text := append([]string{}, tpl.Dialog...)
	if text == nil {
		text = []string{}
	}
	dialog := proto.NpcDialog{
		OK: true, Msg: msgOK, NpcID: tpl.ID, Name: tpl.Name, Text: text,
		HasShop:  tpl.Type == "shop" && tpl.ShopID != 0,
		QuestIDs: w.npcQuestIDs(e, tpl.ID),
		Kind:     tpl.Type,
		EventID:  tpl.EventID,
		HasVault: tpl.Vault,
	}
	if dialog.HasShop {
		dialog.Quotes = w.shopQuotes(tpl.ShopID)
	}
	if tpl.ID == w.content.Economy.NPC {
		dialog.Conversions = w.content.Economy.Recipes
	}
	if tpl.Type == "teleport" && w.realm != nil {
		dialog.Teleports = w.realm.teleportTargets(w.mapID)
	}
	// The completed quest's NPC doubles as the advancement mentor. Reuse
	// the existing dialog protocol; no new command or client action is needed.
	if !e.Dead && w.content != nil {
		for _, cl := range w.content.Classes {
			q, ok := w.content.Quests[cl.AdvanceQuestID]
			if cl.AdvanceFrom != e.Class || !ok || q.NpcID != tpl.ID {
				continue
			}
			st := e.Quests[cl.AdvanceQuestID]
			switch {
			case e.Level < cl.AdvanceLevel:
				dialog.Text = append(dialog.Text, fmt.Sprintf("转职%s需要等级%d。", cl.Name, cl.AdvanceLevel))
			case st == nil || !st.Done:
				dialog.Text = append(dialog.Text, fmt.Sprintf("转职%s需要完成任务：%s。", cl.Name, q.Name))
			default:
				e.Class = cl.ID
				w.recompute(e, false)
				dialog.Text = append(dialog.Text, "转职成功："+cl.Name)
			}
			break
		}
	}
	return dialog
}

func sendDialog(sess *net.Session, seq uint32, msg proto.NpcDialog) {
	if msg.Text == nil {
		msg.Text = []string{}
	}
	if msg.QuestIDs == nil {
		msg.QuestIDs = []int{}
	}
	_ = sess.Send(proto.CmdS2CNpcDialog, seq, msg)
}

func (w *World) handleShopBuy(sess *net.Session, seq uint32, npcID, tplID, count int, expected ...int) {
	e := w.playerOf(sess)
	if e == nil {
		_ = sess.Send(proto.CmdS2CShopResult, seq, proto.ShopResult{OK: false, Msg: msgNotInGame})
		return
	}
	res := w.buyResult(e, npcID, tplID, count, expected...)
	if npc, msg := w.shopNPC(e, npcID); msg == "" {
		res.Quotes = w.shopQuotes(npc.ShopID)
	}
	if res.OK {
		w.savePlayer(e)
	}
	_ = sess.Send(proto.CmdS2CShopResult, seq, res)
	if res.OK {
		w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
	}
}

func (w *World) buyResult(e *Entity, npcID, tplID, count int, expected ...int) proto.ShopResult {
	npc, msg := w.shopNPC(e, npcID)
	if msg != "" {
		return shopResult(e, false, msg)
	}
	if tplID < 0 {
		if count != 1 || tplID == math.MinInt {
			return shopResult(e, false, msgBadCount)
		}
		return w.redeemSale(e, -tplID)
	}
	offer, ok := shopOffer(w.content.Shops[npc.ShopID], tplID)
	if !ok {
		return shopResult(e, false, msgNotForSale)
	}
	if count < 1 || count > 999 {
		return shopResult(e, false, msgBadCount)
	}
	unit := w.shopQuote(tplID, offer.Price).Buy
	if len(expected) > 0 && expected[0] != 0 && expected[0] != unit {
		return shopResult(e, false, "价格已变动，请重新确认")
	}
	if unit <= 0 || unit > math.MaxInt/count || e.Gold < unit*count {
		return shopResult(e, false, msgNotEnoughGold)
	}
	if !w.addItem(e, Item{TplID: tplID, Count: count}) {
		return shopResult(e, false, msgBagFull)
	}
	e.Gold -= unit * count
	w.movePrice(tplID, count)
	res := shopResult(e, true, msgOK)
	res.Unit = unit
	return res
}

func (w *World) handleShopSell(sess *net.Session, seq uint32, npcID, slot, count int, expected ...int) {
	e := w.playerOf(sess)
	if e == nil {
		_ = sess.Send(proto.CmdS2CShopResult, seq, proto.ShopResult{OK: false, Msg: msgNotInGame})
		return
	}
	res := w.sellResult(e, npcID, slot, count, expected...)
	if npc, msg := w.shopNPC(e, npcID); msg == "" {
		res.Quotes = w.shopQuotes(npc.ShopID)
	}
	if res.OK {
		w.savePlayer(e)
	}
	_ = sess.Send(proto.CmdS2CShopResult, seq, res)
	if res.OK {
		w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
	}
}

func (w *World) sellResult(e *Entity, npcID, slot, count int, expected ...int) proto.ShopResult {
	if _, msg := w.shopNPC(e, npcID); msg != "" {
		return shopResult(e, false, msg)
	}
	if slot < 0 || slot >= bagCapacity(e) || slotEmpty(e.Inv[slot]) || count != e.Inv[slot].Count {
		return shopResult(e, false, msgBadCount)
	}
	tpl, ok := w.itemTpl(e.Inv[slot].TplID)
	if !ok || tpl.Price <= 0 {
		return shopResult(e, false, msgCannotSell)
	}
	id := e.Inv[slot].TplID
	unit := w.shopQuote(id, 0).Sell
	if len(expected) > 0 && expected[0] != 0 && expected[0] != unit {
		return shopResult(e, false, "价格已变动，请重新确认")
	}
	if unit <= 0 || count <= 0 || count > stackMax || unit > math.MaxInt/count || e.Gold < 0 {
		return shopResult(e, false, msgBadCount)
	}
	gain := unit * count
	next, ok := addGold(e.Gold, gain)
	if !ok || e.ach.Earned > math.MaxInt-gain {
		return shopResult(e, false, msgBadCount)
	}
	e.recordSale(e.Inv[slot], gain)
	e.buybacks[0].market = w.mapID
	e.buybacks[0].pressureDelta = w.movePrice(id, -count)
	e.Inv[slot] = Item{}
	e.Gold = next
	e.ach.Earned += gain
	res := shopResult(e, true, msgOK)
	res.Unit = unit
	return res
}

func shopResult(e *Entity, ok bool, msg string) proto.ShopResult {
	gold := 0
	if e != nil {
		gold = e.Gold
	}
	return proto.ShopResult{OK: ok, Msg: msg, Gold: gold}
}

func (w *World) handleQuestAccept(sess *net.Session, seq uint32, questID int) {
	e := w.playerOf(sess)
	if e == nil {
		_ = sess.Send(proto.CmdS2CQuestResult, seq, proto.QuestResult{OK: false, Msg: msgNotInGame, QuestID: questID})
		return
	}
	res := w.acceptQuest(e, questID)
	_ = sess.Send(proto.CmdS2CQuestResult, seq, res)
	if res.OK {
		w.send(e, proto.CmdS2CQuestSync, 0, questSyncOf(e))
	}
}

func (w *World) acceptQuest(e *Entity, questID int) proto.QuestResult {
	q, ok := w.questTpl(questID)
	if !ok {
		return proto.QuestResult{OK: false, Msg: msgNotFound, QuestID: questID}
	}
	if e == nil || e.Level < q.MinLevel {
		return proto.QuestResult{OK: false, Msg: msgLevelLow, QuestID: questID}
	}
	if q.Requires > 0 {
		prev := (*QuestState)(nil)
		if e.Quests != nil {
			prev = e.Quests[q.Requires]
		}
		if prev == nil || !prev.Done {
			return proto.QuestResult{OK: false, Msg: msgQuestLocked, QuestID: questID}
		}
	}
	if e.Quests == nil {
		e.Quests = map[int]*QuestState{}
	}
	if st := e.Quests[questID]; st != nil {
		if st.Done {
			return proto.QuestResult{OK: false, Msg: msgAlreadyDone, QuestID: questID}
		}
		return proto.QuestResult{OK: false, Msg: msgAlreadyAccepted, QuestID: questID}
	}
	e.Quests[questID] = &QuestState{Kills: map[int]int{}, Counts: map[string]int{}}
	return proto.QuestResult{OK: true, Msg: msgOK, QuestID: questID}
}

func (w *World) handleQuestComplete(sess *net.Session, seq uint32, questID int) {
	e := w.playerOf(sess)
	if e == nil {
		_ = sess.Send(proto.CmdS2CQuestResult, seq, proto.QuestResult{OK: false, Msg: msgNotInGame, QuestID: questID})
		return
	}
	res := w.completeQuest(e, questID)
	if res.OK {
		w.savePlayer(e)
	}
	_ = sess.Send(proto.CmdS2CQuestResult, seq, res)
	if res.OK {
		w.send(e, proto.CmdS2CQuestSync, 0, questSyncOf(e))
		w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
	}
}

func (w *World) completeQuest(e *Entity, questID int) proto.QuestResult {
	q, ok := w.questTpl(questID)
	if !ok {
		return proto.QuestResult{OK: false, Msg: msgNotFound, QuestID: questID}
	}
	st := (*QuestState)(nil)
	if e != nil && e.Quests != nil {
		st = e.Quests[questID]
	}
	if st == nil {
		return proto.QuestResult{OK: false, Msg: msgNotAccepted, QuestID: questID}
	}
	if st.Done {
		return proto.QuestResult{OK: false, Msg: msgAlreadyDone, QuestID: questID}
	}
	if !questReady(q, st) {
		return proto.QuestResult{OK: false, Msg: msgNotComplete, QuestID: questID}
	}
	if !w.rewardFits(e, q.Rewards.Items) {
		return proto.QuestResult{OK: false, Msg: msgBagFull, QuestID: questID}
	}
	nextGold, goldOK := addGold(e.Gold, q.Rewards.Gold)
	if !goldOK {
		return proto.QuestResult{OK: false, Msg: msgBadCount, QuestID: questID}
	}
	for _, it := range q.Rewards.Items {
		if !w.addItem(e, Item{TplID: it.TplID, Count: it.Count}) {
			return proto.QuestResult{OK: false, Msg: msgBagFull, QuestID: questID}
		}
	}
	e.Gold = nextGold
	e.ach.Earned += q.Rewards.Gold
	st.Done = true
	if q.Rewards.Exp > 0 {
		w.grantExp(e, q.Rewards.Exp)
	}
	w.unlockNextGuide(e, questID)
	return proto.QuestResult{OK: true, Msg: msgOK, QuestID: questID}
}

func (w *World) playerOf(sess *net.Session) *Entity {
	if sess == nil {
		return nil
	}
	return w.playerBySession(sess.ID())
}

func (w *World) findNPC(id int) (*Entity, NpcTpl, bool) {
	if w == nil || w.content == nil || id <= 0 {
		return nil, NpcTpl{}, false
	}
	if e := w.entities[int64(id)]; e != nil && e.Kind == "npc" {
		tpl, ok := w.content.LookupNPC(e.TplID)
		return e, tpl, ok
	}
	var found *Entity
	for _, e := range w.entities {
		if e == nil || e.Kind != "npc" || e.TplID != id {
			continue
		}
		if found == nil || e.ID < found.ID {
			found = e
		}
	}
	if found == nil {
		return nil, NpcTpl{}, false
	}
	tpl, ok := w.content.LookupNPC(found.TplID)
	return found, tpl, ok
}

func (w *World) shopNPC(e *Entity, npcID int) (NpcTpl, string) {
	if e == nil {
		return NpcTpl{}, msgNotInGame
	}
	if e.Dead {
		return NpcTpl{}, msgDead
	}
	npc, tpl, ok := w.findNPC(npcID)
	if !ok {
		return NpcTpl{}, msgNotFound
	}
	if chebyshevXY(e.X, e.Y, npc.X, npc.Y) > talkRange {
		return NpcTpl{}, msgTooFar
	}
	if tpl.Type != "shop" || tpl.ShopID == 0 {
		return NpcTpl{}, msgNoShop
	}
	if w.content == nil {
		return NpcTpl{}, msgNoShop
	}
	if _, ok := w.content.Shops[tpl.ShopID]; !ok {
		return NpcTpl{}, msgNoShop
	}
	return tpl, ""
}

func shopOffer(shop ShopTpl, tplID int) (ShopOffer, bool) {
	for _, it := range shop.Items {
		if it.TplID == tplID {
			return it, true
		}
	}
	return ShopOffer{}, false
}

func (w *World) questTpl(id int) (QuestTpl, bool) {
	if w == nil || w.content == nil {
		return QuestTpl{}, false
	}
	q, ok := w.content.Quests[id]
	return q, ok
}

func (w *World) npcQuestIDs(e *Entity, npcID int) []int {
	ids := []int{}
	if e == nil || w == nil || w.content == nil {
		return ids
	}
	for _, q := range w.content.Quests {
		if q.NpcID != npcID {
			continue
		}
		// Guide chain is auto-accepted/completed; keep it off the NPC board.
		if q.AutoStart || q.AutoComplete {
			continue
		}
		st := (*QuestState)(nil)
		if e.Quests != nil {
			st = e.Quests[q.ID]
		}
		if st != nil {
			if !st.Done && questReady(q, st) {
				ids = append(ids, q.ID)
			}
			continue
		}
		if q.Requires > 0 {
			prev := e.Quests[q.Requires]
			if prev == nil || !prev.Done {
				continue
			}
		}
		if e.Level >= q.MinLevel {
			ids = append(ids, q.ID)
		}
	}
	sort.Ints(ids)
	return ids
}

func questReady(q QuestTpl, st *QuestState) bool {
	if st == nil || len(q.Objectives) == 0 {
		return false
	}
	for _, obj := range q.Objectives {
		if obj.Count <= 0 {
			return false
		}
		have := 0
		switch {
		case obj.Type == "kill":
			if st.Kills != nil {
				have = st.Kills[obj.TplID]
			}
		case isGuideObjective(obj.Type):
			if st.Counts != nil {
				have = st.Counts[obj.Type]
			}
		default:
			return false
		}
		if have < obj.Count {
			return false
		}
	}
	return true
}

func (w *World) rewardFits(e *Entity, items []QuestItem) bool {
	if e == nil {
		return false
	}
	copyE := *e
	for _, it := range items {
		if it.Count <= 0 || !w.addItem(&copyE, Item{TplID: it.TplID, Count: it.Count}) {
			return false
		}
	}
	return true
}

func addGold(have, gain int) (int, bool) {
	if gain < 0 || have > math.MaxInt-gain {
		return have, false
	}
	return have + gain, true
}

func (w *World) advanceKillQuests(e *Entity, tpl int) {
	if e == nil || e.Kind != "player" || tpl <= 0 || w == nil || w.content == nil || len(e.Quests) == 0 {
		return
	}
	changed := false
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
			if obj.Type == "kill" && obj.TplID == tpl && obj.Count > capN {
				capN = obj.Count
			}
		}
		if capN <= 0 {
			continue
		}
		if st.Kills == nil {
			st.Kills = map[int]int{}
		}
		if st.Kills[tpl] >= capN {
			continue
		}
		st.Kills[tpl]++
		changed = true
	}
	if changed {
		w.send(e, proto.CmdS2CQuestSync, 0, questSyncOf(e))
	}
}

func questSyncOf(e *Entity) proto.QuestSync {
	out := proto.QuestSync{Quests: []proto.QuestView{}}
	if e == nil || len(e.Quests) == 0 {
		return out
	}
	ids := make([]int, 0, len(e.Quests))
	for id, st := range e.Quests {
		if id > 0 && st != nil {
			ids = append(ids, id)
		}
	}
	sort.Ints(ids)
	for _, id := range ids {
		st := e.Quests[id]
		kills := []proto.QuestKill{}
		tpls := make([]int, 0, len(st.Kills))
		for tpl, n := range st.Kills {
			if tpl > 0 && n > 0 {
				tpls = append(tpls, tpl)
			}
		}
		sort.Ints(tpls)
		for _, tpl := range tpls {
			kills = append(kills, proto.QuestKill{TplID: tpl, Count: st.Kills[tpl]})
		}
		prog := []proto.QuestProg{}
		types := make([]string, 0, len(st.Counts))
		for typ, n := range st.Counts {
			if typ != "" && n > 0 {
				types = append(types, typ)
			}
		}
		sort.Strings(types)
		for _, typ := range types {
			prog = append(prog, proto.QuestProg{Type: typ, Count: st.Counts[typ]})
		}
		out.Quests = append(out.Quests, proto.QuestView{ID: id, Kills: kills, Prog: prog, Done: st.Done})
	}
	return out
}

func skillSyncOf(w *World, e *Entity) proto.SkillSync {
	out := proto.SkillSync{Skills: []proto.SkillState{}}
	if w == nil || w.content == nil || e == nil {
		return out
	}
	out.Talents = talentTree(e)
	out.Bar = w.skillBar(e)
	ids := make([]int, 0, len(w.content.Skills))
	for id, sk := range w.content.Skills {
		if w.catalog().allowsClass(sk.Classes, e.Class) {
			ids = append(ids, id)
		}
	}
	sort.Ints(ids)
	for _, id := range ids {
		s := w.castSkill(e, w.content.Skills[id])
		cd := w.effectiveSkillCD(e, s)
		remaining := max(0, time.Until(w.skillReady(e, s)).Milliseconds())
		rank, next := mastery(e, id)
		out.Skills = append(out.Skills, proto.SkillState{
			SkillID: id, Level: reportedSkillLevel(e, id), MP: s.MP, CDMs: int(cd.Milliseconds()),
			Exp: skillExpOf(e, id), CooldownMs: remaining,
			Mastery: rank, Practice: e.SkillPractice[id], NextPractice: next, Variant: e.SkillVariants[id],
			Mult: s.Mult, Range: s.Range, DurationMs: s.DurationMs, AOERadius: s.AOERadius,
		})
	}
	return out
}
