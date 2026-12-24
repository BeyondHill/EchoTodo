package identity

import (
	"context"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"encoding/hex"
	"errors"
	"fmt"
	"regexp"
	"strings"
	"time"
	"unicode/utf8"

	"golang.org/x/crypto/bcrypt"
)

type Options struct {
	AccessTTL              time.Duration
	RefreshTTL             time.Duration
	BcryptCost             int
	MaxConcurrentPasswords int
	Now                    func() time.Time
}

type Service struct {
	users     UserStore
	sessions  SessionStore
	tokens    AccessTokens
	options   Options
	passwords chan struct{}
	dummyHash []byte
}

func NewService(users UserStore, sessions SessionStore, tokens AccessTokens, options Options) (*Service, error) {
	if users == nil || sessions == nil || tokens == nil {
		return nil, errors.New("identity: missing service dependency")
	}
	if options.AccessTTL == 0 {
		options.AccessTTL = 15 * time.Minute
	}
	if options.RefreshTTL == 0 {
		options.RefreshTTL = 30 * 24 * time.Hour
	}
	if options.BcryptCost == 0 {
		options.BcryptCost = 12
	}
	if options.MaxConcurrentPasswords == 0 {
		options.MaxConcurrentPasswords = 4
	}
	if options.Now == nil {
		options.Now = time.Now
	}
	if options.AccessTTL <= 0 || options.RefreshTTL <= 0 || options.MaxConcurrentPasswords < 1 || options.BcryptCost < bcrypt.MinCost || options.BcryptCost > bcrypt.MaxCost {
		return nil, errors.New("identity: invalid service options")
	}
	dummy, err := bcrypt.GenerateFromPassword([]byte("not-a-real-user-password"), options.BcryptCost)
	if err != nil {
		return nil, fmt.Errorf("prepare password verification: %w", err)
	}
	return &Service{users: users, sessions: sessions, tokens: tokens, options: options, passwords: make(chan struct{}, options.MaxConcurrentPasswords), dummyHash: dummy}, nil
}

var usernamePattern = regexp.MustCompile(`^[A-Za-z0-9_][A-Za-z0-9_.-]{2,63}$`)

func (s *Service) Register(ctx context.Context, input RegisterInput) (User, error) {
	if !usernamePattern.MatchString(input.Username) {
		return User{}, &ValidationError{Field: "username", Reason: "format"}
	}
	if len(input.Password) < 8 || len(input.Password) > 72 || !utf8.ValidString(input.Password) {
		return User{}, &ValidationError{Field: "password", Reason: "length"}
	}
	if !utf8.ValidString(input.Nickname) || utf8.RuneCountInString(input.Nickname) > 64 {
		return User{}, &ValidationError{Field: "nickname", Reason: "length"}
	}
	if err := s.acquirePassword(ctx); err != nil {
		return User{}, err
	}
	defer s.releasePassword()
	hash, err := bcrypt.GenerateFromPassword([]byte(input.Password), s.options.BcryptCost)
	if err != nil {
		return User{}, fmt.Errorf("hash password: %w", err)
	}
	user, err := s.users.CreateUser(ctx, CreateUserParams{Username: strings.ToLower(input.Username), PasswordHash: string(hash), Nickname: input.Nickname, Status: UserStatusActive})
	if err != nil {
		return User{}, err
	}
	user.PasswordHash = ""
	return user, nil
}

func (s *Service) Login(ctx context.Context, username, password string) (TokenPair, error) {
	if err := s.acquirePassword(ctx); err != nil {
		return TokenPair{}, err
	}
	defer s.releasePassword()
	var user User
	err := ErrUserNotFound
	// Match registration's ASCII format before lookup. MySQL's ai_ci
	// collation would otherwise accept aliases such as réader for reader.
	// Invalid names keep the same dummy bcrypt path as absent users.
	if usernamePattern.MatchString(username) {
		user, err = s.users.FindUserByUsername(ctx, strings.ToLower(username))
	}
	if err != nil && !errors.Is(err, ErrUserNotFound) {
		return TokenPair{}, err
	}
	hash := s.dummyHash
	if err == nil {
		hash = []byte(user.PasswordHash)
	}
	// Invalid lengths still perform the dummy comparison to avoid a fast path
	// that reveals whether a user exists. Passwords are never trimmed.
	candidate := []byte(password)
	validLength := len(candidate) >= 8 && len(candidate) <= 72 && utf8.ValidString(password)
	if !validLength {
		candidate = []byte("invalid-password-length")
		hash = s.dummyHash
	}
	compareErr := bcrypt.CompareHashAndPassword(hash, candidate)
	if err != nil || compareErr != nil || !validLength || user.Status != UserStatusActive {
		return TokenPair{}, ErrInvalidCredentials
	}
	family, err := randomFamily()
	if err != nil {
		return TokenPair{}, err
	}
	now := s.options.Now().UTC()
	expiry := now.Add(s.options.RefreshTTL).Truncate(time.Millisecond)
	pair, session, err := s.issue(user.ID, family, now, expiry)
	if err != nil {
		return TokenPair{}, err
	}
	if err := s.sessions.CreateSession(ctx, session); err != nil {
		return TokenPair{}, err
	}
	return pair, nil
}

func (s *Service) Refresh(ctx context.Context, rawRefresh string) (TokenPair, error) {
	hash, err := refreshHash(rawRefresh)
	if err != nil {
		return TokenPair{}, err
	}
	session, err := s.sessions.FindRefreshSession(ctx, hash)
	if err != nil {
		return TokenPair{}, err
	}
	user, err := s.users.FindUserByID(ctx, session.UserID)
	if err != nil {
		if errors.Is(err, ErrUserNotFound) {
			return TokenPair{}, ErrUnauthenticated
		}
		return TokenPair{}, err
	}
	if user.Status != UserStatusActive {
		if err := s.sessions.RevokeFamily(ctx, user.ID, session.FamilyID); err != nil {
			return TokenPair{}, err
		}
		return TokenPair{}, ErrUnauthenticated
	}
	now := s.options.Now().UTC()
	if !session.ExpiresAt.Truncate(time.Second).After(now.Truncate(time.Second)) {
		if err := s.sessions.RevokeFamily(ctx, user.ID, session.FamilyID); err != nil {
			return TokenPair{}, err
		}
		return TokenPair{}, ErrUnauthenticated
	}
	// Rotation decides validity under the store's lock, including replay
	// revocation. Signing first ensures signing failure never consumes a token.
	pair, next, err := s.issue(user.ID, session.FamilyID, now, session.ExpiresAt)
	if err != nil {
		return TokenPair{}, err
	}
	rotated, err := s.sessions.RotateSession(ctx, hash, next.TokenHash, now)
	if err != nil {
		return TokenPair{}, err
	}
	if rotated.UserID != session.UserID || rotated.FamilyID != session.FamilyID || !rotated.ExpiresAt.Equal(session.ExpiresAt) {
		return TokenPair{}, errors.New("identity: inconsistent rotation result")
	}
	return pair, nil
}

func (s *Service) Authenticate(ctx context.Context, accessToken string) (Principal, error) {
	claims, err := s.tokens.Verify(accessToken)
	if err != nil {
		return Principal{}, ErrUnauthenticated
	}
	now := s.options.Now().UTC()
	if claims.UserID == 0 || claims.FamilyID == "" || !now.Before(claims.ExpiresAt) {
		return Principal{}, ErrUnauthenticated
	}
	active, err := s.sessions.IsFamilyActive(ctx, claims.UserID, claims.FamilyID, now)
	if err != nil {
		return Principal{}, err
	}
	if !active {
		return Principal{}, ErrUnauthenticated
	}
	user, err := s.users.FindUserByID(ctx, claims.UserID)
	if err != nil {
		if errors.Is(err, ErrUserNotFound) {
			return Principal{}, ErrUnauthenticated
		}
		return Principal{}, err
	}
	if user.Status != UserStatusActive {
		return Principal{}, ErrUnauthenticated
	}
	user.PasswordHash = ""
	return Principal{User: user, FamilyID: claims.FamilyID}, nil
}

func (s *Service) Logout(ctx context.Context, principal Principal) error {
	if principal.User.ID == 0 || principal.FamilyID == "" {
		return ErrUnauthenticated
	}
	return s.sessions.RevokeFamily(ctx, principal.User.ID, principal.FamilyID)
}

func (s *Service) UpdateNickname(ctx context.Context, userID uint64, nickname string) (User, error) {
	if userID == 0 {
		return User{}, ErrUnauthenticated
	}
	trimmed := strings.TrimSpace(nickname)
	if !utf8.ValidString(trimmed) || utf8.RuneCountInString(trimmed) > 64 {
		return User{}, &ValidationError{Field: "nickname", Reason: "length"}
	}
	existing, err := s.users.FindUserByID(ctx, userID)
	if err != nil {
		if errors.Is(err, ErrUserNotFound) {
			return User{}, ErrUnauthenticated
		}
		return User{}, err
	}
	if err := s.users.UpdateProfile(ctx, UpdateProfileParams{ID: userID, Nickname: trimmed, Avatar: existing.Avatar}); err != nil {
		return User{}, err
	}
	updated, err := s.users.FindUserByID(ctx, userID)
	if err != nil {
		return User{}, err
	}
	updated.PasswordHash = ""
	return updated, nil
}

type userSessionRevoker interface {
	RevokeUserSessions(ctx context.Context, userID uint64, keepFamilyID string) error
}

func (s *Service) ChangePassword(ctx context.Context, userID uint64, currentPassword, newPassword string) error {
	return s.ChangePasswordForFamily(ctx, userID, "", currentPassword, newPassword)
}

func (s *Service) ChangePasswordForFamily(ctx context.Context, userID uint64, keepFamilyID, currentPassword, newPassword string) error {
	if userID == 0 {
		return ErrUnauthenticated
	}
	if len(currentPassword) < 8 || len(currentPassword) > 72 || !utf8.ValidString(currentPassword) {
		return ErrInvalidCredentials
	}
	if len(newPassword) < 8 || len(newPassword) > 72 || !utf8.ValidString(newPassword) {
		return &ValidationError{Field: "newPassword", Reason: "length"}
	}
	if err := s.acquirePassword(ctx); err != nil {
		return err
	}
	defer s.releasePassword()
	user, err := s.users.FindUserByID(ctx, userID)
	if err != nil {
		if errors.Is(err, ErrUserNotFound) {
			return ErrUnauthenticated
		}
		return err
	}
	if user.Status != UserStatusActive {
		return ErrUnauthenticated
	}
	if err := bcrypt.CompareHashAndPassword([]byte(user.PasswordHash), []byte(currentPassword)); err != nil {
		return ErrInvalidCredentials
	}
	nextHash, err := bcrypt.GenerateFromPassword([]byte(newPassword), s.options.BcryptCost)
	if err != nil {
		return fmt.Errorf("hash password: %w", err)
	}
	if err := s.users.UpdatePasswordHash(ctx, userID, string(nextHash)); err != nil {
		return err
	}
	if revoker, ok := s.sessions.(userSessionRevoker); ok {
		if err := revoker.RevokeUserSessions(ctx, userID, keepFamilyID); err != nil {
			return err
		}
	}
	return nil
}

func (s *Service) issue(userID uint64, family string, now, expiry time.Time) (TokenPair, RefreshSession, error) {
	raw := make([]byte, 32)
	if _, err := rand.Read(raw); err != nil {
		return TokenPair{}, RefreshSession{}, fmt.Errorf("generate refresh token: %w", err)
	}
	refresh := base64.RawURLEncoding.EncodeToString(raw)
	accessExpiry := now.Add(s.options.AccessTTL)
	if expiry.Before(accessExpiry) {
		accessExpiry = expiry
	}
	accessExpiry = accessExpiry.Truncate(time.Second)
	access, err := s.tokens.Issue(AccessClaims{UserID: userID, FamilyID: family, IssuedAt: now, ExpiresAt: accessExpiry})
	if err != nil {
		return TokenPair{}, RefreshSession{}, err
	}
	return TokenPair{AccessToken: access, RefreshToken: refresh, AccessExpiresAt: accessExpiry, RefreshExpiresAt: expiry}, RefreshSession{TokenHash: sha256.Sum256([]byte(refresh)), FamilyID: family, UserID: userID, ExpiresAt: expiry}, nil
}
func randomFamily() (string, error) {
	raw := make([]byte, 16)
	if _, err := rand.Read(raw); err != nil {
		return "", fmt.Errorf("generate session family: %w", err)
	}
	return hex.EncodeToString(raw), nil
}
func refreshHash(raw string) ([32]byte, error) {
	if len(raw) != 43 {
		return [32]byte{}, ErrUnauthenticated
	}
	decoded, err := base64.RawURLEncoding.DecodeString(raw)
	if err != nil || len(decoded) != 32 || base64.RawURLEncoding.EncodeToString(decoded) != raw {
		return [32]byte{}, ErrUnauthenticated
	}
	return sha256.Sum256([]byte(raw)), nil
}
func (s *Service) acquirePassword(ctx context.Context) error {
	if err := ctx.Err(); err != nil {
		return err
	}
	select {
	case s.passwords <- struct{}{}:
		return nil
	default:
		return ErrRateLimited
	}
}
func (s *Service) releasePassword() { <-s.passwords }
