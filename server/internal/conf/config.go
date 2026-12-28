package conf

import (
	"fmt"
	"os"

	"gopkg.in/yaml.v3"
)

// MapDef is one map the realm can host. Instance maps (活动副本) are never
// loaded as a shared world; each event run gets a fresh copy.
// MinLevel and Fee gate teleporting there. Safe lists rectangles
// [x0, y0, x1, y1] (inclusive tiles) where players cannot fight each other.
type MapDef struct {
	ID       string `yaml:"id"`
	Path     string `yaml:"path"`
	Name     string `yaml:"name"`
	MinLevel int    `yaml:"minLevel"`
	Fee      int    `yaml:"fee"`
	Instance bool   `yaml:"instance"`
	// DirectEntryOnly hosts a shared verification map without a teleport entrance.
	// Fee is not meaningful until an entrance is designed.
	DirectEntryOnly bool     `yaml:"directEntryOnly"`
	Safe            [][4]int `yaml:"safe"`
}

// Config is the server configuration.
// Do not add credential fields here, and do not log the raw file.
type Config struct {
	Listen              string   `yaml:"listen"`
	WSPath              string   `yaml:"wsPath"`
	HeartbeatTimeoutSec int      `yaml:"heartbeatTimeoutSec"`
	DefaultMap          string   `yaml:"defaultMap"`
	Maps                []MapDef `yaml:"maps"`
	// DBPath is the SQLite file with accounts and characters, relative to the
	// working directory.
	DBPath string `yaml:"dbPath"`
}

// Normalize fills empty fields with P0 defaults. With no maps configured the
// realm hosts only the newbie map.
func (c *Config) Normalize() {
	if c.Listen == "" {
		c.Listen = "127.0.0.1:18080"
	}
	if c.WSPath == "" {
		c.WSPath = "/ws"
	}
	if c.HeartbeatTimeoutSec <= 0 {
		c.HeartbeatTimeoutSec = 60
	}
	if c.DBPath == "" {
		c.DBPath = "data/mirserver.db"
	}
	if len(c.Maps) == 0 {
		c.Maps = []MapDef{{ID: "newbie", Path: "configs/maps/newbie.tmj", Name: "newbie"}}
	}
	if c.DefaultMap == "" {
		c.DefaultMap = c.Maps[0].ID
	}
	for i := range c.Maps {
		if c.Maps[i].Name == "" {
			c.Maps[i].Name = c.Maps[i].ID
		}
	}
}

// Validate rejects map lists the realm cannot host.
func (c *Config) Validate() error {
	seen := map[string]bool{}
	for _, m := range c.Maps {
		if m.ID == "" || m.Path == "" {
			return fmt.Errorf("map %q needs id and path", m.ID)
		}
		if seen[m.ID] {
			return fmt.Errorf("duplicate map %q", m.ID)
		}
		if m.MinLevel < 0 || m.Fee < 0 {
			return fmt.Errorf("map %q has a negative minLevel or fee", m.ID)
		}
		for _, r := range m.Safe {
			if r[0] < 0 || r[1] < 0 || r[0] > r[2] || r[1] > r[3] {
				return fmt.Errorf("map %q has a bad safe zone %v", m.ID, r)
			}
		}
		seen[m.ID] = true
	}
	def, ok := c.Map(c.DefaultMap)
	if !ok {
		return fmt.Errorf("defaultMap %q is not in maps", c.DefaultMap)
	}
	if def.Instance {
		return fmt.Errorf("defaultMap %q is an instance map", c.DefaultMap)
	}
	return nil
}

// Map finds a map definition by id.
func (c *Config) Map(id string) (MapDef, bool) {
	for _, m := range c.Maps {
		if m.ID == id {
			return m, true
		}
	}
	return MapDef{}, false
}

// Load reads YAML config from path, applies defaults, and validates maps.
func Load(path string) (Config, error) {
	b, err := os.ReadFile(path)
	if err != nil {
		return Config{}, fmt.Errorf("read config: %w", err)
	}
	var cfg Config
	if err := yaml.Unmarshal(b, &cfg); err != nil {
		return Config{}, fmt.Errorf("parse config: %w", err)
	}
	cfg.Normalize()
	if err := cfg.Validate(); err != nil {
		return Config{}, err
	}
	return cfg, nil
}
