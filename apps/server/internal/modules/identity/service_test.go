package identity_test

import (
	"context"
	"crypto/sha256"
	"errors"
	"strings"
	"sync"
	"testing"
	"time"

	"golang.org/x/crypto/bcrypt"
	"github.com/BeyondHill/EchoTodo/apps/server/internal/modules/identity"
	"github.com/BeyondHill/EchoTodo/apps/server/internal/platform/token"
)

type memoryUsers struct {
	user              identity.User
	failure           error
	entered           chan struct{}
	release           chan struct{}
	accentInsensitive bool
	usernameQueries   int
}

func (m *memoryUsers) CreateUser(_ context.Context, p identity.CreateUserParams) (identity.User, error) {
	if m.failure != nil {
		return identity.User{}, m.failure
	}
	if m.user.ID != 0 {
		return identity.User{}, identity.ErrUsernameTaken
	}
	m.user = identity.User{ID: 1, Username: p.Username, PasswordHash: p.PasswordHash, Nickname: p.Nickname, Status: p.Status}
	return m.user, nil
}
func (m *memoryUsers) FindUserByID(context.Context, uint64) (identity.User, error) {
	if m.failure != nil {
		return identity.User{}, m.failure
	}
	if m.user.ID == 0 {
		return identity.User{}, identity.ErrUserNotFound
	}
	return m.user, nil
}
func (m *memoryUsers) FindUserByUsername(_ context.Context, name string) (identity.User, error) {
	m.usernameQueries++
	if m.accentInsensitive && name == "réader" {
		name = "reader"
	}
	if m.entered != nil {
		m.entered <- struct{}{}
		<-m.release
	}
	if m.failure != nil {
		return identity.User{}, m.failure
	}
	if m.user.ID == 0 || m.user.Username != name {
		return identity.User{}, identity.ErrUserNotFound
	}
	return m.user, nil
}
func (m *memoryUsers) UpdateProfile(_ context.Context, p identity.UpdateProfileParams) error {
	m.user.Nickname = p.Nickname
	m.user.Avatar = p.Avatar
	return nil
}
func (m *memoryUsers) UpdatePasswordHash(_ context.Context, _ uint64, hash string) error {
	m.user.PasswordHash = hash
	return nil
}
func (m *memoryUsers) SetUserStatus(_ context.Context, p identity.SetUserStatusParams) error {
	m.user.Status = p.Status
	return nil
}

type memorySessions struct {
	mu      sync.Mutex
	rows    map[[32]byte]identity.RefreshSession
	failure error
}

func (m *memorySessions) CreateSession(_ context.Context, s identity.RefreshSession) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	if m.failure != nil {
		return m.failure
	}
	m.rows[s.TokenHash] = s
	return nil
}
func (m *memorySessions) FindRefreshSession(_ context.Context, h [32]byte) (identity.RefreshSession, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	if m.failure != nil {
		return identity.RefreshSession{}, m.failure
	}
	s, ok := m.rows[h]
	if !ok {
		return s, identity.ErrUnauthenticated
	}
	return s, nil
}
func (m *memorySessions) RotateSession(_ context.Context, h, next [32]byte, now time.Time) (identity.RefreshSession, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	if m.failure != nil {
		return identity.RefreshSession{}, m.failure
	}
	s, ok := m.rows[h]
	if !ok {
		return s, identity.ErrUnauthenticated
	}
	if s.Rotated {
		for k, v := range m.rows {
			if v.FamilyID == s.FamilyID {
				v.Revoked = true
				m.rows[k] = v
			}
		}
		return s, identity.ErrUnauthenticated
	}
	if s.Revoked || !now.Before(s.ExpiresAt) {
		return s, identity.ErrUnauthenticated
	}
	old := s
	old.Rotated = true
	m.rows[h] = old
	s.TokenHash = next
	m.rows[next] = s
	return s, nil
}
func (m *memorySessions) IsFamilyActive(_ context.Context, id uint64, family string, now time.Time) (bool, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	if m.failure != nil {
		return false, m.failure
	}
	for _, s := range m.rows {
		if s.UserID == id && s.FamilyID == family && !s.Revoked && !s.Rotated && now.Before(s.ExpiresAt) {
			return true, nil
		}
	}
	return false, nil
}
func (m *memorySessions) RevokeFamily(_ context.Context, id uint64, family string) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	if m.failure != nil {
		return m.failure
	}
	for k, v := range m.rows {
		if v.UserID == id && v.FamilyID == family {
			v.Revoked = true
			m.rows[k] = v
		}
	}
	return nil
}

func setup(t *testing.T, opts identity.Options) (*identity.Service, *memoryUsers, *memorySessions) {
	t.Helper()
	users := &memoryUsers{}
	sessions := &memorySessions{rows: map[[32]byte]identity.RefreshSession{}}
	tokens, err := token.New([]byte(strings.Repeat("correct-secret-material!", 3)), "echotodo", "clients")
	if err != nil {
		t.Fatal(err)
	}
	opts.BcryptCost = bcrypt.MinCost
	service, err := identity.NewService(users, sessions, tokens, opts)
	if err != nil {
		t.Fatal(err)
	}
	return service, users, sessions
}
func register(t *testing.T, s *identity.Service) {
	t.Helper()
	if _, err := s.Register(context.Background(), identity.RegisterInput{Username: "reader", Password: " password ", Nickname: "读者"}); err != nil {
		t.Fatal(err)
	}
}
func login(t *testing.T, s *identity.Service) identity.TokenPair {
	t.Helper()
	pair, err := s.Login(context.Background(), "reader", " password ")
	if err != nil {
		t.Fatal(err)
	}
	return pair
}

func TestRegisterValidationAndPasswordHash(t *testing.T) {
	s, u, _ := setup(t, identity.Options{})
	ctx := context.Background()
	for _, input := range []identity.RegisterInput{{Username: "ab", Password: "12345678"}, {Username: "名字名字", Password: "12345678"}, {Username: " reader ", Password: "12345678"}, {Username: "reader", Password: "short"}, {Username: "reader", Password: strings.Repeat("a", 73)}, {Username: "reader", Password: "12345678", Nickname: strings.Repeat("獭", 65)}} {
		if _, err := s.Register(ctx, input); !errors.Is(err, identity.ErrInvalidInput) {
			t.Fatalf("validation: %v", err)
		}
	}
	register(t, s)
	if u.user.PasswordHash == " password " || bcrypt.CompareHashAndPassword([]byte(u.user.PasswordHash), []byte(" password ")) != nil {
		t.Fatal("password was not bcrypt hashed without trimming")
	}
	if _, err := s.Register(ctx, identity.RegisterInput{Username: "reader", Password: "12345678"}); !errors.Is(err, identity.ErrUsernameTaken) {
		t.Fatalf("duplicate: %v", err)
	}
}
func TestLoginWrongMissingAndDisabledHaveSameError(t *testing.T) {
	s, u, _ := setup(t, identity.Options{})
	register(t, s)
	ctx := context.Background()
	for _, args := range [][2]string{{"reader", "wrongpass"}, {"missing", " password "}, {"reader", strings.Repeat("x", 73)}} {
		if _, err := s.Login(ctx, args[0], args[1]); err != identity.ErrInvalidCredentials {
			t.Fatalf("different credentials error: %v", err)
		}
	}
	u.user.Status = identity.UserStatusDisabled
	if _, err := s.Login(ctx, "reader", " password "); err != identity.ErrInvalidCredentials {
		t.Fatalf("disabled: %v", err)
	}
}

func TestLoginRejectsInvalidUsernameWithoutDatabaseLookup(t *testing.T) {
	s, users, _ := setup(t, identity.Options{})
	register(t, s)
	users.accentInsensitive = true
	for _, username := range []string{"réader", "reader ", "ab", strings.Repeat("a", 65), "read/er"} {
		t.Run(username, func(t *testing.T) {
			pair, err := s.Login(context.Background(), username, " password ")
			if err != identity.ErrInvalidCredentials || pair.AccessToken != "" || pair.RefreshToken != "" {
				t.Fatalf("invalid username authenticated=%t, error=%v", pair.AccessToken != "", err)
			}
			if users.usernameQueries != 0 {
				t.Fatalf("invalid username queried database %d times", users.usernameQueries)
			}
		})
	}
	if _, err := s.Login(context.Background(), "missing", " password "); err != identity.ErrInvalidCredentials {
		t.Fatalf("unknown user error: %v", err)
	}
}
func TestRefreshRotationReplayAndLogout(t *testing.T) {
	s, _, sessions := setup(t, identity.Options{})
	register(t, s)
	ctx := context.Background()
	pair := login(t, s)
	principal, err := s.Authenticate(ctx, pair.AccessToken)
	if err != nil || principal.User.ID != 1 {
		t.Fatalf("authentication: %+v %v", principal, err)
	}
	oldHash := sha256.Sum256([]byte(pair.RefreshToken))
	if _, ok := sessions.rows[oldHash]; !ok {
		t.Fatal("refresh hash not persisted")
	}
	next, err := s.Refresh(ctx, pair.RefreshToken)
	if err != nil {
		t.Fatal(err)
	}
	if next.RefreshToken == pair.RefreshToken || !next.RefreshExpiresAt.Equal(pair.RefreshExpiresAt) {
		t.Fatal("rotation must replace refresh and preserve family expiry")
	}
	if _, err := s.Refresh(ctx, pair.RefreshToken); !errors.Is(err, identity.ErrUnauthenticated) {
		t.Fatalf("replay: %v", err)
	}
	if _, err := s.Authenticate(ctx, next.AccessToken); !errors.Is(err, identity.ErrUnauthenticated) {
		t.Fatalf("replay did not revoke family: %v", err)
	}
	if _, err := s.Refresh(ctx, next.RefreshToken); !errors.Is(err, identity.ErrUnauthenticated) {
		t.Fatalf("revoked refresh: %v", err)
	}
	pair = login(t, s)
	principal, err = s.Authenticate(ctx, pair.AccessToken)
	if err != nil {
		t.Fatal(err)
	}
	if err := s.Logout(ctx, principal); err != nil {
		t.Fatal(err)
	}
	if _, err := s.Authenticate(ctx, pair.AccessToken); !errors.Is(err, identity.ErrUnauthenticated) {
		t.Fatalf("logout: %v", err)
	}
}
func TestDisabledAndExpiredSessionsAreImmediatelyRejected(t *testing.T) {
	now := time.Now().UTC()
	s, u, _ := setup(t, identity.Options{Now: func() time.Time { return now }})
	register(t, s)
	pair := login(t, s)
	ctx := context.Background()
	u.user.Status = identity.UserStatusDisabled
	if _, err := s.Authenticate(ctx, pair.AccessToken); !errors.Is(err, identity.ErrUnauthenticated) {
		t.Fatalf("disabled access: %v", err)
	}
	if _, err := s.Refresh(ctx, pair.RefreshToken); !errors.Is(err, identity.ErrUnauthenticated) {
		t.Fatalf("disabled refresh: %v", err)
	}
	u.user.Status = identity.UserStatusActive
	pair = login(t, s)
	now = now.Add(31 * 24 * time.Hour)
	if _, err := s.Refresh(ctx, pair.RefreshToken); !errors.Is(err, identity.ErrUnauthenticated) {
		t.Fatalf("expired refresh: %v", err)
	}
	if _, err := s.Authenticate(ctx, pair.AccessToken); !errors.Is(err, identity.ErrUnauthenticated) {
		t.Fatalf("expired family: %v", err)
	}
}
func TestStorageFailureNeverReturnsCredentials(t *testing.T) {
	s, u, sessions := setup(t, identity.Options{})
	ctx := context.Background()
	failure := errors.New("storage unavailable")
	u.failure = failure
	if user, err := s.Register(ctx, identity.RegisterInput{Username: "reader", Password: "12345678"}); err == nil || user.ID != 0 {
		t.Fatal("registration succeeded after persistence failure")
	}
	u.failure = nil
	register(t, s)
	sessions.failure = failure
	if pair, err := s.Login(ctx, "reader", " password "); err == nil || pair.AccessToken != "" || pair.RefreshToken != "" {
		t.Fatal("login returned unsaved credentials")
	}
	sessions.failure = nil
	pair := login(t, s)
	sessions.failure = failure
	if next, err := s.Refresh(ctx, pair.RefreshToken); err == nil || next.AccessToken != "" || next.RefreshToken != "" {
		t.Fatal("refresh returned unsaved credentials")
	}
	if _, err := s.Authenticate(ctx, pair.AccessToken); err == nil {
		t.Fatal("authentication succeeded with unavailable persistence")
	}
}
func TestPasswordConcurrencyIsBounded(t *testing.T) {
	s, u, _ := setup(t, identity.Options{MaxConcurrentPasswords: 1})
	register(t, s)
	u.entered = make(chan struct{}, 1)
	u.release = make(chan struct{})
	done := make(chan error, 1)
	go func() { _, err := s.Login(context.Background(), "reader", " password "); done <- err }()
	<-u.entered
	if _, err := s.Login(context.Background(), "reader", " password "); !errors.Is(err, identity.ErrRateLimited) {
		t.Fatalf("concurrency: %v", err)
	}
	close(u.release)
	if err := <-done; err != nil {
		t.Fatal(err)
	}
}

func TestCanonicalUsernameMatchesCaseInsensitiveDatabase(t *testing.T) {
	s, _, _ := setup(t, identity.Options{})
	user, err := s.Register(context.Background(), identity.RegisterInput{Username: "Reader", Password: "12345678"})
	if err != nil || user.Username != "reader" {
		t.Fatalf("canonical username: %+v %v", user, err)
	}
	if _, err := s.Login(context.Background(), "READER", "12345678"); err != nil {
		t.Fatalf("case insensitive login: %v", err)
	}
}
func TestCancelledContextRejectsPasswordWork(t *testing.T) {
	s, _, _ := setup(t, identity.Options{})
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	if _, err := s.Register(ctx, identity.RegisterInput{Username: "reader", Password: "12345678"}); !errors.Is(err, context.Canceled) {
		t.Fatalf("cancelled registration: %v", err)
	}
	if _, err := s.Login(ctx, "reader", "12345678"); !errors.Is(err, context.Canceled) {
		t.Fatalf("cancelled login: %v", err)
	}
}

func TestAdvertisedAccessExpiryMatchesJWTExpiry(t *testing.T) {
	now := time.Now().UTC().Truncate(time.Second).Add(123 * time.Millisecond)
	s, _, _ := setup(t, identity.Options{Now: func() time.Time { return now }})
	register(t, s)
	pair := login(t, s)
	tokens, err := token.New([]byte(strings.Repeat("correct-secret-material!", 3)), "echotodo", "clients")
	if err != nil {
		t.Fatal(err)
	}
	claims, err := tokens.Verify(pair.AccessToken)
	if err != nil {
		t.Fatal(err)
	}
	if !claims.ExpiresAt.Equal(pair.AccessExpiresAt) {
		t.Fatalf("advertised expiry %s differs from signed expiry %s", pair.AccessExpiresAt, claims.ExpiresAt)
	}
}

func TestParallelRefreshReplayRevokesTheWinner(t *testing.T) {
	s, _, _ := setup(t, identity.Options{})
	register(t, s)
	original := login(t, s)
	type result struct {
		pair identity.TokenPair
		err  error
	}
	done := make(chan result, 2)
	for range 2 {
		go func() { pair, err := s.Refresh(context.Background(), original.RefreshToken); done <- result{pair, err} }()
	}
	successes := 0
	var winner identity.TokenPair
	for range 2 {
		got := <-done
		if got.err == nil {
			successes++
			winner = got.pair
		} else if !errors.Is(got.err, identity.ErrUnauthenticated) {
			t.Fatalf("refresh error: %v", got.err)
		}
	}
	if successes != 1 {
		t.Fatalf("successful rotations=%d, want 1", successes)
	}
	if _, err := s.Authenticate(context.Background(), winner.AccessToken); !errors.Is(err, identity.ErrUnauthenticated) {
		t.Fatalf("winner remains authenticated after replay: %v", err)
	}
}

func TestRefreshInFinalFractionalSecondReturnsUnauthorized(t *testing.T) {
	now := time.Now().UTC().Truncate(time.Second).Add(100 * time.Millisecond)
	s, _, _ := setup(t, identity.Options{Now: func() time.Time { return now }, RefreshTTL: time.Minute})
	register(t, s)
	pair := login(t, s)
	now = pair.RefreshExpiresAt.Truncate(time.Second).Add(50 * time.Millisecond)
	if pair, err := s.Refresh(context.Background(), pair.RefreshToken); !errors.Is(err, identity.ErrUnauthenticated) || pair.AccessToken != "" {
		t.Fatalf("final second refresh: returned token=%t, error=%v", pair.AccessToken != "", err)
	}
}

func TestUpdateNicknameAndChangePassword(t *testing.T) {
	s, users, _ := setup(t, identity.Options{})
	register(t, s)
	u := users.user
	updated, err := s.UpdateNickname(context.Background(), u.ID, "  新昵称  ")
	if err != nil {
		t.Fatalf("update nickname: %v", err)
	}
	if updated.Nickname != "新昵称" {
		t.Fatalf("got nickname %q, want 新昵称", updated.Nickname)
	}
	if err := s.ChangePassword(context.Background(), u.ID, "wrong-password-1", "new-password-123"); !errors.Is(err, identity.ErrInvalidCredentials) {
		t.Fatalf("expected invalid credentials, got %v", err)
	}
	if err := s.ChangePassword(context.Background(), u.ID, " password ", "new-password-123"); err != nil {
		t.Fatalf("change password: %v", err)
	}
	if _, err := s.Login(context.Background(), u.Username, " password "); !errors.Is(err, identity.ErrInvalidCredentials) {
		t.Fatalf("old password should no longer work, got %v", err)
	}
	if _, err := s.Login(context.Background(), u.Username, "new-password-123"); err != nil {
		t.Fatalf("new password login failed: %v", err)
	}
}
