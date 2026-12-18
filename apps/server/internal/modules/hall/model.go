package hall

import (
	"errors"
	"time"
)

const (
	MaxJoinedPublicHabits = 30
	DefaultMaxMembers     = 50
	MaxAllowedMembers     = 500
)

var (
	ErrValidation   = errors.New("invalid habit hall request")
	ErrNotFound     = errors.New("public habit not found")
	ErrForbidden    = errors.New("forbidden")
	ErrConflict     = errors.New("conflict")
	ErrHabitFull    = errors.New("public habit is full")
	ErrJoinedLimit  = errors.New("user joined public habit limit reached")
	ErrCheckinDate  = errors.New("check-in is only allowed for today")
	ErrNotJoined    = errors.New("must join before check-in or echo")
)

type PublicHabitSummary struct {
	ID                  string    `json:"id"`
	Title               string    `json:"title"`
	Note                string    `json:"note"`
	Category            string    `json:"category"`
	Color               string    `json:"color"`
	Visibility          string    `json:"visibility"`
	MaxMembers          int       `json:"maxMembers"`
	OwnerUserID         uint64    `json:"ownerUserId"`
	OwnerUsername       string    `json:"ownerUsername"`
	OwnerNickname       string    `json:"ownerNickname"`
	MemberCount         int       `json:"memberCount"`
	CheckedInTodayCount int       `json:"checkedInTodayCount"`
	TotalCheckins       int       `json:"totalCheckins"`
	Joined              bool      `json:"joined"`
	MyRole              string    `json:"myRole,omitempty"`
	CheckedInToday      bool      `json:"checkedInToday"`
	MyTotalDays         int       `json:"myTotalDays"`
	CreatedAt           time.Time `json:"createdAt"`
	UpdatedAt           time.Time `json:"updatedAt"`
}

type TodayParticipant struct {
	UserID      uint64    `json:"userId"`
	Username    string    `json:"username"`
	Nickname    string    `json:"nickname"`
	CheckedAt   time.Time `json:"checkedAt"`
	EchoCount   int       `json:"echoCount"`
	EchoedByMe  bool      `json:"echoedByMe"`
}

type PublicHabitDetail struct {
	Habit             PublicHabitSummary `json:"habit"`
	Day               string             `json:"day"`
	TodayParticipants []TodayParticipant `json:"todayParticipants"`
	MyRecentCheckins  []string           `json:"myRecentCheckins"`
}

type ListHallInput struct {
	Day        string
	Category   string
	Query      string
	Sort       string
	JoinedOnly bool
}

type CreateHabitInput struct {
	Title      string
	Note       string
	Category   string
	Color      string
	Visibility string
	MaxMembers *int
	Day        string
}

type UpdateHabitInput struct {
	Title      *string
	Note       *string
	Category   *string
	Color      *string
	Visibility *string
	MaxMembers *int
	Day        string
}
