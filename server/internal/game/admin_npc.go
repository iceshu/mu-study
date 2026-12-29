package game

import (
	"crypto/sha256"
	"crypto/subtle"
	_ "embed"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"path/filepath"
	"sort"
	"strconv"
	"strings"

	"mirserver/internal/proto"
)

//go:embed admin.html
var adminPage []byte

// AdminHandler exposes the login shell publicly, but authenticates every API
// method before parsing input or touching disk. An empty token disables all routes.
func (r *Realm) AdminHandler(token, path string) http.Handler {
	expected := sha256.Sum256([]byte(token))
	return http.HandlerFunc(func(w http.ResponseWriter, req *http.Request) {
		w.Header().Set("Cache-Control", "no-store")
		if token == "" {
			http.Error(w, "admin disabled", 503)
			return
		}
		if req.URL.Path == "/admin/" && req.Method == http.MethodGet {
			w.Header().Set("Content-Type", "text/html; charset=utf-8")
			w.Write(adminPage)
			return
		}
		supplied := strings.TrimPrefix(req.Header.Get("Authorization"), "Bearer ")
		actual := sha256.Sum256([]byte(supplied))
		if !strings.HasPrefix(req.Header.Get("Authorization"), "Bearer ") || subtle.ConstantTimeCompare(expected[:], actual[:]) != 1 {
			http.Error(w, "unauthorized", 401)
			return
		}
		if req.URL.Path == "/admin/api/announce" {
			r.adminAnnounce(w, req)
			return
		}
		if t, ok := adminTables[req.URL.Path]; ok {
			t.serve(r, w, req, filepath.Dir(path))
			return
		}
		if req.URL.Path != "/admin/api/npcs" {
			http.NotFound(w, req)
			return
		}
		if req.Method == http.MethodGet {
			snapshot := r.currentContent().SnapshotNPCs()
			ns := make([]NpcTpl, 0, len(snapshot))
			for _, n := range snapshot {
				ns = append(ns, n)
			}
			sort.Slice(ns, func(i, j int) bool { return ns[i].ID < ns[j].ID })
			w.Header().Set("Content-Type", "application/json")
			json.NewEncoder(w).Encode(ns)
			return
		}
		if req.Method != http.MethodPut && req.Method != http.MethodPost && req.Method != http.MethodDelete {
			http.Error(w, "method not allowed", 405)
			return
		}
		var n NpcTpl
		if req.Method == http.MethodDelete && req.URL.Query().Get("id") != "" {
			n.ID, _ = strconv.Atoi(req.URL.Query().Get("id"))
		} else {
			dec := json.NewDecoder(http.MaxBytesReader(w, req.Body, 1<<20))
			dec.DisallowUnknownFields()
			if err := dec.Decode(&n); err != nil {
				http.Error(w, err.Error(), 400)
				return
			}
			if err := dec.Decode(new(any)); err != io.EOF {
				http.Error(w, "expected one JSON object", 400)
				return
			}
		}
		r.npcUpdateMu.Lock()
		defer r.npcUpdateMu.Unlock()
		cur := r.currentContent()
		npcs := cur.SnapshotNPCs()
		_, exists := npcs[n.ID]
		switch req.Method {
		case http.MethodPost:
			if exists {
				http.Error(w, fmt.Sprintf("duplicate npc %d", n.ID), 400)
				return
			}
			// A supplied unused ID is not an allocation request.
			n.ID = 1
			for id := range npcs {
				if id >= n.ID {
					n.ID = id + 1
				}
			}
		default:
			if n.ID <= 0 {
				http.Error(w, "npc id required", 400)
				return
			}
			if !exists {
				http.Error(w, "npc not found", 404)
				return
			}
		}
		if req.Method == http.MethodDelete {
			delete(npcs, n.ID)
		} else {
			npcs[n.ID] = n
		}
		if err := r.validateNPCs(npcs); err != nil {
			http.Error(w, err.Error(), 400)
			return
		}
		if err := persistNPCs(path, npcs); err != nil {
			http.Error(w, err.Error(), 500)
			return
		}
		before := cur.CatalogVersion()
		cur.replaceNPCs(npcs)
		// Shop NPCs are part of the client catalog (npcShops).
		if err := cur.publishCatalog(); err != nil {
			http.Error(w, err.Error(), 500)
			return
		}
		if err := r.pushNPCs(npcs); err != nil {
			http.Error(w, err.Error(), 503)
			return
		}
		if v := cur.CatalogVersion(); v != before {
			r.broadcast(proto.CmdS2CContentChanged, proto.ContentChanged{Version: v})
		}
		w.Header().Set("Content-Type", "application/json")
		json.NewEncoder(w).Encode(n)
	})
}

// persistNPCs edits only the npcs sequence of path; see persistTable.
func persistNPCs(path string, npcs map[int]NpcTpl) error {
	return persistTable(path, "npcs", npcs, func(n *NpcTpl) int { return n.ID })
}
