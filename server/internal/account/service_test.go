package account

import (
	"context"
	"strings"
	"testing"

	"golang.org/x/crypto/bcrypt"

	"mirserver/internal/store"
)

func TestRegisterLoginStoresHashOnly(t *testing.T) {
	st := store.NewMemory()
	svc := newService(st, bcrypt.MinCost)
	ctx := context.Background()

	badName, err := svc.Register(ctx, "ab", "secret1", 0)
	if err != nil || badName.OK || badName.Msg != msgInvalidUsername {
		t.Fatalf("username: %+v %v", badName, err)
	}
	badPass, err := svc.Register(ctx, "alice_1", "short", 0)
	if err != nil || badPass.OK || badPass.Msg != msgInvalidPassword {
		t.Fatalf("password: %+v %v", badPass, err)
	}

	okRes, err := svc.Register(ctx, "alice_1", "secret1", 0)
	if err != nil || !okRes.OK || okRes.AccountID == 0 || okRes.Msg != msgOK {
		t.Fatalf("register: %+v %v", okRes, err)
	}
	dup, err := svc.Register(ctx, "alice_1", "secret1", 0)
	if err != nil || dup.OK || dup.Msg != msgUserExists || dup.AccountID != 0 {
		t.Fatalf("dup: %+v %v", dup, err)
	}

	acc, err := st.GetByUsername(ctx, "alice_1")
	if err != nil {
		t.Fatal(err)
	}
	if acc.PasswordHash == "secret1" || !strings.HasPrefix(acc.PasswordHash, "$2") {
		t.Fatal("plaintext password was stored")
	}

	login, err := svc.Login(ctx, "alice_1", "secret1")
	if err != nil || !login.OK || login.AccountID != okRes.AccountID || len(login.Token) != 64 || login.Class != 1 {
		t.Fatalf("login: %+v %v", login, err)
	}
	if acc.ClassID != 1 {
		t.Fatalf("class id %d", acc.ClassID)
	}
	if svc.ClassByToken(login.Token) != 1 {
		t.Fatal("token class")
	}
	if strings.Contains(login.Token, "secret1") {
		t.Fatal("token contains password")
	}
	id, found := svc.AccountIDByToken(login.Token)
	if !found || id != login.AccountID {
		t.Fatalf("token map id=%d found=%v", id, found)
	}
	id2, name, found2 := svc.LookupToken(login.Token)
	if !found2 || id2 != login.AccountID || name != "alice_1" {
		t.Fatalf("lookup id=%d name=%s found=%v", id2, name, found2)
	}

	wrong, err := svc.Login(ctx, "alice_1", "secret2")
	if err != nil || wrong.OK || wrong.Msg != msgBadCredentials || wrong.Token != "" {
		t.Fatalf("wrong password: %+v %v", wrong, err)
	}
	missing, err := svc.Login(ctx, "nobody_1", "secret1")
	if err != nil || missing.OK || missing.Msg != msgBadCredentials {
		t.Fatalf("missing: %+v %v", missing, err)
	}
}
