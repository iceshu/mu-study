package game

import (
	"encoding/json"
	"fmt"
	"os"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

type MiningConfig struct {
	Cap, Levelup, Upgrade, Respawn, CrystalPct int
	Recipes                                    []struct {
		Name       string
		Need, Item int
	}
	Nodes []struct {
		Herb       bool
		Map        string
		X, Y, Tier int
	}
}

func (c *Content) loadMining(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) && c.Items[tplTreasure].Name == "" {
		return nil
	}
	r := &c.Mining
	if err := readYAML(path, r); err != nil {
		return err
	}
	if r.Cap < 1 || r.Cap > 100 || r.Levelup < 1 || r.Levelup > 100 || r.Upgrade < 1 || r.Upgrade > 1000000 || r.Respawn < 1 || r.Respawn > 3600 || r.CrystalPct < 0 || r.CrystalPct > 90 || len(r.Recipes) != 4 || len(r.Nodes) == 0 {
		return fmt.Errorf("mining.yaml: invalid rules")
	}
	for _, v := range r.Recipes {
		if v.Name == "" || v.Need < 1 || v.Need > 100 || (v.Item != tplBless && v.Item != tplSoul && v.Item != tplChaos) || c.Items[v.Item].Name == "" {
			return fmt.Errorf("mining.yaml: invalid recipe %v", v)
		}
	}
	byMap := map[string]int{}
	for i, v := range r.Nodes {
		byMap[v.Map]++
		if v.Map == "" || v.X < 0 || v.Y < 0 || v.Tier < 1 || v.Tier > 3 || byMap[v.Map] > 4 || (v.Herb && v.Tier != 1) {
			return fmt.Errorf("mining.yaml: invalid node %v", v)
		}
		for _, other := range r.Nodes[:i] {
			if other.Map == v.Map && other.X == v.X && other.Y == v.Y {
				return fmt.Errorf("mining.yaml: duplicate node %v", v)
			}
		}
	}
	return nil
}

type miningRequest struct {
	Action string
	ID     int
	Count  int // Optional batch size; zero keeps the legacy single-refine request.
}

func (r MiningConfig) level(m store.Mining) int { return min(10, 1+m.Mined/r.Levelup) }
func (r MiningConfig) left(m store.Mining, now time.Time) int {
	if m.Day != dailyDate(now) {
		return r.Cap
	}
	return max(0, r.Cap-m.Used)
}
func pickLife(m store.Mining) int   { return 8 + 4*m.Pick }
func repairCost(m store.Mining) int { return 50 * m.Wear }

func (w *World) miningNodes(e *Entity, now time.Time) []map[string]any {
	nodes := []map[string]any{}
	if w.instance {
		return nodes
	}
	for i, p := range w.content.Mining.Nodes {
		if p.Map != w.mapID {
			continue
		}
		wait := max(0, (w.oreReady[i+1].Sub(now)+time.Second-1)/time.Second)
		nodes = append(nodes, map[string]any{"id": i + 1, "x": p.X, "y": p.Y, "tier": p.Tier, "herb": p.Herb, "wait": int64(wait), "near": chebyshevXY(e.X, e.Y, p.X, p.Y) <= 2})
	}
	return nodes
}

// Run on the owning world loop. A node is consumed only after the winner's save succeeds.
func (w *World) mine(e *Entity, q miningRequest, now time.Time) string {
	if q.Action == "info" {
		return ""
	}
	if e.Dead || w.instance || w.trades[e.ID] != nil || petrified(e, now) {
		return "当前状态无法挖矿"
	}
	next := *e
	m, r := &next.ach.Mining, w.content.Mining
	level := r.level(*m)
	var score store.WeeklyScore
	msg := ""
	switch q.Action {
	case "mine":
		if q.ID < 1 || q.ID > len(r.Nodes) {
			return msgBadPayload
		}
		p := r.Nodes[q.ID-1]
		if p.Map != w.mapID || chebyshevXY(e.X, e.Y, p.X, p.Y) > 2 {
			return "请靠近采集点（2 格内）"
		}
		if now.Before(w.oreReady[q.ID]) {
			return "此处已被采走"
		}
		if m.Wear >= pickLife(*m) {
			return "矿镐已损坏，请先修理"
		}
		if p.Tier > m.Pick+1 {
			return "请先升级矿镐"
		}
		if r.left(*m, now) == 0 {
			return "今日体力已耗尽"
		}
		if m.Day != dailyDate(now) {
			m.Day, m.Used = dailyDate(now), 0
		}
		m.Used++
		m.Wear++
		advanceJob(&next.ach, now, gatherJob)
		if p.Herb {
			next.ach.Garden.Herbs += 2
			msg = "药草 +2"
			break
		}
		amount := 1 + m.Pick + w.rollIntn(3)
		m.Stock[p.Tier-1] += amount
		m.Mined++
		score.Ore = amount
		msg = fmt.Sprintf("%s +%d", r.Recipes[p.Tier-1].Name, amount)
		if w.rollIntn(100) < r.CrystalPct+level-1 {
			m.Stock[3]++
			score.Ore++
			msg += "   ·   " + r.Recipes[3].Name + " +1"
		}
	case "repair":
		if m.Wear == 0 {
			return "无需修理"
		}
		cost := repairCost(*m)
		if next.Gold < cost {
			return "金币不足"
		}
		next.Gold -= cost
		m.Wear = 0
		msg = "矿镐耐久已恢复"
	case "upgrade":
		if m.Pick >= 2 || level < m.Pick+2 {
			return "矿镐已满阶或挖矿等级不足"
		}
		cost := r.Upgrade * (1 + m.Pick)
		if next.Gold < cost {
			return "金币不足"
		}
		next.Gold -= cost
		m.Pick++
		m.Wear = 0
		msg = "矿镐升级成功，每次产量 +1"
	case "refine":
		if q.ID < 1 || q.ID > len(r.Recipes) {
			return msgBadPayload
		}
		v := r.Recipes[q.ID-1]
		count := q.Count
		if count == 0 { // Preserve the original one-click protocol.
			count = 1
		}
		if count < 1 || count > 10 {
			return "批量精炼最多 10 次"
		}
		if m.Stock[q.ID-1] < v.Need*count {
			return "矿料不足"
		}
		if !w.fitsIn(bagItems(&next), v.Item, count) {
			return "背包空间不足"
		}
		if !w.addItem(&next, Item{TplID: v.Item, Count: count}) {
			return "背包空间不足"
		}
		m.Stock[q.ID-1] -= v.Need * count
		msg = fmt.Sprintf("精炼成功   ·   %s +%d", w.content.Items[v.Item].Name, count)
	default:
		return msgBadPayload
	}
	if err := w.persistWeekly(&next, now, score); err != nil {
		return "保存失败，请重试"
	}
	*e = next
	if q.Action == "mine" {
		if w.oreReady == nil {
			w.oreReady = map[int]time.Time{}
		}
		delay := r.Respawn
		if r.Nodes[q.ID-1].Herb {
			delay = (delay + 1) / 2
		}
		w.oreReady[q.ID] = now.Add(time.Duration(delay) * time.Second)
	}
	return msg
}
func (w *World) onMining(s *net.Session, frame proto.Frame) {
	var q miningRequest
	if json.Unmarshal(frame.Payload, &q) != nil {
		return
	}
	w.post(func(w *World) {
		e := w.playerOf(s)
		if e == nil || w.content == nil || w.content.Mining.Cap == 0 {
			return
		}
		before := e.ach.Mining
		now := time.Now()
		msg := w.mine(e, q, now)
		r, m := w.content.Mining, e.ach.Mining
		if before != m && (q.Action == "repair" || q.Action == "upgrade" || q.Action == "refine") {
			w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
		}
		recipes := []map[string]any{}
		for _, v := range r.Recipes {
			batch := 0
			for batch < 10 && m.Stock[len(recipes)] >= v.Need*(batch+1) && w.fitsIn(bagItems(e), v.Item, batch+1) {
				batch++
			}
			recipes = append(recipes, map[string]any{"name": v.Name, "need": v.Need, "reward": w.content.Items[v.Item].Name, "batch": batch, "total": v.Need * batch, "output": batch})
		}
		w.send(e, proto.CmdS2CMining, frame.Seq, map[string]any{"map": w.mapID, "msg": msg, "level": r.level(m), "goal": r.Levelup, "progress": m.Mined % r.Levelup, "life": pickLife(m) - m.Wear, "maxLife": pickLife(m), "repair": repairCost(m), "herbs": e.ach.Garden.Herbs, "pick": m.Pick + 1, "cost": r.Upgrade * (1 + m.Pick), "left": r.left(m, now), "cap": r.Cap, "chance": r.CrystalPct + r.level(m) - 1, "stock": m.Stock, "recipes": recipes, "nodes": w.miningNodes(e, now), "season": w.mineSeasonBoard(e.AccountID, now)})
	})
}
