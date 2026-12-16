//go:build integration

package integration

import (
	"context"
	"crypto/rand"
	"database/sql"
	"encoding/hex"
	"encoding/json"
	"errors"
	"io"
	"log/slog"
	"net/http/httptest"
	"os"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/go-sql-driver/mysql"
	"github.com/pressly/goose/v3"
	"github.com/BeyondHill/EchoTodo/apps/server/internal/config"
	"github.com/BeyondHill/EchoTodo/apps/server/internal/modules/identity"
	identityapi "github.com/BeyondHill/EchoTodo/apps/server/internal/modules/identity/api"
	identityrepo "github.com/BeyondHill/EchoTodo/apps/server/internal/modules/identity/mysqlrepo"
	"github.com/BeyondHill/EchoTodo/apps/server/internal/modules/workspace"
	workspaceapi "github.com/BeyondHill/EchoTodo/apps/server/internal/modules/workspace/api"
	workspacerepo "github.com/BeyondHill/EchoTodo/apps/server/internal/modules/workspace/mysqlrepo"
	"github.com/BeyondHill/EchoTodo/apps/server/internal/platform/database"
	"github.com/BeyondHill/EchoTodo/apps/server/internal/platform/token"
	"github.com/BeyondHill/EchoTodo/apps/server/internal/transport/httpapi"
)

// Opt-in: only a dedicated empty test database may be used. No existing user
// database is reset, dropped or migrated by a default test run.
func TestMySQLBusinessLifecycle(t *testing.T) {
	rawDSN := os.Getenv("ECHOTODO_TEST_MYSQL_DSN")
	if rawDSN == "" {
		t.Skip("requires dedicated ECHOTODO_TEST_MYSQL_DSN")
	}
	parsed, err := mysql.ParseDSN(rawDSN)
	if err != nil {
		t.Fatal(err)
	}
	if !strings.HasSuffix(parsed.DBName, "_test") {
		t.Fatal("integration database must end in _test")
	}
	normalized, err := database.NormalizeMySQLDSN(rawDSN)
	if err != nil {
		t.Fatal(err)
	}
	db, err := sql.Open("mysql", normalized)
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	db.SetMaxOpenConns(16)
	ctx, cancel := context.WithTimeout(context.Background(), 40*time.Second)
	defer cancel()
	if err := db.PingContext(ctx); err != nil {
		t.Fatal(err)
	}
	if err := goose.SetDialect("mysql"); err != nil {
		t.Fatal(err)
	}
	if err := goose.UpContext(ctx, db, "../../database/migrations"); err != nil {
		t.Fatal(err)
	}
	key := make([]byte, 32)
	if _, err := rand.Read(key); err != nil {
		t.Fatal(err)
	}
	jwt, err := token.New(key, "echotodo-test", "echotodo-clients")
	if err != nil {
		t.Fatal(err)
	}
	auth, err := identity.NewService(identityrepo.New(db), identityrepo.NewSessions(db), jwt, identity.Options{BcryptCost: 4})
	if err != nil {
		t.Fatal(err)
	}
	suffixBytes := make([]byte, 8)
	if _, err := rand.Read(suffixBytes); err != nil {
		t.Fatal(err)
	}
	username := "test_" + hex.EncodeToString(suffixBytes)
	user, err := auth.Register(ctx, identity.RegisterInput{Username: username, Password: "correct-password", Nickname: "集成验证"})
	if err != nil {
		t.Fatal(err)
	}
	if _, err := auth.Register(ctx, identity.RegisterInput{Username: strings.ToUpper(username), Password: "correct-password"}); !errors.Is(err, identity.ErrUsernameTaken) {
		t.Fatalf("duplicate %v", err)
	}
	pair, err := auth.Login(ctx, username, "correct-password")
	if err != nil {
		t.Fatal(err)
	}
	if _, err := auth.Login(ctx, username, "wrong-password"); !errors.Is(err, identity.ErrInvalidCredentials) {
		t.Fatalf("password %v", err)
	}
	ws := workspace.NewService(workspacerepo.New(db))
	cfg, err := config.Load("")
	if err != nil {
		t.Fatal(err)
	}
	router, err := httpapi.NewRouter(httpapi.RouterOptions{App: cfg.App, HTTP: cfg.HTTP, Logger: slog.New(slog.NewTextHandler(io.Discard, nil)), Identity: identityapi.NewHandler(auth, 100), Workspace: workspaceapi.NewHandler(ws)})
	if err != nil {
		t.Fatal(err)
	}
	request := func(method, path, access, body string) *httptest.ResponseRecorder {
		req := httptest.NewRequest(method, path, strings.NewReader(body))
		req.Header.Set("Content-Type", "application/json")
		if access != "" {
			req.Header.Set("Authorization", "Bearer "+access)
		}
		res := httptest.NewRecorder()
		router.ServeHTTP(res, req)
		return res
	}
	if r := request("GET", "/api/v1/workspace", "", ""); r.Code != 401 {
		t.Fatalf("anonymous %d", r.Code)
	}
	state := workspace.EmptyWorkspace()
	state.Tasks = append(state.Tasks, workspace.Task{ID: "persistent-task", Title: "真实保存", Kind: "task", Status: "todo", Category: "work"})
	body, err := json.Marshal(map[string]any{"expectedServerRevision": 0, "workspace": state})
	if err != nil {
		t.Fatal(err)
	}
	const writers = 8
	results := make(chan int, writers)
	var writersWG sync.WaitGroup
	for i := 0; i < writers; i++ {
		writersWG.Add(1)
		go func() {
			defer writersWG.Done()
			results <- request("PUT", "/api/v1/workspace", pair.AccessToken, string(body)).Code
		}()
	}
	writersWG.Wait()
	close(results)
	successes, conflicts := 0, 0
	for status := range results {
		switch status {
		case 200:
			successes++
		case 409:
			conflicts++
		default:
			t.Fatalf("concurrent status %d", status)
		}
	}
	if successes != 1 || conflicts != 7 {
		t.Fatalf("init CAS successes=%d conflicts=%d", successes, conflicts)
	}
	// A fresh repository over a separate SQL connection reads the committed data.
	reopened, err := sql.Open("mysql", normalized)
	if err != nil {
		t.Fatal(err)
	}
	defer reopened.Close()
	loaded, err := workspace.NewService(workspacerepo.New(reopened)).Load(ctx, user.ID)
	if err != nil || loaded.ServerRevision != 1 || len(loaded.Workspace.Tasks) != 1 || loaded.Workspace.Tasks[0].Title != "真实保存" {
		t.Fatalf("reopen %#v %v", loaded, err)
	}
	if _, err := ws.Save(ctx, user.ID, 0, state); !errors.Is(err, workspace.ErrConflict) {
		t.Fatalf("old version %v", err)
	}
	state.Tasks[0].Title = "第二次保存"
	updateResults := make(chan error, 2)
	for i := 0; i < 2; i++ {
		go func() { _, err := ws.Save(ctx, user.ID, 1, state); updateResults <- err }()
	}
	var updateSuccess, updateConflict int
	for i := 0; i < 2; i++ {
		err := <-updateResults
		if err == nil {
			updateSuccess++
		} else if errors.Is(err, workspace.ErrConflict) {
			updateConflict++
		} else {
			t.Fatal(err)
		}
	}
	if updateSuccess != 1 || updateConflict != 1 {
		t.Fatalf("update CAS %d/%d", updateSuccess, updateConflict)
	}
	other, err := auth.Register(ctx, identity.RegisterInput{Username: username + "_b", Password: "correct-password"})
	if err != nil {
		t.Fatal(err)
	}
	otherState, err := ws.Load(ctx, other.ID)
	if err != nil || otherState.ServerRevision != 0 || len(otherState.Workspace.Tasks) != 0 {
		t.Fatalf("isolation %#v %v", otherState, err)
	}
	rotated, err := auth.Refresh(ctx, pair.RefreshToken)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := auth.Refresh(ctx, pair.RefreshToken); !errors.Is(err, identity.ErrUnauthenticated) {
		t.Fatalf("replay %v", err)
	}
	if _, err := auth.Authenticate(ctx, rotated.AccessToken); !errors.Is(err, identity.ErrUnauthenticated) {
		t.Fatalf("replay family access %v", err)
	}
	if _, err := auth.Refresh(ctx, rotated.RefreshToken); !errors.Is(err, identity.ErrUnauthenticated) {
		t.Fatalf("replay family refresh %v", err)
	}
	pair, err = auth.Login(ctx, username, "correct-password")
	if err != nil {
		t.Fatal(err)
	}
	if r := request("POST", "/api/v1/auth/logout", pair.AccessToken, ""); r.Code != 204 {
		t.Fatalf("logout %d %s", r.Code, r.Body)
	}
	if r := request("GET", "/api/v1/users/me", pair.AccessToken, ""); r.Code != 401 {
		t.Fatalf("logout access %d", r.Code)
	}
	if _, err := auth.Refresh(ctx, pair.RefreshToken); !errors.Is(err, identity.ErrUnauthenticated) {
		t.Fatalf("logout refresh %v", err)
	}
	// Two concurrent refreshes of the same token must not both succeed. The
	// rejected replay also revokes the newly rotated winner's family.
	pair, err = auth.Login(ctx, username, "correct-password")
	if err != nil {
		t.Fatal(err)
	}
	type refreshResult struct {
		pair identity.TokenPair
		err  error
	}
	rotations := make(chan refreshResult, 2)
	for i := 0; i < 2; i++ {
		go func() { p, e := auth.Refresh(ctx, pair.RefreshToken); rotations <- refreshResult{p, e} }()
	}
	var winners int
	var winner identity.TokenPair
	for i := 0; i < 2; i++ {
		r := <-rotations
		if r.err == nil {
			winners++
			winner = r.pair
		} else if !errors.Is(r.err, identity.ErrUnauthenticated) {
			t.Fatal(r.err)
		}
	}
	if winners != 1 {
		t.Fatalf("concurrent rotation winners %d", winners)
	}
	if _, err := auth.Authenticate(ctx, winner.AccessToken); !errors.Is(err, identity.ErrUnauthenticated) {
		t.Fatalf("concurrent replay revocation %v", err)
	}
	pair, err = auth.Login(ctx, username, "correct-password")
	if err != nil {
		t.Fatal(err)
	}
	if err := identityrepo.New(db).SetUserStatus(ctx, identity.SetUserStatusParams{ID: user.ID, Status: identity.UserStatusDisabled}); err != nil {
		t.Fatal(err)
	}
	if _, err := auth.Authenticate(ctx, pair.AccessToken); !errors.Is(err, identity.ErrUnauthenticated) {
		t.Fatalf("disabled access %v", err)
	}
	if _, err := auth.Refresh(ctx, pair.RefreshToken); !errors.Is(err, identity.ErrUnauthenticated) {
		t.Fatalf("disabled refresh %v", err)
	}
	t.Log("MySQL migrations, auth rotation/replay/logout/disabled, HTTP auth, CAS concurrency, persistence and isolation verified")
}
