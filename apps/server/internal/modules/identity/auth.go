package identity

import "time"

type RegisterInput struct{ Username, Password, Nickname string }
type Principal struct {
	User     User
	FamilyID string
}
type TokenPair struct {
	AccessToken      string
	RefreshToken     string
	AccessExpiresAt  time.Time
	RefreshExpiresAt time.Time
}
type AccessClaims struct {
	UserID    uint64
	FamilyID  string
	IssuedAt  time.Time
	ExpiresAt time.Time
}
type RefreshSession struct {
	TokenHash [32]byte
	FamilyID  string
	UserID    uint64
	ExpiresAt time.Time
	Rotated   bool
	Revoked   bool
}
