package game

import (
	"context"
	"encoding/json"
	"errors"
	"maps"
	"math"
	"math/rand"
	"slices"
	"sort"
	"strings"
	"time"

	"mirserver/internal/net"
	"mirserver/internal/proto"
	"mirserver/internal/store"
)

const (
	bagSize              = 80
	stackMax             = 99
	classWarrior         = 1
	classMage            = 2
	classTaoist          = 3
	playerSaveEvery      = 5 * time.Minute
	playerDirtySaveEvery = 30 * time.Second

	msgBagFull       = "背包已满"
	msgBadSlot       = "bad slot"
	msgEmptySlot     = "empty slot"
	msgNotEquip      = "not equipment"
	msgLevelLow      = "level too low"
	msgClassMismatch = "class mismatch"
	msgStatLow       = "stat too low"
	msgSlotEmpty     = "nothing equipped"
	msgNoPoints      = "no free points"
	msgBadStat       = "bad stat"
)

// Item is one bag cell or one worn piece. TplID 0 is empty. Potions and
// jewels stack (Count up to stackMax) and never carry Level or Exc.
// Equipment is always Count 1 and keeps its enhancement Level (0..9),
// excellent option codes Exc, and the lucky flag Luck wherever it moves:
// bag, body, ground, store.
type Item struct {
	Pity    int
	Reforge *store.ReforgeState
	TplID   int
	Count   int
	Level   int
	Exc     []string
	Luck    bool
}

type playerDB interface {
	SavePlayer(ctx context.Context, data store.PlayerData) error
	LoadPlayer(ctx context.Context, accountID int64) (store.PlayerData, error)
	ListPlayers(ctx context.Context) ([]store.PlayerData, error)
}

// UseStore attaches persistence. nil keeps the world ephemeral, which is what
// the combat tests want. The call blocks until the world goroutine accepts it.
func (w *World) UseStore(db playerDB) {
	if w == nil {
		return
	}
	done := make(chan struct{})
	w.post(func(w *World) {
		w.players = db
		close(done)
	})
	select {
	case <-done:
	case <-w.quit:
	}
}

// Append only: indices are persisted in store.GearPreset.Keys.
var gearSlots = [...]string{"weapon", "armor", "helmet", "pants", "gloves", "necklace", "bracelet", "ring", "boots", "shield", "wings"}

func validEquipSlot(slot string) bool {
	return slices.Contains(gearSlots[:], slot)
}

// The naked attribute base comes from the class table (configs/classes.yaml).
// Level does not add stats; free points do. HP is baseHp+vit*hpPerVit and MP
// is baseMp+ene*mpPerEne at 0.1 precision. Physical damage is str/8 .. str/5,
// defense agi/4, and matk ene/4 for classes with matkFromEne.
var builtinClasses = func() map[int]ClassTpl {
	out := map[int]ClassTpl{}
	for _, cl := range defaultClasses() {
		out[cl.ID] = cl
	}
	return out
}()

// classOf resolves a class from c, then the built-in table, then the knight,
// so tests without content and stale saves still get a sane curve.
func classOf(c *Content, id int) ClassTpl {
	if c != nil {
		if cl, ok := c.Classes[id]; ok {
			return cl
		}
	}
	if cl, ok := builtinClasses[id]; ok {
		return cl
	}
	return builtinClasses[classWarrior]
}

func (w *World) catalog() *Content {
	if w == nil {
		return nil
	}
	return w.content
}

func statsUnset(e *Entity) bool {
	return e != nil && e.Str == 0 && e.Agi == 0 && e.Vit == 0 && e.Ene == 0
}

func applyClassBase(c *Content, e *Entity) {
	if e == nil {
		return
	}
	cl := classOf(c, e.Class)
	e.Str, e.Agi, e.Vit, e.Ene = cl.Str, cl.Agi, cl.Vit, cl.Ene
	e.FreePoints = 0
}

func nakedStats(c *Content, e *Entity) (hp, mp, dmgMin, dmgMax, def, matk, mdef int) {
	cl := classOf(c, e.Class)
	str, agi, vit, ene := max(e.Str, 0), max(e.Agi, 0), max(e.Vit, 0), max(e.Ene, 0)
	hp = cl.BaseHP + vit*cl.HPPerVit
	mp = cl.BaseMP + ene*int(math.Round(cl.MPPerEne*10))/10
	dmgMin = str / 8
	dmgMax = str / 5
	if dmgMax < 1 {
		dmgMax = 1
	}
	if dmgMin < 1 {
		dmgMin = 1
	}
	if dmgMin > dmgMax {
		dmgMin = dmgMax
	}
	def = agi / 4
	if cl.MatkFromEne {
		matk = ene / 4
	}
	return hp, mp, dmgMin, dmgMax, def, matk, 0
}

func (w *World) itemTpl(id int) (ItemTpl, bool) {
	if w == nil || w.content == nil {
		return ItemTpl{}, false
	}
	it, ok := w.content.Items[id]
	return it, ok
}

func (w *World) recompute(e *Entity, fill bool) {
	if e == nil {
		return
	}
	if e.Level < 1 {
		e.Level = 1
	}
	if statsUnset(e) {
		applyClassBase(w.catalog(), e)
	}
	hp, mp, dmgMin, dmgMax, def, matk, mdef := nakedStats(w.catalog(), e)
	hp, mp, dmgMin, dmgMax, def, matk, mdef, e.Gear = w.gearTotals(e, hp, mp, dmgMin, dmgMax, def, matk, mdef)
	e.ach.Wings = max(e.ach.Wings, e.Gear.WingTier)
	e.ach.Excellent = max(e.ach.Excellent, e.Gear.ExcellentCount)
	def += w.title(e.ach).Defense + w.equippedMount(e).Defense + w.skinDefense(e)
	atkPct, defPct := w.spriteBonus(e, 1), w.spriteBonus(e, 2)
	dmgMin += dmgMin * atkPct / 100
	dmgMax += dmgMax * atkPct / 100
	matk += matk * atkPct / 100
	def += def * defPct / 100
	mdef += mdef * defPct / 100
	if e.Rebirth > 0 && w.catalog() != nil {
		pct := e.Rebirth * w.content.Rebirth.Percent
		hp += hp * pct / 100
		mp += mp * pct / 100
		dmgMin += dmgMin * pct / 100
		dmgMax += dmgMax * pct / 100
		matk += matk * pct / 100
		def += def * pct / 100
		mdef += mdef * pct / 100
	}
	if dmgMax < dmgMin {
		dmgMax = dmgMin
	}
	if hp < 1 {
		hp = 1
	}
	if mp < 0 {
		mp = 0
	}
	if dmgMin < 1 {
		dmgMin = 1
	}
	if dmgMax < 1 {
		dmgMax = 1
	}
	stars := w.starBonus(e)
	cards := w.albumBonus(e)
	hp += stars.HP + cards.HP + e.petGrowth().HP + e.mountGrowth().HP
	def += cards.Def
	def += w.codexDefense(e) + w.collectionDefense(e) + w.titleWall(e).Defense + stars.Def + w.petDefense(e)
	if def < 0 {
		def = 0
	}
	if matk < 0 {
		matk = 0
	}
	if mdef < 0 {
		mdef = 0
	}
	if pct := w.advancePercent(e); pct > 0 {
		for _, value := range []*int{&hp, &mp, &dmgMin, &dmgMax, &matk, &def, &mdef} {
			*value += *value * pct / 100
		}
	}
	if w.content != nil && e.ach.Artifact.Equipped {
		attack, defense := w.content.Artifact.bonus(e.ach.Artifact.Stars)
		dmgMin += attack
		dmgMax += attack
		matk += attack
		def += defense
	}
	if penalty := pkPenalty[pkLevel(e.PKCount)]; penalty > 0 {
		for _, v := range []*int{&dmgMin, &dmgMax, &def, &matk, &mdef} {
			if *v > 0 {
				*v = max(1, *v*(100-penalty)/100)
			}
		}
	}
	bonus := talentBonus(e)
	hp += bonus[life]
	mp += bonus[mana]
	dmgMin += bonus[physical]
	dmgMax += bonus[physical]
	matk += bonus[arcane]
	def += bonus[armor]
	mdef += bonus[ward]
	_, petAttack, _ := w.petPower(e)
	dmgMin += petAttack
	dmgMax += petAttack
	matk += petAttack
	dmgMin += e.territoryAttack
	dmgMax += e.territoryAttack
	matk += e.territoryAttack
	e.MaxHP, e.MaxMP, e.DmgMin, e.Atk, e.Def, e.Matk, e.Mdef = hp, mp, dmgMin, dmgMax, def, matk, mdef
	if fill {
		e.HP, e.MP = e.MaxHP, e.MaxMP
		return
	}
	if e.HP > e.MaxHP {
		e.HP = e.MaxHP
	}
	if e.HP < 0 {
		e.HP = 0
	}
	if e.MP > e.MaxMP {
		e.MP = e.MaxMP
	}
	if e.MP < 0 {
		e.MP = 0
	}
}

// equipStarter wears the one starter piece of each slot. It is only for a
// brand-new character; a loaded row already has its own gear.
func (w *World) equipStarter(e *Entity) {
	if e == nil || w == nil || w.content == nil {
		return
	}
	if e.Equip == nil {
		e.Equip = make(map[string]Item)
	}
	ids := make([]int, 0)
	for id, it := range w.content.Items {
		if it.Starter && it.Type == "equip" && validEquipSlot(it.Slot) {
			ids = append(ids, id)
		}
	}
	sort.Ints(ids)
	for _, id := range ids {
		it := w.content.Items[id]
		if _, worn := e.Equip[it.Slot]; worn {
			continue
		}
		if !w.catalog().allowsClass(it.Classes, e.Class) {
			continue
		}
		if e.Str < it.ReqStr || e.Agi < it.ReqAgi || e.Ene < it.ReqEne {
			continue
		}
		if e.Level > 0 && e.Level < it.ReqLevel {
			continue
		}
		e.Equip[it.Slot] = Item{TplID: it.TplID, Count: 1}
	}
	w.recompute(e, true)
}

// stacks reports whether the item piles up in one cell (potions, jewels).
func stacks(it ItemTpl) bool {
	return it.Type == "hp" || it.Type == "mp" || it.Type == "jewel" || it.Type == "horn" || it.Type == "treasure" || it.Type == "charm" || it.Type == "essence"
}

func slotEmpty(s Item) bool {
	return s.TplID <= 0 || s.Count <= 0
}

func firstEmpty(slots []Item) int {
	for i := range slots {
		if slotEmpty(slots[i]) {
			return i
		}
	}
	return -1
}

func bagCount(e *Entity, tpl int) int {
	if e == nil || tpl <= 0 {
		return 0
	}
	n := 0
	for _, s := range e.Inv {
		if s.TplID == tpl && s.Count > 0 {
			n += s.Count
		}
	}
	return n
}

// canFit reports whether the whole stack fits in the bag. A partial fit is a failure.
func (w *World) canFit(e *Entity, tplID, count int) bool {
	return e != nil && w.fitsIn(bagItems(e), tplID, count)
}

// fitsIn is canFit for any row of slots (the bag or the vault).
func (w *World) fitsIn(slots []Item, tplID, count int) bool {
	if count <= 0 {
		return false
	}
	it, ok := w.itemTpl(tplID)
	if !ok {
		return false
	}
	free := 0
	for _, s := range slots {
		if slotEmpty(s) {
			free++
		}
	}
	if !stacks(it) {
		return free >= count
	}
	left := count
	for _, s := range slots {
		if s.TplID == tplID && s.Count > 0 && s.Count < stackMax {
			left -= min(stackMax-s.Count, left)
		}
	}
	return free*stackMax >= left
}

// addItem puts it.Count of it into the bag, all or nothing. Equipment lands
// one per cell and keeps its Level and Exc.
func (w *World) addItem(e *Entity, it Item) bool {
	if e == nil || !w.addInto(bagItems(e), it) {
		return false
	}
	e.collectItem(it.TplID)
	return true
}

// addInto is addItem for any row of slots (the bag or the vault).
func (w *World) addInto(slots []Item, it Item) bool {
	tplID, count := it.TplID, it.Count
	if !w.fitsIn(slots, tplID, count) {
		return false
	}
	tpl, _ := w.itemTpl(tplID)
	if !stacks(tpl) {
		for count > 0 {
			idx := firstEmpty(slots)
			if idx < 0 {
				return false
			}
			slots[idx] = Item{Pity: it.Pity, Reforge: it.Reforge, TplID: tplID, Count: 1, Level: it.Level, Exc: append([]string(nil), it.Exc...), Luck: it.Luck}
			count--
		}
		return true
	}
	for i := range slots {
		if count == 0 {
			break
		}
		s := &slots[i]
		if s.TplID != tplID || s.Count <= 0 || s.Count >= stackMax {
			continue
		}
		room := min(stackMax-s.Count, count)
		s.Count += room
		count -= room
	}
	for count > 0 {
		idx := firstEmpty(slots)
		if idx < 0 {
			return false
		}
		n := min(count, stackMax)
		slots[idx] = Item{TplID: tplID, Count: n}
		count -= n
	}
	return true
}

func consumeOne(e *Entity, tplID int) bool {
	best := -1
	for i, s := range e.Inv {
		if s.TplID != tplID || s.Count <= 0 {
			continue
		}
		if best < 0 || i < best {
			best = i
		}
	}
	if best < 0 {
		return false
	}
	e.Inv[best].Count--
	if e.Inv[best].Count <= 0 {
		e.Inv[best] = Item{}
	}
	return true
}

func (w *World) rollGold(tpl MonsterTpl) int {
	if tpl.GoldMax <= 0 || tpl.GoldMax < tpl.GoldMin {
		return 0
	}
	if tpl.GoldMax == tpl.GoldMin {
		return tpl.GoldMin
	}
	return tpl.GoldMin + rand.Intn(tpl.GoldMax-tpl.GoldMin+1)
}

// Match LootMarker.reach_bonus; the server always derives quality from the drop.
func (w *World) reachBonus(d *Drop) int {
	if isExcellentGear(Item{Exc: d.Exc}) {
		return 3
	}
	tpl, _ := w.itemTpl(d.TplID)
	if tpl.Type == "jewel" || tpl.Slot == "wings" || d.Level >= 7 {
		return 2
	}
	if d.Level > 0 || d.Luck {
		return 1
	}
	return 0
}

func (w *World) tryPickUp(e *Entity, dropID int64) (ok bool, msg string, tpl, count, x, y int) {
	if e == nil {
		return false, msgNotInGame, 0, 0, 0, 0
	}
	if e.Dead {
		return false, msgDead, 0, 0, 0, 0
	}
	d := w.drops[dropID]
	if d == nil {
		return false, msgNotFound, 0, 0, 0, 0
	}
	if chebyshevXY(e.X, e.Y, d.X, d.Y) > pickupRange+w.spriteBonus(e, 4)+w.reachBonus(d) {
		return false, msgTooFar, d.TplID, pickupCount(e, d.TplID), 0, 0
	}
	return w.collectDrop(e, dropID, d)
}

func (w *World) collectDrop(e *Entity, dropID int64, d *Drop) (ok bool, msg string, tpl, count, x, y int) {
	if d.TplID == 0 {
		if d.Count > 0 {
			if e.afk != nil {
				e.afk.Gold += d.Count
			}
			w.mapEvent.credit(e, dropID, 1, time.Now())
			e.Gold += d.Count
			e.ach.Earned += d.Count
		}
		x, y = d.X, d.Y
		delete(w.drops, dropID)
		return true, msgOK, 0, e.Gold, x, y
	}
	if d.Count <= 0 {
		return false, msgNoItem, d.TplID, bagCount(e, d.TplID), 0, 0
	}
	if _, known := w.itemTpl(d.TplID); !known {
		return false, msgNoItem, d.TplID, bagCount(e, d.TplID), 0, 0
	}
	it := Item{Pity: d.Pity, Reforge: d.Reforge, TplID: d.TplID, Count: d.Count, Level: d.Level, Exc: d.Exc, Luck: d.Luck}
	if !w.addItem(e, it) {
		// Same entry as event rewards: overflow goes to system mail so the
		// drop is not lost when the bag is full.
		w.sendSystemMail(e, "拾取溢出", "背包已满，地上的物品已转入邮件。", []store.MailAttachment{{
			TplID: it.TplID, Count: it.Count, Level: it.Level, Exc: append([]string(nil), it.Exc...), Luck: it.Luck, Pity: it.Pity, Reforge: it.Reforge,
		}})
		if w.mailStore() == nil {
			return false, msgBagFull, d.TplID, bagCount(e, d.TplID), 0, 0
		}
	}
	if e.afk != nil {
		e.afk.Drops += d.Count
	}
	tplID := d.TplID
	x, y = d.X, d.Y
	delete(w.drops, dropID)
	w.bountyEvent(e, "collect", tplID, d.Count, time.Now())
	return true, msgOK, tplID, bagCount(e, tplID), x, y
}

func pickupCount(e *Entity, tpl int) int {
	if tpl == 0 {
		if e == nil {
			return 0
		}
		return e.Gold
	}
	return bagCount(e, tpl)
}

// Ordinary automatic pickups require a free slot even for stackable items.
func (w *World) autoPickupFits(e *Entity, d *Drop) bool {
	if d.TplID == 0 || w.reachBonus(d) != 0 {
		return true
	}
	for _, it := range bagItems(e) {
		if slotEmpty(it) {
			return w.canFit(e, d.TplID, d.Count)
		}
	}
	return false
}

func (w *World) handlePickUp(sess *net.Session, seq uint32, dropID int64, auto bool) {
	if sess == nil {
		return
	}
	e := w.playerBySession(sess.ID())
	drop := w.drops[dropID]
	if auto && e != nil && drop != nil && !w.lootAllowed(e, drop) {
		_ = sess.Send(proto.CmdS2CPickUpResult, seq, proto.PickUpResult{DropID: dropID, Msg: "已按拾取规则跳过"})
		return
	}
	if w.sharePickup(e, drop, time.Now()) {
		_ = sess.Send(proto.CmdS2CPickUpResult, seq, map[string]any{"dropId": dropID, "shared": true, "ok": true})
		return
	}
	// Recheck on the world loop: a preceding pickup may have filled the last slot.
	if auto && e != nil && drop != nil && !w.autoPickupFits(e, drop) {
		_ = sess.Send(proto.CmdS2CPickUpResult, seq, proto.PickUpResult{DropID: dropID, TplID: drop.TplID, Msg: msgBagFull})
		return
	}
	before := 0
	if e != nil && drop != nil {
		before = bagCount(e, drop.TplID)
	}
	ok, msg, tpl, count, x, y := w.tryPickUp(e, dropID)
	if e == nil {
		msg, tpl, count = msgNotInGame, 0, 0
	}
	res := proto.PickUpResult{OK: ok, Msg: msg, DropID: dropID, TplID: tpl, Count: count}
	if ok && tpl > 0 {
		res.Mailed = count == before
		piece := Item{TplID: tpl, Count: 1, Level: drop.Level, Exc: drop.Exc, Luck: drop.Luck, Reforge: drop.Reforge, Pity: drop.Pity}
		if score := w.gearScore(piece); score > 0 {
			delta := score - w.gearScore(e.Equip[w.content.Items[tpl].Slot])
			res.ScoreDelta = &delta
		}
	}
	_ = sess.Send(proto.CmdS2CPickUpResult, seq, res)
	if ok {
		e.dirty = true
		w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
		w.broadcastAt(x, y, proto.CmdS2CDropDespawn, proto.DropDespawn{IDs: []int64{dropID}})
		w.advanceGuide(e, guidePickup)
	}
}

func (w *World) tryUseItem(e *Entity, tplID int) (ok bool, msg string, count int) {
	if petrified(e, time.Now()) {
		return false, "", 0
	}
	if e == nil {
		return false, msgNotInGame, 0
	}
	if e.Dead {
		return false, msgDead, bagCount(e, tplID)
	}
	item, known := w.itemTpl(tplID)
	if !known || bagCount(e, tplID) <= 0 || !stacks(item) {
		return false, msgNoItem, bagCount(e, tplID)
	}
	if item.Type == "treasure" {
		msg := w.openTreasure(e, tplID, time.Now())
		return msg == "", msg, bagCount(e, tplID)
	}
	if item.Type == "horn" {
		return false, "请在世界聊天中使用小喇叭", bagCount(e, tplID)
	}
	if !consumeOne(e, tplID) {
		return false, msgNoItem, bagCount(e, tplID)
	}
	switch item.Type {
	case "hp":
		e.HP += item.Amount
		if e.HP > e.MaxHP {
			e.HP = e.MaxHP
		}
	case "mp":
		e.MP += item.Amount
		if e.MP > e.MaxMP {
			e.MP = e.MaxMP
		}
	}
	return true, msgOK, bagCount(e, tplID)
}

func (w *World) handleUseItem(sess *net.Session, seq uint32, tplID int) {
	if sess == nil {
		return
	}
	e := w.playerBySession(sess.ID())
	ok, msg, count := w.tryUseItem(e, tplID)
	if !ok {
		_ = sess.Send(proto.CmdS2CPickUpResult, seq, proto.PickUpResult{
			OK: false, Msg: msg, DropID: 0, TplID: tplID, Count: count,
		})
		return
	}
	e.dirty = true
	_ = sess.Send(proto.CmdS2CAttrSync, seq, w.attrSyncOf(e))
	w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
}

func (w *World) equipRestriction(e *Entity, tpl ItemTpl) string {
	if e.Level < tpl.ReqLevel {
		return msgLevelLow
	}
	if !w.catalog().allowsClass(tpl.Classes, e.Class) {
		return msgClassMismatch
	}
	if e.Str < tpl.ReqStr || e.Agi < tpl.ReqAgi || e.Ene < tpl.ReqEne {
		return msgStatLow
	}
	return ""
}

func (w *World) tryEquip(e *Entity, slot int) (ok bool, msg, equipSlot string) {
	if e == nil {
		return false, msgNotInGame, ""
	}
	if e.Dead {
		return false, msgDead, ""
	}
	if slot < 0 || slot >= bagCapacity(e) {
		return false, msgBadSlot, ""
	}
	sl := e.Inv[slot]
	if slotEmpty(sl) {
		return false, msgEmptySlot, ""
	}
	tpl, known := w.itemTpl(sl.TplID)
	if !known || tpl.Type != "equip" || !validEquipSlot(tpl.Slot) {
		return false, msgNotEquip, ""
	}
	if reason := w.equipRestriction(e, tpl); reason != "" {
		return false, reason, ""
	}
	if e.Equip == nil {
		e.Equip = make(map[string]Item)
	}
	// Equipment never stacks, so the cell just swaps with what was worn.
	old := e.Equip[tpl.Slot]
	if slotEmpty(old) {
		old = Item{}
	}
	e.Inv[slot] = old
	e.Equip[tpl.Slot] = sl
	e.markGuide(guideWear)
	w.recompute(e, false)
	return true, msgOK, tpl.Slot
}

func (w *World) tryUnequip(e *Entity, equipSlot string) (ok bool, msg string) {
	if e == nil {
		return false, msgNotInGame
	}
	if e.Dead {
		return false, msgDead
	}
	if !validEquipSlot(equipSlot) {
		return false, msgBadSlot
	}
	old, worn := e.Equip[equipSlot]
	if !worn || old.TplID <= 0 {
		return false, msgSlotEmpty
	}
	if !w.addItem(e, old) {
		return false, msgBagFull
	}
	delete(e.Equip, equipSlot)
	w.recompute(e, false)
	return true, msgOK
}

func (w *World) tryDiscard(e *Entity, slot, count int) (ok bool, msg string) {
	if e == nil {
		return false, msgNotInGame
	}
	if e.Dead {
		return false, msgDead
	}
	if slot < 0 || slot >= bagCapacity(e) {
		return false, msgBadSlot
	}
	if slotEmpty(e.Inv[slot]) {
		return false, msgEmptySlot
	}
	if count <= 0 || count > e.Inv[slot].Count {
		return false, "无效数量"
	}
	old := e.Inv[slot]
	e.Inv[slot].Count -= count
	if e.Inv[slot].Count == 0 {
		e.Inv[slot] = Item{}
	}
	if err := w.persistBag(e); err != nil {
		e.Inv[slot] = old
		return false, "保存失败，请重试"
	}
	return true, msgOK
}

func (w *World) onDiscard(sess *net.Session, f proto.Frame) {
	var req proto.DiscardItemReq
	if err := json.Unmarshal(f.Payload, &req); err != nil {
		_ = sess.Send(proto.CmdS2CDiscardResult, f.Seq, proto.DiscardResult{OK: false, Msg: msgBadPayload})
		return
	}
	seq, slot := f.Seq, req.Slot
	w.post(func(w *World) { w.handleDiscard(sess, seq, slot, req.Count) })
}

func (w *World) onEquip(sess *net.Session, f proto.Frame) {
	var req proto.EquipReq
	if err := json.Unmarshal(f.Payload, &req); err != nil {
		_ = sess.Send(proto.CmdS2CEquipResult, f.Seq, proto.EquipResult{OK: false, Msg: msgBadPayload})
		return
	}
	seq, slot := f.Seq, req.Slot
	w.post(func(w *World) { w.handleEquip(sess, seq, slot) })
}

func (w *World) onUnequip(sess *net.Session, f proto.Frame) {
	var req proto.UnequipReq
	if err := json.Unmarshal(f.Payload, &req); err != nil {
		_ = sess.Send(proto.CmdS2CEquipResult, f.Seq, proto.EquipResult{OK: false, Msg: msgBadPayload})
		return
	}
	seq, slot := f.Seq, req.EquipSlot
	w.post(func(w *World) { w.handleUnequip(sess, seq, slot) })
}

func (w *World) handleDiscard(sess *net.Session, seq uint32, slot int, count int) {
	if sess == nil {
		return
	}
	e := w.playerBySession(sess.ID())
	ok, msg := w.tryDiscard(e, slot, count)
	_ = sess.Send(proto.CmdS2CDiscardResult, seq, proto.DiscardResult{OK: ok, Msg: msg, Slot: slot})
	if ok {
		w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
	}
}

func (w *World) handleEquip(sess *net.Session, seq uint32, slot int) {
	if sess == nil {
		return
	}
	e := w.playerBySession(sess.ID())
	ok, msg, equipSlot := w.tryEquip(e, slot)
	_ = sess.Send(proto.CmdS2CEquipResult, seq, proto.EquipResult{OK: ok, Msg: msg, Slot: slot, EquipSlot: equipSlot})
	if ok {
		e.dirty = true
		w.afterGearChange(e, equipSlot)
		w.advanceGuide(e, guideEquip)
	}
}

// afterGearChange resyncs the owner and, when the wings changed, shows the
// new look to everyone around (AOI carries the worn wings).
func (w *World) afterGearChange(e *Entity, equipSlot string) {
	w.publishDefense(e)
	w.send(e, proto.CmdS2CInventorySync, 0, w.inventorySyncOf(e))
	w.send(e, proto.CmdS2CAttrSync, 0, w.attrSyncOf(e))
	if equipSlot == "wings" {
		w.broadcastAt(e.X, e.Y, proto.CmdS2CAOIspawn, proto.AOISpawn{Entities: w.snapshots([]int64{e.ID})})
	}
}

func (w *World) handleUnequip(sess *net.Session, seq uint32, equipSlot string) {
	if sess == nil {
		return
	}
	e := w.playerBySession(sess.ID())
	ok, msg := w.tryUnequip(e, equipSlot)
	_ = sess.Send(proto.CmdS2CEquipResult, seq, proto.EquipResult{OK: ok, Msg: msg, EquipSlot: equipSlot})
	if ok {
		w.afterGearChange(e, equipSlot)
	}
}

func (w *World) inventorySyncOf(e *Entity) proto.InventorySync {
	slots := make([]proto.InvSlot, bagCapacity(e))
	gold, cost, misses := 0, 0, 0
	var pity *proto.PityRules
	slotsOf := func(it Item) *int {
		if tpl, ok := w.itemTpl(it.TplID); ok && tpl.Type == "equip" && len(w.content.Gems.Levels) > 0 {
			n := w.gemSlots(it)
			return &n
		}
		return nil
	}
	if w.content != nil {
		cost = w.content.Gems.UnsocketGold
		pity = w.content.Pity
	}
	var worn []proto.WornSlot
	if e != nil {
		gold = e.Gold
		misses = e.ach.ExcellentMisses
		for i, s := range bagItems(e) {
			slots[i] = proto.InvSlot{Pity: s.Pity, Reforge: w.reforgeView(s), GemSlots: slotsOf(s), Slot: i, TplID: s.TplID, Count: s.Count, Lvl: s.Level, Exc: s.Exc, Luck: s.Luck}
		}
		w.previewPower(e, slots)
		for i, it := range bagItems(e) {
			if score := w.gearScore(it); score > 0 {
				delta := score - w.gearScore(e.Equip[w.content.Items[it.TplID].Slot])
				slots[i].Score, slots[i].ScoreDelta = score, &delta
			}
		}
		keys := make([]string, 0, len(e.Equip))
		for k := range e.Equip {
			keys = append(keys, k)
		}
		sort.Strings(keys)
		for _, k := range keys {
			it := e.Equip[k]
			if it.TplID <= 0 {
				continue
			}
			worn = append(worn, proto.WornSlot{Score: w.gearScore(it), Attune: w.elementView(it), Pity: it.Pity, Reforge: w.reforgeView(it), GemSlots: slotsOf(it), Slot: k, TplID: it.TplID, Lvl: it.Level, Exc: it.Exc, Luck: it.Luck})
		}
	}
	if worn == nil {
		worn = []proto.WornSlot{}
	}
	return proto.InventorySync{Loot: w.lootState(e), ExcellentEvery: excellentEvery, ExcellentMisses: misses, Buybacks: w.receiptViews(e), BagToken: bagToken(e), GearScore: w.content != nil && w.content.GearScore != nil, PityRules: pity, UnsocketGold: cost, Gold: gold, Slots: slots, Equip: worn, Capacity: bagCapacity(e), Maximum: eBagConfig(e).Maximum, ExpandStep: eBagConfig(e).Step, ExpandCost: eBagConfig(e).Cost}
}

func (w *World) snapshotPlayer(e *Entity) store.PlayerData {
	data := store.PlayerData{
		LastSeen:     time.Now().Unix(),
		Hunter:       e.hunter,
		BlackMarket:  e.blackMarket,
		Bounty:       e.bounty,
		Story:        e.story,
		Codex:        e.codex.Snapshot(),
		Achievements: e.ach,
		Pass:         e.pass,
		Arena:        e.arenaUsage,
		Dungeon:      e.dungeonUsage,
		Merc:         e.merc,
		Mounts:       e.mounts,
		Sprites:      e.sprites,
		Advance:      e.trial,
		Secret:       e.secret,
		TrialBest:    e.trialBest,
		DuelWins:     e.duelWins,
		DuelLosses:   e.duelLosses,
		Tower:        e.tower,
		Chain:        e.chain,
		Daily:        e.daily,
		Pending:      e.pendingOffline,
		AccountID:    e.AccountID,
		Name:         e.Name,
		Class:        e.Class,
		Power:        w.combatPower(e),
		Level:        e.Level,
		Rebirth:      e.Rebirth,
		Exp:          e.Exp,
		Str:          e.Str,
		Agi:          e.Agi,
		Vit:          e.Vit,
		Ene:          e.Ene,
		FreePoints:   e.FreePoints,
		HP:           e.HP,
		MP:           e.MP,
		Gold:         e.Gold,
		HornReadyMS:  e.HornReadyMS,
		QuickPhrases: e.QuickPhrases,
		BagCapacity:  bagCapacity(e),
		X:            e.X,
		Y:            e.Y,
		MapID:        w.mapID,
	}
	// An event instance is never a place to log back into.
	if w.instance && w.realm != nil {
		if home := w.realm.World(w.realm.defaultMap); home != nil {
			data.MapID = home.mapID
			data.X, data.Y = home.terrain.Spawn()
		}
	}
	for i, s := range e.Inv {
		if slotEmpty(s) {
			continue
		}
		data.Inventory = append(data.Inventory, store.InvSlot{Pity: s.Pity, Reforge: s.Reforge, Slot: i, TplID: s.TplID, Count: s.Count, Level: s.Level, Exc: s.Exc, Luck: s.Luck})
	}
	if data.Inventory == nil {
		data.Inventory = []store.InvSlot{}
	}
	keys := make([]string, 0, len(e.Equip))
	for k := range e.Equip {
		keys = append(keys, k)
	}
	sort.Strings(keys)
	for _, k := range keys {
		it := e.Equip[k]
		if it.TplID <= 0 {
			continue
		}
		data.Equipment = append(data.Equipment, store.EquipSlot{Pity: it.Pity, Reforge: it.Reforge, Slot: k, TplID: it.TplID, Level: it.Level, Exc: it.Exc, Luck: it.Luck})
	}
	if data.Equipment == nil {
		data.Equipment = []store.EquipSlot{}
	}
	data.SkillLevels = copyIntMap(e.SkillLevel)
	data.SkillExp = copyIntMap(e.SkillExp)
	data.SkillPractice = copyIntMap(e.SkillPractice)
	data.Talents, data.TalentRevision = e.Talents, e.TalentRevision
	data.SkillVariants = copyIntMap(e.SkillVariants)
	if !e.ultimateReady.IsZero() {
		data.UltimateReadyMS = e.ultimateReady.UnixMilli()
	}
	data.AFKHistory = e.afkHistory
	data.ComboBest = e.comboBest
	data.TravelReadyMS = e.travelReadyMS
	data.Streak = e.streak
	data.Honor = e.honor
	data.Honor.Bought = copyIntMap(e.honor.Bought)
	data.RuneMasks, data.RuneStock = copyIntMap(e.RuneMasks), e.RuneStock
	data.Quests = questSnapshot(e)
	data.Cargo = maps.Clone(e.cargo)
	data.CargoCosts = maps.Clone(e.cargoCosts)
	data.PKCount = e.PKCount
	data.WantedGold, data.WantedRev = e.wantedGold, e.wantedRev
	data.VaultCapacity, data.VaultGold, data.VaultRevision = e.VaultCapacity, e.VaultGold, e.VaultRevision
	for i, s := range e.Vault {
		if !slotEmpty(s) {
			data.Vault = append(data.Vault, store.InvSlot{Pity: s.Pity, Reforge: s.Reforge, Slot: i, TplID: s.TplID, Count: s.Count, Level: s.Level, Exc: s.Exc, Luck: s.Luck})
		}
	}
	return data
}

// storedItem rebuilds an item from a save row, clamping what a stale or
// edited row could get wrong: stack sizes, enhancement level, and option
// codes that this item cannot carry. Luck is preserved verbatim.
func (w *World) storedItem(tplID, count, level int, exc []string, luck bool) Item {
	tpl, ok := w.itemTpl(tplID)
	if ok && stacks(tpl) {
		return Item{TplID: tplID, Count: min(count, stackMax)}
	}
	it := Item{TplID: tplID, Count: 1, Level: min(max(level, 0), maxEnhance), Luck: luck}
	gems := 0
	attuned := false
	for _, code := range exc {
		if seq, found := strings.CutPrefix(code, wordPrefix); found && tpl.Type == "equip" && tpl.Slot != "wings" && validSequence(seq) && wordSequence(it) == "" {
			it.Exc = append(it.Exc, code)
			continue
		}
		if key, found := strings.CutPrefix(code, elementPrefix); found && tpl.Slot == "weapon" && !attuned && len(w.content.Element.Weakness[key]) > 0 {
			it.Exc = append(it.Exc, code)
			attuned = true
			continue
		}
		if tpl.Type == "equip" && gems < 3 && w.gemID(code) > 0 {
			it.Exc = append(it.Exc, code)
			gems++
			continue
		}
		if ok && (validExc(tpl, code) || w.validUpgradeCode(tpl, code)) && !slices.Contains(it.Exc, code) {
			it.Exc = append(it.Exc, code)
		}
	}
	return it
}

func copyIntMap(src map[int]int) map[int]int {
	if len(src) == 0 {
		return nil
	}
	dst := make(map[int]int, len(src))
	for k, v := range src {
		if k < 0 {
			continue
		}
		dst[k] = v
	}
	if len(dst) == 0 {
		return nil
	}
	return dst
}

func copyStringIntMap(src map[string]int) map[string]int {
	if len(src) == 0 {
		return nil
	}
	dst := make(map[string]int, len(src))
	for k, v := range src {
		if k == "" {
			continue
		}
		dst[k] = v
	}
	if len(dst) == 0 {
		return nil
	}
	return dst
}

func questSnapshot(e *Entity) map[int]store.QuestProgress {
	if e == nil || len(e.Quests) == 0 {
		return nil
	}
	out := make(map[int]store.QuestProgress, len(e.Quests))
	for id, st := range e.Quests {
		if id <= 0 || st == nil {
			continue
		}
		out[id] = store.QuestProgress{Kills: copyIntMap(st.Kills), Counts: copyStringIntMap(st.Counts), Done: st.Done}
	}
	if len(out) == 0 {
		return nil
	}
	return out
}

func (w *World) applyPlayerData(e *Entity, data store.PlayerData) {
	e.hunter = data.Hunter
	e.blackMarket = data.BlackMarket
	e.bounty = data.Bounty
	e.story = data.Story
	e.codex = data.Codex.Snapshot()
	e.ach = data.Achievements
	e.pass = data.Pass
	e.arenaUsage = data.Arena
	e.dungeonUsage = data.Dungeon
	e.merc = data.Merc
	e.mounts = data.Mounts
	e.sprites = data.Sprites
	e.riding = 0
	e.trial = data.Advance
	e.secret = data.Secret
	e.trialBest = data.TrialBest
	e.duelWins, e.duelLosses = data.DuelWins, data.DuelLosses
	e.tower = data.Tower
	e.chain = data.Chain
	e.daily = data.Daily
	e.lastSeen, e.pendingOffline = data.LastSeen, data.Pending
	e.Kind = "player"
	e.SpawnIdx = -1
	if e.SkillCD == nil {
		e.SkillCD = make(map[int]time.Time)
	}
	if data.Name != "" {
		e.Name = data.Name
	}
	if data.Class == 0 {
		e.Class = classWarrior
	} else {
		e.Class = data.Class
	}
	e.SkillLevel = map[int]int{}
	for id, lv := range data.SkillLevels {
		if id < 0 {
			continue
		}
		if lv < 1 {
			lv = 1
		}
		if lv > skillLevelMax {
			lv = skillLevelMax
		}
		e.SkillLevel[id] = lv
	}
	e.SkillExp = copyIntMap(data.SkillExp)
	e.SkillPractice = copyIntMap(data.SkillPractice)
	e.Talents, e.TalentRevision = data.Talents, data.TalentRevision
	e.SkillVariants = copyIntMap(data.SkillVariants)
	e.ultimateReady = time.Time{}
	if data.UltimateReadyMS > 0 {
		e.ultimateReady = time.UnixMilli(data.UltimateReadyMS)
	}
	e.afkHistory = data.AFKHistory
	e.comboBest = data.ComboBest
	e.travelReadyMS = data.TravelReadyMS
	e.combo = comboChain{}
	e.streak = data.Streak
	e.honor = data.Honor
	e.honor.Bought = copyIntMap(data.Honor.Bought)
	e.RuneMasks, e.RuneStock = copyIntMap(data.RuneMasks), data.RuneStock
	if e.SkillExp == nil {
		e.SkillExp = map[int]int{}
	}
	e.Quests = map[int]*QuestState{}
	for id, q := range data.Quests {
		if id <= 0 {
			continue
		}
		st := &QuestState{Done: q.Done, Kills: map[int]int{}, Counts: map[string]int{}}
		for tpl, n := range q.Kills {
			if tpl > 0 && n > 0 {
				st.Kills[tpl] = n
			}
		}
		for typ, n := range q.Counts {
			if typ != "" && n > 0 {
				st.Counts[typ] = n
			}
		}
		e.Quests[id] = st
	}
	e.Rebirth = min(max(data.Rebirth, 0), maxRebirth)
	e.Level = data.Level
	if e.Level < 1 {
		e.Level = 1
	}
	e.Exp = data.Exp
	if e.Exp < 0 {
		e.Exp = 0
	}
	e.Gold = data.Gold
	if e.Gold < 0 {
		e.Gold = 0
	}
	e.bagConfig = w.bagConfig()
	e.HornReadyMS = data.HornReadyMS
	e.QuickPhrases = data.QuickPhrases
	e.BagCapacity = max(data.BagCapacity, w.bagConfig().Initial)
	// Never destroy bought slots when an operator lowers the configured maximum.
	e.BagCapacity = min(e.BagCapacity, bagSize)
	e.Inv = [bagSize]Item{}
	for _, s := range data.Inventory {
		if s.Slot < 0 || s.Slot >= bagCapacity(e) || s.TplID <= 0 || s.Count <= 0 {
			continue
		}
		e.Inv[s.Slot] = w.storedItem(s.TplID, s.Count, s.Level, s.Exc, s.Luck)
		e.Inv[s.Slot].Pity = max(0, s.Pity)
		e.Inv[s.Slot].Reforge = s.Reforge
	}
	e.Equip = make(map[string]Item)
	for _, s := range data.Equipment {
		if !validEquipSlot(s.Slot) || s.TplID <= 0 {
			continue
		}
		it := w.storedItem(s.TplID, 1, s.Level, s.Exc, s.Luck)
		it.Pity = max(0, s.Pity)
		it.Reforge = s.Reforge
		e.Equip[s.Slot] = it
	}
	w.backfillCodex(e)
	e.visit(data.MapID)
	w.applyWarehouse(e, data)
	e.cargo = maps.Clone(data.Cargo)
	e.cargoCosts = maps.Clone(data.CargoCosts)
	e.PKCount = max(data.PKCount, 0)
	e.wantedGold, e.wantedRev = max(data.WantedGold, 0), data.WantedRev
	e.Str = data.Str
	e.Agi = data.Agi
	e.Vit = data.Vit
	e.Ene = data.Ene
	e.FreePoints = data.FreePoints
	if e.FreePoints < 0 {
		e.FreePoints = 0
	}
	if statsUnset(e) {
		points := e.FreePoints
		applyClassBase(w.catalog(), e)
		e.FreePoints = points
	}
	w.recompute(e, false)
	if data.HP <= 0 {
		e.HP = e.MaxHP
		e.Dead = false
	} else {
		e.HP = data.HP
		if e.HP > e.MaxHP {
			e.HP = e.MaxHP
		}
	}
	if data.MP < 0 {
		e.MP = 0
	} else {
		e.MP = data.MP
		if e.MP > e.MaxMP {
			e.MP = e.MaxMP
		}
	}
	x, y := data.X, data.Y
	if w.terrain == nil || data.MapID != w.mapID || !w.terrain.IsWalkable(x, y) {
		if w.terrain != nil {
			x, y = w.terrain.Spawn()
		}
	}
	e.X, e.Y = x, y
}

func (w *World) applyWarehouse(e *Entity, data store.PlayerData) {
	e.VaultCapacity, e.VaultGold, e.VaultRevision = data.VaultCapacity, data.VaultGold, data.VaultRevision
	e.Vault = [vaultSize]Item{}
	for _, s := range data.Vault {
		if s.Slot < 0 || s.Slot >= vaultSize || s.TplID <= 0 || s.Count <= 0 {
			continue
		}
		e.Vault[s.Slot] = w.storedItem(s.TplID, s.Count, s.Level, s.Exc, s.Luck)
		e.Vault[s.Slot].Pity = max(0, s.Pity)
		e.Vault[s.Slot].Reforge = s.Reforge
	}
}

func (w *World) loadPlayerInto(e *Entity) (bool, error) {
	if w == nil || w.players == nil || e == nil || e.AccountID == 0 {
		return false, nil
	}
	data, err := w.players.LoadPlayer(context.Background(), e.AccountID)
	if errors.Is(err, store.ErrNotFound) {
		w.applyWarehouse(e, data)
		return false, nil
	}
	if err != nil {
		return false, err
	}
	w.applyPlayerData(e, data)
	return true, nil
}

func (w *World) savePlayer(e *Entity) {
	if w == nil || w.players == nil || e == nil || e.Kind != "player" || e.AccountID == 0 {
		return
	}
	if err := w.players.SavePlayer(context.Background(), w.snapshotPlayer(e)); err != nil {
		w.log.Warn("save player", "account", e.AccountID, "entity", e.ID, "err", err)
		return
	}
	e.lastSave = time.Now()
	e.dirty = false
}

func (w *World) tickAutosave(now time.Time) {
	if w == nil || w.players == nil {
		return
	}
	for _, e := range w.entities {
		if e == nil || e.Kind != "player" || e.AccountID == 0 {
			continue
		}
		interval := playerSaveEvery
		if e.dirty {
			interval = playerDirtySaveEvery
		}
		if !e.lastSave.IsZero() && now.Sub(e.lastSave) < interval {
			continue
		}
		w.savePlayer(e)
	}
}

func (w *World) saveAllPlayers() {
	if w == nil || w.players == nil {
		return
	}
	for _, e := range w.entities {
		if e != nil && e.Kind == "player" {
			w.savePlayer(e)
		}
	}
}

func (w *World) onAddStat(sess *net.Session, f proto.Frame) {
	var req proto.AddStatReq
	if err := json.Unmarshal(f.Payload, &req); err != nil {
		_ = sess.Send(proto.CmdS2CAddStatResult, f.Seq, proto.AddStatResult{OK: false, Msg: msgBadPayload})
		return
	}
	w.post(func(w *World) { w.handleAddStat(sess, f.Seq, req.Stat) })
}

func (w *World) handleAddStat(sess *net.Session, seq uint32, stat string) {
	res := w.addStatPoint(w.playerOf(sess), stat)
	_ = sess.Send(proto.CmdS2CAddStatResult, seq, res)
	if !res.OK {
		return
	}
	if e := w.playerOf(sess); e != nil {
		w.send(e, proto.CmdS2CAttrSync, 0, w.attrSyncOf(e))
		w.advanceGuide(e, guideAddStat)
		w.savePlayer(e)
	}
}

func (w *World) addStatPoint(e *Entity, stat string) proto.AddStatResult {
	fail := func(msg string) proto.AddStatResult {
		res := proto.AddStatResult{OK: false, Msg: msg, Stat: stat}
		if e != nil {
			res.Str, res.Agi, res.Vit, res.Ene, res.FreePoints = e.Str, e.Agi, e.Vit, e.Ene, e.FreePoints
		}
		return res
	}
	if e == nil || e.Kind != "player" {
		return fail(msgNotInGame)
	}
	if e.Dead {
		return fail(msgDead)
	}
	switch stat {
	case "str", "agi", "vit", "ene":
	default:
		return fail(msgBadStat)
	}
	if e.FreePoints < 1 {
		return fail(msgNoPoints)
	}
	oldHP, oldMP := e.MaxHP, e.MaxMP
	switch stat {
	case "str":
		e.Str++
	case "agi":
		e.Agi++
	case "vit":
		e.Vit++
	case "ene":
		e.Ene++
	}
	e.FreePoints--
	w.recompute(e, false)
	if e.MaxHP > oldHP {
		e.HP += e.MaxHP - oldHP
		if e.HP > e.MaxHP {
			e.HP = e.MaxHP
		}
	}
	if e.MaxMP > oldMP {
		e.MP += e.MaxMP - oldMP
		if e.MP > e.MaxMP {
			e.MP = e.MaxMP
		}
	}
	return proto.AddStatResult{
		OK: true, Msg: msgOK, Stat: stat,
		Str: e.Str, Agi: e.Agi, Vit: e.Vit, Ene: e.Ene, FreePoints: e.FreePoints,
	}
}
