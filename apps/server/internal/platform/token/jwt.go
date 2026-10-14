package token

import (
	"encoding/hex"
	"errors"
	"strconv"
	"strings"
	"time"

	"github.com/golang-jwt/jwt/v4"
	"github.com/BeyondHill/Taskloom/apps/server/internal/modules/identity"
)

type JWT struct {
	key              []byte
	issuer, audience string
}

func New(key []byte, issuer, audience string) (*JWT, error) {
	if len(key) < 32 || strings.TrimSpace(issuer) == "" || strings.TrimSpace(audience) == "" {
		return nil, errors.New("token: key must contain at least 32 bytes and issuer/audience are required")
	}
	return &JWT{key: append([]byte(nil), key...), issuer: issuer, audience: audience}, nil
}
func validFamily(family string) bool {
	raw, err := hex.DecodeString(family)
	return err == nil && len(raw) == 16 && hex.EncodeToString(raw) == family
}
func (j *JWT) Issue(claims identity.AccessClaims) (string, error) {
	if claims.UserID == 0 || !validFamily(claims.FamilyID) || claims.IssuedAt.IsZero() || claims.ExpiresAt.IsZero() || !claims.ExpiresAt.Truncate(time.Second).After(claims.IssuedAt.Truncate(time.Second)) {
		return "", errors.New("token: invalid access claims")
	}
	registered := jwt.RegisteredClaims{Issuer: j.issuer, Audience: jwt.ClaimStrings{j.audience}, Subject: strconv.FormatUint(claims.UserID, 10), ID: claims.FamilyID, IssuedAt: jwt.NewNumericDate(claims.IssuedAt), ExpiresAt: jwt.NewNumericDate(claims.ExpiresAt)}
	return jwt.NewWithClaims(jwt.SigningMethodHS256, registered).SignedString(j.key)
}
func (j *JWT) Verify(raw string) (identity.AccessClaims, error) {
	if raw == "" || len(raw) > 4096 {
		return identity.AccessClaims{}, identity.ErrUnauthenticated
	}
	claims := &jwt.RegisteredClaims{}
	parsed, err := jwt.NewParser(jwt.WithValidMethods([]string{"HS256"})).ParseWithClaims(raw, claims, func(t *jwt.Token) (interface{}, error) {
		if t.Method != jwt.SigningMethodHS256 {
			return nil, identity.ErrUnauthenticated
		}
		return j.key, nil
	})
	if err != nil || !parsed.Valid || claims.Issuer != j.issuer || !claims.VerifyAudience(j.audience, true) || claims.ExpiresAt == nil || claims.IssuedAt == nil || !validFamily(claims.ID) {
		return identity.AccessClaims{}, identity.ErrUnauthenticated
	}
	id, err := strconv.ParseUint(claims.Subject, 10, 64)
	if err != nil || id == 0 || strconv.FormatUint(id, 10) != claims.Subject || !time.Now().Before(claims.ExpiresAt.Time) || !claims.ExpiresAt.After(claims.IssuedAt.Time) {
		return identity.AccessClaims{}, identity.ErrUnauthenticated
	}
	return identity.AccessClaims{UserID: id, FamilyID: claims.ID, IssuedAt: claims.IssuedAt.Time.UTC(), ExpiresAt: claims.ExpiresAt.Time.UTC()}, nil
}
