package proto

// SetChange is one threshold crossed by a legal equip simulation.
type SetChange struct {
	Name   string         `json:"name"`
	Before int            `json:"before"`
	After  int            `json:"after"`
	Stats  map[string]int `json:"stats"`
}
