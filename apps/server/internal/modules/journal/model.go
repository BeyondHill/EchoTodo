package journal

import (
	"errors"
	"time"
)

const (
	MaxFocusBatchSize  = 500
	MaxFocusListLimit  = 1000
	MaxFocusDurationMs = 86_400_000
	MaxReviewNoteRunes = 2000
	MaxInboxItems      = 40
)

var ErrValidation = errors.New("invalid journal request")

type FocusRecord struct {
	ID             string         `json:"id"`
	Mode           string         `json:"mode"`
	Title          string         `json:"title"`
	Category       string         `json:"category"`
	TaskID         *string        `json:"taskId"`
	DurationMs     int64          `json:"durationMs"`
	CompletedAt    time.Time      `json:"completedAt"`
	ActivityByDate map[string]int `json:"activityByDate,omitempty"`
}

type EchoInboxItem struct {
	ID        string    `json:"id"`
	Source    string    `json:"source"`
	Title     string    `json:"title"`
	ActorName string    `json:"actorName"`
	Message   string    `json:"message"`
	HabitID   string    `json:"habitId,omitempty"`
	TeamID    string    `json:"teamId,omitempty"`
	CreatedAt time.Time `json:"createdAt"`
}

type EchoInbox struct {
	TodayReceivedCount int             `json:"todayReceivedCount"`
	Items              []EchoInboxItem `json:"items"`
}
