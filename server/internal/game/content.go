package game

import (
	"fmt"
	"os"
	"path/filepath"
	"regexp"
	"slices"
	"strconv"
	"sync"

	"gopkg.in/yaml.v3"
	"mirserver/internal/proto"
)

// PetrifyGazeTpl configures an optional monster hard-CC pulse in tile units.
type PetrifyGazeTpl struct {
	IntervalSec  float64 `yaml:"intervalSec" json:"intervalSec"`
	TriggerRange int     `yaml:"triggerRange" json:"triggerRange"`
	Radius       int     `yaml:"radius" json:"radius"`
	DurationSec  float64 `yaml:"durationSec" json:"durationSec"`
}

// MonsterTpl is one row of configs/monsters.yaml.
// Boss raises the excellent-drop and jewel odds. Static monsters (the Blood
// Castle gate and crystal) never move or swing. Event monsters only appear
// in event waves, so they have no spawn group.
type MonsterTpl struct {
	ID        string  `yaml:"id"`
	TplID     int     `yaml:"tplId"`
	Name      string  `yaml:"name"`
	Level     int     `yaml:"level"`
	Scale     float64 `yaml:"scale"`
	Rank      string  `yaml:"rank"` // normal, elite, boss; empty for legacy templates
	HP        int     `yaml:"hp"`
	Atk       int     `yaml:"atk"`
	Def       int     `yaml:"def"`
	DamageMin int     `yaml:"damageMin"`
	DamageMax int     `yaml:"damageMax"`
	// AttackRate / DefenseRate are PvM hit rates: OpenMU values for tplId 1-8,
	// level-fitted estimates otherwise. Static gate/crystal retain zero rates.
	AttackRate  int             `yaml:"attackRate" json:"attackRate,omitempty"`
	DefenseRate int             `yaml:"defenseRate" json:"defenseRate,omitempty"`
	Exp         int             `yaml:"exp"`
	AggroRange  int             `yaml:"aggroRange"`
	Speed       int             `yaml:"speed"`
	RespawnSec  int             `yaml:"respawnSec"`
	GoldMin     int             `yaml:"goldMin"`
	GoldMax     int             `yaml:"goldMax"`
	Boss        bool            `yaml:"boss"`
	Static      bool            `yaml:"static"`
	Event       bool            `yaml:"event"`
	Drops       []DropTpl       `yaml:"drops"`
	PetrifyGaze *PetrifyGazeTpl `yaml:"petrifyGaze,omitempty" json:"petrifyGaze,omitempty"`
	// Optional monster AI behaviours. Zero values preserve the legacy melee AI.
	PackAggroRange  int     `yaml:"packAggroRange,omitempty" json:"packAggroRange,omitempty"`
	Ranged          bool    `yaml:"ranged,omitempty" json:"ranged,omitempty"`
	KiteDistance    int     `yaml:"kiteDistance,omitempty" json:"kiteDistance,omitempty"`
	FleeHPPercent   int     `yaml:"fleeHpPercent,omitempty" json:"fleeHpPercent,omitempty"`
	FleeSeconds     float64 `yaml:"fleeSeconds,omitempty" json:"fleeSeconds,omitempty"`
	SlamRadius      int     `yaml:"slamRadius,omitempty" json:"slamRadius,omitempty"`
	SlamWindupSec   float64 `yaml:"slamWindupSec,omitempty" json:"slamWindupSec,omitempty"`
	SlamCooldownSec float64 `yaml:"slamCooldownSec,omitempty" json:"slamCooldownSec,omitempty"`
	SlamDamage      int     `yaml:"slamDamage,omitempty" json:"slamDamage,omitempty"`
}

// DropTpl is one roll on a monster's drop table. Chance is 0..1.
type DropTpl struct {
	TplID  int     `yaml:"tplId"`
	Count  int     `yaml:"count"`
	Chance float64 `yaml:"chance"`
}

// ItemTpl is a consumable (type hp/mp), a jewel (type jewel: stacks, used by
// enhancement and the chaos machine), or a piece of gear (type equip).
// Wings (slot wings) add DmgUp/Absorb percent instead of flat stats.
// Enhancement level and excellent options live on the item instance.
type ItemTpl struct {
	Gem      *GemInfo `yaml:"-" json:"gem,omitempty"`
	TplID    int      `yaml:"tplId" json:"tplId"`
	Name     string   `yaml:"name" json:"name"`
	Type     string   `yaml:"type" json:"type"`
	Amount   int      `yaml:"amount" json:"amount,omitempty"`
	Slot     string   `yaml:"slot" json:"slot,omitempty"`
	Atk      int      `yaml:"atk" json:"atk,omitempty"`
	AtkMin   int      `yaml:"atkMin" json:"atkMin,omitempty"`
	AtkMax   int      `yaml:"atkMax" json:"atkMax,omitempty"`
	Def      int      `yaml:"def" json:"def,omitempty"`
	Matk     int      `yaml:"matk" json:"matk,omitempty"`
	Mdef     int      `yaml:"mdef" json:"mdef,omitempty"`
	HP       int      `yaml:"hp" json:"hp,omitempty"`
	MP       int      `yaml:"mp" json:"mp,omitempty"`
	Price    int      `yaml:"price" json:"price,omitempty"`
	ReqLevel int      `yaml:"reqLevel" json:"reqLevel,omitempty"`
	// Classes lists who may equip it; empty means every class. ReqClass is
	// the legacy single-class form, folded into Classes at load.
	Classes  []int `yaml:"classes,flow" json:"classes,omitempty"`
	ReqClass int   `yaml:"reqClass,omitempty" json:"-"`
	ReqStr   int   `yaml:"reqStr" json:"reqStr,omitempty"`
	ReqAgi   int   `yaml:"reqAgi" json:"reqAgi,omitempty"`
	ReqEne   int   `yaml:"reqEne" json:"reqEne,omitempty"`
	Starter  bool  `yaml:"starter" json:"starter,omitempty"`
	DmgUp    int   `yaml:"dmgUp" json:"dmgUp,omitempty"`
	Absorb   int   `yaml:"absorb" json:"absorb,omitempty"`
	// SetID groups equipment into a set; 0 means no set. Bonuses live in
	// sets.yaml and are applied once in gearTotals.
	SetID int `yaml:"setId" json:"setId,omitempty"`
	// Speed and Stack are shown by the client only; the server caps every
	// stack at stackMax and has no attack-speed rule yet.
	Speed int `yaml:"speed" json:"speed,omitempty"`
	Stack int `yaml:"stack" json:"stack,omitempty"`
}

// SetRule is one equipment set. Bonuses are cumulative: wearing 4 pieces
// grants every tier whose Count <= 4 (typically 2 and 4).
type SetRule struct {
	ID      int            `yaml:"id" json:"id"`
	Name    string         `yaml:"name" json:"name"`
	Bonuses []SetBonusTier `yaml:"bonuses" json:"bonuses"`
}

// SetBonusTier lists flat stats and percentage points granted when at least Count pieces of the
// set are worn.
type SetBonusTier struct {
	Count   int `yaml:"count" json:"count"`
	Atk     int `yaml:"atk" json:"atk"`
	Matk    int `yaml:"matk" json:"matk,omitempty"`
	Def     int `yaml:"def" json:"def"`
	HP      int `yaml:"hp" json:"hp,omitempty"`
	CritPct int `yaml:"critPct" json:"critPct,omitempty"`
	ExpPct  int `yaml:"expPct" json:"expPct,omitempty"`
}

// ExpCurve is configs/exp.yaml.
// The next level costs max(1, floor(coeff*level^power + linear*level) / rate).
type ExpCurve struct {
	Coeff  float64 `yaml:"coeff" json:"coeff"`
	Power  float64 `yaml:"power" json:"power"`
	Linear float64 `yaml:"linear" json:"linear"`
	Rate   int     `yaml:"rate" json:"rate"`
}

// SkillTpl is one ability. Kind defaults to "phys".
// The cast multiplier is Mult * (10+3*(level-1)) / 10, level 1..3.
// Heal restores round(matk*mult)+HealFlat. Dot deals round(matk*mult) each
// second for DurationMs (minimum 1). Buff cuts incoming damage by ShieldPct
// percent until DurationMs elapses. AOERadius controls splash independently of cast range.
type SkillTpl struct {
	Ultimate  bool    `yaml:"ultimate" json:"ultimate,omitempty"`
	ID        int     `yaml:"id" json:"id"`
	Name      string  `yaml:"name" json:"name"`
	Range     int     `yaml:"range" json:"range"`
	CDMs      int     `yaml:"cdMs" json:"cdMs"`
	MP        int     `yaml:"mp" json:"mp"`
	Mult      float64 `yaml:"mult" json:"mult"`
	AOE       bool    `yaml:"aoe" json:"aoe"`
	AOERadius int     `yaml:"aoeRadius" json:"aoeRadius,omitempty"`
	// Classes lists who may cast it; empty means every class. ReqClass is the
	// legacy single-class form, folded into Classes at load.
	Classes    []int  `yaml:"classes,flow" json:"classes,omitempty"`
	ReqClass   int    `yaml:"reqClass,omitempty" json:"-"`
	Kind       string `yaml:"kind" json:"kind"`
	DurationMs int    `yaml:"durationMs" json:"durationMs,omitempty"`
	ShieldPct  int    `yaml:"shieldPct" json:"shieldPct,omitempty"`
	HealFlat   int    `yaml:"healFlat" json:"healFlat,omitempty"`
	// ReqLevel / LearnGold gate first learning; UpgradeGold[0]/[1] are costs
	// to reach skill level 2 / 3 via gold (proficiency upgrade stays free).
	ReqLevel    int   `yaml:"reqLevel" json:"reqLevel,omitempty"`
	LearnGold   int   `yaml:"learnGold" json:"learnGold,omitempty"`
	UpgradeGold []int `yaml:"upgradeGold,flow" json:"upgradeGold,omitempty"`
}

// ClassTpl is one playable class (configs/classes.yaml). ID is stored on
// accounts and must never be reused; Key names client art and effects.
// Naked HP = BaseHP + Vit*HPPerVit; MP = BaseMP + floor(Ene*MPPerEne) at
// 0.1 precision. Skills is the HUD slot order. Wings is the chaos result.
type ClassTpl struct {
	AdvanceFrom    int     `yaml:"advanceFrom,omitempty" json:"advanceFrom"`
	AdvanceLevel   int     `yaml:"advanceLevel,omitempty" json:"advanceLevel"`
	AdvanceQuestID int     `yaml:"advanceQuestId,omitempty" json:"advanceQuestId"`
	ID             int     `yaml:"id" json:"id"`
	Key            string  `yaml:"key" json:"key"`
	Name           string  `yaml:"name" json:"name"`
	Str            int     `yaml:"str" json:"str"`
	Agi            int     `yaml:"agi" json:"agi"`
	Vit            int     `yaml:"vit" json:"vit"`
	Ene            int     `yaml:"ene" json:"ene"`
	BaseHP         int     `yaml:"baseHp" json:"baseHp"`
	HPPerVit       int     `yaml:"hpPerVit" json:"hpPerVit"`
	BaseMP         int     `yaml:"baseMp" json:"baseMp"`
	MPPerEne       float64 `yaml:"mpPerEne" json:"mpPerEne"`
	MatkFromEne    bool    `yaml:"matkFromEne,omitempty" json:"matkFromEne"`
	Skills         []int   `yaml:"skills,flow" json:"skills"`
	Wings          int     `yaml:"wings,omitempty" json:"wings"`
	Wings2         int     `yaml:"wings2,omitempty" json:"wings2"`
}

// allowsClass reports whether a class list admits class. Empty admits all.
func allowsClass(classes []int, class int) bool {
	return len(classes) == 0 || slices.Contains(classes, class)
}

// allowsClass includes ancestor permissions: promotion must not disable the
// original kit or equipment. The bound also makes invalid admin drafts safe.
func (c *Content) allowsClass(classes []int, class int) bool {
	if c == nil {
		return allowsClass(classes, class)
	}
	for range len(c.Classes) + 1 {
		if allowsClass(classes, class) {
			return true
		}
		cl, ok := c.Classes[class]
		if !ok || cl.AdvanceFrom == 0 {
			return false
		}
		class = cl.AdvanceFrom
	}
	return false
}

// foldReqClass converts the legacy reqClass field into a classes list.
func foldReqClass(classes []int, req int) []int {
	if len(classes) == 0 && req != 0 {
		return []int{req}
	}
	return classes
}

// NpcTpl is a villager standing on Map. Type is shop, quest, normal,
// teleport (offers the map list), chaos (混沌合成), or event (the entrance
// of EventID). Kind on the map is "npc".
type NpcTpl struct {
	ID      int    `yaml:"id" json:"id"`
	Name    string `yaml:"name" json:"name"`
	Map     string `yaml:"map" json:"map"`
	X       int    `yaml:"x" json:"x"`
	Y       int    `yaml:"y" json:"y"`
	Type    string `yaml:"type" json:"type"`
	ShopID  int    `yaml:"shopId" json:"shopId"`
	EventID string `yaml:"eventId" json:"eventId"`
	// Vault makes this NPC the keeper of every account's vault (仓库).
	Vault  bool     `yaml:"vault" json:"vault"`
	Dialog []string `yaml:"dialog" json:"dialog"`
	// Greeting is the offline / pre-reply line shown by the client HUD.
	// Online talk still uses Dialog via S2C_NpcDialog.
	Greeting string `yaml:"greeting" json:"greeting"`
}

// ShopOffer is one row a shop sells. Price is what the player pays.
type ShopOffer struct {
	TplID int `yaml:"tplId" json:"tplId"`
	Price int `yaml:"price" json:"price"`
}

// ShopTpl is one shop inventory.
type ShopTpl struct {
	ID    int         `yaml:"id" json:"id"`
	Items []ShopOffer `yaml:"items" json:"items"`
}

// QuestObjective is a progress counter. Type "kill" uses TplID as the monster
// template; guide types (move/attack/skill/…) ignore TplID.
type QuestObjective struct {
	Type  string `yaml:"type" json:"type"`
	TplID int    `yaml:"tplId" json:"tplId"`
	Count int    `yaml:"count" json:"count"`
}

// QuestItem is one reward stack.
type QuestItem struct {
	TplID int `yaml:"tplId" json:"tplId"`
	Count int `yaml:"count" json:"count"`
}

// QuestReward is granted together. If the bag cannot hold Items, nothing is granted.
type QuestReward struct {
	Exp   int         `yaml:"exp" json:"exp"`
	Gold  int         `yaml:"gold" json:"gold"`
	Items []QuestItem `yaml:"items" json:"items"`
}

// QuestTarget is an optional navigation point for the client tracker.
// Used when the objective is not a kill (guide chain) or when spawn data is missing.
type QuestTarget struct {
	Map string `yaml:"map" json:"map"`
	X   int    `yaml:"x" json:"x"`
	Y   int    `yaml:"y" json:"y"`
}

// QuestTpl is offered and turned in at NpcID.
// Requires gates sequential unlock; AutoStart/AutoComplete drive the G13 guide chain.
type QuestTpl struct {
	ID           int              `yaml:"id" json:"id"`
	Name         string           `yaml:"name" json:"name"`
	NpcID        int              `yaml:"npcId" json:"npcId"`
	MinLevel     int              `yaml:"minLevel" json:"minLevel"`
	Requires     int              `yaml:"requires,omitempty" json:"requires,omitempty"`
	AutoStart    bool             `yaml:"autoStart,omitempty" json:"autoStart,omitempty"`
	AutoComplete bool             `yaml:"autoComplete,omitempty" json:"autoComplete,omitempty"`
	TravelUnlock string           `yaml:"travelUnlock,omitempty" json:"travelUnlock,omitempty"`
	Target       *QuestTarget     `yaml:"target,omitempty" json:"target,omitempty"`
	Objectives   []QuestObjective `yaml:"objectives" json:"objectives"`
	Rewards      QuestReward      `yaml:"rewards" json:"rewards"`
}

// SpawnTpl keeps Count monsters alive around (X, Y) on Map.
type SpawnTpl struct {
	TplID  int    `yaml:"tplId"`
	Map    string `yaml:"map"`
	X      int    `yaml:"x"`
	Y      int    `yaml:"y"`
	Count  int    `yaml:"count"`
	Radius int    `yaml:"radius"`
}

// Content is the in-memory catalog. Player rows live in the account store.
type Content struct {
	Economy      economyConfig
	Inherit      InheritRules
	Element      ElementRules
	MailDays     int
	Chain        ChainRules
	Travel       TravelRules
	BossAlertSec int
	GearScore    *gearScoreConfig
	AFKHistory   int
	Combo        ComboRules
	Streak       StreakRules
	Honor        HonorRules
	Rune         RuneRules
	Salvage      SalvageRules
	Reforge      ReforgeRules
	Gems         GemRules
	Mounts       []Mount
	MountSkins   []MountSkin
	Merc         []MercTier
	Tame         TameConfig
	WingRecipe   AdvanceRule
	Pets         PetConfig
	Expedition   []ExpeditionRoute

	ExpeditionSeason []int
	ChainSeason      []int
	TrustSeason      []int

	Sprites      []Sprite
	SpriteEvo    SpriteEvo
	FishContest  FishContestConfig
	FishSeason   []int
	MineSeason   []int
	CraftSeason  []int
	Weekly       WeeklyConfig
	Race         RaceConfig
	RaceSeason   RaceSeasonConfig
	TowerSeason  []int
	SpriteArena  SpriteArenaConfig
	SpriteSeason []int
	Beast        SpriteArenaConfig
	BeastSeason  []int
	Arena        ArenaConfig
	ArenaSeason  []int
	Ladder       LadderConfig
	Hall         HallConfig
	Dungeon      DungeonConfig
	Advancement  []advanceStage
	Secret       SecretConfig
	RealmSeason  []int
	Trial        TrialConfig
	TrialSeason  []int
	Duel         DuelConfig
	DuelSeason   []int
	TeamRaid     TeamRaidConfig
	Tower        TowerConfig
	lfg          lfgConfig
	affixes      []proto.Affix
	Dice         diceConfig
	DiceSeason   []int
	Heist        heistConfig
	VaultSeason  []int
	Wanted       wantedConfig
	BossRush     bossRushConfig
	DungeonSpeed []int
	SeasonBoss   seasonBossConfig
	WorldRaid    worldRaidConfig
	Blessing     blessingConfig
	Campfire     campfireConfig
	WeeklyAct    weeklyActConfig
	Festival     festivalConfig
	MonthSignin  monthSigninConfig
	Totem        totemConfig
	Artifact     artifactConfig
	Runeword     wordConfig
	Caravan      caravanConfig
	Quiz         QuizConfig
	QuizSeason   []int
	Pity         *proto.PityRules
	Trust        TrustConfig
	Preset       PresetConfig
	SkillPreset  SkillPresetConfig
	Follow       FollowConfig
	Sweep        SweepConfig
	FirstClear   []FirstReward
	Wheel        WheelRules
	WheelSeason  []int
	Escort       EscortConfig
	Treasure     TreasureConfig

	TreasureSeason []int
	MarketSeason   []int
	CaravanSeason  []int

	Mining       MiningConfig
	Craft        CraftConfig
	Fishing      FishingConfig
	Farm         FarmConfig
	FarmSeason   []int
	EscortSeason []int
	FarmHelp     FarmHelpConfig
	Housing      HousingConfig

	Fashion       WeeklyConfig
	FashionSeason []int
	WallSeason    []int
	PacketSeason  []int
	RaidSeason    []int
	SiegeSeason   []int
	WarSeason     []int

	Invasion     invasionConfig
	MapEvents    mapEventConfig
	Bounty       BountyConfig
	BountySeason []int
	Hunter       HunterConfig
	BlackMarket  BlackMarketConfig
	PriceWatch   PriceWatchConfig
	Stall        StallConfig
	Story        []Chapter
	Codex        CodexConfig
	Achievements []Achievement
	AchievShop   achievementShop
	titleTiers   []titleTier
	Wardrobe     []Costume
	Comeback     ComebackConfig
	Seven        SevenConfig
	Pass         PassConfig
	Mentor       MentorConfig
	Friends      FriendConfig
	Marriage     MarriageConfig
	Couple       CoupleConfig
	Daily        DailyConfig
	Bag          BagConfig
	Warehouse    WarehouseConfig
	Upgrades     map[int]UpgradeRule
	Sets         map[int]SetRule
	Recipes      map[int]ChaosRecipe
	npcMu        sync.RWMutex
	Classes      map[int]ClassTpl
	Monsters     map[int]MonsterTpl
	Items        map[int]ItemTpl
	Skills       map[int]SkillTpl
	Spawns       []SpawnTpl
	NPCs         map[int]NpcTpl
	Shops        map[int]ShopTpl
	Quests       map[int]QuestTpl
	Rebirth      RebirthRules
	Exp          ExpCurve
	Combat       CombatRules
	// Version is a hash of the published catalog; clients refetch on change.
	Version string
	catalog *catalogStore
}

type classFile struct {
	Classes []ClassTpl `yaml:"classes"`
}
type monsterFile struct {
	Monsters []MonsterTpl `yaml:"monsters"`
}
type itemFile struct {
	Items []ItemTpl `yaml:"items"`
}
type skillFile struct {
	Skills []SkillTpl `yaml:"skills"`
}
type spawnFile struct {
	Spawns []SpawnTpl `yaml:"spawns"`
}
type npcFile struct {
	NPCs []NpcTpl `yaml:"npcs"`
}
type shopFile struct {
	Shops []ShopTpl `yaml:"shops"`
}
type questFile struct {
	Quests []QuestTpl `yaml:"quests"`
}

// LoadContent reads the yaml tables in dir. classes.yaml is optional (the
// built-in three classes apply); every class's skills, the basic skills 0/1,
// and the two potions must exist.
func LoadContent(dir string) (*Content, error) {
	var mf monsterFile
	if err := readYAML(filepath.Join(dir, "monsters.yaml"), &mf); err != nil {
		return nil, err
	}
	var inf itemFile
	if err := readYAML(filepath.Join(dir, "items.yaml"), &inf); err != nil {
		return nil, err
	}
	var sf skillFile
	if err := readYAML(filepath.Join(dir, "skills.yaml"), &sf); err != nil {
		return nil, err
	}
	var sp spawnFile
	if err := readYAML(filepath.Join(dir, "spawns.yaml"), &sp); err != nil {
		return nil, err
	}
	var nf npcFile
	if err := readYAML(filepath.Join(dir, "npcs.yaml"), &nf); err != nil {
		return nil, err
	}
	var shf shopFile
	if err := readYAML(filepath.Join(dir, "shops.yaml"), &shf); err != nil {
		return nil, err
	}
	var qf questFile
	if err := readYAML(filepath.Join(dir, "quests.yaml"), &qf); err != nil {
		return nil, err
	}
	var ef ExpCurve
	if err := readYAML(filepath.Join(dir, "exp.yaml"), &ef); err != nil {
		return nil, err
	}
	if ef.Coeff <= 0 || ef.Power <= 0 || ef.Linear < 0 || ef.Rate < 1 {
		return nil, fmt.Errorf("exp curve is incomplete")
	}
	classes := defaultClasses()
	if _, err := os.Stat(filepath.Join(dir, "classes.yaml")); err == nil {
		var cf classFile
		if err := readYAML(filepath.Join(dir, "classes.yaml"), &cf); err != nil {
			return nil, err
		}
		classes = cf.Classes
	} else if !os.IsNotExist(err) {
		return nil, err
	}

	c := &Content{
		Classes:  make(map[int]ClassTpl, len(classes)),
		Monsters: make(map[int]MonsterTpl, len(mf.Monsters)),
		Items:    make(map[int]ItemTpl, len(inf.Items)),
		Skills:   make(map[int]SkillTpl, len(sf.Skills)),
		Spawns:   sp.Spawns,
		NPCs:     make(map[int]NpcTpl, len(nf.NPCs)),
		Shops:    make(map[int]ShopTpl, len(shf.Shops)),
		Quests:   make(map[int]QuestTpl, len(qf.Quests)),
		Exp:      ef,
		Combat:   defaultCombatRules(),
	}
	if _, err := os.Stat(filepath.Join(dir, "combat.yaml")); err == nil {
		var rules CombatRules
		if err := readYAML(filepath.Join(dir, "combat.yaml"), &rules); err != nil {
			return nil, err
		}
		c.Combat = rules
	} else if !os.IsNotExist(err) {
		return nil, err
	}
	var uf struct {
		Upgrades []UpgradeRule `yaml:"upgrades"`
		Recipes  []ChaosRecipe `yaml:"recipes"`
	}
	if _, err := os.Stat(filepath.Join(dir, "upgrades.yaml")); err == nil {
		if err := readYAML(filepath.Join(dir, "upgrades.yaml"), &uf); err != nil {
			return nil, err
		}
	} else if !os.IsNotExist(err) {
		return nil, err
	}
	c.Upgrades = map[int]UpgradeRule{}
	for _, r := range uf.Upgrades {
		if _, dup := c.Upgrades[r.ID]; dup {
			return nil, fmt.Errorf("duplicate upgrade %d", r.ID)
		}
		c.Upgrades[r.ID] = r
	}
	c.Sets = map[int]SetRule{}
	var setsFile struct {
		Sets []SetRule `yaml:"sets"`
	}
	if _, err := os.Stat(filepath.Join(dir, "sets.yaml")); err == nil {
		if err := readYAML(filepath.Join(dir, "sets.yaml"), &setsFile); err != nil {
			return nil, err
		}
	} else if !os.IsNotExist(err) {
		return nil, err
	}
	for _, s := range setsFile.Sets {
		if err := validateSet(s); err != nil {
			return nil, err
		}
		if _, dup := c.Sets[s.ID]; dup {
			return nil, fmt.Errorf("duplicate set %d", s.ID)
		}
		c.Sets[s.ID] = s
	}
	c.Recipes = map[int]ChaosRecipe{}
	for _, r := range uf.Recipes {
		if _, dup := c.Recipes[r.ID]; dup {
			return nil, fmt.Errorf("duplicate recipe %d", r.ID)
		}
		c.Recipes[r.ID] = r
	}
	ids := map[string]int{}
	for _, m := range mf.Monsters {
		if m.Rank != "" && (m.Rank != "normal" && m.Rank != "elite" && m.Rank != "boss" || m.Boss != (m.Rank == "boss") || m.Level <= 0 || m.Scale <= 0) {
			return nil, fmt.Errorf("monster tpl %d has invalid region metadata", m.TplID)
		}
		if m.TplID <= 0 || m.Name == "" || m.ID == "" || m.HP <= 0 || m.RespawnSec <= 0 {
			return nil, fmt.Errorf("monster tpl %d is incomplete", m.TplID)
		}
		if m.DamageMin < 0 || m.DamageMax < 0 || m.DamageMax < m.DamageMin {
			return nil, fmt.Errorf("monster tpl %d has a bad damage range", m.TplID)
		}
		if m.Atk == 0 && m.DamageMax > 0 {
			m.Atk = m.DamageMax
		}
		if m.AggroRange < 0 || m.Speed < 0 || m.Atk < 0 || m.Def < 0 || m.Exp < 0 || m.AttackRate < 0 || m.DefenseRate < 0 {
			return nil, fmt.Errorf("monster tpl %d has a negative stat", m.TplID)
		}
		if prev, dup := ids[m.ID]; dup {
			return nil, fmt.Errorf("duplicate monster id %s on tpl %d and %d", m.ID, prev, m.TplID)
		}
		ids[m.ID] = m.TplID
		if m.GoldMin < 0 || m.GoldMax < 0 || m.GoldMax < m.GoldMin {
			return nil, fmt.Errorf("monster tpl %d has a bad gold range", m.TplID)
		}
		for _, d := range m.Drops {
			if d.TplID <= 0 || d.Count <= 0 || d.Chance < 0 || d.Chance > 1 {
				return nil, fmt.Errorf("monster tpl %d has a bad drop", m.TplID)
			}
		}
		if _, dup := c.Monsters[m.TplID]; dup {
			return nil, fmt.Errorf("duplicate monster tpl %d", m.TplID)
		}
		c.Monsters[m.TplID] = m
	}
	for _, cl := range classes {
		if err := validClass(cl); err != nil {
			return nil, err
		}
		if _, dup := c.Classes[cl.ID]; dup {
			return nil, fmt.Errorf("duplicate class %d", cl.ID)
		}
		c.Classes[cl.ID] = cl
	}
	for _, it := range inf.Items {
		it.Classes = foldReqClass(it.Classes, it.ReqClass)
		it.ReqClass = 0
		if err := validItem(it); err != nil {
			return nil, err
		}
		if _, dup := c.Items[it.TplID]; dup {
			return nil, fmt.Errorf("duplicate item tpl %d", it.TplID)
		}
		c.Items[it.TplID] = it
	}
	for _, sk := range sf.Skills {
		sk.Classes = foldReqClass(sk.Classes, sk.ReqClass)
		sk.ReqClass = 0
		if err := validSkill(&sk); err != nil {
			return nil, err
		}
		if _, dup := c.Skills[sk.ID]; dup {
			return nil, fmt.Errorf("duplicate skill %d", sk.ID)
		}
		c.Skills[sk.ID] = sk
	}
	if err := fillTown(c, nf.NPCs, shf.Shops, qf.Quests); err != nil {
		return nil, err
	}
	perTpl := map[int]int{}
	for _, s := range c.Spawns {
		if _, ok := c.Monsters[s.TplID]; !ok {
			return nil, fmt.Errorf("spawn references unknown monster %d", s.TplID)
		}
		if s.Map == "" {
			return nil, fmt.Errorf("spawn of tpl %d names no map", s.TplID)
		}
		if s.Count <= 0 || s.Radius < 0 {
			return nil, fmt.Errorf("spawn of tpl %d has a bad count or radius", s.TplID)
		}
		perTpl[s.TplID]++
	}
	// Every wild monster must be met somewhere: 2..5 groups, a boss 1..2.
	// Event monsters are spawned by event waves only.
	for id, m := range c.Monsters {
		n := perTpl[id]
		lo, hi := 2, 5
		switch {
		case m.Event:
			lo, hi = 0, 0
		case m.Boss:
			lo, hi = 1, 2
		case m.Rank != "":
			// Region-authored monsters may have a single canonical spawn group.
			lo, hi = 1, 5
		}
		if n < lo || n > hi {
			return nil, fmt.Errorf("monster tpl %d has %d spawn groups, want %d..%d", id, n, lo, hi)
		}
	}
	if err := c.loadInherit(filepath.Join(dir, "inherit.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadMail(filepath.Join(dir, "mail.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadChain(filepath.Join(dir, "chain.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadTrustSeason(filepath.Join(dir, "trustseason.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadChainSeason(filepath.Join(dir, "chainseason.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadTravel(filepath.Join(dir, "travel.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadBossAlert(filepath.Join(dir, "bossalert.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadGearScore(filepath.Join(dir, "gearscore.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadAFK(filepath.Join(dir, "afkreport.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadCombo(filepath.Join(dir, "combo.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadStreak(filepath.Join(dir, "streak.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadHonor(filepath.Join(dir, "honor.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadRune(filepath.Join(dir, "rune.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadSalvage(filepath.Join(dir, "salvage.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadElement(filepath.Join(dir, "element.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadReforge(filepath.Join(dir, "reforge.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadGems(filepath.Join(dir, "gems.yaml")); err != nil {
		return nil, err
	}
	if err := validateCatalog(c); err != nil {
		return nil, err
	}
	seenUpgrade := map[string]bool{}
	for _, r := range c.Upgrades {
		if err := validateUpgrade(r, c.Items); err != nil {
			return nil, err
		}
		key := upgradeCode(r.Kind, r.Target)
		if seenUpgrade[key] {
			return nil, fmt.Errorf("duplicate upgrade target %s", key)
		}
		seenUpgrade[key] = true
	}
	for _, r := range c.Recipes {
		if err := validateRecipe(r, c.Items); err != nil {
			return nil, err
		}
	}
	for _, it := range c.Items {
		if it.SetID == 0 {
			continue
		}
		if _, ok := c.Sets[it.SetID]; !ok {
			return nil, fmt.Errorf("item tpl %d names unknown set %d", it.TplID, it.SetID)
		}
		if it.Type != "equip" {
			return nil, fmt.Errorf("item tpl %d cannot join a set", it.TplID)
		}
	}
	if err := c.publishCatalog(); err != nil {
		return nil, err
	}
	var bagErr error
	c.Bag, bagErr = loadBagConfig(filepath.Join(dir, "bag.yaml"))
	if bagErr != nil {
		return nil, bagErr
	}
	if err := c.loadWarehouse(filepath.Join(dir, "warehouse.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadHall(filepath.Join(dir, "hall.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadLadder(filepath.Join(dir, "ladder.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadArena(filepath.Join(dir, "arena.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadArenaSeason(filepath.Join(dir, "arenaseason.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadDungeon(filepath.Join(dir, "party_dungeon.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadHousing(filepath.Join(dir, "housing.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadFarm(filepath.Join(dir, "farm.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadFarmSeason(filepath.Join(dir, "farmseason.yaml")); err != nil {
		return nil, err
	}
	if len(c.Farm.Crops) > 0 {
		if err := c.loadFarmHelp(filepath.Join(dir, "farmhelp.yaml")); err != nil {
			return nil, err
		}
	}
	if err := c.loadEscort(filepath.Join(dir, "escort.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadEscortSeason(filepath.Join(dir, "escortseason.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadMining(filepath.Join(dir, "mining.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadFishing(filepath.Join(dir, "fishing.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadEconomy(filepath.Join(dir, "economy.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadCraft(filepath.Join(dir, "craft.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadTreasure(filepath.Join(dir, "treasure.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadTreasureSeason(filepath.Join(dir, "treasureseason.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadPity(filepath.Join(dir, "pity.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadRuneword(filepath.Join(dir, "runeword.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadDungeonSpeed(filepath.Join(dir, "dungeonspeed.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadBossRush(filepath.Join(dir, "bossrush.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadSeasonBoss(filepath.Join(dir, "seasonboss.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadWorldRaid(filepath.Join(dir, "worldraid.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadBlessing(filepath.Join(dir, "blessing.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadCampfire(filepath.Join(dir, "campfire.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadTotem(filepath.Join(dir, "totem.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadArtifact(filepath.Join(dir, "artifact.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadCaravan(filepath.Join(dir, "caravan.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadMarketSeason(filepath.Join(dir, "marketseason.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadCaravanSeason(filepath.Join(dir, "caravanseason.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadWanted(filepath.Join(dir, "wanted.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadHeist(filepath.Join(dir, "vault.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadVaultSeason(filepath.Join(dir, "vaultseason.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadDice(filepath.Join(dir, "dice.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadDiceSeason(filepath.Join(dir, "diceseason.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadQuiz(filepath.Join(dir, "quiz.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadQuizSeason(filepath.Join(dir, "quizseason.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadFollow(filepath.Join(dir, "follow.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadSkillPreset(filepath.Join(dir, "skillpreset.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadPreset(filepath.Join(dir, "preset.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadTrust(filepath.Join(dir, "trust.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadWheel(filepath.Join(dir, "wheel.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadWheelSeason(filepath.Join(dir, "wheelseason.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadFirstClear(filepath.Join(dir, "firstclear.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadSweep(filepath.Join(dir, "sweep.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadAdvancement(filepath.Join(dir, "advance.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadSecret(filepath.Join(dir, "realm.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadRealmSeason(filepath.Join(dir, "realmseason.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadLFG(filepath.Join(dir, "lfg.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadAffixes(filepath.Join(dir, "affix.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadTeamRaid(filepath.Join(dir, "teamraid.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadDuel(filepath.Join(dir, "duel.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadDuelSeason(filepath.Join(dir, "duelseason.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadTrial(filepath.Join(dir, "trial.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadTrialSeason(filepath.Join(dir, "trialseason.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadTower(filepath.Join(dir, "tower.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadAchievements(filepath.Join(dir, "achievements.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadTitleWall(filepath.Join(dir, "titlewall.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadWardrobe(filepath.Join(dir, "wardrobe.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadFashion(filepath.Join(dir, "fashion.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadWarSeason(filepath.Join(dir, "warseason.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadSiegeSeason(filepath.Join(dir, "siegeseason.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadRaidSeason(filepath.Join(dir, "raidseason.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadPacketSeason(filepath.Join(dir, "packetseason.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadWallSeason(filepath.Join(dir, "wallseason.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadFashionSeason(filepath.Join(dir, "fashionseason.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadSprites(filepath.Join(dir, "sprites.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadExpeditionSeason(filepath.Join(dir, "expeditionseason.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadBeastSeason(filepath.Join(dir, "beastseason.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadSpriteSeason(filepath.Join(dir, "spriteseason.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadWings(filepath.Join(dir, "wings.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadCraftSeason(filepath.Join(dir, "craftseason.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadMineSeason(filepath.Join(dir, "mineseason.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadFishSeason(filepath.Join(dir, "fishseason.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadFishContest(filepath.Join(dir, "fishcontest.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadWeekly(filepath.Join(dir, "contest.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadTowerSeason(filepath.Join(dir, "towerseason.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadRaceSeason(filepath.Join(dir, "raceseason.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadRace(filepath.Join(dir, "race.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadMountSkins(filepath.Join(dir, "mountskin.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadMounts(filepath.Join(dir, "mounts.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadMerc(filepath.Join(dir, "merc.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadTame(filepath.Join(dir, "tame.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadMarriage(filepath.Join(dir, "marriage.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadCouple(filepath.Join(dir, "coupledungeon.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadFriends(filepath.Join(dir, "friends.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadMentor(filepath.Join(dir, "mentor.yaml")); err != nil {
		return nil, err
	}
	if c.Mentor.Min > 0 {
		if err := c.loadMentorShop(filepath.Join(dir, "mentorshop.yaml")); err != nil {
			return nil, err
		}
	}
	if err := c.loadDaily(filepath.Join(dir, "daily.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadFestival(filepath.Join(dir, "festival.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadMonthSignin(filepath.Join(dir, "monthsignin.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadWeeklyAct(filepath.Join(dir, "weeklyact.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadRebirth(filepath.Join(dir, "rebirth.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadComeback(filepath.Join(dir, "comeback.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadSeven(filepath.Join(dir, "sevenday.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadPass(filepath.Join(dir, "pass.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadMapEvents(dir); err != nil {
		return nil, err
	}
	if err := c.loadInvasion(dir); err != nil {
		return nil, err
	}
	if err := c.loadBounty(dir); err != nil {
		return nil, err
	}
	if err := c.loadBountySeason(filepath.Join(dir, "bountyseason.yaml")); err != nil {
		return nil, err
	}
	if err := readYAML(filepath.Join(dir, "stall.yaml"), &c.Stall); err != nil {
		return nil, err
	}
	if !c.Stall.valid() {
		return nil, fmt.Errorf("invalid stall.yaml")
	}
	if err := readYAML(filepath.Join(dir, "pricewatch.yaml"), &c.PriceWatch); err != nil {
		return nil, err
	}
	if p := c.PriceWatch; p.Limit < 1 || p.Limit > 20 || p.CooldownMinutes < 1 || p.CooldownMinutes > 1440 {
		return nil, fmt.Errorf("invalid pricewatch.yaml")
	}
	if err := c.loadBlackMarket(filepath.Join(dir, "blackmarket.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadHunter(filepath.Join(dir, "hunter.yaml")); err != nil {
		return nil, err
	}
	if err := c.loadStory(dir); err != nil {
		return nil, err
	}
	if err := c.loadCodex(dir); err != nil {
		return nil, err
	}
	if err := c.loadAchievementShop(filepath.Join(dir, "achievshop.yaml")); err != nil {
		return nil, err
	}
	return c, nil
}

func validateSet(s SetRule) error {
	if s.ID <= 0 || s.Name == "" || len(s.Bonuses) == 0 {
		return fmt.Errorf("invalid set %d", s.ID)
	}
	seen := map[int]bool{}
	for _, b := range s.Bonuses {
		if (b.Count != 2 && b.Count != 4 && b.Count != 6) || seen[b.Count] ||
			min(b.Atk, b.Matk, b.Def, b.HP, b.CritPct, b.ExpPct) < 0 ||
			max(b.CritPct, b.ExpPct) > 100 ||
			max(b.Atk, b.Matk, b.Def, b.HP, b.CritPct, b.ExpPct) == 0 {
			return fmt.Errorf("set %d has a bad bonus tier", s.ID)
		}
		seen[b.Count] = true
	}
	return nil
}

func validItem(it ItemTpl) error {
	if it.TplID <= 0 || it.Name == "" {
		return fmt.Errorf("item tpl %d is incomplete", it.TplID)
	}
	if it.Matk < 0 || it.Mdef < 0 || it.Price < 0 {
		return fmt.Errorf("item tpl %d has a bad requirement", it.TplID)
	}
	switch it.Type {
	case "hp", "mp":
		if it.Amount <= 0 || it.Slot != "" || it.Starter {
			return fmt.Errorf("item tpl %d is incomplete", it.TplID)
		}
	case "jewel", "horn", "treasure", "charm", "essence":
		if it.Slot != "" || it.Starter {
			return fmt.Errorf("item tpl %d is incomplete", it.TplID)
		}
	case "equip":
		if !validEquipSlot(it.Slot) {
			return fmt.Errorf("item tpl %d has a bad slot", it.TplID)
		}
		if it.Atk < 0 || it.AtkMin < 0 || it.AtkMax < 0 || it.AtkMax < it.AtkMin || it.Def < 0 || it.HP < 0 || it.MP < 0 {
			return fmt.Errorf("item tpl %d has a bad requirement", it.TplID)
		}
		if it.DmgUp < 0 || it.Absorb < 0 || it.Absorb > 50 || ((it.DmgUp > 0 || it.Absorb > 0) && it.Slot != "wings") {
			return fmt.Errorf("item tpl %d has bad wing stats", it.TplID)
		}
		if it.ReqLevel < 0 || it.ReqStr < 0 || it.ReqAgi < 0 || it.ReqEne < 0 || it.SetID < 0 || !validClassList(it.Classes) {
			return fmt.Errorf("item tpl %d has a bad requirement", it.TplID)
		}
	default:
		return fmt.Errorf("item tpl %d is incomplete", it.TplID)
	}
	return nil
}

func validSkill(sk *SkillTpl) error {
	if sk.Ultimate && (sk.ReqLevel != 50 || len(sk.Classes) != 1 || sk.CDMs < 60000 || sk.ID <= 1) {
		return fmt.Errorf("skill %d needs a single class, Lv50 and a long ultimate cooldown", sk.ID)
	}
	if sk.AOERadius < 0 {
		return fmt.Errorf("skill %d has negative aoeRadius", sk.ID)
	}
	if sk.AOE && sk.AOERadius == 0 {
		sk.AOERadius = sk.Range
	}
	if sk.Kind == "" {
		sk.Kind = "phys"
	}
	switch sk.Kind {
	case "phys", "magic", "heal", "buff", "dot", "dash":
	default:
		return fmt.Errorf("skill %d has a bad kind", sk.ID)
	}
	if sk.Name == "" || sk.Range < 0 || sk.CDMs < 0 || sk.MP < 0 || (sk.Mult <= 0 && sk.Kind != "dash") {
		return fmt.Errorf("skill %d is incomplete", sk.ID)
	}
	if !validClassList(sk.Classes) || sk.DurationMs < 0 || sk.HealFlat < 0 {
		return fmt.Errorf("skill %d is incomplete", sk.ID)
	}
	if sk.ReqLevel < 0 || sk.LearnGold < 0 {
		return fmt.Errorf("skill %d has bad learn gates", sk.ID)
	}
	for _, g := range sk.UpgradeGold {
		if g < 0 {
			return fmt.Errorf("skill %d has bad upgradeGold", sk.ID)
		}
	}
	switch sk.Kind {
	case "buff":
		if sk.DurationMs <= 0 || sk.ShieldPct <= 0 || sk.ShieldPct > 100 {
			return fmt.Errorf("skill %d is incomplete", sk.ID)
		}
	case "dot":
		if sk.DurationMs <= 0 {
			return fmt.Errorf("skill %d is incomplete", sk.ID)
		}
	}
	return nil
}

func fillTown(c *Content, npcs []NpcTpl, shops []ShopTpl, quests []QuestTpl) error {
	for _, n := range npcs {
		switch n.Type {
		case "shop", "quest", "normal", "teleport", "chaos":
		case "event":
			if n.EventID == "" {
				return fmt.Errorf("event npc %d names no event", n.ID)
			}
		default:
			return fmt.Errorf("npc %d has a bad type", n.ID)
		}
		if n.ID <= 0 || n.Name == "" || n.Map == "" || len(n.Dialog) == 0 {
			return fmt.Errorf("npc %d is incomplete", n.ID)
		}
		if _, dup := c.NPCs[n.ID]; dup {
			return fmt.Errorf("duplicate npc %d", n.ID)
		}
		c.NPCs[n.ID] = n
	}
	for _, s := range shops {
		if s.ID <= 0 || len(s.Items) == 0 {
			return fmt.Errorf("shop %d is incomplete", s.ID)
		}
		seen := map[int]struct{}{}
		for _, it := range s.Items {
			if _, ok := c.Items[it.TplID]; !ok || it.Price <= 0 {
				return fmt.Errorf("shop %d has a bad item %d", s.ID, it.TplID)
			}
			if _, dup := seen[it.TplID]; dup {
				return fmt.Errorf("shop %d lists item %d twice", s.ID, it.TplID)
			}
			seen[it.TplID] = struct{}{}
		}
		if _, dup := c.Shops[s.ID]; dup {
			return fmt.Errorf("duplicate shop %d", s.ID)
		}
		c.Shops[s.ID] = s
	}
	for _, n := range c.NPCs {
		if n.Type == "shop" {
			if _, ok := c.Shops[n.ShopID]; !ok {
				return fmt.Errorf("npc %d references unknown shop %d", n.ID, n.ShopID)
			}
			continue
		}
		if n.ShopID != 0 {
			return fmt.Errorf("npc %d is not a shop", n.ID)
		}
	}
	for _, q := range quests {
		if q.ID <= 0 || q.Name == "" || q.MinLevel < 1 || q.Rewards.Exp < 0 || q.Rewards.Gold < 0 {
			return fmt.Errorf("quest %d is incomplete", q.ID)
		}
		if _, ok := c.NPCs[q.NpcID]; !ok {
			return fmt.Errorf("quest %d references unknown npc %d", q.ID, q.NpcID)
		}
		if len(q.Objectives) == 0 {
			return fmt.Errorf("quest %d is incomplete", q.ID)
		}
		if q.Target != nil && q.Target.Map == "" {
			return fmt.Errorf("quest %d target names no map", q.ID)
		}
		for _, obj := range q.Objectives {
			if obj.Count <= 0 {
				return fmt.Errorf("quest %d has a bad objective", q.ID)
			}
			switch {
			case obj.Type == "kill":
				if _, ok := c.Monsters[obj.TplID]; !ok {
					return fmt.Errorf("quest %d references unknown monster %d", q.ID, obj.TplID)
				}
			case isGuideObjective(obj.Type):
				// guide types need no monster tpl
			default:
				return fmt.Errorf("quest %d has a bad objective", q.ID)
			}
		}
		for _, it := range q.Rewards.Items {
			if it.Count <= 0 {
				return fmt.Errorf("quest %d has a bad reward", q.ID)
			}
			if _, ok := c.Items[it.TplID]; !ok {
				return fmt.Errorf("quest %d rewards unknown item %d", q.ID, it.TplID)
			}
		}
		if _, dup := c.Quests[q.ID]; dup {
			return fmt.Errorf("duplicate quest %d", q.ID)
		}
		c.Quests[q.ID] = q
	}
	for id, q := range c.Quests {
		if q.Requires == 0 {
			continue
		}
		if q.Requires == id {
			return fmt.Errorf("quest %d requires itself", id)
		}
		if _, ok := c.Quests[q.Requires]; !ok {
			return fmt.Errorf("quest %d requires unknown quest %d", id, q.Requires)
		}
	}
	if len(c.NPCs) == 0 || len(c.Shops) == 0 || len(c.Quests) == 0 {
		return fmt.Errorf("content: npcs, shops, and quests are required")
	}
	return nil
}

// defaultClasses is used when configs/classes.yaml is absent. It matches the
// shipped file so tests that copy only the older tables keep the same rules.
func defaultClasses() []ClassTpl {
	return []ClassTpl{
		{ID: 1, Key: "knight", Name: "剑士", Str: 28, Agi: 20, Vit: 25, Ene: 10, BaseHP: 110, HPPerVit: 3, BaseMP: 20, MPPerEne: 1.1, Skills: []int{101, 102}, Wings: 403},
		{ID: 2, Key: "mage", Name: "魔法师", Str: 18, Agi: 18, Vit: 15, Ene: 30, BaseHP: 60, HPPerVit: 2, BaseMP: 60, MPPerEne: 2, MatkFromEne: true, Skills: []int{201, 202, 203}, Wings: 402},
		{ID: 3, Key: "elf", Name: "妖精", Str: 22, Agi: 25, Vit: 20, Ene: 15, BaseHP: 80, HPPerVit: 2, BaseMP: 30, MPPerEne: 1.1, MatkFromEne: true, Skills: []int{301, 302, 303}, Wings: 401},
		{ID: 7, Key: "gladiator", Name: "魔剑士", Str: 24, Agi: 18, Vit: 20, Ene: 20, BaseHP: 95, HPPerVit: 2, BaseMP: 40, MPPerEne: 1.5, MatkFromEne: true, Skills: []int{101, 201, 102, 203}, Wings: 403},
	}
}

var classKeyPattern = regexp.MustCompile(`^[a-z][a-z0-9_]{0,31}$`)

func validClass(cl ClassTpl) error {
	if cl.ID <= 0 || cl.Name == "" || !classKeyPattern.MatchString(cl.Key) {
		return fmt.Errorf("class %d is incomplete", cl.ID)
	}
	if cl.Str <= 0 || cl.Agi <= 0 || cl.Vit <= 0 || cl.Ene <= 0 || cl.BaseHP <= 0 || cl.HPPerVit < 0 || cl.BaseMP < 0 || cl.MPPerEne < 0 {
		return fmt.Errorf("class %d has a bad stat", cl.ID)
	}
	if len(cl.Skills) == 0 {
		return fmt.Errorf("class %d has no skills", cl.ID)
	}
	return nil
}

// validClassList rejects non-positive and repeated ids; existence is checked
// against the class table in validateCatalog.
func validClassList(ids []int) bool {
	seen := map[int]bool{}
	for _, id := range ids {
		if id <= 0 || seen[id] {
			return false
		}
		seen[id] = true
	}
	return true
}

// validateCatalog checks cross-table references: class kits and wings, the
// basic skills and potions, starter uniqueness per slot and class, drops.
func validateCatalog(c *Content) error {
	if len(c.Classes) == 0 {
		return fmt.Errorf("content: at least one class is required")
	}
	keys := map[string]int{}
	for _, cl := range c.Classes {
		if prev, dup := keys[cl.Key]; dup {
			return fmt.Errorf("class key %s used by class %d and %d", cl.Key, prev, cl.ID)
		}
		keys[cl.Key] = cl.ID
		if cl.AdvanceFrom == 0 {
			if cl.AdvanceLevel != 0 || cl.AdvanceQuestID != 0 {
				return fmt.Errorf("class %d advancement requirements without advanceFrom", cl.ID)
			}
		} else {
			if cl.AdvanceLevel < 1 {
				return fmt.Errorf("class %d invalid advanceLevel", cl.ID)
			}
			if _, ok := c.Quests[cl.AdvanceQuestID]; !ok {
				return fmt.Errorf("class %d unknown advanceQuestId %d", cl.ID, cl.AdvanceQuestID)
			}
			seen := map[int]bool{cl.ID: true}
			for id := cl.AdvanceFrom; id != 0; {
				if seen[id] {
					return fmt.Errorf("class %d advancement cycle", cl.ID)
				}
				seen[id] = true
				parent, ok := c.Classes[id]
				if !ok {
					return fmt.Errorf("class %d unknown advanceFrom %d", cl.ID, id)
				}
				id = parent.AdvanceFrom
			}
			for _, other := range c.Classes {
				if other.ID != cl.ID && other.AdvanceFrom == cl.AdvanceFrom {
					return fmt.Errorf("class %d ambiguous advancement", cl.ID)
				}
			}
		}
		for _, id := range cl.Skills {
			sk, ok := c.Skills[id]
			if !ok {
				return fmt.Errorf("class %d lists unknown skill %d", cl.ID, id)
			}
			if !c.allowsClass(sk.Classes, cl.ID) {
				return fmt.Errorf("class %d lists skill %d it cannot cast", cl.ID, id)
			}
		}
		if cl.Wings != 0 {
			it, ok := c.Items[cl.Wings]
			if !ok || it.Slot != "wings" {
				return fmt.Errorf("class %d wings %d is not a wings item", cl.ID, cl.Wings)
			}
			if !c.allowsClass(it.Classes, cl.ID) {
				return fmt.Errorf("class %d cannot wear its wings %d", cl.ID, cl.Wings)
			}
		}
		if cl.Wings2 != 0 {
			it, ok := c.Items[cl.Wings2]
			if !ok || it.Slot != "wings" {
				return fmt.Errorf("class %d wings2 %d is not a wings item", cl.ID, cl.Wings2)
			}
			if !c.allowsClass(it.Classes, cl.ID) {
				return fmt.Errorf("class %d cannot wear its wings2 %d", cl.ID, cl.Wings2)
			}
		}
	}
	for _, sk := range c.Skills {
		for _, id := range sk.Classes {
			if _, ok := c.Classes[id]; !ok {
				return fmt.Errorf("skill %d names unknown class %d", sk.ID, id)
			}
		}
	}
	for _, id := range []int{0, 1} {
		if _, ok := c.Skills[id]; !ok {
			return fmt.Errorf("missing skill %d", id)
		}
	}
	for _, id := range []int{101, 102} {
		if _, ok := c.Items[id]; !ok {
			return fmt.Errorf("missing potion tpl %d", id)
		}
	}
	starters := map[string]int{}
	for _, it := range c.Items {
		for _, id := range it.Classes {
			if _, ok := c.Classes[id]; !ok {
				return fmt.Errorf("item tpl %d names unknown class %d", it.TplID, id)
			}
		}
		if !it.Starter {
			continue
		}
		owners := it.Classes
		if len(owners) == 0 {
			owners = []int{0}
		}
		for _, cls := range owners {
			key := it.Slot + "#" + strconv.Itoa(cls)
			if prev, ok := starters[key]; ok {
				return fmt.Errorf("starter slot %s claimed by item %d and %d", it.Slot, prev, it.TplID)
			}
			starters[key] = it.TplID
		}
	}
	for _, m := range c.Monsters {
		for _, d := range m.Drops {
			if _, ok := c.Items[d.TplID]; !ok {
				return fmt.Errorf("monster tpl %d drops unknown item %d", m.TplID, d.TplID)
			}
		}
	}
	return nil
}

func readYAML(path string, dest any) error {
	b, err := os.ReadFile(path)
	if err != nil {
		return fmt.Errorf("read %s: %w", path, err)
	}
	if err := yaml.Unmarshal(b, dest); err != nil {
		return fmt.Errorf("parse %s: %w", path, err)
	}
	return nil
}
