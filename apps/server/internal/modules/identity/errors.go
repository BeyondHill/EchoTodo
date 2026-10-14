package identity

import "errors"

var (
	ErrUserNotFound       = errors.New("identity: user not found")
	ErrUsernameTaken      = errors.New("identity: username taken")
	ErrInvalidCredentials = errors.New("identity: invalid username or password")
	ErrUnauthenticated    = errors.New("identity: unauthenticated")
	ErrInvalidInput       = errors.New("identity: invalid input")
	ErrRateLimited        = errors.New("identity: password concurrency limit exceeded")
)

type ValidationError struct {
	Field  string
	Reason string
}

func (e *ValidationError) Error() string { return "identity: invalid " + e.Field + ": " + e.Reason }
func (e *ValidationError) Unwrap() error { return ErrInvalidInput }
