package proto

const CmdS2CBossContest uint16 = 1154

type BossScore struct {
	Name   string `json:"name"`
	Damage int    `json:"damage"`
	Rank   int    `json:"rank"`
}

type BossContest struct {
	Encounter *BossSlot   `json:"encounter,omitempty"`
	ID        string      `json:"id"`
	HP        int         `json:"hp"`
	MaxHP     int         `json:"maxHp"`
	MinDamage int         `json:"minDamage"`
	Players   []BossScore `json:"players"`
	Guilds    []BossScore `json:"guilds"`
	Me        BossScore   `json:"me"`
	Champion  string      `json:"champion"`
	Killer    string      `json:"killer"`
	Live      bool        `json:"live"`
}
