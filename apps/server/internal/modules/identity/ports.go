package identity

import (
	"context"
	"time"
)

type UserStore interface {
	CreateUser(context.Context, CreateUserParams) (User, error)
	FindUserByID(context.Context, uint64) (User, error)
	FindUserByUsername(context.Context, string) (User, error)
	UpdateProfile(context.Context, UpdateProfileParams) error
	UpdatePasswordHash(context.Context, uint64, string) error
	SetUserStatus(context.Context, SetUserStatusParams) error
}

// SessionStore owns persistence and atomic rotation. A reused rotated token must
// revoke its entire family before RotateSession returns ErrUnauthenticated.
type SessionStore interface {
	CreateSession(context.Context, RefreshSession) error
	FindRefreshSession(context.Context, [32]byte) (RefreshSession, error)
	RotateSession(context.Context, [32]byte, [32]byte, time.Time) (RefreshSession, error)
	IsFamilyActive(context.Context, uint64, string, time.Time) (bool, error)
	RevokeFamily(context.Context, uint64, string) error
}

type AccessTokens interface {
	Issue(AccessClaims) (string, error)
	Verify(string) (AccessClaims, error)
}
