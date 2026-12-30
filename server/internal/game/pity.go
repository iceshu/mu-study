package game

import (
	"fmt"
	"os"

	"mirserver/internal/proto"
)

const msgNoCharm = "幸运符不足或本次不可使用"

func (c *Content) loadPity(path string) error {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil
	}
	var p proto.PityRules
	if err := readYAML(path, &p); err != nil {
		return err
	}
	if p.Cap < 1 || p.Cap > 100 || p.Step < 1 || p.Step > 100 || p.Boost < 1 || p.Boost > 100 || c.Items[p.Charm].Type != "charm" {
		return fmt.Errorf("pity.yaml: invalid cap, step, boost or charm")
	}
	c.Pity = &p
	return nil
}

func pityRate(p *proto.PityRules, base, failures int) int {
	if failures >= p.Cap {
		return 100
	}
	return min(100, base+max(0, failures)*p.Step)
}
