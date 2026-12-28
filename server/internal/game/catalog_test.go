package game

import (
	"bytes"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"testing"
)

const bundledCatalog = "../client/godot/assets/catalog.json"

// The client ships this snapshot for offline play and first launch. Run
// UPDATE_CATALOG=1 go test ./internal/game -run TestBundledCatalog after
// editing configs; online clients refetch by version anyway.
func TestBundledCatalogMatchesConfigs(t *testing.T) {
	root := moduleRoot(t)
	c, err := LoadContent(filepath.Join(root, "configs"))
	if err != nil {
		t.Fatal(err)
	}
	_, body, err := c.buildCatalog()
	if err != nil {
		t.Fatal(err)
	}
	var pretty bytes.Buffer
	if err := json.Indent(&pretty, body, "", "  "); err != nil {
		t.Fatal(err)
	}
	pretty.WriteByte('\n')
	path := filepath.Join(root, bundledCatalog)
	if os.Getenv("UPDATE_CATALOG") == "1" {
		if err := os.WriteFile(path, pretty.Bytes(), 0o644); err != nil {
			t.Fatal(err)
		}
	}
	got, err := os.ReadFile(path)
	if err != nil {
		t.Fatal(err)
	}
	if !bytes.Equal(got, pretty.Bytes()) {
		t.Fatalf("%s is stale; rerun with UPDATE_CATALOG=1", bundledCatalog)
	}
}

func TestCatalogVersionTracksContent(t *testing.T) {
	c, err := LoadContent(filepath.Join(moduleRoot(t), "configs"))
	if err != nil {
		t.Fatal(err)
	}
	before := c.CatalogVersion()
	if before == "" || before != c.Version {
		t.Fatalf("version %q / %q", before, c.Version)
	}
	sk := c.Skills[101]
	sk.CDMs++
	c.Skills[101] = sk
	if err := c.publishCatalog(); err != nil {
		t.Fatal(err)
	}
	if c.CatalogVersion() == before {
		t.Fatal("changing a skill kept the catalog version")
	}
	sk.CDMs--
	c.Skills[101] = sk
	if err := c.publishCatalog(); err != nil {
		t.Fatal(err)
	}
	if c.CatalogVersion() != before {
		t.Fatal("identical content produced a different version")
	}
}

func TestCatalogHandler(t *testing.T) {
	c, err := LoadContent(filepath.Join(moduleRoot(t), "configs"))
	if err != nil {
		t.Fatal(err)
	}
	h := (&Realm{content: c}).CatalogHandler()

	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/content/catalog.json", nil))
	if rec.Code != http.StatusOK {
		t.Fatalf("GET = %d", rec.Code)
	}
	var cat Catalog
	if err := json.Unmarshal(rec.Body.Bytes(), &cat); err != nil {
		t.Fatal(err)
	}
	if cat.Version != c.CatalogVersion() || len(cat.Classes) != len(c.Classes) || len(cat.Items) != len(c.Items) {
		t.Fatalf("catalog %s classes=%d items=%d", cat.Version, len(cat.Classes), len(cat.Items))
	}
	if cat.NpcShops[9201] != 1 || cat.NpcShops[2] != 2 {
		t.Fatalf("npc shops %v", cat.NpcShops)
	}
	if g := cat.NpcGreetings[9201]; g == "" || len(cat.NpcGreetings) < 3 {
		t.Fatalf("npc greetings %v", cat.NpcGreetings)
	}
	etag := rec.Header().Get("ETag")

	req := httptest.NewRequest(http.MethodGet, "/content/catalog.json", nil)
	req.Header.Set("If-None-Match", etag)
	rec = httptest.NewRecorder()
	h.ServeHTTP(rec, req)
	if rec.Code != http.StatusNotModified || rec.Body.Len() != 0 {
		t.Fatalf("revalidate = %d len %d", rec.Code, rec.Body.Len())
	}

	rec = httptest.NewRecorder()
	h.ServeHTTP(rec, httptest.NewRequest(http.MethodPost, "/content/catalog.json", nil))
	if rec.Code != http.StatusMethodNotAllowed {
		t.Fatalf("POST = %d", rec.Code)
	}

	rec = httptest.NewRecorder()
	(&Realm{}).CatalogHandler().ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/content/catalog.json", nil))
	if rec.Code != http.StatusServiceUnavailable {
		t.Fatalf("no content = %d", rec.Code)
	}
}

// N2: warehouse shop (id 2) must sell life gem 204 and seed gem 205.
func TestWarehouseShopSellsLifeAndSeedGems(t *testing.T) {
	c, err := LoadContent(filepath.Join(moduleRoot(t), "configs"))
	if err != nil {
		t.Fatal(err)
	}
	shop, ok := c.Shops[2]
	if !ok {
		t.Fatal("shop 2 missing")
	}
	want := map[int]int{204: 50000, 205: 50000}
	got := map[int]int{}
	for _, it := range shop.Items {
		got[it.TplID] = it.Price
	}
	for tpl, price := range want {
		if got[tpl] != price {
			t.Fatalf("shop 2 tpl %d: got price %d want %d (offers=%v)", tpl, got[tpl], price, got)
		}
	}
}

// N10: warehouse shop sells bless/soul/maya gems at high prices (≥ life/seed 50000).
func TestWarehouseShopSellsBlessSoulMayaGems(t *testing.T) {
	c, err := LoadContent(filepath.Join(moduleRoot(t), "configs"))
	if err != nil {
		t.Fatal(err)
	}
	shop, ok := c.Shops[2]
	if !ok {
		t.Fatal("shop 2 missing")
	}
	wantShop := map[int]int{201: 50000, 202: 60000, 203: 80000}
	gotShop := map[int]int{}
	for _, it := range shop.Items {
		gotShop[it.TplID] = it.Price
	}
	for tpl, price := range wantShop {
		if gotShop[tpl] != price {
			t.Fatalf("shop 2 tpl %d: got price %d want %d (offers=%v)", tpl, gotShop[tpl], price, gotShop)
		}
		item, ok := c.Items[tpl]
		if !ok {
			t.Fatalf("item %d missing", tpl)
		}
		if item.Price != price {
			t.Fatalf("item %d price %d want %d (sell floor uses items.yaml)", tpl, item.Price, price)
		}
		if price < 50000 {
			t.Fatalf("tpl %d shop price %d undercuts life/seed 50000", tpl, price)
		}
	}
}
