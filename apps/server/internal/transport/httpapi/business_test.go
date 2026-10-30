package httpapi_test

import (
	"context"
	"encoding/json"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/BeyondHill/EchoTodo/apps/server/internal/config"
	"github.com/BeyondHill/EchoTodo/apps/server/internal/modules/identity"
	identityapi "github.com/BeyondHill/EchoTodo/apps/server/internal/modules/identity/api"
	"github.com/BeyondHill/EchoTodo/apps/server/internal/modules/workspace"
	workspaceapi "github.com/BeyondHill/EchoTodo/apps/server/internal/modules/workspace/api"
	"github.com/BeyondHill/EchoTodo/apps/server/internal/transport/httpapi"
)

type authFixture struct{ revoked bool }

func (f *authFixture) Register(_ context.Context, in identity.RegisterInput) (identity.User, error) {
	return identity.User{ID: 1, Username: in.Username, Nickname: in.Nickname, PasswordHash: "must-never-leak", Status: identity.UserStatusActive}, nil
}
func (f *authFixture) Login(_ context.Context, username, password string) (identity.TokenPair, error) {
	if username != "reader" || password != "valid-password" {
		return identity.TokenPair{}, identity.ErrInvalidCredentials
	}
	return identity.TokenPair{AccessToken: "alice", RefreshToken: "refresh", AccessExpiresAt: time.Now().Add(time.Minute), RefreshExpiresAt: time.Now().Add(time.Hour)}, nil
}
func (f *authFixture) Refresh(context.Context, string) (identity.TokenPair, error) {
	return identity.TokenPair{}, identity.ErrUnauthenticated
}
func (f *authFixture) Authenticate(_ context.Context, token string) (identity.Principal, error) {
	if f.revoked || (token != "alice" && token != "bob") {
		return identity.Principal{}, identity.ErrUnauthenticated
	}
	id := uint64(1)
	if token == "bob" {
		id = 2
	}
	return identity.Principal{User: identity.User{ID: id, Username: token, Status: identity.UserStatusActive}, FamilyID: token}, nil
}
func (f *authFixture) Logout(context.Context, identity.Principal) error { f.revoked = true; return nil }

type workspaceFixture struct {
	mu     sync.Mutex
	values map[uint64]workspace.Snapshot
}

func (f *workspaceFixture) Load(_ context.Context, id uint64) (workspace.Snapshot, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	v, ok := f.values[id]
	if !ok {
		return workspace.Snapshot{}, workspace.ErrNotFound
	}
	return v, nil
}
func (f *workspaceFixture) Save(_ context.Context, id, expected uint64, state workspace.Workspace) (workspace.Snapshot, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	current := f.values[id]
	if current.ServerRevision != expected {
		return workspace.Snapshot{}, workspace.ErrConflict
	}
	next := workspace.Snapshot{ServerRevision: expected + 1, Workspace: state}
	f.values[id] = next
	return next, nil
}

func (f *workspaceFixture) Import(_ context.Context, id, expected uint64, state workspace.Workspace) (workspace.Snapshot, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	if f.values[id].ServerRevision != 0 || expected != 0 {
		return workspace.Snapshot{}, workspace.ErrConflict
	}
	next := workspace.EmptySnapshot()
	next.ServerRevision = 1
	next.Workspace = state
	next.RecordVersions.Settings = 1
	for _, p := range state.Projects {
		next.RecordVersions.Projects[p.ID] = 1
	}
	for _, task := range state.Tasks {
		next.RecordVersions.Tasks[task.ID] = 1
	}
	f.values[id] = next
	return next, nil
}
func (f *workspaceFixture) Apply(_ context.Context, id uint64, changes workspace.ChangeSet) (workspace.Snapshot, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	base, exists := f.values[id]
	if !exists {
		base = workspace.EmptySnapshot()
	}
	next, err := workspace.MergeChanges(base, changes, time.Now())
	if err != nil {
		return workspace.Snapshot{}, err
	}
	f.values[id] = next
	return next, nil
}

func businessRouter(t *testing.T, rate int) *gin.Engine {
	t.Helper()
	cfg, err := config.Load("")
	if err != nil {
		t.Fatal(err)
	}
	router, err := httpapi.NewRouter(httpapi.RouterOptions{App: cfg.App, HTTP: cfg.HTTP, Logger: slog.New(slog.NewTextHandler(io.Discard, nil)), Identity: identityapi.NewHandler(&authFixture{}, rate), Workspace: workspaceapi.NewHandler(workspace.NewService(&workspaceFixture{values: make(map[uint64]workspace.Snapshot)}))})
	if err != nil {
		t.Fatal(err)
	}
	return router
}
func call(router http.Handler, method, path, token, body string) *httptest.ResponseRecorder {
	req := httptest.NewRequest(method, path, strings.NewReader(body))
	req.Header.Set("Content-Type", "application/json")
	if token != "" {
		req.Header.Set("Authorization", "Bearer "+token)
	}
	res := httptest.NewRecorder()
	router.ServeHTTP(res, req)
	return res
}

const emptySave = `{"expectedServerRevision":0,"workspace":{"schemaVersion":1,"projects":[],"tasks":[],"settings":{"reduceMotion":false,"dailyEntertainmentMinutes":90}}}`

func TestBusinessWorkspaceAuthenticationAndRecordChanges(t *testing.T) {
	router := businessRouter(t, 100)
	if r := call(router, "GET", "/api/v1/workspace", "", ""); r.Code != 401 {
		t.Fatalf("anonymous %d %s", r.Code, r.Body)
	}
	if r := call(router, "GET", "/api/v1/workspace", "alice", ""); r.Code != 200 || !strings.Contains(r.Body.String(), `"serverRevision":0`) {
		t.Fatalf("empty workspace %d %s", r.Code, r.Body)
	}
	if r := call(router, "PUT", "/api/v1/workspace", "alice", emptySave); r.Code != 410 {
		t.Fatalf("legacy write %d %s", r.Code, r.Body)
	}
	if r := call(router, "POST", "/api/v1/workspace/import", "alice", emptySave); r.Code != 200 || !strings.Contains(r.Body.String(), `"serverRevision":1`) || !strings.Contains(r.Body.String(), `"recordVersions"`) {
		t.Fatalf("import %d %s", r.Code, r.Body)
	}
	if r := call(router, "POST", "/api/v1/workspace/import", "alice", emptySave); r.Code != 409 {
		t.Fatalf("repeat import %d %s", r.Code, r.Body)
	}
	if r := call(router, "GET", "/api/v1/workspace", "bob", ""); r.Code != 200 || !strings.Contains(r.Body.String(), `"serverRevision":0`) {
		t.Fatalf("user isolation %d %s", r.Code, r.Body)
	}
	if r := call(router, "POST", "/api/v1/workspace/import", "bob", strings.Replace(emptySave, `"expectedServerRevision":0`, `"expectedServerRevision":0,"userId":1`, 1)); r.Code != 422 {
		t.Fatalf("accepts owner %d %s", r.Code, r.Body)
	}
	if r := call(router, "POST", "/api/v1/workspace/import", "bob", strings.Replace(emptySave, `"reduceMotion":false,`, "", 1)); r.Code != 422 {
		t.Fatalf("accepts missing flag %d %s", r.Code, r.Body)
	}
	badTask := `{"id":"t","title":"事","description":"","nextStep":"","kind":"task","status":"todo","important":false,"urgent":false,"category":"work","startOn":"2026-10-11","dueOn":"2026-10-10"}`
	if r := call(router, "POST", "/api/v1/workspace/import", "bob", strings.Replace(emptySave, `"tasks":[]`, `"tasks":[`+badTask+`]`, 1)); r.Code != 422 || !strings.Contains(r.Body.String(), `"field":"workspace.tasks[0].dueOn"`) || !strings.Contains(r.Body.String(), `"reason":"date_range"`) {
		t.Fatalf("vague validation %d %s", r.Code, r.Body)
	}
	if r := call(router, "PUT", "/api/v1/workspace/", "bob", emptySave); r.Code != 404 {
		t.Fatalf("implicit write redirect %d %s", r.Code, r.Body)
	}
	task := `{"id":"t","title":"事项","description":"","nextStep":"","kind":"task","status":"todo","important":false,"urgent":false,"category":"work"}`
	create := `{"projects":[],"tasks":[{"id":"t","expectedVersion":0,"value":` + task + `}]}`
	if r := call(router, "POST", "/api/v1/workspace/changes", "", create); r.Code != 401 {
		t.Fatalf("anonymous changes %d %s", r.Code, r.Body)
	}
	if r := call(router, "POST", "/api/v1/workspace/changes", "alice", create); r.Code != 200 || !strings.Contains(r.Body.String(), `"tasks":{"t":1}`) {
		t.Fatalf("create %d %s", r.Code, r.Body)
	}
	if r := call(router, "POST", "/api/v1/workspace/changes", "alice", create); r.Code != 409 {
		t.Fatalf("record conflict %d %s", r.Code, r.Body)
	}
	if r := call(router, "POST", "/api/v1/workspace/changes", "bob", `{"projects":[],"tasks":[{"id":"t","expectedVersion":1,"value":null}]}`); r.Code != 409 {
		t.Fatalf("cross account record %d %s", r.Code, r.Body)
	}
}

func TestBusinessAuthDTOAndLogout(t *testing.T) {
	router := businessRouter(t, 100)
	r := call(router, "POST", "/api/v1/auth/register", "", `{"username":"reader","password":"valid-password","nickname":"读者"}`)
	if r.Code != 201 || strings.Contains(r.Body.String(), "must-never-leak") || strings.Contains(r.Body.String(), "passwordHash") {
		t.Fatalf("public user %d %s", r.Code, r.Body)
	}
	r = call(router, "POST", "/api/v1/auth/login", "", `{"username":"reader","password":"valid-password"}`)
	var envelope struct{ Data map[string]any }
	if err := json.Unmarshal(r.Body.Bytes(), &envelope); err != nil {
		t.Fatal(err)
	}
	if r.Code != 200 || envelope.Data["accessToken"] != "alice" {
		t.Fatalf("login %d %s", r.Code, r.Body)
	}
	if r := call(router, "POST", "/api/v1/auth/register", "", `{"username":"reader","password":null}`); r.Code != 422 {
		t.Fatalf("null password %d %s", r.Code, r.Body)
	}
	if r := call(router, "GET", "/api/v1/users/me", "alice", ""); r.Code != 200 {
		t.Fatalf("me %d %s", r.Code, r.Body)
	}
	if r := call(router, "POST", "/api/v1/auth/logout", "alice", ""); r.Code != 204 {
		t.Fatalf("logout %d %s", r.Code, r.Body)
	}
	if r := call(router, "GET", "/api/v1/users/me", "alice", ""); r.Code != 401 {
		t.Fatalf("logout access %d %s", r.Code, r.Body)
	}
}

func TestBusinessAuthRateLimit(t *testing.T) {
	router := businessRouter(t, 1)
	if r := call(router, "POST", "/api/v1/auth/login", "", `{"username":"reader","password":"wrong-pass"}`); r.Code != 401 {
		t.Fatalf("wrong password %d %s", r.Code, r.Body)
	}
	if r := call(router, "POST", "/api/v1/auth/login", "", `{"username":"reader","password":"wrong-pass"}`); r.Code != 429 || r.Header().Get("Retry-After") == "" {
		t.Fatalf("rate limit %d %s", r.Code, r.Body)
	}
}

func TestBusinessLoginRejectsDatabaseUsernameAliases(t *testing.T) {
	router := businessRouter(t, 100)
	if r := call(router, "POST", "/api/v1/auth/login", "", `{"username":"réader","password":"valid-password"}`); r.Code != 422 || !strings.Contains(r.Body.String(), `"field":"username"`) {
		t.Fatalf("database alias %d %s", r.Code, r.Body)
	}
}

func TestBusinessAccountLimitAcrossIPs(t *testing.T) {
	router := businessRouter(t, 1)
	for i, address := range []string{"192.0.2.1:1000", "192.0.2.2:1000"} {
		body := `{"username":"reader","password":"wrong-password"}`
		if i == 1 {
			body = `{"username":"READER","password":"wrong-password"}`
		}
		req := httptest.NewRequest("POST", "/api/v1/auth/login", strings.NewReader(body))
		req.RemoteAddr = address
		req.Header.Set("Content-Type", "application/json")
		res := httptest.NewRecorder()
		router.ServeHTTP(res, req)
		want := 401
		if i == 1 {
			want = 429
		}
		if res.Code != want {
			t.Fatalf("account limit request %d got %d want %d", i, res.Code, want)
		}
	}
}
