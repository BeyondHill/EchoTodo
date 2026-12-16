package token

import (
	"strings"
	"testing"
	"time"

	"github.com/golang-jwt/jwt/v4"
	"github.com/BeyondHill/EchoTodo/apps/server/internal/modules/identity"
)

func TestJWTRejectsInvalidClaimsAndAlgorithms(t *testing.T) {
	key := []byte(strings.Repeat("strong-key-material!", 3))
	adapter, err := New(key, "echotodo", "echotodo-clients")
	if err != nil {
		t.Fatal(err)
	}
	now := time.Now().UTC()
	good := jwt.MapClaims{"iss": "echotodo", "aud": "echotodo-clients", "sub": "12", "jti": strings.Repeat("a", 32), "iat": now.Unix(), "exp": now.Add(time.Minute).Unix()}
	tests := []struct {
		name   string
		key    string
		value  any
		method jwt.SigningMethod
	}{
		{"expired", "exp", now.Add(-time.Minute).Unix(), jwt.SigningMethodHS256},
		{"missing expiry", "exp", nil, jwt.SigningMethodHS256},
		{"issuer", "iss", "other", jwt.SigningMethodHS256},
		{"audience", "aud", "other", jwt.SigningMethodHS256},
		{"subject", "sub", "0", jwt.SigningMethodHS256},
		{"missing family", "jti", "", jwt.SigningMethodHS256},
		{"invalid family", "jti", "anything", jwt.SigningMethodHS256},
		{"future issued at", "iat", now.Add(time.Hour).Unix(), jwt.SigningMethodHS256},
		{"algorithm", "sub", "12", jwt.SigningMethodHS384},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			claims := jwt.MapClaims{}
			for k, v := range good {
				claims[k] = v
			}
			if tt.value == nil {
				delete(claims, tt.key)
			} else {
				claims[tt.key] = tt.value
			}
			raw, err := jwt.NewWithClaims(tt.method, claims).SignedString(key)
			if err != nil {
				t.Fatal(err)
			}
			if _, err = adapter.Verify(raw); err == nil {
				t.Fatal("accepted invalid token")
			}
		})
	}
	raw, err := adapter.Issue(identity.AccessClaims{UserID: 12, FamilyID: strings.Repeat("a", 32), IssuedAt: now, ExpiresAt: now.Add(time.Minute)})
	if err != nil {
		t.Fatal(err)
	}
	claims, err := adapter.Verify(raw)
	if err != nil || claims.UserID != 12 {
		t.Fatalf("round trip: %+v, %v", claims, err)
	}
	if _, err := New([]byte("short"), "echotodo", "clients"); err == nil {
		t.Fatal("accepted short secret")
	}
}

func TestIssueRejectsExpiryAtOrBeforeIssuedAt(t *testing.T) {
	adapter, err := New([]byte(strings.Repeat("strong-key-material!", 3)), "echotodo", "clients")
	if err != nil {
		t.Fatal(err)
	}
	now := time.Now().UTC().Truncate(time.Second)
	for _, expiry := range []time.Time{now, now.Add(-time.Second), now.Add(10 * time.Millisecond)} {
		if _, err := adapter.Issue(identity.AccessClaims{UserID: 1, FamilyID: strings.Repeat("a", 32), IssuedAt: now, ExpiresAt: expiry}); err == nil {
			t.Fatalf("accepted unusable expiry %s", expiry)
		}
	}
}
