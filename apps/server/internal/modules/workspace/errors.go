package workspace

import (
	"errors"
	"fmt"
)

var (
	ErrInvalidWorkspace = errors.New("invalid workspace")
	ErrConflict         = errors.New("workspace revision conflict")
	ErrNotFound         = errors.New("workspace not found")
)

// ValidationError identifies a field and a stable reason without exposing values.
type ValidationError struct {
	Field  string
	Reason string
}

func (e *ValidationError) Error() string {
	return fmt.Sprintf("%s: %s: %s", ErrInvalidWorkspace, e.Field, e.Reason)
}

func (e *ValidationError) Unwrap() error { return ErrInvalidWorkspace }
