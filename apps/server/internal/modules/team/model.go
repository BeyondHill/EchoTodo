package team

import (
	"crypto/rand"
	"encoding/hex"
	"errors"
	"fmt"
	"math/big"
	"strings"
	"time"
	"unicode/utf8"
)

const (
	MaxTeamMembers  = 12
	MaxUserTeams    = 10
	MaxTeamHabits   = 30
	MaxTeamTasks    = 200
	MaxTeamProjects = 30
	MaxTeamRewards  = 30
	MaxEchoEvents   = 20
)

var (
	ErrNotFound              = errors.New("team resource not found")
	ErrForbidden             = errors.New("team action forbidden")
	ErrTeamFull              = errors.New("team member limit reached")
	ErrTeamLimit             = errors.New("user team limit reached")
	ErrInvalidInviteCode     = errors.New("invite code not found")
	ErrNotToday              = errors.New("checkin day must be today")
	ErrCannotEchoSelf        = errors.New("cannot echo own checkin")
	ErrCheckinNotFound       = errors.New("checkin not found")
	ErrRewardNotUnlocked     = errors.New("team reward not unlocked yet")
	ErrRewardAlreadyRedeemed = errors.New("team reward already redeemed")
	ErrOwnerCannotLeave      = errors.New("owner cannot leave non-empty team")
)

type ValidationError struct {
	Field   string
	Reason  string
	Message string
}

func (e *ValidationError) Error() string {
	if e.Message != "" {
		return e.Message
	}
	return fmt.Sprintf("invalid %s: %s", e.Field, e.Reason)
}

func invalid(field, reason, message string) error {
	return &ValidationError{Field: field, Reason: reason, Message: message}
}

type TeamSummary struct {
	ID                  string `json:"id"`
	Name                string `json:"name"`
	Motto               string `json:"motto"`
	InviteCode          string `json:"inviteCode"`
	MyRole              string `json:"myRole"`
	MemberCount         int    `json:"memberCount"`
	CheckedInTodayCount int    `json:"checkedInTodayCount"`
	PendingTaskCount    int    `json:"pendingTaskCount"`
	UnlockedRewardCount int    `json:"unlockedRewardCount"`
}

type TeamMember struct {
	UserID   string `json:"userId"`
	Username string `json:"username"`
	Nickname string `json:"nickname"`
	Role     string `json:"role"`
	JoinedAt string `json:"joinedAt"`
}

type TeamHabitCheckin struct {
	UserID     string `json:"userId"`
	Username   string `json:"username"`
	Nickname   string `json:"nickname"`
	Day        string `json:"day"`
	EchoCount  int    `json:"echoCount"`
	EchoedByMe bool   `json:"echoedByMe"`
}

type TeamHabit struct {
	ID             string             `json:"id"`
	Title          string             `json:"title"`
	Note           string             `json:"note"`
	Color          string             `json:"color"`
	Status         string             `json:"status"`
	CreatedBy      string             `json:"createdBy"`
	TotalCheckins  int                `json:"totalCheckins"`
	MyCheckedToday bool               `json:"myCheckedToday"`
	MyTotalDays    int                `json:"myTotalDays"`
	TodayCheckins  []TeamHabitCheckin `json:"todayCheckins"`
}

type TeamProject struct {
	ID           string  `json:"id"`
	Title        string  `json:"title"`
	Description  string  `json:"description"`
	Color        string  `json:"color"`
	Status       string  `json:"status"`
	StartOn      *string `json:"startOn"`
	DueOn        *string `json:"dueOn"`
	Notes        string  `json:"notes"`
	CreatedBy    string  `json:"createdBy"`
	TotalTasks   int     `json:"totalTasks"`
	DoingTasks   int     `json:"doingTasks"`
	DoneTasks    int     `json:"doneTasks"`
	OverdueTasks int     `json:"overdueTasks"`
}

type MyTeamProjectItem struct {
	TeamID   string      `json:"teamId"`
	TeamName string      `json:"teamName"`
	Project  TeamProject `json:"project"`
}

type TeamTask struct {
	ID                string  `json:"id"`
	ProjectID         *string `json:"projectId"`
	ProjectTitle      *string `json:"projectTitle,omitempty"`
	Title             string  `json:"title"`
	Note              string  `json:"note"`
	StageTitle        string  `json:"stageTitle"`
	Status            string  `json:"status"`
	ScheduledOn       *string `json:"scheduledOn"`
	DueOn             *string `json:"dueOn"`
	AssigneeUserID    *string `json:"assigneeUserId"`
	AssigneeName      *string `json:"assigneeName"`
	CompletedByUserID *string `json:"completedByUserId"`
	CompletedByName   *string `json:"completedByName"`
	CompletedAt       *string `json:"completedAt"`
	CreatedBy         string  `json:"createdBy"`
	Version           uint64  `json:"version"`
}

type TeamReward struct {
	ID             string  `json:"id"`
	Title          string  `json:"title"`
	Note           string  `json:"note"`
	TargetKind     string  `json:"targetKind"`
	HabitID        *string `json:"habitId"`
	TargetCount    int     `json:"targetCount"`
	CurrentCount   int     `json:"currentCount"`
	Unlocked       bool    `json:"unlocked"`
	Status         string  `json:"status"`
	RedeemedOn     *string `json:"redeemedOn"`
	RedeemedByName *string `json:"redeemedByName"`
	CreatedBy      string  `json:"createdBy"`
}

type TeamEchoEvent struct {
	ID          string `json:"id"`
	Kind        string `json:"kind"`
	ActorUserID string `json:"actorUserId"`
	ActorName   string `json:"actorName"`
	Message     string `json:"message"`
	CreatedAt   string `json:"createdAt"`
}

type TeamDetail struct {
	Team     TeamSummary     `json:"team"`
	Day      string          `json:"day"`
	Members  []TeamMember    `json:"members"`
	Habits   []TeamHabit     `json:"habits"`
	Projects []TeamProject   `json:"projects"`
	Tasks    []TeamTask      `json:"tasks"`
	Rewards  []TeamReward    `json:"rewards"`
	Echoes   []TeamEchoEvent `json:"echoes"`
}

type MyTeamTaskItem struct {
	TeamID   string   `json:"teamId"`
	TeamName string   `json:"teamName"`
	Task     TeamTask `json:"task"`
}

type CreateTeamInput struct {
	Name  string
	Motto string
	Day   string
}

type UpdateTeamInput struct {
	Name  string
	Motto string
	Day   string
}

type CreateHabitInput struct {
	Title string
	Note  string
	Color string
	Day   string
}

type InitialProjectTask struct {
	Title      string
	StageTitle string
	Status     string
	DueOn      *string
}

type CreateProjectInput struct {
	Title        string
	Description  string
	Color        string
	StartOn      *string
	DueOn        *string
	Notes        string
	InitialTasks []InitialProjectTask
	Day          string
}

type UpdateProjectInput struct {
	Title        *string
	Description  *string
	Color        *string
	Status       *string
	StartOn      *string
	ClearStartOn bool
	DueOn        *string
	ClearDueOn   bool
	Notes        *string
	Day          string
}

type CreateTaskInput struct {
	ProjectID   *string
	Title       string
	Note        string
	StageTitle  string
	ScheduledOn *string
	DueOn       *string
	AssignToMe  bool
	Day         string
}

type UpdateTaskInput struct {
	ProjectID        *string
	ClearProjectID   bool
	Title            *string
	Note             *string
	StageTitle       *string
	ScheduledOn      *string
	ClearScheduledOn bool
	DueOn            *string
	ClearDueOn       bool
	Claim            bool
	Unclaim          bool
	Status           *string
	Day              string
}

type CreateRewardInput struct {
	Title       string
	Note        string
	TargetKind  string
	HabitID     *string
	TargetCount int
	Day         string
}

type RedeemRewardInput struct {
	Day  string
	Note *string
}

const inviteAlphabet = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"

func GenerateInviteCode() (string, error) {
	max := big.NewInt(int64(len(inviteAlphabet)))
	out := make([]byte, 6)
	for i := range out {
		n, err := rand.Int(rand.Reader, max)
		if err != nil {
			return "", err
		}
		out[i] = inviteAlphabet[n.Int64()]
	}
	return string(out), nil
}

func GenerateID(prefix string) (string, error) {
	buf := make([]byte, 12)
	if _, err := rand.Read(buf); err != nil {
		return "", err
	}
	return prefix + "_" + hex.EncodeToString(buf), nil
}

func DisplayName(nickname, username string) string {
	if trimmed := strings.TrimSpace(nickname); trimmed != "" {
		return trimmed
	}
	return strings.TrimSpace(username)
}

func ValidHabitColor(color string) bool {
	switch color {
	case "ocean", "amber", "terracotta", "sage", "lavender":
		return true
	default:
		return false
	}
}

func ParseDay(raw string) (time.Time, error) {
	if len(raw) != 10 {
		return time.Time{}, invalid("day", "invalid_date", "日期格式须为 YYYY-MM-DD")
	}
	t, err := time.Parse("2006-01-02", raw)
	if err != nil || t.Format("2006-01-02") != raw || t.Year() < 2000 || t.Year() > 9999 {
		return time.Time{}, invalid("day", "invalid_date", "日期无效")
	}
	return t.UTC(), nil
}

func NormalizeQueryDay(raw string, now time.Time) (string, error) {
	trimmed := strings.TrimSpace(raw)
	if trimmed == "" {
		return now.UTC().Format("2006-01-02"), nil
	}
	t, err := ParseDay(trimmed)
	if err != nil {
		return "", err
	}
	return t.Format("2006-01-02"), nil
}

// ValidateCheckinDay enforces today-only check-in while allowing +/-1 day around server UTC
// so users in any timezone (UTC-12 to UTC+14) can check in on their local calendar day.
func ValidateCheckinDay(raw string, now time.Time) (string, error) {
	t, err := ParseDay(strings.TrimSpace(raw))
	if err != nil {
		return "", err
	}
	serverDay := time.Date(now.UTC().Year(), now.UTC().Month(), now.UTC().Day(), 0, 0, 0, 0, time.UTC)
	diff := t.Sub(serverDay)
	if diff < -24*time.Hour || diff > 24*time.Hour {
		return "", ErrNotToday
	}
	return t.Format("2006-01-02"), nil
}

func ValidateText(value, field string, minRunes, maxRunes int, label string) (string, error) {
	trimmed := strings.TrimSpace(value)
	count := utf8.RuneCountInString(trimmed)
	if count < minRunes {
		return "", invalid(field, "required", fmt.Sprintf("请填写%s", label))
	}
	if count > maxRunes {
		return "", invalid(field, "too_long", fmt.Sprintf("%s不能超过 %d 字", label, maxRunes))
	}
	return trimmed, nil
}
