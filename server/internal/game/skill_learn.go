package game

import (
	"encoding/json"

	"mirserver/internal/net"
	"mirserver/internal/proto"
)

const (
	msgSkillNotLearned = "skill not learned"
	msgLevelTooLow     = "level too low"
	msgAlreadyLearned  = "already learned"
	msgBadSkillLevel   = "bad skill level"
	msgSkillMaxed      = "skill maxed"
)

// innateSkillIDs are always usable without learning (普攻 / 突进).
var innateSkillIDs = map[int]bool{0: true, 1: true}

func isInnateSkill(id int) bool {
	return innateSkillIDs[id]
}

// hasLearnedSkill reports whether the player may cast id.
// Innate skills are always learned. Legacy rows with SkillLevel>0 or
// SkillExp>0 count as learned so existing progress is not wiped.
func hasLearnedSkill(e *Entity, id int) bool {
	if isInnateSkill(id) {
		return true
	}
	if e == nil {
		return false
	}
	if e.SkillLevel != nil && e.SkillLevel[id] > 0 {
		return true
	}
	if e.SkillExp != nil && e.SkillExp[id] > 0 {
		return true
	}
	return false
}

// reportedSkillLevel is the level sent in SkillSync. Unlearned skills are 0.
func reportedSkillLevel(e *Entity, id int) int {
	if isInnateSkill(id) {
		return skillLevel(e, id)
	}
	if !hasLearnedSkill(e, id) {
		return 0
	}
	return skillLevel(e, id)
}

func skillExpOf(e *Entity, id int) int {
	if e == nil || e.SkillExp == nil {
		return 0
	}
	return e.SkillExp[id]
}

func upgradeGoldCost(sk SkillTpl, targetLevel int) int {
	idx := targetLevel - 2
	if idx < 0 || idx >= len(sk.UpgradeGold) {
		return -1
	}
	return sk.UpgradeGold[idx]
}

func (w *World) onLearnSkill(sess *net.Session, f proto.Frame) {
	var req proto.LearnSkillReq
	if err := json.Unmarshal(f.Payload, &req); err != nil {
		_ = sess.Send(proto.CmdS2CLearnSkillResult, f.Seq, proto.LearnSkillResult{OK: false, Msg: msgBadPayload})
		return
	}
	seq := f.Seq
	w.post(func(w *World) { w.handleLearnSkill(sess, seq, req.SkillID, req.Level) })
}

func (w *World) handleLearnSkill(sess *net.Session, seq uint32, skillID, targetLevel int) {
	e := w.playerOf(sess)
	res := w.tryLearnSkill(e, skillID, targetLevel)
	if res.OK {
		w.savePlayer(e)
		w.publishDefense(e)
	}
	if sess != nil {
		_ = sess.Send(proto.CmdS2CLearnSkillResult, seq, res)
	}
	if res.OK && e != nil {
		w.send(e, proto.CmdS2CSkillSync, 0, skillSyncOf(w, e))
		w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
	}
}

// tryLearnSkill learns (target 1) or gold-upgrades (target = current+1 ≤ 3).
func (w *World) tryLearnSkill(e *Entity, skillID, targetLevel int) proto.LearnSkillResult {
	res := proto.LearnSkillResult{SkillID: skillID, Level: 0, Gold: 0}
	if e == nil {
		res.Msg = msgNotInGame
		return res
	}
	res.Gold = e.Gold
	if e.Dead {
		res.Msg = msgDead
		return res
	}
	if w.content == nil {
		res.Msg = msgUnknownSkill
		return res
	}
	skill, ok := w.content.Skills[skillID]
	if !ok {
		res.Msg = msgUnknownSkill
		return res
	}
	if !w.catalog().allowsClass(skill.Classes, e.Class) {
		res.Msg = msgClassMismatch
		return res
	}
	if targetLevel < 1 || targetLevel > skillLevelMax {
		res.Msg = msgBadSkillLevel
		return res
	}

	cur := reportedSkillLevel(e, skillID)
	res.Level = cur

	if targetLevel == 1 {
		return w.learnSkillFresh(e, skill, res)
	}
	return w.upgradeSkillGold(e, skill, cur, targetLevel, res)
}

func (w *World) learnSkillFresh(e *Entity, skill SkillTpl, res proto.LearnSkillResult) proto.LearnSkillResult {
	if hasLearnedSkill(e, skill.ID) {
		res.Msg = msgAlreadyLearned
		res.Level = reportedSkillLevel(e, skill.ID)
		return res
	}
	if e.Level < skill.ReqLevel {
		res.Msg = msgLevelTooLow
		return res
	}
	if skill.LearnGold > 0 && e.Gold < skill.LearnGold {
		res.Msg = msgNotEnoughGold
		return res
	}
	if e.SkillLevel == nil {
		e.SkillLevel = map[int]int{}
	}
	if skill.LearnGold > 0 {
		e.Gold -= skill.LearnGold
	}
	e.SkillLevel[skill.ID] = 1
	res.OK = true
	res.Msg = msgOK
	res.Level = 1
	res.Gold = e.Gold
	return res
}

func (w *World) upgradeSkillGold(e *Entity, skill SkillTpl, cur, targetLevel int, res proto.LearnSkillResult) proto.LearnSkillResult {
	if !hasLearnedSkill(e, skill.ID) {
		res.Msg = msgSkillNotLearned
		return res
	}
	if cur >= skillLevelMax {
		res.Msg = msgSkillMaxed
		res.Level = cur
		return res
	}
	if targetLevel != cur+1 {
		res.Msg = msgBadSkillLevel
		return res
	}
	cost := upgradeGoldCost(skill, targetLevel)
	if cost < 0 {
		res.Msg = msgBadSkillLevel
		return res
	}
	if cost > 0 && e.Gold < cost {
		res.Msg = msgNotEnoughGold
		return res
	}
	if e.SkillLevel == nil {
		e.SkillLevel = map[int]int{}
	}
	if cost > 0 {
		e.Gold -= cost
	}
	e.SkillLevel[skill.ID] = targetLevel
	// 金币升级只升等级、只扣金币，不动已练的熟练度。
	// 熟练度清零只保留在自然升级（打怪涨满自动升）的路径上。
	res.OK = true
	res.Msg = msgOK
	res.Level = targetLevel
	res.Gold = e.Gold
	return res
}
