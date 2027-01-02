package game

import (
	"fmt"
	"mirserver/internal/proto"
	"time"
)

const (
	physical = iota
	arcane
	armor
	ward
	life
	mana
)

var talentStats = [...]string{"物攻", "魔攻", "防御", "魔防", "生命", "魔力"}

type talent struct {
	name         string
	stat, amount int
}

// Two three-tier paths followed by automatic passives at 4, 8 and 12 points.
var talentPaths = map[int][9]talent{
	1: {{"磨刃", physical, 3}, {"血气", life, 24}, {"破军", physical, 6}, {"盾阵", armor, 3}, {"铁壁", ward, 4}, {"不屈", life, 52}, {"坚韧", life, 40}, {"战意", physical, 6}, {"钢躯", armor, 10}},
	2: {{"引火", arcane, 4}, {"聚能", mana, 24}, {"星陨", arcane, 7}, {"冰甲", armor, 3}, {"寒心", life, 22}, {"结界", ward, 6}, {"奥泉", mana, 48}, {"法印", ward, 7}, {"焚天", arcane, 12}},
	3: {{"鹰眼", physical, 4}, {"轻羽", armor, 3}, {"穿云", physical, 6}, {"森语", arcane, 4}, {"花露", mana, 20}, {"繁生", life, 45}, {"林佑", ward, 5}, {"风歌", arcane, 7}, {"逐日", physical, 11}},
	7: {{"剑痕", physical, 4}, {"符钢", armor, 3}, {"裂空", arcane, 7}, {"咒刃", arcane, 4}, {"汲魂", life, 24}, {"断界", physical, 7}, {"融魂", life, 35}, {"双斩", physical, 8}, {"魔核", arcane, 12}},
}

func lineage(id int) int {
	switch id {
	case 4, 5, 6:
		return id - 3
	case 8:
		return 7
	}
	return id
}
func talentPoints(e *Entity) (spent, total int) {
	for _, r := range e.Talents {
		spent += r
	}
	return spent, min(12, e.Level/5)
}
func talentBonus(e *Entity) (b [6]int) {
	path := talentPaths[lineage(e.Class)]
	spent, total := talentPoints(e)
	if spent > total {
		return
	}
	for i, r := range e.Talents {
		if r < 0 || r > 3 || (r > 0 && i%3 != 0 && e.Talents[i-1] < 2) {
			return [6]int{}
		}
		t := path[i]
		b[t.stat] += r * t.amount
	}
	for i, t := range path[6:] {
		if spent >= 4*(i+1) {
			b[t.stat] += t.amount
		}
	}
	return
}
func talentTree(e *Entity) *proto.TalentTree {
	path, ok := talentPaths[lineage(e.Class)]
	if !ok {
		return nil
	}
	spent, total := talentPoints(e)
	tree := &proto.TalentTree{Class: e.Class, Revision: e.TalentRevision, Available: total - spent, Spent: spent, Cost: spent * 500}
	for i, t := range path {
		node := proto.TalentNode{Name: t.name, Effect: fmt.Sprintf("%s +%d", talentStats[t.stat], t.amount)}
		if i < 6 {
			node.Rank, node.Max = e.Talents[i], 3
			node.Locked = i%3 != 0 && e.Talents[i-1] < 2
			tree.Nodes = append(tree.Nodes, node)
		} else {
			node.Max = 4 * (i - 5)
			node.Locked = spent < node.Max
			tree.Masteries = append(tree.Masteries, node)
		}
	}
	return tree
}
func (w *World) changeTalent(e *Entity, q proto.TalentAction, now time.Time) string {
	tree := talentTree(e)
	switch {
	case tree == nil || q.Class != e.Class || q.Revision != e.TalentRevision:
		return "天赋已变更，请重新选择"
	case w.trades[e.ID] != nil:
		return "请先结束交易"
	case now.Sub(e.LastCombatAt) < 4*time.Second || w.duel != nil:
		return "请先脱离战斗"
	}
	next := *e
	switch {
	case q.Node == -1:
		if tree.Spent == 0 || q.Cost != tree.Cost {
			return "洗点报价已变更"
		}
		if e.Gold < tree.Cost {
			return msgNotEnoughGold
		}
		next.Gold -= tree.Cost
		next.Talents = [6]int{}
	case q.Node >= 1 && q.Node <= len(tree.Nodes) && q.Cost == 0:
		n := tree.Nodes[q.Node-1]
		if n.Locked || n.Rank >= n.Max || tree.Available <= 0 {
			return "天赋条件不足"
		}
		next.Talents[q.Node-1]++
	default:
		return msgBadPayload
	}
	next.TalentRevision++
	w.recompute(&next, false)
	if err := w.persistBag(&next); err != nil {
		return "天赋保存失败，请重试"
	}
	*e = next
	return msgOK
}
