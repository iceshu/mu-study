package game

import (
	"fmt"
	"log/slog"
	"mirserver/internal/store"
)

type MentorShop struct {
	Bonuses []int `json:"bonuses"`
	Offers  []struct {
		ID   int    `json:"id"`
		Name string `yaml:"-" json:"name"`
		Cost int    `json:"cost"`
	} `json:"offers"`
}

func (c *Content) loadMentorShop(path string) error {
	var shop MentorShop
	if err := readYAML(path, &shop); err != nil {
		return err
	}
	if len(shop.Bonuses) != len(c.Mentor.Rewards) || len(shop.Offers) != 3 {
		return fmt.Errorf("mentorshop.yaml: expected one bonus per milestone and three offers")
	}
	for _, v := range shop.Bonuses {
		if v < 1 || v > 1000000 {
			return fmt.Errorf("mentorshop.yaml: invalid bonus %d", v)
		}
	}
	allowed := map[int]bool{tplBless: true, tplSoul: true, tplLife: true, tplChaos: true}
	for i := range shop.Offers {
		o := &shop.Offers[i]
		o.Name = c.Items[o.ID].Name
		if !allowed[o.ID] || o.Name == "" || o.Cost < 1 || o.Cost > 1000000 {
			return fmt.Errorf("mentorshop.yaml: invalid or duplicate offer %d", o.ID)
		}
		delete(allowed, o.ID)
	}
	c.Mentor.Shop = shop
	return nil
}

// Called under the same book lock as milestone credits. Serial survives restarts.
func (b *mentorBook) exchange(id int64, item, cost int, serial int64) string {
	m := b.records[id]
	for _, o := range b.cfg.Shop.Offers {
		if o.ID != item {
			continue
		}
		if serial != m.ShopSerial+1 || cost != o.Cost {
			return "兑换信息已更新，请重新确认"
		}
		if m.Points < o.Cost {
			return "师徒值不足"
		}
		m.Points -= o.Cost
		m.ShopSerial++
		mail := store.MailDraft{AccountID: id, Title: "师徒商店 · " + o.Name, Body: fmt.Sprintf("消耗 %d 师徒值兑换", o.Cost), Attachments: []store.MailAttachment{{TplID: o.ID, Count: 1}}}
		if err := b.db.SaveMentors([]store.MentorRecord{m}, []store.MailDraft{mail}); err != nil {
			slog.Error("mentor exchange", "err", err)
			return "兑换失败，请重试"
		}
		b.records[id] = m
		return o.Name + "已寄送，请查收邮件"
	}
	return "商品不存在"
}
